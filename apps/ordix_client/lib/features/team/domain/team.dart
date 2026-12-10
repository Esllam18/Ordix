class TeamMember {
  const TeamMember({required this.id, required this.name, required this.email,
    required this.role, required this.active});
  final String id;
  final String name;
  final String email;
  final String role;
  final bool active;
}

class TeamEvent {
  const TeamEvent({required this.action, required this.actor, required this.target,
    required this.time});
  final String action;
  final String actor;
  final String target;
  final DateTime time;
}

class TeamFailure implements Exception {
  const TeamFailure(this.status);
  final int status;
}

abstract interface class TeamRepository {
  Future<List<TeamMember>> members(String token, String org, int offset);
  Future<List<TeamEvent>> audit(String token, String org, int offset);
  Future<void> add(String token, String org, String email);
  Future<void> setActive(String token, String org, String id, bool active);
}
