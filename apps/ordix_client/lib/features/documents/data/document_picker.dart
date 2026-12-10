import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../domain/document.dart';

class PickedDocument {
  const PickedDocument(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

class DocumentPicker {
  Future<PickedDocument?> pick() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom, allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg'],
      allowMultiple: false, withData: false, withReadStream: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.single;
    if (file.size <= 0 || file.size > maxDocumentBytes) throw const DocumentFailure(413);
    final stream = file.readStream;
    if (stream == null) throw const DocumentFailure(503);
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      if (bytes.length + chunk.length > maxDocumentBytes) throw const DocumentFailure(413);
      bytes.add(chunk);
    }
    if (bytes.length != file.size) throw const DocumentFailure(503);
    return PickedDocument(file.name, bytes.takeBytes());
  }

  Future<void> save(String name, Uint8List bytes) async {
    await FilePicker.platform.saveFile(fileName: name, bytes: bytes);
  }
}
