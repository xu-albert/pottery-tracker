import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pottery_tracker/features/piece_detail/widgets/photo_fullscreen.dart';
import 'package:pottery_tracker/features/piece_detail/widgets/photo_gallery.dart';
import 'package:pottery_tracker/providers/photo_encryption_provider.dart';
import 'package:pottery_tracker/providers/photo_paths_provider.dart';
import 'package:pottery_tracker/services/photo_encryption_service.dart';
import 'package:pottery_tracker/services/photo_paths.dart';
import 'package:pottery_tracker/widgets/encrypted_file_image.dart';

import '../helpers/fixtures.dart';

// Valid 1x1 transparent PNG so Flutter's real image decoder can decode it.
final _oneByOnePng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

void main() {
  late Directory tempDir;
  const masterKey = 'a1b2c3d4e5f6g7h8i9j0k1l2m3n4o5p6';
  const otherKey = 'z9y8x7w6v5u4t3s2r1q0p9o8n7m6l5k4';

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pt_enc_img_widget_');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets('EncryptedFileImage decodes an encrypted photo in memory '
      'without writing plaintext to disk', (tester) async {
    final encryption = PhotoEncryptionService(masterKey: masterKey);
    final photoFile = File(p.join(tempDir.path, 'encrypted.jpg'))
      ..writeAsBytesSync(encryption.encrypt(_oneByOnePng));

    final provider = encryptedFileImageProvider(
      photoFile,
      encryption: encryption,
    );
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final context = tester.element(find.byType(SizedBox));
    await tester.runAsync(() => precacheImage(provider, context));

    var errorTriggered = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [photoEncryptionProvider.overrideWithValue(encryption)],
        child: MaterialApp(
          home: Image(
            image: provider,
            errorBuilder: (_, _, _) {
              errorTriggered = true;
              return const Icon(Icons.broken_image);
            },
          ),
        ),
      ),
    );
    await tester.pump();

    expect(errorTriggered, isFalse);
    expect(find.byIcon(Icons.broken_image), findsNothing);
    final rawImage = tester.widget<RawImage>(find.byType(RawImage));
    expect(rawImage.image, isNotNull);
    expect(rawImage.image!.width, 1);
    expect(rawImage.image!.height, 1);
    // Only the encrypted file exists in tempDir — no plaintext temp file.
    expect(tempDir.listSync().map((e) => e.path), [photoFile.path]);
    expect(PhotoEncryptionService.isEncryptedFileSync(photoFile), isTrue);
  });

  testWidgets('PhotoFullscreen falls back to broken_image icon on wrong key', (
    tester,
  ) async {
    final writer = PhotoEncryptionService(masterKey: masterKey);
    final wrongReader = PhotoEncryptionService(masterKey: otherKey);
    final photoFile = File(p.join(tempDir.path, 'full.jpg'))
      ..writeAsBytesSync(writer.encrypt(_oneByOnePng));

    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final context = tester.element(find.byType(SizedBox));
    Object? caught;
    await tester.runAsync(
      () => precacheImage(
        encryptedFileImageProvider(photoFile, encryption: wrongReader),
        context,
        onError: (e, _) => caught = e,
      ),
    );
    expect(caught, isA<PhotoDecryptionException>());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [photoEncryptionProvider.overrideWithValue(wrongReader)],
        child: MaterialApp(home: PhotoFullscreen(photoPath: photoFile.path)),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();

    expect(find.byIcon(Icons.broken_image), findsOneWidget);
  });

  test('EncryptedFileImage key equality changes on key rotation', () {
    final service = PhotoEncryptionService(masterKey: masterKey);
    final file = File(p.join(tempDir.path, 'p.jpg'));

    final before = EncryptedFileImage(file, encryption: service);
    final same = EncryptedFileImage(file, encryption: service);
    expect(before, equals(same));
    expect(before.hashCode, equals(same.hashCode));

    service.updateMasterKey(otherKey);
    final after = EncryptedFileImage(file, encryption: service);
    expect(after, isNot(equals(before)));
  });

  test('EncryptedFileImage equality changes on in-place file replacement or '
      'path invalidation', () {
    final service = PhotoEncryptionService(masterKey: masterKey);
    final file = File(p.join(tempDir.path, 'healed.jpg'))
      ..writeAsBytesSync(const []);

    final beforeEmpty = EncryptedFileImage(file, encryption: service);
    file.writeAsBytesSync(service.encrypt(_oneByOnePng));
    final afterWrite = EncryptedFileImage(file, encryption: service);
    expect(afterWrite, isNot(equals(beforeEmpty)));

    // Same-size / same-mtime overwrite still busts equality via invalidatePath.
    final beforeInvalidate = EncryptedFileImage(file, encryption: service);
    EncryptedFileImage.invalidatePath(file.path);
    final afterInvalidate = EncryptedFileImage(file, encryption: service);
    expect(afterInvalidate, isNot(equals(beforeInvalidate)));
  });

  testWidgets('mounted PhotoGallery reloads immediately after in-place healing '
      'at the same path', (tester) async {
    final activeEnc = PhotoEncryptionService(masterKey: masterKey);
    final wrongEnc = PhotoEncryptionService(masterKey: otherKey);
    final photoPaths = PhotoPaths(tempDir.path);
    final photo = makePhoto(
      id: 'ph1',
      pieceId: 'p1',
      localPath: 'photos/p1/ph1.jpg',
      thumbnailPath: null,
    );
    final mainFile = photoPaths.mainFile('p1', 'ph1')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(wrongEnc.encrypt(_oneByOnePng));

    Widget buildGallery() => ProviderScope(
      overrides: [
        photoPathsProvider.overrideWithValue(photoPaths),
        photoEncryptionProvider.overrideWithValue(activeEnc),
      ],
      child: MaterialApp(
        home: Scaffold(body: PhotoGallery(photos: [photo])),
      ),
    );

    Future<void> pumpUntil(bool Function() condition) async {
      for (var i = 0; i < 40 && !condition(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
    }

    await tester.pumpWidget(buildGallery());
    await pumpUntil(
      () => find.byIcon(Icons.broken_image).evaluate().isNotEmpty,
    );
    expect(find.byIcon(Icons.broken_image), findsOneWidget);

    // Heal the file in place at the exact same path, matching _downloadPhoto.
    mainFile.writeAsBytesSync(activeEnc.encrypt(_oneByOnePng));
    EncryptedFileImage.invalidatePath(mainFile.path);

    await tester.pumpWidget(buildGallery());
    await pumpUntil(() {
      final raw = find.byType(RawImage).evaluate();
      if (raw.isEmpty) return false;
      return (raw.first.widget as RawImage).image != null;
    });

    expect(find.byIcon(Icons.broken_image), findsNothing);
    final rawImage = tester.widget<RawImage>(find.byType(RawImage));
    expect(rawImage.image, isNotNull);
    expect(rawImage.image!.width, 1);
    expect(rawImage.image!.height, 1);
  });
}
