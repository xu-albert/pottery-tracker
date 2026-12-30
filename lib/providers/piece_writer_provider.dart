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
      if (ref.read(authProvider).isSignedIn || ref.read(deviceLockedProvider)) {
        return;
      }
      unawaited(
        ref.read(localBackupStateProvider.notifier).syncICloudVaultIfEnabled(),
      );
    },
    onPermanentPhotoDeleted: (pieceId, photoId) async {
      final auth = ref.read(authProvider);
      if (auth.isSignedIn) return;
      await ref
          .read(icloudVaultServiceProvider)
          .onPermanentPhotoDeleted(
            pieceId: pieceId,
            photoId: photoId,
            isSignedIn: auth.isSignedIn,
            deviceLocked: ref.read(deviceLockedProvider),
            localDataOwnerUid: ref.read(localDataOwnerProvider),
          );
    },
    telemetry: ref.watch(telemetryServiceProvider),
  );
});
