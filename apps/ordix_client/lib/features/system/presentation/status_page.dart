import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordix_design_system/ordix_design_system.dart';

import '../../../core/localization/ordix_copy.dart';
import 'health_providers.dart';
import '../../contracts/presentation/contracts_page.dart';
import '../../identity/presentation/session_controller.dart';
import '../../organizations/presentation/workspace_providers.dart';

class StatusPage extends ConsumerWidget {
  const StatusPage({super.key, this.detailed = false, this.onNavigate});

  final bool detailed;
  final ValueChanged<int>? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).session;
    final workspace = ref.watch(selectedWorkspaceProvider);
    if(!detailed&&onNavigate!=null&&session!=null&&workspace?.role=='owner'){
      return ListView(padding:const EdgeInsets.fromLTRB(24,24,24,32),children:[Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:1440),child:ContractPortfolio(onNavigate:onNavigate!)))]);
    }
    final api = ref.watch(healthProvider);
    final database = ref.watch(databaseReadyProvider);
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < OrdixBreakpoints.compact;
      final panels = [
        _StatusPanel(label: Copy.api.of(context), state: api,
          ready: Copy.apiConnected.of(context), unavailable: Copy.apiUnavailable.of(context)),
        _StatusPanel(label: Copy.database.of(context), state: database,
          ready: Copy.databaseReady.of(context), unavailable: Copy.databaseUnavailable.of(context)),
      ];
      return ListView(
        padding: EdgeInsets.all(compact ? 16 : 32),
        children: [
          SignalPageHeading(
            path: (detailed ? Copy.systemPath : Copy.overviewPath).of(context),
            title: (detailed ? Copy.systemTitle : Copy.overviewTitle).of(context),
            subtitle: (detailed ? Copy.systemSubtitle : Copy.overviewSubtitle).of(context),
          ),
          if (!detailed && onNavigate != null) ...[
            SignalPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(Copy.accountProfile.of(context), style: Theme.of(context).textTheme.labelSmall),
              const SizedBox(height: 6),
              Text(session?.displayName ?? '', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(workspace?.name ?? Copy.dashboardChooseCompany.of(context)),
              const SizedBox(height: 12),
              OutlinedButton.icon(onPressed: () => onNavigate!(3), icon: const Icon(Icons.business_outlined),
                label: Text(Copy.dashboardSwitchCompany.of(context))),
            ])),
            const SizedBox(height: 16),
            if (workspace?.role == 'owner') ...[
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(onPressed: () => onNavigate!(6), icon: const Icon(Icons.account_tree_outlined), label: Text(Copy.businessScopes.of(context))),
                OutlinedButton.icon(onPressed: () => onNavigate!(7), icon: const Icon(Icons.assignment_outlined), label: Text(Copy.businessContracts.of(context))),
              ]),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(onPressed: () => onNavigate!(5), icon: const Icon(Icons.folder_outlined),
                  label: Text(Copy.dashboardOpenDocuments.of(context))),
                OutlinedButton.icon(onPressed: () => onNavigate!(4), icon: const Icon(Icons.groups_outlined),
                  label: Text(Copy.dashboardOpenTeam.of(context))),
              ]),
              const SizedBox(height: 16),
            ],
            Text(Copy.systemTitle.of(context), style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
          ],
          if (compact) ...[
            panels[0],
            const SizedBox(height: 12),
            panels[1],
          ] else
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: panels[0]),
              const SizedBox(width: 16),
              Expanded(child: panels[1]),
            ]),
          const SizedBox(height: 24),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.icon(
              onPressed: () {
                ref.invalidate(healthProvider);
                ref.invalidate(databaseReadyProvider);
              },
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(Copy.retry.of(context)),
            ),
          ),
          if (detailed) ...[
            const Divider(height: 48),
            Text(Copy.independentChecks.of(context)),
            const SizedBox(height: 8),
            Text(Copy.migrationCheck.of(context)),
          ],
        ],
      );
    });
  }
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({
    required this.label,
    required this.state,
    required this.ready,
    required this.unavailable,
  });

  final String label;
  final AsyncValue<bool> state;
  final String ready;
  final String unavailable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SignalPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.labelSmall?.copyWith(
            color: colors.onSurfaceVariant, letterSpacing: 1)),
          const SizedBox(height: 16),
          state.when(
            data: (ok) => _line(context, ok),
            loading: () => const LinearProgressIndicator(),
            error: (error, stack) => _line(context, false),
          ),
        ],
      ),
    );
  }

  Widget _line(BuildContext context, bool ok) {
    return SignalStatus(
      label: ok ? ready : unavailable,
      tone: ok ? SignalTone.success : SignalTone.error,
    );
  }
}
