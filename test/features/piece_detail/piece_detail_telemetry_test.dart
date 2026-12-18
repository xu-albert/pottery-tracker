import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pottery_tracker/database/database.dart';
import 'package:pottery_tracker/features/piece_detail/screens/piece_detail_screen.dart';
import 'package:pottery_tracker/l10n/app_localizations.dart';
import 'package:pottery_tracker/models/piece_stage.dart';
import 'package:pottery_tracker/providers/analytics_provider.dart';
import 'package:pottery_tracker/providers/database_provider.dart';
import 'package:pottery_tracker/providers/image_service_provider.dart';
import 'package:pottery_tracker/providers/materials_provider.dart';
import 'package:pottery_tracker/providers/photo_encryption_provider.dart';
import 'package:pottery_tracker/providers/photo_paths_provider.dart';
import 'package:pottery_tracker/providers/photos_provider.dart';
import 'package:pottery_tracker/providers/piece_writer_provider.dart';
import 'package:pottery_tracker/providers/sync_provider.dart';
import 'package:pottery_tracker/services/image_service.dart';
import 'package:pottery_tracker/services/photo_encryption_service.dart';
import 'package:pottery_tracker/services/photo_paths.dart';
import 'package:pottery_tracker/services/piece_writer.dart';
import 'package:pottery_tracker/services/sync_queue.dart';
import 'package:pottery_tracker/services/sync_trigger.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_providers.dart';

class _RecordingPieceWriter extends Fake implements PieceWriter {
  final List<String> addedPhotoIds = <String>[];
  final List<String?> coverPhotoUpdates = <String?>[];
  final List<String?> clayUpdates = <String?>[];

  @override
  Future<void> addPhoto({
    required String pieceId,
    required ImageResult photo,
    required int sortOrder,
  }) async {
    addedPhotoIds.add(photo.photoId);
  }

  @override
  Future<void> setCoverPhoto(String pieceId, String? photoId) async {
    coverPhotoUpdates.add(photoId);
  }

  @override
  Future<void> updateFields(
    String pieceId, {
    String? title,
    PieceStage? stage,
    bool clearStage = false,
    String? clayType,
    String? notes,
  }) async {
    if (clayType != null) clayUpdates.add(clayType);
  }
}

class _StubImageService extends Fake implements ImageService {
  _StubImageService({this.singleResult, this.pickedBatch, this.processHandler});

  final ImageResult? singleResult;
  final List<XFile>? pickedBatch;
  final Future<ImageResult> Function(Uint8List bytes, String pieceId)?
  processHandler;

  @override
  Future<ImageResult?> pickAndProcessImage({
    required ImageSource source,
    required String pieceId,
  }) async => singleResult;

  @override
  Future<List<XFile>?> pickMultipleImages() async => pickedBatch;

  @override
  Future<ImageResult> processImage({
    required Uint8List bytes,
    required String pieceId,
  }) async {
    final handler = processHandler;
    if (handler == null) {
      throw StateError('processImage not stubbed');
    }
    return handler(bytes, pieceId);
  }
}

void main() {
  final now = DateTime(2026, 12, 18, 12, 0);
  final samplePiece = Piece(
    id: 'piece-1',
    title: 'Tea Bowl',
    stage: null,
    clayType: null,
    glazes: null,
    tags: null,
    notes: null,
    isArchived: false,
    coverPhotoId: null,
    displayDate: null,
    createdAt: now,
    updatedAt: now,
  );

  late MockPiecesDao mockPiecesDao;
  late MockPhotosDao mockPhotosDao;
  late MockFirebaseAnalytics mockAnalytics;
  late _RecordingPieceWriter writer;
  late AppDatabase materialsDb;
  late SyncQueue syncQueue;

  setUp(() {
    SharedPreferences.setMockInitialValues({'date_hint_dismissed': true});
    mockPiecesDao = MockPiecesDao();
    mockPhotosDao = MockPhotosDao();
    mockAnalytics = MockFirebaseAnalytics();
    writer = _RecordingPieceWriter();
    materialsDb = AppDatabase.forTesting(NativeDatabase.memory());
    syncQueue = SyncQueue();

    when(
      () => mockPiecesDao.getPieceById('piece-1'),
    ).thenAnswer((_) async => samplePiece);
    when(
      () => mockPhotosDao.getNextSortOrder('piece-1'),
    ).thenAnswer((_) async => 0);
    when(
      () => mockAnalytics.logEvent(
        name: any(named: 'name'),
        parameters: any(named: 'parameters'),
      ),
    ).thenAnswer((_) async {});
  });

  Future<void> pumpDetail(
    WidgetTester tester, {
    required ImageService imageService,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          piecesDaoProvider.overrideWithValue(mockPiecesDao),
          photosDaoProvider.overrideWithValue(mockPhotosDao),
          materialsDaoProvider.overrideWithValue(materialsDb.materialsDao),
          syncTriggerProvider.overrideWithValue(SyncTrigger(syncQueue)),
          photosForPieceProvider(
            'piece-1',
          ).overrideWith((_) => Stream.value(const <Photo>[])),
          glazesForPieceProvider(
            'piece-1',
          ).overrideWith((_) => Stream.value(const <GlazeOption>[])),
          tagsForPieceProvider(
            'piece-1',
          ).overrideWith((_) => Stream.value(const <TagOption>[])),
          photoPathsProvider.overrideWithValue(PhotoPaths('/tmp')),
          photoEncryptionProvider.overrideWithValue(
            PhotoEncryptionService.passthrough(),
          ),
          imageServiceProvider.overrideWithValue(imageService),
          pieceWriterProvider.overrideWithValue(writer),
          analyticsProvider.overrideWithValue(mockAnalytics),
        ],
        child: const MaterialApp(
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: [Locale('en')],
          home: PieceDetailScreen(pieceId: 'piece-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> closeTreeAndDb(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(() => materialsDb.close());
  }

  ImageResult fakeResult(String id) => ImageResult(
    photoId: id,
    localPath: 'photos/piece-1/$id.jpg',
    thumbnailPath: 'photos/piece-1/${id}_thumb.jpg',
    dateTaken: now,
  );

  group('PieceDetailScreen photo_added analytics', () {
    testWidgets('single-photo camera add logs photo_added with count: 1', (
      tester,
    ) async {
      await pumpDetail(
        tester,
        imageService: _StubImageService(singleResult: fakeResult('cam-1')),
      );

      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Camera'));
      await tester.pumpAndSettle();

      expect(writer.addedPhotoIds, ['cam-1']);
      expect(writer.coverPhotoUpdates, ['cam-1']);
      verify(
        () => mockAnalytics.logEvent(
          name: 'photo_added',
          parameters: {'source': 'camera', 'count': 1},
        ),
      ).called(1);

      await closeTreeAndDb(tester);
    });

    testWidgets(
      'batch add skips photo_added and cover update when all picked photos fail',
      (tester) async {
        await pumpDetail(
          tester,
          imageService: _StubImageService(
            pickedBatch: [
              XFile.fromData(Uint8List.fromList([1])),
              XFile.fromData(Uint8List.fromList([2])),
            ],
            processHandler: (_, _) async => throw Exception('corrupt image'),
          ),
        );

        await tester.tap(find.byIcon(Icons.add));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Photo Library'));
        await tester.pumpAndSettle();

        expect(writer.addedPhotoIds, isEmpty);
        expect(writer.coverPhotoUpdates, isEmpty);
        verifyNever(
          () => mockAnalytics.logEvent(
            name: 'photo_added',
            parameters: any(named: 'parameters'),
          ),
        );
        expect(find.text('2 photo(s) could not be added'), findsOneWidget);

        await closeTreeAndDb(tester);
      },
    );

    testWidgets(
      'batch add logs photo_added with succeeded count on partial failure',
      (tester) async {
        var idx = 0;
        await pumpDetail(
          tester,
          imageService: _StubImageService(
            pickedBatch: [
              XFile.fromData(Uint8List.fromList([1])),
              XFile.fromData(Uint8List.fromList([2])),
              XFile.fromData(Uint8List.fromList([3])),
            ],
            processHandler: (_, _) async {
              idx++;
              if (idx == 2) throw Exception('unreadable');
              return fakeResult('batch-$idx');
            },
          ),
        );

        await tester.tap(find.byIcon(Icons.add));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Photo Library'));
        await tester.pumpAndSettle();

        expect(writer.addedPhotoIds, ['batch-1', 'batch-3']);
        expect(writer.coverPhotoUpdates, ['batch-3']);
        verify(
          () => mockAnalytics.logEvent(
            name: 'photo_added',
            parameters: {'source': 'gallery', 'count': 2},
          ),
        ).called(1);
        expect(find.text('1 photo(s) could not be added'), findsOneWidget);

        await closeTreeAndDb(tester);
      },
    );

    testWidgets(
      'batch add logs photo_added with full count when every photo succeeds',
      (tester) async {
        var idx = 0;
        await pumpDetail(
          tester,
          imageService: _StubImageService(
            pickedBatch: [
              XFile.fromData(Uint8List.fromList([1])),
              XFile.fromData(Uint8List.fromList([2])),
            ],
            processHandler: (_, _) async => fakeResult('ok-${++idx}'),
          ),
        );

        await tester.tap(find.byIcon(Icons.add));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Photo Library'));
        await tester.pumpAndSettle();

        expect(writer.addedPhotoIds, ['ok-1', 'ok-2']);
        expect(writer.coverPhotoUpdates, ['ok-2']);
        verify(
          () => mockAnalytics.logEvent(
            name: 'photo_added',
            parameters: {'source': 'gallery', 'count': 2},
          ),
        ).called(1);
        expect(find.textContaining('could not be added'), findsNothing);

        await closeTreeAndDb(tester);
      },
    );
  });

  group('PieceDetailScreen MetadataForm material_created analytics', () {
    testWidgets(
      'logs material_created once per new clay, glaze, and tag and not on duplicates',
      (tester) async {
        await pumpDetail(tester, imageService: _StubImageService());

        Future<void> addMaterialInOpenSheet(String name) async {
          await tester.tap(find.text('Add New'));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.descendant(
              of: find.byType(CupertinoAlertDialog),
              matching: find.byType(CupertinoTextField),
            ),
            name,
          );
          await tester.tap(find.text('Create'));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pumpAndSettle();
        }

        Finder pickerField(String label) => find.ancestor(
          of: find.text(label),
          matching: find.byType(InputDecorator),
        );

        // Clay: create new, then select existing via Add New duplicate.
        await tester.ensureVisible(pickerField('Clay'));
        await tester.tap(pickerField('Clay'));
        await tester.pumpAndSettle();
        await addMaterialInOpenSheet('B-Mix');

        await tester.tap(pickerField('Clay'));
        await tester.pumpAndSettle();
        await addMaterialInOpenSheet('b-mix');

        verify(
          () => mockAnalytics.logEvent(
            name: 'material_created',
            parameters: {'material_type': 'clay'},
          ),
        ).called(1);

        // Glaze: create new, then duplicate, then close sheet.
        await tester.ensureVisible(pickerField('Glazes'));
        await tester.tap(pickerField('Glazes'));
        await tester.pumpAndSettle();
        await addMaterialInOpenSheet('Shino');
        await addMaterialInOpenSheet('shino');
        await tester.tap(find.widgetWithText(TextButton, 'Done'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        verify(
          () => mockAnalytics.logEvent(
            name: 'material_created',
            parameters: {'material_type': 'glaze'},
          ),
        ).called(1);

        // Tag: create new, then duplicate, then close sheet.
        await tester.ensureVisible(pickerField('Tags'));
        await tester.tap(pickerField('Tags'));
        await tester.pumpAndSettle();
        await addMaterialInOpenSheet('Commission');
        await addMaterialInOpenSheet('commission');
        await tester.tap(find.widgetWithText(TextButton, 'Done'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        verify(
          () => mockAnalytics.logEvent(
            name: 'material_created',
            parameters: {'material_type': 'tag'},
          ),
        ).called(1);

        await closeTreeAndDb(tester);
      },
    );
  });
}
