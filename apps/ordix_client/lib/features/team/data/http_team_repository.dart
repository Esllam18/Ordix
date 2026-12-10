import 'dart:convert';
import 'package:http/http.dart' as http;
import '../domain/team.dart';

class HttpTeamRepository implements TeamRepository {
  HttpTeamRepository(this.client, this.base);
  final http.Client client;
  final Uri base;

  Future<Object?> _request(String method, String token, String org, String path,
      {Map<String, Object>? body}) async {
    final request = http.Request(method, base.resolve('/api/v1/organizations/${Uri.encodeComponent(org)}/$path'));
    request.headers.addAll({'Authorization': 'Bearer $token', 'Accept': 'application/json'});
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final response = await (() async {
      return http.Response.fromStream(await client.send(request));
    })().timeout(const Duration(seconds: 12));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw TeamFailure(response.statusCode);
    }
    return jsonDecode(response.body);
  }

  @override
  Future<List<TeamMember>> members(String token, String org, int offset) async {
    final rows = await _request('GET', token, org, 'members?offset=$offset&limit=50') as List;
    return rows.map((row) => TeamMember(id: row['id'] as String,
      name: row['display_name'] as String, email: row['email'] as String,
      role: row['role'] as String, active: row['active'] as bool)).toList();
  }

  @override
  Future<List<TeamEvent>> audit(String token, String org, int offset) async {
    final rows = await _request('GET', token, org, 'audit?offset=$offset&limit=50') as List;
    return rows.map((row) => TeamEvent(action: row['action'] as String,
      actor: row['actor_name'] as String? ?? row['actor_id'] as String,
      target: row['target_name'] as String? ?? row['target_id'] as String,
      time: DateTime.parse(row['created_at'] as String))).toList();
  }

  @override
  Future<void> add(String token, String org, String email) async {
    await _request('POST', token, org, 'members', body: {'email': email});
  }

  @override
  Future<void> setActive(String token, String org, String id, bool active) async {
    await _request('PATCH', token, org, 'members/${Uri.encodeComponent(id)}', body: {'active': active});
  }
}
