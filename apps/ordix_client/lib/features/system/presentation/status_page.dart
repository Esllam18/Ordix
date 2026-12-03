import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordix_design_system/ordix_design_system.dart';
import 'health_providers.dart';

class StatusPage extends ConsumerWidget {
  const StatusPage({
    super.key,
    required this.themeMode,
    required this.onThemeChanged,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final health = ref.watch(healthProvider);
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < OrdixBreakpoints.compact;
            return Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(compact ? 16 : 40),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 840),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('ORDIX.', style: theme.textTheme.headlineMedium),
                      const SizedBox(height: 8),
                      const Text('Order in every detail.'),
                      const SizedBox(height: 32),
                      Text('Workspace / Foundation',
                          style: theme.textTheme.titleLarge),
                      const Divider(),
                      health.when(
                        data: (ok) =>
                            Text(ok ? 'API connected' : 'API unavailable'),
                        loading: () => const LinearProgressIndicator(),
                        error: (error, stack) => const Text('API unavailable'),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          FilledButton(
                            onPressed: () => ref.invalidate(healthProvider),
                            child: const Text('Retry connection'),
                          ),
                          DropdownButton<ThemeMode>(
                            value: themeMode,
                            onChanged: (value) {
                              if (value != null) onThemeChanged(value);
                            },
                            items: const [
                              DropdownMenuItem(
                                  value: ThemeMode.system,
                                  child: Text('System')),
                              DropdownMenuItem(
                                  value: ThemeMode.light, child: Text('Light')),
                              DropdownMenuItem(
                                  value: ThemeMode.dark, child: Text('Dark')),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
