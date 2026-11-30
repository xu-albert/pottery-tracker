import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:pottery_tracker/database/database.dart';
import 'package:pottery_tracker/services/image_service.dart';
import 'package:pottery_tracker/services/orphan_photo_sweeper.dart';
import 'package:pottery_tracker/services/photo_paths.dart';
import 'package:pottery_tracker/services/piece_writer.dart';
import 'package:pottery_tracker/services/sync_queue.dart';
import 'package:pottery_tracker/services/sync_trigger.dart';
import 'package:pottery_tracker/services/telemetry_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/mock_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docsDir;
  late PhotoPaths photoPaths;
  late AppDatabase db;
  late TelemetryService telemetry;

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
    docsDir = Directory.systemTemp.createTempSync('orphan_photo_sweeper_test_');
    photoPaths = PhotoPaths(docsDir.path);
    db = AppDatabase.forTesting(NativeDatabase.memory());
    telemetry = TelemetryService(isFirebaseReady: () => false);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (MethodCall methodCall) async {
            if (methodCall.method == 'getApplicationDocumentsDirectory') {
              return docsDir.path;
            }
            return null;
          },
        );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    await db.close();
    if (docsDir.existsSync()) {
      docsDir.deleteSync(recursive: true);
    }
  });

  File writePhotoFile(
    String pieceId,
    String fileName, {
    List<int> bytes = const [1, 2, 3],
  }) {
    final file = File(p.join(docsDir.path, 'photos', pieceId, fileName))
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
    return file;
  }

  Future<void> insertPiece(String id) {
    final now = DateTime(2026, 1, 1);
    return db.piecesDao.insertPiece(
      PiecesCompanion.insert(id: id, createdAt: now, updatedAt: now),
    );
  }

  Future<void> insertPhoto(
    String id,
    String pieceId, {
    String? localPath,
    String? thumbnailPath,
    bool omitThumbnail = false,
  }) {
    final now = DateTime(2026, 1, 1);
    return db.photosDao.insertPhoto(
      PhotosCompanion(
        id: Value(id),
        pieceId: Value(pieceId),
        localPath: Value(localPath ?? PhotoPaths.relativeMainPath(pieceId, id)),
        thumbnailPath: omitThumbnail
            ? const Value(null)
            : Value(
                thumbnailPath ?? PhotoPaths.relativeThumbnailPath(pieceId, id),
              ),
        dateTaken: Value(now),
        createdAt: Value(now),
      ),
    );
  }

  group('deletion failure recovery', () {
    test('deletePhoto file failure marks pending cleanup and sweep removes '
        'orphaned JPEG, thumbnail, and empty piece directory', () async {
      final sweeper = OrphanPhotoSweeper(telemetry: telemetry);
      final mockImages = MockImageService();
      when(
        () => mockImages.deletePhotoFiles('p1', 'ph1'),
      ).thenThrow(const FileSystemException('resource busy'));

      await insertPiece('p1');
      await insertPhoto('ph1', 'p1');
      final mainFile = writePhotoFile('p1', 'ph1.jpg');
      final thumbFile = writePhotoFile('p1', 'ph1_thumb.jpg');
      final pieceDir = Directory(p.join(docsDir.path, 'photos', 'p1'));

      final writer = PieceWriter(
        piecesDao: db.piecesDao,
        photosDao: db.photosDao,
        imageService: mockImages,
        syncTrigger: SyncTrigger(SyncQueue()),
        inFlightTracker: sweeper.inFlightTracker,
        onCleanupFailed: sweeper.markPendingCleanup,
        telemetry: telemetry,
      );

      await writer.deletePhoto(
        pieceId: 'p1',
        photoId: 'ph1',
        coverPhotoId: 'ph1',
      );

      expect(await db.photosDao.getPhotoById('ph1'), isNull);
      expect(mainFile.existsSync(), isTrue);
      expect(thumbFile.existsSync(), isTrue);
      expect(sweeper.hasPendingCleanup, isTrue);

      final result = await sweeper.sweep(db: db, photoPaths: photoPaths);

      expect(result.skipped, isFalse);
      expect(result.deletedFiles, 2);
      expect(result.deletedDirectories, 1);
      expect(result.failedDeletes, 0);
      expect(sweeper.hasPendingCleanup, isFalse);
      expect(mainFile.existsSync(), isFalse);
      expect(thumbFile.existsSync(), isFalse);
      expect(pieceDir.existsSync(), isFalse);
      expect(Directory(p.join(docsDir.path, 'photos')).existsSync(), isTrue);
    });

    test('deletePiece file failure leaves files behind and sweep cleans up all '
        'orphaned photos and the empty piece directory', () async {
      final sweeper = OrphanPhotoSweeper(telemetry: telemetry);
      final mockImages = MockImageService();
      when(
        () => mockImages.deletePhotos('p1'),
      ).thenThrow(const FileSystemException('directory busy'));

      await insertPiece('p1');
      await insertPhoto('ph1', 'p1');
      await insertPhoto('ph2', 'p1');
      final f1 = writePhotoFile('p1', 'ph1.jpg');
      final t1 = writePhotoFile('p1', 'ph1_thumb.jpg');
      final f2 = writePhotoFile('p1', 'ph2.jpg');
      final t2 = writePhotoFile('p1', 'ph2_thumb.jpg');

      final writer = PieceWriter(
        piecesDao: db.piecesDao,
        photosDao: db.photosDao,
        imageService: mockImages,
        syncTrigger: SyncTrigger(SyncQueue()),
        inFlightTracker: sweeper.inFlightTracker,
        onCleanupFailed: sweeper.markPendingCleanup,
        telemetry: telemetry,
      );

      await writer.deletePiece('p1');

      expect(sweeper.hasPendingCleanup, isTrue);
      expect(f1.existsSync(), isTrue);
      expect(t2.existsSync(), isTrue);

      final result = await sweeper.sweep(db: db, photoPaths: photoPaths);

      expect(result.deletedFiles, 4);
      expect(result.deletedDirectories, 1);
      expect(result.failedDeletes, 0);
      expect(sweeper.hasPendingCleanup, isFalse);
      expect(f1.existsSync(), isFalse);
      expect(t1.existsSync(), isFalse);
      expect(f2.existsSync(), isFalse);
      expect(t2.existsSync(), isFalse);
      expect(
        Directory(p.join(docsDir.path, 'photos', 'p1')).existsSync(),
        isFalse,
      );
    });

    test('real ImageService.deletePhotoFiles partial failure deletes the other '
        'file, marks pending cleanup, and sweep finishes removing the survivor '
        'and empty directory', () async {
      final sweeper = OrphanPhotoSweeper(telemetry: telemetry);
      final imageService = ImageService(
        deleteFile: (file) async {
          if (!p.basename(file.path).endsWith('_thumb.jpg')) {
            throw const FileSystemException('main jpeg locked');
          }
          await file.delete();
        },
        telemetry: telemetry,
        inFlightTracker: sweeper.inFlightTracker,
        onCleanupFailed: sweeper.markPendingCleanup,
      );

      await insertPiece('p1');
      await insertPhoto('ph1', 'p1');
      final mainFile = writePhotoFile('p1', 'ph1.jpg');
      final thumbFile = writePhotoFile('p1', 'ph1_thumb.jpg');
      final pieceDir = Directory(p.join(docsDir.path, 'photos', 'p1'));

      final writer = PieceWriter(
        piecesDao: db.piecesDao,
        photosDao: db.photosDao,
        imageService: imageService,
        syncTrigger: SyncTrigger(SyncQueue()),
        inFlightTracker: sweeper.inFlightTracker,
        onCleanupFailed: sweeper.markPendingCleanup,
        telemetry: telemetry,
      );

      await writer.deletePhoto(
        pieceId: 'p1',
        photoId: 'ph1',
        coverPhotoId: 'ph1',
      );

      // Thumbnail was still deleted despite main failing; main stayed behind
      // and pending cleanup is marked.
      expect(thumbFile.existsSync(), isFalse);
      expect(mainFile.existsSync(), isTrue);
      expect(pieceDir.existsSync(), isTrue);
      expect(sweeper.hasPendingCleanup, isTrue);

      // Next sweep removes the surviving main JPEG and the empty directory.
      final result = await sweeper.sweep(db: db, photoPaths: photoPaths);
      expect(result.deletedFiles, 1);
      expect(result.deletedDirectories, 1);
      expect(result.failedDeletes, 0);
      expect(sweeper.hasPendingCleanup, isFalse);
      expect(mainFile.existsSync(), isFalse);
      expect(pieceDir.existsSync(), isFalse);
    });
  });

  group('active photos and in-use directories are preserved', () {
    test('removes only orphaned files while preserving active photos and their '
        'directory', () async {
      final sweeper = OrphanPhotoSweeper(telemetry: telemetry);
      await insertPiece('p1');
      await insertPhoto('active', 'p1');

      final activeMain = writePhotoFile('p1', 'active.jpg');
      final activeThumb = writePhotoFile('p1', 'active_thumb.jpg');
      final orphanMain = writePhotoFile('p1', 'orphan.jpg');
      final orphanThumb = writePhotoFile('p1', 'orphan_thumb.jpg');

      final result = await sweeper.sweep(db: db, photoPaths: photoPaths);

      expect(result.deletedFiles, 2);
      expect(result.deletedDirectories, 0);
      expect(activeMain.existsSync(), isTrue);
      expect(activeThumb.existsSync(), isTrue);
      expect(orphanMain.existsSync(), isFalse);
      expect(orphanThumb.existsSync(), isFalse);
      expect(
        Directory(p.join(docsDir.path, 'photos', 'p1')).existsSync(),
        isTrue,
      );
    });

    test('preserves canonical thumbnail when SQLite thumbnailPath is null and '
        'preserves legacy absolute iOS container paths', () async {
      final sweeper = OrphanPhotoSweeper(telemetry: telemetry);
      await insertPiece('p1');
      await insertPhoto('null-thumb', 'p1', omitThumbnail: true);
      await insertPhoto(
        'legacy',
        'p1',
        localPath:
            '/var/mobile/Containers/Data/Application/OLD-UUID/Documents/photos/p1/legacy.jpg',
        thumbnailPath:
            '/var/mobile/Containers/Data/Application/OLD-UUID/Documents/photos/p1/legacy_thumb.jpg',
      );

      final nullThumbMain = writePhotoFile('p1', 'null-thumb.jpg');
      final nullThumbThumb = writePhotoFile('p1', 'null-thumb_thumb.jpg');
      final legacyMain = writePhotoFile('p1', 'legacy.jpg');
      final legacyThumb = writePhotoFile('p1', 'legacy_thumb.jpg');

      final result = await sweeper.sweep(db: db, photoPaths: photoPaths);

      expect(result.deletedFiles, 0);
      expect(result.deletedDirectories, 0);
      expect(nullThumbMain.existsSync(), isTrue);
      expect(nullThumbThumb.existsSync(), isTrue);
      expect(legacyMain.existsSync(), isTrue);
      expect(legacyThumb.existsSync(), isTrue);
    });

    test('preserves an empty piece directory when SQLite still holds an active '
        'photo row for that piece (awaiting cloud download)', () async {
      final sweeper = OrphanPhotoSweeper(telemetry: telemetry);
      await insertPiece('p1');
      await insertPhoto('remote-only', 'p1');
      final pieceDir = Directory(p.join(docsDir.path, 'photos', 'p1'))
        ..createSync(recursive: true);

      final result = await sweeper.sweep(db: db, photoPaths: photoPaths);

      expect(result.deletedFiles, 0);
      expect(result.deletedDirectories, 0);
      expect(pieceDir.existsSync(), isTrue);
    });
  });

  group('race condition and in-flight capture guards', () {
    test('in-flight photo created by ImageService.processImage before '
        'PieceWriter commits is never deleted by a concurrent sweep', () async {
      final sweeper = OrphanPhotoSweeper(telemetry: telemetry);
      final imageService = ImageService(
        compress:
            (
              input, {
              int quality = 95,
              int minWidth = 1920,
              int minHeight = 1080,
            }) async => Uint8List.fromList([1, 2, 3]),
        telemetry: telemetry,
        inFlightTracker: sweeper.inFlightTracker,
        onCleanupFailed: sweeper.markPendingCleanup,
      );

      final processed = await imageService.processImage(
        bytes: Uint8List.fromList([9, 8, 7]),
        pieceId: 'in-flight-piece',
      );
      final mainFile = File(p.join(docsDir.path, processed.localPath));
      final thumbFile = File(p.join(docsDir.path, processed.thumbnailPath));
      expect(mainFile.existsSync(), isTrue);
      expect(thumbFile.existsSync(), isTrue);

      // No SQLite row yet — simulate a post-sync sweep firing mid-import.
      final midCaptureResult = await sweeper.sweep(
        db: db,
        photoPaths: photoPaths,
      );
      expect(midCaptureResult.deletedFiles, 0);
      expect(midCaptureResult.deletedDirectories, 0);
      expect(mainFile.existsSync(), isTrue);
      expect(thumbFile.existsSync(), isTrue);

      // Now PieceWriter adopts the photo into SQLite and releases tracking.
      final writer = PieceWriter(
        piecesDao: db.piecesDao,
        photosDao: db.photosDao,
        imageService: imageService,
        syncTrigger: SyncTrigger(SyncQueue()),
        inFlightTracker: sweeper.inFlightTracker,
        onCleanupFailed: sweeper.markPendingCleanup,
        telemetry: telemetry,
      );
      await writer.createPiece(pieceId: 'in-flight-piece', photos: [processed]);
      expect(sweeper.inFlightTracker.isEmpty, isTrue);

      // Sweep after commit still keeps the active photo.
      final postCommitResult = await sweeper.sweep(
        db: db,
        photoPaths: photoPaths,
      );
      expect(postCommitResult.deletedFiles, 0);
      expect(mainFile.existsSync(), isTrue);
      expect(thumbFile.existsSync(), isTrue);
    });

    test(
      'photo whose DB adoption failed and whose discard could not remove '
      'files is released from in-flight tracking and swept on next pass',
      () async {
        final sweeper = OrphanPhotoSweeper(telemetry: telemetry);
        final mockImages = MockImageService();
        when(() => mockImages.discardFiles(any())).thenAnswer((_) async {
          // Simulate discard failing to remove files on disk.
        });

        await insertPiece('other');
        await insertPhoto('dup', 'other');

        final mainFile = writePhotoFile('new-piece', 'dup.jpg');
        final thumbFile = writePhotoFile('new-piece', 'dup_thumb.jpg');
        sweeper.inFlightTracker.trackPendingPhoto('new-piece', 'dup');

        final writer = PieceWriter(
          piecesDao: db.piecesDao,
          photosDao: db.photosDao,
          imageService: mockImages,
          syncTrigger: SyncTrigger(SyncQueue()),
          inFlightTracker: sweeper.inFlightTracker,
          onCleanupFailed: sweeper.markPendingCleanup,
          telemetry: telemetry,
        );

        await expectLater(
          writer.createPiece(
            pieceId: 'new-piece',
            photos: [
              ImageResult(
                photoId: 'dup',
                localPath: PhotoPaths.relativeMainPath('new-piece', 'dup'),
                thumbnailPath: PhotoPaths.relativeThumbnailPath(
                  'new-piece',
                  'dup',
                ),
                dateTaken: DateTime(2026),
              ),
            ],
          ),
          throwsA(anything),
        );

        expect(sweeper.inFlightTracker.isEmpty, isTrue);
        final result = await sweeper.sweep(db: db, photoPaths: photoPaths);
        expect(result.deletedFiles, 2);
        expect(result.deletedDirectories, 1);
        expect(mainFile.existsSync(), isFalse);
        expect(thumbFile.existsSync(), isFalse);
      },
    );

    test('shouldAbort stops sweep without deleting any files', () async {
      final sweeper = OrphanPhotoSweeper(telemetry: telemetry);
      final orphan = writePhotoFile('p1', 'orphan.jpg');

      final result = await sweeper.sweep(
        db: db,
        photoPaths: photoPaths,
        shouldAbort: () => true,
      );

      expect(result.skipped, isTrue);
      expect(result.deletedFiles, 0);
      expect(orphan.existsSync(), isTrue);
    });

    test(
      'concurrent sweep calls serialize without overlapping file deletes',
      () async {
        var activeDeletes = 0;
        var maxConcurrentDeletes = 0;
        final firstStarted = Completer<void>();
        final releaseFirst = Completer<void>();

        final sweeper = OrphanPhotoSweeper(
          telemetry: telemetry,
          deleteFile: (file) async {
            activeDeletes++;
            if (activeDeletes > maxConcurrentDeletes) {
              maxConcurrentDeletes = activeDeletes;
            }
            if (!firstStarted.isCompleted) {
              firstStarted.complete();
              await releaseFirst.future;
            }
            if (await file.exists()) {
              await file.delete();
            }
            activeDeletes--;
          },
        );

        writePhotoFile('p1', 'a.jpg');
        final firstFuture = sweeper.sweep(db: db, photoPaths: photoPaths);
        await firstStarted.future;

        // Enqueue a second sweep while the first is still running, with a new
        // orphan created in the meantime.
        writePhotoFile('p2', 'b.jpg');
        final secondFuture = sweeper.sweep(db: db, photoPaths: photoPaths);

        releaseFirst.complete();
        final firstResult = await firstFuture;
        final secondResult = await secondFuture;

        expect(maxConcurrentDeletes, 1);
        expect(firstResult.deletedFiles, 1);
        expect(secondResult.deletedFiles, 1);
      },
    );
  });

  group('non-photo files, temp files, symlinks, and outside paths', () {
    test(
      'never touches .tmp files, non-JPEG files, hidden files, nested '
      'subdirectories, stray root files, or files outside Documents/photos/',
      () async {
        final sweeper = OrphanPhotoSweeper(telemetry: telemetry);

        // Files outside Documents/photos/
        final dbFile = File(p.join(docsDir.path, 'pottery_tracker.db'))
          ..writeAsStringSync('encrypted-db');
        final backupFile = File(p.join(docsDir.path, 'transfer_key_backup.db'))
          ..writeAsStringSync('backup');
        final outsideJpg = File(p.join(docsDir.path, 'outside.jpg'))
          ..writeAsBytesSync([1]);
        final otherDirJpg = File(p.join(docsDir.path, 'other', 'nested.jpg'))
          ..createSync(recursive: true)
          ..writeAsBytesSync([2]);

        // Stray files directly in Documents/photos/
        final strayRootJpg = File(p.join(docsDir.path, 'photos', 'stray.jpg'))
          ..createSync(recursive: true)
          ..writeAsBytesSync([3]);
        final strayRootTxt = File(p.join(docsDir.path, 'photos', 'readme.txt'))
          ..writeAsStringSync('keep');

        // Unpersisted temp & non-photo files inside a piece directory, along
        // with one legitimate orphan JPEG in the same directory.
        final tmpMain = writePhotoFile('p1', 'ph1.jpg.tmp');
        final tmpThumb = writePhotoFile('p1', 'ph1_thumb.jpg.tmp');
        final notesTxt = writePhotoFile('p1', 'notes.txt');
        final dsStore = writePhotoFile('p1', '.DS_Store');
        final hiddenJpg = writePhotoFile('p1', '.hidden.jpg');
        final bareExt = writePhotoFile('p1', '.jpg');
        final bareThumb = writePhotoFile('p1', '_thumb.jpg');
        final pngFile = writePhotoFile('p1', 'sketch.png');
        final nestedDirFile =
            File(p.join(docsDir.path, 'photos', 'p1', 'nested', 'deep.jpg'))
              ..createSync(recursive: true)
              ..writeAsBytesSync([4]);
        final orphanJpg = writePhotoFile('p1', 'orphan.jpg');

        final result = await sweeper.sweep(db: db, photoPaths: photoPaths);

        expect(result.deletedFiles, 1);
        expect(result.deletedDirectories, 0);
        expect(orphanJpg.existsSync(), isFalse);

        for (final preserved in [
          dbFile,
          backupFile,
          outsideJpg,
          otherDirJpg,
          strayRootJpg,
          strayRootTxt,
          tmpMain,
          tmpThumb,
          notesTxt,
          dsStore,
          hiddenJpg,
          bareExt,
          bareThumb,
          pngFile,
          nestedDirFile,
        ]) {
          expect(
            preserved.existsSync(),
            isTrue,
            reason: '${preserved.path} must not be touched by orphan sweep',
          );
        }
      },
    );

    test(
      'never follows or deletes symlinks pointing outside Documents/photos/',
      () async {
        final sweeper = OrphanPhotoSweeper(telemetry: telemetry);
        final outsideDir = Directory(p.join(docsDir.path, 'secret_outside'))
          ..createSync(recursive: true);
        final outsideTarget = File(p.join(outsideDir.path, 'target.jpg'))
          ..writeAsBytesSync([9, 9]);

        final photosDir = Directory(p.join(docsDir.path, 'photos'))
          ..createSync(recursive: true);
        final dirLink = Link(p.join(photosDir.path, 'linked-piece'))
          ..createSync(outsideDir.path);

        final realPieceDir = Directory(p.join(photosDir.path, 'real-piece'))
          ..createSync(recursive: true);
        final fileLink = Link(p.join(realPieceDir.path, 'linked.jpg'))
          ..createSync(outsideTarget.path);

        final result = await sweeper.sweep(db: db, photoPaths: photoPaths);

        expect(result.deletedFiles, 0);
        expect(result.deletedDirectories, 0);
        expect(outsideTarget.existsSync(), isTrue);
        expect(dirLink.existsSync(), isTrue);
        expect(fileLink.existsSync(), isTrue);
        expect(realPieceDir.existsSync(), isTrue);
      },
    );
  });

  group('I/O failure resilience and retry', () {
    test('handles transient file deletion failure gracefully, deletes sibling '
        'orphans, keeps pending flag, and cleans up on retry pass', () async {
      var failLockedFile = true;
      final sweeper = OrphanPhotoSweeper(
        telemetry: telemetry,
        deleteFile: (file) async {
          if (failLockedFile && p.basename(file.path) == 'locked.jpg') {
            throw const FileSystemException('file locked');
          }
          await file.delete();
        },
      );

      final lockedFile = writePhotoFile('p1', 'locked.jpg');
      final siblingThumb = writePhotoFile('p1', 'locked_thumb.jpg');
      final pieceDir = Directory(p.join(docsDir.path, 'photos', 'p1'));

      final firstPass = await sweeper.sweep(db: db, photoPaths: photoPaths);

      expect(firstPass.deletedFiles, 1);
      expect(firstPass.deletedDirectories, 0);
      expect(firstPass.failedDeletes, 1);
      expect(firstPass.hasFailures, isTrue);
      expect(sweeper.hasPendingCleanup, isTrue);
      expect(lockedFile.existsSync(), isTrue);
      expect(siblingThumb.existsSync(), isFalse);
      expect(pieceDir.existsSync(), isTrue);

      // Next pass succeeds once the transient lock clears.
      failLockedFile = false;
      final secondPass = await sweeper.sweep(db: db, photoPaths: photoPaths);

      expect(secondPass.deletedFiles, 1);
      expect(secondPass.deletedDirectories, 1);
      expect(secondPass.failedDeletes, 0);
      expect(secondPass.hasFailures, isFalse);
      expect(sweeper.hasPendingCleanup, isFalse);
      expect(lockedFile.existsSync(), isFalse);
      expect(pieceDir.existsSync(), isFalse);
    });

    test(
      'tolerates PathNotFoundException when an orphan vanishes concurrently',
      () async {
        final sweeper = OrphanPhotoSweeper(
          telemetry: telemetry,
          deleteFile: (file) async {
            await file.delete();
            throw PathNotFoundException(
              file.path,
              const OSError('No such file', 2),
            );
          },
        );

        writePhotoFile('p1', 'gone.jpg');

        final result = await sweeper.sweep(db: db, photoPaths: photoPaths);

        expect(result.failedDeletes, 0);
        expect(result.deletedDirectories, 1);
        expect(sweeper.hasPendingCleanup, isFalse);
      },
    );

    test('treats a directory that becomes non-empty before rmdir as preserved '
        'rather than an error', () async {
      final sweeper = OrphanPhotoSweeper(
        telemetry: telemetry,
        deleteDirectory: (dir) async {
          // Simulate a new file landing in dir right before rmdir.
          File(p.join(dir.path, 'raced.jpg')).writeAsBytesSync([1]);
          await dir.delete(recursive: false);
        },
      );

      writePhotoFile('p1', 'orphan.jpg');

      final result = await sweeper.sweep(db: db, photoPaths: photoPaths);

      expect(result.deletedFiles, 1);
      expect(result.deletedDirectories, 0);
      expect(result.failedDeletes, 0);
      expect(sweeper.hasPendingCleanup, isFalse);
      expect(
        File(p.join(docsDir.path, 'photos', 'p1', 'raced.jpg')).existsSync(),
        isTrue,
      );
    });

    test(
      'logs sanitized numeric breadcrumb without exposing paths or filenames',
      () async {
        final sweeper = OrphanPhotoSweeper(telemetry: telemetry);
        writePhotoFile('secret-piece-id', 'secret-photo-id.jpg');

        await sweeper.sweep(db: db, photoPaths: photoPaths);

        expect(telemetry.recentBreadcrumbs, [
          'photo.orphan_sweep deleted_files=1 deleted_dirs=1 failed=0',
        ]);
      },
    );

    test('skips cleanly on passthrough PhotoPaths and succeeds when photos/ '
        'directory does not exist', () async {
      final sweeper = OrphanPhotoSweeper(telemetry: telemetry);
      sweeper.markPendingCleanup();

      final skipped = await sweeper.sweep(
        db: db,
        photoPaths: const PhotoPaths.passthrough(),
      );
      expect(skipped.skipped, isTrue);
      expect(sweeper.hasPendingCleanup, isTrue);

      final missingRoot = await sweeper.sweep(db: db, photoPaths: photoPaths);
      expect(missingRoot.skipped, isFalse);
      expect(missingRoot.deletedFiles, 0);
      expect(sweeper.hasPendingCleanup, isFalse);
    });

    test(
      'preserves pending cleanup when markPendingCleanup arrives while a sweep '
      'is in flight',
      () async {
        await insertPiece('p1');
        await insertPhoto('ph1', 'p1');
        final activeFile = writePhotoFile('p1', 'ph1.jpg');
        final otherOrphan = writePhotoFile('p2', 'orphan.jpg');

        final deleteStarted = Completer<void>();
        final allowDeleteToFinish = Completer<void>();
        var interceptOnce = true;

        final sweeper = OrphanPhotoSweeper(
          telemetry: telemetry,
          deleteFile: (file) async {
            if (interceptOnce && file.path == otherOrphan.path) {
              interceptOnce = false;
              deleteStarted.complete();
              await allowDeleteToFinish.future;
            }
            await file.delete();
          },
        );

        final firstSweepFuture = sweeper.sweep(db: db, photoPaths: photoPaths);
        await deleteStarted.future;

        await db.photosDao.deletePhoto('ph1');
        sweeper.markPendingCleanup();
        allowDeleteToFinish.complete();

        final firstResult = await firstSweepFuture;
        expect(firstResult.failedDeletes, 0);
        expect(firstResult.deletedFiles, 1);
        expect(activeFile.existsSync(), isTrue);
        expect(sweeper.hasPendingCleanup, isTrue);

        final secondResult = await sweeper.sweep(
          db: db,
          photoPaths: photoPaths,
        );
        expect(secondResult.failedDeletes, 0);
        expect(secondResult.deletedFiles, 1);
        expect(activeFile.existsSync(), isFalse);
        expect(sweeper.hasPendingCleanup, isFalse);
      },
    );

    test(
      'preserves pending cleanup when markPendingCleanup arrives while an '
      'empty-root sweep is in flight',
      () async {
        final sweeper = OrphanPhotoSweeper(telemetry: telemetry);
        var marked = false;
        final result = await sweeper.sweep(
          db: db,
          photoPaths: photoPaths,
          shouldAbort: () {
            if (!marked) {
              marked = true;
              sweeper.markPendingCleanup();
            }
            return false;
          },
        );
        expect(result.failedDeletes, 0);
        expect(sweeper.hasPendingCleanup, isTrue);
      },
    );

    test(
      'pauseDuring aborts an in-flight sweep, waits for its active I/O to '
      'finish, and skips sweeps arriving while paused',
      () async {
        final firstOrphan = writePhotoFile('p1', 'a.jpg');
        final secondOrphan = writePhotoFile('p1', 'b.jpg');
        final otherDirOrphan = writePhotoFile('p2', 'c.jpg');

        final firstDeleteStarted = Completer<void>();
        final releaseFirstDelete = Completer<void>();
        final deletedPaths = <String>[];

        final sweeper = OrphanPhotoSweeper(
          telemetry: telemetry,
          deleteFile: (file) async {
            deletedPaths.add(file.path);
            if (!firstDeleteStarted.isCompleted) {
              firstDeleteStarted.complete();
              await releaseFirstDelete.future;
            }
            await file.delete();
          },
        );

        final inFlightSweep = sweeper.sweep(db: db, photoPaths: photoPaths);
        await firstDeleteStarted.future;

        var actionStarted = false;
        final actionRan = Completer<void>();
        final pauseFuture = sweeper.pauseDuring(() async {
          actionStarted = true;
          actionRan.complete();
          expect(sweeper.isPaused, isTrue);
        });

        expect(sweeper.isPaused, isTrue);
        final concurrentWhilePaused = await sweeper.sweep(
          db: db,
          photoPaths: photoPaths,
        );
        expect(concurrentWhilePaused.skipped, isTrue);
        expect(actionStarted, isFalse);

        releaseFirstDelete.complete();
        await pauseFuture;
        final inFlightResult = await inFlightSweep;

        expect(actionRan.isCompleted, isTrue);
        expect(inFlightResult.skipped, isTrue);
        expect(deletedPaths, hasLength(1));
        expect(
          [
            firstOrphan.existsSync(),
            secondOrphan.existsSync(),
            otherDirOrphan.existsSync(),
          ].where((exists) => exists).length,
          2,
        );
        expect(sweeper.isPaused, isFalse);

        final resumeResult = await sweeper.sweep(
          db: db,
          photoPaths: photoPaths,
        );
        expect(resumeResult.skipped, isFalse);
        expect(resumeResult.deletedFiles, 2);
        expect(firstOrphan.existsSync(), isFalse);
        expect(secondOrphan.existsSync(), isFalse);
        expect(otherDirOrphan.existsSync(), isFalse);
      },
    );
  });
}
