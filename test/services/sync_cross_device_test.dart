import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drift/drift.dart' hide Query, isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage_mocks/firebase_storage_mocks.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pottery_tracker/database/database.dart';
import 'package:pottery_tracker/services/sync_queue.dart';
import 'package:pottery_tracker/services/sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_secure_storage.dart';
import '../helpers/fixtures.dart';

const _uid = 'u1';

/// Two devices, A and B, as two in-memory databases sharing one fake
/// Firestore and Storage — the regression cases of the 2026-10-02 sync audit
/// (H1–H3), each of which needs a second device to show.
///
/// Both devices share one preferences store, so each test gives B nothing
/// stored that A's pull would read: B only ever pushes, or pulls with no
/// watermark of its own in play.
void main() {
  late FakeFirebaseFirestore firestore;
  late MockFirebaseStorage storage;
  late AppDatabase dbA;
  late AppDatabase dbB;
  late SyncQueue queueA;
  late SyncService a;
  late SyncService b;
  late Directory docsDir;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    docsDir = Directory.systemTemp.createTempSync('cross_device_docs_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => docsDir.path,
        );
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStoragePlatform.instance = FakeSecureStoragePlatform();
    firestore = FakeFirebaseFirestore();
    storage = MockFirebaseStorage();
    dbA = AppDatabase.forTesting(NativeDatabase.memory());
    dbB = AppDatabase.forTesting(NativeDatabase.memory());
    queueA = SyncQueue();
    a = SyncService(dbA, firestore, storage, queue: queueA);
    b = SyncService(dbB, firestore, storage, queue: SyncQueue());
  });

  tearDown(() async {
    await dbA.close();
    await dbB.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    if (docsDir.existsSync()) docsDir.deleteSync(recursive: true);
  });

  Future<void> insertPiece(
    AppDatabase db,
    String id, {
    String? title,
    required DateTime at,
  }) => db.piecesDao.insertPiece(
    PiecesCompanion(
      id: Value(id),
      title: Value(title),
      createdAt: Value(at),
      updatedAt: Value(at),
    ),
  );

  Future<void> retitle(AppDatabase db, String id, String title, DateTime at) =>
      db.piecesDao.updatePiece(
        PiecesCompanion(
          id: Value(id),
          title: Value(title),
          updatedAt: Value(at),
        ),
      );

  /// A piece doc as the server holds it, stamped [updatedAt] — what another
  /// device's push leaves behind, with the stamp chosen by the test.
  Future<void> remotePiece(String id, String title, DateTime updatedAt) =>
      firestore.doc('users/$_uid/pieces/$id').set({
        'title': title,
        'isArchived': false,
        'createdAt': Timestamp.fromDate(DateTime(2025)),
        'updatedAt': Timestamp.fromDate(updatedAt),
      });

  Future<void> insertGlaze(AppDatabase db, String id, String name) => db
      .into(db.glazeOptions)
      .insert(
        GlazeOptionsCompanion.insert(
          id: id,
          name: name,
          createdAt: DateTime(2025),
        ),
      );

  Future<String?> titleOn(AppDatabase db, String id) async =>
      (await db.piecesDao.getPieceById(id))?.title;

  CollectionReference<Map<String, dynamic>> col(String name) =>
      firestore.collection('users/$_uid/$name');

  group('H1: incremental pulls reach every remote edit', () {
    test('an edit made offline on another device and pushed after this '
        'device pulled still arrives', () async {
      final t0 = DateTime.now().subtract(const Duration(hours: 2));
      await insertPiece(dbB, 'p1', title: 'Bowl', at: t0);
      await b.pushPiece(_uid, 'p1');
      // A's own recent work, so A's pull reaches the present.
      await insertPiece(dbA, 'p0', title: 'Mug', at: DateTime.now());
      await a.pushPiece(_uid, 'p0');
      await a.pullAll(_uid);
      expect(await titleOn(dbA, 'p1'), 'Bowl');

      // B edits at 09:00 while offline; A syncs at 10:00; B reconnects at
      // 12:00 and pushes the 09:00 edit.
      await retitle(
        dbB,
        'p1',
        'Edited on B while offline',
        DateTime.now().subtract(const Duration(hours: 1)),
      );
      await a.pullChangedSince(_uid);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await b.pushPiece(_uid, 'p1');

      await a.pullChangedSince(_uid);
      expect(await titleOn(dbA, 'p1'), 'Edited on B while offline');
    });

    test('a pushed piece carries server time, not its edit time', () async {
      final edited = DateTime(2025, 1, 1);
      await insertPiece(dbB, 'p1', title: 'Bowl', at: edited);
      final before = DateTime.now();
      await b.pushPiece(_uid, 'p1');

      final stamp =
          ((await col('pieces').doc('p1').get())['updatedAt'] as Timestamp)
              .toDate();
      expect(stamp.isBefore(before), isFalse);
    });

    test('the watermark is server time: writes the server stamps behind a '
        'fast local clock still arrive', () async {
      // The server runs two hours behind this device.
      final serverNow = DateTime.now().subtract(const Duration(hours: 2));
      await remotePiece('p1', 'First', serverNow);
      await a.pullAll(_uid);

      await remotePiece(
        'p2',
        'Written after A pulled',
        serverNow.add(const Duration(minutes: 5)),
      );
      await a.pullChangedSince(_uid);

      expect(await titleOn(dbA, 'p2'), 'Written after A pulled');
    });

    test('a piece dated ahead by an earlier version on a fast clock does not '
        'carry the watermark past later writes', () async {
      await remotePiece(
        'legacy',
        'From a fast clock',
        DateTime.now().add(const Duration(days: 1)),
      );
      await a.pullAll(_uid);

      await Future<void>.delayed(const Duration(milliseconds: 5));
      await insertPiece(dbB, 'p2', title: 'Pushed later', at: DateTime(2025));
      await b.pushPiece(_uid, 'p2');
      await a.pullChangedSince(_uid);

      expect(await titleOn(dbA, 'p2'), 'Pushed later');
    });

    test(
      'a piece an earlier version dated ahead on a fast clock still takes '
      'a later edit from another device, and nothing pushes it back',
      () async {
        // An earlier version on a fast clock pushed p1 an hour ahead of the
        // server, and A's copy carries that stamp from its pull.
        await remotePiece(
          'p1',
          'From a fast clock',
          DateTime.now().add(const Duration(hours: 1)),
        );
        await a.pullAll(_uid);

        // B edits p1; the server stamps the edit behind that hour.
        await insertPiece(dbB, 'p1', title: 'Edited on B', at: DateTime(2025));
        await b.pushPiece(_uid, 'p1');
        await a.pullChangedSince(_uid);

        expect(await titleOn(dbA, 'p1'), 'Edited on B');
        expect(await queueA.getAll(), isEmpty);
        expect((await col('pieces').doc('p1').get())['title'], 'Edited on B');
      },
    );

    test('a device whose clock runs ahead takes a later edit from another '
        'device', () async {
      await insertPiece(
        dbB,
        'p1',
        title: 'Bowl',
        at: DateTime.now().subtract(const Duration(hours: 1)),
      );
      await b.pushPiece(_uid, 'p1');
      await a.pullAll(_uid);

      // A's clock runs two hours ahead, so its edit carries a time two hours
      // after the server's.
      await retitle(
        dbA,
        'p1',
        'Edited on A',
        DateTime.now().add(const Duration(hours: 2)),
      );
      await a.pushPiece(_uid, 'p1');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await retitle(dbB, 'p1', 'Edited on B afterwards', DateTime.now());
      await b.pushPiece(_uid, 'p1');

      await a.pullChangedSince(_uid);
      expect(await titleOn(dbA, 'p1'), 'Edited on B afterwards');
    });

    test('the watermark is capped at the server clock, not this device\'s: a '
        'piece an earlier version dated ahead of the server but behind this '
        'device does not carry it past later writes', () async {
      // The server runs two hours behind this device.
      final server = FakeFirebaseFirestore(
        clock: Clock(() => DateTime.now().subtract(const Duration(hours: 2))),
      );
      final onA = SyncService(dbA, server, storage, queue: queueA);
      final onB = SyncService(dbB, server, storage, queue: SyncQueue());
      // Pushed by an earlier version on a device as fast as this one.
      await server.doc('users/$_uid/pieces/legacy').set({
        'title': 'From a fast clock',
        'isArchived': false,
        'createdAt': Timestamp.fromDate(DateTime(2025)),
        'updatedAt': Timestamp.fromDate(
          DateTime.now().subtract(const Duration(hours: 1)),
        ),
      });
      await onA.pullAll(_uid);

      await insertPiece(dbB, 'p2', title: 'Pushed later', at: DateTime(2025));
      await onB.pushPiece(_uid, 'p2');
      await onA.pullChangedSince(_uid);

      expect(await titleOn(dbA, 'p2'), 'Pushed later');
    });

    test('after an upgrade, the first incremental pull heals an edit and a '
        'photo URL the previous version missed a week ago, on a piece whose '
        'stamp it moved since', () async {
      final weekAgo = DateTime.now().subtract(const Duration(days: 7));
      // The previous version kept one device-clock watermark, saved now.
      SharedPreferences.setMockInitialValues({
        '${SyncService.lastPulledAtPrefix}$_uid':
            DateTime.now().millisecondsSinceEpoch,
      });
      // The previous version's pulls have moved this piece's stamp to their
      // own clock since, as its glaze and tag merges did on every pull.
      await insertPiece(
        dbA,
        'p1',
        title: 'Before the missed edit',
        at: DateTime.now().subtract(const Duration(hours: 1)),
      );
      await dbA.photosDao.insertPhoto(
        PhotosCompanion(
          id: const Value('ph1'),
          pieceId: const Value('p1'),
          localPath: Value('${docsDir.path}/photos/p1/ph1.jpg'),
          dateTaken: Value(weekAgo),
          createdAt: Value(weekAgo),
        ),
      );
      // Written by the server a week ago, behind every watermark since.
      await remotePiece('p1', 'Edited a week ago', weekAgo);
      await col('photos').doc('ph1').set({
        'pieceId': 'p1',
        'cloudUrl': 'https://example.test/ph1.jpg',
        'dateTaken': Timestamp.fromDate(weekAgo),
        'createdAt': Timestamp.fromDate(weekAgo),
        'sortOrder': 0,
        'updatedAt': Timestamp.fromDate(weekAgo),
      });

      await a.pullChangedSince(_uid);

      expect(await titleOn(dbA, 'p1'), 'Edited a week ago');
      expect(
        (await dbA.photosDao.getPhotoById('ph1'))!.cloudUrl,
        'https://example.test/ph1.jpg',
      );
    });

    test('a clay edited by another device while a slow incremental pull is '
        'running still arrives on the next pull', () async {
      var serverTime = DateTime(2026, 6, 1, 12, 0, 0);
      final hooked = _QueryHookFirestore(clock: Clock(() => serverTime));
      final service = SyncService(dbA, hooked, storage, queue: queueA);

      await hooked.doc('users/$_uid/clays/c1').set({
        'name': 'Stoneware',
        'sortOrder': 0,
        'createdAt': Timestamp.fromDate(serverTime),
        'updatedAt': Timestamp.fromDate(serverTime),
      });
      await service.pullAll(_uid);
      expect((await dbA.materialsDao.getAllClays()).single.name, 'Stoneware');

      // Advance server time so the incremental pull starts at 12:05:00.
      serverTime = DateTime(2026, 6, 1, 12, 5, 0);
      // While the slow pull finishes reading later collections, another device
      // renames the clay at 12:05:04 (after clays returned) and a later
      // collection (tags) receives a doc at 12:07:00 — past the 1-minute
      // overlap window — so a broken post-pull or cross-collection watermark
      // would skip the 12:05:04 clay rename on the next sync.
      hooked.afterQuery = (collection) async {
        if (collection != 'clays') return;
        await hooked.doc('users/$_uid/clays/c1').update({
          'name': 'Speckled Stoneware',
          'updatedAt': Timestamp.fromDate(DateTime(2026, 6, 1, 12, 5, 4)),
        });
        serverTime = DateTime(2026, 6, 1, 12, 7, 0);
        await hooked.doc('users/$_uid/tags/t-late').set({
          'name': 'Late Tag',
          'sortOrder': 0,
          'createdAt': Timestamp.fromDate(serverTime),
          'updatedAt': Timestamp.fromDate(serverTime),
        });
      };

      await service.pullChangedSince(_uid);
      hooked.afterQuery = null;

      // The clays watermark stayed at or behind the pre-query clock (12:05:00),
      // unaffected by the 12:07:00 completion time and later-collection doc.
      serverTime = DateTime(2026, 6, 1, 12, 7, 10);
      await service.pullChangedSince(_uid);
      expect(
        (await dbA.materialsDao.getAllClays()).single.name,
        'Speckled Stoneware',
      );
    });

    test('a backdated piece uploaded by an older client within the pull '
        'overlap window still arrives on the next incremental pull', () async {
      var serverTime = DateTime(2026, 6, 1, 12, 0, 0);
      final server = FakeFirebaseFirestore(clock: Clock(() => serverTime));
      final onA = SyncService(dbA, server, storage, queue: queueA);

      await server.doc('users/$_uid/pieces/p1').set({
        'title': 'Initial',
        'isArchived': false,
        'createdAt': Timestamp.fromDate(serverTime),
        'updatedAt': Timestamp.fromDate(serverTime),
      });
      await onA.pullAll(_uid);

      // An older client uploads a piece stamped 30s before A's watermark.
      final backdated = serverTime.subtract(const Duration(seconds: 30));
      await server.doc('users/$_uid/pieces/p-old-client').set({
        'title': 'Backdated Upload',
        'isArchived': false,
        'createdAt': Timestamp.fromDate(backdated),
        'updatedAt': Timestamp.fromDate(backdated),
      });

      serverTime = DateTime(2026, 6, 1, 12, 1, 0);
      await onA.pullChangedSince(_uid);
      expect(await titleOn(dbA, 'p-old-client'), 'Backdated Upload');
    });

    test('renaming or deleting a glaze or tag here does not keep out another '
        'device\'s edit of its pieces', () async {
      final pulledAt = DateTime.now().subtract(const Duration(minutes: 10));
      await remotePiece('p1', 'Bowl', pulledAt);
      await a.pullAll(_uid);
      for (final (id, name) in [('g1', 'Celadon'), ('g2', 'Tenmoku')]) {
        await insertGlaze(dbA, id, name);
      }
      for (final (id, name) in [('t1', 'Gift'), ('t2', 'Sold')]) {
        await dbA
            .into(dbA.tagOptions)
            .insert(
              TagOptionsCompanion.insert(
                id: id,
                name: name,
                createdAt: DateTime(2025),
              ),
            );
      }
      await dbA.materialsDao.setGlazesForPiece('p1', [
        'g1',
        'g2',
      ], touchUpdatedAt: false);
      await dbA.materialsDao.setTagsForPiece('p1', [
        't1',
        't2',
      ], touchUpdatedAt: false);
      // Another device retitles the piece after this one pulled it.
      await remotePiece(
        'p1',
        'Retitled on B',
        pulledAt.add(const Duration(minutes: 5)),
      );

      final materials = dbA.materialsDao;
      await materials.updateGlazeName('g1', 'Celadon Blue');
      await materials.deleteGlaze('g2');
      await materials.updateTagName('t1', 'Gifted');
      await materials.deleteTag('t2');

      final piece = (await dbA.piecesDao.getPieceById('p1'))!;
      expect(piece.glazes, 'Celadon Blue');
      expect(piece.tags, 'Gifted');
      await a.pullChangedSince(_uid);
      expect(await titleOn(dbA, 'p1'), 'Retitled on B');
    });

    test('a glaze and a tag renamed on another device show in the album row '
        'and search', () async {
      await insertPiece(dbA, 'p1', title: 'Bowl', at: DateTime(2025));
      await insertGlaze(dbA, 'g1', 'Celadon');
      await dbA
          .into(dbA.tagOptions)
          .insert(
            TagOptionsCompanion.insert(
              id: 't1',
              name: 'Gift',
              createdAt: DateTime(2025),
            ),
          );
      await dbA.materialsDao.setGlazesForPiece('p1', ['g1']);
      await dbA.materialsDao.setTagsForPiece('p1', ['t1']);
      await a.pushPiece(_uid, 'p1');
      await a.pushGlaze(_uid, 'g1');
      await a.pushTag(_uid, 't1');
      await a.pushPieceGlazes(_uid, 'p1');
      await a.pushPieceTags(_uid, 'p1');
      await b.pullAll(_uid);
      expect((await dbB.piecesDao.getPieceById('p1'))!.glazes, 'Celadon');

      await dbA.materialsDao.updateGlazeName('g1', 'Celadon Blue');
      await dbA.materialsDao.updateTagName('t1', 'Gifted');
      await a.pushGlaze(_uid, 'g1');
      await a.pushTag(_uid, 't1');
      await b.pullChangedSince(_uid);

      final piece = (await dbB.piecesDao.getPieceById('p1'))!;
      expect(piece.glazes, 'Celadon Blue');
      expect(piece.tags, 'Gifted');
      for (final query in ['Celadon Blue', 'Gifted']) {
        final found = await dbB.piecesDao
            .watchAllPieces(searchQuery: query)
            .first;
        expect(found.map((p) => p.piece.id), ['p1'], reason: query);
      }
    });

    test('a doc a pull skipped is read again by the next pull', () async {
      await insertPiece(
        dbA,
        'p1',
        title: 'Bowl',
        at: DateTime.now().subtract(const Duration(hours: 1)),
      );
      await remotePiece(
        'p1',
        'Edited on B',
        DateTime.now().subtract(const Duration(minutes: 10)),
      );
      // A later doc that would carry the watermark well past p1's.
      await remotePiece('p2', 'Mug', DateTime.now());
      const entry = SyncQueueEntry(
        operation: SyncOperation.pushPiece,
        entityId: 'p1',
      );
      await queueA.enqueue(entry);
      await a.pullAll(_uid);
      expect(await titleOn(dbA, 'p1'), 'Bowl');

      // The entry leaves the queue without its push replacing that doc.
      await queueA.remove(entry);
      await a.pullChangedSince(_uid);

      expect(await titleOn(dbA, 'p1'), 'Edited on B');
    });

    test('a photo dateTaken edited on another device syncs on incremental '
        'pull', () async {
      final t0 = DateTime(2025, 2, 1, 10, 0);
      final editedDate = DateTime(2025, 7, 4, 15, 30);
      await insertPiece(dbB, 'p1', title: 'Vase', at: t0);
      await dbB.photosDao.insertPhoto(
        PhotosCompanion(
          id: const Value('ph1'),
          pieceId: const Value('p1'),
          localPath: const Value('photos/p1/ph1.jpg'),
          cloudUrl: const Value('https://example.test/ph1.jpg'),
          dateTaken: Value(t0),
          createdAt: Value(t0),
          sortOrder: const Value(0),
        ),
      );
      await b.pushPiece(_uid, 'p1');
      await b.pushPhoto(_uid, 'ph1');

      await a.pullAll(_uid);
      expect((await dbA.photosDao.getPhotoById('ph1'))!.dateTaken, t0);

      // Device B edits the photo's dateTaken and pushes.
      await dbB.photosDao.updatePhoto(
        PhotosCompanion(id: const Value('ph1'), dateTaken: Value(editedDate)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await b.pushPhoto(_uid, 'ph1');

      await a.pullChangedSince(_uid);
      expect((await dbA.photosDao.getPhotoById('ph1'))!.dateTaken, editedDate);
    });
  });

  group(
    'H2: a pull never overwrites local edits that have not been pushed',
    () {
      test('a piece edit still queued is kept even against a newer remote '
          'edit, and stays queued', () async {
        final t0 = DateTime.now().subtract(const Duration(hours: 3));
        await insertPiece(dbA, 'p1', title: 'Queued local edit', at: t0);
        const entry = SyncQueueEntry(
          operation: SyncOperation.pushPiece,
          entityId: 'p1',
        );
        await queueA.enqueue(entry);
        await remotePiece('p1', 'Remote edit', DateTime.now());

        await a.pullAll(_uid);

        expect(await titleOn(dbA, 'p1'), 'Queued local edit');
        expect(await queueA.getAll(), [entry]);
      });

      test('an unpushed glaze change survives the pull, and the pull does not '
          'move updatedAt', () async {
        final t0 = DateTime.now().subtract(const Duration(days: 1));
        await insertPiece(dbA, 'p1', at: t0);
        await insertGlaze(dbA, 'g1', 'Celadon');
        await insertGlaze(dbA, 'g2', 'Tenmoku');
        await dbA.materialsDao.setGlazesForPiece('p1', ['g1']);
        await a.pushPiece(_uid, 'p1');
        await a.pushPieceGlazes(_uid, 'p1');

        // The user swaps the glaze, which queues the piece's links and the
        // piece itself as the piece screen does; neither push has happened.
        await dbA.materialsDao.setGlazesForPiece('p1', ['g2']);
        for (final operation in [
          SyncOperation.pushPieceGlazes,
          SyncOperation.pushPiece,
        ]) {
          await queueA.enqueue(
            SyncQueueEntry(operation: operation, entityId: 'p1'),
          );
        }

        final stamp = (await dbA.piecesDao.getPieceById('p1'))!.updatedAt;

        await a.pullChangedSince(_uid);

        final glazes = await dbA.materialsDao.getGlazesForPiece('p1');
        expect(glazes.map((g) => g.id), ['g2']);
        final piece = (await dbA.piecesDao.getPieceById('p1'))!;
        expect(piece.updatedAt, stamp);
      });

      test("applying another device's glaze links does not move the piece's "
          'updatedAt', () async {
        final t0 = DateTime.now().subtract(const Duration(days: 1));
        for (final db in [dbA, dbB]) {
          await insertPiece(db, 'p1', title: 'Bowl', at: t0);
          await insertGlaze(db, 'g1', 'Celadon');
        }
        await a.pullAll(_uid);
        final stamp = (await dbA.piecesDao.getPieceById('p1'))!.updatedAt;

        await dbB.materialsDao.setGlazesForPiece('p1', ['g1']);
        await b.pushPieceGlazes(_uid, 'p1');
        await a.pullChangedSince(_uid);

        expect(
          (await dbA.materialsDao.getGlazesForPiece('p1')).map((g) => g.id),
          ['g1'],
        );
        final piece = (await dbA.piecesDao.getPieceById('p1'))!;
        expect(piece.updatedAt, stamp);
      });

      test('a glaze deleted on another device does not hold back that '
          "device's other link changes to its pieces", () async {
        final t0 = DateTime.now().subtract(const Duration(days: 1));
        for (final db in [dbA, dbB]) {
          await insertPiece(db, 'p1', title: 'Bowl', at: t0);
          await insertGlaze(db, 'g1', 'Celadon');
          for (final (id, name) in [('t1', 'Gift'), ('t2', 'Sold')]) {
            await db
                .into(db.tagOptions)
                .insert(
                  TagOptionsCompanion.insert(
                    id: id,
                    name: name,
                    createdAt: DateTime(2025),
                  ),
                );
          }
          await db.materialsDao.setGlazesForPiece('p1', [
            'g1',
          ], touchUpdatedAt: false);
          await db.materialsDao.setTagsForPiece('p1', [
            't1',
          ], touchUpdatedAt: false);
        }
        await a.pullAll(_uid);

        // On B the user deletes the glaze and retags the piece.
        await dbB.materialsDao.deleteGlaze('g1');
        await b.pushDeletion(_uid, 'glazes', 'g1');
        await dbB.materialsDao.setTagsForPiece('p1', ['t2']);
        await b.pushPieceTags(_uid, 'p1');
        await a.pullChangedSince(_uid);

        expect(
          (await dbA.materialsDao.getTagsForPiece('p1')).map((t) => t.id),
          ['t2'],
        );
        final piece = (await dbA.piecesDao.getPieceById('p1'))!;
        expect(piece.tags, 'Sold');
        expect(piece.glazes, isNull);
      });

      test('a tag deleted on another device does not hold back that '
          "device's other link changes to its pieces", () async {
        final t0 = DateTime.now().subtract(const Duration(days: 1));
        for (final db in [dbA, dbB]) {
          await insertPiece(db, 'p1', title: 'Bowl', at: t0);
          for (final (id, name) in [('g1', 'Celadon'), ('g2', 'Tenmoku')]) {
            await insertGlaze(db, id, name);
          }
          await db
              .into(db.tagOptions)
              .insert(
                TagOptionsCompanion.insert(
                  id: 't1',
                  name: 'Gift',
                  createdAt: DateTime(2025),
                ),
              );
          await db.materialsDao.setGlazesForPiece('p1', [
            'g1',
          ], touchUpdatedAt: false);
          await db.materialsDao.setTagsForPiece('p1', [
            't1',
          ], touchUpdatedAt: false);
        }
        await a.pullAll(_uid);

        // On B the user deletes the tag and reglazes the piece.
        await dbB.materialsDao.deleteTag('t1');
        await b.pushDeletion(_uid, 'tags', 't1');
        await dbB.materialsDao.setGlazesForPiece('p1', ['g2']);
        await b.pushPieceGlazes(_uid, 'p1');
        await a.pullChangedSince(_uid);

        expect(
          (await dbA.materialsDao.getGlazesForPiece('p1')).map((g) => g.id),
          ['g2'],
        );
        final piece = (await dbA.piecesDao.getPieceById('p1'))!;
        expect(piece.glazes, 'Tenmoku');
        expect(piece.tags, isNull);
      });

      test('a piece deleted here with its deletion still queued is not brought '
          'back by a pull', () async {
        await remotePiece('p1', 'Deleted on A', DateTime.now());
        await queueA.enqueue(
          const SyncQueueEntry(
            operation: SyncOperation.deletePiece,
            entityId: 'p1',
          ),
        );

        await a.pullAll(_uid);

        expect(await dbA.piecesDao.getPieceById('p1'), isNull);
      });

      test('a photo reorder still queued is not reverted', () async {
        final t0 = DateTime.now().subtract(const Duration(hours: 1));
        await insertPiece(dbA, 'p1', at: t0);
        await dbA.photosDao.insertPhoto(
          PhotosCompanion(
            id: const Value('ph1'),
            pieceId: const Value('p1'),
            localPath: const Value('/nowhere.jpg'),
            dateTaken: Value(t0),
            createdAt: Value(t0),
            sortOrder: const Value(0),
          ),
        );
        await a.pushPhoto(_uid, 'ph1');
        await dbA.photosDao.updateSortOrders([(id: 'ph1', sortOrder: 4)]);
        await queueA.enqueue(
          const SyncQueueEntry(
            operation: SyncOperation.pushPhoto,
            entityId: 'ph1',
          ),
        );

        await a.pullAll(_uid);

        expect((await dbA.photosDao.getPhotoById('ph1'))!.sortOrder, 4);
      });

      test('a photo dateTaken edit still queued is not reverted', () async {
        final t0 = DateTime(2025, 1, 15, 10, 0);
        final localEdited = DateTime(2025, 9, 1, 12, 0);
        final remoteEdited = DateTime(2025, 6, 1, 12, 0);
        await insertPiece(dbA, 'p1', at: t0);
        await dbA.photosDao.insertPhoto(
          PhotosCompanion(
            id: const Value('ph1'),
            pieceId: const Value('p1'),
            localPath: const Value('/nowhere.jpg'),
            dateTaken: Value(t0),
            createdAt: Value(t0),
            sortOrder: const Value(0),
          ),
        );
        await a.pushPhoto(_uid, 'ph1');

        // Another device pushes a different dateTaken while A has a queued
        // local dateTaken edit.
        await col('photos').doc('ph1').set({
          'dateTaken': Timestamp.fromDate(remoteEdited),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        await dbA.photosDao.updatePhoto(
          PhotosCompanion(
            id: const Value('ph1'),
            dateTaken: Value(localEdited),
          ),
        );
        await queueA.enqueue(
          const SyncQueueEntry(
            operation: SyncOperation.pushPhoto,
            entityId: 'ph1',
          ),
        );

        await a.pullAll(_uid);

        expect(
          (await dbA.photosDao.getPhotoById('ph1'))!.dateTaken,
          localEdited,
        );
      });

      test('a material rename still queued is not reverted', () async {
        await insertGlaze(dbA, 'g1', 'Celadon');
        await a.pushGlaze(_uid, 'g1');
        await dbA.materialsDao.updateGlazeName('g1', 'Celadon Blue');
        await queueA.enqueue(
          const SyncQueueEntry(
            operation: SyncOperation.pushGlaze,
            entityId: 'g1',
          ),
        );

        await a.pullAll(_uid);

        final glazes = await dbA.materialsDao.getAllGlazes();
        expect(glazes.map((g) => g.name), ['Celadon Blue']);
      });

      test('a push that lands while the pull reads its collection does not '
          'let the copy read before it replace the edit', () async {
        final hooked = _QueryHookFirestore();
        final service = SyncService(dbA, hooked, storage, queue: queueA);
        final t0 = DateTime.now().subtract(const Duration(hours: 1));
        await insertPiece(dbA, 'p1', title: 'Edited here', at: t0);
        await insertGlaze(dbA, 'g1', 'Celadon');
        await insertGlaze(dbA, 'g2', 'Tenmoku');
        await dbA.materialsDao.setGlazesForPiece('p1', [
          'g2',
        ], touchUpdatedAt: false);
        // The cloud as it was before this device's pushes.
        await hooked.doc('users/$_uid/pieces/p1').set({
          'title': 'Before the edit',
          'isArchived': false,
          'createdAt': Timestamp.fromDate(t0),
          'updatedAt': Timestamp.fromDate(t0),
        });
        await hooked.doc('users/$_uid/pieceGlazes/old').set({
          'pieceId': 'p1',
          'glazeOptionId': 'g1',
          'sortOrder': 0,
        });
        const piece = SyncQueueEntry(
          operation: SyncOperation.pushPiece,
          entityId: 'p1',
        );
        const links = SyncQueueEntry(
          operation: SyncOperation.pushPieceGlazes,
          entityId: 'p1',
        );
        await queueA.enqueue(piece);
        await queueA.enqueue(links);
        // Each push lands, and its entry is retired, once the pull's query of
        // its collection has already read the cloud's earlier copy.
        hooked.afterQuery = (collection) async {
          final landed = switch (collection) {
            'pieces' => piece,
            'pieceGlazes' => links,
            _ => null,
          };
          if (landed != null) {
            await queueA.acknowledgeAll({landed: queueA.revisionOf(landed)});
          }
        };

        await service.pullAll(_uid);

        expect(await queueA.getAll(), isEmpty);
        expect(await titleOn(dbA, 'p1'), 'Edited here');
        expect(
          (await dbA.materialsDao.getGlazesForPiece('p1')).map((g) => g.id),
          ['g2'],
        );
      });
    },
  );

  group('H3: a photo URL reaches every device and is never nulled', () {
    Future<File> photoOnA() async {
      final t0 = DateTime.now().subtract(const Duration(hours: 1));
      await insertPiece(dbA, 'p1', at: t0);
      final file = File('${docsDir.path}/photos/p1/ph1.jpg')
        ..createSync(recursive: true)
        ..writeAsBytesSync(makeValidJpegBytes());
      await dbA.photosDao.insertPhoto(
        PhotosCompanion(
          id: const Value('ph1'),
          pieceId: const Value('p1'),
          localPath: Value(file.path),
          dateTaken: Value(t0),
          createdAt: Value(t0),
        ),
      );
      await a.pushPiece(_uid, 'p1');
      await a.pushPhoto(_uid, 'ph1');
      return file;
    }

    test('a URL published after another device pulled the photo reaches that '
        'device, and its pushPhoto keeps it', () async {
      await photoOnA();
      // ph1's metadata reached the cloud a while ago, and another photo since,
      // so B's pull passes ph1 by more than its overlap.
      await col('photos').doc('ph1').update({
        'updatedAt': Timestamp.fromDate(
          DateTime.now().subtract(const Duration(hours: 1)),
        ),
      });
      await col('photos').doc('ph0').set({
        'pieceId': 'p1',
        'dateTaken': Timestamp.fromDate(DateTime(2025)),
        'createdAt': Timestamp.fromDate(DateTime(2025)),
        'sortOrder': 1,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await b.pullAll(_uid);
      expect((await dbB.photosDao.getPhotoById('ph1'))!.cloudUrl, isNull);

      await Future<void>.delayed(const Duration(milliseconds: 5));
      await a.uploadPhotoFile(_uid, 'ph1');
      final url = (await col('photos').doc('ph1').get())['cloudUrl'];
      expect(url, isNotNull);

      await b.pullChangedSince(_uid);
      expect((await dbB.photosDao.getPhotoById('ph1'))!.cloudUrl, url);

      await b.pushPhoto(_uid, 'ph1');
      expect((await col('photos').doc('ph1').get())['cloudUrl'], url);
    });

    test('a device that has not learned the URL does not null it with '
        'pushPhoto', () async {
      await photoOnA();
      await b.pullAll(_uid);
      await a.uploadPhotoFile(_uid, 'ph1');
      final url = (await col('photos').doc('ph1').get())['cloudUrl'];

      // B reorders before its next pull.
      await dbB.photosDao.updateSortOrders([(id: 'ph1', sortOrder: 2)]);
      await b.pushPhoto(_uid, 'ph1');

      final remote = (await col('photos').doc('ph1').get()).data()!;
      expect(remote['cloudUrl'], url);
      expect(remote['sortOrder'], 2);
    });

    test('a remote null written by an earlier version does not replace a '
        'local URL, and the device holding it puts it back', () async {
      await photoOnA();
      await a.uploadPhotoFile(_uid, 'ph1');
      final url = (await dbA.photosDao.getPhotoById('ph1'))!.cloudUrl;
      expect(url, isNotNull);

      // An earlier version's pushPhoto from a device without the URL.
      await col('photos').doc('ph1').set({
        'cloudUrl': null,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await a.pullAll(_uid);

      expect((await dbA.photosDao.getPhotoById('ph1'))!.cloudUrl, url);
      const republish = SyncQueueEntry(
        operation: SyncOperation.pushPhoto,
        entityId: 'ph1',
      );
      expect(await queueA.getAll(), [republish]);
      await a.pushPhoto(_uid, 'ph1');
      expect((await col('photos').doc('ph1').get())['cloudUrl'], url);
    });

    test('a URL repair after a remote dateTaken edit preserves the remote '
        'dateTaken instead of reverting it', () async {
      await photoOnA();
      await a.uploadPhotoFile(_uid, 'ph1');
      final url = (await dbA.photosDao.getPhotoById('ph1'))!.cloudUrl;
      expect(url, isNotNull);

      final editedDate = DateTime(2025, 10, 5, 11, 0);
      // An earlier version's pushPhoto from a device without the URL that also
      // edited dateTaken.
      await col('photos').doc('ph1').set({
        'cloudUrl': null,
        'dateTaken': Timestamp.fromDate(editedDate),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await a.pullAll(_uid);

      final local = (await dbA.photosDao.getPhotoById('ph1'))!;
      expect(local.cloudUrl, url);
      expect(local.dateTaken, editedDate);
      expect(await queueA.getAll(), [
        const SyncQueueEntry(
          operation: SyncOperation.pushPhoto,
          entityId: 'ph1',
        ),
      ]);

      await a.pushPhoto(_uid, 'ph1');
      final remote = (await col('photos').doc('ph1').get()).data()!;
      expect(remote['cloudUrl'], url);
      expect((remote['dateTaken'] as Timestamp).toDate(), editedDate);
    });

    test('a remote URL update carrying the same or updated dateTaken '
        'preserves the remote dateTaken', () async {
      await photoOnA();
      await b.pullAll(_uid);
      final initialDate = (await dbB.photosDao.getPhotoById('ph1'))!.dateTaken;

      // URL published while dateTaken stays the same.
      await a.uploadPhotoFile(_uid, 'ph1');
      final url = (await col('photos').doc('ph1').get())['cloudUrl'];
      await b.pullChangedSince(_uid);

      var onB = (await dbB.photosDao.getPhotoById('ph1'))!;
      expect(onB.cloudUrl, url);
      expect(onB.dateTaken, initialDate);

      // Remote URL repair carrying an updated dateTaken.
      final updatedDate = DateTime(2025, 11, 12, 9, 15);
      await col('photos').doc('ph1').set({
        'cloudUrl': 'https://example.test/ph1-repaired.jpg',
        'dateTaken': Timestamp.fromDate(updatedDate),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await b.pullChangedSince(_uid);

      onB = (await dbB.photosDao.getPhotoById('ph1'))!;
      expect(onB.cloudUrl, 'https://example.test/ph1-repaired.jpg');
      expect(onB.dateTaken, updatedDate);
    });

    test('a full pull recovers a URL an earlier version published without '
        'moving updatedAt', () async {
      await photoOnA();
      await b.pullAll(_uid);
      await col(
        'photos',
      ).doc('ph1').update({'cloudUrl': 'https://example.test/ph1.jpg'});

      await b.pullAll(_uid);

      expect(
        (await dbB.photosDao.getPhotoById('ph1'))!.cloudUrl,
        'https://example.test/ph1.jpg',
      );
    });
  });

  group('empty glaze and tag link sets sync across devices', () {
    Future<void> insertTag(AppDatabase db, String id, String name) => db
        .into(db.tagOptions)
        .insert(
          TagOptionsCompanion.insert(
            id: id,
            name: name,
            createdAt: DateTime(2025),
          ),
        );

    /// Seeds a synced piece on both devices with glaze g1 ('Celadon') and
    /// tag t1 ('Gift'), leaving Device A's watermarks advanced to the initial
    /// state.
    Future<void> seedSyncedPieceWithGlazeAndTag() async {
      final t0 = DateTime.now().subtract(const Duration(hours: 1));
      await insertPiece(dbB, 'p1', title: 'Bowl', at: t0);
      await insertGlaze(dbB, 'g1', 'Celadon');
      await insertGlaze(dbB, 'g2', 'Tenmoku');
      await insertTag(dbB, 't1', 'Gift');
      await insertTag(dbB, 't2', 'Sold');
      await dbB.materialsDao.setGlazesForPiece('p1', ['g1']);
      await dbB.materialsDao.setTagsForPiece('p1', ['t1']);
      await b.pushPiece(_uid, 'p1');
      await b.pushGlaze(_uid, 'g1');
      await b.pushGlaze(_uid, 'g2');
      await b.pushTag(_uid, 't1');
      await b.pushTag(_uid, 't2');
      await b.pushPieceGlazes(_uid, 'p1');
      await b.pushPieceTags(_uid, 'p1');

      await a.pullAll(_uid);
      expect(
        (await dbA.materialsDao.getGlazesForPiece('p1')).map((g) => g.id),
        ['g1'],
      );
      expect((await dbA.materialsDao.getTagsForPiece('p1')).map((t) => t.id), [
        't1',
      ]);
      expect((await dbA.piecesDao.getPieceById('p1'))!.glazes, 'Celadon');
      expect((await dbA.piecesDao.getPieceById('p1'))!.tags, 'Gift');
    }

    for (final full in [false, true]) {
      final mode = full ? 'full pull' : 'incremental pull';

      test('removing all glazes on another device clears local glazes and '
          'denormalized column on $mode while keeping tags', () async {
        await seedSyncedPieceWithGlazeAndTag();

        await Future<void>.delayed(const Duration(milliseconds: 5));
        await dbB.materialsDao.setGlazesForPiece('p1', []);
        await b.pushPieceGlazes(_uid, 'p1');

        final remotePieceDoc = (await col('pieces').doc('p1').get()).data()!;
        expect(
          remotePieceDoc[SyncService.glazesUpdatedAtField],
          isA<Timestamp>(),
        );
        expect(
          (await col(
            'pieceGlazes',
          ).where('pieceId', isEqualTo: 'p1').get()).docs,
          isEmpty,
        );

        if (full) {
          await a.pullAll(_uid);
        } else {
          await a.pullChangedSince(_uid);
        }

        expect(await dbA.materialsDao.getGlazesForPiece('p1'), isEmpty);
        final piece = (await dbA.piecesDao.getPieceById('p1'))!;
        expect(piece.glazes, isNull);
        expect(
          await dbA.piecesDao.watchAllPieces(searchQuery: 'Celadon').first,
          isEmpty,
        );
        // Tags remain untouched.
        expect(
          (await dbA.materialsDao.getTagsForPiece('p1')).map((t) => t.id),
          ['t1'],
        );
        expect(piece.tags, 'Gift');
      });

      test('removing all tags on another device clears local tags and '
          'denormalized column on $mode while keeping glazes', () async {
        await seedSyncedPieceWithGlazeAndTag();

        await Future<void>.delayed(const Duration(milliseconds: 5));
        await dbB.materialsDao.setTagsForPiece('p1', []);
        await b.pushPieceTags(_uid, 'p1');

        final remotePieceDoc = (await col('pieces').doc('p1').get()).data()!;
        expect(
          remotePieceDoc[SyncService.tagsUpdatedAtField],
          isA<Timestamp>(),
        );
        expect(
          (await col('pieceTags').where('pieceId', isEqualTo: 'p1').get()).docs,
          isEmpty,
        );

        if (full) {
          await a.pullAll(_uid);
        } else {
          await a.pullChangedSince(_uid);
        }

        expect(await dbA.materialsDao.getTagsForPiece('p1'), isEmpty);
        final piece = (await dbA.piecesDao.getPieceById('p1'))!;
        expect(piece.tags, isNull);
        expect(
          await dbA.piecesDao.watchAllPieces(searchQuery: 'Gift').first,
          isEmpty,
        );
        // Glazes remain untouched.
        expect(
          (await dbA.materialsDao.getGlazesForPiece('p1')).map((g) => g.id),
          ['g1'],
        );
        expect(piece.glazes, 'Celadon');
      });

      test('a legacy remote piece with no junction docs and no explicit marker '
          'preserves existing local-only glazes and tags on $mode', () async {
        final t0 = DateTime.now().subtract(const Duration(hours: 2));
        await remotePiece('p1', 'Legacy Bowl', t0);
        if (!full) {
          // Establish an incremental watermark on A before local backfill.
          await a.pullAll(_uid);
        } else {
          await insertPiece(dbA, 'p1', title: 'Legacy Bowl', at: t0);
        }
        await insertGlaze(dbA, 'g1', 'Celadon');
        await insertTag(dbA, 't1', 'Gift');
        await dbA.materialsDao.setGlazesForPiece('p1', [
          'g1',
        ], touchUpdatedAt: false);
        await dbA.materialsDao.setTagsForPiece('p1', [
          't1',
        ], touchUpdatedAt: false);

        if (!full) {
          // A legacy client updates the piece title without ever stamping
          // glazesUpdatedAt or tagsUpdatedAt.
          await remotePiece(
            'p1',
            'Legacy Bowl Updated',
            t0.add(const Duration(hours: 1)),
          );
          await a.pullChangedSince(_uid);
        } else {
          await a.pullAll(_uid);
        }

        expect(
          (await dbA.materialsDao.getGlazesForPiece('p1')).map((g) => g.id),
          ['g1'],
        );
        expect(
          (await dbA.materialsDao.getTagsForPiece('p1')).map((t) => t.id),
          ['t1'],
        );
        final piece = (await dbA.piecesDao.getPieceById('p1'))!;
        expect(piece.glazes, 'Celadon');
        expect(piece.tags, 'Gift');
      });

      test('an unpushed local glaze edit in the queue is not clobbered by a '
          'remote glaze clear on $mode', () async {
        await seedSyncedPieceWithGlazeAndTag();

        // B clears all glazes on Firestore.
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await dbB.materialsDao.setGlazesForPiece('p1', []);
        await b.pushPieceGlazes(_uid, 'p1');

        // A edits glazes locally and has pushPieceGlazes still queued.
        await dbA.materialsDao.setGlazesForPiece('p1', ['g2']);
        await queueA.enqueue(
          const SyncQueueEntry(
            operation: SyncOperation.pushPieceGlazes,
            entityId: 'p1',
          ),
        );

        if (full) {
          await a.pullAll(_uid);
        } else {
          await a.pullChangedSince(_uid);
        }

        expect(
          (await dbA.materialsDao.getGlazesForPiece('p1')).map((g) => g.id),
          ['g2'],
        );
        expect((await dbA.piecesDao.getPieceById('p1'))!.glazes, 'Tenmoku');
      });

      test('an unpushed local tag edit in the queue is not clobbered by a '
          'remote tag clear on $mode', () async {
        await seedSyncedPieceWithGlazeAndTag();

        // B clears all tags on Firestore.
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await dbB.materialsDao.setTagsForPiece('p1', []);
        await b.pushPieceTags(_uid, 'p1');

        // A edits tags locally and has pushPieceTags still queued.
        await dbA.materialsDao.setTagsForPiece('p1', ['t2']);
        await queueA.enqueue(
          const SyncQueueEntry(
            operation: SyncOperation.pushPieceTags,
            entityId: 'p1',
          ),
        );

        if (full) {
          await a.pullAll(_uid);
        } else {
          await a.pullChangedSince(_uid);
        }

        expect(
          (await dbA.materialsDao.getTagsForPiece('p1')).map((t) => t.id),
          ['t2'],
        );
        expect((await dbA.piecesDao.getPieceById('p1'))!.tags, 'Sold');
      });
    }

    test('explicitly clearing glazes on a legacy piece clears glazes while '
        'preserving local-only tags (and vice versa)', () async {
      final t0 = DateTime.now().subtract(const Duration(hours: 1));
      await insertPiece(dbA, 'p1', title: 'Legacy', at: t0);
      await insertGlaze(dbA, 'g1', 'Celadon');
      await insertTag(dbA, 't1', 'Gift');
      await dbA.materialsDao.setGlazesForPiece('p1', [
        'g1',
      ], touchUpdatedAt: false);
      await dbA.materialsDao.setTagsForPiece('p1', [
        't1',
      ], touchUpdatedAt: false);

      // Remote has explicit glazesUpdatedAt (empty pieceGlazes), but NO
      // tagsUpdatedAt (legacy/unmigrated tags).
      await col('pieces').doc('p1').set({
        'title': 'Legacy',
        'isArchived': false,
        'createdAt': Timestamp.fromDate(t0),
        'updatedAt': Timestamp.fromDate(t0),
        SyncService.glazesUpdatedAtField: Timestamp.fromDate(t0),
      });

      await a.pullAll(_uid);

      expect(await dbA.materialsDao.getGlazesForPiece('p1'), isEmpty);
      expect((await dbA.piecesDao.getPieceById('p1'))!.glazes, isNull);
      expect((await dbA.materialsDao.getTagsForPiece('p1')).map((t) => t.id), [
        't1',
      ]);
      expect((await dbA.piecesDao.getPieceById('p1'))!.tags, 'Gift');

      // Now remote explicitly clears tags too while keeping no glazes.
      final t1 = t0.add(const Duration(minutes: 5));
      await col('pieces').doc('p1').update({
        SyncService.tagsUpdatedAtField: Timestamp.fromDate(t1),
        'updatedAt': Timestamp.fromDate(t1),
      });

      await a.pullChangedSince(_uid);

      expect(await dbA.materialsDao.getTagsForPiece('p1'), isEmpty);
      expect((await dbA.piecesDao.getPieceById('p1'))!.tags, isNull);
    });

    test('removing all glazes, re-adding a glaze, and clearing again converges '
        'across incremental pulls', () async {
      await seedSyncedPieceWithGlazeAndTag();

      // Clear all glazes on B.
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await dbB.materialsDao.setGlazesForPiece('p1', []);
      await b.pushPieceGlazes(_uid, 'p1');
      await a.pullChangedSince(_uid);
      expect(await dbA.materialsDao.getGlazesForPiece('p1'), isEmpty);
      expect((await dbA.piecesDao.getPieceById('p1'))!.glazes, isNull);

      // Re-add g2 on B.
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await dbB.materialsDao.setGlazesForPiece('p1', ['g2']);
      await b.pushPieceGlazes(_uid, 'p1');
      await a.pullChangedSince(_uid);
      expect(
        (await dbA.materialsDao.getGlazesForPiece('p1')).map((g) => g.id),
        ['g2'],
      );
      expect((await dbA.piecesDao.getPieceById('p1'))!.glazes, 'Tenmoku');

      // Clear again on B.
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await dbB.materialsDao.setGlazesForPiece('p1', []);
      await b.pushPieceGlazes(_uid, 'p1');
      await a.pullChangedSince(_uid);
      expect(await dbA.materialsDao.getGlazesForPiece('p1'), isEmpty);
      expect((await dbA.piecesDao.getPieceById('p1'))!.glazes, isNull);
    });

    test('clearing glazes on another device still applies when only a piece '
        'title edit (not glazes) is queued locally', () async {
      await seedSyncedPieceWithGlazeAndTag();

      // B removes all glazes.
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await dbB.materialsDao.setGlazesForPiece('p1', []);
      await b.pushPieceGlazes(_uid, 'p1');

      // A edits the title locally (only pushPiece queued, not glazes).
      final localEditTime = DateTime.now();
      await retitle(dbA, 'p1', 'Local Title', localEditTime);
      await queueA.enqueue(
        const SyncQueueEntry(
          operation: SyncOperation.pushPiece,
          entityId: 'p1',
        ),
      );
      final localStamp = (await dbA.piecesDao.getPieceById('p1'))!.updatedAt;

      await a.pullChangedSince(_uid);

      expect(await dbA.materialsDao.getGlazesForPiece('p1'), isEmpty);
      final piece = (await dbA.piecesDao.getPieceById('p1'))!;
      expect(piece.glazes, isNull);
      expect(piece.title, 'Local Title');
      expect(piece.updatedAt, localStamp);
    });

    test('an explicit clear skipped because pushPieceGlazes was queued holds '
        'the pieces watermark so the next incremental pull applies it once '
        'unqueued', () async {
      final tInitial = DateTime.now().subtract(const Duration(minutes: 20));
      final tClear = DateTime.now().subtract(const Duration(minutes: 10));
      await col('pieces').doc('p1').set({
        'title': 'Bowl',
        'isArchived': false,
        'createdAt': Timestamp.fromDate(tInitial),
        'updatedAt': Timestamp.fromDate(tInitial),
        SyncService.glazesUpdatedAtField: Timestamp.fromDate(tInitial),
      });
      await col('glazes').doc('g1').set({
        'name': 'Celadon',
        'sortOrder': 0,
        'createdAt': Timestamp.fromDate(tInitial),
        'updatedAt': Timestamp.fromDate(tInitial),
      });
      await col('pieceGlazes').doc('pg1').set({
        'pieceId': 'p1',
        'glazeOptionId': 'g1',
        'sortOrder': 0,
      });
      // A pulls p1 + g1; its pieces watermark is now tInitial.
      await a.pullAll(_uid);
      expect(
        (await dbA.materialsDao.getGlazesForPiece('p1')).map((g) => g.id),
        ['g1'],
      );

      // B removes all glazes at tClear (after tInitial), followed by a newer
      // unrelated piece p2 at now that would otherwise carry the pieces
      // watermark 10 minutes past tClear.
      await col('pieceGlazes').doc('pg1').delete();
      await col('pieces').doc('p1').update({
        SyncService.glazesUpdatedAtField: Timestamp.fromDate(tClear),
        'updatedAt': Timestamp.fromDate(tClear),
      });
      await remotePiece('p2', 'Newer Mug', DateTime.now());

      const glazeEntry = SyncQueueEntry(
        operation: SyncOperation.pushPieceGlazes,
        entityId: 'p1',
      );
      await queueA.enqueue(glazeEntry);

      // Only pushPieceGlazes is queued (not pushPiece), so pieces merges p1
      // while _pullJunctions skips the explicit clear and holds the pieces
      // watermark behind tClear.
      await a.pullChangedSince(_uid);
      expect(
        (await dbA.materialsDao.getGlazesForPiece('p1')).map((g) => g.id),
        ['g1'],
      );

      // Once the queue entry is gone without replacing the remote doc, the
      // next incremental pull re-reads p1 and applies the explicit clear.
      await queueA.remove(glazeEntry);
      await a.pullChangedSince(_uid);

      expect(await dbA.materialsDao.getGlazesForPiece('p1'), isEmpty);
      expect((await dbA.piecesDao.getPieceById('p1'))!.glazes, isNull);
    });

    test(
      'a glaze edit made mid-pull is not clobbered by an explicit remote clear',
      () async {
        final hooked = _QueryHookFirestore();
        final serviceA = SyncService(dbA, hooked, storage, queue: queueA);
        final t0 = DateTime.now().subtract(const Duration(hours: 1));
        await insertPiece(dbA, 'p1', title: 'Bowl', at: t0);
        await insertGlaze(dbA, 'g1', 'Celadon');
        await insertGlaze(dbA, 'g2', 'Tenmoku');
        await dbA.materialsDao.setGlazesForPiece('p1', [
          'g1',
        ], touchUpdatedAt: false);

        // Remote explicitly cleared p1's glazes.
        final tClear = t0.add(const Duration(minutes: 10));
        await hooked.doc('users/$_uid/pieces/p1').set({
          'title': 'Bowl',
          'isArchived': false,
          'createdAt': Timestamp.fromDate(t0),
          'updatedAt': Timestamp.fromDate(tClear),
          SyncService.glazesUpdatedAtField: Timestamp.fromDate(tClear),
        });

        // After the pull reads `pieces` (and before it merges `pieceGlazes`),
        // the user locally picks g2 on Device A (moving p1.updatedAt).
        hooked.afterQuery = (collection) async {
          if (collection == 'pieceGlazes') {
            await dbA.materialsDao.setGlazesForPiece('p1', ['g2']);
          }
        };

        await serviceA.pullAll(_uid);

        expect(
          (await dbA.materialsDao.getGlazesForPiece('p1')).map((g) => g.id),
          ['g2'],
        );
        expect((await dbA.piecesDao.getPieceById('p1'))!.glazes, 'Tenmoku');
      },
    );
  });

  group('material deletion & rename cross-device convergence', () {
    test('deleting a synced glaze or tag removes remote junctions so neither '
        'device resurrects zombie links on pull', () async {
      final t0 = DateTime.now().subtract(const Duration(hours: 1));
      await insertPiece(dbA, 'p1', title: 'Bowl', at: t0);
      await insertPiece(dbA, 'p2', title: 'Mug', at: t0);
      await insertGlaze(dbA, 'g1', 'Celadon');
      await insertGlaze(dbA, 'g2', 'Tenmoku');
      await dbA
          .into(dbA.tagOptions)
          .insert(
            TagOptionsCompanion.insert(id: 't1', name: 'Gift', createdAt: t0),
          );
      await dbA.materialsDao.setGlazesForPiece('p1', ['g1']);
      await dbA.materialsDao.setGlazesForPiece('p2', ['g1', 'g2']);
      await dbA.materialsDao.setTagsForPiece('p1', ['t1']);
      await a.pushPiece(_uid, 'p1');
      await a.pushPiece(_uid, 'p2');
      await a.pushGlaze(_uid, 'g1');
      await a.pushGlaze(_uid, 'g2');
      await a.pushTag(_uid, 't1');
      await a.pushPieceGlazes(_uid, 'p1');
      await a.pushPieceGlazes(_uid, 'p2');
      await a.pushPieceTags(_uid, 'p1');

      // Both devices start fully synced.
      await a.pullAll(_uid);
      await b.pullAll(_uid);
      expect((await dbB.piecesDao.getPieceById('p1'))!.glazes, 'Celadon');
      expect(
        (await dbB.piecesDao.getPieceById('p2'))!.glazes,
        'Celadon, Tenmoku',
      );
      expect((await dbB.piecesDao.getPieceById('p1'))!.tags, 'Gift');

      // Device A deletes g1 and t1 and pushes their deletions.
      await dbA.materialsDao.deleteGlaze('g1');
      await dbA.materialsDao.deleteTag('t1');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await a.pushDeletion(_uid, 'glazes', 'g1');
      await a.pushDeletion(_uid, 'tags', 't1');

      // Remote junction collections contain no orphaned g1 or t1 docs.
      final remoteGlazes = await col('pieceGlazes').get();
      expect(remoteGlazes.docs.map((d) => (d.data() as Map)['glazeOptionId']), [
        'g2',
      ]);
      expect((await col('pieceTags').get()).docs, isEmpty);

      // Device A's own closing pull must not resurrect deleted junction rows.
      await a.pullChangedSince(_uid);
      expect(await dbA.select(dbA.pieceGlazes).get(), hasLength(1));
      expect(await dbA.select(dbA.pieceTags).get(), isEmpty);

      // Device B pulls incrementally and converges without zombie rows.
      await b.pullChangedSince(_uid);
      expect(await dbB.materialsDao.getGlazesForPiece('p1'), isEmpty);
      expect(
        (await dbB.materialsDao.getGlazesForPiece('p2')).map((g) => g.id),
        ['g2'],
      );
      expect(await dbB.materialsDao.getTagsForPiece('p1'), isEmpty);
      expect((await dbB.piecesDao.getPieceById('p1'))!.glazes, isNull);
      expect((await dbB.piecesDao.getPieceById('p2'))!.glazes, 'Tenmoku');
      expect((await dbB.piecesDao.getPieceById('p1'))!.tags, isNull);
      expect(await dbB.select(dbB.pieceGlazes).get(), hasLength(1));
      expect(await dbB.select(dbB.pieceTags).get(), isEmpty);
    });

    test('a glaze or tag renamed on another device rebuilds denormalized piece '
        'text even when that piece has a queued local link edit', () async {
      final t0 = DateTime.now().subtract(const Duration(hours: 1));
      await insertPiece(dbA, 'p1', title: 'Bowl', at: t0);
      await insertGlaze(dbA, 'g1', 'Celadon');
      await dbA
          .into(dbA.tagOptions)
          .insert(
            TagOptionsCompanion.insert(id: 't1', name: 'Gift', createdAt: t0),
          );
      await dbA.materialsDao.setGlazesForPiece('p1', ['g1']);
      await dbA.materialsDao.setTagsForPiece('p1', ['t1']);
      await a.pushPiece(_uid, 'p1');
      await a.pushGlaze(_uid, 'g1');
      await a.pushTag(_uid, 't1');
      await a.pushPieceGlazes(_uid, 'p1');
      await a.pushPieceTags(_uid, 'p1');
      await b.pullAll(_uid);

      // Device A renames g1 and t1.
      await dbA.materialsDao.updateGlazeName('g1', 'Celadon Blue');
      await dbA.materialsDao.updateTagName('t1', 'Gifted');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await a.pushGlaze(_uid, 'g1');
      await a.pushTag(_uid, 't1');

      // Device B has queued pushPieceGlazes/pushPieceTags so _pullJunctions
      // skips p1, yet _insertGlazeFromRemote/_insertTagFromRemote still
      // rebuilds denormalized text without moving p1.updatedAt.
      final queueB = SyncQueue();
      await queueB.enqueue(
        const SyncQueueEntry(
          operation: SyncOperation.pushPieceGlazes,
          entityId: 'p1',
        ),
      );
      await queueB.enqueue(
        const SyncQueueEntry(
          operation: SyncOperation.pushPieceTags,
          entityId: 'p1',
        ),
      );
      final stampBefore = (await dbB.piecesDao.getPieceById('p1'))!.updatedAt;
      final serviceB = SyncService(dbB, firestore, storage, queue: queueB);

      await serviceB.pullChangedSince(_uid);

      final piece = (await dbB.piecesDao.getPieceById('p1'))!;
      expect(piece.glazes, 'Celadon Blue');
      expect(piece.tags, 'Gifted');
      expect(piece.updatedAt, stampBefore);
    });
  });
}

/// A fake Firestore that runs [afterQuery] once a read of a collection in a
/// user's tree has returned, before the reader sees it — standing in for a
/// push that lands while a pull's query is in the air.
class _QueryHookFirestore extends FakeFirebaseFirestore {
  _QueryHookFirestore({super.clock});

  Future<void> Function(String collection)? afterQuery;

  @override
  DocumentReference<Map<String, dynamic>> doc(String path) {
    final inner = super.doc(path);
    return path.split('/').length == 2 ? _HookedUserDoc(inner, this) : inner;
  }
}

// ignore: subtype_of_sealed_class
class _HookedUserDoc implements DocumentReference<Map<String, dynamic>> {
  _HookedUserDoc(this._inner, this._firestore);

  final DocumentReference<Map<String, dynamic>> _inner;
  final _QueryHookFirestore _firestore;

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _HookedCollection(_inner.collection(path), _firestore);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _HookedCollection implements CollectionReference<Map<String, dynamic>> {
  _HookedCollection(this._inner, this._firestore);

  final CollectionReference<Map<String, dynamic>> _inner;
  final _QueryHookFirestore _firestore;

  @override
  String get id => _inner.id;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _inner.doc(path);

  @override
  Query<Map<String, dynamic>> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) => _HookedQuery(
    _inner.where(
      field,
      isEqualTo: isEqualTo,
      isNotEqualTo: isNotEqualTo,
      isLessThan: isLessThan,
      isLessThanOrEqualTo: isLessThanOrEqualTo,
      isGreaterThan: isGreaterThan,
      isGreaterThanOrEqualTo: isGreaterThanOrEqualTo,
      arrayContains: arrayContains,
      arrayContainsAny: arrayContainsAny,
      whereIn: whereIn,
      whereNotIn: whereNotIn,
      isNull: isNull,
    ),
    id,
    _firestore,
  );

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    final snap = await _inner.get(options);
    await _firestore.afterQuery?.call(id);
    return snap;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _HookedQuery implements Query<Map<String, dynamic>> {
  _HookedQuery(this._inner, this._collectionId, this._firestore);

  final Query<Map<String, dynamic>> _inner;
  final String _collectionId;
  final _QueryHookFirestore _firestore;

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    final snap = await _inner.get(options);
    await _firestore.afterQuery?.call(_collectionId);
    return snap;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
