import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../database/database.dart';
import '../../../database/daos/pieces_dao.dart';
import '../../../models/display_date.dart';
import '../../../models/piece_stage.dart';
import '../../../providers/materials_provider.dart';
import '../../../providers/photo_encryption_provider.dart';
import '../../../providers/photo_paths_provider.dart';
import '../../../providers/photos_provider.dart';
import '../../../services/photo_encryption_service.dart';
import '../../../services/photo_paths.dart';
import '../../../widgets/encrypted_file_image.dart';
import '../../../widgets/stage_badge.dart';
import '../../../widgets/tag_chip.dart';

class PieceRow extends ConsumerWidget {
  final PieceWithCover piece;
  final VoidCallback onTap;

  const PieceRow({super.key, required this.piece, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photosAsync = ref.watch(photosForPieceProvider(piece.piece.id));
    final tagColorMap = ref.watch(tagColorMapProvider);
    final photoPaths = ref.watch(photoPathsProvider);
    final photoEncryption = ref.watch(photoEncryptionProvider);
    final title = piece.piece.title ?? 'Untitled Piece';
    final stage = piece.piece.stage != null
        ? PieceStage.values.byName(piece.piece.stage!)
        : null;
    final metadataChips = _buildMetadataChips(context, tagColorMap);

    return Semantics(
      label: title,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(
            left: AppSizes.md,
            right: AppSizes.md,
            top: AppSizes.xs,
            bottom: AppSizes.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (stage != null) ...[
                    const SizedBox(width: AppSizes.sm),
                    StageBadge(stage: stage),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              photosAsync.when(
                loading: () => const SizedBox.shrink(),
                error: (_, _) => const SizedBox.shrink(),
                data: (photos) {
                  return Text(
                    DateFormat.yMMMd().format(
                      resolveDisplayDate(piece.piece, photos),
                    ),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.charcoal.withValues(alpha: 0.5),
                    ),
                  );
                },
              ),
              ..._buildClayGlazeLines(context),
              const SizedBox(height: AppSizes.sm),
              photosAsync.when(
                loading: () => _buildPhotoRowPlaceholder(context),
                error: (_, _) => _buildPhotoRowPlaceholder(context),
                data: (photos) => _buildPhotoRow(
                  context,
                  photos,
                  photoPaths,
                  photoEncryption,
                ),
              ),
              if (metadataChips.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(spacing: 4, runSpacing: 4, children: metadataChips),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildMetadataChips(
    BuildContext context,
    Map<String, Color> tagColorMap,
  ) {
    final chips = <Widget>[];

    final tags = piece.piece.tags;
    if (tags != null && tags.isNotEmpty) {
      for (final tag
          in tags.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty)) {
        chips.add(TagChip(tag: tag, customColor: tagColorMap[tag]));
      }
    }

    return chips;
  }

  List<Widget> _buildClayGlazeLines(BuildContext context) {
    final lines = <Widget>[];
    final textStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: AppColors.charcoal.withValues(alpha: 0.7),
    );

    final clay = piece.piece.clayType;
    if (clay != null && clay.isNotEmpty) {
      lines.add(
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Clay: $clay',
            style: textStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }

    final glazes = piece.piece.glazes;
    if (glazes != null && glazes.isNotEmpty) {
      final glazeList = glazes
          .split(',')
          .map((g) => g.trim())
          .where((g) => g.isNotEmpty)
          .toList();
      final prefix = glazeList.length > 1 ? 'Glazes' : 'Glaze';
      lines.add(
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('$prefix: ${glazeList.join(', ')}', style: textStyle),
        ),
      );
    }

    return lines;
  }

  Widget _buildPhotoRow(
    BuildContext context,
    List<Photo> photos,
    PhotoPaths photoPaths,
    PhotoEncryptionService photoEncryption,
  ) {
    if (photos.isEmpty) {
      return _buildPhotoRowPlaceholder(context);
    }

    final screenWidth = MediaQuery.of(context).size.width;
    final availableWidth = screenWidth - 32 * 2;
    final thumbSize = (availableWidth - AppSizes.sm * 2) / 3;

    return _ScrollablePhotoRow(
      photos: photos,
      photoPaths: photoPaths,
      photoEncryption: photoEncryption,
      thumbSize: thumbSize,
      placeholderBuilder: _placeholderTile,
    );
  }

  Widget _buildPhotoRowPlaceholder(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final availableWidth = screenWidth - 32 * 2;
    final thumbSize = (availableWidth - AppSizes.sm * 2) / 3;

    return SizedBox(
      height: thumbSize,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppSizes.radiusSm),
        child: SizedBox(
          width: thumbSize,
          height: thumbSize,
          child: _placeholderTile(),
        ),
      ),
    );
  }

  Widget _placeholderTile() {
    return Container(
      color: AppColors.peach.withValues(alpha: 0.3),
      child: const Icon(Icons.image_outlined, color: AppColors.charcoal),
    );
  }
}

class _ScrollablePhotoRow extends StatefulWidget {
  final List<Photo> photos;
  final PhotoPaths photoPaths;
  final PhotoEncryptionService photoEncryption;
  final double thumbSize;
  final Widget Function() placeholderBuilder;

  const _ScrollablePhotoRow({
    required this.photos,
    required this.photoPaths,
    required this.photoEncryption,
    required this.thumbSize,
    required this.placeholderBuilder,
  });

  @override
  State<_ScrollablePhotoRow> createState() => _ScrollablePhotoRowState();
}

class _ScrollablePhotoRowState extends State<_ScrollablePhotoRow> {
  final _scrollController = ScrollController();
  bool _showLeftGradient = false;
  bool _showRightGradient = true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkOverflow());
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _checkOverflow() {
    if (!_scrollController.hasClients) return;
    final maxScroll = _scrollController.position.maxScrollExtent;
    setState(() {
      _showRightGradient = maxScroll > 0;
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final atStart = pos.pixels <= 0;
    final atEnd = pos.pixels >= pos.maxScrollExtent - 1;
    if (_showLeftGradient != !atStart || _showRightGradient != !atEnd) {
      setState(() {
        _showLeftGradient = !atStart;
        _showRightGradient = !atEnd;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = Theme.of(context).scaffoldBackgroundColor;
    final gradientWidth = widget.thumbSize * 0.4;

    return SizedBox(
      height: widget.thumbSize,
      child: Stack(
        children: [
          ListView.separated(
            controller: _scrollController,
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: widget.photos.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSizes.sm),
            itemBuilder: (context, index) {
              final photo = widget.photos[index];
              final file = widget.photoPaths.resolveDisplayFile(photo);
              return ClipRRect(
                borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                child: SizedBox(
                  width: widget.thumbSize,
                  height: widget.thumbSize,
                  child: file.existsSync()
                      ? Image(
                          key: ValueKey(file.path),
                          image: encryptedFileImageProvider(
                            file,
                            encryption: widget.photoEncryption,
                            cacheWidth: AppSizes.thumbnailSize.toInt(),
                          ),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              widget.placeholderBuilder(),
                        )
                      : widget.placeholderBuilder(),
                ),
              );
            },
          ),
          if (_showLeftGradient)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: gradientWidth,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerRight,
                      end: Alignment.centerLeft,
                      colors: [
                        bgColor.withValues(alpha: 0),
                        bgColor.withValues(alpha: 0.8),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (_showRightGradient)
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: gradientWidth,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        bgColor.withValues(alpha: 0),
                        bgColor.withValues(alpha: 0.8),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
