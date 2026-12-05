import 'dart:convert';

import 'package:http/browser_client.dart';
import 'package:web/web.dart' as web;

import '../../../core/config/api_config.dart';
import '../domain/session.dart';

bool get googleBrowserSupported =>
    Uri.base.origin == 'http://localhost:7357' &&
    apiBaseUri().origin == 'http://localhost:8010';

String? takeGoogleResult() {
  final uri = Uri.base;
  final result = uri.queryParameters['google'];
  if (result == null) return null;
  final query = Map<String, String>.of(uri.queryParameters)..remove('google');
  final clean = uri.replace(queryParameters: query);
  web.window.history.replaceState(null, '', clean.toString());
  return result;
}

void beginGoogleLogin() {
  web.window.location.assign(
    apiBaseUri().resolve('/api/v1/auth/google/start').toString(),
  );
}

Future<Session> completeGoogleLogin() async {
  final client = BrowserClient()..withCredentials = true;
  try {
    final response = await client.post(
      apiBaseUri().resolve('/api/v1/auth/google/complete'),
    ).timeout(const Duration(seconds: 15));
    if (response.statusCode == 409) throw const GoogleAccountConflict();
    if (response.statusCode != 200) throw StateError('Google sign-in failed');
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final user = body['user'] as Map<String, dynamic>;
    return Session(
      token: body['access_token'] as String,
      displayName: user['display_name'] as String,
      email: user['email'] as String,
    );
  } finally {
    client.close();
  }
}
