import 'package:flutter/material.dart';
import 'dart:math' as math;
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
  final search = TextEditingController();
  String query = '';
  String media = '';
  String sort = 'newest';
  bool archived = false;
  String? folder;
  List<DocumentFolder> folders = [];
  List<BatchResult> batch = [];

  String? get targetFolder => folder == '' ? null : folder;

  String folderPath(DocumentFolder entry) {
    final byId = {for (final f in folders) f.id: f};
    final parts = [entry.name];
    final seen = {entry.id};
    var parent = entry.parentId;
    while (parent != null && seen.add(parent)) {
      final f = byId[parent];
      if (f == null) break;
      parts.insert(0, f.name);
      parent = f.parentId;
    }
    return parts.join(' / ');
  }

  @override
  void dispose() { search.dispose(); super.dispose(); }

  void applyFilters() {
    if (busy) return;
    query = search.text.trim();
    offset = 0;
    load();
  }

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
      denied = status == 404;
      if (list || status == 404) { folders = []; folder = null; }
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
      final repo = ref.read(documentsRepositoryProvider);
      final items = await repo.folders(widget.session.token, widget.workspace.id);
      if (!current) return;
      if (folder != null && folder != '' && !items.any((f) => f.id == folder)) folder = null;
      final result = await repo.list(widget.session.token, widget.workspace.id, offset, query: query, media: media, archived: archived, sort: sort, folder: folder);
      if (current) setState(() { records = result; folders = items; });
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
        widget.session.token, widget.workspace.id, picked.name, picked.bytes, folder: targetFolder);
      if (current) {
        offset = 0;
        archived = false;
        query = ''; search.clear(); media = '';
        await load();
      }
    } catch (value) {
      failure(value);
    } finally {
      if (current) setState(() => busy = false);
    }
  }

  Future<void> uploadBatch() async {
    if (!current || busy) return;
    setState(() { busy = true; error = null; batch = []; });
    try {
      final selected = await ref.read(documentPickerProvider).pickBatch();
      if (!current || selected.isEmpty) return;
      final destination = targetFolder;
      final repo = ref.read(documentsRepositoryProvider);
      setState(() => batch = [for (final item in selected) BatchResult(item.name, BatchStatus.pending)]);
      void update(int index, BatchStatus status) {
        if (current) setState(() => batch[index] = BatchResult(selected[index].name, status));
      }
      for (var i = 0; i < selected.length; i++) {
        if (!current) return;
        update(i, BatchStatus.uploading);
        var sent = false;
        try {
          final item = await selected[i].read();
          if (!current) return;
          sent = true;
          await repo.upload(widget.session.token, widget.workspace.id, item.name, item.bytes, folder: destination);
          update(i, BatchStatus.done);
        } catch (value) {
          final status = value is DocumentFailure ? value.status : null;
          final definitive = !sent || [401, 404, 413, 415, 422].contains(status);
          update(i, definitive ? BatchStatus.failed : BatchStatus.uncertain);
          if (status == 401 || status == 404) {
            for (var j = i + 1; j < selected.length; j++) {
              update(j, BatchStatus.notAttempted);
            }
            failure(value);
            return;
          }
        }
      }
      if (current) {
        offset = 0; archived = false; query = ''; search.clear(); media = '';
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

  Future<void> createFolder() async {
    if (!current || busy) return;
    final name = await showDialog<String>(context: context, builder: (context) => const _FolderNameDialog());
    if (name == null || !current || busy) return;
    setState(() { busy = true; error = null; });
    try {
      await ref.read(documentsRepositoryProvider).createFolder(widget.session.token, widget.workspace.id, name, targetFolder);
      await load();
    } catch (value) {
      failure(value);
    } finally {
      if (current) setState(() => busy = false);
    }
  }

  Future<void> moveDocument(DocumentRecord record) async {
    if (!current || busy) return;
    final destination = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      title: Text(Copy.moveDocument.of(context)),
      content: SizedBox(width: 400, height: math.min(360.0, MediaQuery.sizeOf(context).height * .45), child: ListView(children: [
        ListTile(title: Text(Copy.rootFolder.of(context)), onTap: () => Navigator.pop(context, '')),
        for (final f in folders)
          ListTile(leading: const Icon(Icons.folder_outlined), title: Text(folderPath(f)),
            onTap: () => Navigator.pop(context, f.id)),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(Copy.cancelAction.of(context)))],
    ));
    if (destination == null || !current || busy) return;
    setState(() { busy = true; error = null; });
    try {
      await ref.read(documentsRepositoryProvider).move(widget.session.token, widget.workspace.id, record.id, destination.isEmpty ? null : destination);
      offset = 0;
      await load();
    } catch (value) {
      failure(value);
    } finally {
      if (current) setState(() => busy = false);
    }
  }

  Future<void> addVersion(DocumentRecord record) async {
    if (!current || busy || record.archived) return;
    setState(() { busy = true; error = null; });
    try {
      final picked = await ref.read(documentPickerProvider).pick();
      if (!current || picked == null) return;
      await ref.read(documentsRepositoryProvider).addVersion(widget.session.token, widget.workspace.id, record.id, picked.name, picked.bytes);
      await load();
    } catch (value) {
      failure(value);
    } finally {
      if (current) setState(() => busy = false);
    }
  }

  Future<void> showVersions(DocumentRecord record) async {
    if (!current || busy) return;
    setState(() { busy = true; error = null; });
    try {
      final repo = ref.read(documentsRepositoryProvider);
      final versions = await repo.versions(widget.session.token, widget.workspace.id, record.id);
      if (!current) return;
      final selected = await showDialog<DocumentVersion>(context: context, builder: (context) => AlertDialog(
        title: Text(Copy.versionHistory.of(context)),
        content: SizedBox(width: 480, height: math.min(360.0, MediaQuery.sizeOf(context).height * .45), child: ListView(children: [
          for (final v in versions)
            ListTile(
              title: Text('V${v.number} · ${v.name}'),
              subtitle: Text(MaterialLocalizations.of(context).formatMediumDate(v.createdAt.toLocal())),
              trailing: IconButton(tooltip: Copy.downloadDocument.of(context), icon: const Icon(Icons.download_outlined),
                onPressed: () => Navigator.pop(context, v)),
            ),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(Copy.closePreview.of(context)))],
      ));
      if (!current || selected == null) return;
      final bytes = await repo.versionContent(widget.session.token, widget.workspace.id, record.id, selected);
      if (current) await ref.read(documentPickerProvider).save(selected.name, bytes);
    } catch (value) {
      failure(value);
    } finally {
      if (current) setState(() => busy = false);
    }
  }

  Future<void> changeArchive(DocumentRecord record) async {
    if (!current || busy) return;
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: Text((record.archived ? Copy.restoreDocument : Copy.archiveDocument).of(context)),
      content: Text('${record.name}\n${Copy.archiveHint.of(context)}'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(Copy.cancelAction.of(context))),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(Copy.confirmAction.of(context))),
      ],
    ));
    if (confirmed != true || !current || busy) return;
    setState(() { busy = true; error = null; });
    try {
      await ref.read(documentsRepositoryProvider).setArchived(
        widget.session.token, widget.workspace.id, record.id, !record.archived);
      if (current) { offset = 0; await load(); }
    } catch (value) {
      failure(value);
    } finally {
      if (current) setState(() => busy = false);
    }
  }

  Future<void> preview(DocumentRecord record) async {
    if (!current || busy || !(record.mediaType.startsWith('image/') || record.mediaType == 'application/pdf')) return;
    setState(() { busy = true; error = null; });
    try {
      final bytes = await ref.read(documentsRepositoryProvider)
        .preview(widget.session.token, widget.workspace.id, record);
      if (!current) return;
      final image = MemoryImage(bytes);
      try {
        await showDialog<void>(context: context, builder: (context) => AlertDialog(
        title: Text(record.mediaType == 'application/pdf' ? '${record.name} · ${Copy.firstPage.of(context)}' : record.name),
        content: SizedBox(width: math.min(640.0, MediaQuery.sizeOf(context).width * .7), height: math.min(420.0, MediaQuery.sizeOf(context).height * .45), child: InteractiveViewer(
          child: Image(image: image, fit: BoxFit.contain,
            errorBuilder: (context, error, stack) => Center(child: Text(Copy.documentFailed.of(context)))),
        )),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(Copy.closePreview.of(context)))],
        ));
      } finally {
        await image.evict();
      }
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
      final filters = <Widget>[
        Wrap(spacing: 8, runSpacing: 8, children: [
          ChoiceChip(label: Text(Copy.activeDocuments.of(context)), selected: !archived,
            onSelected: busy ? null : (_) { archived = false; applyFilters(); }),
          ChoiceChip(label: Text(Copy.archivedDocuments.of(context)), selected: archived,
            onSelected: busy ? null : (_) { archived = true; applyFilters(); }),
        ]),
        const SizedBox(height: 12),
        Text(Copy.folderLabel.of(context), style: theme.textTheme.labelMedium),
        DropdownButton<String>(
          value: folder ?? '*', isExpanded: true,
          onChanged: busy ? null : (value) { folder = value == '*' ? null : value; applyFilters(); },
          items: [
            DropdownMenuItem(value: '*', child: Text(Copy.allFolders.of(context))),
            DropdownMenuItem(value: '', child: Text(Copy.rootFolder.of(context))),
            for (final f in folders)
              DropdownMenuItem(value: f.id, child: Text(folderPath(f), overflow: TextOverflow.ellipsis)),
          ],
        ),
        const SizedBox(height: 12),
        TextField(controller: search, enabled: !busy, maxLength: 180,
          onSubmitted: (_) => applyFilters(),
          decoration: InputDecoration(labelText: Copy.searchDocuments.of(context),
            prefixIcon: const Icon(Icons.search), counterText: '',
            suffixIcon: IconButton(tooltip: Copy.clearSearch.of(context), onPressed: busy ? null : () {
              search.clear(); applyFilters();
            }, icon: const Icon(Icons.close)))),
        const SizedBox(height: 12),
        Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          DropdownButton<String>(value: media, onChanged: busy ? null : (value) {
            media = value!; applyFilters();
          }, items: [
            DropdownMenuItem(value: '', child: Text(Copy.allFileTypes.of(context))),
            const DropdownMenuItem(value: 'application/pdf', child: Text('PDF')),
            const DropdownMenuItem(value: 'image/png', child: Text('PNG')),
            const DropdownMenuItem(value: 'image/jpeg', child: Text('JPEG')),
            const DropdownMenuItem(value: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', child: Text('Word')),
            const DropdownMenuItem(value: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', child: Text('Excel')),
          ]),
          DropdownButton<String>(value: sort, onChanged: busy ? null : (value) {
            sort = value!; applyFilters();
          }, items: [
            for (final item in [('newest', Copy.sortNewest), ('oldest', Copy.sortOldest), ('name', Copy.sortName), ('largest', Copy.sortLargest)])
              DropdownMenuItem(value: item.$1, child: Text(item.$2.of(context))),
          ]),
          OutlinedButton(onPressed: busy ? null : applyFilters, child: Text(Copy.searchAction.of(context))),
        ]),
      ];
      return ListView(key: const Key('document-register-scroll'), padding: EdgeInsets.all(compact ? 16 : 32), children: [
        SignalPageHeading(path: Copy.documentsPath.of(context), title: Copy.documents.of(context),
          subtitle: widget.workspace.name),
        Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          FilledButton.icon(onPressed: busy || denied ? null : upload,
            icon: const Icon(Icons.upload_file_outlined), label: Text(Copy.uploadDocument.of(context))),
          OutlinedButton.icon(onPressed: busy || denied ? null : uploadBatch,
            icon: const Icon(Icons.upload_outlined), label: Text(Copy.uploadMultiple.of(context))),
          OutlinedButton.icon(onPressed: busy ? null : load, icon: const Icon(Icons.refresh),
            label: Text(Copy.refreshList.of(context))),
          OutlinedButton.icon(onPressed: busy || denied ? null : createFolder,
            icon: const Icon(Icons.create_new_folder_outlined), label: Text(Copy.newFolder.of(context))),
          Text(Copy.documentLimits.of(context), style: theme.textTheme.bodySmall),
        ]),
        if (batch.isNotEmpty) ...[
          const SizedBox(height: 16),
          SignalPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(Copy.batchProgress.of(context), style: theme.textTheme.titleMedium)),
              if (!busy) IconButton(tooltip: Copy.closePreview.of(context), onPressed: () => setState(() => batch = []), icon: const Icon(Icons.close)),
            ]),
            Text('${batch.where((r) => r.status == BatchStatus.done).length} / ${batch.length}'),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: batch.where((r) => r.status != BatchStatus.pending && r.status != BatchStatus.uploading).length / batch.length),
            for (final r in batch)
              Padding(padding: const EdgeInsets.only(top: 8), child: Row(children: [
                Expanded(child: Text(r.name, maxLines: 2, overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 8),
                Text((switch (r.status) {
                  BatchStatus.pending => Copy.batchPending,
                  BatchStatus.uploading => Copy.batchUploading,
                  BatchStatus.done => Copy.batchDone,
                  BatchStatus.failed => Copy.batchFailed,
                  BatchStatus.uncertain => Copy.batchUncertain,
                  BatchStatus.notAttempted => Copy.batchNotAttempted,
                }).of(context), style: theme.textTheme.bodySmall),
              ])),
            if (batch.any((r) => r.status == BatchStatus.uncertain))
              Text(Copy.batchVerify.of(context), style: theme.textTheme.bodySmall),
          ])),
        ],
        const SizedBox(height: 16),
        if (compact)
          ExpansionTile(
            key: const PageStorageKey('document-filters'),
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 12),
            title: Text(Localizations.localeOf(context).languageCode == 'ar' ? 'البحث والفلاتر' : 'Search and filters'),
            subtitle: query.isNotEmpty || media.isNotEmpty || archived || folder != null
                ? Text(Localizations.localeOf(context).languageCode == 'ar' ? 'فلاتر مفعّلة' : 'Filters active')
                : null,
            children: filters,
          )
        else
          ...filters,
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
            Text((query.isNotEmpty || media.isNotEmpty || archived || folder != null ? Copy.noMatchingDocuments : Copy.documentsEmpty).of(context), style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            if (query.isEmpty && media.isEmpty && !archived && folder == null) Text(Copy.documentsEmptyHint.of(context)),
          ])),
        if (records.isNotEmpty)
          SignalPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!compact) ...[
              Row(children: [
                Expanded(flex: 4, child: Text(Copy.nameColumn.of(context))),
                Expanded(child: Text(Copy.documentSize.of(context))),
                Expanded(flex: 2, child: Text(Copy.documentDate.of(context))),
                const SizedBox(width: 96),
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
      Icon(record.mediaType == 'application/pdf' ? Icons.picture_as_pdf_outlined : record.mediaType.startsWith('image/') ? Icons.image_outlined : Icons.description_outlined,
        color: theme.colorScheme.primary),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(record.name, style: theme.textTheme.titleSmall),
        Text('V${record.version}', style: theme.textTheme.bodySmall),
        if (record.folderId != null && folders.any((f) => f.id == record.folderId))
          Text(folderPath(folders.firstWhere((f) => f.id == record.folderId)), style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
      ])),
    ]);
    final action = Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(tooltip: Copy.downloadDocument.of(context),
        onPressed: busy ? null : () => download(record), icon: const Icon(Icons.download_outlined)),
      PopupMenuButton<String>(key: ValueKey('document-menu-${record.id}'), enabled: !busy, onSelected: (value) {
        switch (value) {
          case 'preview': preview(record); break;
          case 'move': moveDocument(record); break;
          case 'versions': showVersions(record); break;
          case 'addVersion': addVersion(record); break;
          default: changeArchive(record);
        }
      }, itemBuilder: (context) => [
        if (record.mediaType.startsWith('image/') || record.mediaType == 'application/pdf')
          PopupMenuItem(value: 'preview', child: Text(Copy.previewDocument.of(context))),
        PopupMenuItem(value: 'move', child: Text(Copy.moveDocument.of(context))),
        PopupMenuItem(value: 'versions', child: Text(Copy.versionHistory.of(context))),
        if (!record.archived) PopupMenuItem(value: 'addVersion', child: Text(Copy.addVersion.of(context))),
        PopupMenuItem(value: 'archive', child: Text((record.archived ? Copy.restoreDocument : Copy.archiveDocument).of(context))),
      ]),
    ]);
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
      SizedBox(width: 96, child: action),
    ]);
  }
}

class _FolderNameDialog extends StatefulWidget {
  const _FolderNameDialog();
  @override
  State<_FolderNameDialog> createState() => _FolderNameDialogState();
}

class _FolderNameDialogState extends State<_FolderNameDialog> {
  final controller = TextEditingController();
  final form = GlobalKey<FormState>();
  @override
  void dispose() { controller.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(Copy.newFolder.of(context)),
    content: Form(key: form, child: TextFormField(controller: controller,
      maxLength: 100, decoration: InputDecoration(labelText: Copy.nameColumn.of(context)),
      validator: (value) => value == null || value.trim().isEmpty ? Copy.requiredField.of(context) : null)),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(Copy.cancelAction.of(context))),
      FilledButton(onPressed: () {
        if (form.currentState!.validate()) Navigator.pop(context, controller.text.trim());
      }, child: Text(Copy.confirmAction.of(context))),
    ],
  );
}
