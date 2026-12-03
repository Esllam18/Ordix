import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordix_design_system/ordix_design_system.dart';

import '../../../core/localization/ordix_copy.dart';
import '../../design_lab/presentation/design_lab_page.dart';
import '../domain/workspace_preferences.dart';
import 'preferences_controller.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(preferencesProvider);
    final controller = ref.read(preferencesProvider.notifier);
    final theme = Theme.of(context);
    return LayoutBuilder(builder: (context, constraints) {
      return ListView(
        padding: EdgeInsets.all(
          constraints.maxWidth < OrdixBreakpoints.compact ? 20 : 40,
        ),
        children: [
          SignalPageHeading(
            path: Copy.settingsPath.of(context),
            title: Copy.settings.of(context),
            subtitle: Copy.localHint.of(context),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const DesignLabPage()),
              ),
              icon: const Icon(Icons.design_services_outlined),
              label: Text(Copy.designLab.of(context)),
            ),
          ),
          SignalPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(Copy.appearance.of(context), style: theme.textTheme.titleLarge),
                const SizedBox(height: 6),
                Text(Copy.appearanceHint.of(context)),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final mode in AppearanceMode.values)
                      ChoiceChip(
                        label: Text(switch (mode) {
                          AppearanceMode.system => Copy.systemTheme.of(context),
                          AppearanceMode.light => Copy.light.of(context),
                          AppearanceMode.dark => Copy.dark.of(context),
                        }),
                        selected: state.value.appearance == mode,
                        onSelected: state.saving ? null : (selected) {
                          if (selected) controller.update(appearance: mode);
                        },
                      ),
                  ],
                ),
                const Divider(height: 40),
                Text(Copy.language.of(context), style: theme.textTheme.titleLarge),
                const SizedBox(height: 6),
                Text(Copy.languageHint.of(context)),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final language in WorkspaceLanguage.values)
                      ChoiceChip(
                        label: Text(language == WorkspaceLanguage.en ? 'English' : 'العربية'),
                        selected: state.value.language == language,
                        onSelected: state.saving ? null : (selected) {
                          if (selected) controller.update(language: language);
                        },
                      ),
                  ],
                ),
                if (state.saving) ...[
                  const SizedBox(height: 16),
                  Text(Copy.saving.of(context)),
                ],
                if (state.failed) ...[
                  const SizedBox(height: 16),
                  Text(Copy.saveFailed.of(context),
                    style: TextStyle(color: theme.colorScheme.error)),
                ],
              ],
            ),
          ),
        ],
      );
    });
  }
}
