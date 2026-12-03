import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordix_design_system/ordix_design_system.dart';

import '../../../core/localization/ordix_copy.dart';
import 'health_providers.dart';

class StatusPage extends ConsumerWidget {
  const StatusPage({super.key, this.detailed = false});

  final bool detailed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
        padding: EdgeInsets.all(compact ? 20 : 40),
        children: [
          SignalPageHeading(
            path: (detailed ? Copy.systemPath : Copy.overviewPath).of(context),
            title: (detailed ? Copy.systemTitle : Copy.overviewTitle).of(context),
            subtitle: (detailed ? Copy.systemSubtitle : Copy.overviewSubtitle).of(context),
          ),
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
    final colors = Theme.of(context).colorScheme;
    return Row(children: [
      Icon(ok ? Icons.check_circle_outline : Icons.error_outline,
        color: ok ? colors.primary : colors.error),
      const SizedBox(width: 10),
      Expanded(child: Text(ok ? ready : unavailable)),
    ]);
  }
}
