import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pottery_tracker/database/database.dart';
import 'package:pottery_tracker/services/material_writer.dart';
import 'package:pottery_tracker/services/sync_queue.dart';
import 'package:pottery_tracker/services/sync_trigger.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The one boundary that decides whether a material write is owed to the
/// backup. Picking an existing material returns the row untouched, so queueing
/// it anyway would report a write that never happened and push a no-op.
void main() {
  late AppDatabase db;
  late SyncQueue queue;
  late MaterialWriter writer;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    queue = SyncQueue();
    writer = MaterialWriter(db.materialsDao, SyncTrigger(queue));
  });

  tearDown(() async {
    await db.close();
  });

  test('creating a material queues it for backup', () async {
    final clay = await writer.clay('Stoneware');

    final queued = await queue.getAll();
    expect(queued, hasLength(1));
    expect(queued.single.operation, SyncOperation.pushClay);
    expect(queued.single.entityId, clay.id);
  });

  test('picking a material that already exists queues nothing', () async {
    final created = await writer.clay('Stoneware');
    await queue.clear();

    final picked = await writer.clay('stoneware');

    expect(picked.id, created.id);
    expect(
      await queue.getAll(),
      isEmpty,
      reason: 'nothing was written, so nothing is owed to the backup',
    );
  });

  test('glazes and tags follow the same rule', () async {
    final glaze = await writer.glaze('Celadon');
    final tag = await writer.tag('Gift');
    expect((await queue.getAll()).map((e) => e.entityId), [glaze.id, tag.id]);

    await queue.clear();
    final sameGlaze = await writer.glaze('celadon');
    final sameTag = await writer.tag('gift');

    expect([sameGlaze.id, sameTag.id], [glaze.id, tag.id]);
    expect(await queue.getAll(), isEmpty);
  });

  test('renaming a clay queues it and every piece it renamed', () async {
    final clay = await writer.clay('Stoneware');
    for (final (id, clayType) in [
      ('p1', 'Stoneware'),
      ('p2', 'Stoneware'),
      ('p3', 'Porcelain'),
    ]) {
      await db.piecesDao.insertPiece(
        PiecesCompanion(
          id: Value(id),
          clayType: Value(clayType),
          createdAt: Value(DateTime(2025)),
          updatedAt: Value(DateTime(2025)),
        ),
      );
    }
    await queue.clear();

    await writer.renameClay(clay.id, 'B-Mix');

    expect((await db.piecesDao.getPieceById('p1'))!.clayType, 'B-Mix');
    expect(
      await queue.getAll(),
      [
        SyncQueueEntry(operation: SyncOperation.pushClay, entityId: clay.id),
        const SyncQueueEntry(
          operation: SyncOperation.pushPiece,
          entityId: 'p1',
        ),
        const SyncQueueEntry(
          operation: SyncOperation.pushPiece,
          entityId: 'p2',
        ),
      ],
      reason: 'a renamed piece carries a new stamp and new pushed content',
    );
    expect(
      [
        for (final entry in await queue.getAll())
          if (entry.operation == SyncOperation.pushPiece) entry.changedFields,
      ],
      [
        ['clayType'],
        ['clayType'],
      ],
      reason: 'a rename must not push the rest of a piece it did not change',
    );
  });

  test('a renamed piece with an edit of its own queued still pushes '
      'whole', () async {
    final clay = await writer.clay('Stoneware');
    for (final id in ['p1', 'p2']) {
      await db.piecesDao.insertPiece(
        PiecesCompanion(
          id: Value(id),
          clayType: const Value('Stoneware'),
          createdAt: Value(DateTime(2025)),
          updatedAt: Value(DateTime(2025)),
        ),
      );
    }
    final trigger = SyncTrigger(queue);
    await trigger.afterPieceWrite('p1');
    await writer.renameClay(clay.id, 'B-Mix');
    await writer.renameClay(clay.id, 'Stoneware');
    await trigger.afterPieceWrite('p2');

    final pieces = {
      for (final entry in await queue.getAll())
        if (entry.operation == SyncOperation.pushPiece)
          entry.entityId: entry.changedFields,
    };
    expect(pieces, {'p1': null, 'p2': null});
  });

  test(
    'deleting a clay queues its tombstone and leaves pieces untouched',
    () async {
      final clay = await writer.clay('Stoneware');
      await db.piecesDao.insertPiece(
        PiecesCompanion(
          id: const Value('p1'),
          clayType: const Value('Stoneware'),
          createdAt: Value(DateTime(2025)),
          updatedAt: Value(DateTime(2025)),
        ),
      );
      await queue.clear();

      await writer.deleteClay(clay.id);

      expect(await db.materialsDao.getAllClays(), isEmpty);
      expect((await db.piecesDao.getPieceById('p1'))!.clayType, 'Stoneware');
      expect(await queue.getAll(), [
        SyncQueueEntry(
          operation: SyncOperation.deleteMaterial,
          entityId: clay.id,
          extraData: 'clays',
        ),
      ]);
    },
  );

  test(
    'renaming a glaze updates denormalized piece text and queues only the glaze',
    () async {
      final glaze = await writer.glaze('Celadon');
      await db.piecesDao.insertPiece(
        PiecesCompanion(
          id: const Value('p1'),
          createdAt: Value(DateTime(2025)),
          updatedAt: Value(DateTime(2025)),
        ),
      );
      await db.materialsDao.setGlazesForPiece('p1', [glaze.id]);
      await queue.clear();

      await writer.renameGlaze(glaze.id, 'Celadon Blue');

      expect((await db.piecesDao.getPieceById('p1'))!.glazes, 'Celadon Blue');
      expect(await queue.getAll(), [
        SyncQueueEntry(operation: SyncOperation.pushGlaze, entityId: glaze.id),
      ]);
    },
  );

  test(
    'deleting a glaze removes local links, clears denormalized text, and queues deletion',
    () async {
      final glaze = await writer.glaze('Celadon');
      await db.piecesDao.insertPiece(
        PiecesCompanion(
          id: const Value('p1'),
          createdAt: Value(DateTime(2025)),
          updatedAt: Value(DateTime(2025)),
        ),
      );
      await db.materialsDao.setGlazesForPiece('p1', [glaze.id]);
      await queue.clear();

      await writer.deleteGlaze(glaze.id);

      expect(await db.materialsDao.getAllGlazes(), isEmpty);
      expect(await db.materialsDao.getGlazesForPiece('p1'), isEmpty);
      expect((await db.piecesDao.getPieceById('p1'))!.glazes, isNull);
      expect(await queue.getAll(), [
        SyncQueueEntry(
          operation: SyncOperation.deleteMaterial,
          entityId: glaze.id,
          extraData: 'glazes',
        ),
      ]);
    },
  );

  test(
    'renaming a tag updates denormalized piece text and queues only the tag',
    () async {
      final tag = await writer.tag('Gift');
      await db.piecesDao.insertPiece(
        PiecesCompanion(
          id: const Value('p1'),
          createdAt: Value(DateTime(2025)),
          updatedAt: Value(DateTime(2025)),
        ),
      );
      await db.materialsDao.setTagsForPiece('p1', [tag.id]);
      await queue.clear();

      await writer.renameTag(tag.id, 'Gifted');

      expect((await db.piecesDao.getPieceById('p1'))!.tags, 'Gifted');
      expect(await queue.getAll(), [
        SyncQueueEntry(operation: SyncOperation.pushTag, entityId: tag.id),
      ]);
    },
  );

  test('updating a tag color persists the color and queues the tag', () async {
    final tag = await writer.tag('Gift');
    await queue.clear();

    await writer.updateTagColor(tag.id, '#FF0000');

    final updated = (await db.materialsDao.getAllTags()).single;
    expect(updated.color, '#FF0000');
    expect(await queue.getAll(), [
      SyncQueueEntry(operation: SyncOperation.pushTag, entityId: tag.id),
    ]);
  });

  test(
    'deleting a tag removes local links, clears denormalized text, and queues deletion',
    () async {
      final tag = await writer.tag('Gift');
      await db.piecesDao.insertPiece(
        PiecesCompanion(
          id: const Value('p1'),
          createdAt: Value(DateTime(2025)),
          updatedAt: Value(DateTime(2025)),
        ),
      );
      await db.materialsDao.setTagsForPiece('p1', [tag.id]);
      await queue.clear();

      await writer.deleteTag(tag.id);

      expect(await db.materialsDao.getAllTags(), isEmpty);
      expect(await db.materialsDao.getTagsForPiece('p1'), isEmpty);
      expect((await db.piecesDao.getPieceById('p1'))!.tags, isNull);
      expect(await queue.getAll(), [
        SyncQueueEntry(
          operation: SyncOperation.deleteMaterial,
          entityId: tag.id,
          extraData: 'tags',
        ),
      ]);
    },
  );
}
