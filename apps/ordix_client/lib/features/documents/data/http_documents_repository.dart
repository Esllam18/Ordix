import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../domain/document.dart';

class HttpDocumentsRepository implements DocumentsRepository {
  HttpDocumentsRepository(this.client, this.base);
  final http.Client client;
  final Uri base;

  Uri _uri(String org, [String tail = '']) =>
    base.resolve('/api/v1/organizations/${Uri.encodeComponent(org)}/documents$tail');

  Future<http.Response> _request(String method, Uri uri, String token, {Uint8List? data, Map<String, Object?>? json, int maxResponseBytes = maxDocumentBytes}) async {
    final request = http.Request(method, uri);
    request.headers['Authorization'] = 'Bearer $token';
    if (data != null) {
      request.headers['Content-Type'] = 'application/octet-stream';
      request.bodyBytes = data;
    }
    if (json != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(json);
    }
    return (() async {
      final response = await client.send(request);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.stream.drain<void>();
        throw DocumentFailure(response.statusCode);
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.stream) {
        if (bytes.length + chunk.length > maxResponseBytes) {
          throw const DocumentFailure(413);
        }
        bytes.add(chunk);
      }
      return http.Response.bytes(bytes.takeBytes(), response.statusCode, headers: response.headers);
    })().timeout(const Duration(seconds: 60));
  }

  @override
  Future<List<DocumentRecord>> list(String token, String org, int offset, {String query = '', String media = '', bool archived = false, String sort = 'newest', String? folder}) async {
    final response = await _request('GET', _uri(org).replace(
      queryParameters: {'offset': '$offset', 'limit': '50', 'q': query, 'media': media, 'archived': '$archived', 'sort': sort, if (folder == '') 'root_only': 'true', if (folder != null && folder.isNotEmpty) 'folder_id': folder}), token);
    final rows = jsonDecode(utf8.decode(response.bodyBytes)) as List;
    return rows.map((row) => DocumentRecord(
      id: row['id'] as String, name: row['filename'] as String,
      mediaType: row['media_type'] as String, size: row['size_bytes'] as int,
      createdAt: DateTime.parse(row['created_at'] as String),
      archived: row['archived_at'] != null, folderId: row['folder_id'] as String?, version: row['current_version'] as int,
    )).toList();
  }

  String _doc(String id) => '/${Uri.encodeComponent(id)}';

  @override
  Future<List<DocumentFolder>> folders(String token, String org) async {
    final res = await _request('GET', _uri(org, '/folders'), token);
    final rows = jsonDecode(utf8.decode(res.bodyBytes)) as List;
    return rows.map((r) => DocumentFolder(r['id'] as String, r['name'] as String, r['parent_id'] as String?)).toList();
  }

  @override
  Future<void> createFolder(String token, String org, String name, String? parent) async {
    await _request('POST', _uri(org, '/folders'), token, json: {'name': name, 'parent_id': parent});
  }

  @override
  Future<void> move(String token, String org, String id, String? folder) async {
    await _request('PATCH', _uri(org, '${_doc(id)}/folder'), token, json: {'folder_id': folder});
  }

  @override
  Future<List<DocumentVersion>> versions(String token, String org, String id) async {
    final res = await _request('GET', _uri(org, '${_doc(id)}/versions'), token);
    final rows = jsonDecode(utf8.decode(res.bodyBytes)) as List;
    return rows.map((r) => DocumentVersion(r['number'] as int, r['filename'] as String,
      r['size_bytes'] as int, DateTime.parse(r['created_at'] as String))).toList();
  }

  @override
  Future<void> addVersion(String token, String org, String id, String name, Uint8List bytes) async {
    await _request('POST', _uri(org, '${_doc(id)}/versions').replace(queryParameters: {'filename': name}), token, data: bytes);
  }

  @override
  Future<Uint8List> versionContent(String token, String org, String id, DocumentVersion version) async {
    final res = await _request('GET', _uri(org, '${_doc(id)}/versions/${version.number}/content'), token, maxResponseBytes: version.size <= maxXlsxBytes ? version.size : maxXlsxBytes);
    if (res.bodyBytes.length != version.size) throw const DocumentFailure(503);
    return res.bodyBytes;
  }

  @override
  Future<void> setArchived(String token, String org, String id, bool archived) async {
    await _request('PATCH', _uri(org, '/${Uri.encodeComponent(id)}'), token, json: {'archived': archived});
  }

  @override
  Future<void> upload(String token, String org, String name, Uint8List bytes, {String? folder}) async {
    await _request('POST', _uri(org).replace(queryParameters: {'filename': name, if (folder != null && folder.isNotEmpty) 'folder_id': folder}),
      token, data: bytes);
  }

  @override
  Future<Uint8List> preview(String token, String org, DocumentRecord document) async {
    final response = await _request('GET', _uri(org, '/${Uri.encodeComponent(document.id)}/preview'), token);
    return response.bodyBytes;
  }

  @override
  Future<Uint8List> download(String token, String org, DocumentRecord document) async {
    final response = await _request('GET',
      _uri(org, '/${Uri.encodeComponent(document.id)}/content'), token, maxResponseBytes: document.size <= maxXlsxBytes ? document.size : maxXlsxBytes);
    if (response.bodyBytes.length != document.size) throw const DocumentFailure(503);
    return response.bodyBytes;
  }
}
