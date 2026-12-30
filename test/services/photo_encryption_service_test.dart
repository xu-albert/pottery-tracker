import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pottery_tracker/services/photo_encryption_service.dart';

Uint8List _fromHex(String hex) {
  final clean = hex.replaceAll(RegExp(r'\s+'), '');
  final out = Uint8List(clean.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

void main() {
  group('PhotoEncryptionService cryptographic primitives', () {
    test('ChaCha20 matches RFC 8439 Section 2.4.2 test vector', () {
      // Security review L3: pin ChaCha20 keystream against IETF RFC 8439 §2.4.2.
      final key = _fromHex(
        '000102030405060708090a0b0c0d0e0f'
        '101112131415161718191a1b1c1d1e1f',
      );
      final nonce = _fromHex('000000000000004a00000000');
      final plaintext = Uint8List.fromList(
        utf8.encode(
          "Ladies and Gentlemen of the class of '99: "
          "If I could offer you only one tip for the future, "
          'sunscreen would be it.',
        ),
      );
      final expectedCiphertext = _fromHex(
        '6e2e359a2568f98041ba0728dd0d6981'
        'e97e7aec1d4360c20a27afccfd9fae0b'
        'f91b65c5524733ab8f593dabcd62b357'
        '1639d624e65152ab8f530c359f0861d8'
        '07ca0dbf500d6a6156a38e088a22b65e'
        '52bc514d16ccf806818ce91ab7793736'
        '5af90bbf74a35be6b40b8eedf2785e42'
        '874d',
      );

      final ciphertext = PhotoEncryptionService.chacha20Xor(
        key,
        nonce,
        1,
        plaintext,
      );
      expect(ciphertext, equals(expectedCiphertext));

      final decrypted = PhotoEncryptionService.chacha20Xor(
        key,
        nonce,
        1,
        ciphertext,
      );
      expect(decrypted, equals(plaintext));
    });

    test('HKDF-SHA256 matches RFC 5869 Section A.1 test vector', () {
      // Security review L3: pin HKDF-SHA256 against IETF RFC 5869 §A.1.
      final ikm = _fromHex('0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b');
      final salt = _fromHex('000102030405060708090a0b0c');
      final info = _fromHex('f0f1f2f3f4f5f6f7f8f9');
      final expectedOkm = _fromHex(
        '3cb25f25faacd57a90434f64d0362f2a'
        '2d2d0a90cf1a5a4c5db02d56ecc4c5bf'
        '34007208d5b887185865',
      );

      final okm = PhotoEncryptionService.hkdfSha256(
        ikm: ikm,
        salt: salt,
        info: info,
        length: 42,
      );
      expect(okm, equals(expectedOkm));
    });
  });

  group('PhotoEncryptionService envelope', () {
    const masterKey = 'a1b2c3d4e5f6g7h8i9j0k1l2m3n4o5p6';
    const otherKey = 'z9y8x7w6v5u4t3s2r1q0p9o8n7m6l5k4';

    test('round-trips JPEG bytes with PTE1 header and random nonces', () {
      final service = PhotoEncryptionService(masterKey: masterKey);
      // Realistic JPEG-like payload spanning multiple 64-byte ChaCha20 blocks.
      final jpeg = Uint8List.fromList([
        0xFF,
        0xD8,
        0xFF,
        0xE0,
        ...List.generate(5000, (i) => (i * 31 + 7) & 0xFF),
        0xFF,
        0xD9,
      ]);

      final c1 = service.encrypt(jpeg);
      final c2 = service.encrypt(jpeg);

      expect(PhotoEncryptionService.isEncryptedBytes(c1), isTrue);
      expect(c1.length, jpeg.length + PhotoEncryptionService.overheadLength);
      // Plaintext JPEG SOI magic must not appear at offset 0.
      expect(c1.sublist(0, 4), equals(PhotoEncryptionService.magic));
      // Fresh random nonces ensure distinct ciphertexts for identical input.
      expect(c1, isNot(equals(c2)));

      expect(service.decrypt(c1), equals(jpeg));
      expect(service.decrypt(c2), equals(jpeg));
    });

    test('rejects wrong key without leaking key material in exception', () {
      final writer = PhotoEncryptionService(masterKey: masterKey);
      final wrongReader = PhotoEncryptionService(masterKey: otherKey);
      final encrypted = writer.encrypt(Uint8List.fromList([0xFF, 0xD8, 1, 2]));

      expect(
        () => wrongReader.decrypt(encrypted),
        throwsA(
          isA<PhotoDecryptionException>().having(
            (e) => e.toString(),
            'message',
            allOf(isNot(contains(masterKey)), isNot(contains(otherKey))),
          ),
        ),
      );
    });

    test('rejects tampered header, nonce, ciphertext, or MAC tag', () {
      final service = PhotoEncryptionService(masterKey: masterKey);
      final encrypted = service.encrypt(
        Uint8List.fromList(List.generate(128, (i) => i)),
      );

      for (final index in [0, 4, 15, 16, 80, encrypted.length - 1]) {
        final tampered = Uint8List.fromList(encrypted);
        tampered[index] ^= 0x01;
        expect(
          () => service.decrypt(tampered),
          throwsA(isA<PhotoDecryptionException>()),
          reason: 'tampering byte at index $index must fail authentication',
        );
      }
    });

    test('rejects truncated PTE1 payloads', () {
      final service = PhotoEncryptionService(masterKey: masterKey);
      final truncated = Uint8List.fromList([
        ...PhotoEncryptionService.magic,
        1,
        2,
        3,
      ]);
      expect(
        () => service.decrypt(truncated),
        throwsA(isA<PhotoDecryptionException>()),
      );
    });

    test('updateMasterKey rotates derived keys and cache fingerprint', () {
      final service = PhotoEncryptionService(masterKey: masterKey);
      final oldFingerprint = service.keyFingerprint;
      final beforeBytes = service.encrypt(Uint8List.fromList([1, 2, 3, 4]));

      service.updateMasterKey(otherKey);

      expect(service.keyFingerprint, isNot(equals(oldFingerprint)));
      expect(
        () => service.decrypt(beforeBytes),
        throwsA(isA<PhotoDecryptionException>()),
      );

      final afterBytes = service.encrypt(Uint8List.fromList([5, 6, 7, 8]));
      expect(
        service.decrypt(afterBytes),
        equals(Uint8List.fromList([5, 6, 7, 8])),
      );
    });

    test('decryptIfEncrypted passes legacy plaintext through and rejects '
        'PTE1 in passthrough mode', () {
      final keyed = PhotoEncryptionService(masterKey: masterKey);
      final passthrough = PhotoEncryptionService.passthrough();
      final legacyJpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xDB, 42]);

      expect(keyed.decryptIfEncrypted(legacyJpeg), equals(legacyJpeg));
      expect(passthrough.decryptIfEncrypted(legacyJpeg), equals(legacyJpeg));

      final encrypted = keyed.encrypt(legacyJpeg);
      expect(keyed.decryptIfEncrypted(encrypted), equals(legacyJpeg));
      expect(
        () => passthrough.decryptIfEncrypted(encrypted),
        throwsA(isA<PhotoDecryptionException>()),
      );
    });
  });

  group('PhotoEncryptionService file helpers and migration', () {
    late Directory tempDir;
    const masterKey = 'a1b2c3d4e5f6g7h8i9j0k1l2m3n4o5p6';
    const otherKey = 'z9y8x7w6v5u4t3s2r1q0p9o8n7m6l5k4';

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('pt_photo_enc_test_');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('canReadFileSync distinguishes readable, wrong-key, tampered, '
        '0-byte, plaintext, and missing files', () async {
      final service = PhotoEncryptionService(masterKey: masterKey);
      final passthrough = PhotoEncryptionService.passthrough();
      final wrong = PhotoEncryptionService(masterKey: otherKey);
      final plainBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);

      final missing = File(p.join(tempDir.path, 'missing.jpg'));
      final dirAsFile = File(tempDir.path);
      final emptyFile = File(p.join(tempDir.path, 'empty.jpg'))
        ..writeAsBytesSync(const []);
      final emptyEnc = File(p.join(tempDir.path, 'empty_enc.jpg'))
        ..writeAsBytesSync(service.encrypt(Uint8List(0)));
      final plainFile = File(p.join(tempDir.path, 'plain.jpg'))
        ..writeAsBytesSync(plainBytes);
      final validEnc = File(p.join(tempDir.path, 'valid.jpg'))
        ..writeAsBytesSync(service.encrypt(plainBytes));
      final otherKeyEnc = File(p.join(tempDir.path, 'other.jpg'))
        ..writeAsBytesSync(wrong.encrypt(plainBytes));
      final tamperedBytes = service.encrypt(plainBytes);
      tamperedBytes[tamperedBytes.length - 1] ^= 0xFF;
      final tamperedEnc = File(p.join(tempDir.path, 'tampered.jpg'))
        ..writeAsBytesSync(tamperedBytes);

      expect(service.canReadFileSync(missing), isFalse);
      expect(service.canReadFileSync(dirAsFile), isFalse);
      expect(service.canReadFileSync(emptyFile), isFalse);
      expect(passthrough.canReadFileSync(emptyFile), isFalse);
      expect(service.canReadFileSync(emptyEnc), isFalse);
      expect(service.canReadFileSync(plainFile), isTrue);
      expect(service.canReadFileSync(validEnc), isTrue);
      expect(service.canReadFileSync(otherKeyEnc), isFalse);
      expect(service.canReadFileSync(tamperedEnc), isFalse);

      // Isolate-offloaded batch check matches sync check across all file states.
      expect(
        await service.canReadFiles([
          missing,
          dirAsFile,
          emptyFile,
          emptyEnc,
          plainFile,
          validEnc,
          otherKeyEnc,
          tamperedEnc,
        ]),
        [false, false, false, false, true, true, false, false],
      );
      expect(await passthrough.canReadFiles([emptyFile, plainFile, validEnc]), [
        false,
        true,
        false,
      ]);
    });

    test('migratePlaintextPhotos encrypts legacy JPEGs atomically, is '
        'idempotent, and cleans stale .enc.tmp files', () async {
      final service = PhotoEncryptionService(masterKey: masterKey);
      final pieceDir = Directory(p.join(tempDir.path, 'photos', 'piece-1'))
        ..createSync(recursive: true);

      final mainBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 10, 20]);
      final thumbBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 30, 40]);

      final mainFile = File(p.join(pieceDir.path, 'p1.jpg'))
        ..writeAsBytesSync(mainBytes);
      final thumbFile = File(p.join(pieceDir.path, 'p1_thumb.jpg'))
        ..writeAsBytesSync(thumbBytes);
      final staleTmp = File(p.join(pieceDir.path, 'p1.jpg.enc.tmp'))
        ..writeAsBytesSync([1, 2, 3]);
      final ignoredHidden = File(p.join(pieceDir.path, '.DS_Store'))
        ..writeAsBytesSync([9, 9]);

      final first = await service.migratePlaintextPhotos(documentsDir: tempDir);
      expect(first.encrypted, 2);
      expect(first.alreadyEncrypted, 0);
      expect(first.failed, 0);
      expect(first.aborted, isFalse);

      expect(PhotoEncryptionService.isEncryptedFileSync(mainFile), isTrue);
      expect(PhotoEncryptionService.isEncryptedFileSync(thumbFile), isTrue);
      expect(await service.readPhotoBytes(mainFile), equals(mainBytes));
      expect(await service.readPhotoBytes(thumbFile), equals(thumbBytes));
      expect(staleTmp.existsSync(), isFalse);
      expect(ignoredHidden.readAsBytesSync(), equals([9, 9]));

      // Second run is a no-op because files are already PTE1-encrypted.
      final second = await service.migratePlaintextPhotos(
        documentsDir: tempDir,
      );
      expect(second.encrypted, 0);
      expect(second.alreadyEncrypted, 2);
      expect(second.failed, 0);
    });

    test(
      'migratePlaintextPhotos aborts immediately when shouldAbort is true',
      () async {
        final service = PhotoEncryptionService(masterKey: masterKey);
        final pieceDir = Directory(p.join(tempDir.path, 'photos', 'piece-1'))
          ..createSync(recursive: true);
        final plainBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2]);
        final file = File(p.join(pieceDir.path, 'p1.jpg'))
          ..writeAsBytesSync(plainBytes);

        final result = await service.migratePlaintextPhotos(
          documentsDir: tempDir,
          shouldAbort: () => true,
        );
        expect(result.aborted, isTrue);
        expect(result.encrypted, 0);
        expect(PhotoEncryptionService.isEncryptedFileSync(file), isFalse);
        expect(file.readAsBytesSync(), equals(plainBytes));
      },
    );
  });
}
