import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../services/photo_encryption_service.dart';

/// Decodes an encrypted (or legacy plaintext) photo file directly from memory
/// without ever writing decrypted bytes back to disk.
@immutable
class EncryptedFileImage extends ImageProvider<EncryptedFileImage> {
  EncryptedFileImage(
    this.file, {
    required this.encryption,
    this.scale = 1.0,
  }) : _keyFingerprint = encryption.keyFingerprint;

  final File file;
  final PhotoEncryptionService encryption;
  final double scale;
  final String _keyFingerprint;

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
        other.scale == scale;
  }

  @override
  int get hashCode => Object.hash(file.path, _keyFingerprint, scale);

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
