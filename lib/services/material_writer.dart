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
/// rename, color update, and delete live at one tested boundary rather than
/// being restated at each call site.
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
}
