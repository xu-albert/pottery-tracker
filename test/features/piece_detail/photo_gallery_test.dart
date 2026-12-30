import 'dart:io';

import 'package:flutter/cupertino.dart' show CupertinoAlertDialog;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pottery_tracker/database/daos/photo_backup_dao.dart';
import 'package:pottery_tracker/database/database.dart';
import 'package:pottery_tracker/features/piece_detail/widgets/photo_gallery.dart';
import 'package:pottery_tracker/l10n/app_localizations.dart';
import 'package:pottery_tracker/providers/auth_provider.dart';
import 'package:pottery_tracker/providers/local_backup_provider.dart';
import 'package:pottery_tracker/providers/photo_encryption_provider.dart';
import 'package:pottery_tracker/providers/photo_paths_provider.dart';
import 'package:pottery_tracker/providers/sync_provider.dart';
import 'package:pottery_tracker/services/icloud_vault_service.dart';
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
        find.text(
          'This photo will move to Recently Deleted for 30 days before permanent removal.',
        ),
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

    testWidgets(
      'renders per-photo pending, failed, and unrecoverable badges when signed '
      'in and omits badge for backed_up photos',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith(
                (_) => AuthNotifier.withState(
                  const AuthState(status: AuthStatus.authenticated, uid: 'u1'),
                ),
              ),
              photoBackupStatesMapProvider.overrideWith(
                (ref) => Stream.value({
                  'p-ok': PhotoBackupState(
                    photoId: 'p-ok',
                    state: PhotoBackupStatus.backedUp,
                    attemptCount: 0,
                  ),
                  'p-pending': PhotoBackupState(
                    photoId: 'p-pending',
                    state: PhotoBackupStatus.pending,
                    attemptCount: 0,
                  ),
                  'p-failed': PhotoBackupState(
                    photoId: 'p-failed',
                    state: PhotoBackupStatus.failed,
                    attemptCount: 1,
                  ),
                  'p-dead': PhotoBackupState(
                    photoId: 'p-dead',
                    state: PhotoBackupStatus.unrecoverable,
                    attemptCount: 0,
                  ),
                }),
              ),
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
                body: PhotoGallery(
                  photos: [
                    makePhoto(id: 'p-ok', cloudUrl: 'https://example.test/ok'),
                    makePhoto(id: 'p-pending'),
                    makePhoto(id: 'p-failed'),
                    makePhoto(id: 'p-dead'),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.cloud_upload_outlined), findsOneWidget);
        expect(find.byIcon(Icons.error_outline), findsOneWidget);
        expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
      },
    );

    testWidgets(
      'renders pending/failed/unrecoverable local vault badges for local-only iCloud vault users and omits badge for backed_up photos',
      (tester) async {
        final tempDir = Directory.systemTemp.createTempSync('pg_local_vault_');
        addTearDown(() => tempDir.deleteSync(recursive: true));
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              photoPathsProvider.overrideWithValue(PhotoPaths(tempDir.path)),
              authProvider.overrideWith(
                (_) => AuthNotifier.withState(
                  const AuthState(status: AuthStatus.authenticated, uid: null),
                ),
              ),
              localBackupStateProvider.overrideWith(
                (ref) => _FixedLocalBackupNotifier(
                  ref,
                  const LocalBackupState(
                    choice: LocalBackupChoice.icloudVault,
                    loaded: true,
                  ),
                ),
              ),
              photoBackupStatesMapProvider.overrideWith(
                (ref) => Stream.value({
                  'p-ok': PhotoBackupState(
                    photoId: 'p-ok',
                    state: PhotoBackupStatus.pending,
                    attemptCount: 0,
                    localBackupState: PhotoBackupStatus.backedUp,
                  ),
                  'p-pending': PhotoBackupState(
                    photoId: 'p-pending',
                    state: PhotoBackupStatus.pending,
                    attemptCount: 0,
                    localBackupState: PhotoBackupStatus.pending,
                  ),
                  'p-failed': PhotoBackupState(
                    photoId: 'p-failed',
                    state: PhotoBackupStatus.pending,
                    attemptCount: 0,
                    localBackupState: PhotoBackupStatus.failed,
                  ),
                  'p-dead': PhotoBackupState(
                    photoId: 'p-dead',
                    state: PhotoBackupStatus.pending,
                    attemptCount: 0,
                    localBackupState: PhotoBackupStatus.unrecoverable,
                  ),
                }),
              ),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: PhotoGallery(
                  photos: [
                    makePhoto(id: 'p-ok'),
                    makePhoto(id: 'p-pending'),
                    makePhoto(id: 'p-failed'),
                    makePhoto(id: 'p-dead'),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.cloud_upload_outlined), findsOneWidget);
        expect(find.byIcon(Icons.error_outline), findsOneWidget);
        expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
      },
    );
  });
}

class _FixedLocalBackupNotifier extends LocalBackupNotifier {
  _FixedLocalBackupNotifier(super.ref, LocalBackupState initial) {
    state = initial;
  }

  @override
  Future<void> refreshFromPrefs() async {}
}
