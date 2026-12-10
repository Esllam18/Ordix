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

  Future<http.Response> _request(String method, Uri uri, String token, {Uint8List? data, Map<String, Object>? json}) async {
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
        if (bytes.length + chunk.length > maxDocumentBytes) {
          throw const DocumentFailure(413);
        }
        bytes.add(chunk);
      }
      return http.Response.bytes(bytes.takeBytes(), response.statusCode, headers: response.headers);
    })().timeout(const Duration(seconds: 60));
  }

  @override
  Future<List<DocumentRecord>> list(String token, String org, int offset, {String query = '', String media = '', bool archived = false, String sort = 'newest'}) async {
    final response = await _request('GET', _uri(org).replace(
      queryParameters: {'offset': '$offset', 'limit': '50', 'q': query, 'media': media, 'archived': '$archived', 'sort': sort}), token);
    final rows = jsonDecode(utf8.decode(response.bodyBytes)) as List;
    return rows.map((row) => DocumentRecord(
      id: row['id'] as String, name: row['filename'] as String,
      mediaType: row['media_type'] as String, size: row['size_bytes'] as int,
      createdAt: DateTime.parse(row['created_at'] as String),
      archived: row['archived_at'] != null,
    )).toList();
  }

  @override
  Future<void> setArchived(String token, String org, String id, bool archived) async {
    await _request('PATCH', _uri(org, '/${Uri.encodeComponent(id)}'), token, json: {'archived': archived});
  }

  @override
  Future<void> upload(String token, String org, String name, Uint8List bytes) async {
    await _request('POST', _uri(org).replace(queryParameters: {'filename': name}),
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
      _uri(org, '/${Uri.encodeComponent(document.id)}/content'), token);
    if (response.bodyBytes.length != document.size) throw const DocumentFailure(503);
    return response.bodyBytes;
  }
}
