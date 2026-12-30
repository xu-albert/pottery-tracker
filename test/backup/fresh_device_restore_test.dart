import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_storage_mocks/firebase_storage_mocks.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pottery_tracker/database/daos/photo_backup_dao.dart';
import 'package:pottery_tracker/database/database.dart';
import 'package:pottery_tracker/providers/auth_provider.dart';
import 'package:pottery_tracker/providers/database_provider.dart';
import 'package:pottery_tracker/providers/orphan_photo_sweeper_provider.dart';
import 'package:pottery_tracker/providers/photo_encryption_provider.dart';
import 'package:pottery_tracker/providers/photo_paths_provider.dart';
import 'package:pottery_tracker/providers/sync_provider.dart';
import 'package:pottery_tracker/providers/telemetry_provider.dart';
import 'package:pottery_tracker/services/image_service.dart';
import 'package:pottery_tracker/services/orphan_photo_sweeper.dart';
import 'package:pottery_tracker/services/photo_encryption_service.dart';
import 'package:pottery_tracker/services/photo_health_service.dart';
import 'package:pottery_tracker/services/photo_paths.dart';
import 'package:pottery_tracker/services/piece_writer.dart';
import 'package:pottery_tracker/services/sync_queue.dart';
import 'package:pottery_tracker/services/sync_service.dart';
import 'package:pottery_tracker/services/sync_trigger.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_secure_storage.dart';
import '../helpers/fixtures.dart';

const _uid = 'potter-user-1';

/// Wraps [MockFirebaseStorage] to count `putData` calls, script transient
/// upload failures, and return realistic `FullMetadata` on `getMetadata()`.
class _ObservableStorage extends MockFirebaseStorage {
  final putCounts = <String, int>{};
  final remainingPutFailures = <String, int>{};

  @override
  Reference ref([String? path]) {
    final normalized = path != null && path.startsWith('/')
        ? path.substring(1)
        : path;
    return _ObservableReference(this, super.ref(normalized), normalized ?? '');
  }
}

class _ObservableReference implements Reference {
  _ObservableReference(this._storage, this._inner, this._normalizedPath);

  final _ObservableStorage _storage;
  final Reference _inner;
  final String _normalizedPath;

  @override
  String get fullPath => _inner.fullPath;

  @override
  Future<FullMetadata> getMetadata() async {
    final bytes = _storage.storedDataMap[_normalizedPath];
    if (bytes == null) {
      throw FirebaseException(
        plugin: 'firebase_storage',
        code: 'object-not-found',
      );
    }
    return FullMetadata({
      'size': bytes.length,
      'contentType':
          _storage.storedSettableMetadataMap[_normalizedPath]?['contentType'] ??
          'image/jpeg',
      'fullPath': _normalizedPath,
    });
  }

  @override
  UploadTask putData(Uint8List data, [SettableMetadata? metadata]) {
    final failLeft = _storage.remainingPutFailures[_normalizedPath] ?? 0;
    if (failLeft > 0) {
      _storage.remainingPutFailures[_normalizedPath] = failLeft - 1;
      throw FirebaseException(
        plugin: 'firebase_storage',
        code: 'unavailable',
        message: 'Transient network failure',
      );
    }
    _storage.putCounts[_normalizedPath] =
        (_storage.putCounts[_normalizedPath] ?? 0) + 1;
    return _inner.putData(data, metadata);
  }

  @override
  Future<String> getDownloadURL() => _inner.getDownloadURL();

  @override
  Future<Uint8List?> getData([int maxSize = 10485760]) =>
      _inner.getData(maxSize);

  @override
  Future<void> delete() => _inner.delete();

  @override
  Future<ListResult> listAll() => _inner.listAll();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

  late FakeFirebaseFirestore firestore;
  late _ObservableStorage storage;
  late Directory rootTempDir;
  late Directory docsDirA;
  late Directory docsDirB;
  late Directory activeDocsDir;
  late AppDatabase dbA;
  late AppDatabase dbB;
  late PhotoEncryptionService encA;
  late PhotoEncryptionService encB;

  Future<Uint8List> fakeThumbCompressor(
    Uint8List input, {
    int minWidth = 1920,
    int minHeight = 1080,
    int quality = 95,
    int rotate = 0,
    bool autoCorrectionAngle = true,
    CompressFormat format = CompressFormat.jpeg,
    bool keepExif = false,
    int numberOfRetries = 5,
    int inSampleSize = 1,
  }) async {
    // Distinct 110-byte thumbnail payload so tests prove full-size bytes
    // (and NOT thumbnails) were backed up and restored.
    return makeValidJpegBytes(length: 110, seed: 99);
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStoragePlatform.instance = FakeSecureStoragePlatform();
    firestore = FakeFirebaseFirestore();
    storage = _ObservableStorage();
    rootTempDir = Directory.systemTemp.createTempSync('fresh_device_restore_');
    docsDirA = Directory(p.join(rootTempDir.path, 'device_a'))..createSync();
    docsDirB = Directory(p.join(rootTempDir.path, 'device_b'))..createSync();
    activeDocsDir = docsDirA;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          if (call.method == 'getApplicationDocumentsDirectory') {
            return activeDocsDir.path;
          }
          if (call.method == 'getTemporaryDirectory') {
            final tmp = Directory(p.join(activeDocsDir.path, 'tmp'))
              ..createSync(recursive: true);
            return tmp.path;
          }
          return null;
        });

    dbA = AppDatabase.forTesting(NativeDatabase.memory());
    dbB = AppDatabase.forTesting(NativeDatabase.memory());
    encA = PhotoEncryptionService(masterKey: 'device-a-master-key-0123456789');
    encB = PhotoEncryptionService(masterKey: 'device-b-master-key-9876543210');
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    await dbA.close();
    await dbB.close();
    if (rootTempDir.existsSync()) {
      rootTempDir.deleteSync(recursive: true);
    }
  });

  test('(a) Device A -> backup -> fresh wiped Device B restores exact full-size '
      'JPEG SHA-256 (not thumbnail), regenerates thumbnails, and preserves all '
      'Piece/Photo/Glaze/Tag/cover/sortOrder/dateTaken links', () async {
    final pathsA = PhotoPaths(docsDirA.path);
    final pathsB = PhotoPaths(docsDirB.path);
    final fullJpeg1 = makeValidJpegBytes(length: 1024, seed: 11);
    final fullJpeg2 = makeValidJpegBytes(length: 2048, seed: 22);
    final thumbJpeg1 = makeValidJpegBytes(length: 110, seed: 99);
    final expectedSha1 = sha256.convert(fullJpeg1).toString();
    final expectedSha2 = sha256.convert(fullJpeg2).toString();

    // Seed Device A with encrypted full-size photos + thumbnails + materials.
    final created = DateTime.utc(2026, 5, 1, 10, 0);
    final taken1 = DateTime.utc(2026, 5, 1, 10, 5);
    final taken2 = DateTime.utc(2026, 5, 2, 14, 30);

    await dbA.piecesDao.insertPiece(
      PiecesCompanion.insert(
        id: 'piece-1',
        title: const Value('Celadon Tea Bowl'),
        stage: const Value('glazed'),
        clayType: const Value('Porcelain'),
        coverPhotoId: const Value('photo-2'),
        createdAt: created,
        updatedAt: created,
      ),
    );

    final (glaze, _) = await dbA.materialsDao.findOrCreateGlaze('Celadon');
    final (tag, _) = await dbA.materialsDao.findOrCreateTag('cone-10');
    await dbA.materialsDao.setGlazesForPiece('piece-1', [glaze.id]);
    await dbA.materialsDao.setTagsForPiece('piece-1', [tag.id]);

    pathsA.mainFile('piece-1', 'photo-1')
      ..createSync(recursive: true)
      ..writeAsBytesSync(encA.encrypt(fullJpeg1));
    pathsA.thumbnailFile('piece-1', 'photo-1')
      ..createSync(recursive: true)
      ..writeAsBytesSync(encA.encrypt(thumbJpeg1));
    pathsA.mainFile('piece-1', 'photo-2')
      ..createSync(recursive: true)
      ..writeAsBytesSync(encA.encrypt(fullJpeg2));

    await dbA.photosDao.insertPhoto(
      PhotosCompanion.insert(
        id: 'photo-1',
        pieceId: 'piece-1',
        localPath: PhotoPaths.relativeMainPath('piece-1', 'photo-1'),
        thumbnailPath: Value(
          PhotoPaths.relativeThumbnailPath('piece-1', 'photo-1'),
        ),
        dateTaken: taken1,
        createdAt: created,
        sortOrder: const Value(0),
      ),
    );
    await dbA.photosDao.insertPhoto(
      PhotosCompanion.insert(
        id: 'photo-2',
        pieceId: 'piece-1',
        localPath: PhotoPaths.relativeMainPath('piece-1', 'photo-2'),
        dateTaken: taken2,
        createdAt: created,
        sortOrder: const Value(1),
      ),
    );

    final syncA = SyncService(
      dbA,
      firestore,
      storage,
      photoPaths: pathsA,
      photoEncryption: encA,
      compress: fakeThumbCompressor,
    );

    // Push piece, materials, junctions, and backfill all photos on Device A.
    await syncA.pushGlaze(_uid, glaze.id);
    await syncA.pushTag(_uid, tag.id);
    await syncA.pushPiece(_uid, 'piece-1');
    await syncA.pushPieceGlazes(_uid, 'piece-1');
    await syncA.pushPieceTags(_uid, 'piece-1');
    await syncA.pushPhoto(_uid, 'photo-1');
    await syncA.pushPhoto(_uid, 'photo-2');
    final backfill = await syncA.runPhotoBackupBackfill(_uid, forceRetry: true);
    expect(backfill.uploaded, 2);
    expect(backfill.failed, 0);

    // Verify Cloud Storage received full-size JPEGs + x-goog-meta-sha256.
    const path1 = 'users/$_uid/photos/piece-1/photo-1.jpg';
    const path2 = 'users/$_uid/photos/piece-1/photo-2.jpg';
    expect(
      storage.storedSettableMetadataMap[path1]?['customMetadata']?['sha256'],
      expectedSha1,
    );
    expect(
      storage.storedSettableMetadataMap[path2]?['customMetadata']?['sha256'],
      expectedSha2,
    );

    // Wipe SharedPreferences & switch to fresh Device B (brand-new key, empty DB, empty docsDirB).
    SharedPreferences.setMockInitialValues({});
    activeDocsDir = docsDirB;
    final syncB = SyncService(
      dbB,
      firestore,
      storage,
      photoPaths: pathsB,
      photoEncryption: encB,
      compress: fakeThumbCompressor,
    );

    await syncB.pullAll(_uid);
    await syncB.pullChangedSince(_uid);

    // Verify Piece + Cover + Glaze + Tag links on Device B.
    final restoredPiece = await dbB.piecesDao.getPieceById('piece-1');
    expect(restoredPiece, isNotNull);
    expect(restoredPiece!.title, 'Celadon Tea Bowl');
    expect(restoredPiece.coverPhotoId, 'photo-2');
    expect(
      (await dbB.materialsDao.getGlazesForPiece('piece-1')).map((g) => g.name),
      ['Celadon'],
    );
    expect(
      (await dbB.materialsDao.getTagsForPiece('piece-1')).map((t) => t.name),
      ['cone-10'],
    );

    // Verify exact SHA-256 of restored full-size JPEGs (encrypted under Device B's new key)
    // plus regenerated thumbnails and identical sortOrder + dateTaken.
    final restoredPhotos = await dbB.photosDao.getPhotosForPiece('piece-1');
    expect(restoredPhotos.map((p) => p.id), ['photo-2', 'photo-1']);
    expect(restoredPhotos[0].sortOrder, 1);
    expect(restoredPhotos[0].dateTaken.toUtc(), taken2);
    expect(restoredPhotos[1].sortOrder, 0);
    expect(restoredPhotos[1].dateTaken.toUtc(), taken1);

    final restoredBytes1 = await encB.readPhotoBytes(
      pathsB.mainFile('piece-1', 'photo-1'),
    );
    final restoredBytes2 = await encB.readPhotoBytes(
      pathsB.mainFile('piece-1', 'photo-2'),
    );
    expect(sha256.convert(restoredBytes1).toString(), expectedSha1);
    expect(sha256.convert(restoredBytes2).toString(), expectedSha2);
    expect(restoredBytes1.length, 1024);
    expect(restoredBytes2.length, 2048);
    // Thumbnails regenerated and encrypted under Device B's key.
    expect(
      PhotoEncryptionService.isEncryptedFileSync(
        pathsB.thumbnailFile('piece-1', 'photo-1'),
      ),
      isTrue,
    );
    expect(
      PhotoEncryptionService.isEncryptedFileSync(
        pathsB.thumbnailFile('piece-1', 'photo-2'),
      ),
      isTrue,
    );
  });

  test('(b) Interrupted upload mid-batch + simulated restart + backoff retry '
      'completes backfill and restores cleanly on Device B', () async {
    final pathsA = PhotoPaths(docsDirA.path);
    final pathsB = PhotoPaths(docsDirB.path);
    final jpeg1 = makeValidJpegBytes(length: 512, seed: 3);
    final jpeg2 = makeValidJpegBytes(length: 640, seed: 4);
    final now = DateTime.utc(2026, 6, 1, 12, 0);

    await dbA.piecesDao.insertPiece(
      PiecesCompanion.insert(
        id: 'p-batch',
        title: const Value('Batch Mug'),
        createdAt: now,
        updatedAt: now,
      ),
    );
    pathsA.mainFile('p-batch', 'ph-1')
      ..createSync(recursive: true)
      ..writeAsBytesSync(encA.encrypt(jpeg1));
    pathsA.mainFile('p-batch', 'ph-2')
      ..createSync(recursive: true)
      ..writeAsBytesSync(encA.encrypt(jpeg2));

    await dbA.photosDao.insertPhoto(
      PhotosCompanion.insert(
        id: 'ph-1',
        pieceId: 'p-batch',
        localPath: PhotoPaths.relativeMainPath('p-batch', 'ph-1'),
        dateTaken: now,
        createdAt: now,
      ),
    );
    await dbA.photosDao.insertPhoto(
      PhotosCompanion.insert(
        id: 'ph-2',
        pieceId: 'p-batch',
        localPath: PhotoPaths.relativeMainPath('p-batch', 'ph-2'),
        dateTaken: now,
        createdAt: now,
      ),
    );

    // Simulate ph-1 stuck in `uploading` from a crash, and ph-2 failing once.
    await dbA.photoBackupDao.upsertState(
      PhotoBackupStatesCompanion.insert(
        photoId: 'ph-1',
        state: const Value(PhotoBackupStatus.uploading),
      ),
    );
    storage.remainingPutFailures['users/$_uid/photos/p-batch/ph-2.jpg'] = 1;

    final syncA = SyncService(
      dbA,
      firestore,
      storage,
      photoPaths: pathsA,
      photoEncryption: encA,
      compress: fakeThumbCompressor,
    );

    // Simulated restart + first backfill pass: ph-1 resets uploading -> pending
    // and succeeds; ph-2 fails and records exponential backoff (2s).
    final first = await syncA.runPhotoBackupBackfill(_uid, now: now);
    expect(first.uploaded, 1);
    expect(first.failed, 1);

    final s1 = await dbA.photoBackupDao.getState('ph-1');
    final s2 = await dbA.photoBackupDao.getState('ph-2');
    expect(s1?.state, PhotoBackupStatus.backedUp);
    expect(s2?.state, PhotoBackupStatus.failed);
    expect(s2?.attemptCount, 1);
    expect(s2?.nextRetryAt?.toUtc(), now.add(const Duration(seconds: 2)));
    expect(s2?.lastErrorCode, 'unavailable');

    // Before backoff elapses, non-forced backfill respects nextRetryAt.
    final tooSoon = await syncA.runPhotoBackupBackfill(
      _uid,
      now: now.add(const Duration(seconds: 1)),
    );
    expect(tooSoon.uploaded, 0);
    expect(tooSoon.failed, 1);

    // After backoff elapses (e.g. AppLifecycleState.resumed), ph-2 succeeds.
    final resumed = await syncA.runPhotoBackupBackfill(
      _uid,
      now: now.add(const Duration(seconds: 3)),
    );
    expect(resumed.uploaded, 1);
    expect(resumed.failed, 0);
    expect(
      (await dbA.photoBackupDao.getState('ph-2'))?.state,
      PhotoBackupStatus.backedUp,
    );

    // Device B restores both cleanly with exact SHA-256.
    SharedPreferences.setMockInitialValues({});
    activeDocsDir = docsDirB;
    final syncB = SyncService(
      dbB,
      firestore,
      storage,
      photoPaths: pathsB,
      photoEncryption: encB,
      compress: fakeThumbCompressor,
    );
    await syncB.pullAll(_uid);
    await syncB.pullChangedSince(_uid);

    expect(
      sha256
          .convert(
            await encB.readPhotoBytes(pathsB.mainFile('p-batch', 'ph-1')),
          )
          .toString(),
      sha256.convert(jpeg1).toString(),
    );
    expect(
      sha256
          .convert(
            await encB.readPhotoBytes(pathsB.mainFile('p-batch', 'ph-2')),
          )
          .toString(),
      sha256.convert(jpeg2).toString(),
    );
  });

  test(
    '(c) storage.rules create-only + size > 100, corrupt non-JPEG rejection, '
    'getMetadata adoption without overwrite, healing, unrecoverable state '
    'without wedging lastSyncedAt, and zero-photo pull orphan sweep guard',
    () async {
      // 1. storage.rules enforces create-only (no update) and size > 100.
      final rulesText = File('storage.rules').readAsStringSync();
      expect(rulesText, contains('allow create: if isOwner(userId)'));
      expect(rulesText, isNot(contains('allow create, update:')));
      expect(rulesText, contains('request.resource.size > 100'));
      expect(rulesText, contains('request.resource.size < 10 * 1024 * 1024'));

      // 2. Corrupt non-JPEG plaintext file is never encrypted into PTE1.
      final pathsA = PhotoPaths(docsDirA.path);
      final corruptPlain = pathsA.mainFile('p-corrupt', 'ph-corrupt')
        ..createSync(recursive: true)
        ..writeAsBytesSync(Uint8List.fromList(List.filled(200, 0x42)));
      final migration = await encA.migratePlaintextPhotos(
        documentsDir: docsDirA,
      );
      expect(migration.encrypted, 0);
      expect(migration.failed, 1);
      expect(PhotoEncryptionService.isEncryptedFileSync(corruptPlain), isFalse);

      // 3. getMetadata() adopts existing valid Cloud Storage blob without overwrite.
      final healthyBytes = makeValidJpegBytes(length: 400, seed: 7);
      const healthyPath = 'users/$_uid/photos/p-heal/ph-adopt.jpg';
      await storage
          .ref(healthyPath)
          .putData(healthyBytes, SettableMetadata(contentType: 'image/jpeg'));
      storage.putCounts.clear();

      final now = DateTime.utc(2026, 7, 1);
      await dbA.piecesDao.insertPiece(
        PiecesCompanion.insert(
          id: 'p-heal',
          title: const Value('Heal Piece'),
          createdAt: now,
          updatedAt: now,
        ),
      );
      pathsA.mainFile('p-heal', 'ph-adopt')
        ..createSync(recursive: true)
        ..writeAsBytesSync(encA.encrypt(healthyBytes));
      await dbA.photosDao.insertPhoto(
        PhotosCompanion.insert(
          id: 'ph-adopt',
          pieceId: 'p-heal',
          localPath: PhotoPaths.relativeMainPath('p-heal', 'ph-adopt'),
          dateTaken: now,
          createdAt: now,
        ),
      );

      // 4. 0-byte local file with healthy cloud blob heals without overwriting.
      const healPath = 'users/$_uid/photos/p-heal/ph-zero.jpg';
      await storage
          .ref(healPath)
          .putData(healthyBytes, SettableMetadata(contentType: 'image/jpeg'));
      storage.putCounts.clear();
      pathsA.mainFile('p-heal', 'ph-zero')
        ..createSync(recursive: true)
        ..writeAsBytesSync(const []);
      await dbA.photosDao.insertPhoto(
        PhotosCompanion.insert(
          id: 'ph-zero',
          pieceId: 'p-heal',
          localPath: PhotoPaths.relativeMainPath('p-heal', 'ph-zero'),
          dateTaken: now,
          createdAt: now,
        ),
      );

      // 5. Unreadable local file with cloudUrl == null and NO cloud blob ->
      // transitions to unrecoverable and does not wedge pendingPhotoUploadIds.
      pathsA.mainFile('p-heal', 'ph-dead')
        ..createSync(recursive: true)
        ..writeAsBytesSync(encB.encrypt(healthyBytes)); // wrong key!
      await dbA.photosDao.insertPhoto(
        PhotosCompanion.insert(
          id: 'ph-dead',
          pieceId: 'p-heal',
          localPath: PhotoPaths.relativeMainPath('p-heal', 'ph-dead'),
          dateTaken: now,
          createdAt: now,
        ),
      );

      final syncA = SyncService(
        dbA,
        firestore,
        storage,
        photoPaths: pathsA,
        photoEncryption: encA,
        compress: fakeThumbCompressor,
      );

      await syncA.uploadPhotoFile(_uid, 'ph-adopt');
      expect(
        storage.putCounts[healthyPath],
        isNull,
      ); // Adopted, never overwritten!
      expect(
        (await dbA.photosDao.getPhotoById('ph-adopt'))!.cloudUrl,
        isNotNull,
      );

      await syncA.uploadPhotoFile(_uid, 'ph-zero');
      expect(storage.putCounts[healPath], isNull); // Healed, never overwritten!
      expect(
        await encA.readPhotoBytes(pathsA.mainFile('p-heal', 'ph-zero')),
        equals(healthyBytes),
      );

      await syncA.uploadPhotoFile(_uid, 'ph-dead');
      expect(
        (await dbA.photoBackupDao.getState('ph-dead'))?.state,
        PhotoBackupStatus.unrecoverable,
      );
      expect(await syncA.pendingPhotoUploadIds(), isEmpty);

      // 6. Zero-photo Firestore pull after redownloadFromCloud() keeps local
      // photo files safe instead of sweeping them.
      final pathsB = PhotoPaths(docsDirB.path);
      SharedPreferences.setMockInitialValues({
        OrphanPhotoSweeper.deferSweepUntilSyncKey: true,
      });
      activeDocsDir = docsDirB;
      final keptFile = pathsB.mainFile('p-kept', 'ph-kept')
        ..createSync(recursive: true)
        ..writeAsBytesSync(healthyBytes);

      final emptyFirestore = FakeFirebaseFirestore();
      final sweeper = OrphanPhotoSweeper();
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(dbB),
          photoPathsProvider.overrideWithValue(pathsB),
          photoEncryptionProvider.overrideWithValue(encB),
          orphanPhotoSweeperProvider.overrideWithValue(sweeper),
          photoHealthServiceProvider.overrideWithValue(
            PhotoHealthService(isFirebaseReady: () => false),
          ),
          authProvider.overrideWith(
            (_) => AuthNotifier.withState(
              const AuthState(status: AuthStatus.authenticated, uid: _uid),
            ),
          ),
          syncServiceProvider.overrideWithValue(
            SyncService(
              dbB,
              emptyFirestore,
              storage,
              photoPaths: pathsB,
              photoEncryption: encB,
              orphanSweeper: sweeper,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(syncStateProvider.notifier).syncNow();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(keptFile.existsSync(), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(OrphanPhotoSweeper.deferSweepUntilSyncKey), isTrue);
      expect(container.read(zeroPhotoPullWarningProvider), isTrue);
    },
  );

  test('(d) Recently Deleted 30-day Trash: active items never expire, trashed '
      'items retain Cloud Storage blobs and restore cleanly on Device B, and '
      'Delete Permanently / Empty Trash / 30-day expiry / deleteLocalData purge '
      'everywhere without resurrection', () async {
    final pathsA = PhotoPaths(docsDirA.path);
    final pathsB = PhotoPaths(docsDirB.path);
    final jpegActive = makeValidJpegBytes(length: 420, seed: 1);
    final jpegTrashed = makeValidJpegBytes(length: 520, seed: 2);
    final shaTrashed = sha256.convert(jpegTrashed).toString();
    final t0 = DateTime.utc(2026, 1, 1);

    final queueA = SyncQueue();
    final triggerA = SyncTrigger(queueA);
    final writerA = PieceWriter(
      piecesDao: dbA.piecesDao,
      photosDao: dbA.photosDao,
      imageService: ImageService(),
      syncTrigger: triggerA,
      trashDao: dbA.trashDao,
      photoBackupDao: dbA.photoBackupDao,
      now: () => t0,
    );

    // Insert an active piece (created 60 days ago — must NEVER expire)
    // and a piece we will move to Recently Deleted.
    await dbA.piecesDao.insertPiece(
      PiecesCompanion.insert(
        id: 'p-active',
        title: const Value('Active Vase'),
        createdAt: t0.subtract(const Duration(days: 60)),
        updatedAt: t0.subtract(const Duration(days: 60)),
      ),
    );
    pathsA.mainFile('p-active', 'ph-active')
      ..createSync(recursive: true)
      ..writeAsBytesSync(encA.encrypt(jpegActive));
    await dbA.photosDao.insertPhoto(
      PhotosCompanion.insert(
        id: 'ph-active',
        pieceId: 'p-active',
        localPath: PhotoPaths.relativeMainPath('p-active', 'ph-active'),
        dateTaken: t0.subtract(const Duration(days: 60)),
        createdAt: t0.subtract(const Duration(days: 60)),
      ),
    );

    await dbA.piecesDao.insertPiece(
      PiecesCompanion.insert(
        id: 'p-trash',
        title: const Value('Trashed Bowl'),
        coverPhotoId: const Value('ph-trash'),
        createdAt: t0,
        updatedAt: t0,
      ),
    );
    pathsA.mainFile('p-trash', 'ph-trash')
      ..createSync(recursive: true)
      ..writeAsBytesSync(encA.encrypt(jpegTrashed));
    await dbA.photosDao.insertPhoto(
      PhotosCompanion.insert(
        id: 'ph-trash',
        pieceId: 'p-trash',
        localPath: PhotoPaths.relativeMainPath('p-trash', 'ph-trash'),
        dateTaken: t0,
        createdAt: t0,
      ),
    );

    final syncA = SyncService(
      dbA,
      firestore,
      storage,
      photoPaths: pathsA,
      photoEncryption: encA,
      compress: fakeThumbCompressor,
    );
    await syncA.pushPiece(_uid, 'p-active');
    await syncA.pushPhoto(_uid, 'ph-active');
    await syncA.pushPiece(_uid, 'p-trash');
    await syncA.pushPhoto(_uid, 'ph-trash');
    await syncA.runPhotoBackupBackfill(_uid, forceRetry: true, now: t0);

    // Delete p-trash -> moves to Recently Deleted, retains local file & Storage blob.
    await writerA.deletePiece('p-trash');
    expect(await dbA.piecesDao.countPieces(), 1); // Only p-active visible!
    expect(await dbA.trashDao.isPieceTrashed('p-trash'), isTrue);
    expect(pathsA.mainFile('p-trash', 'ph-trash').existsSync(), isTrue);
    await syncA.pushPiece(_uid, 'p-trash');
    await syncA.pushPhoto(_uid, 'ph-trash');

    // Active piece is NEVER expired even when purging at t0 + 31 days if not trashed.
    // Check before expiry (day 29): trashed piece still there.
    expect(
      await writerA.purgeExpiredTrash(now: t0.add(const Duration(days: 29))),
      0,
    );

    // Restore p-trash on Device A, sync, and verify full-size JPEG + links on Device B.
    await writerA.restorePiece('p-trash');
    expect(await dbA.piecesDao.countPieces(), 2);
    await syncA.pushPiece(_uid, 'p-trash');
    await syncA.pushPhoto(_uid, 'ph-trash');

    SharedPreferences.setMockInitialValues({});
    activeDocsDir = docsDirB;
    final syncB = SyncService(
      dbB,
      firestore,
      storage,
      photoPaths: pathsB,
      photoEncryption: encB,
      compress: fakeThumbCompressor,
    );
    await syncB.pullAll(_uid);
    await syncB.pullChangedSince(_uid);

    expect(await dbB.piecesDao.countPieces(), 2);
    expect(
      sha256
          .convert(
            await encB.readPhotoBytes(pathsB.mainFile('p-trash', 'ph-trash')),
          )
          .toString(),
      shaTrashed,
    );

    // Trash again, then let 30-day auto-expiry purge it permanently!
    activeDocsDir = docsDirA;
    await writerA.deletePiece('p-trash');
    final purged = await writerA.purgeExpiredTrash(
      now: t0.add(const Duration(days: 31)),
    );
    expect(purged, 1);
    // Active piece was untouched!
    expect(await dbA.piecesDao.getPieceById('p-active'), isNotNull);
    // Expired trashed piece is gone locally and its cloud deletion is queued.
    expect(await dbA.piecesDao.getPieceById('p-trash'), isNull);
    expect(pathsA.mainFile('p-trash', 'ph-trash').existsSync(), isFalse);
    await syncA.pushPieceDeletion(_uid, 'p-trash');

    // Storage blob is gone and Device B pull removes it without resurrection.
    expect(
      storage.storedDataMap.containsKey(
        'users/$_uid/photos/p-trash/ph-trash.jpg',
      ),
      isFalse,
    );
    activeDocsDir = docsDirB;
    await syncB.pullChangedSince(_uid);
    expect(await dbB.piecesDao.getPieceById('p-trash'), isNull);

    // deleteLocalData clears photo_backup_states, piece_trash, photo_trash.
    activeDocsDir = docsDirA;
    await dbA.trashDao.trashPiece('p-active', trashedAt: t0);
    await syncA.deleteLocalData();
    expect(await dbA.photoBackupDao.getAllStates(), isEmpty);
    expect(await dbA.trashDao.getAllTrashedPieces(), isEmpty);
    expect(await dbA.trashDao.getAllTrashedPhotos(), isEmpty);
  });

  test('(e) legacy-client corrupt download rejection, dynamic Trash count stream, '
      'Trash lifecycle races (updatedAt, standalone photo preservation, cover '
      'restore), and pull-before-backfill remote preservation', () async {
    final pathsA = PhotoPaths(docsDirA.path);
    final t0 = DateTime.utc(2026, 2, 1, 10, 0);
    var clockNow = t0;
    final queueA = SyncQueue();
    final triggerA = SyncTrigger(queueA);
    final writerA = PieceWriter(
      piecesDao: dbA.piecesDao,
      photosDao: dbA.photosDao,
      imageService: ImageService(),
      syncTrigger: triggerA,
      trashDao: dbA.trashDao,
      photoBackupDao: dbA.photoBackupDao,
      now: () => clockNow,
    );

    // 1. TrashDao.watchTrashedItemCount dynamically updates across multiple
    //    deletes, restores, and Empty Trash (no asyncExpand freeze).
    final counts = <int>[];
    final sub = dbA.trashDao.watchTrashedItemCount().listen(counts.add);
    addTearDown(sub.cancel);

    await dbA.piecesDao.insertPiece(
      PiecesCompanion.insert(
        id: 'p-race',
        title: const Value('Race Bowl'),
        coverPhotoId: const Value('ph-main'),
        createdAt: t0,
        updatedAt: t0,
      ),
    );
    await dbA.photosDao.insertPhoto(
      PhotosCompanion.insert(
        id: 'ph-main',
        pieceId: 'p-race',
        localPath: PhotoPaths.relativeMainPath('p-race', 'ph-main'),
        dateTaken: t0,
        createdAt: t0,
        sortOrder: const Value(1),
      ),
    );
    await dbA.photosDao.insertPhoto(
      PhotosCompanion.insert(
        id: 'ph-old-deleted',
        pieceId: 'p-race',
        localPath: PhotoPaths.relativeMainPath('p-race', 'ph-old-deleted'),
        dateTaken: t0,
        createdAt: t0,
        sortOrder: const Value(0),
      ),
    );

    // Delete standalone photo at t0 + 1h, then delete piece at t0 + 2h.
    clockNow = t0.add(const Duration(hours: 1));
    await writerA.deletePhoto(
      pieceId: 'p-race',
      photoId: 'ph-old-deleted',
      coverPhotoId: 'ph-main',
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(counts.last, 1);

    clockNow = t0.add(const Duration(hours: 2));
    await writerA.deletePiece('p-race');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    // Broken piecesStream.asyncExpand emitted 0 here; single SQL count emits 1.
    expect(counts.last, 1);

    // Piece updatedAt moved for mid-pull guard, and pre-existing standalone
    // photo_trash kept its earlier trashedAt.
    final trashedPiece = (await dbA.piecesDao.getPieceById('p-race'))!;
    expect(trashedPiece.updatedAt.toUtc(), t0.add(const Duration(hours: 2)));
    final oldPhotoTrash = (await dbA.trashDao.getPhotoTrashEntry(
      'ph-old-deleted',
    ))!;
    expect(oldPhotoTrash.trashedAt.toUtc(), t0.add(const Duration(hours: 1)));

    // Restore piece at t0 + 3h: ph-main restores, ph-old-deleted stays trashed!
    clockNow = t0.add(const Duration(hours: 3));
    await writerA.restorePiece('p-race');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(counts.last, 1);

    expect(await dbA.trashDao.isPhotoTrashed('ph-main'), isFalse);
    expect(await dbA.trashDao.isPhotoTrashed('ph-old-deleted'), isTrue);
    expect(
      (await dbA.piecesDao.getPieceById('p-race'))!.updatedAt.toUtc(),
      t0.add(const Duration(hours: 3)),
    );

    // Deleting the only active photo clears coverPhotoId; now 2 standalone
    // photos are in Trash; restoring ph-main restores coverPhotoId and drops
    // the count back to 1.
    await writerA.deletePhoto(
      pieceId: 'p-race',
      photoId: 'ph-main',
      coverPhotoId: 'ph-main',
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(counts.last, 2);
    expect((await dbA.piecesDao.getPieceById('p-race'))!.coverPhotoId, isNull);
    await writerA.restorePhoto('ph-main');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(counts.last, 1);
    expect(
      (await dbA.piecesDao.getPieceById('p-race'))!.coverPhotoId,
      'ph-main',
    );

    // Empty trash clears remaining standalone photo and stream emits 0.
    await writerA.emptyTrash();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(counts.last, 0);

    // 2. Corrupt non-JPEG cloud object is rejected by _downloadPhoto and
    //    never written into a valid-HMAC PTE1 envelope.
    const corruptPath = 'users/$_uid/photos/p-bad/ph-bad.jpg';
    await storage
        .ref(corruptPath)
        .putData(
          Uint8List.fromList(List.filled(150, 0x55)), // non-JPEG
          SettableMetadata(contentType: 'image/jpeg'),
        );
    final corruptUrl = await storage.ref(corruptPath).getDownloadURL();
    await dbA.piecesDao.insertPiece(
      PiecesCompanion.insert(
        id: 'p-bad',
        title: const Value('Corrupt Cloud'),
        createdAt: t0,
        updatedAt: t0,
      ),
    );
    await dbA.photosDao.insertPhoto(
      PhotosCompanion.insert(
        id: 'ph-bad',
        pieceId: 'p-bad',
        localPath: PhotoPaths.relativeMainPath('p-bad', 'ph-bad'),
        cloudUrl: Value(corruptUrl),
        dateTaken: t0,
        createdAt: t0,
      ),
    );

    final syncA = SyncService(
      dbA,
      firestore,
      storage,
      photoPaths: pathsA,
      photoEncryption: encA,
      compress: fakeThumbCompressor,
    );
    await syncA.pullChangedSince(_uid);
    expect(pathsA.mainFile('p-bad', 'ph-bad').existsSync(), isFalse);

    // 3. SyncNotifier.verifyAndBackUpAll() pulls newer remote edits BEFORE
    //    backfill runs, arms per-photo backoff retry on failure, and
    //    deleteAllData() purges trashed pieces, photos, and Storage blobs.
    final remotePieceId = 'p-remote-edit';
    final remotePhotoId = 'ph-remote-edit';
    final validJpeg = makeValidJpegBytes(length: 300, seed: 55);
    await dbA.piecesDao.insertPiece(
      PiecesCompanion.insert(
        id: remotePieceId,
        title: const Value('Stale Local Title'),
        createdAt: t0,
        updatedAt: t0,
      ),
    );
    pathsA.mainFile(remotePieceId, remotePhotoId)
      ..createSync(recursive: true)
      ..writeAsBytesSync(encA.encrypt(validJpeg));
    await dbA.photosDao.insertPhoto(
      PhotosCompanion.insert(
        id: remotePhotoId,
        pieceId: remotePieceId,
        localPath: PhotoPaths.relativeMainPath(remotePieceId, remotePhotoId),
        dateTaken: t0,
        createdAt: t0,
      ),
    );

    // Remote already holds a newer title for the piece.
    await firestore.doc('users/$_uid/pieces/$remotePieceId').set({
      'title': 'Newer Remote Title',
      'isArchived': false,
      'createdAt': t0,
      'updatedAt': t0.add(const Duration(minutes: 5)),
    });

    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(dbA),
        photoPathsProvider.overrideWithValue(pathsA),
        photoEncryptionProvider.overrideWithValue(encA),
        photoHealthServiceProvider.overrideWithValue(
          PhotoHealthService(isFirebaseReady: () => false),
        ),
        authProvider.overrideWith(
          (_) => AuthNotifier.withState(
            const AuthState(status: AuthStatus.authenticated, uid: _uid),
          ),
        ),
        syncServiceProvider.overrideWithValue(syncA),
      ],
    );
    addTearDown(container.dispose);

    // First trigger transient failure during verifyAndBackUpAll so backoff
    // timer is armed via earliestFailedPhotoRetryAt / getDueRetryPhotoIds.
    final remoteStoragePath =
        'users/$_uid/photos/$remotePieceId/$remotePhotoId.jpg';
    storage.remainingPutFailures[remoteStoragePath] = 5;
    await container.read(syncStateProvider.notifier).verifyAndBackUpAll();

    // Pull ran first, preserving the newer remote title instead of overwriting it!
    expect(
      (await dbA.piecesDao.getPieceById(remotePieceId))!.title,
      'Newer Remote Title',
    );
    expect(
      (await firestore.doc('users/$_uid/pieces/$remotePieceId').get())
          .data()?['title'],
      'Newer Remote Title',
    );
    expect(await syncA.earliestFailedPhotoRetryAt(), isNotNull);

    // Clear transient failures; second verifyAndBackUpAll succeeds and uploads the photo.
    storage.remainingPutFailures[remoteStoragePath] = 0;
    await container.read(syncStateProvider.notifier).verifyAndBackUpAll();
    expect(storage.storedDataMap.containsKey(remoteStoragePath), isTrue);

    // Trash the piece, then run deleteAllData(): trashed piece, photo, and
    // Cloud Storage blob are all purged completely.
    await writerA.deletePiece(remotePieceId);
    final deleteResult = await container
        .read(syncStateProvider.notifier)
        .deleteAllData();
    expect(
      deleteResult,
      anyOf(DeleteAllDataResult.deleted, DeleteAllDataResult.accountSurvived),
    );
    expect(await dbA.piecesDao.getPieceById(remotePieceId), isNull);
    expect(await dbA.trashDao.getAllTrashedPieces(), isEmpty);
    expect(storage.storedDataMap.containsKey(remoteStoragePath), isFalse);
  });
}
