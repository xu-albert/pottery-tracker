// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'photo_backup_dao.dart';

// ignore_for_file: type=lint
mixin _$PhotoBackupDaoMixin on DatabaseAccessor<AppDatabase> {
  $PhotoBackupStatesTable get photoBackupStates =>
      attachedDatabase.photoBackupStates;
  PhotoBackupDaoManager get managers => PhotoBackupDaoManager(this);
}

class PhotoBackupDaoManager {
  final _$PhotoBackupDaoMixin _db;
  PhotoBackupDaoManager(this._db);
  $$PhotoBackupStatesTableTableManager get photoBackupStates =>
      $$PhotoBackupStatesTableTableManager(
        _db.attachedDatabase,
        _db.photoBackupStates,
      );
}
