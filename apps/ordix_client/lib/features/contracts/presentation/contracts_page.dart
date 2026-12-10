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
  List<Map<String,dynamic>> scopes = [], references = [], contracts = [], areaLinks = [];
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
      if (e is ContractFailure && e.status == 404) { scopes = []; references = []; contracts = []; areaLinks = []; scopeFilter = null; }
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
      final links = widget.showScopes ? await api.list(token,org,'scope-area-links') : <Map<String,dynamic>>[];
      if (current) setState(() { scopes = all; references = reference; contracts = rows; areaLinks = links; });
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

  Future<void> linkArea(Map<String,dynamic> parent) async {
    final candidates=scopes.where((r)=>r['active']==true&&r['id']!=parent['id']&&!areaLinks.any((l)=>l['scope_id']==parent['id']&&l['area_id']==r['id'])).toList();
    final picked=await showDialog<String>(context:context,builder:(_)=>_ScopeSearch(scopes:candidates));
    if(picked!=null&&current)await mutate('scope-area-links',body:{'scope_id':parent['id'],'area_id':picked});
  }

  Future<void> unlinkArea(Map<String,dynamic> parent,Map<String,dynamic> area) async {
    final confirmed=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(tr(c,'Remove area link?','إزالة ارتباط المنطقة؟')),content:Text(tr(c,'This does not delete the area or change contract coverage.','لن تُحذف المنطقة أو تتغير تغطية العقود المسجلة.')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:Text(tr(c,'Cancel','إلغاء'))),FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(tr(c,'Remove','إزالة')))]));
    if(confirmed==true&&current)await mutate('scope-area-links/remove',body:{'scope_id':parent['id'],'area_id':area['id']});
  }

  Future<void> openContract(Map<String,dynamic> row) async {
    await showDialog<void>(context: context, builder: (context) =>
      _ContractDetail(api: api, token: token, org: org, id: row['id'] as String, scopes: scopes.where((s)=>s['active']==true).toList()));
    if (current) await load();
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
          for (final r in scopes.where(matches)) ExpansionTile(
            tilePadding:EdgeInsets.zero,leading:Icon(Icons.account_tree_outlined,color:theme.colorScheme.primary),title:Text(label(r)),
            subtitle:Text(tr(context,'${areaLinks.where((l)=>l['scope_id']==r['id']).length} linked areas','${areaLinks.where((l)=>l['scope_id']==r['id']).length} مناطق مرتبطة')),
            children:[
              for(final a in scopes.where((a)=>areaLinks.any((l)=>l['scope_id']==r['id']&&l['area_id']==a['id'])))
                ListTile(dense:true,title:Text(label(a)),leading:const Icon(Icons.subdirectory_arrow_right),trailing:IconButton(tooltip:tr(context,'Remove link','إزالة الربط'),onPressed:busy?null:()=>unlinkArea(r,a),icon:const Icon(Icons.link_off))),
              if(r['active']==true) Align(alignment:AlignmentDirectional.centerStart,child:TextButton.icon(onPressed:busy?null:()=>linkArea(r),icon:const Icon(Icons.add_link),label:Text(tr(context,'Link existing area','ربط منطقة موجودة')))),
            ]),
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
            _ContractTile(row: r, scope: scopeLabel(r), onTap: busy ? null : () => openContract(r)),
            const SizedBox(height: 10),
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
  const _ContractForm({required this.scopes, required this.api, required this.token, required this.org, this.initialScope, this.existing});
  final Map<String,dynamic>? existing;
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
  final original = TextEditingController(), sector = TextEditingController(), project = TextEditingController(), description = TextEditingController(), duration = TextEditingController();
  final client = TextEditingController(text: 'المصرية للاتصالات');
  String basis = 'unknown', status = 'unknown', durationUnit = 'months';
  String? scope, document, documentName, boq, boqName;
  DateTime? start, end, acceptance;
  final reason=TextEditingController();
  final additional=<String>{};
  String convention='unknown';
  bool get editing=>widget.existing!=null;
  @override
  void initState() {
    super.initState();
    scope = widget.scopes.any((s) => s['id'] == widget.initialScope) ? widget.initialScope : null;
    if(!editing)return;
    final row=widget.existing!['contract'] as Map;
    scope=row['scope_id'] as String;
    number.text=row['contract_number'].toString();
    name.text=row['name']?.toString()??'';
    client.text=row['client_name']?.toString()??'';
    sector.text=row['sector']?.toString()??'';
    project.text=row['project_type']?.toString()??'';
    description.text=row['description']?.toString()??'';
    duration.text=row['duration']?.toString()??'';
    durationUnit=row['duration_unit']?.toString()??'months';
    status=row['status']?.toString()??'unknown';
    convention=row['end_convention']?.toString()??'unknown';
    start=DateTime.tryParse(row['start_date']?.toString()??'');
    end=DateTime.tryParse(row['end_date']?.toString()??'');
    acceptance=DateTime.tryParse(row['acceptance_date']?.toString()??'');
    additional.addAll((widget.existing!['coverage'] as List).map((r)=>r['id'] as String));
  }

  Future<void> chooseCoverage() async {
    final choices=widget.scopes.where((r)=>r['id']!=scope).toList();
    final picked=await showDialog<Set<String>>(context:context,builder:(_)=>_CoveragePicker(scopes:choices,selected:additional));
    if(mounted&&picked!=null)setState((){additional..clear()..addAll(picked);});
  }

  DateTime? get suggestedEnd {
    final n=int.tryParse(duration.text.trim());
    final first=start;
    if(n==null||n<1||n>36500||first==null||convention=='unknown')return null;
    final utc=DateTime.utc(first.year,first.month,first.day);
    DateTime candidate;
    if(durationUnit=='days'){
      candidate=utc.add(Duration(days:n));
    }else{
      final target=DateTime.utc(first.year,first.month+(durationUnit=='years'?n*12:n),1);
      final last=DateTime.utc(target.year,target.month+1,0).day;
      candidate=DateTime.utc(target.year,target.month,first.day>last?last:first.day);
    }
    if(convention=='inclusive')candidate=candidate.subtract(const Duration(days:1));
    if(candidate.year<1900||candidate.year>2200)return null;
    return DateTime(candidate.year,candidate.month,candidate.day);
  }

  void submit(){
    if(!form.currentState!.validate()||(start!=null&&end!=null&&end!.isBefore(start!)))return;
    final common=<String,Object?>{
      'name':name.text.trim().isEmpty?null:name.text.trim(),'client_name':client.text.trim().isEmpty?null:client.text.trim(),
      'sector':sector.text.trim().isEmpty?null:sector.text.trim(),'project_type':project.text.trim().isEmpty?null:project.text.trim(),
      'status':status,'description':description.text.trim(),'acceptance_date':date(acceptance),'start_date':date(start),'end_date':date(end),
      'duration':int.tryParse(duration.text.trim()),'duration_unit':duration.text.trim().isEmpty?null:durationUnit,
      'end_convention':convention,'additional_scope_ids':additional.toList(),
    };
    if(editing){
      Navigator.pop(context,{...common,'expected_revision':widget.existing!['contract']['metadata_revision'],'reason':reason.text.trim()});
    }else{
      Navigator.pop(context,{...common,'scope_id':scope,'contract_number':number.text.trim(),'contract_value':value.text.trim(),'currency':currency.text,
        'document_id':document,'original_value':original.text.trim().isEmpty?null:original.text.trim(),'amount_basis':basis,'boq_document_id':boq});
    }
  }
  @override
  void dispose() { for (final c in [number,name,value,currency,original,sector,project,description,duration,client,reason]) { c.dispose(); } super.dispose(); }
  String scopeName(String id) {
    for(final item in widget.scopes){if(item['id']==id)return tr(context,(item['name_en']??item['name_ar']).toString(),item['name_ar'].toString());}
    final row=widget.existing?['contract'] as Map?;
    return row!=null&&row['scope_id']==id?tr(context,(row['scope_en']??row['scope_ar']).toString(),row['scope_ar'].toString()):id;
  }
  String? requiredField(String? v) => v == null || v.trim().isEmpty ? tr(context,'Required','مطلوب') : null;
  String? money(String? v) => RegExp(r'^\d{1,16}(\.\d{1,4})?$').hasMatch(v?.trim() ?? '') ? null : tr(context,'Use a nonnegative amount, up to 4 decimals','أدخل مبلغًا غير سالب وحتى 4 منازل عشرية');
  String? date(DateTime? v) => v?.toIso8601String().split('T').first;
  Future<void> chooseDate(bool first) async {
    final now = DateTime.now();
    final picked = await showDatePicker(context: context, initialDate: (first ? start : end) ?? now, firstDate: DateTime(1900), lastDate: DateTime(2200));
    if (mounted && picked != null) setState(() { if (first) {start = picked;} else {end = picked;} });
  }
  Future<void> chooseDocument({bool excel = false}) async {
    final result = await showDialog<Map<String,dynamic>>(context: context, builder: (context) => _DocumentSearch(api: widget.api, token: widget.token, org: widget.org, excelOnly: excel));
    if (mounted && result != null) setState(() { if (excel) { boq = result['id'] as String; boqName = result['filename'] as String; } else { document = result['id'] as String; documentName = result['filename'] as String; } });
  }
  String? get sectorHint {
    final normalized = number.text.trim().replaceAllMapped(RegExp('[٠-٩۰-۹]'), (m) {
      final c = m[0]!.codeUnitAt(0);
      return (c >= 0x6f0 ? c - 0x6f0 : c - 0x660).toString();
    });
    if (normalized.length < 3) return null;
    return const {'232':'Planning / networks','422':'Network implementation','431':'Power','412':'Engineering consulting'}[normalized.substring(0,3)];
  }
  Future<void> chooseAcceptance() async {
    final picked = await showDatePicker(context: context, initialDate: acceptance ?? DateTime.now(), firstDate: DateTime(1900), lastDate: DateTime(2200));
    if (mounted && picked != null) setState(() => acceptance = picked);
  }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(editing?tr(context,'Edit contract details','تعديل بيانات العقد'):tr(context, 'New contract', 'إضافة عقد')),
    content: SizedBox(width: 520, child: Form(key: form, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextFormField(controller: number, readOnly: editing, onChanged: (_) => setState(() {}), maxLength: 160, decoration: InputDecoration(labelText: tr(context,'Contract number','رقم العقد')), validator: requiredField),
      FormField<String>(
        initialValue: scope,
        validator: requiredField,
        builder: (field) => InputDecorator(
          decoration: InputDecoration(labelText: tr(context,'Scope','النطاق'), errorText: field.errorText),
          child: InkWell(
            onTap: editing?null:() async {
              final picked = await showDialog<String>(context: context, builder: (context) => _ScopeSearch(scopes: widget.scopes));
              if (mounted && picked != null) { setState(() {scope = picked;additional.remove(picked);}); field.didChange(picked); }
            },
            child: Row(children: [
              Expanded(child: Text(scope == null ? tr(context,'Select scope','اختيار النطاق') : scopeName(scope!))),
              const Icon(Icons.expand_more),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(onPressed:scope==null?null:chooseCoverage,icon:const Icon(Icons.account_tree_outlined),
        label:Text(tr(context,'Additional coverage (${additional.length})','نطاقات ومناطق إضافية (${additional.length})'))),
      if(additional.isNotEmpty) Wrap(spacing:6,runSpacing:4,children:[for(final id in additional) Chip(label:Text(scopeName(id)),onDeleted:()=>setState(()=>additional.remove(id)))]),
      Text(tr(context,'Coverage is explicit, not inferred from geography.','التغطية محددة حسب العقد، ولا تُفترض من التقسيم الجغرافي.'),style:Theme.of(context).textTheme.bodySmall),
      TextFormField(controller: name, maxLength: 240, decoration: InputDecoration(labelText: tr(context,'Contract name (optional)','اسم العقد (اختياري)'))),
      TextFormField(controller: client, maxLength: 200, decoration: InputDecoration(labelText: tr(context,'Client','العميل')), validator: editing?null:requiredField),
      TextFormField(controller: sector, maxLength: 120, decoration: InputDecoration(labelText: tr(context,'Contracting sector','قطاع التعاقد'))),
      if (sectorHint != null) Align(alignment: AlignmentDirectional.centerStart, child: TextButton.icon(
        onPressed: () => setState(() => sector.text = tr(context,sectorHint!, const {'Planning / networks':'التخطيط والشبكات','Network implementation':'تنفيذ الشبكات','Power':'الباور','Engineering consulting':'الاستشارات الهندسية'}[sectorHint] ?? sectorHint!)),
        icon: const Icon(Icons.auto_awesome, size: 16), label: Text(tr(context,'Use suggested sector (verify)','استخدم القطاع المقترح بعد التحقق')))),
      TextFormField(controller: project, maxLength: 120, decoration: InputDecoration(labelText: tr(context,'Project type','نوع المشروع'))),
      if(!editing)...[
      TextFormField(controller: original, validator: (v) => v == null || v.trim().isEmpty ? null : money(v), keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: tr(context,'Original value (if known)','القيمة الأصلية إن كانت معروفة'))),
      TextFormField(controller: value, keyboardType: const TextInputType.numberWithOptions(decimal: true), validator: money, decoration: InputDecoration(labelText: tr(context,'Current approved value','القيمة الحالية المعتمدة'))),
      const SizedBox(height: 12),
      TextFormField(controller: currency, maxLength: 3, textCapitalization: TextCapitalization.characters,
        validator: (v) => RegExp(r'^[A-Z]{3}$').hasMatch(v ?? '') ? null : tr(context,'Three-letter currency','رمز عملة من 3 أحرف'), decoration: InputDecoration(labelText: tr(context,'Currency','العملة'))),
      DropdownButtonFormField<String>(value: basis, decoration: InputDecoration(labelText: tr(context,'Amount basis','الأساس الضريبي')),
        items: [for (final k in ['unknown','before_tax','including_tax']) DropdownMenuItem(value:k, child:Text(_basisLabel(context,k)))], onChanged:(v) => setState(()=>basis=v!)),
      ] else Text(tr(context,'Financial values are changed only through approved adjustments.','القيم المالية تتغير فقط من خلال التعديلات المعتمدة.')),
      DropdownButtonFormField<String>(value: status, decoration: InputDecoration(labelText: tr(context,'Status','الحالة')),
        items: [for (final k in ['unknown','draft','active','suspended','completed','cancelled']) DropdownMenuItem(value:k, child:Text(_statusLabel(context,k)))], onChanged:(v) => setState(()=>status=v!)),
      const SizedBox(height: 12),
      TextFormField(controller: duration, onChanged:(_)=>setState((){}), keyboardType:TextInputType.number, decoration:InputDecoration(labelText:tr(context,'Stated duration (optional)','المدة المذكورة (اختياري)')),
        validator:(v) { if(v==null || v.trim().isEmpty) return null; final n=int.tryParse(v); return n!=null && n>0 && n<=36500 ? null : tr(context,'Invalid duration','مدة غير صحيحة'); }),
      DropdownButtonFormField<String>(value:durationUnit, items:[for(final k in ['days','months','years']) DropdownMenuItem(value:k,child:Text(_unitLabel(context,k)))],onChanged:(v)=>setState(()=>durationUnit=v!)),
      DropdownButtonFormField<String>(value:convention,decoration:InputDecoration(labelText:tr(context,'End-date convention','طريقة حساب النهاية')),items:[DropdownMenuItem(value:'unknown',child:Text(tr(context,'Not specified','غير محددة'))),DropdownMenuItem(value:'anniversary',child:Text(tr(context,'Start plus duration','البداية + المدة'))),DropdownMenuItem(value:'inclusive',child:Text(tr(context,'Last included day','آخر يوم شامل')))],onChanged:(v)=>setState(()=>convention=v!)),
      Wrap(spacing: 8, children: [
        OutlinedButton(onPressed: chooseAcceptance, child: Text(date(acceptance) ?? tr(context,'Acceptance date','تاريخ برقية القبول'))),
        OutlinedButton(onPressed: () => chooseDate(true), child: Text(date(start) ?? tr(context,'Start date','تاريخ البداية'))),
        OutlinedButton(onPressed: () => chooseDate(false), child: Text(date(end) ?? tr(context,'End date','تاريخ النهاية'))),
      ]),
      if(suggestedEnd!=null) ListTile(contentPadding:EdgeInsets.zero,title:Text(tr(context,'Calculated end: ${date(suggestedEnd)}','النهاية المحسوبة: ${date(suggestedEnd)}')),subtitle:Text(tr(context,'Check against official contract dates','راجع التاريخ مع مستند العقد')),trailing:TextButton(onPressed:()=>setState(()=>end=suggestedEnd),child:Text(tr(context,'Use','استخدام')))),
      if (start != null && end != null && end!.isBefore(start!)) Text(tr(context,'End date precedes start date','تاريخ النهاية يسبق البداية'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
      if(!editing)...[
      OutlinedButton.icon(onPressed: () => chooseDocument(), icon: const Icon(Icons.attach_file), label: Text(documentName ?? tr(context,'Link existing document (optional)','ربط مستند موجود (اختياري)'))),
      if (document != null) TextButton(onPressed: () => setState(() {document = null; documentName = null;}), child: Text(tr(context,'Remove attachment','إزالة المرفق'))),
      OutlinedButton.icon(onPressed: () => chooseDocument(excel:true), icon:const Icon(Icons.table_chart_outlined), label:Text(boqName ?? tr(context,'Link rate sheet (XLSX)','ربط مقايسة Excel'))),
      if (boq != null) TextButton(onPressed:()=>setState((){boq=null;boqName=null;}),child:Text(tr(context,'Remove rate sheet','إزالة المقايسة'))),
      ] else TextFormField(controller:reason,maxLength:2000,maxLines:2,decoration:InputDecoration(labelText:tr(context,'Reason for change','سبب التعديل')),validator:requiredField),
      TextFormField(controller:description,maxLength:4000,maxLines:3,decoration:InputDecoration(labelText:tr(context,'Description','الوصف والملاحظات'))),
    ])))),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(tr(context,'Cancel','إلغاء'))),
      FilledButton(onPressed:submit,child:Text(editing?tr(context,'Save revision','حفظ التعديل'):tr(context,'Save contract','حفظ العقد')))],
  );
}

class _DocumentSearch extends StatefulWidget {
  const _DocumentSearch({required this.api, required this.token, required this.org, this.excelOnly = false});
  final bool excelOnly;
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
      final result = await widget.api.list(widget.token, widget.org, 'documents', query: {'q': applied, 'offset': '$offset', 'limit':'50', if(widget.excelOnly) 'media':'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'});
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

String _statusLabel(BuildContext c,String? s) => tr(c, const {'draft':'Draft','active':'Active','suspended':'Suspended','completed':'Completed','cancelled':'Cancelled'}[s] ?? 'Unknown', const {'draft':'مسودة','active':'ساري','suspended':'متوقف','completed':'مكتمل','cancelled':'ملغى'}[s] ?? 'غير محدد');
String _basisLabel(BuildContext c,String? s)=>tr(c,const {'before_tax':'Before tax','including_tax':'Including tax'}[s]??'Unknown',const {'before_tax':'قبل الضريبة','including_tax':'شامل الضريبة'}[s]??'غير محدد');
String _unitLabel(BuildContext c,String? s)=>tr(c,const {'days':'Days','months':'Months','years':'Years'}[s]??'',const {'days':'أيام','months':'شهور','years':'سنوات'}[s]??'');
String _displayMoney(Object? value) {
  if(value==null) return '—';
  final parts=value.toString().split('.');
  final whole=parts.first.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'),(_)=>',');
  final fraction=parts.length>1?parts[1].replaceFirst(RegExp(r'0+$'),''):'';
  return fraction.isEmpty?whole:'$whole.$fraction';
}

class _ContractTile extends StatelessWidget {
  const _ContractTile({required this.row,required this.scope,required this.onTap});
  final Map<String,dynamic> row;
  final String scope;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext c) {
    final theme=Theme.of(c);
    final colors=theme.colorScheme;
    return Card(margin:EdgeInsets.zero, elevation:0, shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10),side:BorderSide(color:colors.outlineVariant)),
      child:InkWell(borderRadius:BorderRadius.circular(10),onTap:onTap,child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[Expanded(child:Text(row['contract_number'].toString(),style:theme.textTheme.labelMedium,textDirection:TextDirection.ltr)),Text(_statusLabel(c,row['status'] as String?),style:theme.textTheme.labelMedium),const SizedBox(width:8),const Icon(Icons.chevron_right,size:18)]),
        const SizedBox(height:8),
        Text((row['name']?.toString().isNotEmpty??false)?row['name'].toString():tr(c,'Unnamed contract','عقد بدون اسم'),style:theme.textTheme.titleMedium),
        Text(scope,style:theme.textTheme.bodySmall),
        const SizedBox(height:14),
        Text(tr(c,'Current approved value','القيمة الحالية المعتمدة'),style:theme.textTheme.labelSmall),
        Text('${_displayMoney(row['contract_value'])} ${row['currency']}',style:theme.textTheme.headlineSmall?.copyWith(color:colors.primary),textDirection:TextDirection.ltr),
      ]))));
  }
}

class _ContractDetail extends StatefulWidget {
  const _ContractDetail({required this.api,required this.token,required this.org,required this.id,required this.scopes});
  final List<Map<String,dynamic>> scopes;
  final ContractsApi api;
  final String token,org,id;
  @override
  State<_ContractDetail> createState()=>_ContractDetailState();
}
class _ContractDetailState extends State<_ContractDetail> {
  Map<String,dynamic>? data;
  bool busy=true,failed=false;
  @override
  void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){busy=true;failed=false;data=null;});
    try {
      final r=await widget.api.request(widget.token,widget.org,'contracts/${widget.id}') as Map<String,dynamic>;
      if(mounted)setState(()=>data=r);
    } catch(_){if(mounted)setState(()=>failed=true);}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> editDetails() async {
    final body=await showDialog<Map<String,Object?>>(context:context,builder:(_)=>_ContractForm(scopes:widget.scopes,api:widget.api,token:widget.token,org:widget.org,existing:data));
    if(!mounted||body==null)return;
    setState(()=>busy=true);
    try{
      final r=await widget.api.request(widget.token,widget.org,'contracts/${widget.id}/metadata',body:body,post:true) as Map<String,dynamic>;
      if(mounted)setState(()=>data=r);
    }catch(_){if(mounted){await load();if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr(context,'Change not confirmed. Check latest revision.','لم يتأكد التعديل. راجع أحدث نسخة قبل المحاولة.'))));}}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> addAdjustment() async {
    final body=await showDialog<Map<String,Object?>>(context:context,builder:(_)=>_AdjustmentForm(api:widget.api,token:widget.token,org:widget.org));
    if(!mounted||body==null)return;
    setState(()=>busy=true);
    try{
      final r=await widget.api.request(widget.token,widget.org,'contracts/${widget.id}/adjustments',body:body,post:true) as Map<String,dynamic>;
      if(mounted)setState(()=>data=r);
    }catch(_){if(mounted){await load();if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr(context,'Unable to confirm save. Review refreshed history before retrying.','تعذر تأكيد الحفظ. راجع السجل بعد تحديثه قبل إعادة المحاولة.'))));}}
    finally{if(mounted)setState(()=>busy=false);}
  }
  String alertText(BuildContext c,Map a) {
    final en={'original_unknown':'Original value not recorded','opening_difference':'Opening balance not reconciled','basis_unknown':'Tax basis not specified','contract_document_missing':'Contract document missing','boq_missing':'Rate sheet missing','end_unknown':'End date not specified','past_end':'Active contract past end date','end_soon':'Contract end approaching','end_difference':'Calculated and recorded end dates differ'};
    final ar={'original_unknown':'القيمة الأصلية غير مسجلة','opening_difference':'فرق القيمة الافتتاحية يحتاج مطابقة','basis_unknown':'الأساس الضريبي غير محدد','contract_document_missing':'مستند العقد غير مربوط','boq_missing':'المقايسة غير مربوطة','end_unknown':'تاريخ النهاية غير محدد','past_end':'عقد ساري تجاوز تاريخ النهاية','end_soon':'اقتراب انتهاء العقد','end_difference':'اختلاف النهاية المحسوبة عن المسجلة'};
    return tr(c,en[a['code']]??'Review required',ar[a['code']]??'يحتاج مراجعة');
  }
  @override
  Widget build(BuildContext c) {
    final theme=Theme.of(c);
    final row=(data?['contract'] as Map?)??{};
    final info=(data?['insights'] as Map?)??{};
    final events=(data?['adjustments'] as List?)??[];
    final alerts=(info['alerts'] as List?)??[];
    return Dialog(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:760,maxHeight:760),child:Column(children:[
      Padding(padding:const EdgeInsets.all(16),child:Row(children:[Expanded(child:Text(tr(c,'Contract insight','نظرة على العقد'),style:theme.textTheme.titleLarge)),IconButton(onPressed:busy||data==null?null:editDetails,tooltip:tr(c,'Edit details','تعديل البيانات'),icon:const Icon(Icons.edit_outlined)),IconButton(onPressed:()=>Navigator.pop(c),icon:const Icon(Icons.close))])),
      if(busy)const LinearProgressIndicator(),
      Expanded(child:failed?Center(child:OutlinedButton(onPressed:busy?null:load,child:Text(tr(c,'Could not load. Retry','تعذر التحميل. أعد المحاولة')))):data==null?const SizedBox():ListView(padding:const EdgeInsets.all(20),children:[
        Text(row['contract_number'].toString(),style:theme.textTheme.labelMedium),
        Text(row['name']?.toString()??'',style:theme.textTheme.headlineSmall),
        Text([row['client_name'],row['sector'],row['project_type'],_statusLabel(c,row['status'] as String?)].where((x)=>x!=null&&x.toString().isNotEmpty).join(' · ')),
        const SizedBox(height:12),
        Text(tr(c,'Contract coverage','تغطية العقد'),style:theme.textTheme.titleMedium),
        Wrap(spacing:6,runSpacing:4,children:[
          Chip(label:Text(tr(c,(row['scope_en']??row['scope_ar']).toString(),row['scope_ar'].toString())),avatar:const Icon(Icons.location_on_outlined,size:16)),
          for(final scope in (data?['coverage'] as List?)??[])Chip(label:Text(tr(c,(scope['name_en']??scope['name_ar']).toString(),scope['name_ar'].toString()))),
        ]),
        const SizedBox(height:16),
        SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(tr(c,'Current approved value','القيمة الحالية المعتمدة')),
          Text('${_displayMoney(info['current_value'])} ${row['currency']}',style:theme.textTheme.headlineMedium?.copyWith(color:theme.colorScheme.primary),textDirection:TextDirection.ltr),
          Text(_basisLabel(c,row['amount_basis'] as String?)),
          const Divider(),
          for(final item in [[tr(c,'Original value','القيمة الأصلية'),_displayMoney(info['original_value'])],[tr(c,'Recorded increases','الزيادات المسجلة'),_displayMoney(info['recorded_increases'])],[tr(c,'Recorded decreases','التخفيضات المسجلة'),_displayMoney(info['recorded_decreases'])],[tr(c,'Adjustment count','عدد التعديلات'),info['adjustment_count'].toString()]])
            Padding(padding:const EdgeInsets.symmetric(vertical:5),child:Row(children:[Expanded(child:Text(item[0])),Text(item[1],textDirection:TextDirection.ltr)])),
        ])),
        const SizedBox(height:16),
        Text(tr(c,'Needs attention','يحتاج انتباهك'),style:theme.textTheme.titleMedium),
        if(alerts.isEmpty) Text(tr(c,'No contract-data alerts in the available checks.','لا توجد تنبيهات في الفحوص المتاحة.')),
        for(final a in alerts) ListTile(contentPadding:EdgeInsets.zero,leading:Icon(Icons.warning_amber_rounded,color:a['severity']=='high'?theme.colorScheme.error:theme.colorScheme.tertiary),title:Text(alertText(c,a as Map)),subtitle:Text((a['evidence'] as Map).entries.map((e)=>e.key=='days'?tr(c,'Days: ${e.value}','الأيام: ${e.value}'):tr(c,'Difference: ${e.value}','الفرق: ${e.value}')).join(' · '))),
        const Divider(),
        Text(tr(c,'Dates & evidence','التواريخ والمستندات'),style:theme.textTheme.titleMedium),
        for(final item in [[tr(c,'Acceptance date','برقية القبول'),row['acceptance_date']],[tr(c,'Start','البداية'),row['start_date']],[tr(c,'Recorded end','النهاية المسجلة'),row['end_date']],[tr(c,'Calculated end','النهاية المحسوبة'),info['suggested_end']],[tr(c,'Stated duration','المدة المسجلة'),row['duration']==null?null:'${row['duration']} ${_unitLabel(c,row['duration_unit'] as String?)}'],[tr(c,'Days to end','الأيام المتبقية'),info['days_to_end']],[tr(c,'Contract document','مستند العقد'),row['document_name']],[tr(c,'Rate sheet','المقايسة'),row['boq_name']]])
          ListTile(dense:true,contentPadding:EdgeInsets.zero,title:Text(item[0].toString()),subtitle:Text(item[1]?.toString()??tr(c,'Not recorded','غير مسجل'))),
        if(row['description']?.toString().isNotEmpty??false)Text(row['description'].toString()),
        const Divider(),
        Row(children:[Expanded(child:Text(tr(c,'Approved adjustments','تعديلات القيمة المعتمدة'),style:theme.textTheme.titleMedium)),OutlinedButton.icon(onPressed:busy||row['amount_basis']=='unknown'||['completed','cancelled'].contains(row['status'])?null:addAdjustment,icon:const Icon(Icons.add),label:Text(tr(c,'Add','إضافة')))]),
        if(events.isEmpty) Text(tr(c,'No adjustments recorded','لا توجد تعديلات مسجلة')),
        for(final e in events)ListTile(contentPadding:EdgeInsets.zero,leading:Icon(e['direction']=='increase'?Icons.arrow_upward:Icons.arrow_downward),title:Text('${e['direction']=='increase'?'+':'−'} ${_displayMoney(e['amount'])}'),subtitle:Text('${e['reference']} · ${e['effective_date']}\n${e['reason']}\n${e['document_name']}')),
        const Divider(),
        Text(tr(c,'Metadata history','تاريخ تعديل البيانات'),style:theme.textTheme.titleMedium),
        for(final h in (data?['metadata_history'] as List?)??[])ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.history),title:Text(h['reason'].toString()),subtitle:Text(tr(c,'Revision ${h['revision']} · ${h['created_at']}','نسخة ${h['revision']} · ${h['created_at']}'))),
        const Divider(),
        Text(tr(c,'Work orders and claims: not available yet. No financial coverage metrics are assumed.','أوامر التكليف والمستخلصات: غير متاحة بعد. لم تُفترض قيم للتغطية المالية.')),
        Text(tr(c,'As of ${info['as_of']}','بتاريخ ${info['as_of']}'),style:theme.textTheme.labelSmall),
      ])),
    ])));
  }
}

class _AdjustmentForm extends StatefulWidget {
  const _AdjustmentForm({required this.api,required this.token,required this.org});
  final ContractsApi api;
  final String token,org;
  @override
  State<_AdjustmentForm> createState()=>_AdjustmentFormState();
}
class _AdjustmentFormState extends State<_AdjustmentForm> {
  final key=GlobalKey<FormState>();
  final amount=TextEditingController(), reference=TextEditingController(), reason=TextEditingController();
  String direction='increase';
  DateTime? effective;
  Map<String,dynamic>? document;
  @override
  void dispose(){amount.dispose();reference.dispose();reason.dispose();super.dispose();}
  @override
  Widget build(BuildContext c)=>AlertDialog(title:Text(tr(c,'Record approved adjustment','تسجيل تعديل قيمة معتمد')),
    content:SizedBox(width:420,child:Form(key:key,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text(tr(c,'Use the same currency and tax basis as the contract. Only record an approved amendment not already included.','استخدم نفس عملة وأساس العقد الضريبي. سجل تعديلًا معتمدًا وغير مضاف سابقًا فقط.')),
      DropdownButtonFormField<String>(value:direction,items:[DropdownMenuItem(value:'increase',child:Text(tr(c,'Increase','زيادة'))),DropdownMenuItem(value:'decrease',child:Text(tr(c,'Decrease','تخفيض')))],onChanged:(v)=>setState(()=>direction=v!)),
      TextFormField(controller:amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:tr(c,'Amount','المبلغ')),validator:(v)=>RegExp(r'^\d{1,16}(\.\d{1,4})?$').hasMatch(v??'')&&(double.tryParse(v!)??0)>0?null:tr(c,'Invalid amount','مبلغ غير صحيح')),
      TextFormField(controller:reference,maxLength:160,decoration:InputDecoration(labelText:tr(c,'Official reference','مرجع التعديل')),validator:(v)=>v==null||v.trim().isEmpty?tr(c,'Required','مطلوب'):null),
      TextFormField(controller:reason,maxLength:4000,maxLines:2,decoration:InputDecoration(labelText:tr(c,'Reason','السبب')),validator:(v)=>v==null||v.trim().isEmpty?tr(c,'Required','مطلوب'):null),
      OutlinedButton(onPressed:()async{final x=await showDatePicker(context:c,initialDate:effective??DateTime.now(),firstDate:DateTime(1900),lastDate:DateTime.now());if(mounted&&x!=null)setState(()=>effective=x);},child:Text(effective?.toIso8601String().split('T').first??tr(c,'Effective date','تاريخ السريان'))),
      OutlinedButton.icon(onPressed:()async{final x=await showDialog<Map<String,dynamic>>(context:c,builder:(_)=>_DocumentSearch(api:widget.api,token:widget.token,org:widget.org));if(mounted&&x!=null)setState(()=>document=x);},icon:const Icon(Icons.attach_file),label:Text(document?['filename']?.toString()??tr(c,'Supporting document','المستند المؤيد'))),
    ])))),
    actions:[TextButton(onPressed:()=>Navigator.pop(c),child:Text(tr(c,'Cancel','إلغاء'))),FilledButton(onPressed:effective==null||document==null?null:(){if(key.currentState!.validate())Navigator.pop(c,{'direction':direction,'amount':amount.text,'reference':reference.text.trim(),'reason':reason.text.trim(),'effective_date':effective!.toIso8601String().split('T').first,'document_id':document!['id']});},child:Text(tr(c,'Record adjustment','تسجيل التعديل')))]);
}


class _CoveragePicker extends StatefulWidget {
  const _CoveragePicker({required this.scopes,required this.selected});
  final List<Map<String,dynamic>> scopes;
  final Set<String> selected;
  @override
  State<_CoveragePicker> createState()=>_CoveragePickerState();
}
class _CoveragePickerState extends State<_CoveragePicker> {
  late final Set<String> selection;
  String query='';
  @override
  void initState(){super.initState();selection={...widget.selected};}
  @override
  Widget build(BuildContext c){
    final rows=widget.scopes.where((r)=>[r['name_ar'],r['name_en'],r['reference_code']].any((v)=>(v??'').toString().toLowerCase().contains(query.trim().toLowerCase())));
    return AlertDialog(title:Text(tr(c,'Additional contract coverage','تغطية العقد الإضافية')),
      content:SizedBox(width:460,height:360,child:Column(children:[
        TextField(onChanged:(v)=>setState(()=>query=v),decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:tr(c,'Search scopes','بحث في النطاقات'))),
        Expanded(child:ListView(children:[for(final r in rows) CheckboxListTile(
          title:Text(tr(c,(r['name_en']??r['name_ar']).toString(),r['name_ar'].toString())),
          value:selection.contains(r['id']),onChanged:(v)=>setState((){if(v==true&&selection.length<100)selection.add(r['id'] as String);else if(v==false)selection.remove(r['id']);}))])),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(c),child:Text(tr(c,'Cancel','إلغاء'))),FilledButton(onPressed:()=>Navigator.pop(c,selection),child:Text(tr(c,'Confirm (${selection.length})','تأكيد (${selection.length})')))]);
  }
}


/// Real portfolio data, isolated by the active session and company.
class ContractPortfolio extends ConsumerWidget {
  const ContractPortfolio({super.key,required this.onNavigate});
  final ValueChanged<int> onNavigate;
  @override
  Widget build(BuildContext context,WidgetRef ref){
    final session=ref.watch(sessionProvider).session;
    final workspace=ref.watch(selectedWorkspaceProvider);
    if(session==null||workspace==null||workspace.role!='owner')return const SizedBox.shrink();
    return _PortfolioBody(key:ValueKey((session,workspace.id)),session:session,workspace:workspace,onNavigate:onNavigate);
  }
}

class _PortfolioBody extends ConsumerStatefulWidget {
  const _PortfolioBody({super.key,required this.session,required this.workspace,required this.onNavigate});
  final Session session;
  final Workspace workspace;
  final ValueChanged<int> onNavigate;
  @override
  ConsumerState<_PortfolioBody> createState()=>_PortfolioBodyState();
}

class _PortfolioBodyState extends ConsumerState<_PortfolioBody>{
  Map<String,dynamic>? data;
  bool busy=true,failed=false;
  ContractsApi get api=>ref.read(contractsApiProvider);
  String get token=>widget.session.token;
  String get org=>widget.workspace.id;
  bool get current=>mounted&&identical(ref.read(sessionProvider).session,widget.session)&&ref.read(selectedWorkspaceProvider)?.id==org;
  @override
  void initState(){super.initState();Future.microtask(load);}
  Future<void> load()async{
    if(!current)return;
    setState((){busy=true;failed=false;data=null;});
    try{
      final result=await api.request(token,org,'contract-portfolio') as Map<String,dynamic>;
      if(current)setState(()=>data=result);
    }catch(e){
      if(current&&e is ContractFailure&&e.status==401){ref.read(sessionProvider.notifier).expire(widget.session);}
      else if(current)setState(()=>failed=true);
    }finally{if(current)setState(()=>busy=false);}
  }
  Future<void> openInsight(String id)async{
    if(!current||busy)return;
    setState(()=>busy=true);
    try{
      final scopes=<Map<String,dynamic>>[];
      for(var offset=0;;offset+=100){
        final page=await api.list(token,org,'scopes',query:{'offset':'$offset','limit':'100'});
        if(!current)return;
        scopes.addAll(page.where((r)=>r['active']==true));
        if(page.length<100)break;
      }
      if(!current)return;
      await showDialog<void>(context:context,builder:(_)=>_ContractDetail(api:api,token:token,org:org,id:id,scopes:scopes));
      if(current)await load();
    }catch(e){
      if(current&&e is ContractFailure&&e.status==401){ref.read(sessionProvider.notifier).expire(widget.session);}
      else if(current)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr(context,'Unable to open contract','تعذر فتح العقد'))));
    }finally{if(current)setState(()=>busy=false);}
  }

  String alertLabel(BuildContext c,String code){
    final en={'basis_unknown':'Tax basis not specified','original_unknown':'Original value missing','opening_difference':'Opening balance needs reconciliation','contract_document_missing':'Contract document missing','boq_missing':'Rate sheet missing','end_unknown':'End date not specified','past_end':'Active contract past its end date','end_soon':'Contract end approaching'};
    final ar={'basis_unknown':'الأساس الضريبي غير محدد','original_unknown':'القيمة الأصلية غير مسجلة','opening_difference':'فرق القيمة الافتتاحية يحتاج مطابقة','contract_document_missing':'مستند العقد غير مربوط','boq_missing':'المقايسة غير مربوطة','end_unknown':'تاريخ النهاية غير محدد','past_end':'عقد ساري تجاوز تاريخ النهاية','end_soon':'اقتراب انتهاء العقد'};
    return tr(c,en[code]??'Review required',ar[code]??'يحتاج مراجعة');
  }

  @override
  Widget build(BuildContext c){
    final theme=Theme.of(c), colors=Theme.of(c).colorScheme;
    final groups=(data?['groups'] as List?)??[];
    final alerts=(data?['alerts'] as List?)??[];
    final counts=(data?['status_counts'] as Map?)??{};
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      SignalPageHeading(path:tr(c,'WORKSPACE / COMMERCIAL OVERVIEW','مساحة العمل / نظرة تجارية'),title:tr(c,'Your contracts at a glance','أعمالك تحت السيطرة'),subtitle:widget.workspace.name),
      Wrap(spacing:8,runSpacing:8,children:[
        FilledButton.icon(onPressed:()=>widget.onNavigate(7),icon:const Icon(Icons.assignment_outlined),label:Text(tr(c,'Contracts','العقود'))),
        OutlinedButton.icon(onPressed:()=>widget.onNavigate(6),icon:const Icon(Icons.account_tree_outlined),label:Text(tr(c,'Scopes','النطاقات'))),
        IconButton(onPressed:busy?null:load,tooltip:tr(c,'Refresh','تحديث'),icon:const Icon(Icons.refresh)),
      ]),
      const SizedBox(height:16),
      if(busy)const LinearProgressIndicator(),
      if(failed)SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(tr(c,'Could not load portfolio. No totals are available.','تعذر تحميل المحفظة. الإجماليات غير متاحة.')),TextButton(onPressed:load,child:Text(tr(c,'Retry','إعادة المحاولة')))])),
      if(data!=null)...[
        LayoutBuilder(builder:(c,constraints){
          final width=constraints.maxWidth<600?constraints.maxWidth:(constraints.maxWidth-12)/2;
          return Wrap(spacing:12,runSpacing:12,children:[
            for(final item in [[tr(c,'All contracts','كل العقود'),data!['contract_count']],[tr(c,'Needs attention','تنبيهات تحتاج انتباهك'),data!['alert_count']]])
              SizedBox(width:width,child:SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(item[0].toString(),style:theme.textTheme.labelLarge),const SizedBox(height:8),Text(item[1].toString(),style:theme.textTheme.headlineMedium?.copyWith(color:colors.primary))]))),
          ]);
        }),
        const SizedBox(height:16),
        if(data!['contract_count']==0)SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(tr(c,'Start with your first contract','ابدأ بأول عقد'),style:theme.textTheme.titleLarge),const SizedBox(height:8),Text(tr(c,'Add scopes, then record an actual contract to activate insights.','أضف النطاقات ثم سجل عقدًا فعليًا لتفعيل التحليلات.')),TextButton(onPressed:()=>widget.onNavigate(7),child:Text(tr(c,'Open contracts','فتح العقود')))])),
        if(counts.isNotEmpty)Wrap(spacing:8,runSpacing:4,children:[for(final e in counts.entries)Chip(label:Text('${_statusLabel(c,e.key.toString())} · ${e.value}'))]),
        const SizedBox(height:16),
        Text(tr(c,'Comparable contract values','قيم العقود القابلة للمقارنة'),style:theme.textTheme.titleLarge),
        Text(tr(c,'Active and suspended contracts, separated by currency and tax basis.','العقود السارية والمتوقفة، منفصلة حسب العملة والأساس الضريبي.'),style:theme.textTheme.bodySmall),
        const SizedBox(height:8),
        if(groups.isEmpty)Text(tr(c,'No comparable amounts yet.','لا توجد قيم قابلة للمقارنة حتى الآن.')),
        for(final g in groups)Padding(padding:const EdgeInsets.only(bottom:8),child:SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('${g['currency']} · ${_basisLabel(c,g['amount_basis'] as String?)}',style:theme.textTheme.labelMedium),
          Text(_displayMoney(g['current_value']),style:theme.textTheme.headlineMedium,textDirection:TextDirection.ltr),
          Text(tr(c,'${g['count']} contracts','${g['count']} عقود')),
        ]))),
        Text(tr(c,'Included: ${data!['included_count']} of ${data!['contract_count']} contracts. Other records are excluded from these totals.','تم احتساب ${data!['included_count']} من ${data!['contract_count']} عقود. باقي السجلات غير داخلة في هذه الإجماليات.'),style:theme.textTheme.bodySmall),
        const SizedBox(height:20),
        Text(tr(c,'Needs attention','يحتاج انتباهك'),style:theme.textTheme.titleLarge),
        if(alerts.isEmpty)Text(tr(c,'No alerts in the available checks.','لا توجد تنبيهات في الفحوص المتاحة.')),
        for(final a in alerts)Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Card(elevation:0,margin:EdgeInsets.zero,child:ListTile(
          onTap:busy?null:()=>openInsight(a['contract_id'] as String),
          leading:Icon(a['severity']=='high'?Icons.error_outline:Icons.warning_amber_rounded,color:a['severity']=='high'?colors.error:colors.tertiary),
          title:Text(alertLabel(c,a['code'].toString())),
          subtitle:Text([a['contract_number'],a['name'],if(a['evidence']['days']!=null)tr(c,'Days to end: ${a['evidence']['days']}','الأيام للنهاية: ${a['evidence']['days']}'),if(a['evidence']['amount']!=null)_displayMoney(a['evidence']['amount'])].where((v)=>v!=null).join(' · ')),
          trailing:const Icon(Icons.chevron_right),
        ))),
        if((data!['alert_count'] as int)>alerts.length)Text(tr(c,'Showing the first ${alerts.length} of ${data!['alert_count']} alerts.','عرض أول ${alerts.length} من ${data!['alert_count']} تنبيهًا.'),style:theme.textTheme.bodySmall),
        const SizedBox(height:16),
        SignalPanel(child:Text(tr(c,'Work-order, claim and forecast metrics are not available yet.','مؤشرات أوامر التكليف والمستخلصات والتوقعات غير متاحة حتى الآن.'))),
        const SizedBox(height:8),
        Text(tr(c,'As of ${data!['as_of']}','بتاريخ ${data!['as_of']}'),style:theme.textTheme.labelSmall),
      ],
    ]);
  }
}
