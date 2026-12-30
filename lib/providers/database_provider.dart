import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database.dart';
import '../database/daos/photo_backup_dao.dart';
import '../database/daos/pieces_dao.dart';
import '../database/daos/photos_dao.dart';
import '../database/daos/trash_dao.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError('Database must be initialized before runApp');
});

final piecesDaoProvider = Provider<PiecesDao>((ref) {
  return ref.watch(databaseProvider).piecesDao;
});

final photosDaoProvider = Provider<PhotosDao>((ref) {
  return ref.watch(databaseProvider).photosDao;
});

final photoBackupDaoProvider = Provider<PhotoBackupDao>((ref) {
  return ref.watch(databaseProvider).photoBackupDao;
});

final trashDaoProvider = Provider<TrashDao>((ref) {
  return ref.watch(databaseProvider).trashDao;
});
