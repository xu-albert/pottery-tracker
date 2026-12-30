import 'package:drift/drift.dart';
import '../database.dart';
import '../tables/photo_trash_table.dart';
import '../tables/photos_table.dart';
import '../tables/piece_trash_table.dart';
import '../tables/pieces_table.dart';

part 'trash_dao.g.dart';

class TrashedPieceItem {
  const TrashedPieceItem({
    required this.piece,
    required this.trashEntry,
    this.coverPhoto,
  });

  final Piece piece;
  final PieceTrashData trashEntry;
  final Photo? coverPhoto;
}

class TrashedPhotoItem {
  const TrashedPhotoItem({
    required this.photo,
    required this.trashEntry,
    this.pieceTitle,
  });

  final Photo photo;
  final PhotoTrashData trashEntry;
  final String? pieceTitle;
}

@DriftAccessor(tables: [PieceTrash, PhotoTrash, Pieces, Photos])
class TrashDao extends DatabaseAccessor<AppDatabase> with _$TrashDaoMixin {
  TrashDao(super.db);

  /// Retention window for items explicitly moved to Recently Deleted.
  /// Active journal items never expire.
  static const retentionPeriod = Duration(days: 30);

  Future<void> trashPiece(
    String pieceId, {
    required DateTime trashedAt,
    DateTime? expiresAt,
  }) => into(pieceTrash).insertOnConflictUpdate(
    PieceTrashCompanion.insert(
      pieceId: pieceId,
      trashedAt: trashedAt,
      expiresAt: expiresAt ?? trashedAt.add(retentionPeriod),
    ),
  );

  Future<void> restorePiece(String pieceId) =>
      (delete(pieceTrash)..where((t) => t.pieceId.equals(pieceId))).go();

  Future<void> trashPhoto(
    String photoId,
    String pieceId, {
    required DateTime trashedAt,
    DateTime? expiresAt,
  }) => into(photoTrash).insertOnConflictUpdate(
    PhotoTrashCompanion.insert(
      photoId: photoId,
      pieceId: pieceId,
      trashedAt: trashedAt,
      expiresAt: expiresAt ?? trashedAt.add(retentionPeriod),
    ),
  );

  Future<void> restorePhoto(String photoId) =>
      (delete(photoTrash)..where((t) => t.photoId.equals(photoId))).go();

  Future<void> restorePhotosForPiece(String pieceId) =>
      (delete(photoTrash)..where((t) => t.pieceId.equals(pieceId))).go();

  Future<PieceTrashData?> getPieceTrashEntry(String pieceId) => (select(
    pieceTrash,
  )..where((t) => t.pieceId.equals(pieceId))).getSingleOrNull();

  Future<PhotoTrashData?> getPhotoTrashEntry(String photoId) => (select(
    photoTrash,
  )..where((t) => t.photoId.equals(photoId))).getSingleOrNull();

  Future<bool> isPieceTrashed(String pieceId) async =>
      await getPieceTrashEntry(pieceId) != null;

  Future<bool> isPhotoTrashed(String photoId) async =>
      await getPhotoTrashEntry(photoId) != null;

  Future<Set<String>> getTrashedPieceIds() async {
    final rows = await select(pieceTrash).get();
    return {for (final row in rows) row.pieceId};
  }

  Future<Set<String>> getTrashedPhotoIds() async {
    final rows = await select(photoTrash).get();
    return {for (final row in rows) row.photoId};
  }

  Future<List<PieceTrashData>> getAllTrashedPieces() =>
      select(pieceTrash).get();

  Future<List<PhotoTrashData>> getAllTrashedPhotos() =>
      select(photoTrash).get();

  Future<List<PieceTrashData>> getExpiredPieces(DateTime now) => (select(
    pieceTrash,
  )..where((t) => t.expiresAt.isSmallerOrEqualValue(now))).get();

  Future<List<PhotoTrashData>> getExpiredPhotos(DateTime now) => (select(
    photoTrash,
  )..where((t) => t.expiresAt.isSmallerOrEqualValue(now))).get();

  Stream<List<TrashedPieceItem>> watchTrashedPieces() {
    final query = select(pieceTrash).join([
      innerJoin(pieces, pieces.id.equalsExp(pieceTrash.pieceId)),
      leftOuterJoin(photos, photos.id.equalsExp(pieces.coverPhotoId)),
    ])..orderBy([OrderingTerm.desc(pieceTrash.trashedAt)]);
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          TrashedPieceItem(
            piece: row.readTable(pieces),
            trashEntry: row.readTable(pieceTrash),
            coverPhoto: row.readTableOrNull(photos),
          ),
      ],
    );
  }

  /// Watches photos moved to Recently Deleted individually (whose parent piece
  /// is still active and not itself in Recently Deleted).
  Stream<List<TrashedPhotoItem>> watchTrashedStandalonePhotos() {
    final query =
        select(photoTrash).join([
            innerJoin(photos, photos.id.equalsExp(photoTrash.photoId)),
            leftOuterJoin(pieces, pieces.id.equalsExp(photoTrash.pieceId)),
            leftOuterJoin(
              pieceTrash,
              pieceTrash.pieceId.equalsExp(photoTrash.pieceId),
            ),
          ])
          ..where(pieceTrash.pieceId.isNull())
          ..orderBy([OrderingTerm.desc(photoTrash.trashedAt)]);
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          TrashedPhotoItem(
            photo: row.readTable(photos),
            trashEntry: row.readTable(photoTrash),
            pieceTitle: row.readTableOrNull(pieces)?.title,
          ),
      ],
    );
  }

  Stream<int> watchTrashedItemCount() {
    return customSelect(
      'SELECT '
      '(SELECT COUNT(*) FROM piece_trash pt '
      ' INNER JOIN pieces p ON p.id = pt.piece_id) + '
      '(SELECT COUNT(*) FROM photo_trash ph '
      ' INNER JOIN photos f ON f.id = ph.photo_id '
      ' LEFT JOIN piece_trash pt ON pt.piece_id = ph.piece_id '
      ' WHERE pt.piece_id IS NULL) AS total',
      readsFrom: {pieceTrash, photoTrash, pieces, photos},
    ).watchSingle().map((row) => row.read<int>('total'));
  }

  Future<void> clearAll() async {
    await delete(photoTrash).go();
    await delete(pieceTrash).go();
  }
}
