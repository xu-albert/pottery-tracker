import 'dart:io';

import 'package:flutter/cupertino.dart' show CupertinoAlertDialog;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pottery_tracker/database/database.dart';
import 'package:pottery_tracker/features/piece_detail/widgets/photo_gallery.dart';
import 'package:pottery_tracker/l10n/app_localizations.dart';
import 'package:pottery_tracker/providers/photo_encryption_provider.dart';
import 'package:pottery_tracker/providers/photo_paths_provider.dart';
import 'package:pottery_tracker/services/photo_encryption_service.dart';
import 'package:pottery_tracker/services/photo_paths.dart';

import '../../helpers/fixtures.dart';

void main() {
  group('long-press delete', () {
    late List<Photo> deleted;

    setUp(() => deleted = []);

    Future<void> openDeleteConfirmation(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            photoPathsProvider.overrideWithValue(
              PhotoPaths(Directory.systemTemp.path),
            ),
            photoEncryptionProvider.overrideWithValue(
              PhotoEncryptionService.passthrough(),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('en')],
            home: Scaffold(
              // The last photo cannot be deleted, so the menu needs two.
              body: PhotoGallery(
                photos: [
                  makePhoto(),
                  makePhoto(id: 'photo-2'),
                ],
                onDelete: deleted.add,
              ),
            ),
          ),
        ),
      );
      await tester.longPress(find.byType(ClipRRect).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete Photo'));
      await tester.pumpAndSettle();
    }

    testWidgets('asks before deleting', (tester) async {
      await openDeleteConfirmation(tester);

      expect(find.byType(CupertinoAlertDialog), findsOneWidget);
      expect(find.text('Delete Photo?'), findsOneWidget);
      expect(
        find.text('This photo will be permanently deleted.'),
        findsOneWidget,
      );
      expect(deleted, isEmpty, reason: 'nothing is deleted until confirmed');
    });

    testWidgets('cancelling keeps the photo', (tester) async {
      await openDeleteConfirmation(tester);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.byType(CupertinoAlertDialog), findsNothing);
      expect(deleted, isEmpty);
    });

    testWidgets('confirming deletes that photo', (tester) async {
      await openDeleteConfirmation(tester);

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(deleted.map((p) => p.id), ['photo-1']);
    });

    testWidgets(
      'unmounting the gallery while the action sheet is open does not throw',
      (tester) async {
        final showGallery = ValueNotifier<bool>(true);
        addTearDown(showGallery.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              photoPathsProvider.overrideWithValue(
                PhotoPaths(Directory.systemTemp.path),
              ),
              photoEncryptionProvider.overrideWithValue(
                PhotoEncryptionService.passthrough(),
              ),
            ],
            child: MaterialApp(
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: const [Locale('en')],
              home: Scaffold(
                body: ValueListenableBuilder<bool>(
                  valueListenable: showGallery,
                  builder: (_, visible, _) => visible
                      ? PhotoGallery(
                          photos: [
                            makePhoto(),
                            makePhoto(id: 'photo-2'),
                          ],
                          onDelete: deleted.add,
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        );
        await tester.longPress(find.byType(ClipRRect).first);
        await tester.pumpAndSettle();

        // Simulate a sync update or navigation unmounting PhotoGallery while
        // the action sheet is still on screen.
        showGallery.value = false;
        await tester.pumpAndSettle();

        await tester.tap(find.text('Delete Photo'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(CupertinoAlertDialog), findsNothing);
        expect(deleted, isEmpty);
      },
    );
  });
}
