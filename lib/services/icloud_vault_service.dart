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
    this.errorCode,
    this.verifiedAt,
  });

  final bool succeeded;
  final int backedUpPhotos;
  final int totalPhotos;

  /// One of `icloud_disabled`, `quota_exceeded`, `offline_waiting`,
  /// `io_error`, `unsupported_platform`, or `null` on success.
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
  /// `SyncService.deleteLocalData` so a leaving user's choice never leaks into
  /// the next account or session.
  static Future<void> clearPreferences(SharedPreferences prefs) async {
    await prefs.remove(localBackupChoiceKey);
    await prefs.remove(localBackupLastSyncedAtKey);
    await prefs.remove(localBackupLastErrorKey);
  }

  /// Backfills all existing active photos and journal metadata into the iCloud
  /// Drive vault, skipping photos already verified with a matching SHA-256.
  ///
  /// Never runs for signed-in accounts or foreign-locked devices.
  Future<ICloudVaultSyncResult> syncVault({
    required bool isSignedIn,
    required bool deviceLocked,
    String? localDataOwnerUid,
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

    final payload = await _portableBackup.buildPayload();
    final existingStates = {
      for (final row in await _db.photoBackupDao.getAllStates())
        row.photoId: row,
    };

    // Read remote manifest if present so unchanged photos are not re-written.
    Map<String, String> remoteShaByPath = const {};
    try {
      final rawManifest = await _platform.readICloudVaultFile(
        PortableBackupService.manifestFileName,
      );
      if (rawManifest != null) {
        final decoded =
            jsonDecode(utf8.decode(rawManifest)) as Map<String, dynamic>;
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

    final now = _now();
    var backedUp = 0;
    String? firstError;

    // Upload each active photo that is missing or has a different SHA-256.
    final activePhotos = await _db.photosDao.getAllPhotos();
    for (final photo in activePhotos) {
      final relPath = PhotoPaths.relativeMainPath(photo.pieceId, photo.id);
      final plainBytes = payload.photoBytesByPath[relPath];
      final expectedSha = payload.photoSha256ById[photo.id];
      final existing = existingStates[photo.id];

      if (plainBytes == null || expectedSha == null) {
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

    if (firstError != null) {
      await prefs.setString(localBackupLastErrorKey, firstError);
      return ICloudVaultSyncResult(
        succeeded: false,
        backedUpPhotos: backedUp,
        totalPhotos: activePhotos.length,
        errorCode: firstError,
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
      verifiedAt: now,
    );
  }

  /// Removes a permanently deleted photo from the iCloud Drive vault and
  /// refreshes `journal_backup_v1.json` + `manifest.json` when iCloud vault is
  /// opted in for a local-only user.
  Future<void> onPermanentPhotoDeleted({
    required String pieceId,
    required String photoId,
    required bool isSignedIn,
    required bool deviceLocked,
    String? localDataOwnerUid,
  }) async {
    if (isSignedIn || deviceLocked || localDataOwnerUid != null) return;
    final choice = await readChoice();
    if (choice != LocalBackupChoice.icloudVault) return;
    final relPath = PhotoPaths.relativeMainPath(pieceId, photoId);
    try {
      await _platform.deleteICloudVaultFile(relPath);
    } catch (_) {}
    await syncVault(
      isSignedIn: isSignedIn,
      deviceLocked: deviceLocked,
      localDataOwnerUid: localDataOwnerUid,
    );
  }

  /// Immediately purges the entire iCloud Drive vault directory (called on
  /// Delete All Data for local-only users).
  Future<void> deleteAllVaultData() async {
    try {
      await _platform.deleteICloudVaultAll();
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await clearPreferences(prefs);
  }

  /// Checks whether a valid `manifest.json` exists in the iCloud Drive vault.
  Future<bool> hasVaultBackup() async {
    final availability = await _platform.isICloudAvailable();
    if (!availability.available) return false;
    try {
      final manifest = await _platform.readICloudVaultFile(
        PortableBackupService.manifestFileName,
      );
      return manifest != null && manifest.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Restores the entire journal and full-size photos from the iCloud Drive
  /// vault onto this device, verifying every SHA-256 and JPEG marker before
  /// mutating local state.
  Future<PortableBackupImportResult> restoreFromVault({
    required bool deviceLocked,
    required bool isSignedIn,
    String? currentUid,
    String? localDataOwnerUid,
    bool allowSignedInRestore = false,
  }) async {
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
      );
    }

    final Map<String, dynamic> journal;
    try {
      journal = jsonDecode(utf8.decode(journalBytes)) as Map<String, dynamic>;
    } catch (e) {
      throw ArchiveIntegrityException(
        'iCloud backup metadata is unreadable: $e',
      );
    }

    final photosList = (journal['photos'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final photoBytesByPath = <String, Uint8List>{};
    for (final photoJson in photosList) {
      final archivePath = photoJson['archivePath'] as String? ?? '';
      if (archivePath.isEmpty) continue;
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
