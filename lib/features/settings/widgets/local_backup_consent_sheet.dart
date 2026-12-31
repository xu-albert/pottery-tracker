import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_sizes.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/local_backup_provider.dart';
import '../../../widgets/app_snackbar.dart';

/// Prompts the user to confirm exporting an unencrypted, user-managed `.zip`
/// backup archive before decrypting photos out of the app sandbox.
Future<bool> confirmUnencryptedArchiveExport(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final confirmed = await showCupertinoDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => CupertinoAlertDialog(
      title: Text(l10n.localBackupUnencryptedExportTitle),
      content: Text(l10n.localBackupUnencryptedExportMessage),
      actions: [
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.cancel),
        ),
        CupertinoDialogAction(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.localBackupExportAction),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// Shows the plain opt-in consent sheet before enabling off-device local-only
/// backup (iCloud Drive Vault on iOS, Portable Backup Archive on iOS/Android)
/// or explicitly declining ("Keep on this phone only").
Future<void> showLocalBackupConsentSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const LocalBackupConsentSheet(),
  );
}

class LocalBackupConsentSheet extends ConsumerStatefulWidget {
  const LocalBackupConsentSheet({super.key});

  @override
  ConsumerState<LocalBackupConsentSheet> createState() =>
      _LocalBackupConsentSheetState();
}

class _LocalBackupConsentSheetState
    extends ConsumerState<LocalBackupConsentSheet> {
  bool _busy = false;

  bool get _isIOS => defaultTargetPlatform == TargetPlatform.iOS;

  Future<void> _enableICloud() async {
    if (_busy) return;
    setState(() => _busy = true);
    final l10n = AppLocalizations.of(context)!;
    try {
      final result = await ref
          .read(localBackupStateProvider.notifier)
          .enableICloudVault();
      if (!mounted) return;
      Navigator.of(context).pop();
      if (result.succeeded) {
        AppSnackbar.show(
          context,
          message: l10n.icloudVaultBackedUpCount(
            result.backedUpPhotos,
            result.totalPhotos,
          ),
        );
      } else if (result.errorCode == 'offline_waiting') {
        AppSnackbar.show(context, message: l10n.icloudVaultOfflineWaiting);
      } else if (result.errorCode == 'icloud_disabled' ||
          result.errorCode == 'no_container') {
        AppSnackbar.show(context, message: l10n.icloudVaultErrorDisabled);
      } else if (result.errorCode == 'quota_exceeded') {
        AppSnackbar.show(context, message: l10n.icloudVaultErrorQuota);
      } else if (result.errorCode == 'empty_local_over_non_empty_vault') {
        AppSnackbar.show(context, message: l10n.icloudVaultErrorEmptyOverwrite);
      } else if (result.errorCode == 'unreadable_local_photo') {
        AppSnackbar.show(context, message: l10n.icloudVaultErrorUnreadable);
      } else {
        AppSnackbar.show(context, message: l10n.icloudVaultErrorGeneric);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportArchive() async {
    if (_busy) return;
    final confirmed = await confirmUnencryptedArchiveExport(context);
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    final l10n = AppLocalizations.of(context)!;
    try {
      final result = await ref
          .read(localBackupStateProvider.notifier)
          .exportPortableArchive();
      if (!mounted) return;
      Navigator.of(context).pop();
      if (result != null) {
        final message = result.skippedUnreadablePhotos > 0
            ? l10n.portableArchiveExportSuccessWithSkipped(
                result.pieceCount,
                result.photoCount,
                result.skippedUnreadablePhotos,
              )
            : l10n.portableArchiveExportSuccess(
                result.pieceCount,
                result.photoCount,
              );
        AppSnackbar.show(context, message: message);
      }
    } catch (_) {
      if (!mounted) return;
      AppSnackbar.show(context, message: l10n.portableArchiveExportFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decline() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(localBackupStateProvider.notifier).declineLocalBackup();
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSizes.lg,
        AppSizes.lg,
        AppSizes.lg,
        MediaQuery.of(context).viewInsets.bottom + AppSizes.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.localBackupConsentTitle,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSizes.sm),
          Text(
            _isIOS
                ? l10n.localBackupConsentIosBody
                : l10n.localBackupConsentAndroidBody,
            style: theme.textTheme.bodyMedium,
          ),
          if (_isIOS) ...[
            const SizedBox(height: AppSizes.sm),
            Text(
              l10n.localBackupOfflineLimitNote,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSizes.sm),
            Text(
              l10n.localBackupPassphraseHint,
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: AppSizes.sm),
          Text(
            l10n.localBackupDeclineWarning,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: AppSizes.lg),
          if (_isIOS) ...[
            FilledButton(
              onPressed: _busy ? null : _enableICloud,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: Text(l10n.localBackupEnableICloud),
            ),
            const SizedBox(height: AppSizes.sm),
            OutlinedButton(
              onPressed: _busy ? null : _exportArchive,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: Text(l10n.portableArchiveExportTitle),
            ),
          ] else ...[
            FilledButton(
              onPressed: _busy ? null : _exportArchive,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: Text(l10n.portableArchiveExportTitle),
            ),
          ],
          const SizedBox(height: AppSizes.sm),
          TextButton(
            onPressed: _busy ? null : _decline,
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: Text(l10n.localBackupKeepOnPhoneOnly),
          ),
        ],
      ),
    );
  }
}
