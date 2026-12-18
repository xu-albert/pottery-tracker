import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../database/database.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../providers/analytics_provider.dart';
import '../../../providers/photo_encryption_provider.dart';
import '../../../providers/photo_paths_provider.dart';
import '../../../widgets/encrypted_file_image.dart';
import 'photo_fullscreen.dart';

class PhotoGallery extends ConsumerWidget {
  final List<Photo> photos;
  final ValueChanged<Photo>? onDelete;
  final ValueChanged<Photo>? onEditDate;
  final VoidCallback? onAddPhoto;
  final EdgeInsets padding;

  const PhotoGallery({
    super.key,
    required this.photos,
    this.onDelete,
    this.onEditDate,
    this.onAddPhoto,
    this.padding = const EdgeInsets.symmetric(horizontal: 32),
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final galleryContext = context;
    final photoPaths = ref.watch(photoPathsProvider);
    final photoEncryption = ref.watch(photoEncryptionProvider);
    return Padding(
      padding: padding,
      child: GridView.builder(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: AppSizes.sm,
          mainAxisSpacing: AppSizes.sm,
          childAspectRatio: 1.0,
        ),
        itemCount: photos.length + (onAddPhoto != null ? 1 : 0),
        itemBuilder: (tileContext, index) {
          // "+" add photo button as last item
          if (index == photos.length) {
            return GestureDetector(
              onTap: onAddPhoto,
              child: CustomPaint(
                painter: _DashedBorderPainter(
                  color: AppColors.charcoal.withValues(alpha: 0.3),
                  borderRadius: AppSizes.radiusSm,
                ),
                child: Center(
                  child: Icon(
                    Icons.add,
                    size: 32,
                    color: AppColors.charcoal.withValues(alpha: 0.4),
                  ),
                ),
              ),
            );
          }

          final photo = photos[index];
          final displayFile = photoPaths.resolveDisplayFile(photo);
          final fullFile = photoPaths.resolveMainFile(photo);
          return GestureDetector(
            onTap: () {
              ref
                  .read(analyticsProvider)
                  ?.logEvent(name: 'photo_viewed_fullscreen');
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PhotoFullscreen(photoPath: fullFile.path),
                ),
              );
            },
            onLongPress: photos.length > 1 && onDelete != null
                ? () => _showPhotoActions(galleryContext, photo)
                : null,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppSizes.radiusSm),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  displayFile.existsSync()
                      ? Image(
                          key: ValueKey(displayFile.path),
                          image: encryptedFileImageProvider(
                            displayFile,
                            encryption: photoEncryption,
                          ),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const Center(
                            child: Icon(Icons.broken_image, size: 32),
                          ),
                        )
                      : const Center(child: Icon(Icons.broken_image, size: 32)),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: GestureDetector(
                      onTap: onEditDate != null
                          ? () => onEditDate!(photo)
                          : null,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 3,
                          horizontal: 4,
                        ),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Color.fromRGBO(0, 0, 0, 0.45),
                            ],
                          ),
                        ),
                        child: Text(
                          DateFormat.yMMMd().format(photo.dateTaken),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                          ),
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showPhotoActions(BuildContext context, Photo photo) {
    final l10n = AppLocalizations.of(context)!;
    showCupertinoModalPopup(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        actions: [
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.pop(ctx);
              if (!context.mounted) return;
              _confirmDelete(context, photo);
            },
            child: Text(l10n.deletePhoto),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(ctx),
          child: Text(l10n.cancel),
        ),
      ),
    );
  }

  /// A deleted photo is gone from every device once it syncs, and the action
  /// sheet's button sits where a stray second tap lands, so it is confirmed.
  Future<void> _confirmDelete(BuildContext context, Photo photo) async {
    if (!context.mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(l10n.deletePhotoConfirmTitle),
        content: Text(l10n.deletePhotoConfirmMessage),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed == true) onDelete?.call(photo);
  }
}

class _DashedBorderPainter extends CustomPainter {
  final Color color;
  final double borderRadius;

  _DashedBorderPainter({required this.color, required this.borderRadius});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(borderRadius),
    );

    final path = Path()..addRRect(rrect);
    const dashWidth = 6.0;
    const dashSpace = 4.0;

    final metrics = path.computeMetrics();
    for (final metric in metrics) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = (distance + dashWidth).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      color != oldDelegate.color || borderRadius != oldDelegate.borderRadius;
}
