import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:ordix_design_system/ordix_design_system.dart';
import '../../../core/config/api_config.dart';
import '../../identity/domain/session.dart';
import '../../identity/presentation/session_controller.dart';
import '../../organizations/domain/workspace.dart';
import '../../organizations/presentation/workspace_providers.dart';
import '../data/contracts_api.dart';

String tr(BuildContext context, String en, String ar) =>
    Localizations.localeOf(context).languageCode == 'ar' ? ar : en;

final contractsApiProvider = Provider<ContractsApi>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return ContractsApi(client, apiBaseUri());
});

class ContractsPage extends ConsumerWidget {
  const ContractsPage({super.key, required this.showScopes, required this.onNavigate});
  final bool showScopes;
  final ValueChanged<int> onNavigate;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).session;
    final workspace = ref.watch(selectedWorkspaceProvider);
    if (session == null || workspace == null || workspace.role != 'owner') {
      return ListView(padding: const EdgeInsets.all(24), children: [
        SignalPageHeading(path: tr(context, 'WORKSPACE / CONTRACTS', 'مساحة العمل / العقود'),
          title: showScopes ? tr(context, 'Scopes', 'النطاقات') : tr(context, 'Contracts', 'العقود'),
          subtitle: workspace?.name ?? ''),
        SignalPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(workspace == null ? tr(context, 'Choose a company first.', 'اختر شركة أولًا.') : tr(context, 'Currently available to company owners.', 'متاح حاليًا لمالك الشركة.')),
          if (workspace == null) TextButton(onPressed: () => onNavigate(3), child: Text(tr(context, 'Choose company', 'اختيار الشركة'))),
        ])),
      ]);
    }
    return _Register(key: ValueKey((session, workspace.id, showScopes)), session: session, workspace: workspace, showScopes: showScopes, onNavigate: onNavigate);
  }
}

class _Register extends ConsumerStatefulWidget {
  const _Register({super.key, required this.session, required this.workspace, required this.showScopes, required this.onNavigate});
  final Session session;
  final Workspace workspace;
  final bool showScopes;
  final ValueChanged<int> onNavigate;
  @override
  ConsumerState<_Register> createState() => _RegisterState();
}

class _RegisterState extends ConsumerState<_Register> {
  final search = TextEditingController();
  List<Map<String,dynamic>> scopes = [], references = [], contracts = [];
  bool busy = true;
  int offset = 0;
  String? scopeFilter;
  String? error;
  String appliedQuery = '';

  ContractsApi get api => ref.read(contractsApiProvider);
  String get token => widget.session.token;
  String get org => widget.workspace.id;
  bool get current => mounted && identical(ref.read(sessionProvider).session, widget.session) &&
    ref.read(selectedWorkspaceProvider)?.id == org;
  @override
  void initState() { super.initState(); Future.microtask(load); }
  @override
  void dispose() { search.dispose(); super.dispose(); }

  String label(Map<String,dynamic> row) => tr(context, (row['name_en'] ?? row['name_ar']).toString(), row['name_ar'].toString());
  String scopeLabel(Map<String,dynamic> row) => tr(context, (row['scope_en'] ?? row['scope_ar']).toString(), row['scope_ar'].toString());

  void failure(Object e) {
    if (!current) return;
    if (e is ContractFailure && e.status == 401) {
      ref.read(sessionProvider.notifier).expire(widget.session);
      return;
    }
    setState(() {
      if (e is ContractFailure && e.status == 404) { scopes = []; references = []; contracts = []; scopeFilter = null; }
      error = e is ContractFailure && e.status == 409
        ? tr(context, 'Record already exists or conflicts.', 'السجل موجود بالفعل أو يتعارض مع سجل سابق.')
        : e is ContractFailure && e.status == 422
        ? tr(context, 'Check the entered values.', 'راجع البيانات المدخلة.')
        : tr(context, 'Operation unavailable. Refresh before retrying.', 'تعذرت العملية. حدّث القائمة قبل إعادة المحاولة.');
    });
  }

  Future<void> load() async {
    if (!current) return;
    setState(() { busy = true; error = null; });
    try {
      final all = <Map<String,dynamic>>[];
      for (var start = 0;; start += 100) {
        final page = await api.list(token, org, 'scopes', query: {'offset': '$start', 'limit': '100'});
        if (!current) return;
        all.addAll(page);
        if (page.length < 100) break;
      }
      final reference = widget.showScopes ? await api.list(token, org, 'scope-reference') : <Map<String,dynamic>>[];
      if (!current) return;
      final rows = widget.showScopes ? <Map<String,dynamic>>[] : await api.list(token, org, 'contracts',
        query: {'q': appliedQuery, 'offset': '$offset', 'limit': '50', if (scopeFilter != null) 'scope_id': scopeFilter!});
      if (current) setState(() { scopes = all; references = reference; contracts = rows; });
    } catch (e) { failure(e); }
    finally { if (current) setState(() => busy = false); }
  }

  Future<void> mutate(String path, {Map<String,String>? query, Map<String,Object?>? body}) async {
    if (!current || busy) return;
    setState(() { busy = true; error = null; });
    try {
      await api.request(token, org, path, query: query, body: body, post: true);
      if (current) { offset = 0; await load(); }
    } catch (e) { failure(e); }
    finally { if (current) setState(() => busy = false); }
  }

  Future<void> adoptAll() async {
    final yes = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: Text(tr(context, 'Adopt reference scopes?', 'إضافة النطاقات المرجعية؟')),
      content: Text(tr(context, 'These are research candidates, not an official complete catalog. Confirm that you want them in your company list.', 'هذه مسميات بحثية وليست قائمة رسمية شاملة. أكد إضافتها لقائمة شركتك.')),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr(context, 'Cancel', 'إلغاء'))),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr(context, 'Confirm', 'تأكيد')))],
    ));
    if (yes == true && current) await mutate('scopes/adopt');
  }

  Future<void> addScope() async {
    final result = await showDialog<Map<String,Object?>>(context: context, builder: (context) => const _ScopeForm());
    if (result != null && current) await mutate('scopes', body: result);
  }

  Future<void> addContract() async {
    final active = scopes.where((s) => s['active'] == true).toList();
    if (active.isEmpty) { widget.onNavigate(6); return; }
    final result = await showDialog<Map<String,Object?>>(context: context, builder: (context) =>
      _ContractForm(scopes: active, api: api, token: token, org: org, initialScope: scopeFilter));
    if (result != null && current) {
      appliedQuery = ''; search.clear(); scopeFilter = null;
      await mutate('contracts', body: result);
    }
  }

  bool matches(Map<String,dynamic> row) => [row['name_ar'], row['name_en'], row['code'], row['display_group']]
    .any((v) => (v ?? '').toString().toLowerCase().contains(search.text.trim().toLowerCase()));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = widget.showScopes ? tr(context, 'Scopes', 'النطاقات') : tr(context, 'Contracts', 'العقود');
    return ListView(padding: const EdgeInsets.all(20), children: [
      SignalPageHeading(path: tr(context, 'WORKSPACE / OPERATIONS', 'مساحة العمل / العمليات'), title: title, subtitle: widget.workspace.name),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(onPressed: busy ? null : widget.showScopes ? addScope : addContract,
          icon: const Icon(Icons.add), label: Text(widget.showScopes ? tr(context, 'New scope', 'إضافة نطاق') : tr(context, 'New contract', 'إضافة عقد'))),
        if (widget.showScopes) OutlinedButton.icon(onPressed: busy || references.every((r) => r['adopted_id'] != null) ? null : adoptAll,
          icon: const Icon(Icons.playlist_add), label: Text(tr(context, 'Adopt reference list', 'إضافة القائمة المرجعية'))),
        OutlinedButton.icon(onPressed: busy ? null : load, icon: const Icon(Icons.refresh), label: Text(tr(context, 'Refresh', 'تحديث'))),
      ]),
      const SizedBox(height: 16),
      if (busy) const LinearProgressIndicator(),
      if (error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(error!, style: TextStyle(color: theme.colorScheme.error))),
      if (!widget.showScopes && scopes.isEmpty && !busy && error == null)
        SignalPanel(child: Text(tr(context, 'Add or adopt a scope before creating a contract.', 'أضف نطاقًا أو اختر من الدليل قبل تسجيل العقد.'))),
      const SizedBox(height: 12),
      TextField(controller: search, enabled: !busy, onChanged: widget.showScopes ? (_) => setState(() {}) : null,
        onSubmitted: widget.showScopes ? null : (_) { appliedQuery = search.text.trim(); offset = 0; load(); },
        decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: widget.showScopes ? tr(context, 'Search scopes', 'بحث في النطاقات') : tr(context, 'Search contract number or name', 'بحث برقم العقد أو اسمه'),
          suffixIcon: IconButton(onPressed: busy ? null : () { if (widget.showScopes) {setState(() => search.clear());} else {appliedQuery = search.text.trim(); offset = 0; load();} }, icon: Icon(widget.showScopes ? Icons.close : Icons.search)))),
      const SizedBox(height: 12),
      if (widget.showScopes) ...[
        Text(tr(context, 'Company scopes', 'نطاقات الشركة'), style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        SignalPanel(child: Column(children: [
          if (!scopes.any(matches)) Text(tr(context, 'No matching company scopes.', 'لا توجد نطاقات شركة مطابقة.')),
          for (final r in scopes.where(matches)) ListTile(contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.check_circle_outline, color: theme.colorScheme.primary), title: Text(label(r)),
            subtitle: Text((r['reference_code'] ?? tr(context, 'Custom scope', 'نطاق مخصص')).toString())),
        ])),
        const SizedBox(height: 20),
        Text(tr(context, 'Telecom Egypt reference catalog', 'دليل المصرية للاتصالات المرجعي'), style: theme.textTheme.titleMedium),
        Text(tr(context, 'Research candidates · not an official exhaustive list', 'مسميات بحثية · ليست حصرًا رسميًا شاملًا'), style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        SignalPanel(child: Column(children: [
          for (final r in references.where(matches)) ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.location_on_outlined),
            title: Text(label(r)), subtitle: Text('${r['code']} · ${r['display_group']}'),
            trailing: r['adopted_id'] != null ? const Icon(Icons.check) : IconButton(tooltip: tr(context, 'Adopt scope', 'إضافة النطاق'),
              onPressed: busy ? null : () => mutate('scopes/adopt', query: {'code': r['code'] as String}), icon: const Icon(Icons.add_circle_outline))),
        ])),
      ] else ...[
        DropdownButton<String>(isExpanded: true, value: scopeFilter ?? '*',
          onChanged: busy ? null : (v) { scopeFilter = v == '*' ? null : v; offset = 0; load(); },
          items: [DropdownMenuItem(value: '*', child: Text(tr(context, 'All scopes', 'كل النطاقات'))),
            for (final r in scopes) DropdownMenuItem(value: r['id'] as String, child: Text(label(r), overflow: TextOverflow.ellipsis))]),
        const SizedBox(height: 12),
        SignalPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (contracts.isEmpty && !busy) Text(tr(context, 'No contracts found.', 'لا توجد عقود مطابقة.')),
          for (final r in contracts) ...[
            ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.description_outlined),
              title: Text(r['contract_number'].toString(), textDirection: TextDirection.ltr),
              subtitle: Text([r['name'], scopeLabel(r), '${r['contract_value']} ${r['currency']}', if(r['document_name'] != null) '${r['document_name']} · V${r['document_version']}'].where((v) => v != null && v.toString().isNotEmpty).join('\n')),
              isThreeLine: true),
            const Divider(),
          ],
          if (offset > 0 || contracts.length == 50) Wrap(spacing: 8, children: [
            TextButton(onPressed: busy || offset == 0 ? null : () {offset -= 50; load();}, child: Text(tr(context,'Previous','السابق'))),
            TextButton(onPressed: busy || contracts.length < 50 ? null : () {offset += 50; load();}, child: Text(tr(context,'Next','التالي'))),
          ]),
        ])),
      ],
    ]);
  }
}

class _ScopeForm extends StatefulWidget {
  const _ScopeForm();
  @override
  State<_ScopeForm> createState() => _ScopeFormState();
}

class _ScopeFormState extends State<_ScopeForm> {
  final form = GlobalKey<FormState>();
  final ar = TextEditingController(), en = TextEditingController();
  @override
  void dispose() { ar.dispose(); en.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr(context, 'New scope', 'إضافة نطاق')),
    content: Form(key: form, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextFormField(controller: ar, maxLength: 200, decoration: InputDecoration(labelText: tr(context, 'Arabic name', 'الاسم العربي')), validator: (v) => v == null || v.trim().isEmpty ? tr(context,'Required','مطلوب') : null),
      TextFormField(controller: en, maxLength: 200, decoration: InputDecoration(labelText: tr(context, 'English name (optional)', 'الاسم الإنجليزي (اختياري)'))),
    ]))),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(tr(context, 'Cancel', 'إلغاء'))),
      FilledButton(onPressed: () { if (form.currentState!.validate()) Navigator.pop(context, {'name_ar': ar.text.trim(), 'name_en': en.text.trim().isEmpty ? null : en.text.trim()}); }, child: Text(tr(context, 'Save', 'حفظ')))],
  );
}

class _ContractForm extends StatefulWidget {
  const _ContractForm({required this.scopes, required this.api, required this.token, required this.org, this.initialScope});
  final List<Map<String,dynamic>> scopes;
  final ContractsApi api;
  final String token, org;
  final String? initialScope;
  @override
  State<_ContractForm> createState() => _ContractFormState();
}

class _ContractFormState extends State<_ContractForm> {
  final form = GlobalKey<FormState>();
  final number = TextEditingController(), name = TextEditingController(), value = TextEditingController(), currency = TextEditingController(text:'EGP');
  String? scope, document, documentName;
  DateTime? start, end;
  @override
  void initState() { super.initState(); scope = widget.scopes.any((s) => s['id'] == widget.initialScope) ? widget.initialScope : null; }
  @override
  void dispose() { number.dispose(); name.dispose(); value.dispose(); currency.dispose(); super.dispose(); }
  String scopeName(String id) {
    final item = widget.scopes.firstWhere((r) => r['id'] == id);
    return tr(context, (item['name_en'] ?? item['name_ar']).toString(), item['name_ar'].toString());
  }
  String? requiredField(String? v) => v == null || v.trim().isEmpty ? tr(context,'Required','مطلوب') : null;
  String? money(String? v) => RegExp(r'^\d{1,16}(\.\d{1,4})?$').hasMatch(v?.trim() ?? '') ? null : tr(context,'Use a nonnegative amount, up to 4 decimals','أدخل مبلغًا غير سالب وحتى 4 منازل عشرية');
  String? date(DateTime? v) => v?.toIso8601String().split('T').first;
  Future<void> chooseDate(bool first) async {
    final now = DateTime.now();
    final picked = await showDatePicker(context: context, initialDate: (first ? start : end) ?? now, firstDate: DateTime(1900), lastDate: DateTime(2200));
    if (mounted && picked != null) setState(() { if (first) {start = picked;} else {end = picked;} });
  }
  Future<void> chooseDocument() async {
    final result = await showDialog<Map<String,dynamic>>(context: context, builder: (context) => _DocumentSearch(api: widget.api, token: widget.token, org: widget.org));
    if (mounted && result != null) setState(() { document = result['id'] as String; documentName = result['filename'] as String; });
  }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr(context, 'New contract', 'إضافة عقد')),
    content: SizedBox(width: 460, child: Form(key: form, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextFormField(controller: number, maxLength: 160, decoration: InputDecoration(labelText: tr(context,'Contract number','رقم العقد')), validator: requiredField),
      FormField<String>(
        initialValue: scope,
        validator: requiredField,
        builder: (field) => InputDecorator(
          decoration: InputDecoration(labelText: tr(context,'Scope','النطاق'), errorText: field.errorText),
          child: InkWell(
            onTap: () async {
              final picked = await showDialog<String>(context: context, builder: (context) => _ScopeSearch(scopes: widget.scopes));
              if (mounted && picked != null) { setState(() => scope = picked); field.didChange(picked); }
            },
            child: Row(children: [
              Expanded(child: Text(scope == null ? tr(context,'Select scope','اختيار النطاق') : scopeName(scope!))),
              const Icon(Icons.expand_more),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 12),
      TextFormField(controller: name, maxLength: 240, decoration: InputDecoration(labelText: tr(context,'Contract name (optional)','اسم العقد (اختياري)'))),
      TextFormField(controller: value, keyboardType: const TextInputType.numberWithOptions(decimal: true), validator: money, decoration: InputDecoration(labelText: tr(context,'Contract value','قيمة العقد'))),
      const SizedBox(height: 12),
      TextFormField(controller: currency, maxLength: 3, textCapitalization: TextCapitalization.characters,
        validator: (v) => RegExp(r'^[A-Z]{3}$').hasMatch(v ?? '') ? null : tr(context,'Three-letter currency','رمز عملة من 3 أحرف'), decoration: InputDecoration(labelText: tr(context,'Currency','العملة'))),
      Wrap(spacing: 8, children: [
        OutlinedButton(onPressed: () => chooseDate(true), child: Text(date(start) ?? tr(context,'Start date','تاريخ البداية'))),
        OutlinedButton(onPressed: () => chooseDate(false), child: Text(date(end) ?? tr(context,'End date','تاريخ النهاية'))),
      ]),
      if (start != null && end != null && end!.isBefore(start!)) Text(tr(context,'End date precedes start date','تاريخ النهاية يسبق البداية'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
      OutlinedButton.icon(onPressed: chooseDocument, icon: const Icon(Icons.attach_file), label: Text(documentName ?? tr(context,'Link existing document (optional)','ربط مستند موجود (اختياري)'))),
      if (document != null) TextButton(onPressed: () => setState(() {document = null; documentName = null;}), child: Text(tr(context,'Remove attachment','إزالة المرفق'))),
    ])))),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(tr(context,'Cancel','إلغاء'))),
      FilledButton(onPressed: () { if (form.currentState!.validate() && !(start != null && end != null && end!.isBefore(start!))) {
        Navigator.pop(context, {'scope_id': scope, 'contract_number': number.text.trim(), 'name': name.text.trim(), 'contract_value': value.text.trim(), 'currency': currency.text, 'start_date': date(start), 'end_date': date(end), 'document_id': document});
      } }, child: Text(tr(context,'Save contract','حفظ العقد')))],
  );
}

class _DocumentSearch extends StatefulWidget {
  const _DocumentSearch({required this.api, required this.token, required this.org});
  final ContractsApi api;
  final String token, org;
  @override
  State<_DocumentSearch> createState() => _DocumentSearchState();
}

class _DocumentSearchState extends State<_DocumentSearch> {
  final query = TextEditingController();
  List<Map<String,dynamic>> rows = [];
  bool busy = true, failed = false;
  int offset = 0;
  String applied = '';
  @override
  void initState() {super.initState(); load();}
  @override
  void dispose() {query.dispose(); super.dispose();}
  Future<void> load() async {
    setState(() {busy = true; failed = false; rows = [];});
    try {
      final result = await widget.api.list(widget.token, widget.org, 'documents', query: {'q': applied, 'offset': '$offset', 'limit':'50'});
      if (mounted) setState(() => rows = result);
    } catch (_) {if (mounted) setState(() => failed = true);}
    finally {if (mounted) setState(() => busy = false);}
  }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr(context,'Select document','اختيار مستند')),
    content: SizedBox(width: 440, height: 320, child: Column(children: [
      TextField(controller: query, enabled: !busy, onSubmitted: (_) {applied = query.text.trim(); offset = 0; load();}, decoration: InputDecoration(hintText: tr(context,'Search and press Enter','ابحث واضغط إدخال'), suffixIcon: IconButton(onPressed: busy ? null : () {applied = query.text.trim(); offset = 0; load();}, icon: const Icon(Icons.search)))),
      if (busy) const LinearProgressIndicator(),
      if (failed) Text(tr(context,'Unable to load documents','تعذر تحميل المستندات')),
      Expanded(child: ListView(children: [for (final r in rows) ListTile(title: Text(r['filename'].toString()), onTap: () => Navigator.pop(context, r))])),
      Wrap(children: [
        TextButton(onPressed: busy || offset == 0 ? null : () {offset -= 50; load();}, child: Text(tr(context,'Previous','السابق'))),
        TextButton(onPressed: busy || rows.length < 50 ? null : () {offset += 50; load();}, child: Text(tr(context,'Next','التالي'))),
      ]),
    ])),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(tr(context,'Cancel','إلغاء')))],
  );
}

class _ScopeSearch extends StatefulWidget {
  const _ScopeSearch({required this.scopes});
  final List<Map<String,dynamic>> scopes;
  @override
  State<_ScopeSearch> createState() => _ScopeSearchState();
}

class _ScopeSearchState extends State<_ScopeSearch> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final matches = widget.scopes.where((r) => [r['name_ar'], r['name_en'], r['reference_code']]
        .any((v) => (v ?? '').toString().toLowerCase().contains(query.trim().toLowerCase())));
    return AlertDialog(
      title: Text(tr(context,'Select scope','اختيار النطاق')),
      content: SizedBox(width: 420, height: 300, child: Column(children: [
        TextField(autofocus: true, onChanged: (v) => setState(() => query = v),
          decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: tr(context,'Search scopes','بحث في النطاقات'))),
        Expanded(child: ListView(children: [
          for (final r in matches) ListTile(title: Text(tr(context,(r['name_en'] ?? r['name_ar']).toString(),r['name_ar'].toString())),
            subtitle: Text((r['reference_code'] ?? '').toString()), onTap: () => Navigator.pop(context,r['id'] as String)),
          if (matches.isEmpty) Padding(padding: const EdgeInsets.all(12),child: Text(tr(context,'No matching scopes','لا توجد نطاقات مطابقة'))),
        ])),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(context),child: Text(tr(context,'Cancel','إلغاء')))],
    );
  }
}
