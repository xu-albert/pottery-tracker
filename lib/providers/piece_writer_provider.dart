import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/piece_writer.dart';
import 'auth_provider.dart';
import 'database_provider.dart';
import 'image_service_provider.dart';
import 'local_backup_provider.dart';
import 'orphan_photo_sweeper_provider.dart';
import 'sync_provider.dart';
import 'telemetry_provider.dart';

final pieceWriterProvider = Provider<PieceWriter>((ref) {
  final sweeper = ref.watch(orphanPhotoSweeperProvider);
  return PieceWriter(
    piecesDao: ref.watch(piecesDaoProvider),
    photosDao: ref.watch(photosDaoProvider),
    imageService: ref.watch(imageServiceProvider),
    syncTrigger: ref.watch(syncTriggerProvider),
    trashDao: ref.watch(trashDaoProvider),
    photoBackupDao: ref.watch(photoBackupDaoProvider),
    inFlightTracker: sweeper.inFlightTracker,
    onCleanupFailed: sweeper.markPendingCleanup,
    onLocalLibraryChanged: () {
      final auth = ref.read(authProvider);
      if (auth.status != AuthStatus.authenticated ||
          auth.isSignedIn ||
          ref.read(deviceLockedProvider) ||
          ref.read(localDataOwnerProvider) != null) {
        return;
      }
      unawaited(
        ref.read(localBackupStateProvider.notifier).syncICloudVaultIfEnabled(),
      );
    },
    onPermanentPhotosDeleted: (deletedPhotos) async {
      final auth = ref.read(authProvider);
      if (auth.status != AuthStatus.authenticated ||
          auth.isSignedIn ||
          ref.read(deviceLockedProvider) ||
          ref.read(localDataOwnerProvider) != null) {
        return;
      }
      await ref
          .read(localBackupStateProvider.notifier)
          .onPermanentPhotosDeleted(deletedPhotos);
    },
    telemetry: ref.watch(telemetryServiceProvider),
  );
});
