import 'package:flutter/material.dart';
import 'package:ordix_design_system/ordix_design_system.dart';
import '../../system/presentation/status_page.dart';

class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({
    super.key,
    required this.themeMode,
    required this.onThemeChanged,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;

  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  int section = 0;
  static const labels = ['Overview', 'System', 'Settings'];
  static const icons = [
    Icons.space_dashboard_outlined,
    Icons.dns_outlined,
    Icons.tune_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final nav = theme.extension<SignalNavigation>()!;
    final page = section == 0
        ? const StatusPage()
        : section == 1
            ? const StatusPage(detailed: true)
            : _Settings(
                value: widget.themeMode,
                onChanged: widget.onThemeChanged,
              );

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < OrdixBreakpoints.compact;
        final expanded = constraints.maxWidth >= OrdixBreakpoints.expanded;
        return Scaffold(
          appBar: AppBar(
            backgroundColor: colors.surface,
            title: const Text('ordix.', style: TextStyle(fontWeight: FontWeight.w800)),
            centerTitle: false,
            actions: [
              IconButton(
                tooltip: 'Appearance settings',
                onPressed: () => setState(() => section = 2),
                icon: const Icon(Icons.contrast_outlined),
              ),
              const SizedBox(width: 8),
            ],
          ),
          bottomNavigationBar: compact
              ? NavigationBar(
                  selectedIndex: section,
                  onDestinationSelected: (value) => setState(() => section = value),
                  destinations: [
                    for (var i = 0; i < labels.length; i++)
                      NavigationDestination(icon: Icon(icons[i]), label: labels[i]),
                  ],
                )
              : null,
          body: SafeArea(
            top: false,
            child: Row(
              children: [
                if (!compact)
                  SizedBox(
                    width: expanded ? 208 : 72,
                    child: ColoredBox(
                      color: nav.background,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 24),
                          if (expanded)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: Text('WORKSPACE / 01',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: nav.foreground,
                                    letterSpacing: 1.5,
                                  )),
                            ),
                          const SizedBox(height: 16),
                          for (var i = 0; i < labels.length; i++)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              child: Material(
                                color: section == i ? nav.selected : nav.background,
                                borderRadius: BorderRadius.circular(4),
                                child: Tooltip(
                                  message: labels[i],
                                  child: InkWell(
                                    onTap: () => setState(() => section = i),
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Row(
                                        mainAxisAlignment: expanded
                                            ? MainAxisAlignment.start
                                            : MainAxisAlignment.center,
                                        children: [
                                          Icon(icons[i], color: nav.foreground, size: 20),
                                          if (expanded) ...[
                                            const SizedBox(width: 12),
                                            Expanded(child: Text(labels[i], style: TextStyle(color: nav.foreground))),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                Expanded(child: page),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Settings extends StatelessWidget {
  const _Settings({required this.value, required this.onChanged});

  final ThemeMode value;
  final ValueChanged<ThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('WORKSPACE / SETTINGS', style: theme.textTheme.labelSmall),
        const SizedBox(height: 12),
        Text('Appearance', style: theme.textTheme.headlineMedium),
        const Divider(height: 40),
        const Text('Choose your workspace appearance.'),
        const SizedBox(height: 16),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: DropdownButton<ThemeMode>(
            value: value,
            onChanged: (mode) {
              if (mode != null) onChanged(mode);
            },
            items: const [
              DropdownMenuItem(value: ThemeMode.system, child: Text('System')),
              DropdownMenuItem(value: ThemeMode.light, child: Text('Light')),
              DropdownMenuItem(value: ThemeMode.dark, child: Text('Dark')),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text('Theme selection applies to this session.'),
      ],
    );
  }
}
