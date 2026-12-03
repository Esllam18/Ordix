import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordix_design_system/ordix_design_system.dart';
import '../features/system/presentation/status_page.dart';

final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.system);

class OrdixApp extends ConsumerWidget {
  const OrdixApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Ordix',
      debugShowCheckedModeBanner: false,
      theme: SignalTheme.light(),
      darkTheme: SignalTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      home: StatusPage(
        onThemeChanged: (value) =>
            ref.read(themeModeProvider.notifier).state = value,
        themeMode: ref.watch(themeModeProvider),
      ),
    );
  }
}
