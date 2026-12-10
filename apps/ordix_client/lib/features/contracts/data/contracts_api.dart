import 'dart:convert';
import 'package:http/http.dart' as http;

class ContractFailure implements Exception {
  const ContractFailure(this.status);
  final int status;
}

class ContractsApi {
  ContractsApi(this.client, this.base);
  final http.Client client;
  final Uri base;

  Future<dynamic> request(String token, String org, String path, {Map<String,String>? query, Map<String,Object?>? body, bool post = false}) async {
    final uri = base.resolve('/api/v1/organizations/${Uri.encodeComponent(org)}/$path').replace(queryParameters: query);
    final response = await (post
      ? client.post(uri, headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'}, body: jsonEncode(body ?? {}))
      : client.get(uri, headers: {'Authorization': 'Bearer $token'})).timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) throw ContractFailure(response.statusCode);
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  Future<List<Map<String,dynamic>>> list(String token, String org, String path, {Map<String,String>? query}) async =>
    (await request(token, org, path, query: query) as List).cast<Map<String,dynamic>>();
}
