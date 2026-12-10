import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../../../core/config/api_config.dart';
import '../../identity/domain/session.dart';
import '../../identity/presentation/session_controller.dart';
import '../data/http_workspace_repository.dart';
import '../domain/workspace.dart';

final workspaceRepositoryProvider = Provider<WorkspaceRepository>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return HttpWorkspaceRepository(client, apiBaseUri());
});

final workspaceSnapshotProvider = FutureProvider.autoDispose.family<WorkspaceSnapshot, Session>(
  (ref, session) => ref.watch(workspaceRepositoryProvider).load(session.token),
);

// Session-local context only. Backend authorization never trusts this selection.
final selectedWorkspaceProvider = StateProvider<Workspace?>((ref) {
  ref.watch(sessionProvider.select((state) => state.session));
  return null;
});
