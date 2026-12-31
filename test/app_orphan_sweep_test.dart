import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path/path.dart' as p;
import 'package:pottery_tracker/app.dart';
import 'package:pottery_tracker/database/database.dart';
import 'package:pottery_tracker/providers/auth_provider.dart';
import 'package:pottery_tracker/providers/database_provider.dart';
import 'package:pottery_tracker/providers/local_backup_provider.dart';
import 'package:pottery_tracker/providers/orphan_photo_sweeper_provider.dart';
import 'package:pottery_tracker/providers/photo_paths_provider.dart';
import 'package:pottery_tracker/providers/piece_writer_provider.dart';
import 'package:pottery_tracker/providers/splash_provider.dart';
import 'package:pottery_tracker/providers/sync_provider.dart';
import 'package:pottery_tracker/router/app_router.dart';
import 'package:pottery_tracker/services/icloud_vault_service.dart';
import 'package:pottery_tracker/services/image_service.dart';
import 'package:pottery_tracker/services/orphan_photo_sweeper.dart';
import 'package:pottery_tracker/services/photo_paths.dart';
import 'package:pottery_tracker/services/piece_writer.dart';
import 'package:pottery_tracker/services/sync_queue.dart';
import 'package:pottery_tracker/services/sync_service.dart';
import 'package:pottery_tracker/services/sync_trigger.dart';
import 'package:pottery_tracker/services/telemetry_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingSyncNotifier extends SyncNotifier {
  _RecordingSyncNotifier(Ref ref) : super(ref, SyncQueue(), _StubSyncService());

  int retryCalls = 0;
  bool? lastForceRetry;

  @override
  Future<void> retryPendingPhotoUploads({bool forceRetry = false}) async {
    retryCalls++;
    lastForceRetry = forceRetry;
  }
}

class _StubSyncService implements SyncService {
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

class _RecordingPieceWriter implements PieceWriter {
  int purgeCalls = 0;

  @override
  Future<int> purgeExpiredTrash({DateTime? now}) async {
    purgeCalls++;
    return 0;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  late Directory docsDir;
  late AppDatabase db;
  late PhotoPaths photoPaths;
  late TelemetryService telemetry;
  late GoRouter testRouter;

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    docsDir = Directory.systemTemp.createTempSync('app_orphan_sweep_test_');
    db = AppDatabase.forTesting(
      NativeDatabase(File(p.join(docsDir.path, 'pottery_tracker.db'))),
    );
    photoPaths = PhotoPaths(docsDir.path);
    telemetry = TelemetryService(isFirebaseReady: () => false);
    testRouter = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) =>
              const Scaffold(body: Center(child: Text('Album'))),
        ),
      ],
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (MethodCall call) async {
            if (call.method == 'getApplicationDocumentsDirectory') {
              return docsDir.path;
            }
            return null;
          },
        );
  });

  tearDown(() async {
    testRouter.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    await db.close();
    if (docsDir.existsSync()) {
      docsDir.deleteSync(recursive: true);
    }
  });

  File writePhoto(String pieceId, String name) {
    return File(p.join(docsDir.path, 'photos', pieceId, name))
      ..createSync(recursive: true)
      ..writeAsBytesSync(const [1, 2, 3, 4]);
  }

  Future<void> waitUntil(bool Function() condition) async {
    for (var i = 0; i < 40; i++) {
      if (condition()) return;
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
  }

  Widget buildApp({
    required OrphanPhotoSweeper sweeper,
    bool deviceLocked = false,
  }) {
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        photoPathsProvider.overrideWithValue(photoPaths),
        orphanPhotoSweeperProvider.overrideWithValue(sweeper),
        deviceLockedProvider.overrideWithValue(deviceLocked),
        splashCompleteProvider.overrideWith((_) => true),
        routerProvider.overrideWithValue(testRouter),
        authProvider.overrideWith(
          (_) => AuthNotifier.withState(
            const AuthState(status: AuthStatus.unauthenticated),
          ),
        ),
      ],
      child: const PotteryTrackerApp(),
    );
  }

  testWidgets('PotteryTrackerApp resumes pending orphan cleanup after a failed '
      'deletePhoto while keeping active photos intact', (tester) async {
    final sweeper = OrphanPhotoSweeper(telemetry: telemetry);
    final now = DateTime.utc(2026, 9, 9, 10);

    late File leakedMain;
    late File deletedThumb;
    late File activeMain;
    late File activeThumb;

    await tester.runAsync(() async {
      await db.piecesDao.insertPiece(
        PiecesCompanion.insert(
          id: 'active-piece',
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.photosDao.insertPhoto(
        PhotosCompanion.insert(
          id: 'keep-1',
          pieceId: 'active-piece',
          localPath: PhotoPaths.relativeMainPath('active-piece', 'keep-1'),
          dateTaken: now,
          createdAt: now,
        ),
      );
      activeMain = writePhoto('active-piece', 'keep-1.jpg');
      activeThumb = writePhoto('active-piece', 'keep-1_thumb.jpg');

      await db.piecesDao.insertPiece(
        PiecesCompanion.insert(
          id: 'deleted-piece',
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.photosDao.insertPhoto(
        PhotosCompanion.insert(
          id: 'gone-1',
          pieceId: 'deleted-piece',
          localPath: PhotoPaths.relativeMainPath('deleted-piece', 'gone-1'),
          dateTaken: now,
          createdAt: now,
        ),
      );
      leakedMain = writePhoto('deleted-piece', 'gone-1.jpg');
      deletedThumb = writePhoto('deleted-piece', 'gone-1_thumb.jpg');

      final imageService = ImageService(
        deleteFile: (file) async {
          if (p.basename(file.path) == 'gone-1.jpg') {
            throw const FileSystemException('transient file lock');
          }
          await file.delete();
        },
        telemetry: telemetry,
        inFlightTracker: sweeper.inFlightTracker,
        onCleanupFailed: sweeper.markPendingCleanup,
      );

      final writer = PieceWriter(
        piecesDao: db.piecesDao,
        photosDao: db.photosDao,
        imageService: imageService,
        syncTrigger: SyncTrigger(SyncQueue()),
        inFlightTracker: sweeper.inFlightTracker,
        onCleanupFailed: sweeper.markPendingCleanup,
        telemetry: telemetry,
      );

      await writer.deletePhoto(
        pieceId: 'deleted-piece',
        photoId: 'gone-1',
        coverPhotoId: 'gone-1',
      );
    });

    expect(deletedThumb.existsSync(), isFalse);
    expect(leakedMain.existsSync(), isTrue);
    expect(sweeper.hasPendingCleanup, isTrue);

    await tester.pumpWidget(buildApp(sweeper: sweeper));
    await tester.pump();

    await tester.runAsync(() async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await waitUntil(
        () => !leakedMain.existsSync() && !sweeper.hasPendingCleanup,
      );
    });

    expect(leakedMain.existsSync(), isFalse);
    expect(
      Directory(p.join(docsDir.path, 'photos', 'deleted-piece')).existsSync(),
      isFalse,
    );
    expect(sweeper.hasPendingCleanup, isFalse);
    expect(activeMain.existsSync(), isTrue);
    expect(activeThumb.existsSync(), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'PotteryTrackerApp skips resume orphan sweep while locked, wiping, '
    'paused, or deferred for cloud re-pull',
    (tester) async {
      final scenarios = [
        (
          name: 'device locked',
          prefs: <String, Object>{},
          deviceLocked: true,
          pauseSweeper: false,
        ),
        (
          name: 'pending wipe',
          prefs: <String, Object>{SyncNotifier.pendingWipeKey: true},
          deviceLocked: false,
          pauseSweeper: false,
        ),
        (
          name: 'deferred for cloud re-pull',
          prefs: <String, Object>{
            OrphanPhotoSweeper.deferSweepUntilSyncKey: true,
          },
          deviceLocked: false,
          pauseSweeper: false,
        ),
        (
          name: 'sweeper paused during wipe',
          prefs: <String, Object>{},
          deviceLocked: false,
          pauseSweeper: true,
        ),
      ];

      for (final scenario in scenarios) {
        SharedPreferences.setMockInitialValues(scenario.prefs);
        final sweeper = OrphanPhotoSweeper(telemetry: telemetry);
        sweeper.markPendingCleanup();
        final orphan = writePhoto('guarded-piece', 'orphan.jpg');

        await tester.pumpWidget(
          buildApp(sweeper: sweeper, deviceLocked: scenario.deviceLocked),
        );
        await tester.pump();

        await tester.runAsync(() async {
          if (scenario.pauseSweeper) {
            final releasePause = Completer<void>();
            final pauseFuture = sweeper.pauseDuring(() => releasePause.future);
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.resumed,
            );
            await Future<void>.delayed(const Duration(milliseconds: 100));
            releasePause.complete();
            await pauseFuture;
          } else {
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.resumed,
            );
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
        });

        expect(
          orphan.existsSync(),
          isTrue,
          reason: 'resume sweep must not delete files while ${scenario.name}',
        );
        expect(sweeper.hasPendingCleanup, isTrue);

        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  testWidgets(
    'PotteryTrackerApp triggers purgeExpiredTrash on launch/resume and '
    'retryPendingPhotoUploads(forceRetry: true) on resume when unlocked',
    (tester) async {
      final sweeper = OrphanPhotoSweeper();
      final recorder = _RecordingPieceWriter();
      late _RecordingSyncNotifier syncNotifier;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            photoPathsProvider.overrideWithValue(photoPaths),
            orphanPhotoSweeperProvider.overrideWithValue(sweeper),
            pieceWriterProvider.overrideWithValue(recorder),
            deviceLockedProvider.overrideWithValue(false),
            splashCompleteProvider.overrideWith((_) => true),
            routerProvider.overrideWithValue(testRouter),
            authProvider.overrideWith(
              (_) => AuthNotifier.withState(
                const AuthState(status: AuthStatus.authenticated, uid: 'u1'),
              ),
            ),
            syncStateProvider.overrideWith((ref) {
              syncNotifier = _RecordingSyncNotifier(ref);
              return syncNotifier;
            }),
          ],
          child: const PotteryTrackerApp(),
        ),
      );
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      expect(recorder.purgeCalls, 1);

      await tester.runAsync(() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      expect(syncNotifier.retryCalls, 1);
      expect(syncNotifier.lastForceRetry, isTrue);
      expect(recorder.purgeCalls, 2);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'PotteryTrackerApp skips purgeExpiredTrash when locked, when auth is '
    'unknown on a stamped device, or while orphan sweeper is paused',
    (tester) async {
      // 1. Locked device skips startup and resume purge.
      final lockedRecorder = _RecordingPieceWriter();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            photoPathsProvider.overrideWithValue(photoPaths),
            orphanPhotoSweeperProvider.overrideWithValue(OrphanPhotoSweeper()),
            pieceWriterProvider.overrideWithValue(lockedRecorder),
            deviceLockedProvider.overrideWithValue(true),
            splashCompleteProvider.overrideWith((_) => true),
            routerProvider.overrideWithValue(testRouter),
            authProvider.overrideWith(
              (_) => AuthNotifier.withState(
                const AuthState(status: AuthStatus.authenticated, uid: 'u1'),
              ),
            ),
          ],
          child: const PotteryTrackerApp(),
        ),
      );
      await tester.pump();
      await tester.runAsync(() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      expect(lockedRecorder.purgeCalls, 0);
      await tester.pumpWidget(const SizedBox.shrink());

      // 2. AuthStatus.unknown on a stamped device skips purge until auth resolves.
      final unknownRecorder = _RecordingPieceWriter();
      final authNotifier = AuthNotifier.withState(
        const AuthState(status: AuthStatus.unknown),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            photoPathsProvider.overrideWithValue(photoPaths),
            orphanPhotoSweeperProvider.overrideWithValue(OrphanPhotoSweeper()),
            pieceWriterProvider.overrideWithValue(unknownRecorder),
            localDataOwnerProvider.overrideWith((_) => 'owner-uid'),
            deviceLockedProvider.overrideWithValue(false),
            splashCompleteProvider.overrideWith((_) => true),
            routerProvider.overrideWithValue(testRouter),
            authProvider.overrideWith((_) => authNotifier),
          ],
          child: const PotteryTrackerApp(),
        ),
      );
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      expect(unknownRecorder.purgeCalls, 0);
      await tester.pumpWidget(const SizedBox.shrink());

      // 3. Paused orphan sweeper (e.g. during deleteAllData) skips purge.
      final sweeper = OrphanPhotoSweeper();
      final pausedRecorder = _RecordingPieceWriter();
      final releasePause = Completer<void>();
      final pauseFuture = sweeper.pauseDuring(() => releasePause.future);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            photoPathsProvider.overrideWithValue(photoPaths),
            orphanPhotoSweeperProvider.overrideWithValue(sweeper),
            pieceWriterProvider.overrideWithValue(pausedRecorder),
            deviceLockedProvider.overrideWithValue(false),
            splashCompleteProvider.overrideWith((_) => true),
            routerProvider.overrideWithValue(testRouter),
            authProvider.overrideWith(
              (_) => AuthNotifier.withState(
                const AuthState(status: AuthStatus.authenticated, uid: 'u1'),
              ),
            ),
          ],
          child: const PotteryTrackerApp(),
        ),
      );
      await tester.pump();
      await tester.runAsync(() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      expect(pausedRecorder.purgeCalls, 0);
      releasePause.complete();
      await pauseFuture;
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'PotteryTrackerApp skips _syncICloudVaultIfLocalOnly when auth is unknown, sweeper is paused, or pendingWipeKey is set',
    (tester) async {
      final testRouter = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const SizedBox.shrink()),
        ],
      );

      // 1. AuthStatus.unknown skips iCloud vault sync.
      final unknownVault = _RecordingLocalBackupNotifier();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            photoPathsProvider.overrideWithValue(photoPaths),
            orphanPhotoSweeperProvider.overrideWithValue(OrphanPhotoSweeper()),
            pieceWriterProvider.overrideWithValue(_RecordingPieceWriter()),
            localBackupStateProvider.overrideWith((ref) => unknownVault),
            localDataOwnerProvider.overrideWith((_) => null),
            deviceLockedProvider.overrideWithValue(false),
            splashCompleteProvider.overrideWith((_) => true),
            routerProvider.overrideWithValue(testRouter),
            authProvider.overrideWith(
              (_) => AuthNotifier.withState(
                const AuthState(status: AuthStatus.unknown),
              ),
            ),
          ],
          child: const PotteryTrackerApp(),
        ),
      );
      await tester.pump();
      await tester.runAsync(() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      expect(unknownVault.syncIfEnabledCalls, 0);
      await tester.pumpWidget(const SizedBox.shrink());

      // 2. Paused sweeper skips iCloud vault sync.
      final sweeper = OrphanPhotoSweeper();
      final pausedVault = _RecordingLocalBackupNotifier();
      final releasePause = Completer<void>();
      final pauseFuture = sweeper.pauseDuring(() => releasePause.future);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            photoPathsProvider.overrideWithValue(photoPaths),
            orphanPhotoSweeperProvider.overrideWithValue(sweeper),
            pieceWriterProvider.overrideWithValue(_RecordingPieceWriter()),
            localBackupStateProvider.overrideWith((ref) => pausedVault),
            localDataOwnerProvider.overrideWith((_) => null),
            deviceLockedProvider.overrideWithValue(false),
            splashCompleteProvider.overrideWith((_) => true),
            routerProvider.overrideWithValue(testRouter),
            authProvider.overrideWith(
              (_) => AuthNotifier.withState(
                const AuthState(status: AuthStatus.authenticated, uid: null),
              ),
            ),
          ],
          child: const PotteryTrackerApp(),
        ),
      );
      await tester.pump();
      await tester.runAsync(() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      expect(pausedVault.syncIfEnabledCalls, 0);
      releasePause.complete();
      await pauseFuture;
      await tester.pumpWidget(const SizedBox.shrink());

      // 3. pendingWipeKey == true skips iCloud vault sync.
      SharedPreferences.setMockInitialValues({
        SyncNotifier.pendingWipeKey: true,
      });
      final pendingWipeVault = _RecordingLocalBackupNotifier();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            photoPathsProvider.overrideWithValue(photoPaths),
            orphanPhotoSweeperProvider.overrideWithValue(OrphanPhotoSweeper()),
            pieceWriterProvider.overrideWithValue(_RecordingPieceWriter()),
            localBackupStateProvider.overrideWith((ref) => pendingWipeVault),
            localDataOwnerProvider.overrideWith((_) => null),
            deviceLockedProvider.overrideWithValue(false),
            splashCompleteProvider.overrideWith((_) => true),
            routerProvider.overrideWithValue(testRouter),
            authProvider.overrideWith(
              (_) => AuthNotifier.withState(
                const AuthState(status: AuthStatus.authenticated, uid: null),
              ),
            ),
          ],
          child: const PotteryTrackerApp(),
        ),
      );
      await tester.pump();
      await tester.runAsync(() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      expect(pendingWipeVault.syncIfEnabledCalls, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

class _RecordingLocalBackupNotifier extends LocalBackupNotifier {
  _RecordingLocalBackupNotifier() : super(_DummyRef());

  int syncIfEnabledCalls = 0;

  @override
  Future<void> refreshFromPrefs() async {}

  @override
  Future<ICloudVaultSyncResult> syncICloudVaultIfEnabled() async {
    syncIfEnabledCalls++;
    return const ICloudVaultSyncResult(
      succeeded: true,
      backedUpPhotos: 0,
      totalPhotos: 0,
    );
  }
}

class _DummyRef implements Ref {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
