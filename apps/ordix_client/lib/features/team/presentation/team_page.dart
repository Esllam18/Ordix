import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordix_design_system/ordix_design_system.dart';

import '../../../core/localization/ordix_copy.dart';
import '../../identity/domain/session.dart';
import '../../identity/presentation/session_controller.dart';
import '../../organizations/domain/workspace.dart';
import '../../organizations/presentation/workspace_providers.dart';
import '../domain/team.dart';
import 'team_providers.dart';

class TeamPage extends ConsumerWidget {
  const TeamPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(selectedWorkspaceProvider);
    final session = ref.watch(sessionProvider).session;
    if (workspace == null || session == null || workspace.role != 'owner') {
      return ListView(padding: const EdgeInsets.all(24), children: [
        SignalPageHeading(path: Copy.teamPath.of(context), title: Copy.team.of(context),
          subtitle: Copy.teamHint.of(context)),
        SignalPanel(child: Text((workspace == null ? Copy.teamChooseWorkspace : Copy.teamOwnerOnly).of(context))),
      ]);
    }
    return _TeamContent(key: ValueKey((session, workspace.id)), session: session, workspace: workspace);
  }
}

class _TeamContent extends ConsumerStatefulWidget {
  const _TeamContent({super.key, required this.session, required this.workspace});
  final Session session;
  final Workspace workspace;

  @override
  ConsumerState<_TeamContent> createState() => _TeamContentState();
}

class _TeamContentState extends ConsumerState<_TeamContent> {
  List<TeamMember> members = [];
  List<TeamEvent> events = [];
  bool audit = false;
  bool busy = true;
  bool failed = false;
  bool denied = false;
  int offset = 0;
  int? errorStatus;

  @override
  void initState() {
    super.initState();
    Future.microtask(load);
  }

  bool get current => mounted &&
      identical(ref.read(sessionProvider).session, widget.session) &&
      ref.read(selectedWorkspaceProvider)?.id == widget.workspace.id;

  void handleError(Object error) {
    if (!current) return;
    if (error is TeamFailure && error.status == 401) {
      ref.read(sessionProvider.notifier).expire(widget.session);
      return;
    }
    setState(() {
      failed = true;
      errorStatus = error is TeamFailure ? error.status : null;
    });
  }

  Future<void> load() async {
    if (!current) return;
    setState(() { busy = true; failed = false; denied = false; errorStatus = null; members = []; events = []; });
    try {
      final repo = ref.read(teamRepositoryProvider);
      if (audit) {
        final result = await repo.audit(widget.session.token, widget.workspace.id, offset);
        if (current) setState(() => events = result);
      } else {
        final result = await repo.members(widget.session.token, widget.workspace.id, offset);
        if (current) setState(() => members = result);
      }
    } catch (error) {
      handleError(error);
      if (current && error is TeamFailure && error.status == 404) {
        setState(() => denied = true);
      }
    } finally {
      if (current) setState(() => busy = false);
    }
  }

  Future<void> mutate(Future<void> Function(TeamRepository) action) async {
    if (busy || !current) return;
    setState(() { busy = true; failed = false; errorStatus = null; });
    try {
      await action(ref.read(teamRepositoryProvider));
    } catch (error) {
      handleError(error);
      if (current) setState(() { busy = false; members = []; events = []; });
      return;
    }
    if (current) {
      offset = 0;
      await load();
    }
  }

  Future<void> addMember() async {
    final value = await showDialog<String>(context: context, builder: (_) => const _AddMemberDialog());
    if (value == null || !current) return;
    await mutate((repo) => repo.add(widget.session.token, widget.workspace.id, value));
  }

  Future<void> toggle(TeamMember member) async {
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: Text((member.active ? Copy.disableMember : Copy.enableMember).of(context)),
      content: Text('${member.name}\n${Copy.memberScopeHint.of(context)}'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(Copy.cancelAction.of(context))),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(Copy.confirmAction.of(context))),
      ],
    ));
    if (confirmed != true || !current) return;
    await mutate((repo) => repo.setActive(widget.session.token, widget.workspace.id, member.id, !member.active));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = audit ? events.length : members.length;
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 640;
      return ListView(padding: EdgeInsets.all(compact ? 16 : 32), children: [
        SignalPageHeading(path: Copy.teamPath.of(context), title: Copy.team.of(context),
          subtitle: widget.workspace.name),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ChoiceChip(label: Text(Copy.membersTab.of(context)), selected: !audit,
            onSelected: busy ? null : (_) { audit = false; offset = 0; load(); }),
          ChoiceChip(label: Text(Copy.auditTab.of(context)), selected: audit,
            onSelected: busy ? null : (_) { audit = true; offset = 0; load(); }),
          OutlinedButton.icon(onPressed: busy ? null : load, icon: const Icon(Icons.refresh),
            label: Text(Copy.refreshList.of(context))),
          if (!audit && !denied)
            FilledButton.icon(onPressed: busy ? null : addMember, icon: const Icon(Icons.person_add_alt_1),
              label: Text(Copy.addMember.of(context))),
        ]),
        const SizedBox(height: 16),
        if (failed) ...[
          SignalStatus(label: (denied ? Copy.teamOwnerOnly :
              errorStatus == 409 ? Copy.teamConflict :
              errorStatus == 404 ? Copy.teamMissing :
              errorStatus == 422 ? Copy.teamInvalidEmail : Copy.teamFailed).of(context),
            tone: SignalTone.error),
          const SizedBox(height: 12),
        ],
        if (busy) const LinearProgressIndicator()
        else if (!denied && count == 0 && !failed)
          SignalPanel(child: Text(Copy.teamEmpty.of(context)))
        else if (!denied)
          if (audit)
            for (final event in events)
              Padding(padding: const EdgeInsets.only(bottom: 8), child: SignalPanel(child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text((switch (event.action) {
                    'member.added' => Copy.eventAdded,
                    'member.disabled' => Copy.eventDisabled,
                    'member.enabled' => Copy.eventEnabled,
                    'document.uploaded' => Copy.eventDocumentUploaded,
                    'document.archived' => Copy.eventDocumentArchived,
                    'document.restored' => Copy.eventDocumentRestored,
                    'document.moved' => Copy.eventDocumentMoved,
                    'document.version_added' => Copy.eventVersionAdded,
                    'folder.created' => Copy.eventFolderCreated,
                    _ => Copy.auditTab,
                  }).of(context), style: theme.textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text('${Copy.eventActor.of(context)}: ${event.actor}'),
                  Text('${(event.action.startsWith('document.') ? Copy.eventDocument : event.action == 'folder.created' ? Copy.folderLabel : Copy.eventTarget).of(context)}: ${event.target}'),
                  Text(MaterialLocalizations.of(context).formatMediumDate(event.time.toLocal()) +
                    ' · ' + MaterialLocalizations.of(context).formatTimeOfDay(
                      TimeOfDay.fromDateTime(event.time.toLocal()))),
                ]),
              ))
          else
            for (final member in members)
              Padding(padding: const EdgeInsets.only(bottom: 8), child: SignalPanel(child:
                Wrap(spacing: 16, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  SizedBox(width: compact ? double.infinity : 240, child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(member.name, style: theme.textTheme.titleMedium),
                      Text(member.email, textDirection: TextDirection.ltr),
                    ],
                  )),
                  Text((member.role == 'owner' ? Copy.ownerRole : Copy.memberRole).of(context)),
                  SignalStatus(label: (member.active ? Copy.memberActive : Copy.memberInactive).of(context),
                    tone: member.active ? SignalTone.success : SignalTone.neutral),
                  if (member.role == 'member')
                    OutlinedButton(onPressed: busy ? null : () => toggle(member),
                      child: Text((member.active ? Copy.disableMember : Copy.enableMember).of(context))),
                ]),
              )),
        const SizedBox(height: 12),
        if (!denied && (offset > 0 || count == 50))
          Wrap(spacing: 12, children: [
            OutlinedButton(onPressed: busy || offset == 0 ? null : () { offset -= 50; load(); },
              child: Text(Copy.previousPage.of(context))),
            OutlinedButton(onPressed: busy || count < 50 ? null : () { offset += 50; load(); },
              child: Text(Copy.nextPage.of(context))),
          ]),
      ]);
    });
  }
}

class _AddMemberDialog extends StatefulWidget {
  const _AddMemberDialog();
  @override
  State<_AddMemberDialog> createState() => _AddMemberDialogState();
}

class _AddMemberDialogState extends State<_AddMemberDialog> {
  final email = TextEditingController();
  final form = GlobalKey<FormState>();

  @override
  void dispose() { email.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(Copy.addMember.of(context)),
    content: SingleChildScrollView(child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(Copy.addExistingHint.of(context)),
      const SizedBox(height: 16),
      TextFormField(controller: email, keyboardType: TextInputType.emailAddress,
        textDirection: TextDirection.ltr, maxLength: 254,
        decoration: InputDecoration(labelText: Copy.email.of(context)),
        validator: (value) => value == null || !value.trim().contains('@')
          ? Copy.teamInvalidEmail.of(context) : null),
    ]))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(Copy.cancelAction.of(context))),
      FilledButton(onPressed: () {
        if (form.currentState!.validate()) Navigator.pop(context, email.text.trim());
      }, child: Text(Copy.confirmAction.of(context))),
    ],
  );
}
