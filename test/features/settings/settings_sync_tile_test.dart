import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pottery_tracker/features/settings/screens/settings_screen.dart';
import 'package:pottery_tracker/l10n/app_localizations.dart';
import 'package:pottery_tracker/providers/auth_provider.dart';
import 'package:pottery_tracker/providers/sync_provider.dart';
import 'package:pottery_tracker/services/auth_service.dart';
import 'package:pottery_tracker/services/sync_queue.dart';
import 'package:pottery_tracker/services/sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../helpers/firebase_mocks.dart';

class _MockSyncService extends Mock implements SyncService {}

class _MockSyncQueue extends Mock implements SyncQueue {}

/// Stands in for the Firebase session; the sync tile never reaches it.
class _FakeAuthService implements AuthService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError(
    '${invocation.memberName} not used in this test',
  );
}

class _FakeAuthNotifier extends AuthNotifier {
  _FakeAuthNotifier(super.initial) : super.withState();
}

void main() {
  setUpAll(() {
    setupFirebaseCoreMocks();
    registerFallbackValue(
      const SyncQueueEntry(operation: SyncOperation.pushPiece, entityId: ''),
    );
  });

  late _MockSyncService syncService;
  late _MockSyncQueue queue;

  /// What the persisted queue reports; the offline edits in these tests move
  /// it the way a real write does.
  late int pending;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    syncService = _MockSyncService();
    queue = _MockSyncQueue();
    pending = 0;
    when(() => queue.revisionOf(any())).thenReturn(0);
    when(() => queue.acknowledgeAll(any())).thenAnswer((_) async {});

    when(() => queue.pendingCount).thenAnswer((_) async => pending);
    when(() => queue.getAll()).thenAnswer(
      (_) async => [
        for (var i = 0; i < pending; i++)
          SyncQueueEntry(
            operation: SyncOperation.pushPiece,
            entityId: 'piece-$i',
          ),
      ],
    );
    when(() => syncService.pushPiece(any(), any())).thenAnswer((_) async {});
    when(
      () => syncService.pendingPhotoUploadIds(),
    ).thenAnswer((_) async => <String>{});
    when(() => syncService.getLocalDataOwner()).thenAnswer((_) async => null);
    when(() => syncService.getDeviceContested()).thenAnswer((_) async => false);
    when(() => syncService.setLocalDataOwner(any())).thenAnswer((_) async {});
    when(
      () => syncService.checkServerReachability(any()),
    ).thenAnswer((_) async {});
    when(
      () => syncService.fullUploadEntries(any()),
    ).thenAnswer((_) async => []);
    // A device that has synced before, so the launch below takes the
    // incremental path...
    when(
      () => syncService.getLastPulledAt(any()),
    ).thenAnswer((_) async => DateTime.utc(2026, 9, 1));
    // ...and finds the server unreachable, which is what an offline launch
    // now leaves on the tile.
    when(
      () => syncService.pullChangedSince(any()),
    ).thenThrow(Exception('unavailable'));
  });

  Future<void> pumpSettings(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            (ref) => _FakeAuthNotifier(
              const AuthState(
                status: AuthStatus.authenticated,
                uid: 'user-a',
                displayName: 'A',
              ),
            ),
          ),
          authServiceProvider.overrideWithValue(_FakeAuthService()),
          syncServiceProvider.overrideWithValue(syncService),
          syncQueueProvider.overrideWithValue(queue),
        ],
        child: const MaterialApp(
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: [Locale('en')],
          home: SettingsScreen(),
        ),
      ),
    );
    // The sign-in sync runs off several async hops; none of them is long
    // enough to reach the 500ms drain debounce.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  SyncNotifier notifierOf(WidgetTester tester) => ProviderScope.containerOf(
    tester.element(find.byType(SettingsScreen)),
  ).read(syncStateProvider.notifier);

  group('sync tile', () {
    testWidgets('an unuploaded photo prevents the all-backed-up label', (
      tester,
    ) async {
      when(() => syncService.pullChangedSince(any())).thenAnswer((_) async {});
      when(
        () => syncService.pendingPhotoUploadIds(),
      ).thenAnswer((_) async => {'photo'});
      when(
        () => syncService.uploadPhotoFile(any(), any()),
      ).thenThrow(Exception('storage unavailable'));
      await pumpSettings(tester);
      expect(find.text('1 change waiting to back up'), findsOneWidget);
      expect(find.text('All data backed up'), findsNothing);

      when(
        () => syncService.pendingPhotoUploadIds(),
      ).thenAnswer((_) async => <String>{});
      final sync = notifierOf(tester).syncNow();
      await tester.pump();
      await sync;
      await tester.pump();
      expect(find.text('All data backed up'), findsOneWidget);
      expect(find.textContaining('waiting to back up'), findsNothing);
    });

    testWidgets('reports work that has not left the device even while the '
        'sync is failing', (tester) async {
      pending = 2;

      await pumpSettings(tester);

      expect(find.text('Sync error'), findsNothing);
      expect(find.text('2 changes waiting to back up'), findsOneWidget);
    });

    testWidgets('counts an edit queued while the sync is failing', (
      tester,
    ) async {
      await pumpSettings(tester);

      expect(find.text('Sync error'), findsOneWidget);
      expect(find.textContaining('waiting to back up'), findsNothing);

      // The offline edit: persisted, then handed to the debounced drain.
      pending = 1;
      notifierOf(tester).scheduleProcessQueue();
      await tester.pump();
      await tester.pump();

      expect(find.text('Sync error'), findsNothing);
      expect(find.text('1 change waiting to back up'), findsOneWidget);

      // Let the debounce fire so no timer outlives the test.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    });

    testWidgets('shows the failure reason and the pending count together at '
        'the moment a sync fails', (tester) async {
      pending = 1;

      await pumpSettings(tester);

      expect(find.text('1 change waiting to back up'), findsOneWidget);
      expect(find.textContaining('unavailable'), findsOneWidget);
    });

    testWidgets('stops spinning while a queued write awaits acknowledgement', (
      tester,
    ) async {
      // An offline Firestore write may wait until reconnection. The durable
      // queue remains visible, but the tile must not spin indefinitely.
      pending = 1;
      const queued = SyncQueueEntry(
        operation: SyncOperation.pushPiece,
        entityId: 'piece-1',
      );
      when(
        () => queue.getAll(),
      ).thenAnswer((_) async => List.filled(pending, queued));
      when(() => queue.revisionOf(queued)).thenReturn(0);
      when(
        () => syncService.pushPiece(any(), any()),
      ).thenAnswer((_) => Completer<void>().future);

      await pumpSettings(tester);

      expect(find.text('Syncing...'), findsNothing);
      expect(
        find.textContaining('1 change waiting to back up'),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);

      // A second edit made while that push is still waiting.
      pending = 2;
      notifierOf(tester).scheduleProcessQueue();
      await tester.pump();
      await tester.pump();

      expect(find.text('Syncing...'), findsNothing);
      expect(
        find.textContaining('2 changes waiting to back up'),
        findsOneWidget,
      );

      // Let the debounce fire; it attaches to the write already in the air.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    });

    testWidgets('says the server is out of reach rather than quoting the SDK', (
      tester,
    ) async {
      pending = 1;
      when(() => syncService.checkServerReachability(any())).thenThrow(
        FirebaseException(
          plugin: 'cloud_firestore',
          code: 'unavailable',
          message:
              'Failed to get documents from server. (However, these documents '
              'may exist in the local cache. To enable offline mode, call '
              'setPersistenceEnabled(true).)',
        ),
      );

      await pumpSettings(tester);

      expect(find.text('1 change waiting to back up'), findsOneWidget);
      expect(find.text('No connection to the server'), findsOneWidget);
      expect(find.textContaining('local cache'), findsNothing);
      expect(find.textContaining('setPersistenceEnabled'), findsNothing);
    });

    testWidgets('keeps saying why while a later offline edit moves the count', (
      tester,
    ) async {
      when(() => syncService.checkServerReachability(any())).thenThrow(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
      );

      await pumpSettings(tester);

      expect(find.text('No connection to the server'), findsOneWidget);

      // The offline edit, whose count refresh runs before any drain.
      pending = 1;
      notifierOf(tester).scheduleProcessQueue();
      await tester.pump();
      await tester.pump();

      expect(find.text('1 change waiting to back up'), findsOneWidget);
      expect(find.text('No connection to the server'), findsOneWidget);

      // Let the debounce fire so no timer outlives the test.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    });

    testWidgets('stops reporting work the running sync has already delivered', (
      tester,
    ) async {
      // The push half succeeds and empties the queue; the pull half is still
      // running, which on a first sync is where most of the time goes.
      pending = 1;
      const queued = SyncQueueEntry(
        operation: SyncOperation.pushPiece,
        entityId: 'piece-1',
      );
      when(
        () => queue.getAll(),
      ).thenAnswer((_) async => List.filled(pending, queued));
      when(() => queue.revisionOf(queued)).thenReturn(0);
      when(() => syncService.pushPiece(any(), any())).thenAnswer((_) async {});
      when(() => queue.acknowledgeAll({queued: 0})).thenAnswer((_) async {
        pending = 0;
      });
      when(
        () => syncService.pullChangedSince(any()),
      ).thenAnswer((_) => Completer<void>().future);

      await pumpSettings(tester);

      expect(find.text('Syncing...'), findsOneWidget);
      expect(find.textContaining('waiting to back up'), findsNothing);
    });

    testWidgets(
      'Backup & Recovery never shows All data backed up while active photos '
      'are unverified or failed, and shows exact verified count and Recently Deleted',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        when(
          () => syncService.pullChangedSince(any()),
        ).thenAnswer((_) async {});

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith(
                (ref) => _FakeAuthNotifier(
                  const AuthState(
                    status: AuthStatus.authenticated,
                    uid: 'user-a',
                    displayName: 'A',
                  ),
                ),
              ),
              authServiceProvider.overrideWithValue(_FakeAuthService()),
              syncServiceProvider.overrideWithValue(syncService),
              syncQueueProvider.overrideWithValue(queue),
              photoBackupSummaryProvider.overrideWith(
                (ref) => Stream.value(
                  const PhotoBackupSummary(
                    totalPhotos: 5,
                    backedUpCount: 3,
                    failedCount: 1,
                    unrecoverableCount: 1,
                    latestErrorCode: 'unavailable',
                  ),
                ),
              ),
              trashedItemCountProvider.overrideWith((ref) => Stream.value(2)),
            ],
            child: const MaterialApp(
              localizationsDelegates: [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: [Locale('en')],
              home: SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Backup & Recovery'), findsOneWidget);
        expect(find.text('All data backed up'), findsNothing);
        expect(find.text('3 of 5 photos backed up'), findsOneWidget);
        expect(
          find.textContaining('1 photo failed to back up'),
          findsOneWidget,
        );
        expect(
          find.textContaining('1 photo unreadable on this device'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Waiting for a connection to finish backing up.'),
          findsOneWidget,
        );
        expect(find.textContaining('Last error: unavailable'), findsNothing);
        expect(find.text('Verify & Back Up All'), findsOneWidget);
        expect(find.text('Recently Deleted'), findsOneWidget);
        expect(find.text('2 items'), findsOneWidget);
      },
    );

    testWidgets(
      'Backup & Recovery never flashes All data backed up while loading',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        when(
          () => syncService.pullChangedSince(any()),
        ).thenAnswer((_) async {});

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith(
                (ref) => _FakeAuthNotifier(
                  const AuthState(
                    status: AuthStatus.authenticated,
                    uid: 'user-a',
                    displayName: 'A',
                  ),
                ),
              ),
              authServiceProvider.overrideWithValue(_FakeAuthService()),
              syncServiceProvider.overrideWithValue(syncService),
              syncQueueProvider.overrideWithValue(queue),
              photoBackupSummaryProvider.overrideWith(
                (ref) => const Stream<PhotoBackupSummary>.empty(),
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
              home: SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('All data backed up'), findsNothing);
        expect(find.text('Checking backup status...'), findsOneWidget);
      },
    );
  });
}
