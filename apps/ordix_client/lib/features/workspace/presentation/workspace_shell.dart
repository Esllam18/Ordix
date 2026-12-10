import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../identity/presentation/session_controller.dart';
import 'package:ordix_design_system/ordix_design_system.dart';

import '../../../core/localization/ordix_copy.dart';
import '../../settings/presentation/settings_page.dart';
import '../../organizations/presentation/workspaces_page.dart';
import '../../organizations/presentation/workspace_providers.dart';
import '../../system/presentation/status_page.dart';
import '../../team/presentation/team_page.dart';
import '../../documents/presentation/documents_page.dart';

class WorkspaceShell extends ConsumerStatefulWidget {
  const WorkspaceShell({super.key});

  @override
  ConsumerState<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends ConsumerState<WorkspaceShell> {
  int section = 0;
  static const icons = [
    Icons.space_dashboard_outlined,
    Icons.dns_outlined,
    Icons.tune_outlined,
    Icons.business_outlined,
    Icons.groups_outlined,
    Icons.folder_outlined,
  ];
  static const mobileSections = [0, 3, 5, 4, 2];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = ref.watch(sessionProvider);
    final nav = theme.extension<SignalNavigation>()!;
    final activeWorkspace = ref.watch(selectedWorkspaceProvider);
    final labels = [Copy.overview, Copy.system, Copy.settings, Copy.workspacesNav, Copy.team, Copy.documents]
        .map((label) => label.of(context)).toList();
    final page = switch (section) {
      0 => const StatusPage(),
      1 => const StatusPage(detailed: true),
      2 => const SettingsPage(),
      3 => const WorkspacesPage(),
      4 => const TeamPage(),
      _ => const DocumentsPage(),
    };
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < OrdixBreakpoints.compact;
      final expanded = constraints.maxWidth >= OrdixBreakpoints.expanded;
      return Scaffold(
        appBar: AppBar(
          backgroundColor: theme.colorScheme.surface,
          title: const OrdixWordmark(),
          centerTitle: false,
          actions: [
            IconButton(
              key: const Key('open-workspaces'),
              tooltip: Copy.myWorkspaces.of(context),
              onPressed: () => setState(() => section = 3),
              icon: const Icon(Icons.account_circle_outlined),
            ),
            if (compact)
              PopupMenuButton<int>(
                tooltip: Copy.system.of(context),
                onSelected: (value) => setState(() => section = value),
                itemBuilder: (context) => [
                  PopupMenuItem(value: 1, child: Text(Copy.system.of(context))),
                  PopupMenuItem(value: 2, child: Text(Copy.settings.of(context))),
                ],
              )
            else
              IconButton(
                tooltip: Copy.appearance.of(context),
                onPressed: () => setState(() => section = 2),
                icon: const Icon(Icons.contrast_outlined),
              ),
            IconButton(
              tooltip: Copy.signOut.of(context),
              onPressed: session.busy ? null : () async {
                await ref.read(sessionProvider.notifier).logout();
                if (!context.mounted) return;
                if (ref.read(sessionProvider).error != null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(Copy.sessionUnavailable.of(context))),
                  );
                }
              },
              icon: const Icon(Icons.logout),
            ),
            const SizedBox(width: 8),
          ],
        ),
        bottomNavigationBar: compact && mobileSections.contains(section)
            ? NavigationBar(
                selectedIndex: mobileSections.indexOf(section),
                onDestinationSelected: (value) => setState(() => section = mobileSections[value]),
                destinations: [
                  for (final i in mobileSections)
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
                    child: ListView(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      children: [
                        if (expanded)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text(activeWorkspace?.name ?? Copy.workspace.of(context),
                              maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: nav.foreground, letterSpacing: 1)),
                          ),
                        const SizedBox(height: 16),
                        for (var i = 0; i < labels.length; i++)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            child: Semantics(
                              selected: section == i,
                              button: true,
                              label: labels[i],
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
                                            Expanded(child: Text(labels[i],
                                              style: TextStyle(color: nav.foreground))),
                                          ],
                                        ],
                                      ),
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
    });
  }
}
