// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'trash_dao.dart';

// ignore_for_file: type=lint
mixin _$TrashDaoMixin on DatabaseAccessor<AppDatabase> {
  $PieceTrashTable get pieceTrash => attachedDatabase.pieceTrash;
  $PhotoTrashTable get photoTrash => attachedDatabase.photoTrash;
  $PiecesTable get pieces => attachedDatabase.pieces;
  $PhotosTable get photos => attachedDatabase.photos;
  TrashDaoManager get managers => TrashDaoManager(this);
}

class TrashDaoManager {
  final _$TrashDaoMixin _db;
  TrashDaoManager(this._db);
  $$PieceTrashTableTableManager get pieceTrash =>
      $$PieceTrashTableTableManager(_db.attachedDatabase, _db.pieceTrash);
  $$PhotoTrashTableTableManager get photoTrash =>
      $$PhotoTrashTableTableManager(_db.attachedDatabase, _db.photoTrash);
  $$PiecesTableTableManager get pieces =>
      $$PiecesTableTableManager(_db.attachedDatabase, _db.pieces);
  $$PhotosTableTableManager get photos =>
      $$PhotosTableTableManager(_db.attachedDatabase, _db.photos);
}
