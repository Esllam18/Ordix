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
  bool showReference = false;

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
    final picked=await showDialog<String>(context:context,builder:(_)=>_ScopeSearch(scopes:candidates,areaFor:label(parent)));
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

  bool matches(Map<String,dynamic> row) => [row['name_ar'], row['name_en'], row['code'], row['reference_code'], row['display_group']]
    .any((v) => (v ?? '').toString().toLowerCase().contains(search.text.trim().toLowerCase()));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = widget.showScopes ? tr(context, 'Scopes', 'النطاقات') : tr(context, 'Contracts', 'العقود');
    final activeCount = scopes.where((s) => s['active'] == true).length;
    final linkedCount = areaLinks.length;
    final pendingCount = references.where((r) => r['adopted_id'] == null).length;
    final shownScopes = scopes.where(matches).toList();
    final shownReferences = references.where(matches).toList();
    return ListView(key: const Key('commercial-register-scroll'), padding: const EdgeInsets.all(20), children: [
      if(widget.showScopes) ...[
        Text(tr(context,'WORKSPACE / SCOPES','مساحة العمل / النطاقات'),style:theme.textTheme.labelSmall),
        const SizedBox(height:6),
        Text(title,style:theme.textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w700)),
        Text(tr(context,'Manage company scopes and their linked areas.','إدارة نطاقات الشركة والمناطق المرتبطة بها.'),style:theme.textTheme.bodyMedium),
        const SizedBox(height:16),
      ] else ...[
        Text(tr(context,'COMMERCIAL / CONTRACTS','السجل التجاري / العقود'),style:theme.textTheme.labelSmall),
        const SizedBox(height:6),
        Text(title,style:theme.textTheme.headlineMedium?.copyWith(fontWeight:FontWeight.w800)),
        const SizedBox(height:5),
        Text(tr(context,'Register contracts and manage their approved values.','سجّل العقود وأدر قيمها المعتمدة.'),style:theme.textTheme.bodyMedium),
        const SizedBox(height:16),
      ],
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(onPressed: busy ? null : widget.showScopes ? addScope : addContract,
          icon: const Icon(Icons.add), label: Text(widget.showScopes ? tr(context, 'New scope', 'إضافة نطاق') : tr(context, 'New contract', 'إضافة عقد'))),
        if (widget.showScopes && pendingCount>0) OutlinedButton.icon(onPressed: busy ? null : adoptAll,
          icon: const Icon(Icons.playlist_add), label: Text(tr(context, 'Adopt reference list', 'إضافة القائمة المرجعية'))),
        OutlinedButton.icon(onPressed: busy ? null : load, icon: const Icon(Icons.refresh), label: Text(tr(context, 'Refresh', 'تحديث'))),
      ]),
      const SizedBox(height: 16),
      if (busy) const LinearProgressIndicator(),
      if (error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(error!, style: TextStyle(color: theme.colorScheme.error))),
      if (!widget.showScopes && scopes.isEmpty && !busy && error == null)
        SignalPanel(child: Text(tr(context, 'Add or adopt a scope before creating a contract.', 'أضف نطاقًا أو اختر من الدليل قبل تسجيل العقد.'))),
      if (!busy && error == null && widget.showScopes) ...[
        _ScopeGrid(children:[
          _RegisterMetric(label: tr(context,'Active scopes','نطاقات نشطة'), value: '$activeCount', icon: Icons.account_tree_outlined),
          _RegisterMetric(label: tr(context,'Area links','ارتباطات المناطق'), value: '$linkedCount', icon: Icons.link),
          _RegisterMetric(label: tr(context,'Reference candidates not adopted','مسميات متاحة للإضافة'), value: '$pendingCount', icon: Icons.playlist_add),
        ]),
      ],
      const SizedBox(height: 12),
      TextField(controller: search, enabled: !busy, onChanged: widget.showScopes ? (_) => setState(() {}) : null,
        onSubmitted: widget.showScopes ? null : (_) { appliedQuery = search.text.trim(); offset = 0; load(); },
        decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: widget.showScopes ? tr(context, 'Search scopes', 'بحث في النطاقات') : tr(context, 'Search contract number or name', 'بحث برقم العقد أو اسمه'),
          suffixIcon: IconButton(onPressed: busy ? null : () { if (widget.showScopes) {setState(() => search.clear());} else {appliedQuery = search.text.trim(); offset = 0; load();} }, icon: Icon(widget.showScopes ? Icons.close : Icons.search)))),
      const SizedBox(height: 12),
      if (widget.showScopes) ...[
        Wrap(spacing: 8, runSpacing: 8, children: [
          ChoiceChip(key: const Key('company-scopes-tab'), label: Text(tr(context,'Company scopes','نطاقات الشركة')), selected: !showReference, onSelected: (_) => setState(() => showReference = false)),
          ChoiceChip(key: const Key('reference-scopes-tab'), label: Text(tr(context,'Reference catalog','الدليل المرجعي')), selected: showReference, onSelected: (_) => setState(() => showReference = true)),
        ]),
        const SizedBox(height: 12),
        if (!showReference) ...[
        Text(tr(context,'${shownScopes.length} matching scopes','${shownScopes.length} نطاق مطابق'), style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        if(shownScopes.isEmpty&&!busy&&error==null) SignalPanel(child:Text(tr(context,'No matching company scopes.','لا توجد نطاقات شركة مطابقة.'))),
        _ScopeGrid(children:[
          for(final r in shownScopes) Card(
            key:ValueKey('scope-card-${r['id']}'),
            elevation:0,margin:EdgeInsets.zero,
            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10),side:BorderSide(color:theme.colorScheme.outlineVariant)),
            child:ExpansionTile(
              key:PageStorageKey('scope-${r['id']}'),
              tilePadding:const EdgeInsetsDirectional.fromSTEB(12,4,12,4),
              childrenPadding:const EdgeInsets.fromLTRB(12,0,12,8),
              leading:Icon(Icons.account_tree_outlined,color:theme.colorScheme.primary,size:20),
              title:Text(label(r),style:theme.textTheme.titleSmall?.copyWith(fontWeight:FontWeight.w700)),
              subtitle:Text([
                if(r['reference_code']!=null)r['reference_code'],
                tr(context,'${areaLinks.where((l)=>l['scope_id']==r['id']).length} linked areas','${areaLinks.where((l)=>l['scope_id']==r['id']).length} مناطق مرتبطة'),
                if(r['active']!=true)tr(context,'Inactive','غير نشط'),
              ].join(' · '),style:theme.textTheme.bodySmall),
              children:[
                for(final a in scopes.where((a)=>areaLinks.any((l)=>l['scope_id']==r['id']&&l['area_id']==a['id'])))
                  ListTile(dense:true,contentPadding:EdgeInsets.zero,title:Text(label(a)),leading:const Icon(Icons.subdirectory_arrow_right,size:18),trailing:IconButton(tooltip:tr(context,'Remove link','إزالة الربط'),onPressed:busy?null:()=>unlinkArea(r,a),icon:const Icon(Icons.link_off))),
                if(r['active']==true) Align(alignment:AlignmentDirectional.centerStart,child:TextButton.icon(onPressed:busy?null:()=>linkArea(r),icon:const Icon(Icons.add_link),label:Text(tr(context,'Link existing area','ربط منطقة موجودة')))),
              ],
            ),
          ),
        ]),
        ] else ...[
        Text(tr(context,'Telecom Egypt reference catalog','دليل المصرية للاتصالات المرجعي'),style:theme.textTheme.titleMedium),
        Text(tr(context,'Research candidates · not an official exhaustive list','مسميات بحثية · ليست حصرًا رسميًا شاملًا'),style:theme.textTheme.bodySmall),
        const SizedBox(height:8),
        if(shownReferences.isEmpty&&!busy&&error==null) SignalPanel(child:Text(tr(context,'No matching reference candidates.','لا توجد مسميات مرجعية مطابقة.'))),
        _ScopeGrid(children:[
          for(final r in shownReferences) Card(
            elevation:0,margin:EdgeInsets.zero,
            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10),side:BorderSide(color:theme.colorScheme.outlineVariant)),
            child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Row(children:[Icon(Icons.location_on_outlined,size:20,color:theme.colorScheme.primary),const SizedBox(width:8),Expanded(child:Text(label(r),style:theme.textTheme.titleSmall?.copyWith(fontWeight:FontWeight.w700)))]),
              const SizedBox(height:6),
              Text('${r['code']} · ${r['display_group']}',style:theme.textTheme.bodySmall),
              const SizedBox(height:8),
              if(r['adopted_id']!=null)SignalStatus(label:tr(context,'Added to company','مضاف للشركة'),tone:SignalTone.success)
              else TextButton.icon(onPressed:busy?null:()=>mutate('scopes/adopt',query:{'code':r['code'] as String}),icon:const Icon(Icons.add_circle_outline),label:Text(tr(context,'Adopt scope','إضافة النطاق'))),
            ])),
          ),
        ]),
        ],
      ] else ...[
        DropdownButton<String>(isExpanded: true, value: scopeFilter ?? '*',
          onChanged: busy ? null : (v) { scopeFilter = v == '*' ? null : v; offset = 0; load(); },
          items: [DropdownMenuItem(value: '*', child: Text(tr(context, 'All scopes', 'كل النطاقات'))),
            for (final r in scopes) DropdownMenuItem(value: r['id'] as String, child: Text(label(r), overflow: TextOverflow.ellipsis))]),
        const SizedBox(height: 12),
        if (!busy && error == null) Text(tr(context,'${contracts.length} contracts on this page','${contracts.length} عقد في الصفحة الحالية'), style: theme.textTheme.labelMedium),
        const SizedBox(height: 8),
        if (contracts.isEmpty && !busy && error == null) SignalPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.assignment_outlined,size:36,color:theme.colorScheme.primary),
          const SizedBox(height:12),
          Text(appliedQuery.isNotEmpty||scopeFilter!=null?tr(context,'No contracts found.','لا توجد عقود مطابقة.'):tr(context,'Register your first contract','سجّل أول عقد'),style:theme.textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w700)),
          const SizedBox(height:8),
          Text(tr(context,'Start with the contract identity, scope and approved value.','ابدأ ببيانات العقد والنطاق والقيمة المعتمدة.'),style:theme.textTheme.bodyMedium),
          const SizedBox(height:12),
          if (appliedQuery.isNotEmpty || scopeFilter != null) TextButton(onPressed: () { search.clear(); appliedQuery = ''; scopeFilter = null; offset = 0; load(); }, child: Text(tr(context,'Clear filters','مسح الفلاتر')))
          else FilledButton.icon(onPressed:busy?null:addContract,icon:const Icon(Icons.add),label:Text(tr(context,'Create first contract','إضافة أول عقد'))),
        ])),
        LayoutBuilder(builder: (context, constraints) {
          final two = constraints.maxWidth >= 780 && MediaQuery.textScalerOf(context).scale(14) <= 20;
          final width = two ? (constraints.maxWidth - 12) / 2 : constraints.maxWidth;
          return Wrap(spacing: 12, runSpacing: 12, children: [
            for (final r in contracts) SizedBox(width: width, child: _ContractTile(row: r, scope: scopeLabel(r), onTap: busy ? null : () => openContract(r))),
          ]);
        }),
          if (offset > 0 || contracts.length == 50) Wrap(spacing: 8, children: [
            TextButton(onPressed: busy || offset == 0 ? null : () {offset -= 50; load();}, child: Text(tr(context,'Previous','السابق'))),
            TextButton(onPressed: busy || contracts.length < 50 ? null : () {offset += 50; load();}, child: Text(tr(context,'Next','التالي'))),
          ]),
      ],
    ]);
  }
}

class _ScopeGrid extends StatelessWidget {
  const _ScopeGrid({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context)=>LayoutBuilder(builder:(context,constraints){
    final largeText=MediaQuery.textScalerOf(context).scale(14)>20;
    final columns=largeText?1:constraints.maxWidth>=960?3:constraints.maxWidth>=600?2:1;
    final width=(constraints.maxWidth-12*(columns-1))/columns;
    return Wrap(spacing:12,runSpacing:12,children:[
      for(final child in children)SizedBox(width:width,child:child),
    ]);
  });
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
    content: SizedBox(width:420,child:Form(key: form, child: SingleChildScrollView(child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize: MainAxisSize.min, children: [
      Text(tr(context,'Enter the scope name used in your company records.','اكتب اسم النطاق كما تستخدمه في سجلات الشركة.')),
      const SizedBox(height:16),
      TextFormField(controller: ar, autofocus:true,textDirection:TextDirection.rtl,maxLength: 200, decoration: InputDecoration(labelText: tr(context, 'Arabic name', 'الاسم العربي'),counterText:''), validator: (v) => v == null || v.trim().isEmpty ? tr(context,'Required','مطلوب') : null),
      const SizedBox(height:12),
      TextFormField(controller: en,textDirection:TextDirection.ltr,maxLength: 200, decoration: InputDecoration(labelText: tr(context, 'English name (optional)', 'الاسم الإنجليزي (اختياري)'),counterText:'')),
    ])))),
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
    if(!form.currentState!.validate()||(start!=null&&end!=null&&end!.isBefore(start!))){
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr(context,'Review required fields and contract dates before saving.','راجع الحقول المطلوبة وتواريخ العقد قبل الحفظ.'))));
      return;
    }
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
  Widget pair(Widget first,Widget second)=>LayoutBuilder(builder:(context,constraints){
    if(constraints.maxWidth<580||MediaQuery.textScalerOf(context).scale(14)>20)return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[first,const SizedBox(height:14),second]);
    return Row(crossAxisAlignment:CrossAxisAlignment.start,children:[Expanded(child:first),const SizedBox(width:14),Expanded(child:second)]);
  });

  Widget section(String title,String subtitle,IconData icon,List<Widget> fields){
    final theme=Theme.of(context),colors=theme.colorScheme;
    return DecoratedBox(decoration:BoxDecoration(color:colors.surface,border:Border.all(color:colors.outlineVariant),borderRadius:BorderRadius.circular(12)),
      child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Container(width:34,height:34,decoration:BoxDecoration(color:colors.primaryContainer,borderRadius:BorderRadius.circular(8)),child:Icon(icon,size:18,color:colors.onPrimaryContainer)),
          const SizedBox(width:10),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(title,style:theme.textTheme.titleMedium?.copyWith(fontWeight:FontWeight.w700)),
            const SizedBox(height:3),
            Text(subtitle,style:theme.textTheme.bodySmall?.copyWith(color:colors.onSurfaceVariant)),
          ])),
        ]),
        const SizedBox(height:18),
        for(var i=0;i<fields.length;i++)...[if(i>0)const SizedBox(height:14),fields[i]],
      ])));
  }

  @override
  Widget build(BuildContext context) {
    final theme=Theme.of(context),colors=theme.colorScheme;
    return Dialog(
      insetPadding:const EdgeInsets.symmetric(horizontal:16,vertical:16),
      shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16)),
      backgroundColor:theme.scaffoldBackgroundColor,
      child:SizedBox(width:960,height:MediaQuery.sizeOf(context).height*.90,child:Column(children:[
        Padding(padding:const EdgeInsets.fromLTRB(20,16,20,12),child:Row(children:[
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(tr(context,'CONTRACT REGISTER','سجل العقود'),style:theme.textTheme.labelSmall?.copyWith(color:colors.primary)),
            const SizedBox(height:4),
            Text(editing?tr(context,'Edit contract details','تعديل بيانات العقد'):tr(context,'New contract','إضافة عقد'),style:theme.textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w800)),
            const SizedBox(height:4),
            Text(tr(context,'Fields marked * are required.','الحقول المميزة بـ * مطلوبة.'),style:theme.textTheme.bodySmall),
          ])),
          IconButton(tooltip:tr(context,'Close','إغلاق'),onPressed:()=>Navigator.pop(context),icon:const Icon(Icons.close)),
        ])),
        const Divider(height:1),
        Expanded(child:Form(key:form,child:SingleChildScrollView(
          key:const Key('contract-form-scroll'),
          padding:const EdgeInsets.all(16),
          child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            section(tr(context,'01 · Contract identity','01 · بيانات العقد'),tr(context,'Number, scope and contracting details','رقم العقد والنطاق وبيانات التعاقد'),Icons.assignment_outlined,[
              pair(TextFormField(key:const Key('contract-number'),controller: number, readOnly: editing, onChanged: (_) => setState(() {}), maxLength: 160, decoration: InputDecoration(labelText: tr(context,'Contract number *','رقم العقد *'),counterText:''), validator: requiredField),FormField<String>(
        key:const Key('contract-scope'),initialValue: scope,
        validator: requiredField,
        builder: (field) => InputDecorator(
          decoration: InputDecoration(labelText: tr(context,'Scope *','النطاق *'), errorText: field.errorText),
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
      )),
              Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                OutlinedButton.icon(onPressed:scope==null?null:chooseCoverage,icon:const Icon(Icons.account_tree_outlined),
        label:Text(tr(context,'Additional coverage (${additional.length})','نطاقات ومناطق إضافية (${additional.length})'))),
      if(additional.isNotEmpty) Wrap(spacing:6,runSpacing:4,children:[for(final id in additional) Chip(label:Text(scopeName(id)),onDeleted:()=>setState(()=>additional.remove(id)))]),
      Text(tr(context,'Coverage is explicit, not inferred from geography.','التغطية محددة حسب العقد، ولا تُفترض من التقسيم الجغرافي.'),style:Theme.of(context).textTheme.bodySmall),
              ]),
              TextFormField(controller: name, maxLength: 240, decoration: InputDecoration(labelText: tr(context,'Contract name (optional)','اسم العقد (اختياري)'),counterText:'')),
              pair(TextFormField(controller: client, maxLength: 200, decoration: InputDecoration(labelText: tr(context,'Client','العميل'),counterText:''), validator: editing?null:requiredField),TextFormField(controller: project, maxLength: 120, decoration: InputDecoration(labelText: tr(context,'Project type','نوع المشروع'),counterText:''))),
              Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                TextFormField(controller: sector, maxLength: 120, decoration: InputDecoration(labelText: tr(context,'Contracting sector','قطاع التعاقد'),counterText:'')),
      if (sectorHint != null) Align(alignment: AlignmentDirectional.centerStart, child: TextButton.icon(
        onPressed: () => setState(() => sector.text = tr(context,sectorHint!, const {'Planning / networks':'التخطيط والشبكات','Network implementation':'تنفيذ الشبكات','Power':'الباور','Engineering consulting':'الاستشارات الهندسية'}[sectorHint] ?? sectorHint!)),
        icon: const Icon(Icons.auto_awesome, size: 16), label: Text(tr(context,'Use suggested sector (verify)','استخدم القطاع المقترح بعد التحقق')))),
              ]),
              DropdownButtonFormField<String>(isExpanded:true,initialValue: status, decoration: InputDecoration(labelText: tr(context,'Status','الحالة')),
        items: [for (final k in ['unknown','draft','active','suspended','completed','cancelled']) DropdownMenuItem(value:k, child:Text(_statusLabel(context,k)))], onChanged:(v) => setState(()=>status=v!)),
            ]),
            const SizedBox(height:14),
            section(tr(context,'02 · Financial terms','02 · البيانات المالية'),tr(context,'Approved amounts, currency and tax basis','القيم المعتمدة والعملة والأساس الضريبي'),Icons.account_balance_wallet_outlined,[
              if(!editing)...[
                pair(TextFormField(controller: original, validator: (v) => v == null || v.trim().isEmpty ? null : money(v), keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: tr(context,'Original value (if known)','القيمة الأصلية إن كانت معروفة'))),TextFormField(key:const Key('contract-current-value'),controller: value, keyboardType: const TextInputType.numberWithOptions(decimal: true), validator: money, decoration: InputDecoration(labelText: tr(context,'Current approved value *','القيمة الحالية المعتمدة *')))),
                pair(TextFormField(controller: currency, maxLength: 3, textCapitalization: TextCapitalization.characters,
        validator: (v) => RegExp(r'^[A-Z]{3}$').hasMatch(v ?? '') ? null : tr(context,'Three-letter currency','رمز عملة من 3 أحرف'), decoration: InputDecoration(labelText: tr(context,'Currency','العملة'),counterText:'')),DropdownButtonFormField<String>(isExpanded:true,initialValue: basis, decoration: InputDecoration(labelText: tr(context,'Amount basis','الأساس الضريبي')),
        items: [for (final k in ['unknown','before_tax','including_tax']) DropdownMenuItem(value:k, child:Text(_basisLabel(context,k)))], onChanged:(v) => setState(()=>basis=v!))),
              ] else Text(tr(context,'Financial values are changed only through approved adjustments.','القيم المالية تتغير فقط من خلال التعديلات المعتمدة.')),
            ]),
            const SizedBox(height:14),
            section(tr(context,'03 · Contract dates','03 · المدة والتواريخ'),tr(context,'Record the actual dates and duration from the contract','سجّل المدة والتواريخ من مستند العقد'),Icons.calendar_month_outlined,[
              pair(TextFormField(controller: duration, onChanged:(_)=>setState((){}), keyboardType:TextInputType.number, decoration:InputDecoration(labelText:tr(context,'Stated duration (optional)','المدة المذكورة (اختياري)')),
        validator:(v) { if(v==null || v.trim().isEmpty) return null; final n=int.tryParse(v); return n!=null && n>0 && n<=36500 ? null : tr(context,'Invalid duration','مدة غير صحيحة'); }),DropdownButtonFormField<String>(isExpanded:true,initialValue:durationUnit,decoration:InputDecoration(labelText:tr(context,'Duration unit','وحدة المدة')), items:[for(final k in ['days','months','years']) DropdownMenuItem(value:k,child:Text(_unitLabel(context,k)))],onChanged:(v)=>setState(()=>durationUnit=v!))),
              DropdownButtonFormField<String>(isExpanded:true,initialValue:convention,decoration:InputDecoration(labelText:tr(context,'End-date convention','طريقة حساب النهاية')),items:[DropdownMenuItem(value:'unknown',child:Text(tr(context,'Not specified','غير محددة'))),DropdownMenuItem(value:'anniversary',child:Text(tr(context,'Start plus duration','البداية + المدة'))),DropdownMenuItem(value:'inclusive',child:Text(tr(context,'Last included day','آخر يوم شامل')))],onChanged:(v)=>setState(()=>convention=v!)),
              Wrap(spacing: 8, runSpacing:8, children: [
        OutlinedButton(onPressed: chooseAcceptance, child: Text(date(acceptance) ?? tr(context,'Acceptance date','تاريخ برقية القبول'))),
        OutlinedButton(onPressed: () => chooseDate(true), child: Text(date(start) ?? tr(context,'Start date','تاريخ البداية'))),
        OutlinedButton(onPressed: () => chooseDate(false), child: Text(date(end) ?? tr(context,'End date','تاريخ النهاية'))),
      ]),
              Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                if(suggestedEnd!=null) ListTile(contentPadding:EdgeInsets.zero,title:Text(tr(context,'Calculated end: ${date(suggestedEnd)}','النهاية المحسوبة: ${date(suggestedEnd)}')),subtitle:Text(tr(context,'Check against official contract dates','راجع التاريخ مع مستند العقد')),trailing:TextButton(onPressed:()=>setState(()=>end=suggestedEnd),child:Text(tr(context,'Use','استخدام')))),
      if (start != null && end != null && end!.isBefore(start!)) Text(tr(context,'End date precedes start date','تاريخ النهاية يسبق البداية'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ]),
            ]),
            const SizedBox(height:14),
            section(tr(context,'04 · Documents and notes','04 · المستندات والملاحظات'),tr(context,'Link existing evidence and keep any relevant notes','اربط المستندات الموجودة وأضف الملاحظات اللازمة'),Icons.folder_outlined,[
              if(!editing)...[
      OutlinedButton.icon(onPressed: () => chooseDocument(), icon: const Icon(Icons.attach_file), label: Text(documentName ?? tr(context,'Link existing document (optional)','ربط مستند موجود (اختياري)'))),
      if (document != null) TextButton(onPressed: () => setState(() {document = null; documentName = null;}), child: Text(tr(context,'Remove attachment','إزالة المرفق'))),
      OutlinedButton.icon(onPressed: () => chooseDocument(excel:true), icon:const Icon(Icons.table_chart_outlined), label:Text(boqName ?? tr(context,'Link rate sheet (XLSX)','ربط مقايسة Excel'))),
      if (boq != null) TextButton(onPressed:()=>setState((){boq=null;boqName=null;}),child:Text(tr(context,'Remove rate sheet','إزالة المقايسة'))),
      ] else TextFormField(controller:reason,maxLength:2000,maxLines:2,decoration:InputDecoration(labelText:tr(context,'Reason for change','سبب التعديل')),validator:requiredField),
              TextFormField(controller:description,maxLength:4000,maxLines:3,decoration:InputDecoration(labelText:tr(context,'Description','الوصف والملاحظات'),counterText:'')),
            ]),
          ]),
        ))),
        const Divider(height:1),
        Padding(padding:const EdgeInsets.all(14),child:Wrap(alignment:WrapAlignment.end,spacing:10,runSpacing:8,children:[
          TextButton(onPressed:()=>Navigator.pop(context),child:Text(tr(context,'Cancel','إلغاء'))),
          FilledButton.icon(key:const Key('contract-save'),onPressed:submit,icon:const Icon(Icons.check,size:18),label:Text(editing?tr(context,'Save revision','حفظ التعديل'):tr(context,'Save contract','حفظ العقد'))),
        ])),
      ])),
    );
  }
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
  const _ScopeSearch({required this.scopes,this.areaFor});
  final List<Map<String,dynamic>> scopes;
  final String? areaFor;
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
      title: Text(widget.areaFor==null?tr(context,'Select scope','اختيار النطاق'):tr(context,'Link an area','ربط منطقة')),
      content: SizedBox(width: 480, height: 380, child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,children: [
        if(widget.areaFor!=null)...[
          Text(tr(context,"Choose an existing record to link to ${widget.areaFor}.","اختر سجلًا موجودًا لربطه بنطاق ${widget.areaFor}.")),
          const SizedBox(height:12),
        ],
        TextField(autofocus: true, onChanged: (v) => setState(() => query = v),
          decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: tr(context,'Search scopes','بحث في النطاقات'))),
        const SizedBox(height:8),
        Text(tr(context,'${matches.length} matching records','${matches.length} سجل مطابق'),style:Theme.of(context).textTheme.labelSmall),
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

class _RegisterMetric extends StatelessWidget {
  const _RegisterMetric({required this.label,required this.value,required this.icon});
  final String label,value;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final theme=Theme.of(context);
    return ConstrainedBox(constraints:const BoxConstraints(maxWidth:260),child:SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
      Row(mainAxisSize:MainAxisSize.min,children:[Icon(icon,size:18,color:theme.colorScheme.primary),const SizedBox(width:8),Text(value,style:theme.textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w700))]),
      const SizedBox(height:4),Text(label,style:theme.textTheme.labelMedium),
    ])));
  }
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
        Row(children:[Expanded(child:Text(row['contract_number'].toString(),style:theme.textTheme.labelMedium,textDirection:TextDirection.ltr)),const SizedBox(width:8),Icon(Icons.arrow_forward_ios,size:14,color:colors.onSurfaceVariant)]),
        const SizedBox(height:8),
        Text((row['name']?.toString().isNotEmpty??false)?row['name'].toString():tr(c,'Unnamed contract','عقد بدون اسم'),style:theme.textTheme.titleMedium),
        Text(scope,style:theme.textTheme.bodySmall),
        const SizedBox(height:8),
        Wrap(spacing:8,runSpacing:6,children:[
          SignalStatus(label:_statusLabel(c,row['status'] as String?),tone:row['status']=='active'?SignalTone.success:row['status']=='cancelled'?SignalTone.error:SignalTone.neutral),
          if(row['end_date']!=null) Text(tr(c,"Ends: ${row['end_date']}","النهاية: ${row['end_date']}"),style:theme.textTheme.labelSmall),
        ]),
        const SizedBox(height:14),
        Text(tr(c,'Current approved value','القيمة الحالية المعتمدة'),style:theme.textTheme.labelSmall),
        Text('${_displayMoney(row['contract_value'])} ${row['currency']}',style:theme.textTheme.headlineSmall?.copyWith(color:colors.primary),textDirection:TextDirection.ltr),
        Text(_basisLabel(c,row['amount_basis'] as String?),style:theme.textTheme.bodySmall),
        if(row['client_name']!=null) Text(row['client_name'].toString(),style:theme.textTheme.bodySmall),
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
        if(row['boq_document_id']!=null)TextButton.icon(onPressed:busy?null:()=>showDialog<void>(context:c,builder:(_)=>_BoqPreview(api:widget.api,token:widget.token,org:widget.org,kind:'contract',id:widget.id)),icon:const Icon(Icons.table_chart_outlined),label:Text(tr(c,'Preview rate-sheet items','معاينة بنود المقايسة'))),
        TextButton.icon(onPressed:busy?null:()=>showDialog<void>(context:c,builder:(_)=>_ApprovedBoqList(api:widget.api,token:widget.token,org:widget.org,kind:'contract',id:widget.id)),icon:const Icon(Icons.fact_check_outlined),label:Text(tr(c,'Reviewed items','البنود المراجعة'))),
        TextButton.icon(onPressed:busy?null:()=>showDialog<void>(context:c,builder:(_)=>_AllowanceRulesDialog(api:widget.api,token:widget.token,org:widget.org,kind:'contract',id:widget.id)),icon:const Icon(Icons.percent),label:Text(tr(c,'Allowance rules','قواعد العلاوات'))),
        TextButton.icon(onPressed:busy?null:()=>showDialog<void>(context:c,builder:(_)=>_ContractQuantityAllocation(api:widget.api,token:widget.token,org:widget.org,id:widget.id)),icon:const Icon(Icons.analytics_outlined),label:Text(tr(c,'Contract quantity allocation','مقارنة كميات العقد والتكليفات'))),
        if(row['description']?.toString().isNotEmpty??false)Text(row['description'].toString()),
        const Divider(),
        Row(children:[Expanded(child:Text(tr(c,'Approved adjustments','تعديلات القيمة المعتمدة'),style:theme.textTheme.titleMedium)),OutlinedButton.icon(onPressed:busy||row['amount_basis']=='unknown'||['completed','cancelled'].contains(row['status'])?null:addAdjustment,icon:const Icon(Icons.add),label:Text(tr(c,'Add','إضافة')))]),
        if(events.isEmpty) Text(tr(c,'No adjustments recorded','لا توجد تعديلات مسجلة')),
        for(final e in events)ListTile(contentPadding:EdgeInsets.zero,leading:Icon(e['direction']=='increase'?Icons.arrow_upward:Icons.arrow_downward),title:Text('${e['direction']=='increase'?'+':'−'} ${_displayMoney(e['amount'])}'),subtitle:Text('${e['reference']} · ${e['effective_date']}\n${e['reason']}\n${e['document_name']}')),
        const Divider(),
        Text(tr(c,'Metadata history','تاريخ تعديل البيانات'),style:theme.textTheme.titleMedium),
        for(final h in (data?['metadata_history'] as List?)??[])ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.history),title:Text(h['reason'].toString()),subtitle:Text(tr(c,'Revision ${h['revision']} · ${h['created_at']}','نسخة ${h['revision']} · ${h['created_at']}'))),
        const Divider(),
        if(info['po_metrics'] is Map)...[
          Text(tr(c,'Work-order coverage','تغطية العقد بأوامر التكليف'),style:theme.textTheme.titleMedium),
          _AllocationPanel(metric:Map<String,dynamic>.from(info['po_metrics'] as Map)),
          TextButton.icon(onPressed:busy?null:()async{await showDialog<void>(context:c,builder:(_)=>_ContractOrders(api:widget.api,token:widget.token,org:widget.org,contractId:widget.id));if(mounted)await load();},icon:const Icon(Icons.playlist_add_check),label:Text(tr(c,'Open linked work orders','عرض أوامر التكليف المرتبطة'))),
        ],
        Text(tr(c,'Claim metrics are not available yet.','مؤشرات المستخلصات غير متاحة حتى الآن.')),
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
      DropdownButtonFormField<String>(initialValue:direction,items:[DropdownMenuItem(value:'increase',child:Text(tr(c,'Increase','زيادة'))),DropdownMenuItem(value:'decrease',child:Text(tr(c,'Decrease','تخفيض')))],onChanged:(v)=>setState(()=>direction=v!)),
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
  String severity='all',entity='all';
  int offset=0;
  static const pageSize=10;
  String dashboardSection='actions';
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
      final result=await api.request(token,org,'command-center',query:{'severity':severity,'entity':entity,'offset':'$offset','limit':'$pageSize'}) as Map<String,dynamic>;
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

  Future<void> openAlert(Map a)async{
    if(!current||busy)return;
    if(a['entity']=='contract'){await openInsight(a['id'] as String);return;}
    final id=a['id'] as String, code=a['code'].toString();
    Widget target;
    if(a['entity']=='work_order'){
      if(code=='catalog_incomplete'){
        target=_CatalogReviewDialog(api:api,token:token,org:org,id:id);
      }else if(code.startsWith('quantity_')){
        target=_QuantityWorkspace(api:api,token:token,org:org,id:id,isClaim:false);
      }else{
        target=_PoDetail(api:api,token:token,org:org,id:id);
      }
    }else{
      if(code=='quantity_review_incomplete'){
        target=_QuantityWorkspace(api:api,token:token,org:org,id:id,isClaim:true);
      }else if(code=='allowance_review_stale'){
        target=_ClaimAllowanceDialog(api:api,token:token,org:org,id:id);
      }else{
        target=_ClaimTrackingDetail(api:api,token:token,org:org,id:id);
      }
    }
    await showDialog<void>(context:context,builder:(_)=>target);
    if(current)await load();
  }

  String alertLabel(BuildContext c,String code){
    final en={'basis_unknown':'Tax basis not specified','original_unknown':'Original value missing','opening_difference':'Opening balance needs reconciliation','contract_document_missing':'Contract document missing','boq_missing':'Rate sheet missing','end_unknown':'End date not specified','past_end':'Active contract past its end date','end_soon':'Contract end approaching','po_overrun':'Work-order allocation exceeds contract','po_near_limit':'Work-order allocation near contract limit','po_incomparable':'Work-order amounts not comparable','claim_untracked':'Claim workflow stage missing','claim_overdue':'Claim overdue at current stage','follow_up_due':'Claim follow-up due','claim_evidence_missing':'Issued claim lacks linked evidence','allowance_review_stale':'Allowance review needs refreshing','claim_overrun':'Claims exceed work-order value','claim_near_limit':'Claims near work-order value','claim_incomparable':'Claim financial amounts not comparable','po_past_end':'Issued work order past end date','po_end_soon':'Work order end approaching','scope_unreviewed':'Scope assessment missing','catalog_incomplete':'Work-order BOQ completeness unconfirmed','quantity_review_incomplete':'Claim quantity review incomplete','quantity_overrun_known':'Reviewed quantities exceed documented limits','quantity_overrun_partial':'Known quantity difference; claim coverage incomplete','quantity_limit_unknown':'Quantity or tolerance missing','cancelled_parent_conflict':'Cancelled contract has noncancelled work orders'};
    final ar={'basis_unknown':'الأساس الضريبي غير محدد','original_unknown':'القيمة الأصلية غير مسجلة','opening_difference':'فرق القيمة الافتتاحية يحتاج مطابقة','contract_document_missing':'مستند العقد غير مربوط','boq_missing':'المقايسة غير مربوطة','end_unknown':'تاريخ النهاية غير محدد','past_end':'عقد ساري تجاوز تاريخ النهاية','end_soon':'اقتراب انتهاء العقد','po_overrun':'قيمة التكليفات تتجاوز العقد','po_near_limit':'اقتراب استنفاد قيمة العقد','po_incomparable':'قيم أوامر التكليف غير قابلة للمقارنة','claim_untracked':'مرحلة المستخلص غير محددة','claim_overdue':'مستخلص متأخر في المرحلة الحالية','follow_up_due':'موعد متابعة مستخلص مستحق','claim_evidence_missing':'مستخلص صادر بلا مستند مربوط','allowance_review_stale':'مطابقة العلاوات تحتاج تحديثًا','claim_overrun':'قيمة المستخلصات تتجاوز التكليف','claim_near_limit':'اقتراب استنفاد قيمة التكليف','claim_incomparable':'قيم المستخلصات غير قابلة للمقارنة','po_past_end':'تكليف صادر تجاوز تاريخ النهاية','po_end_soon':'اقتراب نهاية التكليف','scope_unreviewed':'تقييم النطاق غير مسجل','catalog_incomplete':'اكتمال مقايسة التكليف غير مؤكد','quantity_review_incomplete':'مراجعة كميات المستخلص ناقصة','quantity_overrun_known':'الكميات المراجعة تتجاوز الحد الموثق','quantity_overrun_partial':'فرق كمي معروف مع مراجعة مستخلصات ناقصة','quantity_limit_unknown':'الكمية أو نسبة السماح مجهولة','cancelled_parent_conflict':'عقد ملغى مرتبط بتكليفات غير ملغاة'};
    return tr(c,en[code]??'Review required',ar[code]??'يحتاج مراجعة');
  }

  String entityLabel(BuildContext c,String k)=>tr(c,const {'all':'All records','contract':'Contracts','work_order':'Work orders','claim':'Claims'}[k]??k,const {'all':'كل السجلات','contract':'العقود','work_order':'التكليفات','claim':'المستخلصات'}[k]??k);
  String severityLabel(BuildContext c,String k)=>tr(c,const {'all':'All priorities','high':'High priority','warning':'Warning','review':'Needs review'}[k]??k,const {'all':'كل الأولويات','high':'أولوية عالية','warning':'تنبيه','review':'يحتاج مراجعة'}[k]??k);
  Widget metricCard(BuildContext c,String label,Object? value,IconData icon,{bool high=false}){
    final theme=Theme.of(c),colors=theme.colorScheme;
    return Padding(padding:const EdgeInsets.symmetric(vertical:10),child:Row(children:[
      Container(width:34,height:34,decoration:BoxDecoration(color:high?colors.errorContainer:colors.primaryContainer,borderRadius:BorderRadius.circular(8)),child:Icon(icon,size:18,color:high?colors.onErrorContainer:colors.onPrimaryContainer)),
      const SizedBox(width:10),
      Expanded(child:Text(label,style:theme.textTheme.bodyMedium)),
      const SizedBox(width:8),
      Text(value?.toString()??'—',style:theme.textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w700,color:high?colors.error:colors.onSurface)),
    ]));
  }

  Widget surface(BuildContext c,Widget child,{bool accent=false}){
    final colors=Theme.of(c).colorScheme;
    return DecoratedBox(decoration:BoxDecoration(
      color:accent?colors.primaryContainer:colors.surface,
      border:Border.all(color:accent?colors.primary.withAlpha(90):colors.outlineVariant),
      borderRadius:BorderRadius.circular(14)),
      child:Padding(padding:const EdgeInsets.all(18),child:child));
  }

  Widget commercialMetric(BuildContext c,String title,String subtitle,Object? value,IconData icon,int section){
    final theme=Theme.of(c),colors=theme.colorScheme;
    return Material(color:colors.surface,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14),side:BorderSide(color:colors.outlineVariant)),
      child:InkWell(borderRadius:BorderRadius.circular(14),onTap:()=>widget.onNavigate(section),child:Padding(
        padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[
            Container(width:36,height:36,decoration:BoxDecoration(color:colors.primaryContainer,borderRadius:BorderRadius.circular(9)),child:Icon(icon,size:20,color:colors.onPrimaryContainer)),
            const Spacer(),Icon(Icons.arrow_forward_ios,size:13,color:colors.onSurfaceVariant),
          ]),
          const SizedBox(height:12),
          Text(value?.toString()??'—',style:theme.textTheme.headlineMedium?.copyWith(fontWeight:FontWeight.w800,letterSpacing:-.5)),
          const SizedBox(height:3),
          Text(title,style:theme.textTheme.titleSmall?.copyWith(fontWeight:FontWeight.w700)),
          const SizedBox(height:3),
          Text(subtitle,style:theme.textTheme.bodySmall?.copyWith(color:colors.onSurfaceVariant)),
        ]),
      )));
  }

  String updatedLabel(BuildContext c,Object? raw){
    final timestamp=DateTime.tryParse(raw?.toString()??'');
    if(timestamp==null)return tr(c,'Update time unavailable','وقت التحديث غير متاح');
    final local=timestamp.toLocal();
    final l=MaterialLocalizations.of(c);
    return tr(c,'Updated','آخر تحديث')+' · '+l.formatMediumDate(local)+' · '+l.formatTimeOfDay(TimeOfDay.fromDateTime(local),alwaysUse24HourFormat:false);
  }

  String evidenceText(BuildContext c,Map a){
    final e=a['evidence'] as Map;
    return [
      a['contract_number'],a['work_order_number'],a['claim_number'],
      if(e['stage']!=null)e['stage'],
      if(e['days']!=null)a['code']=='claim_overdue'?tr(c,"Overdue: ${e['days']} days","متأخر ${e['days']} يوم"):tr(c,"Days to end: ${e['days']}","الأيام للنهاية: ${e['days']}"),
      if(e['amount']!=null)'${_displayMoney(e['amount'])} ${e['currency']??''} · ${_basisLabel(c,e['amount_basis'] as String?)}',
      if(e['percent']!=null)'${e['percent']}%',
      if(e['order_count']!=null)tr(c,"Orders: ${e['order_count']}","تكليفات: ${e['order_count']}"),
      if(e['item_count']!=null)tr(c,"Items: ${e['item_count']}","بنود: ${e['item_count']}"),
      if(e['incomplete_claims']!=null)tr(c,"Incomplete claims: ${e['incomplete_claims']}","مستخلصات ناقصة: ${e['incomplete_claims']}"),
      if(e['date']!=null)e['date'],
    ].where((v)=>v!=null).join(' · ');
  }
  @override
  Widget build(BuildContext c){
    final theme=Theme.of(c), colors=theme.colorScheme;
    final d=data;
    final alerts=(d?['alerts'] as List?)??[];
    final pipeline=(d?['pipeline'] as Map?)??{};
    final counts=(d?['severity_counts'] as Map?)??{};
    final portfolio=(d?['portfolio'] as Map?)??{};
    final claimGroups=(d?['claim_metrics']?['groups'] as List?)??[];
    final poGroups=(portfolio['po_metrics']?['groups'] as List?)??[];
    final isNew=d!=null&&d['contract_count']==0&&d['work_order_count']==0&&d['claim_count']==0;
    final nextSection=d==null||d['contract_count']==0?7:d['work_order_count']==0?8:d['claim_count']==0?9:6;
    final nextLabel=nextSection==7?tr(c,'Open contracts','فتح العقود'):nextSection==8?tr(c,'Open work orders','فتح التكليفات'):nextSection==9?tr(c,'Open claims','فتح المستخلصات'):tr(c,'Open scopes','فتح النطاقات');
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(tr(c,'COMMERCIAL WORKSPACE','مساحة العمل التجارية'),style:theme.textTheme.labelSmall?.copyWith(color:colors.onSurfaceVariant,letterSpacing:.6)),
          const SizedBox(height:8),
          Text(tr(c,'Command center','مركز القيادة'),style:theme.textTheme.headlineMedium?.copyWith(fontWeight:FontWeight.w800,letterSpacing:-.5)),
          const SizedBox(height:5),
          Text(widget.workspace.name,style:theme.textTheme.bodyMedium?.copyWith(color:colors.onSurfaceVariant)),
        ])),
        const SizedBox(width:8),
        IconButton.outlined(onPressed:busy?null:load,tooltip:tr(c,'Refresh','تحديث'),icon:const Icon(Icons.refresh)),
      ]),
      if(d!=null)...[
        const SizedBox(height:8),
        Text(updatedLabel(c,d['as_of']),style:theme.textTheme.labelSmall?.copyWith(color:colors.onSurfaceVariant)),
      ],
      const SizedBox(height:22),
      if(busy)const LinearProgressIndicator(),
      if(failed)surface(c,Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(tr(c,'Could not load command center. No current totals are available.','تعذر تحميل مركز القيادة. لا توجد إجماليات حالية متاحة.')),
        TextButton(onPressed:load,child:Text(tr(c,'Retry','إعادة المحاولة'))),
      ])),
      if(d!=null)...[
        if(isNew)...[
          surface(c,LayoutBuilder(builder:(c,constraints){
            final words=Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(tr(c,'GET STARTED','ابدأ العمل'),style:theme.textTheme.labelSmall?.copyWith(color:colors.onPrimaryContainer,fontWeight:FontWeight.w700)),
              const SizedBox(height:8),
              Text(tr(c,'Your workspace is ready','مساحة عملك جاهزة'),style:theme.textTheme.headlineSmall?.copyWith(color:colors.onPrimaryContainer,fontWeight:FontWeight.w800)),
              const SizedBox(height:6),
              Text(tr(c,'Review your scopes, then register your first contract. Work orders and claims follow.','راجع النطاقات ثم سجّل أول عقد، وبعده أوامر التكليف والمستخلصات.'),style:TextStyle(color:colors.onPrimaryContainer)),
              const SizedBox(height:14),
              Wrap(spacing:8,runSpacing:8,children:[
                FilledButton.icon(onPressed:()=>widget.onNavigate(7),icon:const Icon(Icons.arrow_forward),label:Text(tr(c,'Start with contracts','ابدأ بالعقود'))),
                OutlinedButton.icon(onPressed:()=>widget.onNavigate(6),icon:const Icon(Icons.account_tree_outlined),label:Text(tr(c,'Review scopes','مراجعة النطاقات'))),
              ]),
            ]);
            if(constraints.maxWidth<650)return words;
            return Row(children:[
              Expanded(child:words),
              const SizedBox(width:24),
              SizedBox(width:190,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                for(final item in [(Icons.account_tree_outlined,tr(c,'Scopes','النطاقات')),(Icons.assignment_outlined,tr(c,'Contracts','العقود')),(Icons.playlist_add_check,tr(c,'Work orders','التكليفات')),(Icons.receipt_long_outlined,tr(c,'Claims','المستخلصات'))]) Padding(padding:const EdgeInsets.symmetric(vertical:5),child:Row(children:[Icon(item.$1,size:18,color:colors.onPrimaryContainer),const SizedBox(width:10),Expanded(child:Text(item.$2,style:TextStyle(color:colors.onPrimaryContainer)))])),
              ])),
            ]);
          }),accent:true),
          const SizedBox(height:20),
        ],
        Row(children:[
          Expanded(child:Text(tr(c,'Commercial register','السجل التجاري'),style:theme.textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w700))),
          TextButton.icon(onPressed:()=>widget.onNavigate(6),icon:const Icon(Icons.account_tree_outlined,size:18),label:Text(tr(c,'Scopes','النطاقات'))),
        ]),
        const SizedBox(height:8),
        LayoutBuilder(builder:(c,constraints){
          final n=constraints.maxWidth>=670&&MediaQuery.textScalerOf(c).scale(14)<=20?3:1;
          final w=(constraints.maxWidth-12*(n-1))/n;
          return Wrap(spacing:12,runSpacing:12,children:[
            SizedBox(width:w,child:commercialMetric(c,tr(c,'Contracts','العقود'),tr(c,'All recorded contracts','كل العقود المسجلة'),d['contract_count'],Icons.assignment_outlined,7)),
            SizedBox(width:w,child:commercialMetric(c,tr(c,'Work orders','أوامر التكليف'),tr(c,'Noncancelled records','السجلات غير الملغاة'),d['work_order_count'],Icons.playlist_add_check,8)),
            SizedBox(width:w,child:commercialMetric(c,tr(c,'Claims','المستخلصات'),tr(c,'Noncancelled records','السجلات غير الملغاة'),d['claim_count'],Icons.receipt_long_outlined,9)),
          ]);
        }),
        const SizedBox(height:24),
        LayoutBuilder(builder:(c,constraints){
          final main=surface(c,Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text(tr(c,'Operations desk','متابعة الأعمال'),style:theme.textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w700)),
            const SizedBox(height:12),
            Wrap(spacing:8,runSpacing:8,children:[
              for(final tab in [('actions',tr(c,'Action priorities','أولويات التدخل'),Icons.fact_check_outlined),('workflow',tr(c,'Claim workflow','مسار المستخلصات'),Icons.route_outlined),('financial',tr(c,'Financial position','الموقف المالي'),Icons.account_balance_wallet_outlined)])
                ChoiceChip(key:ValueKey('dashboard-${tab.$1}'),avatar:Icon(tab.$3,size:17),label:Text(tab.$2),selected:dashboardSection==tab.$1,onSelected:(_)=>setState(()=>dashboardSection=tab.$1)),
            ]),
        if(dashboardSection=='actions')...[
        const SizedBox(height:18),
        Text(tr(c,'Act next','أولويات التدخل'),style:theme.textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w700)),
        Text(tr(c,'${d['alert_count']} alerts across ${d['affected_records']} records. One record may need several actions.','${d['alert_count']} تنبيهًا على ${d['affected_records']} سجل. السجل الواحد قد يحتاج أكثر من إجراء.'),style:theme.textTheme.bodySmall),
        const SizedBox(height:16),
        if(alerts.isNotEmpty||severity!='all'||entity!='all')Wrap(spacing:12,runSpacing:12,children:[
          SizedBox(width:210,child:DropdownButtonFormField<String>(isExpanded:true,initialValue:severity,decoration:InputDecoration(labelText:tr(c,'Priority','الأولوية')),items:[for(final k in ['all','high','warning','review'])DropdownMenuItem(value:k,child:Text(severityLabel(c,k)))],onChanged:busy?null:(v){severity=v!;offset=0;load();})),
          SizedBox(width:210,child:DropdownButtonFormField<String>(isExpanded:true,initialValue:entity,decoration:InputDecoration(labelText:tr(c,'Record type','نوع السجل')),items:[for(final k in ['all','contract','work_order','claim'])DropdownMenuItem(value:k,child:Text(entityLabel(c,k)))],onChanged:busy?null:(v){entity=v!;offset=0;load();})),
        ]),
        const SizedBox(height:12),
        if(alerts.isEmpty)Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(borderRadius:BorderRadius.circular(10),border:Border.all(color:colors.outlineVariant)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Icon(Icons.inbox_outlined,size:30,color:colors.onSurfaceVariant),
          const SizedBox(height:10),
          Text(tr(c,'No matching alerts in the available checks.','لا توجد تنبيهات مطابقة في الفحوص المتاحة.')),
          const SizedBox(height:6),
          Text(tr(c,'Alerts appear when recorded data requires attention.','تظهر التنبيهات عند وجود بيانات مسجلة تحتاج تدخلًا.'),style:theme.textTheme.bodySmall?.copyWith(color:colors.onSurfaceVariant)),
        ])),
        for(final a in alerts)Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Card(elevation:0,margin:EdgeInsets.zero,child:ListTile(
          onTap:busy?null:()=>openAlert(a as Map),
          leading:Icon(a['severity']=='high'?Icons.error_outline:a['severity']=='warning'?Icons.warning_amber_rounded:Icons.fact_check_outlined,color:a['severity']=='high'?colors.error:a['severity']=='warning'?colors.tertiary:colors.primary),
          title:Text(alertLabel(c,a['code'].toString())),
          subtitle:Text(entityLabel(c,a['entity'].toString())+' · '+evidenceText(c,a as Map)),
          trailing:const Icon(Icons.chevron_right),
        ))),
        if(offset>0||offset+alerts.length<(d['filtered_count'] as int))Wrap(spacing:8,children:[
          TextButton(onPressed:busy||offset==0?null:(){offset-=pageSize;load();},child:Text(tr(c,'Previous','السابق'))),
          TextButton(onPressed:busy||offset+alerts.length>=(d['filtered_count'] as int)?null:(){offset+=pageSize;load();},child:Text(tr(c,'Next','التالي'))),
          Text(tr(c,"${offset+1}–${offset+alerts.length} / ${d['filtered_count']}","${offset+1}–${offset+alerts.length} / ${d['filtered_count']}")),
        ]),
        ],
        if(dashboardSection=='workflow')...[
        const SizedBox(height:20),
        Text(tr(c,'Claim workflow','مسار المستخلصات'),style:theme.textTheme.titleLarge),
        SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(tr(c,"${d['claim_count']} noncancelled claims","${d['claim_count']} مستخلصًا غير ملغى"),style:theme.textTheme.titleMedium),
          for(final x in (pipeline['phases'] as List))...[
            Padding(padding:const EdgeInsets.only(top:10,bottom:4),child:Row(children:[Expanded(child:Text(x['name'].toString())),Text(x['count'].toString())])),
            LinearProgressIndicator(value:(d['claim_count'] as int)==0?0:(x['count'] as int)/(d['claim_count'] as int)),
          ],
          Text(tr(c,"Untracked: ${pipeline['untracked']} · Completed workflow: ${pipeline['finished']}","مرحلة غير محددة: ${pipeline['untracked']} · مسار مكتمل: ${pipeline['finished']}")),
          Text(tr(c,'Workflow completion does not indicate payment.','اكتمال المسار لا يعني الصرف.'),style:theme.textTheme.bodySmall),
          TextButton(onPressed:()=>widget.onNavigate(9),child:Text(tr(c,'Open claims','فتح المستخلصات'))),
        ])),
        ],
        if(dashboardSection=='financial')...[
        const SizedBox(height:20),
        Text(tr(c,'Financial position','الموقف المالي'),style:theme.textTheme.titleLarge),
        Text(tr(c,'Separate currencies and tax bases. These are recorded allocations and claims, not cash collections.','نفصل العملات والأساس الضريبي. هذه قيم تخصيص ومستخلصات مسجلة وليست تحصيلات نقدية.'),style:theme.textTheme.bodySmall),
        for(final g in poGroups)Padding(padding:const EdgeInsets.only(top:8),child:SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(tr(c,'Active/suspended contract allocation','تخصيص العقود السارية والمتوقفة'),style:theme.textTheme.titleMedium),
          Text('${g['currency']} · ${_basisLabel(c,g['amount_basis'] as String?)}'),
          Text(tr(c,'Net unallocated contract value','صافي قيمة العقود غير المخصصة')),
          Text(_displayMoney(g['remaining_value']),style:theme.textTheme.headlineMedium,textDirection:TextDirection.ltr),
          Text(tr(c,'Current contract value: ','قيمة العقود الحالية: ')+_displayMoney(g['contract_value'])),
          Text(tr(c,'Issued/completed PO value: ','قيمة التكليفات الصادرة والمكتملة: ')+_displayMoney(g['committed_value'])),
        ]))),
        if(poGroups.isEmpty)Text(tr(c,'No comparable contract allocation values.','لا توجد قيم تخصيص عقود قابلة للمقارنة.')),
        Text(tr(c,"Excluded active/suspended contracts: ${portfolio['po_metrics']?['excluded_contracts']??'—'}","العقود السارية والمتوقفة المستبعدة: ${portfolio['po_metrics']?['excluded_contracts']??'—'}")),
        for(final g in claimGroups)Padding(padding:const EdgeInsets.only(top:8),child:SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(tr(c,'Issued/completed PO claim consumption','استهلاك التكليفات الصادرة والمكتملة'),style:theme.textTheme.titleMedium),
          Text('${g['currency']} · ${_basisLabel(c,g['amount_basis'] as String?)}'),
          Text(tr(c,'Net remaining PO value','صافي قيمة التكليفات المتبقية')),
          Text(_displayMoney(g['remaining_value']),style:theme.textTheme.headlineMedium,textDirection:TextDirection.ltr),
          Text(tr(c,'PO value: ','قيمة التكليفات: ')+_displayMoney(g['order_value'])),
          Text(tr(c,'Issued/approved claims: ','المستخلصات الصادرة والمعتمدة: ')+_displayMoney(g['claim_value'])),
          Text(tr(c,"Comparable work orders: ${g['order_count']}","تكليفات قابلة للمقارنة: ${g['order_count']}")),
        ]))),
        if(claimGroups.isEmpty)Text(tr(c,'No comparable PO claim values.','لا توجد قيم مستخلصات قابلة للمقارنة.')),
        Text(tr(c,"Incomparable work orders excluded: ${d['claim_metrics']['excluded_orders']}","تكليفات مستبعدة لعدم إمكانية المقارنة: ${d['claim_metrics']['excluded_orders']}")),
        ],
          ]));
          final side=Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            surface(c,Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(tr(c,'Attention required','المتابعة المطلوبة'),style:theme.textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w700)),
              const SizedBox(height:8),
              metricCard(c,tr(c,'High priority alerts','تنبيهات عالية الأولوية'),counts['high']??0,Icons.error_outline,high:(counts['high']??0)>0),
              const Divider(height:1),
              metricCard(c,tr(c,'Affected records','سجلات تحتاج تدخل'),d['affected_records'],Icons.fact_check_outlined),
              const Divider(height:1),
              metricCard(c,tr(c,'Overdue claims','مستخلصات متأخرة'),pipeline['overdue'],Icons.schedule,high:(pipeline['overdue']??0)>0),
              const Divider(height:1),
              metricCard(c,tr(c,'Follow-up due','متابعة مستحقة'),pipeline['follow_up_due'],Icons.event_available),
            ])),
            const SizedBox(height:16),
            surface(c,Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Icon(Icons.insights_outlined,size:26,color:colors.primary),
              const SizedBox(height:10),
              Text(tr(c,'Predictive intelligence','استشراف المخاطر'),style:theme.textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w700)),
              const SizedBox(height:8),
              Text(tr(c,'Exhaustion scenarios and current approval bottlenecks.','سيناريوهات الاستنفاد واختناقات الاعتماد الحالية.'),style:theme.textTheme.bodyMedium),
              const SizedBox(height:8),
              Text(tr(c,'Forecasts require three complete months of positive recorded consumption.','التوقعات تتطلب ثلاثة شهور كاملة من الاستهلاك المسجل الموجب.'),style:theme.textTheme.bodySmall?.copyWith(color:colors.onSurfaceVariant)),
              const SizedBox(height:12),
              OutlinedButton.icon(onPressed:busy?null:()async{await showDialog<void>(context:c,builder:(_)=>_PredictiveDialog(api:api,token:token,org:org));if(current)await load();},icon:const Icon(Icons.insights_outlined,size:18),label:Text(tr(c,'Explore risks','تحليل المخاطر المستقبلية'))),
            ])),
            if(!isNew)...[
              const SizedBox(height:12),
              TextButton.icon(onPressed:()=>widget.onNavigate(nextSection),icon:const Icon(Icons.arrow_forward),label:Text(nextLabel)),
            ],
          ]);
          if(constraints.maxWidth>=900&&MediaQuery.textScalerOf(c).scale(14)<=20)return Row(crossAxisAlignment:CrossAxisAlignment.start,children:[Expanded(flex:2,child:main),const SizedBox(width:16),Expanded(child:side)]);
          return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[side,const SizedBox(height:16),main]);
        }),
      ],
    ]);
  }
}


class WorkOrdersPage extends ConsumerWidget {
  const WorkOrdersPage({super.key,required this.onNavigate});
  final ValueChanged<int> onNavigate;
  @override
  Widget build(BuildContext context,WidgetRef ref){
    final session=ref.watch(sessionProvider).session;
    final workspace=ref.watch(selectedWorkspaceProvider);
    if(session==null||workspace==null||workspace.role!='owner'){
      return ListView(padding:const EdgeInsets.all(24),children:[
        SignalPageHeading(path:tr(context,'WORKSPACE / WORK ORDERS','مساحة العمل / أوامر التكليف'),title:tr(context,'Work orders','أوامر التكليف'),subtitle:workspace?.name??''),
        SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(workspace==null?tr(context,'Choose a company first','اختر شركة أولًا'):tr(context,'Available to company owners','متاح لمالك الشركة')),
          if(workspace==null)TextButton(onPressed:()=>onNavigate(3),child:Text(tr(context,'Choose company','اختيار الشركة'))),
        ])),
      ]);
    }
    return _WorkOrdersBody(key:ValueKey((session,workspace.id)),session:session,workspace:workspace,onNavigate:onNavigate);
  }
}

class _WorkOrdersBody extends ConsumerStatefulWidget{
  const _WorkOrdersBody({super.key,required this.session,required this.workspace,required this.onNavigate});
  final Session session;
  final Workspace workspace;
  final ValueChanged<int> onNavigate;
  @override
  ConsumerState<_WorkOrdersBody> createState()=>_WorkOrdersBodyState();
}
class _WorkOrdersBodyState extends ConsumerState<_WorkOrdersBody>{
  final search=TextEditingController();
  List<Map<String,dynamic>> orders=[];
  bool busy=true,failed=false;
  int offset=0;
  String query='';
  ContractsApi get api=>ref.read(contractsApiProvider);
  String get token=>widget.session.token;
  String get org=>widget.workspace.id;
  bool get current=>mounted&&identical(ref.read(sessionProvider).session,widget.session)&&ref.read(selectedWorkspaceProvider)?.id==org;
  @override
  void initState(){super.initState();Future.microtask(load);}
  @override
  void dispose(){search.dispose();super.dispose();}
  void handle(Object e){
    if(!current)return;
    if(e is ContractFailure&&e.status==401){ref.read(sessionProvider.notifier).expire(widget.session);return;}
    setState(()=>failed=true);
  }
  Future<void> load()async{
    if(!current)return;
    setState((){busy=true;failed=false;orders=[];});
    try{
      final rows=await api.list(token,org,'work-orders',query:{'q':query,'offset':'$offset','limit':'50'});
      if(current)setState(()=>orders=rows);
    }catch(e){handle(e);}finally{if(current)setState(()=>busy=false);}
  }
  Future<void> openOrder(Map<String,dynamic> row)async{
    await showDialog<void>(context:context,builder:(_)=>_PoDetail(api:api,token:token,org:org,id:row['id'] as String));
    if(current)await load();
  }
  Future<void> addOrder()async{
    if(busy||!current)return;
    setState(()=>busy=true);
    try{
      final contract=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>_PoContractSearch(api:api,token:token,org:org));
      if(contract==null||!current)return;
      final scopes=<Map<String,dynamic>>[];
      for(var start=0;;start+=100){
        final page=await api.list(token,org,'scopes',query:{'offset':'$start','limit':'100'});
        if(!current)return;
        scopes.addAll(page.where((r)=>r['active']==true));
        if(page.length<100)break;
      }
      final links=await api.list(token,org,'scope-area-links');
      if(!current)return;
      final body=await showDialog<Map<String,Object?>>(context:context,builder:(_)=>_PoForm(api:api,token:token,org:org,contract:contract,scopes:scopes,links:links));
      if(body==null||!current)return;
      final report=await api.request(token,org,'work-orders/preview',body:body,post:true) as Map<String,dynamic>;
      if(!current)return;
      final confirmed=await showDialog<Map<String,Object?>>(context:context,builder:(_)=>_PoReview(body:body,report:report));
      if(confirmed==null||!current)return;
      await api.request(token,org,'work-orders',body:confirmed,post:true);
      if(current){offset=0;query='';search.clear();await load();}
    }catch(e){
      if(current){
        if(e is ContractFailure&&e.status==401){handle(e);}
        else{
          await load();
          if(current)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr(context,'Save not confirmed. Check the refreshed register before retrying; duplicate or review conflict may exist.','لم يتأكد الحفظ. راجع القائمة المحدثة قبل المحاولة؛ قد يوجد تكرار أو تعارض في المراجعة.'))));
        }
      }
    }finally{if(current)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext c){
    final theme=Theme.of(c);
    return ListView(padding:const EdgeInsets.all(20),children:[
      SignalPageHeading(path:tr(c,'WORKSPACE / WORK ORDERS','مساحة العمل / أوامر التكليف'),title:tr(c,'Work orders','أوامر التكليف'),subtitle:widget.workspace.name),
      Wrap(spacing:8,runSpacing:8,children:[
        FilledButton.icon(onPressed:busy?null:addOrder,icon:const Icon(Icons.add),label:Text(tr(c,'New work order','أمر تكليف جديد'))),
        OutlinedButton.icon(onPressed:busy?null:load,icon:const Icon(Icons.refresh),label:Text(tr(c,'Refresh','تحديث'))),
        TextButton(onPressed:()=>widget.onNavigate(7),child:Text(tr(c,'Contracts','العقود'))),
      ]),
      const SizedBox(height:16),
      if(busy)const LinearProgressIndicator(),
      TextField(controller:search,enabled:!busy,onSubmitted:(_){query=search.text.trim();offset=0;load();},decoration:InputDecoration(hintText:tr(c,'Search PO, title or contract','ابحث برقم التكليف أو العنوان أو العقد'),prefixIcon:const Icon(Icons.search),suffixIcon:IconButton(onPressed:busy?null:(){query=search.text.trim();offset=0;load();},icon:const Icon(Icons.arrow_forward)))),
      const SizedBox(height:16),
      if(failed)SignalPanel(child:Text(tr(c,'Unable to load work orders. Refresh to retry.','تعذر تحميل أوامر التكليف. حدّث للمحاولة.'))),
      if(!busy&&!failed&&orders.isEmpty)SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(query.isEmpty?tr(c,'No work orders yet','لا توجد أوامر تكليف بعد'):tr(c,'No matching work orders','لا توجد تكليفات مطابقة'),style:theme.textTheme.titleLarge),
        if(query.isEmpty)Text(tr(c,'Select a contract and review the financial impact before saving.','اختر العقد وراجع التأثير المالي قبل الحفظ.')),
        if(query.isNotEmpty)TextButton(onPressed:(){search.clear();query='';offset=0;load();},child:Text(tr(c,'Clear search','مسح البحث'))),
      ])),
      if(!busy&&!failed)Text(tr(c,"${orders.length} work orders on this page","${orders.length} تكليف في الصفحة الحالية"),style:theme.textTheme.labelMedium),
      const SizedBox(height:8),
      _CommercialCards(children:[
        for(final r in orders) _CommercialCard(
          key:ValueKey(r['id']),
          number:r['number'].toString(),
          title:r['title'].toString(),
          contextLabel:[r['contract_number'],r['scope_ar'],r['area_ar']].where((x)=>x!=null).join(' · '),
          status:_poStatus(c,r['status']),
          tone:r['status']=='cancelled'?SignalTone.error:r['status']=='issued'||r['status']=='completed'?SignalTone.success:SignalTone.neutral,
          valueLabel:tr(c,'Current work-order value','قيمة التكليف الحالية'),
          value:'${_displayMoney(r['current_value'])} ${r['currency']}',
          basis:_basisLabel(c,r['amount_basis'] as String?),
          details:[
            if(r['project']!=null)Text(r['project'].toString(),style:theme.textTheme.bodySmall),
            if(r['end_date']!=null)Text(tr(c,"Ends: ${r['end_date']}","النهاية: ${r['end_date']}"),style:theme.textTheme.bodySmall),
            if(r['scope_assessment']=='outside')Text(tr(c,'Outside scope','خارج النطاق'),style:TextStyle(color:theme.colorScheme.tertiary)),
            if(r['scope_assessment']=='undetermined')Text(tr(c,'Scope needs review','النطاق يحتاج مراجعة'),style:theme.textTheme.bodySmall),
          ],
          onTap:busy?null:()=>openOrder(r),
        ),
      ]),
      if(offset>0||orders.length==50)Wrap(spacing:8,children:[
        TextButton(onPressed:busy||offset==0?null:(){offset-=50;load();},child:Text(tr(c,'Previous','السابق'))),
        TextButton(onPressed:busy||orders.length<50?null:(){offset+=50;load();},child:Text(tr(c,'Next','التالي'))),
      ]),
    ]);
  }
}

String _poStatus(BuildContext c,Object? v)=>tr(c,const {'draft':'Draft','issued':'Issued','completed':'Completed','cancelled':'Cancelled'}[v]??'Unknown',const {'draft':'مسودة','issued':'صادر','completed':'مكتمل','cancelled':'ملغى'}[v]??'غير محدد');

class _PoContractSearch extends StatefulWidget{
  const _PoContractSearch({required this.api,required this.token,required this.org});
  final ContractsApi api;
  final String token,org;
  @override
  State<_PoContractSearch> createState()=>_PoContractSearchState();
}
class _PoContractSearchState extends State<_PoContractSearch>{
  final search=TextEditingController();
  List<Map<String,dynamic>> rows=[];
  bool busy=true,failed=false;
  int offset=0;
  String query='';
  @override
  void initState(){super.initState();load();}
  @override
  void dispose(){search.dispose();super.dispose();}
  Future<void> load()async{
    setState((){busy=true;failed=false;rows=[];});
    try{
      final r=await widget.api.list(widget.token,widget.org,'contracts',query:{'q':query,'offset':'$offset','limit':'50'});
      if(mounted)setState(()=>rows=r);
    }catch(_){if(mounted)setState(()=>failed=true);}finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext c)=>AlertDialog(title:Text(tr(c,'Select parent contract','اختيار العقد التابع له')),content:SizedBox(width:480,height:360,child:Column(children:[
    TextField(controller:search,enabled:!busy,onSubmitted:(_){query=search.text.trim();offset=0;load();},decoration:InputDecoration(hintText:tr(c,'Search number or name','ابحث برقم العقد أو اسمه'),suffixIcon:IconButton(onPressed:busy?null:(){query=search.text.trim();offset=0;load();},icon:const Icon(Icons.search)))),
    if(busy)const LinearProgressIndicator(),
    if(failed)Text(tr(c,'Unable to load contracts','تعذر تحميل العقود')),
    Expanded(child:ListView(children:[for(final r in rows)ListTile(title:Text('${r['contract_number']} · ${r['name']??''}'),subtitle:Text('${r['scope_ar']} · ${_statusLabel(c,r['status'] as String?)}'),onTap:()=>Navigator.pop(c,r)),if(!busy&&!failed&&rows.isEmpty)Text(tr(c,'No contracts found','لا توجد عقود مطابقة'))])),
    Wrap(children:[TextButton(onPressed:busy||offset==0?null:(){offset-=50;load();},child:Text(tr(c,'Previous','السابق'))),TextButton(onPressed:busy||rows.length<50?null:(){offset+=50;load();},child:Text(tr(c,'Next','التالي')))]),
  ])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:Text(tr(c,'Cancel','إلغاء')))]);
}

class _PoForm extends StatefulWidget{
  const _PoForm({required this.api,required this.token,required this.org,required this.contract,required this.scopes,required this.links});
  final ContractsApi api;
  final String token,org;
  final Map<String,dynamic> contract;
  final List<Map<String,dynamic>> scopes,links;
  @override
  State<_PoForm> createState()=>_PoFormState();
}
class _PoFormState extends State<_PoForm>{
  final form=GlobalKey<FormState>();
  final number=TextEditingController(),title=TextEditingController(),project=TextEditingController(),site=TextEditingController(),governorate=TextEditingController(),type=TextEditingController(),original=TextEditingController(),value=TextEditingController(),duration=TextEditingController(),notes=TextEditingController(),evidence=TextEditingController();
  late String scope;
  String? area;
  String status='draft',unit='months',convention='unknown',assessment='undetermined';
  DateTime? issue,start,end;
  Map<String,dynamic>? document,boq;
  @override
  void initState(){super.initState();scope=widget.contract['scope_id'] as String;}
  @override
  void dispose(){for(final c in [number,title,project,site,governorate,type,original,value,duration,notes,evidence]){c.dispose();}super.dispose();}
  String? nullable(TextEditingController c)=>c.text.trim().isEmpty?null:c.text.trim();
  String? requiredText(String? v)=>v==null||v.trim().isEmpty?tr(context,'Required','مطلوب'):null;
  String? amount(String? v)=>RegExp(r'^\d{1,16}(\.\d{1,4})?$').hasMatch(v?.trim()??'')?null:tr(context,'Invalid amount','مبلغ غير صحيح');
  String? date(DateTime? d)=>d?.toIso8601String().split('T').first;
  String label(String id){for(final r in widget.scopes){if(r['id']==id)return tr(context,(r['name_en']??r['name_ar']).toString(),r['name_ar'].toString());}return id==widget.contract['scope_id']?widget.contract['scope_ar'].toString():id;}
  Future<void> chooseScope(bool chooseArea)async{
    final choices=widget.scopes.where((r)=>!chooseArea||r['id']!=scope).toList();
    if(chooseArea)choices.sort((a,b){int rank(Map<String,dynamic> x)=>widget.links.any((l)=>l['scope_id']==scope&&l['area_id']==x['id'])?0:1;return rank(a).compareTo(rank(b));});
    final id=await showDialog<String>(context:context,builder:(_)=>_ScopeSearch(scopes:choices));
    if(mounted&&id!=null)setState((){if(chooseArea){area=id;}else{scope=id;area=null;}assessment='undetermined';evidence.clear();});
  }
  Future<void> pickDate(String field)async{
    final d=await showDatePicker(context:context,initialDate:(field=='issue'?issue:field=='start'?start:end)??DateTime.now(),firstDate:DateTime(1900),lastDate:DateTime(2200));
    if(mounted&&d!=null)setState((){if(field=='issue')issue=d;else if(field=='start')start=d;else end=d;});
  }
  Future<void> pickDoc(bool excel)async{
    final d=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>_DocumentSearch(api:widget.api,token:widget.token,org:widget.org,excelOnly:excel));
    if(mounted&&d!=null)setState((){if(excel)boq=d;else document=d;});
  }
  Widget field(TextEditingController controller,String en,String ar,{int max=240,bool required=false})=>TextFormField(controller:controller,maxLength:max,decoration:InputDecoration(labelText:tr(context,en,ar)),validator:required?requiredText:null);
  void submit(){
    if(!form.currentState!.validate())return;
    if((status=='issued'&&issue==null)||(start!=null&&end!=null&&end!.isBefore(start!))){
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr(context,'Check issue and end dates','راجع تاريخ الإصدار والنهاية'))));return;
    }
    Navigator.pop(context,<String,Object?>{'contract_id':widget.contract['id'],'number':number.text.trim(),'title':title.text.trim(),'scope_id':scope,'area_id':area,
      'project':nullable(project),'site':nullable(site),'governorate':nullable(governorate),'project_type':nullable(type),'original_value':nullable(original),'current_value':value.text.trim(),'status':status,
      'issue_date':date(issue),'start_date':date(start),'end_date':date(end),'duration':int.tryParse(duration.text.trim()),'duration_unit':duration.text.trim().isEmpty?null:unit,'end_convention':convention,
      'scope_assessment':assessment,'scope_evidence':nullable(evidence),'document_id':document?['id'],'boq_document_id':boq?['id'],'notes':nullable(notes)});
  }
  @override
  Widget build(BuildContext c)=>AlertDialog(title:Text(tr(c,'New work order','أمر تكليف جديد')),content:SizedBox(width:540,child:Form(key:form,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(tr(c,'Parent contract','العقد التابع له'),style:Theme.of(c).textTheme.labelMedium),
      Text('${widget.contract['contract_number']} · ${widget.contract['name']??''}',style:Theme.of(c).textTheme.titleMedium),
      Text('${widget.contract['scope_ar']} · ${widget.contract['client_name']??''} · ${widget.contract['currency']}'),
      Text(tr(c,'Current contract value','قيمة العقد الحالية')+': '+_displayMoney(widget.contract['contract_value'])),
    ])),
    const SizedBox(height:12),
    field(number,'PO number','رقم أمر التكليف',max:160,required:true),field(title,'Title','العنوان',required:true),
    OutlinedButton.icon(onPressed:()=>chooseScope(false),icon:const Icon(Icons.map_outlined),label:Text(tr(c,'Execution scope: ${label(scope)}','نطاق التنفيذ: ${label(scope)}'))),
    OutlinedButton.icon(onPressed:()=>chooseScope(true),icon:const Icon(Icons.location_on_outlined),label:Text(area==null?tr(c,'Select area','اختيار المنطقة'):label(area!))),
    if(area!=null)TextButton(onPressed:()=>setState((){area=null;assessment='undetermined';evidence.clear();}),child:Text(tr(c,'Clear area','إزالة المنطقة'))),
    field(governorate,'Governorate','المحافظة',max:120),field(project,'Project','المشروع'),field(site,'Site','الموقع'),
    field(type,'Project type','نوع المشروع',max:120),
    Wrap(spacing:6,runSpacing:4,children:[for(final x in ['إتاحة','إحلال وتجديد','توسعات','مجتمعات عمرانية','مجتمعات مغلقة','تحول رقمي','ربط المحمول','صيانة','حياة كريمة'])ActionChip(label:Text(x),onPressed:()=>type.text=x)]),
    TextFormField(controller:original,keyboardType:const TextInputType.numberWithOptions(decimal:true),validator:(v)=>v==null||v.trim().isEmpty?null:amount(v),decoration:InputDecoration(labelText:tr(c,'Original value (optional)','القيمة الأصلية (اختياري)'))),
    TextFormField(controller:value,keyboardType:const TextInputType.numberWithOptions(decimal:true),validator:amount,decoration:InputDecoration(labelText:tr(c,'Current value','القيمة الحالية'))),
    Text('${widget.contract['currency']} · ${_basisLabel(c,widget.contract['amount_basis'] as String?)}',style:Theme.of(c).textTheme.bodySmall),
    DropdownButtonFormField<String>(initialValue:status,decoration:InputDecoration(labelText:tr(c,'Status','الحالة')),items:[for(final x in ['draft','issued'])DropdownMenuItem(value:x,child:Text(_poStatus(c,x)))],onChanged:(v)=>setState(()=>status=v!)),
    Wrap(spacing:8,children:[OutlinedButton(onPressed:()=>pickDate('issue'),child:Text(date(issue)??tr(c,'Issue date','تاريخ الإصدار'))),OutlinedButton(onPressed:()=>pickDate('start'),child:Text(date(start)??tr(c,'Start','البداية'))),OutlinedButton(onPressed:()=>pickDate('end'),child:Text(date(end)??tr(c,'End','النهاية')))]),
    TextFormField(controller:duration,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:tr(c,'Stated duration','المدة المسجلة')),validator:(v){if(v==null||v.trim().isEmpty)return null;final n=int.tryParse(v.trim());return n!=null&&n>0&&n<=36500?null:tr(c,'Invalid duration','مدة غير صحيحة');}),
    DropdownButtonFormField<String>(initialValue:unit,items:[for(final x in ['days','months','years'])DropdownMenuItem(value:x,child:Text(_unitLabel(c,x)))],onChanged:(v)=>setState(()=>unit=v!)),
    DropdownButtonFormField<String>(initialValue:convention,decoration:InputDecoration(labelText:tr(c,'End-date convention','طريقة حساب النهاية')),items:[DropdownMenuItem(value:'unknown',child:Text(tr(c,'Not specified','غير محددة'))),DropdownMenuItem(value:'anniversary',child:Text(tr(c,'Start plus duration','البداية + المدة'))),DropdownMenuItem(value:'inclusive',child:Text(tr(c,'Last included day','آخر يوم شامل')))],onChanged:(v)=>setState(()=>convention=v!)),
    DropdownButtonFormField<String>(initialValue:assessment,decoration:InputDecoration(labelText:tr(c,'Scope assessment','مراجعة النطاق')),items:[DropdownMenuItem(value:'undetermined',child:Text(tr(c,'Needs review','يحتاج مراجعة'))),DropdownMenuItem(value:'inside',child:Text(tr(c,'Inside scope','داخل النطاق'))),DropdownMenuItem(value:'outside',child:Text(tr(c,'Outside scope','خارج النطاق')))],onChanged:(v)=>setState(()=>assessment=v!)),
    if(assessment!='undetermined')field(evidence,'Evidence / contractual reference','مرجع قرار النطاق',max:4000,required:true),
    OutlinedButton.icon(onPressed:()=>pickDoc(false),icon:const Icon(Icons.attach_file),label:Text(document?['filename']?.toString()??tr(c,'Work-order document','مستند التكليف'))),
    OutlinedButton.icon(onPressed:()=>pickDoc(true),icon:const Icon(Icons.table_chart_outlined),label:Text(boq?['filename']?.toString()??tr(c,'Rate sheet (Excel)','مقايسة Excel'))),
    field(notes,'Notes','الملاحظات',max:4000),
  ])))),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:Text(tr(c,'Cancel','إلغاء'))),FilledButton.icon(onPressed:submit,icon:const Icon(Icons.fact_check_outlined),label:Text(tr(c,'Review before saving','مراجعة قبل الحفظ')))]);
}

String _poAlert(BuildContext c,String code){
  final en={'scope_not_explicit':'Scope not explicitly covered','area_not_linked':'Area link not confirmed','scope_unreviewed':'Scope needs review','outside_scope':'Outside scope: verify allowance','contract_not_active':'Contract not active','document_missing':'Work-order document missing','before_contract_start':'Starts before contract','after_contract_end':'Ends after contract','end_difference':'Calculated end differs','incomparable_amounts':'Amounts cannot be compared','contract_overrun':'Contract budget exceeded','contract_near_limit':'Contract allocation at least 90%','contract_early_warning':'Contract allocation at least 80%'};
  final ar={'scope_not_explicit':'النطاق غير مشمول صراحة في العقد','area_not_linked':'ارتباط المنطقة بالنطاق غير مؤكد','scope_unreviewed':'النطاق يحتاج مراجعة','outside_scope':'خارج النطاق: راجع استحقاق العلاوة','contract_not_active':'العقد ليس ساريًا','document_missing':'مستند التكليف غير مربوط','before_contract_start':'بداية قبل العقد','after_contract_end':'نهاية بعد العقد','end_difference':'اختلاف النهاية المحسوبة','incomparable_amounts':'لا يمكن مقارنة القيم المالية','contract_overrun':'تجاوز قيمة العقد','contract_near_limit':'تخصيص 90% أو أكثر من العقد','contract_early_warning':'تخصيص 80% أو أكثر من العقد'};
  return tr(c,en[code]??'Review required',ar[code]??'يحتاج مراجعة');
}
class _PoReview extends StatefulWidget{
  const _PoReview({required this.body,required this.report});
  final Map<String,Object?> body;
  final Map<String,dynamic> report;
  @override
  State<_PoReview> createState()=>_PoReviewState();
}
class _PoReviewState extends State<_PoReview>{
  final reason=TextEditingController();
  @override
  void dispose(){reason.dispose();super.dispose();}
  @override
  Widget build(BuildContext c){
    final r=widget.report;
    final alerts=(r['alerts'] as List?)??[];
    final requires=r['requires_review']==true&&widget.body['status']=='issued';
    final duplicate=r['duplicate']==true;
    final blocked=r['can_save']!=true;
    final percent=double.tryParse(r['projected_percent']?.toString()??'');
    final theme=Theme.of(c);
    return AlertDialog(title:Text(tr(c,'Commercial review','مراجعة التأثير المالي')),content:SizedBox(width:520,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text(tr(c,'If this order is issued','في حالة إصدار هذا التكليف'),style:theme.textTheme.labelLarge),
      SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(tr(c,'Remaining contract value after issue','المتبقي من العقد بعد الإصدار')),
        Text('${_displayMoney(r['remaining_after'])} ${r['currency']}',style:theme.textTheme.headlineMedium?.copyWith(color:percent!=null&&percent>100?theme.colorScheme.error:theme.colorScheme.primary),textDirection:TextDirection.ltr),
        if(percent!=null)...[const SizedBox(height:8),LinearProgressIndicator(value:(percent/100).clamp(0.0,1.0).toDouble()),Text('${percent.toStringAsFixed(2)}%')],
        const Divider(),
        for(final item in [[tr(c,'Contract value','قيمة العقد'),r['contract_value']],[tr(c,'Issued and completed POs','التكليفات الصادرة والمكتملة'),r['committed_value']],[tr(c,'After issue','القيمة المخصصة بعد الإصدار'),r['projected_value']],[tr(c,'Before issue','المتبقي قبل الإصدار'),r['remaining_before']]])
          Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Row(children:[Expanded(child:Text(item[0].toString())),Text(_displayMoney(item[1]),textDirection:TextDirection.ltr)])),
        Text('${r['currency']} · ${_basisLabel(c,r['amount_basis'] as String?)}'),
        Text(tr(c,'Drafts excluded: ${r['draft_count']}','المسودات المستبعدة: ${r['draft_count']}')),
        if(r['suggested_end']!=null)Text(tr(c,'Calculated end: ${r['suggested_end']}','النهاية المحسوبة: ${r['suggested_end']}')),
      ])),
      if(duplicate)ListTile(leading:Icon(Icons.error_outline,color:theme.colorScheme.error),title:Text(tr(c,'Duplicate PO number in this contract','رقم التكليف مكرر داخل نفس العقد'))),
      if(blocked)Text(tr(c,'Cannot save: parent is cancelled, or direct issue needs a document and a valid nonfuture date.','لا يمكن الحفظ: العقد ملغى أو الإصدار يحتاج مستندًا وتاريخًا غير مستقبلي.'),style:TextStyle(color:theme.colorScheme.error)),
      for(final a in alerts)ListTile(contentPadding:EdgeInsets.zero,leading:Icon(Icons.warning_amber_rounded,color:a['severity']=='high'?theme.colorScheme.error:theme.colorScheme.tertiary),title:Text(_poAlert(c,a['code'].toString()))),
      if(requires)TextField(controller:reason,maxLength:4000,maxLines:3,onChanged:(_)=>setState((){}),decoration:InputDecoration(labelText:tr(c,'Reason for proceeding despite review alerts','سبب التسجيل رغم التنبيهات'))),
      Text(tr(c,'The server rechecks before saving. A recorded reason is not an approval or allowance.','السيرفر يعيد التحقق قبل الحفظ. تسجيل السبب ليس اعتمادًا أو استحقاقًا للعلاوة.'),style:theme.textTheme.bodySmall),
    ]))),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:Text(tr(c,'Cancel','إلغاء'))),FilledButton(onPressed:blocked||duplicate||(requires&&reason.text.trim().isEmpty)?null:()=>Navigator.pop(c,{...widget.body,'review_reason':reason.text.trim().isEmpty?null:reason.text.trim(),'review_token':r['review_token']}),child:Text(tr(c,'Confirm record','تأكيد التسجيل')))]);
  }
}

class _AllocationPanel extends StatelessWidget{
  const _AllocationPanel({required this.metric});
  final Map<String,dynamic> metric;
  @override
  Widget build(BuildContext c){
    final theme=Theme.of(c);
    final percent=double.tryParse(metric['allocated_percent']?.toString()??'');
    final overrun=metric['overrun']==true;
    return SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(tr(c,'Remaining contract value','المتبقي لإصدار التكليفات')),
      Text('${_displayMoney(metric['remaining_value'])} ${metric['currency']??''}',style:theme.textTheme.headlineMedium?.copyWith(color:overrun?theme.colorScheme.error:theme.colorScheme.primary),textDirection:TextDirection.ltr),
      if(percent!=null)...[
        const SizedBox(height:8),
        LinearProgressIndicator(value:(percent/100).clamp(0.0,1.0).toDouble(),color:overrun?theme.colorScheme.error:theme.colorScheme.primary),
        Text('${percent.toStringAsFixed(2)}%'),
      ],
      const Divider(),
      for(final item in [[tr(c,'Issued and completed value','قيمة التكليفات الصادرة والمكتملة'),_displayMoney(metric['committed_value'])],[tr(c,'Included work orders','التكليفات المحتسبة'),metric['included_count']],[tr(c,'Excluded drafts','المسودات المستبعدة'),metric['draft_count']]])
        Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Row(children:[Expanded(child:Text(item[0].toString())),Text(item[1].toString(),textDirection:TextDirection.ltr)])),
      Text(_basisLabel(c,metric['amount_basis'] as String?)),
      if(metric['comparable']!=true)Text(tr(c,'Cannot compare amounts on different or unknown bases.','لا يمكن مقارنة القيم لاختلاف الأساس المالي أو عدم معرفته.')),
      if(overrun)Text(tr(c,'Contract allocation exceeds its current value.','قيمة التكليفات تتجاوز قيمة العقد الحالية.'),style:TextStyle(color:theme.colorScheme.error)),
    ]));
  }
}

class _PoDetail extends StatefulWidget{
  const _PoDetail({required this.api,required this.token,required this.org,required this.id});
  final ContractsApi api;
  final String token,org,id;
  @override
  State<_PoDetail> createState()=>_PoDetailState();
}
class _PoDetailState extends State<_PoDetail>{
  Map<String,dynamic>? data;
  bool busy=true,failed=false;
  String? message;
  @override
  void initState(){super.initState();load();}
  Future<void> load()async{
    if(!mounted)return;
    setState((){busy=true;failed=false;data=null;});
    try{
      final result=await widget.api.request(widget.token,widget.org,'work-orders/${widget.id}') as Map<String,dynamic>;
      if(mounted)setState(()=>data=result);
    }catch(_){if(mounted)setState(()=>failed=true);}finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> modify(bool adjustment)async{
    if(busy||data==null)return;
    final row=data!['order'] as Map;
    final input=await showDialog<Map<String,Object?>>(context:context,builder:(_)=>adjustment
      ?_AdjustmentForm(api:widget.api,token:widget.token,org:widget.org)
      :_PoTransitionForm(api:widget.api,token:widget.token,org:widget.org,status:row['status'].toString()));
    if(input==null||!mounted)return;
    final body=<String,Object?>{...input,'expected_revision':row['revision']};
    final path='work-orders/${widget.id}/${adjustment?'adjustments':'status'}';
    setState((){busy=true;message=null;});
    try{
      final report=await widget.api.request(widget.token,widget.org,'$path/preview',body:body,post:true) as Map<String,dynamic>;
      if(!mounted)return;
      final yes=await showDialog<bool>(context:context,builder:(c)=>_PoChangeReview(report:report));
      if(!mounted||yes!=true)return;
      final result=await widget.api.request(widget.token,widget.org,path,body:{...body,'review_token':report['review_token']},post:true) as Map<String,dynamic>;
      if(mounted)setState(()=>data=result);
    }catch(_){
      if(mounted){
        await load();
        if(mounted)setState(()=>message=tr(context,'Change not confirmed. Review the latest history and retry the review if needed.','لم يتأكد التعديل. راجع أحدث سجل وأعد المراجعة عند الحاجة.'));
      }
    }finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext c){
    final theme=Theme.of(c);
    final row=(data?['order'] as Map?)??{};
    final changes=(data?['adjustments'] as Map?)??{};
    final events=(data?['history'] as List?)??[];
    final status=row['status'];
    return Dialog(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:760,maxHeight:780),child:Column(children:[
      Padding(padding:const EdgeInsets.all(16),child:Row(children:[Expanded(child:Text(tr(c,'Work-order insight','تحليل أمر التكليف'),style:theme.textTheme.titleLarge)),IconButton(onPressed:()=>Navigator.pop(c),icon:const Icon(Icons.close))])),
      if(busy)const LinearProgressIndicator(),
      if(message!=null)Padding(padding:const EdgeInsets.all(12),child:Text(message!,style:TextStyle(color:theme.colorScheme.error))),
      Expanded(child:failed?Center(child:OutlinedButton(onPressed:busy?null:load,child:Text(tr(c,'Retry','إعادة المحاولة')))):data==null?const SizedBox():ListView(padding:const EdgeInsets.all(20),children:[
        Text('${row['number']} · ${row['contract_number']}',style:theme.textTheme.labelMedium),
        Text(row['title'].toString(),style:theme.textTheme.headlineSmall),
        Text(_poStatus(c,status)),
        const SizedBox(height:16),
        SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(tr(c,'Current order value','القيمة الحالية للتكليف')),
          Text('${_displayMoney(row['current_value'])} ${row['currency']}',style:theme.textTheme.headlineMedium?.copyWith(color:theme.colorScheme.primary),textDirection:TextDirection.ltr),
          for(final item in [[tr(c,'Original value','القيمة الأصلية'),row['original_value']],[tr(c,'Recorded increases','الزيادات المسجلة'),changes['increases']],[tr(c,'Recorded decreases','التخفيضات المسجلة'),changes['decreases']],[tr(c,'Unreconciled opening difference','فرق افتتاحي يحتاج مطابقة'),changes['opening_difference']]])
            Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Row(children:[Expanded(child:Text(item[0].toString())),Text(_displayMoney(item[1]),textDirection:TextDirection.ltr)])),
          Text(tr(c,'Adjustments: ${changes['count']}','عدد التعديلات: ${changes['count']}')),
          Wrap(spacing:8,runSpacing:8,children:[
            if(status=='issued')FilledButton.icon(onPressed:busy||row['amount_basis']=='unknown'?null:()=>modify(true),icon:const Icon(Icons.add),label:Text(tr(c,'Record adjustment','تسجيل تعديل معتمد'))),
            if(status=='draft'||status=='issued')OutlinedButton.icon(onPressed:busy?null:()=>modify(false),icon:const Icon(Icons.sync),label:Text(tr(c,'Change status','تغيير الحالة'))),
          ]),
        ])),
        const SizedBox(height:16),
        Text(tr(c,'Live parent-contract allocation','الوضع الحالي للعقد التابع له'),style:theme.textTheme.titleMedium),
        _AllocationPanel(metric:Map<String,dynamic>.from(data!['allocation'] as Map)),
        const SizedBox(height:16),
        Text(tr(c,'Details and evidence','التفاصيل والمستندات'),style:theme.textTheme.titleMedium),
        for(final item in [[tr(c,'Scope','النطاق'),row['scope_ar']],[tr(c,'Area','المنطقة'),row['area_ar']],[tr(c,'Project','المشروع'),row['project']],[tr(c,'Site','الموقع'),row['site']],[tr(c,'Issue date','تاريخ الإصدار'),row['issue_date']],[tr(c,'Start','البداية'),row['start_date']],[tr(c,'End','النهاية'),row['end_date']],[tr(c,'Document','مستند التكليف'),row['document_name']],[tr(c,'BOQ','المقايسة'),row['boq_name']]])
          ListTile(dense:true,contentPadding:EdgeInsets.zero,title:Text(item[0].toString()),subtitle:Text(item[1]?.toString()??'—')),
        if(row['boq_document_id']!=null)TextButton.icon(onPressed:busy?null:()=>showDialog<void>(context:c,builder:(_)=>_BoqPreview(api:widget.api,token:widget.token,org:widget.org,kind:'work-order',id:widget.id)),icon:const Icon(Icons.table_chart_outlined),label:Text(tr(c,'Preview rate-sheet items','معاينة بنود المقايسة'))),
        TextButton.icon(onPressed:busy?null:()=>showDialog<void>(context:c,builder:(_)=>_ApprovedBoqList(api:widget.api,token:widget.token,org:widget.org,kind:'work-order',id:widget.id)),icon:const Icon(Icons.fact_check_outlined),label:Text(tr(c,'Reviewed items','البنود المراجعة'))),
        TextButton.icon(onPressed:busy?null:()=>showDialog<void>(context:c,builder:(_)=>_AllowanceRulesDialog(api:widget.api,token:widget.token,org:widget.org,kind:'work-order',id:widget.id)),icon:const Icon(Icons.percent),label:Text(tr(c,'Allowance rules','قواعد العلاوات'))),
        TextButton.icon(onPressed:busy?null:()=>showDialog<void>(context:c,builder:(_)=>_QuantityWorkspace(api:widget.api,token:widget.token,org:widget.org,id:widget.id,isClaim:false)),icon:const Icon(Icons.analytics_outlined),label:Text(tr(c,'Live quantity analysis','تحليل الكميات والتجاوزات'))),
        const Divider(),
        Text(tr(c,'Change history','سجل التعديلات والحالة'),style:theme.textTheme.titleMedium),
        if(events.isEmpty)Text(tr(c,'No changes recorded','لا توجد تعديلات مسجلة')),
        for(final e in events)ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.history),title:Text(e['kind']=='status'?tr(c,'Status: ${_poStatus(c,e['after']['status'])}','الحالة: ${_poStatus(c,e['after']['status'])}'):'${e['kind']=='increase'?'+':'−'} ${_displayMoney(e['amount'])}'),subtitle:Text([e['reference'],e['effective_date'],e['reason'],e['document_name']].where((v)=>v!=null).join(' · '))),
        if(data!['claim_metrics'] is Map)...[
          Text(tr(c,'Claims against this order','المستخلصات على أمر التكليف'),style:theme.textTheme.titleMedium),
          _ClaimBalancePanel(metric:Map<String,dynamic>.from(data!['claim_metrics'] as Map)),
          TextButton.icon(onPressed:busy?null:()async{
            await showDialog<void>(context:c,builder:(_)=>Dialog(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:760,maxHeight:740),child:_ClaimsRegister(api:widget.api,token:widget.token,org:widget.org,order:Map<String,dynamic>.from(row),onClose:()=>Navigator.of(c,rootNavigator:true).pop()))));
            if(mounted)await load();
          },icon:const Icon(Icons.receipt_long_outlined),label:Text(tr(c,'Open linked claims','عرض المستخلصات المرتبطة'))),
        ],
        Text(tr(c,'As of ${data!['as_of']}','بتاريخ ${data!['as_of']}'),style:theme.textTheme.labelSmall),
      ])),
    ])));
  }
}

class _PoTransitionForm extends StatefulWidget{
  const _PoTransitionForm({required this.api,required this.token,required this.org,required this.status});
  final ContractsApi api;
  final String token,org,status;
  @override
  State<_PoTransitionForm> createState()=>_PoTransitionFormState();
}
class _PoTransitionFormState extends State<_PoTransitionForm>{
  late String target;
  DateTime? effective;
  final reason=TextEditingController();
  Map<String,dynamic>? doc;
  @override
  void initState(){super.initState();target=widget.status=='draft'?'issued':'completed';}
  @override
  void dispose(){reason.dispose();super.dispose();}
  @override
  Widget build(BuildContext c)=>AlertDialog(title:Text(tr(c,'Change order status','تغيير حالة التكليف')),
    content:SizedBox(width:440,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,children:[
      DropdownButtonFormField<String>(initialValue:target,items:[for(final x in widget.status=='draft'?['issued','cancelled']:['completed'])DropdownMenuItem(value:x,child:Text(_poStatus(c,x)))],onChanged:(v)=>setState(()=>target=v!)),
      Text(tr(c,'Completing an order retains its allocated contract value. Issued cancellation is disabled until claim reconciliation is available.','إكمال التكليف لا يلغي قيمته المخصصة من العقد. إلغاء التكليف الصادر مؤجل لحين ربط المستخلصات.')),
      OutlinedButton(onPressed:()async{final d=await showDatePicker(context:c,initialDate:effective??DateTime.now(),firstDate:DateTime(1900),lastDate:DateTime.now());if(mounted&&d!=null)setState(()=>effective=d);},child:Text(effective?.toIso8601String().split('T').first??tr(c,'Effective date','تاريخ السريان'))),
      TextField(controller:reason,maxLength:4000,maxLines:3,onChanged:(_)=>setState((){}),decoration:InputDecoration(labelText:tr(c,'Reason / approved reference','السبب / المرجع المعتمد'))),
      OutlinedButton.icon(onPressed:()async{final d=await showDialog<Map<String,dynamic>>(context:c,builder:(_)=>_DocumentSearch(api:widget.api,token:widget.token,org:widget.org));if(mounted&&d!=null)setState(()=>doc=d);},icon:const Icon(Icons.attach_file),label:Text(doc?['filename']?.toString()??tr(c,'Supporting document','المستند المؤيد'))),
    ]))),
    actions:[TextButton(onPressed:()=>Navigator.pop(c),child:Text(tr(c,'Cancel','إلغاء'))),FilledButton(onPressed:effective==null||reason.text.trim().isEmpty||(target=='issued'&&doc==null)?null:()=>Navigator.pop(c,{'target':target,'effective_date':effective!.toIso8601String().split('T').first,'reason':reason.text.trim(),'document_id':doc?['id']}),child:Text(tr(c,'Review','مراجعة')))]);
}

class _PoChangeReview extends StatelessWidget{
  const _PoChangeReview({required this.report});
  final Map<String,dynamic> report;
  @override
  Widget build(BuildContext c){
    final before=report['before'] as Map, after=report['after'] as Map;
    final issue=report['issue_review'] as Map?;
    return AlertDialog(title:Text(tr(c,'Review the change','راجع أثر التعديل')),content:SizedBox(width:500,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,children:[
      Text(tr(c,'Order value before / after','قيمة التكليف قبل / بعد')),
      Text('${_displayMoney(report['order_value_before'])} → ${_displayMoney(report['order_value_after'])}',textDirection:TextDirection.ltr,style:Theme.of(c).textTheme.titleLarge),
      Text(tr(c,'Contract balance before','متبقي العقد قبل التعديل')+': '+_displayMoney(before['remaining_value'])),
      _AllocationPanel(metric:Map<String,dynamic>.from(after)),
      if(issue!=null)for(final a in (issue['alerts'] as List))ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.warning_amber),title:Text(_poAlert(c,a['code'].toString()))),
      Text(tr(c,'Confirm the recorded change only if supported by the actual agreement. The server rejects stale reviews.','أكد التعديل فقط إذا كان مؤيدًا بالمستند الفعلي. السيرفر يرفض المراجعة التي تغيرت بياناتها.')),
    ]))),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:Text(tr(c,'Cancel','إلغاء'))),FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(tr(c,'Confirm','تأكيد')))]);
  }
}

class _ContractOrders extends StatefulWidget{
  const _ContractOrders({required this.api,required this.token,required this.org,required this.contractId});
  final ContractsApi api;
  final String token,org,contractId;
  @override
  State<_ContractOrders> createState()=>_ContractOrdersState();
}
class _ContractOrdersState extends State<_ContractOrders>{
  List<Map<String,dynamic>> rows=[];
  int offset=0;
  bool busy=true,failed=false;
  @override
  void initState(){super.initState();load();}
  Future<void> load()async{
    setState((){busy=true;failed=false;rows=[];});
    try{final result=await widget.api.list(widget.token,widget.org,'work-orders',query:{'contract_id':widget.contractId,'offset':'$offset','limit':'50'});if(mounted)setState(()=>rows=result);}
    catch(_){if(mounted)setState(()=>failed=true);}finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext c)=>AlertDialog(title:Text(tr(c,'Linked work orders','أوامر التكليف المرتبطة')),content:SizedBox(width:500,height:380,child:Column(children:[
    if(busy)const LinearProgressIndicator(),
    if(failed)TextButton(onPressed:load,child:Text(tr(c,'Retry','إعادة المحاولة'))),
    Expanded(child:ListView(children:[if(!busy&&!failed&&rows.isEmpty)Text(tr(c,'No linked orders','لا توجد تكليفات مرتبطة')),for(final r in rows)ListTile(title:Text('${r['number']} · ${r['title']}'),subtitle:Text('${_displayMoney(r['current_value'])} ${r['currency']} · ${_poStatus(c,r['status'])}'),onTap:()async{await showDialog<void>(context:c,builder:(_)=>_PoDetail(api:widget.api,token:widget.token,org:widget.org,id:r['id'] as String));if(mounted)await load();})])),
    Wrap(children:[TextButton(onPressed:busy||offset==0?null:(){offset-=50;load();},child:Text(tr(c,'Previous','السابق'))),TextButton(onPressed:busy||rows.length<50?null:(){offset+=50;load();},child:Text(tr(c,'Next','التالي')))]),
  ])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:Text(tr(c,'Close','إغلاق')))]);
}


class ClaimsPage extends ConsumerWidget{
  const ClaimsPage({super.key,required this.onNavigate});
  final ValueChanged<int> onNavigate;
  @override
  Widget build(BuildContext c,WidgetRef ref){
    final session=ref.watch(sessionProvider).session;
    final workspace=ref.watch(selectedWorkspaceProvider);
    if(session==null||workspace==null||workspace.role!='owner')return ListView(padding:const EdgeInsets.all(24),children:[
      SignalPageHeading(path:tr(c,'WORKSPACE / CLAIMS','مساحة العمل / المستخلصات'),title:tr(c,'Claims','المستخلصات'),subtitle:workspace?.name??''),
      SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(workspace==null?tr(c,'Choose a company first','اختر شركة أولًا'):tr(c,'Available to company owners','متاح لمالك الشركة')),
        if(workspace==null)TextButton(onPressed:()=>onNavigate(3),child:Text(tr(c,'Choose company','اختيار الشركة'))),
      ])),
    ]);
    return _ClaimsRegister(key:ValueKey((session,workspace.id)),api:ref.watch(contractsApiProvider),token:session.token,org:workspace.id);
  }
}

String _claimStatus(BuildContext c,Object? status)=>tr(c,const {'draft':'Draft','issued':'Issued','approved':'Approved','cancelled':'Cancelled'}[status]??'Unknown',const {'draft':'مسودة','issued':'صادر','approved':'معتمد','cancelled':'ملغى'}[status]??'غير محدد');
String _claimAlert(BuildContext c,String code){
  const en={'po_not_issued':'Parent order not issued','future_claim_date':'Future claim date','claim_document_missing':'Claim document missing','tax_split_missing':'Tax split missing','period_before_po':'Work period starts before order','period_after_po':'Work period ends after order','claim_incomparable':'Amounts cannot be compared','claim_overrun':'Work-order value exceeded','claim_near_limit':'At least 90% of order value','claim_early_warning':'At least 80% of order value','claim_identity_incomplete':'Claim number, date or value not yet recorded'};
  const ar={'po_not_issued':'أمر التكليف غير صادر','future_claim_date':'تاريخ المستخلص في المستقبل','claim_document_missing':'مستند المستخلص غير مربوط','tax_split_missing':'تفصيل الضريبة غير مسجل','period_before_po':'فترة الأعمال تبدأ قبل التكليف','period_after_po':'فترة الأعمال تنتهي بعد التكليف','claim_incomparable':'لا يمكن مقارنة القيم المالية','claim_overrun':'تجاوز قيمة أمر التكليف','claim_near_limit':'استهلاك 90% أو أكثر من قيمة التكليف','claim_early_warning':'استهلاك 80% أو أكثر من قيمة التكليف','claim_identity_incomplete':'الرقم أو التاريخ أو القيمة لم تُحدد بعد'};
  return tr(c,en[code]??'Review required',ar[code]??'يحتاج مراجعة');
}

class _ClaimBalancePanel extends StatelessWidget{
  const _ClaimBalancePanel({required this.metric});
  final Map<String,dynamic> metric;
  @override
  Widget build(BuildContext c){
    final theme=Theme.of(c);
    final percent=double.tryParse(metric['percent']?.toString()??'');
    final over=metric['overrun']==true;
    return SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(tr(c,'Remaining order value','متبقي قيمة أمر التكليف')),
      Text('${_displayMoney(metric['remaining_value'])} ${metric['currency']}',textDirection:TextDirection.ltr,style:theme.textTheme.headlineMedium?.copyWith(color:over?theme.colorScheme.error:theme.colorScheme.primary)),
      if(percent!=null)...[const SizedBox(height:8),LinearProgressIndicator(value:(percent/100).clamp(0.0,1.0).toDouble(),color:over?theme.colorScheme.error:theme.colorScheme.primary),Text('${percent.toStringAsFixed(2)}%')],
      const Divider(),
      for(final x in [[tr(c,'Current PO value','قيمة أمر التكليف الحالية'),metric['order_value']],[tr(c,'Issued and approved claims','قيمة المستخلصات الصادرة والمعتمدة'),metric['effective_value']]])
        Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Row(children:[Expanded(child:Text(x[0].toString())),Text(_displayMoney(x[1]),textDirection:TextDirection.ltr)])),
      Text('${_basisLabel(c,metric['amount_basis'] as String?)} · ${tr(c,'Drafts excluded','المسودات مستبعدة')}: ${metric['draft_count']}'),
      if(metric['comparable']!=true)Text(tr(c,'The amount basis or tax split is missing or incompatible.','الأساس المالي أو تفاصيل الضريبة غير متاحة أو غير متوافقة.')),
      if(over)Text(tr(c,'Recorded claims exceed the order value.','المستخلصات تتجاوز قيمة أمر التكليف.'),style:TextStyle(color:theme.colorScheme.error)),
    ]));
  }
}

class _ClaimsRegister extends StatefulWidget{
  const _ClaimsRegister({super.key,required this.api,required this.token,required this.org,this.order,this.onClose});
  final ContractsApi api;
  final String token,org;
  final Map<String,dynamic>? order;
  final VoidCallback? onClose;
  @override
  State<_ClaimsRegister> createState()=>_ClaimsRegisterState();
}
class _ClaimsRegisterState extends State<_ClaimsRegister>{
  final search=TextEditingController();
  List<Map<String,dynamic>> rows=[];
  Map<String,dynamic>? pipeline;
  int offset=0;
  String query='';
  bool busy=true,failed=false;
  @override
  void initState(){super.initState();load();}
  @override
  void dispose(){search.dispose();super.dispose();}
  Future<void> load()async{
    if(!mounted)return;
    setState((){busy=true;failed=false;rows=[];pipeline=null;});
    try{
      final result=await widget.api.list(widget.token,widget.org,'claims',query:{'q':query,'offset':'$offset','limit':'50',if(widget.order!=null)'work_order_id':widget.order!['id'].toString()});
      final summary=await widget.api.request(widget.token,widget.org,'claim-pipeline',query:{if(widget.order!=null)'work_order_id':widget.order!['id'].toString()}) as Map<String,dynamic>;
      if(mounted)setState((){rows=result;pipeline=summary;});
    }catch(_){if(mounted)setState(()=>failed=true);}finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> add()async{
    if(busy)return;
    final order=widget.order??await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>_ClaimPoPicker(api:widget.api,token:widget.token,org:widget.org));
    if(order==null||!mounted)return;
    final saved=await showDialog<bool>(context:context,barrierDismissible:false,builder:(_)=>_ClaimEditor(api:widget.api,token:widget.token,org:widget.org,order:order));
    if(mounted&&saved==true){offset=0;query='';search.clear();await load();}
  }
  @override
  Widget build(BuildContext c){
    final theme=Theme.of(c);
    return ListView(padding:const EdgeInsets.all(20),children:[
      Row(children:[Expanded(child:SignalPageHeading(path:tr(c,'WORKSPACE / CLAIMS','مساحة العمل / المستخلصات'),title:tr(c,'Claims','المستخلصات'),subtitle:widget.order?['number']?.toString()??tr(c,'Internal / sub-invoices','الفواتير الداخلية والفرعية'))),if(widget.onClose!=null)IconButton(onPressed:widget.onClose,icon:const Icon(Icons.close))]),
      Wrap(spacing:8,runSpacing:8,children:[FilledButton.icon(onPressed:busy?null:add,icon:const Icon(Icons.add),label:Text(tr(c,'New claim','مستخلص جديد'))),OutlinedButton.icon(onPressed:busy?null:load,icon:const Icon(Icons.refresh),label:Text(tr(c,'Refresh','تحديث'))),OutlinedButton.icon(onPressed:busy?null:()=>showDialog<void>(context:c,builder:(_)=>_ClaimWorkflowReference(api:widget.api,token:widget.token,org:widget.org)),icon:const Icon(Icons.account_tree_outlined),label:Text(tr(c,'Approval workflow','دورة الاعتماد')))]),
      const SizedBox(height:16),
      if(pipeline!=null)...[
        Wrap(spacing:8,runSpacing:8,children:[
          _RegisterMetric(label:tr(c,'Overdue','مستخلصات متأخرة'),value:pipeline!['overdue'].toString(),icon:Icons.schedule),
          _RegisterMetric(label:tr(c,'Follow-up due','متابعة مستحقة'),value:pipeline!['follow_up_due'].toString(),icon:Icons.event_available),
          _RegisterMetric(label:tr(c,'Untracked','مرحلة غير محددة'),value:pipeline!['untracked'].toString(),icon:Icons.fact_check_outlined),
        ]),
        const SizedBox(height:8),
        SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(tr(c,'Workflow distribution','توزيع مراحل المستخلصات'),style:theme.textTheme.titleMedium),
          const SizedBox(height:8),
          Wrap(spacing:8,runSpacing:8,children:[for(final phase in pipeline!['phases'] as List)Chip(label:Text('${phase['name']} · ${phase['count']}'))]),
          Text(tr(c,'All claims in this register, independent of search. Workflow completion is not payment.','كل مستخلصات هذا السجل دون فلتر البحث. اكتمال المسار لا يعني الصرف.'),style:theme.textTheme.bodySmall),
        ])),
        const SizedBox(height:12),
      ],
      TextField(controller:search,enabled:!busy,onSubmitted:(_){query=search.text.trim();offset=0;load();},decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:tr(c,'Claim, PO or contract number','رقم المستخلص أو التكليف أو العقد'),suffixIcon:IconButton(onPressed:busy?null:(){query=search.text.trim();offset=0;load();},icon:const Icon(Icons.arrow_forward)))),
      if(busy)const LinearProgressIndicator(),
      if(failed)Text(tr(c,'Unable to load claims. Refresh to retry.','تعذر تحميل المستخلصات. حدّث للمحاولة.')),
      if(!busy&&!failed&&rows.isEmpty)SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(query.isEmpty?tr(c,'No claims yet. Select the work order to begin.','لا توجد مستخلصات بعد. اختر أمر التكليف للبدء.'):tr(c,'No matching claims','لا توجد مستخلصات مطابقة')),
        if(query.isNotEmpty)TextButton(onPressed:(){search.clear();query='';offset=0;load();},child:Text(tr(c,'Clear search','مسح البحث'))),
      ])),
      const SizedBox(height:12),
      if(!busy&&!failed)Text(tr(c,"${rows.length} claims on this page","${rows.length} مستخلص في الصفحة الحالية"),style:theme.textTheme.labelMedium),
      const SizedBox(height:8),
      _CommercialCards(children:[
        for(final r in rows)_CommercialCard(
          key:ValueKey(r['id']),
          number:r['number']?.toString()??tr(c,'Number pending','رقم غير محدد'),
          title:tr(c,"Work order ${r['po_number']}","أمر تكليف ${r['po_number']}"),
          contextLabel:[r['contract_number'],r['claim_date'],r['claim_type']].where((x)=>x!=null).join(' · '),
          status:_claimStatus(c,r['status']),
          tone:r['status']=='cancelled'?SignalTone.error:r['status']=='approved'?SignalTone.success:SignalTone.neutral,
          valueLabel:tr(c,'Claim value including tax','قيمة المستخلص شاملة الضريبة'),
          value:'${_displayMoney(r['gross_value'])} ${r['currency']}',
          basis:tr(c,"Before tax: ${_displayMoney(r['net_value'])}","قبل الضريبة: ${_displayMoney(r['net_value'])}"),
          details:[
            SignalStatus(label:r['tracking']?['stage']?['name_ar']?.toString()??tr(c,'Stage not set','مرحلة غير محددة'),tone:SignalTone.info),
            if(r['tracking']?['overdue']==true)SignalStatus(label:tr(c,"Overdue: ${r['tracking']['delay_days']} days","متأخر: ${r['tracking']['delay_days']} يوم"),tone:SignalTone.error),
            if(r['tracking']?['follow_up_due']==true)SignalStatus(label:tr(c,'Follow-up due','متابعة مستحقة'),tone:SignalTone.warning),
            if(r['tracking']?['completed']==true)Text(tr(c,'Workflow completed','المسار مكتمل'),style:theme.textTheme.bodySmall),
            if(r['document_id']==null)Text(tr(c,'Document not linked','المستند غير مربوط'),style:theme.textTheme.bodySmall),
            Text([r['project'],r['scope_ar'],r['area_ar']].where((x)=>x!=null).join(' · '),style:theme.textTheme.bodySmall),
          ],
          onTap:busy?null:()async{await showDialog<void>(context:c,builder:(_)=>_ClaimTrackingDetail(api:widget.api,token:widget.token,org:widget.org,id:r['id'] as String));if(mounted)await load();},
        ),
      ]),
      if(offset>0||rows.length==50)Wrap(children:[TextButton(onPressed:busy||offset==0?null:(){offset-=50;load();},child:Text(tr(c,'Previous','السابق'))),TextButton(onPressed:busy||rows.length<50?null:(){offset+=50;load();},child:Text(tr(c,'Next','التالي')))]),
    ]);
  }
}

class _ClaimPoPicker extends StatefulWidget{
  const _ClaimPoPicker({required this.api,required this.token,required this.org});
  final ContractsApi api;
  final String token,org;
  @override
  State<_ClaimPoPicker> createState()=>_ClaimPoPickerState();
}
class _ClaimPoPickerState extends State<_ClaimPoPicker>{
  final search=TextEditingController();
  List<Map<String,dynamic>> rows=[];
  bool busy=true,failed=false;
  int offset=0;
  String query='';
  @override
  void initState(){super.initState();load();}
  @override
  void dispose(){search.dispose();super.dispose();}
  Future<void> load()async{
    setState((){busy=true;failed=false;rows=[];});
    try{final result=await widget.api.list(widget.token,widget.org,'work-orders',query:{'q':query,'offset':'$offset','limit':'50'});if(mounted)setState(()=>rows=result);}
    catch(_){if(mounted)setState(()=>failed=true);}finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext c)=>AlertDialog(title:Text(tr(c,'Select work order','اختيار أمر التكليف')),content:SizedBox(width:480,height:360,child:Column(children:[
    TextField(controller:search,enabled:!busy,onSubmitted:(_){query=search.text.trim();offset=0;load();},decoration:InputDecoration(hintText:tr(c,'PO, title or contract','التكليف أو العنوان أو العقد'),suffixIcon:IconButton(onPressed:busy?null:(){query=search.text.trim();offset=0;load();},icon:const Icon(Icons.search)))),
    if(busy)const LinearProgressIndicator(),
    if(failed)TextButton(onPressed:load,child:Text(tr(c,'Retry','إعادة المحاولة'))),
    Expanded(child:ListView(children:[for(final r in rows)ListTile(enabled:r['status']!='cancelled',title:Text('${r['number']} · ${r['title']}'),subtitle:Text('${r['contract_number']} · ${r['scope_ar']} · ${_poStatus(c,r['status'])}'),onTap:r['status']=='cancelled'?null:()=>Navigator.pop(c,r))])),
    Wrap(children:[TextButton(onPressed:busy||offset==0?null:(){offset-=50;load();},child:Text(tr(c,'Previous','السابق'))),TextButton(onPressed:busy||rows.length<50?null:(){offset+=50;load();},child:Text(tr(c,'Next','التالي')))]),
  ])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:Text(tr(c,'Cancel','إلغاء')))]);
}

class _ClaimEditor extends StatefulWidget{
  const _ClaimEditor({required this.api,required this.token,required this.org,required this.order,this.existing});
  final Map<String,dynamic>? existing;
  final ContractsApi api;
  final String token,org;
  final Map<String,dynamic> order;
  @override
  State<_ClaimEditor> createState()=>_ClaimEditorState();
}
class _ClaimEditorState extends State<_ClaimEditor>{
  final form=GlobalKey<FormState>();
  final number=TextEditingController(),net=TextEditingController(),tax=TextEditingController(),gross=TextEditingController(),notes=TextEditingController(),reason=TextEditingController(),claimType=TextEditingController();
  List<Map<String,dynamic>> types=[];
  @override
  void initState(){super.initState();final r=widget.existing;if(r!=null){number.text=r['number']?.toString()??'';claimType.text=r['claim_type']?.toString()??'';gross.text=r['gross_value']?.toString()??'';net.text=r['net_value']?.toString()??'';tax.text=r['tax_value']?.toString()??'';split=r['net_value']!=null;claimDate=DateTime.tryParse(r['claim_date']?.toString()??'');start=DateTime.tryParse(r['period_start']?.toString()??'');end=DateTime.tryParse(r['period_end']?.toString()??'');notes.text=r['notes']?.toString()??'';if(r['document_id']!=null)document={'id':r['document_id'],'filename':trFallback};}loadTypes();}
  static const trFallback='Linked document / مستند مرتبط';
  final changeReason=TextEditingController();
  String get path=>widget.existing==null?'claims':'claims/${widget.existing!['id']}/draft';
  Future<void> loadTypes()async{
    try{final r=await widget.api.request(widget.token,widget.org,'claim-types') as Map<String,dynamic>;if(mounted)setState(()=>types=(r['types'] as List).cast<Map<String,dynamic>>());}catch(_){/* Custom input remains available. */}
  }
  DateTime? claimDate;
  DateTime? start,end;
  Map<String,dynamic>? document,report;
  Map<String,Object?>? reviewed;
  String status='draft';
  String? error;
  bool busy=false,split=false,uncertain=false;
  @override
  void dispose(){for(final x in [number,net,tax,gross,notes,reason,claimType,changeReason]){x.dispose();}super.dispose();}
  String? date(DateTime? d)=>d?.toIso8601String().split('T').first;
  String? amount(String? v)=>RegExp(r'^\d{1,16}(\.\d{1,4})?$').hasMatch(v?.trim()??'')?null:tr(context,'Invalid amount','مبلغ غير صحيح');
  Future<void> pickDate(String key)async{
    final d=await showDatePicker(context:context,initialDate:(key=='claim'?claimDate:key=='start'?start:end)??DateTime.now(),firstDate:DateTime(1900),lastDate:DateTime(2200));
    if(mounted&&d!=null)setState((){if(key=='claim'){claimDate=d;}else if(key=='start'){start=d;}else{end=d;}});
  }
  Future<void> preview()async{
    if(!form.currentState!.validate())return;
    final body=<String,Object?>{'work_order_id':widget.order['id'],'number':number.text.trim().isEmpty?null:number.text.trim(),'claim_type':claimType.text.trim().isEmpty?null:claimType.text.trim(),'claim_date':date(claimDate),'period_start':date(start),'period_end':date(end),'net_value':split?net.text.trim():null,'tax_value':split?tax.text.trim():null,'gross_value':gross.text.trim().isEmpty?null:gross.text.trim(),'status':status,'document_id':document?['id'],'notes':notes.text.trim().isEmpty?null:notes.text.trim(),if(widget.existing!=null)'expected_revision':widget.existing!['revision'],if(widget.existing!=null)'reason':changeReason.text.trim()};
    setState((){busy=true;error=null;});
    try{
      final r=await widget.api.request(widget.token,widget.org,'$path/preview',body:body,post:true) as Map<String,dynamic>;
      if(mounted)setState((){reviewed=body;report=r;});
    }catch(e){if(mounted)setState(()=>error=e is ContractFailure&&e.status==422?tr(context,'Check amounts: before-tax value plus tax must equal total, and work-period dates must be valid.','راجع القيم: قبل الضريبة + الضريبة = الإجمالي، وتحقق من تواريخ الفترة.'):tr(context,'Could not review. Check the record and connection.','تعذرت المراجعة. تحقق من البيانات والاتصال.'));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> save()async{
    if(busy||report==null||reviewed==null)return;
    setState((){busy=true;error=null;});
    try{
      await widget.api.request(widget.token,widget.org,path,body:{...reviewed!,'review_token':report!['review_token'],'review_reason':reason.text.trim().isEmpty?null:reason.text.trim()},post:true);
      if(mounted)Navigator.pop(context,true);
    }catch(e){
      if(mounted)setState((){
        report=null;reviewed=null;
        uncertain=!(e is ContractFailure&&[401,404,409,422].contains(e.status));
        error=uncertain?tr(context,'Save outcome is uncertain. Close and refresh the register before retrying.','نتيجة الحفظ غير مؤكدة. أغلق وحدّث القائمة قبل إعادة المحاولة.'):tr(context,'Save rejected. Review again; data may have changed or the number is duplicated.','رُفض الحفظ. أعد المراجعة؛ قد تكون البيانات تغيرت أو الرقم مكررًا.');
      });
    }finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext c){
    final r=report;
    final requires=r!=null&&r['requires_review']==true&&status=='issued';
    final blocked=r!=null&&(r['can_save']!=true||r['duplicate']==true||(status=='issued'&&r['can_issue']!=true));
    final theme=Theme.of(c);
    return PopScope(canPop:!busy,child:AlertDialog(title:Text(r==null?tr(c,'New claim','مستخلص جديد'):tr(c,'Claim financial review','مراجعة المستخلص ماليًا')),content:SizedBox(width:540,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,children:[
      SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(tr(c,'Parent work order','أمر التكليف التابع له')),
        Text('${widget.order['number']} · ${widget.order['title']}',style:theme.textTheme.titleMedium),
        Text([widget.order['contract_number'],widget.order['client_name'],widget.order['scope_ar'],widget.order['area_ar'],widget.order['project']].where((v)=>v!=null).join(' · ')),
      ])),
      if(busy)const LinearProgressIndicator(),
      if(error!=null)Padding(padding:const EdgeInsets.all(8),child:Text(error!,style:TextStyle(color:theme.colorScheme.error))),
      if(r==null)Form(key:form,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        TextFormField(controller:number,enabled:!busy,maxLength:160,decoration:InputDecoration(labelText:tr(c,'Claim code','رقم المستخلص')),validator:(v)=>status=='issued'&&(v==null||v.trim().isEmpty)?tr(c,'Required for issue','مطلوب عند الإصدار'):null),
        TextFormField(controller:claimType,enabled:!busy,maxLength:120,decoration:InputDecoration(labelText:tr(c,'Claim type (or enter custom)','نوع المستخلص أو نوع مخصص'))),
        if(types.isNotEmpty)Wrap(spacing:6,runSpacing:4,children:[for(final x in types)ActionChip(label:Text(tr(c,x['en'].toString(),x['ar'].toString())+(x['source']=='suggested'?tr(c,' (suggested)',' (مقترح)'):'')),onPressed:busy?null:()=>claimType.text=x['ar'].toString())]),
        DropdownButtonFormField<String>(initialValue:status,items:[for(final x in ['draft','issued'])DropdownMenuItem(value:x,child:Text(_claimStatus(c,x)))],onChanged:busy?null:(v)=>setState(()=>status=v!)),
        Wrap(spacing:8,children:[OutlinedButton(onPressed:busy?null:()=>pickDate('claim'),child:Text(date(claimDate)??tr(c,'Claim date (when known)','تاريخ المستخلص عند توفره'))),OutlinedButton(onPressed:busy?null:()=>pickDate('start'),child:Text(date(start)??tr(c,'Period start','بداية الفترة'))),OutlinedButton(onPressed:busy?null:()=>pickDate('end'),child:Text(date(end)??tr(c,'Period end','نهاية الفترة')))]),
        TextFormField(controller:gross,enabled:!busy,validator:(v)=>status=='draft'&&!split&&(v==null||v.trim().isEmpty)?null:amount(v),keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:tr(c,'Total including tax','المبلغ شامل الضريبة'))),
        SwitchListTile(contentPadding:EdgeInsets.zero,value:split,onChanged:busy?null:(v)=>setState(()=>split=v),title:Text(tr(c,'Tax split available','تفاصيل الضريبة متاحة'))),
        if(split)...[
          TextFormField(controller:net,enabled:!busy,validator:amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:tr(c,'Before tax','قبل الضريبة'))),
          TextFormField(controller:tax,enabled:!busy,validator:amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:tr(c,'Tax amount','قيمة الضريبة'))),
        ],
        OutlinedButton.icon(onPressed:busy?null:()async{final x=await showDialog<Map<String,dynamic>>(context:c,builder:(_)=>_DocumentSearch(api:widget.api,token:widget.token,org:widget.org));if(mounted&&x!=null)setState(()=>document=x);},icon:const Icon(Icons.attach_file),label:Text(document?['filename']?.toString()??tr(c,'Link claim PDF/image/Excel','ربط صورة المستخلص أو PDF أو Excel'))),
        if(document!=null)TextButton(onPressed:busy?null:()=>setState(()=>document=null),child:Text(tr(c,'Remove attachment','إزالة المرفق'))),
        TextField(controller:notes,enabled:!busy,maxLength:4000,maxLines:2,decoration:InputDecoration(labelText:tr(c,'Notes','ملاحظات'))),
        if(widget.existing!=null)TextFormField(controller:changeReason,enabled:!busy,maxLength:4000,validator:(v)=>v==null||v.trim().isEmpty?tr(c,'Required','مطلوب'):null,decoration:InputDecoration(labelText:tr(c,'Reason for change','سبب التعديل'))),
      ]))else...[
        const SizedBox(height:12),
        Text(tr(c,'If this claim is issued','في حالة إصدار هذا المستخلص'),style:theme.textTheme.titleMedium),
        Text(tr(c,'Previous effective claims','المستخلصات السابقة المحتسبة')+': '+_displayMoney(r['before']['effective_value'])),
        _ClaimBalancePanel(metric:Map<String,dynamic>.from(r['after'] as Map)),
        if(r['duplicate']==true)Text(tr(c,'Duplicate claim code within this work order','رقم المستخلص مكرر داخل أمر التكليف'),style:TextStyle(color:theme.colorScheme.error)),
        for(final a in r['alerts'] as List)ListTile(contentPadding:EdgeInsets.zero,leading:Icon(Icons.warning_amber_rounded,color:a['severity']=='high'?theme.colorScheme.error:theme.colorScheme.tertiary),title:Text(_claimAlert(c,a['code'].toString()))),
        if(requires)TextField(controller:reason,enabled:!busy,maxLength:4000,maxLines:3,onChanged:(_)=>setState((){}),decoration:InputDecoration(labelText:tr(c,'Reason for recording despite warnings','سبب التسجيل رغم التنبيهات'))),
        Text(tr(c,'Item overrun and allowance analysis are not yet available. This is a financial-value review only.','تحليل تجاوز البنود والعلاوات غير متاح بعد. هذه مراجعة للقيمة المالية فقط.'),style:theme.textTheme.bodySmall),
      ],
    ]))),actions:[
      TextButton(onPressed:busy?null:()=>Navigator.pop(c,uncertain),child:Text(tr(c,'Close','إغلاق'))),
      if(r!=null)TextButton(onPressed:busy?null:()=>setState((){report=null;reviewed=null;}),child:Text(tr(c,'Edit inputs','تعديل البيانات'))),
      if(!uncertain)FilledButton(onPressed:busy||blocked||(requires&&reason.text.trim().isEmpty)?null:r==null?preview:save,child:Text(r==null?tr(c,'Review','مراجعة'):tr(c,'Confirm record','تأكيد التسجيل'))),
    ]));
  }
}
class _ClaimWorkflowReference extends StatefulWidget {
  const _ClaimWorkflowReference({required this.api,required this.token,required this.org});
  final ContractsApi api;
  final String token,org;
  @override
  State<_ClaimWorkflowReference> createState()=>_ClaimWorkflowReferenceState();
}
class _ClaimWorkflowReferenceState extends State<_ClaimWorkflowReference> {
  Map<String,dynamic>? template;
  bool busy=true,failed=false;
  @override
  void initState(){super.initState();load();}
  Future<void> load()async{
    setState((){busy=true;failed=false;});
    try{
      final data=await widget.api.request(widget.token,widget.org,'claim-workflow') as Map<String,dynamic>;
      if(mounted)setState(()=>template=data);
    }catch(_){if(mounted)setState(()=>failed=true);}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext c)=>AlertDialog(
    title:Text(tr(c,'Approval workflow reference','دورة الاعتماد — المسار المرجعي')),
    content:SizedBox(width:540,height:520,child:ListView(children:[
      Text(tr(c,'Recovered default from Optimum Claims, with owner corrections. Reference only; no approval actions enabled yet.','المسار الافتراضي من النظام القديم بعد تصحيح المالك. للعرض المرجعي فقط؛ إجراءات الاعتماد لم تُفعّل بعد.')),
      if(busy)const LinearProgressIndicator(),
      if(failed)TextButton(onPressed:load,child:Text(tr(c,'Retry','إعادة المحاولة'))),
      if(template!=null)for(final phase in template!['phases'] as List)...[
        const SizedBox(height:12),
        Text(phase.toString(),style:Theme.of(c).textTheme.titleMedium),
        for(final stage in (template!['stages'] as List).where((x)=>x['phase_ar']==phase))
          ListTile(contentPadding:EdgeInsets.zero,leading:CircleAvatar(child:Text(stage['position'].toString())),
            title:Text(tr(c,stage['name_en'].toString(),stage['name_ar'].toString())),
            subtitle:Text([stage['owner_ar'],(stage['required_documents_ar'] as List).join('، ')].join(' · ')),
            trailing:Text(stage['sla_days']==null?tr(c,'Not set','غير محددة'):tr(c,"${stage['sla_days']} days","${stage['sla_days']} أيام"))),
      ],
    ])),
    actions:[TextButton(onPressed:()=>Navigator.pop(c),child:Text(tr(c,'Close','إغلاق')))]);
}


class _ClaimTrackingDetail extends StatefulWidget{
  const _ClaimTrackingDetail({required this.api,required this.token,required this.org,required this.id});
  final ContractsApi api;
  final String token,org,id;
  @override
  State<_ClaimTrackingDetail> createState()=>_ClaimTrackingDetailState();
}
class _ClaimTrackingDetailState extends State<_ClaimTrackingDetail>{
  Map<String,dynamic>? data;
  bool busy=true;
  String? error;
  String get path=>'claims/${widget.id}';
  @override
  void initState(){super.initState();load();}
  Future<void> load()async{
    setState((){busy=true;error=null;data=null;});
    try{final r=await widget.api.request(widget.token,widget.org,path) as Map<String,dynamic>;if(mounted)setState(()=>data=r);}
    catch(_){if(mounted)setState(()=>error=tr(context,'Unable to load','تعذر التحميل'));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> edit()async{
    final saved=await showDialog<bool>(context:context,barrierDismissible:false,builder:(_)=>_ClaimEditor(api:widget.api,token:widget.token,org:widget.org,order:Map<String,dynamic>.from(data!['order'] as Map),existing:Map<String,dynamic>.from(data!['claim'] as Map)));
    if(mounted&&saved==true)await load();
  }
  Future<void> action(String kind)async{
    final row=Map<String,dynamic>.from(data!['claim'] as Map);
    final body=await showDialog<Map<String,Object?>>(context:context,builder:(_)=>_ClaimActionForm(api:widget.api,token:widget.token,org:widget.org,row:row,kind:kind));
    if(body==null||!mounted)return;
    setState((){busy=true;error=null;});
    try{
      final r=await widget.api.request(widget.token,widget.org,'$path/${kind=='tracking'?'tracking':'workflow'}',body:{...body,'expected_revision':row['revision']},post:true) as Map<String,dynamic>;
      if(mounted)setState(()=>data=r);
    }catch(_){if(mounted){await load();if(mounted)setState(()=>error=tr(context,'Change not confirmed. Check required fields, evidence and the latest revision.','لم يتأكد التعديل. راجع البيانات والمستندات المطلوبة وأحدث نسخة.'));}}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext c){
    final row=(data?['claim'] as Map?)??{};
    final track=(data?['tracking'] as Map?)??{};
    final stage=track['stage'] as Map?;
    final neighbors=track['neighbors'] as Map?;
    final order=(data?['order'] as Map?)??{};
    final locked=row['status']=='cancelled'||track['completed']==true;
    final theme=Theme.of(c);
    return Dialog(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:760,maxHeight:780),child:Column(children:[
      Padding(padding:const EdgeInsets.all(16),child:Row(children:[Expanded(child:Text(tr(c,'Claim tracking','متابعة المستخلص'),style:theme.textTheme.titleLarge)),IconButton(onPressed:busy?null:()=>Navigator.pop(c),icon:const Icon(Icons.close))])),
      if(busy)const LinearProgressIndicator(),
      if(error!=null)Padding(padding:const EdgeInsets.all(8),child:Text(error!,style:TextStyle(color:theme.colorScheme.error))),
      Expanded(child:data==null?Center(child:TextButton(onPressed:busy?null:load,child:Text(tr(c,'Retry','إعادة المحاولة')))):ListView(padding:const EdgeInsets.all(20),children:[
        Text(row['number']?.toString()??tr(c,'Number pending','رقم غير محدد'),style:theme.textTheme.headlineSmall),
        Text('${order['number']} · ${order['contract_number']} · ${row['claim_type']??'—'}'),
        Text('${_displayMoney(row['gross_value'])} ${row['currency']}',style:theme.textTheme.headlineMedium,textDirection:TextDirection.ltr),
        Text(tr(c,'Financial status: ','الحالة المالية: ')+_claimStatus(c,row['status'])),
        if(row['status']=='draft')TextButton.icon(onPressed:busy?null:edit,icon:const Icon(Icons.edit_outlined),label:Text(tr(c,'Edit draft / record issue','تعديل المسودة / تسجيل الإصدار'))),
        TextButton.icon(onPressed:busy?null:()async{await showDialog<void>(context:c,builder:(_)=>_QuantityWorkspace(api:widget.api,token:widget.token,org:widget.org,id:widget.id,isClaim:true));if(mounted)await load();},icon:const Icon(Icons.analytics_outlined),label:Text(tr(c,'Review quantities and overrun','مراجعة البنود والكميات والتجاوزات'))),
        TextButton.icon(onPressed:busy?null:()async{await showDialog<void>(context:c,builder:(_)=>_ClaimAllowanceDialog(api:widget.api,token:widget.token,org:widget.org,id:widget.id));if(mounted)await load();},icon:const Icon(Icons.percent),label:Text(tr(c,'Review allowances','مراجعة علاوة خارج النطاق والتضخم'))),
        SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(stage?['phase_ar']?.toString()??tr(c,'Stage not set','مرحلة غير محددة'),style:theme.textTheme.titleLarge),
          if(stage!=null)...[
            Text(stage['name_ar'].toString()),
            const SizedBox(height:8),
            LinearProgressIndicator(value:(stage['position'] as int)/12),
            Text(tr(c,'Stage ${stage['position']} of 12','المرحلة ${stage['position']} من 12')),
            Text(tr(c,'Elapsed: ${track['elapsed_days']} days','المدة المستغرقة: ${track['elapsed_days']} يوم')),
            Text(tr(c,'Target: ','المدة المستهدفة: ')+(stage['sla_days']?.toString()??tr(c,'Not set','غير محددة'))),
            if(track['overdue']==true)Text(tr(c,'Overdue: ${track['delay_days']} days','متأخر: ${track['delay_days']} يوم'),style:TextStyle(color:theme.colorScheme.error)),
            Text(tr(c,'Evidence required: ','المستندات المطلوبة: ')+(stage['required_documents_ar'] as List).join('، ')),
            Text(tr(c,'Required data: ','البيانات المطلوبة: ')+(stage['legacy_required_fields'] as List).map((x)=>const {'contract_number':'رقم العقد','governorate':'المحافظة','village':'منطقة التنفيذ','amount':'القيمة قبل الضريبة','assigned_user_id':'المسؤول','next_follow_up':'موعد المتابعة','required_action':'الإجراء المطلوب','internal_invoice_number':'رقم المستخلص','assignment_order_number':'رقم التكليف'}[x]??x.toString()).join('، ')),
          ],
          if(track['completed']==true)Text(tr(c,'Workflow completed — not payment confirmation','المسار مكتمل — لا يعني تأكيد الصرف')),
          if(!locked)Wrap(spacing:8,runSpacing:6,children:[
            if(stage==null)FilledButton(onPressed:busy?null:()=>action('initialize'),child:Text(tr(c,'Set actual stage','تحديد المرحلة الفعلية'))),
            if(stage!=null)FilledButton(onPressed:busy?null:()=>action(neighbors?['next']==null?'finish':'advance'),child:Text(neighbors?['next']==null?tr(c,'Record completion','تسجيل اكتمال المسار'):tr(c,'Record approval / advance','تسجيل الاعتماد والانتقال'))),
            if(neighbors?['previous']!=null)OutlinedButton(onPressed:busy?null:()=>action('return'),child:Text(tr(c,'Return','إرجاع'))),
            if(stage!=null)OutlinedButton(onPressed:busy?null:()=>action('request_completion'),child:Text(tr(c,'Request completion','طلب استكمال'))),
          ]),
        ])),
        const SizedBox(height:12),
        SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(tr(c,'Follow-up','المتابعة'),style:theme.textTheme.titleLarge),
          for(final x in [[tr(c,'Assignee','المسؤول'),data!['assignee_name']],[tr(c,'Priority','الأولوية'),const {'normal':'عادي','important':'مهم','urgent':'عاجل'}[row['priority']]],[tr(c,'Next follow-up','المتابعة القادمة'),row['next_follow_up']],[tr(c,'Last contact','آخر تواصل'),row['last_contact']],[tr(c,'Required action','الإجراء المطلوب'),row['required_action']],[tr(c,'Blocker','سبب التعطيل'),row['blocker']]])ListTile(dense:true,contentPadding:EdgeInsets.zero,title:Text(x[0].toString()),subtitle:Text(x[1]?.toString()??'—')),
          if(!locked)TextButton(onPressed:busy?null:()=>action('tracking'),child:Text(tr(c,'Update follow-up','تحديث المتابعة'))),
        ])),
        const SizedBox(height:12),
        Text(tr(c,'Recorded history','سجل المتابعة والاعتماد'),style:theme.textTheme.titleLarge),
        for(final e in data!['history'] as List)ListTile(leading:const Icon(Icons.history),title:Text(e['reason'].toString()),subtitle:Text([e['actor_name'],e['created_at'],e['evidence_name'],e['after']?['stage_id']].where((v)=>v!=null).join(' · '))),
      ])),
    ])));
  }
}

class _ClaimActionForm extends StatefulWidget{
  const _ClaimActionForm({required this.api,required this.token,required this.org,required this.row,required this.kind});
  final ContractsApi api;
  final String token,org,kind;
  final Map<String,dynamic> row;
  @override
  State<_ClaimActionForm> createState()=>_ClaimActionFormState();
}
class _ClaimActionFormState extends State<_ClaimActionForm>{
  final reason=TextEditingController(),requiredAction=TextEditingController(),blocker=TextEditingController();
  List<dynamic> stages=[],members=[];
  String? stage,assignee;
  String priority='normal';
  DateTime? follow,contact;
  Map<String,dynamic>? doc;
  bool busy=false,failed=false;
  @override
  void initState(){super.initState();final r=widget.row;priority=r['priority'].toString();assignee=r['assignee_id'] as String?;requiredAction.text=r['required_action']?.toString()??'';blocker.text=r['blocker']?.toString()??'';follow=DateTime.tryParse(r['next_follow_up']?.toString()??'');contact=DateTime.tryParse(r['last_contact']?.toString()??'');load();}
  Future<void> load()async{
    if(widget.kind!='initialize'&&widget.kind!='tracking')return;
    setState(()=>busy=true);
    try{
      if(widget.kind=='initialize'){final r=await widget.api.request(widget.token,widget.org,'claim-workflow') as Map; if(mounted)setState(()=>stages=r['stages'] as List);}
      // Existing member selection uses organization team endpoint; don't guess IDs.
      if(widget.kind=='tracking'){
        final result=<Map<String,dynamic>>[];
        for(var offset=0;;offset+=100){final page=await widget.api.list(widget.token,widget.org,'members',query:{'offset':'$offset','limit':'100'});result.addAll(page);if(page.length<100)break;}
        if(mounted)setState(()=>members=result.where((m)=>m['active']==true).toList());
      }
    }catch(_){if(mounted)setState(()=>failed=true);}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  void dispose(){reason.dispose();requiredAction.dispose();blocker.dispose();super.dispose();}
  String? date(DateTime? d)=>d?.toIso8601String().split('T').first;
  String? txt(TextEditingController x)=>x.text.trim().isEmpty?null:x.text.trim();
  Future<void> pickDate(bool next)async{final d=await showDatePicker(context:context,initialDate:(next?follow:contact)??DateTime.now(),firstDate:DateTime(1900),lastDate:DateTime(2200));if(mounted&&d!=null)setState((){if(next)follow=d;else contact=d;});}
  @override
  Widget build(BuildContext c){
    final tracking=widget.kind=='tracking';
    return AlertDialog(title:Text(tr(c,'Record action','تسجيل إجراء')),content:SizedBox(width:460,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,children:[
      Text(tr(c,'Record actual external approvals only. This does not grant approval authority or mark payment.','سجل الاعتمادات الفعلية فقط. التسجيل لا يمنح صلاحية اعتماد ولا يؤكد الصرف.')),
      if(busy)const LinearProgressIndicator(),
      if(failed)Text(tr(c,'Unable to load choices. Close and retry.','تعذر تحميل الاختيارات. أغلق وأعد المحاولة.')),
      if(widget.kind=='initialize')DropdownButtonFormField<String>(initialValue:stage,items:[for(final s in stages)DropdownMenuItem(value:s['id'].toString(),child:Text(s['name_ar'].toString()))],onChanged:(v)=>setState(()=>stage=v)),
      if(tracking)...[
        DropdownButtonFormField<String>(initialValue:priority,items:[for(final x in ['normal','important','urgent'])DropdownMenuItem(value:x,child:Text(const {'normal':'عادي','important':'مهم','urgent':'عاجل'}[x]!))],onChanged:(v)=>setState(()=>priority=v!)),
        DropdownButtonFormField<String>(key:ValueKey(members.any((m)=>m['id']==assignee)?assignee:null),initialValue:members.any((m)=>m['id']==assignee)?assignee:null,items:[DropdownMenuItem<String>(value:'',child:Text(tr(c,'Unassigned','غير معين'))),for(final m in members)DropdownMenuItem(value:m['id'].toString(),child:Text(m['display_name'].toString()))],onChanged:(v)=>setState(()=>assignee=v==''?null:v)),
        OutlinedButton(onPressed:()=>pickDate(true),child:Text(date(follow)??tr(c,'Next follow-up','المتابعة القادمة'))),
        OutlinedButton(onPressed:()=>pickDate(false),child:Text(date(contact)??tr(c,'Last contact','آخر تواصل'))),
        TextField(controller:requiredAction,maxLength:4000,decoration:InputDecoration(labelText:tr(c,'Required action','الإجراء المطلوب'))),
        TextField(controller:blocker,maxLength:4000,decoration:InputDecoration(labelText:tr(c,'Blocker','سبب التعطيل'))),
      ]else OutlinedButton.icon(onPressed:()async{final x=await showDialog<Map<String,dynamic>>(context:c,builder:(_)=>_DocumentSearch(api:widget.api,token:widget.token,org:widget.org));if(mounted&&x!=null)setState(()=>doc=x);},icon:const Icon(Icons.attach_file),label:Text(doc?['filename']?.toString()??tr(c,'Evidence document','مستند مؤيد'))),
      TextField(controller:reason,maxLength:4000,maxLines:3,onChanged:(_)=>setState((){}),decoration:InputDecoration(labelText:tr(c,'Reason / actual reference','السبب / المرجع الفعلي'))),
    ]))),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:Text(tr(c,'Cancel','إلغاء'))),FilledButton(onPressed:busy||failed||txt(reason)==null||(widget.kind=='initialize'&&(stage==null||(stage!='under-execution'&&doc==null)))?null:()=>Navigator.pop(c,tracking?{'priority':priority,'assignee_id':assignee,'next_follow_up':date(follow),'last_contact':date(contact),'required_action':txt(requiredAction),'blocker':txt(blocker),'reason':txt(reason)}:{'action':widget.kind,'stage_id':stage,'reason':txt(reason),'evidence_document_id':doc?['id']}),child:Text(tr(c,'Record','تسجيل')))]);
  }
}


class _BoqPreview extends StatefulWidget {
  const _BoqPreview({required this.api,required this.token,required this.org,required this.kind,required this.id});
  final ContractsApi api;
  final String token,org,kind,id;
  @override
  State<_BoqPreview> createState()=>_BoqPreviewState();
}
class _BoqPreviewState extends State<_BoqPreview>{
  final cols=<String,TextEditingController>{for(final e in const {'code':'A','description':'B','unit':'C','quantity':'D','rate':'E','total':'F'}.entries)e.key:TextEditingController(text:e.value)};
  final first=TextEditingController(text:'1'),last=TextEditingController(text:'50');
  Map<String,dynamic>? data;
  String? sheet,error;
  Map<String,String>? reviewedColumns;
  bool busy=true;
  @override
  void initState(){super.initState();load(false);}
  @override
  void dispose(){first.dispose();last.dispose();for(final c in cols.values)c.dispose();super.dispose();}
  Future<void> load(bool extract)async{
    final a=int.tryParse(first.text),b=int.tryParse(last.text);
    final mapping=cols.map((k,v)=>MapEntry(k,v.text.trim().toUpperCase()));
    if(extract&&(sheet==null||a==null||b==null||a<1||b<a||b>100000||b-a>=200||mapping.values.toSet().length!=6||mapping.values.any((v)=>!RegExp(r'^[A-Z]{1,3}$').hasMatch(v)))){
      setState(()=>error=tr(context,'Choose worksheet, distinct columns and up to 200 rows.','اختر ورقة العمل وأعمدة مختلفة ونطاقًا حتى 200 صف.'));return;
    }
    setState((){busy=true;error=null;if(data!=null)data={...data!,'rows':[]};});
    try{
      final result=await widget.api.request(widget.token,widget.org,'boq-preview/${widget.kind}/${widget.id}',query:extract?{'sheet':sheet!,'first':'$a','last':'$b',...mapping}:null) as Map<String,dynamic>;
      if(mounted)setState((){data=result;reviewedColumns=extract?mapping:null;});
    }catch(_){if(mounted)setState(()=>error=tr(context,'Preview unavailable. Check file, selected range and try again.','المعاينة غير متاحة. راجع الملف والنطاق وحاول مرة أخرى.'));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> approveBatch()async{
    final source=data, mapping=reviewedColumns;
    if(source==null||mapping==null)return;
    final saved=await showDialog<bool>(context:context,barrierDismissible:false,builder:(_)=>_BoqBatchForm(api:widget.api,token:widget.token,org:widget.org,kind:widget.kind,id:widget.id,source:source,columns:mapping));
    if(mounted&&saved==true)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr(context,'Batch recorded','تم حفظ الدفعة'))));
  }
  Future<void> approveRow(Map<String,dynamic> r)async{
    final source=data;
    final mapping=reviewedColumns;
    if(source==null||mapping==null)return;
    final saved=await showDialog<bool>(context:context,barrierDismissible:false,builder:(_)=>_BoqApproveForm(api:widget.api,token:widget.token,org:widget.org,kind:widget.kind,id:widget.id,source:source,row:r,columns:mapping));
    if(mounted&&saved==true)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr(context,'Reviewed item saved','تم حفظ البند المراجع'))));
  }
  String issue(Object? code)=>const {'quantity_missing':'الكمية غير مسجلة','rate_missing':'السعر غير مسجل','code_not_text':'الكود ليس نصًا؛ راجع تنسيق Excel','code_cached_formula':'الكود من معادلة','quantity_cached_formula':'الكمية من قيمة معادلة محفوظة','rate_cached_formula':'السعر من قيمة معادلة محفوظة','total_cached_formula':'الإجمالي من قيمة معادلة محفوظة','quantity_invalid':'كمية غير صالحة','rate_invalid':'سعر غير صالح','total_invalid':'إجمالي غير صالح','total_difference':'الإجمالي مختلف عن الكمية × السعر'}[code]??code.toString();
  @override
  Widget build(BuildContext c){
    final sheets=(data?['sheets'] as List?)??[];
    final rows=(data?['rows'] as List?)??[];
    final theme=Theme.of(c);
    return Dialog(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:900,maxHeight:820),child:Column(children:[
      Padding(padding:const EdgeInsets.all(16),child:Row(children:[Expanded(child:Text(tr(c,'Rate-sheet review','مراجعة بنود المقايسة'),style:theme.textTheme.titleLarge)),IconButton(onPressed:()=>Navigator.pop(c),icon:const Icon(Icons.close))])),
      if(busy)const LinearProgressIndicator(),
      Expanded(child:ListView(padding:const EdgeInsets.all(16),children:[
        if(data!=null)Text('${data!['filename']} · ${tr(c,'Version','الإصدار')} ${data!['version']}'),
        Text(tr(c,'Review candidates before recording. Blank quantities are unknown, not zero. Formula values are cached.','راجع البنود قبل اعتمادها. الكميات الفارغة مجهولة وليست صفرًا، وقيم المعادلات محفوظة في الملف.')),
        if(error!=null)Text(error!,style:TextStyle(color:theme.colorScheme.error)),
        if(sheets.isEmpty&&!busy)TextButton(onPressed:()=>load(false),child:Text(tr(c,'Retry','إعادة المحاولة'))),
        if(sheets.isNotEmpty)...[
          DropdownButtonFormField<String>(isExpanded:true,initialValue:sheet,decoration:InputDecoration(labelText:tr(c,'Worksheet','ورقة العمل')),items:[for(final x in sheets)DropdownMenuItem(value:x['name'].toString(),child:Text('${x['name']}${x['state']=='visible'?'':' (hidden)'}',overflow:TextOverflow.ellipsis))],onChanged:busy?null:(v)=>setState((){sheet=v;data={...data!,'rows':[]};})),
          const SizedBox(height:8),
          Wrap(spacing:8,runSpacing:8,children:[
            for(final e in cols.entries)SizedBox(width:105,child:TextField(controller:e.value,enabled:!busy,decoration:InputDecoration(labelText:const {'code':'الكود','description':'البيان','unit':'الوحدة','quantity':'الكمية','rate':'السعر','total':'الإجمالي'}[e.key]))),
            SizedBox(width:100,child:TextField(controller:first,enabled:!busy,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:tr(c,'From row','من صف')))),
            SizedBox(width:100,child:TextField(controller:last,enabled:!busy,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:tr(c,'To row','إلى صف')))),
          ]),
          const SizedBox(height:8),
          FilledButton.icon(onPressed:busy||sheet==null?null:()=>load(true),icon:const Icon(Icons.fact_check_outlined),label:Text(tr(c,'Extract preview','استخراج المعاينة'))),
        ],
        if(rows.isNotEmpty)...[
          const SizedBox(height:12),
          Text(tr(c,'Candidate items: ${rows.where((r)=>r['candidate']==true).length} / ${rows.length} rows','بنود مرشحة: ${rows.where((r)=>r['candidate']==true).length} من ${rows.length} صف'),style:theme.textTheme.titleMedium),
          FilledButton.icon(onPressed:busy||reviewedColumns==null?null:approveBatch,icon:const Icon(Icons.playlist_add_check),label:Text(tr(c,'Review and record selected rows together','مراجعة واعتماد مجموعة بنود دفعة واحدة'))),
          for(final r in rows)Card(elevation:0,child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('${tr(c,'Row','صف')} ${r['row']} · ${r['code']??'—'} · ${r['candidate']==true?tr(c,'Candidate','بند مرشح'):tr(c,'Review / heading','مراجعة / عنوان')}',style:theme.textTheme.titleSmall),
            Text(r['description']?.toString()??'—',maxLines:4,overflow:TextOverflow.ellipsis),
            if(r['description_truncated']==true)Text(tr(c,'Description truncated in preview','الوصف مختصر في المعاينة')),
            const SizedBox(height:6),
            Wrap(spacing:14,runSpacing:6,children:[Text('${tr(c,'Unit','الوحدة')}: ${r['unit']??'—'}'),Text('${tr(c,'Quantity','الكمية')}: ${_displayMoney(r['quantity'])}'),Text('${tr(c,'Rate','السعر')}: ${_displayMoney(r['rate'])}'),Text('${tr(c,'Source total','إجمالي الملف')}: ${_displayMoney(r['source_total'])}')]),
            if((r['issues'] as List).isNotEmpty)Text((r['issues'] as List).map(issue).join(' · '),style:TextStyle(color:theme.colorScheme.tertiary,fontSize:12)),
            if(r['candidate']==true)Align(alignment:AlignmentDirectional.centerStart,child:TextButton.icon(onPressed:busy||reviewedColumns==null?null:()=>approveRow(Map<String,dynamic>.from(r as Map)),icon:const Icon(Icons.check_circle_outline),label:Text(tr(c,'Review and record item','مراجعة واعتماد البند')))),
            if((r['raw_invalid'] as Map?)?.isNotEmpty??false)Text(tr(c,'Source values needing review: ','قيم الملف التي تحتاج مراجعة: ')+(r['raw_invalid'] as Map).entries.map((e)=>'${const {'quantity':'الكمية','rate':'السعر','total':'الإجمالي'}[e.key]??e.key}: ${e.value}').join(' · ')),
          ]))),
        ],
      ])),
    ])));
  }
}


class _BoqApproveForm extends StatefulWidget{
  const _BoqApproveForm({required this.api,required this.token,required this.org,required this.kind,required this.id,required this.source,required this.row,required this.columns});
  final ContractsApi api;
  final String token,org,kind,id;
  final Map<String,dynamic> source,row;
  final Map<String,String> columns;
  @override
  State<_BoqApproveForm> createState()=>_BoqApproveFormState();
}
class _BoqApproveFormState extends State<_BoqApproveForm>{
  final form=GlobalKey<FormState>();
  final code=TextEditingController(),description=TextEditingController(),unit=TextEditingController(),quantity=TextEditingController(),rate=TextEditingController(),tolerance=TextEditingController(),reason=TextEditingController();
  String basis='unknown';
  List<Map<String,dynamic>> parents=[];
  String? parent,error;
  Map<String,dynamic>? evidence;
  bool busy=false,uncertain=false;
  bool get isPo=>widget.kind=='work-order';
  @override
  void initState(){
    super.initState();
    for(final e in {'code':code,'description':description,'unit':unit,'quantity':quantity,'rate':rate}.entries)e.value.text=widget.row[e.key]?.toString()??'';
    if(isPo)loadParents();
  }
  @override
  void dispose(){for(final c in [code,description,unit,quantity,rate,tolerance,reason])c.dispose();super.dispose();}
  Future<void> loadParents()async{
    setState(()=>busy=true);
    try{
      final all=<Map<String,dynamic>>[];
      for(var offset=0;offset<2000;offset+=100){
        final page=await widget.api.list(widget.token,widget.org,'work-orders/${widget.id}/contract-items',query:{'offset':'$offset','limit':'100'});
        if(!mounted)return;
        all.addAll(page);
        if(page.length<100)break;
      }
      if(mounted)setState(()=>parents=all);
    }catch(_){if(mounted)setState(()=>error=tr(context,'Unable to load contract items','تعذر تحميل بنود العقد'));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  String? optional(TextEditingController c)=>c.text.trim().isEmpty?null:c.text.trim();
  String? req(String? v)=>v==null||v.trim().isEmpty?tr(context,'Required','مطلوب'):null;
  String normalized(String v)=>v.trim().replaceAllMapped(RegExp('[٠-٩۰-۹]'),(m){final n=m[0]!.codeUnitAt(0);return (n>=0x6f0?n-0x6f0:n-0x660).toString();}).toLowerCase();
  List<Map<String,dynamic>> get matches=>parents.where((r)=>normalized(r['code'].toString())==normalized(code.text)&&r['unit'].toString().trim()==unit.text.trim()).toList();
  String? decimal(String? v,{bool pct=false}){
    final x=v?.trim()??'';
    if(x.isEmpty)return null;
    if(!(pct?RegExp(r'^\d{1,5}(\.\d{1,6})?$'):RegExp(r'^\d{1,16}(\.\d{1,8})?$')).hasMatch(x))return tr(context,'Invalid value','قيمة غير صحيحة');
    if(pct&&(double.tryParse(x)??10001)>10000)return tr(context,'Invalid percentage','نسبة غير صحيحة');
    return null;
  }
  Future<void> save()async{
    if(!form.currentState!.validate()||busy||uncertain)return;
    if(isPo&&(!matches.any((r)=>r['id']==parent)||(optional(tolerance)!=null&&evidence==null))){
      setState(()=>error=tr(context,'Select matching contract item and evidence for any tolerance.','اختر بند العقد المطابق ومستند نسبة السماح إن سجلتها.'));return;
    }
    final body=<String,Object?>{'source_document_id':widget.source['document_id'],'source_version':widget.source['version'],'source_sha256':widget.source['sha256'],'sheet':widget.source['sheet'],'columns':widget.columns,'items':[
      {'row':widget.row['row'],'code':code.text.trim(),'description':description.text.trim(),'unit':unit.text.trim(),'quantity':optional(quantity),'rate':optional(rate),'rate_basis':basis,
        'contract_item_id':isPo?parent:null,'tolerance_percent':isPo?optional(tolerance):null,'tolerance_document_id':isPo&&optional(tolerance)!=null?(evidence?['id']):null,'reason':reason.text.trim()}
    ]};
    setState((){busy=true;error=null;});
    try{await widget.api.request(widget.token,widget.org,'boq-items/${widget.kind}/${widget.id}',body:body,post:true);if(mounted)Navigator.pop(context,true);}
    catch(e){if(mounted)setState((){uncertain=!(e is ContractFailure&&[401,404,409,422].contains(e.status));error=uncertain?tr(context,'Save uncertain. Check reviewed items before retrying.','الحفظ غير مؤكد. راجع البنود المحفوظة قبل التكرار.'):tr(context,'Item rejected: review duplicate code, source and contract link.','رُفض البند: راجع تكرار الكود والمصدر والربط بالعقد.');});}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext c)=>PopScope(canPop:!busy,child:AlertDialog(title:Text(tr(c,'Record reviewed item','اعتماد بند مراجع')),content:SizedBox(width:540,child:Form(key:form,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,children:[
    Text('${widget.source['filename']} · ${widget.source['sheet']} · ${tr(c,'Row','صف')} ${widget.row['row']}'),
    Text(tr(c,'Check all values against the official source. This item is immutable in this version.','راجع البيانات مع المستند الفعلي. البند المحفوظ ثابت في الإصدار الحالي.')),
    if(busy)const LinearProgressIndicator(),
    if(error!=null)Text(error!,style:TextStyle(color:Theme.of(c).colorScheme.error)),
    TextFormField(controller:code,enabled:!busy,maxLength:160,validator:req,onChanged:(_)=>setState(()=>parent=null),decoration:InputDecoration(labelText:tr(c,'Code','الكود'))),
    TextFormField(controller:description,enabled:!busy,maxLength:4000,maxLines:2,validator:req,decoration:InputDecoration(labelText:tr(c,'Description','البيان'))),
    TextFormField(controller:unit,enabled:!busy,maxLength:120,validator:req,onChanged:(_)=>setState(()=>parent=null),decoration:InputDecoration(labelText:tr(c,'Unit','الوحدة'))),
    TextFormField(controller:quantity,enabled:!busy,validator:decimal,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:tr(c,'Quantity (blank if unknown)','الكمية (فارغة إن كانت مجهولة)'))),
    TextFormField(controller:rate,enabled:!busy,validator:decimal,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:tr(c,'Unit rate (blank if unknown)','سعر الوحدة (فارغ إن كان مجهولًا)'))),
    DropdownButtonFormField<String>(initialValue:basis,items:[for(final v in ['unknown','before_tax','including_tax'])DropdownMenuItem(value:v,child:Text(_basisLabel(c,v)))],onChanged:busy?null:(v)=>setState(()=>basis=v!),decoration:InputDecoration(labelText:tr(c,'Unit rate basis','الأساس الضريبي لسعر الوحدة'))),
    if(isPo)...[
      const Divider(),
      Text(tr(c,'Link the exact contract code and unit','ربط الكود والوحدة ببند العقد')),
      if(matches.isEmpty)Text(tr(c,'No matching reviewed contract item. Review the contract BOQ first.','لا يوجد بند عقد مراجع مطابق. راجع مقايسة العقد أولًا.')),
      for(final r in matches)ListTile(enabled:!busy,selected:parent==r['id'].toString(),leading:Icon(parent==r['id'].toString()?Icons.radio_button_checked:Icons.radio_button_unchecked),onTap:busy?null:()=>setState(()=>parent=r['id'].toString()),title:Text('${r['code']} · ${r['unit']}'),subtitle:Text('${r['description']} · ${_displayMoney(r['quantity'])}')),
      TextFormField(controller:tolerance,enabled:!busy,validator:(v)=>decimal(v,pct:true),keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:tr(c,'Verified tolerance % (optional)','نسبة السماح المؤيدة % (اختياري)'))),
      OutlinedButton.icon(onPressed:busy?null:()async{final d=await showDialog<Map<String,dynamic>>(context:c,builder:(_)=>_DocumentSearch(api:widget.api,token:widget.token,org:widget.org));if(mounted&&d!=null)setState(()=>evidence=d);},icon:const Icon(Icons.attach_file),label:Text(evidence?['filename']?.toString()??tr(c,'Tolerance evidence','مستند نسبة السماح'))),
    ],
    TextFormField(controller:reason,enabled:!busy,maxLength:4000,maxLines:2,validator:req,decoration:InputDecoration(labelText:tr(c,'Review basis and reason','مرجع وسبب الاعتماد'))),
  ])))),actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(c,false),child:Text(tr(c,'Close','إغلاق'))),FilledButton(onPressed:busy||uncertain?null:save,child:Text(tr(c,'Record reviewed item','حفظ البند المراجع')))]));
}

class _ApprovedBoqList extends StatefulWidget{
  const _ApprovedBoqList({required this.api,required this.token,required this.org,required this.kind,required this.id});
  final ContractsApi api;
  final String token,org,kind,id;
  @override
  State<_ApprovedBoqList> createState()=>_ApprovedBoqListState();
}
class _ApprovedBoqListState extends State<_ApprovedBoqList>{
  List<Map<String,dynamic>> rows=[];
  int offset=0;
  bool busy=true,failed=false;
  @override
  void initState(){super.initState();load();}
  Future<void> load()async{
    setState((){busy=true;failed=false;rows=[];});
    try{final result=await widget.api.list(widget.token,widget.org,'boq-items/${widget.kind}/${widget.id}',query:{'offset':'$offset','limit':'100'});if(mounted)setState(()=>rows=result);}
    catch(_){if(mounted)setState(()=>failed=true);}finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext c)=>AlertDialog(title:Text(tr(c,'Reviewed BOQ items','البنود المراجعة والمعتمدة')),content:SizedBox(width:660,height:480,child:Column(children:[
    if(busy)const LinearProgressIndicator(),
    if(failed)TextButton(onPressed:load,child:Text(tr(c,'Retry','إعادة المحاولة'))),
    if(!busy&&!failed&&rows.isEmpty)Text(tr(c,'No reviewed items yet. Open the workbook preview to review source rows.','لا توجد بنود مراجعة بعد. افتح معاينة المقايسة لمراجعة الصفوف.')),
    if(widget.kind=='work-order')TextButton.icon(onPressed:busy?null:()async{await showDialog<void>(context:c,builder:(_)=>_CatalogReviewDialog(api:widget.api,token:widget.token,org:widget.org,id:widget.id));if(mounted)await load();},icon:const Icon(Icons.fact_check_outlined),label:Text(tr(c,'Review catalog completeness','مراجعة اكتمال مقايسة التكليف'))),
    Expanded(child:ListView.builder(itemCount:rows.length,itemBuilder:(c,i){final r=rows[i];return Card(elevation:0,child:ListTile(title:Text('${r['code']} · ${r['unit']}'),subtitle:Text('${r['description']}\n${tr(c,'Quantity','الكمية')}: ${_displayMoney(r['quantity'])} · ${tr(c,'Rate','السعر')}: ${_displayMoney(r['rate'])}\n${r['source_sheet']} · ${tr(c,'Row','صف')} ${r['source_row']} · ${tr(c,'Version','إصدار')} ${r['source_version']}')));})),
    Wrap(children:[TextButton(onPressed:busy||offset==0?null:(){offset-=100;load();},child:Text(tr(c,'Previous','السابق'))),TextButton(onPressed:busy||rows.length<100?null:(){offset+=100;load();},child:Text(tr(c,'Next','التالي')))]),
  ])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:Text(tr(c,'Close','إغلاق')))]);
}

class _QuantityWorkspace extends StatefulWidget{
  const _QuantityWorkspace({required this.api,required this.token,required this.org,required this.id,required this.isClaim});
  final ContractsApi api;
  final String token,org,id;
  final bool isClaim;
  @override
  State<_QuantityWorkspace> createState()=>_QuantityWorkspaceState();
}
class _QuantityWorkspaceState extends State<_QuantityWorkspace>{
  final reason=TextEditingController(),search=TextEditingController();
  final qty=<String,TextEditingController>{};
  Map<String,dynamic>? data,review,evidence;
  Map<String,Object?>? pending;
  bool busy=true,complete=false,uncertain=false;
  String? error;
  int page=0;
  String get path=>widget.isClaim?'claims/${widget.id}/quantities':'work-orders/${widget.id}/quantities';
  @override
  void initState(){super.initState();load();}
  @override
  void dispose(){for(final c in qty.values)c.dispose();reason.dispose();search.dispose();super.dispose();}
  Future<void> load()async{
    setState((){busy=true;error=null;data=null;review=null;pending=null;});
    try{
      final r=await widget.api.request(widget.token,widget.org,path) as Map<String,dynamic>;
      if(!mounted)return;
      final values={for(final x in r['current_lines'] as List)x['po_item_id'].toString():x['quantity'].toString()};
      for(final c in qty.values)c.dispose();
      qty.clear();
      for(final x in r['approved_items'] as List){final id=x['id'].toString();qty[id]=TextEditingController(text:values[id]??'');}
      setState((){data=r;complete=r['current_complete']==true;page=0;uncertain=false;evidence=null;reason.clear();});
    }catch(_){if(mounted)setState(()=>error=tr(context,'Could not load quantities','تعذر تحميل الكميات'));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> zeroBlanks()async{
    final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(tr(c,'Confirm all blank quantities are zero','تأكيد أن كل الكميات الفارغة صفر')),content:Text(tr(c,'Use only after verifying that none of the blank items appear in the claim. This writes explicit zeros.','استخدم هذا فقط بعد التأكد أن كل البنود الفارغة غير واردة في المستخلص. سيتم تسجيل أصفار صريحة.')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:Text(tr(c,'Cancel','إلغاء'))),FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(tr(c,'Confirm','تأكيد')))]));
    if(mounted&&yes==true)setState((){for(final x in qty.values){if(x.text.trim().isEmpty)x.text='0';}});
  }
  Future<void> preview()async{
    if(busy||data==null)return;
    final lines=<Map<String,Object?>>[];
    for(final e in qty.entries){
      final v=e.value.text.trim();
      if(v.isEmpty)continue;
      if(!RegExp(r'^\d{1,16}(\.\d{1,8})?$').hasMatch(v)){setState(()=>error=tr(context,'One or more quantities are invalid.','توجد كمية غير صالحة.'));return;}
      lines.add({'po_item_id':e.key,'quantity':v});
    }
    if(evidence==null||reason.text.trim().isEmpty||(complete&&(qty.isEmpty||lines.length!=qty.length))){
      setState(()=>error=tr(context,'Attach evidence, enter reason and explicitly review every item if marking complete.','أرفق المستند واكتب السبب وسجل كل الكميات صراحة إذا اخترت اكتمال المراجعة.'));return;
    }
    final body=<String,Object?>{'expected_revision':data!['claim_revision'],'lines':lines,'complete':complete,'evidence_document_id':evidence!['id'],'reason':reason.text.trim()};
    setState((){busy=true;error=null;});
    try{
      final r=await widget.api.request(widget.token,widget.org,'$path/preview',body:body,post:true) as Map<String,dynamic>;
      if(mounted)setState((){review=r;pending=body;page=0;search.clear();});
    }catch(_){if(mounted)setState(()=>error=tr(context,'Review rejected. Refresh and check quantities/evidence.','تعذرت المراجعة. حدّث البيانات وراجع الكميات والمستند.'));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> save()async{
    if(busy||pending==null||review==null)return;
    setState((){busy=true;error=null;});
    try{await widget.api.request(widget.token,widget.org,path,body:{...pending!,'review_token':review!['review_token']},post:true);if(mounted){await load();if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr(context,'Quantity revision saved','تم حفظ نسخة الكميات'))));}}
    catch(e){if(mounted)setState((){review=null;pending=null;uncertain=true;error=tr(context,'Save not confirmed. Refresh before any new review.','لم يتأكد الحفظ. حدّث البيانات قبل مراجعة جديدة.');});}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext c){
    final r=review??data;
    final all=(r?['items'] as List?)??[];
    final approved={for(final x in (r?['approved_items'] as List?)??[])x['id']:x};
    final q=search.text.trim().toLowerCase();
    final filtered=all.where((x)=>'${x['code']} ${approved[x['item_id']]?['description']??''}'.toLowerCase().contains(q)).toList();
    final visible=filtered.skip(page*40).take(40);
    final editing=widget.isClaim&&review==null&&data?['claim_status']!='cancelled';
    final theme=Theme.of(c);
    return PopScope(canPop:!busy,child:Dialog(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:900,maxHeight:820),child:Column(children:[
      Padding(padding:const EdgeInsets.all(16),child:Row(children:[Expanded(child:Text(tr(c,'Quantity intelligence','تحليل البنود والكميات'),style:theme.textTheme.titleLarge)),IconButton(onPressed:busy?null:load,icon:const Icon(Icons.refresh)),IconButton(onPressed:busy?null:()=>Navigator.pop(c),icon:const Icon(Icons.close))])),
      if(busy)const LinearProgressIndicator(),
      if(error!=null)Padding(padding:const EdgeInsets.all(8),child:Text(error!,style:TextStyle(color:theme.colorScheme.error))),
      Expanded(child:r==null?const SizedBox():ListView(padding:const EdgeInsets.all(16),children:[
        SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(tr(c,'Reviewed PO items: ${all.length}','بنود التكليف المراجعة: ${all.length}'),style:theme.textTheme.titleLarge),
          Text(tr(c,'Other effective claims with incomplete review: ${r['incomplete_other_claim_count']}','مستخلصات محتسبة أخرى ناقصة المراجعة: ${r['incomplete_other_claim_count']}')),
          Text(r['item_catalog_complete']==true?tr(c,'PO catalog completeness review recorded. Missing claim review still means unknown.','تم تأكيد مراجعة اكتمال مقايسة التكليف. مراجعة المستخلص الناقصة تظل بيانات مجهولة.'):tr(c,'Coverage of the entire BOQ is not certified. Missing review means unknown, never zero.','اكتمال المقايسة كلها غير مؤكد. المراجعة الناقصة تعني بيانات مجهولة وليست صفرًا.')),
          if(widget.isClaim)Text(tr(c,'Comparison against all other issued/approved claims, not a chronological historical attribution.','المقارنة مع جميع المستخلصات الصادرة والمعتمدة الأخرى، وليست احتسابًا تاريخيًا حسب الترتيب.')),
          if(review!=null)Text(tr(c,'Proposed review — not saved','معاينة مقترحة — لم تُحفظ'),style:theme.textTheme.titleMedium),
        ])),
        const SizedBox(height:12),
        TextField(controller:search,onChanged:(_)=>setState(()=>page=0),decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:tr(c,'Find item','ابحث عن بند'))),
        if(all.isEmpty)Text(tr(c,'Review and link PO items first.','اعتمد واربط بنود أمر التكليف أولًا.')),
        for(final item in visible)Card(elevation:0,child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('${item['code']} · ${item['unit']}',style:theme.textTheme.titleMedium),
          Text(approved[item['item_id']]?['description']?.toString()??''),
          if(editing)TextField(controller:qty[item['item_id']],enabled:!busy&&!uncertain,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:tr(c,'Claim quantity (blank = unreviewed)','كمية المستخلص (فارغ = غير مراجع)'))),
          Wrap(spacing:12,runSpacing:5,children:[
            for(final x in [[tr(c,'BOQ','المقايسة'),item['authorized_qty']],[tr(c,'Allowed','المسموح'),item['allowed_qty']],[tr(c,'Known other quantities','الكميات الأخرى المعروفة'),item['known_other_quantity']],[tr(c,'Cumulative','التراكمي'),item['cumulative_qty']],[tr(c,'Excess','التجاوز'),item['cumulative_excess']],[tr(c,'Exposure','القيمة المحتملة للتجاوز'),item['cumulative_exposure']]])
              Text('${x[0]}: ${_displayMoney(x[1])}'),
          ]),
          if((double.tryParse(item['cumulative_excess']?.toString()??'')??0)>0)Text(tr(c,'Quantity limit exceeded','تجاوز الحد الكمي'),style:TextStyle(color:theme.colorScheme.error)),
          Text(_basisLabel(c,item['rate_basis'] as String?)),
        ]))),
        if(filtered.length>40)Wrap(children:[TextButton(onPressed:page==0?null:()=>setState(()=>page--),child:Text(tr(c,'Previous','السابق'))),TextButton(onPressed:(page+1)*40>=filtered.length?null:()=>setState(()=>page++),child:Text(tr(c,'Next','التالي'))),Text('${page+1} / ${(filtered.length/40).ceil()}')]),
        if(editing)...[
          const Divider(),
          TextButton(onPressed:busy||uncertain?null:zeroBlanks,child:Text(tr(c,'Record explicit zeros for verified absent items','تسجيل صفر للبنود الفارغة بعد التحقق'))),
          CheckboxListTile(value:complete,onChanged:busy||uncertain?null:(v)=>setState(()=>complete=v??false),title:Text(tr(c,'All currently reviewed PO items verified against claim','تمت مراجعة جميع بنود التكليف المسجلة مقابل المستخلص'))),
          OutlinedButton.icon(onPressed:busy||uncertain?null:()async{final x=await showDialog<Map<String,dynamic>>(context:c,builder:(_)=>_DocumentSearch(api:widget.api,token:widget.token,org:widget.org));if(mounted&&x!=null)setState(()=>evidence=x);},icon:const Icon(Icons.attach_file),label:Text(evidence?['filename']?.toString()??tr(c,'Claim quantity evidence','مستند كميات المستخلص'))),
          TextField(controller:reason,enabled:!busy&&!uncertain,maxLength:4000,maxLines:2,decoration:InputDecoration(labelText:tr(c,'Review reason','سبب المراجعة'))),
          FilledButton(onPressed:busy||uncertain?null:preview,child:Text(tr(c,'Review proposed quantities','مراجعة الكميات قبل الحفظ'))),
        ],
        if(review!=null)Wrap(spacing:8,children:[OutlinedButton(onPressed:busy?null:()=>setState((){review=null;pending=null;}),child:Text(tr(c,'Edit quantities','تعديل الكميات'))),FilledButton(onPressed:busy?null:save,child:Text(tr(c,'Confirm review revision','تأكيد حفظ نسخة المراجعة')))]),
        Text(tr(c,'Exposure is an analytical value, not an automatic deduction, approval or payment.','قيمة التجاوز مؤشر تحليلي وليست خصمًا أو اعتمادًا أو صرفًا تلقائيًا.'),style:theme.textTheme.bodySmall),
      ])),
    ]))));
  }
}


class _BoqBatchForm extends StatefulWidget {
  const _BoqBatchForm({required this.api,required this.token,required this.org,required this.kind,required this.id,required this.source,required this.columns});
  final ContractsApi api;
  final String token,org,kind,id;
  final Map<String,dynamic> source;
  final Map<String,String> columns;
  @override
  State<_BoqBatchForm> createState()=>_BoqBatchFormState();
}
class _BoqBatchFormState extends State<_BoqBatchForm>{
  final reason=TextEditingController(),tolerance=TextEditingController();
  Map<String,dynamic>? toleranceDoc;
  final selected=<int>{};
  List<Map<String,dynamic>> existing=[],parents=[];
  bool busy=true,failed=false,uncertain=false,confirmed=false;
  String basis='unknown';
  String? error;
  bool get isPo=>widget.kind=='work-order';
  List<Map<String,dynamic>> get rows=>(widget.source['rows'] as List).map((r)=>Map<String,dynamic>.from(r as Map)).toList();
  String norm(Object? v)=>v.toString().trim().replaceAllMapped(RegExp('[٠-٩۰-۹]'),(m){final n=m[0]!.codeUnitAt(0);return (n>=0x6f0?n-0x6f0:n-0x660).toString();}).toLowerCase();
  List<Map<String,dynamic>> matches(Map<String,dynamic> r)=>parents.where((p)=>norm(p['code'])==norm(r['code'])&&p['unit'].toString().trim()==r['unit'].toString().trim()).toList();
  String? problem(Map<String,dynamic> r){
    if(r['candidate']!=true)return 'عنوان أو صف غير مرشح';
    if(r['quantity']==null||r['rate']==null||r['description_truncated']==true||r['code'].toString().trim().length>160||r['unit'].toString().trim().length>120)return 'بيانات تحتاج مراجعة فردية';
    if((r['issues'] as List).any((x)=>x!='total_cached_formula'))return 'تنبيه يحتاج مراجعة فردية';
    if(existing.any((x)=>norm(x['code'])==norm(r['code'])||(x['source_document_id']==widget.source['document_id']&&x['source_version']==widget.source['version']&&x['source_sheet']==widget.source['sheet']&&x['source_row']==r['row'])))return 'بند مسجل بالفعل أو كود مكرر';
    if(rows.where((x)=>x['candidate']==true&&norm(x['code'])==norm(r['code'])).length!=1)return 'كود متكرر في المعاينة';
    if(isPo&&matches(r).length!=1)return 'لا يوجد ربط وحيد مطابق بالعقد';
    return null;
  }
  @override
  void initState(){super.initState();load();}
  @override
  void dispose(){reason.dispose();tolerance.dispose();super.dispose();}
  Future<List<Map<String,dynamic>>> all(String path)async{
    final result=<Map<String,dynamic>>[];
    for(var offset=0;offset<2000;offset+=100){
      final page=await widget.api.list(widget.token,widget.org,path,query:{'offset':'$offset','limit':'100'});
      if(!mounted)return [];
      result.addAll(page);
      if(page.length<100)break;
    }
    return result;
  }
  Future<void> load()async{
    setState((){busy=true;failed=false;selected.clear();});
    try{
      final saved=await all('boq-items/${widget.kind}/${widget.id}');
      final parentRows=isPo?await all('work-orders/${widget.id}/contract-items'):<Map<String,dynamic>>[];
      if(mounted)setState((){existing=saved;parents=parentRows;});
    }catch(_){if(mounted)setState(()=>failed=true);}
    finally{if(mounted)setState(()=>busy=false);}
  }
  bool get validTolerance {final v=tolerance.text.trim();if(v.isEmpty)return true;return RegExp(r'^\d{1,5}(\.\d{1,6})?$').hasMatch(v)&&(double.tryParse(v)??10001)<=10000&&toleranceDoc!=null;}
  Future<void> save()async{
    if(busy||failed||uncertain||!confirmed||selected.isEmpty||reason.text.trim().isEmpty||!validTolerance)return;
    final chosen=rows.where((r)=>selected.contains(r['row'])).toList();
    if(chosen.any((r)=>problem(r)!=null))return;
    final items=[for(final r in chosen)<String,Object?>{
      'row':r['row'],'code':r['code'].toString().trim(),'description':r['description'].toString().trim(),'unit':r['unit'].toString().trim(),
      'quantity':r['quantity'],'rate':r['rate'],'rate_basis':basis,'contract_item_id':isPo?matches(r).single['id']:null,
      if(isPo&&tolerance.text.trim().isNotEmpty)'tolerance_percent':tolerance.text.trim(),
      if(isPo&&tolerance.text.trim().isNotEmpty)'tolerance_document_id':toleranceDoc!['id'],
      'reason':reason.text.trim()
    }];
    final body=<String,Object?>{'source_document_id':widget.source['document_id'],'source_version':widget.source['version'],'source_sha256':widget.source['sha256'],'sheet':widget.source['sheet'],'columns':widget.columns,'items':items};
    setState((){busy=true;error=null;});
    try{await widget.api.request(widget.token,widget.org,'boq-items/${widget.kind}/${widget.id}',body:body,post:true);if(mounted)Navigator.pop(context,true);}
    catch(e){if(mounted)setState((){uncertain=!(e is ContractFailure&&[401,404,409,422].contains(e.status));error=uncertain?tr(context,'Save uncertain. Close and inspect reviewed items.','الحفظ غير مؤكد. أغلق وراجع البنود المحفوظة.'):tr(context,'Batch rejected. No partial approval. Refresh the saved items.','رُفضت الدفعة دون اعتماد جزئي. حدّث البنود المحفوظة.');});}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext c){
    final available=busy||failed? <Map<String,dynamic>>[]:rows.where((r)=>problem(r)==null).toList();
    final blocked=busy||failed? <Map<String,dynamic>>[]:rows.where((r)=>r['candidate']==true&&problem(r)!=null).toList();
    return PopScope(canPop:!busy,child:Dialog(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:850,maxHeight:800),child:Column(children:[
      Padding(padding:const EdgeInsets.all(16),child:Row(children:[Expanded(child:Text(tr(c,'Batch item review','مراجعة البنود الجماعية'),style:Theme.of(c).textTheme.titleLarge)),IconButton(onPressed:busy?null:()=>Navigator.pop(c,false),icon:const Icon(Icons.close))])),
      if(busy)const LinearProgressIndicator(),
      if(failed)TextButton(onPressed:load,child:Text(tr(c,'Retry loading saved items','إعادة تحميل البنود'))),
      if(error!=null)Padding(padding:const EdgeInsets.all(8),child:Text(error!,style:TextStyle(color:Theme.of(c).colorScheme.error))),
      Expanded(child:ListView(padding:const EdgeInsets.all(16),children:[
        Text('${widget.source['filename']} · ${widget.source['sheet']}'),
        Text(tr(c,'Select up to 100 verified rows. Formula-cache totals need source confirmation. Other flagged rows remain for individual review.','اختر حتى 100 بند تم التحقق منها. إجماليات المعادلات المحفوظة تحتاج مراجعة المصدر، والبنود ذات التنبيهات الأخرى تُراجع فرادى.')),
        if(isPo)Text(tr(c,'Matched by exact normalized code and unit. Tolerance requires a shared verified rule or individual review.','الربط بالكود المطابق والوحدة. نسبة السماح تحتاج قاعدة مشتركة مؤيدة أو مراجعة فردية.')),
        Wrap(spacing:8,children:[TextButton(onPressed:busy||failed||uncertain?null:()=>setState((){selected..clear()..addAll(available.take(100).map((r)=>r['row'] as int));confirmed=false;}),child:Text(tr(c,'Select first 100 eligible','تحديد أول 100 بند مؤهل'))),TextButton(onPressed:busy?null:()=>setState((){selected.clear();confirmed=false;}),child:Text(tr(c,'Clear selection','إلغاء التحديد')))]),
        Text(tr(c,'Selected: ${selected.length} / 100 · Needs individual review: ${blocked.length}','المحدد: ${selected.length} / 100 · يحتاج مراجعة فردية: ${blocked.length}')),
        for(final r in available)CheckboxListTile(contentPadding:EdgeInsets.zero,value:selected.contains(r['row']),onChanged:busy||uncertain?null:(v)=>setState((){if(v==true&&selected.length<100)selected.add(r['row'] as int);else if(v==false)selected.remove(r['row']);confirmed=false;}),title:Text('${r['code']} · ${r['unit']}'),subtitle:Text('${r['description']}\n${tr(c,'Quantity','الكمية')}: ${r['quantity']} · ${tr(c,'Rate','السعر')}: ${r['rate']}${isPo?' · ${tr(c,'Contract item','بند العقد')}: ${matches(r).single['code']}':''}${(r['issues'] as List).contains('total_cached_formula')?' · ${tr(c,'Cached total','إجمالي معادلة محفوظ')}':''}')),
        if(blocked.isNotEmpty)ExpansionTile(title:Text(tr(c,'Excluded rows','البنود المستبعدة')),children:[for(final r in blocked)ListTile(title:Text('${r['row']} · ${r['code']}'),subtitle:Text(problem(r)??''))]),
        const Divider(),
        DropdownButtonFormField<String>(initialValue:basis,decoration:InputDecoration(labelText:tr(c,'Verified unit-rate basis','الأساس الضريبي لسعر الوحدة')),items:[for(final x in ['unknown','before_tax','including_tax'])DropdownMenuItem(value:x,child:Text(_basisLabel(c,x)))],onChanged:busy?null:(v)=>setState((){basis=v!;confirmed=false;})),
        if(isPo)...[
          TextField(controller:tolerance,enabled:!busy&&!uncertain,keyboardType:const TextInputType.numberWithOptions(decimal:true),onChanged:(_)=>setState(()=>confirmed=false),decoration:InputDecoration(labelText:tr(c,'Shared verified tolerance % (optional)','نسبة السماح المشتركة المؤيدة % (اختياري)'))),
          if(tolerance.text.trim().isNotEmpty)OutlinedButton.icon(onPressed:busy||uncertain?null:()async{final d=await showDialog<Map<String,dynamic>>(context:c,builder:(_)=>_DocumentSearch(api:widget.api,token:widget.token,org:widget.org));if(mounted&&d!=null)setState((){toleranceDoc=d;confirmed=false;});},icon:const Icon(Icons.attach_file),label:Text(toleranceDoc?['filename']?.toString()??tr(c,'Shared tolerance evidence','مستند نسبة السماح المشتركة'))),
          if(!validTolerance)Text(tr(c,'Enter valid tolerance and select evidence.','أدخل نسبة صحيحة واختر المستند المؤيد.')),
          Text(tr(c,'Only enter a shared percentage if the same documented rule applies to every selected item. Otherwise leave blank or review separately.','أدخل النسبة المشتركة فقط إذا كانت القاعدة المؤيدة تنطبق على كل البنود المحددة. وإلا اتركها فارغة أو راجع البنود منفردة.')),
        ],
        TextField(controller:reason,enabled:!busy&&!uncertain,maxLength:4000,maxLines:2,onChanged:(_)=>setState(()=>confirmed=false),decoration:InputDecoration(labelText:tr(c,'Review reference and reason','مرجع وسبب المراجعة'))),
        CheckboxListTile(value:confirmed,onChanged:busy||uncertain?null:(v)=>setState(()=>confirmed=v??false),title:Text(tr(c,'I checked the selected source rows, quantities, rates, links and any shared tolerance against the actual evidence.','راجعت الصفوف المحددة وكمياتها وأسعارها وربطها وأي نسبة سماح مشتركة مع المستندات الفعلية.'))),
        FilledButton(onPressed:busy||failed||uncertain||!confirmed||selected.isEmpty||reason.text.trim().isEmpty||!validTolerance?null:save,child:Text(tr(c,'Record ${selected.length} reviewed items','حفظ ${selected.length} بندًا مراجعًا'))),
      ])),
    ]))));
  }
}

class _CatalogReviewDialog extends StatefulWidget{
  const _CatalogReviewDialog({required this.api,required this.token,required this.org,required this.id});
  final ContractsApi api;
  final String token,org,id;
  @override
  State<_CatalogReviewDialog> createState()=>_CatalogReviewDialogState();
}
class _CatalogReviewDialogState extends State<_CatalogReviewDialog>{
  final reason=TextEditingController();
  Map<String,dynamic>? data,doc;
  bool busy=true,confirmed=false;
  String? error;
  String get path=>'work-orders/${widget.id}/boq-catalog';
  @override
  void initState(){super.initState();load();}
  @override
  void dispose(){reason.dispose();super.dispose();}
  Future<void> load()async{
    setState((){busy=true;error=null;data=null;confirmed=false;});
    try{final r=await widget.api.request(widget.token,widget.org,path) as Map<String,dynamic>;if(mounted)setState(()=>data=r);}
    catch(_){if(mounted)setState(()=>error=tr(context,'Unable to load review','تعذر تحميل المراجعة'));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> save()async{
    if(data==null||doc==null||!confirmed||reason.text.trim().isEmpty)return;
    setState(()=>busy=true);
    try{final r=await widget.api.request(widget.token,widget.org,path,body:{'fingerprint':data!['fingerprint'],'document_id':doc!['id'],'reason':reason.text.trim()},post:true) as Map<String,dynamic>;if(mounted)setState((){data=r;confirmed=false;error=null;});}
    catch(_){if(mounted){await load();if(mounted)setState(()=>error=tr(context,'Review not confirmed. Check current catalog before retrying.','لم يتأكد التسجيل. راجع المقايسة الحالية قبل المحاولة.'));}}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext c)=>PopScope(canPop:!busy,child:AlertDialog(title:Text(tr(c,'PO catalog completeness','اكتمال مقايسة التكليف')),content:SizedBox(width:500,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,children:[
    if(busy)const LinearProgressIndicator(),
    if(error!=null)Text(error!),
    if(data==null)TextButton(onPressed:busy?null:load,child:Text(tr(c,'Refresh','تحديث'))),
    if(data!=null)...[
      Text(data!['complete']==true?tr(c,'Complete catalog review recorded','تم تسجيل مراجعة اكتمال المقايسة'):tr(c,'Catalog not certified complete','لم يتم تأكيد اكتمال المقايسة')),
      Text(tr(c,'Reviewed items: ${data!['item_count']} · Unknown quantities: ${data!['unknown_quantity_count']}','البنود المراجعة: ${data!['item_count']} · كميات مجهولة: ${data!['unknown_quantity_count']}')),
      if(data!['latest_review']!=null)Text(tr(c,'Last review: ${data!['latest_review']['created_at']}','آخر مراجعة: ${data!['latest_review']['created_at']}')),
      Text(tr(c,'Confirm only after reviewing the entire official PO BOQ. A new item invalidates this review.','أكد فقط بعد مراجعة جميع بنود مقايسة التكليف الرسمية. إضافة بند جديد تُبطل تأكيد الاكتمال.')),
      if(data!['complete']!=true)...[
        OutlinedButton.icon(onPressed:busy?null:()async{final d=await showDialog<Map<String,dynamic>>(context:c,builder:(_)=>_DocumentSearch(api:widget.api,token:widget.token,org:widget.org));if(mounted&&d!=null)setState(()=>doc=d);},icon:const Icon(Icons.attach_file),label:Text(doc?['filename']?.toString()??tr(c,'Complete BOQ evidence','مستند اكتمال المقايسة'))),
        TextField(controller:reason,enabled:!busy,maxLength:4000,maxLines:2,onChanged:(_)=>setState(()=>confirmed=false),decoration:InputDecoration(labelText:tr(c,'Review reference','مرجع المراجعة'))),
        CheckboxListTile(value:confirmed,onChanged:busy?null:(v)=>setState(()=>confirmed=v??false),title:Text(tr(c,'All authorized PO items are recorded with known quantities.','كل البنود المعتمدة للتكليف مسجلة بكميات معروفة.'))),
        FilledButton(onPressed:busy||!confirmed||doc==null||reason.text.trim().isEmpty||data!['item_count']==0||data!['unknown_quantity_count']!=0?null:save,child:Text(tr(c,'Confirm catalog review','تأكيد مراجعة الاكتمال'))),
      ],
    ],
  ]))),actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(c),child:Text(tr(c,'Close','إغلاق')))]));
}

class _ContractQuantityAllocation extends StatefulWidget{
  const _ContractQuantityAllocation({required this.api,required this.token,required this.org,required this.id});
  final ContractsApi api;
  final String token,org,id;
  @override
  State<_ContractQuantityAllocation> createState()=>_ContractQuantityAllocationState();
}
class _ContractQuantityAllocationState extends State<_ContractQuantityAllocation>{
  Map<String,dynamic>? data;
  final search=TextEditingController();
  bool busy=true,failed=false,issuesOnly=false;
  int page=0;
  @override
  void initState(){super.initState();load();}
  @override
  void dispose(){search.dispose();super.dispose();}
  Future<void> load()async{
    setState((){busy=true;failed=false;data=null;page=0;});
    try{final r=await widget.api.request(widget.token,widget.org,'contracts/${widget.id}/quantity-allocation') as Map<String,dynamic>;if(mounted)setState(()=>data=r);}
    catch(_){if(mounted)setState(()=>failed=true);}
    finally{if(mounted)setState(()=>busy=false);}
  }
  bool excess(dynamic r)=>(double.tryParse(r['minimum_excess']?.toString()??'')??0)>0;
  bool issue(dynamic r)=>excess(r)||r['rate_difference_count']>0||r['allocation_complete']!=true||r['contract_quantity']==null;
  @override
  Widget build(BuildContext c){
    final theme=Theme.of(c), all=(data?['items'] as List?)??[];
    final q=search.text.trim().toLowerCase();
    final filtered=all.where((r)=>'${r['code']} ${r['description']}'.toLowerCase().contains(q)&&(!issuesOnly||issue(r))).toList();
    return Dialog(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:900,maxHeight:820),child:Column(children:[
      Padding(padding:const EdgeInsets.all(16),child:Row(children:[Expanded(child:Text(tr(c,'Contract quantity allocation','توزيع كميات العقد'),style:theme.textTheme.titleLarge)),IconButton(onPressed:busy?null:load,icon:const Icon(Icons.refresh)),IconButton(onPressed:()=>Navigator.pop(c),icon:const Icon(Icons.close))])),
      if(busy)const LinearProgressIndicator(),
      if(failed)TextButton(onPressed:load,child:Text(tr(c,'Retry','إعادة المحاولة'))),
      Expanded(child:data==null?const SizedBox():ListView(padding:const EdgeInsets.all(16),children:[
        SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(tr(c,'Known allocation differences: ${all.where(excess).length}','بنود بها فرق كمي معروف: ${all.where(excess).length}'),style:theme.textTheme.headlineSmall),
          Text(tr(c,'Committed POs: ${data!['committed_order_count']} · Incomplete catalogs: ${data!['incomplete_order_count']}','التكليفات الصادرة والمكتملة: ${data!['committed_order_count']} · مقايسات غير مؤكدة الاكتمال: ${data!['incomplete_order_count']}')),
          Text(tr(c,'Draft POs excluded: ${data!['draft_order_count']}','مسودات مستبعدة: ${data!['draft_order_count']}')),
          Text(tr(c,'No final remaining quantity while any committed PO catalog is incomplete. Contract catalog coverage is not certified.','لا يوجد متبقٍ نهائي ما دامت مقايسة تكليف محتسب غير مؤكدة الاكتمال. اكتمال بنود العقد نفسه غير مؤكد.')),
          if((data!['incomplete_orders'] as List).isNotEmpty)ExpansionTile(title:Text(tr(c,'Orders needing catalog review','تكليفات تحتاج مراجعة المقايسة')),children:[for(final x in data!['incomplete_orders'] as List)ListTile(title:Text(x['number'].toString()),onTap:()async{await showDialog<void>(context:c,builder:(_)=>_CatalogReviewDialog(api:widget.api,token:widget.token,org:widget.org,id:x['id'] as String));if(mounted)await load();})]),
        ])),
        const SizedBox(height:12),
        TextField(controller:search,onChanged:(_)=>setState(()=>page=0),decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:tr(c,'Search item','ابحث عن بند'))),
        SwitchListTile(value:issuesOnly,onChanged:(v)=>setState((){issuesOnly=v;page=0;}),title:Text(tr(c,'Show review issues only','عرض البنود التي تحتاج مراجعة فقط'))),
        if(filtered.isEmpty)Text(tr(c,'No matching reviewed contract items','لا توجد بنود عقد مراجعة مطابقة')),
        for(final r in filtered.skip(page*40).take(40))Card(elevation:0,child:ExpansionTile(
          title:Text('${r['code']} · ${r['unit']}'),subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(r['description'].toString(),maxLines:2,overflow:TextOverflow.ellipsis),
            Text(tr(c,'Contract quantity: ${r['contract_quantity']??'—'} · Known allocated: ${r['known_allocated']}','كمية العقد: ${r['contract_quantity']??'—'} · الموزع المعروف: ${r['known_allocated']}')),
            if(r['remaining_quantity']!=null)Text(tr(c,'Remaining: ${r['remaining_quantity']}','المتبقي: ${r['remaining_quantity']}'))else Text(tr(c,'Final balance unavailable','المتبقي النهائي غير متاح')),
            if(excess(r))Text(tr(c,'Minimum known difference above contract: ${r['minimum_excess']}','أقل فرق معروف أعلى من كمية العقد: ${r['minimum_excess']}'),style:TextStyle(color:theme.colorScheme.error)),
            if(r['rate_difference_count']>0)Text(tr(c,'Comparable rate differences: ${r['rate_difference_count']}','اختلافات سعر قابلة للمقارنة: ${r['rate_difference_count']}')),
          ]),children:[for(final o in r['orders'] as List)ListTile(title:Text(tr(c,'PO ${o['number']}','تكليف ${o['number']}')),subtitle:Text(tr(c,'Quantity: ${o['quantity']??'—'} ${o['unit']} · Rate: ${o['rate']??'—'}','الكمية: ${o['quantity']??'—'} ${o['unit']} · السعر: ${o['rate']??'—'}')))])),
        if(filtered.length>40)Wrap(children:[TextButton(onPressed:page==0?null:()=>setState(()=>page--),child:Text(tr(c,'Previous','السابق'))),TextButton(onPressed:(page+1)*40>=filtered.length?null:()=>setState(()=>page++),child:Text(tr(c,'Next','التالي')))]),
        Text(tr(c,'This is contract-to-PO quantity comparison, not claim overrun or legal entitlement.','هذه مقارنة كميات العقد بالتكليفات، وليست تجاوز مستخلص أو استحقاقًا تعاقديًا.'),style:theme.textTheme.bodySmall),
      ])),
    ])));
  }
}


String _allowanceName(BuildContext c,Object? kind)=>kind=='outside_scope'?tr(c,'Outside-scope allowance','علاوة خارج النطاق'):tr(c,'Inflation allowance','علاوة التضخم');
String _allowanceLevel(BuildContext c,Map rule)=>rule['work_order_id']==null?tr(c,'Contract rule','قاعدة العقد'):tr(c,'Work-order rule','قاعدة التكليف');
String? _allowanceDate(DateTime? d)=>d?.toIso8601String().split('T').first;
bool _allowanceMoney(String v,{bool signed=false})=>(signed?RegExp(r'^-?\d{1,16}(\.\d{1,4})?$'):RegExp(r'^\d{1,16}(\.\d{1,4})?$')).hasMatch(v.trim());

class _AllowanceRulesDialog extends StatefulWidget{
  const _AllowanceRulesDialog({required this.api,required this.token,required this.org,required this.kind,required this.id});
  final ContractsApi api;
  final String token,org,kind,id;
  @override
  State<_AllowanceRulesDialog> createState()=>_AllowanceRulesDialogState();
}
class _AllowanceRulesDialogState extends State<_AllowanceRulesDialog>{
  List<Map<String,dynamic>> rows=[];
  bool busy=true,failed=false;
  String get path=>'allowance-rules/${widget.kind}/${widget.id}';
  @override
  void initState(){super.initState();load();}
  Future<void> load()async{
    setState((){busy=true;failed=false;rows=[];});
    try{final r=await widget.api.list(widget.token,widget.org,path);if(mounted)setState(()=>rows=r);}
    catch(_){if(mounted)setState(()=>failed=true);}finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> add()async{
    await showDialog<void>(context:context,barrierDismissible:false,builder:(_)=>_AllowanceRuleEditor(api:widget.api,token:widget.token,org:widget.org,path:path));
    if(mounted)await load();
  }
  @override
  Widget build(BuildContext c)=>AlertDialog(title:Text(tr(c,'Allowance rules','قواعد العلاوات')),content:SizedBox(width:650,height:480,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    Text(tr(c,'Rules document eligibility criteria only. A claim explicitly selects a rule; no automatic addition to financial totals.','القواعد توثق شروط الاستحقاق فقط. يتم اختيار القاعدة صراحة داخل المستخلص، ولا تُضاف تلقائيًا للقيم المالية.')),
    if(busy)const LinearProgressIndicator(),
    if(failed)TextButton(onPressed:load,child:Text(tr(c,'Retry','إعادة المحاولة'))),
    Expanded(child:ListView(children:[
      if(!busy&&!failed&&rows.isEmpty)Text(tr(c,'No rules recorded','لا توجد قواعد مسجلة')),
      for(final r in rows)Card(elevation:0,child:ListTile(title:Text('${_allowanceName(c,r['kind'])} · ${r['percent']}%'),subtitle:Text('${_allowanceLevel(c,r)} · ${r['effective_from']} — ${r['effective_to']??tr(c,'Open end','بدون نهاية محددة')}\n${r['reference']} · ${r['document_name']}\n${r['basis_description']}'))),
    ])),
    FilledButton.icon(onPressed:busy?null:add,icon:const Icon(Icons.add),label:Text(tr(c,'Record new rule','تسجيل قاعدة جديدة'))),
  ])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:Text(tr(c,'Close','إغلاق')))]);
}
class _AllowanceRuleEditor extends StatefulWidget{
  const _AllowanceRuleEditor({required this.api,required this.token,required this.org,required this.path});
  final ContractsApi api;
  final String token,org,path;
  @override
  State<_AllowanceRuleEditor> createState()=>_AllowanceRuleEditorState();
}
class _AllowanceRuleEditorState extends State<_AllowanceRuleEditor>{
  final percent=TextEditingController(),reference=TextEditingController(),basis=TextEditingController();
  String kind='outside_scope';
  DateTime? from,to;
  Map<String,dynamic>? doc;
  bool busy=false,uncertain=false;
  String? error;
  @override
  void dispose(){percent.dispose();reference.dispose();basis.dispose();super.dispose();}
  Future<void> pick(bool start)async{
    final d=await showDatePicker(context:context,initialDate:(start?from:to)??DateTime.now(),firstDate:DateTime(1900),lastDate:DateTime(2200));
    if(mounted&&d!=null)setState((){if(start)from=d;else to=d;});
  }
  Future<void> save()async{
    final v=percent.text.trim();
    if(from==null||doc==null||reference.text.trim().isEmpty||basis.text.trim().isEmpty||!RegExp(r'^\d{1,5}(\.\d{1,6})?$').hasMatch(v)||(double.tryParse(v)??10001)>10000||(to!=null&&to!.isBefore(from!))){
      setState(()=>error=tr(context,'Check percent, dates, reference, basis and evidence.','راجع النسبة والتواريخ والمرجع وأساس الحساب والمستند.'));return;
    }
    setState((){busy=true;error=null;});
    try{await widget.api.request(widget.token,widget.org,widget.path,body:{'kind':kind,'percent':v,'effective_from':_allowanceDate(from),'effective_to':_allowanceDate(to),'reference':reference.text.trim(),'basis_description':basis.text.trim(),'document_id':doc!['id']},post:true);if(mounted)Navigator.pop(context);}
    catch(e){if(mounted)setState((){uncertain=!(e is ContractFailure&&[401,404,409,422].contains(e.status));error=uncertain?tr(context,'Save uncertain. Close and refresh the rules.','الحفظ غير مؤكد. أغلق وحدّث القواعد.'):tr(context,'Rule rejected. Check overlapping dates and evidence.','رُفضت القاعدة. راجع تداخل المدد والمستند.');});}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext c)=>PopScope(canPop:!busy,child:AlertDialog(title:Text(tr(c,'Document allowance rule','توثيق قاعدة علاوة')),content:SizedBox(width:500,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,children:[
    if(busy)const LinearProgressIndicator(),
    if(error!=null)Text(error!,style:TextStyle(color:Theme.of(c).colorScheme.error)),
    DropdownButtonFormField<String>(initialValue:kind,items:[for(final k in ['outside_scope','inflation'])DropdownMenuItem(value:k,child:Text(_allowanceName(c,k)))],onChanged:busy?null:(v)=>setState(()=>kind=v!)),
    TextField(controller:percent,enabled:!busy,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:tr(c,'Documented percentage','النسبة المؤيدة %'))),
    Wrap(spacing:8,children:[OutlinedButton(onPressed:busy?null:()=>pick(true),child:Text(_allowanceDate(from)??tr(c,'Effective from','سارية من'))),OutlinedButton(onPressed:busy?null:()=>pick(false),child:Text(_allowanceDate(to)??tr(c,'Effective to (optional)','سارية حتى (اختياري)'))),if(to!=null)TextButton(onPressed:busy?null:()=>setState(()=>to=null),child:Text(tr(c,'Clear end','إلغاء النهاية')))]),
    TextField(controller:reference,enabled:!busy,maxLength:160,decoration:InputDecoration(labelText:tr(c,'Contractual reference','المرجع التعاقدي'))),
    TextField(controller:basis,enabled:!busy,maxLength:4000,maxLines:3,decoration:InputDecoration(labelText:tr(c,'Eligible works and calculation basis','الأعمال المستحقة وأساس الحساب والاستثناءات'))),
    OutlinedButton.icon(onPressed:busy?null:()async{final d=await showDialog<Map<String,dynamic>>(context:c,builder:(_)=>_DocumentSearch(api:widget.api,token:widget.token,org:widget.org));if(mounted&&d!=null)setState(()=>doc=d);},icon:const Icon(Icons.attach_file),label:Text(doc?['filename']?.toString()??tr(c,'Rule evidence','مستند القاعدة'))),
    Text(tr(c,'A recorded rule is immutable. Overlapping same-level rules are rejected; future rule replacement is not yet supported.','القاعدة المسجلة ثابتة. القواعد المتداخلة لنفس النوع والمستوى مرفوضة، واستبدال القواعد لاحقًا لم يُفعّل بعد.')),
  ]))),actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(c),child:Text(tr(c,'Close','إغلاق'))),FilledButton(onPressed:busy||uncertain?null:save,child:Text(tr(c,'Record rule','حفظ القاعدة')))]));
}

class _ClaimAllowanceDialog extends StatefulWidget{
  const _ClaimAllowanceDialog({required this.api,required this.token,required this.org,required this.id});
  final ContractsApi api;
  final String token,org,id;
  @override
  State<_ClaimAllowanceDialog> createState()=>_ClaimAllowanceDialogState();
}
class _ClaimAllowanceDialogState extends State<_ClaimAllowanceDialog>{
  final base=TextEditingController(),other=TextEditingController(text:'0'),otherReason=TextEditingController(),reason=TextEditingController();
  final bases={for(final k in ['outside_scope','inflation'])k:TextEditingController()};
  final evidence={for(final k in ['outside_scope','inflation'])k:TextEditingController()};
  final rules=<String,String?>{},dates=<String,DateTime?>{};
  Map<String,dynamic>? data,doc,report;
  Map<String,Object?>? pending;
  bool busy=true,uncertain=false;
  String? error;
  String get path=>'claims/${widget.id}/allowances';
  @override
  void initState(){super.initState();load();}
  @override
  void dispose(){for(final x in [base,other,otherReason,reason,...bases.values,...evidence.values])x.dispose();super.dispose();}
  Future<void> load()async{
    setState((){busy=true;data=null;report=null;pending=null;error=null;});
    try{
      final r=await widget.api.request(widget.token,widget.org,path) as Map<String,dynamic>;
      if(!mounted)return;
      final latest=r['latest_review']?['snapshot'] as Map?;
      base.text=latest?['base_work']?.toString()??'';
      other.text=latest?['other_adjustments']?.toString()??'0';
      otherReason.text=latest?['other_adjustments_reason']?.toString()??'';
      reason.clear();rules.clear();dates.clear();doc=null;
      for(final k in bases.keys){bases[k]!.clear();evidence[k]!.clear();}
      for(final x in (latest?['components'] as List?)??[]){final k=x['kind'].toString();if(bases.containsKey(k)){rules[k]=x['rule_id'].toString();bases[k]!.text=x['eligible_base'].toString();evidence[k]!.text=x['basis_evidence'].toString();dates[k]=DateTime.tryParse(x['effective_date'].toString());}}
      setState((){data=r;uncertain=false;});
    }catch(_){if(mounted)setState(()=>error=tr(context,'Could not load allowance review','تعذر تحميل مراجعة العلاوات'));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> date(String k)async{
    final d=await showDatePicker(context:context,initialDate:dates[k]??DateTime.tryParse(data?['period_end']?.toString()??'')??DateTime.now(),firstDate:DateTime(1900),lastDate:DateTime(2200));
    if(mounted&&d!=null)setState(()=>dates[k]=d);
  }
  Future<void> preview()async{
    if(data==null||doc==null||reason.text.trim().isEmpty||!_allowanceMoney(base.text)||!_allowanceMoney(other.text,signed:true)||((double.tryParse(other.text.trim())??0)!=0&&otherReason.text.trim().isEmpty)){
      setState(()=>error=tr(context,'Record base work, other adjustments, evidence and reason.','سجل قيمة الأعمال والتعديلات الأخرى والمستند والسبب.'));return;
    }
    final entries=<Map<String,Object?>>[];
    for(final k in bases.keys){
      if(rules[k]==null)continue;
      if(!_allowanceMoney(bases[k]!.text)||dates[k]==null||evidence[k]!.text.trim().isEmpty){setState(()=>error=tr(context,'Each selected allowance needs an eligible base, work date and basis evidence.','كل علاوة مختارة تحتاج أساسًا مؤهلًا وتاريخ أعمال ومرجعًا.'));return;}
      entries.add({'rule_id':rules[k],'eligible_base':bases[k]!.text.trim(),'effective_date':_allowanceDate(dates[k]),'basis_evidence':evidence[k]!.text.trim()});
    }
    final body=<String,Object?>{'expected_revision':data!['revision'],'base_work':base.text.trim(),'other_adjustments':other.text.trim(),'other_adjustments_reason':otherReason.text.trim().isEmpty?null:otherReason.text.trim(),'entries':entries,'document_id':doc!['id'],'reason':reason.text.trim()};
    setState((){busy=true;error=null;});
    try{final r=await widget.api.request(widget.token,widget.org,'$path/preview',body:body,post:true) as Map<String,dynamic>;if(mounted)setState((){report=r;pending=body;});}
    catch(_){if(mounted)setState(()=>error=tr(context,'Review rejected. Check parent rules, eligible base, work period and outside-scope assessment.','تعذرت المطابقة. راجع القواعد وأساس الحساب وفترة الأعمال وتقييم خارج النطاق.'));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> save()async{
    if(pending==null||report?['balanced']!=true)return;
    setState(()=>busy=true);
    try{await widget.api.request(widget.token,widget.org,path,body:{...pending!,'review_token':report!['review_token']},post:true);if(mounted)await load();}
    catch(_){if(mounted)setState((){uncertain=true;report=null;pending=null;error=tr(context,'Save not confirmed. Refresh before retrying.','لم يتأكد الحفظ. حدّث البيانات قبل المحاولة.');});}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Widget summary(BuildContext c,Map r)=>SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    for(final x in r['components'] as List)ListTile(contentPadding:EdgeInsets.zero,title:Text(_allowanceName(c,x['kind'])),subtitle:Text('${x['eligible_base']} × ${x['percent']}% · ${x['reference']}'),trailing:Text(x['amount'].toString())),
    for(final x in [[tr(c,'Base work','قيمة الأعمال الأصلية'),r['base_work']],[tr(c,'Other adjustments','تعديلات أخرى'),r['other_adjustments']],[tr(c,'Allowance total','إجمالي العلاوات'),r['allowance_total']],[tr(c,'Recorded net','القيمة المسجلة قبل الضريبة'),r['recorded_net']],[tr(c,'Calculated net','القيمة المحسوبة قبل الضريبة'),r['reconciled_net']],[tr(c,'Difference','فرق المطابقة'),r['difference']]])Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Row(children:[Expanded(child:Text(x[0].toString())),Text(x[1].toString(),textDirection:TextDirection.ltr)])),
    Text(r['balanced']==true?tr(c,'Balanced — no financial posting','مطابق — دون ترحيل مالي'):tr(c,'Unbalanced — cannot save','غير مطابق — لا يمكن الحفظ'),style:TextStyle(color:r['balanced']==true?Theme.of(c).colorScheme.primary:Theme.of(c).colorScheme.error)),
  ]));
  @override
  Widget build(BuildContext c){
    final r=data, latest=r?['latest_review']?['snapshot'] as Map?;
    final editable=r!=null&&r['net_value']!=null&&r['status']!='cancelled'&&!uncertain;
    final theme=Theme.of(c);
    return PopScope(canPop:!busy,child:Dialog(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:760,maxHeight:800),child:Column(children:[
      Padding(padding:const EdgeInsets.all(16),child:Row(children:[Expanded(child:Text(tr(c,'Allowance reconciliation','مطابقة علاوات المستخلص'),style:theme.textTheme.titleLarge)),IconButton(onPressed:busy?null:load,icon:const Icon(Icons.refresh)),IconButton(onPressed:busy?null:()=>Navigator.pop(c),icon:const Icon(Icons.close))])),
      if(busy)const LinearProgressIndicator(),
      if(error!=null)Padding(padding:const EdgeInsets.all(8),child:Text(error!,style:TextStyle(color:theme.colorScheme.error))),
      Expanded(child:r==null?const SizedBox():ListView(padding:const EdgeInsets.all(16),children:[
        Text(tr(c,'Recorded pre-tax value: ${r['net_value']??'—'} ${r['currency']}','القيمة المسجلة قبل الضريبة: ${r['net_value']??'—'} ${r['currency']}')),
        Text(tr(c,'Work period: ${r['period_start']??'—'} — ${r['period_end']??'—'}','فترة الأعمال: ${r['period_start']??'—'} — ${r['period_end']??'—'}')),
        Text(tr(c,'Reconciliation only; no increase to claim, PO or contract totals.','مطابقة فقط؛ لا زيادة على قيمة المستخلص أو التكليف أو العقد.')),
        if(latest!=null)...[Text(r['review_current']==true?tr(c,'Last recorded reconciliation','آخر مطابقة مسجلة'):tr(c,'Historical reconciliation — source changed','مطابقة تاريخية — البيانات تغيرت')),summary(c,latest)],
        if(report!=null)...[
          Text(tr(c,'Proposed reconciliation','المطابقة المقترحة'),style:theme.textTheme.titleMedium),summary(c,report!),
          Wrap(spacing:8,children:[OutlinedButton(onPressed:busy?null:()=>setState((){report=null;pending=null;}),child:Text(tr(c,'Edit','تعديل'))),FilledButton(onPressed:busy||report!['balanced']!=true?null:save,child:Text(tr(c,'Confirm review','تأكيد المطابقة')))]),
        ]else if(editable)...[
          const Divider(),
          TextField(controller:base,enabled:!busy,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:tr(c,'Base work before allowances','قيمة الأعمال قبل العلاوات'))),
          for(final k in bases.keys)...[
            const SizedBox(height:12),
            Text(_allowanceName(c,k),style:theme.textTheme.titleMedium),
            if(k=='outside_scope'&&r['scope_assessment']!='outside')Text(tr(c,'Outside-scope assessment not recorded for this PO.','لم يسجل تقييم خارج النطاق لهذا التكليف.')),
            DropdownButtonFormField<String>(isExpanded:true,initialValue:rules[k]??'',items:[DropdownMenuItem(value:'',child:Text(tr(c,'Not selected','غير مطبقة'))),for(final x in (r['rules'] as List).where((x)=>x['kind']==k))DropdownMenuItem(value:x['id'].toString(),child:Text('${_allowanceLevel(c,x)} · ${x['percent']}% · ${x['reference']}',overflow:TextOverflow.ellipsis))],onChanged:busy?null:(v)=>setState(()=>rules[k]=v==''?null:v)),
            if(rules[k]!=null)...[
              TextField(controller:bases[k],enabled:!busy,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:tr(c,'Eligible pre-tax base','أساس الأعمال المستحقة قبل الضريبة'))),
              OutlinedButton(onPressed:busy?null:()=>date(k),child:Text(_allowanceDate(dates[k])??tr(c,'Applicable work date','تاريخ الأعمال الخاضعة'))),
              TextField(controller:evidence[k],enabled:!busy,maxLength:4000,maxLines:2,decoration:InputDecoration(labelText:tr(c,'Basis evidence and eligible items','مرجع أساس الحساب والبنود المستحقة'))),
            ],
          ],
          TextField(controller:other,enabled:!busy,keyboardType:const TextInputType.numberWithOptions(decimal:true,signed:true),decoration:InputDecoration(labelText:tr(c,'Other signed pre-tax adjustments','تعديلات أخرى قبل الضريبة (+ / −)'))),
          TextField(controller:otherReason,enabled:!busy,maxLength:4000,decoration:InputDecoration(labelText:tr(c,'Explanation of other adjustments','توضيح التعديلات الأخرى'))),
          OutlinedButton.icon(onPressed:busy?null:()async{final d=await showDialog<Map<String,dynamic>>(context:c,builder:(_)=>_DocumentSearch(api:widget.api,token:widget.token,org:widget.org));if(mounted&&d!=null)setState(()=>doc=d);},icon:const Icon(Icons.attach_file),label:Text(doc?['filename']?.toString()??tr(c,'Claim allowance evidence','مستند علاوات المستخلص'))),
          TextField(controller:reason,enabled:!busy,maxLength:4000,maxLines:2,decoration:InputDecoration(labelText:tr(c,'Review reason','سبب المراجعة'))),
          FilledButton(onPressed:busy?null:preview,child:Text(tr(c,'Review reconciliation','مراجعة المطابقة'))),
        ]else if(r['net_value']==null)Text(tr(c,'Record a known pre-tax value first.','سجل القيمة قبل الضريبة أولًا.')),
      ])),
    ]))));
  }
}


class _PredictiveDialog extends StatefulWidget{
  const _PredictiveDialog({required this.api,required this.token,required this.org});
  final ContractsApi api;
  final String token,org;
  @override
  State<_PredictiveDialog> createState()=>_PredictiveDialogState();
}
class _PredictiveDialogState extends State<_PredictiveDialog>{
  Map<String,dynamic>? data;
  bool busy=true,failed=false;
  String selected='financial';
  @override
  void initState(){super.initState();load();}
  Future<void> load()async{
    setState((){busy=true;failed=false;data=null;});
    try{
      final r=await widget.api.request(widget.token,widget.org,'predictive-insights') as Map<String,dynamic>;
      if(mounted)setState(()=>data=r);
    }catch(_){if(mounted)setState(()=>failed=true);}
    finally{if(mounted)setState(()=>busy=false);}
  }
  String stateLabel(BuildContext c,String v)=>tr(c,const {
    'scenario_available':'Scenario available','limit_reached':'Limit reached','limit_unknown':'Limit unknown',
    'history_incomplete':'Incomplete history','insufficient_history':'Insufficient history','basis_unknown':'Financial basis incompatible',
    'catalog_missing':'POs without items','coverage_incomplete':'Incomplete quantity coverage'
  }[v]??v,const {
    'scenario_available':'سيناريو متاح','limit_reached':'الحد مستنفد بالفعل','limit_unknown':'الحد غير معروف',
    'history_incomplete':'تاريخ أو قيمة ناقصة','insufficient_history':'بيانات تاريخية غير كافية','basis_unknown':'الأساس المالي غير قابل للمقارنة',
    'catalog_missing':'تكليفات بلا بنود','coverage_incomplete':'مراجعة الكميات غير مكتملة'
  }[v]??v);
  Future<void> open(Map r,bool quantities)async{
    final id=r['work_order_id'] as String;
    await showDialog<void>(context:context,builder:(_)=>quantities
      ?_QuantityWorkspace(api:widget.api,token:widget.token,org:widget.org,id:id,isClaim:false)
      :_PoDetail(api:widget.api,token:widget.token,org:widget.org,id:id));
    if(mounted)await load();
  }
  Widget scenarioCard(BuildContext c,Map r,bool quantities){
    final theme=Theme.of(c), reached=r['state']=='limit_reached';
    final unit=quantities?r['unit'].toString():r['currency'].toString();
    final date=r['date_to_limit'];
    final days=r['days_to_limit'] as int?;
    final color=reached||(days!=null&&days<=30)?theme.colorScheme.error:days!=null&&days<=90?theme.colorScheme.tertiary:theme.colorScheme.primary;
    return Card(elevation:0,child:ExpansionTile(
      leading:Icon(reached?Icons.error_outline:Icons.timeline,color:color),
      title:Text(quantities?"${r['number']} · ${r['code']}":tr(c,"Work order ${r['number']}","أمر تكليف ${r['number']}")),
      subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(reached?tr(c,'Limit already reached','الحد مستنفد بالفعل'):date!=null?tr(c,"Conditional date: $date · $days days","تاريخ مشروط: $date · $days يوم"):tr(c,'Beyond 365-day horizon','خارج أفق التوقع 365 يومًا'),style:TextStyle(color:color)),
        Text(tr(c,"Remaining: ${r['remaining']} $unit","المتبقي: ${r['remaining']} $unit")),
      ]),
      children:[Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        if(!quantities)Text(_basisLabel(c,r['amount_basis'] as String?)),
        Text(tr(c,"Current limit: ${r['limit']} $unit","الحد الحالي: ${r['limit']} $unit")),
        Text(tr(c,"Recorded consumption: ${r['consumed']} $unit","الاستهلاك المسجل: ${r['consumed']} $unit")),
        if(!reached)...[
          Text("${r['window_start']} — ${r['window_end']}"),
          Text(tr(c,"Average per day: ${r['daily_rate']} $unit","المتوسط اليومي: ${r['daily_rate']} $unit")),
          for(final m in r['monthly'] as List)Padding(padding:const EdgeInsets.symmetric(vertical:3),child:Row(children:[Expanded(child:Text(m['month'].toString())),Text("${m['value']} $unit",textDirection:TextDirection.ltr)])),
        ],
        TextButton.icon(onPressed:()=>open(r,quantities),icon:const Icon(Icons.arrow_forward),label:Text(quantities?tr(c,'Open quantity review','فتح تحليل الكميات'):tr(c,'Open work order','فتح أمر التكليف'))),
      ]))],
    ));
  }
  @override
  Widget build(BuildContext c){
    final d=data, theme=Theme.of(c);
    final quantities=selected=='quantities';
    final rows=(d?[selected] as List?)??[];
    final counts=(d?[quantities?'quantity_counts':'financial_counts'] as Map?)??{};
    return Dialog(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:860,maxHeight:820),child:Column(children:[
      Padding(padding:const EdgeInsets.all(16),child:Row(children:[Expanded(child:Text(tr(c,'Predictive intelligence','استشراف المخاطر'),style:theme.textTheme.titleLarge)),IconButton(onPressed:busy?null:load,icon:const Icon(Icons.refresh)),IconButton(onPressed:()=>Navigator.pop(c),icon:const Icon(Icons.close))])),
      if(busy)const LinearProgressIndicator(),
      if(failed)TextButton(onPressed:load,child:Text(tr(c,'Retry loading scenarios','إعادة تحميل السيناريوهات'))),
      Expanded(child:d==null?const SizedBox():ListView(padding:const EdgeInsets.all(16),children:[
        SignalPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(tr(c,'Conditional scenarios, not promises','سيناريوهات مشروطة وليست مواعيد مؤكدة'),style:theme.textTheme.titleMedium),
          Text(tr(c,'Only issued POs under active contracts. Based on recorded claim dates and the previous three complete positive months; current month is excluded from the rate, included in the balance. No execution or cash forecast.','التكليفات الصادرة في العقود السارية فقط. حسب تاريخ المستخلص المسجل وآخر ثلاثة شهور كاملة ذات استهلاك موجب. الشهر الجاري يدخل الرصيد لا المتوسط. ليس توقعًا للتنفيذ أو الصرف.')),
          Text(tr(c,"Eligible work orders: ${d['eligible_order_count']}","تكليفات في نطاق التحليل: ${d['eligible_order_count']}")),
        ])),
        const SizedBox(height:12),
        Wrap(spacing:8,runSpacing:8,children:[
          for(final entry in [('financial',tr(c,'Financial limits','الحدود المالية')),('quantities',tr(c,'Quantity limits','حدود الكميات')),('stages',tr(c,'Workflow bottlenecks','اختناقات الاعتماد'))])
            ChoiceChip(label:Text(entry.$2),selected:selected==entry.$1,onSelected:(_)=>setState(()=>selected=entry.$1)),
        ]),
        const SizedBox(height:12),
        if(selected=='stages')...[
          Text(tr(c,'Current workload, not predicted completion time','التكدس الحالي، وليس توقعًا لموعد الانتهاء'),style:theme.textTheme.titleMedium),
          for(final r in rows)Card(elevation:0,child:ListTile(
            title:Text(r['name'].toString()),
            subtitle:Text(tr(c,"Open: ${r['open_count']} · Target: ${r['target_days']??'—'} days · Longest: ${r['longest_days']??'—'}","مفتوح: ${r['open_count']} · المستهدف: ${r['target_days']??'—'} يوم · أطول مدة: ${r['longest_days']??'—'}")),
            trailing:Text(tr(c,"Overdue ${r['overdue_count']}","متأخر ${r['overdue_count']}"),style:TextStyle(color:r['overdue_count']>0?theme.colorScheme.error:theme.colorScheme.primary)),
          )),
        ]else...[
          Text(tr(c,'Data readiness','جاهزية البيانات'),style:theme.textTheme.titleMedium),
          for(final e in counts.entries)Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Row(children:[Expanded(child:Text(stateLabel(c,e.key.toString()))),Text(e.value.toString())])),
          if(rows.isEmpty)SignalPanel(child:Text(tr(c,'No eligible scenarios or reached limits in recorded data. Review missing history and coverage.','لا توجد سيناريوهات مؤهلة أو حدود مستنفدة في البيانات المسجلة. راجع التاريخ والتغطية الناقصة.'))),
          if(quantities)Text(tr(c,'Quantity scenarios require a certified PO catalog, complete latest reviews and documented tolerance.','سيناريوهات الكميات تتطلب مقايسة مؤكدة الاكتمال ومراجعة كاملة ونسبة سماح موثقة.')),
          for(final r in rows)scenarioCard(c,r as Map,quantities),
          if((d[quantities?'quantity_result_count':'financial_result_count'] as int)>rows.length)Text(tr(c,'Showing the first 20 results ordered by limit status and earliest scenario date.','عرض أول 20 نتيجة حسب استنفاد الحد وأقرب تاريخ مشروط.')),
        ],
        Text(tr(c,"As of ${d['as_of']}","وقت التحليل: ${d['as_of']}"),style:theme.textTheme.labelSmall),
      ])),
    ])));
  }
}


// Shared register presentation. No financial aggregation or lifecycle inference.
class _CommercialCards extends StatelessWidget {
  const _CommercialCards({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context)=>LayoutBuilder(builder:(context,constraints){
    final two=constraints.maxWidth>=780&&MediaQuery.textScalerOf(context).scale(14)<=20;
    final width=two?(constraints.maxWidth-12)/2:constraints.maxWidth;
    return Wrap(spacing:12,runSpacing:12,children:[
      for(final child in children)SizedBox(width:width,child:child),
    ]);
  });
}

class _CommercialCard extends StatelessWidget {
  const _CommercialCard({super.key,required this.number,required this.title,required this.contextLabel,
    required this.status,required this.tone,required this.valueLabel,required this.value,
    required this.basis,required this.details,required this.onTap});
  final String number,title,contextLabel,status,valueLabel,value,basis;
  final SignalTone tone;
  final List<Widget> details;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context){
    final theme=Theme.of(context),colors=theme.colorScheme;
    return Card(margin:EdgeInsets.zero,elevation:0,shape:RoundedRectangleBorder(
      borderRadius:BorderRadius.circular(10),side:BorderSide(color:colors.outlineVariant)),
      child:InkWell(onTap:onTap,borderRadius:BorderRadius.circular(10),child:Padding(
        padding:const EdgeInsets.all(16),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[Expanded(child:Text(number,style:theme.textTheme.labelLarge)),Icon(Icons.arrow_forward_ios,size:14,color:colors.onSurfaceVariant)]),
          const SizedBox(height:8),
          Text(title,style:theme.textTheme.titleMedium?.copyWith(fontWeight:FontWeight.w700)),
          Text(contextLabel,style:theme.textTheme.bodySmall),
          const SizedBox(height:8),
          SignalStatus(label:status,tone:tone),
          const Divider(height:24),
          Text(valueLabel,style:theme.textTheme.labelMedium),
          Text(value,textDirection:TextDirection.ltr,style:theme.textTheme.headlineSmall?.copyWith(color:colors.primary,fontWeight:FontWeight.w600)),
          Text(basis,style:theme.textTheme.bodySmall),
          if(details.isNotEmpty)...[
            const SizedBox(height:10),
            for(final detail in details)Padding(padding:const EdgeInsets.only(bottom:4),child:detail),
          ],
        ]),
      )),
    );
  }
}
