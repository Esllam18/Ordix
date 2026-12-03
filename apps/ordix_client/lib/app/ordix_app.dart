import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordix_design_system/ordix_design_system.dart';

import '../features/settings/presentation/preferences_controller.dart';
import '../features/identity/presentation/login_page.dart';
import '../features/identity/presentation/session_controller.dart';
import '../features/workspace/presentation/workspace_shell.dart';

class OrdixApp extends ConsumerWidget {
  const OrdixApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(preferencesProvider).value;
    return MaterialApp(
      title: 'Ordix',
      debugShowCheckedModeBanner: false,
      theme: SignalTheme.light(),
      darkTheme: SignalTheme.dark(),
      themeMode: ThemeMode.values.byName(preferences.appearance.name),
      locale: Locale(preferences.language.name),
      supportedLocales: const [Locale('en'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: ref.watch(sessionProvider).session == null
          ? const LoginPage()
          : const WorkspaceShell(),
    );
  }
}
