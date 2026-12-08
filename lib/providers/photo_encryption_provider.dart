import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/photo_encryption_service.dart';

/// Provides the active [PhotoEncryptionService] keyed from the local SQLCipher
/// database key.
///
/// Overridden in `main.dart` with the real keyed service before `runApp`. The
/// default passthrough instance keeps isolated widget tests that supply
/// plaintext fixture JPEGs working without a database bootstrap.
final photoEncryptionProvider = Provider<PhotoEncryptionService>(
  (ref) => PhotoEncryptionService.passthrough(),
);
