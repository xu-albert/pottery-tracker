import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fake_async/fake_async.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pottery_tracker/database/database.dart';
import 'package:pottery_tracker/providers/auth_provider.dart';
import 'package:pottery_tracker/providers/database_provider.dart';
import 'package:pottery_tracker/providers/orphan_photo_sweeper_provider.dart';
import 'package:pottery_tracker/providers/photo_encryption_provider.dart';
import 'package:pottery_tracker/providers/photo_paths_provider.dart';
import 'package:pottery_tracker/providers/sync_provider.dart';
import 'package:pottery_tracker/providers/telemetry_provider.dart';
import 'package:pottery_tracker/services/orphan_photo_sweeper.dart';
import 'package:pottery_tracker/services/photo_encryption_service.dart';
import 'package:pottery_tracker/services/photo_health_service.dart';
import 'package:pottery_tracker/services/photo_paths.dart';
import 'package:pottery_tracker/services/sync_queue.dart';
import 'package:pottery_tracker/services/sync_service.dart';
import 'package:pottery_tracker/services/telemetry_service.dart';

// ── Mocks ──────────────────────────────────────────────

class MockSyncService extends Mock implements SyncService {}

class MockSyncQueue extends Mock implements SyncQueue {}

// ── Helpers ────────────────────────────────────────────

const _signedIn = AuthState(
  status: AuthStatus.authenticated,
  uid: 'user-1',
  displayName: 'Test User',
);

const _signedOut = AuthState(status: AuthStatus.unauthenticated);

/// Creates a [SyncNotifier] wired to the given auth state, with mock
/// SyncService and SyncQueue. Returns the notifier and the container so
/// callers can read state and manipulate the auth provider.
({
  SyncNotifier notifier,
  ProviderContainer container,
  MockSyncService syncService,
  MockSyncQueue queue,
})
_setup({
  AuthState auth = _signedOut,
  SyncClock? clock,
  Future<void> Function()? deleteAuthAccount,
  TelemetryService? telemetry,
}) {
  final syncService = MockSyncService();
  final queue = MockSyncQueue();

  // Default stubs so any test can call syncNow without wiring every method.
  when(() => queue.pendingCount).thenAnswer((_) async => 0);
  when(() => queue.getAll()).thenAnswer((_) async => []);
  when(() => queue.clear()).thenAnswer((_) async {});
  when(() => queue.enqueueMissing(any())).thenAnswer((_) async {});
  when(() => queue.acknowledgeAll(any())).thenAnswer((_) async {});
  // Nothing edits an entity mid-push in these tests, so every entry keeps the
  // revision the drain captured. The concurrent-edit case is pinned against a
  // real queue in sync_queue_durability_test.dart.
  when(() => queue.revisionOf(any())).thenReturn(0);

  when(() => syncService.getLastPulledAt(any())).thenAnswer((_) async => null);
  when(
    () => syncService.checkServerReachability(any()),
  ).thenAnswer((_) async {});
  when(() => syncService.fullUploadEntries(any())).thenAnswer((_) async => []);
  when(() => syncService.pullAll(any())).thenAnswer((_) async => {});
  when(() => syncService.pullChangedSince(any())).thenAnswer((_) async {});
  when(() => syncService.deleteCloudData(any())).thenAnswer((_) async {});
  when(() => syncService.deleteLocalData()).thenAnswer((_) async {});
  // Unowned by default: the device belongs to whoever signs in first.
  when(
    () => syncService.pendingPhotoUploadIds(),
  ).thenAnswer((_) async => <String>{});
  when(() => syncService.getLocalDataOwner()).thenAnswer((_) async => null);
  when(() => syncService.setLocalDataOwner(any())).thenAnswer((_) async {});
  // The refusal marker is device-ownership state like the stamp above: the
  // notifier reads it on every claim, so a mock has to answer for it.
  when(() => syncService.getDeviceContested()).thenAnswer((_) async => false);

  // Push / delete stubs
  when(() => syncService.pushPiece(any(), any())).thenAnswer((_) async {});
  when(() => syncService.pushPhoto(any(), any())).thenAnswer((_) async {});
  when(
    () => syncService.uploadPhotoFile(any(), any()),
  ).thenAnswer((_) async {});
  when(() => syncService.pushClay(any(), any())).thenAnswer((_) async {});
  when(() => syncService.pushGlaze(any(), any())).thenAnswer((_) async {});
  when(() => syncService.pushTag(any(), any())).thenAnswer((_) async {});
  when(
    () => syncService.pushPieceGlazes(any(), any()),
  ).thenAnswer((_) async {});
  when(() => syncService.pushPieceTags(any(), any())).thenAnswer((_) async {});
  when(
    () => syncService.pushPieceDeletion(any(), any()),
  ).thenAnswer((_) async {});
  when(
    () => syncService.pushDeletion(any(), any(), any()),
  ).thenAnswer((_) async {});
  when(
    () => syncService.pushPhotoDeletion(
      any(),
      any(),
      pieceId: any(named: 'pieceId'),
    ),
  ).thenAnswer((_) async {});

  final container = ProviderContainer(
    overrides: [
      authProvider.overrideWith((_) => AuthNotifier.withState(auth)),
      syncQueueProvider.overrideWithValue(queue),
      syncServiceProvider.overrideWithValue(syncService),
      if (telemetry != null)
        telemetryServiceProvider.overrideWithValue(telemetry),
      if (clock != null || deleteAuthAccount != null || telemetry != null)
        syncStateProvider.overrideWith(
          (ref) => SyncNotifier(
            ref,
            queue,
            syncService,
            clock: clock,
            deleteAuthAccount: deleteAuthAccount,
            telemetry: telemetry,
          ),
        ),
    ],
  );

  // Reading syncStateProvider triggers the SyncNotifier constructor.
  final notifier = container.read(syncStateProvider.notifier);

  return (
    notifier: notifier,
    container: container,
    syncService: syncService,
    queue: queue,
  );
}

void main() {
  group('SyncState.copyWith', () {
    const failed = SyncState(
      status: SyncStatus.error,
      errorMessage: 'stale failure',
    );

    test(
      'copyWith clears an omitted reason; a caller can replace it explicitly',
      () {
        expect(
          failed.copyWith(pendingCount: 3).errorMessage,
          isNull,
          reason: 'callers must opt in when a count update keeps a reason',
        );
        expect(failed.copyWith(errorMessage: 'boom').errorMessage, 'boom');
        for (final status in [
          SyncStatus.syncing,
          SyncStatus.idle,
          SyncStatus.disabled,
          SyncStatus.blocked,
        ]) {
          expect(failed.copyWith(status: status).errorMessage, isNull);
        }
        expect(failed.copyWith(status: SyncStatus.error).errorMessage, isNull);
      },
    );

    test('carries the fields it was not asked to change', () {
      final next = failed.copyWith(status: SyncStatus.idle);
      expect(next.status, SyncStatus.idle);
      expect(next.pendingCount, failed.pendingCount);
    });
  });

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerFallbackValue(
      const SyncQueueEntry(operation: SyncOperation.pushPiece, entityId: ''),
    );
  });

  // A pending-wipe flag now blocks every push, so it must not leak from one
  // test into the next.
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('SyncNotifier auth state transitions', () {
    test('status is disabled when user is signed out', () {
      final s = _setup(auth: _signedOut);
      addTearDown(s.container.dispose);

      expect(s.container.read(syncStateProvider).status, SyncStatus.disabled);
    });

    test('status becomes idle when user signs in', () async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);

      // _onAuthChanged is async — let microtasks settle
      await Future<void>.delayed(Duration.zero);

      expect(s.container.read(syncStateProvider).status, SyncStatus.idle);
    });

    test('status goes back to disabled when user signs out', () async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);
      await Future<void>.delayed(Duration.zero);

      // Sign out
      s.container.read(authProvider.notifier).state = _signedOut;
      await Future<void>.delayed(Duration.zero);

      expect(s.container.read(syncStateProvider).status, SyncStatus.disabled);
    });
  });

  group('syncNow', () {
    test('sets status to disabled and returns when not signed in', () async {
      final s = _setup(auth: _signedOut);
      addTearDown(s.container.dispose);

      await s.notifier.syncNow();

      expect(s.container.read(syncStateProvider).status, SyncStatus.disabled);
      verifyNever(() => s.syncService.fullUploadEntries(any()));
      verifyNever(() => s.syncService.pullAll(any()));
    });

    test(
      'first sync: pulls in full, then stages a full upload, when no watermark '
      'exists',
      () async {
        final s = _setup(auth: _signedIn);
        addTearDown(s.container.dispose);
        await Future<void>.delayed(Duration.zero);

        when(
          () => s.syncService.getLastPulledAt('user-1'),
        ).thenAnswer((_) async => null);

        await s.notifier.syncNow();

        verifyInOrder([
          () => s.syncService.checkServerReachability('user-1'),
          () => s.syncService.pullAll('user-1'),
          () => s.syncService.fullUploadEntries('user-1'),
          () => s.queue.enqueueMissing(any()),
          () => s.syncService.pullChangedSince('user-1'),
        ]);

        final state = s.container.read(syncStateProvider);
        expect(state.status, SyncStatus.idle);
        expect(state.pendingCount, 0);
        expect(state.lastSyncedAt, isNotNull);
      },
    );

    test('incremental sync: processes queue then pullChangedSince', () async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);
      await Future<void>.delayed(Duration.zero);

      // The constructor's first sync staged one full snapshot.
      verify(() => s.syncService.fullUploadEntries('user-1')).called(1);
      clearInteractions(s.syncService);
      when(
        () => s.syncService.getLastPulledAt('user-1'),
      ).thenAnswer((_) async => DateTime(2025, 1, 1));

      await s.notifier.syncNow();

      verify(() => s.syncService.pullChangedSince('user-1')).called(1);
      // This incremental sync neither pulls in full nor stages another one.
      verifyNever(() => s.syncService.pullAll(any()));
      verifyNever(() => s.syncService.fullUploadEntries(any()));
    });

    test('does not advance lastSyncedAt when the upload half fails', () async {
      final clock = _StubSyncClock();
      final s = _setup(auth: _signedIn, clock: clock);
      addTearDown(s.container.dispose);
      await _settle();

      final previous = s.container.read(syncStateProvider).lastSyncedAt;
      final entry = const SyncQueueEntry(
        operation: SyncOperation.pushPiece,
        entityId: 'piece-1',
      );
      when(
        () => s.syncService.getLastPulledAt('user-1'),
      ).thenAnswer((_) async => DateTime(2025, 1, 1));
      when(() => s.queue.getAll()).thenAnswer((_) async => [entry]);
      when(() => s.queue.pendingCount).thenAnswer((_) async => 1);
      when(
        () => s.syncService.pushPiece('user-1', 'piece-1'),
      ).thenThrow(Exception('upload unavailable'));

      clock.instant = clock.instant.add(const Duration(minutes: 5));
      await s.notifier.syncNow();

      expect(
        s.container.read(syncStateProvider).lastSyncedAt,
        previous,
        reason: 'a successful pull cannot claim an unsuccessful upload',
      );
    });

    test('forceFullSync ignores lastPulledAt and pulls in full before it '
        'stages the snapshot', () async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);
      await Future<void>.delayed(Duration.zero);
      clearInteractions(s.syncService);

      // Even though lastPulledAt would return a date, forceFullSync skips it
      when(
        () => s.syncService.getLastPulledAt('user-1'),
      ).thenAnswer((_) async => DateTime(2025, 1, 1));

      await s.notifier.syncNow(forceFullSync: true);

      // The snapshot is read only once the full pull has brought this
      // device's rows up to date; the pull after its pushes is incremental.
      verifyInOrder([
        () => s.syncService.pullAll('user-1'),
        () => s.syncService.fullUploadEntries('user-1'),
        () => s.syncService.pullChangedSince('user-1'),
      ]);
    });

    test(
      'full sync sends and acknowledges the captured queue revision',
      () async {
        final s = _setup(auth: _signedIn);
        addTearDown(s.container.dispose);
        await Future<void>.delayed(Duration.zero);
        clearInteractions(s.syncService);
        clearInteractions(s.queue);

        const entry = SyncQueueEntry(
          operation: SyncOperation.pushPiece,
          entityId: 'p1',
        );
        final queued = <SyncQueueEntry>[entry];
        when(() => s.queue.getAll()).thenAnswer((_) async => [...queued]);
        when(() => s.queue.acknowledgeAll({entry: 7})).thenAnswer((_) async {
          queued.remove(entry);
        });
        when(() => s.queue.revisionOf(entry)).thenReturn(7);
        await s.notifier.syncNow();

        verifyInOrder([
          () => s.syncService.checkServerReachability('user-1'),
          () => s.syncService.fullUploadEntries('user-1'),
          () => s.queue.getAll(),
          () => s.queue.revisionOf(entry),
          () => s.syncService.pushPiece('user-1', 'p1'),
          () => s.queue.acknowledgeAll({entry: 7}),
        ]);
        verifyNever(() => s.queue.clear());
      },
    );

    test('full sync pulls in full first, and sends a queued deletion before '
        'its closing pull', () async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);
      await Future<void>.delayed(Duration.zero);
      clearInteractions(s.syncService);
      clearInteractions(s.queue);

      const entry = SyncQueueEntry(
        operation: SyncOperation.deletePiece,
        entityId: 'gone',
      );
      final queued = <SyncQueueEntry>[entry];
      when(() => s.queue.getAll()).thenAnswer((_) async => [...queued]);
      when(() => s.queue.acknowledgeAll({entry: 0})).thenAnswer((_) async {
        queued.remove(entry);
      });
      await s.notifier.syncNow();

      verifyInOrder([
        () => s.syncService.checkServerReachability('user-1'),
        () => s.syncService.pullAll('user-1'),
        () => s.syncService.fullUploadEntries('user-1'),
        () => s.syncService.pushPieceDeletion('user-1', 'gone'),
        () => s.queue.acknowledgeAll({entry: 0}),
        () => s.syncService.pullChangedSince('user-1'),
      ]);
    });

    test('sets error state when sync fails', () async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);
      await Future<void>.delayed(Duration.zero);

      when(
        () => s.syncService.checkServerReachability(any()),
      ).thenThrow(Exception('network down'));

      await s.notifier.syncNow();

      final state = s.container.read(syncStateProvider);
      expect(state.status, SyncStatus.error);
      expect(state.errorMessage, contains('network down'));
    });

    test('a retry replaces or clears the reason', () async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);
      await _settle();
      when(
        () => s.syncService.pullAll(any()),
      ).thenThrow(Exception('first failure'));
      await s.notifier.syncNow();
      expect(
        s.container.read(syncStateProvider).errorMessage,
        contains('first failure'),
      );
      when(
        () => s.syncService.pullAll(any()),
      ).thenThrow(Exception('second failure'));
      await s.notifier.syncNow();
      expect(
        s.container.read(syncStateProvider).errorMessage,
        contains('second failure'),
      );
      when(() => s.syncService.pullAll(any())).thenAnswer((_) async => {});
      await s.notifier.syncNow();
      await _settle();
      expect(s.container.read(syncStateProvider).errorMessage, isNull);
    });

    test('a sync that stands down is replayed, not dropped', () async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);
      await Future<void>.delayed(Duration.zero);

      // Track calls AFTER the constructor's auto-sync has completed
      var callCount = 0;
      var running = 0;
      var everOverlapped = false;
      when(() => s.syncService.pullAll(any())).thenAnswer((_) async {
        callCount++;
        running++;
        if (running > 1) everOverlapped = true;
        await Future.delayed(const Duration(milliseconds: 50));
        running--;
        return {};
      });

      // Fire two syncs concurrently
      final first = s.notifier.syncNow();
      final second = s.notifier.syncNow();
      await Future.wait([first, second]);

      expect(everOverlapped, isFalse, reason: 'syncs must not run together');
      expect(
        callCount,
        2,
        reason:
            'the second stood down for the first, but the debt is owed and '
            'replayed afterwards — dropping it silently loses the pull',
      );
    });
  });

  group('_processQueueInternal retry logic', () {
    test(
      'retries up to 3 times on failure, then keeps entry in queue',
      () async {
        final s = _setup(auth: _signedIn, clock: _StubSyncClock());
        addTearDown(s.container.dispose);
        await _settle();

        final entry = SyncQueueEntry(
          operation: SyncOperation.pushPiece,
          entityId: 'piece-1',
        );
        when(() => s.queue.getAll()).thenAnswer((_) async => [entry]);

        // Set up lastPulledAt so it goes through incremental path
        when(
          () => s.syncService.getLastPulledAt('user-1'),
        ).thenAnswer((_) async => DateTime(2025, 1, 1));

        // Fail all 3 attempts
        var callCount = 0;
        when(() => s.syncService.pushPiece('user-1', 'piece-1')).thenAnswer((
          _,
        ) {
          callCount++;
          throw Exception('fail attempt $callCount');
        });

        await s.notifier.syncNow();

        expect(callCount, 3);
        // Entry should NOT have been removed since all retries failed
        verifyNever(() => s.queue.acknowledgeAll(any(that: contains(entry))));
      },
    );

    test('succeeds on second attempt and removes entry', () async {
      final s = _setup(auth: _signedIn, clock: _StubSyncClock());
      addTearDown(s.container.dispose);
      await _settle();

      final entry = SyncQueueEntry(
        operation: SyncOperation.pushPiece,
        entityId: 'piece-1',
      );
      when(() => s.queue.getAll()).thenAnswer((_) async => [entry]);
      when(
        () => s.syncService.getLastPulledAt('user-1'),
      ).thenAnswer((_) async => DateTime(2025, 1, 1));

      var callCount = 0;
      when(() => s.syncService.pushPiece('user-1', 'piece-1')).thenAnswer((_) {
        callCount++;
        if (callCount == 1) throw Exception('transient');
        return Future.value();
      });

      await s.notifier.syncNow();

      expect(callCount, 2);
      verify(() => s.queue.acknowledgeAll({entry: 0})).called(1);
    });

    test('pushPhotoFile is best-effort: no retry, always removed', () async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);
      await Future<void>.delayed(Duration.zero);

      final entry = SyncQueueEntry(
        operation: SyncOperation.pushPhotoFile,
        entityId: 'photo-1',
      );
      when(() => s.queue.getAll()).thenAnswer((_) async => [entry]);
      when(
        () => s.syncService.getLastPulledAt('user-1'),
      ).thenAnswer((_) async => DateTime(2025, 1, 1));

      when(
        () => s.syncService.uploadPhotoFile('user-1', 'photo-1'),
      ).thenThrow(Exception('storage unavailable'));

      await s.notifier.syncNow();

      // Only 1 attempt (no retry for best-effort)
      verify(
        () => s.syncService.uploadPhotoFile('user-1', 'photo-1'),
      ).called(1);
      // Still removed from queue despite failure
      verify(() => s.queue.acknowledgeAll({entry: 0})).called(1);
    });
  });

  group('offline-aware dispatch', () {
    test('offline reachability fails before any queued write starts', () async {
      final s = _setup(auth: _signedIn, clock: _StubSyncClock());
      addTearDown(s.container.dispose);
      await _settle();
      clearInteractions(s.syncService);

      const entry = SyncQueueEntry(
        operation: SyncOperation.pushPiece,
        entityId: 'piece-1',
      );
      when(() => s.queue.getAll()).thenAnswer((_) async => [entry]);
      when(() => s.queue.pendingCount).thenAnswer((_) async => 1);
      when(
        () => s.syncService.getLastPulledAt('user-1'),
      ).thenAnswer((_) async => DateTime.utc(2026, 9, 1));
      when(() => s.syncService.checkServerReachability('user-1')).thenThrow(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
      );

      await s.notifier.syncNow();

      final state = s.container.read(syncStateProvider);
      expect(state.status, SyncStatus.error);
      expect(state.errorMessage, SyncState.unavailableErrorCode);
      expect(state.pendingCount, 1);
      verifyNever(() => s.syncService.pushPiece(any(), any()));
      verifyNever(() => s.syncService.pullChangedSince(any()));
    });

    test(
      'slow online acknowledgement leaves a truthful non-spinning state',
      () async {
        final s = _setup(auth: _signedIn);
        addTearDown(s.container.dispose);
        await _settle();
        clearInteractions(s.syncService);

        const entry = SyncQueueEntry(
          operation: SyncOperation.pushPiece,
          entityId: 'piece-1',
        );
        final entries = <SyncQueueEntry>[entry];
        _persistInto(s.queue, entries);
        when(
          () => s.syncService.getLastPulledAt('user-1'),
        ).thenAnswer((_) async => DateTime.utc(2026, 9, 1));
        final entered = Completer<void>();
        final release = Completer<void>();
        when(() => s.syncService.pushPiece('user-1', 'piece-1')).thenAnswer((
          _,
        ) async {
          entered.complete();
          await release.future;
        });
        s.notifier.scheduleProcessQueue();
        await _settle();

        final first = s.notifier.syncNow();
        await entered.future;
        await _settle();

        final waiting = s.container.read(syncStateProvider);
        expect(waiting.status, SyncStatus.idle);
        expect(waiting.pendingCount, 1);

        // A second tap attaches to the write already in the air instead of
        // sending it again, and pulls nothing until it is acknowledged.
        final second = s.notifier.syncNow();
        await _settle();
        expect(s.container.read(syncStateProvider).status, SyncStatus.idle);
        verify(() => s.syncService.pushPiece('user-1', 'piece-1')).called(1);
        verifyNever(() => s.syncService.pullChangedSince(any()));

        release.complete();
        await Future.wait([first, second]);
        expect(entries, isEmpty);
        verifyNever(() => s.syncService.pushPiece('user-1', 'piece-1'));
        expect(s.container.read(syncStateProvider).lastSyncedAt, isNotNull);
      },
    );

    test(
      'a flapping connection retries only after a fresh reachability pass',
      () async {
        final s = _setup(auth: _signedIn, clock: _StubSyncClock());
        addTearDown(s.container.dispose);
        await _settle();
        clearInteractions(s.syncService);

        const entry = SyncQueueEntry(
          operation: SyncOperation.pushTag,
          entityId: 'tag-1',
        );
        final entries = <SyncQueueEntry>[entry];
        _persistInto(s.queue, entries);
        when(
          () => s.syncService.getLastPulledAt('user-1'),
        ).thenAnswer((_) async => DateTime.utc(2026, 9, 1));
        var reachabilityCalls = 0;
        when(() => s.syncService.checkServerReachability('user-1')).thenAnswer((
          _,
        ) async {
          reachabilityCalls++;
          if (reachabilityCalls == 1) {
            throw FirebaseException(
              plugin: 'cloud_firestore',
              code: 'unavailable',
            );
          }
        });

        await s.notifier.syncNow();
        verifyNever(() => s.syncService.pushTag(any(), any()));
        expect(entries, [entry]);

        await s.notifier.syncNow();
        expect(reachabilityCalls, 2);
        verify(() => s.syncService.pushTag('user-1', 'tag-1')).called(1);
        expect(entries, isEmpty);
      },
    );

    test('a slow deletion does not block an unrelated entity lane', () async {
      final s = _setup(auth: _signedIn, clock: _StubSyncClock());
      addTearDown(s.container.dispose);
      await _settle();

      const deletion = SyncQueueEntry(
        operation: SyncOperation.deletePiece,
        entityId: 'piece-a',
      );
      const update = SyncQueueEntry(
        operation: SyncOperation.pushPiece,
        entityId: 'piece-b',
      );
      final entries = <SyncQueueEntry>[deletion, update];
      _persistInto(s.queue, entries);
      when(
        () => s.syncService.getLastPulledAt('user-1'),
      ).thenAnswer((_) async => DateTime.utc(2026, 9, 1));
      final deletionEntered = Completer<void>();
      final releaseDeletion = Completer<void>();
      final updateEntered = Completer<void>();
      when(
        () => s.syncService.pushPieceDeletion('user-1', 'piece-a'),
      ).thenAnswer((_) async {
        deletionEntered.complete();
        await releaseDeletion.future;
      });
      when(
        () => s.syncService.pushPiece('user-1', 'piece-b'),
      ).thenAnswer((_) async => updateEntered.complete());

      final sync = s.notifier.syncNow();
      await deletionEntered.future;
      await updateEntered.future;
      expect(s.container.read(syncStateProvider).status, SyncStatus.idle);

      releaseDeletion.complete();
      await sync;
      expect(entries, isEmpty);
    });

    test(
      'full sync stages its snapshot without overlapping a held junction',
      () async {
        final s = _setup(auth: _signedIn, clock: _StubSyncClock());
        addTearDown(s.container.dispose);
        await _settle();
        clearInteractions(s.syncService);

        const junction = SyncQueueEntry(
          operation: SyncOperation.pushPieceGlazes,
          entityId: 'piece-1',
        );
        final entries = <SyncQueueEntry>[];
        _persistInto(s.queue, entries);
        when(
          () => s.syncService.fullUploadEntries('user-1'),
        ).thenAnswer((_) async => [junction]);
        DateTime? pulledAt;
        when(
          () => s.syncService.getLastPulledAt('user-1'),
        ).thenAnswer((_) async => pulledAt);
        when(() => s.syncService.pullChangedSince('user-1')).thenAnswer((
          _,
        ) async {
          pulledAt = DateTime.utc(2026, 9, 1);
        });
        final entered = Completer<void>();
        final release = Completer<void>();
        var running = 0;
        var maxRunning = 0;
        when(
          () => s.syncService.pushPieceGlazes('user-1', 'piece-1'),
        ).thenAnswer((_) async {
          running++;
          if (running > maxRunning) maxRunning = running;
          if (!entered.isCompleted) entered.complete();
          await release.future;
          running--;
        });

        final first = s.notifier.syncNow(forceFullSync: true);
        await entered.future;
        await _settle();
        expect(s.container.read(syncStateProvider).status, SyncStatus.idle);
        expect(s.container.read(syncStateProvider).pendingCount, 1);

        final second = s.notifier.syncNow(forceFullSync: true);
        await _settle();
        verify(
          () => s.syncService.pushPieceGlazes('user-1', 'piece-1'),
        ).called(1);
        verify(() => s.syncService.fullUploadEntries('user-1')).called(1);
        // Only the first sync's pull before its snapshot: the second neither
        // pulls nor stages again while that snapshot is undelivered.
        verify(() => s.syncService.pullAll('user-1')).called(1);
        release.complete();
        await Future.wait([first, second]);
        expect(maxRunning, 1);
        expect(entries, isEmpty);
        verifyNever(() => s.syncService.pushPieceGlazes('user-1', 'piece-1'));
        verifyNever(() => s.syncService.fullUploadEntries(any()));
      },
    );

    test('overlapping drains share one live push per entry revision', () async {
      final s = _setup(auth: _signedIn, clock: _StubSyncClock());
      addTearDown(s.container.dispose);
      await _settle();
      clearInteractions(s.syncService);

      const entry = SyncQueueEntry(
        operation: SyncOperation.pushPiece,
        entityId: 'piece-1',
      );
      final entries = <SyncQueueEntry>[entry];
      final revisions = {entry: 1};
      _persistInto(s.queue, entries, revisions: revisions);
      when(
        () => s.syncService.getLastPulledAt('user-1'),
      ).thenAnswer((_) async => DateTime.utc(2026, 9, 1));
      final releases = <Completer<void>>[];
      var running = 0;
      var maxRunning = 0;
      when(() => s.syncService.pushPiece('user-1', 'piece-1')).thenAnswer((
        _,
      ) async {
        running++;
        if (running > maxRunning) maxRunning = running;
        final release = Completer<void>();
        releases.add(release);
        await release.future;
        running--;
      });

      // The debounced drain sends revision 1 and holds it.
      s.notifier.scheduleProcessQueue();
      await _settle();
      expect(releases, hasLength(1));

      // A tap overlapping that drain reaches the same revision: it attaches.
      final tap = s.notifier.syncNow();
      await _settle();
      expect(releases, hasLength(1));

      // An edit revises the entry. Its drain waits behind the live write
      // rather than sending a second one alongside it.
      revisions[entry] = 2;
      s.notifier.scheduleProcessQueue();
      await _settle();
      expect(releases, hasLength(1));
      expect(entries, [entry]);

      releases.single.complete();
      await _settle();
      expect(releases, hasLength(2));
      expect(entries, [
        entry,
      ], reason: 'the first acknowledgement cannot retire revision 2');
      verifyNever(() => s.syncService.pullChangedSince(any()));

      releases.last.complete();
      await tap;
      expect(maxRunning, 1);
      expect(entries, isEmpty);
      verify(() => s.syncService.pushPiece('user-1', 'piece-1')).called(2);
      verify(() => s.syncService.pullChangedSince('user-1')).called(1);
    });
  });

  group('the debounced drain reports its own outcome', () {
    /// The entry every test in this group leaves in the queue: one edited
    /// piece, the shape the 500ms debounce was built for.
    const entry = SyncQueueEntry(
      operation: SyncOperation.pushPiece,
      entityId: 'piece-1',
    );

    /// Wires the queue to hold [entry] with [pending] entries outstanding.
    void queueHolds(MockSyncQueue queue, {required int pending}) {
      when(() => queue.getAll()).thenAnswer((_) async => [entry]);
      when(() => queue.pendingCount).thenAnswer((_) async => pending);
      when(() => queue.acknowledgeAll({entry: 0})).thenAnswer((_) async {
        when(() => queue.getAll()).thenAnswer((_) async => []);
      });
    }

    test('a recovered drain returns idle without moving Last synced', () async {
      final clock = _StubSyncClock();
      final s = _setup(auth: _signedIn, clock: clock);
      addTearDown(s.container.dispose);
      await _settle();

      // Latch the error the way the app actually does. `syncNow`'s catch
      // is the only writer of the error the sync tile shows: a drain
      // reaches its own catch only if the queue store itself fails, and
      // `SyncQueue.pendingCount` reads `getAll()` too, so a store that
      // broke would take the catch body down with it and never set the
      // error at all.
      when(
        () => s.syncService.getLastPulledAt('user-1'),
      ).thenAnswer((_) async => DateTime.utc(2026, 9, 1));
      when(
        () => s.syncService.pullChangedSince(any()),
      ).thenThrow(Exception('network unreachable'));

      await s.notifier.syncNow();
      await _settle();

      var state = s.container.read(syncStateProvider);
      expect(state.status, SyncStatus.error);
      expect(state.errorMessage, contains('network unreachable'));
      final failedAt = state.lastSyncedAt;

      // The network comes back and the user edits. This drain pushes
      // everything, so it — not the status the failed run latched — is what
      // the tile is entitled to read.
      queueHolds(s.queue, pending: 1);
      when(() => s.queue.pendingCount).thenAnswer((_) async => 0);
      clock.instant = clock.instant.add(const Duration(minutes: 5));

      s.notifier.scheduleProcessQueue();
      await _settle();

      state = s.container.read(syncStateProvider);
      expect(
        state.status,
        SyncStatus.idle,
        reason:
            'everything queued reached the cloud, so reading the latched '
            'error here leaves Settings saying "Sync error" about a run '
            'that is over',
      );
      expect(
        state.errorMessage,
        isNull,
        reason: 'the message captions a failure that no longer stands',
      );
      expect(state.pendingCount, 0);
      expect(
        state.lastSyncedAt,
        failedAt,
        reason: 'a push-only drain has not completed the authoritative pull',
      );
      verify(() => s.queue.acknowledgeAll({entry: 0})).called(1);
    });

    test('a new drain failure replaces the previous pull reason', () async {
      final s = _setup(auth: _signedIn, clock: _StubSyncClock());
      addTearDown(s.container.dispose);
      await _settle();
      when(
        () => s.syncService.pullAll(any()),
      ).thenThrow(Exception('previous pull failure'));
      await s.notifier.syncNow();
      expect(
        s.container.read(syncStateProvider).errorMessage,
        contains('previous pull failure'),
      );
      queueHolds(s.queue, pending: 1);
      when(
        () => s.syncService.pushPiece(any(), any()),
      ).thenThrow(Exception('current push failure'));
      s.notifier.scheduleProcessQueue();
      await _settle();
      expect(s.container.read(syncStateProvider).status, SyncStatus.error);
      expect(
        s.container.read(syncStateProvider).errorMessage,
        contains('current push failure'),
      );
    });

    test('a drain that is still failing claims no backup', () async {
      final clock = _StubSyncClock();
      final s = _setup(auth: _signedIn, clock: clock);
      addTearDown(s.container.dispose);
      await _settle();

      final backedUpAt = s.container.read(syncStateProvider).lastSyncedAt;

      // Offline: the push fails every attempt, so the drain exhausts its
      // three retries and the entry stays queued.
      queueHolds(s.queue, pending: 1);
      when(
        () => s.syncService.pushPiece('user-1', 'piece-1'),
      ).thenThrow(Exception('network unreachable'));
      clock.instant = clock.instant.add(const Duration(minutes: 5));

      s.notifier.scheduleProcessQueue();
      await _settle();

      final state = s.container.read(syncStateProvider);
      expect(state.status, SyncStatus.error);
      expect(
        state.pendingCount,
        1,
        reason: 'the pending count is what tells the user the edit is unsent',
      );
      expect(
        state.lastSyncedAt,
        backedUpAt,
        reason: 'nothing was backed up, so the timestamp may not move',
      );
      verifyNever(() => s.queue.acknowledgeAll(any(that: contains(entry))));
    });

    test(
      "a failure in a drain that overlapped the sync is the sync's too",
      () async {
        final clock = _StubSyncClock();
        final s = _setup(auth: _signedIn, clock: clock);
        addTearDown(s.container.dispose);
        await _settle();
        final lastSynced = s.container.read(syncStateProvider).lastSyncedAt;
        expect(lastSynced, isNotNull);

        const captured = SyncQueueEntry(
          operation: SyncOperation.pushPiece,
          entityId: 'piece-1',
        );
        const later = SyncQueueEntry(
          operation: SyncOperation.pushTag,
          entityId: 'tag-1',
        );
        final entries = <SyncQueueEntry>[captured];
        _persistInto(s.queue, entries);
        when(
          () => s.syncService.getLastPulledAt('user-1'),
        ).thenAnswer((_) async => DateTime.utc(2026, 9, 1));
        final entered = Completer<void>();
        final release = Completer<void>();
        when(() => s.syncService.pushPiece('user-1', 'piece-1')).thenAnswer((
          _,
        ) async {
          entered.complete();
          await release.future;
        });
        when(
          () => s.syncService.pushTag('user-1', 'tag-1'),
        ).thenThrow(Exception('tag push failed'));
        clock.instant = clock.instant.add(const Duration(minutes: 5));

        final sync = s.notifier.syncNow();
        await entered.future;

        // An edit made while the sync's own push is in the air drains on its
        // own, and its push keeps failing.
        entries.add(later);
        s.notifier.scheduleProcessQueue();
        await _settle();
        release.complete();
        await sync;

        final state = s.container.read(syncStateProvider);
        expect(state.status, SyncStatus.error);
        expect(
          state.errorMessage,
          contains('tag push failed'),
          reason:
              'the sync must not erase the reason the overlapping drain gave',
        );
        expect(
          state.lastSyncedAt,
          lastSynced,
          reason: 'the tag edit never reached the cloud',
        );
        expect(entries, [later]);
      },
    );

    test('a best-effort photo file failure is not a drain failure', () async {
      final clock = _StubSyncClock();
      final s = _setup(auth: _signedIn, clock: clock);
      addTearDown(s.container.dispose);
      await _settle();

      const photo = SyncQueueEntry(
        operation: SyncOperation.pushPhotoFile,
        entityId: 'photo-1',
      );
      when(() => s.queue.getAll()).thenAnswer((_) async => [photo]);
      when(() => s.queue.pendingCount).thenAnswer((_) async => 0);
      when(
        () => s.syncService.uploadPhotoFile('user-1', 'photo-1'),
      ).thenThrow(Exception('storage unavailable'));
      final lastSynced = s.container.read(syncStateProvider).lastSyncedAt;
      clock.instant = clock.instant.add(const Duration(minutes: 5));

      s.notifier.scheduleProcessQueue();
      await _settle();

      final state = s.container.read(syncStateProvider);
      expect(
        state.status,
        SyncStatus.idle,
        reason:
            'photo files are best-effort and the next sync retries them from '
            'their local rows, so one must not raise a sync error',
      );
      expect(state.lastSyncedAt, lastSynced);
    });
  });

  group('_processEntry dispatches correctly', () {
    Future<void> testDispatch({
      required SyncOperation operation,
      required String entityId,
      String? extraData,
      String? pieceId,
      required void Function(MockSyncService) verifyCall,
    }) async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);
      await Future<void>.delayed(Duration.zero);

      final entry = SyncQueueEntry(
        operation: operation,
        entityId: entityId,
        extraData: extraData,
        pieceId: pieceId,
      );
      when(() => s.queue.getAll()).thenAnswer((_) async => [entry]);
      when(
        () => s.syncService.getLastPulledAt('user-1'),
      ).thenAnswer((_) async => DateTime(2025, 1, 1));

      await s.notifier.syncNow();

      verifyCall(s.syncService);
    }

    test('pushPiece', () async {
      await testDispatch(
        operation: SyncOperation.pushPiece,
        entityId: 'p1',
        verifyCall: (svc) =>
            verify(() => svc.pushPiece('user-1', 'p1')).called(1),
      );
    });

    test('pushPhoto', () async {
      await testDispatch(
        operation: SyncOperation.pushPhoto,
        entityId: 'ph1',
        verifyCall: (svc) =>
            verify(() => svc.pushPhoto('user-1', 'ph1')).called(1),
      );
    });

    test('pushPhotoFile', () async {
      await testDispatch(
        operation: SyncOperation.pushPhotoFile,
        entityId: 'ph1',
        verifyCall: (svc) =>
            verify(() => svc.uploadPhotoFile('user-1', 'ph1')).called(1),
      );
    });

    test('pushClay', () async {
      await testDispatch(
        operation: SyncOperation.pushClay,
        entityId: 'c1',
        verifyCall: (svc) =>
            verify(() => svc.pushClay('user-1', 'c1')).called(1),
      );
    });

    test('pushGlaze', () async {
      await testDispatch(
        operation: SyncOperation.pushGlaze,
        entityId: 'g1',
        verifyCall: (svc) =>
            verify(() => svc.pushGlaze('user-1', 'g1')).called(1),
      );
    });

    test('pushTag', () async {
      await testDispatch(
        operation: SyncOperation.pushTag,
        entityId: 't1',
        verifyCall: (svc) =>
            verify(() => svc.pushTag('user-1', 't1')).called(1),
      );
    });

    test('pushPieceGlazes', () async {
      await testDispatch(
        operation: SyncOperation.pushPieceGlazes,
        entityId: 'p1',
        verifyCall: (svc) =>
            verify(() => svc.pushPieceGlazes('user-1', 'p1')).called(1),
      );
    });

    test('pushPieceTags', () async {
      await testDispatch(
        operation: SyncOperation.pushPieceTags,
        entityId: 'p1',
        verifyCall: (svc) =>
            verify(() => svc.pushPieceTags('user-1', 'p1')).called(1),
      );
    });

    test('deletePiece', () async {
      await testDispatch(
        operation: SyncOperation.deletePiece,
        entityId: 'p1',
        verifyCall: (svc) =>
            verify(() => svc.pushPieceDeletion('user-1', 'p1')).called(1),
      );
    });

    test('deletePhoto deletes the Storage object its entry names', () async {
      await testDispatch(
        operation: SyncOperation.deletePhoto,
        entityId: 'ph1',
        pieceId: 'p1',
        verifyCall: (svc) => verify(
          () => svc.pushPhotoDeletion('user-1', 'ph1', pieceId: 'p1'),
        ).called(1),
      );
    });

    test('deletePhoto queued before entries named a piece still dispatches, '
        'leaving the piece to the cloud metadata', () async {
      await testDispatch(
        operation: SyncOperation.deletePhoto,
        entityId: 'ph1',
        verifyCall: (svc) => verify(
          () => svc.pushPhotoDeletion('user-1', 'ph1', pieceId: null),
        ).called(1),
      );
    });

    test('deleteMaterial uses extraData as collection name', () async {
      await testDispatch(
        operation: SyncOperation.deleteMaterial,
        entityId: 'g1',
        extraData: 'glazes',
        verifyCall: (svc) =>
            verify(() => svc.pushDeletion('user-1', 'glazes', 'g1')).called(1),
      );
    });

    test('deleteMaterial defaults to clays when extraData is null', () async {
      await testDispatch(
        operation: SyncOperation.deleteMaterial,
        entityId: 'c1',
        verifyCall: (svc) =>
            verify(() => svc.pushDeletion('user-1', 'clays', 'c1')).called(1),
      );
    });
  });

  group('scheduleProcessQueue', () {
    test('debounces and fires push after 500ms', () {
      fakeAsync((async) {
        final s = _setup(auth: _signedIn);
        addTearDown(s.container.dispose);
        async.elapse(Duration.zero); // let _onAuthChanged settle
        // The sign-in sync reads the queue itself now, so only what happens
        // from here is the debounce under test.
        clearInteractions(s.queue);

        s.notifier.scheduleProcessQueue();
        s.notifier.scheduleProcessQueue();
        s.notifier.scheduleProcessQueue();

        // Not yet — timer hasn't fired
        verifyNever(() => s.queue.getAll());

        async.elapse(const Duration(milliseconds: 500));
        async.flushMicrotasks();

        // Timer fired, _pushQueue called getAll
        verify(() => s.queue.getAll()).called(greaterThanOrEqualTo(1));
      });
    });
  });

  group('deleteAllData', () {
    test('deletes cloud and local data when signed in', () async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);
      await Future<void>.delayed(Duration.zero);

      await s.notifier.deleteAllData();

      verify(() => s.syncService.deleteCloudData('user-1')).called(1);
      verify(() => s.syncService.deleteLocalData()).called(1);
      // Only the explicit deletion may clear the whole queue.
      verify(() => s.queue.clear()).called(1);

      final state = s.container.read(syncStateProvider);
      expect(state.status, SyncStatus.disabled);
      expect(state.pendingCount, 0);
    });

    test('deletes only local data when not signed in', () async {
      final s = _setup(auth: _signedOut);
      addTearDown(s.container.dispose);

      await s.notifier.deleteAllData();

      verifyNever(() => s.syncService.deleteCloudData(any()));
      verify(() => s.syncService.deleteLocalData()).called(1);
    });

    test('a cloud delete that stops part way deletes no account and no '
        'local data, and is not reported as nothing deleted', () async {
      var accountDeletes = 0;
      final s = _setup(
        auth: _signedIn,
        deleteAuthAccount: () async => accountDeletes++,
      );
      addTearDown(s.container.dispose);
      await Future<void>.delayed(Duration.zero);
      // Cloud Storage refusing, after Firestore may already be gone.
      when(
        () => s.syncService.deleteCloudData('user-1'),
      ).thenThrow(FirebaseException(plugin: 'storage', code: 'unavailable'));

      expect(
        await s.notifier.deleteAllData(),
        DeleteAllDataResult.cloudDeleteIncomplete,
      );

      expect(accountDeletes, 0);
      verifyNever(() => s.syncService.deleteLocalData());
      verifyNever(() => s.queue.clear());
      expect(s.container.read(authProvider).isSignedIn, isTrue);
      expect(s.container.read(syncStateProvider).status, SyncStatus.error);
    });

    test('sets error state on failure', () async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);
      await Future<void>.delayed(Duration.zero);

      when(
        () => s.syncService.deleteLocalData(),
      ).thenThrow(Exception('permission denied'));

      await s.notifier.deleteAllData();

      final state = s.container.read(syncStateProvider);
      expect(state.status, SyncStatus.error);
      expect(state.errorMessage, contains('permission denied'));
    });
  });

  group('pending wipe blocks pushing', () {
    test('syncNow refuses to push while a wipe is still owed', () async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);
      await Future<void>.delayed(Duration.zero);

      // The resumed wipe keeps failing, so the flag survives every attempt.
      when(
        () => s.syncService.deleteLocalData(),
      ).thenThrow(Exception('disk error'));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(SyncNotifier.pendingWipeKey, true);
      clearInteractions(s.syncService);

      await s.notifier.syncNow(forceFullSync: true);

      verifyNever(() => s.syncService.fullUploadEntries(any()));
      expect(s.container.read(syncStateProvider).status, SyncStatus.blocked);
      expect(prefs.getBool(SyncNotifier.pendingWipeKey), isTrue);
    });

    test('the debounced queue push refuses while a wipe is owed', () async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);
      await Future<void>.delayed(Duration.zero);

      when(
        () => s.syncService.deleteLocalData(),
      ).thenThrow(Exception('disk error'));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(SyncNotifier.pendingWipeKey, true);
      when(() => s.queue.getAll()).thenAnswer(
        (_) async => const [
          SyncQueueEntry(operation: SyncOperation.pushPiece, entityId: 'p1'),
          SyncQueueEntry(
            operation: SyncOperation.pushPhotoFile,
            entityId: 'photo-1',
          ),
        ],
      );
      clearInteractions(s.queue);

      s.notifier.scheduleProcessQueue();
      await Future<void>.delayed(const Duration(milliseconds: 600));

      verifyNever(() => s.syncService.pushPiece(any(), any()));
      verifyNever(() => s.syncService.uploadPhotoFile(any(), any()));
      verifyNever(() => s.queue.acknowledgeAll(any()));
      expect(s.container.read(syncStateProvider).status, SyncStatus.blocked);
    });

    test('a sync attempt never carries the wipe with it', () async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);
      await Future<void>.delayed(Duration.zero);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(SyncNotifier.pendingWipeKey, true);
      clearInteractions(s.syncService);

      await s.notifier.syncNow(forceFullSync: true);

      // Refused, and nothing was deleted: a wipe on the push path could land
      // in the middle of a later session, on the current account's own work.
      verifyNever(() => s.syncService.deleteLocalData());
      verifyNever(() => s.syncService.fullUploadEntries(any()));
      expect(s.container.read(syncStateProvider).status, SyncStatus.blocked);
      expect(prefs.getBool(SyncNotifier.pendingWipeKey), isTrue);
    });

    test('the debounced queue push never carries the wipe either', () async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);
      await Future<void>.delayed(Duration.zero);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(SyncNotifier.pendingWipeKey, true);
      clearInteractions(s.syncService);

      s.notifier.scheduleProcessQueue();
      await Future<void>.delayed(const Duration(milliseconds: 600));

      verifyNever(() => s.syncService.deleteLocalData());
      expect(prefs.getBool(SyncNotifier.pendingWipeKey), isTrue);
    });

    test(
      'the explicit erase clears the wipe and lets pushing resume',
      () async {
        final s = _setup(auth: _signedIn);
        addTearDown(s.container.dispose);
        await Future<void>.delayed(Duration.zero);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(SyncNotifier.pendingWipeKey, true);
        clearInteractions(s.syncService);

        await s.notifier.eraseLocalDataNow();

        verifyInOrder([
          () => s.syncService.deleteLocalData(),
          () => s.syncService.checkServerReachability('user-1'),
          () => s.syncService.pullAll('user-1'),
          () => s.syncService.fullUploadEntries('user-1'),
        ]);
        expect(s.container.read(syncStateProvider).status, SyncStatus.idle);
        expect(prefs.getBool(SyncNotifier.pendingWipeKey), isNull);
      },
    );
  });

  group('signOutAndWipeLocalData', () {
    test('flags the wipe before the session is dropped', () async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);
      await Future<void>.delayed(Duration.zero);

      final prefs = await SharedPreferences.getInstance();
      bool? flaggedWhenSessionEnded;

      await s.notifier.signOutAndWipeLocalData(() async {
        flaggedWhenSessionEnded = prefs.getBool(SyncNotifier.pendingWipeKey);
      });

      // A process killed while the session is being dropped has to come back
      // owing the wipe; otherwise the next account pushes what survived.
      expect(flaggedWhenSessionEnded, isTrue);
      expect(prefs.getBool(SyncNotifier.pendingWipeKey), isNull);
    });

    test('a wipe that gives up on an in-flight sync stays pending', () {
      fakeAsync((async) {
        final s = _setup(auth: _signedIn);
        addTearDown(s.container.dispose);
        async.elapse(Duration.zero);
        async.flushMicrotasks();

        SharedPreferences? prefs;
        unawaited(SharedPreferences.getInstance().then((p) => prefs = p));
        async.flushMicrotasks();

        // A pull that outlives the wipe's bounded wait, still writing rows
        // behind the delete.
        when(() => s.syncService.pullAll(any())).thenAnswer(
          (_) => Future.delayed(const Duration(minutes: 5), () => {}),
        );
        unawaited(s.notifier.syncNow(forceFullSync: true));
        async.elapse(Duration.zero);
        async.flushMicrotasks();

        unawaited(s.notifier.signOutAndWipeLocalData(() async {}));
        async.elapse(const Duration(seconds: 20));
        async.flushMicrotasks();

        verify(() => s.syncService.deleteLocalData()).called(1);
        expect(prefs!.getBool(SyncNotifier.pendingWipeKey), isTrue);

        // SettingsScreen._confirmSignOut drops the auth state immediately
        // afterwards, which wakes the resumed wipe. It must not clear the flag
        // while the abandoned pull is still writing rows behind the delete.
        s.container.read(authProvider.notifier).state = _signedOut;
        async.elapse(const Duration(seconds: 1));
        async.flushMicrotasks();
        expect(prefs!.getBool(SyncNotifier.pendingWipeKey), isTrue);

        // So the next account still finds the wipe owed, and pushes nothing.
        clearInteractions(s.syncService);
        s.container.read(authProvider.notifier).state = const AuthState(
          status: AuthStatus.authenticated,
          uid: 'user-2',
        );
        async.elapse(const Duration(seconds: 1));
        async.flushMicrotasks();

        verifyNever(() => s.syncService.fullUploadEntries(any()));
        expect(prefs!.getBool(SyncNotifier.pendingWipeKey), isTrue);
      });
    });

    test('drops the session before touching the data', () async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);
      await Future<void>.delayed(Duration.zero);

      final order = <String>[];
      when(() => s.syncService.deleteLocalData()).thenAnswer((_) async {
        order.add('wipe');
      });

      await s.notifier.signOutAndWipeLocalData(() async {
        order.add('endSession');
      });

      // The session has to go first: if the process dies between the two, the
      // device comes back signed out with the wipe still pending, rather than
      // signed in with the data already gone.
      expect(order, ['endSession', 'wipe']);
      expect(s.container.read(syncStateProvider).status, SyncStatus.disabled);
    });

    test('completes the wipe even when ending the session fails', () async {
      final s = _setup(auth: _signedIn);
      addTearDown(s.container.dispose);
      await Future<void>.delayed(Duration.zero);

      await s.notifier.signOutAndWipeLocalData(
        () async => throw Exception('network down'),
      );

      verify(() => s.syncService.deleteLocalData()).called(1);
    });

    test(
      'leaves the wipe pending when it fails, and retries on sign-in',
      () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(SyncNotifier.pendingWipeKey);

        final s = _setup(auth: _signedIn);
        addTearDown(s.container.dispose);
        await Future<void>.delayed(Duration.zero);

        when(
          () => s.syncService.deleteLocalData(),
        ).thenThrow(Exception('disk error'));

        await expectLater(
          s.notifier.signOutAndWipeLocalData(() async {}),
          throwsException,
        );
        expect(prefs.getBool(SyncNotifier.pendingWipeKey), isTrue);

        // Next sign-in: the wipe runs again, and it runs before any push.
        when(() => s.syncService.deleteLocalData()).thenAnswer((_) async {});
        s.container.read(authProvider.notifier).state = const AuthState(
          status: AuthStatus.authenticated,
          uid: 'user-2',
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));

        verifyInOrder([
          () => s.syncService.deleteLocalData(),
          () => s.syncService.checkServerReachability('user-2'),
          () => s.syncService.pullAll('user-2'),
          () => s.syncService.fullUploadEntries('user-2'),
        ]);
        expect(prefs.getBool(SyncNotifier.pendingWipeKey), isNull);
      },
    );
  });

  // Sign Out & Erase gives queued work one bounded chance to reach the cloud
  // while the session can still write. Every test runs on fake time, so the
  // 15-second bound is crossed with `elapse`, never waited out.
  group('signOutAndWipeLocalData final sync', () {
    const queued = SyncQueueEntry(
      operation: SyncOperation.pushPiece,
      entityId: 'piece-1',
    );

    test('pushes queued changes before the session ends', () {
      fakeAsync((async) {
        final s = _setup(auth: _signedIn);
        addTearDown(s.container.dispose);
        async.elapse(Duration.zero);
        async.flushMicrotasks();

        final entries = [queued];
        _persistInto(s.queue, entries);
        final order = <String>[];
        when(() => s.syncService.pushPiece(any(), any())).thenAnswer((_) async {
          order.add('push');
        });
        when(() => s.syncService.deleteLocalData()).thenAnswer((_) async {
          order.add('wipe');
        });

        var finished = false;
        unawaited(
          s.notifier
              .signOutAndWipeLocalData(() async => order.add('endSession'))
              .then((_) => finished = true),
        );
        async.elapse(Duration.zero);
        async.flushMicrotasks();

        expect(finished, isTrue);
        expect(order, ['push', 'endSession', 'wipe']);
        expect(entries, isEmpty);
      });
    });

    test('waits for a sync already running, then sends what it queued', () {
      fakeAsync((async) {
        final s = _setup(auth: _signedIn);
        addTearDown(s.container.dispose);
        async.elapse(Duration.zero);
        async.flushMicrotasks();

        // A forced sync is mid-pull when the user confirms sign-out: syncNow
        // would stand down, so the final sync has to wait for it rather than
        // end the session under it.
        final pullGate = Completer<Set<SyncQueueEntry>>();
        when(
          () => s.syncService.pullAll(any()),
        ).thenAnswer((_) => pullGate.future);
        unawaited(s.notifier.syncNow(forceFullSync: true));
        async.flushMicrotasks();

        final order = <String>[];
        when(() => s.syncService.pushPiece(any(), any())).thenAnswer((_) async {
          order.add('push');
        });
        unawaited(
          s.notifier.signOutAndWipeLocalData(
            () async => order.add('endSession'),
          ),
        );
        async.elapse(const Duration(seconds: 5));
        expect(order, isEmpty);

        // An edit made while the sync was running is queued behind it.
        _persistInto(s.queue, [queued]);
        pullGate.complete({});
        async.elapse(Duration.zero);
        async.flushMicrotasks();

        expect(order.first, 'push');
        expect(order.last, 'endSession');
        verify(() => s.syncService.deleteLocalData()).called(1);
      });
    });

    test('gives up after the bound and still signs out', () {
      fakeAsync((async) {
        final s = _setup(auth: _signedIn);
        addTearDown(s.container.dispose);
        async.elapse(Duration.zero);
        async.flushMicrotasks();

        // A write the server never acknowledges, as an offline Firestore
        // write behaves once the reachability read has passed.
        _persistInto(s.queue, [queued]);
        when(
          () => s.syncService.pushPiece(any(), any()),
        ).thenAnswer((_) => Completer<void>().future);

        var sessionEnded = false;
        var finished = false;
        unawaited(
          s.notifier
              .signOutAndWipeLocalData(() async => sessionEnded = true)
              .then((_) => finished = true),
        );
        async.elapse(const Duration(seconds: 14));
        expect(sessionEnded, isFalse);
        verifyNever(() => s.syncService.deleteLocalData());

        async.elapse(const Duration(seconds: 1));
        async.flushMicrotasks();

        expect(sessionEnded, isTrue);
        expect(finished, isTrue);
        verify(() => s.syncService.deleteLocalData()).called(1);
        expect(s.container.read(syncStateProvider).status, SyncStatus.disabled);
      });
    });

    test('offline, signs out at once without waiting out the bound', () {
      fakeAsync((async) {
        final s = _setup(auth: _signedIn);
        addTearDown(s.container.dispose);
        async.elapse(Duration.zero);
        async.flushMicrotasks();

        _persistInto(s.queue, [queued]);
        when(() => s.syncService.checkServerReachability(any())).thenThrow(
          FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
        );

        var finished = false;
        unawaited(
          s.notifier
              .signOutAndWipeLocalData(() async {})
              .then((_) => finished = true),
        );
        async.elapse(Duration.zero);
        async.flushMicrotasks();

        expect(finished, isTrue);
        verifyNever(() => s.syncService.pushPiece(any(), any()));
        verify(() => s.syncService.deleteLocalData()).called(1);
      });
    });

    test('an owed sync abandoned at the bound does not run after the wipe', () {
      fakeAsync((async) {
        final s = _setup(auth: _signedIn);
        addTearDown(s.container.dispose);
        async.elapse(Duration.zero);
        async.flushMicrotasks();

        final pullGate = Completer<Set<SyncQueueEntry>>();
        when(
          () => s.syncService.pullAll(any()),
        ).thenAnswer((_) => pullGate.future);
        unawaited(s.notifier.syncNow(forceFullSync: true));
        async.flushMicrotasks();

        _persistInto(s.queue, [queued]);
        var finished = false;
        unawaited(
          s.notifier
              .signOutAndWipeLocalData(() async {})
              .then((_) => finished = true),
        );
        async.elapse(const Duration(seconds: 20));
        async.flushMicrotasks();

        expect(finished, isTrue);
        expect(s.container.read(syncStateProvider).status, SyncStatus.disabled);
        clearInteractions(s.syncService);

        pullGate.complete({});
        async.elapse(Duration.zero);
        async.flushMicrotasks();

        verifyNever(() => s.syncService.setLocalDataOwner(any()));
        verifyNever(() => s.syncService.fullUploadEntries(any()));
        verifyNever(() => s.syncService.pullAll(any()));
        verifyNever(() => s.syncService.pullChangedSince(any()));
        verifyNever(() => s.syncService.pushPiece(any(), any()));
        expect(s.container.read(syncStateProvider).status, SyncStatus.disabled);
      });
    });

    test('a timed-out sync failing after the wipe keeps status disabled', () {
      fakeAsync((async) {
        final s = _setup(auth: _signedIn);
        addTearDown(s.container.dispose);
        async.elapse(Duration.zero);
        async.flushMicrotasks();

        final reachabilityGate = Completer<void>();
        when(
          () => s.syncService.checkServerReachability(any()),
        ).thenAnswer((_) => reachabilityGate.future);

        var finished = false;
        unawaited(
          s.notifier
              .signOutAndWipeLocalData(() async {})
              .then((_) => finished = true),
        );
        async.elapse(const Duration(seconds: 20));
        async.flushMicrotasks();

        expect(finished, isTrue);
        expect(s.container.read(syncStateProvider).status, SyncStatus.disabled);

        reachabilityGate.completeError(
          FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
        );
        async.elapse(Duration.zero);
        async.flushMicrotasks();

        expect(s.container.read(syncStateProvider).status, SyncStatus.disabled);
      });
    });

    test(
      'a sync blocked while claiming releases the sign-out wait at once',
      () {
        fakeAsync((async) {
          final s = _setup(auth: _signedIn);
          addTearDown(s.container.dispose);
          async.elapse(Duration.zero);
          async.flushMicrotasks();

          final ownerGate = Completer<String?>();
          when(
            () => s.syncService.getLocalDataOwner(),
          ).thenAnswer((_) => ownerGate.future);
          unawaited(s.notifier.syncNow());
          async.flushMicrotasks();

          var finished = false;
          unawaited(
            s.notifier
                .signOutAndWipeLocalData(() async {})
                .then((_) => finished = true),
          );
          async.flushMicrotasks();
          expect(finished, isFalse);

          ownerGate.complete('other-user');
          async.elapse(Duration.zero);
          async.flushMicrotasks();

          expect(finished, isTrue);
          verify(() => s.syncService.deleteLocalData()).called(1);
          expect(
            s.container.read(syncStateProvider).status,
            SyncStatus.disabled,
          );
        });
      },
    );
  });

  group('Crashlytics non-fatal telemetry', () {
    test(
      'records unexpected non-offline sync failures without UID and skips offline unavailable errors',
      () async {
        final logs = <String>[];
        final recorded = <(Object, String, bool)>[];
        final telemetry = TelemetryService(
          isFirebaseReady: () => true,
          log: logs.add,
          recordError:
              (
                error,
                stack, {
                required String reason,
                required Iterable<Object> information,
                required bool fatal,
              }) async {
                recorded.add((error, reason, fatal));
              },
        );

        final s = _setup(auth: _signedIn, telemetry: telemetry);
        addTearDown(s.container.dispose);
        await _settle();

        when(() => s.syncService.checkServerReachability(any())).thenThrow(
          FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
        );
        await s.notifier.syncNow();
        await _settle();
        expect(recorded, isEmpty);

        when(() => s.syncService.checkServerReachability(any())).thenThrow(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
            message: 'Missing permissions for users/user-1/meta',
          ),
        );
        await s.notifier.syncNow();
        await _settle();

        expect(recorded, hasLength(1));
        expect(recorded.single.$2, 'sync.sync_now');
        expect(recorded.single.$3, isFalse);
        expect(
          recorded.single.$1.toString(),
          'sync.sync_now: FirebaseException(plugin=cloud_firestore, code=permission-denied)',
        );
        expect(recorded.single.$1.toString(), isNot(contains('user-1')));
      },
    );

    test(
      'records sanitized cloud photo deletion failures when retries exhaust',
      () async {
        final logs = <String>[];
        final recorded = <(Object, String, bool)>[];
        final telemetry = TelemetryService(
          isFirebaseReady: () => true,
          log: logs.add,
          recordError:
              (
                error,
                stack, {
                required String reason,
                required Iterable<Object> information,
                required bool fatal,
              }) async {
                recorded.add((error, reason, fatal));
              },
        );
        final clock = _StubSyncClock();
        final s = _setup(auth: _signedIn, clock: clock, telemetry: telemetry);
        addTearDown(s.container.dispose);
        await _settle();

        final entries = [
          const SyncQueueEntry(
            operation: SyncOperation.deletePhoto,
            entityId: 'photo-secret-id',
            pieceId: 'piece-secret-id',
          ),
        ];
        _persistInto(s.queue, entries);
        when(
          () => s.syncService.pushPhotoDeletion(
            any(),
            any(),
            pieceId: any(named: 'pieceId'),
          ),
        ).thenThrow(
          FirebaseException(
            plugin: 'firebase_storage',
            code: 'unauthorized',
            message: 'users/user-1/photos/piece-secret-id/photo-secret-id.jpg',
          ),
        );

        s.notifier.scheduleProcessQueue();
        await _settle();

        expect(recorded, hasLength(1));
        expect(recorded.single.$2, 'sync.cloud_photo_delete');
        expect(recorded.single.$3, isFalse);
        final combined = '${logs.join(' ')} ${recorded.single.$1}';
        expect(combined, contains('operation=deletePhoto'));
        expect(combined, contains('code=unauthorized'));
        expect(combined, isNot(contains('photo-secret-id')));
        expect(combined, isNot(contains('piece-secret-id')));
        expect(combined, isNot(contains('user-1')));
      },
    );

    test(
      'logs interrupted wipe breadcrumb and sanitizes failed resumed wipe paths',
      () async {
        SharedPreferences.setMockInitialValues({
          SyncNotifier.pendingWipeKey: true,
        });
        final logs = <String>[];
        final recorded = <(Object, String, bool)>[];
        final telemetry = TelemetryService(
          isFirebaseReady: () => true,
          log: logs.add,
          recordError:
              (
                error,
                stack, {
                required String reason,
                required Iterable<Object> information,
                required bool fatal,
              }) async {
                recorded.add((error, reason, fatal));
              },
        );

        final s = _setup(auth: _signedOut, telemetry: telemetry);
        addTearDown(s.container.dispose);
        when(() => s.syncService.deleteLocalData()).thenThrow(
          LocalPhotoWipeException(
            const FileSystemException(
              'Cannot remove /var/mobile/Documents/photos/p1/img.jpg',
              '/var/mobile/Documents/photos/p1/img.jpg',
              OSError('EACCES', 13),
            ),
          ),
        );

        final result = await s.notifier.retryOwedWipe();
        await _settle();

        expect(result, EraseLocalDataResult.photosSurvived);
        expect(logs, contains('sync.interrupted_wipe_resumed'));
        expect(recorded, isNotEmpty);
        expect(recorded.last.$2, 'sync.interrupted_wipe_failed');
        expect(recorded.last.$3, isFalse);
        expect(
          recorded.last.$1.toString(),
          'sync.interrupted_wipe_failed: LocalPhotoWipeException(FileSystemException(errno=13))',
        );
        expect(recorded.last.$1.toString(), isNot(contains('img.jpg')));
        expect(recorded.last.$1.toString(), isNot(contains('/var/mobile')));
      },
    );

    test(
      'records cloud deletion failures and skips expected requires-recent-login on account delete',
      () async {
        final recorded = <(Object, String, bool)>[];
        final telemetry = TelemetryService(
          isFirebaseReady: () => true,
          log: (_) async {},
          recordError:
              (
                error,
                stack, {
                required String reason,
                required Iterable<Object> information,
                required bool fatal,
              }) async {
                recorded.add((error, reason, fatal));
              },
        );

        final s = _setup(
          auth: _signedIn,
          telemetry: telemetry,
          deleteAuthAccount: () async =>
              throw FirebaseAuthException(code: 'requires-recent-login'),
        );
        addTearDown(s.container.dispose);
        await _settle();

        when(() => s.syncService.deleteCloudData(any())).thenThrow(
          FirebaseException(
            plugin: 'firebase_storage',
            code: 'unauthorized',
            message: 'users/user-1/photos/p1/a.jpg',
          ),
        );
        expect(
          await s.notifier.deleteAllData(),
          DeleteAllDataResult.cloudDeleteIncomplete,
        );
        await _settle();
        expect(recorded, hasLength(1));
        expect(recorded.single.$2, 'sync.delete_cloud_data');
        expect(recorded.single.$1.toString(), isNot(contains('a.jpg')));

        recorded.clear();
        when(
          () => s.syncService.deleteCloudData(any()),
        ).thenAnswer((_) async {});
        expect(
          await s.notifier.deleteAllData(),
          DeleteAllDataResult.accountSurvived,
        );
        await _settle();
        expect(recorded, isEmpty);
      },
    );

    test(
      'keeps sync_status custom key aligned across syncNow failure, drain transitions, and sign-out',
      () async {
        final keys = <String, Object>{};
        Object? statusAtRecordError;
        final telemetry = TelemetryService(
          isFirebaseReady: () => true,
          log: (_) async {},
          setCustomKey: (k, v) => keys[k] = v,
          recordError:
              (
                error,
                stack, {
                required String reason,
                required Iterable<Object> information,
                required bool fatal,
              }) async {
                statusAtRecordError = keys['sync_status'];
              },
        );
        final clock = _StubSyncClock();
        final s = _setup(auth: _signedIn, clock: clock, telemetry: telemetry);
        addTearDown(s.container.dispose);
        await _settle();
        expect(keys['sync_status'], SyncStatus.idle.name);

        when(
          () => s.syncService.getLastPulledAt('user-1'),
        ).thenAnswer((_) async => DateTime.utc(2026, 9, 1));
        when(() => s.syncService.pullChangedSince(any())).thenThrow(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          ),
        );

        await s.notifier.syncNow();
        await _settle();
        expect(s.container.read(syncStateProvider).status, SyncStatus.error);
        expect(statusAtRecordError, SyncStatus.error.name);
        expect(keys['sync_status'], SyncStatus.error.name);

        const entry = SyncQueueEntry(
          operation: SyncOperation.pushPiece,
          entityId: 'piece-1',
        );
        final entries = <SyncQueueEntry>[entry];
        _persistInto(s.queue, entries);
        when(
          () => s.syncService.pushPiece('user-1', 'piece-1'),
        ).thenAnswer((_) async {});

        s.notifier.scheduleProcessQueue();
        await _settle();
        expect(s.container.read(syncStateProvider).status, SyncStatus.idle);
        expect(keys['sync_status'], SyncStatus.idle.name);

        when(
          () => s.syncService.pushPiece('user-1', 'piece-1'),
        ).thenThrow(Exception('push failed'));
        entries.add(entry);
        s.notifier.scheduleProcessQueue();
        await _settle();
        expect(s.container.read(syncStateProvider).status, SyncStatus.error);
        expect(keys['sync_status'], SyncStatus.error.name);

        await s.notifier.endForeignSession(() async {});
        expect(s.container.read(syncStateProvider).status, SyncStatus.disabled);
        expect(keys['sync_status'], SyncStatus.disabled.name);
      },
    );

    test(
      'syncStateProvider triggers post_sync photo health reporting after sync completes',
      () async {
        SharedPreferences.setMockInitialValues({});
        final db = AppDatabase(NativeDatabase.memory());
        final docs = Directory.systemTemp.createTempSync('post_sync_health_');
        addTearDown(() async {
          await db.close();
          if (docs.existsSync()) docs.deleteSync(recursive: true);
        });

        final photoPaths = PhotoPaths(docs.path);
        final now = DateTime(2026, 11, 1);
        await db.piecesDao.insertPiece(
          PiecesCompanion.insert(
            id: 'p1',
            title: const Value('Cup'),
            stage: const Value('glazed'),
            clayType: const Value('Stoneware'),
            createdAt: now,
            updatedAt: now,
          ),
        );
        await db.photosDao.insertPhoto(
          PhotosCompanion.insert(
            id: 'ph1',
            pieceId: 'p1',
            localPath: PhotoPaths.relativeMainPath('p1', 'ph1'),
            dateTaken: now,
            createdAt: now,
          ),
        );
        final file = photoPaths.mainFile('p1', 'ph1');
        file.parent.createSync(recursive: true);
        file.writeAsBytesSync(const [0xFF, 0xD8, 0xFF, 0xD9]);

        final firestore = FakeFirebaseFirestore();
        final analyticsEvents = <Map<String, Object>>[];
        final healthReported = Completer<void>();
        final health = PhotoHealthService(
          isFirebaseReady: () => true,
          telemetry: TelemetryService(isFirebaseReady: () => false),
          logAnalyticsEvent: (_, params) {
            analyticsEvents.add(params);
            if (!healthReported.isCompleted) healthReported.complete();
          },
          firestore: firestore,
          packageInfoLoader: () async => PackageInfo(
            appName: 'Potter Journal',
            packageName: 'com.albertxu.potterytracker',
            version: '1.2.4',
            buildNumber: '29',
          ),
          platformResolver: () => 'ios',
        );

        final syncService = MockSyncService();
        final queue = MockSyncQueue();
        when(
          () => syncService.getLocalDataOwner(),
        ).thenAnswer((_) async => null);
        when(
          () => syncService.getDeviceContested(),
        ).thenAnswer((_) async => false);
        when(
          () => syncService.setLocalDataOwner(any()),
        ).thenAnswer((_) async {});
        when(
          () => syncService.checkServerReachability(any()),
        ).thenAnswer((_) async {});
        when(
          () => syncService.getLastPulledAt(any()),
        ).thenAnswer((_) async => now);
        when(
          () => syncService.pullChangedSince(any()),
        ).thenAnswer((_) async {});
        when(
          () => syncService.pendingPhotoUploadIds(),
        ).thenAnswer((_) async => const <String>{});
        when(() => queue.getAll()).thenAnswer((_) async => const []);
        when(() => queue.pendingCount).thenAnswer((_) async => 0);

        final container = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            photoPathsProvider.overrideWithValue(photoPaths),
            photoHealthServiceProvider.overrideWithValue(health),
            authProvider.overrideWith((_) => AuthNotifier.withState(_signedIn)),
            syncQueueProvider.overrideWithValue(queue),
            syncServiceProvider.overrideWithValue(syncService),
          ],
        );
        addTearDown(container.dispose);

        container.read(syncStateProvider);
        await healthReported.future.timeout(const Duration(seconds: 5));
        await _settle();

        expect(container.read(syncStateProvider).status, SyncStatus.idle);
        expect(analyticsEvents, isNotEmpty);
        expect(analyticsEvents.last['trigger'], 'post_sync');
        expect(analyticsEvents.last['repaired_count'], 0);
        expect(analyticsEvents.last['total_photos'], 1);
        expect(analyticsEvents.last['present_local'], 1);
        expect(analyticsEvents.last['all_visible'], 1);

        final doc = await firestore
            .doc('users/user-1/diagnostics/photo_health')
            .get();
        expect(doc.exists, isTrue);
        expect(doc.data()!['trigger'], 'post_sync');
        expect(doc.data()!['totalPhotos'], 1);
        expect(doc.data()!['presentLocal'], 1);
        expect(doc.data()!['allVisible'], isTrue);
      },
    );

    test(
      'syncStateProvider post_sync photo_health uses photoEncryptionProvider '
      'to distinguish active-key encrypted and wrong-key PTE1 files',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        final docs = Directory.systemTemp.createTempSync('sync_enc_health_');
        addTearDown(() async {
          await db.close();
          if (docs.existsSync()) docs.deleteSync(recursive: true);
        });

        final activeEnc = PhotoEncryptionService(
          masterKey: 'a1b2c3d4e5f6g7h8i9j0k1l2m3n4o5p6',
        );
        final wrongEnc = PhotoEncryptionService(
          masterKey: 'z9y8x7w6v5u4t3s2r1q0p9o8n7m6l5k4',
        );
        final sampleJpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]);
        final now = DateTime.utc(2026, 12, 30, 10);
        final photoPaths = PhotoPaths(docs.path);

        await db.piecesDao.insertPiece(
          PiecesCompanion.insert(id: 'p1', createdAt: now, updatedAt: now),
        );
        await db.photosDao.insertPhoto(
          PhotosCompanion.insert(
            id: 'ph-ok',
            pieceId: 'p1',
            localPath: PhotoPaths.relativeMainPath('p1', 'ph-ok'),
            dateTaken: now,
            createdAt: now,
          ),
        );
        photoPaths.mainFile('p1', 'ph-ok')
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(activeEnc.encrypt(sampleJpeg));

        await db.photosDao.insertPhoto(
          PhotosCompanion.insert(
            id: 'ph-wrong',
            pieceId: 'p1',
            localPath: PhotoPaths.relativeMainPath('p1', 'ph-wrong'),
            dateTaken: now,
            createdAt: now,
          ),
        );
        photoPaths.mainFile('p1', 'ph-wrong')
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(wrongEnc.encrypt(sampleJpeg));

        final firestore = FakeFirebaseFirestore();
        final health = PhotoHealthService(
          isFirebaseReady: () => true,
          telemetry: TelemetryService(isFirebaseReady: () => false),
          logAnalyticsEvent: (_, _) {},
          firestore: firestore,
          packageInfoLoader: () async => PackageInfo(
            appName: 'Potter Journal',
            packageName: 'com.albertxu.potterytracker',
            version: '1.2.6',
            buildNumber: '31',
          ),
          platformResolver: () => 'ios',
        );

        final syncService = MockSyncService();
        final queue = MockSyncQueue();
        when(
          () => syncService.getLocalDataOwner(),
        ).thenAnswer((_) async => null);
        when(
          () => syncService.getDeviceContested(),
        ).thenAnswer((_) async => false);
        when(
          () => syncService.setLocalDataOwner(any()),
        ).thenAnswer((_) async {});
        when(
          () => syncService.checkServerReachability(any()),
        ).thenAnswer((_) async {});
        when(
          () => syncService.getLastPulledAt(any()),
        ).thenAnswer((_) async => now);
        when(
          () => syncService.pullChangedSince(any()),
        ).thenAnswer((_) async {});
        when(
          () => syncService.pendingPhotoUploadIds(),
        ).thenAnswer((_) async => const <String>{});
        when(() => queue.getAll()).thenAnswer((_) async => const []);
        when(() => queue.pendingCount).thenAnswer((_) async => 0);

        final container = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            photoPathsProvider.overrideWithValue(photoPaths),
            photoEncryptionProvider.overrideWithValue(activeEnc),
            photoHealthServiceProvider.overrideWithValue(health),
            authProvider.overrideWith((_) => AuthNotifier.withState(_signedIn)),
            syncQueueProvider.overrideWithValue(queue),
            syncServiceProvider.overrideWithValue(syncService),
          ],
        );
        addTearDown(container.dispose);

        container.read(syncStateProvider);
        await _settle();

        final doc = await firestore
            .doc('users/user-1/diagnostics/photo_health')
            .get();
        expect(doc.exists, isTrue);
        expect(doc.data()!['trigger'], 'post_sync');
        expect(doc.data()!['presentLocal'], 1);
        expect(doc.data()!['missingLocal'], 1);
        expect(doc.data()!['allVisible'], isFalse);
      },
    );

    test(
      'syncStateProvider post_sync photo_health preserves startup repairedCount in Firestore',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        final docs = Directory.systemTemp.createTempSync('sync_health_repair_');
        addTearDown(() async {
          await db.close();
          if (docs.existsSync()) docs.deleteSync(recursive: true);
        });

        final now = DateTime.utc(2026, 9, 9, 10);
        await db.piecesDao.insertPiece(
          PiecesCompanion.insert(id: 'p1', createdAt: now, updatedAt: now),
        );
        await db.photosDao.insertPhoto(
          PhotosCompanion.insert(
            id: 'ph-1',
            pieceId: 'p1',
            localPath: PhotoPaths.relativeMainPath('p1', 'ph-1'),
            dateTaken: now,
            createdAt: now,
          ),
        );
        final photoPaths = PhotoPaths(docs.path);
        photoPaths.mainFile('p1', 'ph-1')
          ..createSync(recursive: true)
          ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xD9]);

        final firestore = FakeFirebaseFirestore();
        final analyticsEvents = <Map<String, Object>>[];
        final health = PhotoHealthService(
          isFirebaseReady: () => true,
          telemetry: TelemetryService(isFirebaseReady: () => false),
          logAnalyticsEvent: (_, params) => analyticsEvents.add(params),
          firestore: firestore,
          packageInfoLoader: () async => PackageInfo(
            appName: 'Potter Journal',
            packageName: 'com.albertxu.potterytracker',
            version: '1.2.5',
            buildNumber: '30',
          ),
          platformResolver: () => 'ios',
        );

        await health.report(
          db: db,
          photoPaths: photoPaths,
          trigger: PhotoHealthTrigger.startup,
          repairedCount: 4,
          uid: 'user-1',
        );

        final syncService = MockSyncService();
        final queue = MockSyncQueue();
        when(
          () => syncService.getLocalDataOwner(),
        ).thenAnswer((_) async => 'user-1');
        when(
          () => syncService.getDeviceContested(),
        ).thenAnswer((_) async => false);
        when(
          () => syncService.checkServerReachability(any()),
        ).thenAnswer((_) async {});
        when(
          () => syncService.getLastPulledAt(any()),
        ).thenAnswer((_) async => now);
        when(
          () => syncService.pullChangedSince(any()),
        ).thenAnswer((_) async {});
        when(
          () => syncService.pendingPhotoUploadIds(),
        ).thenAnswer((_) async => const <String>{});
        when(() => queue.getAll()).thenAnswer((_) async => const []);
        when(() => queue.pendingCount).thenAnswer((_) async => 0);

        final container = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            photoPathsProvider.overrideWithValue(photoPaths),
            photoHealthServiceProvider.overrideWithValue(health),
            authProvider.overrideWith((_) => AuthNotifier.withState(_signedIn)),
            syncQueueProvider.overrideWithValue(queue),
            syncServiceProvider.overrideWithValue(syncService),
          ],
        );
        addTearDown(container.dispose);

        container.read(syncStateProvider);
        await _settle();

        expect(analyticsEvents, hasLength(2));
        expect(analyticsEvents[0]['trigger'], 'startup');
        expect(analyticsEvents[0]['repaired_count'], 4);
        expect(analyticsEvents[1]['trigger'], 'post_sync');
        expect(analyticsEvents[1]['repaired_count'], 0);

        final doc = await firestore
            .doc('users/user-1/diagnostics/photo_health')
            .get();
        expect(doc.exists, isTrue);
        expect(doc.data()!['trigger'], 'post_sync');
        expect(doc.data()!['repairedCount'], 4);
      },
    );

    test(
      'syncStateProvider clears deferred sweep flag and removes orphaned photo '
      'files after sync while keeping active photos intact',
      () async {
        SharedPreferences.setMockInitialValues({
          OrphanPhotoSweeper.deferSweepUntilSyncKey: true,
        });
        final db = AppDatabase(NativeDatabase.memory());
        final docs = Directory.systemTemp.createTempSync('sync_orphan_sweep_');
        addTearDown(() async {
          await db.close();
          if (docs.existsSync()) docs.deleteSync(recursive: true);
        });

        final now = DateTime.utc(2026, 9, 9, 10);
        await db.piecesDao.insertPiece(
          PiecesCompanion.insert(id: 'p1', createdAt: now, updatedAt: now),
        );
        await db.photosDao.insertPhoto(
          PhotosCompanion.insert(
            id: 'active',
            pieceId: 'p1',
            localPath: PhotoPaths.relativeMainPath('p1', 'active'),
            dateTaken: now,
            createdAt: now,
          ),
        );
        final photoPaths = PhotoPaths(docs.path);
        final activeFile = photoPaths.mainFile('p1', 'active')
          ..createSync(recursive: true)
          ..writeAsBytesSync([1, 2, 3]);
        final orphanFile = photoPaths.mainFile('deleted-piece', 'gone')
          ..createSync(recursive: true)
          ..writeAsBytesSync([4, 5, 6]);
        final orphanThumb = photoPaths.thumbnailFile('deleted-piece', 'gone')
          ..writeAsBytesSync([7, 8]);

        final sweepDone = Completer<void>();
        final sweeper = OrphanPhotoSweeper(
          telemetry: TelemetryService(isFirebaseReady: () => false),
          deleteDirectory: (dir) async {
            await dir.delete(recursive: false);
            if (!sweepDone.isCompleted) sweepDone.complete();
          },
        );
        final health = PhotoHealthService(
          isFirebaseReady: () => false,
          telemetry: TelemetryService(isFirebaseReady: () => false),
        );
        final queue = MockSyncQueue();
        final syncService = MockSyncService();
        when(
          () => syncService.getLocalDataOwner(),
        ).thenAnswer((_) async => 'user-1');
        when(
          () => syncService.getDeviceContested(),
        ).thenAnswer((_) async => false);
        when(
          () => syncService.checkServerReachability(any()),
        ).thenAnswer((_) async {});
        when(
          () => syncService.getLastPulledAt(any()),
        ).thenAnswer((_) async => now);
        when(
          () => syncService.pullChangedSince(any()),
        ).thenAnswer((_) async {});
        when(
          () => syncService.pendingPhotoUploadIds(),
        ).thenAnswer((_) async => const <String>{});
        when(() => queue.getAll()).thenAnswer((_) async => const []);
        when(() => queue.pendingCount).thenAnswer((_) async => 0);

        final container = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            photoPathsProvider.overrideWithValue(photoPaths),
            photoHealthServiceProvider.overrideWithValue(health),
            orphanPhotoSweeperProvider.overrideWithValue(sweeper),
            authProvider.overrideWith((_) => AuthNotifier.withState(_signedIn)),
            syncQueueProvider.overrideWithValue(queue),
            syncServiceProvider.overrideWithValue(syncService),
          ],
        );
        addTearDown(container.dispose);

        container.read(syncStateProvider);
        await sweepDone.future.timeout(const Duration(seconds: 5));
        await _settle();

        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getBool(OrphanPhotoSweeper.deferSweepUntilSyncKey),
          isNull,
        );
        expect(activeFile.existsSync(), isTrue);
        expect(orphanFile.existsSync(), isFalse);
        expect(orphanThumb.existsSync(), isFalse);
        expect(
          Directory('${docs.path}/photos/deleted-piece').existsSync(),
          isFalse,
        );
      },
    );

    test('signOutAndWipeLocalData pauses orphan sweeps and prevents post-sync '
        'sweep from racing deleteLocalData after final sync', () async {
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase(NativeDatabase.memory());
      final docs = Directory.systemTemp.createTempSync('signout_sweep_race_');
      addTearDown(() async {
        await db.close();
        if (docs.existsSync()) docs.deleteSync(recursive: true);
      });

      final now = DateTime.utc(2026, 9, 9, 10);
      final photoPaths = PhotoPaths(docs.path);
      final orphanFile = photoPaths.mainFile('p1', 'orphan')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1, 2, 3]);

      var sweeperDeletesDuringSignOut = 0;
      var trackDeletes = false;
      final sweeper = OrphanPhotoSweeper(
        telemetry: TelemetryService(isFirebaseReady: () => false),
        deleteFile: (file) async {
          if (trackDeletes) sweeperDeletesDuringSignOut++;
          await file.delete();
        },
      );
      final health = PhotoHealthService(
        isFirebaseReady: () => false,
        telemetry: TelemetryService(isFirebaseReady: () => false),
      );
      final queue = MockSyncQueue();
      final syncService = MockSyncService();
      var sweeperWasPausedDuringWipe = false;

      when(
        () => syncService.getLocalDataOwner(),
      ).thenAnswer((_) async => 'user-1');
      when(
        () => syncService.getDeviceContested(),
      ).thenAnswer((_) async => false);
      when(
        () => syncService.checkServerReachability(any()),
      ).thenAnswer((_) async {});
      when(
        () => syncService.getLastPulledAt(any()),
      ).thenAnswer((_) async => now);
      when(() => syncService.pullChangedSince(any())).thenAnswer((_) async {});
      when(
        () => syncService.pendingPhotoUploadIds(),
      ).thenAnswer((_) async => const <String>{});
      when(() => syncService.deleteLocalData()).thenAnswer((_) async {
        sweeperWasPausedDuringWipe = sweeper.isPaused;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final photosDir = Directory('${docs.path}/photos');
        if (photosDir.existsSync()) {
          photosDir.deleteSync(recursive: true);
        }
      });
      when(() => queue.getAll()).thenAnswer((_) async => const []);
      when(() => queue.pendingCount).thenAnswer((_) async => 0);
      when(() => queue.clear()).thenAnswer((_) async {});

      final authNotifier = AuthNotifier.withState(_signedIn);
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          photoPathsProvider.overrideWithValue(photoPaths),
          photoHealthServiceProvider.overrideWithValue(health),
          orphanPhotoSweeperProvider.overrideWithValue(sweeper),
          authProvider.overrideWith((_) => authNotifier),
          syncQueueProvider.overrideWithValue(queue),
          syncServiceProvider.overrideWithValue(syncService),
        ],
      );
      addTearDown(container.dispose);

      container.read(syncStateProvider);
      await _settle();

      // Place a fresh orphan and deferral flag right before Sign Out & Erase
      // so the final sync completes and fires onSyncCompleted immediately
      // before signOutAndWipeLocalData wipes local data.
      orphanFile
        ..createSync(recursive: true)
        ..writeAsBytesSync([9, 8, 7]);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(OrphanPhotoSweeper.deferSweepUntilSyncKey, true);
      trackDeletes = true;

      await container.read(syncStateProvider.notifier).signOutAndWipeLocalData(
        () async {
          authNotifier.state = _signedOut;
        },
      );
      await _settle();

      expect(sweeperWasPausedDuringWipe, isTrue);
      expect(sweeperDeletesDuringSignOut, 0);
      expect(sweeper.isPaused, isFalse);
      expect(Directory('${docs.path}/photos').existsSync(), isFalse);
    });
  });
}

/// A clock the drain tests drive by hand: debounced pushes fire on the next
/// event-loop turn, retry backoff returns immediately, and [now] only moves
/// when a test moves it — so "the timestamp advanced" is an assertion about
/// the notifier rather than about how long the test took to run.
class _StubSyncClock extends SyncClock {
  DateTime instant = DateTime.utc(2026, 9, 9, 10);

  @override
  DateTime now() => instant;

  @override
  Timer runAfter(Duration delay, void Function() callback) =>
      Timer(Duration.zero, callback);

  @override
  Future<void> sleep(Duration duration) => Future<void>.value();
}

/// Backs [queue] with [entries] the way the persisted queue behaves: a staged
/// snapshot adds only what is missing, stamping each addition with a fresh
/// revision and leaving a queued entry's alone, and an acknowledgement retires
/// only an entry still at the revision its push captured — [revisions], or 0
/// for one never stamped.
void _persistInto(
  MockSyncQueue queue,
  List<SyncQueueEntry> entries, {
  Map<SyncQueueEntry, int>? revisions,
}) {
  final stamps = revisions ?? <SyncQueueEntry, int>{};
  var lastStamp = 100;
  when(() => queue.getAll()).thenAnswer((_) async => [...entries]);
  when(() => queue.pendingCount).thenAnswer((_) async => entries.length);
  when(
    () => queue.revisionOf(any()),
  ).thenAnswer((call) => stamps[call.positionalArguments.single] ?? 0);
  when(() => queue.enqueueMissing(any())).thenAnswer((call) async {
    final staged = call.positionalArguments.single as List<SyncQueueEntry>;
    for (final entry in staged) {
      if (entries.contains(entry)) continue;
      stamps[entry] = ++lastStamp;
      entries.add(entry);
    }
  });
  when(() => queue.acknowledgeAll(any())).thenAnswer((call) async {
    final delivered =
        call.positionalArguments.single as Map<SyncQueueEntry, int>;
    entries.removeWhere(
      (entry) =>
          delivered.containsKey(entry) &&
          delivered[entry] == (stamps[entry] ?? 0),
    );
  });
}

/// Lets every zero-delay timer and microtask the notifier scheduled run out.
/// A drain is several awaits deep behind a debounce, so one turn is not
/// enough and pumping a fixed number costs nothing on a stubbed clock.
Future<void> _settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
