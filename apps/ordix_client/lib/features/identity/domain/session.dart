class Session {
  const Session({required this.token, required this.displayName, required this.email});

  final String token;
  final String displayName;
  final String email;
}

class InvalidCredentials implements Exception {
  const InvalidCredentials();
}

abstract interface class IdentityRepository {
  Future<Session> login(String email, String password);
  Future<void> logout(Session session);
}

class GoogleAccountConflict implements Exception {
  const GoogleAccountConflict();
}
