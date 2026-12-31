import 'package:flutter/services.dart';

/// Availability of the iOS iCloud Drive container for Potter Journal.
class ICloudAvailability {
  const ICloudAvailability({required this.available, this.reasonCode});

  final bool available;

  /// Sanitized machine-readable reason when [available] is false:
  /// `icloud_disabled`, `no_container`, or `unsupported_platform`.
  final String? reasonCode;
}

/// Sanitized platform-level error from the native iCloud Drive or document
/// picker bridge.
class LocalBackupPlatformException implements Exception {
  const LocalBackupPlatformException(this.code, [this.message]);

  /// One of `icloud_disabled`, `quota_exceeded`, `offline_waiting`,
  /// `not_found`, `io_error`, or `unsupported_platform`.
  final String code;
  final String? message;

  @override
  String toString() => message == null
      ? 'LocalBackupPlatformException($code)'
      : 'LocalBackupPlatformException($code: $message)';
}

/// Abstraction over native iOS Files/iCloud Drive and Android SAF document
/// pickers plus the iOS `NSUbiquitousContainers` + `NSFileCoordinator` vault.
///
/// Tests inject a filesystem-backed fake so the full export, iCloud vault
/// sync/delete, and fresh-device restore lifecycle runs deterministically on
/// real files without needing a signed-in Apple ID.
abstract class LocalBackupPlatform {
  /// Presents the system export picker (iOS Files/iCloud Drive or Android
  /// SAF/Google Drive) to save [tempZipPath] with [suggestedFileName].
  /// Returns a non-empty display label when saved, or `null` if cancelled.
  Future<String?> exportArchiveToPicker({
    required String tempZipPath,
    required String suggestedFileName,
  });

  /// Presents the system open picker to choose a `.zip` backup archive, copies
  /// it to a local temp file, and returns that path (or `null` if cancelled).
  Future<String?> pickArchiveToImport();

  /// Checks whether the iOS iCloud Drive container
  /// (`iCloud.com.albertxu.potterytracker`) is signed in and reachable.
  Future<ICloudAvailability> isICloudAvailable();

  /// Atomically writes [bytes] to [relativePath] inside the iCloud Drive vault
  /// using `NSFileCoordinator`.
  Future<void> writeICloudVaultFile(String relativePath, Uint8List bytes);

  /// Reads [relativePath] from the iCloud Drive vault using `NSFileCoordinator`.
  /// Returns `null` if the file does not exist.
  Future<Uint8List?> readICloudVaultFile(String relativePath);

  /// Lists relative file paths inside the iCloud Drive vault.
  Future<List<String>> listICloudVaultFiles();

  /// Deletes [relativePath] from the iCloud Drive vault if present.
  Future<void> deleteICloudVaultFile(String relativePath);

  /// Deletes the entire iCloud Drive vault directory if present.
  Future<void> deleteICloudVaultAll();
}

/// Production [LocalBackupPlatform] backed by the native Swift/Kotlin channel.
class MethodChannelLocalBackupPlatform implements LocalBackupPlatform {
  static const String channelName = 'com.albertxu.potterytracker/local_backup';

  MethodChannelLocalBackupPlatform({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  final MethodChannel _channel;

  @override
  Future<String?> exportArchiveToPicker({
    required String tempZipPath,
    required String suggestedFileName,
  }) async {
    try {
      return await _channel.invokeMethod<String>('exportArchiveToPicker', {
        'tempZipPath': tempZipPath,
        'suggestedFileName': suggestedFileName,
      });
    } on PlatformException catch (e) {
      throw LocalBackupPlatformException(e.code, e.message);
    } on MissingPluginException {
      throw const LocalBackupPlatformException('unsupported_platform');
    }
  }

  @override
  Future<String?> pickArchiveToImport() async {
    try {
      return await _channel.invokeMethod<String>('pickArchiveToImport');
    } on PlatformException catch (e) {
      throw LocalBackupPlatformException(e.code, e.message);
    } on MissingPluginException {
      throw const LocalBackupPlatformException('unsupported_platform');
    }
  }

  @override
  Future<ICloudAvailability> isICloudAvailable() async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'isICloudAvailable',
      );
      if (result == null) {
        return const ICloudAvailability(
          available: false,
          reasonCode: 'unsupported_platform',
        );
      }
      return ICloudAvailability(
        available: result['available'] == true,
        reasonCode: result['reason'] as String?,
      );
    } on PlatformException catch (e) {
      return ICloudAvailability(available: false, reasonCode: e.code);
    } on MissingPluginException {
      return const ICloudAvailability(
        available: false,
        reasonCode: 'unsupported_platform',
      );
    }
  }

  @override
  Future<void> writeICloudVaultFile(
    String relativePath,
    Uint8List bytes,
  ) async {
    try {
      await _channel.invokeMethod<void>('writeICloudVaultFile', {
        'relativePath': relativePath,
        'bytes': bytes,
      });
    } on PlatformException catch (e) {
      throw LocalBackupPlatformException(e.code, e.message);
    } on MissingPluginException {
      throw const LocalBackupPlatformException('unsupported_platform');
    }
  }

  @override
  Future<Uint8List?> readICloudVaultFile(String relativePath) async {
    try {
      return await _channel.invokeMethod<Uint8List>('readICloudVaultFile', {
        'relativePath': relativePath,
      });
    } on PlatformException catch (e) {
      if (e.code == 'not_found') return null;
      throw LocalBackupPlatformException(e.code, e.message);
    } on MissingPluginException {
      throw const LocalBackupPlatformException('unsupported_platform');
    }
  }

  @override
  Future<List<String>> listICloudVaultFiles() async {
    try {
      final raw = await _channel.invokeListMethod<String>(
        'listICloudVaultFiles',
      );
      return raw ?? const <String>[];
    } on PlatformException catch (e) {
      throw LocalBackupPlatformException(e.code, e.message);
    } on MissingPluginException {
      throw const LocalBackupPlatformException('unsupported_platform');
    }
  }

  @override
  Future<void> deleteICloudVaultFile(String relativePath) async {
    try {
      await _channel.invokeMethod<void>('deleteICloudVaultFile', {
        'relativePath': relativePath,
      });
    } on PlatformException catch (e) {
      if (e.code == 'not_found') return;
      throw LocalBackupPlatformException(e.code, e.message);
    } on MissingPluginException {
      throw const LocalBackupPlatformException('unsupported_platform');
    }
  }

  @override
  Future<void> deleteICloudVaultAll() async {
    try {
      await _channel.invokeMethod<void>('deleteICloudVaultAll');
    } on PlatformException catch (e) {
      if (e.code == 'not_found') return;
      throw LocalBackupPlatformException(e.code, e.message);
    } on MissingPluginException {
      throw const LocalBackupPlatformException('unsupported_platform');
    }
  }
}
