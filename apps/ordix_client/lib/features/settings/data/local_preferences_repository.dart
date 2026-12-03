import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/workspace_preferences.dart';

class LocalPreferencesRepository implements PreferencesRepository {
  LocalPreferencesRepository(this.storage);

  final SharedPreferences storage;
  static const storageKey = 'ordix.workspace.preferences.v1';

  @override
  WorkspacePreferences load() {
    try {
      final raw = storage.getString(storageKey);
      if (raw == null) return const WorkspacePreferences();
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return const WorkspacePreferences();
      final appearance = AppearanceMode.values.firstWhere(
        (value) => value.name == decoded['appearance'],
        orElse: () => AppearanceMode.system,
      );
      final language = WorkspaceLanguage.values.firstWhere(
        (value) => value.name == decoded['language'],
        orElse: () => WorkspaceLanguage.en,
      );
      return WorkspacePreferences(appearance: appearance, language: language);
    } on FormatException {
      return const WorkspacePreferences();
    } on TypeError {
      return const WorkspacePreferences();
    }
  }

  @override
  Future<void> save(WorkspacePreferences value) async {
    final saved = await storage.setString(
      storageKey,
      jsonEncode({
        'appearance': value.appearance.name,
        'language': value.language.name,
      }),
    );
    if (!saved) throw StateError('Could not save workspace preferences.');
  }
}

class UnavailablePreferencesRepository implements PreferencesRepository {
  @override
  WorkspacePreferences load() => const WorkspacePreferences();

  @override
  Future<void> save(WorkspacePreferences value) async {
    throw StateError('Local preferences storage is unavailable.');
  }
}
