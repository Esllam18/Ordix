enum AppearanceMode { system, light, dark }

enum WorkspaceLanguage { en, ar }

class WorkspacePreferences {
  const WorkspacePreferences({
    this.appearance = AppearanceMode.system,
    this.language = WorkspaceLanguage.en,
  });

  final AppearanceMode appearance;
  final WorkspaceLanguage language;

  WorkspacePreferences copyWith({
    AppearanceMode? appearance,
    WorkspaceLanguage? language,
  }) =>
      WorkspacePreferences(
        appearance: appearance ?? this.appearance,
        language: language ?? this.language,
      );
}

abstract interface class PreferencesRepository {
  WorkspacePreferences load();
  Future<void> save(WorkspacePreferences value);
}
