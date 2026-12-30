// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $PiecesTable extends Pieces with TableInfo<$PiecesTable, Piece> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PiecesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _stageMeta = const VerificationMeta('stage');
  @override
  late final GeneratedColumn<String> stage = GeneratedColumn<String>(
    'stage',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _clayTypeMeta = const VerificationMeta(
    'clayType',
  );
  @override
  late final GeneratedColumn<String> clayType = GeneratedColumn<String>(
    'clay_type',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _glazesMeta = const VerificationMeta('glazes');
  @override
  late final GeneratedColumn<String> glazes = GeneratedColumn<String>(
    'glazes',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _tagsMeta = const VerificationMeta('tags');
  @override
  late final GeneratedColumn<String> tags = GeneratedColumn<String>(
    'tags',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _notesMeta = const VerificationMeta('notes');
  @override
  late final GeneratedColumn<String> notes = GeneratedColumn<String>(
    'notes',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _coverPhotoIdMeta = const VerificationMeta(
    'coverPhotoId',
  );
  @override
  late final GeneratedColumn<String> coverPhotoId = GeneratedColumn<String>(
    'cover_photo_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isArchivedMeta = const VerificationMeta(
    'isArchived',
  );
  @override
  late final GeneratedColumn<bool> isArchived = GeneratedColumn<bool>(
    'is_archived',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_archived" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _displayDateMeta = const VerificationMeta(
    'displayDate',
  );
  @override
  late final GeneratedColumn<DateTime> displayDate = GeneratedColumn<DateTime>(
    'display_date',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    stage,
    clayType,
    glazes,
    tags,
    notes,
    coverPhotoId,
    isArchived,
    displayDate,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'pieces';
  @override
  VerificationContext validateIntegrity(
    Insertable<Piece> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    }
    if (data.containsKey('stage')) {
      context.handle(
        _stageMeta,
        stage.isAcceptableOrUnknown(data['stage']!, _stageMeta),
      );
    }
    if (data.containsKey('clay_type')) {
      context.handle(
        _clayTypeMeta,
        clayType.isAcceptableOrUnknown(data['clay_type']!, _clayTypeMeta),
      );
    }
    if (data.containsKey('glazes')) {
      context.handle(
        _glazesMeta,
        glazes.isAcceptableOrUnknown(data['glazes']!, _glazesMeta),
      );
    }
    if (data.containsKey('tags')) {
      context.handle(
        _tagsMeta,
        tags.isAcceptableOrUnknown(data['tags']!, _tagsMeta),
      );
    }
    if (data.containsKey('notes')) {
      context.handle(
        _notesMeta,
        notes.isAcceptableOrUnknown(data['notes']!, _notesMeta),
      );
    }
    if (data.containsKey('cover_photo_id')) {
      context.handle(
        _coverPhotoIdMeta,
        coverPhotoId.isAcceptableOrUnknown(
          data['cover_photo_id']!,
          _coverPhotoIdMeta,
        ),
      );
    }
    if (data.containsKey('is_archived')) {
      context.handle(
        _isArchivedMeta,
        isArchived.isAcceptableOrUnknown(data['is_archived']!, _isArchivedMeta),
      );
    }
    if (data.containsKey('display_date')) {
      context.handle(
        _displayDateMeta,
        displayDate.isAcceptableOrUnknown(
          data['display_date']!,
          _displayDateMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Piece map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Piece(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      ),
      stage: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}stage'],
      ),
      clayType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}clay_type'],
      ),
      glazes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}glazes'],
      ),
      tags: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tags'],
      ),
      notes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notes'],
      ),
      coverPhotoId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_photo_id'],
      ),
      isArchived: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_archived'],
      )!,
      displayDate: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}display_date'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $PiecesTable createAlias(String alias) {
    return $PiecesTable(attachedDatabase, alias);
  }
}

class Piece extends DataClass implements Insertable<Piece> {
  final String id;
  final String? title;
  final String? stage;
  final String? clayType;
  final String? glazes;
  final String? tags;
  final String? notes;
  final String? coverPhotoId;
  final bool isArchived;
  final DateTime? displayDate;
  final DateTime createdAt;
  final DateTime updatedAt;
  const Piece({
    required this.id,
    this.title,
    this.stage,
    this.clayType,
    this.glazes,
    this.tags,
    this.notes,
    this.coverPhotoId,
    required this.isArchived,
    this.displayDate,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    if (!nullToAbsent || title != null) {
      map['title'] = Variable<String>(title);
    }
    if (!nullToAbsent || stage != null) {
      map['stage'] = Variable<String>(stage);
    }
    if (!nullToAbsent || clayType != null) {
      map['clay_type'] = Variable<String>(clayType);
    }
    if (!nullToAbsent || glazes != null) {
      map['glazes'] = Variable<String>(glazes);
    }
    if (!nullToAbsent || tags != null) {
      map['tags'] = Variable<String>(tags);
    }
    if (!nullToAbsent || notes != null) {
      map['notes'] = Variable<String>(notes);
    }
    if (!nullToAbsent || coverPhotoId != null) {
      map['cover_photo_id'] = Variable<String>(coverPhotoId);
    }
    map['is_archived'] = Variable<bool>(isArchived);
    if (!nullToAbsent || displayDate != null) {
      map['display_date'] = Variable<DateTime>(displayDate);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  PiecesCompanion toCompanion(bool nullToAbsent) {
    return PiecesCompanion(
      id: Value(id),
      title: title == null && nullToAbsent
          ? const Value.absent()
          : Value(title),
      stage: stage == null && nullToAbsent
          ? const Value.absent()
          : Value(stage),
      clayType: clayType == null && nullToAbsent
          ? const Value.absent()
          : Value(clayType),
      glazes: glazes == null && nullToAbsent
          ? const Value.absent()
          : Value(glazes),
      tags: tags == null && nullToAbsent ? const Value.absent() : Value(tags),
      notes: notes == null && nullToAbsent
          ? const Value.absent()
          : Value(notes),
      coverPhotoId: coverPhotoId == null && nullToAbsent
          ? const Value.absent()
          : Value(coverPhotoId),
      isArchived: Value(isArchived),
      displayDate: displayDate == null && nullToAbsent
          ? const Value.absent()
          : Value(displayDate),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory Piece.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Piece(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String?>(json['title']),
      stage: serializer.fromJson<String?>(json['stage']),
      clayType: serializer.fromJson<String?>(json['clayType']),
      glazes: serializer.fromJson<String?>(json['glazes']),
      tags: serializer.fromJson<String?>(json['tags']),
      notes: serializer.fromJson<String?>(json['notes']),
      coverPhotoId: serializer.fromJson<String?>(json['coverPhotoId']),
      isArchived: serializer.fromJson<bool>(json['isArchived']),
      displayDate: serializer.fromJson<DateTime?>(json['displayDate']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String?>(title),
      'stage': serializer.toJson<String?>(stage),
      'clayType': serializer.toJson<String?>(clayType),
      'glazes': serializer.toJson<String?>(glazes),
      'tags': serializer.toJson<String?>(tags),
      'notes': serializer.toJson<String?>(notes),
      'coverPhotoId': serializer.toJson<String?>(coverPhotoId),
      'isArchived': serializer.toJson<bool>(isArchived),
      'displayDate': serializer.toJson<DateTime?>(displayDate),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  Piece copyWith({
    String? id,
    Value<String?> title = const Value.absent(),
    Value<String?> stage = const Value.absent(),
    Value<String?> clayType = const Value.absent(),
    Value<String?> glazes = const Value.absent(),
    Value<String?> tags = const Value.absent(),
    Value<String?> notes = const Value.absent(),
    Value<String?> coverPhotoId = const Value.absent(),
    bool? isArchived,
    Value<DateTime?> displayDate = const Value.absent(),
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => Piece(
    id: id ?? this.id,
    title: title.present ? title.value : this.title,
    stage: stage.present ? stage.value : this.stage,
    clayType: clayType.present ? clayType.value : this.clayType,
    glazes: glazes.present ? glazes.value : this.glazes,
    tags: tags.present ? tags.value : this.tags,
    notes: notes.present ? notes.value : this.notes,
    coverPhotoId: coverPhotoId.present ? coverPhotoId.value : this.coverPhotoId,
    isArchived: isArchived ?? this.isArchived,
    displayDate: displayDate.present ? displayDate.value : this.displayDate,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  Piece copyWithCompanion(PiecesCompanion data) {
    return Piece(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      stage: data.stage.present ? data.stage.value : this.stage,
      clayType: data.clayType.present ? data.clayType.value : this.clayType,
      glazes: data.glazes.present ? data.glazes.value : this.glazes,
      tags: data.tags.present ? data.tags.value : this.tags,
      notes: data.notes.present ? data.notes.value : this.notes,
      coverPhotoId: data.coverPhotoId.present
          ? data.coverPhotoId.value
          : this.coverPhotoId,
      isArchived: data.isArchived.present
          ? data.isArchived.value
          : this.isArchived,
      displayDate: data.displayDate.present
          ? data.displayDate.value
          : this.displayDate,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Piece(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('stage: $stage, ')
          ..write('clayType: $clayType, ')
          ..write('glazes: $glazes, ')
          ..write('tags: $tags, ')
          ..write('notes: $notes, ')
          ..write('coverPhotoId: $coverPhotoId, ')
          ..write('isArchived: $isArchived, ')
          ..write('displayDate: $displayDate, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    stage,
    clayType,
    glazes,
    tags,
    notes,
    coverPhotoId,
    isArchived,
    displayDate,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Piece &&
          other.id == this.id &&
          other.title == this.title &&
          other.stage == this.stage &&
          other.clayType == this.clayType &&
          other.glazes == this.glazes &&
          other.tags == this.tags &&
          other.notes == this.notes &&
          other.coverPhotoId == this.coverPhotoId &&
          other.isArchived == this.isArchived &&
          other.displayDate == this.displayDate &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class PiecesCompanion extends UpdateCompanion<Piece> {
  final Value<String> id;
  final Value<String?> title;
  final Value<String?> stage;
  final Value<String?> clayType;
  final Value<String?> glazes;
  final Value<String?> tags;
  final Value<String?> notes;
  final Value<String?> coverPhotoId;
  final Value<bool> isArchived;
  final Value<DateTime?> displayDate;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const PiecesCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.stage = const Value.absent(),
    this.clayType = const Value.absent(),
    this.glazes = const Value.absent(),
    this.tags = const Value.absent(),
    this.notes = const Value.absent(),
    this.coverPhotoId = const Value.absent(),
    this.isArchived = const Value.absent(),
    this.displayDate = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PiecesCompanion.insert({
    required String id,
    this.title = const Value.absent(),
    this.stage = const Value.absent(),
    this.clayType = const Value.absent(),
    this.glazes = const Value.absent(),
    this.tags = const Value.absent(),
    this.notes = const Value.absent(),
    this.coverPhotoId = const Value.absent(),
    this.isArchived = const Value.absent(),
    this.displayDate = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<Piece> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? stage,
    Expression<String>? clayType,
    Expression<String>? glazes,
    Expression<String>? tags,
    Expression<String>? notes,
    Expression<String>? coverPhotoId,
    Expression<bool>? isArchived,
    Expression<DateTime>? displayDate,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (stage != null) 'stage': stage,
      if (clayType != null) 'clay_type': clayType,
      if (glazes != null) 'glazes': glazes,
      if (tags != null) 'tags': tags,
      if (notes != null) 'notes': notes,
      if (coverPhotoId != null) 'cover_photo_id': coverPhotoId,
      if (isArchived != null) 'is_archived': isArchived,
      if (displayDate != null) 'display_date': displayDate,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PiecesCompanion copyWith({
    Value<String>? id,
    Value<String?>? title,
    Value<String?>? stage,
    Value<String?>? clayType,
    Value<String?>? glazes,
    Value<String?>? tags,
    Value<String?>? notes,
    Value<String?>? coverPhotoId,
    Value<bool>? isArchived,
    Value<DateTime?>? displayDate,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return PiecesCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      stage: stage ?? this.stage,
      clayType: clayType ?? this.clayType,
      glazes: glazes ?? this.glazes,
      tags: tags ?? this.tags,
      notes: notes ?? this.notes,
      coverPhotoId: coverPhotoId ?? this.coverPhotoId,
      isArchived: isArchived ?? this.isArchived,
      displayDate: displayDate ?? this.displayDate,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (stage.present) {
      map['stage'] = Variable<String>(stage.value);
    }
    if (clayType.present) {
      map['clay_type'] = Variable<String>(clayType.value);
    }
    if (glazes.present) {
      map['glazes'] = Variable<String>(glazes.value);
    }
    if (tags.present) {
      map['tags'] = Variable<String>(tags.value);
    }
    if (notes.present) {
      map['notes'] = Variable<String>(notes.value);
    }
    if (coverPhotoId.present) {
      map['cover_photo_id'] = Variable<String>(coverPhotoId.value);
    }
    if (isArchived.present) {
      map['is_archived'] = Variable<bool>(isArchived.value);
    }
    if (displayDate.present) {
      map['display_date'] = Variable<DateTime>(displayDate.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PiecesCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('stage: $stage, ')
          ..write('clayType: $clayType, ')
          ..write('glazes: $glazes, ')
          ..write('tags: $tags, ')
          ..write('notes: $notes, ')
          ..write('coverPhotoId: $coverPhotoId, ')
          ..write('isArchived: $isArchived, ')
          ..write('displayDate: $displayDate, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PhotosTable extends Photos with TableInfo<$PhotosTable, Photo> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PhotosTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pieceIdMeta = const VerificationMeta(
    'pieceId',
  );
  @override
  late final GeneratedColumn<String> pieceId = GeneratedColumn<String>(
    'piece_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES pieces (id)',
    ),
  );
  static const VerificationMeta _localPathMeta = const VerificationMeta(
    'localPath',
  );
  @override
  late final GeneratedColumn<String> localPath = GeneratedColumn<String>(
    'local_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _thumbnailPathMeta = const VerificationMeta(
    'thumbnailPath',
  );
  @override
  late final GeneratedColumn<String> thumbnailPath = GeneratedColumn<String>(
    'thumbnail_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _cloudUrlMeta = const VerificationMeta(
    'cloudUrl',
  );
  @override
  late final GeneratedColumn<String> cloudUrl = GeneratedColumn<String>(
    'cloud_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dateTakenMeta = const VerificationMeta(
    'dateTaken',
  );
  @override
  late final GeneratedColumn<DateTime> dateTaken = GeneratedColumn<DateTime>(
    'date_taken',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    pieceId,
    localPath,
    thumbnailPath,
    cloudUrl,
    dateTaken,
    createdAt,
    sortOrder,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'photos';
  @override
  VerificationContext validateIntegrity(
    Insertable<Photo> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('piece_id')) {
      context.handle(
        _pieceIdMeta,
        pieceId.isAcceptableOrUnknown(data['piece_id']!, _pieceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_pieceIdMeta);
    }
    if (data.containsKey('local_path')) {
      context.handle(
        _localPathMeta,
        localPath.isAcceptableOrUnknown(data['local_path']!, _localPathMeta),
      );
    } else if (isInserting) {
      context.missing(_localPathMeta);
    }
    if (data.containsKey('thumbnail_path')) {
      context.handle(
        _thumbnailPathMeta,
        thumbnailPath.isAcceptableOrUnknown(
          data['thumbnail_path']!,
          _thumbnailPathMeta,
        ),
      );
    }
    if (data.containsKey('cloud_url')) {
      context.handle(
        _cloudUrlMeta,
        cloudUrl.isAcceptableOrUnknown(data['cloud_url']!, _cloudUrlMeta),
      );
    }
    if (data.containsKey('date_taken')) {
      context.handle(
        _dateTakenMeta,
        dateTaken.isAcceptableOrUnknown(data['date_taken']!, _dateTakenMeta),
      );
    } else if (isInserting) {
      context.missing(_dateTakenMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Photo map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Photo(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      pieceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}piece_id'],
      )!,
      localPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_path'],
      )!,
      thumbnailPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}thumbnail_path'],
      ),
      cloudUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cloud_url'],
      ),
      dateTaken: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}date_taken'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
    );
  }

  @override
  $PhotosTable createAlias(String alias) {
    return $PhotosTable(attachedDatabase, alias);
  }
}

class Photo extends DataClass implements Insertable<Photo> {
  final String id;
  final String pieceId;
  final String localPath;
  final String? thumbnailPath;
  final String? cloudUrl;
  final DateTime dateTaken;
  final DateTime createdAt;
  final int sortOrder;
  const Photo({
    required this.id,
    required this.pieceId,
    required this.localPath,
    this.thumbnailPath,
    this.cloudUrl,
    required this.dateTaken,
    required this.createdAt,
    required this.sortOrder,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['piece_id'] = Variable<String>(pieceId);
    map['local_path'] = Variable<String>(localPath);
    if (!nullToAbsent || thumbnailPath != null) {
      map['thumbnail_path'] = Variable<String>(thumbnailPath);
    }
    if (!nullToAbsent || cloudUrl != null) {
      map['cloud_url'] = Variable<String>(cloudUrl);
    }
    map['date_taken'] = Variable<DateTime>(dateTaken);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['sort_order'] = Variable<int>(sortOrder);
    return map;
  }

  PhotosCompanion toCompanion(bool nullToAbsent) {
    return PhotosCompanion(
      id: Value(id),
      pieceId: Value(pieceId),
      localPath: Value(localPath),
      thumbnailPath: thumbnailPath == null && nullToAbsent
          ? const Value.absent()
          : Value(thumbnailPath),
      cloudUrl: cloudUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(cloudUrl),
      dateTaken: Value(dateTaken),
      createdAt: Value(createdAt),
      sortOrder: Value(sortOrder),
    );
  }

  factory Photo.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Photo(
      id: serializer.fromJson<String>(json['id']),
      pieceId: serializer.fromJson<String>(json['pieceId']),
      localPath: serializer.fromJson<String>(json['localPath']),
      thumbnailPath: serializer.fromJson<String?>(json['thumbnailPath']),
      cloudUrl: serializer.fromJson<String?>(json['cloudUrl']),
      dateTaken: serializer.fromJson<DateTime>(json['dateTaken']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'pieceId': serializer.toJson<String>(pieceId),
      'localPath': serializer.toJson<String>(localPath),
      'thumbnailPath': serializer.toJson<String?>(thumbnailPath),
      'cloudUrl': serializer.toJson<String?>(cloudUrl),
      'dateTaken': serializer.toJson<DateTime>(dateTaken),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'sortOrder': serializer.toJson<int>(sortOrder),
    };
  }

  Photo copyWith({
    String? id,
    String? pieceId,
    String? localPath,
    Value<String?> thumbnailPath = const Value.absent(),
    Value<String?> cloudUrl = const Value.absent(),
    DateTime? dateTaken,
    DateTime? createdAt,
    int? sortOrder,
  }) => Photo(
    id: id ?? this.id,
    pieceId: pieceId ?? this.pieceId,
    localPath: localPath ?? this.localPath,
    thumbnailPath: thumbnailPath.present
        ? thumbnailPath.value
        : this.thumbnailPath,
    cloudUrl: cloudUrl.present ? cloudUrl.value : this.cloudUrl,
    dateTaken: dateTaken ?? this.dateTaken,
    createdAt: createdAt ?? this.createdAt,
    sortOrder: sortOrder ?? this.sortOrder,
  );
  Photo copyWithCompanion(PhotosCompanion data) {
    return Photo(
      id: data.id.present ? data.id.value : this.id,
      pieceId: data.pieceId.present ? data.pieceId.value : this.pieceId,
      localPath: data.localPath.present ? data.localPath.value : this.localPath,
      thumbnailPath: data.thumbnailPath.present
          ? data.thumbnailPath.value
          : this.thumbnailPath,
      cloudUrl: data.cloudUrl.present ? data.cloudUrl.value : this.cloudUrl,
      dateTaken: data.dateTaken.present ? data.dateTaken.value : this.dateTaken,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Photo(')
          ..write('id: $id, ')
          ..write('pieceId: $pieceId, ')
          ..write('localPath: $localPath, ')
          ..write('thumbnailPath: $thumbnailPath, ')
          ..write('cloudUrl: $cloudUrl, ')
          ..write('dateTaken: $dateTaken, ')
          ..write('createdAt: $createdAt, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    pieceId,
    localPath,
    thumbnailPath,
    cloudUrl,
    dateTaken,
    createdAt,
    sortOrder,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Photo &&
          other.id == this.id &&
          other.pieceId == this.pieceId &&
          other.localPath == this.localPath &&
          other.thumbnailPath == this.thumbnailPath &&
          other.cloudUrl == this.cloudUrl &&
          other.dateTaken == this.dateTaken &&
          other.createdAt == this.createdAt &&
          other.sortOrder == this.sortOrder);
}

class PhotosCompanion extends UpdateCompanion<Photo> {
  final Value<String> id;
  final Value<String> pieceId;
  final Value<String> localPath;
  final Value<String?> thumbnailPath;
  final Value<String?> cloudUrl;
  final Value<DateTime> dateTaken;
  final Value<DateTime> createdAt;
  final Value<int> sortOrder;
  final Value<int> rowid;
  const PhotosCompanion({
    this.id = const Value.absent(),
    this.pieceId = const Value.absent(),
    this.localPath = const Value.absent(),
    this.thumbnailPath = const Value.absent(),
    this.cloudUrl = const Value.absent(),
    this.dateTaken = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PhotosCompanion.insert({
    required String id,
    required String pieceId,
    required String localPath,
    this.thumbnailPath = const Value.absent(),
    this.cloudUrl = const Value.absent(),
    required DateTime dateTaken,
    required DateTime createdAt,
    this.sortOrder = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       pieceId = Value(pieceId),
       localPath = Value(localPath),
       dateTaken = Value(dateTaken),
       createdAt = Value(createdAt);
  static Insertable<Photo> custom({
    Expression<String>? id,
    Expression<String>? pieceId,
    Expression<String>? localPath,
    Expression<String>? thumbnailPath,
    Expression<String>? cloudUrl,
    Expression<DateTime>? dateTaken,
    Expression<DateTime>? createdAt,
    Expression<int>? sortOrder,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (pieceId != null) 'piece_id': pieceId,
      if (localPath != null) 'local_path': localPath,
      if (thumbnailPath != null) 'thumbnail_path': thumbnailPath,
      if (cloudUrl != null) 'cloud_url': cloudUrl,
      if (dateTaken != null) 'date_taken': dateTaken,
      if (createdAt != null) 'created_at': createdAt,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PhotosCompanion copyWith({
    Value<String>? id,
    Value<String>? pieceId,
    Value<String>? localPath,
    Value<String?>? thumbnailPath,
    Value<String?>? cloudUrl,
    Value<DateTime>? dateTaken,
    Value<DateTime>? createdAt,
    Value<int>? sortOrder,
    Value<int>? rowid,
  }) {
    return PhotosCompanion(
      id: id ?? this.id,
      pieceId: pieceId ?? this.pieceId,
      localPath: localPath ?? this.localPath,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      cloudUrl: cloudUrl ?? this.cloudUrl,
      dateTaken: dateTaken ?? this.dateTaken,
      createdAt: createdAt ?? this.createdAt,
      sortOrder: sortOrder ?? this.sortOrder,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (pieceId.present) {
      map['piece_id'] = Variable<String>(pieceId.value);
    }
    if (localPath.present) {
      map['local_path'] = Variable<String>(localPath.value);
    }
    if (thumbnailPath.present) {
      map['thumbnail_path'] = Variable<String>(thumbnailPath.value);
    }
    if (cloudUrl.present) {
      map['cloud_url'] = Variable<String>(cloudUrl.value);
    }
    if (dateTaken.present) {
      map['date_taken'] = Variable<DateTime>(dateTaken.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PhotosCompanion(')
          ..write('id: $id, ')
          ..write('pieceId: $pieceId, ')
          ..write('localPath: $localPath, ')
          ..write('thumbnailPath: $thumbnailPath, ')
          ..write('cloudUrl: $cloudUrl, ')
          ..write('dateTaken: $dateTaken, ')
          ..write('createdAt: $createdAt, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ClayOptionsTable extends ClayOptions
    with TableInfo<$ClayOptionsTable, ClayOption> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ClayOptionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, sortOrder, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'clay_options';
  @override
  VerificationContext validateIntegrity(
    Insertable<ClayOption> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ClayOption map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ClayOption(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $ClayOptionsTable createAlias(String alias) {
    return $ClayOptionsTable(attachedDatabase, alias);
  }
}

class ClayOption extends DataClass implements Insertable<ClayOption> {
  final String id;
  final String name;
  final int sortOrder;
  final DateTime createdAt;
  const ClayOption({
    required this.id,
    required this.name,
    required this.sortOrder,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['sort_order'] = Variable<int>(sortOrder);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  ClayOptionsCompanion toCompanion(bool nullToAbsent) {
    return ClayOptionsCompanion(
      id: Value(id),
      name: Value(name),
      sortOrder: Value(sortOrder),
      createdAt: Value(createdAt),
    );
  }

  factory ClayOption.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ClayOption(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  ClayOption copyWith({
    String? id,
    String? name,
    int? sortOrder,
    DateTime? createdAt,
  }) => ClayOption(
    id: id ?? this.id,
    name: name ?? this.name,
    sortOrder: sortOrder ?? this.sortOrder,
    createdAt: createdAt ?? this.createdAt,
  );
  ClayOption copyWithCompanion(ClayOptionsCompanion data) {
    return ClayOption(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ClayOption(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, sortOrder, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ClayOption &&
          other.id == this.id &&
          other.name == this.name &&
          other.sortOrder == this.sortOrder &&
          other.createdAt == this.createdAt);
}

class ClayOptionsCompanion extends UpdateCompanion<ClayOption> {
  final Value<String> id;
  final Value<String> name;
  final Value<int> sortOrder;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const ClayOptionsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ClayOptionsCompanion.insert({
    required String id,
    required String name,
    this.sortOrder = const Value.absent(),
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       createdAt = Value(createdAt);
  static Insertable<ClayOption> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<int>? sortOrder,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ClayOptionsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<int>? sortOrder,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return ClayOptionsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ClayOptionsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $GlazeOptionsTable extends GlazeOptions
    with TableInfo<$GlazeOptionsTable, GlazeOption> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $GlazeOptionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, sortOrder, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'glaze_options';
  @override
  VerificationContext validateIntegrity(
    Insertable<GlazeOption> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  GlazeOption map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return GlazeOption(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $GlazeOptionsTable createAlias(String alias) {
    return $GlazeOptionsTable(attachedDatabase, alias);
  }
}

class GlazeOption extends DataClass implements Insertable<GlazeOption> {
  final String id;
  final String name;
  final int sortOrder;
  final DateTime createdAt;
  const GlazeOption({
    required this.id,
    required this.name,
    required this.sortOrder,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['sort_order'] = Variable<int>(sortOrder);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  GlazeOptionsCompanion toCompanion(bool nullToAbsent) {
    return GlazeOptionsCompanion(
      id: Value(id),
      name: Value(name),
      sortOrder: Value(sortOrder),
      createdAt: Value(createdAt),
    );
  }

  factory GlazeOption.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return GlazeOption(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  GlazeOption copyWith({
    String? id,
    String? name,
    int? sortOrder,
    DateTime? createdAt,
  }) => GlazeOption(
    id: id ?? this.id,
    name: name ?? this.name,
    sortOrder: sortOrder ?? this.sortOrder,
    createdAt: createdAt ?? this.createdAt,
  );
  GlazeOption copyWithCompanion(GlazeOptionsCompanion data) {
    return GlazeOption(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('GlazeOption(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, sortOrder, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GlazeOption &&
          other.id == this.id &&
          other.name == this.name &&
          other.sortOrder == this.sortOrder &&
          other.createdAt == this.createdAt);
}

class GlazeOptionsCompanion extends UpdateCompanion<GlazeOption> {
  final Value<String> id;
  final Value<String> name;
  final Value<int> sortOrder;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const GlazeOptionsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  GlazeOptionsCompanion.insert({
    required String id,
    required String name,
    this.sortOrder = const Value.absent(),
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       createdAt = Value(createdAt);
  static Insertable<GlazeOption> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<int>? sortOrder,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  GlazeOptionsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<int>? sortOrder,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return GlazeOptionsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('GlazeOptionsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PieceGlazesTable extends PieceGlazes
    with TableInfo<$PieceGlazesTable, PieceGlaze> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PieceGlazesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pieceIdMeta = const VerificationMeta(
    'pieceId',
  );
  @override
  late final GeneratedColumn<String> pieceId = GeneratedColumn<String>(
    'piece_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _glazeOptionIdMeta = const VerificationMeta(
    'glazeOptionId',
  );
  @override
  late final GeneratedColumn<String> glazeOptionId = GeneratedColumn<String>(
    'glaze_option_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [id, pieceId, glazeOptionId, sortOrder];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'piece_glazes';
  @override
  VerificationContext validateIntegrity(
    Insertable<PieceGlaze> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('piece_id')) {
      context.handle(
        _pieceIdMeta,
        pieceId.isAcceptableOrUnknown(data['piece_id']!, _pieceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_pieceIdMeta);
    }
    if (data.containsKey('glaze_option_id')) {
      context.handle(
        _glazeOptionIdMeta,
        glazeOptionId.isAcceptableOrUnknown(
          data['glaze_option_id']!,
          _glazeOptionIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_glazeOptionIdMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PieceGlaze map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PieceGlaze(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      pieceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}piece_id'],
      )!,
      glazeOptionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}glaze_option_id'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
    );
  }

  @override
  $PieceGlazesTable createAlias(String alias) {
    return $PieceGlazesTable(attachedDatabase, alias);
  }
}

class PieceGlaze extends DataClass implements Insertable<PieceGlaze> {
  final String id;
  final String pieceId;
  final String glazeOptionId;
  final int sortOrder;
  const PieceGlaze({
    required this.id,
    required this.pieceId,
    required this.glazeOptionId,
    required this.sortOrder,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['piece_id'] = Variable<String>(pieceId);
    map['glaze_option_id'] = Variable<String>(glazeOptionId);
    map['sort_order'] = Variable<int>(sortOrder);
    return map;
  }

  PieceGlazesCompanion toCompanion(bool nullToAbsent) {
    return PieceGlazesCompanion(
      id: Value(id),
      pieceId: Value(pieceId),
      glazeOptionId: Value(glazeOptionId),
      sortOrder: Value(sortOrder),
    );
  }

  factory PieceGlaze.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PieceGlaze(
      id: serializer.fromJson<String>(json['id']),
      pieceId: serializer.fromJson<String>(json['pieceId']),
      glazeOptionId: serializer.fromJson<String>(json['glazeOptionId']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'pieceId': serializer.toJson<String>(pieceId),
      'glazeOptionId': serializer.toJson<String>(glazeOptionId),
      'sortOrder': serializer.toJson<int>(sortOrder),
    };
  }

  PieceGlaze copyWith({
    String? id,
    String? pieceId,
    String? glazeOptionId,
    int? sortOrder,
  }) => PieceGlaze(
    id: id ?? this.id,
    pieceId: pieceId ?? this.pieceId,
    glazeOptionId: glazeOptionId ?? this.glazeOptionId,
    sortOrder: sortOrder ?? this.sortOrder,
  );
  PieceGlaze copyWithCompanion(PieceGlazesCompanion data) {
    return PieceGlaze(
      id: data.id.present ? data.id.value : this.id,
      pieceId: data.pieceId.present ? data.pieceId.value : this.pieceId,
      glazeOptionId: data.glazeOptionId.present
          ? data.glazeOptionId.value
          : this.glazeOptionId,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PieceGlaze(')
          ..write('id: $id, ')
          ..write('pieceId: $pieceId, ')
          ..write('glazeOptionId: $glazeOptionId, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, pieceId, glazeOptionId, sortOrder);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PieceGlaze &&
          other.id == this.id &&
          other.pieceId == this.pieceId &&
          other.glazeOptionId == this.glazeOptionId &&
          other.sortOrder == this.sortOrder);
}

class PieceGlazesCompanion extends UpdateCompanion<PieceGlaze> {
  final Value<String> id;
  final Value<String> pieceId;
  final Value<String> glazeOptionId;
  final Value<int> sortOrder;
  final Value<int> rowid;
  const PieceGlazesCompanion({
    this.id = const Value.absent(),
    this.pieceId = const Value.absent(),
    this.glazeOptionId = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PieceGlazesCompanion.insert({
    required String id,
    required String pieceId,
    required String glazeOptionId,
    this.sortOrder = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       pieceId = Value(pieceId),
       glazeOptionId = Value(glazeOptionId);
  static Insertable<PieceGlaze> custom({
    Expression<String>? id,
    Expression<String>? pieceId,
    Expression<String>? glazeOptionId,
    Expression<int>? sortOrder,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (pieceId != null) 'piece_id': pieceId,
      if (glazeOptionId != null) 'glaze_option_id': glazeOptionId,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PieceGlazesCompanion copyWith({
    Value<String>? id,
    Value<String>? pieceId,
    Value<String>? glazeOptionId,
    Value<int>? sortOrder,
    Value<int>? rowid,
  }) {
    return PieceGlazesCompanion(
      id: id ?? this.id,
      pieceId: pieceId ?? this.pieceId,
      glazeOptionId: glazeOptionId ?? this.glazeOptionId,
      sortOrder: sortOrder ?? this.sortOrder,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (pieceId.present) {
      map['piece_id'] = Variable<String>(pieceId.value);
    }
    if (glazeOptionId.present) {
      map['glaze_option_id'] = Variable<String>(glazeOptionId.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PieceGlazesCompanion(')
          ..write('id: $id, ')
          ..write('pieceId: $pieceId, ')
          ..write('glazeOptionId: $glazeOptionId, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TagOptionsTable extends TagOptions
    with TableInfo<$TagOptionsTable, TagOption> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TagOptionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _colorMeta = const VerificationMeta('color');
  @override
  late final GeneratedColumn<String> color = GeneratedColumn<String>(
    'color',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, color, sortOrder, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tag_options';
  @override
  VerificationContext validateIntegrity(
    Insertable<TagOption> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('color')) {
      context.handle(
        _colorMeta,
        color.isAcceptableOrUnknown(data['color']!, _colorMeta),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TagOption map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TagOption(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      color: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color'],
      ),
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $TagOptionsTable createAlias(String alias) {
    return $TagOptionsTable(attachedDatabase, alias);
  }
}

class TagOption extends DataClass implements Insertable<TagOption> {
  final String id;
  final String name;
  final String? color;
  final int sortOrder;
  final DateTime createdAt;
  const TagOption({
    required this.id,
    required this.name,
    this.color,
    required this.sortOrder,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || color != null) {
      map['color'] = Variable<String>(color);
    }
    map['sort_order'] = Variable<int>(sortOrder);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  TagOptionsCompanion toCompanion(bool nullToAbsent) {
    return TagOptionsCompanion(
      id: Value(id),
      name: Value(name),
      color: color == null && nullToAbsent
          ? const Value.absent()
          : Value(color),
      sortOrder: Value(sortOrder),
      createdAt: Value(createdAt),
    );
  }

  factory TagOption.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TagOption(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      color: serializer.fromJson<String?>(json['color']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'color': serializer.toJson<String?>(color),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  TagOption copyWith({
    String? id,
    String? name,
    Value<String?> color = const Value.absent(),
    int? sortOrder,
    DateTime? createdAt,
  }) => TagOption(
    id: id ?? this.id,
    name: name ?? this.name,
    color: color.present ? color.value : this.color,
    sortOrder: sortOrder ?? this.sortOrder,
    createdAt: createdAt ?? this.createdAt,
  );
  TagOption copyWithCompanion(TagOptionsCompanion data) {
    return TagOption(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      color: data.color.present ? data.color.value : this.color,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TagOption(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('color: $color, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, color, sortOrder, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TagOption &&
          other.id == this.id &&
          other.name == this.name &&
          other.color == this.color &&
          other.sortOrder == this.sortOrder &&
          other.createdAt == this.createdAt);
}

class TagOptionsCompanion extends UpdateCompanion<TagOption> {
  final Value<String> id;
  final Value<String> name;
  final Value<String?> color;
  final Value<int> sortOrder;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const TagOptionsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.color = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TagOptionsCompanion.insert({
    required String id,
    required String name,
    this.color = const Value.absent(),
    this.sortOrder = const Value.absent(),
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       createdAt = Value(createdAt);
  static Insertable<TagOption> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? color,
    Expression<int>? sortOrder,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (color != null) 'color': color,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TagOptionsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String?>? color,
    Value<int>? sortOrder,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return TagOptionsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      color: color ?? this.color,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (color.present) {
      map['color'] = Variable<String>(color.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TagOptionsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('color: $color, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PieceTagsTable extends PieceTags
    with TableInfo<$PieceTagsTable, PieceTag> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PieceTagsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pieceIdMeta = const VerificationMeta(
    'pieceId',
  );
  @override
  late final GeneratedColumn<String> pieceId = GeneratedColumn<String>(
    'piece_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tagOptionIdMeta = const VerificationMeta(
    'tagOptionId',
  );
  @override
  late final GeneratedColumn<String> tagOptionId = GeneratedColumn<String>(
    'tag_option_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, pieceId, tagOptionId];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'piece_tags';
  @override
  VerificationContext validateIntegrity(
    Insertable<PieceTag> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('piece_id')) {
      context.handle(
        _pieceIdMeta,
        pieceId.isAcceptableOrUnknown(data['piece_id']!, _pieceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_pieceIdMeta);
    }
    if (data.containsKey('tag_option_id')) {
      context.handle(
        _tagOptionIdMeta,
        tagOptionId.isAcceptableOrUnknown(
          data['tag_option_id']!,
          _tagOptionIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_tagOptionIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PieceTag map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PieceTag(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      pieceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}piece_id'],
      )!,
      tagOptionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tag_option_id'],
      )!,
    );
  }

  @override
  $PieceTagsTable createAlias(String alias) {
    return $PieceTagsTable(attachedDatabase, alias);
  }
}

class PieceTag extends DataClass implements Insertable<PieceTag> {
  final String id;
  final String pieceId;
  final String tagOptionId;
  const PieceTag({
    required this.id,
    required this.pieceId,
    required this.tagOptionId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['piece_id'] = Variable<String>(pieceId);
    map['tag_option_id'] = Variable<String>(tagOptionId);
    return map;
  }

  PieceTagsCompanion toCompanion(bool nullToAbsent) {
    return PieceTagsCompanion(
      id: Value(id),
      pieceId: Value(pieceId),
      tagOptionId: Value(tagOptionId),
    );
  }

  factory PieceTag.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PieceTag(
      id: serializer.fromJson<String>(json['id']),
      pieceId: serializer.fromJson<String>(json['pieceId']),
      tagOptionId: serializer.fromJson<String>(json['tagOptionId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'pieceId': serializer.toJson<String>(pieceId),
      'tagOptionId': serializer.toJson<String>(tagOptionId),
    };
  }

  PieceTag copyWith({String? id, String? pieceId, String? tagOptionId}) =>
      PieceTag(
        id: id ?? this.id,
        pieceId: pieceId ?? this.pieceId,
        tagOptionId: tagOptionId ?? this.tagOptionId,
      );
  PieceTag copyWithCompanion(PieceTagsCompanion data) {
    return PieceTag(
      id: data.id.present ? data.id.value : this.id,
      pieceId: data.pieceId.present ? data.pieceId.value : this.pieceId,
      tagOptionId: data.tagOptionId.present
          ? data.tagOptionId.value
          : this.tagOptionId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PieceTag(')
          ..write('id: $id, ')
          ..write('pieceId: $pieceId, ')
          ..write('tagOptionId: $tagOptionId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, pieceId, tagOptionId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PieceTag &&
          other.id == this.id &&
          other.pieceId == this.pieceId &&
          other.tagOptionId == this.tagOptionId);
}

class PieceTagsCompanion extends UpdateCompanion<PieceTag> {
  final Value<String> id;
  final Value<String> pieceId;
  final Value<String> tagOptionId;
  final Value<int> rowid;
  const PieceTagsCompanion({
    this.id = const Value.absent(),
    this.pieceId = const Value.absent(),
    this.tagOptionId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PieceTagsCompanion.insert({
    required String id,
    required String pieceId,
    required String tagOptionId,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       pieceId = Value(pieceId),
       tagOptionId = Value(tagOptionId);
  static Insertable<PieceTag> custom({
    Expression<String>? id,
    Expression<String>? pieceId,
    Expression<String>? tagOptionId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (pieceId != null) 'piece_id': pieceId,
      if (tagOptionId != null) 'tag_option_id': tagOptionId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PieceTagsCompanion copyWith({
    Value<String>? id,
    Value<String>? pieceId,
    Value<String>? tagOptionId,
    Value<int>? rowid,
  }) {
    return PieceTagsCompanion(
      id: id ?? this.id,
      pieceId: pieceId ?? this.pieceId,
      tagOptionId: tagOptionId ?? this.tagOptionId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (pieceId.present) {
      map['piece_id'] = Variable<String>(pieceId.value);
    }
    if (tagOptionId.present) {
      map['tag_option_id'] = Variable<String>(tagOptionId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PieceTagsCompanion(')
          ..write('id: $id, ')
          ..write('pieceId: $pieceId, ')
          ..write('tagOptionId: $tagOptionId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DeletedJunctionsTable extends DeletedJunctions
    with TableInfo<$DeletedJunctionsTable, DeletedJunction> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DeletedJunctionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _junctionTypeMeta = const VerificationMeta(
    'junctionType',
  );
  @override
  late final GeneratedColumn<String> junctionType = GeneratedColumn<String>(
    'junction_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pieceIdMeta = const VerificationMeta(
    'pieceId',
  );
  @override
  late final GeneratedColumn<String> pieceId = GeneratedColumn<String>(
    'piece_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _optionIdMeta = const VerificationMeta(
    'optionId',
  );
  @override
  late final GeneratedColumn<String> optionId = GeneratedColumn<String>(
    'option_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<DateTime> deletedAt = GeneratedColumn<DateTime>(
    'deleted_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    junctionType,
    pieceId,
    optionId,
    deletedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'deleted_junctions';
  @override
  VerificationContext validateIntegrity(
    Insertable<DeletedJunction> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('junction_type')) {
      context.handle(
        _junctionTypeMeta,
        junctionType.isAcceptableOrUnknown(
          data['junction_type']!,
          _junctionTypeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_junctionTypeMeta);
    }
    if (data.containsKey('piece_id')) {
      context.handle(
        _pieceIdMeta,
        pieceId.isAcceptableOrUnknown(data['piece_id']!, _pieceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_pieceIdMeta);
    }
    if (data.containsKey('option_id')) {
      context.handle(
        _optionIdMeta,
        optionId.isAcceptableOrUnknown(data['option_id']!, _optionIdMeta),
      );
    } else if (isInserting) {
      context.missing(_optionIdMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_deletedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DeletedJunction map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DeletedJunction(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      junctionType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}junction_type'],
      )!,
      pieceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}piece_id'],
      )!,
      optionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}option_id'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}deleted_at'],
      )!,
    );
  }

  @override
  $DeletedJunctionsTable createAlias(String alias) {
    return $DeletedJunctionsTable(attachedDatabase, alias);
  }
}

class DeletedJunction extends DataClass implements Insertable<DeletedJunction> {
  final String id;
  final String junctionType;
  final String pieceId;
  final String optionId;
  final DateTime deletedAt;
  const DeletedJunction({
    required this.id,
    required this.junctionType,
    required this.pieceId,
    required this.optionId,
    required this.deletedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['junction_type'] = Variable<String>(junctionType);
    map['piece_id'] = Variable<String>(pieceId);
    map['option_id'] = Variable<String>(optionId);
    map['deleted_at'] = Variable<DateTime>(deletedAt);
    return map;
  }

  DeletedJunctionsCompanion toCompanion(bool nullToAbsent) {
    return DeletedJunctionsCompanion(
      id: Value(id),
      junctionType: Value(junctionType),
      pieceId: Value(pieceId),
      optionId: Value(optionId),
      deletedAt: Value(deletedAt),
    );
  }

  factory DeletedJunction.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DeletedJunction(
      id: serializer.fromJson<String>(json['id']),
      junctionType: serializer.fromJson<String>(json['junctionType']),
      pieceId: serializer.fromJson<String>(json['pieceId']),
      optionId: serializer.fromJson<String>(json['optionId']),
      deletedAt: serializer.fromJson<DateTime>(json['deletedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'junctionType': serializer.toJson<String>(junctionType),
      'pieceId': serializer.toJson<String>(pieceId),
      'optionId': serializer.toJson<String>(optionId),
      'deletedAt': serializer.toJson<DateTime>(deletedAt),
    };
  }

  DeletedJunction copyWith({
    String? id,
    String? junctionType,
    String? pieceId,
    String? optionId,
    DateTime? deletedAt,
  }) => DeletedJunction(
    id: id ?? this.id,
    junctionType: junctionType ?? this.junctionType,
    pieceId: pieceId ?? this.pieceId,
    optionId: optionId ?? this.optionId,
    deletedAt: deletedAt ?? this.deletedAt,
  );
  DeletedJunction copyWithCompanion(DeletedJunctionsCompanion data) {
    return DeletedJunction(
      id: data.id.present ? data.id.value : this.id,
      junctionType: data.junctionType.present
          ? data.junctionType.value
          : this.junctionType,
      pieceId: data.pieceId.present ? data.pieceId.value : this.pieceId,
      optionId: data.optionId.present ? data.optionId.value : this.optionId,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DeletedJunction(')
          ..write('id: $id, ')
          ..write('junctionType: $junctionType, ')
          ..write('pieceId: $pieceId, ')
          ..write('optionId: $optionId, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, junctionType, pieceId, optionId, deletedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DeletedJunction &&
          other.id == this.id &&
          other.junctionType == this.junctionType &&
          other.pieceId == this.pieceId &&
          other.optionId == this.optionId &&
          other.deletedAt == this.deletedAt);
}

class DeletedJunctionsCompanion extends UpdateCompanion<DeletedJunction> {
  final Value<String> id;
  final Value<String> junctionType;
  final Value<String> pieceId;
  final Value<String> optionId;
  final Value<DateTime> deletedAt;
  final Value<int> rowid;
  const DeletedJunctionsCompanion({
    this.id = const Value.absent(),
    this.junctionType = const Value.absent(),
    this.pieceId = const Value.absent(),
    this.optionId = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DeletedJunctionsCompanion.insert({
    required String id,
    required String junctionType,
    required String pieceId,
    required String optionId,
    required DateTime deletedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       junctionType = Value(junctionType),
       pieceId = Value(pieceId),
       optionId = Value(optionId),
       deletedAt = Value(deletedAt);
  static Insertable<DeletedJunction> custom({
    Expression<String>? id,
    Expression<String>? junctionType,
    Expression<String>? pieceId,
    Expression<String>? optionId,
    Expression<DateTime>? deletedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (junctionType != null) 'junction_type': junctionType,
      if (pieceId != null) 'piece_id': pieceId,
      if (optionId != null) 'option_id': optionId,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DeletedJunctionsCompanion copyWith({
    Value<String>? id,
    Value<String>? junctionType,
    Value<String>? pieceId,
    Value<String>? optionId,
    Value<DateTime>? deletedAt,
    Value<int>? rowid,
  }) {
    return DeletedJunctionsCompanion(
      id: id ?? this.id,
      junctionType: junctionType ?? this.junctionType,
      pieceId: pieceId ?? this.pieceId,
      optionId: optionId ?? this.optionId,
      deletedAt: deletedAt ?? this.deletedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (junctionType.present) {
      map['junction_type'] = Variable<String>(junctionType.value);
    }
    if (pieceId.present) {
      map['piece_id'] = Variable<String>(pieceId.value);
    }
    if (optionId.present) {
      map['option_id'] = Variable<String>(optionId.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<DateTime>(deletedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DeletedJunctionsCompanion(')
          ..write('id: $id, ')
          ..write('junctionType: $junctionType, ')
          ..write('pieceId: $pieceId, ')
          ..write('optionId: $optionId, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PhotoBackupStatesTable extends PhotoBackupStates
    with TableInfo<$PhotoBackupStatesTable, PhotoBackupState> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PhotoBackupStatesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _photoIdMeta = const VerificationMeta(
    'photoId',
  );
  @override
  late final GeneratedColumn<String> photoId = GeneratedColumn<String>(
    'photo_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentSha256Meta = const VerificationMeta(
    'contentSha256',
  );
  @override
  late final GeneratedColumn<String> contentSha256 = GeneratedColumn<String>(
    'content_sha256',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _stateMeta = const VerificationMeta('state');
  @override
  late final GeneratedColumn<String> state = GeneratedColumn<String>(
    'state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('pending'),
  );
  static const VerificationMeta _attemptCountMeta = const VerificationMeta(
    'attemptCount',
  );
  @override
  late final GeneratedColumn<int> attemptCount = GeneratedColumn<int>(
    'attempt_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _nextRetryAtMeta = const VerificationMeta(
    'nextRetryAt',
  );
  @override
  late final GeneratedColumn<DateTime> nextRetryAt = GeneratedColumn<DateTime>(
    'next_retry_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastErrorCodeMeta = const VerificationMeta(
    'lastErrorCode',
  );
  @override
  late final GeneratedColumn<String> lastErrorCode = GeneratedColumn<String>(
    'last_error_code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastVerifiedAtMeta = const VerificationMeta(
    'lastVerifiedAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastVerifiedAt =
      GeneratedColumn<DateTime>(
        'last_verified_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _localBackupStateMeta = const VerificationMeta(
    'localBackupState',
  );
  @override
  late final GeneratedColumn<String> localBackupState = GeneratedColumn<String>(
    'local_backup_state',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _localBackupVerifiedAtMeta =
      const VerificationMeta('localBackupVerifiedAt');
  @override
  late final GeneratedColumn<DateTime> localBackupVerifiedAt =
      GeneratedColumn<DateTime>(
        'local_backup_verified_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  @override
  List<GeneratedColumn> get $columns => [
    photoId,
    contentSha256,
    state,
    attemptCount,
    nextRetryAt,
    lastErrorCode,
    lastVerifiedAt,
    localBackupState,
    localBackupVerifiedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'photo_backup_states';
  @override
  VerificationContext validateIntegrity(
    Insertable<PhotoBackupState> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('photo_id')) {
      context.handle(
        _photoIdMeta,
        photoId.isAcceptableOrUnknown(data['photo_id']!, _photoIdMeta),
      );
    } else if (isInserting) {
      context.missing(_photoIdMeta);
    }
    if (data.containsKey('content_sha256')) {
      context.handle(
        _contentSha256Meta,
        contentSha256.isAcceptableOrUnknown(
          data['content_sha256']!,
          _contentSha256Meta,
        ),
      );
    }
    if (data.containsKey('state')) {
      context.handle(
        _stateMeta,
        state.isAcceptableOrUnknown(data['state']!, _stateMeta),
      );
    }
    if (data.containsKey('attempt_count')) {
      context.handle(
        _attemptCountMeta,
        attemptCount.isAcceptableOrUnknown(
          data['attempt_count']!,
          _attemptCountMeta,
        ),
      );
    }
    if (data.containsKey('next_retry_at')) {
      context.handle(
        _nextRetryAtMeta,
        nextRetryAt.isAcceptableOrUnknown(
          data['next_retry_at']!,
          _nextRetryAtMeta,
        ),
      );
    }
    if (data.containsKey('last_error_code')) {
      context.handle(
        _lastErrorCodeMeta,
        lastErrorCode.isAcceptableOrUnknown(
          data['last_error_code']!,
          _lastErrorCodeMeta,
        ),
      );
    }
    if (data.containsKey('last_verified_at')) {
      context.handle(
        _lastVerifiedAtMeta,
        lastVerifiedAt.isAcceptableOrUnknown(
          data['last_verified_at']!,
          _lastVerifiedAtMeta,
        ),
      );
    }
    if (data.containsKey('local_backup_state')) {
      context.handle(
        _localBackupStateMeta,
        localBackupState.isAcceptableOrUnknown(
          data['local_backup_state']!,
          _localBackupStateMeta,
        ),
      );
    }
    if (data.containsKey('local_backup_verified_at')) {
      context.handle(
        _localBackupVerifiedAtMeta,
        localBackupVerifiedAt.isAcceptableOrUnknown(
          data['local_backup_verified_at']!,
          _localBackupVerifiedAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {photoId};
  @override
  PhotoBackupState map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PhotoBackupState(
      photoId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}photo_id'],
      )!,
      contentSha256: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content_sha256'],
      ),
      state: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}state'],
      )!,
      attemptCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}attempt_count'],
      )!,
      nextRetryAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}next_retry_at'],
      ),
      lastErrorCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_error_code'],
      ),
      lastVerifiedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_verified_at'],
      ),
      localBackupState: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_backup_state'],
      ),
      localBackupVerifiedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}local_backup_verified_at'],
      ),
    );
  }

  @override
  $PhotoBackupStatesTable createAlias(String alias) {
    return $PhotoBackupStatesTable(attachedDatabase, alias);
  }
}

class PhotoBackupState extends DataClass
    implements Insertable<PhotoBackupState> {
  final String photoId;
  final String? contentSha256;

  /// One of `pending`, `uploading`, `backed_up`, `failed`, or `unrecoverable`.
  final String state;
  final int attemptCount;
  final DateTime? nextRetryAt;
  final String? lastErrorCode;
  final DateTime? lastVerifiedAt;
  final String? localBackupState;
  final DateTime? localBackupVerifiedAt;
  const PhotoBackupState({
    required this.photoId,
    this.contentSha256,
    required this.state,
    required this.attemptCount,
    this.nextRetryAt,
    this.lastErrorCode,
    this.lastVerifiedAt,
    this.localBackupState,
    this.localBackupVerifiedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['photo_id'] = Variable<String>(photoId);
    if (!nullToAbsent || contentSha256 != null) {
      map['content_sha256'] = Variable<String>(contentSha256);
    }
    map['state'] = Variable<String>(state);
    map['attempt_count'] = Variable<int>(attemptCount);
    if (!nullToAbsent || nextRetryAt != null) {
      map['next_retry_at'] = Variable<DateTime>(nextRetryAt);
    }
    if (!nullToAbsent || lastErrorCode != null) {
      map['last_error_code'] = Variable<String>(lastErrorCode);
    }
    if (!nullToAbsent || lastVerifiedAt != null) {
      map['last_verified_at'] = Variable<DateTime>(lastVerifiedAt);
    }
    if (!nullToAbsent || localBackupState != null) {
      map['local_backup_state'] = Variable<String>(localBackupState);
    }
    if (!nullToAbsent || localBackupVerifiedAt != null) {
      map['local_backup_verified_at'] = Variable<DateTime>(
        localBackupVerifiedAt,
      );
    }
    return map;
  }

  PhotoBackupStatesCompanion toCompanion(bool nullToAbsent) {
    return PhotoBackupStatesCompanion(
      photoId: Value(photoId),
      contentSha256: contentSha256 == null && nullToAbsent
          ? const Value.absent()
          : Value(contentSha256),
      state: Value(state),
      attemptCount: Value(attemptCount),
      nextRetryAt: nextRetryAt == null && nullToAbsent
          ? const Value.absent()
          : Value(nextRetryAt),
      lastErrorCode: lastErrorCode == null && nullToAbsent
          ? const Value.absent()
          : Value(lastErrorCode),
      lastVerifiedAt: lastVerifiedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastVerifiedAt),
      localBackupState: localBackupState == null && nullToAbsent
          ? const Value.absent()
          : Value(localBackupState),
      localBackupVerifiedAt: localBackupVerifiedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(localBackupVerifiedAt),
    );
  }

  factory PhotoBackupState.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PhotoBackupState(
      photoId: serializer.fromJson<String>(json['photoId']),
      contentSha256: serializer.fromJson<String?>(json['contentSha256']),
      state: serializer.fromJson<String>(json['state']),
      attemptCount: serializer.fromJson<int>(json['attemptCount']),
      nextRetryAt: serializer.fromJson<DateTime?>(json['nextRetryAt']),
      lastErrorCode: serializer.fromJson<String?>(json['lastErrorCode']),
      lastVerifiedAt: serializer.fromJson<DateTime?>(json['lastVerifiedAt']),
      localBackupState: serializer.fromJson<String?>(json['localBackupState']),
      localBackupVerifiedAt: serializer.fromJson<DateTime?>(
        json['localBackupVerifiedAt'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'photoId': serializer.toJson<String>(photoId),
      'contentSha256': serializer.toJson<String?>(contentSha256),
      'state': serializer.toJson<String>(state),
      'attemptCount': serializer.toJson<int>(attemptCount),
      'nextRetryAt': serializer.toJson<DateTime?>(nextRetryAt),
      'lastErrorCode': serializer.toJson<String?>(lastErrorCode),
      'lastVerifiedAt': serializer.toJson<DateTime?>(lastVerifiedAt),
      'localBackupState': serializer.toJson<String?>(localBackupState),
      'localBackupVerifiedAt': serializer.toJson<DateTime?>(
        localBackupVerifiedAt,
      ),
    };
  }

  PhotoBackupState copyWith({
    String? photoId,
    Value<String?> contentSha256 = const Value.absent(),
    String? state,
    int? attemptCount,
    Value<DateTime?> nextRetryAt = const Value.absent(),
    Value<String?> lastErrorCode = const Value.absent(),
    Value<DateTime?> lastVerifiedAt = const Value.absent(),
    Value<String?> localBackupState = const Value.absent(),
    Value<DateTime?> localBackupVerifiedAt = const Value.absent(),
  }) => PhotoBackupState(
    photoId: photoId ?? this.photoId,
    contentSha256: contentSha256.present
        ? contentSha256.value
        : this.contentSha256,
    state: state ?? this.state,
    attemptCount: attemptCount ?? this.attemptCount,
    nextRetryAt: nextRetryAt.present ? nextRetryAt.value : this.nextRetryAt,
    lastErrorCode: lastErrorCode.present
        ? lastErrorCode.value
        : this.lastErrorCode,
    lastVerifiedAt: lastVerifiedAt.present
        ? lastVerifiedAt.value
        : this.lastVerifiedAt,
    localBackupState: localBackupState.present
        ? localBackupState.value
        : this.localBackupState,
    localBackupVerifiedAt: localBackupVerifiedAt.present
        ? localBackupVerifiedAt.value
        : this.localBackupVerifiedAt,
  );
  PhotoBackupState copyWithCompanion(PhotoBackupStatesCompanion data) {
    return PhotoBackupState(
      photoId: data.photoId.present ? data.photoId.value : this.photoId,
      contentSha256: data.contentSha256.present
          ? data.contentSha256.value
          : this.contentSha256,
      state: data.state.present ? data.state.value : this.state,
      attemptCount: data.attemptCount.present
          ? data.attemptCount.value
          : this.attemptCount,
      nextRetryAt: data.nextRetryAt.present
          ? data.nextRetryAt.value
          : this.nextRetryAt,
      lastErrorCode: data.lastErrorCode.present
          ? data.lastErrorCode.value
          : this.lastErrorCode,
      lastVerifiedAt: data.lastVerifiedAt.present
          ? data.lastVerifiedAt.value
          : this.lastVerifiedAt,
      localBackupState: data.localBackupState.present
          ? data.localBackupState.value
          : this.localBackupState,
      localBackupVerifiedAt: data.localBackupVerifiedAt.present
          ? data.localBackupVerifiedAt.value
          : this.localBackupVerifiedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PhotoBackupState(')
          ..write('photoId: $photoId, ')
          ..write('contentSha256: $contentSha256, ')
          ..write('state: $state, ')
          ..write('attemptCount: $attemptCount, ')
          ..write('nextRetryAt: $nextRetryAt, ')
          ..write('lastErrorCode: $lastErrorCode, ')
          ..write('lastVerifiedAt: $lastVerifiedAt, ')
          ..write('localBackupState: $localBackupState, ')
          ..write('localBackupVerifiedAt: $localBackupVerifiedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    photoId,
    contentSha256,
    state,
    attemptCount,
    nextRetryAt,
    lastErrorCode,
    lastVerifiedAt,
    localBackupState,
    localBackupVerifiedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PhotoBackupState &&
          other.photoId == this.photoId &&
          other.contentSha256 == this.contentSha256 &&
          other.state == this.state &&
          other.attemptCount == this.attemptCount &&
          other.nextRetryAt == this.nextRetryAt &&
          other.lastErrorCode == this.lastErrorCode &&
          other.lastVerifiedAt == this.lastVerifiedAt &&
          other.localBackupState == this.localBackupState &&
          other.localBackupVerifiedAt == this.localBackupVerifiedAt);
}

class PhotoBackupStatesCompanion extends UpdateCompanion<PhotoBackupState> {
  final Value<String> photoId;
  final Value<String?> contentSha256;
  final Value<String> state;
  final Value<int> attemptCount;
  final Value<DateTime?> nextRetryAt;
  final Value<String?> lastErrorCode;
  final Value<DateTime?> lastVerifiedAt;
  final Value<String?> localBackupState;
  final Value<DateTime?> localBackupVerifiedAt;
  final Value<int> rowid;
  const PhotoBackupStatesCompanion({
    this.photoId = const Value.absent(),
    this.contentSha256 = const Value.absent(),
    this.state = const Value.absent(),
    this.attemptCount = const Value.absent(),
    this.nextRetryAt = const Value.absent(),
    this.lastErrorCode = const Value.absent(),
    this.lastVerifiedAt = const Value.absent(),
    this.localBackupState = const Value.absent(),
    this.localBackupVerifiedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PhotoBackupStatesCompanion.insert({
    required String photoId,
    this.contentSha256 = const Value.absent(),
    this.state = const Value.absent(),
    this.attemptCount = const Value.absent(),
    this.nextRetryAt = const Value.absent(),
    this.lastErrorCode = const Value.absent(),
    this.lastVerifiedAt = const Value.absent(),
    this.localBackupState = const Value.absent(),
    this.localBackupVerifiedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : photoId = Value(photoId);
  static Insertable<PhotoBackupState> custom({
    Expression<String>? photoId,
    Expression<String>? contentSha256,
    Expression<String>? state,
    Expression<int>? attemptCount,
    Expression<DateTime>? nextRetryAt,
    Expression<String>? lastErrorCode,
    Expression<DateTime>? lastVerifiedAt,
    Expression<String>? localBackupState,
    Expression<DateTime>? localBackupVerifiedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (photoId != null) 'photo_id': photoId,
      if (contentSha256 != null) 'content_sha256': contentSha256,
      if (state != null) 'state': state,
      if (attemptCount != null) 'attempt_count': attemptCount,
      if (nextRetryAt != null) 'next_retry_at': nextRetryAt,
      if (lastErrorCode != null) 'last_error_code': lastErrorCode,
      if (lastVerifiedAt != null) 'last_verified_at': lastVerifiedAt,
      if (localBackupState != null) 'local_backup_state': localBackupState,
      if (localBackupVerifiedAt != null)
        'local_backup_verified_at': localBackupVerifiedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PhotoBackupStatesCompanion copyWith({
    Value<String>? photoId,
    Value<String?>? contentSha256,
    Value<String>? state,
    Value<int>? attemptCount,
    Value<DateTime?>? nextRetryAt,
    Value<String?>? lastErrorCode,
    Value<DateTime?>? lastVerifiedAt,
    Value<String?>? localBackupState,
    Value<DateTime?>? localBackupVerifiedAt,
    Value<int>? rowid,
  }) {
    return PhotoBackupStatesCompanion(
      photoId: photoId ?? this.photoId,
      contentSha256: contentSha256 ?? this.contentSha256,
      state: state ?? this.state,
      attemptCount: attemptCount ?? this.attemptCount,
      nextRetryAt: nextRetryAt ?? this.nextRetryAt,
      lastErrorCode: lastErrorCode ?? this.lastErrorCode,
      lastVerifiedAt: lastVerifiedAt ?? this.lastVerifiedAt,
      localBackupState: localBackupState ?? this.localBackupState,
      localBackupVerifiedAt:
          localBackupVerifiedAt ?? this.localBackupVerifiedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (photoId.present) {
      map['photo_id'] = Variable<String>(photoId.value);
    }
    if (contentSha256.present) {
      map['content_sha256'] = Variable<String>(contentSha256.value);
    }
    if (state.present) {
      map['state'] = Variable<String>(state.value);
    }
    if (attemptCount.present) {
      map['attempt_count'] = Variable<int>(attemptCount.value);
    }
    if (nextRetryAt.present) {
      map['next_retry_at'] = Variable<DateTime>(nextRetryAt.value);
    }
    if (lastErrorCode.present) {
      map['last_error_code'] = Variable<String>(lastErrorCode.value);
    }
    if (lastVerifiedAt.present) {
      map['last_verified_at'] = Variable<DateTime>(lastVerifiedAt.value);
    }
    if (localBackupState.present) {
      map['local_backup_state'] = Variable<String>(localBackupState.value);
    }
    if (localBackupVerifiedAt.present) {
      map['local_backup_verified_at'] = Variable<DateTime>(
        localBackupVerifiedAt.value,
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PhotoBackupStatesCompanion(')
          ..write('photoId: $photoId, ')
          ..write('contentSha256: $contentSha256, ')
          ..write('state: $state, ')
          ..write('attemptCount: $attemptCount, ')
          ..write('nextRetryAt: $nextRetryAt, ')
          ..write('lastErrorCode: $lastErrorCode, ')
          ..write('lastVerifiedAt: $lastVerifiedAt, ')
          ..write('localBackupState: $localBackupState, ')
          ..write('localBackupVerifiedAt: $localBackupVerifiedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PieceTrashTable extends PieceTrash
    with TableInfo<$PieceTrashTable, PieceTrashData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PieceTrashTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _pieceIdMeta = const VerificationMeta(
    'pieceId',
  );
  @override
  late final GeneratedColumn<String> pieceId = GeneratedColumn<String>(
    'piece_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _trashedAtMeta = const VerificationMeta(
    'trashedAt',
  );
  @override
  late final GeneratedColumn<DateTime> trashedAt = GeneratedColumn<DateTime>(
    'trashed_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _expiresAtMeta = const VerificationMeta(
    'expiresAt',
  );
  @override
  late final GeneratedColumn<DateTime> expiresAt = GeneratedColumn<DateTime>(
    'expires_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [pieceId, trashedAt, expiresAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'piece_trash';
  @override
  VerificationContext validateIntegrity(
    Insertable<PieceTrashData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('piece_id')) {
      context.handle(
        _pieceIdMeta,
        pieceId.isAcceptableOrUnknown(data['piece_id']!, _pieceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_pieceIdMeta);
    }
    if (data.containsKey('trashed_at')) {
      context.handle(
        _trashedAtMeta,
        trashedAt.isAcceptableOrUnknown(data['trashed_at']!, _trashedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_trashedAtMeta);
    }
    if (data.containsKey('expires_at')) {
      context.handle(
        _expiresAtMeta,
        expiresAt.isAcceptableOrUnknown(data['expires_at']!, _expiresAtMeta),
      );
    } else if (isInserting) {
      context.missing(_expiresAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {pieceId};
  @override
  PieceTrashData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PieceTrashData(
      pieceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}piece_id'],
      )!,
      trashedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}trashed_at'],
      )!,
      expiresAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}expires_at'],
      )!,
    );
  }

  @override
  $PieceTrashTable createAlias(String alias) {
    return $PieceTrashTable(attachedDatabase, alias);
  }
}

class PieceTrashData extends DataClass implements Insertable<PieceTrashData> {
  final String pieceId;
  final DateTime trashedAt;
  final DateTime expiresAt;
  const PieceTrashData({
    required this.pieceId,
    required this.trashedAt,
    required this.expiresAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['piece_id'] = Variable<String>(pieceId);
    map['trashed_at'] = Variable<DateTime>(trashedAt);
    map['expires_at'] = Variable<DateTime>(expiresAt);
    return map;
  }

  PieceTrashCompanion toCompanion(bool nullToAbsent) {
    return PieceTrashCompanion(
      pieceId: Value(pieceId),
      trashedAt: Value(trashedAt),
      expiresAt: Value(expiresAt),
    );
  }

  factory PieceTrashData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PieceTrashData(
      pieceId: serializer.fromJson<String>(json['pieceId']),
      trashedAt: serializer.fromJson<DateTime>(json['trashedAt']),
      expiresAt: serializer.fromJson<DateTime>(json['expiresAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'pieceId': serializer.toJson<String>(pieceId),
      'trashedAt': serializer.toJson<DateTime>(trashedAt),
      'expiresAt': serializer.toJson<DateTime>(expiresAt),
    };
  }

  PieceTrashData copyWith({
    String? pieceId,
    DateTime? trashedAt,
    DateTime? expiresAt,
  }) => PieceTrashData(
    pieceId: pieceId ?? this.pieceId,
    trashedAt: trashedAt ?? this.trashedAt,
    expiresAt: expiresAt ?? this.expiresAt,
  );
  PieceTrashData copyWithCompanion(PieceTrashCompanion data) {
    return PieceTrashData(
      pieceId: data.pieceId.present ? data.pieceId.value : this.pieceId,
      trashedAt: data.trashedAt.present ? data.trashedAt.value : this.trashedAt,
      expiresAt: data.expiresAt.present ? data.expiresAt.value : this.expiresAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PieceTrashData(')
          ..write('pieceId: $pieceId, ')
          ..write('trashedAt: $trashedAt, ')
          ..write('expiresAt: $expiresAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(pieceId, trashedAt, expiresAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PieceTrashData &&
          other.pieceId == this.pieceId &&
          other.trashedAt == this.trashedAt &&
          other.expiresAt == this.expiresAt);
}

class PieceTrashCompanion extends UpdateCompanion<PieceTrashData> {
  final Value<String> pieceId;
  final Value<DateTime> trashedAt;
  final Value<DateTime> expiresAt;
  final Value<int> rowid;
  const PieceTrashCompanion({
    this.pieceId = const Value.absent(),
    this.trashedAt = const Value.absent(),
    this.expiresAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PieceTrashCompanion.insert({
    required String pieceId,
    required DateTime trashedAt,
    required DateTime expiresAt,
    this.rowid = const Value.absent(),
  }) : pieceId = Value(pieceId),
       trashedAt = Value(trashedAt),
       expiresAt = Value(expiresAt);
  static Insertable<PieceTrashData> custom({
    Expression<String>? pieceId,
    Expression<DateTime>? trashedAt,
    Expression<DateTime>? expiresAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (pieceId != null) 'piece_id': pieceId,
      if (trashedAt != null) 'trashed_at': trashedAt,
      if (expiresAt != null) 'expires_at': expiresAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PieceTrashCompanion copyWith({
    Value<String>? pieceId,
    Value<DateTime>? trashedAt,
    Value<DateTime>? expiresAt,
    Value<int>? rowid,
  }) {
    return PieceTrashCompanion(
      pieceId: pieceId ?? this.pieceId,
      trashedAt: trashedAt ?? this.trashedAt,
      expiresAt: expiresAt ?? this.expiresAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (pieceId.present) {
      map['piece_id'] = Variable<String>(pieceId.value);
    }
    if (trashedAt.present) {
      map['trashed_at'] = Variable<DateTime>(trashedAt.value);
    }
    if (expiresAt.present) {
      map['expires_at'] = Variable<DateTime>(expiresAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PieceTrashCompanion(')
          ..write('pieceId: $pieceId, ')
          ..write('trashedAt: $trashedAt, ')
          ..write('expiresAt: $expiresAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PhotoTrashTable extends PhotoTrash
    with TableInfo<$PhotoTrashTable, PhotoTrashData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PhotoTrashTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _photoIdMeta = const VerificationMeta(
    'photoId',
  );
  @override
  late final GeneratedColumn<String> photoId = GeneratedColumn<String>(
    'photo_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pieceIdMeta = const VerificationMeta(
    'pieceId',
  );
  @override
  late final GeneratedColumn<String> pieceId = GeneratedColumn<String>(
    'piece_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _trashedAtMeta = const VerificationMeta(
    'trashedAt',
  );
  @override
  late final GeneratedColumn<DateTime> trashedAt = GeneratedColumn<DateTime>(
    'trashed_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _expiresAtMeta = const VerificationMeta(
    'expiresAt',
  );
  @override
  late final GeneratedColumn<DateTime> expiresAt = GeneratedColumn<DateTime>(
    'expires_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    photoId,
    pieceId,
    trashedAt,
    expiresAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'photo_trash';
  @override
  VerificationContext validateIntegrity(
    Insertable<PhotoTrashData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('photo_id')) {
      context.handle(
        _photoIdMeta,
        photoId.isAcceptableOrUnknown(data['photo_id']!, _photoIdMeta),
      );
    } else if (isInserting) {
      context.missing(_photoIdMeta);
    }
    if (data.containsKey('piece_id')) {
      context.handle(
        _pieceIdMeta,
        pieceId.isAcceptableOrUnknown(data['piece_id']!, _pieceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_pieceIdMeta);
    }
    if (data.containsKey('trashed_at')) {
      context.handle(
        _trashedAtMeta,
        trashedAt.isAcceptableOrUnknown(data['trashed_at']!, _trashedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_trashedAtMeta);
    }
    if (data.containsKey('expires_at')) {
      context.handle(
        _expiresAtMeta,
        expiresAt.isAcceptableOrUnknown(data['expires_at']!, _expiresAtMeta),
      );
    } else if (isInserting) {
      context.missing(_expiresAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {photoId};
  @override
  PhotoTrashData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PhotoTrashData(
      photoId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}photo_id'],
      )!,
      pieceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}piece_id'],
      )!,
      trashedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}trashed_at'],
      )!,
      expiresAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}expires_at'],
      )!,
    );
  }

  @override
  $PhotoTrashTable createAlias(String alias) {
    return $PhotoTrashTable(attachedDatabase, alias);
  }
}

class PhotoTrashData extends DataClass implements Insertable<PhotoTrashData> {
  final String photoId;
  final String pieceId;
  final DateTime trashedAt;
  final DateTime expiresAt;
  const PhotoTrashData({
    required this.photoId,
    required this.pieceId,
    required this.trashedAt,
    required this.expiresAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['photo_id'] = Variable<String>(photoId);
    map['piece_id'] = Variable<String>(pieceId);
    map['trashed_at'] = Variable<DateTime>(trashedAt);
    map['expires_at'] = Variable<DateTime>(expiresAt);
    return map;
  }

  PhotoTrashCompanion toCompanion(bool nullToAbsent) {
    return PhotoTrashCompanion(
      photoId: Value(photoId),
      pieceId: Value(pieceId),
      trashedAt: Value(trashedAt),
      expiresAt: Value(expiresAt),
    );
  }

  factory PhotoTrashData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PhotoTrashData(
      photoId: serializer.fromJson<String>(json['photoId']),
      pieceId: serializer.fromJson<String>(json['pieceId']),
      trashedAt: serializer.fromJson<DateTime>(json['trashedAt']),
      expiresAt: serializer.fromJson<DateTime>(json['expiresAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'photoId': serializer.toJson<String>(photoId),
      'pieceId': serializer.toJson<String>(pieceId),
      'trashedAt': serializer.toJson<DateTime>(trashedAt),
      'expiresAt': serializer.toJson<DateTime>(expiresAt),
    };
  }

  PhotoTrashData copyWith({
    String? photoId,
    String? pieceId,
    DateTime? trashedAt,
    DateTime? expiresAt,
  }) => PhotoTrashData(
    photoId: photoId ?? this.photoId,
    pieceId: pieceId ?? this.pieceId,
    trashedAt: trashedAt ?? this.trashedAt,
    expiresAt: expiresAt ?? this.expiresAt,
  );
  PhotoTrashData copyWithCompanion(PhotoTrashCompanion data) {
    return PhotoTrashData(
      photoId: data.photoId.present ? data.photoId.value : this.photoId,
      pieceId: data.pieceId.present ? data.pieceId.value : this.pieceId,
      trashedAt: data.trashedAt.present ? data.trashedAt.value : this.trashedAt,
      expiresAt: data.expiresAt.present ? data.expiresAt.value : this.expiresAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PhotoTrashData(')
          ..write('photoId: $photoId, ')
          ..write('pieceId: $pieceId, ')
          ..write('trashedAt: $trashedAt, ')
          ..write('expiresAt: $expiresAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(photoId, pieceId, trashedAt, expiresAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PhotoTrashData &&
          other.photoId == this.photoId &&
          other.pieceId == this.pieceId &&
          other.trashedAt == this.trashedAt &&
          other.expiresAt == this.expiresAt);
}

class PhotoTrashCompanion extends UpdateCompanion<PhotoTrashData> {
  final Value<String> photoId;
  final Value<String> pieceId;
  final Value<DateTime> trashedAt;
  final Value<DateTime> expiresAt;
  final Value<int> rowid;
  const PhotoTrashCompanion({
    this.photoId = const Value.absent(),
    this.pieceId = const Value.absent(),
    this.trashedAt = const Value.absent(),
    this.expiresAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PhotoTrashCompanion.insert({
    required String photoId,
    required String pieceId,
    required DateTime trashedAt,
    required DateTime expiresAt,
    this.rowid = const Value.absent(),
  }) : photoId = Value(photoId),
       pieceId = Value(pieceId),
       trashedAt = Value(trashedAt),
       expiresAt = Value(expiresAt);
  static Insertable<PhotoTrashData> custom({
    Expression<String>? photoId,
    Expression<String>? pieceId,
    Expression<DateTime>? trashedAt,
    Expression<DateTime>? expiresAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (photoId != null) 'photo_id': photoId,
      if (pieceId != null) 'piece_id': pieceId,
      if (trashedAt != null) 'trashed_at': trashedAt,
      if (expiresAt != null) 'expires_at': expiresAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PhotoTrashCompanion copyWith({
    Value<String>? photoId,
    Value<String>? pieceId,
    Value<DateTime>? trashedAt,
    Value<DateTime>? expiresAt,
    Value<int>? rowid,
  }) {
    return PhotoTrashCompanion(
      photoId: photoId ?? this.photoId,
      pieceId: pieceId ?? this.pieceId,
      trashedAt: trashedAt ?? this.trashedAt,
      expiresAt: expiresAt ?? this.expiresAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (photoId.present) {
      map['photo_id'] = Variable<String>(photoId.value);
    }
    if (pieceId.present) {
      map['piece_id'] = Variable<String>(pieceId.value);
    }
    if (trashedAt.present) {
      map['trashed_at'] = Variable<DateTime>(trashedAt.value);
    }
    if (expiresAt.present) {
      map['expires_at'] = Variable<DateTime>(expiresAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PhotoTrashCompanion(')
          ..write('photoId: $photoId, ')
          ..write('pieceId: $pieceId, ')
          ..write('trashedAt: $trashedAt, ')
          ..write('expiresAt: $expiresAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $PiecesTable pieces = $PiecesTable(this);
  late final $PhotosTable photos = $PhotosTable(this);
  late final $ClayOptionsTable clayOptions = $ClayOptionsTable(this);
  late final $GlazeOptionsTable glazeOptions = $GlazeOptionsTable(this);
  late final $PieceGlazesTable pieceGlazes = $PieceGlazesTable(this);
  late final $TagOptionsTable tagOptions = $TagOptionsTable(this);
  late final $PieceTagsTable pieceTags = $PieceTagsTable(this);
  late final $DeletedJunctionsTable deletedJunctions = $DeletedJunctionsTable(
    this,
  );
  late final $PhotoBackupStatesTable photoBackupStates =
      $PhotoBackupStatesTable(this);
  late final $PieceTrashTable pieceTrash = $PieceTrashTable(this);
  late final $PhotoTrashTable photoTrash = $PhotoTrashTable(this);
  late final PiecesDao piecesDao = PiecesDao(this as AppDatabase);
  late final PhotosDao photosDao = PhotosDao(this as AppDatabase);
  late final MaterialsDao materialsDao = MaterialsDao(this as AppDatabase);
  late final PhotoBackupDao photoBackupDao = PhotoBackupDao(
    this as AppDatabase,
  );
  late final TrashDao trashDao = TrashDao(this as AppDatabase);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    pieces,
    photos,
    clayOptions,
    glazeOptions,
    pieceGlazes,
    tagOptions,
    pieceTags,
    deletedJunctions,
    photoBackupStates,
    pieceTrash,
    photoTrash,
  ];
}

typedef $$PiecesTableCreateCompanionBuilder =
    PiecesCompanion Function({
      required String id,
      Value<String?> title,
      Value<String?> stage,
      Value<String?> clayType,
      Value<String?> glazes,
      Value<String?> tags,
      Value<String?> notes,
      Value<String?> coverPhotoId,
      Value<bool> isArchived,
      Value<DateTime?> displayDate,
      required DateTime createdAt,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$PiecesTableUpdateCompanionBuilder =
    PiecesCompanion Function({
      Value<String> id,
      Value<String?> title,
      Value<String?> stage,
      Value<String?> clayType,
      Value<String?> glazes,
      Value<String?> tags,
      Value<String?> notes,
      Value<String?> coverPhotoId,
      Value<bool> isArchived,
      Value<DateTime?> displayDate,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

final class $$PiecesTableReferences
    extends BaseReferences<_$AppDatabase, $PiecesTable, Piece> {
  $$PiecesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$PhotosTable, List<Photo>> _photosRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.photos,
    aliasName: $_aliasNameGenerator(db.pieces.id, db.photos.pieceId),
  );

  $$PhotosTableProcessedTableManager get photosRefs {
    final manager = $$PhotosTableTableManager(
      $_db,
      $_db.photos,
    ).filter((f) => f.pieceId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_photosRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$PiecesTableFilterComposer
    extends Composer<_$AppDatabase, $PiecesTable> {
  $$PiecesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get stage => $composableBuilder(
    column: $table.stage,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get clayType => $composableBuilder(
    column: $table.clayType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get glazes => $composableBuilder(
    column: $table.glazes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tags => $composableBuilder(
    column: $table.tags,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverPhotoId => $composableBuilder(
    column: $table.coverPhotoId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isArchived => $composableBuilder(
    column: $table.isArchived,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get displayDate => $composableBuilder(
    column: $table.displayDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> photosRefs(
    Expression<bool> Function($$PhotosTableFilterComposer f) f,
  ) {
    final $$PhotosTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.photos,
      getReferencedColumn: (t) => t.pieceId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PhotosTableFilterComposer(
            $db: $db,
            $table: $db.photos,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$PiecesTableOrderingComposer
    extends Composer<_$AppDatabase, $PiecesTable> {
  $$PiecesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get stage => $composableBuilder(
    column: $table.stage,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get clayType => $composableBuilder(
    column: $table.clayType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get glazes => $composableBuilder(
    column: $table.glazes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tags => $composableBuilder(
    column: $table.tags,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverPhotoId => $composableBuilder(
    column: $table.coverPhotoId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isArchived => $composableBuilder(
    column: $table.isArchived,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get displayDate => $composableBuilder(
    column: $table.displayDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PiecesTableAnnotationComposer
    extends Composer<_$AppDatabase, $PiecesTable> {
  $$PiecesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get stage =>
      $composableBuilder(column: $table.stage, builder: (column) => column);

  GeneratedColumn<String> get clayType =>
      $composableBuilder(column: $table.clayType, builder: (column) => column);

  GeneratedColumn<String> get glazes =>
      $composableBuilder(column: $table.glazes, builder: (column) => column);

  GeneratedColumn<String> get tags =>
      $composableBuilder(column: $table.tags, builder: (column) => column);

  GeneratedColumn<String> get notes =>
      $composableBuilder(column: $table.notes, builder: (column) => column);

  GeneratedColumn<String> get coverPhotoId => $composableBuilder(
    column: $table.coverPhotoId,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isArchived => $composableBuilder(
    column: $table.isArchived,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get displayDate => $composableBuilder(
    column: $table.displayDate,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> photosRefs<T extends Object>(
    Expression<T> Function($$PhotosTableAnnotationComposer a) f,
  ) {
    final $$PhotosTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.photos,
      getReferencedColumn: (t) => t.pieceId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PhotosTableAnnotationComposer(
            $db: $db,
            $table: $db.photos,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$PiecesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PiecesTable,
          Piece,
          $$PiecesTableFilterComposer,
          $$PiecesTableOrderingComposer,
          $$PiecesTableAnnotationComposer,
          $$PiecesTableCreateCompanionBuilder,
          $$PiecesTableUpdateCompanionBuilder,
          (Piece, $$PiecesTableReferences),
          Piece,
          PrefetchHooks Function({bool photosRefs})
        > {
  $$PiecesTableTableManager(_$AppDatabase db, $PiecesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PiecesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PiecesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PiecesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String?> title = const Value.absent(),
                Value<String?> stage = const Value.absent(),
                Value<String?> clayType = const Value.absent(),
                Value<String?> glazes = const Value.absent(),
                Value<String?> tags = const Value.absent(),
                Value<String?> notes = const Value.absent(),
                Value<String?> coverPhotoId = const Value.absent(),
                Value<bool> isArchived = const Value.absent(),
                Value<DateTime?> displayDate = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PiecesCompanion(
                id: id,
                title: title,
                stage: stage,
                clayType: clayType,
                glazes: glazes,
                tags: tags,
                notes: notes,
                coverPhotoId: coverPhotoId,
                isArchived: isArchived,
                displayDate: displayDate,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String?> title = const Value.absent(),
                Value<String?> stage = const Value.absent(),
                Value<String?> clayType = const Value.absent(),
                Value<String?> glazes = const Value.absent(),
                Value<String?> tags = const Value.absent(),
                Value<String?> notes = const Value.absent(),
                Value<String?> coverPhotoId = const Value.absent(),
                Value<bool> isArchived = const Value.absent(),
                Value<DateTime?> displayDate = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => PiecesCompanion.insert(
                id: id,
                title: title,
                stage: stage,
                clayType: clayType,
                glazes: glazes,
                tags: tags,
                notes: notes,
                coverPhotoId: coverPhotoId,
                isArchived: isArchived,
                displayDate: displayDate,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) =>
                    (e.readTable(table), $$PiecesTableReferences(db, table, e)),
              )
              .toList(),
          prefetchHooksCallback: ({photosRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (photosRefs) db.photos],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (photosRefs)
                    await $_getPrefetchedData<Piece, $PiecesTable, Photo>(
                      currentTable: table,
                      referencedTable: $$PiecesTableReferences._photosRefsTable(
                        db,
                      ),
                      managerFromTypedResult: (p0) =>
                          $$PiecesTableReferences(db, table, p0).photosRefs,
                      referencedItemsForCurrentItem: (item, referencedItems) =>
                          referencedItems.where((e) => e.pieceId == item.id),
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$PiecesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PiecesTable,
      Piece,
      $$PiecesTableFilterComposer,
      $$PiecesTableOrderingComposer,
      $$PiecesTableAnnotationComposer,
      $$PiecesTableCreateCompanionBuilder,
      $$PiecesTableUpdateCompanionBuilder,
      (Piece, $$PiecesTableReferences),
      Piece,
      PrefetchHooks Function({bool photosRefs})
    >;
typedef $$PhotosTableCreateCompanionBuilder =
    PhotosCompanion Function({
      required String id,
      required String pieceId,
      required String localPath,
      Value<String?> thumbnailPath,
      Value<String?> cloudUrl,
      required DateTime dateTaken,
      required DateTime createdAt,
      Value<int> sortOrder,
      Value<int> rowid,
    });
typedef $$PhotosTableUpdateCompanionBuilder =
    PhotosCompanion Function({
      Value<String> id,
      Value<String> pieceId,
      Value<String> localPath,
      Value<String?> thumbnailPath,
      Value<String?> cloudUrl,
      Value<DateTime> dateTaken,
      Value<DateTime> createdAt,
      Value<int> sortOrder,
      Value<int> rowid,
    });

final class $$PhotosTableReferences
    extends BaseReferences<_$AppDatabase, $PhotosTable, Photo> {
  $$PhotosTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $PiecesTable _pieceIdTable(_$AppDatabase db) => db.pieces.createAlias(
    $_aliasNameGenerator(db.photos.pieceId, db.pieces.id),
  );

  $$PiecesTableProcessedTableManager get pieceId {
    final $_column = $_itemColumn<String>('piece_id')!;

    final manager = $$PiecesTableTableManager(
      $_db,
      $_db.pieces,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_pieceIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$PhotosTableFilterComposer
    extends Composer<_$AppDatabase, $PhotosTable> {
  $$PhotosTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get localPath => $composableBuilder(
    column: $table.localPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get thumbnailPath => $composableBuilder(
    column: $table.thumbnailPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cloudUrl => $composableBuilder(
    column: $table.cloudUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get dateTaken => $composableBuilder(
    column: $table.dateTaken,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  $$PiecesTableFilterComposer get pieceId {
    final $$PiecesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.pieceId,
      referencedTable: $db.pieces,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PiecesTableFilterComposer(
            $db: $db,
            $table: $db.pieces,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PhotosTableOrderingComposer
    extends Composer<_$AppDatabase, $PhotosTable> {
  $$PhotosTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get localPath => $composableBuilder(
    column: $table.localPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get thumbnailPath => $composableBuilder(
    column: $table.thumbnailPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cloudUrl => $composableBuilder(
    column: $table.cloudUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get dateTaken => $composableBuilder(
    column: $table.dateTaken,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  $$PiecesTableOrderingComposer get pieceId {
    final $$PiecesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.pieceId,
      referencedTable: $db.pieces,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PiecesTableOrderingComposer(
            $db: $db,
            $table: $db.pieces,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PhotosTableAnnotationComposer
    extends Composer<_$AppDatabase, $PhotosTable> {
  $$PhotosTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get localPath =>
      $composableBuilder(column: $table.localPath, builder: (column) => column);

  GeneratedColumn<String> get thumbnailPath => $composableBuilder(
    column: $table.thumbnailPath,
    builder: (column) => column,
  );

  GeneratedColumn<String> get cloudUrl =>
      $composableBuilder(column: $table.cloudUrl, builder: (column) => column);

  GeneratedColumn<DateTime> get dateTaken =>
      $composableBuilder(column: $table.dateTaken, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  $$PiecesTableAnnotationComposer get pieceId {
    final $$PiecesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.pieceId,
      referencedTable: $db.pieces,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PiecesTableAnnotationComposer(
            $db: $db,
            $table: $db.pieces,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PhotosTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PhotosTable,
          Photo,
          $$PhotosTableFilterComposer,
          $$PhotosTableOrderingComposer,
          $$PhotosTableAnnotationComposer,
          $$PhotosTableCreateCompanionBuilder,
          $$PhotosTableUpdateCompanionBuilder,
          (Photo, $$PhotosTableReferences),
          Photo,
          PrefetchHooks Function({bool pieceId})
        > {
  $$PhotosTableTableManager(_$AppDatabase db, $PhotosTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PhotosTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PhotosTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PhotosTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> pieceId = const Value.absent(),
                Value<String> localPath = const Value.absent(),
                Value<String?> thumbnailPath = const Value.absent(),
                Value<String?> cloudUrl = const Value.absent(),
                Value<DateTime> dateTaken = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PhotosCompanion(
                id: id,
                pieceId: pieceId,
                localPath: localPath,
                thumbnailPath: thumbnailPath,
                cloudUrl: cloudUrl,
                dateTaken: dateTaken,
                createdAt: createdAt,
                sortOrder: sortOrder,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String pieceId,
                required String localPath,
                Value<String?> thumbnailPath = const Value.absent(),
                Value<String?> cloudUrl = const Value.absent(),
                required DateTime dateTaken,
                required DateTime createdAt,
                Value<int> sortOrder = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PhotosCompanion.insert(
                id: id,
                pieceId: pieceId,
                localPath: localPath,
                thumbnailPath: thumbnailPath,
                cloudUrl: cloudUrl,
                dateTaken: dateTaken,
                createdAt: createdAt,
                sortOrder: sortOrder,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) =>
                    (e.readTable(table), $$PhotosTableReferences(db, table, e)),
              )
              .toList(),
          prefetchHooksCallback: ({pieceId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (pieceId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.pieceId,
                                referencedTable: $$PhotosTableReferences
                                    ._pieceIdTable(db),
                                referencedColumn: $$PhotosTableReferences
                                    ._pieceIdTable(db)
                                    .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$PhotosTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PhotosTable,
      Photo,
      $$PhotosTableFilterComposer,
      $$PhotosTableOrderingComposer,
      $$PhotosTableAnnotationComposer,
      $$PhotosTableCreateCompanionBuilder,
      $$PhotosTableUpdateCompanionBuilder,
      (Photo, $$PhotosTableReferences),
      Photo,
      PrefetchHooks Function({bool pieceId})
    >;
typedef $$ClayOptionsTableCreateCompanionBuilder =
    ClayOptionsCompanion Function({
      required String id,
      required String name,
      Value<int> sortOrder,
      required DateTime createdAt,
      Value<int> rowid,
    });
typedef $$ClayOptionsTableUpdateCompanionBuilder =
    ClayOptionsCompanion Function({
      Value<String> id,
      Value<String> name,
      Value<int> sortOrder,
      Value<DateTime> createdAt,
      Value<int> rowid,
    });

class $$ClayOptionsTableFilterComposer
    extends Composer<_$AppDatabase, $ClayOptionsTable> {
  $$ClayOptionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ClayOptionsTableOrderingComposer
    extends Composer<_$AppDatabase, $ClayOptionsTable> {
  $$ClayOptionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ClayOptionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ClayOptionsTable> {
  $$ClayOptionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$ClayOptionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ClayOptionsTable,
          ClayOption,
          $$ClayOptionsTableFilterComposer,
          $$ClayOptionsTableOrderingComposer,
          $$ClayOptionsTableAnnotationComposer,
          $$ClayOptionsTableCreateCompanionBuilder,
          $$ClayOptionsTableUpdateCompanionBuilder,
          (
            ClayOption,
            BaseReferences<_$AppDatabase, $ClayOptionsTable, ClayOption>,
          ),
          ClayOption,
          PrefetchHooks Function()
        > {
  $$ClayOptionsTableTableManager(_$AppDatabase db, $ClayOptionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ClayOptionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ClayOptionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ClayOptionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ClayOptionsCompanion(
                id: id,
                name: name,
                sortOrder: sortOrder,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<int> sortOrder = const Value.absent(),
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => ClayOptionsCompanion.insert(
                id: id,
                name: name,
                sortOrder: sortOrder,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ClayOptionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ClayOptionsTable,
      ClayOption,
      $$ClayOptionsTableFilterComposer,
      $$ClayOptionsTableOrderingComposer,
      $$ClayOptionsTableAnnotationComposer,
      $$ClayOptionsTableCreateCompanionBuilder,
      $$ClayOptionsTableUpdateCompanionBuilder,
      (
        ClayOption,
        BaseReferences<_$AppDatabase, $ClayOptionsTable, ClayOption>,
      ),
      ClayOption,
      PrefetchHooks Function()
    >;
typedef $$GlazeOptionsTableCreateCompanionBuilder =
    GlazeOptionsCompanion Function({
      required String id,
      required String name,
      Value<int> sortOrder,
      required DateTime createdAt,
      Value<int> rowid,
    });
typedef $$GlazeOptionsTableUpdateCompanionBuilder =
    GlazeOptionsCompanion Function({
      Value<String> id,
      Value<String> name,
      Value<int> sortOrder,
      Value<DateTime> createdAt,
      Value<int> rowid,
    });

class $$GlazeOptionsTableFilterComposer
    extends Composer<_$AppDatabase, $GlazeOptionsTable> {
  $$GlazeOptionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$GlazeOptionsTableOrderingComposer
    extends Composer<_$AppDatabase, $GlazeOptionsTable> {
  $$GlazeOptionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$GlazeOptionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $GlazeOptionsTable> {
  $$GlazeOptionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$GlazeOptionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $GlazeOptionsTable,
          GlazeOption,
          $$GlazeOptionsTableFilterComposer,
          $$GlazeOptionsTableOrderingComposer,
          $$GlazeOptionsTableAnnotationComposer,
          $$GlazeOptionsTableCreateCompanionBuilder,
          $$GlazeOptionsTableUpdateCompanionBuilder,
          (
            GlazeOption,
            BaseReferences<_$AppDatabase, $GlazeOptionsTable, GlazeOption>,
          ),
          GlazeOption,
          PrefetchHooks Function()
        > {
  $$GlazeOptionsTableTableManager(_$AppDatabase db, $GlazeOptionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$GlazeOptionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$GlazeOptionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$GlazeOptionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => GlazeOptionsCompanion(
                id: id,
                name: name,
                sortOrder: sortOrder,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<int> sortOrder = const Value.absent(),
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => GlazeOptionsCompanion.insert(
                id: id,
                name: name,
                sortOrder: sortOrder,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$GlazeOptionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $GlazeOptionsTable,
      GlazeOption,
      $$GlazeOptionsTableFilterComposer,
      $$GlazeOptionsTableOrderingComposer,
      $$GlazeOptionsTableAnnotationComposer,
      $$GlazeOptionsTableCreateCompanionBuilder,
      $$GlazeOptionsTableUpdateCompanionBuilder,
      (
        GlazeOption,
        BaseReferences<_$AppDatabase, $GlazeOptionsTable, GlazeOption>,
      ),
      GlazeOption,
      PrefetchHooks Function()
    >;
typedef $$PieceGlazesTableCreateCompanionBuilder =
    PieceGlazesCompanion Function({
      required String id,
      required String pieceId,
      required String glazeOptionId,
      Value<int> sortOrder,
      Value<int> rowid,
    });
typedef $$PieceGlazesTableUpdateCompanionBuilder =
    PieceGlazesCompanion Function({
      Value<String> id,
      Value<String> pieceId,
      Value<String> glazeOptionId,
      Value<int> sortOrder,
      Value<int> rowid,
    });

class $$PieceGlazesTableFilterComposer
    extends Composer<_$AppDatabase, $PieceGlazesTable> {
  $$PieceGlazesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pieceId => $composableBuilder(
    column: $table.pieceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get glazeOptionId => $composableBuilder(
    column: $table.glazeOptionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PieceGlazesTableOrderingComposer
    extends Composer<_$AppDatabase, $PieceGlazesTable> {
  $$PieceGlazesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pieceId => $composableBuilder(
    column: $table.pieceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get glazeOptionId => $composableBuilder(
    column: $table.glazeOptionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PieceGlazesTableAnnotationComposer
    extends Composer<_$AppDatabase, $PieceGlazesTable> {
  $$PieceGlazesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get pieceId =>
      $composableBuilder(column: $table.pieceId, builder: (column) => column);

  GeneratedColumn<String> get glazeOptionId => $composableBuilder(
    column: $table.glazeOptionId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);
}

class $$PieceGlazesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PieceGlazesTable,
          PieceGlaze,
          $$PieceGlazesTableFilterComposer,
          $$PieceGlazesTableOrderingComposer,
          $$PieceGlazesTableAnnotationComposer,
          $$PieceGlazesTableCreateCompanionBuilder,
          $$PieceGlazesTableUpdateCompanionBuilder,
          (
            PieceGlaze,
            BaseReferences<_$AppDatabase, $PieceGlazesTable, PieceGlaze>,
          ),
          PieceGlaze,
          PrefetchHooks Function()
        > {
  $$PieceGlazesTableTableManager(_$AppDatabase db, $PieceGlazesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PieceGlazesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PieceGlazesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PieceGlazesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> pieceId = const Value.absent(),
                Value<String> glazeOptionId = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PieceGlazesCompanion(
                id: id,
                pieceId: pieceId,
                glazeOptionId: glazeOptionId,
                sortOrder: sortOrder,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String pieceId,
                required String glazeOptionId,
                Value<int> sortOrder = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PieceGlazesCompanion.insert(
                id: id,
                pieceId: pieceId,
                glazeOptionId: glazeOptionId,
                sortOrder: sortOrder,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PieceGlazesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PieceGlazesTable,
      PieceGlaze,
      $$PieceGlazesTableFilterComposer,
      $$PieceGlazesTableOrderingComposer,
      $$PieceGlazesTableAnnotationComposer,
      $$PieceGlazesTableCreateCompanionBuilder,
      $$PieceGlazesTableUpdateCompanionBuilder,
      (
        PieceGlaze,
        BaseReferences<_$AppDatabase, $PieceGlazesTable, PieceGlaze>,
      ),
      PieceGlaze,
      PrefetchHooks Function()
    >;
typedef $$TagOptionsTableCreateCompanionBuilder =
    TagOptionsCompanion Function({
      required String id,
      required String name,
      Value<String?> color,
      Value<int> sortOrder,
      required DateTime createdAt,
      Value<int> rowid,
    });
typedef $$TagOptionsTableUpdateCompanionBuilder =
    TagOptionsCompanion Function({
      Value<String> id,
      Value<String> name,
      Value<String?> color,
      Value<int> sortOrder,
      Value<DateTime> createdAt,
      Value<int> rowid,
    });

class $$TagOptionsTableFilterComposer
    extends Composer<_$AppDatabase, $TagOptionsTable> {
  $$TagOptionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TagOptionsTableOrderingComposer
    extends Composer<_$AppDatabase, $TagOptionsTable> {
  $$TagOptionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TagOptionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TagOptionsTable> {
  $$TagOptionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get color =>
      $composableBuilder(column: $table.color, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$TagOptionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TagOptionsTable,
          TagOption,
          $$TagOptionsTableFilterComposer,
          $$TagOptionsTableOrderingComposer,
          $$TagOptionsTableAnnotationComposer,
          $$TagOptionsTableCreateCompanionBuilder,
          $$TagOptionsTableUpdateCompanionBuilder,
          (
            TagOption,
            BaseReferences<_$AppDatabase, $TagOptionsTable, TagOption>,
          ),
          TagOption,
          PrefetchHooks Function()
        > {
  $$TagOptionsTableTableManager(_$AppDatabase db, $TagOptionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TagOptionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TagOptionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TagOptionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> color = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TagOptionsCompanion(
                id: id,
                name: name,
                color: color,
                sortOrder: sortOrder,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<String?> color = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => TagOptionsCompanion.insert(
                id: id,
                name: name,
                color: color,
                sortOrder: sortOrder,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TagOptionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TagOptionsTable,
      TagOption,
      $$TagOptionsTableFilterComposer,
      $$TagOptionsTableOrderingComposer,
      $$TagOptionsTableAnnotationComposer,
      $$TagOptionsTableCreateCompanionBuilder,
      $$TagOptionsTableUpdateCompanionBuilder,
      (TagOption, BaseReferences<_$AppDatabase, $TagOptionsTable, TagOption>),
      TagOption,
      PrefetchHooks Function()
    >;
typedef $$PieceTagsTableCreateCompanionBuilder =
    PieceTagsCompanion Function({
      required String id,
      required String pieceId,
      required String tagOptionId,
      Value<int> rowid,
    });
typedef $$PieceTagsTableUpdateCompanionBuilder =
    PieceTagsCompanion Function({
      Value<String> id,
      Value<String> pieceId,
      Value<String> tagOptionId,
      Value<int> rowid,
    });

class $$PieceTagsTableFilterComposer
    extends Composer<_$AppDatabase, $PieceTagsTable> {
  $$PieceTagsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pieceId => $composableBuilder(
    column: $table.pieceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tagOptionId => $composableBuilder(
    column: $table.tagOptionId,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PieceTagsTableOrderingComposer
    extends Composer<_$AppDatabase, $PieceTagsTable> {
  $$PieceTagsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pieceId => $composableBuilder(
    column: $table.pieceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tagOptionId => $composableBuilder(
    column: $table.tagOptionId,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PieceTagsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PieceTagsTable> {
  $$PieceTagsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get pieceId =>
      $composableBuilder(column: $table.pieceId, builder: (column) => column);

  GeneratedColumn<String> get tagOptionId => $composableBuilder(
    column: $table.tagOptionId,
    builder: (column) => column,
  );
}

class $$PieceTagsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PieceTagsTable,
          PieceTag,
          $$PieceTagsTableFilterComposer,
          $$PieceTagsTableOrderingComposer,
          $$PieceTagsTableAnnotationComposer,
          $$PieceTagsTableCreateCompanionBuilder,
          $$PieceTagsTableUpdateCompanionBuilder,
          (PieceTag, BaseReferences<_$AppDatabase, $PieceTagsTable, PieceTag>),
          PieceTag,
          PrefetchHooks Function()
        > {
  $$PieceTagsTableTableManager(_$AppDatabase db, $PieceTagsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PieceTagsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PieceTagsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PieceTagsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> pieceId = const Value.absent(),
                Value<String> tagOptionId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PieceTagsCompanion(
                id: id,
                pieceId: pieceId,
                tagOptionId: tagOptionId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String pieceId,
                required String tagOptionId,
                Value<int> rowid = const Value.absent(),
              }) => PieceTagsCompanion.insert(
                id: id,
                pieceId: pieceId,
                tagOptionId: tagOptionId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PieceTagsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PieceTagsTable,
      PieceTag,
      $$PieceTagsTableFilterComposer,
      $$PieceTagsTableOrderingComposer,
      $$PieceTagsTableAnnotationComposer,
      $$PieceTagsTableCreateCompanionBuilder,
      $$PieceTagsTableUpdateCompanionBuilder,
      (PieceTag, BaseReferences<_$AppDatabase, $PieceTagsTable, PieceTag>),
      PieceTag,
      PrefetchHooks Function()
    >;
typedef $$DeletedJunctionsTableCreateCompanionBuilder =
    DeletedJunctionsCompanion Function({
      required String id,
      required String junctionType,
      required String pieceId,
      required String optionId,
      required DateTime deletedAt,
      Value<int> rowid,
    });
typedef $$DeletedJunctionsTableUpdateCompanionBuilder =
    DeletedJunctionsCompanion Function({
      Value<String> id,
      Value<String> junctionType,
      Value<String> pieceId,
      Value<String> optionId,
      Value<DateTime> deletedAt,
      Value<int> rowid,
    });

class $$DeletedJunctionsTableFilterComposer
    extends Composer<_$AppDatabase, $DeletedJunctionsTable> {
  $$DeletedJunctionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get junctionType => $composableBuilder(
    column: $table.junctionType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pieceId => $composableBuilder(
    column: $table.pieceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get optionId => $composableBuilder(
    column: $table.optionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DeletedJunctionsTableOrderingComposer
    extends Composer<_$AppDatabase, $DeletedJunctionsTable> {
  $$DeletedJunctionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get junctionType => $composableBuilder(
    column: $table.junctionType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pieceId => $composableBuilder(
    column: $table.pieceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get optionId => $composableBuilder(
    column: $table.optionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DeletedJunctionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $DeletedJunctionsTable> {
  $$DeletedJunctionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get junctionType => $composableBuilder(
    column: $table.junctionType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get pieceId =>
      $composableBuilder(column: $table.pieceId, builder: (column) => column);

  GeneratedColumn<String> get optionId =>
      $composableBuilder(column: $table.optionId, builder: (column) => column);

  GeneratedColumn<DateTime> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);
}

class $$DeletedJunctionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DeletedJunctionsTable,
          DeletedJunction,
          $$DeletedJunctionsTableFilterComposer,
          $$DeletedJunctionsTableOrderingComposer,
          $$DeletedJunctionsTableAnnotationComposer,
          $$DeletedJunctionsTableCreateCompanionBuilder,
          $$DeletedJunctionsTableUpdateCompanionBuilder,
          (
            DeletedJunction,
            BaseReferences<
              _$AppDatabase,
              $DeletedJunctionsTable,
              DeletedJunction
            >,
          ),
          DeletedJunction,
          PrefetchHooks Function()
        > {
  $$DeletedJunctionsTableTableManager(
    _$AppDatabase db,
    $DeletedJunctionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DeletedJunctionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DeletedJunctionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DeletedJunctionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> junctionType = const Value.absent(),
                Value<String> pieceId = const Value.absent(),
                Value<String> optionId = const Value.absent(),
                Value<DateTime> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DeletedJunctionsCompanion(
                id: id,
                junctionType: junctionType,
                pieceId: pieceId,
                optionId: optionId,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String junctionType,
                required String pieceId,
                required String optionId,
                required DateTime deletedAt,
                Value<int> rowid = const Value.absent(),
              }) => DeletedJunctionsCompanion.insert(
                id: id,
                junctionType: junctionType,
                pieceId: pieceId,
                optionId: optionId,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DeletedJunctionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DeletedJunctionsTable,
      DeletedJunction,
      $$DeletedJunctionsTableFilterComposer,
      $$DeletedJunctionsTableOrderingComposer,
      $$DeletedJunctionsTableAnnotationComposer,
      $$DeletedJunctionsTableCreateCompanionBuilder,
      $$DeletedJunctionsTableUpdateCompanionBuilder,
      (
        DeletedJunction,
        BaseReferences<_$AppDatabase, $DeletedJunctionsTable, DeletedJunction>,
      ),
      DeletedJunction,
      PrefetchHooks Function()
    >;
typedef $$PhotoBackupStatesTableCreateCompanionBuilder =
    PhotoBackupStatesCompanion Function({
      required String photoId,
      Value<String?> contentSha256,
      Value<String> state,
      Value<int> attemptCount,
      Value<DateTime?> nextRetryAt,
      Value<String?> lastErrorCode,
      Value<DateTime?> lastVerifiedAt,
      Value<String?> localBackupState,
      Value<DateTime?> localBackupVerifiedAt,
      Value<int> rowid,
    });
typedef $$PhotoBackupStatesTableUpdateCompanionBuilder =
    PhotoBackupStatesCompanion Function({
      Value<String> photoId,
      Value<String?> contentSha256,
      Value<String> state,
      Value<int> attemptCount,
      Value<DateTime?> nextRetryAt,
      Value<String?> lastErrorCode,
      Value<DateTime?> lastVerifiedAt,
      Value<String?> localBackupState,
      Value<DateTime?> localBackupVerifiedAt,
      Value<int> rowid,
    });

class $$PhotoBackupStatesTableFilterComposer
    extends Composer<_$AppDatabase, $PhotoBackupStatesTable> {
  $$PhotoBackupStatesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get photoId => $composableBuilder(
    column: $table.photoId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contentSha256 => $composableBuilder(
    column: $table.contentSha256,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get attemptCount => $composableBuilder(
    column: $table.attemptCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get nextRetryAt => $composableBuilder(
    column: $table.nextRetryAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastErrorCode => $composableBuilder(
    column: $table.lastErrorCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastVerifiedAt => $composableBuilder(
    column: $table.lastVerifiedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get localBackupState => $composableBuilder(
    column: $table.localBackupState,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get localBackupVerifiedAt => $composableBuilder(
    column: $table.localBackupVerifiedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PhotoBackupStatesTableOrderingComposer
    extends Composer<_$AppDatabase, $PhotoBackupStatesTable> {
  $$PhotoBackupStatesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get photoId => $composableBuilder(
    column: $table.photoId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contentSha256 => $composableBuilder(
    column: $table.contentSha256,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get attemptCount => $composableBuilder(
    column: $table.attemptCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get nextRetryAt => $composableBuilder(
    column: $table.nextRetryAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastErrorCode => $composableBuilder(
    column: $table.lastErrorCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastVerifiedAt => $composableBuilder(
    column: $table.lastVerifiedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get localBackupState => $composableBuilder(
    column: $table.localBackupState,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get localBackupVerifiedAt => $composableBuilder(
    column: $table.localBackupVerifiedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PhotoBackupStatesTableAnnotationComposer
    extends Composer<_$AppDatabase, $PhotoBackupStatesTable> {
  $$PhotoBackupStatesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get photoId =>
      $composableBuilder(column: $table.photoId, builder: (column) => column);

  GeneratedColumn<String> get contentSha256 => $composableBuilder(
    column: $table.contentSha256,
    builder: (column) => column,
  );

  GeneratedColumn<String> get state =>
      $composableBuilder(column: $table.state, builder: (column) => column);

  GeneratedColumn<int> get attemptCount => $composableBuilder(
    column: $table.attemptCount,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get nextRetryAt => $composableBuilder(
    column: $table.nextRetryAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastErrorCode => $composableBuilder(
    column: $table.lastErrorCode,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get lastVerifiedAt => $composableBuilder(
    column: $table.lastVerifiedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get localBackupState => $composableBuilder(
    column: $table.localBackupState,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get localBackupVerifiedAt => $composableBuilder(
    column: $table.localBackupVerifiedAt,
    builder: (column) => column,
  );
}

class $$PhotoBackupStatesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PhotoBackupStatesTable,
          PhotoBackupState,
          $$PhotoBackupStatesTableFilterComposer,
          $$PhotoBackupStatesTableOrderingComposer,
          $$PhotoBackupStatesTableAnnotationComposer,
          $$PhotoBackupStatesTableCreateCompanionBuilder,
          $$PhotoBackupStatesTableUpdateCompanionBuilder,
          (
            PhotoBackupState,
            BaseReferences<
              _$AppDatabase,
              $PhotoBackupStatesTable,
              PhotoBackupState
            >,
          ),
          PhotoBackupState,
          PrefetchHooks Function()
        > {
  $$PhotoBackupStatesTableTableManager(
    _$AppDatabase db,
    $PhotoBackupStatesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PhotoBackupStatesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PhotoBackupStatesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PhotoBackupStatesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> photoId = const Value.absent(),
                Value<String?> contentSha256 = const Value.absent(),
                Value<String> state = const Value.absent(),
                Value<int> attemptCount = const Value.absent(),
                Value<DateTime?> nextRetryAt = const Value.absent(),
                Value<String?> lastErrorCode = const Value.absent(),
                Value<DateTime?> lastVerifiedAt = const Value.absent(),
                Value<String?> localBackupState = const Value.absent(),
                Value<DateTime?> localBackupVerifiedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PhotoBackupStatesCompanion(
                photoId: photoId,
                contentSha256: contentSha256,
                state: state,
                attemptCount: attemptCount,
                nextRetryAt: nextRetryAt,
                lastErrorCode: lastErrorCode,
                lastVerifiedAt: lastVerifiedAt,
                localBackupState: localBackupState,
                localBackupVerifiedAt: localBackupVerifiedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String photoId,
                Value<String?> contentSha256 = const Value.absent(),
                Value<String> state = const Value.absent(),
                Value<int> attemptCount = const Value.absent(),
                Value<DateTime?> nextRetryAt = const Value.absent(),
                Value<String?> lastErrorCode = const Value.absent(),
                Value<DateTime?> lastVerifiedAt = const Value.absent(),
                Value<String?> localBackupState = const Value.absent(),
                Value<DateTime?> localBackupVerifiedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PhotoBackupStatesCompanion.insert(
                photoId: photoId,
                contentSha256: contentSha256,
                state: state,
                attemptCount: attemptCount,
                nextRetryAt: nextRetryAt,
                lastErrorCode: lastErrorCode,
                lastVerifiedAt: lastVerifiedAt,
                localBackupState: localBackupState,
                localBackupVerifiedAt: localBackupVerifiedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PhotoBackupStatesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PhotoBackupStatesTable,
      PhotoBackupState,
      $$PhotoBackupStatesTableFilterComposer,
      $$PhotoBackupStatesTableOrderingComposer,
      $$PhotoBackupStatesTableAnnotationComposer,
      $$PhotoBackupStatesTableCreateCompanionBuilder,
      $$PhotoBackupStatesTableUpdateCompanionBuilder,
      (
        PhotoBackupState,
        BaseReferences<
          _$AppDatabase,
          $PhotoBackupStatesTable,
          PhotoBackupState
        >,
      ),
      PhotoBackupState,
      PrefetchHooks Function()
    >;
typedef $$PieceTrashTableCreateCompanionBuilder =
    PieceTrashCompanion Function({
      required String pieceId,
      required DateTime trashedAt,
      required DateTime expiresAt,
      Value<int> rowid,
    });
typedef $$PieceTrashTableUpdateCompanionBuilder =
    PieceTrashCompanion Function({
      Value<String> pieceId,
      Value<DateTime> trashedAt,
      Value<DateTime> expiresAt,
      Value<int> rowid,
    });

class $$PieceTrashTableFilterComposer
    extends Composer<_$AppDatabase, $PieceTrashTable> {
  $$PieceTrashTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get pieceId => $composableBuilder(
    column: $table.pieceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get trashedAt => $composableBuilder(
    column: $table.trashedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get expiresAt => $composableBuilder(
    column: $table.expiresAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PieceTrashTableOrderingComposer
    extends Composer<_$AppDatabase, $PieceTrashTable> {
  $$PieceTrashTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get pieceId => $composableBuilder(
    column: $table.pieceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get trashedAt => $composableBuilder(
    column: $table.trashedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get expiresAt => $composableBuilder(
    column: $table.expiresAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PieceTrashTableAnnotationComposer
    extends Composer<_$AppDatabase, $PieceTrashTable> {
  $$PieceTrashTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get pieceId =>
      $composableBuilder(column: $table.pieceId, builder: (column) => column);

  GeneratedColumn<DateTime> get trashedAt =>
      $composableBuilder(column: $table.trashedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get expiresAt =>
      $composableBuilder(column: $table.expiresAt, builder: (column) => column);
}

class $$PieceTrashTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PieceTrashTable,
          PieceTrashData,
          $$PieceTrashTableFilterComposer,
          $$PieceTrashTableOrderingComposer,
          $$PieceTrashTableAnnotationComposer,
          $$PieceTrashTableCreateCompanionBuilder,
          $$PieceTrashTableUpdateCompanionBuilder,
          (
            PieceTrashData,
            BaseReferences<_$AppDatabase, $PieceTrashTable, PieceTrashData>,
          ),
          PieceTrashData,
          PrefetchHooks Function()
        > {
  $$PieceTrashTableTableManager(_$AppDatabase db, $PieceTrashTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PieceTrashTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PieceTrashTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PieceTrashTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> pieceId = const Value.absent(),
                Value<DateTime> trashedAt = const Value.absent(),
                Value<DateTime> expiresAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PieceTrashCompanion(
                pieceId: pieceId,
                trashedAt: trashedAt,
                expiresAt: expiresAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String pieceId,
                required DateTime trashedAt,
                required DateTime expiresAt,
                Value<int> rowid = const Value.absent(),
              }) => PieceTrashCompanion.insert(
                pieceId: pieceId,
                trashedAt: trashedAt,
                expiresAt: expiresAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PieceTrashTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PieceTrashTable,
      PieceTrashData,
      $$PieceTrashTableFilterComposer,
      $$PieceTrashTableOrderingComposer,
      $$PieceTrashTableAnnotationComposer,
      $$PieceTrashTableCreateCompanionBuilder,
      $$PieceTrashTableUpdateCompanionBuilder,
      (
        PieceTrashData,
        BaseReferences<_$AppDatabase, $PieceTrashTable, PieceTrashData>,
      ),
      PieceTrashData,
      PrefetchHooks Function()
    >;
typedef $$PhotoTrashTableCreateCompanionBuilder =
    PhotoTrashCompanion Function({
      required String photoId,
      required String pieceId,
      required DateTime trashedAt,
      required DateTime expiresAt,
      Value<int> rowid,
    });
typedef $$PhotoTrashTableUpdateCompanionBuilder =
    PhotoTrashCompanion Function({
      Value<String> photoId,
      Value<String> pieceId,
      Value<DateTime> trashedAt,
      Value<DateTime> expiresAt,
      Value<int> rowid,
    });

class $$PhotoTrashTableFilterComposer
    extends Composer<_$AppDatabase, $PhotoTrashTable> {
  $$PhotoTrashTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get photoId => $composableBuilder(
    column: $table.photoId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pieceId => $composableBuilder(
    column: $table.pieceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get trashedAt => $composableBuilder(
    column: $table.trashedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get expiresAt => $composableBuilder(
    column: $table.expiresAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PhotoTrashTableOrderingComposer
    extends Composer<_$AppDatabase, $PhotoTrashTable> {
  $$PhotoTrashTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get photoId => $composableBuilder(
    column: $table.photoId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pieceId => $composableBuilder(
    column: $table.pieceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get trashedAt => $composableBuilder(
    column: $table.trashedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get expiresAt => $composableBuilder(
    column: $table.expiresAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PhotoTrashTableAnnotationComposer
    extends Composer<_$AppDatabase, $PhotoTrashTable> {
  $$PhotoTrashTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get photoId =>
      $composableBuilder(column: $table.photoId, builder: (column) => column);

  GeneratedColumn<String> get pieceId =>
      $composableBuilder(column: $table.pieceId, builder: (column) => column);

  GeneratedColumn<DateTime> get trashedAt =>
      $composableBuilder(column: $table.trashedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get expiresAt =>
      $composableBuilder(column: $table.expiresAt, builder: (column) => column);
}

class $$PhotoTrashTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PhotoTrashTable,
          PhotoTrashData,
          $$PhotoTrashTableFilterComposer,
          $$PhotoTrashTableOrderingComposer,
          $$PhotoTrashTableAnnotationComposer,
          $$PhotoTrashTableCreateCompanionBuilder,
          $$PhotoTrashTableUpdateCompanionBuilder,
          (
            PhotoTrashData,
            BaseReferences<_$AppDatabase, $PhotoTrashTable, PhotoTrashData>,
          ),
          PhotoTrashData,
          PrefetchHooks Function()
        > {
  $$PhotoTrashTableTableManager(_$AppDatabase db, $PhotoTrashTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PhotoTrashTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PhotoTrashTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PhotoTrashTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> photoId = const Value.absent(),
                Value<String> pieceId = const Value.absent(),
                Value<DateTime> trashedAt = const Value.absent(),
                Value<DateTime> expiresAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PhotoTrashCompanion(
                photoId: photoId,
                pieceId: pieceId,
                trashedAt: trashedAt,
                expiresAt: expiresAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String photoId,
                required String pieceId,
                required DateTime trashedAt,
                required DateTime expiresAt,
                Value<int> rowid = const Value.absent(),
              }) => PhotoTrashCompanion.insert(
                photoId: photoId,
                pieceId: pieceId,
                trashedAt: trashedAt,
                expiresAt: expiresAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PhotoTrashTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PhotoTrashTable,
      PhotoTrashData,
      $$PhotoTrashTableFilterComposer,
      $$PhotoTrashTableOrderingComposer,
      $$PhotoTrashTableAnnotationComposer,
      $$PhotoTrashTableCreateCompanionBuilder,
      $$PhotoTrashTableUpdateCompanionBuilder,
      (
        PhotoTrashData,
        BaseReferences<_$AppDatabase, $PhotoTrashTable, PhotoTrashData>,
      ),
      PhotoTrashData,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$PiecesTableTableManager get pieces =>
      $$PiecesTableTableManager(_db, _db.pieces);
  $$PhotosTableTableManager get photos =>
      $$PhotosTableTableManager(_db, _db.photos);
  $$ClayOptionsTableTableManager get clayOptions =>
      $$ClayOptionsTableTableManager(_db, _db.clayOptions);
  $$GlazeOptionsTableTableManager get glazeOptions =>
      $$GlazeOptionsTableTableManager(_db, _db.glazeOptions);
  $$PieceGlazesTableTableManager get pieceGlazes =>
      $$PieceGlazesTableTableManager(_db, _db.pieceGlazes);
  $$TagOptionsTableTableManager get tagOptions =>
      $$TagOptionsTableTableManager(_db, _db.tagOptions);
  $$PieceTagsTableTableManager get pieceTags =>
      $$PieceTagsTableTableManager(_db, _db.pieceTags);
  $$DeletedJunctionsTableTableManager get deletedJunctions =>
      $$DeletedJunctionsTableTableManager(_db, _db.deletedJunctions);
  $$PhotoBackupStatesTableTableManager get photoBackupStates =>
      $$PhotoBackupStatesTableTableManager(_db, _db.photoBackupStates);
  $$PieceTrashTableTableManager get pieceTrash =>
      $$PieceTrashTableTableManager(_db, _db.pieceTrash);
  $$PhotoTrashTableTableManager get photoTrash =>
      $$PhotoTrashTableTableManager(_db, _db.photoTrash);
}
