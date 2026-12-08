import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../database/database.dart';
import '../../../providers/photo_encryption_provider.dart';
import '../../../providers/photo_paths_provider.dart';
import '../../../widgets/encrypted_file_image.dart';

typedef PhotoReorderResult = ({List<Photo> reordered, List<String> deletedIds});

class PhotoReorderScreen extends ConsumerStatefulWidget {
  final List<Photo> photos;

  const PhotoReorderScreen({super.key, required this.photos});

  @override
  ConsumerState<PhotoReorderScreen> createState() => _PhotoReorderScreenState();
}

class _PhotoReorderScreenState extends ConsumerState<PhotoReorderScreen> {
  late List<Photo> _photos;
  final List<String> _deletedPhotoIds = [];
  bool _hasChanges = false;

  @override
  void initState() {
    super.initState();
    _photos = List.of(widget.photos);
  }

  Future<bool> _onPopAttempt() async {
    if (!_hasChanges) return true;

    final discard = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('Changes will be discarded.'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  void _undoDelete(Photo photo, int index) {
    setState(() {
      _photos.insert(index, photo);
      _deletedPhotoIds.remove(photo.id);
      if (_photos.length == 1) _hasChanges = _deletedPhotoIds.isNotEmpty;
    });
  }

  @override
  Widget build(BuildContext context) {
    final photoPaths = ref.watch(photoPathsProvider);
    final photoEncryption = ref.watch(photoEncryptionProvider);
    return PopScope(
      canPop: !_hasChanges,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final shouldPop = await _onPopAttempt();
        if (shouldPop && context.mounted) {
          Navigator.pop(context);
        }
      },
      child: ScaffoldMessenger(
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Reorder Photos'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, (
                  reordered: _photos,
                  deletedIds: _deletedPhotoIds,
                )),
                child: const Text('Done'),
              ),
            ],
          ),
          body: ReorderableListView.builder(
            padding: const EdgeInsets.symmetric(
              vertical: AppSizes.sm,
              horizontal: AppSizes.md,
            ),
            itemCount: _photos.length,
            onReorder: (oldIndex, newIndex) {
              setState(() {
                if (newIndex > oldIndex) newIndex--;
                final item = _photos.removeAt(oldIndex);
                _photos.insert(newIndex, item);
                _hasChanges = true;
              });
            },
            proxyDecorator: (child, index, animation) {
              return AnimatedBuilder(
                animation: animation,
                builder: (context, child) {
                  final scale = 1.0 + 0.02 * animation.value;
                  return Transform.scale(
                    scale: scale,
                    child: Material(
                      elevation: 6 * animation.value,
                      borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                      shadowColor: AppColors.charcoal.withValues(alpha: 0.3),
                      child: child,
                    ),
                  );
                },
                child: child,
              );
            },
            itemBuilder: (context, index) {
              final photo = _photos[index];
              final file = photoPaths.resolveDisplayFile(photo);
              Widget brokenTile() => Container(
                color: AppColors.peach.withValues(alpha: 0.3),
                child: const Icon(Icons.broken_image, size: 24),
              );
              return Dismissible(
                key: ValueKey(photo.id),
                direction: _photos.length > 1
                    ? DismissDirection.endToStart
                    : DismissDirection.none,
                onDismissed: (_) {
                  final deletedIndex = index;
                  setState(() {
                    _photos.removeAt(index);
                    _deletedPhotoIds.add(photo.id);
                    _hasChanges = true;
                  });
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        content: const Text('Photo deleted'),
                        duration: const Duration(seconds: 3),
                        action: SnackBarAction(
                          label: 'Undo',
                          onPressed: () => _undoDelete(photo, deletedIndex),
                        ),
                      ),
                    );
                },
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: AppSizes.lg),
                  color: Colors.red,
                  child: const Icon(Icons.delete, color: Colors.white),
                ),
                child: Card(
                  margin: const EdgeInsets.symmetric(vertical: AppSizes.xs),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSizes.sm),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(
                            AppSizes.radiusSm,
                          ),
                          child: SizedBox(
                            width: 64,
                            height: 64,
                            child: file.existsSync()
                                ? Image(
                                    key: ValueKey(file.path),
                                    image: encryptedFileImageProvider(
                                      file,
                                      encryption: photoEncryption,
                                    ),
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => brokenTile(),
                                  )
                                : brokenTile(),
                          ),
                        ),
                        const SizedBox(width: AppSizes.md),
                        Expanded(
                          child: Text(
                            DateFormat.yMMMd().format(photo.dateTaken),
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                        ReorderableDragStartListener(
                          index: index,
                          child: const Padding(
                            padding: EdgeInsets.all(AppSizes.sm),
                            child: Icon(
                              Icons.drag_handle,
                              color: AppColors.inputText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
