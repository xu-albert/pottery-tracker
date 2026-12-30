import 'package:drift/drift.dart';

/// Tracks pieces moved to Recently Deleted for the 30-day recovery window.
///
/// Only pieces present here expire after 30 days; active pieces never expire.
class PieceTrash extends Table {
  TextColumn get pieceId => text()();
  DateTimeColumn get trashedAt => dateTime()();
  DateTimeColumn get expiresAt => dateTime()();

  @override
  Set<Column> get primaryKey => {pieceId};
}
