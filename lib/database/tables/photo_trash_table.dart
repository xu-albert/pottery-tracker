import 'package:drift/drift.dart';

/// Tracks photos moved to Recently Deleted for the 30-day recovery window.
///
/// Only photos present here expire after 30 days; active photos never expire.
class PhotoTrash extends Table {
  TextColumn get photoId => text()();
  TextColumn get pieceId => text()();
  DateTimeColumn get trashedAt => dateTime()();
  DateTimeColumn get expiresAt => dateTime()();

  @override
  Set<Column> get primaryKey => {photoId};
}
