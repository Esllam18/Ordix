import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/api_config.dart';
import '../data/http_identity_repository.dart';
import '../data/google_browser.dart';
import '../domain/session.dart';

enum SessionError { invalid, unavailable, googleFailed, googleUnconfigured, googleConflict }

class SessionState {
  const SessionState({this.session, this.busy = false, this.error});

  final Session? session;
  final bool busy;
  final SessionError? error;
}

final identityRepositoryProvider = Provider<IdentityRepository>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return HttpIdentityRepository(client, apiBaseUri());
});

final initialSessionProvider = Provider<Session?>((ref) => null);

final sessionProvider = StateNotifierProvider<SessionController, SessionState>((ref) {
  return SessionController(ref.watch(identityRepositoryProvider), ref.watch(initialSessionProvider));
});

class SessionController extends StateNotifier<SessionState> {
  SessionController(this.repository, Session? initial)
      : super(SessionState(session: initial));

  final IdentityRepository repository;

  Future<void> login(String email, String password) async {
    if (state.busy || state.session != null) return;
    state = const SessionState(busy: true);
    try {
      final session = await repository.login(email, password);
      if (mounted) state = SessionState(session: session);
    } on InvalidCredentials {
      if (mounted) state = const SessionState(error: SessionError.invalid);
    } catch (_) {
      if (mounted) state = const SessionState(error: SessionError.unavailable);
    }
  }

  Future<void> finishGoogle(String result) async {
    if (state.busy || state.session != null) return;
    if (result != 'done') {
      state = SessionState(error: result == 'unconfigured'
          ? SessionError.googleUnconfigured : SessionError.googleFailed);
      return;
    }
    state = const SessionState(busy: true);
    try {
      final session = await completeGoogleLogin();
      if (mounted) state = SessionState(session: session);
    } on GoogleAccountConflict {
      if (mounted) state = const SessionState(error: SessionError.googleConflict);
    } catch (_) {
      if (mounted) state = const SessionState(error: SessionError.googleFailed);
    }
  }

  void expire(Session expected) {
    if (identical(state.session, expected)) state = const SessionState();
  }

  Future<void> logout() async {
    final session = state.session;
    if (session == null || state.busy) return;
    state = SessionState(session: session, busy: true);
    try {
      await repository.logout(session);
      if (mounted) state = const SessionState();
    } catch (_) {
      if (mounted) state = SessionState(session: session, error: SessionError.unavailable);
    }
  }
}
