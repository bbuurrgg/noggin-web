import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';

import '../../domain/image_upload.dart';

/// Files the person chose or dropped, split into images to upload and files
/// that were refused with a reason.
class ImageFileBatch {
  const ImageFileBatch(this.accepted, this.rejected);

  static const empty = ImageFileBatch([], []);

  final List<ImageUpload> accepted;
  final List<ImageUploadRejected> rejected;

  bool get isEmpty => accepted.isEmpty && rejected.isEmpty;

  /// One message for the refused files, or null when none were refused.
  String? get rejectionMessage {
    if (rejected.isEmpty) return null;
    if (rejected.length == 1) return rejected.single.message;
    return '${rejected.length} files were not added: '
        '${rejected.map((r) => r.message).join(' ')}';
  }
}

/// Reads dropped files (or any [XFile]s) and checks each one. A file's size
/// is checked before its bytes are read, so a huge drop is refused quickly.
Future<ImageFileBatch> readImageFiles(Iterable<XFile> files) async {
  final accepted = <ImageUpload>[];
  final rejected = <ImageUploadRejected>[];
  for (final file in files) {
    final name = file.name.isEmpty ? 'file' : file.name;
    try {
      ImageUploadRules.checkSize(name, await file.length());
      accepted.add(ImageUploadRules.check(name, await file.readAsBytes()));
    } on ImageUploadRejected catch (rejection) {
      rejected.add(rejection);
    } catch (_) {
      // Folders and unreadable files.
      rejected.add(ImageUploadRejected(name, 'could not be read as an image.'));
    }
  }
  return ImageFileBatch(accepted, rejected);
}

/// Opens the file picker for images and checks the chosen files the same way
/// as dropped ones.
Future<ImageFileBatch> pickImageFiles() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.image,
    allowMultiple: true,
    withData: true,
  );
  if (result == null) return ImageFileBatch.empty;

  final accepted = <ImageUpload>[];
  final rejected = <ImageUploadRejected>[];
  for (final file in result.files) {
    final bytes = file.bytes;
    try {
      if (bytes == null) {
        throw ImageUploadRejected(file.name, 'could not be read.');
      }
      accepted.add(ImageUploadRules.check(file.name, bytes));
    } on ImageUploadRejected catch (rejection) {
      rejected.add(rejection);
    }
  }
  return ImageFileBatch(accepted, rejected);
}
