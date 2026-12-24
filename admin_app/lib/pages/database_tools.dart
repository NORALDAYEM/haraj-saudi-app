part of 'database.dart';

// ───────────────────────── التقارير ─────────────────────────

const _buckets = {'day': 'يوم', 'month': 'شهر', 'year': 'سنة'};
const _periods = {'0': 'كل المدة', '7': 'آخر 7 أيام', '30': 'آخر 30 يوماً', '90': 'آخر 90 يوماً', '365': 'آخر سنة'};

Map<String, dynamic> _byId(Object? list, Object? id) => asMapList(list).firstWhere((x) => x['id'] == id, orElse: () => <String, dynamic>{});

String _amount(Object? v) => v is num ? ltr(fmtNum(v is int || v == v.roundToDouble() ? v.round() : double.parse(v.toStringAsFixed(2)))) : '—';

/// تقارير من أي جدول يملك المشرف صلاحيته: يحسبها الخادم، ولا تُجمع أرقامها هنا.
class DatabaseReportsPage extends StatefulWidget {
  final AdminSession session;
  const DatabaseReportsPage({super.key, required this.session});

  @override
  State<DatabaseReportsPage> createState() => _DatabaseReportsPageState();
}

class _DatabaseReportsPageState extends State<DatabaseReportsPage> {
  final _key = GlobalKey<LoaderState>();

  AdminSession get _s => widget.session;

  Future<void> _create(Map<String, dynamic> d) async {
    final spec = await Navigator.of(context).push(MaterialPageRoute<Map<String, dynamic>>(
      builder: (_) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(appBar: AppBar(title: const Text('تقرير جديد')), body: SafeArea(child: _ReportForm(data: d)))),
    ));
    if (spec == null || !mounted) return;
    _show(spec, 'نتيجة التقرير', d);
  }

  Future<void> _show(Map<String, dynamic> spec, String title, Map<String, dynamic> d) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(appBar: AppBar(title: Text(title)), body: SafeArea(child: _ReportResult(session: _s, spec: spec, data: d)))),
    ));
    if (mounted) await _key.currentState?.reload();
  }

  Future<void> _delete(Map<String, dynamic> r) async {
    if (!await confirm(context, 'حذف التقرير «${r['label']}»؟', 'يُحذف التقرير فقط، وتبقى السجلات كما هي.', ok: 'حذف', danger: true) || !mounted) return;
    final ok = await runAction(context, _s, () => _s.api.delete('$_api/reports/${r['id']}'), success: 'حُذف التقرير');
    if (ok && mounted) await _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Loader(
        key: _key,
        session: _s,
        load: () => _s.api.get('$_api/reports'),
        builder: (context, d, reload) {
          final reports = asMapList(d['reports']);
          return ListView(padding: const EdgeInsets.all(14), children: [
            const Text('اختر جدولاً وطريقة الحساب، فيحسبها الخادم من سجلاتك الحالية. مثال: مجموع العملات المصروفة في كل قسم.', style: _muted),
            const SizedBox(height: 10),
            FilledButton.icon(onPressed: () => _create(d), icon: const Icon(Icons.add_chart_rounded), label: const Text('تقرير جديد')),
            const SectionHeader('التقارير المحفوظة'),
            if (reports.isEmpty) const Text('لا توجد تقارير محفوظة.', style: _muted),
            for (final r in reports)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.bar_chart_rounded, color: AdminColors.gold),
                  title: Text('${r['label']}', style: _strong),
                  subtitle: Text(_describe(r, d)),
                  onTap: () => _show(r, '${r['label']}', d),
                  trailing: _s.can('database.design') ? IconButton(tooltip: 'حذف التقرير', onPressed: () => _delete(r), icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger)) : null,
                ),
              ),
          ]);
        },
      );
}

String _describe(Map<String, dynamic> r, Map<String, dynamic> d) {
  final t = _byId(d['tables'], r['table']);
  String col(Object? id) => '${_byId(t['columns'], id)['label'] ?? id}';
  final filters = asMapList(r['filters']).length;
  return [
    '${t['label'] ?? r['tableLabel'] ?? ''}',
    '${asMap(d['metrics'])[r['metric']]}${'${r['column'] ?? ''}'.isEmpty ? '' : ': ${col(r['column'])}'}',
    if ('${r['group'] ?? ''}'.isNotEmpty) 'حسب ${col(r['group'])}${'${r['bucket'] ?? ''}'.isEmpty ? '' : ' (${_buckets[r['bucket']]})'}',
    if (r['days'] is num && r['days'] != 0) _periods['${r['days']}'] ?? 'آخر ${r['days']} يوماً',
    if (filters > 0) 'الشروط: $filters',
  ].join(' • ');
}

class _Filter {
  String? column;
  String op = 'eq';
  Object? value;
  final text = TextEditingController();
}

class _ReportForm extends StatefulWidget {
  final Map<String, dynamic> data;
  const _ReportForm({required this.data});

  @override
  State<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<_ReportForm> {
  String? _table, _column, _error;
  String _group = '', _bucket = 'day', _metric = 'count', _days = '0';
  final List<_Filter> _filters = [];
  final List<_Filter> _removed = [];

  @override
  void dispose() {
    for (final f in [..._filters, ..._removed]) {
      f.text.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> get _def => _byId(widget.data['tables'], _table);
  Map<String, String> _cols(bool Function(Map<String, dynamic>) ok) => {for (final c in asMapList(_def['columns'])) if (ok(c)) '${c['id']}': '${c['label']}'};
  String _type(String? id) => '${_byId(_def['columns'], id)['type'] ?? ''}';

  void _ok() {
    String? error;
    final filters = <Map<String, dynamic>>[];
    for (final f in _filters) {
      if (f.column == null) error = 'اختر خانة لكل شرط.';
      final open = f.op == 'empty' || f.op == 'filled';
      final value = const ['bool', 'time', 'choice'].contains(_type(f.column)) ? f.value : const ['int', 'num'].contains(_type(f.column)) ? toLatinDigits(f.text.text.trim()) : f.text.text.trim();
      if (!open && (value == null || value == '')) error ??= 'اكتب قيمة لكل شرط.';
      filters.add({'column': f.column, 'op': f.op, if (!open) 'value': value});
    }
    if (_metric != 'count' && _column == null) error = 'اختر الخانة الرقمية.';
    if (_table == null) error = 'اختر الجدول.';
    if (error != null) return setState(() => _error = error);
    Navigator.pop(context, <String, dynamic>{
      'table': _table,
      'group': _group,
      if (_type(_group) == 'time') 'bucket': _bucket,
      'metric': _metric,
      if (_metric != 'count') 'column': _column,
      'days': int.parse(_days),
      'filters': filters,
    });
  }

  Widget _value(_Filter f) {
    final type = _type(f.column);
    if (type == 'bool') return _pick('القيمة', f.value == null ? null : '${f.value}', const {'true': 'نعم', 'false': 'لا'}, (v) => setState(() => f.value = v == 'true'));
    if (type == 'choice') return _pick('القيمة', f.value as String?, {for (final o in _byId(_def['columns'], f.column)['options'] as List? ?? const []) '$o': '$o'}, (v) => setState(() => f.value = v));
    if (type == 'time') {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('التاريخ'),
        subtitle: Text(f.value == null ? 'لم يُحدد' : fmtDate(f.value)),
        trailing: const Icon(Icons.event_rounded),
        onTap: () async {
          final now = DateTime.now();
          final d = await showDatePicker(context: context, initialDate: now, firstDate: DateTime(2020), lastDate: DateTime(now.year + 5));
          // «حتى» تشمل اليوم المختار كاملاً.
          if (d != null && mounted) setState(() => f.value = (f.op == 'lte' ? d.add(const Duration(hours: 23, minutes: 59, seconds: 59)) : d).toUtc().toIso8601String());
        },
      );
    }
    return TextField(
      controller: f.text,
      keyboardType: const ['int', 'num'].contains(type) ? const TextInputType.numberWithOptions(decimal: true, signed: true) : null,
      decoration: InputDecoration(labelText: 'القيمة', helperText: type == 'link' ? 'معرّف السجل المرتبط' : null),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ops = asMap(widget.data['ops']);
    return ListView(padding: const EdgeInsets.all(14), children: [
      _pick(
          'الجدول',
          _table,
          _tableNames(asMapList(widget.data['tables'])),
          (v) => setState(() {
                _table = v;
                _group = '';
                _column = null;
                _days = '0';
                _removed.addAll(_filters);
                _filters.clear();
              })),
      if (_table != null) ...[
        const SizedBox(height: 12),
        _pick('الحساب', _metric, {for (final e in asMap(widget.data['metrics']).entries) e.key: '${e.value}'}, (v) => setState(() => _metric = v ?? 'count')),
        if (_metric != 'count') ...[
          const SizedBox(height: 12),
          _pick('الخانة الرقمية', _column, _cols((c) => c['type'] == 'int' || c['type'] == 'num'), (v) => setState(() => _column = v)),
        ],
        const SizedBox(height: 12),
        _pick('قسّم النتيجة حسب', _group, {'': 'بلا تقسيم', ..._cols((c) => c['type'] != 'num' && c['id'] != 'id')}, (v) => setState(() => _group = v ?? '')),
        if (_type(_group) == 'time') ...[
          const SizedBox(height: 12),
          _pick('كل', _bucket, _buckets, (v) => setState(() => _bucket = v ?? 'day')),
        ],
        if (_def['hasTime'] == true) ...[
          const SizedBox(height: 12),
          _pick('المدة', _days, _periods, (v) => setState(() => _days = v ?? '0')),
        ],
        SectionHeader('الشروط', trailing: _filters.length >= 5 ? null : TextButton.icon(onPressed: () => setState(() => _filters.add(_Filter())), icon: const Icon(Icons.filter_alt_rounded), label: const Text('شرط جديد'))),
        for (final f in _filters)
          Card(
            key: ObjectKey(f),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(children: [
                Row(children: [
                  Expanded(
                    child: _pick(
                        'خانة الشرط',
                        f.column,
                        _cols((c) => true),
                        (v) => setState(() {
                              f.column = v;
                              f.op = '${(_byId(_def['columns'], v)['ops'] as List).first}';
                              f.value = null;
                            })),
                  ),
                  IconButton(
                    tooltip: 'حذف الشرط',
                    onPressed: () => setState(() {
                      _filters.remove(f);
                      _removed.add(f);
                    }),
                    icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger),
                  ),
                ]),
                if (f.column != null) ...[
                  const SizedBox(height: 8),
                  _pick(
                      'المقارنة',
                      f.op,
                      {for (final o in _byId(_def['columns'], f.column)['ops'] as List) '$o': '${ops[o]}'},
                      (v) => setState(() {
                            f.op = v ?? f.op;
                            if (_type(f.column) == 'time') f.value = null;
                          })),
                  if (f.op != 'empty' && f.op != 'filled') ...[const SizedBox(height: 8), _value(f)],
                ],
              ]),
            ),
          ),
      ],
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: const TextStyle(color: AdminColors.danger))),
      const SizedBox(height: 14),
      FilledButton.icon(onPressed: _ok, icon: const Icon(Icons.play_arrow_rounded), label: const Text('عرض النتيجة')),
    ]);
  }
}

class _ReportResult extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> spec;
  final Map<String, dynamic> data;
  const _ReportResult({required this.session, required this.spec, required this.data});

  @override
  State<_ReportResult> createState() => _ReportResultState();
}

class _ReportResultState extends State<_ReportResult> {
  final _name = TextEditingController();
  late bool _saved = widget.spec['id'] != null;

  AdminSession get _s => widget.session;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().length < 2) return showMsg(context, 'اكتب اسم التقرير.', error: true);
    final ok = await runAction(context, _s, () => _s.api.post('$_api/reports', {...widget.spec, 'label': _name.text.trim()}), success: 'حُفظ التقرير');
    if (ok && mounted) setState(() => _saved = true);
  }

  String _keyLabel(Map<String, dynamic> r, String type) {
    if (r['key'] == null) return 'غير محدد';
    if ('${r['label'] ?? ''}'.isNotEmpty) return '${r['label']}';
    if (type == 'bool') return r['key'] == 'true' ? 'نعم' : 'لا';
    return const ['time', 'link'].contains(type) ? ltr(r['key']) : '${r['key']}';
  }

  @override
  Widget build(BuildContext context) => Loader(
        session: _s,
        load: () => _s.api.post('$_api/reports/run', widget.spec),
        builder: (context, d, reload) {
          final rows = asMapList(d['rows']);
          final type = '${_byId(_byId(widget.data['tables'], widget.spec['table'])['columns'], widget.spec['group'])['type'] ?? ''}';
          final top = rows.fold<double>(0, (a, r) => r['value'] is num && (r['value'] as num).abs() > a ? (r['value'] as num).abs().toDouble() : a);
          return ListView(padding: const EdgeInsets.all(14), children: [
            Text(_describe(widget.spec, widget.data), style: _muted),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                title: Text(_amount(d['total']), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
                subtitle: Text('${asMap(widget.data['metrics'])[widget.spec['metric']]} • من ${fmtNum(d['records'])} سجل'),
              ),
            ),
            if (rows.isNotEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(children: [
                    for (final r in rows)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Row(children: [
                            Expanded(child: Text(_keyLabel(r, type), overflow: TextOverflow.ellipsis)),
                            const SizedBox(width: 8),
                            Text(_amount(r['value']), style: _strong),
                          ]),
                          const SizedBox(height: 4),
                          LinearProgressIndicator(
                            value: top == 0 || r['value'] is! num ? 0 : (r['value'] as num).abs() / top,
                            minHeight: 6,
                            borderRadius: BorderRadius.circular(6),
                            color: r['value'] is num && (r['value'] as num) < 0 ? AdminColors.danger : AdminColors.primary,
                          ),
                        ]),
                      ),
                  ]),
                ),
              ),
            if (d['groups'] is num && (d['groups'] as num) > rows.length) Text('المعروض ${fmtNum(rows.length)} من ${fmtNum(d['groups'])}.', style: _muted),
            if (rows.isNotEmpty)
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: [for (final r in rows) '${r['key'] == null ? 'غير محدد' : '${r['label'] ?? ''}'.isNotEmpty ? r['label'] : r['key']}\t${r['value'] ?? ''}'].join('\n')));
                  if (context.mounted) showMsg(context, 'نُسخت النتيجة. الصقها في جدول Excel أو Google Sheets.');
                },
                icon: const Icon(Icons.copy_rounded),
                label: const Text('نسخ النتيجة'),
              ),
            if (!_saved && _s.can('database.design')) ...[
              const SectionHeader('حفظ التقرير'),
              TextField(controller: _name, maxLength: 60, decoration: const InputDecoration(labelText: 'اسم التقرير')),
              ActionButton(label: 'حفظ', icon: Icons.save_rounded, onPressed: _save),
            ],
          ]);
        },
      );
}

// ───────────────────────── الهيكل والصيانة ─────────────────────────

class DatabaseStructurePage extends StatefulWidget {
  final AdminSession session;
  const DatabaseStructurePage({super.key, required this.session});

  @override
  State<DatabaseStructurePage> createState() => _DatabaseStructurePageState();
}

class _DatabaseStructurePageState extends State<DatabaseStructurePage> {
  final _key = GlobalKey<LoaderState>();

  Future<void> _optimize() async {
    final ok = await runAction(context, widget.session, () => widget.session.api.post('$_api/optimize', {}), success: 'اكتملت الصيانة');
    if (ok && mounted) await _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Loader(
        key: _key,
        session: widget.session,
        load: () => widget.session.api.get('$_api/structure'),
        builder: (context, d, reload) {
          if (d['live'] != true) return ListView(padding: const EdgeInsets.all(14), children: const [Text('لم تُبنَ جداول PostgreSQL على هذا الخادم بعد.', style: _muted)]);
          Widget line(IconData icon, String title, String value) => ListTile(dense: true, leading: Icon(icon, color: AdminColors.gold), title: Text(title), trailing: Text(value, style: _strong));
          final error = '${d['error'] ?? ''}';
          return ListView(padding: const EdgeInsets.all(14), children: [
            if (error.isNotEmpty) Card(child: ListTile(leading: const Icon(Icons.report_problem_rounded, color: AdminColors.danger), title: const Text('لم تكتمل آخر ترقية', style: _strong), subtitle: Text('$error\nيعيد الخادم المحاولة مع المطابقة التالية.'))),
            const SectionHeader('ما تفرضه القاعدة'),
            Card(
              child: Column(children: [
                line(Icons.link_rounded, 'روابط مفعّلة', fmtNum(d['links'])),
                line(Icons.fingerprint_rounded, 'خانات لا تتكرر', fmtNum(d['unique'])),
                line(Icons.lock_rounded, 'جداول محمية من التعديل', fmtNum(d['guards'])),
                line(Icons.bolt_rounded, 'فهارس تسريع', fmtNum(d['indexes'])),
              ]),
            ),
            const SectionHeader('الصيانة'),
            Card(
              child: Column(children: [
                line(Icons.storage_rounded, 'حجم القاعدة', _size(d['bytes'])),
                line(Icons.memory_rounded, 'قراءات من الذاكرة', d['fromMemory'] == null ? '—' : '${fmtNum(d['fromMemory'])}%'),
                line(Icons.cleaning_services_rounded, 'صفوف قديمة تنتظر التنظيف', fmtNum(d['dead'])),
              ]),
            ),
            const Text('الصيانة تستعيد مساحة الصفوف القديمة وتحدّث إحصاءات البحث. لا تحذف أي سجل، ولا توقف التطبيق.', style: _muted),
            const SizedBox(height: 8),
            ActionButton(label: 'تشغيل الصيانة الآن', icon: Icons.auto_fix_high_rounded, onPressed: _optimize),
            if (d['optimizedAt'] != null) Text('آخر صيانة: ${fmtDate(d['optimizedAt'])}', style: _muted),
            const SectionHeader('الترقيات'),
            Card(
              child: Column(children: [
                for (final m in asMapList(d['migrations'])) ListTile(dense: true, leading: CircleAvatar(radius: 14, child: Text('${m['id']}')), title: Text('${m['label']}'), subtitle: Text(fmtDate(m['at']))),
              ]),
            ),
          ]);
        },
      );
}
