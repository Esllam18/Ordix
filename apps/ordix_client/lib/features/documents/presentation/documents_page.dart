import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordix_design_system/ordix_design_system.dart';

import '../../../core/localization/ordix_copy.dart';
import '../../identity/domain/session.dart';
import '../../identity/presentation/session_controller.dart';
import '../../organizations/domain/workspace.dart';
import '../../organizations/presentation/workspace_providers.dart';
import '../domain/document.dart';
import 'document_providers.dart';

class DocumentsPage extends ConsumerWidget {
  const DocumentsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).session;
    final workspace = ref.watch(selectedWorkspaceProvider);
    if (session == null || workspace == null || workspace.role != 'owner') {
      return ListView(padding: const EdgeInsets.all(24), children: [
        SignalPageHeading(path: Copy.documentsPath.of(context), title: Copy.documents.of(context),
          subtitle: Copy.documentsHint.of(context)),
        SignalPanel(child: Text((workspace == null ? Copy.teamChooseWorkspace : Copy.documentOwnerOnly).of(context))),
      ]);
    }
    return _DocumentRegister(key: ValueKey((session, workspace.id)), session: session, workspace: workspace);
  }
}

class _DocumentRegister extends ConsumerStatefulWidget {
  const _DocumentRegister({super.key, required this.session, required this.workspace});
  final Session session;
  final Workspace workspace;

  @override
  ConsumerState<_DocumentRegister> createState() => _DocumentRegisterState();
}

class _DocumentRegisterState extends ConsumerState<_DocumentRegister> {
  List<DocumentRecord> records = [];
  bool busy = true;
  bool denied = false;
  Copy? error;
  int offset = 0;

  bool get current => mounted &&
      identical(ref.read(sessionProvider).session, widget.session) &&
      ref.read(selectedWorkspaceProvider)?.id == widget.workspace.id;

  @override
  void initState() {
    super.initState();
    Future.microtask(load);
  }

  void failure(Object value, {bool list = false}) {
    if (!current) return;
    final status = value is DocumentFailure ? value.status : null;
    if (status == 401) {
      ref.read(sessionProvider.notifier).expire(widget.session);
      return;
    }
    setState(() {
      denied = list && status == 404;
      if (list || status == 404) records = [];
      error = switch (status) {
        404 => Copy.documentDenied,
        413 || 422 || 415 => Copy.documentInvalid,
        _ => Copy.documentFailed,
      };
    });
  }

  Future<void> load() async {
    if (!current) return;
    setState(() { busy = true; error = null; denied = false; records = []; });
    try {
      final result = await ref.read(documentsRepositoryProvider)
        .list(widget.session.token, widget.workspace.id, offset);
      if (current) setState(() => records = result);
    } catch (value) {
      failure(value, list: true);
    } finally {
      if (current) setState(() => busy = false);
    }
  }

  Future<void> upload() async {
    if (!current || busy) return;
    setState(() { busy = true; error = null; });
    try {
      final picked = await ref.read(documentPickerProvider).pick();
      if (!current || picked == null) return;
      await ref.read(documentsRepositoryProvider).upload(
        widget.session.token, widget.workspace.id, picked.name, picked.bytes);
      if (current) {
        offset = 0;
        await load();
      }
    } catch (value) {
      failure(value);
    } finally {
      if (current) setState(() => busy = false);
    }
  }

  Future<void> download(DocumentRecord record) async {
    if (!current || busy) return;
    setState(() { busy = true; error = null; });
    try {
      final bytes = await ref.read(documentsRepositoryProvider)
        .download(widget.session.token, widget.workspace.id, record);
      if (!current) return;
      await ref.read(documentPickerProvider).save(record.name, bytes);
    } catch (value) {
      failure(value);
    } finally {
      if (current) setState(() => busy = false);
    }
  }

  String sizeLabel(DocumentRecord record) {
    if (record.size >= 1024 * 1024) return '${(record.size / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(record.size / 1024).ceil()} KB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 700 || MediaQuery.textScalerOf(context).scale(14) > 20;
      return ListView(padding: EdgeInsets.all(compact ? 16 : 32), children: [
        SignalPageHeading(path: Copy.documentsPath.of(context), title: Copy.documents.of(context),
          subtitle: widget.workspace.name),
        Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          FilledButton.icon(onPressed: busy || denied ? null : upload,
            icon: const Icon(Icons.upload_file_outlined), label: Text(Copy.uploadDocument.of(context))),
          OutlinedButton.icon(onPressed: busy ? null : load, icon: const Icon(Icons.refresh),
            label: Text(Copy.refreshList.of(context))),
          Text(Copy.documentLimits.of(context), style: theme.textTheme.bodySmall),
        ]),
        const SizedBox(height: 20),
        if (busy) ...[const LinearProgressIndicator(), const SizedBox(height: 16)],
        if (error != null) ...[
          SignalStatus(label: error!.of(context), tone: SignalTone.error),
          const SizedBox(height: 16),
        ],
        if (records.isEmpty && !busy && error == null)
          SignalPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.folder_open_outlined, color: colors.onSurfaceVariant, size: 32),
            const SizedBox(height: 12),
            Text(Copy.documentsEmpty.of(context), style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(Copy.documentsEmptyHint.of(context)),
          ])),
        if (records.isNotEmpty)
          SignalPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!compact) ...[
              Row(children: [
                Expanded(flex: 4, child: Text(Copy.nameColumn.of(context))),
                Expanded(child: Text(Copy.documentSize.of(context))),
                Expanded(flex: 2, child: Text(Copy.documentDate.of(context))),
                const SizedBox(width: 48),
              ]),
              const Divider(height: 24),
            ],
            for (var i = 0; i < records.length; i++) ...[
              if (i > 0) const Divider(height: 20),
              _record(context, records[i], compact),
            ],
          ])),
        if (offset > 0 || records.length == 50) ...[
          const SizedBox(height: 16),
          Wrap(spacing: 12, children: [
            OutlinedButton(onPressed: busy || offset == 0 ? null : () { offset -= 50; load(); },
              child: Text(Copy.previousPage.of(context))),
            OutlinedButton(onPressed: busy || records.length < 50 ? null : () { offset += 50; load(); },
              child: Text(Copy.nextPage.of(context))),
          ]),
        ],
      ]);
    });
  }

  Widget _record(BuildContext context, DocumentRecord record, bool compact) {
    final theme = Theme.of(context);
    final date = MaterialLocalizations.of(context).formatMediumDate(record.createdAt.toLocal());
    final name = Row(children: [
      Icon(record.mediaType == 'application/pdf' ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
        color: theme.colorScheme.primary),
      const SizedBox(width: 12),
      Expanded(child: Text(record.name, style: theme.textTheme.titleSmall)),
    ]);
    final action = IconButton(tooltip: Copy.downloadDocument.of(context),
      onPressed: busy ? null : () => download(record), icon: const Icon(Icons.download_outlined));
    if (compact) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        name,
        const SizedBox(height: 4),
        Row(children: [
          Expanded(child: Text('${sizeLabel(record)} · $date', style: theme.textTheme.bodySmall)),
          action,
        ]),
      ]);
    }
    return Row(children: [
      Expanded(flex: 4, child: name),
      Expanded(child: Text(sizeLabel(record))),
      Expanded(flex: 2, child: Text(date)),
      SizedBox(width: 48, child: action),
    ]);
  }
}
