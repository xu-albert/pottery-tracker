import 'dart:typed_data';
import 'package:pottery_tracker/database/database.dart';
import 'package:pottery_tracker/database/daos/pieces_dao.dart';

/// Builds a synthetic valid JPEG payload (> 100 bytes, starting with SOI
/// `0xFF 0xD8` and ending with EOI `0xFF 0xD9`) for upload and migration tests.
Uint8List makeValidJpegBytes({int length = 160, int seed = 0}) {
  assert(length > 100);
  final bytes = Uint8List(length);
  bytes[0] = 0xFF;
  bytes[1] = 0xD8;
  bytes[2] = 0xFF;
  bytes[3] = 0xE0;
  for (var i = 4; i < length - 2; i++) {
    bytes[i] = (i + seed) & 0xFF;
  }
  bytes[length - 2] = 0xFF;
  bytes[length - 1] = 0xD9;
  return bytes;
}

Piece makePiece({
  String id = 'piece-1',
  String? title = 'Test Piece',
  String? stage,
  String? clayType,
  String? glazes,
  String? tags,
  String? notes,
  String? coverPhotoId,
  bool isArchived = false,
  DateTime? displayDate,
  DateTime? createdAt,
  DateTime? updatedAt,
}) {
  final now = DateTime(2025, 1, 1);
  return Piece(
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
    createdAt: createdAt ?? now,
    updatedAt: updatedAt ?? now,
  );
}

Photo makePhoto({
  String id = 'photo-1',
  String pieceId = 'piece-1',
  String localPath = '/tmp/test_photo.jpg',
  String? thumbnailPath = '/tmp/test_photo_thumb.jpg',
  String? cloudUrl,
  DateTime? dateTaken,
  DateTime? createdAt,
  int sortOrder = 0,
}) {
  final now = DateTime(2025, 1, 1);
  return Photo(
    id: id,
    pieceId: pieceId,
    localPath: localPath,
    thumbnailPath: thumbnailPath,
    cloudUrl: cloudUrl,
    dateTaken: dateTaken ?? now,
    createdAt: createdAt ?? now,
    sortOrder: sortOrder,
  );
}

PieceWithCover makePieceWithCover({Piece? piece, Photo? coverPhoto}) {
  return PieceWithCover(piece: piece ?? makePiece(), coverPhoto: coverPhoto);
}
