import 'package:drift/drift.dart' show Value;
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pottery_tracker/database/database.dart';
import 'package:pottery_tracker/database/daos/pieces_dao.dart';
import 'package:pottery_tracker/models/piece_stage.dart';
import 'package:pottery_tracker/services/image_service.dart';
import 'package:pottery_tracker/services/piece_writer.dart';
import 'package:pottery_tracker/services/sync_queue.dart';
import 'package:pottery_tracker/services/sync_trigger.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/mock_providers.dart';

/// A database that cannot read the titles a new piece is numbered against.
class _TitleReadFailingDao extends PiecesDao {
  _TitleReadFailingDao(super.db);

  @override
  Future<List<String>> getUntitledPieceTitles() async =>
      throw StateError('database is locked');
}

void main() {
  late AppDatabase db;
  late SyncQueue queue;
  late MockImageService images;
  late PieceWriter writer;
  final now = DateTime(2025, 3, 4, 5, 6);

  setUpAll(() {
    registerFallbackValue(
      ImageResult(
        photoId: 'fallback',
        localPath: '',
        thumbnailPath: '',
        dateTaken: DateTime(2000),
      ),
    );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    queue = SyncQueue();
    images = MockImageService();
    when(() => images.deletePhotos(any())).thenAnswer((_) async {});
    when(() => images.deletePhotoFiles(any(), any())).thenAnswer((_) async {});
    when(() => images.discardFiles(any())).thenAnswer((_) async {});
    writer = PieceWriter(
      piecesDao: db.piecesDao,
      photosDao: db.photosDao,
      imageService: images,
      syncTrigger: SyncTrigger(queue),
      now: () => now,
    );
  });

  tearDown(() async {
    await db.close();
  });

  ImageResult image(String id, {DateTime? taken}) => ImageResult(
    photoId: id,
    localPath: '/photos/p/$id.jpg',
    thumbnailPath: '/photos/p/${id}_thumb.jpg',
    dateTaken: taken ?? DateTime(2024, 1, 1),
  );

  Future<void> insertPiece(
    String id, {
    String? title,
    String? coverPhotoId,
    String? stage,
    String? clayType,
    String? notes,
  }) {
    return db.piecesDao.insertPiece(
      PiecesCompanion(
        id: Value(id),
        title: Value(title),
        coverPhotoId: Value(coverPhotoId),
        stage: Value(stage),
        clayType: Value(clayType),
        notes: Value(notes),
        createdAt: Value(DateTime(2020)),
        updatedAt: Value(DateTime(2020)),
      ),
    );
  }

  Future<void> insertPhoto(String id, String pieceId, {int sortOrder = 0}) {
    return db.photosDao.insertPhoto(
      PhotosCompanion.insert(
        id: id,
        pieceId: pieceId,
        localPath: '/photos/$pieceId/$id.jpg',
        dateTaken: DateTime(2024, 1, 1),
        createdAt: DateTime(2024, 1, 1),
        sortOrder: Value(sortOrder),
      ),
    );
  }

  Future<List<(SyncOperation, String)>> queued() async {
    final all = await queue.getAll();
    return all.map((e) => (e.operation, e.entityId)).toList();
  }

  group('createPiece', () {
    test(
      'inserts the piece, its photos in order, and queues every one',
      () async {
        await insertPiece('existing', title: 'Untitled Piece 1');

        final title = await writer.createPiece(
          pieceId: 'p',
          photos: [image('a'), image('b'), image('c')],
        );

        expect(title, 'Untitled Piece 2');
        final piece = await db.piecesDao.getPieceById('p');
        expect(piece!.title, 'Untitled Piece 2');
        expect(piece.coverPhotoId, 'c');
        expect(piece.createdAt, now);
        expect(piece.updatedAt, now);

        final photos = await db.photosDao.getPhotosForPiece('p');
        expect(photos.map((p) => p.id), ['c', 'b', 'a']);
        expect(photos.map((p) => p.sortOrder), [2, 1, 0]);
        expect(photos.every((p) => p.createdAt == now), isTrue);
        expect(photos.last.localPath, '/photos/p/a.jpg');
        expect(photos.last.thumbnailPath, '/photos/p/a_thumb.jpg');

        expect(await queued(), [
          (SyncOperation.pushPiece, 'p'),
          (SyncOperation.pushPhoto, 'a'),
          (SyncOperation.pushPhotoFile, 'a'),
          (SyncOperation.pushPhoto, 'b'),
          (SyncOperation.pushPhotoFile, 'b'),
          (SyncOperation.pushPhoto, 'c'),
          (SyncOperation.pushPhotoFile, 'c'),
        ]);
      },
    );
  });

  group('addPhoto', () {
    test(
      'stores the processed image and queues the row and the file',
      () async {
        await insertPiece('p');

        await writer.addPhoto(
          pieceId: 'p',
          photo: image('a', taken: DateTime(2023, 7, 7)),
          sortOrder: 4,
        );

        final photo = await db.photosDao.getPhotoById('a');
        expect(photo!.pieceId, 'p');
        expect(photo.sortOrder, 4);
        expect(photo.dateTaken, DateTime(2023, 7, 7));
        expect(photo.createdAt, now);
        expect(await queued(), [
          (SyncOperation.pushPhoto, 'a'),
          (SyncOperation.pushPhotoFile, 'a'),
        ]);
      },
    );
  });

  group('setCoverPhoto', () {
    test('updates the cover and bumps updatedAt', () async {
      await insertPiece('p', coverPhotoId: 'old');

      await writer.setCoverPhoto('p', 'new');

      final piece = await db.piecesDao.getPieceById('p');
      expect(piece!.coverPhotoId, 'new');
      expect(piece.updatedAt, now);
      expect(await queued(), [(SyncOperation.pushPiece, 'p')]);
    });

    test('null clears the cover', () async {
      await insertPiece('p', coverPhotoId: 'old');

      await writer.setCoverPhoto('p', null);

      expect((await db.piecesDao.getPieceById('p'))!.coverPhotoId, isNull);
    });
  });

  group('deletePhoto', () {
    test('removes the row and files and queues the deletion', () async {
      await insertPiece('p', coverPhotoId: 'keep');
      await insertPhoto('keep', 'p', sortOrder: 1);
      await insertPhoto('gone', 'p', sortOrder: 0);

      await writer.deletePhoto(
        pieceId: 'p',
        photoId: 'gone',
        coverPhotoId: 'keep',
      );

      expect(await db.photosDao.getPhotoById('gone'), isNull);
      verify(() => images.deletePhotoFiles('p', 'gone')).called(1);
      expect((await db.piecesDao.getPieceById('p'))!.coverPhotoId, 'keep');
      expect(await queued(), [(SyncOperation.deletePhoto, 'gone')]);
    });

    test('a file that will not delete still leaves the deletion queued, '
        'with the piece that names its cloud object', () async {
      await insertPiece('p', coverPhotoId: 'gone');
      await insertPhoto('keep', 'p', sortOrder: 1);
      await insertPhoto('gone', 'p', sortOrder: 0);
      when(
        () => images.deletePhotoFiles('p', 'gone'),
      ).thenThrow(const FileSystemException('busy'));

      await writer.deletePhoto(
        pieceId: 'p',
        photoId: 'gone',
        coverPhotoId: 'gone',
      );

      expect(await db.photosDao.getPhotoById('gone'), isNull);
      final entries = await queue.getAll();
      expect(entries.first.operation, SyncOperation.deletePhoto);
      expect(entries.first.entityId, 'gone');
      expect(entries.first.pieceId, 'p');
      expect(
        (await db.piecesDao.getPieceById('p'))!.coverPhotoId,
        'keep',
        reason: 'the rest of the deletion still ran',
      );
    });

    test('reassigns the cover to the top-sorted remaining photo', () async {
      await insertPiece('p', coverPhotoId: 'cover');
      await insertPhoto('cover', 'p', sortOrder: 2);
      await insertPhoto('mid', 'p', sortOrder: 1);
      await insertPhoto('low', 'p', sortOrder: 0);

      await writer.deletePhoto(
        pieceId: 'p',
        photoId: 'cover',
        coverPhotoId: 'cover',
      );

      final piece = await db.piecesDao.getPieceById('p');
      expect(piece!.coverPhotoId, 'mid');
      expect(piece.updatedAt, now);
      expect(await queued(), [
        (SyncOperation.deletePhoto, 'cover'),
        (SyncOperation.pushPiece, 'p'),
      ]);
    });

    test('clears the cover when the last photo goes', () async {
      await insertPiece('p', coverPhotoId: 'only');
      await insertPhoto('only', 'p');

      await writer.deletePhoto(
        pieceId: 'p',
        photoId: 'only',
        coverPhotoId: 'only',
      );

      expect((await db.piecesDao.getPieceById('p'))!.coverPhotoId, isNull);
    });

    test('without a cover id it never touches the piece', () async {
      await insertPiece('p', coverPhotoId: 'a');
      await insertPhoto('a', 'p');

      await writer.deletePhoto(pieceId: 'p', photoId: 'a');

      final piece = await db.piecesDao.getPieceById('p');
      expect(piece!.coverPhotoId, 'a');
      expect(piece.updatedAt, DateTime(2020));
      expect(await queued(), [(SyncOperation.deletePhoto, 'a')]);
    });
  });

  group('reorderPhotos', () {
    test('first in the list gets the highest sort order', () async {
      await insertPiece('p');
      await insertPhoto('a', 'p', sortOrder: 2);
      await insertPhoto('b', 'p', sortOrder: 1);
      await insertPhoto('c', 'p', sortOrder: 0);

      await writer.reorderPhotos(['c', 'a', 'b']);

      final photos = await db.photosDao.getPhotosForPiece('p');
      expect(photos.map((p) => p.id), ['c', 'a', 'b']);
      expect(photos.map((p) => p.sortOrder), [2, 1, 0]);
      expect(await queued(), [
        (SyncOperation.pushPhoto, 'c'),
        (SyncOperation.pushPhoto, 'a'),
        (SyncOperation.pushPhoto, 'b'),
      ]);
    });

    test('an empty list is a no-op', () async {
      await writer.reorderPhotos(const []);

      expect(await queued(), isEmpty);
    });
  });

  group('deletePiece', () {
    test('removes the piece, its photos and files, and queues each', () async {
      await insertPiece('p');
      await insertPhoto('a', 'p', sortOrder: 1);
      await insertPhoto('b', 'p', sortOrder: 0);
      await insertPiece('other');
      await insertPhoto('x', 'other');

      await writer.deletePiece('p');

      expect(await db.piecesDao.getPieceById('p'), isNull);
      expect(await db.photosDao.getPhotosForPiece('p'), isEmpty);
      expect(await db.photosDao.getPhotosForPiece('other'), hasLength(1));
      verify(() => images.deletePhotos('p')).called(1);
      expect(await queued(), [
        (SyncOperation.deletePhoto, 'a'),
        (SyncOperation.deletePhoto, 'b'),
        (SyncOperation.deletePiece, 'p'),
      ]);
    });
  });

  group('deletePiece when its files will not delete', () {
    test('still queues every deletion once the rows are gone', () async {
      await insertPiece('p');
      await insertPhoto('a', 'p');
      when(
        () => images.deletePhotos('p'),
      ).thenThrow(const FileSystemException('busy'));

      await writer.deletePiece('p');

      expect(await db.piecesDao.getPieceById('p'), isNull);
      expect(await queued(), [
        (SyncOperation.deletePhoto, 'a'),
        (SyncOperation.deletePiece, 'p'),
      ]);
    });
  });

  group('photos the database cannot adopt', () {
    test(
      'a failed createPiece leaves no piece and discards every file',
      () async {
        // A photo id already taken makes the second insert fail part way.
        await insertPiece('other');
        await insertPhoto('b', 'other');

        await expectLater(
          writer.createPiece(pieceId: 'p', photos: [image('a'), image('b')]),
          throwsA(anything),
        );

        expect(await db.piecesDao.getPieceById('p'), isNull);
        expect(await db.photosDao.getPhotosForPiece('p'), isEmpty);
        final discarded = verify(
          () => images.discardFiles(captureAny()),
        ).captured.cast<ImageResult>();
        expect(discarded.map((r) => r.photoId), ['a', 'b']);
        expect(await queued(), isEmpty);
      },
    );

    test('a title read that fails discards every file too', () async {
      final failing = PieceWriter(
        piecesDao: _TitleReadFailingDao(db),
        photosDao: db.photosDao,
        imageService: images,
        syncTrigger: SyncTrigger(queue),
        now: () => now,
      );

      await expectLater(
        failing.createPiece(pieceId: 'p', photos: [image('a'), image('b')]),
        throwsA(isA<StateError>()),
      );

      expect(await db.piecesDao.getPieceById('p'), isNull);
      final discarded = verify(
        () => images.discardFiles(captureAny()),
      ).captured.cast<ImageResult>();
      expect(discarded.map((r) => r.photoId), ['a', 'b']);
      expect(await queued(), isEmpty);
    });

    test('a failed addPhoto discards its files', () async {
      await insertPiece('p');
      await insertPhoto('a', 'p');

      await expectLater(
        writer.addPhoto(pieceId: 'p', photo: image('a'), sortOrder: 1),
        throwsA(anything),
      );

      final discarded = verify(
        () => images.discardFiles(captureAny()),
      ).captured.cast<ImageResult>();
      expect(discarded.single.photoId, 'a');
      expect(await queued(), isEmpty);
    });

    test(
      'a failed enqueue keeps the rows, which still reference the files',
      () async {
        await insertPiece('p');
        final failing = PieceWriter(
          piecesDao: db.piecesDao,
          photosDao: db.photosDao,
          imageService: images,
          syncTrigger: SyncTrigger(_FailingQueue()),
          now: () => now,
        );

        await expectLater(
          failing.addPhoto(pieceId: 'p', photo: image('a'), sortOrder: 0),
          throwsA(isA<StateError>()),
        );

        expect(
          (await db.photosDao.getPhotoById('a'))!.localPath,
          '/photos/p/a.jpg',
        );
        verifyNever(() => images.discardFiles(any()));
      },
    );
  });

  group('setArchived', () {
    test('flips the flag and bumps updatedAt', () async {
      await insertPiece('p');

      await writer.setArchived('p', true);
      var piece = await db.piecesDao.getPieceById('p');
      expect(piece!.isArchived, isTrue);
      expect(piece.updatedAt, now);

      await writer.setArchived('p', false);
      piece = await db.piecesDao.getPieceById('p');
      expect(piece!.isArchived, isFalse);

      expect(await queued(), [(SyncOperation.pushPiece, 'p')]);
    });
  });

  group('updateFields', () {
    test('writes the given fields and leaves the rest alone', () async {
      await insertPiece('p', title: 'Old', clayType: 'Stoneware', notes: 'n');

      await writer.updateFields('p', title: 'New', stage: PieceStage.bisqued);

      final piece = await db.piecesDao.getPieceById('p');
      expect(piece!.title, 'New');
      expect(piece.stage, 'bisqued');
      expect(piece.clayType, 'Stoneware');
      expect(piece.notes, 'n');
      expect(piece.updatedAt, now);
      expect(await queued(), [(SyncOperation.pushPiece, 'p')]);
    });

    test('empty strings are stored as null', () async {
      await insertPiece('p', title: 'Old', clayType: 'Stoneware', notes: 'n');

      await writer.updateFields('p', title: '', clayType: '', notes: '');

      final piece = await db.piecesDao.getPieceById('p');
      expect(piece!.title, isNull);
      expect(piece.clayType, isNull);
      expect(piece.notes, isNull);
    });

    test('clearStage nulls the stage even if a stage is passed', () async {
      await insertPiece('p', stage: 'glazed');

      await writer.updateFields(
        'p',
        stage: PieceStage.greenware,
        clearStage: true,
      );

      expect((await db.piecesDao.getPieceById('p'))!.stage, isNull);
    });
  });

  group('dates', () {
    test('setDisplayDate stores the date and queues the piece', () async {
      await insertPiece('p');

      await writer.setDisplayDate('p', DateTime(2022, 2, 2));

      final piece = await db.piecesDao.getPieceById('p');
      expect(piece!.displayDate, DateTime(2022, 2, 2));
      expect(piece.updatedAt, now);
      expect(await queued(), [(SyncOperation.pushPiece, 'p')]);
    });

    test('setPhotoDate queues the photo row but not its file', () async {
      await insertPiece('p');
      await insertPhoto('a', 'p');

      await writer.setPhotoDate('a', DateTime(2022, 2, 2));

      expect(
        (await db.photosDao.getPhotoById('a'))!.dateTaken,
        DateTime(2022, 2, 2),
      );
      expect(await queued(), [(SyncOperation.pushPhoto, 'a')]);
    });
  });

  group('30-day Recently Deleted Trash', () {
    test(
      'deletePiece, restorePiece, deletePhoto, restorePhoto, permanentlyDelete, '
      'and purgeExpiredTrash enqueue the right SyncTrigger operations',
      () async {
        final trashWriter = PieceWriter(
          piecesDao: db.piecesDao,
          photosDao: db.photosDao,
          imageService: images,
          syncTrigger: SyncTrigger(queue),
          trashDao: db.trashDao,
          photoBackupDao: db.photoBackupDao,
          now: () => now,
        );
        await insertPiece('p1', coverPhotoId: 'ph1');
        await insertPhoto('ph1', 'p1');
        await queue.clear();

        // Moving to Trash pushes piece + photo (trashedAt) without deleting files.
        await trashWriter.deletePiece('p1');
        expect(await queued(), [
          (SyncOperation.pushPiece, 'p1'),
          (SyncOperation.pushPhoto, 'ph1'),
        ]);
        verifyNever(() => images.deletePhotos(any()));

        await queue.clear();
        await trashWriter.restorePiece('p1');
        expect(await queued(), [
          (SyncOperation.pushPiece, 'p1'),
          (SyncOperation.pushPhoto, 'ph1'),
        ]);

        // Standalone photo Trash + restore.
        await queue.clear();
        await trashWriter.deletePhoto(
          pieceId: 'p1',
          photoId: 'ph1',
          coverPhotoId: 'ph1',
        );
        expect(await queued(), [
          (SyncOperation.pushPhoto, 'ph1'),
          (SyncOperation.pushPiece, 'p1'),
        ]);
        await queue.clear();
        await trashWriter.restorePhoto('ph1');
        expect(await queued(), [
          (SyncOperation.pushPhoto, 'ph1'),
          (SyncOperation.pushPiece, 'p1'),
        ]);

        // Permanent delete & 30-day expiry enqueue deletePhoto + deletePiece.
        await trashWriter.deletePiece('p1');
        await queue.clear();
        final purged = await trashWriter.purgeExpiredTrash(
          now: now.add(const Duration(days: 31)),
        );
        expect(purged, 1);
        expect(await queued(), [
          (SyncOperation.deletePhoto, 'ph1'),
          (SyncOperation.deletePiece, 'p1'),
        ]);
      },
    );
  });
}

class _FailingQueue extends SyncQueue {
  @override
  Future<void> enqueue(SyncQueueEntry entry) async =>
      throw StateError('preferences unavailable');
}
