import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'l10n/app_localizations.dart';
import 'core/theme/app_theme.dart';
import 'providers/auth_provider.dart';
import 'providers/database_provider.dart';
import 'providers/local_backup_provider.dart';
import 'providers/orphan_photo_sweeper_provider.dart';
import 'providers/photo_paths_provider.dart';
import 'providers/piece_writer_provider.dart';
import 'providers/sync_provider.dart';
import 'router/app_router.dart';
import 'services/orphan_photo_sweeper.dart';
import 'widgets/splash_overlay.dart';

class PotteryTrackerApp extends ConsumerStatefulWidget {
  const PotteryTrackerApp({super.key});

  @override
  ConsumerState<PotteryTrackerApp> createState() => _PotteryTrackerAppState();
}

class _PotteryTrackerAppState extends ConsumerState<PotteryTrackerApp>
    with WidgetsBindingObserver {
  bool _didStartupTrashPurge = false;
  ProviderSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _authSub = ref.listenManual<AuthState>(authProvider, (prev, next) {
      if (!_didStartupTrashPurge && next.status == AuthStatus.authenticated) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(_runStartupTrashPurge());
        });
      }
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _authSub?.close();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_retryPendingOrphanSweep());
      unawaited(_retryPendingPhotoUploads());
      unawaited(_purgeExpiredTrash());
      unawaited(_syncICloudVaultIfLocalOnly());
    }
  }

  Future<void> _syncICloudVaultIfLocalOnly() async {
    if (!mounted) return;
    final sweeper = ref.read(orphanPhotoSweeperProvider);
    if (sweeper.isPaused || ref.read(deviceLockedProvider)) return;
    final auth = ref.read(authProvider);
    if (auth.status != AuthStatus.authenticated ||
        auth.isSignedIn ||
        ref.read(localDataOwnerProvider) != null) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    if (!mounted ||
        sweeper.isPaused ||
        ref.read(deviceLockedProvider) ||
        ref.read(authProvider).status != AuthStatus.authenticated ||
        ref.read(authProvider).isSignedIn ||
        ref.read(localDataOwnerProvider) != null ||
        prefs.getBool(SyncNotifier.pendingWipeKey) == true) {
      return;
    }
    await ref
        .read(localBackupStateProvider.notifier)
        .syncICloudVaultIfEnabled();
  }

  Future<void> _runStartupTrashPurge() async {
    if (_didStartupTrashPurge) return;
    final ran = await _purgeExpiredTrash();
    if (ran) {
      _didStartupTrashPurge = true;
      unawaited(_syncICloudVaultIfLocalOnly());
    }
  }

  Future<void> _retryPendingPhotoUploads() async {
    if (!mounted || ref.read(deviceLockedProvider)) return;
    final auth = ref.read(authProvider);
    if (!auth.isSignedIn) return;
    await ref
        .read(syncStateProvider.notifier)
        .retryPendingPhotoUploads(forceRetry: true);
  }

  Future<bool> _purgeExpiredTrash() async {
    if (!mounted) return false;
    final sweeper = ref.read(orphanPhotoSweeperProvider);
    if (sweeper.isPaused || ref.read(deviceLockedProvider)) return false;
    final auth = ref.read(authProvider);
    if (auth.status != AuthStatus.authenticated) return false;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted ||
        sweeper.isPaused ||
        ref.read(deviceLockedProvider) ||
        ref.read(authProvider).status != AuthStatus.authenticated ||
        prefs.getBool(SyncNotifier.pendingWipeKey) == true) {
      return false;
    }
    try {
      await ref.read(pieceWriterProvider).purgeExpiredTrash();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _retryPendingOrphanSweep() async {
    final sweeper = ref.read(orphanPhotoSweeperProvider);
    if (!sweeper.hasPendingCleanup) return;
    if (sweeper.isPaused || ref.read(deviceLockedProvider)) return;
    final photoPaths = ref.read(photoPathsProvider);
    if (photoPaths.documentsPath == null) return;
    final prefs = await SharedPreferences.getInstance();
    bool shouldAbort() =>
        !mounted ||
        sweeper.isPaused ||
        ref.read(deviceLockedProvider) ||
        prefs.getBool(SyncNotifier.pendingWipeKey) == true ||
        prefs.getBool(OrphanPhotoSweeper.deferSweepUntilSyncKey) == true;
    if (shouldAbort()) return;
    await sweeper.sweep(
      db: ref.read(databaseProvider),
      photoPaths: photoPaths,
      shouldAbort: shouldAbort,
    );
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'Potter Journal',
      theme: AppTheme.light,
      routerConfig: router,
      // The launch mark sits above the whole app, so the app builds and loads
      // underneath it instead of after it.
      builder: (context, child) => Stack(
        children: [
          if (child != null) Positioned.fill(child: child),
          const SplashGate(),
        ],
      ),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en')],
    );
  }
}
