import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/daos/photo_backup_dao.dart';
import '../database/database.dart';
import '../services/icloud_vault_service.dart';
import '../services/local_backup_channel.dart';
import '../services/portable_backup_service.dart';
import 'auth_provider.dart';
import 'database_provider.dart';
import 'photo_encryption_provider.dart';
import 'photo_paths_provider.dart';
import 'sync_provider.dart';

/// Platform bridge for iOS Files/iCloud Drive and Android SAF document pickers
/// plus the iOS `NSUbiquitousContainers` vault.
final localBackupPlatformProvider = Provider<LocalBackupPlatform>(
  (ref) => MethodChannelLocalBackupPlatform(),
);

/// Portable `.zip` archive exporter and restorer.
final portableBackupServiceProvider = Provider<PortableBackupService>((ref) {
  final db = ref.watch(databaseProvider);
  final photoPaths = ref.watch(photoPathsProvider);
  final photoEncryption = ref.watch(photoEncryptionProvider);
  final syncTrigger = ref.watch(syncTriggerProvider);
  return PortableBackupService(
    db: db,
    photoPaths: photoPaths,
    photoEncryption: photoEncryption,
    syncTrigger: syncTrigger,
  );
});

/// Opt-in iOS iCloud Drive vault service for local-only users.
final icloudVaultServiceProvider = Provider<ICloudVaultService>((ref) {
  return ICloudVaultService(
    db: ref.watch(databaseProvider),
    portableBackup: ref.watch(portableBackupServiceProvider),
    platform: ref.watch(localBackupPlatformProvider),
  );
});

/// Aggregate local-only iCloud vault photo backup summary derived from
/// `photo_backup_states.localBackupState`, excluding both `photoTrash` and
/// photos belonging to trashed pieces (`pieceTrash`).
class LocalPhotoBackupSummary {
  const LocalPhotoBackupSummary({
    this.totalPhotos = 0,
    this.backedUpCount = 0,
    this.pendingCount = 0,
    this.failedCount = 0,
    this.unrecoverableCount = 0,
    this.lastVerifiedAt,
  });

  final int totalPhotos;
  final int backedUpCount;
  final int pendingCount;
  final int failedCount;
  final int unrecoverableCount;
  final DateTime? lastVerifiedAt;

  bool get allBackedUp =>
      totalPhotos == 0 ||
      (backedUpCount == totalPhotos &&
          pendingCount == 0 &&
          failedCount == 0 &&
          unrecoverableCount == 0);
}

final trashedPieceIdsProvider = StreamProvider<Set<String>>((ref) {
  AppDatabase db;
  try {
    db = ref.watch(databaseProvider);
  } catch (_) {
    return Stream.value(const <String>{});
  }
  return db
      .select(db.pieceTrash)
      .watch()
      .map((rows) => {for (final r in rows) r.pieceId});
});

final localPhotoBackupSummaryProvider = StreamProvider<LocalPhotoBackupSummary>(
  (ref) {
    AppDatabase db;
    try {
      db = ref.watch(databaseProvider);
    } catch (_) {
      return Stream.value(const LocalPhotoBackupSummary());
    }
    final states =
        ref.watch(photoBackupStatesMapProvider).valueOrNull ??
        const <String, PhotoBackupState>{};
    final trashedPhotoIds =
        ref.watch(trashedPhotoIdsProvider).valueOrNull ?? const <String>{};
    final trashedPieceIds =
        ref.watch(trashedPieceIdsProvider).valueOrNull ?? const <String>{};

    return db.select(db.photos).watch().map((allPhotos) {
      final activePhotos = [
        for (final photo in allPhotos)
          if (!trashedPhotoIds.contains(photo.id) &&
              !trashedPieceIds.contains(photo.pieceId))
            photo,
      ];
      var backedUp = 0;
      var pending = 0;
      var failed = 0;
      var unrecoverable = 0;
      DateTime? lastVerified;

      for (final photo in activePhotos) {
        final s = states[photo.id];
        final localSt = s?.localBackupState;
        if (localSt == PhotoBackupStatus.unrecoverable) {
          unrecoverable++;
        } else if (localSt == PhotoBackupStatus.failed) {
          failed++;
        } else if (localSt == PhotoBackupStatus.backedUp) {
          backedUp++;
          final v = s?.localBackupVerifiedAt;
          if (v != null && (lastVerified == null || v.isAfter(lastVerified))) {
            lastVerified = v;
          }
        } else {
          pending++;
        }
      }

      return LocalPhotoBackupSummary(
        totalPhotos: activePhotos.length,
        backedUpCount: backedUp,
        pendingCount: pending,
        failedCount: failed,
        unrecoverableCount: unrecoverable,
        lastVerifiedAt: lastVerified,
      );
    });
  },
);

/// UI state for local-only off-device backup (iCloud Drive Vault + Portable
/// Backup Archive operations).
class LocalBackupState {
  const LocalBackupState({
    this.choice = LocalBackupChoice.unset,
    this.isSyncingVault = false,
    this.isExportingArchive = false,
    this.isRestoringArchive = false,
    this.lastSyncedAt,
    this.lastErrorCode,
    this.loaded = false,
  });

  final LocalBackupChoice choice;
  final bool isSyncingVault;
  final bool isExportingArchive;
  final bool isRestoringArchive;
  final DateTime? lastSyncedAt;
  final String? lastErrorCode;
  final bool loaded;

  bool get isOfflineWaiting => lastErrorCode == 'offline_waiting';

  LocalBackupState copyWith({
    LocalBackupChoice? choice,
    bool? isSyncingVault,
    bool? isExportingArchive,
    bool? isRestoringArchive,
    DateTime? lastSyncedAt,
    bool clearLastSyncedAt = false,
    String? lastErrorCode,
    bool clearError = false,
    bool? loaded,
  }) {
    return LocalBackupState(
      choice: choice ?? this.choice,
      isSyncingVault: isSyncingVault ?? this.isSyncingVault,
      isExportingArchive: isExportingArchive ?? this.isExportingArchive,
      isRestoringArchive: isRestoringArchive ?? this.isRestoringArchive,
      lastSyncedAt: clearLastSyncedAt
          ? null
          : (lastSyncedAt ?? this.lastSyncedAt),
      lastErrorCode: clearError ? null : (lastErrorCode ?? this.lastErrorCode),
      loaded: loaded ?? this.loaded,
    );
  }
}

class LocalBackupNotifier extends StateNotifier<LocalBackupState> {
  LocalBackupNotifier(this._ref) : super(const LocalBackupState()) {
    unawaited(refreshFromPrefs());
  }

  final Ref _ref;
  Future<ICloudVaultSyncResult>? _inFlightVaultSync;

  Future<void> refreshFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final choice = LocalBackupChoice.fromStorage(
        prefs.getString(ICloudVaultService.localBackupChoiceKey),
      );
      final rawTime = prefs.getString(
        ICloudVaultService.localBackupLastSyncedAtKey,
      );
      final lastError = prefs.getString(
        ICloudVaultService.localBackupLastErrorKey,
      );
      if (!mounted) return;
      state = state.copyWith(
        choice: choice,
        lastSyncedAt: rawTime != null ? DateTime.tryParse(rawTime) : null,
        clearLastSyncedAt: rawTime == null,
        lastErrorCode: lastError,
        clearError: lastError == null,
        loaded: true,
      );
    } catch (_) {
      if (mounted) state = state.copyWith(loaded: true);
    }
  }

  /// Opts into automatic iCloud Drive Vault (iOS local-only) and immediately
  /// starts backfilling the existing library.
  Future<ICloudVaultSyncResult> enableICloudVault() async {
    final vault = _ref.read(icloudVaultServiceProvider);
    await vault.saveChoice(LocalBackupChoice.icloudVault);
    if (mounted) {
      state = state.copyWith(
        choice: LocalBackupChoice.icloudVault,
        clearError: true,
        loaded: true,
      );
    }
    return syncICloudVaultNow();
  }

  /// Explicitly declines automatic off-device backup ("Keep on this phone
  /// only") or turns off iCloud Drive backup. Settings will show "Not backed up".
  Future<void> declineLocalBackup() async {
    final vault = _ref.read(icloudVaultServiceProvider);
    await vault.saveChoice(LocalBackupChoice.declined);
    if (mounted) {
      state = state.copyWith(
        choice: LocalBackupChoice.declined,
        clearError: true,
        loaded: true,
      );
    }
  }

  /// Runs a vault backfill/sync pass if the user is local-only and opted in.
  Future<ICloudVaultSyncResult> syncICloudVaultIfEnabled() async {
    if (!state.loaded) {
      await refreshFromPrefs();
    }
    if (state.choice != LocalBackupChoice.icloudVault) {
      return const ICloudVaultSyncResult(
        succeeded: false,
        backedUpPhotos: 0,
        totalPhotos: 0,
      );
    }
    return syncICloudVaultNow();
  }

  /// Runs one coalesced iCloud Drive Vault sync pass.
  Future<ICloudVaultSyncResult> syncICloudVaultNow() {
    final active = _inFlightVaultSync;
    if (active != null) return active;
    final run = _runSyncVault();
    _inFlightVaultSync = run;
    run.whenComplete(() {
      if (identical(_inFlightVaultSync, run)) {
        _inFlightVaultSync = null;
      }
    });
    return run;
  }

  /// Serializes permanent photo/piece deletion against any in-flight vault
  /// sync and updates [LocalBackupState] with the resulting sync outcome.
  Future<void> onPermanentPhotosDeleted(
    List<({String pieceId, String photoId})> deletedPhotos,
  ) async {
    if (!state.loaded) {
      await refreshFromPrefs();
    }
    if (state.choice != LocalBackupChoice.icloudVault) return;

    final auth = _ref.read(authProvider);
    final locked = _ref.read(deviceLockedProvider);
    final owner = _ref.read(localDataOwnerProvider);
    if (auth.isSignedIn || locked || owner != null) return;

    // Wait for any in-flight sync to settle so deletion never races a write.
    final active = _inFlightVaultSync;
    if (active != null) {
      try {
        await active;
      } catch (_) {}
    }

    Future<ICloudVaultSyncResult> runDelete() async {
      if (mounted) state = state.copyWith(isSyncingVault: true);
      try {
        final result = await _ref
            .read(icloudVaultServiceProvider)
            .deletePhotosFromVault(
              deletedPhotos: deletedPhotos,
              isSignedIn: auth.isSignedIn,
              deviceLocked: locked,
              localDataOwnerUid: owner,
            );
        final resolved =
            result ??
            const ICloudVaultSyncResult(
              succeeded: false,
              backedUpPhotos: 0,
              totalPhotos: 0,
            );
        if (mounted && result != null) {
          state = state.copyWith(
            isSyncingVault: false,
            lastSyncedAt: result.verifiedAt ?? state.lastSyncedAt,
            lastErrorCode: result.errorCode,
            clearError: result.errorCode == null,
          );
        }
        return resolved;
      } finally {
        if (mounted && state.isSyncingVault) {
          state = state.copyWith(isSyncingVault: false);
        }
      }
    }

    final run = runDelete();
    _inFlightVaultSync = run;
    try {
      await run;
    } finally {
      if (identical(_inFlightVaultSync, run)) {
        _inFlightVaultSync = null;
      }
    }
  }

  Future<ICloudVaultSyncResult> _runSyncVault() async {
    final auth = _ref.read(authProvider);
    final locked = _ref.read(deviceLockedProvider);
    final owner = _ref.read(localDataOwnerProvider);
    if (auth.isSignedIn || locked || owner != null) {
      return const ICloudVaultSyncResult(
        succeeded: false,
        backedUpPhotos: 0,
        totalPhotos: 0,
        errorCode: 'not_local_only',
      );
    }

    if (mounted) {
      state = state.copyWith(isSyncingVault: true);
    }
    try {
      final result = await _ref
          .read(icloudVaultServiceProvider)
          .syncVault(
            isSignedIn: auth.isSignedIn,
            deviceLocked: locked,
            localDataOwnerUid: owner,
          );
      if (mounted) {
        state = state.copyWith(
          isSyncingVault: false,
          lastSyncedAt: result.verifiedAt ?? state.lastSyncedAt,
          lastErrorCode: result.errorCode,
          clearError: result.errorCode == null,
        );
      }
      return result;
    } finally {
      if (mounted && state.isSyncingVault) {
        state = state.copyWith(isSyncingVault: false);
      }
    }
  }

  /// Exports a Portable Backup Archive (`.zip`) to a temp file and hands it to
  /// the native iOS Files / Android SAF picker. Returns `null` if cancelled.
  /// Refuses to export when the device is foreign-locked.
  Future<PortableBackupExportResult?> exportPortableArchive() async {
    if (_ref.read(deviceLockedProvider)) {
      throw const ArchiveRestoreRefusedException(
        ArchiveRestoreRefusedReason.foreignLocked,
      );
    }
    if (state.isExportingArchive) return null;
    if (mounted) state = state.copyWith(isExportingArchive: true);
    File? tempZip;
    try {
      final tempDir = await getTemporaryDirectory();
      final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(
        ':',
        '-',
      );
      final fileName = 'potter-journal-backup-$stamp.zip';
      tempZip = File(p.join(tempDir.path, fileName));

      final exportResult = await _ref
          .read(portableBackupServiceProvider)
          .exportArchiveToFile(
            tempZip,
            deviceLocked: _ref.read(deviceLockedProvider),
          );

      final savedLabel = await _ref
          .read(localBackupPlatformProvider)
          .exportArchiveToPicker(
            tempZipPath: tempZip.path,
            suggestedFileName: fileName,
          );
      if (savedLabel == null) return null;
      return exportResult;
    } finally {
      if (tempZip != null) {
        try {
          if (await tempZip.exists()) await tempZip.delete();
        } catch (_) {}
      }
      if (mounted) state = state.copyWith(isExportingArchive: false);
    }
  }

  /// Opens the native picker to choose a `.zip` Portable Backup Archive and
  /// restores it, enforcing cross-account and signed-in guards.
  Future<PortableBackupImportResult?> restorePortableArchive({
    bool allowSignedInRestore = false,
  }) async {
    if (state.isRestoringArchive) return null;
    if (mounted) state = state.copyWith(isRestoringArchive: true);
    File? pickedTemp;
    try {
      final pickedPath = await _ref
          .read(localBackupPlatformProvider)
          .pickArchiveToImport();
      if (pickedPath == null) return null;
      pickedTemp = File(pickedPath);
      final auth = _ref.read(authProvider);
      return await _ref
          .read(portableBackupServiceProvider)
          .importArchiveFromFile(
            pickedTemp,
            deviceLocked: _ref.read(deviceLockedProvider),
            isSignedIn: auth.isSignedIn,
            currentUid: auth.uid,
            localDataOwnerUid: _ref.read(localDataOwnerProvider),
            allowSignedInRestore: allowSignedInRestore,
          );
    } finally {
      if (pickedTemp != null) {
        try {
          if (await pickedTemp.exists()) await pickedTemp.delete();
        } catch (_) {}
      }
      if (mounted) state = state.copyWith(isRestoringArchive: false);
    }
  }

  /// Restores from the iOS iCloud Drive Vault onto a local-only device.
  Future<PortableBackupImportResult> restoreFromICloudVault() async {
    if (mounted) state = state.copyWith(isRestoringArchive: true);
    try {
      final auth = _ref.read(authProvider);
      return await _ref
          .read(icloudVaultServiceProvider)
          .restoreFromVault(
            deviceLocked: _ref.read(deviceLockedProvider),
            isSignedIn: auth.isSignedIn,
            currentUid: auth.uid,
            localDataOwnerUid: _ref.read(localDataOwnerProvider),
          );
    } finally {
      if (mounted) state = state.copyWith(isRestoringArchive: false);
    }
  }
}

final localBackupStateProvider =
    StateNotifierProvider<LocalBackupNotifier, LocalBackupState>(
      (ref) => LocalBackupNotifier(ref),
    );
