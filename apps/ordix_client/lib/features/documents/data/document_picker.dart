import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import '../domain/document.dart';

class PickedDocument {
  const PickedDocument(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

class BatchFile {
  const BatchFile(this.name, this.read);
  final String name;
  final Future<PickedDocument> Function() read;
}

class DocumentPicker {
  static const extensions = ['pdf', 'png', 'jpg', 'jpeg', 'docx', 'xlsx'];
  Future<PickedDocument> _read(PlatformFile file) async {
    final limit = documentUploadLimit(file.name);
    if (file.size <= 0 || file.size > limit) throw const DocumentFailure(413);
    final stream = file.readStream;
    if (stream == null) throw const DocumentFailure(503);
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      if (bytes.length + chunk.length > limit) throw const DocumentFailure(413);
      bytes.add(chunk);
    }
    if (bytes.length != file.size) throw const DocumentFailure(503);
    return PickedDocument(file.name, bytes.takeBytes());
  }

  Future<PickedDocument?> pick() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom, allowedExtensions: extensions,
      allowMultiple: false, withData: false, withReadStream: true,
    );
    if (result == null || result.files.isEmpty) return null;
    return _read(result.files.single);
  }

  Future<List<BatchFile>> pickBatch() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom, allowedExtensions: extensions,
      allowMultiple: true, withData: false, withReadStream: true,
    );
    if (result == null || result.files.isEmpty) return [];
    if (result.files.length > 20) throw const DocumentFailure(413);
    return [for (final file in result.files) BatchFile(file.name, () => _read(file))];
  }

  Future<void> save(String name, Uint8List bytes) async {
    await FilePicker.platform.saveFile(fileName: name, bytes: bytes);
  }
}
