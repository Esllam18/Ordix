import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ordix_client/features/settings/data/local_preferences_repository.dart';
import 'package:ordix_client/features/settings/domain/workspace_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('round trips saved preferences', () async {
    SharedPreferences.setMockInitialValues({});
    final repository = LocalPreferencesRepository(await SharedPreferences.getInstance());
    await repository.save(const WorkspacePreferences(
      appearance: AppearanceMode.dark,
      language: WorkspaceLanguage.ar,
    ));
    final restored = repository.load();
    expect(restored.appearance, AppearanceMode.dark);
    expect(restored.language, WorkspaceLanguage.ar);
  });

  test('invalid stored preferences fall back to defaults', () async {
    SharedPreferences.setMockInitialValues({
      LocalPreferencesRepository.storageKey: '{bad json',
    });
    final repository = LocalPreferencesRepository(await SharedPreferences.getInstance());
    expect(repository.load().appearance, AppearanceMode.system);
    expect(repository.load().language, WorkspaceLanguage.en);
  });
}
