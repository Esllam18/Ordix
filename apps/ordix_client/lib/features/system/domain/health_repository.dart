abstract interface class HealthRepository {
  Future<bool> isHealthy();
  Future<bool> isDatabaseReady();
}
