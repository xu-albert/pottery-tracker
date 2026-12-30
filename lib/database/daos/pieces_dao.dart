import 'package:drift/drift.dart';
import '../../models/untitled_title.dart';
import '../database.dart';
import '../tables/piece_trash_table.dart';
import '../tables/pieces_table.dart';
import '../tables/photos_table.dart';

part 'pieces_dao.g.dart';

@DriftAccessor(tables: [Pieces, Photos, PieceTrash])
class PiecesDao extends DatabaseAccessor<AppDatabase> with _$PiecesDaoMixin {
  PiecesDao(super.db);

  Future<void> insertPiece(PiecesCompanion piece) => into(pieces).insert(piece);

  Future<void> updatePiece(PiecesCompanion piece) =>
      (update(pieces)..where((p) => p.id.equals(piece.id.value))).write(piece);

  Future<void> deletePiece(String id) =>
      (delete(pieces)..where((p) => p.id.equals(id))).go();

  Future<List<String>> getUntitledPieceTitles() async {
    final query =
        select(pieces).join([
          leftOuterJoin(pieceTrash, pieceTrash.pieceId.equalsExp(pieces.id)),
        ])..where(
          pieces.title.like('$untitledTitlePrefix %') &
              pieceTrash.pieceId.isNull(),
        );
    final rows = await query.get();
    return rows
        .map((r) => r.readTable(pieces).title)
        .whereType<String>()
        .toList();
  }

  Future<Piece?> getPieceById(String id) =>
      (select(pieces)..where((p) => p.id.equals(id))).getSingleOrNull();

  Future<int> countPieces() async {
    final query = select(pieces).join([
      leftOuterJoin(pieceTrash, pieceTrash.pieceId.equalsExp(pieces.id)),
    ])..where(pieceTrash.pieceId.isNull());
    final rows = await query.get();
    return rows.length;
  }

  Stream<List<PieceWithCover>> watchAllPieces({
    String? searchQuery,
    bool archivedOnly = false,
  }) {
    final pieceQuery = select(pieces).join([
      leftOuterJoin(photos, photos.id.equalsExp(pieces.coverPhotoId)),
      leftOuterJoin(pieceTrash, pieceTrash.pieceId.equalsExp(pieces.id)),
    ])..where(pieceTrash.pieceId.isNull());

    if (searchQuery != null && searchQuery.isNotEmpty) {
      final q = '%$searchQuery%';
      pieceQuery.where(
        pieces.title.like(q) |
            pieces.stage.like(q) |
            pieces.clayType.like(q) |
            pieces.glazes.like(q) |
            pieces.tags.like(q) |
            pieces.notes.like(q),
      );
    }

    if (archivedOnly) {
      pieceQuery.where(pieces.isArchived.equals(true));
    } else {
      pieceQuery.where(pieces.isArchived.equals(false));
    }

    pieceQuery.orderBy([OrderingTerm.desc(pieces.createdAt)]);

    return pieceQuery.watch().map(
      (rows) => rows.map((row) {
        return PieceWithCover(
          piece: row.readTable(pieces),
          coverPhoto: row.readTableOrNull(photos),
        );
      }).toList(),
    );
  }
}

class PieceWithCover {
  final Piece piece;
  final Photo? coverPhoto;

  PieceWithCover({required this.piece, this.coverPhoto});
}
