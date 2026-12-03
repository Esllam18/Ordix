import 'dart:convert';
import 'package:http/http.dart' as http;
import '../domain/health_repository.dart';

class HttpHealthRepository implements HealthRepository {
  HttpHealthRepository(this.client, this.baseUri);
  final http.Client client;
  final Uri baseUri;

  @override
  Future<bool> isHealthy() async {
    final response = await client
        .get(baseUri.resolve('/api/v1/health'))
        .timeout(const Duration(seconds: 5));
    if (response.statusCode != 200) return false;
    final body = jsonDecode(response.body);
    return body is Map && body['status'] == 'ok';
  }
}
