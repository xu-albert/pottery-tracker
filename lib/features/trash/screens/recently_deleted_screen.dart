import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../database/daos/trash_dao.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/database_provider.dart';
import '../../../providers/photo_encryption_provider.dart';
import '../../../providers/photo_paths_provider.dart';
import '../../../providers/piece_writer_provider.dart';
import '../../../widgets/app_snackbar.dart';
import '../../../widgets/encrypted_file_image.dart';

final trashedPiecesProvider = StreamProvider<List<TrashedPieceItem>>((ref) {
  return ref.watch(trashDaoProvider).watchTrashedPieces();
});

final trashedStandalonePhotosProvider = StreamProvider<List<TrashedPhotoItem>>((
  ref,
) {
  return ref.watch(trashDaoProvider).watchTrashedStandalonePhotos();
});

class RecentlyDeletedScreen extends ConsumerWidget {
  const RecentlyDeletedScreen({super.key});

  static int _daysRemaining(DateTime expiresAt, DateTime now) {
    final diff = expiresAt.difference(now);
    if (diff.isNegative) return 0;
    return diff.inDays;
  }

  Future<void> _confirmEmptyTrash(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(l10n.emptyTrashConfirmTitle),
        content: Text(l10n.emptyTrashConfirmMessage),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.emptyTrash),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await ref.read(pieceWriterProvider).emptyTrash();
    if (context.mounted) {
      AppSnackbar.show(context, message: l10n.trashEmptied);
    }
  }

  Future<void> _confirmPermanentDelete(
    BuildContext context,
    Future<void> Function() onDelete,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(l10n.deletePermanentlyConfirmTitle),
        content: Text(l10n.deletePermanentlyConfirmMessage),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.deletePermanently),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await onDelete();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final piecesAsync = ref.watch(trashedPiecesProvider);
    final photosAsync = ref.watch(trashedStandalonePhotosProvider);
    final photoPaths = ref.watch(photoPathsProvider);
    final photoEncryption = ref.watch(photoEncryptionProvider);

    final pieces = piecesAsync.valueOrNull ?? const <TrashedPieceItem>[];
    final photos = photosAsync.valueOrNull ?? const <TrashedPhotoItem>[];
    final hasItems = pieces.isNotEmpty || photos.isNotEmpty;
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.recentlyDeleted),
        actions: [
          if (hasItems)
            TextButton(
              onPressed: () => _confirmEmptyTrash(context, ref),
              child: Text(
                l10n.emptyTrash,
                style: const TextStyle(color: Colors.red),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSizes.md,
              AppSizes.sm,
              AppSizes.md,
              AppSizes.sm,
            ),
            child: Text(
              l10n.recentlyDeletedExplanation,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.charcoal.withValues(alpha: 0.7),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: !hasItems
                ? Center(
                    child: Text(
                      l10n.recentlyDeletedEmpty,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.charcoal.withValues(alpha: 0.6),
                      ),
                    ),
                  )
                : ListView(
                    children: [
                      for (final item in pieces)
                        ListTile(
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(
                              AppSizes.radiusSm,
                            ),
                            child: SizedBox(
                              width: 48,
                              height: 48,
                              child: item.coverPhoto != null
                                  ? buildEncryptedPhotoImage(
                                      displayFile: photoPaths
                                          .resolveDisplayFile(item.coverPhoto!),
                                      mainFile: photoPaths.resolveMainFile(
                                        item.coverPhoto!,
                                      ),
                                      encryption: photoEncryption,
                                      fallbackBuilder: () =>
                                          const Icon(Icons.photo_outlined),
                                    )
                                  : const Icon(Icons.photo_outlined),
                            ),
                          ),
                          title: Text(
                            item.piece.title?.isNotEmpty == true
                                ? item.piece.title!
                                : l10n.untitledPiece,
                          ),
                          subtitle: Text(
                            l10n.recentlyDeletedDaysLeft(
                              _daysRemaining(item.trashEntry.expiresAt, now),
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton(
                                onPressed: () async {
                                  await ref
                                      .read(pieceWriterProvider)
                                      .restorePiece(item.piece.id);
                                  if (context.mounted) {
                                    AppSnackbar.show(
                                      context,
                                      message: l10n.itemRestored,
                                    );
                                  }
                                },
                                child: Text(l10n.restore),
                              ),
                              IconButton(
                                tooltip: l10n.deletePermanently,
                                icon: const Icon(
                                  Icons.delete_forever_outlined,
                                  color: Colors.red,
                                ),
                                onPressed: () => _confirmPermanentDelete(
                                  context,
                                  () => ref
                                      .read(pieceWriterProvider)
                                      .permanentlyDeletePiece(item.piece.id),
                                ),
                              ),
                            ],
                          ),
                        ),
                      for (final item in photos)
                        ListTile(
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(
                              AppSizes.radiusSm,
                            ),
                            child: SizedBox(
                              width: 48,
                              height: 48,
                              child: buildEncryptedPhotoImage(
                                displayFile: photoPaths.resolveDisplayFile(
                                  item.photo,
                                ),
                                mainFile: photoPaths.resolveMainFile(
                                  item.photo,
                                ),
                                encryption: photoEncryption,
                                fallbackBuilder: () =>
                                    const Icon(Icons.photo_outlined),
                              ),
                            ),
                          ),
                          title: Text(
                            item.pieceTitle?.isNotEmpty == true
                                ? item.pieceTitle!
                                : l10n.untitledPiece,
                          ),
                          subtitle: Text(
                            l10n.recentlyDeletedDaysLeft(
                              _daysRemaining(item.trashEntry.expiresAt, now),
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton(
                                onPressed: () async {
                                  await ref
                                      .read(pieceWriterProvider)
                                      .restorePhoto(item.photo.id);
                                  if (context.mounted) {
                                    AppSnackbar.show(
                                      context,
                                      message: l10n.itemRestored,
                                    );
                                  }
                                },
                                child: Text(l10n.restore),
                              ),
                              IconButton(
                                tooltip: l10n.deletePermanently,
                                icon: const Icon(
                                  Icons.delete_forever_outlined,
                                  color: Colors.red,
                                ),
                                onPressed: () => _confirmPermanentDelete(
                                  context,
                                  () => ref
                                      .read(pieceWriterProvider)
                                      .permanentlyDeletePhoto(
                                        pieceId: item.photo.pieceId,
                                        photoId: item.photo.id,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
