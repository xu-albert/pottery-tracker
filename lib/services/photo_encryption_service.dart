import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'telemetry_service.dart';

/// Raised when an encrypted photo on disk cannot be authenticated or decrypted
/// with the active device key (wrong key, truncated file, or tampered bytes).
///
/// Never includes key material in its message.
class PhotoDecryptionException implements Exception {
  const PhotoDecryptionException(this.message);

  final String message;

  @override
  String toString() => 'PhotoDecryptionException: $message';
}

/// Summary of one startup plaintext-to-encrypted photo migration pass.
class PhotoMigrationResult {
  const PhotoMigrationResult({
    this.encrypted = 0,
    this.alreadyEncrypted = 0,
    this.failed = 0,
    this.aborted = false,
  });

  final int encrypted;
  final int alreadyEncrypted;
  final int failed;
  final bool aborted;
}

/// Result of inspecting a single local photo file off the UI isolate.
class PhotoFileInspection {
  const PhotoFileInspection({
    required this.readable,
    required this.validJpeg,
    this.contentSha256,
  });

  final bool readable;
  final bool validJpeg;
  final String? contentSha256;
}

/// Encrypts and decrypts local pottery photo files stored under `Documents/photos/`.
///
/// Keys are derived deterministically via HKDF-SHA256 from the active SQLCipher
/// database key managed by `EncryptionKeyService`. Deriving from the database
/// key keeps one key lifecycle across the whole local store: iOS transfer
/// passphrase restores unlock both the database and its photos together, and
/// `SyncService.deleteLocalData` rotates both together.
///
/// Wire format (`PTE1`):
/// `[4-byte magic "PTE1"][12-byte random nonce][ChaCha20 ciphertext][32-byte HMAC-SHA256 tag]`
///
/// The HMAC covers `magic || nonce || ciphertext` (Encrypt-then-MAC) and is
/// verified in constant time before any plaintext is returned. Legacy
/// unencrypted JPEGs (which begin with `0xFF 0xD8`) are detected by the absent
/// magic header and remain readable until [migratePlaintextPhotos] encrypts
/// them in place.
class PhotoEncryptionService {
  static const List<int> magic = [0x50, 0x54, 0x45, 0x31]; // "PTE1"
  static const int nonceLength = 12;
  static const int tagLength = 32;
  static const int headerLength = 4 + nonceLength;
  static const int overheadLength = headerLength + tagLength;

  static final Uint8List _hkdfSalt = Uint8List.fromList(
    utf8.encode('pottery-tracker:photo-at-rest-salt:v1'),
  );
  static final Uint8List _encKeyInfo = Uint8List.fromList(
    utf8.encode('pottery-tracker:photo-enc:v1'),
  );
  static final Uint8List _macKeyInfo = Uint8List.fromList(
    utf8.encode('pottery-tracker:photo-mac:v1'),
  );
  static final Uint8List _fingerprintInfo = Uint8List.fromList(
    utf8.encode('pottery-tracker:photo-cache-id:v1'),
  );

  final Random _random;
  Uint8List? _encKey;
  Uint8List? _macKey;
  String _keyFingerprint;

  /// Creates an active encryption service keyed from [masterKey].
  PhotoEncryptionService({required String masterKey, Random? random})
    : _random = random ?? Random.secure(),
      _keyFingerprint = '' {
    updateMasterKey(masterKey);
  }

  /// Creates a passthrough instance that leaves bytes unencrypted.
  ///
  /// Used only as the default provider value for isolated widget and unit tests
  /// that do not mount a SQLCipher database key; production launches always
  /// override the provider with a keyed instance.
  PhotoEncryptionService.passthrough({Random? random})
    : _random = random ?? Random.secure(),
      _encKey = null,
      _macKey = null,
      _keyFingerprint = 'passthrough';

  /// Whether this instance holds an active key and encrypts writes.
  bool get isEnabled => _encKey != null && _macKey != null;

  /// Non-secret identifier of the active key, used to namespace Flutter's
  /// `ImageCache` keys so a key rotation never serves stale cached frames.
  String get keyFingerprint => _keyFingerprint;

  /// Re-derives the encryption and MAC subkeys from [masterKey].
  ///
  /// Called by `SyncService` immediately after rotating the SQLCipher database
  /// key during `deleteLocalData`, so any photos written later in the same
  /// process are encrypted under the rotated key.
  void updateMasterKey(String masterKey) {
    if (masterKey.isEmpty) {
      throw ArgumentError('masterKey must not be empty');
    }
    final ikm = Uint8List.fromList(utf8.encode(masterKey));
    _encKey = hkdfSha256(
      ikm: ikm,
      salt: _hkdfSalt,
      info: _encKeyInfo,
      length: 32,
    );
    _macKey = hkdfSha256(
      ikm: ikm,
      salt: _hkdfSalt,
      info: _macKeyInfo,
      length: 32,
    );
    final fpBytes = hkdfSha256(
      ikm: ikm,
      salt: _hkdfSalt,
      info: _fingerprintInfo,
      length: 8,
    );
    _keyFingerprint = fpBytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  /// Minimum byte length of a valid sanitized JPEG accepted for encryption
  /// and Cloud Storage upload (matches `storage.rules` `size > 100`).
  static const int minValidJpegBytes = 101;

  /// Returns true when [bytes] are longer than 100 bytes and carry standard
  /// JPEG SOI (`0xFF 0xD8`) and EOI (`0xFF 0xD9`) markers.
  static bool isValidJpegBytes(Uint8List bytes) {
    if (bytes.length < minValidJpegBytes) return false;
    return bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[bytes.length - 2] == 0xFF &&
        bytes[bytes.length - 1] == 0xD9;
  }

  /// Returns true when [bytes] begin with the `PTE1` envelope magic.
  static bool isEncryptedBytes(Uint8List bytes) {
    if (bytes.length < magic.length) return false;
    return bytes[0] == magic[0] &&
        bytes[1] == magic[1] &&
        bytes[2] == magic[2] &&
        bytes[3] == magic[3];
  }

  /// Peeks at the first 4 bytes of [file] to check whether it carries the
  /// `PTE1` envelope header without reading the full image into memory.
  static bool isEncryptedFileSync(File file) {
    RandomAccessFile? raf;
    try {
      if (!file.existsSync()) return false;
      raf = file.openSync(mode: FileMode.read);
      final header = raf.readSync(magic.length);
      return isEncryptedBytes(header);
    } on FileSystemException {
      return false;
    } finally {
      raf?.closeSync();
    }
  }

  /// Encrypts [plaintext] into the `PTE1` authenticated envelope.
  ///
  /// Returns [plaintext] unchanged only when [isEnabled] is false (passthrough
  /// test mode).
  Uint8List encrypt(Uint8List plaintext) {
    final encKey = _encKey;
    final macKey = _macKey;
    if (encKey == null || macKey == null) return plaintext;

    final nonce = Uint8List(nonceLength);
    for (var i = 0; i < nonceLength; i++) {
      nonce[i] = _random.nextInt(256);
    }

    final ciphertext = chacha20Xor(encKey, nonce, 1, plaintext);
    final payloadEnd = headerLength + ciphertext.length;
    final out = Uint8List(payloadEnd + tagLength);
    out.setRange(0, magic.length, magic);
    out.setRange(magic.length, headerLength, nonce);
    out.setRange(headerLength, payloadEnd, ciphertext);

    final tag = Hmac(
      sha256,
      macKey,
    ).convert(Uint8List.sublistView(out, 0, payloadEnd)).bytes;
    out.setRange(payloadEnd, out.length, tag);
    return out;
  }

  /// Authenticates and decrypts a `PTE1` payload.
  ///
  /// Throws [PhotoDecryptionException] if [data] is not a valid `PTE1`
  /// envelope, is truncated, cannot be authenticated with the active key, or
  /// this service has no active key.
  Uint8List decrypt(Uint8List data) {
    if (!isEncryptedBytes(data) || data.length < overheadLength) {
      throw const PhotoDecryptionException(
        'Not a valid encrypted photo payload',
      );
    }
    final encKey = _encKey;
    final macKey = _macKey;
    if (encKey == null || macKey == null) {
      throw const PhotoDecryptionException(
        'Photo encryption key is not available',
      );
    }

    final payloadEnd = data.length - tagLength;
    final expectedTag = Hmac(
      sha256,
      macKey,
    ).convert(Uint8List.sublistView(data, 0, payloadEnd)).bytes;
    final actualTag = Uint8List.sublistView(data, payloadEnd);
    if (!_constantTimeEquals(expectedTag, actualTag)) {
      throw const PhotoDecryptionException('Photo authentication failed');
    }

    final nonce = Uint8List.sublistView(data, magic.length, headerLength);
    final ciphertext = Uint8List.sublistView(data, headerLength, payloadEnd);
    return chacha20Xor(encKey, nonce, 1, ciphertext);
  }

  /// Decrypts [bytes] if they carry the `PTE1` header, or returns legacy
  /// plaintext bytes unchanged.
  Uint8List decryptIfEncrypted(Uint8List bytes) {
    if (isEncryptedBytes(bytes)) {
      return decrypt(bytes);
    }
    return bytes;
  }

  /// Reads [file] and returns its plaintext JPEG bytes, decrypting in memory
  /// when encrypted.
  Future<Uint8List> readPhotoBytes(File file) async {
    final raw = await file.readAsBytes();
    return decryptIfEncrypted(raw);
  }

  /// Returns true when [file] exists, is non-empty, and is either legacy
  /// plaintext or a `PTE1` file with non-empty plaintext whose HMAC-SHA256 tag
  /// verifies under the active key.
  ///
  /// Used by `SyncService`, `PhotoPaths`, and `PhotoHealthService` so a 0-byte
  /// file or an encrypted photo left behind from another key (or truncated on
  /// disk) is treated as unreadable and healed from Cloud Storage rather than
  /// left broken on screen.
  bool canReadFileSync(File file) => _canReadFileWithMacKeySync(file, _macKey);

  /// Verifies readability of [files] off the UI isolate via [compute] so
  /// startup and post-sync health checks never stall rendering on large
  /// encrypted libraries.
  Future<List<bool>> canReadFiles(List<File> files) async {
    if (files.isEmpty) return const [];
    final paths = [for (final file in files) file.path];
    final macKey = _macKey == null ? null : Uint8List.fromList(_macKey!);
    return compute(_verifyFilesReadableInIsolate, (
      paths: paths,
      macKey: macKey,
    ));
  }

  /// Decrypts (when encrypted), validates JPEG SOI/EOI markers, and computes
  /// SHA-256 digests of [files] off the UI isolate for non-blocking backfill.
  Future<List<PhotoFileInspection>> inspectPhotoFiles(List<File> files) async {
    if (files.isEmpty) return const [];
    final paths = [for (final file in files) file.path];
    final encKey = _encKey == null ? null : Uint8List.fromList(_encKey!);
    final macKey = _macKey == null ? null : Uint8List.fromList(_macKey!);
    return compute(_inspectPhotoFilesInIsolate, (
      paths: paths,
      encKey: encKey,
      macKey: macKey,
    ));
  }

  static bool _canReadFileWithMacKeySync(File file, Uint8List? macKey) {
    try {
      final stat = file.statSync();
      if (stat.type != FileSystemEntityType.file || stat.size == 0) {
        return false;
      }
    } on FileSystemException {
      return false;
    }
    if (!isEncryptedFileSync(file)) return true;
    if (macKey == null) return false;
    try {
      final data = file.readAsBytesSync();
      if (data.length <= overheadLength) return false;
      final payloadEnd = data.length - tagLength;
      final expectedTag = Hmac(
        sha256,
        macKey,
      ).convert(Uint8List.sublistView(data, 0, payloadEnd)).bytes;
      final actualTag = Uint8List.sublistView(data, payloadEnd);
      return _constantTimeEquals(expectedTag, actualTag);
    } on FileSystemException {
      return false;
    }
  }

  /// Encrypts any remaining plaintext `.jpg` files under `Documents/photos/` in
  /// place using atomic temp-file renames.
  ///
  /// Safe to run on every launch: already-encrypted `PTE1` files are skipped
  /// after a 4-byte header peek, symlinks and hidden entries are untouched, and
  /// files deleted concurrently are skipped cleanly.
  Future<PhotoMigrationResult> migratePlaintextPhotos({
    required Directory documentsDir,
    bool Function()? shouldAbort,
    TelemetryService? telemetry,
  }) async {
    if (!isEnabled) return const PhotoMigrationResult();
    if (shouldAbort?.call() == true) {
      return const PhotoMigrationResult(aborted: true);
    }

    final photosDir = Directory(p.join(documentsDir.path, 'photos'));
    if (!photosDir.existsSync()) return const PhotoMigrationResult();

    var encrypted = 0;
    var alreadyEncrypted = 0;
    var failed = 0;

    try {
      await for (final pieceEntry in photosDir.list(followLinks: false)) {
        if (shouldAbort?.call() == true) {
          return PhotoMigrationResult(
            encrypted: encrypted,
            alreadyEncrypted: alreadyEncrypted,
            failed: failed,
            aborted: true,
          );
        }
        if (pieceEntry is! Directory) continue;
        final pieceName = p.basename(pieceEntry.path);
        if (pieceName.isEmpty || pieceName.startsWith('.')) continue;

        try {
          await for (final fileEntry in pieceEntry.list(followLinks: false)) {
            if (shouldAbort?.call() == true) {
              return PhotoMigrationResult(
                encrypted: encrypted,
                alreadyEncrypted: alreadyEncrypted,
                failed: failed,
                aborted: true,
              );
            }
            if (fileEntry is! File) continue;
            final fileName = p.basename(fileEntry.path);
            if (fileName.endsWith('.enc.tmp')) {
              try {
                await fileEntry.delete();
              } catch (_) {}
              continue;
            }
            if (fileName.startsWith('.') || !fileName.endsWith('.jpg')) {
              continue;
            }

            try {
              if (isEncryptedFileSync(fileEntry)) {
                alreadyEncrypted++;
                continue;
              }
              final plainBytes = await fileEntry.readAsBytes();
              if (plainBytes.isEmpty) continue;
              if (isEncryptedBytes(plainBytes)) {
                alreadyEncrypted++;
                continue;
              }
              if (!isValidJpegBytes(plainBytes)) {
                // Never wrap corrupt non-JPEG bytes into a valid-HMAC PTE1
                // envelope; leaving them unencrypted lets healing detect them.
                failed++;
                continue;
              }
              final cipherBytes = encrypt(plainBytes);
              final tmp = File('${fileEntry.path}.enc.tmp');
              try {
                await tmp.writeAsBytes(cipherBytes, flush: true);
                tmp.renameSync(fileEntry.path);
                encrypted++;
              } catch (_) {
                try {
                  if (tmp.existsSync()) tmp.deleteSync();
                } catch (_) {}
                rethrow;
              }
            } on PathNotFoundException {
              // Photo was deleted concurrently while migration was scanning.
            } catch (e, st) {
              failed++;
              debugPrint(
                'PhotoEncryptionService: failed migrating $fileName: $e',
              );
              if (telemetry != null) {
                unawaited(
                  telemetry.recordNonFatal(
                    e,
                    st,
                    context: 'photo.encryption_migrate',
                    skipIfOffline: false,
                  ),
                );
              }
            }
          }
        } on PathNotFoundException {
          // Piece directory was removed concurrently.
        }
      }
    } catch (e, st) {
      failed++;
      debugPrint('PhotoEncryptionService: migration walk failed: $e');
      if (telemetry != null) {
        unawaited(
          telemetry.recordNonFatal(
            e,
            st,
            context: 'photo.encryption_migrate_walk',
            skipIfOffline: false,
          ),
        );
      }
    }

    if (telemetry != null && (encrypted > 0 || failed > 0)) {
      unawaited(
        telemetry.logBreadcrumb(
          'photo.encryption_migration',
          attributes: {
            'encrypted': '$encrypted',
            'already_encrypted': '$alreadyEncrypted',
            'failed': '$failed',
          },
        ),
      );
    }

    return PhotoMigrationResult(
      encrypted: encrypted,
      alreadyEncrypted: alreadyEncrypted,
      failed: failed,
    );
  }

  /// HKDF-SHA256 (RFC 5869) key derivation.
  @visibleForTesting
  static Uint8List hkdfSha256({
    required Uint8List ikm,
    required Uint8List salt,
    required Uint8List info,
    required int length,
  }) {
    if (length <= 0 || length > 255 * 32) {
      throw ArgumentError.value(length, 'length');
    }
    final prk = Hmac(sha256, salt).convert(ikm).bytes;
    final okm = Uint8List(length);
    var offset = 0;
    var counter = 1;
    List<int> prev = const [];
    while (offset < length) {
      final blockInput = Uint8List(prev.length + info.length + 1);
      blockInput.setRange(0, prev.length, prev);
      blockInput.setRange(prev.length, prev.length + info.length, info);
      blockInput[blockInput.length - 1] = counter;
      final t = Hmac(sha256, prk).convert(blockInput).bytes;
      final copyLen = min(t.length, length - offset);
      okm.setRange(offset, offset + copyLen, t);
      offset += copyLen;
      prev = t;
      counter++;
    }
    return okm;
  }

  /// RFC 8439 ChaCha20 stream cipher XOR.
  @visibleForTesting
  static Uint8List chacha20Xor(
    Uint8List key,
    Uint8List nonce,
    int initialCounter,
    Uint8List input,
  ) {
    if (key.length != 32) {
      throw ArgumentError.value(key.length, 'key.length', 'must be 32 bytes');
    }
    if (nonce.length != 12) {
      throw ArgumentError.value(
        nonce.length,
        'nonce.length',
        'must be 12 bytes',
      );
    }

    final keyData = ByteData.sublistView(key);
    final nonceData = ByteData.sublistView(nonce);

    final base = Uint32List(16);
    base[0] = 0x61707865;
    base[1] = 0x3320646e;
    base[2] = 0x79622d32;
    base[3] = 0x6b206574;
    for (var i = 0; i < 8; i++) {
      base[4 + i] = keyData.getUint32(i * 4, Endian.little);
    }
    base[13] = nonceData.getUint32(0, Endian.little);
    base[14] = nonceData.getUint32(4, Endian.little);
    base[15] = nonceData.getUint32(8, Endian.little);

    final out = Uint8List(input.length);
    final state = Uint32List(16);
    final keystream = Uint8List(64);
    final keystreamData = ByteData.sublistView(keystream);

    var counter = initialCounter & 0xffffffff;
    for (var offset = 0; offset < input.length; offset += 64) {
      base[12] = counter;
      state.setAll(0, base);

      for (var round = 0; round < 10; round++) {
        _quarterRound(state, 0, 4, 8, 12);
        _quarterRound(state, 1, 5, 9, 13);
        _quarterRound(state, 2, 6, 10, 14);
        _quarterRound(state, 3, 7, 11, 15);
        _quarterRound(state, 0, 5, 10, 15);
        _quarterRound(state, 1, 6, 11, 12);
        _quarterRound(state, 2, 7, 8, 13);
        _quarterRound(state, 3, 4, 9, 14);
      }

      for (var i = 0; i < 16; i++) {
        keystreamData.setUint32(
          i * 4,
          (state[i] + base[i]) & 0xffffffff,
          Endian.little,
        );
      }

      final blockLen = min(64, input.length - offset);
      for (var i = 0; i < blockLen; i++) {
        out[offset + i] = input[offset + i] ^ keystream[i];
      }
      counter = (counter + 1) & 0xffffffff;
    }

    return out;
  }

  static void _quarterRound(Uint32List s, int a, int b, int c, int d) {
    s[a] = (s[a] + s[b]) & 0xffffffff;
    s[d] = _rotl32(s[d] ^ s[a], 16);
    s[c] = (s[c] + s[d]) & 0xffffffff;
    s[b] = _rotl32(s[b] ^ s[c], 12);
    s[a] = (s[a] + s[b]) & 0xffffffff;
    s[d] = _rotl32(s[d] ^ s[a], 8);
    s[c] = (s[c] + s[d]) & 0xffffffff;
    s[b] = _rotl32(s[b] ^ s[c], 7);
  }

  static int _rotl32(int value, int shift) =>
      ((value << shift) & 0xffffffff) | ((value & 0xffffffff) >>> (32 - shift));

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}

List<bool> _verifyFilesReadableInIsolate(
  ({List<String> paths, Uint8List? macKey}) args,
) {
  return [
    for (final path in args.paths)
      PhotoEncryptionService._canReadFileWithMacKeySync(
        File(path),
        args.macKey,
      ),
  ];
}

List<PhotoFileInspection> _inspectPhotoFilesInIsolate(
  ({List<String> paths, Uint8List? encKey, Uint8List? macKey}) args,
) {
  final results = <PhotoFileInspection>[];
  for (final path in args.paths) {
    final file = File(path);
    try {
      final stat = file.statSync();
      if (stat.type != FileSystemEntityType.file || stat.size == 0) {
        results.add(
          const PhotoFileInspection(readable: false, validJpeg: false),
        );
        continue;
      }
      final raw = file.readAsBytesSync();
      final Uint8List plain;
      if (PhotoEncryptionService.isEncryptedBytes(raw)) {
        final encKey = args.encKey;
        final macKey = args.macKey;
        if (encKey == null ||
            macKey == null ||
            raw.length <= PhotoEncryptionService.overheadLength) {
          results.add(
            const PhotoFileInspection(readable: false, validJpeg: false),
          );
          continue;
        }
        final payloadEnd = raw.length - PhotoEncryptionService.tagLength;
        final expectedTag = Hmac(
          sha256,
          macKey,
        ).convert(Uint8List.sublistView(raw, 0, payloadEnd)).bytes;
        final actualTag = Uint8List.sublistView(raw, payloadEnd);
        if (!PhotoEncryptionService._constantTimeEquals(
          expectedTag,
          actualTag,
        )) {
          results.add(
            const PhotoFileInspection(readable: false, validJpeg: false),
          );
          continue;
        }
        final nonce = Uint8List.sublistView(
          raw,
          PhotoEncryptionService.magic.length,
          PhotoEncryptionService.headerLength,
        );
        final ciphertext = Uint8List.sublistView(
          raw,
          PhotoEncryptionService.headerLength,
          payloadEnd,
        );
        plain = PhotoEncryptionService.chacha20Xor(
          encKey,
          nonce,
          1,
          ciphertext,
        );
      } else {
        plain = raw;
      }
      final valid = PhotoEncryptionService.isValidJpegBytes(plain);
      final digest = valid ? sha256.convert(plain).toString() : null;
      results.add(
        PhotoFileInspection(
          readable: true,
          validJpeg: valid,
          contentSha256: digest,
        ),
      );
    } catch (_) {
      results.add(const PhotoFileInspection(readable: false, validJpeg: false));
    }
  }
  return results;
}
