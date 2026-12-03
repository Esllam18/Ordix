import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/workspace_preferences.dart';

final preferencesRepositoryProvider = Provider<PreferencesRepository>((ref) {
  throw StateError('Preferences repository must be injected at bootstrap.');
});

class PreferencesState {
  const PreferencesState(
    this.value, {
    this.saving = false,
    this.failed = false,
  });

  final WorkspacePreferences value;
  final bool saving;
  final bool failed;
}

class PreferencesController extends StateNotifier<PreferencesState> {
  PreferencesController(this.repository)
      : super(PreferencesState(repository.load()));

  final PreferencesRepository repository;

  Future<void> update({
    AppearanceMode? appearance,
    WorkspaceLanguage? language,
  }) async {
    if (state.saving) return;
    final previous = state.value;
    final next = previous.copyWith(appearance: appearance, language: language);
    state = PreferencesState(previous, saving: true);
    try {
      await repository.save(next);
      if (mounted) state = PreferencesState(next);
    } catch (_) {
      if (mounted) state = PreferencesState(previous, failed: true);
    }
  }
}

final preferencesProvider =
    StateNotifierProvider<PreferencesController, PreferencesState>((ref) {
  return PreferencesController(ref.watch(preferencesRepositoryProvider));
});
