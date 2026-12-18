import 'dart:async';
import 'package:firebase_analytics/firebase_analytics.dart';
import '../database/daos/materials_dao.dart';
import '../database/database.dart';
import 'sync_trigger.dart';

/// Single write-and-enqueue boundary for material library mutations (clays,
/// glazes, and tags).
///
/// `MaterialsDao.findOrCreate*` returns an existing row untouched, so a caller
/// that enqueues unconditionally reports a write that never happened and
/// queues a no-op push — picking a clay from the dropdown is enough to
/// trigger it.
///
/// Every screen goes through here so the sync-enqueue rules for create,
/// rename, color update, reorder, and delete live at one tested boundary
/// rather than being restated at each call site.
class MaterialWriter {
  final MaterialsDao _dao;
  final SyncTrigger _trigger;
  final FirebaseAnalytics? _analytics;

  const MaterialWriter(this._dao, this._trigger, {FirebaseAnalytics? analytics})
    : _analytics = analytics;

  Future<ClayOption> clay(String name) async {
    final (clay, created) = await _dao.findOrCreateClay(name);
    if (created) {
      await _trigger.afterClayWrite(clay.id);
      _logMaterialCreated('clay');
    }
    return clay;
  }

  Future<GlazeOption> glaze(String name) async {
    final (glaze, created) = await _dao.findOrCreateGlaze(name);
    if (created) {
      await _trigger.afterGlazeWrite(glaze.id);
      _logMaterialCreated('glaze');
    }
    return glaze;
  }

  Future<TagOption> tag(String name) async {
    final (tag, created) = await _dao.findOrCreateTag(name);
    if (created) {
      await _trigger.afterTagWrite(tag.id);
      _logMaterialCreated('tag');
    }
    return tag;
  }

  void _logMaterialCreated(String materialType) {
    final analytics = _analytics;
    if (analytics == null) return;
    unawaited(
      Future<void>.sync(
        () => analytics.logEvent(
          name: 'material_created',
          parameters: {'material_type': materialType},
        ),
      ).catchError((_) {}),
    );
  }

  /// Renames a clay, and queues the clay and every piece the rename rewrote:
  /// a piece's `clayType` is pushed content, and a pull replaces a piece with
  /// nothing queued by the cloud's copy, which would put the old name back.
  ///
  /// Each piece is queued for its `clayType` alone. This device may not have
  /// pulled another device's edit to the rest of the piece, and a rename must
  /// not send its older copy over it. A piece also queued for an edit of its
  /// own still pushes whole.
  Future<void> renameClay(String id, String newName) async {
    final renamed = await _dao.updateClayName(id, newName);
    await _trigger.afterClayWrite(id);
    for (final pieceId in renamed) {
      await _trigger.afterPieceWrite(
        pieceId,
        changedFields: const ['clayType'],
      );
    }
  }

  /// Deletes a clay option from the library. Existing pieces keep their
  /// `clayType` text, so only the clay tombstone is queued.
  Future<void> deleteClay(String id) async {
    await _dao.deleteClay(id);
    await _trigger.afterMaterialDeletion('clays', id);
  }

  /// Renames a glaze and queues the glaze doc. Affected pieces' `pieces.glazes`
  /// column is a local denormalized cache (not pushed on Firestore `pieces`
  /// docs) rebuilt on pull from `glazeOptions` + `pieceGlazes`, so pieces are
  /// deliberately not queued (avoiding stale overwrites of other piece fields).
  Future<void> renameGlaze(String id, String newName) async {
    await _dao.updateGlazeName(id, newName);
    await _trigger.afterGlazeWrite(id);
  }

  /// Deletes a glaze and its local links, and queues the glaze deletion (whose
  /// push tombstones the glaze and deletes its remote `pieceGlazes` links).
  Future<void> deleteGlaze(String id) async {
    await _dao.deleteGlaze(id);
    await _trigger.afterMaterialDeletion('glazes', id);
  }

  /// Renames a tag and queues the tag doc. As with [renameGlaze], affected
  /// pieces' `pieces.tags` column is local-only and rebuilt on pull.
  Future<void> renameTag(String id, String newName) async {
    await _dao.updateTagName(id, newName);
    await _trigger.afterTagWrite(id);
  }

  /// Updates a tag's color and queues the tag doc once persisted.
  Future<void> updateTagColor(String id, String colorHex) async {
    await _dao.updateTagColor(id, colorHex);
    await _trigger.afterTagWrite(id);
  }

  /// Deletes a tag and its local links, and queues the tag deletion (whose
  /// push tombstones the tag and deletes its remote `pieceTags` links).
  Future<void> deleteTag(String id) async {
    await _dao.deleteTag(id);
    await _trigger.afterMaterialDeletion('tags', id);
  }

  /// Saves the order the user dragged a Manage screen into, and queues every
  /// clay in it: `sortOrder` is pushed content, and queuing the whole list
  /// makes the last push win for the order as a whole, so a device that has
  /// not pulled another device's reorder cannot mix the two.
  ///
  /// Each clay is queued for its `sortOrder` alone. This device may not have
  /// pulled another device's rename, and a drag must not send its older name
  /// over it. A clay also queued for an edit of its own still pushes whole.
  ///
  /// [orderedIds] is the whole list, top first. Positions are rewritten as
  /// 0..n-1, so rows that shared a position (as a pull can leave them) get
  /// distinct ones on the first reorder.
  Future<void> reorderClays(List<String> orderedIds) async {
    final orders = _ordersOf(orderedIds, {
      for (final clay in await _dao.getAllClays()) clay.id,
    });
    await _dao.updateSortOrders(orders);
    for (final entry in orders) {
      await _trigger.afterClayWrite(
        entry.id,
        changedFields: const ['sortOrder'],
      );
    }
  }

  /// [reorderClays] for glazes.
  Future<void> reorderGlazes(List<String> orderedIds) async {
    final orders = _ordersOf(orderedIds, {
      for (final glaze in await _dao.getAllGlazes()) glaze.id,
    });
    await _dao.updateGlazeSortOrders(orders);
    for (final entry in orders) {
      await _trigger.afterGlazeWrite(
        entry.id,
        changedFields: const ['sortOrder'],
      );
    }
  }

  /// [reorderClays] for tags, whose colour a drag does not send either.
  Future<void> reorderTags(List<String> orderedIds) async {
    final orders = _ordersOf(orderedIds, {
      for (final tag in await _dao.getAllTags()) tag.id,
    });
    await _dao.updateTagSortOrders(orders);
    for (final entry in orders) {
      await _trigger.afterTagWrite(
        entry.id,
        changedFields: const ['sortOrder'],
      );
    }
  }

  /// Each row of [orderedIds] at its index. An id no longer [stored] —
  /// deleted while the list was on screen — is skipped rather than written
  /// back.
  static List<({String id, int sortOrder})> _ordersOf(
    List<String> orderedIds,
    Set<String> stored,
  ) => [
    for (var i = 0; i < orderedIds.length; i++)
      if (stored.contains(orderedIds[i])) (id: orderedIds[i], sortOrder: i),
  ];
}
