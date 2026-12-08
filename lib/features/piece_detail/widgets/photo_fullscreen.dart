import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../providers/photo_encryption_provider.dart';
import '../../../widgets/encrypted_file_image.dart';

class PhotoFullscreen extends ConsumerWidget {
  final String photoPath;

  const PhotoFullscreen({super.key, required this.photoPath});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final file = File(photoPath);
    final photoEncryption = ref.watch(photoEncryptionProvider);
    const fallback = Icon(Icons.broken_image, color: Colors.white54, size: 48);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 4.0,
          child: file.existsSync()
              ? Image(
                  key: ValueKey(file.path),
                  image: encryptedFileImageProvider(
                    file,
                    encryption: photoEncryption,
                  ),
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => fallback,
                )
              : fallback,
        ),
      ),
    );
  }
}
