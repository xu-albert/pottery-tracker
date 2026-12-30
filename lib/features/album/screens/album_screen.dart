import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/local_backup_provider.dart';
import '../../../providers/pieces_provider.dart';
import '../../../providers/sync_provider.dart';
import '../../../services/icloud_vault_service.dart';
import '../../../services/sync_service.dart';
import '../../settings/widgets/local_backup_consent_sheet.dart';
import '../widgets/album_grid.dart';
import '../widgets/search_bar.dart' as app;
import '../widgets/filter_chips.dart';
import '../widgets/empty_state.dart';

class AlbumScreen extends ConsumerWidget {
  const AlbumScreen({super.key});

  Future<void> _dismissLocalOnlyBanner(WidgetRef ref) async {
    ref.read(localBackupBannerDismissedProvider.notifier).state = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(SyncService.localBackupBannerDismissedKey, true);
  }

  Future<void> _dismissZeroPhotoWarning(WidgetRef ref) async {
    ref.read(zeroPhotoPullWarningProvider.notifier).state = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(SyncService.zeroPhotoPullWarningKey);
  }

  Widget? _buildBackupBanner(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) {
    final zeroPhotoWarning = ref.watch(zeroPhotoPullWarningProvider);
    if (zeroPhotoWarning) {
      return _CompactStatusBanner(
        icon: Icons.shield_outlined,
        message: l10n.bannerZeroPhotoPullMessage,
        tone: _BannerTone.warning,
        actionLabel: l10n.bannerDetailsAction,
        onAction: () => GoRouter.maybeOf(context)?.go('/settings'),
        dismissTooltip: l10n.dismiss,
        onDismiss: () => unawaited(_dismissZeroPhotoWarning(ref)),
      );
    }

    final auth = ref.watch(authProvider);
    final localOwner = ref.watch(localDataOwnerProvider);

    // Silent sign-out: device belongs to a cloud account that lost its session.
    if (localOwner != null && !auth.isSignedIn) {
      return _CompactStatusBanner(
        icon: Icons.cloud_off,
        message: l10n.bannerSignedOutMessage,
        tone: _BannerTone.warning,
        actionLabel: l10n.bannerSignInAction,
        onAction: () => GoRouter.maybeOf(context)?.go('/settings'),
      );
    }

    final summary =
        ref.watch(photoBackupSummaryProvider).valueOrNull ??
        const PhotoBackupSummary();

    if (auth.isSignedIn && summary.failedCount > 0) {
      final isSyncing = ref.watch(
        syncStateProvider.select((s) => s.status == SyncStatus.syncing),
      );
      return _CompactStatusBanner(
        icon: Icons.cloud_off,
        message: l10n.bannerFailedUploadsMessage(summary.failedCount),
        tone: _BannerTone.warning,
        actionLabel: l10n.bannerRetryAction,
        onAction: isSyncing
            ? null
            : () => ref.read(syncStateProvider.notifier).verifyAndBackUpAll(),
      );
    }

    if (auth.isSignedIn && summary.unrecoverableCount > 0) {
      return _CompactStatusBanner(
        icon: Icons.warning_amber_rounded,
        message: l10n.bannerUnrecoverableMessage(summary.unrecoverableCount),
        tone: _BannerTone.warning,
        actionLabel: l10n.bannerDetailsAction,
        onAction: () => GoRouter.maybeOf(context)?.go('/settings'),
      );
    }

    // Genuine local-only session: surface iCloud vault offline/error state if
    // opted in, otherwise show the dismissible backup setup banner.
    if (!auth.isSignedIn && localOwner == null) {
      final localBackup = ref.watch(localBackupStateProvider);
      final localSummary =
          ref.watch(localPhotoBackupSummaryProvider).valueOrNull ??
          const LocalPhotoBackupSummary();

      if (localBackup.choice == LocalBackupChoice.icloudVault) {
        if (localSummary.unrecoverableCount > 0) {
          return _CompactStatusBanner(
            icon: Icons.warning_amber_rounded,
            message: l10n.bannerUnrecoverableMessage(
              localSummary.unrecoverableCount,
            ),
            tone: _BannerTone.warning,
            actionLabel: l10n.bannerDetailsAction,
            onAction: () => GoRouter.maybeOf(context)?.go('/settings'),
          );
        }
        if (localBackup.isOfflineWaiting && !localSummary.allBackedUp) {
          return _CompactStatusBanner(
            icon: Icons.cloud_queue,
            message: l10n.icloudVaultOfflineWaiting,
            tone: _BannerTone.neutral,
            actionLabel: l10n.bannerDetailsAction,
            onAction: () => GoRouter.maybeOf(context)?.go('/settings'),
          );
        }
        if (localSummary.failedCount > 0) {
          return _CompactStatusBanner(
            icon: Icons.cloud_off,
            message: l10n.bannerFailedUploadsMessage(localSummary.failedCount),
            tone: _BannerTone.warning,
            actionLabel: l10n.bannerRetryAction,
            onAction: localBackup.isSyncingVault
                ? null
                : () => ref
                      .read(localBackupStateProvider.notifier)
                      .syncICloudVaultNow(),
          );
        }
        if (localBackup.lastErrorCode != null) {
          return _CompactStatusBanner(
            icon: Icons.cloud_off,
            message: l10n.bannerICloudErrorMessage,
            tone: _BannerTone.warning,
            actionLabel: l10n.bannerRetryAction,
            onAction: localBackup.isSyncingVault
                ? null
                : () => ref
                      .read(localBackupStateProvider.notifier)
                      .syncICloudVaultNow(),
          );
        }
        return null;
      }

      if (localBackup.choice == LocalBackupChoice.declined) {
        return null;
      }

      final dismissed = ref.watch(localBackupBannerDismissedProvider);
      if (!dismissed && summary.totalPhotos > 0) {
        return _CompactStatusBanner(
          icon: Icons.backup_outlined,
          message: l10n.bannerLocalOnlyMessage,
          tone: _BannerTone.neutral,
          actionLabel: l10n.bannerBackupSetupAction,
          onAction: () => showLocalBackupConsentSheet(context),
          dismissTooltip: l10n.dismiss,
          onDismiss: () => unawaited(_dismissLocalOnlyBanner(ref)),
        );
      }
    }

    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final piecesAsync = ref.watch(filteredPiecesProvider);
    final banner = _buildBackupBanner(context, ref, l10n);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: Column(
        children: [
          app.PiecesSearchBar(isArchived: ref.watch(archivedFilterProvider)),
          const FilterChips(),
          ?banner,
          if (ref.watch(archivedFilterProvider))
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSizes.md,
                  AppSizes.xs,
                  AppSizes.md,
                  0,
                ),
                child: Text(
                  'Archived pieces are read-only.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.charcoal.withValues(alpha: 0.5),
                  ),
                ),
              ),
            ),
          Expanded(
            child: piecesAsync.when(
              skipLoadingOnReload: true,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (pieces) {
                if (pieces.isEmpty) return const EmptyState();
                final isArchived = ref.watch(archivedFilterProvider);
                final viewMode = ref.watch(viewModeProvider);
                return AlbumGrid(
                  pieces: pieces,
                  viewMode: viewMode,
                  isArchived: isArchived,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

enum _BannerTone { warning, neutral }

class _CompactStatusBanner extends StatelessWidget {
  const _CompactStatusBanner({
    required this.icon,
    required this.message,
    required this.tone,
    this.actionLabel,
    this.onAction,
    this.dismissTooltip,
    this.onDismiss,
  });

  final IconData icon;
  final String message;
  final _BannerTone tone;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? dismissTooltip;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final bgColor = tone == _BannerTone.warning
        ? const Color(0xFFFFF4E5)
        : AppColors.charcoal.withValues(alpha: 0.06);
    final iconColor = tone == _BannerTone.warning
        ? const Color(0xFFB25E09)
        : AppColors.charcoal.withValues(alpha: 0.7);

    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppSizes.md,
        AppSizes.xs,
        AppSizes.md,
        AppSizes.xs,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSizes.sm,
        vertical: AppSizes.xs,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppSizes.radiusSm),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: iconColor),
          const SizedBox(width: AppSizes.sm),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall,
              softWrap: true,
            ),
          ),
          if (actionLabel != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: AppSizes.sm),
              ),
              child: Text(actionLabel!),
            ),
          if (onDismiss != null)
            IconButton(
              icon: const Icon(Icons.close, size: 18),
              tooltip: dismissTooltip,
              onPressed: onDismiss,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            ),
        ],
      ),
    );
  }
}
