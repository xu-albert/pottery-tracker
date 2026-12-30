import 'dart:async';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/cupertino.dart' show CupertinoAlertDialog;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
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

/// Stands in for the Firebase/Google session so the test never reaches a
/// platform channel.
class _FakeAuthService implements AuthService {
  int signOutCalls = 0;

  /// Called as the session ends, so a test can place it among other events.
  void Function()? onSignOut;

  @override
  Future<void> signOut() async {
    signOutCalls++;
    onSignOut?.call();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError(
    '${invocation.memberName} not used in this test',
  );
}

class _FakeAuthNotifier extends AuthNotifier {
  _FakeAuthNotifier(super.initial, {this.sessionHeld = false})
    : super.withState();

  /// Firebase keeps the session through every attempt to end it.
  final bool sessionHeld;

  /// The real one ends the Firebase session over a method channel that has
  /// no handler in a widget test and never answers. Here the session simply
  /// ends — or, with [sessionHeld], does not, as the real one reports it.
  /// Either way a frame passes first, as it does while the real one waits on
  /// that channel.
  @override
  Future<void> signOut() async {
    await SchedulerBinding.instance.endOfFrame;
    if (sessionHeld) throw SignOutIncompleteException(null);
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}

/// Stands in for `routerProvider`, which mints a fresh router — and with it a
/// fresh Settings branch — whenever a provider it watches changes. A wipe
/// changes them, so the Settings that started a sign-out is gone before the
/// sign-out finishes.
class _RouterRebuildHost extends ConsumerWidget {
  const _RouterRebuildHost();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return KeyedSubtree(
      key: ValueKey((
        ref.watch(deviceStampedProvider),
        ref.watch(deviceLockedProvider),
      )),
      child: const SettingsScreen(),
    );
  }
}

void main() {
  setUpAll(setupFirebaseCoreMocks);
  setUpAll(() {
    registerFallbackValue(
      const SyncQueueEntry(operation: SyncOperation.pushPiece, entityId: ''),
    );
    registerFallbackValue(<SyncQueueEntry, int>{});
  });

  late _MockSyncService syncService;
  late _MockSyncQueue queue;
  late _FakeAuthService authService;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    syncService = _MockSyncService();
    queue = _MockSyncQueue();
    authService = _FakeAuthService();
    when(() => queue.clear()).thenAnswer((_) async {});
    when(() => queue.pendingCount).thenAnswer((_) async => 0);
    when(() => queue.getAll()).thenAnswer((_) async => []);
    when(() => syncService.deleteLocalData()).thenAnswer((_) async {});
    when(
      () => syncService.getLastPulledAt(any()),
    ).thenAnswer((_) async => null);
    when(
      () => syncService.checkServerReachability(any()),
    ).thenAnswer((_) async {});
    when(
      () => syncService.fullUploadEntries(any()),
    ).thenAnswer((_) async => []);
    when(() => syncService.pullAll(any())).thenAnswer((_) async => {});
    when(() => queue.enqueueMissing(any())).thenAnswer((_) async {});
    when(() => syncService.setLocalDataOwner(any())).thenAnswer((_) async {});
    // The refusal marker is device-ownership state like the stamp above: the
    // notifier reads it on every claim, so a mock has to answer for it.
    when(() => syncService.getDeviceContested()).thenAnswer((_) async => false);
    // Unowned by default: Settings is only reachable on a device this account
    // owns, since a contested one is locked read-only at the router.
    when(
      () => syncService.pendingPhotoUploadIds(),
    ).thenAnswer((_) async => <String>{});
    when(() => syncService.getLocalDataOwner()).thenAnswer((_) async => null);
  });

  /// [localOnly] is the session "Skip for now" leaves behind: authenticated
  /// in the app's own sense, with no account behind it. [underRouter] stamps
  /// the device for the signed-in account and lets the wipe take Settings
  /// away, as the router does.
  Future<void> pumpSettings(
    WidgetTester tester, {
    Set<String> linkedProviders = const {'google.com', 'apple.com'},
    String? displayName = 'A',
    bool localOnly = false,
    bool sessionHeld = false,
    bool underRouter = false,
  }) async {
    if (underRouter) {
      when(
        () => syncService.getLocalDataOwner(),
      ).thenAnswer((_) async => 'user-a');
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (underRouter)
            localDataOwnerProvider.overrideWith((ref) => 'user-a'),
          authProvider.overrideWith(
            (ref) => _FakeAuthNotifier(
              localOnly
                  ? const AuthState(status: AuthStatus.authenticated)
                  : AuthState(
                      status: AuthStatus.authenticated,
                      uid: 'user-a',
                      displayName: displayName,
                      linkedProviders: linkedProviders,
                    ),
              sessionHeld: sessionHeld,
            ),
          ),
          authServiceProvider.overrideWithValue(authService),
          syncServiceProvider.overrideWithValue(syncService),
          syncQueueProvider.overrideWithValue(queue),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en')],
          home: underRouter
              ? const _RouterRebuildHost()
              : const SettingsScreen(),
        ),
      ),
    );
    await tester.pump();
  }

  group('signed-in status', () {
    testWidgets('names the account this device is signed in as', (
      tester,
    ) async {
      await pumpSettings(tester);

      expect(find.text('Signed in as A'), findsOneWidget);
    });

    for (final displayName in [null, '']) {
      testWidgets('still says signed in when the provider gave no name '
          '(${displayName == null ? 'null' : 'empty'})', (tester) async {
        // Apple gives the name on the first sign-in only.
        await pumpSettings(tester, displayName: displayName);

        expect(find.text('Signed in'), findsOneWidget);
        expect(find.textContaining('Signed in as'), findsNothing);
        expect(find.text('Not signed in'), findsNothing);
      });
    }

    testWidgets('a local-only user is not signed in', (tester) async {
      await pumpSettings(tester, localOnly: true);

      expect(find.text('Not signed in'), findsOneWidget);
      expect(find.textContaining('Signed in as'), findsNothing);
    });
  });

  group('sign-out confirmation', () {
    testWidgets('says plainly that this device\'s data will be deleted', (
      tester,
    ) async {
      await pumpSettings(tester);

      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();

      final message = tester
          .widget<Text>(
            find
                .descendant(
                  of: find.byType(CupertinoAlertDialog),
                  matching: find.byType(Text),
                )
                .at(1),
          )
          .data!;
      expect(message, contains('deletes'));
      expect(message, contains('this device'));
      // Cancelling has to be offered, and the destructive action has to name
      // what it does rather than just saying "Sign Out".
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Sign Out & Erase'), findsOneWidget);
    });

    testWidgets('cancelling deletes nothing', (tester) async {
      await pumpSettings(tester);

      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(authService.signOutCalls, 0);
      verifyNever(() => syncService.deleteLocalData());
    });

    testWidgets('names exact unbacked-up photo count in confirmation dialog', (
      tester,
    ) async {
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
            authServiceProvider.overrideWithValue(authService),
            syncServiceProvider.overrideWithValue(syncService),
            syncQueueProvider.overrideWithValue(queue),
            photoBackupSummaryProvider.overrideWith(
              (ref) => Stream.value(
                const PhotoBackupSummary(
                  totalPhotos: 4,
                  backedUpCount: 2,
                  failedCount: 2,
                ),
              ),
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

      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();

      expect(find.text('2 photos not backed up yet'), findsOneWidget);
    });

    testWidgets('a tap on the barrier does not sign the user out', (
      tester,
    ) async {
      await pumpSettings(tester);

      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();

      // Top-left corner is barrier, not dialog.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.byType(CupertinoAlertDialog), findsOneWidget);
      verifyNever(() => syncService.deleteLocalData());
    });

    testWidgets('confirming wipes the local database', (tester) async {
      await pumpSettings(tester);

      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign Out & Erase'));
      // Not pumpAndSettle: the tile shows a spinner while the wipe runs, so
      // the tree never goes quiet until it is done.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      expect(authService.signOutCalls, 1);
      verify(() => syncService.deleteLocalData()).called(1);
      verify(() => queue.clear()).called(greaterThanOrEqualTo(1));
    });

    testWidgets('a wipe that left the device unsecured never says data '
        'survived', (tester) async {
      // Every row, photograph, watermark and stamp is gone by the time this
      // is thrown; only the securing is owed. The lock screen words the same
      // exception that way, and the two surfaces must not disagree.
      when(() => syncService.deleteLocalData()).thenThrow(
        LocalDeviceNotSecuredException([Exception('the key store is full')]),
      );
      await pumpSettings(tester, underRouter: true);

      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign Out & Erase'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      expect(authService.signOutCalls, 1);
      expect(find.textContaining('could not be fully secured'), findsOneWidget);
      expect(
        find.textContaining('could not be deleted'),
        findsNothing,
        reason: 'nothing of theirs is left on this device to be deleted',
      );
    });

    testWidgets('a session Firebase kept is reported, and the app stays '
        'signed in rather than claiming otherwise', (tester) async {
      await pumpSettings(tester, sessionHeld: true, underRouter: true);

      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign Out & Erase'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      verify(() => syncService.deleteLocalData()).called(1);
      // The erase already happened; a bare "could not sign out" would leave
      // the user believing their pottery is still here.
      expect(
        find.textContaining(RegExp('was erased.*still signed in')),
        findsOneWidget,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsScreen)),
      );
      expect(container.read(authProvider).isSignedIn, isTrue);
    });

    testWidgets('a failed wipe is still reported when Firebase also kept the '
        'session', (tester) async {
      when(
        () => syncService.deleteLocalData(),
      ).thenThrow(Exception('disk full'));
      await pumpSettings(tester, sessionHeld: true, underRouter: true);

      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign Out & Erase'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      expect(
        find.textContaining(
          RegExp('still signed in.*could not be deleted.*stays locked'),
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('Signed out'),
        findsNothing,
        reason: 'Firebase kept the session',
      );
    });

    testWidgets('an unsecured wipe is still reported when Firebase also kept '
        'the session', (tester) async {
      when(() => syncService.deleteLocalData()).thenThrow(
        LocalDeviceNotSecuredException([Exception('the key store is full')]),
      );
      await pumpSettings(tester, sessionHeld: true, underRouter: true);

      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign Out & Erase'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      expect(
        find.textContaining(
          RegExp('could not be fully secured.*still signed in'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('could not be deleted'), findsNothing);
    });

    testWidgets('a failed wipe is reported instead of passing silently', (
      tester,
    ) async {
      when(
        () => syncService.deleteLocalData(),
      ).thenThrow(Exception('disk full'));
      await pumpSettings(tester, underRouter: true);

      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign Out & Erase'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      // The session still ends; the user is told the device is not clean yet.
      expect(authService.signOutCalls, 1);
      expect(find.textContaining('could not be deleted'), findsOneWidget);
    });

    final pendingLine = find.textContaining(
      RegExp(r'^\d+ changes? not backed up yet$'),
    );

    /// Three edits queued locally, with the server out of reach so nothing
    /// sends them.
    void queueThreeOffline() {
      when(() => queue.getAll()).thenAnswer(
        (_) async => [
          for (final id in ['p1', 'p2', 'p3'])
            SyncQueueEntry(operation: SyncOperation.pushPiece, entityId: id),
        ],
      );
      when(() => syncService.checkServerReachability(any())).thenThrow(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
      );
    }

    testWidgets('names how many changes are not backed up yet', (tester) async {
      queueThreeOffline();
      await pumpSettings(tester);

      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(CupertinoAlertDialog),
          matching: find.text('3 changes not backed up yet'),
        ),
        findsOneWidget,
      );
      // The count sits alongside the warning, never in place of it.
      expect(find.textContaining('gone for good'), findsOneWidget);
    });

    testWidgets('says nothing about a count when everything is backed up', (
      tester,
    ) async {
      await pumpSettings(tester);

      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();

      expect(pendingLine, findsNothing);
      expect(find.textContaining('gone for good'), findsOneWidget);
    });

    testWidgets('offline, confirming still signs out and erases', (
      tester,
    ) async {
      queueThreeOffline();
      await pumpSettings(tester);

      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign Out & Erase'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      // The final sync could not reach the server, so it gave way at once
      // rather than holding sign-out for its full bound.
      expect(authService.signOutCalls, 1);
      verify(() => syncService.deleteLocalData()).called(1);
    });

    testWidgets('confirming backs up queued changes before the session ends', (
      tester,
    ) async {
      final order = <String>[];
      final entries = [
        const SyncQueueEntry(
          operation: SyncOperation.pushPiece,
          entityId: 'p1',
        ),
      ];
      when(() => queue.getAll()).thenAnswer((_) async => [...entries]);
      when(() => queue.revisionOf(any())).thenReturn(0);
      when(() => queue.fieldsOwed(any())).thenReturn(null);
      when(() => queue.acknowledgeAll(any())).thenAnswer((call) async {
        final delivered =
            call.positionalArguments.single as Map<SyncQueueEntry, int>;
        entries.removeWhere(delivered.containsKey);
      });
      when(() => syncService.pullChangedSince(any())).thenAnswer((_) async {});
      // Held until the user confirms, so the sign-in sync does not send it.
      final online = Completer<void>();
      when(
        () => syncService.checkServerReachability(any()),
      ).thenAnswer((_) => online.future);
      when(() => syncService.pushPiece(any(), any())).thenAnswer((_) async {
        order.add('push');
      });
      when(() => syncService.deleteLocalData()).thenAnswer((_) async {
        order.add('wipe');
      });
      authService.onSignOut = () => order.add('endSession');
      await pumpSettings(tester);

      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();
      expect(find.text('1 change not backed up yet'), findsOneWidget);

      await tester.tap(find.text('Sign Out & Erase'));
      await tester.pump(const Duration(milliseconds: 20));
      // Sign-out is under way, and holds the session while the sync it is
      // waiting for still cannot reach the server.
      expect(order, isEmpty);

      online.complete();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      expect(order, ['push', 'endSession', 'wipe']);
      expect(authService.signOutCalls, 1);
      expect(entries, isEmpty);
    });
  });

  group('delete account tile', () {
    testWidgets('says an outstanding deletion is still outstanding', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // A previous attempt removed the cloud tree but not the account, and
      // the message that said so is long gone. Settings is where the retry
      // lives, so this is where the user has to be able to find it again.
      SharedPreferences.setMockInitialValues({
        SyncService.accountDeletionOwedKey: 'user-a',
      });

      await pumpSettings(tester);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      expect(
        find.textContaining('removed your data but not your account'),
        findsOneWidget,
      );
      expect(
        find.text('Permanently deletes your account and all data'),
        findsNothing,
        reason: 'the generic subtitle would read as nothing being outstanding',
      );
    });

    testWidgets('says nothing outstanding when nothing is', (tester) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpSettings(tester);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      expect(
        find.text('Permanently deletes your account and all data'),
        findsOneWidget,
      );
    });

    testWidgets('a wipe that fails after the cloud went still reports', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      when(() => syncService.deleteCloudData(any())).thenAnswer((_) async {});
      when(
        () => syncService.deleteLocalData(),
      ).thenThrow(Exception('disk full'));

      await pumpSettings(tester);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      await tester.tap(find.text('Delete Account & Data'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete Everything'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }

      // The wipe now raises the read-only lock, which in the app redirects to
      // the lock screen — so this is the case where the result went silent.
      // Whichever partial outcome it is, the surviving local copy is named.
      expect(find.textContaining('copy on this device'), findsOneWidget);
    });

    testWidgets('a cloud delete that stops part way says so and deletes '
        'nothing local', (tester) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      when(
        () => syncService.deleteCloudData(any()),
      ).thenThrow(Exception('storage unavailable'));

      await pumpSettings(tester);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      await tester.tap(find.text('Delete Account & Data'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete Everything'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }

      expect(
        find.textContaining('Could not finish deleting your cloud data'),
        findsOneWidget,
      );
      expect(find.textContaining('Nothing was deleted'), findsNothing);
      verifyNever(() => syncService.deleteLocalData());
    });

    testWidgets('with no account, a wipe that left photo files behind never '
        'says "nothing"', (tester) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // The rows, the queue, the watermarks and the stamp are all gone by the
      // time this is thrown; only the photographs are not. With no account
      // there was no cloud side, so the local wipe was the whole action.
      when(() => syncService.deleteLocalData()).thenThrow(
        LocalPhotoWipeException(Exception('photos directory is busy')),
      );

      await pumpSettings(tester, localOnly: true);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      await tester.tap(find.text('Delete Account & Data'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete Everything'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }

      expect(find.textContaining('could not be removed'), findsOneWidget);
      expect(
        find.textContaining('Nothing was deleted'),
        findsNothing,
        reason: 'the library really was erased; only the photo files survived',
      );
      verifyNever(() => syncService.deleteCloudData(any()));
    });

    testWidgets('with no account, a wipe that deleted nothing says so', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      when(
        () => syncService.deleteLocalData(),
      ).thenThrow(Exception('disk full'));

      await pumpSettings(tester, localOnly: true);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      await tester.tap(find.text('Delete Account & Data'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete Everything'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }

      expect(
        find.textContaining('Nothing was deleted'),
        findsOneWidget,
        reason: 'true here: the wipe threw before it removed anything',
      );
      expect(find.textContaining('could not be removed'), findsNothing);
    });

    testWidgets('excludes itself and Sign Out while a delete is in flight', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // Hold the delete open the way a real one is held open — cloud deletion
      // and the account delete are seconds of network.
      final inFlight = Completer<void>();
      when(
        () => syncService.deleteCloudData(any()),
      ).thenAnswer((_) => inFlight.future);
      when(() => syncService.getLocalDataOwner()).thenAnswer((_) async => null);

      await pumpSettings(tester);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      await tester.tap(find.text('Delete Account & Data'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete Everything'));
      // Not pumpAndSettle: the sync tile spins for the length of the delete,
      // so the tree never goes quiet. Pump past the dialog's dismissal instead.
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(find.text('Delete Everything'), findsNothing);

      // A second tap must not reach a second confirmation. That call would
      // return early on the in-flight delete, but its `finally` clears the
      // in-flight flag and re-enables Sign Out.
      await tester.tap(find.text('Delete Account & Data'), warnIfMissed: false);
      await tester.pump();
      expect(find.text('Delete Everything'), findsNothing);

      // Sign Out has to stay inert: it ends the Firebase session, and a
      // session ended before the in-flight delete reaches the account
      // deletion leaves the cloud data gone and the account itself alive.
      await tester.tap(find.text('Sign Out'), warnIfMissed: false);
      await tester.pump();
      expect(find.text('Sign Out & Erase'), findsNothing);
    });
  });

  group('provider tiles', () {
    testWidgets('the only linked provider cannot be disconnected', (
      tester,
    ) async {
      await pumpSettings(tester, linkedProviders: const {'google.com'});

      final googleTile = tester.widget<ListTile>(
        find.ancestor(of: find.text('Google'), matching: find.byType(ListTile)),
      );
      expect(googleTile.onTap, isNull);
      expect(
        find.text('Your only sign-in method — connect another first'),
        findsOneWidget,
      );
    });

    testWidgets('a second linked provider re-enables disconnecting', (
      tester,
    ) async {
      await pumpSettings(
        tester,
        linkedProviders: const {'google.com', 'apple.com'},
      );

      final googleTile = tester.widget<ListTile>(
        find.ancestor(of: find.text('Google'), matching: find.byType(ListTile)),
      );
      expect(googleTile.onTap, isNotNull);
      expect(googleTile.subtitle, isNull);
    });
  });
}
