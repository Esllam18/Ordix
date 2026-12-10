import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../identity/domain/session.dart';
import '../domain/workspace.dart';

class HttpWorkspaceRepository implements WorkspaceRepository {
  HttpWorkspaceRepository(this.client, this.baseUri);
  final http.Client client;
  final Uri baseUri;

  Future<Object?> _get(String token, String path) async {
    final response = await client.get(
      baseUri.resolve(path),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    ).timeout(const Duration(seconds: 12));
    if (response.statusCode == 401) throw const InvalidCredentials();
    if (response.statusCode != 200) throw const WorkspaceUnavailable();
    return jsonDecode(response.body);
  }

  Workspace _parse(Object? data) {
    final item = data as Map<String, dynamic>;
    return Workspace(id: item['id'] as String, name: item['name'] as String,
        role: item['role'] as String);
  }

  @override
  Future<WorkspaceSnapshot> load(String token) async {
    final data = await _get(token, '/api/v1/auth/me') as Map<String, dynamic>;
    final records = await _get(token, '/api/v1/organizations') as List<dynamic>;
    return WorkspaceSnapshot(
      profile: AccountProfile(id: data['id'] as String,
        name: data['display_name'] as String, email: data['email'] as String),
      workspaces: List.unmodifiable(records.map(_parse)),
    );
  }

  @override
  Future<Workspace> select(String token, String id) async =>
      _parse(await _get(token, '/api/v1/organizations/${Uri.encodeComponent(id)}'));
}
