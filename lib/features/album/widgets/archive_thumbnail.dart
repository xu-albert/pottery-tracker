import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../database/daos/pieces_dao.dart';
import '../../../providers/photo_encryption_provider.dart';
import '../../../providers/photo_paths_provider.dart';
import '../../../widgets/encrypted_file_image.dart';

class ArchiveThumbnail extends ConsumerWidget {
  final PieceWithCover piece;
  final VoidCallback onTap;

  const ArchiveThumbnail({super.key, required this.piece, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = piece.piece.title ?? 'Untitled Piece';
    final photoPaths = ref.watch(photoPathsProvider);
    final photoEncryption = ref.watch(photoEncryptionProvider);
    final coverPhoto = piece.coverPhoto;
    final coverFile = coverPhoto != null
        ? photoPaths.resolveDisplayFile(coverPhoto, encryption: photoEncryption)
        : null;
    final mainFile = coverPhoto != null
        ? photoPaths.resolveMainFile(coverPhoto)
        : null;

    return Semantics(
      label: title,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSizes.radiusSm),
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppSizes.radiusSm),
          child: Stack(
            fit: StackFit.expand,
            children: [
              coverFile != null && mainFile != null
                  ? buildEncryptedPhotoImage(
                      displayFile: coverFile,
                      mainFile: mainFile,
                      encryption: photoEncryption,
                      cacheWidth: AppSizes.thumbnailSize.toInt(),
                      fallbackBuilder: _placeholder,
                    )
                  : _placeholder(),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.all(AppSizes.xs),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.45),
                      ],
                    ),
                  ),
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeholder() {
    return Container(
      color: AppColors.peach.withValues(alpha: 0.3),
      child: const Icon(Icons.image_outlined, color: AppColors.charcoal),
    );
  }
}
