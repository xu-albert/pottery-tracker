import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:shared_preferences/shared_preferences.dart';

import '../database/daos/photo_backup_dao.dart';
import '../database/database.dart';
import 'local_backup_channel.dart';
import 'photo_paths.dart';
import 'portable_backup_service.dart';

/// Persisted local-only off-device backup choice.
enum LocalBackupChoice {
  unset('unset'),
  icloudVault('icloud_vault'),
  declined('declined');

  const LocalBackupChoice(this.storageValue);

  final String storageValue;

  static LocalBackupChoice fromStorage(String? value) {
    for (final choice in values) {
      if (choice.storageValue == value) return choice;
    }
    return LocalBackupChoice.unset;
  }
}

/// Outcome of one iCloud Drive Vault sync/backfill pass.
class ICloudVaultSyncResult {
  const ICloudVaultSyncResult({
    required this.succeeded,
    required this.backedUpPhotos,
    required this.totalPhotos,
    this.unrecoverablePhotos = 0,
    this.errorCode,
    this.verifiedAt,
  });

  final bool succeeded;
  final int backedUpPhotos;
  final int totalPhotos;
  final int unrecoverablePhotos;

  /// One of `icloud_disabled`, `quota_exceeded`, `offline_waiting`,
  /// `empty_local_over_non_empty_vault`, `unreadable_local_photo`,
  /// `io_error`, `unsupported_platform`, `not_local_only`, or `null` on success.
  final String? errorCode;
  final DateTime? verifiedAt;
}

/// Opt-in automatic iCloud Drive journal vault for local-only iOS users.
///
/// Writes the same open format as [PortableBackupService] (`manifest.json`,
/// `journal_backup_v1.json`, and sanitized 1500px `photos/<pieceId>/<photoId>.jpg`)
/// into the app's private iCloud container (`iCloud.com.albertxu.potterytracker`)
/// via `NSFileCoordinator` so local-only iOS users get automatic off-device
/// backup without exposing pottery photos in Camera Roll.
///
/// Signed-in users rely on Firebase Cloud Storage + Firestore + optional manual
/// Portable Backup Archives and never run automatic iCloud vault sync.
class ICloudVaultService {
  static const String localBackupChoiceKey = 'local_backup_choice';
  static const String localBackupLastSyncedAtKey =
      'local_backup_last_synced_at';
  static const String localBackupLastErrorKey = 'local_backup_last_error';

  ICloudVaultService({
    required AppDatabase db,
    required PortableBackupService portableBackup,
    required LocalBackupPlatform platform,
    DateTime Function()? now,
  }) : _db = db,
       _portableBackup = portableBackup,
       _platform = platform,
       _now = now ?? DateTime.now;

  final AppDatabase _db;
  final PortableBackupService _portableBackup;
  final LocalBackupPlatform _platform;
  final DateTime Function() _now;

  Future<LocalBackupChoice> readChoice() async {
    final prefs = await SharedPreferences.getInstance();
    return LocalBackupChoice.fromStorage(prefs.getString(localBackupChoiceKey));
  }

  Future<void> saveChoice(LocalBackupChoice choice) async {
    final prefs = await SharedPreferences.getInstance();
    if (choice == LocalBackupChoice.unset) {
      await prefs.remove(localBackupChoiceKey);
    } else {
      await prefs.setString(localBackupChoiceKey, choice.storageValue);
    }
    if (choice != LocalBackupChoice.icloudVault) {
      await prefs.remove(localBackupLastErrorKey);
    }
  }

  /// Clears all persisted local-backup preferences. Called by
  /// `SyncService.deleteLocalData` and `LocalDatabaseBootstrap._discard` so a
  /// leaving user's choice never leaks into the next account or session.
  static Future<void> clearPreferences(SharedPreferences prefs) async {
    await prefs.remove(localBackupChoiceKey);
    await prefs.remove(localBackupLastSyncedAtKey);
    await prefs.remove(localBackupLastErrorKey);
  }

  /// Backfills all existing active photos and journal metadata into the iCloud
  /// Drive vault, prunes vault files for permanently deleted photos, and skips
  /// photos already verified with a matching SHA-256.
  ///
  /// Never runs for signed-in accounts or foreign-locked devices. Refuses to
  /// overwrite a non-empty remote vault from an empty local library unless
  /// [allowEmptyOverwrite] is explicitly true (e.g. after the user deleted the
  /// last piece).
  Future<ICloudVaultSyncResult> syncVault({
    required bool isSignedIn,
    required bool deviceLocked,
    String? localDataOwnerUid,
    bool allowEmptyOverwrite = false,
  }) async {
    if (isSignedIn || deviceLocked || localDataOwnerUid != null) {
      return const ICloudVaultSyncResult(
        succeeded: false,
        backedUpPhotos: 0,
        totalPhotos: 0,
        errorCode: 'not_local_only',
      );
    }

    final prefs = await SharedPreferences.getInstance();
    final availability = await _platform.isICloudAvailable();
    if (!availability.available) {
      final code = availability.reasonCode ?? 'icloud_disabled';
      await prefs.setString(localBackupLastErrorKey, code);
      return ICloudVaultSyncResult(
        succeeded: false,
        backedUpPhotos: 0,
        totalPhotos: 0,
        errorCode: code,
      );
    }

    // Read remote manifest if present so unchanged photos are not re-written
    // and an empty local DB never silently overwrites a non-empty remote vault.
    Map<String, String> remoteShaByPath = const {};
    var remoteHasItems = false;
    try {
      final rawManifest = await _platform.readICloudVaultFile(
        PortableBackupService.manifestFileName,
      );
      if (rawManifest != null) {
        final decoded =
            jsonDecode(utf8.decode(rawManifest)) as Map<String, dynamic>;
        final remotePieces = (decoded['pieceCount'] as num?)?.toInt() ?? 0;
        final remotePhotos = (decoded['photoCount'] as num?)?.toInt() ?? 0;
        remoteHasItems = remotePieces > 0 || remotePhotos > 0;
        final files = decoded['files'];
        if (files is Map<String, dynamic>) {
          remoteShaByPath = {
            for (final entry in files.entries)
              if (entry.value is Map<String, dynamic> &&
                  entry.value['sha256'] is String)
                entry.key: entry.value['sha256'] as String,
          };
        }
      }
    } catch (_) {
      // Corrupt or missing remote manifest — rewrite everything cleanly.
    }

    final payload = await _portableBackup.buildPayload();
    if (!allowEmptyOverwrite &&
        payload.pieceCount == 0 &&
        payload.photoCount == 0 &&
        remoteHasItems) {
      const code = 'empty_local_over_non_empty_vault';
      await prefs.setString(localBackupLastErrorKey, code);
      return const ICloudVaultSyncResult(
        succeeded: false,
        backedUpPhotos: 0,
        totalPhotos: 0,
        errorCode: code,
      );
    }

    final existingStates = {
      for (final row in await _db.photoBackupDao.getAllStates())
        row.photoId: row,
    };

    // Match buildPayload's active photo set: exclude both photoTrash AND
    // photos belonging to trashed pieces (pieceTrash).
    final trashedPieceIds = (await _db.select(_db.pieceTrash).get())
        .map((r) => r.pieceId)
        .toSet();
    final trashedPhotoIds = (await _db.select(_db.photoTrash).get())
        .map((r) => r.photoId)
        .toSet();
    final allDbPhotos = await _db.photosDao.getAllPhotos(includeTrashed: true);
    final retainedVaultPaths = {
      for (final photo in allDbPhotos)
        PhotoPaths.relativeMainPath(photo.pieceId, photo.id),
    };
    final activePhotos = [
      for (final photo in allDbPhotos)
        if (!trashedPhotoIds.contains(photo.id) &&
            !trashedPieceIds.contains(photo.pieceId))
          photo,
    ];

    final now = _now();
    var backedUp = 0;
    var unrecoverable = 0;
    String? firstError;

    // Upload each active photo that is missing or has a different SHA-256.
    for (final photo in activePhotos) {
      final relPath = PhotoPaths.relativeMainPath(photo.pieceId, photo.id);
      final plainBytes = payload.photoBytesByPath[relPath];
      final expectedSha = payload.photoSha256ById[photo.id];
      final existing = existingStates[photo.id];

      if (plainBytes == null || expectedSha == null) {
        unrecoverable++;
        await _db.photoBackupDao.upsertState(
          PhotoBackupStatesCompanion(
            photoId: Value(photo.id),
            localBackupState: const Value(PhotoBackupStatus.unrecoverable),
          ),
        );
        continue;
      }

      final alreadyInVault = remoteShaByPath[relPath] == expectedSha;
      if (!alreadyInVault) {
        try {
          await _platform.writeICloudVaultFile(relPath, plainBytes);
        } on LocalBackupPlatformException catch (e) {
          firstError ??= e.code;
          await _db.photoBackupDao.upsertState(
            PhotoBackupStatesCompanion(
              photoId: Value(photo.id),
              contentSha256: Value(expectedSha),
              localBackupState: Value(
                e.code == 'offline_waiting'
                    ? PhotoBackupStatus.pending
                    : PhotoBackupStatus.failed,
              ),
              lastErrorCode: Value(e.code),
            ),
          );
          continue;
        } catch (_) {
          firstError ??= 'io_error';
          await _db.photoBackupDao.upsertState(
            PhotoBackupStatesCompanion(
              photoId: Value(photo.id),
              contentSha256: Value(expectedSha),
              localBackupState: const Value(PhotoBackupStatus.failed),
              lastErrorCode: const Value('io_error'),
            ),
          );
          continue;
        }
      }

      backedUp++;
      await _db.photoBackupDao.upsertState(
        PhotoBackupStatesCompanion(
          photoId: Value(photo.id),
          contentSha256: Value(expectedSha),
          localBackupState: const Value(PhotoBackupStatus.backedUp),
          localBackupVerifiedAt: Value(now),
          lastErrorCode: existing?.state == PhotoBackupStatus.failed
              ? Value(existing!.lastErrorCode)
              : const Value(null),
        ),
      );
    }

    // Prune vault photos that were permanently deleted (no longer in db.photos
    // even with includeTrashed: true, so 30-day Trash copies remain intact
    // until permanently deleted). Converges any permanent deletes that happened
    // while offline.
    try {
      final vaultFiles = await _platform.listICloudVaultFiles();
      for (final filePath in vaultFiles) {
        if (!filePath.startsWith('photos/')) continue;
        if (!retainedVaultPaths.contains(filePath)) {
          try {
            await _platform.deleteICloudVaultFile(filePath);
          } catch (_) {
            // Will be retried on the next vault sync.
          }
        }
      }
    } catch (_) {
      // Listing failed; pruning will run on the next sync.
    }

    // Write journal JSON and manifest last so manifest.json is only updated
    // once every referenced photo is present in the vault.
    if (firstError == null) {
      try {
        await _platform.writeICloudVaultFile(
          PortableBackupService.journalFileName,
          payload.journalJsonBytes,
        );
        await _platform.writeICloudVaultFile(
          PortableBackupService.manifestFileName,
          payload.manifestJsonBytes,
        );
      } on LocalBackupPlatformException catch (e) {
        firstError = e.code;
      } catch (_) {
        firstError = 'io_error';
      }
    }

    final effectiveError =
        firstError ?? (unrecoverable > 0 ? 'unreadable_local_photo' : null);
    if (effectiveError != null) {
      await prefs.setString(localBackupLastErrorKey, effectiveError);
      return ICloudVaultSyncResult(
        succeeded: false,
        backedUpPhotos: backedUp,
        totalPhotos: activePhotos.length,
        unrecoverablePhotos: unrecoverable,
        errorCode: effectiveError,
      );
    }

    await prefs.remove(localBackupLastErrorKey);
    await prefs.setString(
      localBackupLastSyncedAtKey,
      now.toUtc().toIso8601String(),
    );
    return ICloudVaultSyncResult(
      succeeded: true,
      backedUpPhotos: backedUp,
      totalPhotos: activePhotos.length,
      unrecoverablePhotos: 0,
      verifiedAt: now,
    );
  }

  /// Removes permanently deleted photos from the iCloud Drive vault and
  /// performs one coalesced vault refresh (even for 0-photo pieces).
  Future<ICloudVaultSyncResult?> deletePhotosFromVault({
    required List<({String pieceId, String photoId})> deletedPhotos,
    required bool isSignedIn,
    required bool deviceLocked,
    String? localDataOwnerUid,
  }) async {
    if (isSignedIn || deviceLocked || localDataOwnerUid != null) return null;
    final choice = await readChoice();
    if (choice != LocalBackupChoice.icloudVault) return null;

    for (final item in deletedPhotos) {
      final relPath = PhotoPaths.relativeMainPath(item.pieceId, item.photoId);
      try {
        await _platform.deleteICloudVaultFile(relPath);
      } catch (_) {
        // Offline/transient delete failure will be pruned via listICloudVaultFiles
        // on the next successful syncVault pass.
      }
    }
    return syncVault(
      isSignedIn: isSignedIn,
      deviceLocked: deviceLocked,
      localDataOwnerUid: localDataOwnerUid,
      allowEmptyOverwrite: true,
    );
  }

  /// Immediately purges the entire iCloud Drive vault directory (called on
  /// Delete All Data for opted-in local-only users). Propagates platform
  /// failures after clearing local preferences so callers never silently hide
  /// a failed purge.
  Future<void> deleteAllVaultData() async {
    Object? platformError;
    StackTrace? platformStack;
    try {
      await _platform.deleteICloudVaultAll();
    } catch (e, st) {
      platformError = e;
      platformStack = st;
    }
    final prefs = await SharedPreferences.getInstance();
    await clearPreferences(prefs);
    if (platformError != null) {
      Error.throwWithStackTrace(platformError, platformStack!);
    }
  }

  /// Restores the entire journal and full-size photos from the iCloud Drive
  /// vault onto this device, verifying every policy rule, path segment,
  /// SHA-256, and JPEG marker before mutating local state.
  Future<PortableBackupImportResult> restoreFromVault({
    required bool deviceLocked,
    required bool isSignedIn,
    String? currentUid,
    String? localDataOwnerUid,
    bool allowSignedInRestore = false,
  }) async {
    PortableBackupService.guardRestorePolicy(
      deviceLocked: deviceLocked,
      isSignedIn: isSignedIn,
      currentUid: currentUid,
      localDataOwnerUid: localDataOwnerUid,
      allowSignedInRestore: allowSignedInRestore,
    );

    final availability = await _platform.isICloudAvailable();
    if (!availability.available) {
      throw LocalBackupPlatformException(
        availability.reasonCode ?? 'icloud_disabled',
      );
    }

    final manifestBytes = await _platform.readICloudVaultFile(
      PortableBackupService.manifestFileName,
    );
    final journalBytes = await _platform.readICloudVaultFile(
      PortableBackupService.journalFileName,
    );
    if (manifestBytes == null || journalBytes == null) {
      throw const ArchiveIntegrityException(
        'No Potter Journal backup was found in iCloud Drive.',
        code: ArchiveIntegrityErrorCode.missingFile,
      );
    }

    final Map<String, dynamic> journal;
    try {
      journal = jsonDecode(utf8.decode(journalBytes)) as Map<String, dynamic>;
    } catch (e) {
      throw ArchiveIntegrityException(
        'iCloud backup metadata is unreadable: $e',
        code: ArchiveIntegrityErrorCode.missingMetadata,
      );
    }

    final photosList = (journal['photos'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final photoBytesByPath = <String, Uint8List>{};
    for (final photoJson in photosList) {
      final rawPath = photoJson['archivePath'] as String? ?? '';
      if (rawPath.isEmpty) continue;
      // Validate path BEFORE passing it to the native iCloud reader.
      final archivePath = PortableBackupService.validateArchivePath(rawPath);
      final bytes = await _platform.readICloudVaultFile(archivePath);
      if (bytes != null) {
        photoBytesByPath[archivePath] = bytes;
      }
    }

    return _portableBackup.restoreFromFiles(
      manifestBytes: manifestBytes,
      journalBytes: journalBytes,
      photoBytesByPath: photoBytesByPath,
      deviceLocked: deviceLocked,
      isSignedIn: isSignedIn,
      currentUid: currentUid,
      localDataOwnerUid: localDataOwnerUid,
      allowSignedInRestore: allowSignedInRestore,
    );
  }
}
