import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart'
    show ListResult, Reference, SettableMetadata, UploadTask;
import 'package:firebase_storage_mocks/firebase_storage_mocks.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pottery_tracker/database/database.dart';
import 'package:pottery_tracker/database/transfer_key_backup.dart';
import 'package:pottery_tracker/services/orphan_photo_sweeper.dart';
import 'package:pottery_tracker/services/photo_paths.dart';
import 'package:pottery_tracker/services/sync_queue.dart';
import 'package:pottery_tracker/services/sync_service.dart';
import 'package:pottery_tracker/services/sync_trigger.dart';
import 'package:pottery_tracker/services/telemetry_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_secure_storage.dart';
import '../helpers/fixtures.dart';

const _uid = 'test-user';
const _keyName = 'db_encryption_key';
const _markerName = 'db_encryption_key_storage_version';
const _oldKey = 'oldDeviceKey0123456789abcdefghij';

void main() {
  late AppDatabase db;
  late FakeFirebaseFirestore firestore;
  late MockFirebaseStorage storage;
  late SyncService syncService;
  late Directory docsDir;
  late Directory cacheDir;

  setUp(() {
    // `deleteLocalData` deletes the photo files as well as the rows, and now
    // reports a failure there instead of swallowing it — so these need real
    // directories to delete rather than a plugin that is not there.
    TestWidgetsFlutterBinding.ensureInitialized();
    docsDir = Directory.systemTemp.createTempSync('sync_service_docs_');
    cacheDir = Directory.systemTemp.createTempSync('sync_service_cache_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => switch (call.method) {
            'getApplicationDocumentsDirectory' => docsDir.path,
            'getTemporaryDirectory' => cacheDir.path,
            _ => null,
          },
        );
    db = AppDatabase.forTesting(NativeDatabase.memory());
    firestore = FakeFirebaseFirestore();
    storage = MockFirebaseStorage();
    syncService = SyncService(db, firestore, storage);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStoragePlatform.instance = FakeSecureStoragePlatform();
  });

  tearDown(() async {
    await db.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    for (final dir in [docsDir, cacheDir]) {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    }
  });

  // ── Helpers ────────────────────────────────────

  Future<Piece> insertPiece({
    required String id,
    String? title,
    String? stage,
    String? clayType,
    String? notes,
    DateTime? displayDate,
  }) async {
    final now = DateTime.now();
    await db.piecesDao.insertPiece(
      PiecesCompanion(
        id: Value(id),
        title: Value(title),
        stage: Value(stage),
        clayType: Value(clayType),
        notes: Value(notes),
        displayDate: Value(displayDate),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    return (await db.piecesDao.getPieceById(id))!;
  }

  Future<Photo> insertPhoto({
    required String id,
    required String pieceId,
    String? cloudUrl,
    int sortOrder = 0,
  }) async {
    final now = DateTime.now();
    await db.photosDao.insertPhoto(
      PhotosCompanion(
        id: Value(id),
        pieceId: Value(pieceId),
        localPath: Value('/tmp/photos/$pieceId/$id.jpg'),
        cloudUrl: Value(cloudUrl),
        dateTaken: Value(now),
        createdAt: Value(now),
        sortOrder: Value(sortOrder),
      ),
    );
    return (await db.photosDao.getPhotoById(id))!;
  }

  Future<ClayOption> insertClay({
    required String id,
    required String name,
    int sortOrder = 0,
  }) async {
    await db
        .into(db.clayOptions)
        .insert(
          ClayOptionsCompanion.insert(
            id: id,
            name: name,
            sortOrder: Value(sortOrder),
            createdAt: DateTime.now(),
          ),
        );
    final all = await db.materialsDao.getAllClays();
    return all.firstWhere((c) => c.id == id);
  }

  Future<GlazeOption> insertGlaze({
    required String id,
    required String name,
    int sortOrder = 0,
  }) async {
    await db
        .into(db.glazeOptions)
        .insert(
          GlazeOptionsCompanion.insert(
            id: id,
            name: name,
            sortOrder: Value(sortOrder),
            createdAt: DateTime.now(),
          ),
        );
    final all = await db.materialsDao.getAllGlazes();
    return all.firstWhere((g) => g.id == id);
  }

  Future<TagOption> insertTag({
    required String id,
    required String name,
    String? color,
    int sortOrder = 0,
  }) async {
    await db
        .into(db.tagOptions)
        .insert(
          TagOptionsCompanion.insert(
            id: id,
            name: name,
            color: Value(color),
            sortOrder: Value(sortOrder),
            createdAt: DateTime.now(),
          ),
        );
    final all = await db.materialsDao.getAllTags();
    return all.firstWhere((t) => t.id == id);
  }

  CollectionReference col(String name) =>
      firestore.doc('users/$_uid').collection(name);

  // ── Push tests ─────────────────────────────────

  group('pushPiece', () {
    test('writes piece data to Firestore', () async {
      await insertPiece(
        id: 'p1',
        title: 'My Bowl',
        stage: 'bisqued',
        clayType: 'Stoneware',
        notes: 'First attempt',
      );

      await syncService.pushPiece(_uid, 'p1');

      final doc = await col('pieces').doc('p1').get();
      final data = doc.data() as Map<String, dynamic>;
      expect(data['title'], 'My Bowl');
      expect(data['stage'], 'bisqued');
      expect(data['clayType'], 'Stoneware');
      expect(data['notes'], 'First attempt');
      expect(data['isArchived'], false);
      expect(data['createdAt'], isA<Timestamp>());
      expect(data['updatedAt'], isA<Timestamp>());
    });

    test('pushes displayDate when set', () async {
      final displayDate = DateTime(2025, 3, 15, 10, 30);
      await insertPiece(id: 'p2', title: 'Vase', displayDate: displayDate);

      await syncService.pushPiece(_uid, 'p2');

      final doc = await col('pieces').doc('p2').get();
      final data = doc.data() as Map<String, dynamic>;
      expect(data['displayDate'], isA<Timestamp>());
      expect((data['displayDate'] as Timestamp).toDate(), displayDate);
    });

    test('pushes null displayDate when not set', () async {
      await insertPiece(id: 'p3', title: 'Cup');

      await syncService.pushPiece(_uid, 'p3');

      final doc = await col('pieces').doc('p3').get();
      final data = doc.data() as Map<String, dynamic>;
      expect(data['displayDate'], isNull);
    });

    test('no-ops when piece does not exist locally', () async {
      await syncService.pushPiece(_uid, 'nonexistent');
      final doc = await col('pieces').doc('nonexistent').get();
      expect(doc.exists, false);
    });

    test('a field-scoped push writes only those fields', () async {
      await insertPiece(id: 'p1', title: 'Stale title', clayType: 'B-Mix');
      await col('pieces').doc('p1').set({
        'title': 'Edited elsewhere',
        'clayType': 'Stoneware',
        'isArchived': false,
        'createdAt': Timestamp.fromDate(DateTime(2025)),
        'updatedAt': Timestamp.fromDate(DateTime(2025)),
      });

      await syncService.pushPiece(_uid, 'p1', fields: ['clayType']);

      final data =
          (await col('pieces').doc('p1').get()).data() as Map<String, dynamic>;
      expect(data['title'], 'Edited elsewhere');
      expect(data['clayType'], 'B-Mix');
      expect(
        (data['updatedAt'] as Timestamp).toDate().isAfter(DateTime(2025)),
        isTrue,
        reason: 'the pushed field must reach devices that already pulled it',
      );
    });

    test('a field-scoped push of a piece the cloud does not hold yet uploads '
        'it whole', () async {
      await insertPiece(id: 'p1', title: 'Made offline', clayType: 'B-Mix');

      await syncService.pushPiece(_uid, 'p1', fields: ['clayType']);

      final data =
          (await col('pieces').doc('p1').get()).data() as Map<String, dynamic>;
      expect(data['title'], 'Made offline');
      expect(data['clayType'], 'B-Mix');
      expect(data['createdAt'], isA<Timestamp>());
    });
  });

  group('pushPhoto', () {
    test('writes photo metadata to Firestore', () async {
      await insertPiece(id: 'p1');
      await insertPhoto(id: 'ph1', pieceId: 'p1', sortOrder: 2);

      await syncService.pushPhoto(_uid, 'ph1');

      final doc = await col('photos').doc('ph1').get();
      final data = doc.data() as Map<String, dynamic>;
      expect(data['pieceId'], 'p1');
      expect(data['sortOrder'], 2);
      expect(data['dateTaken'], isA<Timestamp>());
    });
  });

  group('uploadPhotoFile', () {
    test(
      'uploads at the photo path storage.rules admits, as image/jpeg',
      () async {
        final jpegBytes = makeValidJpegBytes();
        final file = File('${docsDir.path}/ph1.jpg')
          ..writeAsBytesSync(jpegBytes);
        final now = DateTime(2025);
        await db.photosDao.insertPhoto(
          PhotosCompanion(
            id: const Value('ph1'),
            pieceId: const Value('p1'),
            localPath: Value(file.path),
            dateTaken: Value(now),
            createdAt: Value(now),
          ),
        );
        await col('photos').doc('ph1').set({'pieceId': 'p1'});

        await syncService.uploadPhotoFile(_uid, 'ph1');

        const path = 'users/$_uid/photos/p1/ph1.jpg';
        expect(storage.storedDataMap.keys, [path]);
        expect(storage.storedDataMap[path], jpegBytes);
        expect(SyncService.photoStoragePath(_uid, 'p1', 'ph1'), path);
        expect(
          storage.storedSettableMetadataMap[path]!['contentType'],
          'image/jpeg',
        );
        final data = (await col('photos').doc('ph1').get()).data() as Map;
        expect(data['cloudUrl'], isNotNull);
      },
    );

    test(
      'converges when the Firestore photo doc does not exist yet, preserving '
      'all metadata fields and avoiding re-uploads',
      () async {
        final file = File('${docsDir.path}/ph1.jpg')
          ..writeAsBytesSync(makeValidJpegBytes());
        final taken = DateTime(2025, 3, 10, 14, 30);
        final created = DateTime(2025, 3, 11, 9, 0);
        await db.photosDao.insertPhoto(
          PhotosCompanion(
            id: const Value('ph1'),
            pieceId: const Value('p1'),
            localPath: Value(file.path),
            dateTaken: Value(taken),
            createdAt: Value(created),
            sortOrder: const Value(3),
          ),
        );
        // No users/$_uid/photos/ph1 doc exists in Firestore.
        expect((await col('photos').doc('ph1').get()).exists, isFalse);

        await syncService.uploadPhotoFile(_uid, 'ph1');

        final doc = await col('photos').doc('ph1').get();
        expect(doc.exists, isTrue);
        final data = doc.data() as Map<String, dynamic>;
        expect(data['pieceId'], 'p1');
        expect(data['cloudUrl'], isNotNull);
        expect((data['dateTaken'] as Timestamp).toDate(), taken);
        expect((data['createdAt'] as Timestamp).toDate(), created);
        expect(data['sortOrder'], 3);
        expect(data['updatedAt'], isA<Timestamp>());
        expect(
          (await db.photosDao.getPhotoById('ph1'))!.cloudUrl,
          data['cloudUrl'],
        );
        expect(await syncService.pendingPhotoUploadIds(), isEmpty);
      },
    );

    test('preserves newer remote dateTaken and sortOrder when the photo doc '
        'already exists', () async {
      final file = File('${docsDir.path}/ph1.jpg')
        ..writeAsBytesSync(makeValidJpegBytes());
      final localTaken = DateTime(2025, 1, 1);
      final remoteTaken = DateTime(2025, 6, 15, 12, 0);
      await db.photosDao.insertPhoto(
        PhotosCompanion(
          id: const Value('ph1'),
          pieceId: const Value('p1'),
          localPath: Value(file.path),
          dateTaken: Value(localTaken),
          createdAt: Value(localTaken),
          sortOrder: const Value(0),
        ),
      );
      await col('photos').doc('ph1').set({
        'pieceId': 'p1',
        'dateTaken': Timestamp.fromDate(remoteTaken),
        'createdAt': Timestamp.fromDate(localTaken),
        'sortOrder': 5,
        'updatedAt': Timestamp.fromDate(localTaken),
      });

      await syncService.uploadPhotoFile(_uid, 'ph1');

      final data =
          (await col('photos').doc('ph1').get()).data() as Map<String, dynamic>;
      expect(data['cloudUrl'], isNotNull);
      expect((data['dateTaken'] as Timestamp).toDate(), remoteTaken);
      expect(data['sortOrder'], 5);
    });

    test(
      'never marks a photo uploaded when its local source file is missing',
      () async {
        final now = DateTime(2025);
        await db.photosDao.insertPhoto(
          PhotosCompanion(
            id: const Value('ph-missing'),
            pieceId: const Value('p1'),
            localPath: Value('${docsDir.path}/does_not_exist.jpg'),
            dateTaken: Value(now),
            createdAt: Value(now),
          ),
        );
        await col('photos').doc('ph-missing').set({'pieceId': 'p1'});

        await syncService.uploadPhotoFile(_uid, 'ph-missing');

        expect(storage.storedFilesMap, isEmpty);
        expect(
          (await db.photosDao.getPhotoById('ph-missing'))!.cloudUrl,
          isNull,
        );
        final data =
            (await col('photos').doc('ph-missing').get()).data()
                as Map<String, dynamic>;
        expect(data['cloudUrl'], isNull);
      },
    );

    test(
      'rethrows non-not-found Firestore errors and keeps the photo pending',
      () async {
        final failingFirestore = _FailingPhotoUpdateFirestore(
          FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
        );
        final service = SyncService(db, failingFirestore, storage);
        final file = File('${docsDir.path}/ph1.jpg')
          ..writeAsBytesSync(makeValidJpegBytes());
        final now = DateTime(2025);
        await db.photosDao.insertPhoto(
          PhotosCompanion(
            id: const Value('ph1'),
            pieceId: const Value('p1'),
            localPath: Value(file.path),
            dateTaken: Value(now),
            createdAt: Value(now),
          ),
        );
        await failingFirestore.doc('users/$_uid/photos/ph1').set({
          'pieceId': 'p1',
        });

        await expectLater(
          service.uploadPhotoFile(_uid, 'ph1'),
          throwsA(
            isA<FirebaseException>().having(
              (e) => e.code,
              'code',
              'unavailable',
            ),
          ),
        );
        expect((await db.photosDao.getPhotoById('ph1'))!.cloudUrl, isNull);
        expect(await service.pendingPhotoUploadIds(), {'ph1'});
      },
    );
  });

  group('pushClay', () {
    test('writes clay data to Firestore', () async {
      await insertClay(id: 'c1', name: 'Porcelain', sortOrder: 3);

      await syncService.pushClay(_uid, 'c1');

      final doc = await col('clays').doc('c1').get();
      final data = doc.data() as Map<String, dynamic>;
      expect(data['name'], 'Porcelain');
      expect(data['sortOrder'], 3);
    });

    test('no-ops when clay does not exist locally', () async {
      await syncService.pushClay(_uid, 'nonexistent');
      final doc = await col('clays').doc('nonexistent').get();
      expect(doc.exists, false);
    });

    test('a field-scoped push writes only those fields', () async {
      await insertClay(id: 'c1', name: 'Stonewar', sortOrder: 1);
      await col('clays').doc('c1').set({
        'name': 'Stoneware',
        'sortOrder': 0,
        'createdAt': Timestamp.fromDate(DateTime(2025)),
        'updatedAt': Timestamp.fromDate(DateTime(2025)),
      });

      await syncService.pushClay(_uid, 'c1', fields: ['sortOrder']);

      final data =
          (await col('clays').doc('c1').get()).data() as Map<String, dynamic>;
      expect(data['name'], 'Stoneware');
      expect(data['sortOrder'], 1);
      expect(
        (data['updatedAt'] as Timestamp).toDate().isAfter(DateTime(2025)),
        isTrue,
        reason: 'the pushed field must reach devices that already pulled it',
      );
    });

    test('a field-scoped push of a clay the cloud does not hold yet uploads '
        'it whole', () async {
      await insertClay(id: 'c1', name: 'Porcelain', sortOrder: 2);

      await syncService.pushClay(_uid, 'c1', fields: ['sortOrder']);

      final data =
          (await col('clays').doc('c1').get()).data() as Map<String, dynamic>;
      expect(data['name'], 'Porcelain');
      expect(data['sortOrder'], 2);
      expect(data['createdAt'], isA<Timestamp>());
    });
  });

  group('pushGlaze', () {
    test('writes glaze data to Firestore', () async {
      await insertGlaze(id: 'g1', name: 'Celadon');

      await syncService.pushGlaze(_uid, 'g1');

      final doc = await col('glazes').doc('g1').get();
      final data = doc.data() as Map<String, dynamic>;
      expect(data['name'], 'Celadon');
    });

    test('a field-scoped push writes only those fields', () async {
      await insertGlaze(id: 'g1', name: 'Celadon', sortOrder: 1);
      await col('glazes').doc('g1').set({
        'name': 'Celadon Blue',
        'sortOrder': 0,
        'createdAt': Timestamp.fromDate(DateTime(2025)),
        'updatedAt': Timestamp.fromDate(DateTime(2025)),
      });

      await syncService.pushGlaze(_uid, 'g1', fields: ['sortOrder']);

      final data =
          (await col('glazes').doc('g1').get()).data() as Map<String, dynamic>;
      expect(data['name'], 'Celadon Blue');
      expect(data['sortOrder'], 1);
    });
  });

  group('pushTag', () {
    test('writes tag data to Firestore including color', () async {
      await insertTag(id: 't1', name: 'Gift', color: '#FF0000');

      await syncService.pushTag(_uid, 't1');

      final doc = await col('tags').doc('t1').get();
      final data = doc.data() as Map<String, dynamic>;
      expect(data['name'], 'Gift');
      expect(data['color'], '#FF0000');
    });

    test('a field-scoped push writes only those fields', () async {
      await insertTag(id: 't1', name: 'Gift', color: '#FF0000', sortOrder: 1);
      await col('tags').doc('t1').set({
        'name': 'Gifted',
        'color': '#00FF00',
        'sortOrder': 0,
        'createdAt': Timestamp.fromDate(DateTime(2025)),
        'updatedAt': Timestamp.fromDate(DateTime(2025)),
      });

      await syncService.pushTag(_uid, 't1', fields: ['sortOrder']);

      final data =
          (await col('tags').doc('t1').get()).data() as Map<String, dynamic>;
      expect(data['name'], 'Gifted');
      expect(data['color'], '#00FF00');
      expect(data['sortOrder'], 1);
    });
  });

  group('pushPieceGlazes', () {
    test('replaces remote junction rows with current local glazes', () async {
      await insertPiece(id: 'p1');
      await insertGlaze(id: 'g1', name: 'Celadon');
      await insertGlaze(id: 'g2', name: 'Tenmoku');
      await db.materialsDao.setGlazesForPiece('p1', ['g1', 'g2']);

      // Seed an old remote row that should be deleted
      await col('pieceGlazes').doc('old-row').set({
        'pieceId': 'p1',
        'glazeOptionId': 'g-old',
        'sortOrder': 0,
      });

      await syncService.pushPieceGlazes(_uid, 'p1');

      final snap = await col(
        'pieceGlazes',
      ).where('pieceId', isEqualTo: 'p1').get();
      expect(snap.docs.length, 2);
      final firstIds = snap.docs.map((doc) => doc.id).toSet();

      final glazeIds = snap.docs
          .map((d) => (d.data() as Map)['glazeOptionId'])
          .toSet();
      expect(glazeIds, {'g1', 'g2'});

      // Old row should be gone
      final oldDoc = await col('pieceGlazes').doc('old-row').get();
      expect(oldDoc.exists, false);

      await syncService.pushPieceGlazes(_uid, 'p1');
      final repeated = await col(
        'pieceGlazes',
      ).where('pieceId', isEqualTo: 'p1').get();
      expect(repeated.docs.map((doc) => doc.id).toSet(), firstIds);
      expect(repeated.docs.length, 2);
    });

    test(
      'stamps glazesUpdatedAt and updatedAt on an existing live piece doc, '
      'including when clearing all glazes, without touching tagsUpdatedAt',
      () async {
        await insertPiece(id: 'p1');
        await insertGlaze(id: 'g1', name: 'Celadon');
        await db.materialsDao.setGlazesForPiece('p1', ['g1']);
        await syncService.pushPiece(_uid, 'p1');
        await syncService.pushPieceGlazes(_uid, 'p1');

        final afterAdd =
            (await col('pieces').doc('p1').get()).data()
                as Map<String, dynamic>;
        expect(afterAdd[SyncService.glazesUpdatedAtField], isA<Timestamp>());
        expect(afterAdd[SyncService.tagsUpdatedAtField], isNull);
        final firstStamp =
            (afterAdd[SyncService.glazesUpdatedAtField] as Timestamp).toDate();

        await Future<void>.delayed(const Duration(milliseconds: 5));
        await db.materialsDao.setGlazesForPiece('p1', []);
        await syncService.pushPieceGlazes(_uid, 'p1');

        final snap = await col(
          'pieceGlazes',
        ).where('pieceId', isEqualTo: 'p1').get();
        expect(snap.docs, isEmpty);

        final afterClear =
            (await col('pieces').doc('p1').get()).data()
                as Map<String, dynamic>;
        expect(afterClear[SyncService.glazesUpdatedAtField], isA<Timestamp>());
        expect(
          (afterClear[SyncService.glazesUpdatedAtField] as Timestamp)
              .toDate()
              .isAfter(firstStamp),
          isTrue,
        );
        expect(afterClear[SyncService.tagsUpdatedAtField], isNull);

        // Subsequent pushPiece (whole-row or field-scoped) preserves the stamp.
        await syncService.pushPiece(_uid, 'p1', fields: const ['title']);
        await syncService.pushPiece(_uid, 'p1');
        final afterPiecePush =
            (await col('pieces').doc('p1').get()).data()
                as Map<String, dynamic>;
        expect(
          afterPiecePush[SyncService.glazesUpdatedAtField],
          afterClear[SyncService.glazesUpdatedAtField],
        );
      },
    );

    test(
      'does not create a stub piece doc or touch a tombstoned piece doc',
      () async {
        await insertPiece(id: 'p-missing');
        await syncService.pushPieceGlazes(_uid, 'p-missing');
        expect((await col('pieces').doc('p-missing').get()).exists, isFalse);

        final deletedAt = Timestamp.fromDate(DateTime(2025, 1, 1));
        await col('pieces').doc('p-deleted').set({
          'deletedAt': deletedAt,
          'updatedAt': deletedAt,
        });
        await syncService.pushPieceGlazes(_uid, 'p-deleted');
        final data =
            (await col('pieces').doc('p-deleted').get()).data()
                as Map<String, dynamic>;
        expect(data[SyncService.glazesUpdatedAtField], isNull);
        expect(data['updatedAt'], deletedAt);
      },
    );
  });

  group('pushPieceTags', () {
    test('replaces remote junction rows with current local tags', () async {
      await insertPiece(id: 'p1');
      await insertTag(id: 't1', name: 'Gift');
      await insertTag(id: 't2', name: 'Sale');
      await db.materialsDao.setTagsForPiece('p1', ['t1', 't2']);

      await syncService.pushPieceTags(_uid, 'p1');

      final snap = await col(
        'pieceTags',
      ).where('pieceId', isEqualTo: 'p1').get();
      expect(snap.docs.length, 2);
      final firstIds = snap.docs.map((doc) => doc.id).toSet();

      final tagIds = snap.docs
          .map((d) => (d.data() as Map)['tagOptionId'])
          .toSet();
      expect(tagIds, {'t1', 't2'});

      await syncService.pushPieceTags(_uid, 'p1');
      final repeated = await col(
        'pieceTags',
      ).where('pieceId', isEqualTo: 'p1').get();
      expect(repeated.docs.map((doc) => doc.id).toSet(), firstIds);
      expect(repeated.docs.length, 2);
    });

    test(
      'stamps tagsUpdatedAt and updatedAt on an existing live piece doc, '
      'including when clearing all tags, without touching glazesUpdatedAt',
      () async {
        await insertPiece(id: 'p1');
        await insertTag(id: 't1', name: 'Gift');
        await db.materialsDao.setTagsForPiece('p1', ['t1']);
        await syncService.pushPiece(_uid, 'p1');
        await syncService.pushPieceTags(_uid, 'p1');

        final afterAdd =
            (await col('pieces').doc('p1').get()).data()
                as Map<String, dynamic>;
        expect(afterAdd[SyncService.tagsUpdatedAtField], isA<Timestamp>());
        expect(afterAdd[SyncService.glazesUpdatedAtField], isNull);
        final firstStamp =
            (afterAdd[SyncService.tagsUpdatedAtField] as Timestamp).toDate();

        await Future<void>.delayed(const Duration(milliseconds: 5));
        await db.materialsDao.setTagsForPiece('p1', []);
        await syncService.pushPieceTags(_uid, 'p1');

        final snap = await col(
          'pieceTags',
        ).where('pieceId', isEqualTo: 'p1').get();
        expect(snap.docs, isEmpty);

        final afterClear =
            (await col('pieces').doc('p1').get()).data()
                as Map<String, dynamic>;
        expect(afterClear[SyncService.tagsUpdatedAtField], isA<Timestamp>());
        expect(
          (afterClear[SyncService.tagsUpdatedAtField] as Timestamp)
              .toDate()
              .isAfter(firstStamp),
          isTrue,
        );
        expect(afterClear[SyncService.glazesUpdatedAtField], isNull);

        await syncService.pushPiece(_uid, 'p1', fields: const ['title']);
        await syncService.pushPiece(_uid, 'p1');
        final afterPiecePush =
            (await col('pieces').doc('p1').get()).data()
                as Map<String, dynamic>;
        expect(
          afterPiecePush[SyncService.tagsUpdatedAtField],
          afterClear[SyncService.tagsUpdatedAtField],
        );
      },
    );

    test(
      'does not create a stub piece doc or touch a tombstoned piece doc',
      () async {
        await insertPiece(id: 'p-missing');
        await syncService.pushPieceTags(_uid, 'p-missing');
        expect((await col('pieces').doc('p-missing').get()).exists, isFalse);

        final deletedAt = Timestamp.fromDate(DateTime(2025, 1, 1));
        await col('pieces').doc('p-deleted').set({
          'deletedAt': deletedAt,
          'updatedAt': deletedAt,
        });
        await syncService.pushPieceTags(_uid, 'p-deleted');
        final data =
            (await col('pieces').doc('p-deleted').get()).data()
                as Map<String, dynamic>;
        expect(data[SyncService.tagsUpdatedAtField], isNull);
        expect(data['updatedAt'], deletedAt);
      },
    );
  });

  group('fullUploadEntries', () {
    test(
      'describes the full snapshot as ordinary durable operations',
      () async {
        await insertPiece(id: 'p1', title: 'Bowl');
        await insertPhoto(
          id: 'ph1',
          pieceId: 'p1',
          cloudUrl: 'https://example.test/photo.jpg',
        );
        await insertClay(id: 'c1', name: 'Stoneware');
        await insertGlaze(id: 'g1', name: 'Celadon');
        await insertTag(id: 't1', name: 'Gift');
        await db.materialsDao.setGlazesForPiece('p1', ['g1']);
        await db.materialsDao.setTagsForPiece('p1', ['t1']);

        final entries = await syncService.fullUploadEntries(_uid);

        expect(
          entries,
          containsAll(<SyncQueueEntry>[
            const SyncQueueEntry(
              operation: SyncOperation.pushPiece,
              entityId: 'p1',
            ),
            const SyncQueueEntry(
              operation: SyncOperation.pushPhoto,
              entityId: 'ph1',
            ),
            const SyncQueueEntry(
              operation: SyncOperation.pushClay,
              entityId: 'c1',
            ),
            const SyncQueueEntry(
              operation: SyncOperation.pushGlaze,
              entityId: 'g1',
            ),
            const SyncQueueEntry(
              operation: SyncOperation.pushTag,
              entityId: 't1',
            ),
            const SyncQueueEntry(
              operation: SyncOperation.pushPieceGlazes,
              entityId: 'p1',
            ),
            const SyncQueueEntry(
              operation: SyncOperation.pushPieceTags,
              entityId: 'p1',
            ),
          ]),
        );
        expect(
          entries.where(
            (entry) => entry.operation == SyncOperation.pushPhotoFile,
          ),
          isEmpty,
        );
      },
    );
  });

  group('pushDeletion', () {
    test('sets deletedAt and updatedAt on the remote doc', () async {
      // Create a doc first
      await col('photos').doc('ph1').set({'pieceId': 'p1'});

      await syncService.pushDeletion(_uid, 'photos', 'ph1');

      final doc = await col('photos').doc('ph1').get();
      final data = doc.data() as Map<String, dynamic>;
      expect(data['deletedAt'], isNotNull);
      expect(data['updatedAt'], isNotNull);
      // Original data preserved (merge: true)
      expect(data['pieceId'], 'p1');
    });

    test(
      'deletes orphaned pieceGlazes docs when tombstoning a glaze',
      () async {
        await col('glazes').doc('g1').set({'name': 'Celadon'});
        await col('pieceGlazes').doc('pg-1').set({
          'pieceId': 'p1',
          'glazeOptionId': 'g1',
          'sortOrder': 0,
        });
        await col('pieceGlazes').doc('pg-2').set({
          'pieceId': 'p2',
          'glazeOptionId': 'g1',
          'sortOrder': 0,
        });
        await col('pieceGlazes').doc('pg-other').set({
          'pieceId': 'p1',
          'glazeOptionId': 'g2',
          'sortOrder': 1,
        });

        await syncService.pushDeletion(_uid, 'glazes', 'g1');

        final glazeDoc = await col('glazes').doc('g1').get();
        expect((glazeDoc.data() as Map)['deletedAt'], isNotNull);
        final remaining = await col('pieceGlazes').get();
        expect(remaining.docs.map((d) => d.id), ['pg-other']);
      },
    );

    test('deletes orphaned pieceTags docs when tombstoning a tag', () async {
      await col('tags').doc('t1').set({'name': 'Gift'});
      await col(
        'pieceTags',
      ).doc('pt-1').set({'pieceId': 'p1', 'tagOptionId': 't1', 'sortOrder': 0});
      await col('pieceTags').doc('pt-other').set({
        'pieceId': 'p1',
        'tagOptionId': 't2',
        'sortOrder': 1,
      });

      await syncService.pushDeletion(_uid, 'tags', 't1');

      final tagDoc = await col('tags').doc('t1').get();
      expect((tagDoc.data() as Map)['deletedAt'], isNotNull);
      final remaining = await col('pieceTags').get();
      expect(remaining.docs.map((d) => d.id), ['pt-other']);
    });
  });

  group('pushPieceDeletion', () {
    test('marks piece and its photos as deleted, removes junctions', () async {
      // Set up remote data
      await col(
        'pieces',
      ).doc('p1').set({'title': 'Bowl', 'updatedAt': Timestamp.now()});
      await col(
        'photos',
      ).doc('ph1').set({'pieceId': 'p1', 'updatedAt': Timestamp.now()});
      await col(
        'photos',
      ).doc('ph2').set({'pieceId': 'p1', 'updatedAt': Timestamp.now()});
      await col(
        'pieceGlazes',
      ).doc('pg1').set({'pieceId': 'p1', 'glazeOptionId': 'g1'});
      await col(
        'pieceTags',
      ).doc('pt1').set({'pieceId': 'p1', 'tagOptionId': 't1'});

      await syncService.pushPieceDeletion(_uid, 'p1');

      // Piece should have deletedAt
      final pieceDoc = await col('pieces').doc('p1').get();
      expect((pieceDoc.data() as Map)['deletedAt'], isNotNull);

      // Photos should have deletedAt
      final photo1 = await col('photos').doc('ph1').get();
      expect((photo1.data() as Map)['deletedAt'], isNotNull);

      // Junction rows should be deleted entirely
      final glazeSnap = await col(
        'pieceGlazes',
      ).where('pieceId', isEqualTo: 'p1').get();
      expect(glazeSnap.docs, isEmpty);

      final tagSnap = await col(
        'pieceTags',
      ).where('pieceId', isEqualTo: 'p1').get();
      expect(tagSnap.docs, isEmpty);
    });
  });

  group('cloud photo deletion reaches Cloud Storage', () {
    const object = 'users/$_uid/photos/p1/ph1.jpg';
    late _ScriptedStorage scripted;
    late SyncService service;

    setUp(() {
      scripted = _ScriptedStorage();
      scripted.storedDataMap[object] = Uint8List.fromList([1]);
      service = SyncService(db, firestore, scripted);
    });

    test('a single photo deletion deletes its object and tombstones its '
        'metadata', () async {
      await col('photos').doc('ph1').set({'pieceId': 'p1'});

      await service.pushPhotoDeletion(_uid, 'ph1', pieceId: 'p1');

      expect(scripted.storedDataMap, isNot(contains(object)));
      final data = (await col('photos').doc('ph1').get()).data() as Map;
      expect(data['deletedAt'], isNotNull);
    });

    test('an entry queued before deletions named the piece finds the object '
        'through the metadata', () async {
      await col('photos').doc('ph1').set({'pieceId': 'p1'});

      await service.pushPhotoDeletion(_uid, 'ph1');

      expect(scripted.storedDataMap, isNot(contains(object)));
    });

    test('an object that is already gone counts as deleted, so a retry '
        'converges', () async {
      scripted.deleteFailures[object] = FirebaseException(
        plugin: 'firebase_storage',
        code: 'object-not-found',
      );

      await service.pushPhotoDeletion(_uid, 'ph1', pieceId: 'p1');

      final data = (await col('photos').doc('ph1').get()).data() as Map;
      expect(data['deletedAt'], isNotNull);
    });

    test(
      'any other Storage failure propagates, keeping the entry queued',
      () async {
        scripted.deleteFailures[object] = FirebaseException(
          plugin: 'firebase_storage',
          code: 'unavailable',
        );

        await expectLater(
          service.pushPhotoDeletion(_uid, 'ph1', pieceId: 'p1'),
          throwsA(
            isA<FirebaseException>().having(
              (e) => e.code,
              'code',
              'unavailable',
            ),
          ),
        );
        expect(scripted.storedDataMap, contains(object));
      },
    );

    test('a piece deletion no longer swallows a Storage failure', () async {
      await col('pieces').doc('p1').set({'title': 'Bowl'});
      await col('photos').doc('ph1').set({'pieceId': 'p1'});
      scripted.deleteFailures[object] = FirebaseException(
        plugin: 'firebase_storage',
        code: 'unavailable',
      );

      await expectLater(
        service.pushPieceDeletion(_uid, 'p1'),
        throwsA(isA<FirebaseException>()),
      );
    });

    test('a piece deletion deletes each photo object', () async {
      await col('pieces').doc('p1').set({'title': 'Bowl'});
      await col('photos').doc('ph1').set({'pieceId': 'p1'});

      await service.pushPieceDeletion(_uid, 'p1');

      expect(scripted.storedDataMap, isNot(contains(object)));
    });

    test('account deletion removes every object at any depth', () async {
      scripted.storedDataMap['users/$_uid/stray.bin'] = Uint8List(1);
      scripted.storedDataMap['users/$_uid/a/b/c/d.jpg'] = Uint8List(1);
      scripted.storedDataMap['users/other/photos/p/x.jpg'] = Uint8List(1);

      await service.deleteCloudData(_uid);

      expect(scripted.storedDataMap.keys, ['users/other/photos/p/x.jpg']);
    });

    test('account deletion removes users/{uid}/diagnostics/photo_health '
        'and leaves other accounts untouched', () async {
      await firestore.doc('users/$_uid/diagnostics/photo_health').set({
        'totalPhotos': 4,
        'allVisible': true,
      });
      await firestore.doc('users/other/diagnostics/photo_health').set({
        'totalPhotos': 2,
        'allVisible': true,
      });

      await service.deleteCloudData(_uid);

      final deletedDoc = await firestore
          .doc('users/$_uid/diagnostics/photo_health')
          .get();
      final otherDoc = await firestore
          .doc('users/other/diagnostics/photo_health')
          .get();
      expect(deletedDoc.exists, isFalse);
      expect(otherDoc.exists, isTrue);
    });

    test('account deletion fails when Storage cleanup fails, rather than '
        'reporting the photos deleted', () async {
      scripted.listFailure = FirebaseException(
        plugin: 'firebase_storage',
        code: 'unavailable',
      );

      await expectLater(
        service.deleteCloudData(_uid),
        throwsA(isA<FirebaseException>()),
      );
    });
  });

  // ── Pull tests ─────────────────────────────────

  group('pullAll', () {
    test('inserts remote pieces into local DB', () async {
      final now = DateTime(2025, 6, 1);
      await col('pieces').doc('p1').set({
        'title': 'Remote Bowl',
        'stage': 'glazed',
        'clayType': 'Stoneware',
        'notes': null,
        'coverPhotoId': null,
        'isArchived': false,
        'createdAt': Timestamp.fromDate(now),
        'updatedAt': Timestamp.fromDate(now),
      });

      await syncService.pullAll(_uid);

      final piece = await db.piecesDao.getPieceById('p1');
      expect(piece, isNotNull);
      expect(piece!.title, 'Remote Bowl');
      expect(piece.stage, 'glazed');
      expect(piece.clayType, 'Stoneware');
    });

    test('pulls displayDate from remote piece', () async {
      final displayDate = DateTime(2025, 5, 20, 14, 0);
      final now = DateTime(2025, 6, 1);
      await col('pieces').doc('p-dd').set({
        'title': 'Bowl with date',
        'stage': null,
        'clayType': null,
        'notes': null,
        'coverPhotoId': null,
        'isArchived': false,
        'displayDate': Timestamp.fromDate(displayDate),
        'createdAt': Timestamp.fromDate(now),
        'updatedAt': Timestamp.fromDate(now),
      });

      await syncService.pullAll(_uid);

      final piece = await db.piecesDao.getPieceById('p-dd');
      expect(piece, isNotNull);
      expect(piece!.displayDate, displayDate);
    });

    test('pulls piece with null displayDate', () async {
      final now = DateTime(2025, 6, 1);
      await col('pieces').doc('p-nd').set({
        'title': 'No display date',
        'stage': null,
        'clayType': null,
        'notes': null,
        'coverPhotoId': null,
        'isArchived': false,
        'createdAt': Timestamp.fromDate(now),
        'updatedAt': Timestamp.fromDate(now),
      });

      await syncService.pullAll(_uid);

      final piece = await db.piecesDao.getPieceById('p-nd');
      expect(piece, isNotNull);
      expect(piece!.displayDate, isNull);
    });

    test('updates displayDate when remote is newer', () async {
      final oldTime = DateTime(2025, 1, 1);
      await db.piecesDao.insertPiece(
        PiecesCompanion(
          id: const Value('p-upd'),
          title: const Value('Old'),
          createdAt: Value(oldTime),
          updatedAt: Value(oldTime),
        ),
      );

      final newTime = DateTime(2025, 6, 1);
      final displayDate = DateTime(2025, 4, 10);
      await col('pieces').doc('p-upd').set({
        'title': 'Updated',
        'stage': null,
        'clayType': null,
        'notes': null,
        'coverPhotoId': null,
        'isArchived': false,
        'displayDate': Timestamp.fromDate(displayDate),
        'createdAt': Timestamp.fromDate(oldTime),
        'updatedAt': Timestamp.fromDate(newTime),
      });

      await syncService.pullAll(_uid);

      final piece = await db.piecesDao.getPieceById('p-upd');
      expect(piece!.displayDate, displayDate);
    });

    test('inserts remote clays, glazes, and tags into local DB', () async {
      final now = Timestamp.fromDate(DateTime(2025, 1, 1));
      await col('clays').doc('c1').set({
        'name': 'Porcelain',
        'sortOrder': 0,
        'createdAt': now,
        'updatedAt': now,
      });
      await col('glazes').doc('g1').set({
        'name': 'Celadon',
        'sortOrder': 1,
        'createdAt': now,
        'updatedAt': now,
      });
      await col('tags').doc('t1').set({
        'name': 'Gift',
        'color': '#FF0000',
        'sortOrder': 2,
        'createdAt': now,
        'updatedAt': now,
      });

      await syncService.pullAll(_uid);

      final clays = await db.materialsDao.getAllClays();
      expect(clays.length, 1);
      expect(clays.first.name, 'Porcelain');

      final glazes = await db.materialsDao.getAllGlazes();
      expect(glazes.length, 1);
      expect(glazes.first.name, 'Celadon');

      final tags = await db.materialsDao.getAllTags();
      expect(tags.length, 1);
      expect(tags.first.name, 'Gift');
      expect(tags.first.color, '#FF0000');
    });

    test('updates existing piece when remote is newer', () async {
      // Insert local piece with old timestamp
      final oldTime = DateTime(2025, 1, 1);
      await db.piecesDao.insertPiece(
        PiecesCompanion(
          id: const Value('p1'),
          title: const Value('Old Title'),
          createdAt: Value(oldTime),
          updatedAt: Value(oldTime),
        ),
      );

      // Remote has newer timestamp
      final newTime = DateTime(2025, 6, 1);
      await col('pieces').doc('p1').set({
        'title': 'Updated Title',
        'stage': null,
        'clayType': null,
        'notes': null,
        'coverPhotoId': null,
        'isArchived': false,
        'createdAt': Timestamp.fromDate(oldTime),
        'updatedAt': Timestamp.fromDate(newTime),
      });

      await syncService.pullAll(_uid);

      final piece = await db.piecesDao.getPieceById('p1');
      expect(piece!.title, 'Updated Title');
    });

    test('replaces a piece with nothing queued even when its local stamp is '
        'later than the cloud copy\'s', () async {
      final newTime = DateTime(2025, 6, 1);
      await db.piecesDao.insertPiece(
        PiecesCompanion(
          id: const Value('p1'),
          title: const Value('Local Title'),
          createdAt: Value(newTime),
          updatedAt: Value(newTime),
        ),
      );

      // Remote has older timestamp
      final oldTime = DateTime(2025, 1, 1);
      await col('pieces').doc('p1').set({
        'title': 'Old Remote Title',
        'stage': null,
        'clayType': null,
        'notes': null,
        'coverPhotoId': null,
        'isArchived': false,
        'createdAt': Timestamp.fromDate(oldTime),
        'updatedAt': Timestamp.fromDate(oldTime),
      });

      await syncService.pullAll(_uid);

      final piece = await db.piecesDao.getPieceById('p1');
      expect(piece!.title, 'Old Remote Title');
    });

    test('downloads no photos; the incremental pull after it does', () async {
      final downloads = _DownloadCountingStorage();
      final service = SyncService(db, firestore, downloads);
      await insertPiece(id: 'p1');
      await col('photos').doc('ph1').set({
        'pieceId': 'p1',
        'cloudUrl': 'https://example.test/ph1.jpg',
        'dateTaken': Timestamp.fromDate(DateTime(2025)),
        'createdAt': Timestamp.fromDate(DateTime(2025)),
        'sortOrder': 0,
        'updatedAt': Timestamp.fromDate(DateTime(2025)),
      });

      await service.pullAll(_uid);
      expect(await db.photosDao.getPhotoById('ph1'), isNotNull);
      expect(
        downloads.lookups,
        isEmpty,
        reason: 'the snapshot staged after a full pull must not wait on these',
      );

      await service.pullChangedSince(_uid);
      expect(downloads.lookups, ['https://example.test/ph1.jpg']);
    });

    test('updates existing photo dateTaken from remote Timestamp (including '
        'UTC normalization)', () async {
      await insertPiece(id: 'p1');
      final originalDate = DateTime(2025, 1, 10, 9, 0);
      await db.photosDao.insertPhoto(
        PhotosCompanion(
          id: const Value('ph1'),
          pieceId: const Value('p1'),
          localPath: const Value('photos/p1/ph1.jpg'),
          cloudUrl: const Value('https://example.test/ph1.jpg'),
          dateTaken: Value(originalDate),
          createdAt: Value(originalDate),
          sortOrder: const Value(0),
        ),
      );

      final updatedUtc = DateTime.utc(2025, 5, 20, 14, 30, 15);
      await col('photos').doc('ph1').set({
        'pieceId': 'p1',
        'cloudUrl': 'https://example.test/ph1.jpg',
        'dateTaken': Timestamp.fromDate(updatedUtc),
        'createdAt': Timestamp.fromDate(originalDate),
        'sortOrder': 2,
        'updatedAt': Timestamp.fromDate(DateTime(2025, 6, 1)),
      });

      await syncService.pullAll(_uid);

      final photo = (await db.photosDao.getPhotoById('ph1'))!;
      expect(photo.dateTaken.isAtSameMomentAs(updatedUtc), isTrue);
      expect(photo.dateTaken, updatedUtc.toLocal());
      expect(photo.sortOrder, 2);
    });

    test('preserves existing local dateTaken when a legacy remote photo doc '
        'omits or nulls dateTaken', () async {
      await insertPiece(id: 'p1');
      final localDate1 = DateTime(2025, 2, 14, 12, 0);
      final localDate2 = DateTime(2025, 3, 18, 15, 0);
      await db.photosDao.insertPhoto(
        PhotosCompanion(
          id: const Value('ph-absent'),
          pieceId: const Value('p1'),
          localPath: const Value('photos/p1/ph-absent.jpg'),
          dateTaken: Value(localDate1),
          createdAt: Value(localDate1),
          sortOrder: const Value(0),
        ),
      );
      await db.photosDao.insertPhoto(
        PhotosCompanion(
          id: const Value('ph-null'),
          pieceId: const Value('p1'),
          localPath: const Value('photos/p1/ph-null.jpg'),
          dateTaken: Value(localDate2),
          createdAt: Value(localDate2),
          sortOrder: const Value(1),
        ),
      );

      await col('photos').doc('ph-absent').set({
        'pieceId': 'p1',
        'cloudUrl': 'https://example.test/ph-absent.jpg',
        'createdAt': Timestamp.fromDate(localDate1),
        'sortOrder': 3,
        'updatedAt': Timestamp.fromDate(DateTime(2025, 6, 1)),
      });
      await col('photos').doc('ph-null').set({
        'pieceId': 'p1',
        'cloudUrl': 'https://example.test/ph-null.jpg',
        'dateTaken': null,
        'createdAt': Timestamp.fromDate(localDate2),
        'sortOrder': 4,
        'updatedAt': Timestamp.fromDate(DateTime(2025, 6, 1)),
      });

      await syncService.pullAll(_uid);

      final absentPhoto = (await db.photosDao.getPhotoById('ph-absent'))!;
      expect(absentPhoto.dateTaken, localDate1);
      expect(absentPhoto.cloudUrl, 'https://example.test/ph-absent.jpg');
      expect(absentPhoto.sortOrder, 3);

      final nullPhoto = (await db.photosDao.getPhotoById('ph-null'))!;
      expect(nullPhoto.dateTaken, localDate2);
      expect(nullPhoto.cloudUrl, 'https://example.test/ph-null.jpg');
      expect(nullPhoto.sortOrder, 4);
    });

    test('handles remotely deleted docs by removing from local DB', () async {
      // Insert local piece
      await insertPiece(id: 'p1', title: 'To Delete');

      // Remote has deletedAt set
      await col('pieces').doc('p1').set({
        'title': 'To Delete',
        'deletedAt': Timestamp.now(),
        'updatedAt': Timestamp.now(),
        'createdAt': Timestamp.now(),
      });

      await syncService.pullAll(_uid);

      final piece = await db.piecesDao.getPieceById('p1');
      expect(piece, isNull);
    });

    test('merges remote piece glazes into local junction table', () async {
      // Set up local piece and glazes
      await insertPiece(id: 'p1');
      await insertGlaze(id: 'g1', name: 'Celadon');
      await insertGlaze(id: 'g2', name: 'Tenmoku');

      // Remote junction rows
      await col(
        'pieceGlazes',
      ).doc('j1').set({'pieceId': 'p1', 'glazeOptionId': 'g2', 'sortOrder': 0});
      await col(
        'pieceGlazes',
      ).doc('j2').set({'pieceId': 'p1', 'glazeOptionId': 'g1', 'sortOrder': 1});

      await syncService.pullAll(_uid);

      final glazes = await db.materialsDao.getGlazesForPiece('p1');
      // Should be sorted by sortOrder: g2 first, then g1
      expect(glazes.map((g) => g.id).toList(), ['g2', 'g1']);
    });

    test('a full pull leaves lastPulledAt unset; the incremental pull after '
        'it saves it', () async {
      await syncService.pullAll(_uid);
      expect(
        await syncService.getLastPulledAt(_uid),
        isNull,
        reason: 'the snapshot a full pull trims is not queued yet',
      );

      await syncService.pullChangedSince(_uid);

      final lastPulled = await syncService.getLastPulledAt(_uid);
      expect(lastPulled, isNotNull);
      expect(
        lastPulled!.difference(DateTime.now()).inSeconds.abs(),
        lessThan(5),
      );
    });
  });

  group('pullChangedSince', () {
    Future<void> remotePiece(String id, DateTime updatedAt) =>
        col('pieces').doc(id).set({
          'title': id,
          'isArchived': false,
          'createdAt': Timestamp.fromDate(updatedAt),
          'updatedAt': Timestamp.fromDate(updatedAt),
        });

    test(
      'only pulls docs with updatedAt after the collection\'s watermark',
      () async {
        await remotePiece('seen', DateTime(2025, 3, 1));
        await syncService.pullAll(_uid);

        // Stamped behind the watermark the pull saved, and ahead of it.
        await remotePiece('old', DateTime(2025, 2, 1));
        await remotePiece('new', DateTime(2025, 4, 1));
        await syncService.pullChangedSince(_uid);

        expect(await db.piecesDao.getPieceById('old'), isNull);
        expect((await db.piecesDao.getPieceById('new'))!.title, 'new');
      },
    );

    test('handles remote deletions in incremental pull', () async {
      await insertPiece(id: 'p1');

      final after = DateTime(2025, 4, 1);
      await col('pieces').doc('p1').set({
        'deletedAt': Timestamp.fromDate(after),
        'updatedAt': Timestamp.fromDate(after),
      });

      await syncService.pullChangedSince(_uid);

      expect(await db.piecesDao.getPieceById('p1'), isNull);
    });
  });

  // ── getLastPulledAt ────────────────────────────

  group('deleteLocalData rotates the database key', () {
    late FakeSecureStoragePlatform platform;
    late _RekeyLog rekeys;
    late AppDatabase keyed;
    late SyncService service;

    setUp(() async {
      platform = FakeSecureStoragePlatform();
      FlutterSecureStoragePlatform.instance = platform;
      platform.values[_keyName] = _oldKey;
      platform.values[_markerName] = '2';
      rekeys = _RekeyLog();
      keyed = AppDatabase.forTesting(
        NativeDatabase.memory().interceptWith(rekeys),
      );
      service = SyncService(keyed, firestore, storage);
      await keyed.piecesDao.insertPiece(
        PiecesCompanion.insert(
          id: 'p1',
          title: const Value('Bowl'),
          stage: const Value('greenware'),
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );
    });

    tearDown(() => keyed.close());

    test(
      'rekeys the open database to a fresh key and stores that key',
      () async {
        await service.deleteLocalData();

        final stored = platform.values[_keyName];
        expect(stored, isNot(_oldKey));
        expect(stored, matches(RegExp(r'^[A-Za-z0-9]{32}$')));
        expect(platform.values[_markerName], '2');
        expect(rekeys.keys, [stored]);
        expect(await keyed.piecesDao.countPieces(), 0);
      },
    );

    test('a key-back that works still leaves the old key on the file, and '
        'says so rather than passing for a rotation', () async {
      platform.rejectWrite = (key, value) =>
          key == _keyName && value != _oldKey;

      await expectLater(
        service.deleteLocalData(),
        throwsA(isA<LocalDeviceNotSecuredException>()),
        reason:
            'the designed fallback leaves exactly the state a refused rekey '
            "does, so the leaving user's passphrase still opens whatever the "
            'next person makes here',
      );

      expect(platform.values[_keyName], _oldKey);
      expect(rekeys.keys, hasLength(2));
      expect(rekeys.keys.first, isNot(_oldKey));
      expect(rekeys.keys.last, _oldKey);
      expect(await keyed.piecesDao.countPieces(), 0);
    });

    test(
      'when no key can be stored at all, the file is keyed back and the '
      'erase is reported as failed rather than left with the keys disagreeing',
      () async {
        platform.writeFailure = PlatformException(code: 'full');
        final photosDir = Directory('${docsDir.path}/photos')
          ..createSync(recursive: true);
        File('${photosDir.path}/piece-a.jpg').writeAsBytesSync([1, 2, 3]);
        final transferBackup = TransferKeyBackup.fileFor(docsDir)
          ..writeAsBytesSync([4, 5, 6]);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(SyncService.localDataOwnerKey, _uid);
        await prefs.setInt('${SyncService.lastPulledAtPrefix}$_uid', 1);

        await expectLater(
          service.deleteLocalData(),
          throwsA(isA<LocalDeviceNotSecuredException>()),
          reason:
              'its own type, so no caller can report a complete wipe as '
              '"nothing was deleted"',
        );

        expect(platform.values[_keyName], _oldKey);
        expect(rekeys.keys.last, _oldKey);

        // The report comes last. A key store that cannot be written must not
        // strand the photographs the confirmation promised to delete, nor the
        // ownership stamp that decides whether the next account is refused —
        // the retry would hit the same broken key store and skip them again.
        expect(photosDir.existsSync(), isFalse);
        expect(transferBackup.existsSync(), isFalse);
        expect(await service.getLastPulledAt(_uid), isNull);
        expect(prefs.getString(SyncService.localDataOwnerKey), isNull);
      },
    );

    test(
      'a rekey the database refuses is reported, not passed off as rotated',
      () async {
        rekeys.failure = Exception('the database refused the rekey');

        await expectLater(
          service.deleteLocalData(),
          throwsA(isA<LocalDeviceNotSecuredException>()),
          reason:
              'the file is still on the old key and the store still holds '
              'it — the state a failed key-back leaves, and the same report',
        );

        expect(platform.values[_keyName], _oldKey);
        expect(await keyed.piecesDao.countPieces(), 0);
      },
    );

    test(
      'a rotation and a transfer delete that both fail report both causes',
      () async {
        rekeys.failure = Exception('the database refused the rekey');
        TransferKeyBackup.fileFor(docsDir).writeAsBytesSync([1, 2, 3]);
        Process.runSync('chmod', ['500', docsDir.path]);
        addTearDown(() => Process.runSync('chmod', ['700', docsDir.path]));
        var deletionIsBlocked = false;
        try {
          TransferKeyBackup.fileFor(docsDir).deleteSync();
        } catch (_) {
          deletionIsBlocked = true;
        }
        if (!deletionIsBlocked) {
          markTestSkipped('the filesystem here does not enforce the mode bits');
          return;
        }

        Object? thrown;
        try {
          await service.deleteLocalData();
        } catch (e) {
          thrown = e;
        }

        expect(thrown, isA<LocalDeviceNotSecuredException>());
        final notSecured = thrown! as LocalDeviceNotSecuredException;
        expect(
          notSecured.causes,
          hasLength(2),
          reason:
              'reporting one of the two would drop the other from the error '
              'the caller records',
        );
        expect(
          notSecured.toString(),
          contains('the database refused the rekey'),
        );
      },
    );

    test('with no stored key there is nothing to rotate', () async {
      platform.values.clear();

      await service.deleteLocalData();

      expect(rekeys.keys, isEmpty);
      expect(platform.values, isEmpty);
    });
  });

  group('getLastPulledAt', () {
    test('returns null when no timestamp stored', () async {
      final result = await syncService.getLastPulledAt(_uid);
      expect(result, isNull);
    });

    test('returns stored timestamp after an incremental pull', () async {
      await syncService.pullChangedSince(_uid);

      final result = await syncService.getLastPulledAt(_uid);
      expect(result, isNotNull);
    });

    test('is per-user', () async {
      await syncService.pullChangedSince(_uid);

      final other = await syncService.getLastPulledAt('other-user');
      expect(other, isNull);
    });
  });

  // ── deleteLocalData ────────────────────────────

  group('deleteLocalData', () {
    test('leaves no junction tombstones behind', () async {
      await insertPiece(id: 'p1');
      await insertGlaze(id: 'g1', name: 'Celadon');
      await db.materialsDao.setGlazesForPiece('p1', ['g1']);
      // Removing the glaze writes a tombstone row that the sync pushes later.
      await db.materialsDao.setGlazesForPiece('p1', []);
      expect(await db.select(db.deletedJunctions).get(), isNotEmpty);

      await syncService.deleteLocalData();

      expect(await db.select(db.deletedJunctions).get(), isEmpty);
      expect(await db.select(db.pieceGlazes).get(), isEmpty);
    });

    test('clears every pull watermark, not just the current uid', () async {
      await syncService.pullChangedSince(_uid);
      await syncService.pullChangedSince('other-user');
      expect(await syncService.getLastPulledAt(_uid), isNotNull);

      await syncService.deleteLocalData();

      // A surviving watermark would send the returning account down the
      // incremental branch, which never re-downloads what was deleted here.
      expect(await syncService.getLastPulledAt(_uid), isNull);
      expect(await syncService.getLastPulledAt('other-user'), isNull);
    });

    test('clears any deferred orphan-photo sweep flag', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(OrphanPhotoSweeper.deferSweepUntilSyncKey, true);

      await syncService.deleteLocalData();

      expect(prefs.getBool(OrphanPhotoSweeper.deferSweepUntilSyncKey), isNull);
    });

    test('waits for an in-flight orphan sweep to unwind before deleting '
        'Documents/photos and clears pending cleanup on success', () async {
      final photoPaths = PhotoPaths(docsDir.path);
      final orphan1 = photoPaths.mainFile('p1', 'o1')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1, 2, 3]);
      final orphan2 = photoPaths.mainFile('p1', 'o2')
        ..createSync(recursive: true)
        ..writeAsBytesSync([4, 5, 6]);

      final deleteStarted = Completer<void>();
      final releaseDelete = Completer<void>();
      var deleteCalls = 0;

      final sweeper = OrphanPhotoSweeper(
        telemetry: TelemetryService(isFirebaseReady: () => false),
        deleteFile: (file) async {
          deleteCalls++;
          if (!deleteStarted.isCompleted) {
            deleteStarted.complete();
            await releaseDelete.future;
          }
          await file.delete();
        },
      );
      sweeper.markPendingCleanup();

      final coordinatedSync = SyncService(
        db,
        firestore,
        storage,
        orphanSweeper: sweeper,
      );

      final sweepFuture = sweeper.sweep(db: db, photoPaths: photoPaths);
      await deleteStarted.future;

      var wipeCompleted = false;
      final wipeFuture = coordinatedSync.deleteLocalData().whenComplete(
        () => wipeCompleted = true,
      );

      await Future<void>.delayed(Duration.zero);
      expect(sweeper.isPaused, isTrue);
      expect(wipeCompleted, isFalse);
      expect(Directory(p.join(docsDir.path, 'photos')).existsSync(), isTrue);

      releaseDelete.complete();
      await wipeFuture;
      final sweepResult = await sweepFuture;

      expect(sweepResult.skipped, isTrue);
      expect(deleteCalls, 1);
      expect(orphan1.existsSync(), isFalse);
      expect(orphan2.existsSync(), isFalse);
      expect(Directory(p.join(docsDir.path, 'photos')).existsSync(), isFalse);
      expect(sweeper.isPaused, isFalse);
      expect(sweeper.hasPendingCleanup, isFalse);
    });
  });

  group('deleteLocalData reports a transfer backup it could not delete', () {
    test(
      'even with the file rekeyed, because that copy is what Settings '
      'reads to claim a passphrase is set — and the stamp still goes',
      () async {
        final platform = FakeSecureStoragePlatform();
        FlutterSecureStoragePlatform.instance = platform;
        platform.values[_keyName] = _oldKey;
        platform.values[_markerName] = '2';
        await insertPiece(id: 'piece-a', title: 'Mug');
        TransferKeyBackup.fileFor(docsDir).writeAsBytesSync([1, 2, 3]);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(SyncService.localDataOwnerKey, _uid);

        // Take away the parent's write permission so the backup cannot be
        // unlinked. Root ignores the mode bits, so check the setup bites.
        Process.runSync('chmod', ['500', docsDir.path]);
        addTearDown(() => Process.runSync('chmod', ['700', docsDir.path]));
        var deletionIsBlocked = false;
        try {
          TransferKeyBackup.fileFor(docsDir).deleteSync();
        } catch (_) {
          deletionIsBlocked = true;
        }
        if (!deletionIsBlocked) {
          markTestSkipped('the filesystem here does not enforce the mode bits');
          return;
        }

        await expectLater(
          syncService.deleteLocalData(),
          throwsA(isA<LocalDeviceNotSecuredException>()),
          reason:
              'the next person would be shown a transfer passphrase they never '
              'chose, over a file only the erase ever removes',
        );

        expect(
          platform.values[_keyName],
          isNot(_oldKey),
          reason: 'the rotation itself worked; only the file outlived it',
        );
        // Raised last, so the clears after it ran: an ownership stamp left on
        // an emptied device refuses the next account for nothing.
        expect(await db.select(db.pieces).get(), isEmpty);
        expect(prefs.getString(SyncService.localDataOwnerKey), isNull);
        expect(prefs.getBool(SyncService.deviceContestedKey), isNull);
      },
    );
  });

  group('deleteLocalData reports a photo wipe it could not finish', () {
    test(
      'an undeletable photo directory fails the wipe instead of passing',
      () async {
        final photosDir = Directory('${docsDir.path}/photos')
          ..createSync(recursive: true);
        File('${photosDir.path}/piece-a.jpg').writeAsBytesSync([1, 2, 3]);

        // Take away the parent's write permission so the directory cannot be
        // unlinked. Root ignores the mode bits, so the test verifies the setup
        // actually bites before asserting anything about it.
        Process.runSync('chmod', ['500', docsDir.path]);
        addTearDown(() => Process.runSync('chmod', ['700', docsDir.path]));
        var deletionIsBlocked = false;
        try {
          photosDir.deleteSync(recursive: true);
        } catch (_) {
          deletionIsBlocked = true;
        }
        if (!deletionIsBlocked) {
          markTestSkipped('the filesystem here does not enforce the mode bits');
          return;
        }

        await expectLater(
          syncService.deleteLocalData(),
          throwsA(isA<LocalPhotoWipeException>()),
          reason:
              'the confirmation the user answered promises every photo on this '
              'device is deleted, so an erase that left them behind must not '
              'come back as done',
        );
        expect(
          photosDir.existsSync(),
          isTrue,
          reason: 'and the photos really are still here, which is the point',
        );
      },
    );

    test(
      'the rest of the wipe still runs before the failure surfaces',
      () async {
        await insertPiece(id: 'piece-a', title: 'Mug');
        final photosDir = Directory('${docsDir.path}/photos')
          ..createSync(recursive: true);
        File('${photosDir.path}/piece-a.jpg').writeAsBytesSync([1, 2, 3]);

        Process.runSync('chmod', ['500', docsDir.path]);
        addTearDown(() => Process.runSync('chmod', ['700', docsDir.path]));
        var deletionIsBlocked = false;
        try {
          photosDir.deleteSync(recursive: true);
        } catch (_) {
          deletionIsBlocked = true;
        }
        if (!deletionIsBlocked) {
          markTestSkipped('the filesystem here does not enforce the mode bits');
          return;
        }

        await expectLater(
          syncService.deleteLocalData(),
          throwsA(isA<LocalPhotoWipeException>()),
        );

        // The wipe is best-effort; only the reporting is not. Giving up at the
        // photos would strand the rows and the ownership stamp, and the stamp is
        // what decides whether the next account is refused.
        expect(await db.select(db.pieces).get(), isEmpty);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString(SyncService.localDataOwnerKey), isNull);
        expect(prefs.getBool(SyncService.deviceContestedKey), isNull);
      },
    );
  });

  group('photo path relocation and cloud recovery', () {
    Future<Uint8List> passthroughThumb(
      Uint8List input, {
      int quality = 60,
      int minWidth = 300,
      int minHeight = 300,
    }) async => Uint8List.fromList([0xAA, ...input]);

    test(
      'container UUID change: unuploaded photo with stale absolute path is '
      'still counted as pending, included in fullUploadEntries, and uploaded',
      () async {
        await insertPiece(id: 'p1');
        // Actual file lives inside the current container (docsDir), while
        // SQLite still holds the pre-update iOS container UUID.
        final currentFile =
            File(p.join(docsDir.path, 'photos', 'p1', 'ph1.jpg'))
              ..createSync(recursive: true)
              ..writeAsBytesSync(makeValidJpegBytes());
        final now = DateTime(2026);
        await db.photosDao.insertPhoto(
          PhotosCompanion(
            id: const Value('ph1'),
            pieceId: const Value('p1'),
            localPath: const Value(
              '/var/mobile/Containers/Data/Application/OLD-UUID/Documents/photos/p1/ph1.jpg',
            ),
            thumbnailPath: const Value(
              '/var/mobile/Containers/Data/Application/OLD-UUID/Documents/photos/p1/ph1_thumb.jpg',
            ),
            dateTaken: Value(now),
            createdAt: Value(now),
          ),
        );
        await col('photos').doc('ph1').set({'pieceId': 'p1'});

        expect(await syncService.pendingPhotoUploadIds(), {'ph1'});
        final fullEntries = await syncService.fullUploadEntries(_uid);
        expect(
          fullEntries,
          contains(
            const SyncQueueEntry(
              operation: SyncOperation.pushPhotoFile,
              entityId: 'ph1',
            ),
          ),
        );

        await syncService.uploadPhotoFile(_uid, 'ph1');

        const storagePath = 'users/$_uid/photos/p1/ph1.jpg';
        expect(
          storage.storedDataMap[storagePath],
          currentFile.readAsBytesSync(),
        );
        expect((await db.photosDao.getPhotoById('ph1'))!.cloudUrl, isNotNull);
        expect(
          ((await col('photos').doc('ph1').get()).data() as Map)['cloudUrl'],
          isNotNull,
        );
      },
    );

    test('container UUID change: pullChangedSince reuses the local file in the '
        'new container, repairs stored paths to relative, and regenerates a '
        'missing thumbnail without hitting Cloud Storage', () async {
      final downloads = _DownloadCountingStorage();
      final service = SyncService(
        db,
        firestore,
        downloads,
        photoPaths: PhotoPaths(docsDir.path),
        compress: passthroughThumb,
      );
      await insertPiece(id: 'p1');
      File(p.join(docsDir.path, 'photos', 'p1', 'ph1.jpg'))
        ..createSync(recursive: true)
        ..writeAsBytesSync([9, 8, 7]);
      final now = DateTime(2026);
      await db.photosDao.insertPhoto(
        PhotosCompanion(
          id: const Value('ph1'),
          pieceId: const Value('p1'),
          localPath: const Value(
            '/var/mobile/Containers/Data/Application/OLD-UUID/Documents/photos/p1/ph1.jpg',
          ),
          thumbnailPath: const Value(
            '/var/mobile/Containers/Data/Application/OLD-UUID/Documents/photos/p1/ph1_thumb.jpg',
          ),
          cloudUrl: const Value('https://example.test/ph1.jpg'),
          dateTaken: Value(now),
          createdAt: Value(now),
        ),
      );

      await service.pullChangedSince(_uid);

      expect(
        downloads.lookups,
        isEmpty,
        reason: 'local file already exists in the current container',
      );
      final updated = (await db.photosDao.getPhotoById('ph1'))!;
      expect(updated.localPath, 'photos/p1/ph1.jpg');
      expect(updated.thumbnailPath, 'photos/p1/ph1_thumb.jpg');
      final thumbFile = File(
        p.join(docsDir.path, 'photos', 'p1', 'ph1_thumb.jpg'),
      );
      expect(thumbFile.existsSync(), isTrue);
      expect(thumbFile.readAsBytesSync(), [0xAA, 9, 8, 7]);
    });

    test('recovers an orphaned Cloud Storage photo whose Firestore cloudUrl is '
        'null, writes relative paths, restores cloudUrl locally, and queues '
        'a metadata push to heal Firestore', () async {
      final queue = SyncQueue();
      final trigger = SyncTrigger(queue);
      final storageWithFile = _ScriptedStorage();
      final bytes = Uint8List.fromList([11, 22, 33]);
      await storageWithFile
          .ref(SyncService.photoStoragePath(_uid, 'p1', 'ph1'))
          .putData(bytes);

      final reported = <(Object, String)>[];
      TelemetryService makeTelemetry() => TelemetryService(
        isFirebaseReady: () => true,
        log: (_) {},
        recordError:
            (
              error,
              stack, {
              required String reason,
              required Iterable<Object> information,
              required bool fatal,
            }) => reported.add((error, reason)),
      );
      final service = SyncService(
        db,
        firestore,
        storageWithFile,
        queue: queue,
        trigger: trigger,
        photoPaths: PhotoPaths(docsDir.path),
        compress: passthroughThumb,
        telemetry: makeTelemetry(),
      );
      await insertPiece(id: 'p1');
      final now = DateTime(2026);
      await db.photosDao.insertPhoto(
        PhotosCompanion(
          id: const Value('ph1'),
          pieceId: const Value('p1'),
          localPath: const Value('photos/p1/ph1.jpg'),
          cloudUrl: const Value(null),
          dateTaken: Value(now),
          createdAt: Value(now),
        ),
      );

      await service.pullChangedSince(_uid);

      expect(reported, isEmpty);
      final mainFile = File(p.join(docsDir.path, 'photos', 'p1', 'ph1.jpg'));
      final thumbFile = File(
        p.join(docsDir.path, 'photos', 'p1', 'ph1_thumb.jpg'),
      );
      expect(mainFile.existsSync(), isTrue);
      expect(mainFile.readAsBytesSync(), bytes);
      expect(thumbFile.existsSync(), isTrue);
      expect(thumbFile.readAsBytesSync(), [0xAA, 11, 22, 33]);

      final updated = (await db.photosDao.getPhotoById('ph1'))!;
      expect(updated.localPath, 'photos/p1/ph1.jpg');
      expect(updated.thumbnailPath, 'photos/p1/ph1_thumb.jpg');
      expect(updated.cloudUrl, isNotNull);
      expect(await queue.getAll(), [
        const SyncQueueEntry(
          operation: SyncOperation.pushPhoto,
          entityId: 'ph1',
        ),
      ]);
    });

    test('probing Storage for a null-cloudUrl photo that is genuinely absent '
        '(object-not-found) stays silent and reports no error', () async {
      final scripted = _ScriptedStorage();
      scripted.getDataFailures[SyncService.photoStoragePath(
        _uid,
        'p1',
        'ph1',
      )] = FirebaseException(
        plugin: 'firebase_storage',
        code: 'object-not-found',
      );

      final reported = <(Object, String)>[];
      final service = SyncService(
        db,
        firestore,
        scripted,
        photoPaths: PhotoPaths(docsDir.path),
        compress: passthroughThumb,
        telemetry: TelemetryService(
          isFirebaseReady: () => true,
          log: (_) {},
          recordError:
              (
                error,
                stack, {
                required String reason,
                required Iterable<Object> information,
                required bool fatal,
              }) => reported.add((error, reason)),
        ),
      );
      await insertPiece(id: 'p1');
      final now = DateTime(2026);
      await db.photosDao.insertPhoto(
        PhotosCompanion(
          id: const Value('ph1'),
          pieceId: const Value('p1'),
          localPath: const Value('photos/p1/ph1.jpg'),
          cloudUrl: const Value(null),
          dateTaken: Value(now),
          createdAt: Value(now),
        ),
      );

      await service.pullChangedSince(_uid);

      expect(reported, isEmpty);
      expect((await db.photosDao.getPhotoById('ph1'))!.cloudUrl, isNull);
    });

    test(
      'a real Storage download failure is reported via TelemetryService with '
      'sanitized low-cardinality context instead of being silently swallowed',
      () async {
        final scripted = _ScriptedStorage();
        final failure = FirebaseException(
          plugin: 'firebase_storage',
          code: 'unauthorized',
          message: 'App Check token rejected for users/$_uid/photos/p1/ph1.jpg',
        );
        final path = SyncService.photoStoragePath(_uid, 'p1', 'ph1');
        scripted.getDataFailures[path] = failure;
        final url = await scripted.ref(path).getDownloadURL();

        final reported = <(Object, String)>[];
        final service = SyncService(
          db,
          firestore,
          scripted,
          photoPaths: PhotoPaths(docsDir.path),
          compress: passthroughThumb,
          telemetry: TelemetryService(
            isFirebaseReady: () => true,
            log: (_) {},
            recordError:
                (
                  error,
                  stack, {
                  required String reason,
                  required Iterable<Object> information,
                  required bool fatal,
                }) => reported.add((error, reason)),
          ),
        );
        await insertPiece(id: 'p1');
        final now = DateTime(2026);
        await db.photosDao.insertPhoto(
          PhotosCompanion(
            id: const Value('ph1'),
            pieceId: const Value('p1'),
            localPath: const Value('photos/p1/ph1.jpg'),
            cloudUrl: Value(url),
            dateTaken: Value(now),
            createdAt: Value(now),
          ),
        );

        await service.pullChangedSince(_uid);

        expect(reported, hasLength(1));
        expect(reported.single.$2, 'photo.download');
        expect(
          reported.single.$1.toString(),
          'photo.download: FirebaseException(plugin=firebase_storage, code=unauthorized)',
        );
        expect(reported.single.$1.toString(), isNot(contains('ph1')));
        expect(reported.single.$1.toString(), isNot(contains(_uid)));
      },
    );

    test(
      'keeps the downloaded full-size photo when thumbnail generation fails, '
      'leaving thumbnailPath null so the UI falls back to the main image',
      () async {
        final scripted = _ScriptedStorage();
        final path = SyncService.photoStoragePath(_uid, 'p1', 'ph1');
        final bytes = Uint8List.fromList([5, 6, 7]);
        await scripted.ref(path).putData(bytes);
        final url = await scripted.ref(path).getDownloadURL();

        final reported = <String>[];
        final service = SyncService(
          db,
          firestore,
          scripted,
          photoPaths: PhotoPaths(docsDir.path),
          compress: (input, {quality = 60, minWidth = 300, minHeight = 300}) =>
              Future<Uint8List>.error(StateError('decoder failed')),
          telemetry: TelemetryService(
            isFirebaseReady: () => true,
            log: (_) {},
            recordError:
                (
                  error,
                  stack, {
                  required String reason,
                  required Iterable<Object> information,
                  required bool fatal,
                }) => reported.add(reason),
          ),
        );
        await insertPiece(id: 'p1');
        final now = DateTime(2026);
        await db.photosDao.insertPhoto(
          PhotosCompanion(
            id: const Value('ph1'),
            pieceId: const Value('p1'),
            localPath: const Value(
              '/var/mobile/Containers/Data/Application/OLD-UUID/Documents/photos/p1/ph1.jpg',
            ),
            thumbnailPath: const Value(
              '/var/mobile/Containers/Data/Application/OLD-UUID/Documents/photos/p1/ph1_thumb.jpg',
            ),
            cloudUrl: Value(url),
            dateTaken: Value(now),
            createdAt: Value(now),
          ),
        );

        await service.pullChangedSince(_uid);

        final mainFile = File(p.join(docsDir.path, 'photos', 'p1', 'ph1.jpg'));
        expect(mainFile.existsSync(), isTrue);
        expect(mainFile.readAsBytesSync(), bytes);
        expect(File('${mainFile.path}.tmp').existsSync(), isFalse);

        final updated = (await db.photosDao.getPhotoById('ph1'))!;
        expect(updated.localPath, 'photos/p1/ph1.jpg');
        expect(updated.thumbnailPath, isNull);
        expect(reported, contains('photo.thumbnail'));
      },
    );

    test(
      'does not write downloaded bytes to disk if the photo was deleted while '
      'its download was in flight',
      () async {
        final scripted = _ScriptedStorage();
        final path = SyncService.photoStoragePath(_uid, 'p1', 'ph1');
        await scripted.ref(path).putData(Uint8List.fromList([1, 2, 3]));
        final gate = Completer<void>();
        scripted.getDataGates[path] = gate;
        final url = await scripted.ref(path).getDownloadURL();

        final service = SyncService(
          db,
          firestore,
          scripted,
          photoPaths: PhotoPaths(docsDir.path),
          compress: passthroughThumb,
        );
        await insertPiece(id: 'p1');
        final now = DateTime(2026);
        await db.photosDao.insertPhoto(
          PhotosCompanion(
            id: const Value('ph1'),
            pieceId: const Value('p1'),
            localPath: const Value('photos/p1/ph1.jpg'),
            cloudUrl: Value(url),
            dateTaken: Value(now),
            createdAt: Value(now),
          ),
        );

        final pull = service.pullChangedSince(_uid);
        await scripted.getDataStarted[path]!.future;
        await db.photosDao.deletePhoto('ph1');
        gate.complete();
        await pull;

        expect(
          File(p.join(docsDir.path, 'photos', 'p1', 'ph1.jpg')).existsSync(),
          isFalse,
        );
      },
    );

    test('_insertPhotoFromRemote stores relative localPath and wires up a '
        'pre-existing thumbnail kept across database recovery', () async {
      await insertPiece(id: 'p1');
      File(p.join(docsDir.path, 'photos', 'p1', 'ph1.jpg'))
        ..createSync(recursive: true)
        ..writeAsBytesSync([1]);
      File(
        p.join(docsDir.path, 'photos', 'p1', 'ph1_thumb.jpg'),
      ).writeAsBytesSync([2]);
      await col('photos').doc('ph1').set({
        'pieceId': 'p1',
        'cloudUrl': 'https://example.test/ph1.jpg',
        'dateTaken': Timestamp.fromDate(DateTime(2025)),
        'createdAt': Timestamp.fromDate(DateTime(2025)),
        'sortOrder': 0,
        'updatedAt': Timestamp.fromDate(DateTime(2025)),
      });

      await syncService.pullAll(_uid);

      final photo = (await db.photosDao.getPhotoById('ph1'))!;
      expect(photo.localPath, 'photos/p1/ph1.jpg');
      expect(photo.thumbnailPath, 'photos/p1/ph1_thumb.jpg');
    });

    test('malformed cloudUrl falls back to canonical Storage path and heals '
        'cloudUrl locally and in Firestore', () async {
      final queue = SyncQueue();
      final trigger = SyncTrigger(queue);
      final scripted = _ScriptedStorage();
      final canonicalPath = SyncService.photoStoragePath(_uid, 'p1', 'ph1');
      final bytes = Uint8List.fromList([42, 43, 44]);
      await scripted.ref(canonicalPath).putData(bytes);
      final liveUrl = await scripted.ref(canonicalPath).getDownloadURL();

      final reported = <(Object, String)>[];
      final service = SyncService(
        db,
        firestore,
        scripted,
        queue: queue,
        trigger: trigger,
        photoPaths: PhotoPaths(docsDir.path),
        compress: passthroughThumb,
        telemetry: TelemetryService(
          isFirebaseReady: () => true,
          log: (_) {},
          recordError:
              (
                error,
                stack, {
                required String reason,
                required Iterable<Object> information,
                required bool fatal,
              }) => reported.add((error, reason)),
        ),
      );
      await insertPiece(id: 'p1');
      final now = DateTime(2026);
      await db.photosDao.insertPhoto(
        PhotosCompanion(
          id: const Value('ph1'),
          pieceId: const Value('p1'),
          localPath: const Value('photos/p1/ph1.jpg'),
          cloudUrl: const Value('https://example.test/broken-url.jpg'),
          dateTaken: Value(now),
          createdAt: Value(now),
        ),
      );

      await service.pullChangedSince(_uid);

      expect(reported, isEmpty);
      final mainFile = File(p.join(docsDir.path, 'photos', 'p1', 'ph1.jpg'));
      expect(mainFile.existsSync(), isTrue);
      expect(mainFile.readAsBytesSync(), bytes);
      expect(File('${mainFile.path}.tmp').existsSync(), isFalse);
      final updated = (await db.photosDao.getPhotoById('ph1'))!;
      expect(updated.cloudUrl, liveUrl);
      expect(await queue.getAll(), [
        const SyncQueueEntry(
          operation: SyncOperation.pushPhoto,
          entityId: 'ph1',
        ),
      ]);
    });

    test('canonical Storage URL recovery preserves a remote dateTaken update '
        'when re-pushing the repaired URL', () async {
      final queue = SyncQueue();
      final trigger = SyncTrigger(queue);
      final scripted = _ScriptedStorage();
      final canonicalPath = SyncService.photoStoragePath(_uid, 'p1', 'ph1');
      final bytes = Uint8List.fromList([42, 43, 44]);
      await scripted.ref(canonicalPath).putData(bytes);
      final liveUrl = await scripted.ref(canonicalPath).getDownloadURL();

      final service = SyncService(
        db,
        firestore,
        scripted,
        queue: queue,
        trigger: trigger,
        photoPaths: PhotoPaths(docsDir.path),
        compress: passthroughThumb,
      );
      await insertPiece(id: 'p1');
      final originalDate = DateTime(2025, 1, 1);
      final editedDate = DateTime(2025, 8, 12, 16, 0);
      await db.photosDao.insertPhoto(
        PhotosCompanion(
          id: const Value('ph1'),
          pieceId: const Value('p1'),
          localPath: const Value('photos/p1/ph1.jpg'),
          cloudUrl: const Value(null),
          dateTaken: Value(originalDate),
          createdAt: Value(originalDate),
        ),
      );
      await col('photos').doc('ph1').set({
        'pieceId': 'p1',
        'cloudUrl': null,
        'dateTaken': Timestamp.fromDate(editedDate),
        'createdAt': Timestamp.fromDate(originalDate),
        'sortOrder': 0,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      await service.pullChangedSince(_uid);

      final updated = (await db.photosDao.getPhotoById('ph1'))!;
      expect(updated.cloudUrl, liveUrl);
      expect(updated.dateTaken, editedDate);

      await service.pushPhoto(_uid, 'ph1');
      final remote = (await col('photos').doc('ph1').get()).data()! as Map;
      expect(remote['cloudUrl'], liveUrl);
      expect((remote['dateTaken'] as Timestamp).toDate(), editedDate);
    });

    test(
      'PhotoPaths.passthrough() falls through to getApplicationDocumentsDirectory() '
      'instead of silently disabling photo downloads and repair (M1)',
      () async {
        final scripted = _ScriptedStorage();
        final path = SyncService.photoStoragePath(_uid, 'p1', 'ph1');
        final bytes = Uint8List.fromList([7, 8, 9]);
        await scripted.ref(path).putData(bytes);
        final url = await scripted.ref(path).getDownloadURL();

        final service = SyncService(
          db,
          firestore,
          scripted,
          photoPaths: const PhotoPaths.passthrough(),
          compress: passthroughThumb,
        );
        await insertPiece(id: 'p1');
        final now = DateTime(2026);
        await db.photosDao.insertPhoto(
          PhotosCompanion(
            id: const Value('ph1'),
            pieceId: const Value('p1'),
            localPath: const Value('photos/p1/ph1.jpg'),
            cloudUrl: Value(url),
            dateTaken: Value(now),
            createdAt: Value(now),
          ),
        );

        await service.pullChangedSince(_uid);

        final mainFile = File(p.join(docsDir.path, 'photos', 'p1', 'ph1.jpg'));
        final thumbFile = File(
          p.join(docsDir.path, 'photos', 'p1', 'ph1_thumb.jpg'),
        );
        expect(mainFile.existsSync(), isTrue);
        expect(mainFile.readAsBytesSync(), bytes);
        expect(thumbFile.existsSync(), isTrue);
        expect(File('${mainFile.path}.tmp').existsSync(), isFalse);
        expect(File('${thumbFile.path}.tmp').existsSync(), isFalse);
      },
    );

    test(
      'does not write an orphan thumbnail if the photo is deleted while local '
      'thumbnail regeneration is in flight (M2)',
      () async {
        final compressStarted = Completer<void>();
        final compressGate = Completer<Uint8List>();
        final service = SyncService(
          db,
          firestore,
          storage,
          photoPaths: PhotoPaths(docsDir.path),
          compress: (input, {quality = 60, minWidth = 300, minHeight = 300}) {
            if (!compressStarted.isCompleted) compressStarted.complete();
            return compressGate.future;
          },
        );
        await insertPiece(id: 'p1');
        final mainFile = File(p.join(docsDir.path, 'photos', 'p1', 'ph1.jpg'))
          ..createSync(recursive: true)
          ..writeAsBytesSync([1, 2, 3]);
        final now = DateTime(2026);
        await db.photosDao.insertPhoto(
          PhotosCompanion(
            id: const Value('ph1'),
            pieceId: const Value('p1'),
            localPath: const Value('photos/p1/ph1.jpg'),
            dateTaken: Value(now),
            createdAt: Value(now),
          ),
        );

        final pull = service.pullChangedSince(_uid);
        await compressStarted.future;
        await db.photosDao.deletePhoto('ph1');
        mainFile.deleteSync();
        compressGate.complete(Uint8List.fromList([0xAA, 1, 2, 3]));
        await pull;

        final thumbFile = File(
          p.join(docsDir.path, 'photos', 'p1', 'ph1_thumb.jpg'),
        );
        expect(thumbFile.existsSync(), isFalse);
        expect(File('${thumbFile.path}.tmp').existsSync(), isFalse);
        expect(await db.photosDao.getPhotoById('ph1'), isNull);
      },
    );
  });
}

/// Records every photo download the sync starts, by the URL it resolves.
class _DownloadCountingStorage extends MockFirebaseStorage {
  final lookups = <String>[];

  @override
  Reference refFromURL(String url) {
    lookups.add(url);
    return super.refFromURL(url);
  }
}

/// Records every `PRAGMA rekey` the database receives, in order — the seam
/// where SQLCipher would re-encrypt the file; plain sqlite3 ignores it.
class _RekeyLog extends QueryInterceptor {
  final List<String> keys = [];

  /// When set, every `PRAGMA rekey` fails the way a database refusing one
  /// would — the case plain sqlite3 cannot produce, because it ignores the
  /// pragma outright.
  Object? failure;

  @override
  Future<void> runCustom(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    final match = RegExp(r"^PRAGMA rekey = '(.*)'$").firstMatch(statement);
    if (match != null) {
      keys.add(match.group(1)!);
      final failure = this.failure;
      if (failure != null) return Future<void>.error(failure);
    }
    return super.runCustom(executor, statement, args);
  }
}

/// Storage whose deletes, listings, and downloads can be scripted by path, the
/// way the real service behaves: `object-not-found` for an absent object,
/// `unauthorized` for a rejected read, or a gate for mid-flight races.
class _ScriptedStorage extends MockFirebaseStorage {
  final deleteFailures = <String, FirebaseException>{};
  final getDataFailures = <String, Object>{};
  final getDataGates = <String, Completer<void>>{};
  final getDataStarted = <String, Completer<void>>{};
  FirebaseException? listFailure;

  @override
  Reference ref([String? path]) {
    final normalized = path != null && path.startsWith('/')
        ? path.substring(1)
        : path;
    if (normalized != null) {
      getDataStarted.putIfAbsent(normalized, Completer<void>.new);
    }
    return _ScriptedReference(this, super.ref(normalized));
  }
}

class _ScriptedReference implements Reference {
  final _ScriptedStorage _storage;
  final Reference _inner;

  _ScriptedReference(this._storage, this._inner);

  String get _path =>
      _inner.fullPath.replaceFirst('gs://${_storage.bucket}', '');

  @override
  String get fullPath => _inner.fullPath;

  @override
  Future<String> getDownloadURL() => _inner.getDownloadURL();

  @override
  UploadTask putData(Uint8List data, [SettableMetadata? metadata]) =>
      _inner.putData(data, metadata);

  @override
  Future<Uint8List?> getData([int maxSize = 10485760]) async {
    final started = _storage.getDataStarted[_path];
    if (started != null && !started.isCompleted) started.complete();
    final gate = _storage.getDataGates[_path];
    if (gate != null) await gate.future;
    final failure = _storage.getDataFailures[_path];
    if (failure != null) throw failure;
    return _inner.getData(maxSize);
  }

  @override
  Future<void> delete() async {
    final failure = _storage.deleteFailures[_path];
    if (failure != null) throw failure;
    await _inner.delete();
  }

  @override
  Future<ListResult> listAll() async {
    final failure = _storage.listFailure;
    if (failure != null) throw failure;
    return _inner.listAll();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FailingPhotoUpdateFirestore extends FakeFirebaseFirestore {
  _FailingPhotoUpdateFirestore(this.error);

  final Object error;

  @override
  DocumentReference<Map<String, dynamic>> doc(String path) {
    final inner = super.doc(path);
    return path.split('/').length == 2
        ? _FailingPhotoUserDoc(inner, error)
        : inner;
  }
}

// ignore: subtype_of_sealed_class
class _FailingPhotoUserDoc implements DocumentReference<Map<String, dynamic>> {
  _FailingPhotoUserDoc(this._inner, this._error);

  final DocumentReference<Map<String, dynamic>> _inner;
  final Object _error;

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) {
    final col = _inner.collection(path);
    return path == 'photos' ? _FailingPhotoCollection(col, _error) : col;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _FailingPhotoCollection
    implements CollectionReference<Map<String, dynamic>> {
  _FailingPhotoCollection(this._inner, this._error);

  final CollectionReference<Map<String, dynamic>> _inner;
  final Object _error;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _FailingPhotoDoc(_inner.doc(path), _error);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _FailingPhotoDoc implements DocumentReference<Map<String, dynamic>> {
  _FailingPhotoDoc(this._inner, this._error);

  final DocumentReference<Map<String, dynamic>> _inner;
  final Object _error;

  @override
  Future<void> update(Map<Object, Object?> data) => Future<void>.error(_error);

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) =>
      _inner.set(data, options);

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) =>
      _inner.get(options);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
