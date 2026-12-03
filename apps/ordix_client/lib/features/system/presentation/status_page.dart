import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordix_design_system/ordix_design_system.dart';
import 'health_providers.dart';

class StatusPage extends ConsumerWidget {
  const StatusPage({super.key, this.detailed = false});

  final bool detailed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(healthProvider);
    final database = ref.watch(databaseReadyProvider);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < OrdixBreakpoints.compact;
        final panels = [
          _StatusPanel(label: 'APPLICATION / API', state: api,
              ready: 'API connected', unavailable: 'API unavailable'),
          _StatusPanel(label: 'PERSISTENCE / POSTGRESQL', state: database,
              ready: 'Database ready', unavailable: 'Database not ready'),
        ];

        return ListView(
          padding: EdgeInsets.all(compact ? 20 : 40),
          children: [
            Text(detailed ? 'WORKSPACE / SYSTEM' : 'WORKSPACE / OVERVIEW',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant, letterSpacing: 1.5)),
            const SizedBox(height: 12),
            Text(detailed ? 'System status.' : 'Work, in order.',
                style: theme.textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(detailed ? 'Live service checks.' : 'Your workspace foundation.',
                style: TextStyle(color: colors.onSurfaceVariant)),
            const Divider(height: 48),
            if (compact)
              ...panels
            else
              Row(children: [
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
                label: const Text('Retry connection'),
              ),
            ),
            if (detailed) ...[
              const Divider(height: 48),
              const Text('API liveness and database readiness are checked separately.'),
              const SizedBox(height: 8),
              const Text('Database readiness requires an initialized migration history.'),
            ],
          ],
        );
      },
    );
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
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(4),
      ),
      padding: const EdgeInsets.all(20),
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
