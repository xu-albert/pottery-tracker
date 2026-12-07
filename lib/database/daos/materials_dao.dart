import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import '../../core/constants/app_colors.dart';
import '../database.dart';
import '../tables/clay_options_table.dart';
import '../tables/glaze_options_table.dart';
import '../tables/piece_glazes_table.dart';
import '../tables/tag_options_table.dart';
import '../tables/piece_tags_table.dart';
import '../tables/pieces_table.dart';
import '../tables/deleted_junctions_table.dart';

part 'materials_dao.g.dart';

@DriftAccessor(
  tables: [
    ClayOptions,
    GlazeOptions,
    PieceGlazes,
    TagOptions,
    PieceTags,
    Pieces,
    DeletedJunctions,
  ],
)
class MaterialsDao extends DatabaseAccessor<AppDatabase>
    with _$MaterialsDaoMixin {
  MaterialsDao(super.db);

  // ── Clay methods ──

  Stream<List<ClayOption>> watchAllClays() {
    return (select(
      clayOptions,
    )..orderBy([(c) => OrderingTerm.asc(c.sortOrder)])).watch();
  }

  Future<List<ClayOption>> getAllClays() {
    return (select(
      clayOptions,
    )..orderBy([(c) => OrderingTerm.asc(c.sortOrder)])).get();
  }

  Future<int> getNextSortOrder() async {
    final result = await (selectOnly(
      clayOptions,
    )..addColumns([clayOptions.sortOrder.max()])).getSingleOrNull();
    final maxOrder = result?.read(clayOptions.sortOrder.max());
    return (maxOrder ?? -1) + 1;
  }

  /// Returns the row for [name] and whether it had to be created.
  ///
  /// An existing row is returned untouched, so a caller that enqueues a
  /// sync unconditionally would report a write that never happened and queue
  /// a no-op push. Only enqueue when the row was created.
  Future<(ClayOption, bool)> findOrCreateClay(String name) async {
    final trimmed = name.trim();
    final existing =
        await (select(clayOptions)
              ..where((c) => c.name.lower().equals(trimmed.toLowerCase())))
            .getSingleOrNull();
    if (existing != null) return (existing, false);

    final nextOrder = await getNextSortOrder();
    final id = const Uuid().v4();
    final companion = ClayOptionsCompanion.insert(
      id: id,
      name: trimmed,
      sortOrder: Value(nextOrder),
      createdAt: DateTime.now(),
    );
    await into(clayOptions).insert(companion);
    final created = await (select(
      clayOptions,
    )..where((c) => c.id.equals(id))).getSingle();
    return (created, true);
  }

  /// Renames the clay and every piece carrying its name, and returns those
  /// pieces' ids. Their `clayType` is pushed content, so each one is owed a
  /// push — see `MaterialWriter.renameClay`.
  Future<List<String>> updateClayName(String id, String newName) {
    final trimmed = newName.trim();
    return transaction(() async {
      // Get the old name first
      final old = await (select(
        clayOptions,
      )..where((c) => c.id.equals(id))).getSingleOrNull();
      if (old == null) return const [];

      // Update the clay option
      await (update(clayOptions)..where((c) => c.id.equals(id))).write(
        ClayOptionsCompanion(name: Value(trimmed)),
      );

      // Propagate rename to all pieces using this clay
      final renamed = await (select(
        pieces,
      )..where((p) => p.clayType.equals(old.name))).get();
      await customUpdate(
        'UPDATE pieces SET clay_type = ?, updated_at = ? WHERE clay_type = ?',
        variables: [
          Variable.withString(trimmed),
          Variable.withDateTime(DateTime.now()),
          Variable.withString(old.name),
        ],
        updates: {pieces},
      );
      return [for (final piece in renamed) piece.id];
    });
  }

  Future<void> deleteClay(String id) {
    return (delete(clayOptions)..where((c) => c.id.equals(id))).go();
  }

  Future<void> updateSortOrders(List<({String id, int sortOrder})> updates) {
    return batch((b) {
      for (final entry in updates) {
        b.update(
          clayOptions,
          ClayOptionsCompanion(sortOrder: Value(entry.sortOrder)),
          where: (c) => c.id.equals(entry.id),
        );
      }
    });
  }

  /// Returns recently used clay names (from the most recently updated pieces).
  Future<List<String>> getRecentClayNames({int limit = 3}) async {
    final results = await customSelect(
      'SELECT DISTINCT clay_type FROM pieces '
      'WHERE clay_type IS NOT NULL AND clay_type != \'\' '
      'ORDER BY updated_at DESC LIMIT ?',
      variables: [Variable.withInt(limit)],
    ).get();
    return results.map((r) => r.read<String>('clay_type')).toList();
  }

  /// Returns recently used glaze option IDs (from the most recently updated pieces).
  Future<List<String>> getRecentGlazeIds({int limit = 3}) async {
    final results = await customSelect(
      'SELECT DISTINCT pg.glaze_option_id FROM piece_glazes pg '
      'INNER JOIN pieces p ON p.id = pg.piece_id '
      'ORDER BY p.updated_at DESC LIMIT ?',
      variables: [Variable.withInt(limit)],
    ).get();
    return results.map((r) => r.read<String>('glaze_option_id')).toList();
  }

  /// Returns recently used tag option IDs (from the most recently updated pieces).
  Future<List<String>> getRecentTagIds({int limit = 3}) async {
    final results = await customSelect(
      'SELECT DISTINCT pt.tag_option_id FROM piece_tags pt '
      'INNER JOIN pieces p ON p.id = pt.piece_id '
      'ORDER BY p.updated_at DESC LIMIT ?',
      variables: [Variable.withInt(limit)],
    ).get();
    return results.map((r) => r.read<String>('tag_option_id')).toList();
  }

  // ── Glaze library methods ──

  Stream<List<GlazeOption>> watchAllGlazes() {
    return (select(
      glazeOptions,
    )..orderBy([(g) => OrderingTerm.asc(g.sortOrder)])).watch();
  }

  Future<List<GlazeOption>> getAllGlazes() {
    return (select(
      glazeOptions,
    )..orderBy([(g) => OrderingTerm.asc(g.sortOrder)])).get();
  }

  Future<int> getNextGlazeSortOrder() async {
    final result = await (selectOnly(
      glazeOptions,
    )..addColumns([glazeOptions.sortOrder.max()])).getSingleOrNull();
    final maxOrder = result?.read(glazeOptions.sortOrder.max());
    return (maxOrder ?? -1) + 1;
  }

  /// Returns the row for [name] and whether it had to be created.
  ///
  /// An existing row is returned untouched, so a caller that enqueues a
  /// sync unconditionally would report a write that never happened and queue
  /// a no-op push. Only enqueue when the row was created.
  Future<(GlazeOption, bool)> findOrCreateGlaze(String name) async {
    final trimmed = name.trim();
    final existing =
        await (select(glazeOptions)
              ..where((g) => g.name.lower().equals(trimmed.toLowerCase())))
            .getSingleOrNull();
    if (existing != null) return (existing, false);

    final nextOrder = await getNextGlazeSortOrder();
    final id = const Uuid().v4();
    final companion = GlazeOptionsCompanion.insert(
      id: id,
      name: trimmed,
      sortOrder: Value(nextOrder),
      createdAt: DateTime.now(),
    );
    await into(glazeOptions).insert(companion);
    final created = await (select(
      glazeOptions,
    )..where((g) => g.id.equals(id))).getSingle();
    return (created, true);
  }

  Future<void> updateGlazeName(String id, String newName) {
    final trimmed = newName.trim();
    return transaction(() async {
      // Update the glaze option
      await (update(glazeOptions)..where((g) => g.id.equals(id))).write(
        GlazeOptionsCompanion(name: Value(trimmed)),
      );

      // Rebuild denormalized glazes column for all affected pieces
      await rebuildDenormalizedGlazesForGlaze(id, touchUpdatedAt: true);
    });
  }

  /// Rebuilds the denormalized `pieces.glazes` text for every piece linked to
  /// [glazeId]. [touchUpdatedAt] is false when called from a sync pull so the
  /// pull's `pieceStamps` guard stays aligned with the piece's last local edit.
  Future<void> rebuildDenormalizedGlazesForGlaze(
    String glazeId, {
    bool touchUpdatedAt = false,
  }) async {
    final junctionRows = await (select(
      pieceGlazes,
    )..where((pg) => pg.glazeOptionId.equals(glazeId))).get();
    final affectedPieceIds = junctionRows.map((r) => r.pieceId).toSet();
    for (final pieceId in affectedPieceIds) {
      await _rebuildDenormalizedGlazesForPiece(
        pieceId,
        touchUpdatedAt: touchUpdatedAt,
      );
    }
  }

  /// Deletes the glaze and its links. [touchUpdatedAt] is false only for a
  /// sync pull applying another device's deletion, as for
  /// [setGlazesForPiece].
  Future<void> deleteGlaze(String id, {bool touchUpdatedAt = true}) {
    return transaction(() async {
      // Find affected pieces before deleting
      final junctionRows = await (select(
        pieceGlazes,
      )..where((pg) => pg.glazeOptionId.equals(id))).get();
      final affectedPieceIds = junctionRows.map((r) => r.pieceId).toSet();

      // Delete junction rows and the glaze option
      await (delete(
        pieceGlazes,
      )..where((pg) => pg.glazeOptionId.equals(id))).go();
      await (delete(glazeOptions)..where((g) => g.id.equals(id))).go();

      // Rebuild denormalized column for affected pieces
      for (final pieceId in affectedPieceIds) {
        await _rebuildDenormalizedGlazesForPiece(
          pieceId,
          touchUpdatedAt: touchUpdatedAt,
        );
      }
    });
  }

  Future<void> updateGlazeSortOrders(
    List<({String id, int sortOrder})> updates,
  ) {
    return batch((b) {
      for (final entry in updates) {
        b.update(
          glazeOptions,
          GlazeOptionsCompanion(sortOrder: Value(entry.sortOrder)),
          where: (g) => g.id.equals(entry.id),
        );
      }
    });
  }

  // ── Piece-glaze junction methods ──

  Future<List<GlazeOption>> getGlazesForPiece(String pieceId) async {
    final query =
        select(pieceGlazes).join([
            innerJoin(
              glazeOptions,
              glazeOptions.id.equalsExp(pieceGlazes.glazeOptionId),
            ),
          ])
          ..where(pieceGlazes.pieceId.equals(pieceId))
          ..orderBy([OrderingTerm.asc(pieceGlazes.sortOrder)]);

    final rows = await query.get();
    return rows.map((row) => row.readTable(glazeOptions)).toList();
  }

  Stream<List<GlazeOption>> watchGlazesForPiece(String pieceId) {
    final query =
        select(pieceGlazes).join([
            innerJoin(
              glazeOptions,
              glazeOptions.id.equalsExp(pieceGlazes.glazeOptionId),
            ),
          ])
          ..where(pieceGlazes.pieceId.equals(pieceId))
          ..orderBy([OrderingTerm.asc(pieceGlazes.sortOrder)]);

    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(glazeOptions)).toList(),
    );
  }

  /// Replaces the piece's glazes. [touchUpdatedAt] is false only for a sync
  /// pull applying another device's links: the pull tells its own writes from
  /// a local edit by the piece's `updatedAt`, so it leaves the stamp where it
  /// found it.
  Future<void> setGlazesForPiece(
    String pieceId,
    List<String> glazeOptionIds, {
    bool touchUpdatedAt = true,
  }) async {
    // Find existing junction rows to detect removals
    final existing = await (select(
      pieceGlazes,
    )..where((pg) => pg.pieceId.equals(pieceId))).get();
    final existingIds = existing.map((e) => e.glazeOptionId).toSet();
    final newIds = glazeOptionIds.toSet();
    final removedIds = existingIds.difference(newIds);

    // Record removed glazes in DeletedJunctions for sync
    for (final optionId in removedIds) {
      await into(deletedJunctions).insert(
        DeletedJunctionsCompanion.insert(
          id: const Uuid().v4(),
          junctionType: 'pieceGlazes',
          pieceId: pieceId,
          optionId: optionId,
          deletedAt: DateTime.now(),
        ),
      );
    }

    // Delete existing junction rows
    await (delete(pieceGlazes)..where((pg) => pg.pieceId.equals(pieceId))).go();

    // Insert new junction rows
    for (var i = 0; i < glazeOptionIds.length; i++) {
      await into(pieceGlazes).insert(
        PieceGlazesCompanion.insert(
          id: const Uuid().v4(),
          pieceId: pieceId,
          glazeOptionId: glazeOptionIds[i],
          sortOrder: Value(i),
        ),
      );
    }

    // Rebuild denormalized column
    await _rebuildDenormalizedGlazesForPiece(
      pieceId,
      touchUpdatedAt: touchUpdatedAt,
    );
  }

  // ── Tag library methods ──

  Stream<List<TagOption>> watchAllTags() {
    return (select(
      tagOptions,
    )..orderBy([(t) => OrderingTerm.asc(t.sortOrder)])).watch();
  }

  Future<List<TagOption>> getAllTags() {
    return (select(
      tagOptions,
    )..orderBy([(t) => OrderingTerm.asc(t.sortOrder)])).get();
  }

  Future<int> getNextTagSortOrder() async {
    final result = await (selectOnly(
      tagOptions,
    )..addColumns([tagOptions.sortOrder.max()])).getSingleOrNull();
    final maxOrder = result?.read(tagOptions.sortOrder.max());
    return (maxOrder ?? -1) + 1;
  }

  /// Returns the row for [name] and whether it had to be created.
  ///
  /// An existing row is returned untouched, so a caller that enqueues a
  /// sync unconditionally would report a write that never happened and queue
  /// a no-op push. Only enqueue when the row was created.
  Future<(TagOption, bool)> findOrCreateTag(String name) async {
    final trimmed = name.trim();
    final existing =
        await (select(tagOptions)
              ..where((t) => t.name.lower().equals(trimmed.toLowerCase())))
            .getSingleOrNull();
    if (existing != null) return (existing, false);

    final nextOrder = await getNextTagSortOrder();
    final id = const Uuid().v4();
    final defaultColor = TagColorPresets.defaultHexForIndex(nextOrder);
    final companion = TagOptionsCompanion.insert(
      id: id,
      name: trimmed,
      color: Value(defaultColor),
      sortOrder: Value(nextOrder),
      createdAt: DateTime.now(),
    );
    await into(tagOptions).insert(companion);
    final created = await (select(
      tagOptions,
    )..where((t) => t.id.equals(id))).getSingle();
    return (created, true);
  }

  Future<void> updateTagName(String id, String newName) {
    final trimmed = newName.trim();
    return transaction(() async {
      await (update(tagOptions)..where((t) => t.id.equals(id))).write(
        TagOptionsCompanion(name: Value(trimmed)),
      );

      // Rebuild denormalized tags column for all affected pieces
      await rebuildDenormalizedTagsForTag(id, touchUpdatedAt: true);
    });
  }

  /// Rebuilds the denormalized `pieces.tags` text for every piece linked to
  /// [tagId]. [touchUpdatedAt] as for [rebuildDenormalizedGlazesForGlaze].
  Future<void> rebuildDenormalizedTagsForTag(
    String tagId, {
    bool touchUpdatedAt = false,
  }) async {
    final junctionRows = await (select(
      pieceTags,
    )..where((pt) => pt.tagOptionId.equals(tagId))).get();
    final affectedPieceIds = junctionRows.map((r) => r.pieceId).toSet();
    for (final pieceId in affectedPieceIds) {
      await _rebuildDenormalizedTagsForPiece(
        pieceId,
        touchUpdatedAt: touchUpdatedAt,
      );
    }
  }

  Future<void> updateTagColor(String id, String colorHex) async {
    await (update(tagOptions)..where((t) => t.id.equals(id))).write(
      TagOptionsCompanion(color: Value(colorHex)),
    );
  }

  /// Deletes the tag and its links. [touchUpdatedAt] as for [deleteGlaze].
  Future<void> deleteTag(String id, {bool touchUpdatedAt = true}) {
    return transaction(() async {
      final junctionRows = await (select(
        pieceTags,
      )..where((pt) => pt.tagOptionId.equals(id))).get();
      final affectedPieceIds = junctionRows.map((r) => r.pieceId).toSet();

      await (delete(pieceTags)..where((pt) => pt.tagOptionId.equals(id))).go();
      await (delete(tagOptions)..where((t) => t.id.equals(id))).go();

      for (final pieceId in affectedPieceIds) {
        await _rebuildDenormalizedTagsForPiece(
          pieceId,
          touchUpdatedAt: touchUpdatedAt,
        );
      }
    });
  }

  Future<void> updateTagSortOrders(List<({String id, int sortOrder})> updates) {
    return batch((b) {
      for (final entry in updates) {
        b.update(
          tagOptions,
          TagOptionsCompanion(sortOrder: Value(entry.sortOrder)),
          where: (t) => t.id.equals(entry.id),
        );
      }
    });
  }

  // ── Piece-tag junction methods ──

  Future<List<TagOption>> getTagsForPiece(String pieceId) async {
    final query =
        select(pieceTags).join([
            innerJoin(
              tagOptions,
              tagOptions.id.equalsExp(pieceTags.tagOptionId),
            ),
          ])
          ..where(pieceTags.pieceId.equals(pieceId))
          ..orderBy([OrderingTerm.asc(tagOptions.sortOrder)]);

    final rows = await query.get();
    return rows.map((row) => row.readTable(tagOptions)).toList();
  }

  Stream<List<TagOption>> watchTagsForPiece(String pieceId) {
    final query =
        select(pieceTags).join([
            innerJoin(
              tagOptions,
              tagOptions.id.equalsExp(pieceTags.tagOptionId),
            ),
          ])
          ..where(pieceTags.pieceId.equals(pieceId))
          ..orderBy([OrderingTerm.asc(tagOptions.sortOrder)]);

    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(tagOptions)).toList(),
    );
  }

  /// Replaces the piece's tags. [touchUpdatedAt] as for [setGlazesForPiece].
  Future<void> setTagsForPiece(
    String pieceId,
    List<String> tagOptionIds, {
    bool touchUpdatedAt = true,
  }) async {
    // Find existing junction rows to detect removals
    final existing = await (select(
      pieceTags,
    )..where((pt) => pt.pieceId.equals(pieceId))).get();
    final existingIds = existing.map((e) => e.tagOptionId).toSet();
    final newIds = tagOptionIds.toSet();
    final removedIds = existingIds.difference(newIds);

    // Record removed tags in DeletedJunctions for sync
    for (final optionId in removedIds) {
      await into(deletedJunctions).insert(
        DeletedJunctionsCompanion.insert(
          id: const Uuid().v4(),
          junctionType: 'pieceTags',
          pieceId: pieceId,
          optionId: optionId,
          deletedAt: DateTime.now(),
        ),
      );
    }

    await (delete(pieceTags)..where((pt) => pt.pieceId.equals(pieceId))).go();

    for (var i = 0; i < tagOptionIds.length; i++) {
      await into(pieceTags).insert(
        PieceTagsCompanion.insert(
          id: const Uuid().v4(),
          pieceId: pieceId,
          tagOptionId: tagOptionIds[i],
        ),
      );
    }

    await _rebuildDenormalizedTagsForPiece(
      pieceId,
      touchUpdatedAt: touchUpdatedAt,
    );
  }

  // ── Deleted junctions methods ──

  Future<List<DeletedJunction>> getDeletedJunctions({
    required String junctionType,
    required String pieceId,
  }) {
    return (select(deletedJunctions)..where(
          (d) =>
              d.junctionType.equals(junctionType) & d.pieceId.equals(pieceId),
        ))
        .get();
  }

  Future<void> cleanupDeletedJunctions(List<String> ids) async {
    if (ids.isEmpty) return;
    await (delete(deletedJunctions)..where((d) => d.id.isIn(ids))).go();
  }

  Future<void> cleanupDeletedJunctionsForPiece({
    required String junctionType,
    required String pieceId,
  }) {
    return (delete(deletedJunctions)..where(
          (d) =>
              d.junctionType.equals(junctionType) & d.pieceId.equals(pieceId),
        ))
        .go();
  }

  // ── Private helpers ──

  Future<void> _rebuildDenormalizedTagsForPiece(
    String pieceId, {
    bool touchUpdatedAt = true,
  }) async {
    final tagList = await getTagsForPiece(pieceId);
    final denormalized = tagList.isEmpty
        ? null
        : tagList.map((t) => t.name).join(', ');
    final column = denormalized != null
        ? Variable.withString(denormalized)
        : const Variable<String>(null);
    if (!touchUpdatedAt) {
      await customUpdate(
        'UPDATE pieces SET tags = ? WHERE id = ?',
        variables: [column, Variable.withString(pieceId)],
        updates: {pieces},
      );
      return;
    }
    await customUpdate(
      'UPDATE pieces SET tags = ?, updated_at = ? WHERE id = ?',
      variables: [
        column,
        Variable.withDateTime(DateTime.now()),
        Variable.withString(pieceId),
      ],
      updates: {pieces},
    );
  }

  Future<void> _rebuildDenormalizedGlazesForPiece(
    String pieceId, {
    bool touchUpdatedAt = true,
  }) async {
    final glazeList = await getGlazesForPiece(pieceId);
    final denormalized = glazeList.isEmpty
        ? null
        : glazeList.map((g) => g.name).join(', ');
    final column = denormalized != null
        ? Variable.withString(denormalized)
        : const Variable<String>(null);
    if (!touchUpdatedAt) {
      await customUpdate(
        'UPDATE pieces SET glazes = ? WHERE id = ?',
        variables: [column, Variable.withString(pieceId)],
        updates: {pieces},
      );
      return;
    }
    await customUpdate(
      'UPDATE pieces SET glazes = ?, updated_at = ? WHERE id = ?',
      variables: [
        column,
        Variable.withDateTime(DateTime.now()),
        Variable.withString(pieceId),
      ],
      updates: {pieces},
    );
  }
}
