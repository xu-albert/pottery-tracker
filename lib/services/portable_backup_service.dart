import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as p;

import '../database/daos/photo_backup_dao.dart';
import '../database/database.dart';
import 'image_service.dart';
import 'photo_encryption_service.dart';
import 'photo_paths.dart';
import 'sync_trigger.dart';

/// Why a backup archive or iCloud vault restore was refused before touching
/// the database or photo files.
enum ArchiveRestoreRefusedReason {
  /// The device is locked read-only (foreign pottery or pending wipe).
  foreignLocked,

  /// The device is currently signed in to a cloud account (or carries a cloud
  /// owner stamp) and explicit confirmation was not granted, preventing a
  /// silent cross-account merge.
  signedInRequiresConfirmation,
}

/// Thrown when restoring an archive or vault would violate cross-account
/// isolation or device-lock invariants.
class ArchiveRestoreRefusedException implements Exception {
  const ArchiveRestoreRefusedException(this.reason);

  final ArchiveRestoreRefusedReason reason;

  @override
  String toString() => 'ArchiveRestoreRefusedException($reason)';
}

/// Thrown when an archive or vault fails format, path, JPEG, or SHA-256
/// integrity checks before any local state is mutated.
class ArchiveIntegrityException implements Exception {
  const ArchiveIntegrityException(this.message);

  final String message;

  @override
  String toString() => 'ArchiveIntegrityException: $message';
}

/// Summary of an exported Portable Backup Archive.
class PortableBackupExportResult {
  const PortableBackupExportResult({
    required this.archiveFile,
    required this.pieceCount,
    required this.photoCount,
    required this.skippedUnreadablePhotos,
    required this.exportedAt,
  });

  final File archiveFile;
  final int pieceCount;
  final int photoCount;
  final int skippedUnreadablePhotos;
  final DateTime exportedAt;
}

/// Summary of a restored Portable Backup Archive or iCloud Drive Vault.
class PortableBackupImportResult {
  const PortableBackupImportResult({
    required this.pieceCount,
    required this.photoCount,
    required this.clayCount,
    required this.glazeCount,
    required this.tagCount,
  });

  final int pieceCount;
  final int photoCount;
  final int clayCount;
  final int glazeCount;
  final int tagCount;
}

/// Serialized active journal payload shared by both Portable Backup Archives
/// (`.zip`) and the iOS iCloud Drive Vault directory.
class JournalBackupPayload {
  const JournalBackupPayload({
    required this.journalJsonBytes,
    required this.manifestJsonBytes,
    required this.photoBytesByPath,
    required this.photoSha256ById,
    required this.pieceCount,
    required this.photoCount,
    required this.skippedUnreadablePhotos,
    required this.exportedAt,
  });

  final Uint8List journalJsonBytes;
  final Uint8List manifestJsonBytes;

  /// Archive-relative path (`photos/<pieceId>/<photoId>.jpg`) -> sanitized
  /// plaintext JPEG bytes.
  final Map<String, Uint8List> photoBytesByPath;

  /// Photo ID -> lowercase hex SHA-256 of the sanitized full-size JPEG bytes.
  final Map<String, String> photoSha256ById;
  final int pieceCount;
  final int photoCount;
  final int skippedUnreadablePhotos;
  final DateTime exportedAt;
}

/// Exports and restores open `.zip` Portable Backup Archives for both local-only
/// and signed-in users on iOS and Android.
///
/// Open archive layout:
/// - `manifest.json` — schema version, counts, and SHA-256 checksums for every
///   file in the archive
/// - `journal_backup_v1.json` — active pieces, photos, clays, glazes, tags, and
///   junction links (trashed items are excluded)
/// - `photos/<pieceId>/<photoId>.jpg` — decrypted, sanitized 1500px full-size
///   JPEGs (never 300px thumbnails, never raw EXIF/GPS originals)
class PortableBackupService {
  static const int schemaVersion = 1;
  static const String manifestFileName = 'manifest.json';
  static const String journalFileName = 'journal_backup_v1.json';

  PortableBackupService({
    required AppDatabase db,
    required PhotoPaths photoPaths,
    required PhotoEncryptionService photoEncryption,
    CompressFunction? compress,
    SyncTrigger? syncTrigger,
    DateTime Function()? now,
  }) : _db = db,
       _photoPaths = photoPaths,
       _photoEncryption = photoEncryption,
       _compress = compress ?? FlutterImageCompress.compressWithList,
       _syncTrigger = syncTrigger,
       _now = now ?? DateTime.now;

  final AppDatabase _db;
  final PhotoPaths _photoPaths;
  final PhotoEncryptionService _photoEncryption;
  final CompressFunction _compress;
  final SyncTrigger? _syncTrigger;
  final DateTime Function() _now;

  /// Builds the deterministic, open-format journal snapshot and manifest from
  /// the active (non-trashed) local library.
  Future<JournalBackupPayload> buildPayload() async {
    final exportedAt = _now().toUtc();
    final trashedPieceIds = (await _db.select(_db.pieceTrash).get())
        .map((r) => r.pieceId)
        .toSet();
    final trashedPhotoIds = (await _db.select(_db.photoTrash).get())
        .map((r) => r.photoId)
        .toSet();

    final allClays = await _db.materialsDao.getAllClays();
    final allGlazes = await _db.materialsDao.getAllGlazes();
    final allTags = await _db.materialsDao.getAllTags();
    final allPieces = [
      for (final piece in await _db.select(_db.pieces).get())
        if (!trashedPieceIds.contains(piece.id)) piece,
    ];
    final activePieceIds = {for (final piece in allPieces) piece.id};

    final allPhotos = [
      for (final photo in await _db.select(_db.photos).get())
        if (!trashedPhotoIds.contains(photo.id) &&
            activePieceIds.contains(photo.pieceId))
          photo,
    ];

    final allPieceGlazes = [
      for (final link in await _db.select(_db.pieceGlazes).get())
        if (activePieceIds.contains(link.pieceId)) link,
    ];
    final allPieceTags = [
      for (final link in await _db.select(_db.pieceTags).get())
        if (activePieceIds.contains(link.pieceId)) link,
    ];

    final photoBytesByPath = <String, Uint8List>{};
    final photoSha256ById = <String, String>{};
    final exportedPhotosJson = <Map<String, Object?>>[];
    var skippedUnreadable = 0;

    for (final photo in allPhotos) {
      final file = _photoPaths.resolveMainFile(photo);
      if (!await file.exists()) {
        skippedUnreadable++;
        continue;
      }
      Uint8List plainBytes;
      try {
        plainBytes = _photoEncryption.decrypt(await file.readAsBytes());
      } catch (_) {
        skippedUnreadable++;
        continue;
      }
      if (!PhotoEncryptionService.isValidJpegBytes(plainBytes)) {
        skippedUnreadable++;
        continue;
      }
      final archivePath = PhotoPaths.relativeMainPath(photo.pieceId, photo.id);
      final digest = sha256.convert(plainBytes).toString();
      photoBytesByPath[archivePath] = plainBytes;
      photoSha256ById[photo.id] = digest;
      exportedPhotosJson.add({
        'id': photo.id,
        'pieceId': photo.pieceId,
        'sortOrder': photo.sortOrder,
        'dateTaken': photo.dateTaken.toUtc().toIso8601String(),
        'createdAt': photo.createdAt.toUtc().toIso8601String(),
        'archivePath': archivePath,
        'sha256': digest,
      });
    }

    final journalMap = <String, Object?>{
      'schemaVersion': schemaVersion,
      'exportedAt': exportedAt.toIso8601String(),
      'clays': [
        for (final c in allClays)
          {
            'id': c.id,
            'name': c.name,
            'sortOrder': c.sortOrder,
            'createdAt': c.createdAt.toUtc().toIso8601String(),
          },
      ],
      'glazes': [
        for (final g in allGlazes)
          {
            'id': g.id,
            'name': g.name,
            'sortOrder': g.sortOrder,
            'createdAt': g.createdAt.toUtc().toIso8601String(),
          },
      ],
      'tags': [
        for (final t in allTags)
          {
            'id': t.id,
            'name': t.name,
            'color': t.color,
            'sortOrder': t.sortOrder,
            'createdAt': t.createdAt.toUtc().toIso8601String(),
          },
      ],
      'pieces': [
        for (final piece in allPieces)
          {
            'id': piece.id,
            'title': piece.title,
            'stage': piece.stage,
            'clayType': piece.clayType,
            'glazes': piece.glazes,
            'tags': piece.tags,
            'notes': piece.notes,
            'coverPhotoId': piece.coverPhotoId,
            'isArchived': piece.isArchived,
            'displayDate': piece.displayDate?.toUtc().toIso8601String(),
            'createdAt': piece.createdAt.toUtc().toIso8601String(),
            'updatedAt': piece.updatedAt.toUtc().toIso8601String(),
          },
      ],
      'photos': exportedPhotosJson,
      'pieceGlazes': [
        for (final link in allPieceGlazes)
          {
            'id': link.id,
            'pieceId': link.pieceId,
            'glazeOptionId': link.glazeOptionId,
            'sortOrder': link.sortOrder,
          },
      ],
      'pieceTags': [
        for (final link in allPieceTags)
          {
            'id': link.id,
            'pieceId': link.pieceId,
            'tagOptionId': link.tagOptionId,
          },
      ],
    };

    final journalJsonBytes = Uint8List.fromList(
      utf8.encode(const JsonEncoder.withIndent('  ').convert(journalMap)),
    );
    final journalDigest = sha256.convert(journalJsonBytes).toString();

    final filesManifest = <String, Map<String, Object>>{
      journalFileName: {
        'sha256': journalDigest,
        'bytes': journalJsonBytes.length,
      },
      for (final entry in photoBytesByPath.entries)
        entry.key: {
          'sha256': sha256.convert(entry.value).toString(),
          'bytes': entry.value.length,
        },
    };

    final manifestMap = <String, Object?>{
      'schemaVersion': schemaVersion,
      'app': 'Potter Journal',
      'exportedAt': exportedAt.toIso8601String(),
      'pieceCount': allPieces.length,
      'photoCount': exportedPhotosJson.length,
      'clayCount': allClays.length,
      'glazeCount': allGlazes.length,
      'tagCount': allTags.length,
      'files': filesManifest,
    };

    final manifestJsonBytes = Uint8List.fromList(
      utf8.encode(const JsonEncoder.withIndent('  ').convert(manifestMap)),
    );

    return JournalBackupPayload(
      journalJsonBytes: journalJsonBytes,
      manifestJsonBytes: manifestJsonBytes,
      photoBytesByPath: photoBytesByPath,
      photoSha256ById: photoSha256ById,
      pieceCount: allPieces.length,
      photoCount: exportedPhotosJson.length,
      skippedUnreadablePhotos: skippedUnreadable,
      exportedAt: exportedAt,
    );
  }

  /// Exports the active journal into an open `.zip` file at [outputFile] using
  /// an atomic `.tmp` + rename write so a failed export never leaves a half-
  /// written archive behind.
  Future<PortableBackupExportResult> exportArchiveToFile(
    File outputFile,
  ) async {
    final payload = await buildPayload();
    final archive = Archive()
      ..addFile(
        ArchiveFile(
          manifestFileName,
          payload.manifestJsonBytes.length,
          payload.manifestJsonBytes,
        ),
      )
      ..addFile(
        ArchiveFile(
          journalFileName,
          payload.journalJsonBytes.length,
          payload.journalJsonBytes,
        ),
      );

    for (final entry in payload.photoBytesByPath.entries) {
      archive.addFile(ArchiveFile(entry.key, entry.value.length, entry.value));
    }

    final encoded = ZipEncoder().encode(archive);
    final zipBytes = Uint8List.fromList(encoded);

    await outputFile.parent.create(recursive: true);
    final tmpFile = File('${outputFile.path}.tmp');
    try {
      await tmpFile.writeAsBytes(zipBytes, flush: true);
      await tmpFile.rename(outputFile.path);
    } catch (_) {
      if (await tmpFile.exists()) {
        try {
          await tmpFile.delete();
        } catch (_) {}
      }
      rethrow;
    }

    return PortableBackupExportResult(
      archiveFile: outputFile,
      pieceCount: payload.pieceCount,
      photoCount: payload.photoCount,
      skippedUnreadablePhotos: payload.skippedUnreadablePhotos,
      exportedAt: payload.exportedAt,
    );
  }

  /// Restores an open `.zip` Portable Backup Archive from [archiveFile] into
  /// this device's SQLite database and encrypted `Documents/photos/` directory.
  ///
  /// Refuses restore on a foreign-locked device (`deviceLocked == true` or a
  /// foreign `localDataOwnerUid`), and refuses silent merge onto an already
  /// signed-in device unless [allowSignedInRestore] is explicitly true.
  /// Validates every SHA-256 checksum and JPEG SOI/EOI marker before mutating
  /// any database row or photo file.
  Future<PortableBackupImportResult> importArchiveFromFile(
    File archiveFile, {
    required bool deviceLocked,
    required bool isSignedIn,
    String? currentUid,
    String? localDataOwnerUid,
    bool allowSignedInRestore = false,
  }) async {
    _guardRestorePolicy(
      deviceLocked: deviceLocked,
      isSignedIn: isSignedIn,
      currentUid: currentUid,
      localDataOwnerUid: localDataOwnerUid,
      allowSignedInRestore: allowSignedInRestore,
    );

    if (!await archiveFile.exists()) {
      throw const ArchiveIntegrityException(
        'Backup archive file does not exist.',
      );
    }

    final Archive decoded;
    try {
      decoded = ZipDecoder().decodeBytes(await archiveFile.readAsBytes());
    } catch (e) {
      throw ArchiveIntegrityException('Could not open backup archive: $e');
    }

    final filesByPath = <String, Uint8List>{};
    for (final entry in decoded.files) {
      if (!entry.isFile) continue;
      final normalized = _validateArchivePath(entry.name);
      filesByPath[normalized] = Uint8List.fromList(entry.content as List<int>);
    }

    final manifestBytes = filesByPath[manifestFileName];
    final journalBytes = filesByPath[journalFileName];
    if (manifestBytes == null || journalBytes == null) {
      throw const ArchiveIntegrityException(
        'Backup archive is missing manifest.json or journal_backup_v1.json.',
      );
    }

    return restoreFromFiles(
      manifestBytes: manifestBytes,
      journalBytes: journalBytes,
      photoBytesByPath: {
        for (final entry in filesByPath.entries)
          if (entry.key.startsWith('photos/')) entry.key: entry.value,
      },
      deviceLocked: deviceLocked,
      isSignedIn: isSignedIn,
      currentUid: currentUid,
      localDataOwnerUid: localDataOwnerUid,
      allowSignedInRestore: allowSignedInRestore,
    );
  }

  /// Validates and restores a journal from decoded `manifest.json`,
  /// `journal_backup_v1.json`, and full-size JPEG bytes. Shared by both
  /// Portable Backup Archive import and iOS iCloud Drive Vault restore.
  Future<PortableBackupImportResult> restoreFromFiles({
    required Uint8List manifestBytes,
    required Uint8List journalBytes,
    required Map<String, Uint8List> photoBytesByPath,
    required bool deviceLocked,
    required bool isSignedIn,
    String? currentUid,
    String? localDataOwnerUid,
    bool allowSignedInRestore = false,
  }) async {
    _guardRestorePolicy(
      deviceLocked: deviceLocked,
      isSignedIn: isSignedIn,
      currentUid: currentUid,
      localDataOwnerUid: localDataOwnerUid,
      allowSignedInRestore: allowSignedInRestore,
    );

    final Map<String, dynamic> manifest;
    final Map<String, dynamic> journal;
    try {
      manifest = jsonDecode(utf8.decode(manifestBytes)) as Map<String, dynamic>;
      journal = jsonDecode(utf8.decode(journalBytes)) as Map<String, dynamic>;
    } catch (e) {
      throw ArchiveIntegrityException('Backup metadata is unreadable: $e');
    }

    final version = manifest['schemaVersion'];
    if (version != schemaVersion) {
      throw ArchiveIntegrityException('Unsupported backup version: $version');
    }

    final manifestFiles = manifest['files'];
    if (manifestFiles is! Map<String, dynamic>) {
      throw const ArchiveIntegrityException(
        'Backup manifest has no file list.',
      );
    }

    final expectedJournalEntry = manifestFiles[journalFileName];
    if (expectedJournalEntry is! Map<String, dynamic>) {
      throw const ArchiveIntegrityException(
        'Backup manifest is missing journal_backup_v1.json checksum.',
      );
    }
    final actualJournalSha = sha256.convert(journalBytes).toString();
    if (actualJournalSha != expectedJournalEntry['sha256']) {
      throw const ArchiveIntegrityException(
        'Backup journal checksum mismatch.',
      );
    }

    final photosList = (journal['photos'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();

    // Verify every referenced photo's path, checksum, and JPEG markers BEFORE
    // mutating any local photo files or database rows.
    final verifiedPhotos =
        <
          ({
            Map<String, dynamic> json,
            String archivePath,
            Uint8List plainBytes,
            String sha256Hex,
          })
        >[];

    for (final photoJson in photosList) {
      final archivePath = _validateArchivePath(
        photoJson['archivePath'] as String? ?? '',
      );
      if (!archivePath.startsWith('photos/')) {
        throw ArchiveIntegrityException('Invalid photo path: $archivePath');
      }
      final plainBytes = photoBytesByPath[archivePath];
      if (plainBytes == null) {
        throw ArchiveIntegrityException(
          'Missing photo in backup: $archivePath',
        );
      }
      final manifestEntry = manifestFiles[archivePath];
      final expectedSha =
          (manifestEntry is Map<String, dynamic>
              ? manifestEntry['sha256'] as String?
              : null) ??
          (photoJson['sha256'] as String?);
      if (expectedSha == null || expectedSha.isEmpty) {
        throw ArchiveIntegrityException('Missing checksum for $archivePath');
      }
      final actualSha = sha256.convert(plainBytes).toString();
      if (actualSha != expectedSha) {
        throw ArchiveIntegrityException('Checksum mismatch for $archivePath');
      }
      if (!PhotoEncryptionService.isValidJpegBytes(plainBytes)) {
        throw ArchiveIntegrityException('Corrupt JPEG data in $archivePath');
      }
      verifiedPhotos.add((
        json: photoJson,
        archivePath: archivePath,
        plainBytes: plainBytes,
        sha256Hex: actualSha,
      ));
    }

    final docsPath = _photoPaths.documentsPath;
    if (docsPath == null) {
      throw const ArchiveIntegrityException(
        'Local documents directory is unavailable.',
      );
    }

    // Write re-encrypted full-size JPEGs and regenerated encrypted thumbnails
    // atomically via .tmp + rename before committing the DB transaction.
    final writtenFiles = <File>[];
    final restoredPhotoPaths = <String, ({String main, String thumb})>{};
    try {
      for (final item in verifiedPhotos) {
        final photoId = item.json['id'] as String;
        final pieceId = item.json['pieceId'] as String;
        final relMain = PhotoPaths.relativeMainPath(pieceId, photoId);
        final relThumb = PhotoPaths.relativeThumbnailPath(pieceId, photoId);

        final mainFile = File(p.joinAll([docsPath, ...relMain.split('/')]));
        final thumbFile = File(p.joinAll([docsPath, ...relThumb.split('/')]));
        await mainFile.parent.create(recursive: true);

        final encryptedMain = _photoEncryption.encrypt(item.plainBytes);
        await _writeAtomically(mainFile, encryptedMain);
        writtenFiles.add(mainFile);

        final thumbPlain = await _generateThumbnail(item.plainBytes);
        final encryptedThumb = _photoEncryption.encrypt(thumbPlain);
        await _writeAtomically(thumbFile, encryptedThumb);
        writtenFiles.add(thumbFile);

        restoredPhotoPaths[photoId] = (main: relMain, thumb: relThumb);
      }

      final clays = (journal['clays'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>();
      final glazes = (journal['glazes'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>();
      final tags = (journal['tags'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>();
      final pieces = (journal['pieces'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>();
      final pieceGlazes = (journal['pieceGlazes'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>();
      final pieceTags = (journal['pieceTags'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>();

      await _db.transaction(() async {
        for (final c in clays) {
          await _db
              .into(_db.clayOptions)
              .insertOnConflictUpdate(
                ClayOptionsCompanion.insert(
                  id: c['id'] as String,
                  name: c['name'] as String,
                  sortOrder: Value((c['sortOrder'] as num?)?.toInt() ?? 0),
                  createdAt: DateTime.parse(c['createdAt'] as String),
                ),
              );
        }
        for (final g in glazes) {
          await _db
              .into(_db.glazeOptions)
              .insertOnConflictUpdate(
                GlazeOptionsCompanion.insert(
                  id: g['id'] as String,
                  name: g['name'] as String,
                  sortOrder: Value((g['sortOrder'] as num?)?.toInt() ?? 0),
                  createdAt: DateTime.parse(g['createdAt'] as String),
                ),
              );
        }
        for (final t in tags) {
          await _db
              .into(_db.tagOptions)
              .insertOnConflictUpdate(
                TagOptionsCompanion.insert(
                  id: t['id'] as String,
                  name: t['name'] as String,
                  color: Value(t['color'] as String?),
                  sortOrder: Value((t['sortOrder'] as num?)?.toInt() ?? 0),
                  createdAt: DateTime.parse(t['createdAt'] as String),
                ),
              );
        }
        for (final piece in pieces) {
          await _db
              .into(_db.pieces)
              .insertOnConflictUpdate(
                PiecesCompanion.insert(
                  id: piece['id'] as String,
                  title: Value(piece['title'] as String?),
                  stage: Value(piece['stage'] as String? ?? 'throwing'),
                  clayType: Value(piece['clayType'] as String?),
                  glazes: Value(piece['glazes'] as String?),
                  tags: Value(piece['tags'] as String?),
                  notes: Value(piece['notes'] as String?),
                  coverPhotoId: Value(piece['coverPhotoId'] as String?),
                  isArchived: Value(piece['isArchived'] == true),
                  displayDate: Value(
                    piece['displayDate'] != null
                        ? DateTime.parse(piece['displayDate'] as String)
                        : null,
                  ),
                  createdAt: DateTime.parse(piece['createdAt'] as String),
                  updatedAt: DateTime.parse(piece['updatedAt'] as String),
                ),
              );
        }
        for (final item in verifiedPhotos) {
          final photo = item.json;
          final photoId = photo['id'] as String;
          final paths = restoredPhotoPaths[photoId]!;
          await _db
              .into(_db.photos)
              .insertOnConflictUpdate(
                PhotosCompanion.insert(
                  id: photoId,
                  pieceId: photo['pieceId'] as String,
                  localPath: paths.main,
                  thumbnailPath: Value(paths.thumb),
                  cloudUrl: const Value(null),
                  sortOrder: Value((photo['sortOrder'] as num?)?.toInt() ?? 0),
                  dateTaken: DateTime.parse(photo['dateTaken'] as String),
                  createdAt: DateTime.parse(photo['createdAt'] as String),
                ),
              );
          await _db.photoBackupDao.upsertState(
            PhotoBackupStatesCompanion.insert(
              photoId: photoId,
              contentSha256: Value(item.sha256Hex),
              state: const Value(PhotoBackupStatus.pending),
            ),
          );
        }
        for (final link in pieceGlazes) {
          await _db
              .into(_db.pieceGlazes)
              .insertOnConflictUpdate(
                PieceGlazesCompanion.insert(
                  id: link['id'] as String,
                  pieceId: link['pieceId'] as String,
                  glazeOptionId: link['glazeOptionId'] as String,
                  sortOrder: Value((link['sortOrder'] as num?)?.toInt() ?? 0),
                ),
              );
        }
        for (final link in pieceTags) {
          await _db
              .into(_db.pieceTags)
              .insertOnConflictUpdate(
                PieceTagsCompanion.insert(
                  id: link['id'] as String,
                  pieceId: link['pieceId'] as String,
                  tagOptionId: link['tagOptionId'] as String,
                ),
              );
        }
      });

      // If explicitly restored into a signed-in account, enqueue every
      // restored entity through SyncTrigger so cloud sync uploads it.
      final trigger = _syncTrigger;
      if (isSignedIn && trigger != null) {
        for (final c in clays) {
          await trigger.afterClayWrite(c['id'] as String);
        }
        for (final g in glazes) {
          await trigger.afterGlazeWrite(g['id'] as String);
        }
        for (final t in tags) {
          await trigger.afterTagWrite(t['id'] as String);
        }
        for (final piece in pieces) {
          final id = piece['id'] as String;
          await trigger.afterPieceWrite(id);
          await trigger.afterPieceGlazesWrite(id);
          await trigger.afterPieceTagsWrite(id);
        }
        for (final item in verifiedPhotos) {
          await trigger.afterPhotoWrite(
            item.json['id'] as String,
            includeFile: true,
          );
        }
      }

      return PortableBackupImportResult(
        pieceCount: pieces.length,
        photoCount: verifiedPhotos.length,
        clayCount: clays.length,
        glazeCount: glazes.length,
        tagCount: tags.length,
      );
    } catch (_) {
      for (final file in writtenFiles) {
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  static void _guardRestorePolicy({
    required bool deviceLocked,
    required bool isSignedIn,
    String? currentUid,
    String? localDataOwnerUid,
    required bool allowSignedInRestore,
  }) {
    final foreignOwner =
        localDataOwnerUid != null &&
        (currentUid == null || currentUid != localDataOwnerUid);
    if (deviceLocked || foreignOwner) {
      throw const ArchiveRestoreRefusedException(
        ArchiveRestoreRefusedReason.foreignLocked,
      );
    }
    if ((isSignedIn || localDataOwnerUid != null) && !allowSignedInRestore) {
      throw const ArchiveRestoreRefusedException(
        ArchiveRestoreRefusedReason.signedInRequiresConfirmation,
      );
    }
  }

  static String _validateArchivePath(String rawPath) {
    final normalized = rawPath.replaceAll('\\', '/');
    if (normalized.isEmpty ||
        normalized.startsWith('/') ||
        normalized.contains('..') ||
        normalized.contains('\x00')) {
      throw ArchiveIntegrityException('Unsafe path in backup: $rawPath');
    }
    return normalized;
  }

  Future<Uint8List> _generateThumbnail(Uint8List fullSizeJpeg) async {
    try {
      final compressed = await _compress(
        fullSizeJpeg,
        quality: 60,
        minWidth: 300,
        minHeight: 300,
      );
      if (compressed.isNotEmpty &&
          PhotoEncryptionService.isValidJpegBytes(compressed)) {
        return compressed;
      }
    } catch (_) {}
    // Fallback to the validated full-size JPEG if the native encoder is
    // unavailable (e.g. headless test runner) so thumbnails remain valid JPEGs.
    return fullSizeJpeg;
  }

  static Future<void> _writeAtomically(File target, Uint8List bytes) async {
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(target.path);
  }
}
