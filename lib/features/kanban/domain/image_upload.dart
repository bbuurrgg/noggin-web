import 'dart:typed_data';

/// An image that passed [ImageUploadRules.check] and is ready to upload.
class ImageUpload {
  const ImageUpload({
    required this.fileName,
    required this.bytes,
    required this.contentType,
  });

  /// The original name, with the extension corrected to match the content.
  final String fileName;
  final Uint8List bytes;

  /// Read from the file's content, never from its name.
  final String contentType;
}

/// Why a file was not accepted as an image attachment.
class ImageUploadRejected implements Exception {
  const ImageUploadRejected(this.fileName, this.reason);

  final String fileName;
  final String reason;

  /// A sentence for the person who chose the file.
  String get message => '"$fileName" $reason';

  @override
  String toString() => message;
}

/// The rules for image attachments, the same as the REST APIs and the
/// storage bucket apply: PNG, JPEG, GIF or WebP, up to 10 MB, with the type
/// read from the first bytes so a renamed file cannot pass as an image.
abstract final class ImageUploadRules {
  static const maxBytes = 10 * 1024 * 1024;

  static const _extensions = {
    'image/png': 'png',
    'image/jpeg': 'jpg',
    'image/gif': 'gif',
    'image/webp': 'webp',
  };

  /// The image type of [bytes], or null when they are not an accepted image.
  static String? detectType(Uint8List bytes) {
    bool startsWith(List<int> prefix, [int offset = 0]) {
      if (bytes.length < offset + prefix.length) return false;
      for (var i = 0; i < prefix.length; i++) {
        if (bytes[offset + i] != prefix[i]) return false;
      }
      return true;
    }

    if (startsWith(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
      return 'image/png';
    }
    if (startsWith(const [0xFF, 0xD8, 0xFF])) return 'image/jpeg';
    if (startsWith('GIF87a'.codeUnits) || startsWith('GIF89a'.codeUnits)) {
      return 'image/gif';
    }
    if (startsWith('RIFF'.codeUnits) && startsWith('WEBP'.codeUnits, 8)) {
      return 'image/webp';
    }
    return null;
  }

  /// Rejects a file by its size alone, before its bytes are read.
  static void checkSize(String fileName, int length) {
    if (length == 0) throw ImageUploadRejected(fileName, 'is empty.');
    if (length > maxBytes) {
      throw ImageUploadRejected(fileName, 'is over 10 MB.');
    }
  }

  /// Returns the upload for a valid image, or throws [ImageUploadRejected].
  static ImageUpload check(String fileName, Uint8List bytes) {
    final name = fileName.trim().isEmpty ? 'image' : fileName.trim();
    checkSize(name, bytes.length);
    final type = detectType(bytes);
    if (type == null) {
      throw ImageUploadRejected(name, 'is not a PNG, JPEG, GIF or WebP image.');
    }
    return ImageUpload(
      fileName: _withExtension(name, _extensions[type]!),
      bytes: bytes,
      contentType: type,
    );
  }

  static String _withExtension(String name, String extension) {
    final dot = name.lastIndexOf('.');
    final base = dot > 0 ? name.substring(0, dot) : name;
    final current = dot > 0 ? name.substring(dot + 1).toLowerCase() : '';
    final matches =
        current == extension || (extension == 'jpg' && current == 'jpeg');
    return matches ? name : '$base.$extension';
  }
}
