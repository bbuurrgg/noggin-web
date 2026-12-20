import 'dart:convert';
import 'dart:typed_data';

import 'package:crane_task/features/kanban/domain/image_upload.dart';
import 'package:crane_task/features/kanban/presentation/attachments/image_files.dart';
import 'package:cross_file/cross_file.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 1x1 transparent PNG.
final pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

Uint8List bytesOf(List<int> head, [int length = 16]) =>
    Uint8List(length)..setRange(0, head.length, head);

void main() {
  group('ImageUploadRules', () {
    test('reads the type from the content', () {
      expect(ImageUploadRules.detectType(pngBytes), 'image/png');
      expect(
        ImageUploadRules.detectType(bytesOf([0xFF, 0xD8, 0xFF])),
        'image/jpeg',
      );
      expect(
        ImageUploadRules.detectType(bytesOf('GIF89a'.codeUnits)),
        'image/gif',
      );
      expect(
        ImageUploadRules.detectType(
          bytesOf('RIFF\x00\x00\x00\x00WEBP'.codeUnits),
        ),
        'image/webp',
      );
      expect(ImageUploadRules.detectType(bytesOf('%PDF-1.7'.codeUnits)), null);
    });

    test('a renamed file that is not an image is refused', () {
      expect(
        () => ImageUploadRules.check('notes.png', utf8.encode('hello')),
        throwsA(
          isA<ImageUploadRejected>().having(
            (r) => r.message,
            'message',
            '"notes.png" is not a PNG, JPEG, GIF or WebP image.',
          ),
        ),
      );
    });

    test('empty and oversized files are refused', () {
      expect(
        () => ImageUploadRules.check('empty.png', Uint8List(0)),
        throwsA(isA<ImageUploadRejected>()),
      );
      final huge = bytesOf(pngBytes, ImageUploadRules.maxBytes + 1);
      expect(
        () => ImageUploadRules.check('huge.png', huge),
        throwsA(
          isA<ImageUploadRejected>().having(
            (r) => r.message,
            'message',
            '"huge.png" is over 10 MB.',
          ),
        ),
      );
    });

    test('the extension follows the content', () {
      final upload = ImageUploadRules.check('screenshot.heic', pngBytes);
      expect(upload.contentType, 'image/png');
      expect(upload.fileName, 'screenshot.png');
      expect(
        ImageUploadRules.check(
          'photo.JPEG',
          bytesOf([0xFF, 0xD8, 0xFF]),
        ).fileName,
        'photo.JPEG',
      );
      expect(
        ImageUploadRules.check('clipboard', pngBytes).fileName,
        'clipboard.png',
      );
    });
  });

  group('readImageFiles', () {
    test('splits dropped files into images and refusals', () async {
      final batch = await readImageFiles([
        XFile.fromData(pngBytes, name: 'one.png', path: 'one.png'),
        XFile.fromData(
          utf8.encode('not an image'),
          name: 'two.png',
          path: 'two.png',
        ),
        XFile.fromData(pngBytes, name: 'three.png', path: 'three.png'),
      ]);

      expect(batch.accepted.map((i) => i.fileName), ['one.png', 'three.png']);
      expect(batch.rejected.map((r) => r.fileName), ['two.png']);
      expect(
        batch.rejectionMessage,
        '"two.png" is not a PNG, JPEG, GIF or WebP image.',
      );
    });

    test('nothing refused means no message', () async {
      final batch = await readImageFiles([
        XFile.fromData(pngBytes, name: 'one.png', path: 'one.png'),
      ]);
      expect(batch.rejectionMessage, isNull);
    });
  });
}
