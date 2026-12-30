import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/daos/photo_backup_dao.dart';
import '../database/database.dart';
import '../services/icloud_vault_service.dart';
import '../services/material_writer.dart';
import '../services/orphan_photo_sweeper.dart';
import '../services/photo_health_service.dart';
import '../services/sync_queue.dart';
import '../services/sync_service.dart';
import '../services/sync_trigger.dart';
import '../services/telemetry_service.dart';
import 'analytics_provider.dart';
import 'auth_provider.dart';
import 'database_provider.dart';
import 'local_backup_provider.dart';
import 'materials_provider.dart';
import 'orphan_photo_sweeper_provider.dart';
import 'photo_encryption_provider.dart';
import 'photo_paths_provider.dart';
import 'piece_writer_provider.dart';
import 'telemetry_provider.dart';
import 'transfer_provider.dart';

/// [SyncStatus.blocked] is a refusal, not a failure: this device is not
/// allowed to push yet. Which refusal it is, and what the user does about it,
/// is [DeviceLockReason]'s job — a device refusing to push is always a locked
/// device, and the lock outlives any one sync attempt.
enum SyncStatus { idle, syncing, error, blocked, disabled }

/// The account a run pushes for, and the generation it began in.
typedef _Session = ({String uid, int generation});

/// A dispatched drain and its answer: null once everything it sent reached
/// the cloud, otherwise the last failure.
typedef _Drain = ({_Session session, Future<Object?> settled});

class _FlightKey {
  final String uid;
  final SyncOperation operation;
  final String entityId;
  final String? extraData;

  _FlightKey(this.uid, SyncQueueEntry entry)
    : operation = entry.operation,
      entityId = entry.entityId,
      extraData = entry.extraData;

  @override
  bool operator ==(Object other) =>
      other is _FlightKey &&
      uid == other.uid &&
      operation == other.operation &&
      entityId == other.entityId &&
      extraData == other.extraData;

  @override
  int get hashCode => Object.hash(uid, operation, entityId, extraData);
}

class _InFlightPush {
  final int revision;
  final List<String>? fields;
  final Future<void> acknowledgement;

  const _InFlightPush(this.revision, this.fields, this.acknowledgement);
}

class _PushOutcome {
  final SyncQueueEntry entry;
  final int revision;
  final Object? error;
  final bool acknowledgeQueueEntry;

  /// The flight that delivered [entry], or null when none did.
  final _InFlightPush? flight;

  const _PushOutcome({
    required this.entry,
    required this.revision,
    this.error,
    required this.acknowledgeQueueEntry,
    this.flight,
  });
}

/// Why the router is holding this device read-only, and so also why a push
/// would be refused. Read from persisted state rather than from [SyncState],
/// which is transient.
enum DeviceLockReason {
  /// A wipe the user confirmed has not finished. The way out is to finish it.
  pendingWipe,

  /// The pottery here belongs to a different account. The way out is for that
  /// account to sign back in, or for the user to erase the device.
  foreignLocalData,
}

class SyncState {
  /// The one failure [errorMessage] carries as a code rather than as the
  /// exception's own text, because the server being out of reach is the
  /// routine offline outcome and the tile has words of its own for it.
  static const unavailableErrorCode = 'unavailable';

  final SyncStatus status;
  final int pendingCount;
  final DateTime? lastSyncedAt;
  final String? errorMessage;

  const SyncState({
    this.status = SyncStatus.disabled,
    this.pendingCount = 0,
    this.lastSyncedAt,
    this.errorMessage,
  });

  /// Omitting [errorMessage] clears it. Callers that are only refreshing a
  /// count must pass a still-relevant reason explicitly.
  SyncState copyWith({
    SyncStatus? status,
    int? pendingCount,
    DateTime? lastSyncedAt,
    String? errorMessage,
  }) {
    return SyncState(
      status: status ?? this.status,
      pendingCount: pendingCount ?? this.pendingCount,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      errorMessage: errorMessage,
    );
  }
}

/// What an explicit erase actually did, so the caller can tell the user.
enum EraseLocalDataResult {
  /// Every local store is gone and the device is unclaimed.
  erased,

  /// Nothing was attempted: a sync or wipe held the device.
  busy,

  /// Nothing was deleted.
  failed,

  /// The rows, the queue, the watermarks and the ownership stamp are gone,
  /// but some photo files are still on disk and the wipe stays owed. Reported
  /// separately because "nothing was deleted" is false here, and the user has
  /// a retry available on the lock screen that finishes it.
  photosSurvived,

  /// Every local store is gone, but the device was not left secured against
  /// the user leaving it — the database key was not replaced, or the transfer
  /// backup that wraps it was not deleted. Reported separately for the same
  /// reason as [photosSurvived]: "nothing was deleted" is false here, and the
  /// retry does both again.
  erasedButNotSecured,
}

/// What a confirmed account deletion actually did. Mirrors
/// [EraseLocalDataResult]: both are destructive actions the user has already
/// confirmed, so both report rather than returning silently.
///
/// The partial outcomes are named separately because "it failed" and "your
/// cloud data is gone but your account is not" are different things to be
/// told, and only one of them is recoverable by trying again.
enum DeleteAllDataResult {
  /// Cloud data, auth account and local data are all gone.
  deleted,

  /// Nothing was attempted: a sync or wipe held the device.
  busy,

  /// Nothing was deleted.
  failed,

  /// The cloud delete stopped part way — a Cloud Storage failure is one way —
  /// so some cloud data may be gone while the auth account and the local copy
  /// are untouched. Not [failed], whose "nothing was deleted" may be false
  /// here; not [deleted], which would leave photos in the bucket. Retrying
  /// finishes it, as every step of the cloud delete is safe to repeat.
  cloudDeleteIncomplete,

  /// The cloud data was deleted but the auth account survived — almost always
  /// because Firebase wants a recent sign-in before it will delete an account.
  /// Signing in again and retrying is what clears it.
  accountSurvived,

  /// The cloud side is gone and the local copy is not. The app is no longer
  /// signed in to anything meaningful, so the local rows are all that is left.
  localDataSurvived,

  /// Both halves survived: the cloud tree is gone, but the auth account and
  /// the copy on this device are both still there. It has its own outcome
  /// rather than collapsing into either one, because each of the two needs a
  /// different action from the user and neither may be left unsaid.
  accountAndLocalDataSurvived,

  /// There was no account, so the local wipe was the whole action — and it
  /// removed every row, the queue, the watermarks and the stamp, leaving only
  /// photo files behind with the wipe still owed. Reported separately from
  /// [failed] because "nothing was deleted" is false here, and separately
  /// from [localDataSurvived] because there is no cloud side to speak of.
  localPhotosSurvived,

  /// The local wipe removed everything it promised to, but could not leave
  /// the device secured against the account leaving it. Separate from
  /// [failed] because nothing survived, and from [localDataSurvived] because
  /// the local copy is gone — only the securing is still owed.
  localErasedButNotSecured,
}

Future<void> _deleteFirebaseAccount() async {
  await FirebaseAuth.instance.currentUser?.delete();
}

/// The clock [SyncNotifier] runs its timers, waits and timestamps on.
///
/// Injectable so a test can put the notifier on a controlled clock instead of
/// the wall clock; production passes nothing and gets the real one, and every
/// default here is the behaviour that shipped.
class SyncClock {
  const SyncClock();

  DateTime now() => DateTime.now();

  /// Debounce before a queued drain fires after an edit.
  Duration get debounceDelay => const Duration(milliseconds: 500);

  /// The bounded wait for an in-flight sync to unwind before a local wipe
  /// runs: at most [wipeSyncMaxPolls] polls, [wipeSyncPollInterval] apart.
  int get wipeSyncMaxPolls => 50;
  Duration get wipeSyncPollInterval => const Duration(milliseconds: 100);

  /// How long Sign Out & Erase gives its final sync before it ends the
  /// session regardless, so an offline or stalled sync never holds sign-out.
  Duration get signOutSyncTimeout => const Duration(seconds: 15);

  Timer runAfter(Duration delay, void Function() callback) =>
      Timer(delay, callback);

  Future<void> sleep(Duration duration) => Future<void>.delayed(duration);
}

class SyncNotifier extends StateNotifier<SyncState> {
  /// Set for the duration of a local wipe so an interrupted one (crash, kill,
  /// failed delete) can be finished before anything is ever pushed again.
  ///
  /// Public for the same reason as [SyncService.localDataOwnerKey]: startup
  /// seeds the read-only lock from it before `runApp`, so the device an owed
  /// wipe holds is locked on the very first frame rather than a beat later.
  static const pendingWipeKey = 'pendingLocalDataWipe';

  final Ref _ref;
  final SyncQueue _queue;
  final SyncService _syncService;

  /// Held only while a run changes local state — staging and dispatching the
  /// queue, or pulling — never while a write awaits server acknowledgement.
  bool _syncing = false;
  bool _wiping = false;

  /// The one live push per entry. A drain that reaches an entry already here
  /// at the same revision and scope attaches to it; any other waits behind
  /// it. A delivered flight stays until its entry has been retired from the
  /// queue, so an overlapping drain cannot send that revision twice.
  final Map<_FlightKey, _InFlightPush> _inFlightPushes = {};

  /// Bumped by every sign-in, sign-out and wipe. A run captures it with its
  /// uid as its [_Session]; once it moves on, nothing that run dispatched
  /// holds up the new session or starts another push.
  int _generation = 0;

  /// The session whose full snapshot is staged, after the full pull that
  /// precedes it, and still awaits the pull that follows its pushes. Until
  /// that pull succeeds, a repeated or forced tap in it is already covered by
  /// the snapshot: it attaches to the snapshot's flights, or sends whatever of
  /// it is still queued, instead of pulling and staging it again, and a forced
  /// request owed meanwhile is answered by the snapshot and the pulls around
  /// it rather than replayed. A failed reachability read or pull leaves it
  /// standing, since what the snapshot has not delivered is still queued; a
  /// new generation makes it stale by itself.
  _Session? _unpulledSnapshot;

  /// Every dispatched drain whose writes have not all settled. The pull waits
  /// for its own session's, because it would read an unacknowledged write's
  /// pending server timestamps as missing; an ended session's writes may never
  /// settle, so they are not waited for.
  final Set<_Drain> _outstandingDrains = {};

  /// The most recent dispatch. It sent everything still queued when it
  /// started, so its answer covers every older drain's entries too, and it is
  /// the one whose outcome is published.
  _Drain? _latestDispatch;

  /// The queue retirement the last delivered entry joined, so the pending
  /// count is refreshed once per retirement rather than once per entry.
  Future<void>? _lastRetirement;

  /// True while a sync that started *before* a wipe is still running. It can
  /// still be inserting rows and downloading photos behind the delete, so the
  /// device is not provably clean and the pending-wipe flag has to outlive it.
  /// Every site that clears the flag has to honour this, not just the wipe
  /// that noticed it.
  bool _staleSyncInFlight = false;

  /// Set when a sync stands down because a push already holds [_syncing], and
  /// carries the mode that was asked for.
  ///
  /// Without it the sign-in sync is simply dropped: a drain only empties the
  /// queue — it never stages a full snapshot, pulls or writes a watermark —
  /// yet it would report the device idle. The mode travels with the debt
  /// because the tile's long-press is the only full pull-and-resync
  /// affordance in the app, and it races a drain scheduled 500ms after any
  /// edit.
  bool _syncOwed = false;

  bool _owedSyncForcesFull = false;

  /// Completed once the owed sync has run, for a caller that has to wait for
  /// it rather than leave it to the run holding [_syncing] — the final sync
  /// before sign-out, which must not end the session under it.
  Completer<void>? _owedSyncPaid;
  bool _queueProcessOwed = false;
  Timer? _processTimer;
  Timer? _photoRetryTimer;
  int? _autoBackfilledGeneration;
  Future<EraseLocalDataResult?>? _wipeInFlight;

  /// Deletes the Firebase account itself.
  ///
  /// The one dependency of this class that was not injected, which left the
  /// branch where the deletion *succeeds* unreachable from any test: building
  /// `FirebaseAuth.instance` needs auth platform channels the test harness
  /// does not provide, so every test saw the requires-recent-login side only.
  /// Production always passes nothing and gets Firebase.
  final Future<void> Function() _deleteAuthAccount;

  final SyncClock _clock;
  final TelemetryService _telemetry;
  final OrphanPhotoSweeper _orphanSweeper;
  final FutureOr<void> Function(String uid, bool Function() canContinue)?
  _onSyncCompleted;
  SyncStatus? _lastReportedSyncStatus;

  @override
  set state(SyncState value) {
    super.state = value;
    if (_lastReportedSyncStatus != value.status) {
      _lastReportedSyncStatus = value.status;
      unawaited(_telemetry.setCustomKey('sync_status', value.status.name));
    }
  }

  SyncNotifier(
    this._ref,
    this._queue,
    this._syncService, {
    Future<void> Function()? deleteAuthAccount,
    SyncClock? clock,
    TelemetryService? telemetry,
    OrphanPhotoSweeper? orphanSweeper,
    FutureOr<void> Function(String uid, bool Function() canContinue)?
    onSyncCompleted,
  }) : _deleteAuthAccount = deleteAuthAccount ?? _deleteFirebaseAccount,
       _clock = clock ?? const SyncClock(),
       _telemetry = telemetry ?? TelemetryService(),
       _orphanSweeper = orphanSweeper ?? _ref.read(orphanPhotoSweeperProvider),
       _onSyncCompleted = onSyncCompleted,
       super(const SyncState()) {
    _ref.listen<AuthState>(authProvider, (prev, next) {
      if (prev?.uid != next.uid) {
        _generation++;
        if (prev?.uid != null) _clearOwedWork();
      }
      if (next.isSignedIn && prev?.uid != next.uid) {
        _onAuthChanged(next.uid!);
      } else if (!next.isSignedIn) {
        _clearOwedWork();
        state = const SyncState(status: SyncStatus.disabled);
        // Signed out or local-only: finish a wipe that never completed, so the
        // app does not sit on the previous account's pieces.
        unawaited(_finishInterruptedWipe());
      }
    }, fireImmediately: true);
    unawaited(_refreshPersistedDeviceState());
  }

  /// Re-reads everything the read-only lock is derived from, so the providers
  /// the router watches agree with what is actually on disk.
  Future<void> _refreshPersistedDeviceState() async {
    _publishLocalDataOwner(await _syncService.getLocalDataOwner());
    _publishDeviceContested(await _syncService.getDeviceContested());
    final prefs = await SharedPreferences.getInstance();
    _publishPendingWipe(prefs.getBool(pendingWipeKey) == true);
    if (!mounted) return;
    _ref.read(accountDeletionOwedProvider.notifier).state = prefs.getString(
      SyncService.accountDeletionOwedKey,
    );
  }

  Future<void> _onAuthChanged(String uid) async {
    // Before this uid can push anything, make sure no earlier account's data
    // is still lying around from a wipe that was cut short.
    await _finishInterruptedWipe();
    if (!mounted || _wiping || _ref.read(authProvider).uid != uid) return;
    state = state.copyWith(status: SyncStatus.idle);
    await _refreshPendingCount();
    if (!mounted || _wiping || _ref.read(authProvider).uid != uid) return;
    await syncNow();
  }

  /// Photo files can remain unsent after their best-effort queue attempt.
  /// Count those persisted rows too, once per file even while it is queued.
  Future<int> _pendingCount() async {
    final photoIds = await _syncService.pendingPhotoUploadIds();
    final queued = await _queue.getAll();
    final queuedPhotoIds = {
      for (final entry in queued)
        if (entry.operation == SyncOperation.pushPhotoFile) entry.entityId,
    };
    return queued.length + photoIds.difference(queuedPhotoIds).length;
  }

  Future<void> _refreshPendingCount({_Session? session}) async {
    if (session != null && !_canContinue(session)) return;
    final count = await _pendingCount();
    if (!mounted || _wiping) return;
    if (session != null && !_canContinue(session)) return;
    final reason = state.status == SyncStatus.error ? state.errorMessage : null;
    state = state.copyWith(pendingCount: count, errorMessage: reason);
  }

  String _failureReason(Object error) =>
      error is FirebaseException && error.code == SyncState.unavailableErrorCode
      ? SyncState.unavailableErrorCode
      : error.toString();

  void scheduleProcessQueue() {
    if (_wiping) return;
    // Publish the persisted edit before waiting for the debounce or network.
    // An offline Firestore write can remain in flight until reconnection.
    unawaited(_refreshPendingCount());
    _processTimer?.cancel();
    _processTimer = _clock.runAfter(_clock.debounceDelay, () {
      _pushQueue();
    });
  }

  Future<void> _pushQueue() async {
    if (_wiping) return;
    if (_syncing) {
      _queueProcessOwed = true;
      return;
    }
    final auth = _ref.read(authProvider);
    if (!auth.isSignedIn || auth.uid == null) return;
    final _Session session = (uid: auth.uid!, generation: _generation);

    _syncing = true;
    Future<Object?>? acknowledged;
    try {
      if (!await _claimOrBlock(session)) {
        await _syncService.checkServerReachability(session.uid);
        if (_canContinue(session)) {
          state = state.copyWith(status: SyncStatus.syncing);
          final entries = await _queue.getAll();
          if (_canContinue(session)) {
            acknowledged = _dispatch(session, entries);
          }
        }
      }
    } catch (e, st) {
      await _publishFailure(
        e,
        st,
        session: session,
        context: 'sync.push_queue',
      );
    } finally {
      _releaseSyncing();
    }
    if (acknowledged != null) {
      final drainFailure = await acknowledged;
      await _refreshPendingCount(session: session);
      if (_canContinue(session) && _latestDispatch?.settled == acknowledged) {
        if (drainFailure != null) {
          state = state.copyWith(
            status: SyncStatus.error,
            errorMessage: _failureReason(drainFailure),
          );
        } else if (!_syncing && !_syncOwed) {
          // A successful drain resolves the previous failure, but it does not
          // move Last synced. That promise requires the captured pushes, the
          // authoritative pull and required photo metadata to all succeed.
          state = state.copyWith(status: SyncStatus.idle);
        }
      }
    }
    await _payOwedSync();
  }

  void _rescheduleOwedQueue() {
    if (!_queueProcessOwed) return;
    _queueProcessOwed = false;
    // Only repay a debounce that actually fired while busy. Retained failures
    // alone must not start an endless retry loop while the device is offline.
    if (mounted && !_wiping) scheduleProcessQueue();
  }

  void _clearOwedWork() {
    _processTimer?.cancel();
    _photoRetryTimer?.cancel();
    _photoRetryTimer = null;
    _queueProcessOwed = false;
    _syncOwed = false;
    _owedSyncForcesFull = false;
    final paid = _owedSyncPaid;
    _owedSyncPaid = null;
    if (paid != null && !paid.isCompleted) {
      paid.complete();
    }
  }

  /// Schedules a single retry timer derived from the earliest persisted
  /// `nextRetryAt` among failed photo backup rows (never using a shared batch
  /// counter). Cancelled on sign-out, wipe, dispose, or when no failed uploads
  /// remain.
  Future<void> _schedulePhotoRetry(_Session session) async {
    if (!_canContinue(session)) return;
    _photoRetryTimer?.cancel();
    DateTime? earliest;
    try {
      earliest = await _syncService.earliestFailedPhotoRetryAt();
    } catch (_) {
      // Lightweight mocks in isolated tests may not stub earliestFailedPhotoRetryAt.
      earliest = null;
    }
    if (!_canContinue(session)) return;
    final now = _clock.now();
    final Duration delay;
    if (earliest != null) {
      final remaining = earliest.difference(now);
      delay = remaining.isNegative ? Duration.zero : remaining;
    } else {
      delay = SyncService.photoRetryBackoff.first;
    }
    _photoRetryTimer = _clock.runAfter(delay, () {
      if (!_canContinue(session)) return;
      unawaited(retryPendingPhotoUploads());
    });
  }

  Future<void> _cancelPhotoRetryIfNoneFailed(_Session session) async {
    if (!_canContinue(session)) return;
    try {
      final earliest = await _syncService.earliestFailedPhotoRetryAt();
      if (earliest == null) {
        _photoRetryTimer?.cancel();
        _photoRetryTimer = null;
      }
    } catch (_) {}
  }

  /// Retries pending/failed photo uploads. Timer wakeups (`forceRetry: false`)
  /// respect persisted `photo_backup_states.nextRetryAt` via
  /// `getDueRetryPhotoIds`; `AppLifecycleState.resumed` passes
  /// `forceRetry: true` to retry immediately.
  Future<void> retryPendingPhotoUploads({bool forceRetry = false}) async {
    if (_wiping || _syncing) return;
    final auth = _ref.read(authProvider);
    if (!auth.isSignedIn || auth.uid == null) return;
    final _Session session = (uid: auth.uid!, generation: _generation);
    if (forceRetry) {
      _photoRetryTimer?.cancel();
      _photoRetryTimer = null;
      final pendingIds = await _syncService.pendingPhotoUploadIds();
      if (!_canContinue(session) || pendingIds.isEmpty) return;
      await syncNow();
      return;
    }

    Set<String> dueIds;
    try {
      dueIds = await _syncService.getDueRetryPhotoIds(_clock.now());
    } catch (_) {
      dueIds = await _syncService.pendingPhotoUploadIds();
    }
    if (!_canContinue(session)) return;
    if (dueIds.isEmpty) {
      DateTime? earliest;
      try {
        earliest = await _syncService.earliestFailedPhotoRetryAt();
      } catch (_) {
        earliest = null;
      }
      if (earliest != null && _canContinue(session)) {
        await _schedulePhotoRetry(session);
      }
      return;
    }
    await syncNow();
  }

  /// Runs a non-blocking automatic backfill pass once per signed-in session
  /// under `_syncing`, so upgraded libraries verify existing cloud URLs and
  /// unreadable `cloudUrl == null` files heal or transition to `unrecoverable`.
  Future<void> runAutoBackfillIfNeeded() async {
    if (_wiping || _syncing) return;
    final auth = _ref.read(authProvider);
    if (!auth.isSignedIn || auth.uid == null) return;
    final _Session session = (uid: auth.uid!, generation: _generation);
    if (_autoBackfilledGeneration == session.generation) return;
    _autoBackfilledGeneration = session.generation;

    _syncing = true;
    try {
      if (await _claimOrBlock(session)) return;
      final result = await _syncService.runPhotoBackupBackfill(
        session.uid,
        forceRetry: false,
        now: _clock.now(),
        canContinue: () => _canContinue(session),
      );
      if (_canContinue(session)) {
        await _refreshPendingCount(session: session);
        if (result.failed > 0) {
          unawaited(_schedulePhotoRetry(session));
        } else {
          unawaited(_cancelPhotoRetryIfNoneFailed(session));
        }
      }
    } catch (e, st) {
      if (_canContinue(session)) {
        unawaited(
          _telemetry.recordNonFatal(e, st, context: 'sync.auto_backfill'),
        );
      }
    } finally {
      _releaseSyncing();
    }
    await _payOwedSync();
  }

  /// Pulls remote state first via `syncNow(forceFullSync: true)`, then runs an
  /// isolate-offloaded backup verification and backfill pass under `_syncing`
  /// (bypassing retry backoff) so wipes, deletes, and concurrent syncs can
  /// never race with backfill.
  Future<void> verifyAndBackUpAll() async {
    final auth = _ref.read(authProvider);
    if (!auth.isSignedIn || auth.uid == null) {
      state = const SyncState(status: SyncStatus.disabled);
      return;
    }
    if (_wiping || _syncing) return;
    _photoRetryTimer?.cancel();
    _photoRetryTimer = null;
    final _Session session = (uid: auth.uid!, generation: _generation);

    // Pull first so newer remote edits land before backfill inspects or
    // uploads any local photos.
    await syncNow(forceFullSync: true);
    if (!_canContinue(session) || _syncing || _wiping) return;

    _syncing = true;
    try {
      if (await _claimOrBlock(session)) return;
      await _syncService.checkServerReachability(session.uid);
      if (!_canContinue(session)) return;
      state = state.copyWith(status: SyncStatus.syncing);
      final result = await _syncService.runPhotoBackupBackfill(
        session.uid,
        forceRetry: true,
        now: _clock.now(),
        canContinue: () => _canContinue(session),
      );
      if (!_canContinue(session)) return;
      final pendingCount = await _pendingCount();
      if (!_canContinue(session)) return;
      state = state.copyWith(
        status: SyncStatus.idle,
        pendingCount: pendingCount,
      );
      if (result.failed > 0) {
        unawaited(_schedulePhotoRetry(session));
      } else {
        unawaited(_cancelPhotoRetryIfNoneFailed(session));
      }
    } catch (e, st) {
      await _publishFailure(
        e,
        st,
        session: session,
        context: 'sync.verify_and_backup_all',
      );
    } finally {
      _releaseSyncing();
    }
    await _payOwedSync();
  }

  /// Runs a sync that stood down earlier, in the mode it asked for.
  Future<void> _payOwedSync() async {
    if (_wiping) {
      _clearOwedWork();
      return;
    }
    if (!_syncOwed) {
      final paid = _owedSyncPaid;
      _owedSyncPaid = null;
      if (paid != null && !paid.isCompleted) {
        paid.complete();
      }
      return;
    }
    _syncOwed = false;
    final forced = _owedSyncForcesFull;
    _owedSyncForcesFull = false;
    final paid = _owedSyncPaid;
    _owedSyncPaid = null;
    try {
      await syncNow(forceFullSync: forced);
    } finally {
      // A payment that stood down again is owed once more, and so is its
      // waiter; otherwise the sync it was waiting for has run.
      if (paid != null) {
        if (_syncOwed && !_wiping && _owedSyncPaid == null) {
          _owedSyncPaid = paid;
        } else if (!paid.isCompleted) {
          paid.complete();
        }
      }
    }
  }

  /// Runs [syncNow] and waits for it, including when another run holds
  /// [_syncing]: [syncNow] would stand down and owe itself to that run, so
  /// this waits for the run to pay it.
  Future<void> _syncNowAndWait() {
    if (_wiping) return Future<void>.value();
    if (!_syncing) return syncNow();
    _syncOwed = true;
    return (_owedSyncPaid ??= Completer<void>()).future;
  }

  /// Gives whatever is still queued — an edit inside the debounce window,
  /// work queued while offline or after an error, a photo file not yet
  /// uploaded — one last chance to reach the cloud while the session can
  /// still write, before sign-out destroys it.
  ///
  /// Bounded by [SyncClock.signOutSyncTimeout] and never throws: an offline,
  /// failing or stalled sync gives way, and sign-out goes ahead with the
  /// warning the user already confirmed. A sync still running when the bound
  /// passes is the in-flight sync [signOutAndWipeLocalData] already handles.
  Future<void> _finalSyncBeforeSignOut() async {
    final auth = _ref.read(authProvider);
    if (!auth.isSignedIn || auth.uid == null) return;
    final settled = Completer<void>();
    void settle() {
      if (!settled.isCompleted) settled.complete();
    }

    final deadline = _clock.runAfter(_clock.signOutSyncTimeout, settle);
    unawaited(
      _syncNowAndWait()
          .catchError((Object e, StackTrace st) {
            debugPrint('SyncNotifier: final sync before sign-out failed: $e');
            unawaited(
              _telemetry.recordNonFatal(
                e,
                st,
                context: 'sync.final_sync_before_sign_out',
              ),
            );
          })
          .whenComplete(settle),
    );
    await settled.future;
    deadline.cancel();
  }

  Future<void> syncNow({bool forceFullSync = false}) async {
    final auth = _ref.read(authProvider);
    if (!auth.isSignedIn || auth.uid == null) {
      state = const SyncState(status: SyncStatus.disabled);
      return;
    }
    if (_wiping) return;
    if (_syncing) {
      // Stand down, but remember the debt so the sync is not lost. A forced
      // request must be replayed as forced, never quietly downgraded.
      _syncOwed = true;
      _owedSyncForcesFull = _owedSyncForcesFull || forceFullSync;
      return;
    }
    _syncing = true;
    unawaited(
      _telemetry.logBreadcrumb(
        'sync.trigger',
        attributes: {'mode': forceFullSync ? 'full' : 'incremental'},
      ),
    );

    final uid = auth.uid!;
    final _Session session = (uid: uid, generation: _generation);
    var dispatched = false;
    try {
      dispatched = await _stageAndDispatch(
        session,
        forceFullSync: forceFullSync,
      );
    } catch (e, st) {
      await _publishFailure(e, st, session: session, context: 'sync.sync_now');
    } finally {
      _releaseSyncing();
    }
    if (dispatched && _canContinue(session)) {
      await _pullOnceSettled(session, forceFullSync: forceFullSync);
    }
    await _payOwedSync();
  }

  Future<bool> _stageAndDispatch(
    _Session session, {
    required bool forceFullSync,
  }) async {
    final uid = session.uid;
    if (await _claimOrBlock(session)) return false;
    final pullInFull =
        forceFullSync || await _syncService.getLastPulledAt(uid) == null;
    if (!_canContinue(session)) return false;

    await _syncService.checkServerReachability(uid);
    if (!_canContinue(session)) return false;
    state = state.copyWith(status: SyncStatus.syncing);

    if (pullInFull && _unpulledSnapshot != session) {
      // A full sync pulls before it stages its snapshot, and the snapshot
      // leaves out everything that pull found in the cloud. A snapshot push
      // is stamped with the server's time whenever it lands, so a copy of a
      // row the cloud already holds — out of date now, or by the time a
      // dropped connection lets it through — would replace newer edits on
      // every other device. What the pull found is the cloud's copy here or
      // has queued work of its own; the snapshot uploads what the cloud
      // lacks. Edits made here are queued as they happen, so they count as
      // waiting offline without the snapshot.
      final inCloud = await _syncService.pullAll(uid);
      if (!_canContinue(session)) return false;
      final uploadEntries = await _syncService.fullUploadEntries(uid);
      if (!_canContinue(session)) return false;
      await _queue.enqueueMissing([
        for (final entry in uploadEntries)
          if (!inCloud.contains(entry)) entry,
      ]);
      if (!_canContinue(session)) return false;
      _unpulledSnapshot = session;
      await _refreshPendingCount(session: session);
      if (!_canContinue(session)) return false;
    }

    // A photo file an earlier attempt could not upload is retried from its
    // local row, which is its durable record, through the same single-flight
    // lanes as the queue rather than holding the sync while Storage retries.
    final entries = {...await _queue.getAll()};
    if (!_canContinue(session)) return false;
    for (final photoId in await _syncService.pendingPhotoUploadIds()) {
      entries.add(
        SyncQueueEntry(
          operation: SyncOperation.pushPhotoFile,
          entityId: photoId,
        ),
      );
    }
    if (!_canContinue(session)) return false;
    unawaited(_dispatch(session, entries));
    return true;
  }

  /// The authoritative pull and the verdict on the whole sync, once every
  /// write this session dispatched has settled — this run's and those of any
  /// drain that overlapped it, whose pending server timestamps the pull would
  /// read as missing. The verdict is the latest dispatch's answer, which
  /// covers this run's entries and every overlapping drain's. It takes
  /// [_syncing] again because it writes local rows, which a wipe waits on; a
  /// run that finds it held owes the sync instead.
  ///
  /// The pull is incremental: a full sync pulled in full before it staged its
  /// snapshot, in this run or the earlier one in this session that set
  /// [_unpulledSnapshot]. It is what records that this device has pulled.
  Future<void> _pullOnceSettled(
    _Session session, {
    required bool forceFullSync,
  }) async {
    Object? drainFailure;
    while (true) {
      if (!_canContinue(session)) return;
      final latest = _latestDispatch!;
      drainFailure = await latest.settled;
      final pending = [
        for (final drain in _outstandingDrains)
          if (drain.session == session) drain.settled,
      ];
      if (pending.isEmpty && latest == _latestDispatch) break;
      await Future.wait(pending);
    }
    if (!_canContinue(session)) return;
    if (_syncing) {
      _syncOwed = true;
      _owedSyncForcesFull =
          _owedSyncForcesFull ||
          (forceFullSync && _unpulledSnapshot == session);
      return;
    }
    _syncing = true;
    try {
      if (await _claimOrBlock(session)) return;
      await _refreshPendingCount(session: session);
      if (!_canContinue(session)) return;
      state = state.copyWith(status: SyncStatus.syncing);
      await _syncService.pullChangedSince(session.uid);
      if (!_canContinue(session)) return;
      if (_unpulledSnapshot == session) {
        _owedSyncForcesFull = false;
        _unpulledSnapshot = null;
      }

      final pendingPhotos = await _syncService.pendingPhotoUploadIds();
      final pendingCount = await _pendingCount();
      if (!_canContinue(session)) return;
      if (drainFailure == null && pendingPhotos.isEmpty) {
        state = SyncState(
          status: SyncStatus.idle,
          pendingCount: pendingCount,
          lastSyncedAt: _clock.now(),
        );
      } else if (drainFailure != null) {
        state = SyncState(
          status: SyncStatus.error,
          pendingCount: pendingCount,
          lastSyncedAt: state.lastSyncedAt,
          errorMessage: _failureReason(drainFailure),
        );
      } else {
        state = SyncState(
          status: SyncStatus.idle,
          pendingCount: pendingCount,
          lastSyncedAt: state.lastSyncedAt,
        );
      }
      unawaited(_telemetry.setCustomKey('sync_pending_count', pendingCount));
      unawaited(
        _telemetry.setCustomKey('sync_pending_photos', pendingPhotos.length),
      );
      unawaited(
        _telemetry.logBreadcrumb(
          'sync.outcome',
          attributes: {
            'status': state.status.name,
            'pending': '$pendingCount',
            'pending_photos': '${pendingPhotos.length}',
          },
        ),
      );
      final onSyncCompleted = _onSyncCompleted;
      if (onSyncCompleted != null && _canContinue(session)) {
        unawaited(
          Future<void>.sync(
            () => onSyncCompleted(session.uid, () => _canContinue(session)),
          ).catchError((Object _) {}),
        );
      }
    } catch (e, st) {
      await _publishFailure(e, st, session: session, context: 'sync.pull');
    } finally {
      _releaseSyncing();
    }
  }

  void _releaseSyncing() {
    _staleSyncInFlight = false;
    _publishStaleSyncBlockingWipe(false);
    _syncing = false;
    _rescheduleOwedQueue();
  }

  Future<void> _publishFailure(
    Object error,
    StackTrace stackTrace, {
    required _Session session,
    required String context,
  }) async {
    if (!_canContinue(session)) return;
    debugPrint('SyncNotifier: sync failed: $error');
    final count = await _pendingCount();
    if (!_canContinue(session)) return;
    state = state.copyWith(
      status: SyncStatus.error,
      pendingCount: count,
      errorMessage: _failureReason(error),
    );
    unawaited(_telemetry.recordNonFatal(error, stackTrace, context: context));
  }

  /// Whether [session] is still this device's: no sign-in, sign-out or wipe
  /// since the run that captured it began. A run whose session ended while
  /// its writes were in the air publishes nothing, pulls nothing and starts
  /// no further push.
  bool _isCurrent(_Session session) =>
      mounted && session.generation == _generation;

  bool _canContinue(_Session session) => _isCurrent(session) && !_wiping;

  /// Starts every entry in its entity lane and returns without waiting on
  /// the server, so the caller can release [_syncing]. Anything it started
  /// stops the spinner: the durable queue keeps that work visible as waiting
  /// to back up, without pretending the writes reached the cloud.
  ///
  /// The returned future settles once each entry has been acknowledged and
  /// retired from the queue or has exhausted its retries: `null` when every
  /// one reached the cloud, and otherwise the last failure. That answer is
  /// what lets a run publish its own outcome, and withhold the `lastSyncedAt`
  /// stamp, without inferring anything from a status left by an earlier run.
  ///
  /// Operations for one logical entity stay ordered; independent entities do
  /// not sit behind a slow deletion or write. Each lane swallows the previous
  /// outcome before starting its next entry so one failed operation does not
  /// prevent later durable work from being attempted.
  ///
  /// Two outcomes deliberately do not count as a failure, because the work
  /// remains visible as pending: a photo file upload, counted from its local
  /// row and retried from there by the next [syncNow]; and an entry that
  /// pushed successfully but was edited again while in flight, which stays
  /// queued at its newer revision and is sent by the drain that edit
  /// scheduled.
  Future<Object?> _dispatch(
    _Session session,
    Iterable<SyncQueueEntry> entries,
  ) {
    if (!_canContinue(session)) return Future<Object?>.value();
    final laneTails = <String, Future<void>>{};
    final outcomes = <Future<Object?>>[];
    for (final entry in entries) {
      final lane = _pushLane(entry);
      final predecessor = laneTails[lane] ?? Future<void>.value();
      final pushed = predecessor.then((_) => _pushQueuedEntry(session, entry));
      laneTails[lane] = pushed.then<void>((_) {}, onError: (_) {});
      outcomes.add(pushed.then((outcome) => _retire(session, outcome)));
    }
    final settled = outcomes.isEmpty
        ? Future<Object?>.value()
        : Future.wait(
            outcomes,
          ).then((failures) => failures.nonNulls.lastOrNull);
    final _Drain drain = (session: session, settled: settled);
    _latestDispatch = drain;
    if (outcomes.isEmpty) return settled;
    if (_canContinue(session)) state = state.copyWith(status: SyncStatus.idle);

    _outstandingDrains.add(drain);
    unawaited(settled.whenComplete(() => _outstandingDrains.remove(drain)));
    return settled;
  }

  /// Retires [outcome]'s entry as soon as its own push settles, not when its
  /// whole drain does — a delivered entry left queued behind a slower sibling
  /// is counted as waiting and sent again after a restart — then lets go of
  /// the flight that delivered it. Answers with the entry's failure, if any.
  Future<Object?> _retire(_Session session, _PushOutcome outcome) async {
    if (outcome.acknowledgeQueueEntry && _canContinue(session)) {
      final retirement = _queue.acknowledgeAll({
        outcome.entry: outcome.revision,
      });
      final refreshCount = retirement != _lastRetirement;
      _lastRetirement = retirement;
      try {
        await retirement;
      } catch (e, st) {
        // Whatever could not be retired stays queued and is sent again.
        unawaited(
          _telemetry.recordNonFatal(e, st, context: 'sync.queue_retire'),
        );
        return e;
      }
      if (refreshCount && _canContinue(session)) {
        unawaited(_refreshPendingCount(session: session));
      }
    }
    final key = _FlightKey(session.uid, outcome.entry);
    if (outcome.flight != null &&
        identical(_inFlightPushes[key], outcome.flight)) {
      _inFlightPushes.remove(key);
    }
    return outcome.error;
  }

  String _pushLane(SyncQueueEntry entry) => switch (entry.operation) {
    SyncOperation.pushPiece ||
    SyncOperation.pushPieceGlazes ||
    SyncOperation.pushPieceTags ||
    SyncOperation.deletePiece => 'piece:${entry.entityId}',
    SyncOperation.pushPhoto ||
    SyncOperation.pushPhotoFile ||
    SyncOperation.deletePhoto => 'photo:${entry.entityId}',
    SyncOperation.pushClay => 'material:clays:${entry.entityId}',
    SyncOperation.pushGlaze => 'material:glazes:${entry.entityId}',
    SyncOperation.pushTag => 'material:tags:${entry.entityId}',
    SyncOperation.deleteMaterial =>
      'material:${entry.extraData ?? 'clays'}:${entry.entityId}',
  };

  Future<_PushOutcome> _pushQueuedEntry(
    _Session session,
    SyncQueueEntry entry,
  ) async {
    final revision = _queue.revisionOf(entry);
    final fields = _queue.fieldsOwed(entry);
    // A lane whose session has ended starts nothing more: the device may have
    // been wiped under it, and a push read from the emptied copy would delete
    // what the account backed up. The entry is left for its own session.
    final skipped = _PushOutcome(
      entry: entry,
      revision: revision,
      acknowledgeQueueEntry: false,
    );
    if (entry.operation == SyncOperation.pushPhotoFile) {
      if (!_canContinue(session)) return skipped;
      final flight = _singleFlightPush(session, entry, revision, fields);
      try {
        await flight.acknowledgement;
      } catch (e, st) {
        if (!_canContinue(session)) return skipped;
        debugPrint(
          'SyncNotifier: photo file upload failed (will retry with backoff): $e',
        );
        unawaited(
          _telemetry.recordNonFatal(
            e,
            st,
            context: 'photo.upload',
            attributes: {'operation': entry.operation.name},
          ),
        );
        unawaited(_schedulePhotoRetry(session));
        return _PushOutcome(
          entry: entry,
          revision: revision,
          acknowledgeQueueEntry: true,
        );
      }
      unawaited(_cancelPhotoRetryIfNoneFailed(session));
      return _PushOutcome(
        entry: entry,
        revision: revision,
        acknowledgeQueueEntry: true,
        flight: flight,
      );
    }

    Object? lastError;
    StackTrace? lastStackTrace;
    for (var attempt = 0; attempt < 3; attempt++) {
      if (!_canContinue(session)) return skipped;
      final flight = _singleFlightPush(session, entry, revision, fields);
      try {
        await flight.acknowledgement;
        return _PushOutcome(
          entry: entry,
          revision: revision,
          acknowledgeQueueEntry: true,
          flight: flight,
        );
      } catch (e, st) {
        if (!_canContinue(session)) return skipped;
        debugPrint('SyncNotifier: retry $attempt for ${entry.operation}: $e');
        lastError = e;
        lastStackTrace = st;
        if (attempt < 2) {
          await _clock.sleep(Duration(seconds: 1 << attempt));
        }
      }
    }
    if (lastError != null) {
      final isPhotoDelete =
          entry.operation == SyncOperation.deletePhoto ||
          entry.operation == SyncOperation.deletePiece;
      unawaited(
        _telemetry.recordNonFatal(
          lastError,
          lastStackTrace,
          context: isPhotoDelete
              ? 'sync.cloud_photo_delete'
              : 'sync.push_entry',
          attributes: {'operation': entry.operation.name},
        ),
      );
    }
    return _PushOutcome(
      entry: entry,
      revision: revision,
      error: lastError,
      acknowledgeQueueEntry: false,
    );
  }

  /// Starts [entry]'s push of [fields] at [revision], or returns the flight
  /// already carrying that revision and those fields: an entry is never sent
  /// again while the future that sent it is alive. A different revision or
  /// scope waits for the one in the air, because that acknowledgement cannot
  /// speak for data edited after its push captured its revision, nor for
  /// fields it did not send, and the two writes must not overlap.
  _InFlightPush _singleFlightPush(
    _Session session,
    SyncQueueEntry entry,
    int revision,
    List<String>? fields,
  ) {
    final key = _FlightKey(session.uid, entry);
    final existing = _inFlightPushes[key];
    if (existing != null &&
        existing.revision == revision &&
        listEquals(existing.fields, fields)) {
      return existing;
    }

    final predecessor =
        existing?.acknowledgement.then<void>((_) {}, onError: (_) {}) ??
        Future<void>.value();
    final flight = _InFlightPush(
      revision,
      fields,
      predecessor.then((_) {
        if (!_canContinue(session)) {
          throw StateError('the session that queued this push has ended');
        }
        return _processEntry(session.uid, entry, fields);
      }),
    );
    _inFlightPushes[key] = flight;
    // A failed flight leaves at once so a retry can start a fresh one; a
    // delivered one stays until its entry has been retired from the queue.
    flight.acknowledgement.then<void>(
      (_) {},
      onError: (_) {
        if (identical(_inFlightPushes[key], flight)) {
          _inFlightPushes.remove(key);
        }
      },
    );
    return flight;
  }

  Future<void> _processEntry(
    String uid,
    SyncQueueEntry entry,
    List<String>? fields,
  ) async {
    switch (entry.operation) {
      case SyncOperation.pushPiece:
        await _syncService.pushPiece(uid, entry.entityId, fields: fields);
      case SyncOperation.pushPhoto:
        await _syncService.pushPhoto(uid, entry.entityId);
      case SyncOperation.pushPhotoFile:
        await _syncService.uploadPhotoFile(uid, entry.entityId);
      case SyncOperation.pushClay:
        await _syncService.pushClay(uid, entry.entityId, fields: fields);
      case SyncOperation.pushGlaze:
        await _syncService.pushGlaze(uid, entry.entityId, fields: fields);
      case SyncOperation.pushTag:
        await _syncService.pushTag(uid, entry.entityId, fields: fields);
      case SyncOperation.pushPieceGlazes:
        await _syncService.pushPieceGlazes(uid, entry.entityId);
      case SyncOperation.pushPieceTags:
        await _syncService.pushPieceTags(uid, entry.entityId);
      case SyncOperation.deletePiece:
        await _syncService.pushPieceDeletion(uid, entry.entityId);
      case SyncOperation.deletePhoto:
        await _syncService.pushPhotoDeletion(
          uid,
          entry.entityId,
          pieceId: entry.pieceId,
        );
      case SyncOperation.deleteMaterial:
        final collection = entry.extraData ?? 'clays';
        await _syncService.pushDeletion(uid, collection, entry.entityId);
    }
  }

  /// Signs the account out of this device and destroys its local data.
  ///
  /// Sign-out is destructive by design. Whatever survives it is staged into
  /// the *next* account's cloud tree on that account's first sync, so "sign
  /// out" and "wipe" cannot be separated. Callers must warn the
  /// user first — see `SettingsScreen._confirmSignOut`.
  ///
  /// [endSession] drops the Firebase/Google session and runs *before* the
  /// wipe: if the process dies in between, the device comes back signed out
  /// with the pending-wipe flag set, which locks it read-only at the router.
  /// The lock screen finishes the wipe — see [retryOwedWipe] — and nothing
  /// can push until it has.
  ///
  /// Before any of that, while the session can still write, it makes one
  /// bounded attempt to back up what is still queued — see
  /// [_finalSyncBeforeSignOut]. Nothing is flagged or dropped until that
  /// attempt has finished or given way, so a process killed during it comes
  /// back signed in with the pottery untouched.
  Future<void> signOutAndWipeLocalData(
    Future<void> Function() endSession,
  ) async {
    // The final sync sends everything queued, so a pending debounce has
    // nothing left to do.
    _processTimer?.cancel();
    await _finalSyncBeforeSignOut();
    _generation++;
    _clearOwedWork();
    _wiping = true;
    try {
      await _orphanSweeper.pauseDuring(() async {
        // The flag goes down first, before anything else can fail or be killed.
        // It has to cover dropping the session and the drain below, not just the
        // delete: a process killed anywhere past this line comes back with the
        // wipe still owed, and nothing may push until it is done.
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(pendingWipeKey, true);

        try {
          await endSession();
        } catch (e, st) {
          debugPrint('SyncNotifier: ending the session failed: $e');
          unawaited(
            _telemetry.recordNonFatal(
              e,
              st,
              context: 'sync.sign_out_end_session',
            ),
          );
        }

        // Let an in-flight sync unwind — its session is gone, so it fails fast —
        // rather than letting its writes land after the tables are emptied.
        for (var i = 0; i < _clock.wipeSyncMaxPolls && _syncing; i++) {
          await _clock.sleep(_clock.wipeSyncPollInterval);
        }

        // A sync that outlived the wait can still be inserting rows and writing
        // photo files behind the delete, so the device is not provably clean.
        // Wipe anyway, but keep the flag: nothing may clear it until that sync
        // is gone and a later wipe has run clean.
        if (_syncing) {
          _staleSyncInFlight = true;
          _publishStaleSyncBlockingWipe(true);
          unawaited(
            _telemetry.logBreadcrumb('sync.wipe_delayed_by_stale_sync'),
          );
        }

        await _wipeLocalData();
      });
      state = const SyncState(status: SyncStatus.disabled, pendingCount: 0);
    } catch (e, st) {
      unawaited(
        _telemetry.recordNonFatal(
          e,
          st,
          context: 'sync.sign_out_wipe_failed',
          skipIfOffline: false,
        ),
      );
      await _publishOwedWipe();
      rethrow;
    } finally {
      _wiping = false;
    }
  }

  /// Ends the session of an account that does not own this device, without
  /// touching the data.
  ///
  /// Sign-out is destructive because the local pottery is *yours* — that is
  /// ruling 1. On a device standing refused for another account, none of it
  /// is, so wiping here would destroy the owner's work on their behalf. This
  /// is the "sign in as the owner" way out of the read-only lock: drop the
  /// session, keep everything, and let the owner sign in.
  Future<void> endForeignSession(Future<void> Function() endSession) async {
    _generation++;
    _clearOwedWork();
    try {
      await endSession();
    } catch (e, st) {
      debugPrint('SyncNotifier: ending the foreign session failed: $e');
      unawaited(
        _telemetry.recordNonFatal(e, st, context: 'sync.end_foreign_session'),
      );
    }
    state = const SyncState(status: SyncStatus.disabled);
  }

  /// Erases what this device still holds, at the user's explicit request.
  ///
  /// This is the deliberate way out of both locked states, and it destroys
  /// data, so it must only ever be reached from a confirmation the user
  /// answered — `DeviceLockedScreen._eraseDevice`, the single surface that
  /// owns it. Both states lock the router, so Settings is not reachable on a
  /// device in either one.
  /// A destructive action the user has already confirmed never ends in
  /// silence, so this reports what happened rather than returning void.
  Future<EraseLocalDataResult> eraseLocalDataNow() async {
    if (_syncing || _wiping) {
      debugPrint('SyncNotifier: explicit erase refused, the device is busy');
      return EraseLocalDataResult.busy;
    }
    _clearOwedWork();
    _wiping = true;
    try {
      await _wipeLocalData();
      state = const SyncState(status: SyncStatus.idle, pendingCount: 0);
    } on LocalPhotoWipeException catch (e, st) {
      await _recordFailedWipe('explicit erase', 'explicit_erase', e, st);
      return EraseLocalDataResult.photosSurvived;
    } on LocalDeviceNotSecuredException catch (e, st) {
      await _recordFailedWipe('explicit erase', 'explicit_erase', e, st);
      return EraseLocalDataResult.erasedButNotSecured;
    } catch (e, st) {
      await _recordFailedWipe('explicit erase', 'explicit_erase', e, st);
      return EraseLocalDataResult.failed;
    } finally {
      _wiping = false;
    }
    // The device is clean and unclaimed now, so the signed-in account can take
    // it over and back up normally.
    await syncNow();
    return EraseLocalDataResult.erased;
  }

  /// Leaves a failed wipe owed and visible: the lock stays up and the sync
  /// status carries the error, whichever part of the wipe it was that failed.
  Future<void> _recordFailedWipe(
    String action,
    String telemetryAction,
    Object error,
    StackTrace stackTrace,
  ) async {
    debugPrint('SyncNotifier: $action failed: $error');
    await _publishOwedWipe();
    state = state.copyWith(
      status: SyncStatus.error,
      errorMessage: error.toString(),
    );
    unawaited(
      _telemetry.recordNonFatal(
        error,
        stackTrace,
        context: 'sync.wipe_failed',
        attributes: {'action': telemetryAction},
        skipIfOffline: false,
      ),
    );
  }

  /// Deletes every local store, flagged so an interruption is recoverable.
  ///
  /// The single place the pending-wipe flag is ever cleared. A wipe running
  /// alongside [_staleSyncInFlight] deletes as usual but leaves the flag set,
  /// because that sync can write more rows after this delete has passed them;
  /// the wipe that runs once it has unwound is the one allowed to clear it.
  Future<void> _wipeLocalData() {
    _generation++;
    _clearOwedWork();
    final staleSync = _staleSyncInFlight;
    return _orphanSweeper.pauseDuring(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(pendingWipeKey, true);
      await _queue.clear();
      await _syncService.deleteLocalData();
      // deleteLocalData clears the stamp and the refusal, so nobody owns this
      // device now and there is nothing left here to be refused over.
      _publishLocalDataOwner(null);
      _publishDeviceContested(false);
      try {
        unawaited(
          _ref.read(localBackupStateProvider.notifier).refreshFromPrefs(),
        );
      } catch (_) {}
      if (!staleSync) await prefs.remove(pendingWipeKey);
      await _publishOwedWipe();
    });
  }

  /// Publishes whether a wipe is *owed* — outstanding with nothing currently
  /// attempting it — which is what the read-only lock is about.
  ///
  /// Only ever called once a wipe attempt has settled. The flag on disk goes
  /// down *before* the delete, so a process killed mid-wipe comes back owing
  /// one; the lock must not follow it there, because a wipe in flight is the
  /// user's confirmed action still running, and locking then redirects the
  /// router away from the screen that owes them the result. A launch that
  /// finds the flag already set is the owed case, and `main` seeds it.
  Future<void> _publishOwedWipe() async {
    final prefs = await SharedPreferences.getInstance();
    _publishPendingWipe(prefs.getBool(pendingWipeKey) == true);
  }

  /// Claims this device for [session], or refuses it — the one boundary every
  /// push path goes through.
  ///
  /// Both checks and the ownership claim live here together on purpose: an
  /// earlier version claimed the device in [syncNow] only, so a debounced
  /// [_pushQueue] that won the race uploaded for an account without ever
  /// stamping it, and the next account inherited an unowned device. The
  /// invariant is that a device which has pushed for an account is stamped
  /// with it, whichever path did the pushing.
  Future<bool> _claimOrBlock(_Session session) async {
    if (!_canContinue(session)) return true;
    if (await _blockedByPendingWipe(session)) return true;
    final foreign = await _blockedByForeignLocalData(session);
    if (foreign.blocked || !_canContinue(session)) return true;
    // Allowed to sync, so this account owns what is on the device from here
    // on. Claiming it before the push matters: if the process dies mid-sync,
    // the stamp is already correct.
    //
    // Only when it is not already ours, though. This runs on every debounced
    // push — 500ms after any edit — and the platform stores rewrite the whole
    // backing file per write, so an unguarded claim meant a disk write per
    // sync for a value that changes at most once per account.
    if (foreign.owner != session.uid) {
      await _syncService.setLocalDataOwner(session.uid);
      if (!_canContinue(session)) return true;
      _publishLocalDataOwner(session.uid);
    }
    return !_canContinue(session);
  }

  /// Mirrors the persisted stamp into [localDataOwnerProvider], which the lock
  /// reads synchronously.
  ///
  /// All three publishers are reached from work that is deliberately not
  /// awaited — the constructor's refresh, a resumed wipe, a debounced push —
  /// so any of them can land after the container holding these providers has
  /// gone. Writing to a disposed container throws, which would surface as the
  /// sync failing rather than as what it is: nobody left to tell.
  void _publishLocalDataOwner(String? uid) {
    if (!mounted) return;
    _ref.read(localDataOwnerProvider.notifier).state = uid;
  }

  /// Mirrors the persisted refusal into [deviceContestedProvider].
  void _publishDeviceContested(bool contested) {
    if (!mounted) return;
    _ref.read(deviceContestedProvider.notifier).state = contested;
  }

  /// Mirrors the persisted pending-wipe flag into [pendingLocalWipeProvider].
  void _publishPendingWipe(bool pending) {
    if (!mounted) return;
    _ref.read(pendingLocalWipeProvider.notifier).state = pending;
  }

  /// Mirrors [_staleSyncInFlight] into [staleSyncBlockingWipeProvider].
  void _publishStaleSyncBlockingWipe(bool blocking) {
    if (!mounted) return;
    _ref.read(staleSyncBlockingWipeProvider.notifier).state = blocking;
  }

  /// Records that [uid]'s account survived the deletion [uid] confirmed.
  ///
  /// The slot holds one uid. Claiming it for the account in front of the user
  /// can displace another account's outstanding deletion, which is the honest
  /// limit of a single record — but only the account being displaced could
  /// have put it there, and it is the one now asking.
  Future<void> _recordAccountDeletionOwed(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(SyncService.accountDeletionOwedKey, uid);
    if (!mounted) return;
    _ref.read(accountDeletionOwedProvider.notifier).state = uid;
  }

  /// Releases the record, and only when it is [uid]'s own.
  ///
  /// There is deliberately no way to ask for the record to be cleared without
  /// saying whose it is. A deletion that finally goes through settles the
  /// account it deleted and nothing else: another account's outstanding
  /// deletion is not this one's to forget, and forgetting it would leave the
  /// account standing with nothing anywhere recording that it is.
  Future<void> _clearAccountDeletionOwedFor(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(SyncService.accountDeletionOwedKey) != uid) return;
    await prefs.remove(SyncService.accountDeletionOwedKey);
    if (!mounted) return;
    _ref.read(accountDeletionOwedProvider.notifier).state = null;
  }

  /// Whether this device's data belongs to an account other than [session]'s.
  ///
  /// This is what the captain's ruling for the *involuntary* sign-out path
  /// buys: `AuthNotifier._init` drops the session when `reload()` fails or
  /// times out — a revoked token, but just as easily an offline launch — and
  /// deliberately destroys nothing, because the user never asked to lose
  /// anything. The stamp left behind is what stops the next account pushing
  /// the previous one's pieces into its own cloud tree. The way out is to
  /// sign back in as the owner, or to erase the device on purpose.
  /// Returns the stamp it read alongside the decision, so the caller can tell
  /// "nobody owns this device" from "we already do" without a second read.
  Future<({bool blocked, String? owner})> _blockedByForeignLocalData(
    _Session session,
  ) async {
    final owner = await _syncService.getLocalDataOwner();
    if (!_canContinue(session)) return (blocked: true, owner: owner);
    _publishLocalDataOwner(owner);
    if (owner == null || owner == session.uid) {
      return (blocked: false, owner: owner);
    }
    debugPrint('SyncNotifier: sync blocked, local data belongs to $owner');
    unawaited(
      _telemetry.logBreadcrumb(
        'sync.blocked',
        attributes: {'reason': 'foreign_local_data'},
      ),
    );
    state = state.copyWith(status: SyncStatus.blocked);
    return (blocked: true, owner: owner);
  }

  /// Whether an owed local wipe has to stop this device from pushing.
  ///
  /// Every push path goes through here, not just sign-in, because the manual
  /// "Sync Now" button reaches [syncNow] and the debounce reaches [_pushQueue]
  /// without one. While the flag is set the rows on this device may still be
  /// the signed-out account's, and pushing them would put them in the current
  /// account's cloud tree. The owed wipe is deliberately *not* retried here:
  /// a delete on the push path would fire on the debounce after any edit and
  /// destroy the current account's work. It is retried at an auth transition,
  /// from [retryOwedWipe] on the lock screen — when it opens on the owed
  /// wipe, and again when [staleSyncBlockingWipeProvider] reports the sync
  /// that blocked the last attempt has ended — and from the confirmed
  /// [eraseLocalDataNow]; nowhere else.
  Future<bool> _blockedByPendingWipe(_Session session) async {
    final prefs = await SharedPreferences.getInstance();
    if (!_canContinue(session)) return true;
    if (prefs.getBool(pendingWipeKey) != true) return false;
    debugPrint('SyncNotifier: sync blocked, a local data wipe is still owed');
    unawaited(
      _telemetry.logBreadcrumb(
        'sync.blocked',
        attributes: {'reason': 'pending_wipe'},
      ),
    );
    state = state.copyWith(status: SyncStatus.blocked);
    return true;
  }

  /// Retries a wipe the user confirmed and did not get, without asking again.
  ///
  /// `DeviceLockedScreen` calls this when it opens for
  /// [DeviceLockReason.pendingWipe], and again when the sync that blocked the
  /// last attempt ends — the only place the owed wipe can still be reached:
  /// the flag locks the router on the first frame, so the shell never mounts
  /// and the auth transition that used to carry the retry never runs. A
  /// transient failure — a photo file briefly locked — therefore heals on its
  /// own again, and the erase is still there when it does not. The screen
  /// owns both triggers, not the push path or the sync's own completion: no
  /// delete ever fires behind an edit.
  /// Returns what the retry did, or null when there was nothing owed to
  /// retry — the destructive action the user confirmed reports from here too,
  /// because a retry that keeps the device locked has to say why.
  Future<EraseLocalDataResult?> retryOwedWipe() => _finishInterruptedWipe();

  /// Re-runs a wipe that was started but never confirmed complete.
  ///
  /// Cheap in the normal case: one preference read and nothing else.
  Future<EraseLocalDataResult?> _finishInterruptedWipe() {
    // An explicit sign-out wipe already owns the flag; a second pass would
    // race its delete and could clear the flag before it is finished.
    if (_wiping) return Future<EraseLocalDataResult?>.value();
    return _wipeInFlight ??= _finishInterruptedWipeOnce().whenComplete(() {
      _wipeInFlight = null;
    });
  }

  Future<EraseLocalDataResult?> _finishInterruptedWipeOnce() async {
    final prefs = await SharedPreferences.getInstance();
    // Re-check `_wiping` here, not only on the way in: a wipe can start while
    // this is still waiting on preferences, and it raises the flag it owns
    // only after its own first await.
    if (_wiping || prefs.getBool(pendingWipeKey) != true) return null;
    debugPrint('SyncNotifier: finishing an interrupted local data wipe');
    unawaited(_telemetry.logBreadcrumb('sync.interrupted_wipe_resumed'));
    try {
      await _wipeLocalData();
      return EraseLocalDataResult.erased;
    } on LocalPhotoWipeException catch (e, st) {
      await _reportResumedWipeFailure(e, st);
      return EraseLocalDataResult.photosSurvived;
    } on LocalDeviceNotSecuredException catch (e, st) {
      await _reportResumedWipeFailure(e, st);
      return EraseLocalDataResult.erasedButNotSecured;
    } catch (e, st) {
      await _reportResumedWipeFailure(e, st);
      return EraseLocalDataResult.failed;
    }
  }

  /// Leaves the flag set: [_blockedByPendingWipe] then refuses every push
  /// until a later attempt succeeds, rather than uploading what survived.
  Future<void> _reportResumedWipeFailure(
    Object error,
    StackTrace stackTrace,
  ) async {
    debugPrint('SyncNotifier: resumed wipe failed, still pending: $error');
    unawaited(
      _telemetry.recordNonFatal(
        error,
        stackTrace,
        context: 'sync.interrupted_wipe_failed',
        skipIfOffline: false,
      ),
    );
    await _publishOwedWipe();
  }

  Future<DeleteAllDataResult> deleteAllData() async {
    // A write still waiting on the server would land after the cloud delete
    // and put data back into the tree being deleted.
    if (_syncing ||
        _wiping ||
        _outstandingDrains.any((drain) => _isCurrent(drain.session))) {
      debugPrint('SyncNotifier: account deletion refused, the device is busy');
      return DeleteAllDataResult.busy;
    }
    _generation++;
    _clearOwedWork();
    _syncing = true;
    // This owns the wipe too, so a resumed one does not run alongside it and
    // clear the flag out from under the delete below.
    _wiping = true;
    state = state.copyWith(status: SyncStatus.syncing);

    // Declared outside the try so the outer catch can still say what actually
    // happened. Inside it, every unexpected throw past the cloud delete came
    // back as "nothing was deleted" — the same lie as reporting a live account
    // deleted, only mirrored, and just as impossible for the user to act on.
    var cloudDeleted = false;
    var accountSurvived = false;
    var localWiped = false;
    var notSecured = false;
    var sessionEnded = false;

    try {
      return await _orphanSweeper.pauseDuring(() async {
        final auth = _ref.read(authProvider);

        // Delete cloud data and account only if signed in. For genuine
        // local-only users who opted into iCloud Drive vault, immediately
        // purge the vault copy too (refusing if vault deletion fails so we
        // never silently claim all backups were removed).
        final localOwner = _ref.read(localDataOwnerProvider);
        if (!auth.isSignedIn && localOwner == null) {
          final prefs = await SharedPreferences.getInstance();
          final choice = LocalBackupChoice.fromStorage(
            prefs.getString(ICloudVaultService.localBackupChoiceKey),
          );
          if (choice == LocalBackupChoice.icloudVault) {
            try {
              await _ref.read(icloudVaultServiceProvider).deleteAllVaultData();
            } catch (e, st) {
              debugPrint(
                'SyncNotifier: iCloud Drive vault deletion failed: $e',
              );
              unawaited(
                _telemetry.recordNonFatal(
                  e,
                  st,
                  context: 'sync.delete_icloud_vault',
                ),
              );
              state = state.copyWith(
                status: SyncStatus.error,
                errorMessage: e.toString(),
              );
              return DeleteAllDataResult.failed;
            }
          }
        }
        if (auth.isSignedIn && auth.uid != null) {
          // Nothing past this may run unless the whole cloud tree is gone: the
          // account delete would leave no way back to photos still stored.
          try {
            await _syncService.deleteCloudData(auth.uid!);
          } catch (e, st) {
            debugPrint('SyncNotifier: cloud data deletion did not finish: $e');
            state = state.copyWith(
              status: SyncStatus.error,
              errorMessage: e.toString(),
            );
            unawaited(
              _telemetry.recordNonFatal(
                e,
                st,
                context: 'sync.delete_cloud_data',
              ),
            );
            return DeleteAllDataResult.cloudDeleteIncomplete;
          }
          cloudDeleted = true;

          // A failure here is almost always 'requires-recent-login'. It must not
          // be swallowed: telling someone their account is deleted when it still
          // exists is the one thing this report exists to prevent.
          try {
            await _deleteAuthAccount();
          } catch (e, st) {
            debugPrint('SyncNotifier: Firebase account deletion failed: $e');
            final isRecentLoginRequired =
                e is FirebaseAuthException && e.code == 'requires-recent-login';
            if (!isRecentLoginRequired) {
              unawaited(
                _telemetry.recordNonFatal(
                  e,
                  st,
                  context: 'sync.delete_auth_account',
                ),
              );
            }
            accountSurvived = true;
          }
          // Persisted before anything else can redirect the user away from the
          // message about to be shown. A confirmed deletion that half-failed is
          // not reported once and forgotten — and a deletion that finally went
          // through is what settles it, for the account it deleted.
          if (accountSurvived) {
            await _recordAccountDeletionOwed(auth.uid!);
          } else {
            await _clearAccountDeletionOwedFor(auth.uid!);
          }
        }

        // Always delete local data. Past the cloud delete a failure here is
        // partial, not "nothing was deleted". With no account there was no
        // cloud delete and the wipe is the whole action — then only a throw
        // that left every row standing may be reported as nothing, and the
        // photo failure is told apart by its type: it is thrown only once the
        // rows, the queue, the watermarks and the stamp are already gone.
        try {
          await _wipeLocalData();
          localWiped = true;
        } on LocalPhotoWipeException catch (e, st) {
          await _recordFailedWipe(
            'deleteAllData local wipe',
            'delete_all_data_local_wipe',
            e,
            st,
          );
          if (!cloudDeleted) return DeleteAllDataResult.localPhotosSurvived;
        } on LocalDeviceNotSecuredException catch (e, st) {
          // Nothing local survived this one, so it is not a local copy that is
          // still standing: every row, photograph, watermark and stamp is gone
          // and only the securing is owed.
          localWiped = true;
          notSecured = true;
          await _recordFailedWipe(
            'deleteAllData local wipe',
            'delete_all_data_local_wipe',
            e,
            st,
          );
        } catch (e, st) {
          await _recordFailedWipe(
            'deleteAllData local wipe',
            'delete_all_data_local_wipe',
            e,
            st,
          );
          if (!cloudDeleted) rethrow;
        }
        if (!localWiped) {
          // Never report the account gone when it is not: a live account
          // described as deleted is the one thing the caller can act on and
          // will not, because it has been told there is nothing left to do.
          // And when it *is* gone, the session goes with it — see
          // [_endDeletedAccountSession] — while a surviving account keeps its
          // session, which is what lets the lock screen say it survived.
          if (!accountSurvived) {
            await _endDeletedAccountSession();
            sessionEnded = true;
          }
          return accountSurvived
              ? DeleteAllDataResult.accountAndLocalDataSurvived
              : DeleteAllDataResult.localDataSurvived;
        }

        // Sign out locally
        await _ref.read(authProvider.notifier).signOut();
        sessionEnded = true;
        state = const SyncState(status: SyncStatus.disabled, pendingCount: 0);
        try {
          unawaited(
            _ref.read(localBackupStateProvider.notifier).refreshFromPrefs(),
          );
        } catch (_) {}
        // A surviving account outranks an unsecured device: it is the outcome
        // the user has to act on, and the lock screen keeps offering the retry
        // that secures the device either way.
        if (accountSurvived) return DeleteAllDataResult.accountSurvived;
        return notSecured
            ? DeleteAllDataResult.localErasedButNotSecured
            : DeleteAllDataResult.deleted;
      });
    } catch (e, st) {
      debugPrint('SyncNotifier: deleteAllData failed: $e');
      state = state.copyWith(
        status: SyncStatus.error,
        errorMessage: e.toString(),
      );
      unawaited(
        _telemetry.recordNonFatal(e, st, context: 'sync.delete_all_data'),
      );
      // Only "nothing was deleted" when nothing was. Past the cloud delete the
      // outcome is partial, and which part survived depends on how far it got:
      // a throw while recording the owed deletion leaves the local library
      // standing, while one from the closing sign-out leaves it already gone.
      if (!cloudDeleted) return DeleteAllDataResult.failed;
      if (!accountSurvived && !sessionEnded) await _endDeletedAccountSession();
      if (!localWiped) {
        return accountSurvived
            ? DeleteAllDataResult.accountAndLocalDataSurvived
            : DeleteAllDataResult.localDataSurvived;
      }
      return accountSurvived
          ? DeleteAllDataResult.accountSurvived
          : DeleteAllDataResult.deleted;
    } finally {
      // Clear the stale-sync marker too: leaving it set would make the next
      // wipe keep an already-satisfied flag, and refuse the next sign-in once
      // for no reason.
      _staleSyncInFlight = false;
      _publishStaleSyncBlockingWipe(false);
      _wiping = false;
      _syncing = false;
    }
  }

  /// Ends the local session once Firebase has deleted the account behind it.
  ///
  /// `User.delete()` signs the SDK out as it goes, so from that point the
  /// app's own session names a user that no longer exists. Left standing, it
  /// puts the album back on screen once an owed wipe finally succeeds, and the
  /// first push from there stamps the device for the dead uid — a stamp no
  /// account can ever match again, which locks the next sign-in out for good.
  /// With no session there is no push, so the stamp is never written.
  ///
  /// Guarded so a failure here cannot change what the caller is told about
  /// the cloud data, the account or the local copy.
  Future<void> _endDeletedAccountSession() async {
    try {
      await _ref.read(authProvider.notifier).signOut();
    } catch (e, st) {
      debugPrint(
        "SyncNotifier: ending the deleted account's session failed: $e",
      );
      unawaited(
        _telemetry.recordNonFatal(
          e,
          st,
          context: 'sync.end_deleted_account_session',
        ),
      );
    }
  }

  @override
  void dispose() {
    _clearOwedWork();
    super.dispose();
  }
}

final syncQueueProvider = Provider<SyncQueue>((ref) {
  return SyncQueue();
});

final Provider<SyncService> syncServiceProvider = Provider<SyncService>((ref) {
  final db = ref.watch(databaseProvider);
  return SyncService(
    db,
    null,
    null,
    keys: ref.watch(encryptionKeyServiceProvider),
    queue: ref.watch(syncQueueProvider),
    trigger: ref.watch(syncTriggerProvider),
    photoPaths: ref.watch(photoPathsProvider),
    telemetry: ref.watch(telemetryServiceProvider),
    orphanSweeper: ref.watch(orphanPhotoSweeperProvider),
    photoEncryption: ref.watch(photoEncryptionProvider),
  );
});

final syncTriggerProvider = Provider<SyncTrigger>((ref) {
  return SyncTrigger(
    ref.watch(syncQueueProvider),
    onEnqueue: () =>
        ref.read(syncStateProvider.notifier).scheduleProcessQueue(),
  );
});

/// The uid this device's local data belongs to, or null when it belongs to
/// nobody yet.
///
/// Synchronous on purpose. It is seeded from preferences before `runApp` and
/// kept current by [SyncNotifier], so it gives the same answer on the very
/// first frame as it does once syncing has run — which is what lets the lock
/// below be trusted at the moment the router needs it, rather than a beat
/// later. An async read here would leave the lock open during resolution, and
/// "open for a moment" is the whole failure mode this exists to prevent.
final localDataOwnerProvider = StateProvider<String?>((ref) => null);

/// Whether this device has been refused for an account and not reclaimed
/// since. Backed by [SyncService.deviceContestedKey].
///
/// Synchronous for the same reason as [localDataOwnerProvider]: it is seeded
/// from preferences before `runApp` and kept current by [SyncNotifier].
final deviceContestedProvider = StateProvider<bool>((ref) => false);

/// Whether a local wipe the user asked for is still owed. Backed by
/// [SyncNotifier.pendingWipeKey], and synchronous for the same reason.
final pendingLocalWipeProvider = StateProvider<bool>((ref) => false);

/// The uid of an account a confirmed deletion removed the cloud tree for but
/// left standing, or null when nothing is outstanding. Backed by
/// [SyncService.accountDeletionOwedKey].
final accountDeletionOwedProvider = StateProvider<String?>((ref) => null);

/// Whether the account signed in *here* is the one still waiting to be
/// deleted — the question both screens that report it actually have.
///
/// Scoped to the session because the record is about a cloud account rather
/// than this device. Erasing the device deletes no account, so the record
/// outlives the erase the user is told to do first; and the next account to
/// sign in on the same device must not be told that theirs survived a
/// deletion they never asked for.
final accountDeletionOwedForSessionProvider = Provider<bool>((ref) {
  final owed = ref.watch(accountDeletionOwedProvider);
  if (owed == null) return false;
  return owed == ref.watch(authProvider).uid;
});

/// Every provider `main()` seeds from preferences before `runApp`, in one
/// place so a test can launch the app the way the app launches itself.
///
/// These four are read synchronously by the router on the first frame — the
/// read-only lock and the outstanding-deletion notice both have to be right
/// before anything renders. Seeding them inline at the one call site made the
/// wiring unprovable: a test that supplies a provider from the same
/// preference it then asserts passes whether or not `main` ever reads it, so
/// dropping one here would silently stop a persisted fact surviving a
/// relaunch.
List<Override> deviceStateOverrides(SharedPreferences prefs) {
  return [
    localDataOwnerProvider.overrideWith(
      (ref) => prefs.getString(SyncService.localDataOwnerKey),
    ),
    deviceContestedProvider.overrideWith(
      (ref) => prefs.getBool(SyncService.deviceContestedKey) ?? false,
    ),
    pendingLocalWipeProvider.overrideWith(
      (ref) => prefs.getBool(SyncNotifier.pendingWipeKey) ?? false,
    ),
    accountDeletionOwedProvider.overrideWith(
      (ref) => prefs.getString(SyncService.accountDeletionOwedKey),
    ),
    zeroPhotoPullWarningProvider.overrideWith(
      (ref) => prefs.getBool(SyncService.zeroPhotoPullWarningKey) ?? false,
    ),
    localBackupBannerDismissedProvider.overrideWith(
      (ref) =>
          prefs.getBool(SyncService.localBackupBannerDismissedKey) ?? false,
    ),
  ];
}

/// Whether some account already has a stake in what is on this device.
///
/// The router holds on this while auth is still resolving, rather than letting
/// the album mount and run the owner's query on a device that may turn out to
/// be refused. On a device nobody has claimed there is nothing to be wrong
/// about, so it passes straight through and the album keeps its head start.
final deviceStampedProvider = Provider<bool>((ref) {
  return ref.watch(localDataOwnerProvider) != null ||
      ref.watch(deviceContestedProvider) ||
      ref.watch(pendingLocalWipeProvider);
});

/// Why this device is locked read-only, or null when it is not.
///
/// Derived entirely from *persisted* state — the owner stamp, the refusal
/// marker and the pending-wipe flag — never from [SyncStatus]. Status is
/// transient, and an earlier version of this read it directly: a failed erase
/// flipped the status to `error`, the lock silently dropped, and the router
/// put a refused account on the owner's album — writable — where a delete
/// would later be pushed under the owner's name. None of the three can be
/// cleared by a status transition, by leaving the session, or by a frame
/// rendering before the first async claim.
///
/// A session-less (local-only) launch locks only on a device that has already
/// refused somebody. Both the owner opening the app offline and a refused
/// account relaunching after force-quitting the lock screen arrive with no
/// uid, so nothing derivable from the session tells them apart — and ruling 2
/// requires the first to keep working. The refusal marker is what separates
/// them.
final deviceLockReasonProvider = Provider<DeviceLockReason?>((ref) {
  // A wipe the user asked for and did not get leaves the signed-out account's
  // whole library on the device. They asked for it destroyed, so it must not
  // be browsable and editable by the next person holding the phone while the
  // wipe stays owed — the lock screen offers the erase that resolves it.
  if (ref.watch(pendingLocalWipeProvider)) return DeviceLockReason.pendingWipe;

  final auth = ref.watch(authProvider);
  if (auth.uid == null) {
    return ref.watch(deviceContestedProvider)
        ? DeviceLockReason.foreignLocalData
        : null;
  }

  final owner = ref.watch(localDataOwnerProvider);
  if (owner != null && owner != auth.uid) {
    return DeviceLockReason.foreignLocalData;
  }
  return null;
});

/// Persists the refusal marker at the moment the lock is *decided*, and drops
/// it the moment the owner is back.
///
/// It cannot live on the push path. `SyncNotifier` is only constructed once
/// something reads [syncStateProvider], which on the primary refusal — B signs
/// in, the stamp sends them straight to `/device-locked` — never happens: the
/// shell does not mount on the lock screen, on sign-in or on the holding
/// route, so no claim is ever attempted and the refusal went unrecorded. The
/// same gap swallowed the mirror case, where a process killed before the
/// owner's first claim left a stale refusal locking the owner out of their own
/// device, against ruling 2. Deriving both from the lock reason itself means
/// they happen wherever the decision does, which is everywhere it matters.
///
/// Kept alive by `routerProvider`, which is where the lock is enforced and
/// which exists for as long as the app does.
final deviceRefusalRecorderProvider = Provider<void>((ref) {
  var alive = true;
  ref.onDispose(() => alive = false);

  void record(DeviceLockReason? reason) {
    if (!alive) return;
    // A request to leave belongs to the lock that was on screen when it was
    // made. Once that lock changes or lifts, the request has been answered or
    // overtaken — leaving it set would let it speak for whatever comes next,
    // including a refusal the user has not been shown yet.
    if (ref.read(lockExitRequestedProvider) != reason) {
      ref.read(lockExitRequestedProvider.notifier).state = null;
    }
    if (reason == DeviceLockReason.foreignLocalData) {
      if (ref.read(deviceContestedProvider)) return;
      ref.read(deviceContestedProvider.notifier).state = true;
      unawaited(_writeDeviceContested(true));
      return;
    }
    // Only the owner may lift a refusal. A session-less launch cannot, or the
    // refused account would clear it simply by force-quitting and reopening.
    final uid = ref.read(authProvider).uid;
    final owner = ref.read(localDataOwnerProvider);
    if (uid == null || (owner != null && owner != uid)) return;
    if (!ref.read(deviceContestedProvider)) return;
    ref.read(deviceContestedProvider.notifier).state = false;
    unawaited(_writeDeviceContested(false));
  }

  ref.listen<DeviceLockReason?>(
    deviceLockReasonProvider,
    (_, reason) => record(reason),
  );
  // The first answer counts as much as any later one — a refusal is usually
  // already true on the frame the app starts — but a provider may not write to
  // another one while it is building, so the opening read waits a microtask.
  // Nothing is lost: the lock itself reads the stamp directly and is right on
  // that first frame; only the record of it is a beat behind.
  Future.microtask(() {
    if (!alive) return;
    record(ref.read(deviceLockReasonProvider));
  });
});

/// Writes the marker straight to preferences rather than through
/// [SyncService], whose constructor would drag the database into the router.
/// The key stays declared there, and `deleteLocalData` still clears it, so an
/// erase lifts the refusal along with everything else.
Future<void> _writeDeviceContested(bool contested) async {
  final prefs = await SharedPreferences.getInstance();
  if (contested) {
    await prefs.setBool(SyncService.deviceContestedKey, true);
  } else {
    await prefs.remove(SyncService.deviceContestedKey);
  }
}

/// Whether this device is locked read-only. See [deviceLockReasonProvider],
/// which also says which of the two situations the user is in — they need
/// different words and a different way out.
final deviceLockedProvider = Provider<bool>((ref) {
  return ref.watch(deviceLockReasonProvider) != null;
});

/// Whether a sync that outlived a confirmed wipe is still running.
///
/// A wipe that lands while one is in flight deletes as usual but keeps the
/// owed-wipe flag, because a sync still writing behind the delete means the
/// device is not provably clean. Nothing about *that* is observable from the
/// lock screen, and the screen is the only place the retry may happen — the
/// Aug 19 ruling keeps it off `syncNow`, off the debounced push and off the
/// sync's own completion — so it is published here for the screen to wait on.
///
/// Without it the retry could only fire once, on mount, while the stale sync
/// was still running: it read the same blocked condition, kept the flag a
/// second time, and the device stayed locked after the sync had long since
/// unwound. Reading the private flag through sync status instead would not
/// help, because the status is written before the flag is cleared.
final staleSyncBlockingWipeProvider = StateProvider<bool>((ref) => false);

/// Which lock, if any, the user has asked to leave for the sign-in screen.
///
/// Deliberately in memory only. `routerProvider` watches the auth status, so
/// signing out mints a fresh `GoRouter` at its initial location and throws
/// away any navigation the lock screen had just performed — the way out has to
/// be something the *redirect* can still see afterwards, not a push that the
/// rebuild discards.
///
/// Not persisting it is the point rather than an economy: the detour lasts as
/// long as the session that asked for it, so force-quitting comes back to the
/// lock and its explanation instead of to a bare sign-in screen. It grants
/// nothing on its own — a locked device stays locked, and the redirect only
/// consults it while there is no session to write with.
///
/// It records the *reason* rather than a bare yes so that consent given for one
/// lock cannot answer for another. Only the foreign-pottery lock offers this
/// way out; the owed-wipe lock deliberately offers the erase alone, because
/// finishing the wipe is the only way out of it. Held as a flag, an earlier
/// tap on a foreign-pottery lock sent a *later* owed wipe to the sign-in screen
/// instead of the lock screen — past the only surface that retries the wipe and
/// offers that erase.
final lockExitRequestedProvider = StateProvider<DeviceLockReason?>(
  (ref) => null,
);

/// Whether continuing without an account would land on a device that already
/// holds somebody's pottery. "Skip for now" is hidden then: it is the one door
/// into a writable session that no lock covers, and leaving it open would give
/// a refused account unrestricted access to the owner's pottery without
/// erasing and without the owner ever signing back in.
///
/// It answers off [deviceStampedProvider] rather than the owner stamp alone,
/// because sign-in is reachable while the device is locked — the owner
/// returning is one of the two ways out — so the stamp is no longer the only
/// state that has to close this door. A wipe that failed *after* clearing the
/// stamp leaves an owed wipe and no owner, and on the stamp alone the button
/// would come back and walk into the very library the user confirmed for
/// destruction.
final skipSignInAllowedProvider = Provider<bool>((ref) {
  return !ref.watch(deviceStampedProvider);
});

/// Single write-and-enqueue boundary for material library mutations. See
/// [MaterialWriter] for why the local write and sync enqueue cannot be
/// separated.
final materialWriterProvider = Provider<MaterialWriter>((ref) {
  return MaterialWriter(
    ref.watch(materialsDaoProvider),
    ref.watch(syncTriggerProvider),
    analytics: ref.watch(analyticsProvider),
  );
});

/// Persisted flag set when a signed-in pull after `redownloadFromCloud()`
/// returned zero remote photos while local photo files still exist on disk, so
/// orphan sweep stays deferred rather than silently deleting local files.
final zeroPhotoPullWarningProvider = StateProvider<bool>((ref) => false);

/// Persisted flag recording that the user dismissed the local-only backup
/// setup banner on `AlbumScreen`.
final localBackupBannerDismissedProvider = StateProvider<bool>((ref) => false);

/// Aggregate live backup status across active (non-trashed) photos.
class PhotoBackupSummary {
  const PhotoBackupSummary({
    this.totalPhotos = 0,
    this.backedUpCount = 0,
    this.pendingCount = 0,
    this.uploadingCount = 0,
    this.failedCount = 0,
    this.unrecoverableCount = 0,
    this.lastVerifiedAt,
    this.latestErrorCode,
  });

  final int totalPhotos;
  final int backedUpCount;
  final int pendingCount;
  final int uploadingCount;
  final int failedCount;
  final int unrecoverableCount;
  final DateTime? lastVerifiedAt;
  final String? latestErrorCode;

  int get unbackedUpCount => totalPhotos - backedUpCount;

  bool get hasFailures => failedCount > 0 || unrecoverableCount > 0;

  bool get allBackedUp =>
      totalPhotos == 0 ||
      (backedUpCount == totalPhotos &&
          pendingCount == 0 &&
          uploadingCount == 0 &&
          failedCount == 0 &&
          unrecoverableCount == 0);
}

/// Live map of `photoId -> PhotoBackupState` for per-photo status indicators.
final photoBackupStatesMapProvider =
    StreamProvider<Map<String, PhotoBackupState>>((ref) {
      AppDatabase db;
      try {
        db = ref.watch(databaseProvider);
      } catch (_) {
        return Stream.value(const <String, PhotoBackupState>{});
      }
      return db.photoBackupDao.watchAllStates().map(
        (rows) => {for (final row in rows) row.photoId: row},
      );
    });

/// Live aggregate backup counts across active (non-trashed) photos.
final photoBackupSummaryProvider = StreamProvider<PhotoBackupSummary>((ref) {
  AppDatabase db;
  try {
    db = ref.watch(databaseProvider);
  } catch (_) {
    return Stream.value(const PhotoBackupSummary());
  }
  final statesAsync = ref.watch(photoBackupStatesMapProvider);
  final states = statesAsync.valueOrNull ?? const <String, PhotoBackupState>{};
  final trashIdsAsync = ref.watch(trashedPhotoIdsProvider);
  final trashedIds = trashIdsAsync.valueOrNull ?? const <String>{};

  return db.select(db.photos).watch().map((allPhotos) {
    final activePhotos = [
      for (final p in allPhotos)
        if (!trashedIds.contains(p.id)) p,
    ];
    var backedUp = 0;
    var pending = 0;
    var uploading = 0;
    var failed = 0;
    var unrecoverable = 0;
    DateTime? lastVerified;
    String? latestError;

    for (final photo in activePhotos) {
      final s = states[photo.id];
      final st = s?.state;
      if (st == PhotoBackupStatus.unrecoverable) {
        unrecoverable++;
        latestError ??= s?.lastErrorCode;
      } else if (st == PhotoBackupStatus.failed) {
        failed++;
        latestError ??= s?.lastErrorCode;
      } else if (st == PhotoBackupStatus.uploading) {
        uploading++;
      } else if (st == PhotoBackupStatus.backedUp &&
          (photo.cloudUrl?.isNotEmpty ?? false)) {
        backedUp++;
        final v = s?.lastVerifiedAt;
        if (v != null && (lastVerified == null || v.isAfter(lastVerified))) {
          lastVerified = v;
        }
      } else {
        pending++;
      }
    }

    return PhotoBackupSummary(
      totalPhotos: activePhotos.length,
      backedUpCount: backedUp,
      pendingCount: pending,
      uploadingCount: uploading,
      failedCount: failed,
      unrecoverableCount: unrecoverable,
      lastVerifiedAt: lastVerified,
      latestErrorCode: latestError,
    );
  });
});

/// Set of currently trashed photo IDs.
final trashedPhotoIdsProvider = StreamProvider<Set<String>>((ref) {
  AppDatabase db;
  try {
    db = ref.watch(databaseProvider);
  } catch (_) {
    return Stream.value(const <String>{});
  }
  return db
      .select(db.photoTrash)
      .watch()
      .map((rows) => {for (final r in rows) r.photoId});
});

/// Total count of items (trashed pieces + standalone trashed photos) in
/// Recently Deleted.
final trashedItemCountProvider = StreamProvider<int>((ref) {
  AppDatabase db;
  try {
    db = ref.watch(databaseProvider);
  } catch (_) {
    return Stream.value(0);
  }
  return db.trashDao.watchTrashedItemCount();
});

final StateNotifierProvider<SyncNotifier, SyncState>
syncStateProvider = StateNotifierProvider<SyncNotifier, SyncState>((ref) {
  final photoPaths = ref.watch(photoPathsProvider);
  final photoEncryption = ref.watch(photoEncryptionProvider);
  final photoHealth = ref.watch(photoHealthServiceProvider);
  final orphanSweeper = ref.watch(orphanPhotoSweeperProvider);
  final syncService = ref.watch(syncServiceProvider);
  var disposed = false;
  ref.onDispose(() => disposed = true);

  return SyncNotifier(
    ref,
    ref.watch(syncQueueProvider),
    syncService,
    telemetry: ref.watch(telemetryServiceProvider),
    orphanSweeper: orphanSweeper,
    onSyncCompleted: (uid, canContinue) async {
      bool shouldStop() =>
          disposed ||
          !canContinue() ||
          orphanSweeper.isPaused ||
          ref.read(deviceLockedProvider) ||
          ref.read(authProvider).uid != uid;

      if (shouldStop()) return;
      final db = ref.read(databaseProvider);
      await photoHealth.report(
        db: db,
        photoPaths: photoPaths,
        trigger: PhotoHealthTrigger.postSync,
        photoEncryption: photoEncryption,
        uid: uid,
        backupMode: 'cloud',
      );
      if (shouldStop()) return;
      final prefs = await SharedPreferences.getInstance();
      if (shouldStop() || prefs.getBool(SyncNotifier.pendingWipeKey) == true) {
        return;
      }

      // Guard POT-25 Scenario 5: if a cloud re-download deferred the orphan
      // sweep and Firestore returned zero photos while local photo files still
      // exist on disk, keep the deferral and persist a warning rather than
      // silently sweeping local photos.
      if (prefs.getBool(OrphanPhotoSweeper.deferSweepUntilSyncKey) == true) {
        final dbPhotos = await db.photosDao.getAllPhotos(includeTrashed: true);
        if (dbPhotos.isEmpty && await syncService.hasLocalPhotoFiles()) {
          await prefs.setBool(SyncService.zeroPhotoPullWarningKey, true);
          if (!disposed) {
            ref.read(zeroPhotoPullWarningProvider.notifier).state = true;
          }
          return;
        }
      }
      await prefs.remove(SyncService.zeroPhotoPullWarningKey);
      if (!disposed) {
        ref.read(zeroPhotoPullWarningProvider.notifier).state = false;
      }

      await prefs.remove(OrphanPhotoSweeper.deferSweepUntilSyncKey);
      if (shouldStop() || prefs.getBool(SyncNotifier.pendingWipeKey) == true) {
        return;
      }
      await orphanSweeper.sweep(
        db: db,
        photoPaths: photoPaths,
        shouldAbort: () =>
            shouldStop() || prefs.getBool(SyncNotifier.pendingWipeKey) == true,
      );
      if (shouldStop() || prefs.getBool(SyncNotifier.pendingWipeKey) == true) {
        return;
      }
      // Purge expired Recently Deleted items (> 30 days; active items never
      // expire) and run automatic upgrade/sign-in backfill once per session.
      try {
        await ref.read(pieceWriterProvider).purgeExpiredTrash();
      } catch (_) {}
      if (!shouldStop()) {
        unawaited(
          ref.read(syncStateProvider.notifier).runAutoBackfillIfNeeded(),
        );
      }
    },
  );
});
