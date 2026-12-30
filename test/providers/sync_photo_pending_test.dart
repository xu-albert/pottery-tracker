import 'dart:async';
import 'dart:io';

import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_storage_mocks/firebase_storage_mocks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pottery_tracker/database/database.dart';
import 'package:pottery_tracker/providers/auth_provider.dart';
import 'package:pottery_tracker/providers/sync_provider.dart';
import 'package:pottery_tracker/services/image_service.dart';
import 'package:pottery_tracker/services/piece_writer.dart';
import 'package:pottery_tracker/services/sync_queue.dart';
import 'package:pottery_tracker/services/sync_service.dart';
import 'package:pottery_tracker/services/sync_trigger.dart';
import 'package:pottery_tracker/services/telemetry_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../helpers/fixtures.dart';

class _Service extends SyncService {
  _Service(super.db, super.firestore, super.storage, {super.queue});
  bool failUpload = true;
  Completer<void>? _pulled;

  /// Holds every photo upload until completed, standing in for a slow one.
  Completer<void>? uploadGate;
  int uploadsHeld = 0;

  /// Runs once a snapshot has been read and before it is staged.
  Future<void> Function()? afterSnapshotRead;

  /// Completes once the next incremental pull has finished: the pull that
  /// follows a sync's pushes, which it only starts after its photo uploads
  /// have settled. A first sync's full pull, made before it pushes, does not
  /// count.
  Future<void> expectPull() {
    _pulled = Completer<void>();
    return _pulled!.future;
  }

  void _notifyPulled() {
    _pulled?.complete();
    _pulled = null;
  }

  @override
  Future<void> uploadPhotoFile(String uid, String photoId) async {
    if (failUpload) throw Exception('storage unavailable');
    final gate = uploadGate;
    if (gate != null) {
      uploadsHeld++;
      await gate.future;
    }
    await super.uploadPhotoFile(uid, photoId);
  }

  @override
  Future<List<SyncQueueEntry>> fullUploadEntries(String uid) async {
    final entries = await super.fullUploadEntries(uid);
    await afterSnapshotRead?.call();
    return entries;
  }

  @override
  Future<void> pullChangedSince(String uid) async {
    await super.pullChangedSince(uid);
    _notifyPulled();
  }
}

/// Counts what reaches Storage: file uploads, and the download-URL lookups
/// that each precede publishing an uploaded file's URL on its photo document.
class _CountingStorage extends MockFirebaseStorage {
  int uploads = 0;
  int urlLookups = 0;

  /// Holds each file upload until completed; the object exists only after.
  Completer<void>? putFileGate;
  int putFilesHeld = 0;

  @override
  Reference ref([String? path]) => _CountingReference(super.ref(path), this);
}

class _CountingReference implements Reference {
  _CountingReference(this._inner, this._storage);
  final Reference _inner;
  final _CountingStorage _storage;

  @override
  UploadTask putFile(File file, [SettableMetadata? metadata]) {
    _storage.uploads++;
    final gate = _storage.putFileGate;
    if (gate == null) return _inner.putFile(file, metadata);
    _storage.putFilesHeld++;
    return _HeldUpload(
      gate.future.then<TaskSnapshot>((_) => _inner.putFile(file, metadata)),
    );
  }

  @override
  UploadTask putData(Uint8List data, [SettableMetadata? metadata]) {
    _storage.uploads++;
    final gate = _storage.putFileGate;
    if (gate == null) return _inner.putData(data, metadata);
    _storage.putFilesHeld++;
    return _HeldUpload(
      gate.future.then<TaskSnapshot>((_) => _inner.putData(data, metadata)),
    );
  }

  @override
  Future<void> delete() => _inner.delete();

  @override
  Future<String> getDownloadURL() {
    _storage.urlLookups++;
    return _inner.getDownloadURL();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _HeldUpload implements UploadTask {
  _HeldUpload(this._done);
  final Future<TaskSnapshot> _done;

  @override
  Future<S> then<S>(
    FutureOr<S> Function(TaskSnapshot) onValue, {
    Function? onError,
  }) => _done.then(onValue, onError: onError);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _waitUntil(Future<bool> Function() predicate) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!await predicate()) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('condition was not met');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final full in [true, false]) {
    test('${full ? 'full' : 'incremental'} sync keeps failed photos pending '
        'across restart and clears them after upload', () async {
      SharedPreferences.setMockInitialValues({
        if (!full)
          '${SyncService.lastPulledAtPrefix}user-1': DateTime(
            2020,
          ).millisecondsSinceEpoch,
      });
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final dir = Directory.systemTemp.createTempSync('photo_pending_');
      final file = File('${dir.path}/photo.jpg')
        ..writeAsBytesSync(makeValidJpegBytes());
      final now = DateTime(2026);
      await db.piecesDao.insertPiece(
        PiecesCompanion.insert(id: 'piece', createdAt: now, updatedAt: now),
      );
      await db.photosDao.insertPhoto(
        PhotosCompanion.insert(
          id: 'photo',
          pieceId: 'piece',
          localPath: file.path,
          dateTaken: now,
          createdAt: now,
        ),
      );
      final firestore = FakeFirebaseFirestore();
      final service = _Service(db, firestore, MockFirebaseStorage());
      final queue = SyncQueue();
      await service.pushPhoto('user-1', 'photo');
      await queue.enqueue(
        const SyncQueueEntry(
          operation: SyncOperation.pushPhotoFile,
          entityId: 'photo',
        ),
      );
      ProviderContainer makeContainer() => ProviderContainer(
        overrides: [
          authProvider.overrideWith(
            (_) => AuthNotifier.withState(
              const AuthState(status: AuthStatus.unauthenticated),
            ),
          ),
          syncServiceProvider.overrideWithValue(service),
          syncQueueProvider.overrideWithValue(SyncQueue()),
        ],
      );
      var container = makeContainer();
      addTearDown(() async {
        container.dispose();
        await db.close();
        dir.deleteSync(recursive: true);
      });
      Future<void> signIn() async {
        container.read(syncStateProvider.notifier);
        final pulled = service.expectPull();
        container.read(authProvider.notifier).state = const AuthState(
          status: AuthStatus.authenticated,
          uid: 'user-1',
        );
        await pulled.timeout(const Duration(seconds: 5));
        await _waitUntil(
          () async =>
              container.read(syncStateProvider).status != SyncStatus.syncing,
        );
      }

      await signIn();
      expect(
        container.read(syncStateProvider).pendingCount,
        1,
        reason: 'an unuploaded photo must prevent the backed-up claim',
      );
      container.dispose();
      container = makeContainer();
      await signIn();
      expect(container.read(syncStateProvider).pendingCount, 1);
      service.failUpload = false;
      await container.read(syncStateProvider.notifier).syncNow();
      expect(container.read(syncStateProvider).pendingCount, 0);
      expect((await db.photosDao.getPhotoById('photo'))!.cloudUrl, isNotNull);
      // Publishing the URL is part of upload completion too: a non-not-found
      // Firestore failure keeps the photo pending in local state.
      await db.photosDao.updatePhoto(
        const PhotosCompanion(id: Value('photo'), cloudUrl: Value(null)),
      );
      final failingFirestore = _FailingPhotoUpdateFirestore(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
      );
      await failingFirestore.doc('users/user-1/photos/photo').set({
        'pieceId': 'piece',
      });
      final failingService = SyncService(
        db,
        failingFirestore,
        MockFirebaseStorage(),
      );
      await expectLater(
        failingService.uploadPhotoFile('user-1', 'photo'),
        throwsA(
          isA<FirebaseException>().having((e) => e.code, 'code', 'unavailable'),
        ),
      );
      expect(await service.pendingPhotoUploadIds(), {'photo'});
      await service.pushPhoto('user-1', 'photo');

      // The debounced path also counts this file exactly once while queued,
      // and continues counting it after its failed attempt leaves the queue.
      service.failUpload = true;
      await container
          .read(syncQueueProvider)
          .enqueue(
            const SyncQueueEntry(
              operation: SyncOperation.pushPhotoFile,
              entityId: 'photo',
            ),
          );
      final previous = container.read(syncStateProvider).lastSyncedAt;
      container.read(syncStateProvider.notifier).scheduleProcessQueue();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(container.read(syncStateProvider).pendingCount, 1);
      await _waitUntil(
        () async => await container.read(syncQueueProvider).pendingCount == 0,
      );
      expect(await container.read(syncQueueProvider).pendingCount, 0);
      expect(container.read(syncStateProvider).pendingCount, 1);
      expect(
        container.read(syncStateProvider).lastSyncedAt,
        previous,
        reason: 'a queue-only drain does not prove a full sync',
      );
      service.failUpload = false;
      await container.read(syncStateProvider.notifier).syncNow();
      expect(container.read(syncStateProvider).pendingCount, 0);

      // Deleted photos must not leave phantom pending work.
      await db.photosDao.updatePhoto(
        const PhotosCompanion(id: Value('photo'), cloudUrl: Value(null)),
      );
      await db.photosDao.deletePhoto('photo');
      await container.read(syncStateProvider.notifier).syncNow();
      expect(container.read(syncStateProvider).pendingCount, 0);
    });
  }

  group('a photo upload in flight', () {
    late AppDatabase db;
    late Directory dir;
    late FakeFirebaseFirestore firestore;
    late _CountingStorage storage;
    late _Service service;
    late ProviderContainer container;

    setUp(() async {
      // Synced before, so signing in takes the incremental path and retries
      // the pending photo from its row.
      SharedPreferences.setMockInitialValues({
        '${SyncService.lastPulledAtPrefix}user-1': DateTime(
          2020,
        ).millisecondsSinceEpoch,
      });
      db = AppDatabase.forTesting(NativeDatabase.memory());
      dir = Directory.systemTemp.createTempSync('photo_once_');
      final file = File('${dir.path}/photo.jpg')
        ..writeAsBytesSync(makeValidJpegBytes());
      final now = DateTime(2026);
      await db.piecesDao.insertPiece(
        PiecesCompanion.insert(id: 'piece', createdAt: now, updatedAt: now),
      );
      await db.photosDao.insertPhoto(
        PhotosCompanion.insert(
          id: 'photo',
          pieceId: 'piece',
          localPath: file.path,
          dateTaken: now,
          createdAt: now,
        ),
      );
      firestore = FakeFirebaseFirestore();
      storage = _CountingStorage();
      service = _Service(db, firestore, storage)
        ..failUpload = false
        ..uploadGate = Completer<void>();
      await service.pushPhoto('user-1', 'photo');
      container = ProviderContainer(
        overrides: [
          authProvider.overrideWith(
            (_) => AuthNotifier.withState(
              const AuthState(status: AuthStatus.unauthenticated),
            ),
          ),
          syncServiceProvider.overrideWithValue(service),
          syncQueueProvider.overrideWithValue(SyncQueue()),
        ],
      );
      container.read(syncStateProvider.notifier);
    });

    tearDown(() async {
      container.dispose();
      await db.close();
      dir.deleteSync(recursive: true);
    });

    Future<void> signInWithUploadHeld() async {
      container.read(authProvider.notifier).state = const AuthState(
        status: AuthStatus.authenticated,
        uid: 'user-1',
      );
      await _waitUntil(() async => service.uploadsHeld == 1);
    }

    Future<void> settled() => _waitUntil(() async {
      final state = container.read(syncStateProvider);
      return state.status == SyncStatus.idle &&
          state.pendingCount == 0 &&
          state.lastSyncedAt != null;
    });

    Future<void> expectUploadedOnce() async {
      expect(storage.uploads, 1, reason: 'the photo file reaches Storage once');
      expect(
        storage.urlLookups,
        1,
        reason: 'and its URL is published on the photo document once',
      );
      final url = (await db.photosDao.getPhotoById('photo'))!.cloudUrl;
      expect(url, isNotNull);
      final remote = await firestore.doc('users/user-1/photos/photo').get();
      expect(remote.data()!['cloudUrl'], url);
    }

    test('a forced sync does not upload a photo whose retry is still '
        'uploading', () async {
      await signInWithUploadHeld();

      final forced = container
          .read(syncStateProvider.notifier)
          .syncNow(forceFullSync: true);
      await _waitUntil(() async => (await SyncQueue().getAll()).isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      service.uploadGate!.complete();
      await forced;
      await settled();

      await expectUploadedOnce();
    });

    test('a forced sync does not upload a photo delivered while it reads its '
        'snapshot', () async {
      await SyncQueue().enqueue(
        const SyncQueueEntry(
          operation: SyncOperation.pushPhotoFile,
          entityId: 'photo',
        ),
      );
      await signInWithUploadHeld();

      // The snapshot reads the photo as not yet uploaded; the held upload
      // then lands and retires its queue entry before the snapshot is staged.
      service.afterSnapshotRead = () async {
        service.afterSnapshotRead = null;
        service.uploadGate!.complete();
        await _waitUntil(() async => (await SyncQueue().getAll()).isEmpty);
      };
      await container
          .read(syncStateProvider.notifier)
          .syncNow(forceFullSync: true);
      await settled();

      await expectUploadedOnce();
    });

    test('a piece deleted during the upload keeps its file out of Storage '
        'and its URL unpublished', () async {
      service.uploadGate = null;
      storage.putFileGate = Completer<void>();
      container.read(authProvider.notifier).state = const AuthState(
        status: AuthStatus.authenticated,
        uid: 'user-1',
      );
      await _waitUntil(() async => storage.putFilesHeld == 1);

      // The piece is deleted while its photo's file is still uploading, and
      // that deletion reaches the cloud before the file does.
      await db.photosDao.deletePhotosForPiece('piece');
      await db.piecesDao.deletePiece('piece');
      await container.read(syncTriggerProvider).afterPieceDeletion('piece', [
        'photo',
      ]);
      await _waitUntil(() async => (await SyncQueue().getAll()).isEmpty);
      final photoDoc = firestore.doc('users/user-1/photos/photo');
      expect((await photoDoc.get()).data()!['deletedAt'], isNotNull);

      storage.putFileGate!.complete();
      await settled();

      expect(
        storage.storedFilesMap.keys,
        isNot(contains('users/user-1/photos/piece/photo.jpg')),
        reason: "the deleted piece's photo must not stay in Storage",
      );
      expect(
        (await photoDoc.get()).data()!['cloudUrl'],
        isNull,
        reason: 'a deleted photo gets no URL published',
      );
    });
  });

  test(
    'a best-effort photo upload failure is reported via TelemetryService with '
    'sanitized low-cardinality context',
    () async {
      SharedPreferences.setMockInitialValues({
        '${SyncService.lastPulledAtPrefix}user-1': DateTime(
          2020,
        ).millisecondsSinceEpoch,
      });
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final dir = Directory.systemTemp.createTempSync('photo_report_');
      final file = File('${dir.path}/photo.jpg')
        ..writeAsBytesSync(makeValidJpegBytes());
      final now = DateTime(2026);
      await db.piecesDao.insertPiece(
        PiecesCompanion.insert(id: 'piece', createdAt: now, updatedAt: now),
      );
      await db.photosDao.insertPhoto(
        PhotosCompanion.insert(
          id: 'photo',
          pieceId: 'piece',
          localPath: file.path,
          dateTaken: now,
          createdAt: now,
        ),
      );
      final service = _Service(
        db,
        FakeFirebaseFirestore(),
        MockFirebaseStorage(),
      )..failUpload = true;
      await service.pushPhoto('user-1', 'photo');

      final reported = <(Object, String)>[];
      final telemetry = TelemetryService(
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
      final container = ProviderContainer(
        overrides: [
          authProvider.overrideWith(
            (_) => AuthNotifier.withState(
              const AuthState(status: AuthStatus.authenticated, uid: 'user-1'),
            ),
          ),
          syncServiceProvider.overrideWithValue(service),
          syncQueueProvider.overrideWithValue(SyncQueue()),
          syncStateProvider.overrideWith(
            (ref) => SyncNotifier(
              ref,
              ref.watch(syncQueueProvider),
              ref.watch(syncServiceProvider),
              telemetry: telemetry,
            ),
          ),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await db.close();
        dir.deleteSync(recursive: true);
      });

      final pulled = service.expectPull();
      container.read(syncStateProvider.notifier);
      await pulled.timeout(const Duration(seconds: 5));

      expect(reported, hasLength(1));
      expect(reported.single.$2, 'photo.upload');
      expect(reported.single.$1.toString(), 'photo.upload: _Exception');
      expect(reported.single.$1.toString(), isNot(contains('photo.jpg')));
      expect(reported.single.$1.toString(), isNot(contains('user-1')));
    },
  );

  test('photo upload retry converges in one upload when Firestore photo doc is '
      'missing instead of re-uploading JPEG on every sync', () async {
    SharedPreferences.setMockInitialValues({
      '${SyncService.lastPulledAtPrefix}user-1': DateTime(
        2020,
      ).millisecondsSinceEpoch,
    });
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final dir = Directory.systemTemp.createTempSync('photo_missing_doc_');
    final file = File('${dir.path}/photo.jpg')
      ..writeAsBytesSync(makeValidJpegBytes());
    final taken = DateTime(2026, 2, 14, 16, 45);
    final created = DateTime(2026, 2, 14, 17, 0);
    await db.piecesDao.insertPiece(
      PiecesCompanion.insert(
        id: 'piece',
        createdAt: created,
        updatedAt: created,
      ),
    );
    await db.photosDao.insertPhoto(
      PhotosCompanion.insert(
        id: 'photo',
        pieceId: 'piece',
        localPath: file.path,
        dateTaken: taken,
        createdAt: created,
        sortOrder: const Value(2),
      ),
    );
    final firestore = FakeFirebaseFirestore();
    final storage = _CountingStorage();
    final queue = SyncQueue();
    final service = _Service(db, firestore, storage)..failUpload = false;
    // Firestore has NO users/user-1/photos/photo doc and queue is empty:
    // syncNow discovers the unuploaded photo solely via pendingPhotoUploadIds.
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith(
          (_) => AuthNotifier.withState(
            const AuthState(status: AuthStatus.unauthenticated),
          ),
        ),
        syncServiceProvider.overrideWithValue(service),
        syncQueueProvider.overrideWithValue(queue),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
      dir.deleteSync(recursive: true);
    });

    container.read(syncStateProvider.notifier);
    final pulled = service.expectPull();
    container.read(authProvider.notifier).state = const AuthState(
      status: AuthStatus.authenticated,
      uid: 'user-1',
    );
    await pulled.timeout(const Duration(seconds: 5));
    await _waitUntil(
      () async =>
          container.read(syncStateProvider).status == SyncStatus.idle &&
          container.read(syncStateProvider).lastSyncedAt != null,
    );

    // A second sync must not re-upload the already-converged photo.
    await container.read(syncStateProvider.notifier).syncNow();

    expect(storage.uploads, 1);
    expect(storage.urlLookups, 1);
    expect(container.read(syncStateProvider).pendingCount, 0);
    final local = (await db.photosDao.getPhotoById('photo'))!;
    expect(local.cloudUrl, isNotNull);
    final remote = await firestore.doc('users/user-1/photos/photo').get();
    expect(remote.exists, isTrue);
    expect(remote.data()!['pieceId'], 'piece');
    expect(remote.data()!['cloudUrl'], local.cloudUrl);
    expect((remote.data()!['dateTaken'] as Timestamp).toDate(), taken);
    expect((remote.data()!['createdAt'] as Timestamp).toDate(), created);
    expect(remote.data()!['sortOrder'], 2);
    expect(remote.data()!['updatedAt'], isA<Timestamp>());
  });

  test(
    'first sign-in uploads each locally created photo exactly once alongside '
    'queued deletions',
    () async {
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final dir = Directory.systemTemp.createTempSync('first_signin_once_');
      final f1 = File('${dir.path}/ph1.jpg')
        ..writeAsBytesSync(makeValidJpegBytes());
      final f2 = File('${dir.path}/ph2.jpg')
        ..writeAsBytesSync(makeValidJpegBytes(seed: 2));
      final fGone = File('${dir.path}/phGone.jpg')
        ..writeAsBytesSync(makeValidJpegBytes(seed: 3));
      final firestore = FakeFirebaseFirestore();
      final storage = _CountingStorage();
      final queue = SyncQueue();
      final trigger = SyncTrigger(queue);
      final writer = PieceWriter(
        piecesDao: db.piecesDao,
        photosDao: db.photosDao,
        imageService: ImageService(),
        syncTrigger: trigger,
      );

      // Signed out: user creates 3 pieces with photos and deletes 1 of them,
      // leaving pushPiece/pushPhoto/pushPhotoFile and deletePiece/deletePhoto
      // entries in the durable queue before first sign-in.
      const p1 = 'p1';
      const p2 = 'p2';
      const pGone = 'p-gone';
      await writer.createPiece(
        pieceId: p1,
        photos: [
          ImageResult(
            photoId: 'ph1',
            localPath: f1.path,
            thumbnailPath: f1.path,
            dateTaken: DateTime(2026, 1, 1),
          ),
        ],
      );
      await writer.createPiece(
        pieceId: p2,
        photos: [
          ImageResult(
            photoId: 'ph2',
            localPath: f2.path,
            thumbnailPath: f2.path,
            dateTaken: DateTime(2026, 1, 2),
          ),
        ],
      );
      await writer.createPiece(
        pieceId: pGone,
        photos: [
          ImageResult(
            photoId: 'ph-gone',
            localPath: fGone.path,
            thumbnailPath: fGone.path,
            dateTaken: DateTime(2026, 1, 3),
          ),
        ],
      );
      await writer.deletePiece(pGone);

      final service = _Service(db, firestore, storage)..failUpload = false;
      final container = ProviderContainer(
        overrides: [
          authProvider.overrideWith(
            (_) => AuthNotifier.withState(
              const AuthState(status: AuthStatus.unauthenticated),
            ),
          ),
          syncServiceProvider.overrideWithValue(service),
          syncQueueProvider.overrideWithValue(queue),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await db.close();
        dir.deleteSync(recursive: true);
      });

      container.read(syncStateProvider.notifier);
      final pulled = service.expectPull();
      container.read(authProvider.notifier).state = const AuthState(
        status: AuthStatus.authenticated,
        uid: 'user-1',
      );
      await pulled.timeout(const Duration(seconds: 5));
      await _waitUntil(
        () async =>
            container.read(syncStateProvider).status == SyncStatus.idle &&
            container.read(syncStateProvider).lastSyncedAt != null &&
            container.read(syncStateProvider).pendingCount == 0,
      );

      expect(
        storage.uploads,
        2,
        reason: 'each surviving photo must be uploaded once, never doubled',
      );
      expect(storage.urlLookups, 2);
      expect(await queue.pendingCount, 0);
      expect(
        (await firestore.doc('users/user-1/pieces/$p1').get()).exists,
        isTrue,
      );
      expect(
        (await firestore.doc('users/user-1/pieces/$p2').get()).exists,
        isTrue,
      );
      final goneDoc = await firestore.doc('users/user-1/pieces/$pGone').get();
      expect(goneDoc.data()?['deletedAt'], isNotNull);
    },
  );

  test('photo upload recovery still executes when an unrelated metadata queue '
      'entry fails all retries', () async {
    SharedPreferences.setMockInitialValues({
      '${SyncService.lastPulledAtPrefix}user-1': DateTime(
        2020,
      ).millisecondsSinceEpoch,
    });
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final dir = Directory.systemTemp.createTempSync('retry_order_');
    final file = File('${dir.path}/ph1.jpg')
      ..writeAsBytesSync(makeValidJpegBytes());
    final now = DateTime(2026);
    await db.piecesDao.insertPiece(
      PiecesCompanion.insert(id: 'p-broken', createdAt: now, updatedAt: now),
    );
    await db.piecesDao.insertPiece(
      PiecesCompanion.insert(id: 'p-ok', createdAt: now, updatedAt: now),
    );
    await db.photosDao.insertPhoto(
      PhotosCompanion.insert(
        id: 'ph1',
        pieceId: 'p-ok',
        localPath: file.path,
        dateTaken: now,
        createdAt: now,
      ),
    );
    final firestore = FakeFirebaseFirestore();
    final storage = _CountingStorage();
    final queue = SyncQueue();
    // Queue an unrelated metadata entry whose push will fail all 3 retries.
    // ph1 has no queue entry; syncNow recovers it via pendingPhotoUploadIds.
    await queue.enqueue(
      const SyncQueueEntry(
        operation: SyncOperation.pushPiece,
        entityId: 'p-broken',
      ),
    );
    final service = _FailingPieceSyncService(
      db,
      firestore,
      storage,
      queue: queue,
      failingPieceId: 'p-broken',
    );
    await service.pushPhoto('user-1', 'ph1');

    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith(
          (_) => AuthNotifier.withState(
            const AuthState(status: AuthStatus.unauthenticated),
          ),
        ),
        syncServiceProvider.overrideWithValue(service),
        syncQueueProvider.overrideWithValue(queue),
        syncStateProvider.overrideWith(
          (ref) =>
              SyncNotifier(ref, queue, service, clock: const _ImmediateClock()),
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
      dir.deleteSync(recursive: true);
    });

    container.read(syncStateProvider.notifier);
    final pulled = service.expectPull();
    container.read(authProvider.notifier).state = const AuthState(
      status: AuthStatus.authenticated,
      uid: 'user-1',
    );
    await pulled.timeout(const Duration(seconds: 5));
    await _waitUntil(
      () async => container.read(syncStateProvider).status == SyncStatus.error,
    );

    // Independent Cloud Storage photo upload recovery succeeded.
    expect(storage.uploads, 1);
    expect(await service.pendingPhotoUploadIds(), isEmpty);
    final local = (await db.photosDao.getPhotoById('ph1'))!;
    expect(local.cloudUrl, isNotNull);
    final remote = await firestore.doc('users/user-1/photos/ph1').get();
    expect(remote.data()!['cloudUrl'], local.cloudUrl);

    // Failing metadata entry stayed queued and did not advance lastSyncedAt.
    expect(service.failedPieceAttempts, 3);
    expect(await queue.getAll(), [
      const SyncQueueEntry(
        operation: SyncOperation.pushPiece,
        entityId: 'p-broken',
      ),
    ]);
    expect(container.read(syncStateProvider).pendingCount, 1);
    expect(container.read(syncStateProvider).lastSyncedAt, isNull);
  });
}

class _ImmediateClock extends SyncClock {
  const _ImmediateClock();

  @override
  Future<void> sleep(Duration duration) async {}
}

class _FailingPieceSyncService extends _Service {
  _FailingPieceSyncService(
    super.db,
    super.firestore,
    super.storage, {
    required this.failingPieceId,
    super.queue,
  }) {
    failUpload = false;
  }

  final String failingPieceId;
  int failedPieceAttempts = 0;

  @override
  Future<void> pushPiece(
    String uid,
    String pieceId, {
    List<String>? fields,
  }) async {
    if (pieceId == failingPieceId) {
      failedPieceAttempts++;
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );
    }
    await super.pushPiece(uid, pieceId, fields: fields);
  }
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
