import 'dart:convert';
import 'package:http/http.dart' as http;

import '../domain/session.dart';

class HttpIdentityRepository implements IdentityRepository {
  HttpIdentityRepository(this.client, this.baseUri);

  final http.Client client;
  final Uri baseUri;

  @override
  Future<Session> login(String email, String password) async {
    final response = await client.post(
      baseUri.resolve('/api/v1/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    ).timeout(const Duration(seconds: 15));
    if (response.statusCode == 401) throw const InvalidCredentials();
    if (response.statusCode != 200) throw StateError('Login unavailable');
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final user = data['user'] as Map<String, dynamic>;
    return Session(
      token: data['access_token'] as String,
      displayName: user['display_name'] as String,
      email: user['email'] as String,
    );
  }

  @override
  Future<void> logout(Session session) async {
    final response = await client.post(
      baseUri.resolve('/api/v1/auth/logout'),
      headers: {'Authorization': 'Bearer ${session.token}'},
    ).timeout(const Duration(seconds: 10));
    if (response.statusCode != 204 && response.statusCode != 401) {
      throw StateError('Logout unavailable');
    }
  }
}
