import 'package:drift/drift.dart';
import '../database.dart';
import '../tables/photo_backup_states_table.dart';

part 'photo_backup_dao.g.dart';

/// Valid values for [PhotoBackupState.state].
abstract final class PhotoBackupStatus {
  static const pending = 'pending';
  static const uploading = 'uploading';
  static const backedUp = 'backed_up';
  static const failed = 'failed';
  static const unrecoverable = 'unrecoverable';
}

@DriftAccessor(tables: [PhotoBackupStates])
class PhotoBackupDao extends DatabaseAccessor<AppDatabase>
    with _$PhotoBackupDaoMixin {
  PhotoBackupDao(super.db);

  Future<PhotoBackupState?> getState(String photoId) => (select(
    photoBackupStates,
  )..where((t) => t.photoId.equals(photoId))).getSingleOrNull();

  Future<List<PhotoBackupState>> getAllStates() =>
      select(photoBackupStates).get();

  Stream<List<PhotoBackupState>> watchAllStates() =>
      select(photoBackupStates).watch();

  Stream<PhotoBackupState?> watchStateForPhoto(String photoId) => (select(
    photoBackupStates,
  )..where((t) => t.photoId.equals(photoId))).watchSingleOrNull();

  Future<void> upsertState(PhotoBackupStatesCompanion entry) =>
      into(photoBackupStates).insertOnConflictUpdate(entry);

  Future<void> deleteState(String photoId) =>
      (delete(photoBackupStates)..where((t) => t.photoId.equals(photoId))).go();

  Future<void> deleteStatesForPhotos(List<String> photoIds) {
    if (photoIds.isEmpty) return Future<void>.value();
    return (delete(
      photoBackupStates,
    )..where((t) => t.photoId.isIn(photoIds))).go();
  }

  /// Resets any rows left in `uploading` (e.g. after a crash or app kill)
  /// back to `pending` so launch/resume backfill picks them up immediately.
  Future<int> resetUploadingToPending() =>
      (update(
        photoBackupStates,
      )..where((t) => t.state.equals(PhotoBackupStatus.uploading))).write(
        const PhotoBackupStatesCompanion(
          state: Value(PhotoBackupStatus.pending),
          nextRetryAt: Value(null),
        ),
      );

  /// Returns photo IDs whose backup state is `pending` or `failed` with a
  /// retry window that has elapsed at [now].
  Future<Set<String>> getDueRetryPhotoIds(DateTime now) async {
    final rows = await select(photoBackupStates).get();
    return {
      for (final row in rows)
        if (row.state == PhotoBackupStatus.pending ||
            (row.state == PhotoBackupStatus.failed &&
                (row.nextRetryAt == null || !row.nextRetryAt!.isAfter(now))))
          row.photoId,
    };
  }

  Future<void> clearAll() => delete(photoBackupStates).go();
}
