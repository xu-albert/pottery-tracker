import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage_mocks/firebase_storage_mocks.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pottery_tracker/database/daos/photo_backup_dao.dart';
import 'package:pottery_tracker/database/database.dart';
import 'package:pottery_tracker/database/local_database_bootstrap.dart';
import 'package:pottery_tracker/database/transfer_key_backup.dart';
import 'package:pottery_tracker/providers/auth_provider.dart';
import 'package:pottery_tracker/providers/database_provider.dart';
import 'package:pottery_tracker/providers/local_backup_provider.dart';
import 'package:pottery_tracker/providers/photo_encryption_provider.dart';
import 'package:pottery_tracker/providers/photo_paths_provider.dart';
import 'package:pottery_tracker/providers/piece_writer_provider.dart';
import 'package:pottery_tracker/providers/sync_provider.dart';
import 'package:pottery_tracker/services/encryption_key_service.dart';
import 'package:pottery_tracker/services/icloud_vault_service.dart';
import 'package:pottery_tracker/services/local_backup_channel.dart';
import 'package:pottery_tracker/services/orphan_photo_sweeper.dart';
import 'package:pottery_tracker/services/photo_encryption_service.dart';
import 'package:pottery_tracker/services/photo_health_service.dart';
import 'package:pottery_tracker/services/photo_paths.dart';
import 'package:pottery_tracker/services/portable_backup_service.dart';
import 'package:pottery_tracker/services/sync_queue.dart';
import 'package:pottery_tracker/services/sync_service.dart';
import 'package:pottery_tracker/services/sync_trigger.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_secure_storage.dart';
import '../helpers/fake_sqlcipher.dart';

/// Builds a deterministic valid JPEG (> 100 bytes, SOI 0xFF 0xD8 ... EOI 0xFF 0xD9).
Uint8List _makeValidJpeg(int seed, {int payloadBytes = 256}) {
  final out = Uint8List(payloadBytes + 4);
  out[0] = 0xFF;
  out[1] = 0xD8;
  for (var i = 0; i < payloadBytes; i++) {
    out[i + 2] = (seed + i * 31) & 0x7F;
  }
  out[payloadBytes + 2] = 0xFF;
  out[payloadBytes + 3] = 0xD9;
  return out;
}

/// Real filesystem-backed [LocalBackupPlatform] stand-in for an iCloud Drive
/// container, with scriptable availability and write errors.
class _FilesystemLocalBackupPlatform implements LocalBackupPlatform {
  _FilesystemLocalBackupPlatform(this.vaultRoot);

  final Directory vaultRoot;
  ICloudAvailability availability = const ICloudAvailability(available: true);
  String? nextWriteErrorCode;
  String? nextDeleteAllErrorCode;
  int writeCount = 0;
  int deleteAllCount = 0;

  @override
  Future<String?> exportArchiveToPicker({
    required String tempZipPath,
    required String suggestedFileName,
  }) async => suggestedFileName;

  @override
  Future<String?> pickArchiveToImport() async => null;

  @override
  Future<ICloudAvailability> isICloudAvailable() async => availability;

  @override
  Future<void> writeICloudVaultFile(
    String relativePath,
    Uint8List bytes,
  ) async {
    if (nextWriteErrorCode != null) {
      throw LocalBackupPlatformException(nextWriteErrorCode!);
    }
    writeCount++;
    final target = File(
      p.joinAll([vaultRoot.path, ...relativePath.split('/')]),
    );
    await target.parent.create(recursive: true);
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(target.path);
  }

  @override
  Future<Uint8List?> readICloudVaultFile(String relativePath) async {
    final target = File(
      p.joinAll([vaultRoot.path, ...relativePath.split('/')]),
    );
    if (!await target.exists()) return null;
    return target.readAsBytes();
  }

  @override
  Future<List<String>> listICloudVaultFiles() async {
    if (!await vaultRoot.exists()) return const [];
    final results = <String>[];
    await for (final entity in vaultRoot.list(recursive: true)) {
      if (entity is File) {
        results.add(
          p.relative(entity.path, from: vaultRoot.path).replaceAll('\\', '/'),
        );
      }
    }
    return results;
  }

  @override
  Future<void> deleteICloudVaultFile(String relativePath) async {
    final target = File(
      p.joinAll([vaultRoot.path, ...relativePath.split('/')]),
    );
    if (await target.exists()) await target.delete();
  }

  @override
  Future<void> deleteICloudVaultAll() async {
    deleteAllCount++;
    if (nextDeleteAllErrorCode != null) {
      throw LocalBackupPlatformException(nextDeleteAllErrorCode!);
    }
    if (await vaultRoot.exists()) await vaultRoot.delete(recursive: true);
  }
}

Future<void> _seedSampleLibrary({
  required AppDatabase db,
  required Directory docsDir,
  required PhotoEncryptionService encryption,
  required Uint8List photo1Bytes,
  required Uint8List photo2Bytes,
}) async {
  final createdAt = DateTime.utc(2026, 6, 10, 12, 0);
  final updatedAt = DateTime.utc(2026, 6, 12, 15, 30);
  final displayDate = DateTime.utc(2026, 6, 11, 9, 0);
  final photo1Taken = DateTime.utc(2026, 6, 10, 12, 5);
  final photo2Taken = DateTime.utc(2026, 6, 11, 14, 20);

  await db
      .into(db.clayOptions)
      .insert(
        ClayOptionsCompanion.insert(
          id: 'clay-1',
          name: 'B-Mix',
          sortOrder: const Value(0),
          createdAt: createdAt,
        ),
      );
  await db
      .into(db.glazeOptions)
      .insert(
        GlazeOptionsCompanion.insert(
          id: 'glaze-1',
          name: 'Celadon',
          sortOrder: const Value(0),
          createdAt: createdAt,
        ),
      );
  await db
      .into(db.tagOptions)
      .insert(
        TagOptionsCompanion.insert(
          id: 'tag-1',
          name: 'mug',
          color: const Value('#C47D52'),
          sortOrder: const Value(0),
          createdAt: createdAt,
        ),
      );

  await db
      .into(db.pieces)
      .insert(
        PiecesCompanion.insert(
          id: 'piece-1',
          title: const Value('Morning Mug'),
          stage: const Value('glazed'),
          clayType: const Value('B-Mix'),
          glazes: const Value('Celadon'),
          tags: const Value('mug'),
          notes: const Value('Cone 6 reduction test'),
          coverPhotoId: const Value('photo-2'),
          isArchived: const Value(false),
          displayDate: Value(displayDate),
          createdAt: createdAt,
          updatedAt: updatedAt,
        ),
      );
  await db
      .into(db.pieceGlazes)
      .insert(
        PieceGlazesCompanion.insert(
          id: 'pg-1',
          pieceId: 'piece-1',
          glazeOptionId: 'glaze-1',
          sortOrder: const Value(0),
        ),
      );
  await db
      .into(db.pieceTags)
      .insert(
        PieceTagsCompanion.insert(
          id: 'pt-1',
          pieceId: 'piece-1',
          tagOptionId: 'tag-1',
        ),
      );

  Future<void> writePhotoRow({
    required String pieceId,
    required String photoId,
    required Uint8List plainBytes,
    required int sortOrder,
    required DateTime dateTaken,
  }) async {
    final relMain = PhotoPaths.relativeMainPath(pieceId, photoId);
    final relThumb = PhotoPaths.relativeThumbnailPath(pieceId, photoId);
    final mainFile = File(p.joinAll([docsDir.path, ...relMain.split('/')]));
    final thumbFile = File(p.joinAll([docsDir.path, ...relThumb.split('/')]));
    await mainFile.parent.create(recursive: true);
    await mainFile.writeAsBytes(encryption.encrypt(plainBytes), flush: true);
    // Distinct smaller thumbnail bytes to prove restore preserves full-size.
    await thumbFile.writeAsBytes(
      encryption.encrypt(_makeValidJpeg(99, payloadBytes: 120)),
      flush: true,
    );
    await db
        .into(db.photos)
        .insert(
          PhotosCompanion.insert(
            id: photoId,
            pieceId: pieceId,
            localPath: relMain,
            thumbnailPath: Value(relThumb),
            sortOrder: Value(sortOrder),
            dateTaken: dateTaken,
            createdAt: createdAt,
          ),
        );
  }

  await writePhotoRow(
    pieceId: 'piece-1',
    photoId: 'photo-1',
    plainBytes: photo1Bytes,
    sortOrder: 0,
    dateTaken: photo1Taken,
  );
  await writePhotoRow(
    pieceId: 'piece-1',
    photoId: 'photo-2',
    plainBytes: photo2Bytes,
    sortOrder: 1,
    dateTaken: photo2Taken,
  );

  // Add a trashed piece + photo that must NOT be exported into the active
  // backup archive or iCloud vault.
  await db
      .into(db.pieces)
      .insert(
        PiecesCompanion.insert(
          id: 'piece-trashed',
          title: const Value('Broken Bowl'),
          createdAt: createdAt,
          updatedAt: updatedAt,
        ),
      );
  await writePhotoRow(
    pieceId: 'piece-trashed',
    photoId: 'photo-trashed',
    plainBytes: _makeValidJpeg(77),
    sortOrder: 0,
    dateTaken: createdAt,
  );
  await db.trashDao.trashPiece('piece-trashed', trashedAt: updatedAt);
  await db.trashDao.trashPhoto(
    'photo-trashed',
    'piece-trashed',
    trashedAt: updatedAt,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

  late Directory tempRoot;
  late Directory docsDirA;
  late Directory docsDirB;
  late Directory vaultDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempRoot = await Directory.systemTemp.createTemp('pt_local_backup_test_');
    docsDirA = await Directory(p.join(tempRoot.path, 'device_a')).create();
    docsDirB = await Directory(p.join(tempRoot.path, 'device_b')).create();
    vaultDir = await Directory(p.join(tempRoot.path, 'icloud_vault')).create();
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test(
    'POT-28 Part 2: Portable Backup Archive restores full-size JPEG SHA-256 and all journal links onto wiped Device B with a fresh encryption key',
    () async {
      final dbA = AppDatabase.forTesting(NativeDatabase.memory());
      final dbB = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(() async {
        await dbA.close();
        await dbB.close();
      });

      final encA = PhotoEncryptionService(masterKey: 'device-a-master-key-111');
      final encB = PhotoEncryptionService(masterKey: 'device-b-master-key-222');
      final photo1Bytes = _makeValidJpeg(11, payloadBytes: 420);
      final photo2Bytes = _makeValidJpeg(22, payloadBytes: 512);
      final sha1Expected = sha256.convert(photo1Bytes).toString();
      final sha2Expected = sha256.convert(photo2Bytes).toString();

      await _seedSampleLibrary(
        db: dbA,
        docsDir: docsDirA,
        encryption: encA,
        photo1Bytes: photo1Bytes,
        photo2Bytes: photo2Bytes,
      );

      final exporterA = PortableBackupService(
        db: dbA,
        photoPaths: PhotoPaths(docsDirA.path),
        photoEncryption: encA,
        compress:
            (input, {quality = 60, minWidth = 300, minHeight = 300}) async =>
                _makeValidJpeg(55, payloadBytes: 110),
      );
      final archiveFile = File(p.join(tempRoot.path, 'export.zip'));
      final exportResult = await exporterA.exportArchiveToFile(archiveFile);

      expect(exportResult.pieceCount, 1);
      expect(exportResult.photoCount, 2);
      expect(exportResult.skippedUnreadablePhotos, 0);
      expect(await archiveFile.exists(), isTrue);
      expect(await File('${archiveFile.path}.tmp').exists(), isFalse);

      // Verify Device B starts empty and restores with its own fresh key.
      final importerB = PortableBackupService(
        db: dbB,
        photoPaths: PhotoPaths(docsDirB.path),
        photoEncryption: encB,
        compress:
            (input, {quality = 60, minWidth = 300, minHeight = 300}) async =>
                _makeValidJpeg(66, payloadBytes: 110),
      );
      final importResult = await importerB.importArchiveFromFile(
        archiveFile,
        deviceLocked: false,
        isSignedIn: false,
      );

      expect(importResult.pieceCount, 1);
      expect(importResult.photoCount, 2);
      expect(importResult.clayCount, 1);
      expect(importResult.glazeCount, 1);
      expect(importResult.tagCount, 1);

      final piecesB = await dbB.select(dbB.pieces).get();
      expect(piecesB.map((e) => e.id), ['piece-1']);
      final pieceB = piecesB.single;
      expect(pieceB.title, 'Morning Mug');
      expect(pieceB.clayType, 'B-Mix');
      expect(pieceB.glazes, 'Celadon');
      expect(pieceB.tags, 'mug');
      expect(pieceB.coverPhotoId, 'photo-2');
      expect(pieceB.displayDate?.toUtc(), DateTime.utc(2026, 6, 11, 9, 0));

      final photosB = await dbB.photosDao.getPhotosForPiece('piece-1');
      expect(photosB.map((e) => e.id), ['photo-2', 'photo-1']);
      expect(photosB.first.sortOrder, 1);
      expect(
        photosB.first.dateTaken.toUtc(),
        DateTime.utc(2026, 6, 11, 14, 20),
      );
      expect(photosB.last.sortOrder, 0);
      expect(photosB.last.dateTaken.toUtc(), DateTime.utc(2026, 6, 10, 12, 5));

      // Verify full-size JPEGs decrypt under Device B's fresh key to exact
      // SHA-256 (and fail to decrypt under Device A's key), and thumbnails are
      // regenerated and readable under Device B's key.
      final pathsB = PhotoPaths(docsDirB.path);
      for (final entry in [
        (photosB.last, sha1Expected),
        (photosB.first, sha2Expected),
      ]) {
        final mainFile = pathsB.resolveMainFile(entry.$1);
        final rawOnDisk = await mainFile.readAsBytes();
        expect(
          () => encA.decrypt(rawOnDisk),
          throwsA(isA<PhotoDecryptionException>()),
        );
        final plainB = encB.decrypt(rawOnDisk);
        expect(sha256.convert(plainB).toString(), entry.$2);

        final thumbFile = pathsB.resolveThumbnailFile(entry.$1)!;
        expect(await thumbFile.exists(), isTrue);
        expect(encB.canReadFileSync(thumbFile), isTrue);
      }

      // Verify junction links and tag color survived.
      final glazesB = await dbB.select(dbB.pieceGlazes).get();
      final tagsB = await dbB.select(dbB.pieceTags).get();
      final tagOptB = (await dbB.materialsDao.getAllTags()).single;
      expect(glazesB.single.glazeOptionId, 'glaze-1');
      expect(tagsB.single.tagOptionId, 'tag-1');
      expect(tagOptB.color, '#C47D52');
    },
  );

  test(
    'POT-28 Part 2: Portable Backup Archive rejects tampered SHA-256 and path traversal before mutating Device B',
    () async {
      final dbA = AppDatabase.forTesting(NativeDatabase.memory());
      final dbB = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(() async {
        await dbA.close();
        await dbB.close();
      });

      final encA = PhotoEncryptionService(masterKey: 'key-a');
      final encB = PhotoEncryptionService(masterKey: 'key-b');
      await _seedSampleLibrary(
        db: dbA,
        docsDir: docsDirA,
        encryption: encA,
        photo1Bytes: _makeValidJpeg(1),
        photo2Bytes: _makeValidJpeg(2),
      );

      final exporter = PortableBackupService(
        db: dbA,
        photoPaths: PhotoPaths(docsDirA.path),
        photoEncryption: encA,
      );
      final validZip = File(p.join(tempRoot.path, 'valid.zip'));
      await exporter.exportArchiveToFile(validZip);

      // Tamper with one photo byte inside the zip.
      final decoded = ZipDecoder().decodeBytes(await validZip.readAsBytes());
      final tamperedArchive = Archive();
      for (final file in decoded.files) {
        final bytes = Uint8List.fromList(file.content as List<int>);
        if (file.name.endsWith('photo-1.jpg')) {
          bytes[10] ^= 0xFF;
        }
        tamperedArchive.addFile(ArchiveFile(file.name, bytes.length, bytes));
      }
      final tamperedZip = File(p.join(tempRoot.path, 'tampered.zip'));
      await tamperedZip.writeAsBytes(ZipEncoder().encode(tamperedArchive));

      final importerB = PortableBackupService(
        db: dbB,
        photoPaths: PhotoPaths(docsDirB.path),
        photoEncryption: encB,
      );
      await expectLater(
        importerB.importArchiveFromFile(
          tamperedZip,
          deviceLocked: false,
          isSignedIn: false,
        ),
        throwsA(isA<ArchiveIntegrityException>()),
      );
      expect(await dbB.select(dbB.pieces).get(), isEmpty);

      // Path traversal zip entry is rejected.
      final traversalArchive = Archive()
        ..addFile(ArchiveFile('../escape.txt', 4, [1, 2, 3, 4]));
      final traversalZip = File(p.join(tempRoot.path, 'traversal.zip'));
      await traversalZip.writeAsBytes(ZipEncoder().encode(traversalArchive));
      await expectLater(
        importerB.importArchiveFromFile(
          traversalZip,
          deviceLocked: false,
          isSignedIn: false,
        ),
        throwsA(isA<ArchiveIntegrityException>()),
      );

      // Unsafe pieceId/photoId traversal and archivePath mismatch inside
      // journal_backup_v1.json are rejected with unsafePath before disk writes.
      final validBytes = _makeValidJpeg(9);
      final validSha = sha256.convert(validBytes).toString();
      final badIdJournal = utf8.encode(
        jsonEncode({
          'schemaVersion': 1,
          'exportedAt': DateTime.utc(2026, 6, 1).toIso8601String(),
          'clays': [],
          'glazes': [],
          'tags': [],
          'pieces': [],
          'photos': [
            {
              'id': '../escape',
              'pieceId': 'piece-1',
              'sortOrder': 0,
              'dateTaken': DateTime.utc(2026, 6, 1).toIso8601String(),
              'createdAt': DateTime.utc(2026, 6, 1).toIso8601String(),
              'archivePath': 'photos/piece-1/ok.jpg',
              'sha256': validSha,
            },
          ],
          'pieceGlazes': [],
          'pieceTags': [],
        }),
      );
      final badIdManifest = utf8.encode(
        jsonEncode({
          'schemaVersion': 1,
          'files': {
            'journal_backup_v1.json': {
              'sha256': sha256.convert(badIdJournal).toString(),
              'bytes': badIdJournal.length,
            },
            'photos/piece-1/ok.jpg': {
              'sha256': validSha,
              'bytes': validBytes.length,
            },
          },
        }),
      );
      await expectLater(
        importerB.restoreFromFiles(
          manifestBytes: Uint8List.fromList(badIdManifest),
          journalBytes: Uint8List.fromList(badIdJournal),
          photoBytesByPath: {'photos/piece-1/ok.jpg': validBytes},
          deviceLocked: false,
          isSignedIn: false,
        ),
        throwsA(
          isA<ArchiveIntegrityException>().having(
            (e) => e.code,
            'code',
            ArchiveIntegrityErrorCode.unsafePath,
          ),
        ),
      );

      final mismatchJournal = utf8.encode(
        jsonEncode({
          'schemaVersion': 1,
          'exportedAt': DateTime.utc(2026, 6, 1).toIso8601String(),
          'clays': [],
          'glazes': [],
          'tags': [],
          'pieces': [],
          'photos': [
            {
              'id': 'photo-1',
              'pieceId': 'piece-1',
              'sortOrder': 0,
              'dateTaken': DateTime.utc(2026, 6, 1).toIso8601String(),
              'createdAt': DateTime.utc(2026, 6, 1).toIso8601String(),
              'archivePath': 'photos/other-piece/photo-1.jpg',
              'sha256': validSha,
            },
          ],
          'pieceGlazes': [],
          'pieceTags': [],
        }),
      );
      final mismatchManifest = utf8.encode(
        jsonEncode({
          'schemaVersion': 1,
          'files': {
            'journal_backup_v1.json': {
              'sha256': sha256.convert(mismatchJournal).toString(),
              'bytes': mismatchJournal.length,
            },
            'photos/other-piece/photo-1.jpg': {
              'sha256': validSha,
              'bytes': validBytes.length,
            },
          },
        }),
      );
      await expectLater(
        importerB.restoreFromFiles(
          manifestBytes: Uint8List.fromList(mismatchManifest),
          journalBytes: Uint8List.fromList(mismatchJournal),
          photoBytesByPath: {'photos/other-piece/photo-1.jpg': validBytes},
          deviceLocked: false,
          isSignedIn: false,
        ),
        throwsA(
          isA<ArchiveIntegrityException>().having(
            (e) => e.code,
            'code',
            ArchiveIntegrityErrorCode.unsafePath,
          ),
        ),
      );
    },
  );

  test(
    'POT-28 Part 2: iCloud Drive Vault backfills, surfaces offline/quota/disabled errors, deletes on permanent delete and Delete All Data, and restores onto wiped Device B',
    () async {
      final dbA = AppDatabase.forTesting(NativeDatabase.memory());
      final dbB = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(() async {
        await dbA.close();
        await dbB.close();
      });

      final encA = PhotoEncryptionService(masterKey: 'ios-device-a-key');
      final encB = PhotoEncryptionService(masterKey: 'ios-device-b-key');
      final photo1Bytes = _makeValidJpeg(33, payloadBytes: 380);
      final photo2Bytes = _makeValidJpeg(44, payloadBytes: 410);
      final sha2Expected = sha256.convert(photo2Bytes).toString();

      await _seedSampleLibrary(
        db: dbA,
        docsDir: docsDirA,
        encryption: encA,
        photo1Bytes: photo1Bytes,
        photo2Bytes: photo2Bytes,
      );

      final platform = _FilesystemLocalBackupPlatform(vaultDir);
      final portableA = PortableBackupService(
        db: dbA,
        photoPaths: PhotoPaths(docsDirA.path),
        photoEncryption: encA,
      );
      final vaultA = ICloudVaultService(
        db: dbA,
        portableBackup: portableA,
        platform: platform,
      );

      // Signed-in users must NEVER trigger automatic iCloud vault sync.
      final signedInSkip = await vaultA.syncVault(
        isSignedIn: true,
        deviceLocked: false,
        localDataOwnerUid: 'uid-1',
      );
      expect(signedInSkip.succeeded, isFalse);
      expect(signedInSkip.errorCode, 'not_local_only');
      expect(platform.writeCount, 0);

      // iCloud disabled surfaces honestly.
      platform.availability = const ICloudAvailability(
        available: false,
        reasonCode: 'icloud_disabled',
      );
      final disabledRes = await vaultA.syncVault(
        isSignedIn: false,
        deviceLocked: false,
      );
      expect(disabledRes.succeeded, isFalse);
      expect(disabledRes.errorCode, 'icloud_disabled');

      // Offline waiting and quota errors surface without false backed_up state.
      platform.availability = const ICloudAvailability(available: true);
      platform.nextWriteErrorCode = 'offline_waiting';
      final offlineRes = await vaultA.syncVault(
        isSignedIn: false,
        deviceLocked: false,
      );
      expect(offlineRes.succeeded, isFalse);
      expect(offlineRes.errorCode, 'offline_waiting');
      expect(
        (await dbA.photoBackupDao.getState('photo-1'))?.localBackupState,
        PhotoBackupStatus.pending,
      );

      platform.nextWriteErrorCode = 'quota_exceeded';
      final quotaRes = await vaultA.syncVault(
        isSignedIn: false,
        deviceLocked: false,
      );
      expect(quotaRes.succeeded, isFalse);
      expect(quotaRes.errorCode, 'quota_exceeded');
      expect(
        (await dbA.photoBackupDao.getState('photo-1'))?.localBackupState,
        PhotoBackupStatus.failed,
      );

      // Clear error -> backfill succeeds and verifies both active photos.
      platform.nextWriteErrorCode = null;
      await vaultA.saveChoice(LocalBackupChoice.icloudVault);
      final okRes = await vaultA.syncVault(
        isSignedIn: false,
        deviceLocked: false,
      );
      expect(okRes.succeeded, isTrue);
      expect(okRes.backedUpPhotos, 2);
      expect(okRes.totalPhotos, 2);
      expect(
        (await dbA.photoBackupDao.getState('photo-1'))?.localBackupState,
        PhotoBackupStatus.backedUp,
      );
      expect(
        await platform.readICloudVaultFile(
          PortableBackupService.manifestFileName,
        ),
        isNotNull,
      );

      // Re-syncing unchanged photos does not re-write photo blobs (only json + manifest).
      final writesBefore = platform.writeCount;
      final resync = await vaultA.syncVault(
        isSignedIn: false,
        deviceLocked: false,
      );
      expect(resync.succeeded, isTrue);
      expect(platform.writeCount - writesBefore, 2); // journal + manifest only

      // Permanently deleting photo-1 via deletePhotosFromVault removes it immediately.
      await dbA.photosDao.deletePhoto('photo-1');
      await vaultA.deletePhotosFromVault(
        deletedPhotos: [(pieceId: 'piece-1', photoId: 'photo-1')],
        isSignedIn: false,
        deviceLocked: false,
      );
      final vaultFiles = await platform.listICloudVaultFiles();
      expect(vaultFiles, isNot(contains('photos/piece-1/photo-1.jpg')));
      expect(vaultFiles, contains('photos/piece-1/photo-2.jpg'));

      // Empty local DB refuses to overwrite non-empty remote vault.
      final emptyVaultCheck = ICloudVaultService(
        db: dbB,
        portableBackup: PortableBackupService(
          db: dbB,
          photoPaths: PhotoPaths(docsDirB.path),
          photoEncryption: encB,
        ),
        platform: platform,
      );
      final emptyGuardRes = await emptyVaultCheck.syncVault(
        isSignedIn: false,
        deviceLocked: false,
      );
      expect(emptyGuardRes.succeeded, isFalse);
      expect(emptyGuardRes.errorCode, 'empty_local_over_non_empty_vault');

      // Foreign-locked vault restore is refused before touching iCloud.
      await expectLater(
        emptyVaultCheck.restoreFromVault(deviceLocked: true, isSignedIn: false),
        throwsA(
          isA<ArchiveRestoreRefusedException>().having(
            (e) => e.reason,
            'reason',
            ArchiveRestoreRefusedReason.foreignLocked,
          ),
        ),
      );

      // Simulate an orphaned vault file from an offline permanent delete ->
      // next syncVault prunes it via listICloudVaultFiles().
      await platform.writeICloudVaultFile(
        'photos/piece-1/orphan-deleted.jpg',
        _makeValidJpeg(91),
      );
      await vaultA.syncVault(isSignedIn: false, deviceLocked: false);
      expect(
        await platform.listICloudVaultFiles(),
        isNot(contains('photos/piece-1/orphan-deleted.jpg')),
      );

      // Fresh wiped Device B restores remaining photo-2 and links from iCloud vault.
      final portableB = PortableBackupService(
        db: dbB,
        photoPaths: PhotoPaths(docsDirB.path),
        photoEncryption: encB,
        compress:
            (input, {quality = 60, minWidth = 300, minHeight = 300}) async =>
                _makeValidJpeg(88, payloadBytes: 110),
      );
      final vaultB = ICloudVaultService(
        db: dbB,
        portableBackup: portableB,
        platform: platform,
      );
      final restored = await vaultB.restoreFromVault(
        deviceLocked: false,
        isSignedIn: false,
      );
      expect(restored.pieceCount, 1);
      expect(restored.photoCount, 1);

      final restoredPhoto = (await dbB.photosDao.getPhotosForPiece(
        'piece-1',
      )).single;
      expect(restoredPhoto.id, 'photo-2');
      final restoredBytes = encB.decrypt(
        await PhotoPaths(
          docsDirB.path,
        ).resolveMainFile(restoredPhoto).readAsBytes(),
      );
      expect(sha256.convert(restoredBytes).toString(), sha2Expected);

      // Delete All Data purges the entire iCloud Drive vault immediately.
      await vaultA.deleteAllVaultData();
      expect(await platform.listICloudVaultFiles(), isEmpty);
      expect(await vaultA.readChoice(), LocalBackupChoice.unset);
    },
  );

  test(
    'POT-28 Part 2: legacy plaintext export, UNIQUE material collision remapping, Trash clearing, pre-existing file preservation, and foreign-lock export refusal',
    () async {
      final dbA = AppDatabase.forTesting(NativeDatabase.memory());
      final dbB = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(() async {
        await dbA.close();
        await dbB.close();
      });

      final encA = PhotoEncryptionService(masterKey: 'plain-key-a');
      final encB = PhotoEncryptionService(masterKey: 'plain-key-b');
      final plainBytes = _makeValidJpeg(51, payloadBytes: 300);
      await _seedSampleLibrary(
        db: dbA,
        docsDir: docsDirA,
        encryption: encA,
        photo1Bytes: plainBytes,
        photo2Bytes: _makeValidJpeg(52, payloadBytes: 300),
      );
      // Overwrite photo-1 with unencrypted legacy plaintext JPEG bytes.
      final legacyFile = File(
        p.join(docsDirA.path, 'photos', 'piece-1', 'photo-1.jpg'),
      );
      await legacyFile.writeAsBytes(plainBytes, flush: true);

      final exporter = PortableBackupService(
        db: dbA,
        photoPaths: PhotoPaths(docsDirA.path),
        photoEncryption: encA,
      );
      final archiveFile = File(p.join(tempRoot.path, 'legacy.zip'));

      // Foreign-locked export is refused.
      await expectLater(
        exporter.exportArchiveToFile(archiveFile, deviceLocked: true),
        throwsA(
          isA<ArchiveRestoreRefusedException>().having(
            (e) => e.reason,
            'reason',
            ArchiveRestoreRefusedReason.foreignLocked,
          ),
        ),
      );

      // Legacy plaintext JPEG is exported via readPhotoBytes, not skipped.
      final exported = await exporter.exportArchiveToFile(archiveFile);
      expect(exported.photoCount, 2);
      expect(exported.skippedUnreadablePhotos, 0);

      // Pre-populate Device B with colliding UNIQUE(name) materials under
      // different IDs and a pre-existing photo file that must survive a failed
      // restore.
      final now = DateTime.utc(2026, 1, 1);
      await dbB
          .into(dbB.clayOptions)
          .insert(
            ClayOptionsCompanion.insert(
              id: 'existing-clay',
              name: 'B-Mix',
              createdAt: now,
            ),
          );
      await dbB
          .into(dbB.glazeOptions)
          .insert(
            GlazeOptionsCompanion.insert(
              id: 'existing-glaze',
              name: 'Celadon',
              createdAt: now,
            ),
          );
      await dbB
          .into(dbB.tagOptions)
          .insert(
            TagOptionsCompanion.insert(
              id: 'existing-tag',
              name: 'mug',
              createdAt: now,
            ),
          );
      await dbB.trashDao.trashPiece('piece-1', trashedAt: now);
      await dbB.trashDao.trashPhoto('photo-1', 'piece-1', trashedAt: now);

      final existingPhotoB = File(
        p.join(docsDirB.path, 'photos', 'piece-1', 'photo-1.jpg'),
      );
      await existingPhotoB.parent.create(recursive: true);
      final sentinel = encB.encrypt(_makeValidJpeg(99));
      await existingPhotoB.writeAsBytes(sentinel, flush: true);

      final importerB = PortableBackupService(
        db: dbB,
        photoPaths: PhotoPaths(docsDirB.path),
        photoEncryption: encB,
      );

      // Failed restore (tampered archive) must NOT delete pre-existing photo.
      final decoded = ZipDecoder().decodeBytes(await archiveFile.readAsBytes());
      final badArchive = Archive();
      for (final f in decoded.files) {
        final bytes = Uint8List.fromList(f.content as List<int>);
        if (f.name.endsWith('photo-2.jpg')) bytes[5] ^= 0xFF;
        badArchive.addFile(ArchiveFile(f.name, bytes.length, bytes));
      }
      final badZip = File(p.join(tempRoot.path, 'bad.zip'));
      await badZip.writeAsBytes(ZipEncoder().encode(badArchive));
      await expectLater(
        importerB.importArchiveFromFile(
          badZip,
          deviceLocked: false,
          isSignedIn: false,
        ),
        throwsA(isA<ArchiveIntegrityException>()),
      );
      expect(await existingPhotoB.exists(), isTrue);
      expect(await existingPhotoB.readAsBytes(), sentinel);

      // Valid restore remaps colliding material IDs and clears Trash rows.
      final imported = await importerB.importArchiveFromFile(
        archiveFile,
        deviceLocked: false,
        isSignedIn: false,
      );
      expect(imported.pieceCount, 1);
      expect(
        (await dbB.select(dbB.pieceGlazes).get()).single.glazeOptionId,
        'existing-glaze',
      );
      expect(
        (await dbB.select(dbB.pieceTags).get()).single.tagOptionId,
        'existing-tag',
      );
      expect(await dbB.trashDao.isPieceTrashed('piece-1'), isFalse);
      expect(await dbB.trashDao.isPhotoTrashed('photo-1'), isFalse);
    },
  );

  test(
    'POT-28 Part 2: LocalBackupNotifier, PieceWriter, PhotoHealthService icloud_vault mode, and LocalDatabaseBootstrap discard integration',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(() async => db.close());

      final enc = PhotoEncryptionService(masterKey: 'notifier-key');
      await _seedSampleLibrary(
        db: db,
        docsDir: docsDirA,
        encryption: enc,
        photo1Bytes: _makeValidJpeg(61, payloadBytes: 240),
        photo2Bytes: _makeValidJpeg(62, payloadBytes: 240),
      );
      // Add a 0-photo piece to prove permanentlyDeletePiece triggers vault sync.
      final now = DateTime.utc(2026, 6, 15);
      await db
          .into(db.pieces)
          .insert(
            PiecesCompanion.insert(
              id: 'piece-empty',
              title: const Value('Zero Photo Piece'),
              createdAt: now,
              updatedAt: now,
            ),
          );

      final platform = _FilesystemLocalBackupPlatform(vaultDir);
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          photoPathsProvider.overrideWithValue(PhotoPaths(docsDirA.path)),
          photoEncryptionProvider.overrideWithValue(enc),
          localBackupPlatformProvider.overrideWithValue(platform),
          authProvider.overrideWith(
            (_) => AuthNotifier.withState(
              const AuthState(status: AuthStatus.authenticated, uid: null),
            ),
          ),
          localDataOwnerProvider.overrideWith((ref) => null),
        ],
      );
      addTearDown(container.dispose);

      // Enable iCloud vault via LocalBackupNotifier.
      final enableRes = await container
          .read(localBackupStateProvider.notifier)
          .enableICloudVault();
      expect(enableRes.succeeded, isTrue);
      expect(enableRes.backedUpPhotos, 2);

      // PhotoHealthService reports icloud_vault mode using localBackupState.
      final health = await PhotoHealthService(isFirebaseReady: () => false)
          .computeSnapshot(
            db: db,
            photoPaths: PhotoPaths(docsDirA.path),
            trigger: PhotoHealthTrigger.startup,
            photoEncryption: enc,
            backupMode: 'icloud_vault',
          );
      expect(health.backupMode, 'icloud_vault');
      expect(health.backedUpCount, 2);
      expect(health.pendingBackupCount, 0);

      // Permanently deleting 0-photo piece via PieceWriter routes through
      // LocalBackupNotifier and updates the vault.
      final writesBeforeZeroDelete = platform.writeCount;
      await container
          .read(pieceWriterProvider)
          .permanentlyDeletePiece('piece-empty');
      expect(platform.writeCount, greaterThan(writesBeforeZeroDelete));

      // LocalDatabaseBootstrap.startFresh() clears ICloudVaultService prefs.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        ICloudVaultService.localBackupChoiceKey,
        LocalBackupChoice.icloudVault.storageValue,
      );
      FlutterSecureStoragePlatform.instance = FakeSecureStoragePlatform();
      final bootstrapDir = await Directory(
        p.join(tempRoot.path, 'boot'),
      ).create();
      final bootstrapTmp = await Directory(
        p.join(tempRoot.path, 'boot_tmp'),
      ).create();
      final dbFile = File(p.join(bootstrapDir.path, AppDatabase.fileName));
      await dbFile.writeAsBytes([1, 2, 3, 4]);
      final bootstrap = LocalDatabaseBootstrap(
        documentsDir: bootstrapDir,
        temporaryDir: bootstrapTmp,
        keys: EncryptionKeyService(),
        prefs: prefs,
        transferBackup: TransferKeyBackup(
          documentsDir: bootstrapDir,
          keyDatabase: fakeSqlCipher,
        ),
        openEncrypted: (file, key) async => AppDatabase.forTesting(
          NativeDatabase(file, setup: (raw) => fakeSqlCipher(raw, key)),
        ),
      );
      final launch = await bootstrap.launch();
      expect(launch, isA<LocalDatabaseUnreadable>());
      final recoveredDb = await (launch as LocalDatabaseUnreadable).recovery
          .startFresh();
      await recoveredDb.close();
      expect(prefs.getString(ICloudVaultService.localBackupChoiceKey), isNull);
    },
  );

  test(
    'POT-28 Part 2: restore refuses foreign-locked and silent signed-in merges, and deleteLocalData clears local backup prefs',
    () async {
      final dbA = AppDatabase.forTesting(NativeDatabase.memory());
      final dbB = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(() async {
        await dbA.close();
        await dbB.close();
      });

      final encA = PhotoEncryptionService(masterKey: 'lock-key-a');
      final encB = PhotoEncryptionService(masterKey: 'lock-key-b');
      await _seedSampleLibrary(
        db: dbA,
        docsDir: docsDirA,
        encryption: encA,
        photo1Bytes: _makeValidJpeg(12),
        photo2Bytes: _makeValidJpeg(13),
      );

      final archiveFile = File(p.join(tempRoot.path, 'guard.zip'));
      await PortableBackupService(
        db: dbA,
        photoPaths: PhotoPaths(docsDirA.path),
        photoEncryption: encA,
      ).exportArchiveToFile(archiveFile);

      final queueB = SyncQueue();
      final triggerB = SyncTrigger(queueB);
      final importerB = PortableBackupService(
        db: dbB,
        photoPaths: PhotoPaths(docsDirB.path),
        photoEncryption: encB,
        syncTrigger: triggerB,
      );

      // Foreign-locked device is ALWAYS refused, even with allowSignedInRestore.
      await expectLater(
        importerB.importArchiveFromFile(
          archiveFile,
          deviceLocked: true,
          isSignedIn: true,
          currentUid: 'other-user',
          localDataOwnerUid: 'owner-user',
          allowSignedInRestore: true,
        ),
        throwsA(
          isA<ArchiveRestoreRefusedException>().having(
            (e) => e.reason,
            'reason',
            ArchiveRestoreRefusedReason.foreignLocked,
          ),
        ),
      );

      // Already signed-in device without explicit confirmation is refused.
      await expectLater(
        importerB.importArchiveFromFile(
          archiveFile,
          deviceLocked: false,
          isSignedIn: true,
          currentUid: 'owner-user',
          localDataOwnerUid: 'owner-user',
          allowSignedInRestore: false,
        ),
        throwsA(
          isA<ArchiveRestoreRefusedException>().having(
            (e) => e.reason,
            'reason',
            ArchiveRestoreRefusedReason.signedInRequiresConfirmation,
          ),
        ),
      );
      expect(await dbB.select(dbB.pieces).get(), isEmpty);

      // Explicit confirmation on an unlocked signed-in device succeeds and
      // enqueues restored rows through SyncTrigger.
      final imported = await importerB.importArchiveFromFile(
        archiveFile,
        deviceLocked: false,
        isSignedIn: true,
        currentUid: 'owner-user',
        localDataOwnerUid: 'owner-user',
        allowSignedInRestore: true,
      );
      expect(imported.pieceCount, 1);
      expect(await queueB.pendingCount, greaterThan(0));

      // SyncService.deleteLocalData clears all local backup preferences.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        ICloudVaultService.localBackupChoiceKey,
        LocalBackupChoice.icloudVault.storageValue,
      );
      await prefs.setString(
        ICloudVaultService.localBackupLastSyncedAtKey,
        DateTime.utc(2026, 6, 12).toIso8601String(),
      );
      await prefs.setString(
        ICloudVaultService.localBackupLastErrorKey,
        'offline_waiting',
      );

      FlutterSecureStoragePlatform.instance = FakeSecureStoragePlatform();
      final keys = EncryptionKeyService();
      await keys.storeKey('lock-key-b');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, (call) async {
            if (call.method == 'getApplicationDocumentsDirectory') {
              return docsDirB.path;
            }
            if (call.method == 'getTemporaryDirectory') {
              return tempRoot.path;
            }
            return null;
          });

      final syncService = SyncService(
        dbB,
        FakeFirebaseFirestore(),
        MockFirebaseStorage(),
        keys: keys,
        orphanSweeper: OrphanPhotoSweeper(),
        photoEncryption: encB,
      );
      await syncService.deleteLocalData();

      expect(prefs.getString(ICloudVaultService.localBackupChoiceKey), isNull);
      expect(
        prefs.getString(ICloudVaultService.localBackupLastSyncedAtKey),
        isNull,
      );
      expect(
        prefs.getString(ICloudVaultService.localBackupLastErrorKey),
        isNull,
      );
    },
  );

  test(
    'POT-28 Part 2: SyncNotifier.deleteAllData preserves local_backup_choice on vault delete failure for retry and skips vault delete when declined or cloud-owned',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(() async => db.close());

      final enc = PhotoEncryptionService(masterKey: 'delete-all-key');
      await _seedSampleLibrary(
        db: db,
        docsDir: docsDirA,
        encryption: enc,
        photo1Bytes: _makeValidJpeg(71),
        photo2Bytes: _makeValidJpeg(72),
      );

      FlutterSecureStoragePlatform.instance = FakeSecureStoragePlatform();
      final keys = EncryptionKeyService();
      await keys.storeKey('delete-all-key');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, (call) async {
            if (call.method == 'getApplicationDocumentsDirectory') {
              return docsDirA.path;
            }
            if (call.method == 'getTemporaryDirectory') {
              return tempRoot.path;
            }
            return null;
          });

      final platform = _FilesystemLocalBackupPlatform(vaultDir);
      final syncService = SyncService(
        db,
        FakeFirebaseFirestore(),
        MockFirebaseStorage(),
        keys: keys,
        orphanSweeper: OrphanPhotoSweeper(),
        photoEncryption: enc,
      );

      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          photoPathsProvider.overrideWithValue(PhotoPaths(docsDirA.path)),
          photoEncryptionProvider.overrideWithValue(enc),
          localBackupPlatformProvider.overrideWithValue(platform),
          syncServiceProvider.overrideWithValue(syncService),
          authProvider.overrideWith(
            (_) => AuthNotifier.withState(
              const AuthState(status: AuthStatus.authenticated, uid: null),
            ),
          ),
          localDataOwnerProvider.overrideWith((ref) => null),
        ],
      );
      addTearDown(container.dispose);

      // 1. Opt in and sync vault, then fail deleteICloudVaultAll -> choice MUST
      //    remain icloud_vault so the user's retry still deletes the vault.
      await container
          .read(localBackupStateProvider.notifier)
          .enableICloudVault();
      expect(await platform.listICloudVaultFiles(), isNotEmpty);

      platform.nextDeleteAllErrorCode = 'offline_waiting';
      final failedResult = await container
          .read(syncStateProvider.notifier)
          .deleteAllData();
      expect(failedResult, DeleteAllDataResult.failed);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(ICloudVaultService.localBackupChoiceKey),
        LocalBackupChoice.icloudVault.storageValue,
      );
      expect(await platform.listICloudVaultFiles(), isNotEmpty);

      // 2. Retry once online -> deletes vault, clears choice, wipes local DB.
      platform.nextDeleteAllErrorCode = null;
      final okResult = await container
          .read(syncStateProvider.notifier)
          .deleteAllData();
      expect(okResult, DeleteAllDataResult.deleted);
      expect(await platform.listICloudVaultFiles(), isEmpty);
      expect(prefs.getString(ICloudVaultService.localBackupChoiceKey), isNull);

      // 3. When declined or cloud-owned, deleteAllData must NOT touch iCloud vault.
      final deletesBeforeSkip = platform.deleteAllCount;
      await prefs.setString(
        ICloudVaultService.localBackupChoiceKey,
        LocalBackupChoice.declined.storageValue,
      );
      await container.read(syncStateProvider.notifier).deleteAllData();
      expect(platform.deleteAllCount, deletesBeforeSkip);
    },
  );
}
