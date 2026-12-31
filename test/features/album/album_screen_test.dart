import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pottery_tracker/database/daos/pieces_dao.dart';
import 'package:pottery_tracker/features/album/screens/album_screen.dart';
import 'package:pottery_tracker/l10n/app_localizations.dart';
import 'package:pottery_tracker/providers/auth_provider.dart';
import 'package:pottery_tracker/providers/local_backup_provider.dart';
import 'package:pottery_tracker/providers/pieces_provider.dart';
import 'package:pottery_tracker/providers/sync_provider.dart';
import 'package:pottery_tracker/providers/database_provider.dart';
import 'package:pottery_tracker/providers/materials_provider.dart';
import 'package:pottery_tracker/providers/photos_provider.dart';

import 'package:pottery_tracker/services/icloud_vault_service.dart';
import 'package:pottery_tracker/services/sync_queue.dart';
import 'package:pottery_tracker/services/sync_service.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/test_helpers.dart';

class _IdleSyncNotifier extends SyncNotifier {
  _IdleSyncNotifier(Ref ref) : super(ref, SyncQueue(), _NoOpSyncService());
}

class _FixedLocalBackupNotifier extends LocalBackupNotifier {
  _FixedLocalBackupNotifier(super.ref, LocalBackupState initial) {
    state = initial;
  }

  @override
  Future<void> refreshFromPrefs() async {}
}

class _NoOpSyncService implements SyncService {
  @override
  Future<String?> getLocalDataOwner() async => null;

  @override
  Future<bool> getDeviceContested() async => false;

  @override
  Future<Set<String>> pendingPhotoUploadIds() async => const <String>{};

  @override
  Future<DateTime?> getLastPulledAt(String uid) async => null;

  @override
  Future<void> checkServerReachability(String uid) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  group('AlbumScreen', () {
    testWidgets('shows loading indicator while data loads', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            filteredPiecesProvider.overrideWith(
              (ref) => Stream<List<PieceWithCover>>.empty(),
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
            home: const Scaffold(body: AlbumScreen()),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('shows empty state when no pieces', (tester) async {
      await pumpApp(
        tester,
        const AlbumScreen(),
        overrides: [
          filteredPiecesProvider.overrideWith(
            (ref) => Stream.value(<PieceWithCover>[]),
          ),
        ],
      );

      expect(find.text('No pieces yet'), findsOneWidget);
    });

    testWidgets('renders pieces when data available', (tester) async {
      final mockPiecesDao = MockPiecesDao();
      await pumpApp(
        tester,
        const AlbumScreen(),
        overrides: [
          filteredPiecesProvider.overrideWith(
            (ref) => Stream.value([
              makePieceWithCover(
                piece: makePiece(id: 'p1', title: 'My Bowl'),
              ),
              makePieceWithCover(
                piece: makePiece(id: 'p2', title: 'My Cup'),
              ),
            ]),
          ),
          piecesDaoProvider.overrideWithValue(mockPiecesDao),
          tagColorMapProvider.overrideWithValue(<String, Color>{}),
          photosForPieceProvider('p1').overrideWith((ref) => Stream.value([])),
          photosForPieceProvider('p2').overrideWith((ref) => Stream.value([])),
        ],
      );

      expect(find.text('My Bowl'), findsOneWidget);
      expect(find.text('My Cup'), findsOneWidget);
    });

    testWidgets('shows error message on error', (tester) async {
      await pumpApp(
        tester,
        const AlbumScreen(),
        overrides: [
          filteredPiecesProvider.overrideWith(
            (ref) => Stream<List<PieceWithCover>>.error('Something broke'),
          ),
        ],
      );

      expect(find.textContaining('Error'), findsOneWidget);
    });

    testWidgets('shows silent sign-out banner when localDataOwnerUid is set', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const AlbumScreen(),
        overrides: [
          filteredPiecesProvider.overrideWith(
            (ref) => Stream.value(<PieceWithCover>[]),
          ),
          authProvider.overrideWith(
            (_) => AuthNotifier.withState(
              const AuthState(status: AuthStatus.authenticated, uid: null),
            ),
          ),
          localDataOwnerProvider.overrideWith((ref) => 'owner-uid'),
        ],
      );

      expect(find.textContaining('Cloud backup paused'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);
    });

    testWidgets('shows failed uploads banner with Retry when signed in', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const AlbumScreen(),
        overrides: [
          filteredPiecesProvider.overrideWith(
            (ref) => Stream.value(<PieceWithCover>[]),
          ),
          authProvider.overrideWith(
            (_) => AuthNotifier.withState(
              const AuthState(status: AuthStatus.authenticated, uid: 'u1'),
            ),
          ),
          photoBackupSummaryProvider.overrideWith(
            (ref) => Stream.value(
              const PhotoBackupSummary(
                totalPhotos: 3,
                backedUpCount: 1,
                failedCount: 2,
              ),
            ),
          ),
          syncStateProvider.overrideWith((ref) => _IdleSyncNotifier(ref)),
        ],
      );

      expect(find.text("2 photos couldn't back up"), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('shows dismissible local-only backup banner', (tester) async {
      await pumpApp(
        tester,
        const AlbumScreen(),
        overrides: [
          filteredPiecesProvider.overrideWith(
            (ref) => Stream.value(<PieceWithCover>[]),
          ),
          authProvider.overrideWith(
            (_) => AuthNotifier.withState(
              const AuthState(status: AuthStatus.authenticated, uid: null),
            ),
          ),
          localDataOwnerProvider.overrideWith((ref) => null),
          photoBackupSummaryProvider.overrideWith(
            (ref) => Stream.value(const PhotoBackupSummary(totalPhotos: 4)),
          ),
        ],
      );

      expect(
        find.textContaining('Photos are stored on this phone only'),
        findsOneWidget,
      );
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Photos are stored on this phone only'),
        findsNothing,
      );
    });

    testWidgets(
      'shows offline waiting banner when local-only iCloud vault is waiting',
      (tester) async {
        await pumpApp(
          tester,
          const AlbumScreen(),
          overrides: [
            filteredPiecesProvider.overrideWith(
              (ref) => Stream.value(<PieceWithCover>[]),
            ),
            authProvider.overrideWith(
              (_) => AuthNotifier.withState(
                const AuthState(status: AuthStatus.authenticated, uid: null),
              ),
            ),
            localDataOwnerProvider.overrideWith((ref) => null),
            localPhotoBackupSummaryProvider.overrideWith(
              (ref) => Stream.value(
                const LocalPhotoBackupSummary(
                  totalPhotos: 2,
                  backedUpCount: 1,
                  pendingCount: 1,
                ),
              ),
            ),
            localBackupStateProvider.overrideWith(
              (ref) => _FixedLocalBackupNotifier(
                ref,
                const LocalBackupState(
                  choice: LocalBackupChoice.icloudVault,
                  lastErrorCode: 'offline_waiting',
                  loaded: true,
                ),
              ),
            ),
          ],
        );

        expect(
          find.text(
            'Waiting for connection — not yet protected against phone loss',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'shows iCloud error banner with Retry when local-only iCloud vault fails',
      (tester) async {
        await pumpApp(
          tester,
          const AlbumScreen(),
          overrides: [
            filteredPiecesProvider.overrideWith(
              (ref) => Stream.value(<PieceWithCover>[]),
            ),
            authProvider.overrideWith(
              (_) => AuthNotifier.withState(
                const AuthState(status: AuthStatus.authenticated, uid: null),
              ),
            ),
            localDataOwnerProvider.overrideWith((ref) => null),
            localPhotoBackupSummaryProvider.overrideWith(
              (ref) => Stream.value(
                const LocalPhotoBackupSummary(totalPhotos: 2, failedCount: 1),
              ),
            ),
            localBackupStateProvider.overrideWith(
              (ref) => _FixedLocalBackupNotifier(
                ref,
                const LocalBackupState(
                  choice: LocalBackupChoice.icloudVault,
                  lastErrorCode: 'quota_exceeded',
                  loaded: true,
                ),
              ),
            ),
          ],
        );

        expect(find.text("1 photo couldn't back up"), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
      },
    );

    testWidgets(
      'suppresses local-only setup banner when user chose Keep on this phone only',
      (tester) async {
        await pumpApp(
          tester,
          const AlbumScreen(),
          overrides: [
            filteredPiecesProvider.overrideWith(
              (ref) => Stream.value(<PieceWithCover>[]),
            ),
            authProvider.overrideWith(
              (_) => AuthNotifier.withState(
                const AuthState(status: AuthStatus.authenticated, uid: null),
              ),
            ),
            localDataOwnerProvider.overrideWith((ref) => null),
            photoBackupSummaryProvider.overrideWith(
              (ref) => Stream.value(const PhotoBackupSummary(totalPhotos: 4)),
            ),
            localBackupStateProvider.overrideWith(
              (ref) => _FixedLocalBackupNotifier(
                ref,
                const LocalBackupState(
                  choice: LocalBackupChoice.declined,
                  loaded: true,
                ),
              ),
            ),
          ],
        );

        expect(
          find.textContaining('Photos are stored on this phone only'),
          findsNothing,
        );
      },
    );

    testWidgets(
      'shows unrecoverable banner when local-only iCloud vault has unreadable photos',
      (tester) async {
        await pumpApp(
          tester,
          const AlbumScreen(),
          overrides: [
            filteredPiecesProvider.overrideWith(
              (ref) => Stream.value(<PieceWithCover>[]),
            ),
            authProvider.overrideWith(
              (_) => AuthNotifier.withState(
                const AuthState(status: AuthStatus.authenticated, uid: null),
              ),
            ),
            localDataOwnerProvider.overrideWith((ref) => null),
            localPhotoBackupSummaryProvider.overrideWith(
              (ref) => Stream.value(
                const LocalPhotoBackupSummary(
                  totalPhotos: 2,
                  unrecoverableCount: 1,
                ),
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
          ],
        );

        expect(
          find.text('1 photo is unreadable on this device'),
          findsOneWidget,
        );
        expect(find.text('Details'), findsOneWidget);
      },
    );
  });
}
