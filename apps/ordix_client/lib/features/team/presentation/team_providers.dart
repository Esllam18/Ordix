import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../../../core/config/api_config.dart';
import '../data/http_team_repository.dart';
import '../domain/team.dart';

final teamRepositoryProvider = Provider<TeamRepository>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return HttpTeamRepository(client, apiBaseUri());
});
