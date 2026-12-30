import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pottery_tracker/database/daos/trash_dao.dart';
import 'package:pottery_tracker/database/database.dart';
import 'package:pottery_tracker/features/trash/screens/recently_deleted_screen.dart';
import 'package:pottery_tracker/l10n/app_localizations.dart';
import 'package:pottery_tracker/providers/photo_encryption_provider.dart';
import 'package:pottery_tracker/providers/photo_paths_provider.dart';
import 'package:pottery_tracker/providers/piece_writer_provider.dart';
import 'package:pottery_tracker/services/photo_encryption_service.dart';
import 'package:pottery_tracker/services/photo_paths.dart';
import 'package:pottery_tracker/services/piece_writer.dart';

import '../../helpers/fixtures.dart';

class _RecordingPieceWriter implements PieceWriter {
  final restoredPieceIds = <String>[];
  final permanentlyDeletedPieceIds = <String>[];
  int emptyTrashCalls = 0;

  @override
  Future<void> restorePiece(String pieceId) async {
    restoredPieceIds.add(pieceId);
  }

  @override
  Future<void> permanentlyDeletePiece(String pieceId) async {
    permanentlyDeletedPieceIds.add(pieceId);
  }

  @override
  Future<void> emptyTrash() async {
    emptyTrashCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  Future<void> pumpTrash(
    WidgetTester tester, {
    List<TrashedPieceItem> pieces = const [],
    List<TrashedPhotoItem> photos = const [],
    _RecordingPieceWriter? writer,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          trashedPiecesProvider.overrideWith((ref) => Stream.value(pieces)),
          trashedStandalonePhotosProvider.overrideWith(
            (ref) => Stream.value(photos),
          ),
          pieceWriterProvider.overrideWithValue(
            writer ?? _RecordingPieceWriter(),
          ),
          photoPathsProvider.overrideWithValue(const PhotoPaths.passthrough()),
          photoEncryptionProvider.overrideWithValue(
            PhotoEncryptionService.passthrough(),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: [Locale('en')],
          home: RecentlyDeletedScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'shows empty state and explains only deleted items expire after 30 days',
    (tester) async {
      await pumpTrash(tester);

      expect(find.text('Recently Deleted'), findsOneWidget);
      expect(find.text('Nothing in Recently Deleted'), findsOneWidget);
      expect(
        find.textContaining('Active pieces and photos never expire.'),
        findsOneWidget,
      );
      expect(find.text('Empty Trash'), findsNothing);
    },
  );

  testWidgets(
    'lists trashed pieces, invokes Restore, Delete Permanently, and Empty Trash',
    (tester) async {
      final writer = _RecordingPieceWriter();
      final now = DateTime.now();
      final item1 = TrashedPieceItem(
        piece: makePiece(id: 'p1', title: 'Deleted Mug'),
        trashEntry: PieceTrashData(
          pieceId: 'p1',
          trashedAt: now,
          expiresAt: now.add(const Duration(days: 28)),
        ),
      );
      final item2 = TrashedPieceItem(
        piece: makePiece(id: 'p2', title: 'Deleted Vase'),
        trashEntry: PieceTrashData(
          pieceId: 'p2',
          trashedAt: now,
          expiresAt: now.add(const Duration(days: 10)),
        ),
      );

      await pumpTrash(tester, pieces: [item1, item2], writer: writer);

      expect(find.text('Deleted Mug'), findsOneWidget);
      expect(find.text('Deleted Vase'), findsOneWidget);
      expect(find.text('Empty Trash'), findsOneWidget);

      // Restore first item
      await tester.tap(find.text('Restore').first);
      await tester.pumpAndSettle();
      expect(writer.restoredPieceIds, ['p1']);

      // Delete Permanently confirms before deleting
      await tester.tap(find.byIcon(Icons.delete_forever_outlined).first);
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoAlertDialog), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(CupertinoAlertDialog),
          matching: find.text('Delete Permanently'),
        ),
      );
      await tester.pumpAndSettle();
      expect(writer.permanentlyDeletedPieceIds, ['p1']);

      // Empty Trash confirms before emptying
      await tester.tap(find.text('Empty Trash'));
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoAlertDialog), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(CupertinoAlertDialog),
          matching: find.text('Empty Trash'),
        ),
      );
      await tester.pumpAndSettle();
      expect(writer.emptyTrashCalls, 1);
    },
  );
}
