import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/ordix_app.dart';
import 'features/settings/data/local_preferences_repository.dart';
import 'features/settings/domain/workspace_preferences.dart';
import 'features/settings/presentation/preferences_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final PreferencesRepository repository;
  try {
    repository = LocalPreferencesRepository(await SharedPreferences.getInstance());
  } catch (_) {
    repository = UnavailablePreferencesRepository();
  }
  runApp(ProviderScope(
    overrides: [preferencesRepositoryProvider.overrideWithValue(repository)],
    child: const OrdixApp(),
  ));
}
