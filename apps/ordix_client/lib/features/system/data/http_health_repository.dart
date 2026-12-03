import 'dart:convert';
import 'package:http/http.dart' as http;
import '../domain/health_repository.dart';

class HttpHealthRepository implements HealthRepository {
  HttpHealthRepository(this.client, this.baseUri);
  final http.Client client;
  final Uri baseUri;

  @override
  Future<bool> isHealthy() => _check('/api/v1/health');

  @override
  Future<bool> isDatabaseReady() => _check('/api/v1/readiness');

  Future<bool> _check(String path) async {
    final response = await client
        .get(baseUri.resolve(path))
        .timeout(const Duration(seconds: 5));
    if (response.statusCode != 200) return false;
    final body = jsonDecode(response.body);
    return body is Map && body['status'] == 'ok';
  }
}
