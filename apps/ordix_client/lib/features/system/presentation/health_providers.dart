import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../../../core/config/api_config.dart';
import '../data/http_health_repository.dart';
import '../domain/health_repository.dart';

final healthRepositoryProvider = Provider<HealthRepository>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return HttpHealthRepository(client, apiBaseUri());
});

final healthProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(healthRepositoryProvider).isHealthy(),
);

final databaseReadyProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(healthRepositoryProvider).isDatabaseReady(),
);
