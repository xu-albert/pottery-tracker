import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../services/photo_encryption_service.dart';

/// Decodes an encrypted (or legacy plaintext) photo file directly from memory
/// without ever writing decrypted bytes back to disk.
@immutable
class EncryptedFileImage extends ImageProvider<EncryptedFileImage> {
  static final Map<String, int> _pathRevisions = <String, int>{};

  /// Bumps the in-process revision for [path] so any mounted [Image] pointing
  /// at a photo healed in place re-resolves on rebuild even if the filesystem
  /// reports the same size and mtime granularity.
  static void invalidatePath(String path) {
    _pathRevisions[path] = (_pathRevisions[path] ?? 0) + 1;
  }

  static ({int size, int modifiedMillis}) _statFileSync(File file) {
    try {
      final stat = file.statSync();
      if (stat.type == FileSystemEntityType.notFound) {
        return (size: -1, modifiedMillis: -1);
      }
      return (
        size: stat.size,
        modifiedMillis: stat.modified.millisecondsSinceEpoch,
      );
    } on FileSystemException {
      return (size: -1, modifiedMillis: -1);
    }
  }

  const EncryptedFileImage._({
    required this.file,
    required this.encryption,
    required this.scale,
    required String keyFingerprint,
    required int fileSize,
    required int fileModifiedMillis,
    required int revision,
  }) : _keyFingerprint = keyFingerprint,
       _fileSize = fileSize,
       _fileModifiedMillis = fileModifiedMillis,
       _revision = revision;

  factory EncryptedFileImage(
    File file, {
    required PhotoEncryptionService encryption,
    double scale = 1.0,
  }) {
    final stat = _statFileSync(file);
    return EncryptedFileImage._(
      file: file,
      encryption: encryption,
      scale: scale,
      keyFingerprint: encryption.keyFingerprint,
      fileSize: stat.size,
      fileModifiedMillis: stat.modifiedMillis,
      revision: _pathRevisions[file.path] ?? 0,
    );
  }

  final File file;
  final PhotoEncryptionService encryption;
  final double scale;
  final String _keyFingerprint;
  final int _fileSize;
  final int _fileModifiedMillis;
  final int _revision;

  @override
  Future<EncryptedFileImage> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<EncryptedFileImage>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    EncryptedFileImage key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadAsync(key, decode),
      scale: key.scale,
      debugLabel: key.file.path,
      informationCollector: () => <DiagnosticsNode>[
        ErrorDescription('Path: ${file.path}'),
      ],
    );
  }

  Future<ui.Codec> _loadAsync(
    EncryptedFileImage key,
    ImageDecoderCallback decode,
  ) async {
    assert(key == this);
    final bytes = await encryption.readPhotoBytes(file);
    if (bytes.lengthInBytes == 0) {
      PaintingBinding.instance.imageCache.evict(key);
      throw StateError(
        '${file.path} is empty and cannot be loaded as an image.',
      );
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    return decode(buffer);
  }

  @override
  bool operator ==(Object other) {
    if (other.runtimeType != runtimeType) return false;
    return other is EncryptedFileImage &&
        other.file.path == file.path &&
        other._keyFingerprint == _keyFingerprint &&
        other.scale == scale &&
        other._fileSize == _fileSize &&
        other._fileModifiedMillis == _fileModifiedMillis &&
        other._revision == _revision;
  }

  @override
  int get hashCode => Object.hash(
    file.path,
    _keyFingerprint,
    scale,
    _fileSize,
    _fileModifiedMillis,
    _revision,
  );

  @override
  String toString() =>
      '${objectRuntimeType(this, 'EncryptedFileImage')}("${file.path}", '
      'scale: ${scale.toStringAsFixed(1)})';
}

/// Builds an [ImageProvider] for a local photo file, wrapping
/// [EncryptedFileImage] in [ResizeImage] when [cacheWidth] or [cacheHeight] is
/// set, matching `Image.file`.
ImageProvider encryptedFileImageProvider(
  File file, {
  required PhotoEncryptionService encryption,
  int? cacheWidth,
  int? cacheHeight,
  double scale = 1.0,
}) {
  return ResizeImage.resizeIfNeeded(
    cacheWidth,
    cacheHeight,
    EncryptedFileImage(file, encryption: encryption, scale: scale),
  );
}

/// Builds an [Image] for [displayFile] with automatic fallback to [mainFile]
/// when [displayFile] is a thumbnail that fails to decrypt or decode, so a
/// broken thumbnail never hides an intact main photo.
Widget buildEncryptedPhotoImage({
  required File displayFile,
  required File mainFile,
  required PhotoEncryptionService encryption,
  required Widget Function() fallbackBuilder,
  int? cacheWidth,
  int? cacheHeight,
  BoxFit fit = BoxFit.cover,
}) {
  if (!displayFile.existsSync()) {
    return fallbackBuilder();
  }
  final canFallBackToMain =
      displayFile.path != mainFile.path && mainFile.existsSync();
  return Image(
    key: ValueKey(displayFile.path),
    image: encryptedFileImageProvider(
      displayFile,
      encryption: encryption,
      cacheWidth: cacheWidth,
      cacheHeight: cacheHeight,
    ),
    fit: fit,
    errorBuilder: (_, _, _) {
      if (canFallBackToMain) {
        return Image(
          key: ValueKey(mainFile.path),
          image: encryptedFileImageProvider(
            mainFile,
            encryption: encryption,
            cacheWidth: cacheWidth,
            cacheHeight: cacheHeight,
          ),
          fit: fit,
          errorBuilder: (_, _, _) => fallbackBuilder(),
        );
      }
      return fallbackBuilder();
    },
  );
}
