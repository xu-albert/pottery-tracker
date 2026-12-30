import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/pieces_provider.dart';
import '../../../providers/sync_provider.dart';
import '../widgets/album_grid.dart';
import '../widgets/search_bar.dart' as app;
import '../widgets/filter_chips.dart';
import '../widgets/empty_state.dart';

/// Tracks whether the user dismissed the local-only backup banner for this
/// session so it stays unobtrusive.
final localBackupBannerDismissedProvider = StateProvider<bool>((ref) => false);

class AlbumScreen extends ConsumerWidget {
  const AlbumScreen({super.key});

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
      return _CompactStatusBanner(
        icon: Icons.cloud_off,
        message: l10n.bannerFailedUploadsMessage(summary.failedCount),
        tone: _BannerTone.warning,
        actionLabel: l10n.bannerRetryAction,
        onAction: () =>
            ref.read(syncStateProvider.notifier).verifyAndBackUpAll(),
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

    // Genuine local-only session with photos stored only on this device.
    final dismissed = ref.watch(localBackupBannerDismissedProvider);
    if (!auth.isSignedIn &&
        localOwner == null &&
        !dismissed &&
        summary.totalPhotos > 0) {
      return _CompactStatusBanner(
        icon: Icons.backup_outlined,
        message: l10n.bannerLocalOnlyMessage,
        tone: _BannerTone.neutral,
        actionLabel: l10n.bannerBackupSetupAction,
        onAction: () => GoRouter.maybeOf(context)?.go('/settings'),
        onDismiss: () =>
            ref.read(localBackupBannerDismissedProvider.notifier).state = true,
      );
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
    this.onDismiss,
  });

  final IconData icon;
  final String message;
  final _BannerTone tone;
  final String? actionLabel;
  final VoidCallback? onAction;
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
        children: [
          Icon(icon, size: 18, color: iconColor),
          const SizedBox(width: AppSizes.sm),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                minimumSize: const Size(44, 36),
                padding: const EdgeInsets.symmetric(horizontal: AppSizes.sm),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(actionLabel!),
            ),
          if (onDismiss != null)
            IconButton(
              icon: const Icon(Icons.close, size: 16),
              onPressed: onDismiss,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
        ],
      ),
    );
  }
}
