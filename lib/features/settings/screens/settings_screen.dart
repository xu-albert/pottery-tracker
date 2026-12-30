import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/local_backup_provider.dart';
import '../../../providers/sync_provider.dart';
import '../../../services/auth_service.dart';
import '../../../services/icloud_vault_service.dart';
import '../../../services/local_backup_channel.dart';
import '../../../services/portable_backup_service.dart';
import '../../../services/sync_service.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../providers/transfer_provider.dart';
import '../../../widgets/app_snackbar.dart';
import '../widgets/local_backup_consent_sheet.dart';
import '../widgets/transfer_passphrase_sheet.dart';

/// How long a partial-failure message stays up.
///
/// These carry an instruction rather than an acknowledgement — two sequential
/// steps, in one case — so they get longer than the default. It is not the
/// whole answer for the outcomes that redirect: what survives the message is
/// [accountDeletionOwedProvider], which the screen they land on reads.
const _partialOutcomeDuration = Duration(seconds: 8);

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  AuthService get _authService => ref.read(authServiceProvider);
  bool _isLinking = false;
  bool _isSigningOut = false;
  bool _isDeletingAccount = false;

  Future<void> _linkProvider({
    required Future<void> Function() linkFn,
    required String successMessage,
  }) async {
    if (_isLinking) return;
    setState(() => _isLinking = true);
    final l10n = AppLocalizations.of(context)!;
    try {
      await linkFn();
      ref.read(authProvider.notifier).refreshProviders();
      if (mounted) {
        AppSnackbar.show(context, message: successMessage);
      }
    } on SignInCancelledException {
      if (mounted) {
        AppSnackbar.show(context, message: l10n.signInCancelled);
      }
    } on AccountAlreadyLinkedException {
      if (mounted) {
        AppSnackbar.show(context, message: l10n.accountAlreadyLinked);
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.show(context, message: e.toString());
      }
    } finally {
      if (mounted) setState(() => _isLinking = false);
    }
  }

  Future<void> _unlinkProvider({
    required Future<void> Function() unlinkFn,
    required String providerName,
    required String successMessage,
  }) async {
    if (_isLinking) return;
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(l10n.disconnectConfirmTitle(providerName)),
        content: Text(l10n.disconnectConfirmMessage),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.disconnect),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isLinking = true);
    try {
      await unlinkFn();
      ref.read(authProvider.notifier).refreshProviders();
      if (mounted) {
        AppSnackbar.show(context, message: successMessage);
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.show(context, message: e.toString());
      }
    } finally {
      if (mounted) setState(() => _isLinking = false);
    }
  }

  Future<void> _signInWith({required Future<User> Function() signInFn}) async {
    if (_isLinking) return;
    setState(() => _isLinking = true);
    final l10n = AppLocalizations.of(context)!;
    try {
      final user = await signInFn();
      if (mounted) {
        ref.read(authProvider.notifier).signIn(user);
      }
    } on SignInCancelledException {
      if (mounted) {
        AppSnackbar.show(context, message: l10n.signInCancelled);
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.show(context, message: e.toString());
      }
    } finally {
      if (mounted) setState(() => _isLinking = false);
    }
  }

  /// Signs out, which also destroys this device's local pottery data.
  ///
  /// The wipe is not optional: anything left behind is uploaded into the next
  /// account's cloud tree on its first sync. Because it is destructive, the
  /// confirmation says so in full and cannot be dismissed into a sign-out by
  /// accident — the barrier is inert, Cancel is the default action, and a
  /// dismissed dialog resolves to "cancel". It also says how many changes
  /// have not reached the cloud yet, watched live so a backup finishing while
  /// it is open is reflected. Confirming tries one bounded backup of them
  /// before anything is erased; if that cannot finish, sign-out goes ahead on
  /// the warning given here.
  Future<void> _confirmSignOut() async {
    if (_isSigningOut) return;
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => CupertinoAlertDialog(
        title: Text(l10n.signOutConfirmTitle),
        content: Consumer(
          builder: (context, ref, _) {
            final pending = ref.watch(
              syncStateProvider.select((s) => s.pendingCount),
            );
            final unbackedUpPhotos = ref
                .watch(photoBackupSummaryProvider)
                .maybeWhen(data: (s) => s.unbackedUpCount, orElse: () => 0);
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (unbackedUpPhotos > 0) ...[
                  Text(
                    l10n.signOutUnbackedUpPhotos(unbackedUpPhotos),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: AppSizes.xs),
                ],
                if (pending > 0) ...[
                  Text(
                    l10n.signOutPendingChanges(pending),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: AppSizes.sm),
                ],
                Text(l10n.signOutConfirmMessage),
              ],
            );
          },
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.signOutAndErase),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isSigningOut = true);
    // Both read now: the wipe changes what the router watches, and the router
    // it rebuilds can take this screen away before the sign-out has finished.
    final auth = ref.read(authProvider.notifier);
    final overlay = Overlay.of(context, rootOverlay: true);
    // One message carries both outcomes, chosen once both are known; a second
    // would hide the first.
    String? signedOutMessage;
    var stillSignedInMessage = l10n.signOutIncompleteDeviceErased;
    try {
      await ref
          .read(syncStateProvider.notifier)
          .signOutAndWipeLocalData(_authService.signOut);
    } on LocalDeviceNotSecuredException catch (e) {
      // Nothing of theirs is left here, so "some data could not be deleted"
      // would be false: what is owed is the securing, which is what the lock
      // screen's retry does — and it says the same thing there.
      debugPrint('SettingsScreen: sign-out left the device unsecured: $e');
      signedOutMessage = l10n.eraseLocalDataNotSecured;
      stillSignedInMessage = l10n.signOutIncompleteDeviceNotSecured;
    } catch (e) {
      // The wipe is still flagged pending, so the lock screen takes over and
      // retries it. Say so rather than implying the device is clean.
      debugPrint('SettingsScreen: sign-out wipe failed: $e');
      signedOutMessage = l10n.signOutWipeFailed;
      stillSignedInMessage = l10n.signOutIncompleteWipeFailed;
    }
    // The session-ending callback above can fail without stopping the wipe;
    // this is the attempt that confirms Firebase let the session go.
    var signedOut = true;
    try {
      await auth.signOut();
    } on SignOutIncompleteException catch (e) {
      debugPrint('SettingsScreen: $e');
      signedOut = false;
    } finally {
      if (mounted) setState(() => _isSigningOut = false);
    }
    final message = signedOut ? signedOutMessage : stillSignedInMessage;
    if (message != null && overlay.mounted) {
      AppSnackbar.showOn(
        overlay,
        message: message,
        duration: _partialOutcomeDuration,
      );
    }
  }

  Widget _providerTile({
    required IconData icon,
    required String name,
    required bool isLinked,
    required int providerCount,
    required VoidCallback onConnect,
    required VoidCallback onDisconnect,
  }) {
    final l10n = AppLocalizations.of(context)!;
    const linkedColor = Color(0xFF2E7D32);
    const notLinkedColor = Color(0xFFE91E63);

    // Unlinking the only remaining provider leaves an account nobody can ever
    // sign into again — Firebase keeps the data and hands out no way back to
    // it. Refuse the tap and say why, rather than offering a dead one.
    final isOnlyProvider = isLinked && providerCount <= 1;

    final VoidCallback? onTap;
    if (_isLinking || isOnlyProvider) {
      onTap = null;
    } else if (!isLinked) {
      onTap = onConnect;
    } else {
      onTap = onDisconnect;
    }

    return ListTile(
      leading: Icon(icon),
      title: Text(name),
      subtitle: isOnlyProvider ? Text(l10n.lastProviderCannotDisconnect) : null,
      onTap: onTap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            isLinked ? l10n.linked : l10n.notLinked,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: isLinked ? linkedColor : notLinkedColor,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(width: 6),
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: isLinked ? linkedColor : notLinkedColor,
                width: 2,
              ),
              color: isLinked ? linkedColor : Colors.transparent,
            ),
            child: isLinked
                ? const Icon(Icons.check, color: Colors.white, size: 16)
                : null,
          ),
        ],
      ),
    );
  }

  /// Maps sanitized internal backup error codes to plain-English localized
  /// messages (Clean UI Practice 3: the person's words, never raw codes).
  static String _localizedBackupError(AppLocalizations l10n, String code) {
    switch (code) {
      case 'unavailable':
      case 'network_error':
      case 'network-request-failed':
        return l10n.backupErrorOffline;
      case 'timeout':
      case 'retry-limit-exceeded':
        return l10n.backupErrorTimeout;
      case 'unreadable_no_cloud_copy':
      case 'decryption_failed':
        return l10n.backupErrorUnreadable;
      case 'unauthorized':
      case 'unauthenticated':
      case 'permission-denied':
        return l10n.backupErrorPermission;
      case 'quota-exceeded':
        return l10n.backupErrorQuota;
      default:
        return l10n.backupErrorGeneric;
    }
  }

  static String _localizedICloudError(AppLocalizations l10n, String code) {
    switch (code) {
      case 'offline_waiting':
        return l10n.icloudVaultOfflineWaiting;
      case 'icloud_disabled':
      case 'no_container':
        return l10n.icloudVaultErrorDisabled;
      case 'quota_exceeded':
        return l10n.icloudVaultErrorQuota;
      case 'empty_local_over_non_empty_vault':
        return l10n.icloudVaultErrorEmptyOverwrite;
      case 'unreadable_local_photo':
        return l10n.icloudVaultErrorUnreadable;
      default:
        return l10n.icloudVaultErrorGeneric;
    }
  }

  static String _localizedArchiveError(
    AppLocalizations l10n,
    ArchiveIntegrityErrorCode code,
  ) {
    switch (code) {
      case ArchiveIntegrityErrorCode.missingFile:
        return l10n.portableArchiveErrorMissing;
      case ArchiveIntegrityErrorCode.checksumMismatch:
      case ArchiveIntegrityErrorCode.corruptPhoto:
        return l10n.portableArchiveErrorChecksum;
      case ArchiveIntegrityErrorCode.unsupportedVersion:
        return l10n.portableArchiveErrorVersion;
      case ArchiveIntegrityErrorCode.corruptArchive:
      case ArchiveIntegrityErrorCode.missingMetadata:
      case ArchiveIntegrityErrorCode.unsafePath:
        return l10n.portableArchiveErrorCorrupt;
      case ArchiveIntegrityErrorCode.storageUnavailable:
        return l10n.portableArchiveErrorGeneric;
    }
  }

  Future<void> _exportPortableArchive() async {
    final confirmed = await confirmUnencryptedArchiveExport(context);
    if (!confirmed || !mounted) return;
    final l10n = AppLocalizations.of(context)!;
    try {
      final result = await ref
          .read(localBackupStateProvider.notifier)
          .exportPortableArchive();
      if (!mounted || result == null) return;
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
    } on ArchiveRestoreRefusedException {
      if (!mounted) return;
      AppSnackbar.show(
        context,
        message: l10n.portableArchiveRestoreRefusedLocked,
      );
    } catch (_) {
      if (!mounted) return;
      AppSnackbar.show(context, message: l10n.portableArchiveExportFailed);
    }
  }

  Future<void> _confirmTurnOffICloudVault() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => CupertinoAlertDialog(
        title: Text(l10n.icloudVaultTurnOffConfirmTitle),
        content: Text(l10n.icloudVaultTurnOffConfirmMessage),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.icloudVaultTurnOff),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(localBackupStateProvider.notifier).declineLocalBackup();
  }

  Future<void> _restorePortableArchive(AuthState auth) async {
    final l10n = AppLocalizations.of(context)!;
    var allowSignedInRestore = false;
    if (auth.isSignedIn) {
      final confirmed = await showCupertinoDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => CupertinoAlertDialog(
          title: Text(l10n.portableArchiveSignedInConfirmTitle),
          content: Text(l10n.portableArchiveSignedInConfirmMessage),
          actions: [
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.cancel),
            ),
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.restore),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      allowSignedInRestore = true;
    }

    try {
      final result = await ref
          .read(localBackupStateProvider.notifier)
          .restorePortableArchive(allowSignedInRestore: allowSignedInRestore);
      if (!mounted || result == null) return;
      AppSnackbar.show(
        context,
        message: l10n.portableArchiveRestoreSuccess(
          result.pieceCount,
          result.photoCount,
        ),
      );
    } on ArchiveRestoreRefusedException catch (e) {
      if (!mounted) return;
      final message = e.reason == ArchiveRestoreRefusedReason.foreignLocked
          ? l10n.portableArchiveRestoreRefusedLocked
          : l10n.portableArchiveSignedInConfirmMessage;
      AppSnackbar.show(context, message: message);
    } on ArchiveIntegrityException catch (e) {
      if (!mounted) return;
      AppSnackbar.show(context, message: _localizedArchiveError(l10n, e.code));
    } catch (_) {
      if (!mounted) return;
      AppSnackbar.show(context, message: l10n.portableArchiveErrorGeneric);
    }
  }

  Future<void> _restoreFromICloudVault() async {
    final l10n = AppLocalizations.of(context)!;
    try {
      final result = await ref
          .read(localBackupStateProvider.notifier)
          .restoreFromICloudVault();
      if (!mounted) return;
      AppSnackbar.show(
        context,
        message: l10n.portableArchiveRestoreSuccess(
          result.pieceCount,
          result.photoCount,
        ),
      );
    } on ArchiveRestoreRefusedException {
      if (!mounted) return;
      AppSnackbar.show(
        context,
        message: l10n.portableArchiveRestoreRefusedLocked,
      );
    } on LocalBackupPlatformException catch (e) {
      if (!mounted) return;
      AppSnackbar.show(context, message: _localizedICloudError(l10n, e.code));
    } on ArchiveIntegrityException catch (e) {
      if (!mounted) return;
      AppSnackbar.show(context, message: _localizedArchiveError(l10n, e.code));
    } catch (_) {
      if (!mounted) return;
      AppSnackbar.show(context, message: l10n.portableArchiveErrorGeneric);
    }
  }

  Widget _buildLocalOnlyBackupTiles(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) {
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    final localState = ref.watch(localBackupStateProvider);
    final localSummary =
        ref.watch(localPhotoBackupSummaryProvider).valueOrNull ??
        const LocalPhotoBackupSummary();

    if (!isIOS) {
      final subtitle = localState.choice == LocalBackupChoice.declined
          ? l10n.icloudVaultDeclinedSubtitle
          : l10n.androidLocalOnlyBackupSubtitle;
      return ListTile(
        leading: const Icon(Icons.cloud_off),
        title: Text(l10n.icloudVaultNotBackedUp),
        subtitle: Text(subtitle),
        trailing: TextButton(
          onPressed: () => showLocalBackupConsentSheet(context),
          child: Text(l10n.icloudVaultSetUp),
        ),
      );
    }

    if (localState.choice != LocalBackupChoice.icloudVault) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.cloud_off),
            title: Text(l10n.icloudVaultNotBackedUp),
            subtitle: Text(
              localState.choice == LocalBackupChoice.declined
                  ? l10n.icloudVaultDeclinedSubtitle
                  : l10n.icloudVaultUnsetSubtitle,
            ),
            trailing: TextButton(
              onPressed: () => showLocalBackupConsentSheet(context),
              child: Text(l10n.icloudVaultSetUp),
            ),
          ),
          ListTile(
            enabled: !localState.isRestoringArchive,
            leading: const Icon(Icons.cloud_download_outlined),
            title: Text(l10n.icloudVaultRestoreTitle),
            subtitle: Text(l10n.icloudVaultRestoreSubtitle),
            onTap: localState.isRestoringArchive
                ? null
                : _restoreFromICloudVault,
          ),
        ],
      );
    }

    final subtitleLines = <String>[];
    if (localState.isOfflineWaiting) {
      subtitleLines.add(l10n.icloudVaultOfflineWaiting);
    } else if (localState.lastErrorCode != null) {
      subtitleLines.add(_localizedICloudError(l10n, localState.lastErrorCode!));
    }
    if (localSummary.totalPhotos > 0) {
      subtitleLines.add(
        l10n.icloudVaultBackedUpCount(
          localSummary.backedUpCount,
          localSummary.totalPhotos,
        ),
      );
    }
    if (localSummary.failedCount > 0) {
      subtitleLines.add(l10n.backupFailedCount(localSummary.failedCount));
    }
    if (localSummary.unrecoverableCount > 0) {
      subtitleLines.add(
        l10n.backupUnrecoverableCount(localSummary.unrecoverableCount),
      );
    }
    final verifiedAt = localSummary.lastVerifiedAt ?? localState.lastSyncedAt;
    if (verifiedAt != null) {
      subtitleLines.add(
        l10n.backupLastVerified(DateFormat.yMMMd().add_jm().format(verifiedAt)),
      );
    }

    final hasIssues =
        localState.lastErrorCode != null ||
        localSummary.failedCount > 0 ||
        localSummary.unrecoverableCount > 0;
    final icon = localState.isSyncingVault
        ? Icons.cloud_sync
        : hasIssues
        ? Icons.cloud_off
        : localSummary.allBackedUp
        ? Icons.cloud_done
        : Icons.cloud_upload;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: Icon(icon),
          title: Text(
            localState.isSyncingVault
                ? l10n.icloudVaultSyncing
                : l10n.icloudVaultTitle,
          ),
          subtitle: subtitleLines.isEmpty
              ? null
              : Text(subtitleLines.join('\n')),
          trailing: localState.isSyncingVault
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: () => ref
                          .read(localBackupStateProvider.notifier)
                          .syncICloudVaultNow(),
                      child: Text(
                        localState.lastErrorCode != null
                            ? l10n.bannerRetryAction
                            : l10n.icloudVaultBackUpNow,
                      ),
                    ),
                    TextButton(
                      onPressed: _confirmTurnOffICloudVault,
                      child: Text(l10n.icloudVaultTurnOff),
                    ),
                  ],
                ),
        ),
        ListTile(
          enabled: !localState.isRestoringArchive,
          leading: const Icon(Icons.cloud_download_outlined),
          title: Text(l10n.icloudVaultRestoreTitle),
          subtitle: Text(l10n.icloudVaultRestoreSubtitle),
          onTap: localState.isRestoringArchive ? null : _restoreFromICloudVault,
        ),
      ],
    );
  }

  Widget _buildSyncTile(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    AuthState auth,
  ) {
    if (!auth.isSignedIn) {
      return _buildLocalOnlyBackupTiles(context, ref, l10n);
    }

    final syncState = ref.watch(syncStateProvider);
    final summaryAsync = ref.watch(photoBackupSummaryProvider);
    final summaryLoading = summaryAsync.isLoading && !summaryAsync.hasValue;
    final summary = summaryAsync.valueOrNull ?? const PhotoBackupSummary();
    final hasUnverifiedPhotos = summary.totalPhotos > 0 && !summary.allBackedUp;

    final pendingLabel = syncState.pendingCount > 0
        ? l10n.syncPending(syncState.pendingCount)
        : null;

    final IconData icon;
    final String title;
    final subtitleLines = <String>[];
    Widget? trailing;

    switch (syncState.status) {
      case SyncStatus.syncing:
        icon = Icons.cloud_sync;
        title = l10n.syncSyncing;
        if (pendingLabel != null) subtitleLines.add(pendingLabel);
        if (summary.totalPhotos > 0) {
          subtitleLines.add(
            l10n.photosBackedUpCount(
              summary.backedUpCount,
              summary.totalPhotos,
            ),
          );
        }
        trailing = const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        );
      case SyncStatus.idle:
        if (pendingLabel != null) {
          icon = Icons.cloud_upload;
          title = pendingLabel;
        } else if (summaryLoading) {
          icon = Icons.cloud_sync;
          title = l10n.backupCheckingStatus;
        } else if (hasUnverifiedPhotos) {
          icon = summary.hasFailures ? Icons.cloud_off : Icons.cloud_upload;
          title = l10n.photosBackedUpCount(
            summary.backedUpCount,
            summary.totalPhotos,
          );
        } else {
          icon = Icons.cloud_done;
          title = l10n.syncBackedUp;
        }
        if (summary.totalPhotos > 0 &&
            (!hasUnverifiedPhotos || pendingLabel != null)) {
          subtitleLines.add(
            l10n.photosBackedUpCount(
              summary.backedUpCount,
              summary.totalPhotos,
            ),
          );
        }
        if (summary.failedCount > 0) {
          subtitleLines.add(l10n.backupFailedCount(summary.failedCount));
        }
        if (summary.unrecoverableCount > 0) {
          subtitleLines.add(
            l10n.backupUnrecoverableCount(summary.unrecoverableCount),
          );
        }
        if (summary.latestErrorCode != null && summary.hasFailures) {
          subtitleLines.add(
            _localizedBackupError(l10n, summary.latestErrorCode!),
          );
        }
        if (summary.lastVerifiedAt != null) {
          subtitleLines.add(
            l10n.backupLastVerified(
              DateFormat.yMMMd().add_jm().format(summary.lastVerifiedAt!),
            ),
          );
        } else if (syncState.lastSyncedAt != null) {
          subtitleLines.add(
            l10n.syncLastSynced(
              DateFormat.yMMMd().add_jm().format(syncState.lastSyncedAt!),
            ),
          );
        }
        trailing = GestureDetector(
          onLongPress: () =>
              ref.read(syncStateProvider.notifier).syncNow(forceFullSync: true),
          child: TextButton(
            onPressed: () => ref.read(syncStateProvider.notifier).syncNow(),
            child: Text(l10n.syncNow),
          ),
        );
      case SyncStatus.error:
        icon = Icons.cloud_off;
        title = pendingLabel ?? l10n.syncError;
        final reason = syncState.errorMessage == SyncState.unavailableErrorCode
            ? l10n.syncOffline
            : syncState.errorMessage;
        if (reason != null && reason.isNotEmpty) subtitleLines.add(reason);
        if (summary.totalPhotos > 0) {
          subtitleLines.add(
            l10n.photosBackedUpCount(
              summary.backedUpCount,
              summary.totalPhotos,
            ),
          );
        }
        if (summary.failedCount > 0) {
          subtitleLines.add(l10n.backupFailedCount(summary.failedCount));
        }
        if (summary.unrecoverableCount > 0) {
          subtitleLines.add(
            l10n.backupUnrecoverableCount(summary.unrecoverableCount),
          );
        }
        if (summary.latestErrorCode != null && summary.hasFailures) {
          subtitleLines.add(
            _localizedBackupError(l10n, summary.latestErrorCode!),
          );
        }
        trailing = GestureDetector(
          onLongPress: () =>
              ref.read(syncStateProvider.notifier).syncNow(forceFullSync: true),
          child: TextButton(
            onPressed: () => ref.read(syncStateProvider.notifier).syncNow(),
            child: Text(l10n.syncNow),
          ),
        );
      // Both blocked reasons lock the device read-only at the router, so
      // Settings is unmounted in exactly the states this would draw and the
      // recovery lives on the lock screen instead. It is folded in with
      // "backup off" rather than given words of its own, because words here
      // could only ever be wrong.
      case SyncStatus.blocked:
      case SyncStatus.disabled:
        icon = Icons.cloud_off;
        title = l10n.syncDisabled;
    }

    final subtitle = subtitleLines.join('\n');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: subtitle.isEmpty ? null : Text(subtitle),
          trailing: trailing,
        ),
        if (syncState.status != SyncStatus.blocked &&
            syncState.status != SyncStatus.disabled)
          ListTile(
            enabled: syncState.status != SyncStatus.syncing,
            leading: const Icon(Icons.verified_user_outlined),
            title: Text(l10n.verifyAndBackUpAll),
            onTap: syncState.status == SyncStatus.syncing
                ? null
                : () =>
                      ref.read(syncStateProvider.notifier).verifyAndBackUpAll(),
          ),
      ],
    );
  }

  /// Who this device is signed in as. A local-only user is not signed in,
  /// although the app treats them as authenticated.
  static String _signedInStatus(AppLocalizations l10n, AuthState auth) {
    if (!auth.isSignedIn) return l10n.notSignedIn;
    final name = auth.displayName?.trim() ?? '';
    return name.isEmpty ? l10n.signedIn : l10n.signedInAs(name);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final auth = ref.watch(authProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        children: [
          // Materials section
          _SectionHeader(title: l10n.manageMaterials),
          ListTile(
            leading: const Icon(Icons.terrain),
            title: Text(l10n.manageClays),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/settings/clays'),
          ),
          ListTile(
            leading: const Icon(Icons.format_paint),
            title: Text(l10n.manageGlazes),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/settings/glazes'),
          ),
          ListTile(
            leading: const Icon(Icons.label_outline),
            title: Text(l10n.manageTags),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/settings/tags'),
          ),
          const Divider(),

          // Account section
          _SectionHeader(title: l10n.connectedAccounts),
          ListTile(
            leading: const Icon(Icons.account_circle_outlined),
            title: Text(_signedInStatus(l10n, auth)),
          ),
          _providerTile(
            icon: Icons.g_mobiledata,
            name: l10n.google,
            isLinked: auth.isGoogleLinked,
            providerCount: auth.linkedProviders.length,
            onConnect: auth.isSignedIn
                ? () => _linkProvider(
                    linkFn: _authService.linkGoogle,
                    successMessage: l10n.googleLinkedSuccess,
                  )
                : () => _signInWith(signInFn: _authService.signInWithGoogle),
            onDisconnect: () => _unlinkProvider(
              unlinkFn: _authService.unlinkGoogle,
              providerName: l10n.google,
              successMessage: l10n.googleDisconnected,
            ),
          ),
          if (defaultTargetPlatform == TargetPlatform.iOS)
            _providerTile(
              icon: Icons.apple,
              name: l10n.apple,
              isLinked: auth.isAppleLinked,
              providerCount: auth.linkedProviders.length,
              onConnect: auth.isSignedIn
                  ? () => _linkProvider(
                      linkFn: _authService.linkApple,
                      successMessage: l10n.appleLinkedSuccess,
                    )
                  : () => _signInWith(signInFn: _authService.signInWithApple),
              onDisconnect: () => _unlinkProvider(
                unlinkFn: _authService.unlinkApple,
                providerName: l10n.apple,
                successMessage: l10n.appleDisconnected,
              ),
            ),
          if (auth.isSignedIn)
            ListTile(
              leading: const Icon(Icons.logout),
              title: Text(_isSigningOut ? l10n.signingOut : l10n.signOut),
              trailing: _isSigningOut
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
              // Both wipe owners have to exclude each other, or two deletes
              // run at once and each clears the other's guard.
              onTap: (_isSigningOut || _isDeletingAccount)
                  ? null
                  : _confirmSignOut,
            ),
          const Divider(),

          // Backup & Recovery section
          _SectionHeader(title: l10n.backupAndRecovery),
          _buildSyncTile(context, ref, l10n, auth),
          ListTile(
            enabled: !ref.watch(
              localBackupStateProvider.select((s) => s.isExportingArchive),
            ),
            leading: const Icon(Icons.archive_outlined),
            title: Text(l10n.portableArchiveExportTitle),
            subtitle: Text(l10n.portableArchiveExportSubtitle),
            onTap: _exportPortableArchive,
          ),
          ListTile(
            enabled: !ref.watch(
              localBackupStateProvider.select((s) => s.isRestoringArchive),
            ),
            leading: const Icon(Icons.unarchive_outlined),
            title: Text(l10n.portableArchiveRestoreTitle),
            subtitle: Text(l10n.portableArchiveRestoreSubtitle),
            onTap: () => _restorePortableArchive(auth),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: Text(l10n.recentlyDeleted),
            subtitle: Text(
              l10n.recentlyDeletedCount(
                ref.watch(trashedItemCountProvider).valueOrNull ?? 0,
              ),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/settings/recently-deleted'),
          ),
          const Divider(),

          // Device transfer section. The key that encrypts the local database
          // never enters a phone backup, so pottery kept on this phone alone
          // does not follow the user to a new phone unless they set this.
          _SectionHeader(title: l10n.deviceTransfer),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSizes.md,
              0,
              AppSizes.md,
              AppSizes.sm,
            ),
            child: Text(
              defaultTargetPlatform != TargetPlatform.iOS
                  ? l10n.transferExplanationAndroid
                  : auth.isSignedIn
                  ? l10n.transferExplanationSignedIn
                  : l10n.transferExplanationLocalOnly,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          if (defaultTargetPlatform == TargetPlatform.iOS)
            ListTile(
              leading: const Icon(Icons.phonelink_lock_outlined),
              title: Text(l10n.transferPassphrase),
              subtitle: Text(
                ref.watch(transferKeyBackupProvider).exists()
                    ? l10n.transferPassphraseSet
                    : l10n.transferPassphraseNotSet,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await showTransferPassphraseSheet(context);
                if (mounted) setState(() {});
              },
            ),
          const Divider(),

          // Support
          ListTile(
            leading: const Icon(Icons.mail_outline),
            title: Text(l10n.sendFeedback),
            onTap: () => context.push('/feedback'),
          ),
          const Divider(),

          // About
          _SectionHeader(title: l10n.about),
          const AppVersionTile(),

          // Debug
          const Divider(),
          _SectionHeader(title: 'Account'),
          ListTile(
            // Excludes itself as well as sign-out: a second tap lands in the
            // busy early return, and its finally would otherwise re-enable the
            // sign-out tile while the first delete is still running.
            enabled: !_isSigningOut && !_isDeletingAccount,
            leading: const Icon(Icons.delete_forever, color: Colors.red),
            title: Text(
              l10n.deleteAccountTitle,
              style: const TextStyle(color: Colors.red),
            ),
            subtitle: Text(
              ref.watch(accountDeletionOwedForSessionProvider)
                  ? l10n.deleteAccountStillExists
                  : l10n.deleteAccountSubtitle,
            ),
            onTap: () async {
              final confirmed = await showCupertinoDialog<bool>(
                context: context,
                builder: (context) => CupertinoAlertDialog(
                  title: Text(l10n.deleteAccountConfirmTitle),
                  content: Text(l10n.deleteAccountConfirmMessage),
                  actions: [
                    CupertinoDialogAction(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel'),
                    ),
                    CupertinoDialogAction(
                      isDestructiveAction: true,
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Delete Everything'),
                    ),
                  ],
                ),
              );
              if (confirmed != true || !context.mounted) return;
              setState(() => _isDeletingAccount = true);
              try {
                final result = await ref
                    .read(syncStateProvider.notifier)
                    .deleteAllData();
                if (!context.mounted) return;
                switch (result) {
                  case DeleteAllDataResult.deleted:
                    break;
                  case DeleteAllDataResult.busy:
                    AppSnackbar.show(context, message: l10n.deleteAccountBusy);
                  case DeleteAllDataResult.failed:
                    AppSnackbar.show(
                      context,
                      message: l10n.deleteAccountFailed,
                    );
                  case DeleteAllDataResult.cloudDeleteIncomplete:
                    AppSnackbar.show(
                      context,
                      message: l10n.deleteAccountCloudIncomplete,
                      duration: _partialOutcomeDuration,
                    );
                  // Partial outcomes get their own words: "nothing was
                  // deleted" would be a lie once the cloud tree is gone.
                  case DeleteAllDataResult.accountSurvived:
                    AppSnackbar.show(
                      context,
                      message: l10n.deleteAccountSurvived,
                      duration: _partialOutcomeDuration,
                    );
                  case DeleteAllDataResult.localDataSurvived:
                    AppSnackbar.show(
                      context,
                      message: l10n.deleteAccountLocalSurvived,
                      duration: _partialOutcomeDuration,
                    );
                  case DeleteAllDataResult.accountAndLocalDataSurvived:
                    AppSnackbar.show(
                      context,
                      message: l10n.deleteAccountAndLocalSurvived,
                      duration: _partialOutcomeDuration,
                    );
                  // No account was involved, so the erase's own words fit:
                  // the library is gone, the photo files are not, and the
                  // lock screen still offers the erase that finishes it.
                  case DeleteAllDataResult.localPhotosSurvived:
                    AppSnackbar.show(
                      context,
                      message: l10n.eraseLocalDataPhotosSurvived,
                      duration: _partialOutcomeDuration,
                    );
                  // Everything asked for is gone; what is owed is the key
                  // rotation, and the lock screen's retry is what pays it.
                  case DeleteAllDataResult.localErasedButNotSecured:
                    AppSnackbar.show(
                      context,
                      message: l10n.eraseLocalDataNotSecured,
                      duration: _partialOutcomeDuration,
                    );
                }
              } finally {
                if (mounted) setState(() => _isDeletingAccount = false);
              }
            },
          ),
        ],
      ),
    );
  }
}

/// The About row's version line, read from the running build rather than a
/// literal so it can never drift from `version:` in `pubspec.yaml`, which owns
/// it. Public only so a widget test can pump it without SettingsScreen's
/// Firebase-backed AuthService.
class AppVersionTile extends StatefulWidget {
  const AppVersionTile({super.key});

  @override
  State<AppVersionTile> createState() => _AppVersionTileState();
}

class _AppVersionTileState extends State<AppVersionTile> {
  // Resolved once, not per build, so a rebuild cannot drop the row back to its
  // pre-load state.
  late final Future<PackageInfo> _packageInfo = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return FutureBuilder<PackageInfo>(
      future: _packageInfo,
      builder: (context, snapshot) {
        final info = snapshot.data;
        // Show nothing until the real version is known: a placeholder here
        // would be a wrong version on screen.
        if (info == null) return const SizedBox.shrink();
        return ListTile(
          leading: const Icon(Icons.info_outline),
          title: Text(l10n.version(info.version)),
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSizes.md,
        AppSizes.md,
        AppSizes.md,
        AppSizes.xs,
      ),
      child: Text(
        title,
        style: Theme.of(
          context,
        ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }
}
