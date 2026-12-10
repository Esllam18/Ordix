import 'dart:typed_data';

const maxDocumentBytes = 10 * 1024 * 1024;
const maxXlsxBytes = 32 * 1024 * 1024;
int documentUploadLimit(String name) => name.toLowerCase().endsWith('.xlsx') ? maxXlsxBytes : maxDocumentBytes;

class DocumentRecord {
  const DocumentRecord({required this.id, required this.name, required this.mediaType,
    required this.size, required this.createdAt, this.archived = false, this.folderId, this.version = 1});
  final String id;
  final String name;
  final String mediaType;
  final int size;
  final DateTime createdAt;
  final bool archived;
  final String? folderId;
  final int version;
}

class DocumentFailure implements Exception {
  const DocumentFailure(this.status);
  final int status;
}

class DocumentFolder {
  const DocumentFolder(this.id, this.name, this.parentId);
  final String id;
  final String name;
  final String? parentId;
}

class DocumentVersion {
  const DocumentVersion(this.number, this.name, this.size, this.createdAt);
  final int number;
  final String name;
  final int size;
  final DateTime createdAt;
}

abstract interface class DocumentsRepository {
  Future<List<DocumentFolder>> folders(String token, String org);
  Future<void> createFolder(String token, String org, String name, String? parent);
  Future<void> move(String token, String org, String id, String? folder);
  Future<List<DocumentVersion>> versions(String token, String org, String id);
  Future<void> addVersion(String token, String org, String id, String name, Uint8List bytes);
  Future<Uint8List> versionContent(String token, String org, String id, DocumentVersion version);
  Future<List<DocumentRecord>> list(String token, String org, int offset, {String query = '', String media = '', bool archived = false, String sort = 'newest', String? folder});
  Future<void> setArchived(String token, String org, String id, bool archived);
  Future<void> upload(String token, String org, String name, Uint8List bytes, {String? folder});
  Future<Uint8List> preview(String token, String org, DocumentRecord document);
  Future<Uint8List> download(String token, String org, DocumentRecord document);
}

enum BatchStatus { pending, uploading, done, failed, uncertain, notAttempted }

class BatchResult {
  const BatchResult(this.name, this.status);
  final String name;
  final BatchStatus status;
}
