import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pottery_tracker/database/database.dart';
import 'package:pottery_tracker/features/settings/screens/manage_clays_screen.dart';
import 'package:pottery_tracker/features/settings/screens/manage_glazes_screen.dart';
import 'package:pottery_tracker/features/settings/screens/manage_tags_screen.dart';
import 'package:pottery_tracker/l10n/app_localizations.dart';
import 'package:pottery_tracker/providers/analytics_provider.dart';
import 'package:pottery_tracker/providers/database_provider.dart';
import 'package:pottery_tracker/providers/sync_provider.dart';
import 'package:pottery_tracker/services/sync_queue.dart';
import 'package:pottery_tracker/services/sync_trigger.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_providers.dart';

void main() {
  late AppDatabase db;
  late SyncQueue queue;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    queue = SyncQueue();
  });

  Future<void> closeTreeAndDb(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(() => db.close());
  }

  Widget wrap(Widget screen, {MockFirebaseAnalytics? analytics}) =>
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          syncQueueProvider.overrideWithValue(queue),
          syncTriggerProvider.overrideWithValue(SyncTrigger(queue)),
          if (analytics != null) analyticsProvider.overrideWithValue(analytics),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en')],
          home: screen,
        ),
      );

  testWidgets(
    'ManageClaysScreen rename and delete enqueue via MaterialWriter',
    (tester) async {
      final (clay, _) = await db.materialsDao.findOrCreateClay('Stoneware');
      await db.piecesDao.insertPiece(
        PiecesCompanion(
          id: const Value('p1'),
          clayType: const Value('Stoneware'),
          createdAt: Value(DateTime(2025)),
          updatedAt: Value(DateTime(2025)),
        ),
      );

      await tester.pumpWidget(wrap(const ManageClaysScreen()));
      await tester.pumpAndSettle();

      // Rename clay.
      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(CupertinoAlertDialog),
          matching: find.byType(CupertinoTextField),
        ),
        'B-Mix',
      );
      await tester.tap(find.text('Save'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect((await db.piecesDao.getPieceById('p1'))!.clayType, 'B-Mix');
      final afterRename = await queue.getAll();
      expect(afterRename, [
        SyncQueueEntry(operation: SyncOperation.pushClay, entityId: clay.id),
        const SyncQueueEntry(
          operation: SyncOperation.pushPiece,
          entityId: 'p1',
        ),
      ]);
      expect(afterRename[1].changedFields, ['clayType']);

      // Delete clay.
      await queue.clear();
      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect(await db.materialsDao.getAllClays(), isEmpty);
      expect(await queue.getAll(), [
        SyncQueueEntry(
          operation: SyncOperation.deleteMaterial,
          entityId: clay.id,
          extraData: 'clays',
        ),
      ]);
      await closeTreeAndDb(tester);
    },
  );

  testWidgets(
    'ManageGlazesScreen rename and delete enqueue via MaterialWriter',
    (tester) async {
      final (glaze, _) = await db.materialsDao.findOrCreateGlaze('Celadon');
      await db.piecesDao.insertPiece(
        PiecesCompanion(
          id: const Value('p1'),
          createdAt: Value(DateTime(2025)),
          updatedAt: Value(DateTime(2025)),
        ),
      );
      await db.materialsDao.setGlazesForPiece('p1', [glaze.id]);

      await tester.pumpWidget(wrap(const ManageGlazesScreen()));
      await tester.pumpAndSettle();

      // Rename glaze.
      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(CupertinoAlertDialog),
          matching: find.byType(CupertinoTextField),
        ),
        'Celadon Blue',
      );
      await tester.tap(find.text('Save'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect((await db.piecesDao.getPieceById('p1'))!.glazes, 'Celadon Blue');
      expect(await queue.getAll(), [
        SyncQueueEntry(operation: SyncOperation.pushGlaze, entityId: glaze.id),
      ]);

      // Delete glaze.
      await queue.clear();
      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect(await db.materialsDao.getAllGlazes(), isEmpty);
      expect((await db.piecesDao.getPieceById('p1'))!.glazes, isNull);
      expect(await queue.getAll(), [
        SyncQueueEntry(
          operation: SyncOperation.deleteMaterial,
          entityId: glaze.id,
          extraData: 'glazes',
        ),
      ]);
      await closeTreeAndDb(tester);
    },
  );

  testWidgets(
    'ManageTagsScreen rename, color update, and delete enqueue via MaterialWriter',
    (tester) async {
      final (tag, _) = await db.materialsDao.findOrCreateTag('Gift');
      await db.piecesDao.insertPiece(
        PiecesCompanion(
          id: const Value('p1'),
          createdAt: Value(DateTime(2025)),
          updatedAt: Value(DateTime(2025)),
        ),
      );
      await db.materialsDao.setTagsForPiece('p1', [tag.id]);

      await tester.pumpWidget(wrap(const ManageTagsScreen()));
      await tester.pumpAndSettle();

      // Rename tag.
      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(CupertinoAlertDialog),
          matching: find.byType(CupertinoTextField),
        ),
        'Gifted',
      );
      await tester.tap(find.text('Save'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect((await db.piecesDao.getPieceById('p1'))!.tags, 'Gifted');
      expect(await queue.getAll(), [
        SyncQueueEntry(operation: SyncOperation.pushTag, entityId: tag.id),
      ]);

      // Update tag color via color picker bottom sheet.
      await queue.clear();
      final colorDot = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.constraints?.maxWidth == 24 &&
            w.constraints?.maxHeight == 24,
      );
      await tester.tap(colorDot);
      await tester.pumpAndSettle();
      final swatches = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.constraints?.maxWidth == 44 &&
            w.constraints?.maxHeight == 44,
      );
      await tester.tap(swatches.last);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(await queue.getAll(), [
        SyncQueueEntry(operation: SyncOperation.pushTag, entityId: tag.id),
      ]);

      // Delete tag.
      await queue.clear();
      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect(await db.materialsDao.getAllTags(), isEmpty);
      expect((await db.piecesDao.getPieceById('p1'))!.tags, isNull);
      expect(await queue.getAll(), [
        SyncQueueEntry(
          operation: SyncOperation.deleteMaterial,
          entityId: tag.id,
          extraData: 'tags',
        ),
      ]);
      await closeTreeAndDb(tester);
    },
  );

  testWidgets(
    'Manage screens log material_created only when adding new clays, glazes, and tags',
    (tester) async {
      final mockAnalytics = MockFirebaseAnalytics();
      when(
        () => mockAnalytics.logEvent(
          name: any(named: 'name'),
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((_) async {});

      Future<void> addViaDialog(String name) async {
        await tester.tap(find.byIcon(Icons.add));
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

      await tester.pumpWidget(
        wrap(const ManageClaysScreen(), analytics: mockAnalytics),
      );
      await tester.pumpAndSettle();
      await addViaDialog('Stoneware');
      await addViaDialog('stoneware');
      verify(
        () => mockAnalytics.logEvent(
          name: 'material_created',
          parameters: {'material_type': 'clay'},
        ),
      ).called(1);

      await tester.pumpWidget(
        wrap(const ManageGlazesScreen(), analytics: mockAnalytics),
      );
      await tester.pumpAndSettle();
      await addViaDialog('Celadon');
      await addViaDialog('celadon');
      verify(
        () => mockAnalytics.logEvent(
          name: 'material_created',
          parameters: {'material_type': 'glaze'},
        ),
      ).called(1);

      await tester.pumpWidget(
        wrap(const ManageTagsScreen(), analytics: mockAnalytics),
      );
      await tester.pumpAndSettle();
      await addViaDialog('Gift');
      await addViaDialog('gift');
      verify(
        () => mockAnalytics.logEvent(
          name: 'material_created',
          parameters: {'material_type': 'tag'},
        ),
      ).called(1);

      await closeTreeAndDb(tester);
    },
  );
}
