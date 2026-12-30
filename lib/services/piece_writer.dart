import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart' show debugPrint;

import '../database/daos/photo_backup_dao.dart';
import '../database/daos/photos_dao.dart';
import '../database/daos/pieces_dao.dart';
import '../database/daos/trash_dao.dart';
import '../database/database.dart';
import '../models/piece_stage.dart';
import '../models/untitled_title.dart';
import 'image_service.dart';
import 'orphan_photo_sweeper.dart';
import 'sync_trigger.dart';
import 'telemetry_service.dart';

/// Every local write to a piece or its photos, paired with the sync-queue
/// entry that write must produce.
///
/// Screens call this instead of assembling drift companions themselves, so
/// a write path cannot forget to enqueue (see the offline-first note in
/// AGENTS.md). Haptics, analytics and navigation stay with the caller.
class PieceWriter {
  final PiecesDao _pieces;
  final PhotosDao _photos;
  final ImageService _images;
  final SyncTrigger _sync;
  final TrashDao? _trash;
  final PhotoBackupDao? _photoBackup;
  final DateTime Function() _now;
  final InFlightPhotoTracker? _inFlight;
  final void Function()? _onCleanupFailed;
  final void Function()? _onLocalLibraryChanged;
  final Future<void> Function(
    List<({String pieceId, String photoId})> deletedPhotos,
  )?
  _onPermanentPhotosDeleted;
  final TelemetryService _telemetry;

  PieceWriter({
    required PiecesDao piecesDao,
    required PhotosDao photosDao,
    required ImageService imageService,
    required SyncTrigger syncTrigger,
    TrashDao? trashDao,
    PhotoBackupDao? photoBackupDao,
    DateTime Function()? now,
    InFlightPhotoTracker? inFlightTracker,
    void Function()? onCleanupFailed,
    void Function()? onLocalLibraryChanged,
    Future<void> Function(
      List<({String pieceId, String photoId})> deletedPhotos,
    )?
    onPermanentPhotosDeleted,
    TelemetryService? telemetry,
  }) : _pieces = piecesDao,
       _photos = photosDao,
       _images = imageService,
       _sync = syncTrigger,
       _trash = trashDao,
       _photoBackup = photoBackupDao,
       _now = now ?? DateTime.now,
       _inFlight = inFlightTracker,
       _onCleanupFailed = onCleanupFailed,
       _onLocalLibraryChanged = onLocalLibraryChanged,
       _onPermanentPhotosDeleted = onPermanentPhotosDeleted,
       _telemetry = telemetry ?? TelemetryService();

  /// Creates a piece from its first batch of processed photos and returns
  /// the generated title. The last photo becomes the cover.
  Future<String> createPiece({
    required String pieceId,
    required List<ImageResult> photos,
  }) async {
    final now = _now();
    late final String title;

    // One transaction, so a failed read or insert leaves no partial piece
    // behind, and the files go with it: nothing else would ever reference
    // them.
    await _adoptOrDiscard(pieceId, photos, () async {
      await _pieces.transaction(() async {
        title = nextUntitledTitle(await _pieces.getUntitledPieceTitles());
        await _pieces.insertPiece(
          PiecesCompanion(
            id: Value(pieceId),
            title: Value(title),
            coverPhotoId: Value(photos.last.photoId),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
        for (var i = 0; i < photos.length; i++) {
          await _photos.insertPhoto(_photoRow(pieceId, photos[i], i, now));
          if (_photoBackup != null) {
            await _photoBackup.upsertState(
              PhotoBackupStatesCompanion.insert(photoId: photos[i].photoId),
            );
          }
        }
      });
    });

    await _sync.afterPieceWrite(pieceId);
    for (final photo in photos) {
      await _sync.afterPhotoWrite(photo.photoId, includeFile: true);
    }
    _onLocalLibraryChanged?.call();
    return title;
  }

  /// Adds one processed photo to an existing piece.
  Future<void> addPhoto({
    required String pieceId,
    required ImageResult photo,
    required int sortOrder,
  }) async {
    await _adoptOrDiscard(pieceId, [photo], () async {
      await _photos.insertPhoto(_photoRow(pieceId, photo, sortOrder, _now()));
      if (_photoBackup != null) {
        await _photoBackup.upsertState(
          PhotoBackupStatesCompanion.insert(photoId: photo.photoId),
        );
      }
    });
    await _sync.afterPhotoWrite(photo.photoId, includeFile: true);
    _onLocalLibraryChanged?.call();
  }

  /// Runs [insert], which gives [photos]' files their rows. If it throws, the
  /// files are deleted before the error propagates — no row will ever point
  /// at them, so nothing would find them again.
  ///
  /// Releases in-flight protection only after the transaction commits (so
  /// SQLite now owns the rows) or after [ImageService.discardFiles] finishes
  /// (so any file that failed to discard becomes eligible for orphan sweep).
  ///
  /// A failure to queue afterwards leaves the rows, which do reference the
  /// files, in place.
  Future<void> _adoptOrDiscard(
    String pieceId,
    List<ImageResult> photos,
    Future<void> Function() insert,
  ) async {
    try {
      await insert();
    } catch (_) {
      for (final photo in photos) {
        await _images.discardFiles(photo);
      }
      rethrow;
    } finally {
      for (final photo in photos) {
        _inFlight?.releasePendingPhoto(pieceId, photo.photoId);
      }
    }
  }

  Future<void> setCoverPhoto(String pieceId, String? photoId) async {
    await _pieces.updatePiece(
      PiecesCompanion(
        id: Value(pieceId),
        coverPhotoId: Value(photoId),
        updatedAt: Value(_now()),
      ),
    );
    await _sync.afterPieceWrite(pieceId);
    _onLocalLibraryChanged?.call();
  }

  /// Deletes one photo. When [TrashDao] is configured, moves it to Recently
  /// Deleted for 30 days while retaining its local file and Cloud Storage blob;
  /// otherwise removes it immediately. Pass the piece's current [coverPhotoId]
  /// to have the cover move to the top-sorted remaining photo when the deleted
  /// one was the cover.
  Future<void> deletePhoto({
    required String pieceId,
    required String photoId,
    String? coverPhotoId,
  }) async {
    final trash = _trash;
    if (trash != null) {
      await trash.trashPhoto(photoId, pieceId, trashedAt: _now());
      await _sync.afterPhotoWrite(photoId);
      if (coverPhotoId == photoId) {
        final remaining = await _photos.getPhotosForPiece(pieceId);
        await setCoverPhoto(
          pieceId,
          remaining.isNotEmpty ? remaining.first.id : null,
        );
      }
      _onLocalLibraryChanged?.call();
      return;
    }

    await permanentlyDeletePhoto(
      pieceId: pieceId,
      photoId: photoId,
      coverPhotoId: coverPhotoId,
    );
  }

  /// Permanently removes a single photo, its backup/trash metadata, local
  /// files, and queues immediate cloud deletion (Firestore tombstone + Storage
  /// blob removal).
  Future<void> permanentlyDeletePhoto({
    required String pieceId,
    required String photoId,
    String? coverPhotoId,
  }) async {
    await _trash?.restorePhoto(photoId);
    await _photoBackup?.deleteState(photoId);
    await _photos.deletePhoto(photoId);
    // Queued before the files go: with the row already deleted, a file error
    // must not stop the cloud copy from being deleted too.
    await _sync.afterPhotoDeletion(photoId, pieceId: pieceId);
    await _cleanUp(() => _images.deletePhotoFiles(pieceId, photoId));
    if (_onPermanentPhotosDeleted != null) {
      await _onPermanentPhotosDeleted([(pieceId: pieceId, photoId: photoId)]);
    }

    if (coverPhotoId == photoId) {
      final remaining = await _photos.getPhotosForPiece(pieceId);
      await setCoverPhoto(
        pieceId,
        remaining.isNotEmpty ? remaining.first.id : null,
      );
    }
  }

  /// Restores a standalone photo from Recently Deleted back to its piece.
  ///
  /// Refuses to restore if the photo or its parent piece is missing, or if the
  /// parent piece itself is still in Recently Deleted. Re-attaches
  /// `coverPhotoId` when the piece currently has no cover photo.
  Future<void> restorePhoto(String photoId) async {
    final trash = _trash;
    if (trash == null) return;
    final photo = await _photos.getPhotoById(photoId);
    if (photo == null) return;
    final piece = await _pieces.getPieceById(photo.pieceId);
    if (piece == null || await trash.isPieceTrashed(photo.pieceId)) return;
    await trash.restorePhoto(photoId);
    await _sync.afterPhotoWrite(photoId);
    if (piece.coverPhotoId == null) {
      await setCoverPhoto(photo.pieceId, photoId);
    }
    _onLocalLibraryChanged?.call();
  }

  /// Stores [orderedIds] as the new display order, first photo on top.
  Future<void> reorderPhotos(List<String> orderedIds) async {
    final updates = <({String id, int sortOrder})>[
      for (var i = 0; i < orderedIds.length; i++)
        (id: orderedIds[i], sortOrder: orderedIds.length - 1 - i),
    ];
    await _photos.updateSortOrders(updates);
    for (final update in updates) {
      await _sync.afterPhotoWrite(update.id);
    }
    _onLocalLibraryChanged?.call();
  }

  /// Deletes a piece. When [TrashDao] is configured, moves the piece and its
  /// active photos to Recently Deleted for 30 days while preserving local files
  /// and Cloud Storage blobs; otherwise permanently deletes immediately.
  ///
  /// Bumps `pieces.updatedAt` so `SyncService._mergeRemoteDoc`'s mid-pull guard
  /// protects the trashed state, and preserves any pre-existing standalone
  /// `photo_trash` rows so previously deleted photos keep their original expiry
  /// and are not resurrected if the piece is later restored.
  Future<void> deletePiece(String pieceId) async {
    final trash = _trash;
    if (trash != null) {
      final now = _now();
      final photos = await _photos.getPhotosForPiece(
        pieceId,
        includeTrashed: true,
      );
      final newlyTrashedPhotoIds = <String>[];
      await trash.trashPiece(pieceId, trashedAt: now);
      for (final photo in photos) {
        if (!await trash.isPhotoTrashed(photo.id)) {
          await trash.trashPhoto(photo.id, pieceId, trashedAt: now);
          newlyTrashedPhotoIds.add(photo.id);
        }
      }
      await _pieces.updatePiece(
        PiecesCompanion(id: Value(pieceId), updatedAt: Value(now)),
      );
      await _sync.afterPieceWrite(pieceId);
      for (final photoId in newlyTrashedPhotoIds) {
        await _sync.afterPhotoWrite(photoId);
      }
      _onLocalLibraryChanged?.call();
      return;
    }

    await permanentlyDeletePiece(pieceId);
  }

  /// Restores a piece and the photos that were trashed with it (never
  /// resurrecting standalone photos that were explicitly deleted before the
  /// piece was trashed). Bumps `pieces.updatedAt` for the mid-pull sync guard.
  Future<void> restorePiece(String pieceId) async {
    final trash = _trash;
    if (trash == null) return;
    final pieceTrashEntry = await trash.getPieceTrashEntry(pieceId);
    if (pieceTrashEntry == null) return;
    final now = _now();
    final photos = await _photos.getPhotosForPiece(
      pieceId,
      includeTrashed: true,
    );
    final restoredPhotoIds = <String>[];
    await trash.restorePiece(pieceId);
    for (final photo in photos) {
      final photoTrashEntry = await trash.getPhotoTrashEntry(photo.id);
      if (photoTrashEntry != null &&
          !photoTrashEntry.trashedAt.isBefore(pieceTrashEntry.trashedAt)) {
        await trash.restorePhoto(photo.id);
        restoredPhotoIds.add(photo.id);
      }
    }
    await _pieces.updatePiece(
      PiecesCompanion(id: Value(pieceId), updatedAt: Value(now)),
    );
    await _sync.afterPieceWrite(pieceId);
    for (final photoId in restoredPhotoIds) {
      await _sync.afterPhotoWrite(photoId);
    }
    _onLocalLibraryChanged?.call();
  }

  /// Permanently deletes a piece, all of its photo rows, backup/trash rows,
  /// and local files, queueing immediate cloud deletion.
  Future<void> permanentlyDeletePiece(String pieceId) async {
    final photos = await _photos.getPhotosForPiece(
      pieceId,
      includeTrashed: true,
    );
    final photoIds = photos.map((p) => p.id).toList();

    await _trash?.restorePiece(pieceId);
    await _trash?.restorePhotosForPiece(pieceId);
    await _photoBackup?.deleteStatesForPhotos(photoIds);
    await _photos.deletePhotosForPiece(pieceId);
    await _pieces.deletePiece(pieceId);
    // Queued before the files go, as in [permanentlyDeletePhoto].
    await _sync.afterPieceDeletion(pieceId, photoIds);
    await _cleanUp(() => _images.deletePhotos(pieceId));
    if (_onPermanentPhotosDeleted != null) {
      await _onPermanentPhotosDeleted([
        for (final photoId in photoIds) (pieceId: pieceId, photoId: photoId),
      ]);
    }
  }

  /// Permanently deletes every piece and standalone photo in Recently Deleted.
  Future<void> emptyTrash() async {
    final trash = _trash;
    if (trash == null) return;
    final trashedPieces = await trash.getAllTrashedPieces();
    for (final entry in trashedPieces) {
      await permanentlyDeletePiece(entry.pieceId);
    }
    final remainingPhotos = await trash.getAllTrashedPhotos();
    for (final entry in remainingPhotos) {
      await permanentlyDeletePhoto(
        pieceId: entry.pieceId,
        photoId: entry.photoId,
      );
    }
  }

  /// Permanently purges only items in Recently Deleted whose 30-day window has
  /// elapsed at [now]. Active journal items are never touched.
  Future<int> purgeExpiredTrash({DateTime? now}) async {
    final trash = _trash;
    if (trash == null) return 0;
    final cutoff = now ?? _now();
    var purged = 0;

    final expiredPieces = await trash.getExpiredPieces(cutoff);
    for (final entry in expiredPieces) {
      await permanentlyDeletePiece(entry.pieceId);
      purged++;
    }

    final expiredPhotos = await trash.getExpiredPhotos(cutoff);
    for (final entry in expiredPhotos) {
      if (await _photos.getPhotoById(entry.photoId) != null) {
        await permanentlyDeletePhoto(
          pieceId: entry.pieceId,
          photoId: entry.photoId,
        );
        purged++;
      } else {
        await trash.restorePhoto(entry.photoId);
      }
    }
    return purged;
  }

  /// Deletes files whose rows are already gone. The deletion the user asked
  /// for has happened and is queued by then, so a file that will not delete
  /// is logged and flagged for the orphan-photo sweeper rather than surfacing
  /// as a failed deletion.
  Future<void> _cleanUp(Future<void> Function() deleteFiles) async {
    try {
      await deleteFiles();
    } catch (e) {
      debugPrint('PieceWriter: photo files left behind after a deletion: $e');
      _onCleanupFailed?.call();
      unawaited(
        _telemetry.logBreadcrumb('photo.delete_files_deferred', error: e),
      );
    }
  }

  Future<void> setArchived(String pieceId, bool archived) async {
    await _pieces.updatePiece(
      PiecesCompanion(
        id: Value(pieceId),
        isArchived: Value(archived),
        updatedAt: Value(_now()),
      ),
    );
    await _sync.afterPieceWrite(pieceId);
    _onLocalLibraryChanged?.call();
  }

  /// Writes only the fields given. Empty strings are stored as null;
  /// [clearStage] nulls the stage regardless of [stage].
  Future<void> updateFields(
    String pieceId, {
    String? title,
    PieceStage? stage,
    bool clearStage = false,
    String? clayType,
    String? notes,
  }) async {
    await _pieces.updatePiece(
      PiecesCompanion(
        id: Value(pieceId),
        title: _textOrAbsent(title),
        stage: clearStage
            ? const Value(null)
            : stage != null
            ? Value(stage.name)
            : const Value.absent(),
        clayType: _textOrAbsent(clayType),
        notes: _textOrAbsent(notes),
        updatedAt: Value(_now()),
      ),
    );
    await _sync.afterPieceWrite(pieceId);
    _onLocalLibraryChanged?.call();
  }

  Future<void> setDisplayDate(String pieceId, DateTime date) async {
    await _pieces.updatePiece(
      PiecesCompanion(
        id: Value(pieceId),
        displayDate: Value(date),
        updatedAt: Value(_now()),
      ),
    );
    await _sync.afterPieceWrite(pieceId);
    _onLocalLibraryChanged?.call();
  }

  Future<void> setPhotoDate(String photoId, DateTime date) async {
    await _photos.updatePhoto(
      PhotosCompanion(id: Value(photoId), dateTaken: Value(date)),
    );
    await _sync.afterPhotoWrite(photoId);
    _onLocalLibraryChanged?.call();
  }

  static Value<String?> _textOrAbsent(String? text) =>
      text != null ? Value(text.isEmpty ? null : text) : const Value.absent();

  static PhotosCompanion _photoRow(
    String pieceId,
    ImageResult photo,
    int sortOrder,
    DateTime createdAt,
  ) {
    return PhotosCompanion(
      id: Value(photo.photoId),
      pieceId: Value(pieceId),
      localPath: Value(photo.localPath),
      thumbnailPath: Value(photo.thumbnailPath),
      dateTaken: Value(photo.dateTaken),
      createdAt: Value(createdAt),
      sortOrder: Value(sortOrder),
    );
  }
}
