import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../control_kit.dart' show toLatinDigits;
import '../session.dart';
import '../ui.dart';
import 'control_center.dart';

part 'database_tools.dart';

/// قسم قاعدة البيانات: كل الأرقام والسجلات من الخادم (`backend/database.js`).

const _api = '/api/admin/database';
const _muted = TextStyle(color: AdminColors.muted, fontSize: 12.5, height: 1.5);
const _strong = TextStyle(fontWeight: FontWeight.w800);
const kDatabaseViewPermissions = ['database.view', 'database.browse', 'database.records'];

String _size(Object? v) {
  final n = v is num ? v : 0;
  if (n >= 1048576) return '${(n / 1048576).toStringAsFixed(1)} ميجا';
  return '${(n / 1024).ceil()} كيلو';
}

/// قيمة خانة كما تُعرض: اسم السجل المرتبط إن عُرف، والتاريخ بصيغة مقروءة.
String _show(Map<String, dynamic> col, Object? v, Map<String, dynamic> names) {
  if (v == null || '$v'.isEmpty) return '—';
  final name = asMap(names[col['id']])['$v'];
  if (name != null && '$name'.isNotEmpty) return '$name';
  return switch (col['type']) {
    'bool' => v == true ? 'نعم' : 'لا',
    'time' => fmtDate(v),
    'int' || 'num' => v is num ? fmtNum(v) : '$v',
    'link' => ltr(v),
    'json' => v is String ? v : jsonEncode(v),
    _ => col['id'] == 'id' || col['id'] == 'phone' ? ltr(v) : '$v',
  };
}

void _open(BuildContext context, String title, Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(appBar: AppBar(title: Text(title)), body: SafeArea(child: page))),
    ));

// ───────────────────────── الجداول والعلاقات ─────────────────────────

class DatabasePage extends StatefulWidget {
  final AdminSession session;
  const DatabasePage({super.key, required this.session});

  @override
  State<DatabasePage> createState() => _DatabasePageState();
}

class _DatabasePageState extends State<DatabasePage> {
  final _key = GlobalKey<LoaderState>();
  String _q = '';

  AdminSession get _s => widget.session;
  bool _busy = false;

  Future<void> _setSource(bool on) async {
    final ok = await confirm(
      context,
      on ? 'تشغيل التطبيق من الجداول؟' : 'العودة إلى المخزن الأساسي؟',
      on
          ? 'تُنقل كل الأقسام: المستخدمون والأرصدة والإعلانات والمحادثات والطلبات والإعدادات وغيرها.\n\nيقارن الخادم كل السجلات قبل الاعتماد، ولا يغيّر شيئاً إن وجد أي اختلاف. خذ نسخة دائمة قبل التشغيل.\n\nبعد التشغيل لا تستخدم Rollback في Render إلى إصدار أقدم قبل العودة إلى المخزن الأساسي من هنا، لأن الإصدارات القديمة لا تقرأ الجداول.'
          : 'تُكتب كل السجلات في المخزن الأساسي، وتبقى الجداول نسخة مترابطة منه.',
      ok: on ? 'تشغيل' : 'عودة',
      danger: on,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    await runAction(context, _s, () => _s.api.put('$_api/source', {'mode': on ? 'tables' : 'main'}), success: on ? 'التطبيق يعمل الآن من الجداول' : 'عاد التطبيق إلى المخزن الأساسي');
    if (!mounted) return;
    setState(() => _busy = false);
    _key.currentState?.reload();
  }

  /// من أين يقرأ التطبيق السجلات المالية عند تشغيله.
  Widget _source(Map<String, dynamic> x) {
    final on = x['mode'] == 'tables';
    final error = '${x['error'] ?? ''}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.hub_rounded, color: error.isNotEmpty ? AdminColors.gold : on ? AdminColors.primary : AdminColors.muted),
            const SizedBox(width: 10),
            Expanded(child: Text(on ? 'التطبيق يعمل من الجداول' : 'التطبيق يعمل من المخزن الأساسي', style: _strong)),
          ]),
          const SizedBox(height: 6),
          Text(
              error.isNotEmpty
                  ? 'تعذرت آخر كتابة في الجداول، فحُفظت البيانات كاملة في المخزن الأساسي. $error'
                  : on
                      ? '${fmtNum(x['sections'] as num? ?? 0)} قسماً تُقرأ وتُحفظ في جداولها، ويُكتب المتغير فقط. خارجها: ${(x['kept'] as List? ?? const []).join('، ')}.'
                      : 'كل البيانات في سجل واحد، والجداول نسخة مترابطة منه.',
              style: _muted),
          if (_s.profile?.isOwner ?? false) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _busy ? null : () => _setSource(!on),
              child: Text(_busy ? 'جارٍ المقارنة والحفظ…' : on ? 'العودة إلى المخزن الأساسي' : 'تشغيله من الجداول'),
            ),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Loader(
        key: _key,
        session: _s,
        load: () => _s.api.get(_api),
        builder: (context, d, reload) {
          final tables = asMapList(d['tables']);
          final relations = asMapList(d['relations']);
          final sync = asMap(d['sync']);
          final health = asMap(d['health']);
          final pg = d['kind'] == 'postgres';
          final error = '${sync['error'] ?? ''}';
          final hit = _q.isEmpty ? tables : tables.where((t) => '${t['label']}'.contains(_q) || asMapList(t['columns']).any((c) => '${c['label']}'.contains(_q))).toList();
          return ListView(padding: const EdgeInsets.all(14), children: [
            GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 210,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                mainAxisExtent: MediaQuery.textScalerOf(context).scale(88),
              ),
              children: [
                StatTile(label: 'جدول', value: fmtNum(tables.length), icon: Icons.table_chart_rounded),
                StatTile(label: 'سجل', value: fmtNum(tables.fold<num>(0, (a, t) => a + (t['rows'] as num? ?? 0))), icon: Icons.dataset_rounded, color: AdminColors.info),
                StatTile(label: 'ربط بين الجداول', value: fmtNum(relations.length), icon: Icons.hub_rounded, color: AdminColors.gold),
                StatTile(label: 'حجم القاعدة', value: pg && health['bytes'] is num ? _size(health['bytes']) : '—', icon: Icons.storage_rounded),
              ],
            ),
            const SizedBox(height: 10),
            Card(
              child: ListTile(
                leading: Icon(!pg || error.isNotEmpty ? Icons.warning_amber_rounded : Icons.verified_rounded, color: !pg || error.isNotEmpty ? AdminColors.gold : AdminColors.primary),
                title: Text(
                    !pg
                        ? 'لا توجد قاعدة PostgreSQL مربوطة'
                        : error.isNotEmpty
                            ? 'تعذرت آخر مطابقة للجداول'
                            : 'الجداول مطابقة للتطبيق',
                    style: _strong),
                subtitle: Text(!pg
                    ? 'الخادم يحفظ في ملف، والجداول تُعرض من بياناته الحالية.'
                    : error.isNotEmpty
                        ? '$error بيانات التطبيق محفوظة، وتُعاد المحاولة تلقائياً.'
                        : 'آخر مطابقة ${fmtDate(sync['at'])}. حركات العملات تُكتب فوراً مع العملية.'),
              ),
            ),
            if (pg && d['source'] is Map) _source(asMap(d['source'])),
            const SizedBox(height: 10),
            TextField(onChanged: (v) => setState(() => _q = v.trim()), decoration: const InputDecoration(labelText: 'ابحث عن جدول أو خانة', prefixIcon: Icon(Icons.search_rounded))),
            if (hit.isEmpty) const EmptyView('لا يوجد جدول بهذا الاسم', icon: Icons.search_off_rounded),
            for (final g in asMap(d['groups']).entries)
              if (hit.any((t) => t['group'] == g.key))
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: ExpansionTile(
                    // البحث يفتح المجموعات التي فيها نتائج.
                    key: ValueKey('${g.key}|${_q.isNotEmpty}'),
                    initiallyExpanded: _q.isNotEmpty,
                    shape: const Border(),
                    title: Text('${g.value}', style: _strong),
                    subtitle: Text('عدد الجداول: ${fmtNum(hit.where((t) => t['group'] == g.key).length)}'),
                    children: [
                      for (final t in hit.where((t) => t['group'] == g.key))
                        ListTile(
                          title: Text('${t['label']}', style: _strong),
                          subtitle: Text([
                            '${fmtNum(t['rows'])} سجل',
                            '${asMapList(t['columns']).length} خانة',
                            '${relations.where((r) => r['from'] == t['id'] || r['to'] == t['id']).length} ربط',
                            if ((t['bytes'] as num? ?? 0) > 0) _size(t['bytes']),
                          ].join(' • ')),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => _open(context, '${t['label']}', _TableInfo(session: _s, table: t, tables: tables, relations: relations)),
                        ),
                    ],
                  ),
                ),
          ]);
        },
      );
}

/// بنية جدول واحد: خاناته وما يرتبط به، ومنها يُفتح تصفحه.
class _TableInfo extends StatelessWidget {
  final AdminSession session;
  final Map<String, dynamic> table;
  final List<Map<String, dynamic>> tables;
  final List<Map<String, dynamic>> relations;
  const _TableInfo({required this.session, required this.table, required this.tables, required this.relations});

  @override
  Widget build(BuildContext context) {
    String nameOf(Object? id) => '${tables.firstWhere((t) => t['id'] == id, orElse: () => {'label': id})['label']}';
    final out = relations.where((r) => r['from'] == table['id']).toList();
    final into = relations.where((r) => r['to'] == table['id']).toList();
    Widget link(Map<String, dynamic> r, String text) => ListTile(
          dense: true,
          leading: const Icon(Icons.link_rounded, color: AdminColors.gold),
          title: Text(text),
          trailing: r['builtin'] == true ? null : const Pill('مضاف', color: AdminColors.info),
        );
    return ListView(padding: const EdgeInsets.all(14), children: [
      Text(
        switch (table['mode']) {
          'append' => 'سجل دائم: ما يُكتب فيه لا يُعدَّل.',
          'keep' => 'ما يُحذف من التطبيق يبقى هنا بعلامة «محذوف».',
          _ => 'يطابق بيانات التطبيق دائماً.',
        },
        style: _muted,
      ),
      const SizedBox(height: 10),
      if (table['readable'] == true)
        FilledButton.icon(
          onPressed: () => _open(context, '${table['label']}', DatabaseRowsPage(session: session, table: '${table['id']}')),
          icon: const Icon(Icons.table_rows_rounded),
          label: Text('عرض السجلات (${fmtNum(table['rows'])})'),
        )
      else
        const Text('عرض السجلات يحتاج صلاحية التصفح وصلاحية هذا القسم.', style: _muted),
      const SectionHeader('الخانات'),
      Card(
        child: Column(children: [
          for (final c in asMapList(table['columns']))
            ListTile(dense: true, title: Text('${c['label']}'), subtitle: c['unique'] == true ? const Text('لا تتكرر قيمتها') : null, trailing: Pill(c['type'] == 'link' ? 'ربط: ${nameOf(c['link'])}' : '${c['typeLabel']}', color: c['type'] == 'link' ? AdminColors.gold : AdminColors.info)),
        ]),
      ),
      if (out.isNotEmpty) ...[
        const SectionHeader('يرتبط بـ'),
        Card(child: Column(children: [for (final r in out) link(r, '${r['label']} ← ${nameOf(r['to'])}')])),
      ],
      if (into.isNotEmpty) ...[
        const SectionHeader('جداول ترتبط به'),
        Card(child: Column(children: [for (final r in into) link(r, '${nameOf(r['from'])}: ${r['label']}')])),
      ],
    ]);
  }
}

// ───────────────────────── التصفح ─────────────────────────

class DatabaseRowsPage extends StatefulWidget {
  final AdminSession session;
  final String table;

  /// تصفية على ربط محدد: كل سجلات هذا الجدول المرتبطة بسجل واحد.
  final String column;
  final String value;

  /// عند تمريرها يعمل كنافذة اختيار سجل.
  final ValueChanged<(String, String)>? onPick;
  const DatabaseRowsPage({super.key, required this.session, required this.table, this.column = '', this.value = '', this.onPick});

  @override
  State<DatabaseRowsPage> createState() => _DatabaseRowsPageState();
}

class _DatabaseRowsPageState extends State<DatabaseRowsPage> {
  final _key = GlobalKey<LoaderState>();
  final _search = TextEditingController();
  int _page = 0;

  AdminSession get _s => widget.session;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _path => '$_api/tables/${widget.table}?${Uri(queryParameters: {
            'page': '$_page',
            if (_search.text.trim().isNotEmpty) 'q': _search.text.trim(),
            if (widget.column.isNotEmpty) ...{'column': widget.column, 'value': widget.value},
          }).query}';

  void _go(int page) {
    setState(() => _page = page);
    _key.currentState?.reload();
  }

  Future<void> _edit(Map<String, dynamic> table, [Map<String, dynamic>? row]) async {
    final values = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _RowDialog(session: _s, table: table, row: row));
    if (values == null || !mounted) return;
    final base = '$_api/custom/${table['id']}/rows';
    final ok = await runAction(context, _s, () => row == null ? _s.api.post(base, {'values': values}) : _s.api.put('$base/${row['id']}', {'values': values}), success: 'حُفظ السجل');
    if (ok && mounted) await _key.currentState?.reload();
  }

  Future<void> _delete(Map<String, dynamic> table, Map<String, dynamic> row) async {
    if (!await confirm(context, 'حذف السجل؟', 'يُحذف من جدول «${table['label']}» ولا يمكن استرجاعه.', ok: 'حذف', danger: true) || !mounted) return;
    final ok = await runAction(context, _s, () => _s.api.delete('$_api/custom/${table['id']}/rows/${row['id']}'), success: 'حُذف السجل');
    if (ok && mounted) await _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
          child: TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _go(0),
            decoration: InputDecoration(labelText: 'ابحث في السجلات', suffixIcon: IconButton(tooltip: 'بحث', onPressed: () => _go(0), icon: const Icon(Icons.search_rounded))),
          ),
        ),
        Expanded(
          child: Loader(
            key: _key,
            session: _s,
            load: () => _s.api.get(_path),
            builder: (context, d, reload) {
              final table = asMap(d['table']);
              final rows = asMapList(d['rows']);
              final names = asMap(d['names']);
              final total = d['total'] as num? ?? 0;
              final pages = (total / (d['pageSize'] as num? ?? 50)).ceil();
              final canWrite = table['custom'] == true && _s.can('database.records') && widget.onPick == null;
              return ListView(padding: const EdgeInsets.all(14), children: [
                Row(children: [
                  Expanded(child: Text('${fmtNum(total)} سجل', style: _strong)),
                  if (canWrite) FilledButton.icon(onPressed: () => _edit(table), icon: const Icon(Icons.add_rounded), label: const Text('سجل جديد')),
                ]),
                const SizedBox(height: 8),
                if (rows.isEmpty) const EmptyView('لا توجد سجلات', icon: Icons.table_rows_outlined),
                for (final r in rows) _row(table, r, names, canWrite),
                if (pages > 1)
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    IconButton(tooltip: 'السابقة', onPressed: _page > 0 ? () => _go(_page - 1) : null, icon: const Icon(Icons.chevron_left_rounded)),
                    Text('صفحة ${fmtNum(_page + 1)} من ${fmtNum(pages)}'),
                    IconButton(tooltip: 'التالية', onPressed: _page + 1 < pages ? () => _go(_page + 1) : null, icon: const Icon(Icons.chevron_right_rounded)),
                  ]),
              ]);
            },
          ),
        ),
      ]);

  Widget _row(Map<String, dynamic> table, Map<String, dynamic> r, Map<String, dynamic> names, bool canWrite) {
    final cols = asMapList(table['columns']);
    final filled = cols.where((c) => c['id'] != 'id' && r[c['id']] != null && '${r[c['id']]}'.isNotEmpty).toList();
    final title = filled.isEmpty ? ltr(r['id']) : _show(filled.first, r[filled.first['id']], names);
    return Card(
      child: ListTile(
        title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: _strong),
        subtitle: Text(
          [if (r['_removed'] == true) 'محذوف من التطبيق', for (final c in filled.skip(1).take(4)) '${c['label']}: ${_show(c, r[c['id']], names)}'].join('\n'),
          maxLines: 6,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: !canWrite
            ? null
            : PopupMenuButton<String>(
                tooltip: 'خيارات السجل',
                onSelected: (v) => v == 'edit' ? _edit(table, r) : _delete(table, r),
                itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('تعديل')), PopupMenuItem(value: 'delete', child: Text('حذف'))],
              ),
        onTap: widget.onPick != null
            ? () => widget.onPick!(('${r['id']}', title))
            : _s.can('database.browse')
                ? () => _open(context, title, _RecordPage(session: _s, table: '${table['id']}', id: '${r['id']}'))
                : canWrite
                    ? () => _edit(table, r)
                    : null,
      ),
    );
  }
}

/// سجل واحد وكل ما يرتبط به في الجداول الأخرى.
class _RecordPage extends StatelessWidget {
  final AdminSession session;
  final String table;
  final String id;
  const _RecordPage({required this.session, required this.table, required this.id});

  @override
  Widget build(BuildContext context) => Loader(
        session: session,
        load: () => session.api.get('$_api/tables/$table/rows/${Uri.encodeComponent(id)}'),
        builder: (context, d, reload) {
          final row = asMap(d['row']);
          final names = asMap(d['names']);
          return ListView(padding: const EdgeInsets.all(14), children: [
            if (row['_removed'] == true) const Text('هذا السجل محذوف من التطبيق، ومحفوظ هنا للرجوع إليه.', style: _muted),
            Card(
              child: Column(children: [
                for (final c in asMapList(asMap(d['table'])['columns']))
                  ListTile(
                    dense: true,
                    title: Text('${c['label']}', style: _muted),
                    subtitle: SelectableText(_show(c, row[c['id']], names), style: const TextStyle(fontSize: 14.5)),
                    // اسم معروف = للمشرف صلاحية جدوله، فيُفتح سجله.
                    trailing: c['type'] == 'link' && asMap(names[c['id']])['${row[c['id']]}'] != null
                        ? IconButton(
                            tooltip: 'فتح السجل المرتبط',
                            onPressed: () => _open(context, _show(c, row[c['id']], names), _RecordPage(session: session, table: '${c['link']}', id: '${row[c['id']]}')),
                            icon: const Icon(Icons.open_in_new_rounded),
                          )
                        : null,
                  ),
              ]),
            ),
            const SectionHeader('السجلات المرتبطة'),
            if (asMapList(d['related']).isEmpty) const Text('لا توجد سجلات مرتبطة ضمن صلاحياتك.', style: _muted),
            for (final r in asMapList(d['related']))
              Card(
                child: ListTile(
                  leading: const Icon(Icons.link_rounded, color: AdminColors.gold),
                  title: Text('${r['label']} (${fmtNum(r['total'])})', style: _strong),
                  subtitle: Text([
                    '${r['columnLabel']}',
                    for (final x in asMapList(r['rows']).take(3))
                      if ('${x[r['titleColumn']] ?? ''}'.isNotEmpty) '• ${x[r['titleColumn']]}'
                  ].join('\n')),
                  trailing: r['builtin'] == true || r['column'] == 'id' ? const Icon(Icons.chevron_right_rounded) : null,
                  onTap: r['builtin'] == true || r['column'] == 'id'
                      ? () => _open(context, '${r['label']}', DatabaseRowsPage(session: session, table: '${r['table']}', column: '${r['column']}', value: '${r['value']}'))
                      : null,
                ),
              ),
          ]);
        },
      );
}

/// إضافة سجل أو تعديله في جدول خاص، حسب نوع كل خانة.
class _RowDialog extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> table;
  final Map<String, dynamic>? row;
  const _RowDialog({required this.session, required this.table, this.row});

  @override
  State<_RowDialog> createState() => _RowDialogState();
}

class _RowDialogState extends State<_RowDialog> {
  late final List<Map<String, dynamic>> _cols = asMapList(widget.table['columns']).where((c) => c['id'] != 'id').toList();
  late final Map<String, Object?> _values = {for (final c in _cols) '${c['id']}': widget.row?[c['id']]};
  late final Map<String, TextEditingController> _ctrls = {
    for (final c in _cols)
      if (const ['text', 'int', 'num', 'link'].contains(c['type'])) '${c['id']}': TextEditingController(text: '${_values[c['id']] ?? ''}'),
  };
  String? _error;

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _ok() {
    final out = <String, dynamic>{};
    for (final c in _cols) {
      final id = '${c['id']}';
      Object? v = _ctrls.containsKey(id) ? _ctrls[id]!.text.trim() : _values[id];
      if (v == '') v = null;
      if (v != null && (c['type'] == 'int' || c['type'] == 'num')) {
        v = c['type'] == 'int' ? int.tryParse(toLatinDigits('$v')) : num.tryParse(toLatinDigits('$v'));
        if (v == null) return setState(() => _error = '«${c['label']}»: اكتب رقماً صحيحاً.');
      }
      if (v == null && c['required'] == true) return setState(() => _error = '«${c['label']}» مطلوبة.');
      out[id] = v;
    }
    Navigator.pop(context, out);
  }

  Future<void> _pickDate(String id) async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: DateTime.tryParse('${_values[id]}')?.toLocal() ?? now, firstDate: DateTime(1950), lastDate: DateTime(now.year + 50));
    if (d != null) setState(() => _values[id] = d.toUtc().toIso8601String());
  }

  Future<void> _pickRow(Map<String, dynamic> c) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: AdminColors.surface,
        builder: (ctx) => FractionallySizedBox(
          heightFactor: 0.85,
          child: DatabaseRowsPage(
            session: widget.session,
            table: '${c['link']}',
            onPick: (r) {
              _ctrls['${c['id']}']!.text = r.$1;
              Navigator.pop(ctx);
            },
          ),
        ),
      );

  Widget _field(Map<String, dynamic> c) {
    final id = '${c['id']}';
    final label = '${c['label']}${c['required'] == true ? ' *' : ''}';
    return switch (c['type']) {
      // خيار أُزيل من القائمة يبقى ظاهراً في سجله.
      'choice' => _pick(label, _values[id] as String?, {'': 'بلا اختيار', for (final o in {...(c['options'] as List? ?? const []), if (_values[id] != null) _values[id]}) '$o': '$o'}, (v) => setState(() => _values[id] = v == '' ? null : v)),
      'bool' => SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(label), value: _values[id] == true, onChanged: (v) => setState(() => _values[id] = v)),
      'time' => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          subtitle: Text(_values[id] == null ? 'لم يُحدد' : fmtDate(_values[id])),
          trailing: _values[id] == null ? const Icon(Icons.event_rounded) : IconButton(tooltip: 'مسح التاريخ', onPressed: () => setState(() => _values[id] = null), icon: const Icon(Icons.clear_rounded)),
          onTap: () => _pickDate(id),
        ),
      _ => TextField(
          controller: _ctrls[id],
          keyboardType: c['type'] == 'int' || c['type'] == 'num' ? const TextInputType.numberWithOptions(decimal: true, signed: true) : null,
          textDirection: c['type'] == 'link' ? TextDirection.ltr : null,
          decoration: InputDecoration(
            labelText: label,
            helperText: c['type'] == 'link' ? 'معرّف السجل المرتبط' : null,
            suffixIcon: c['type'] == 'link' && widget.session.can('database.browse') ? IconButton(tooltip: 'اختيار من الجدول', onPressed: () => _pickRow(c), icon: const Icon(Icons.search_rounded)) : null,
          ),
        ),
    };
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.row == null ? 'سجل جديد' : 'تعديل السجل'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final c in _cols) Padding(padding: const EdgeInsets.only(top: 8, bottom: 4), child: _field(c)),
              if (_error != null) Text(_error!, style: const TextStyle(color: AdminColors.danger)),
            ]),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')), FilledButton(onPressed: _ok, child: const Text('حفظ'))],
      );
}

// ───────────────────────── الروابط والجداول الخاصة ─────────────────────────

class DatabaseDesignPage extends StatefulWidget {
  final AdminSession session;
  const DatabaseDesignPage({super.key, required this.session});

  @override
  State<DatabaseDesignPage> createState() => _DatabaseDesignPageState();
}

class _DatabaseDesignPageState extends State<DatabaseDesignPage> {
  final _key = GlobalKey<LoaderState>();

  AdminSession get _s => widget.session;

  Future<void> _run(Future<void> Function() action, String done) async {
    final ok = await runAction(context, _s, action, success: done);
    if (ok && mounted) await _key.currentState?.reload();
  }

  Future<void> _addLink(List<Map<String, dynamic>> tables) async {
    final body = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _LinkDialog(tables: tables));
    if (body != null && mounted) await _run(() => _s.api.post('$_api/links', body), 'أُضيف الربط');
  }

  Future<void> _removeLink(Map<String, dynamic> l) async {
    if (!await confirm(context, 'حذف الربط «${l['label']}»؟', 'تبقى السجلات كما هي، ويتوقف عرضها مرتبطة.', ok: 'حذف', danger: true) || !mounted) return;
    await _run(() => _s.api.delete('$_api/links/${l['id']}'), 'حُذف الربط');
  }

  Future<void> _editTable(List<Map<String, dynamic>> tables, List<Map<String, dynamic>> types, [Map<String, dynamic>? table]) async {
    final body = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _TableDialog(tables: tables, types: types, table: table));
    if (body == null || !mounted) return;
    if (table == null) return _run(() => _s.api.post('$_api/custom', body), 'أُنشئ الجدول');
    final kept = {for (final c in asMapList(body['columns'])) c['id']};
    final gone = asMapList(table['columns']).where((c) => c['id'] != 'id' && !kept.contains(c['id'])).map((c) => c['label']).toList();
    if (gone.isNotEmpty && !await confirm(context, 'حذف خانات؟', 'تُحذف الخانات وما كُتب فيها: ${gone.join('، ')}.', ok: 'حذف وحفظ', danger: true)) return;
    if (!mounted) return;
    await _run(() => _s.api.patch('$_api/custom/${table['id']}', {...body, if (gone.isNotEmpty) 'confirm': true}), 'حُفظ الجدول');
  }

  Future<void> _deleteTable(Map<String, dynamic> t) async {
    if (!await confirm(context, 'حذف جدول «${t['label']}»؟', 'يُحذف الجدول و${fmtNum(t['rows'])} سجل فيه نهائياً.', ok: 'حذف نهائي', danger: true) || !mounted) return;
    await _run(() => _s.api.delete('$_api/custom/${t['id']}'), 'حُذف الجدول');
  }

  @override
  Widget build(BuildContext context) => Loader(
        key: _key,
        session: _s,
        load: () => _s.api.get(_api),
        builder: (context, d, reload) {
          final tables = asMapList(d['tables']);
          final custom = tables.where((t) => t['custom'] == true).toList();
          final links = asMapList(d['relations']).where((r) => r['builtin'] != true).toList();
          final types = asMapList(d['columnTypes']);
          String nameOf(Object? id) => '${tables.firstWhere((t) => t['id'] == id, orElse: () => {'label': id})['label']}';
          String colOf(Object? table, Object? col) => '${asMapList(tables.firstWhere((t) => t['id'] == table, orElse: () => {})['columns']).firstWhere((c) => c['id'] == col, orElse: () => {'label': col})['label']}';
          return ListView(padding: const EdgeInsets.all(14), children: [
            const Text('الجداول الأساسية وروابطها مبنية في التطبيق وتُعدَّل بياناتها من صفحاتها. هنا تضيف روابط وجداول من عندك.', style: _muted),
            SectionHeader('الروابط المضافة', trailing: TextButton.icon(onPressed: () => _addLink(tables), icon: const Icon(Icons.add_link_rounded), label: const Text('ربط جديد'))),
            if (links.isEmpty) const Text('لا توجد روابط مضافة.', style: _muted),
            for (final l in links)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.link_rounded, color: AdminColors.gold),
                  title: Text('${l['label']}', style: _strong),
                  subtitle: Text('${nameOf(l['from'])}: ${colOf(l['from'], l['column'])} ← ${nameOf(l['to'])}: ${colOf(l['to'], l['toColumn'])}'),
                  trailing: IconButton(tooltip: 'حذف الربط', onPressed: () => _removeLink(l), icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger)),
                ),
              ),
            SectionHeader('الجداول الخاصة', trailing: TextButton.icon(onPressed: () => _editTable(tables, types), icon: const Icon(Icons.add_rounded), label: const Text('جدول جديد'))),
            if (custom.isEmpty) const Text('أنشئ جدولاً بخانات تختارها، مثل عقود الموردين، واربطه بالمستخدمين أو الإعلانات.', style: _muted),
            for (final t in custom)
              Card(
                child: Column(children: [
                  ListTile(
                    title: Text('${t['label']}', style: _strong),
                    subtitle: Text('${fmtNum(t['rows'])} سجل • ${asMapList(t['columns']).skip(1).map((c) => c['label']).join('، ')}'),
                  ),
                  Wrap(spacing: 4, children: [
                    if (t['readable'] == true) TextButton(onPressed: () => _open(context, '${t['label']}', DatabaseRowsPage(session: _s, table: '${t['id']}')), child: const Text('السجلات')),
                    TextButton(onPressed: () => _editTable(tables, types, t), child: const Text('تعديل الخانات')),
                    TextButton(onPressed: () => _deleteTable(t), style: TextButton.styleFrom(foregroundColor: AdminColors.danger), child: const Text('حذف')),
                  ]),
                  const SizedBox(height: 6),
                ]),
              ),
          ]);
        },
      );
}

DropdownButtonFormField<String> _pick(String label, String? value, Map<String, String> options, ValueChanged<String?>? onChanged) => DropdownButtonFormField<String>(
      key: ValueKey('$label|${options.length}|$value'),
      isExpanded: true,
      initialValue: options.containsKey(value) ? value : null,
      decoration: InputDecoration(labelText: label),
      items: [for (final e in options.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
      onChanged: onChanged,
    );

Map<String, String> _tableNames(List<Map<String, dynamic>> tables) => {for (final t in tables) '${t['id']}': '${t['label']}'};

class _LinkDialog extends StatefulWidget {
  final List<Map<String, dynamic>> tables;
  const _LinkDialog({required this.tables});

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  final _label = TextEditingController();
  String? _from, _column, _to, _error;
  String _toColumn = 'id';

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  /// ما يصلح للربط: لا الأجوبة نعم/لا ولا البيانات المركبة.
  Map<String, String> _cols(String? table) => {
        for (final c in asMapList(widget.tables.firstWhere((t) => t['id'] == table, orElse: () => {})['columns']))
          if (!const ['bool', 'json'].contains(c['type']) && c['id'] != 'phone') '${c['id']}': '${c['label']}',
      };

  void _ok() {
    if (_label.text.trim().length < 2) return setState(() => _error = 'اكتب اسماً للربط.');
    if (_from == null || _column == null || _to == null) return setState(() => _error = 'اختر الجدولين والخانة.');
    Navigator.pop(context, <String, dynamic>{'label': _label.text.trim(), 'from': _from, 'column': _column, 'to': _to, 'toColumn': _toColumn});
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('ربط جديد'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: _label, maxLength: 60, decoration: const InputDecoration(labelText: 'اسم الربط')),
              _pick(
                  'من جدول',
                  _from,
                  _tableNames(widget.tables),
                  (v) => setState(() {
                        _from = v;
                        _column = null;
                      })),
              const SizedBox(height: 10),
              _pick('الخانة', _column, _cols(_from), _from == null ? null : (v) => setState(() => _column = v)),
              const SizedBox(height: 10),
              _pick(
                  'إلى جدول',
                  _to,
                  _tableNames(widget.tables),
                  (v) => setState(() {
                        _to = v;
                        _toColumn = 'id';
                      })),
              const SizedBox(height: 10),
              _pick('تطابق خانة', _toColumn, _cols(_to), _to == null ? null : (v) => setState(() => _toColumn = v ?? 'id')),
              if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: const TextStyle(color: AdminColors.danger))),
            ]),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')), FilledButton(onPressed: _ok, child: const Text('إضافة'))],
      );
}

class _Col {
  final String? id;
  final TextEditingController label;
  String type;
  String? link;
  bool required;
  bool unique;
  final TextEditingController options;
  _Col({this.id, String text = '', this.type = 'text', this.link, this.required = false, this.unique = false, String choices = ''})
      : label = TextEditingController(text: text),
        options = TextEditingController(text: choices);
  List<String> get choices => options.text.split('\n').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
}

class _TableDialog extends StatefulWidget {
  final List<Map<String, dynamic>> tables;
  final List<Map<String, dynamic>> types;
  final Map<String, dynamic>? table;
  const _TableDialog({required this.tables, required this.types, this.table});

  @override
  State<_TableDialog> createState() => _TableDialogState();
}

class _TableDialogState extends State<_TableDialog> {
  late final _label = TextEditingController(text: '${widget.table?['label'] ?? ''}');
  late final List<_Col> _cols = [
    for (final c in asMapList(widget.table?['columns']))
      if (c['id'] != 'id') _Col(id: '${c['id']}', text: '${c['label']}', type: '${c['type']}', link: '${c['link']}', required: c['required'] == true, unique: c['unique'] == true, choices: (c['options'] as List? ?? const []).join('\n')),
    if (widget.table == null) _Col(),
  ];
  // الخانات المحذوفة تبقى حتى إغلاق النافذة: حقلها قد يكون مرسوماً بعد.
  final List<_Col> _removed = [];
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    for (final c in [..._cols, ..._removed]) {
      c.label.dispose();
      c.options.dispose();
    }
    super.dispose();
  }

  void _ok() {
    if (_label.text.trim().length < 2) return setState(() => _error = 'اكتب اسم الجدول.');
    if (_cols.isEmpty) return setState(() => _error = 'أضف خانة واحدة على الأقل.');
    if (_cols.any((c) => c.label.text.trim().isEmpty)) return setState(() => _error = 'لكل خانة اسم.');
    if (_cols.any((c) => c.type == 'link' && (c.link ?? '').isEmpty)) return setState(() => _error = 'اختر الجدول لكل خانة ربط.');
    if (_cols.any((c) => c.type == 'choice' && c.choices.length < 2)) return setState(() => _error = 'اكتب خيارين على الأقل لكل قائمة.');
    Navigator.pop(context, <String, dynamic>{
      'label': _label.text.trim(),
      'columns': [
        for (final c in _cols) {if (c.id != null) 'id': c.id, 'label': c.label.text.trim(), 'type': c.type, 'required': c.required, if (c.type == 'link') 'link': c.link, if (c.type == 'choice') 'options': c.choices, if (c.unique && c.type != 'bool' && c.type != 'choice') 'unique': true},
      ],
    });
  }

  Widget _col(_Col c) => Card(
        key: ObjectKey(c),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(children: [
            Row(children: [
              Expanded(child: TextField(controller: c.label, decoration: const InputDecoration(labelText: 'اسم الخانة'))),
              IconButton(
                tooltip: 'حذف الخانة',
                onPressed: () => setState(() {
                  _cols.remove(c);
                  _removed.add(c);
                }),
                icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger),
              ),
            ]),
            const SizedBox(height: 8),
            _pick('النوع', c.type, {for (final t in widget.types) '${t['id']}': '${t['label']}'}, c.id != null ? null : (v) => setState(() => c.type = v ?? 'text')),
            if (c.type == 'choice') ...[
              const SizedBox(height: 8),
              TextField(controller: c.options, minLines: 2, maxLines: 6, decoration: const InputDecoration(labelText: 'الخيارات', helperText: 'كل خيار في سطر')),
            ],
            if (c.type == 'link') ...[
              const SizedBox(height: 8),
              _pick('ترتبط بجدول', c.link, _tableNames(widget.tables), c.id != null ? null : (v) => setState(() => c.link = v)),
            ],
            SwitchListTile(contentPadding: EdgeInsets.zero, dense: true, title: const Text('إلزامية'), value: c.required, onChanged: (v) => setState(() => c.required = v)),
            if (c.type != 'bool' && c.type != 'choice') SwitchListTile(contentPadding: EdgeInsets.zero, dense: true, title: const Text('لا تتكرر'), subtitle: const Text('مثل رقم العقد'), value: c.unique, onChanged: (v) => setState(() => c.unique = v)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.table == null ? 'جدول جديد' : 'تعديل الجدول'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(controller: _label, maxLength: 60, decoration: const InputDecoration(labelText: 'اسم الجدول')),
              if (widget.table != null) const Text('نوع الخانة المحفوظة ثابت، ويمكنك تغيير اسمها.', style: _muted),
              for (final c in _cols) _col(c),
              TextButton.icon(onPressed: () => setState(() => _cols.add(_Col())), icon: const Icon(Icons.add_rounded), label: const Text('إضافة خانة')),
              if (_error != null) Text(_error!, style: const TextStyle(color: AdminColors.danger)),
            ]),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')), FilledButton(onPressed: _ok, child: const Text('حفظ'))],
      );
}

// ───────────────────────── الفحص ─────────────────────────

class DatabaseCheckPage extends StatefulWidget {
  final AdminSession session;
  const DatabaseCheckPage({super.key, required this.session});

  @override
  State<DatabaseCheckPage> createState() => _DatabaseCheckPageState();
}

class _DatabaseCheckPageState extends State<DatabaseCheckPage> {
  final _key = GlobalKey<LoaderState>();
  Map<String, dynamic>? _result;

  AdminSession get _s => widget.session;

  Future<void> _check() async {
    Map<String, dynamic>? r;
    final ok = await runAction(context, _s, () async => r = asMap((await _s.api.post('$_api/check'))['check']));
    if (ok && mounted) setState(() => _result = r);
  }

  Future<void> _sync() async {
    Map<String, dynamic>? r;
    final ok = await runAction(context, _s, () async => r = await _s.api.post('$_api/sync'));
    if (!ok || !mounted) return;
    showMsg(context, 'طُوبقت الجداول، وعُدّل ${fmtNum(r?['changed'])} سجل');
    await _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Loader(
        key: _key,
        session: _s,
        load: () => _s.api.get(_api),
        builder: (context, d, reload) {
          final r = _result ?? asMap(d['check']);
          final total = r['total'] as num? ?? 0;
          return ListView(padding: const EdgeInsets.all(14), children: [
            const Text('يعيد حساب كل محفظة من أول حركة، ويقارن المدفوعات بالعملات المضافة، ويتأكد أن كل ربط يصل إلى سجل موجود. الفحص لا يعدّل شيئاً.', style: _muted),
            const SizedBox(height: 12),
            ActionButton(label: 'فحص قاعدة البيانات الآن', icon: Icons.fact_check_rounded, onPressed: _check),
            if (d['kind'] == 'postgres') ...[
              const SizedBox(height: 8),
              ActionButton(label: 'إعادة مطابقة الجداول', icon: Icons.sync_rounded, outlined: true, onPressed: _sync),
            ],
            if (r.isNotEmpty) ...[
              const SectionHeader('آخر نتيجة'),
              Card(
                child: ListTile(
                  leading: Icon(total == 0 ? Icons.verified_rounded : Icons.report_problem_rounded, color: total == 0 ? AdminColors.primary : AdminColors.danger),
                  title: Text(total == 0 ? 'كل شيء مترابط والأرصدة صحيحة' : '${fmtNum(total)} ملاحظة تحتاج مراجعة', style: _strong),
                  subtitle: Text('${fmtNum(r['tables'])} جدول • ${fmtNum(r['rows'])} سجل • ${fmtNum(r['relations'])} ربط\n${fmtDate(r['at'])}'),
                ),
              ),
            ],
            if (_result == null && total > 0) const Text('اضغط الفحص لعرض تفاصيل الملاحظات.', style: _muted),
            for (final i in asMapList(_result?['issues']))
              Card(
                child: ListTile(
                  title: Text('${i['text']}'),
                  subtitle: Text([if ('${i['userId'] ?? ''}'.isNotEmpty) 'المستخدم ${ltr(i['userId'])}', if ('${i['id'] ?? ''}'.isNotEmpty) 'السجل ${ltr(i['id'])}'].join('\n')),
                ),
              ),
          ]);
        },
      );
}

// ───────────────────────── القاعدة الثانية ─────────────────────────

class DatabaseMirrorPage extends StatefulWidget {
  final AdminSession session;
  const DatabaseMirrorPage({super.key, required this.session});

  @override
  State<DatabaseMirrorPage> createState() => _DatabaseMirrorPageState();
}

class _DatabaseMirrorPageState extends State<DatabaseMirrorPage> {
  final _key = GlobalKey<LoaderState>();
  final _url = TextEditingController();
  String _tested = '';

  AdminSession get _s => widget.session;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _saveUrl(String value) async {
    final ok = await runAction(
        context,
        _s,
        () => _s.api.put('/api/admin/keys', {
              'values': {'server.mirrorUrl': value}
            }),
        success: value.isEmpty ? 'حُذف الرابط' : 'حُفظ الرابط مشفراً');
    if (!ok || !mounted) return;
    _url.clear();
    setState(() => _tested = '');
    await _key.currentState?.reload();
  }

  Future<void> _test() async {
    Map<String, dynamic> r = {};
    final ok = await runAction(context, _s, () async => r = asMap((await _s.api.post('$_api/mirror/test'))['result']));
    if (!ok || !mounted) return;
    setState(() => _tested = switch (r['content']) {
          'copy' => 'الاتصال ناجح. فيها نسخة سابقة من تطبيقك (${fmtNum(r['users'])} مستخدم).',
          'other' => 'الاتصال ناجح، لكن فيها بيانات تطبيق آخر، ولن يُكتب فوقها.',
          _ => 'الاتصال ناجح، والقاعدة فارغة وجاهزة للنسخ.',
        });
  }

  Future<void> _copy() async {
    if (!await confirm(context, 'نسخ كل البيانات؟', 'تُنسخ بيانات التطبيق وجداوله إلى القاعدة الثانية، ومنها أرقام المستخدمين ومحادثاتهم. القاعدة الأساسية لا تتغير.', ok: 'ابدأ النسخ') || !mounted) return;
    final ok = await runAction(context, _s, () => _s.api.post('$_api/mirror/copy'), success: 'بدأ النسخ');
    if (ok && mounted) await _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Loader(
        key: _key,
        session: _s,
        load: () => _s.api.get('$_api/mirror'),
        builder: (context, d, reload) {
          final m = asMap(d['mirror']);
          final configured = m['configured'] == true;
          final running = m['running'] == true;
          final error = '${m['error'] ?? ''}';
          return ListView(padding: const EdgeInsets.all(14), children: [
            const Text('نسخة كاملة من بياناتك في قاعدة PostgreSQL أخرى، مثل Neon أو Supabase. تفيدك إن توقفت القاعدة الأساسية أو أردت الانتقال منها.', style: _muted),
            const SectionHeader('الربط'),
            Card(
              child: ListTile(
                leading: Icon(configured ? Icons.link_rounded : Icons.link_off_rounded, color: configured ? AdminColors.primary : AdminColors.muted),
                title: Text(configured ? 'الرابط محفوظ' : 'لا توجد قاعدة ثانية', style: _strong),
                subtitle: Text(configured ? 'محفوظ مشفراً ولا يُعرض بعد حفظه.' : 'أضف رابط قاعدة فارغة.'),
              ),
            ),
            if (_s.can('keys.manage')) ...[
              const SizedBox(height: 8),
              TextField(controller: _url, obscureText: true, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'رابط القاعدة (postgresql://...)')),
              const SizedBox(height: 8),
              ActionButton(
                label: configured ? 'تغيير الرابط' : 'حفظ الرابط',
                icon: Icons.save_rounded,
                outlined: configured,
                onPressed: () async {
                  final v = _url.text.trim();
                  if (v.isEmpty) return showMsg(context, 'الصق الرابط أولاً', error: true);
                  await _saveUrl(v);
                },
              ),
              if (configured)
                TextButton(
                  onPressed: () async {
                    if (await confirm(context, 'حذف رابط القاعدة الثانية؟', 'تبقى النسخة فيها، ويتوقف النسخ إليها.', ok: 'حذف', danger: true) && mounted) await _saveUrl('');
                  },
                  child: const Text('حذف الرابط'),
                ),
            ] else if (!configured)
              const Text('حفظ الرابط يحتاج صلاحية إدارة المفاتيح.', style: _muted),
            if (configured) ...[
              const SectionHeader('النسخ'),
              ActionButton(label: 'اختبار الاتصال', icon: Icons.network_check_rounded, outlined: true, onPressed: running ? null : _test),
              if (_tested.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_tested)),
              const SizedBox(height: 8),
              ActionButton(label: 'نسخ البيانات الآن', icon: Icons.copy_all_rounded, onPressed: running ? null : _copy),
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: Icon(
                      running
                          ? Icons.hourglass_top_rounded
                          : error.isNotEmpty
                              ? Icons.error_outline_rounded
                              : Icons.history_rounded,
                      color: error.isNotEmpty ? AdminColors.danger : AdminColors.info),
                  title: Text(
                    running
                        ? 'جارٍ النسخ: ${m['step']}'
                        : error.isNotEmpty
                            ? 'لم يكتمل آخر نسخ'
                            : m['at'] == null
                                ? 'لم يُنسخ شيء بعد'
                                : 'آخر نسخ ${fmtDate(m['at'])}',
                    style: _strong,
                  ),
                  subtitle: Text(
                    running
                        ? ((m['total'] as num? ?? 0) > 0 ? '${fmtNum(m['done'])} من ${fmtNum(m['total'])} ملف' : 'انتظر قليلاً ثم حدّث الحالة.')
                        : error.isNotEmpty
                            ? error
                            : 'بعد كل نسخ يطابق الخادم عدد السجلات في كل جدول.',
                  ),
                  trailing: IconButton(tooltip: 'تحديث الحالة', onPressed: reload, icon: const Icon(Icons.refresh_rounded)),
                ),
              ),
              const Text('للانتقال نهائياً إليها: بعد نسخ ناجح، ضع رابطها في متغير DATABASE_URL في Render، ثم أعد تشغيل الخادم.', style: _muted),
            ],
          ]);
        },
      );
}

// ───────────────────────── الضبط ─────────────────────────

const _tuneKeys = [
  ControlSection('المطابقة والحفظ', Icons.sync_rounded, {'database.syncSeconds': '', 'database.keepDays': '', 'database.mirrorHours': ''}),
];

class DatabaseTunePage extends StatelessWidget {
  final AdminSession session;
  const DatabaseTunePage({super.key, required this.session});

  @override
  Widget build(BuildContext context) => ControlCenterPage(session: session, sections: _tuneKeys, intro: 'حركات العملات تُكتب في جداولها مع العملية نفسها، ولا تتأثر بهذه المدد.');
}
