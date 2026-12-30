import 'package:drift/drift.dart';

/// Persisted cloud (and future local) backup state for a single photo row.
///
/// Kept in its own table rather than columns on `photos` so the schema v10
/// upgrade uses an idempotent `CREATE TABLE IF NOT EXISTS` under Drift's
/// non-transactional `onUpgrade`, and so backup retry bookkeeping never churns
/// photo metadata rows.
class PhotoBackupStates extends Table {
  TextColumn get photoId => text()();
  TextColumn get contentSha256 => text().nullable()();

  /// One of `pending`, `uploading`, `backed_up`, `failed`, or `unrecoverable`.
  TextColumn get state => text().withDefault(const Constant('pending'))();
  IntColumn get attemptCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get nextRetryAt => dateTime().nullable()();
  TextColumn get lastErrorCode => text().nullable()();
  DateTimeColumn get lastVerifiedAt => dateTime().nullable()();
  TextColumn get localBackupState => text().nullable()();
  DateTimeColumn get localBackupVerifiedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {photoId};
}
