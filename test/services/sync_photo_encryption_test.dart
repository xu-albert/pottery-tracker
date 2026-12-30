import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage_mocks/firebase_storage_mocks.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pottery_tracker/database/database.dart';
import 'package:pottery_tracker/services/encryption_key_service.dart';
import 'package:pottery_tracker/services/image_service.dart';
import 'package:pottery_tracker/services/photo_encryption_service.dart';
import 'package:pottery_tracker/services/photo_paths.dart';
import 'package:pottery_tracker/services/sync_queue.dart';
import 'package:pottery_tracker/services/sync_service.dart';
import 'package:pottery_tracker/widgets/encrypted_file_image.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const uid = 'user-enc-1';
  const masterKey = 'a1b2c3d4e5f6g7h8i9j0k1l2m3n4o5p6';
  const otherKey = 'z9y8x7w6v5u4t3s2r1q0p9o8n7m6l5k4';

  late Directory tempDir;
  late AppDatabase db;
  late FakeFirebaseFirestore firestore;
  late MockFirebaseStorage storage;
  late PhotoEncryptionService photoEncryption;
  late PhotoPaths photoPaths;

  final sampleJpeg = Uint8List.fromList([
    0xFF,
    0xD8,
    0xFF,
    0xE0,
    ...List.generate(256, (i) => i & 0xFF),
    0xFF,
    0xD9,
  ]);
  final sampleThumb = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 7, 8, 9]);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('pt_sync_photo_enc_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (MethodCall methodCall) async {
            if (methodCall.method == 'getApplicationDocumentsDirectory' ||
                methodCall.method == 'getTemporaryDirectory') {
              return tempDir.path;
            }
            return null;
          },
        );
    db = AppDatabase.forTesting(NativeDatabase.memory());
    firestore = FakeFirebaseFirestore();
    storage = MockFirebaseStorage();
    photoEncryption = PhotoEncryptionService(masterKey: masterKey);
    photoPaths = PhotoPaths(tempDir.path);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    await db.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<void> seedPieceAndPhoto({
    String pieceId = 'piece-1',
    String photoId = 'photo-1',
    String? cloudUrl,
  }) async {
    final now = DateTime.utc(2026, 8, 18);
    await db.piecesDao.insertPiece(
      PiecesCompanion.insert(id: pieceId, createdAt: now, updatedAt: now),
    );
    await db.photosDao.insertPhoto(
      PhotosCompanion.insert(
        id: photoId,
        pieceId: pieceId,
        localPath: PhotoPaths.relativeMainPath(pieceId, photoId),
        thumbnailPath: Value(
          PhotoPaths.relativeThumbnailPath(pieceId, photoId),
        ),
        dateTaken: now,
        createdAt: now,
        cloudUrl: Value(cloudUrl),
      ),
    );
  }

  test('uploadPhotoFile decrypts encrypted local file before uploading JPEG '
      'bytes to Cloud Storage', () async {
    await seedPieceAndPhoto();
    final mainFile = photoPaths.mainFile('piece-1', 'photo-1');
    mainFile.parent.createSync(recursive: true);
    mainFile.writeAsBytesSync(photoEncryption.encrypt(sampleJpeg));

    final sync = SyncService(
      db,
      firestore,
      storage,
      photoPaths: photoPaths,
      photoEncryption: photoEncryption,
    );

    await sync.uploadPhotoFile(uid, 'photo-1');

    // Cloud Storage receives decrypted JPEG bytes, not PTE1 ciphertext.
    final remoteRef = storage.ref(
      SyncService.photoStoragePath(uid, 'piece-1', 'photo-1'),
    );
    final uploaded = await remoteRef.getData();
    expect(uploaded, equals(sampleJpeg));
    expect(PhotoEncryptionService.isEncryptedBytes(uploaded!), isFalse);

    // Local file remains encrypted on disk.
    expect(PhotoEncryptionService.isEncryptedFileSync(mainFile), isTrue);
  });

  test('downloadMissingPhotos writes downloaded photo and thumbnail encrypted '
      'at rest', () async {
    final remotePath = SyncService.photoStoragePath(uid, 'piece-1', 'photo-1');
    final remoteRef = storage.ref(remotePath);
    await remoteRef.putData(sampleJpeg);
    final url = await remoteRef.getDownloadURL();
    await seedPieceAndPhoto(cloudUrl: url);

    final sync = SyncService(
      db,
      firestore,
      storage,
      photoPaths: photoPaths,
      photoEncryption: photoEncryption,
      compress:
          (
            _, {
            int quality = 60,
            int minWidth = 300,
            int minHeight = 300,
          }) async => sampleThumb,
    );

    await sync.pullChangedSince(uid);

    final mainFile = photoPaths.mainFile('piece-1', 'photo-1');
    final thumbFile = photoPaths.thumbnailFile('piece-1', 'photo-1');
    expect(mainFile.existsSync(), isTrue);
    expect(thumbFile.existsSync(), isTrue);
    expect(PhotoEncryptionService.isEncryptedFileSync(mainFile), isTrue);
    expect(PhotoEncryptionService.isEncryptedFileSync(thumbFile), isTrue);
    expect(await photoEncryption.readPhotoBytes(mainFile), equals(sampleJpeg));
    expect(
      await photoEncryption.readPhotoBytes(thumbFile),
      equals(sampleThumb),
    );
  });

  test('downloadMissingPhotos re-downloads a local photo encrypted with a '
      'wrong key and heals it under the active key', () async {
    final remotePath = SyncService.photoStoragePath(uid, 'piece-1', 'photo-1');
    final remoteRef = storage.ref(remotePath);
    await remoteRef.putData(sampleJpeg);
    final url = await remoteRef.getDownloadURL();
    await seedPieceAndPhoto(cloudUrl: url);

    // Plant a file encrypted under another device's key.
    final wrongEnc = PhotoEncryptionService(masterKey: otherKey);
    final mainFile = photoPaths.mainFile('piece-1', 'photo-1');
    mainFile.parent.createSync(recursive: true);
    mainFile.writeAsBytesSync(wrongEnc.encrypt(sampleJpeg));
    expect(photoEncryption.canReadFileSync(mainFile), isFalse);

    final sync = SyncService(
      db,
      firestore,
      storage,
      photoPaths: photoPaths,
      photoEncryption: photoEncryption,
      compress:
          (
            _, {
            int quality = 60,
            int minWidth = 300,
            int minHeight = 300,
          }) async => sampleThumb,
    );

    await sync.pullChangedSince(uid);

    expect(photoEncryption.canReadFileSync(mainFile), isTrue);
    expect(await photoEncryption.readPhotoBytes(mainFile), equals(sampleJpeg));
  });

  test('downloadMissingPhotos heals a 0-byte local main photo from Cloud '
      'Storage and encrypts it at rest', () async {
    final remotePath = SyncService.photoStoragePath(uid, 'piece-1', 'photo-1');
    final remoteRef = storage.ref(remotePath);
    await remoteRef.putData(sampleJpeg);
    final url = await remoteRef.getDownloadURL();
    await seedPieceAndPhoto(cloudUrl: url);

    final mainFile = photoPaths.mainFile('piece-1', 'photo-1');
    mainFile.parent.createSync(recursive: true);
    mainFile.writeAsBytesSync(const []);
    expect(mainFile.lengthSync(), 0);
    expect(photoEncryption.canReadFileSync(mainFile), isFalse);

    final sync = SyncService(
      db,
      firestore,
      storage,
      photoPaths: photoPaths,
      photoEncryption: photoEncryption,
      compress:
          (
            _, {
            int quality = 60,
            int minWidth = 300,
            int minHeight = 300,
          }) async => sampleThumb,
    );

    await sync.pullChangedSince(uid);

    expect(photoEncryption.canReadFileSync(mainFile), isTrue);
    expect(PhotoEncryptionService.isEncryptedFileSync(mainFile), isTrue);
    expect(await photoEncryption.readPhotoBytes(mainFile), equals(sampleJpeg));
    final thumbFile = photoPaths.thumbnailFile('piece-1', 'photo-1');
    expect(photoEncryption.canReadFileSync(thumbFile), isTrue);
    expect(
      await photoEncryption.readPhotoBytes(thumbFile),
      equals(sampleThumb),
    );
  });

  test('repairPresentLocalPhoto regenerates a 0-byte local thumbnail from an '
      'intact encrypted main photo', () async {
    final remotePath = SyncService.photoStoragePath(uid, 'piece-1', 'photo-1');
    final remoteRef = storage.ref(remotePath);
    await remoteRef.putData(sampleJpeg);
    final url = await remoteRef.getDownloadURL();
    await seedPieceAndPhoto(cloudUrl: url);

    final mainFile = photoPaths.mainFile('piece-1', 'photo-1');
    mainFile.parent.createSync(recursive: true);
    mainFile.writeAsBytesSync(photoEncryption.encrypt(sampleJpeg));
    final thumbFile = photoPaths.thumbnailFile('piece-1', 'photo-1')
      ..writeAsBytesSync(const []);
    expect(photoEncryption.canReadFileSync(thumbFile), isFalse);

    final sync = SyncService(
      db,
      firestore,
      storage,
      photoPaths: photoPaths,
      photoEncryption: photoEncryption,
      compress:
          (
            _, {
            int quality = 60,
            int minWidth = 300,
            int minHeight = 300,
          }) async => sampleThumb,
    );

    await sync.pullChangedSince(uid);

    expect(photoEncryption.canReadFileSync(thumbFile), isTrue);
    expect(PhotoEncryptionService.isEncryptedFileSync(thumbFile), isTrue);
    expect(
      await photoEncryption.readPhotoBytes(thumbFile),
      equals(sampleThumb),
    );
  });

  test('uploadPhotoFile, fullUploadEntries, and pendingPhotoUploadIds skip '
      '0-byte and wrong-key PTE1 files so orphaned Cloud Storage backups are '
      'never overwritten before healing', () async {
    final remotePath = SyncService.photoStoragePath(uid, 'piece-1', 'photo-1');
    final remoteRef = storage.ref(remotePath);
    await remoteRef.putData(sampleJpeg);
    await seedPieceAndPhoto(
      pieceId: 'piece-1',
      photoId: 'photo-1',
      cloudUrl: null,
    );
    await seedPieceAndPhoto(
      pieceId: 'piece-2',
      photoId: 'photo-2',
      cloudUrl: null,
    );

    final emptyMain = photoPaths.mainFile('piece-1', 'photo-1')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(const []);
    final wrongEnc = PhotoEncryptionService(masterKey: otherKey);
    final wrongMain = photoPaths.mainFile('piece-2', 'photo-2')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(wrongEnc.encrypt(sampleJpeg));

    final sync = SyncService(
      db,
      firestore,
      storage,
      photoPaths: photoPaths,
      photoEncryption: photoEncryption,
      compress:
          (
            _, {
            int quality = 60,
            int minWidth = 300,
            int minHeight = 300,
          }) async => sampleThumb,
    );

    expect(await sync.pendingPhotoUploadIds(), isEmpty);
    final fullEntries = await sync.fullUploadEntries(uid);
    expect(
      fullEntries.where((e) => e.operation == SyncOperation.pushPhotoFile),
      isEmpty,
    );

    // Calling uploadPhotoFile directly must not overwrite Storage or throw.
    await sync.uploadPhotoFile(uid, 'photo-1');
    await sync.uploadPhotoFile(uid, 'photo-2');
    expect(await remoteRef.getData(), equals(sampleJpeg));
    expect(wrongMain.existsSync(), isTrue);

    // Pulling heals the 0-byte photo from the intact canonical Storage object.
    await sync.pullChangedSince(uid);
    expect(photoEncryption.canReadFileSync(emptyMain), isTrue);
    expect(await photoEncryption.readPhotoBytes(emptyMain), equals(sampleJpeg));
  });

  test('downloadMissingPhotos rejects empty 0-byte Cloud Storage downloads '
      'without writing an unreadable PTE1 envelope', () async {
    final remotePath = SyncService.photoStoragePath(uid, 'piece-1', 'photo-1');
    final remoteRef = storage.ref(remotePath);
    await remoteRef.putData(Uint8List(0));
    final url = await remoteRef.getDownloadURL();
    await seedPieceAndPhoto(cloudUrl: url);

    final sync = SyncService(
      db,
      firestore,
      storage,
      photoPaths: photoPaths,
      photoEncryption: photoEncryption,
    );

    await sync.pullChangedSince(uid);

    final mainFile = photoPaths.mainFile('piece-1', 'photo-1');
    expect(mainFile.existsSync(), isFalse);
  });

  test('repairPresentLocalPhoto clears thumbnailPath when regenerating a '
      '0-byte thumbnail fails', () async {
    await seedPieceAndPhoto(cloudUrl: 'https://example.com/photo-1.jpg');
    final mainFile = photoPaths.mainFile('piece-1', 'photo-1')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(photoEncryption.encrypt(sampleJpeg));
    photoPaths.thumbnailFile('piece-1', 'photo-1').writeAsBytesSync(const []);
    expect(mainFile.existsSync(), isTrue);

    final sync = SyncService(
      db,
      firestore,
      storage,
      photoPaths: photoPaths,
      photoEncryption: photoEncryption,
      compress:
          (
            _, {
            int quality = 60,
            int minWidth = 300,
            int minHeight = 300,
          }) async => Uint8List(0),
    );

    await sync.pullChangedSince(uid);

    final row = await db.photosDao.getPhotoById('photo-1');
    expect(row!.thumbnailPath, isNull);
  });

  test('in-place healing invalidates EncryptedFileImage equality and '
      'thumbnail regeneration re-emits on Drift photo streams', () async {
    final remotePath = SyncService.photoStoragePath(uid, 'piece-1', 'photo-1');
    final remoteRef = storage.ref(remotePath);
    await remoteRef.putData(sampleJpeg);
    final url = await remoteRef.getDownloadURL();
    await seedPieceAndPhoto(cloudUrl: url);

    // 1. Same-size wrong-key PTE1 main file healed in place by _downloadPhoto.
    final wrongEnc = PhotoEncryptionService(masterKey: otherKey);
    final mainFile = photoPaths.mainFile('piece-1', 'photo-1')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(wrongEnc.encrypt(sampleJpeg));
    final preHealModified = mainFile.lastModifiedSync();
    final beforeHeal = EncryptedFileImage(
      mainFile,
      encryption: photoEncryption,
    );

    final sync = SyncService(
      db,
      firestore,
      storage,
      photoPaths: photoPaths,
      photoEncryption: photoEncryption,
      compress:
          (
            _, {
            int quality = 60,
            int minWidth = 300,
            int minHeight = 300,
          }) async => sampleThumb,
    );

    await sync.pullChangedSince(uid);

    // Pin mtime back to its pre-heal value so equality must break via
    // EncryptedFileImage.invalidatePath rather than timestamp drift alone.
    mainFile.setLastModifiedSync(preHealModified);
    final afterHeal = EncryptedFileImage(mainFile, encryption: photoEncryption);
    expect(afterHeal, isNot(equals(beforeHeal)));

    // 2. Replacing a 0-byte thumbnail in place triggers a Drift stream emission.
    final thumbFile = photoPaths.thumbnailFile('piece-1', 'photo-1')
      ..writeAsBytesSync(const []);
    final beforeThumbHeal = EncryptedFileImage(
      thumbFile,
      encryption: photoEncryption,
    );
    final emissions = <List<Photo>>[];
    final sub = db.photosDao
        .watchPhotosForPiece('piece-1')
        .listen(emissions.add);
    addTearDown(sub.cancel);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final countBefore = emissions.length;

    await sync.pullChangedSince(uid);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(emissions.length, greaterThan(countBefore));
    final afterThumbHeal = EncryptedFileImage(
      thumbFile,
      encryption: photoEncryption,
    );
    expect(afterThumbHeal, isNot(equals(beforeThumbHeal)));
  });

  test('repairPresentLocalPhoto decrypts main file to regenerate missing '
      'thumbnail and stores thumbnail encrypted', () async {
    final remotePath = SyncService.photoStoragePath(uid, 'piece-1', 'photo-1');
    final remoteRef = storage.ref(remotePath);
    await remoteRef.putData(sampleJpeg);
    final url = await remoteRef.getDownloadURL();
    await seedPieceAndPhoto(cloudUrl: url);

    final mainFile = photoPaths.mainFile('piece-1', 'photo-1');
    mainFile.parent.createSync(recursive: true);
    mainFile.writeAsBytesSync(photoEncryption.encrypt(sampleJpeg));

    Uint8List? bytesPassedToCompress;
    final sync = SyncService(
      db,
      firestore,
      storage,
      photoPaths: photoPaths,
      photoEncryption: photoEncryption,
      compress:
          (
            input, {
            int quality = 60,
            int minWidth = 300,
            int minHeight = 300,
          }) async {
            bytesPassedToCompress = input;
            return sampleThumb;
          },
    );

    await sync.pullChangedSince(uid);

    // Compressor must receive decrypted JPEG bytes, not ciphertext.
    expect(bytesPassedToCompress, equals(sampleJpeg));
    final thumbFile = photoPaths.thumbnailFile('piece-1', 'photo-1');
    expect(thumbFile.existsSync(), isTrue);
    expect(PhotoEncryptionService.isEncryptedFileSync(thumbFile), isTrue);
    expect(
      await photoEncryption.readPhotoBytes(thumbFile),
      equals(sampleThumb),
    );
  });

  test(
    'ImageService encrypts both main and thumbnail bytes before writing',
    () async {
      final written = <String, Uint8List>{};
      final imageService = ImageService(
        compress:
            (
              input, {
              int quality = 75,
              int minWidth = 1500,
              int minHeight = 1500,
            }) async {
              return minWidth <= 300 ? sampleThumb : sampleJpeg;
            },
        writeFile: (path, bytes) async {
          written[path] = bytes;
        },
        encryption: photoEncryption,
      );

      final result = await imageService.processImage(
        bytes: sampleJpeg,
        pieceId: 'piece-1',
      );

      expect(written.length, 2);
      final mainEntry = written.entries.firstWhere(
        (e) => e.key.endsWith('${result.photoId}.jpg'),
      );
      final thumbEntry = written.entries.firstWhere(
        (e) => e.key.endsWith('${result.photoId}_thumb.jpg'),
      );

      expect(PhotoEncryptionService.isEncryptedBytes(mainEntry.value), isTrue);
      expect(PhotoEncryptionService.isEncryptedBytes(thumbEntry.value), isTrue);
      expect(photoEncryption.decrypt(mainEntry.value), equals(sampleJpeg));
      expect(photoEncryption.decrypt(thumbEntry.value), equals(sampleThumb));
    },
  );

  test(
    'deleteLocalData rotates photo encryption key alongside DB key',
    () async {
      // Fake in-memory EncryptionKeyService key rotation test via SyncService.
      final fakeKeys = _InMemoryKeyService(masterKey);
      final beforeFingerprint = photoEncryption.keyFingerprint;

      final sync = SyncService(
        db,
        firestore,
        storage,
        keys: fakeKeys,
        photoPaths: photoPaths,
        photoEncryption: photoEncryption,
      );

      // Verify key rotation updates photoEncryption's key fingerprint.
      try {
        await sync.deleteLocalData();
      } catch (_) {
        // getApplicationDocumentsDirectory may be unavailable in pure unit test;
        // _rotateDatabaseKey still ran before or independently.
      }

      expect(fakeKeys.storedKey, isNot(equals(masterKey)));
      expect(photoEncryption.keyFingerprint, isNot(equals(beforeFingerprint)));
      // Newly encrypted payload matches a service initialized with the new key.
      final rotatedReader = PhotoEncryptionService(
        masterKey: fakeKeys.storedKey!,
      );
      final payload = photoEncryption.encrypt(sampleJpeg);
      expect(rotatedReader.decrypt(payload), equals(sampleJpeg));
    },
  );
}

class _InMemoryKeyService extends EncryptionKeyService {
  _InMemoryKeyService(this.storedKey);

  String? storedKey;

  @override
  Future<String?> readKey() async => storedKey;

  @override
  Future<void> storeKey(String key) async {
    storedKey = key;
  }
}
