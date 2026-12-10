import 'dart:typed_data';

const maxDocumentBytes = 10 * 1024 * 1024;

class DocumentRecord {
  const DocumentRecord({required this.id, required this.name, required this.mediaType,
    required this.size, required this.createdAt});
  final String id;
  final String name;
  final String mediaType;
  final int size;
  final DateTime createdAt;
}

class DocumentFailure implements Exception {
  const DocumentFailure(this.status);
  final int status;
}

abstract interface class DocumentsRepository {
  Future<List<DocumentRecord>> list(String token, String org, int offset);
  Future<void> upload(String token, String org, String name, Uint8List bytes);
  Future<Uint8List> download(String token, String org, DocumentRecord document);
}
