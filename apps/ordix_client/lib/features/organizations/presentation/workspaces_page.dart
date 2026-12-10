import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordix_design_system/ordix_design_system.dart';

import '../../../core/localization/ordix_copy.dart';
import '../../identity/domain/session.dart';
import '../../identity/presentation/session_controller.dart';
import '../domain/workspace.dart';
import 'workspace_providers.dart';

class WorkspacesPage extends ConsumerStatefulWidget {
  const WorkspacesPage({super.key});

  @override
  ConsumerState<WorkspacesPage> createState() => _WorkspacesPageState();
}

class _WorkspacesPageState extends ConsumerState<WorkspacesPage> {
  String? selecting;
  bool failed = false;

  Future<void> select(Session session, Workspace item) async {
    if (selecting != null) return;
    setState(() { selecting = item.id; failed = false; });
    try {
      final verified = await ref.read(workspaceRepositoryProvider).select(session.token, item.id);
      if (!mounted || !identical(ref.read(sessionProvider).session, session)) return;
      ref.read(selectedWorkspaceProvider.notifier).state = verified;
    } on InvalidCredentials {
      if (mounted) ref.read(sessionProvider.notifier).expire(session);
    } catch (_) {
      if (!mounted || !identical(ref.read(sessionProvider).session, session)) return;
      ref.read(selectedWorkspaceProvider.notifier).state = null;
      setState(() => failed = true);
      ref.invalidate(workspaceSnapshotProvider(session));
    } finally {
      if (mounted) setState(() => selecting = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider).session;
    if (session == null) return const SizedBox.shrink();
    final snapshot = ref.watch(workspaceSnapshotProvider(session));
    final selected = ref.watch(selectedWorkspaceProvider);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    void refresh() {
      ref.read(selectedWorkspaceProvider.notifier).state = null;
      ref.invalidate(workspaceSnapshotProvider(session));
      setState(() => failed = false);
    }

    return LayoutBuilder(builder: (context, constraints) {
      return ListView(
        padding: EdgeInsets.all(constraints.maxWidth < OrdixBreakpoints.compact ? 16 : 32),
        children: [
          SignalPageHeading(
            path: Copy.workspacePath.of(context),
            title: Copy.myWorkspaces.of(context),
            subtitle: Copy.workspaceHint.of(context),
          ),
          if (failed && !snapshot.hasError) ...[
            SignalStatus(label: Copy.workspaceLoadFailed.of(context), tone: SignalTone.error),
            const SizedBox(height: 16),
          ],
          snapshot.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, stack) => SignalPanel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SignalStatus(
                  label: (error is InvalidCredentials ? Copy.sessionExpired : Copy.workspaceLoadFailed).of(context),
                  tone: SignalTone.error,
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: error is InvalidCredentials
                      ? () => ref.read(sessionProvider.notifier).expire(session)
                      : refresh,
                  child: Text((error is InvalidCredentials ? Copy.signIn : Copy.retry).of(context)),
                ),
              ]),
            ),
            data: (data) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SignalPanel(
                child: Row(children: [
                  Container(
                    width: 48, height: 48,
                    decoration: BoxDecoration(color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(6)),
                    child: Icon(Icons.person_outline, color: colors.onPrimaryContainer),
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(Copy.accountProfile.of(context), style: theme.textTheme.labelSmall),
                    const SizedBox(height: 5),
                    Text(data.profile.name, style: theme.textTheme.titleMedium),
                    Text(data.profile.email, textDirection: TextDirection.ltr,
                      style: TextStyle(color: colors.onSurfaceVariant)),
                  ])),
                ]),
              ),
              const SizedBox(height: 24),
              Row(children: [
                Expanded(child: Text(Copy.availableWorkspaces.of(context),
                  style: theme.textTheme.titleLarge)),
                IconButton(tooltip: Copy.retry.of(context),
                  onPressed: selecting == null ? refresh : null, icon: const Icon(Icons.refresh)),
              ]),
              const SizedBox(height: 8),
              if (data.workspaces.isEmpty)
                SignalPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.business_outlined, color: colors.onSurfaceVariant),
                  const SizedBox(height: 12),
                  Text(Copy.noWorkspaces.of(context), style: theme.textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text(Copy.noWorkspacesHint.of(context)),
                ]))
              else
                for (final workspace in data.workspaces)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SignalPanel(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(children: [
                          Icon(Icons.business_outlined, color: colors.primary),
                          const SizedBox(width: 12),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(workspace.name, style: theme.textTheme.titleMedium),
                            Text((workspace.role == 'owner' ? Copy.ownerRole : Copy.memberRole).of(context),
                              style: TextStyle(color: colors.onSurfaceVariant)),
                          ])),
                          if (selected?.id == workspace.id)
                            Icon(Icons.check_circle_outline, color: colors.primary),
                        ]),
                        const SizedBox(height: 12),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: selected?.id == workspace.id
                              ? SignalStatus(label: Copy.currentWorkspace.of(context), tone: SignalTone.success)
                              : OutlinedButton(
                                  key: ValueKey('select-${workspace.id}'),
                                  onPressed: selecting == null ? () => select(session, workspace) : null,
                                  child: Text((selecting == workspace.id ? Copy.selectingWorkspace : Copy.selectWorkspace).of(context)),
                                ),
                        ),
                      ]),
                    ),
                  ),
            ]),
          ),
        ],
      );
    });
  }
}
