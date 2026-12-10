class Workspace {
  const Workspace({required this.id, required this.name, required this.role});
  final String id;
  final String name;
  final String role;
}

class AccountProfile {
  const AccountProfile({required this.id, required this.name, required this.email});
  final String id;
  final String name;
  final String email;
}

class WorkspaceSnapshot {
  const WorkspaceSnapshot({required this.profile, required this.workspaces});
  final AccountProfile profile;
  final List<Workspace> workspaces;
}

abstract interface class WorkspaceRepository {
  Future<WorkspaceSnapshot> load(String token);
  Future<Workspace> select(String token, String id);
}

class WorkspaceUnavailable implements Exception {
  const WorkspaceUnavailable();
}
