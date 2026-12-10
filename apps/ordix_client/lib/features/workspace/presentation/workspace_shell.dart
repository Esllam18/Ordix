import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../../contracts/presentation/contracts_page.dart';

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
    Icons.account_tree_outlined,
    Icons.assignment_outlined,
    Icons.playlist_add_check_outlined,
    Icons.receipt_long_outlined,
  ];
  static const mobileSections = [0, 3, 5, 4, 2];

  Future<void> openNavigation(List<String> labels) async {
    final result = await showDialog<int>(
      context: context,
      builder: (context) => _NavigationSearch(labels: labels, icons: icons),
    );
    if (mounted && result != null) setState(() => section = result);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = ref.watch(sessionProvider);
    final nav = theme.extension<SignalNavigation>()!;
    final activeWorkspace = ref.watch(selectedWorkspaceProvider);
    final labels = [Copy.overview, Copy.system, Copy.settings, Copy.workspacesNav, Copy.team, Copy.documents, Copy.businessScopes, Copy.businessContracts, Copy.businessWorkOrders, Copy.businessClaims]
        .map((label) => label.of(context)).toList();
    final page = switch (section) {
      0 => StatusPage(onNavigate: (value) => setState(() => section = value)),
      1 => const StatusPage(detailed: true),
      2 => const SettingsPage(),
      3 => const WorkspacesPage(),
      4 => const TeamPage(),
      5 => const DocumentsPage(),
      6 => ContractsPage(showScopes: true, onNavigate: (value) => setState(() => section = value)),
      7 => ContractsPage(showScopes: false, onNavigate: (value) => setState(() => section = value)),
      8 => WorkOrdersPage(onNavigate: (value) => setState(() => section = value)),
      _ => ClaimsPage(onNavigate: (value) => setState(() => section = value)),
    };
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < OrdixBreakpoints.compact;
      final expanded = constraints.maxWidth >= OrdixBreakpoints.expanded;
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyK, control: true): () => openNavigation(labels),
          const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () => openNavigation(labels),
        },
        child: Focus(autofocus: true, child: Scaffold(
        appBar: AppBar(
          backgroundColor: theme.colorScheme.surface,
          title: const FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: OrdixWordmark(),
          ),
          centerTitle: false,
          toolbarHeight: compact ? 56 : 64,
          titleSpacing: compact ? 12 : 20,
          actions: [
            IconButton(key: const Key('navigation-search'), tooltip: Copy.quickNavigation.of(context),
              onPressed: () => openNavigation(labels), icon: const Icon(Icons.search)),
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
                  PopupMenuItem(value: 6, child: Text(Copy.businessScopes.of(context))),
                  PopupMenuItem(value: 7, child: Text(Copy.businessContracts.of(context))),
                  PopupMenuItem(value: 8, child: Text(Copy.businessWorkOrders.of(context))),
                  PopupMenuItem(value: 9, child: Text(Copy.businessClaims.of(context))),
                  PopupMenuItem(value: 1, child: Text(Copy.system.of(context))),
                  PopupMenuItem(value: 0, child: Text(Copy.overview.of(context))),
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
        bottomNavigationBar: compact
            ? NavigationBar(
                selectedIndex: mobileSections.contains(section) ? mobileSections.indexOf(section) : 0,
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
                  width: expanded ? 224 : 64,
                  child: ColoredBox(
                    color: nav.background,
                    child: ListView(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      children: [
                        if (expanded)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text(activeWorkspace?.name ?? Copy.workspace.of(context),
                              maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: nav.foreground, fontWeight: FontWeight.w700)),
                          ),
                        const SizedBox(height: 16),
                        for (final i in [0, 3, 6, 7, 8, 9, 5, 4, 2, 1]) ...[
                          if (expanded && (i == 0 || i == 2))
                            Padding(padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 12, 6),
                              child: Text((i == 0 ? Copy.navigationWork : Copy.navigationAdmin).of(context),
                                style: theme.textTheme.labelSmall?.copyWith(color: nav.foreground.withAlpha(170)))),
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
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                      child: Row(
                                        mainAxisAlignment: expanded
                                            ? MainAxisAlignment.start
                                            : MainAxisAlignment.center,
                                        children: [
                                          Icon(icons[i], color: section == i ? const Color(0xFFD0E87A) : nav.foreground, size: 20),
                                          if (expanded) ...[
                                            const SizedBox(width: 12),
                                            Expanded(child: Text(labels[i],
                                              style: TextStyle(color: section == i ? const Color(0xFFD0E87A) : nav.foreground,
                                                fontSize: 13, fontWeight: section == i ? FontWeight.w600 : FontWeight.w400))),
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
                      ],
                    ),
                  ),
                ),
              Expanded(child: page),
            ],
          ),
        ),
      )));
    });
  }
}

class _NavigationSearch extends StatefulWidget {
  const _NavigationSearch({required this.labels, required this.icons});
  final List<String> labels;
  final List<IconData> icons;

  @override
  State<_NavigationSearch> createState() => _NavigationSearchState();
}

class _NavigationSearchState extends State<_NavigationSearch> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final entries = [0, 3, 6, 7, 8, 9, 5, 4, 2, 1].where((i) =>
      widget.labels[i].toLowerCase().contains(query.trim().toLowerCase())).toList();
    return AlertDialog(
      title: Text(Copy.quickNavigation.of(context)),
      content: SizedBox(width: 420, height: 280, child: Column(children: [
        TextField(autofocus: true, onChanged: (value) => setState(() => query = value),
          onSubmitted: (_) { if (entries.isNotEmpty) Navigator.pop(context, entries.first); },
          decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: Copy.findSection.of(context))),
        const SizedBox(height: 8),
        Expanded(child: ListView(children: [
          if (entries.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(Copy.noSections.of(context))),
          for (final i in entries)
            ListTile(dense: true, leading: Icon(widget.icons[i]), title: Text(widget.labels[i]),
              onTap: () => Navigator.pop(context, i)),
        ])),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(Copy.cancelAction.of(context)))],
    );
  }
}
