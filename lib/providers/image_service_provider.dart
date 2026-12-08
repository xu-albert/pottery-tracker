import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/image_service.dart';
import 'orphan_photo_sweeper_provider.dart';
import 'photo_encryption_provider.dart';
import 'telemetry_provider.dart';

final imageServiceProvider = Provider<ImageService>((ref) {
  final sweeper = ref.watch(orphanPhotoSweeperProvider);
  return ImageService(
    telemetry: ref.watch(telemetryServiceProvider),
    inFlightTracker: sweeper.inFlightTracker,
    onCleanupFailed: sweeper.markPendingCleanup,
    encryption: ref.watch(photoEncryptionProvider),
  );
});
