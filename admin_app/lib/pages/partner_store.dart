import 'package:flutter/material.dart';

import '../api.dart';
import '../control_kit.dart';
import '../session.dart';
import '../ui.dart';

const _days = ['الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت'];

String _dateOf(Object? iso) => '${iso ?? ''}'.isEmpty ? '' : fmtRiyadh('$iso');

/// متجر حساب الأعمال من الإدارة: استقباله وساعاته وخصمه وأصنافه وموظفوه وشاشات طلباته.
class PartnerStore extends StatefulWidget {
  final AdminSession session;
  final String userId;
  const PartnerStore({super.key, required this.session, required this.userId});

  @override
  State<PartnerStore> createState() => _PartnerStoreState();
}

class _PartnerStoreState extends State<PartnerStore> {
  Map<String, dynamic>? _d;
  List<Map<String, dynamic>> _screens = const [];
  String? _error;
  String get _base => '/api/admin/partners/${Uri.encodeComponent(widget.userId)}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([widget.session.api.get('$_base/store'), widget.session.api.get('$_base/screens')]);
      if (mounted) {
        setState(() {
          _d = r[0];
          _screens = asMapList(r[1]['screens']);
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    }
  }

  Future<bool> _patch(String path, Map<String, dynamic> body, String done) async {
    final ok = await runAction(context, widget.session, () => widget.session.api.patch('$_base$path', body), success: done);
    if (ok) await _load();
    return ok;
  }

  Future<void> _sheet(Widget child) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (c) => Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(c).bottom), child: SingleChildScrollView(child: child)),
      );

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: _error == null ? const Center(child: CircularProgressIndicator()) : ErrorView(_error!, onRetry: _load),
      );
    }
    final edit = widget.session.can('partners.manage'), stop = widget.session.can('partners.suspend');
    final labels = asMap(d['permLabels']), state = asMap(d['state']), sale = asMap(d['sale']);
    final sections = asMapList(d['sections']), staff = asMapList(d['staff']), items = asMapList(d['list']);
    final hours = d['hours'] as List?;
    final closed = d['closed'] == true, open = state['open'] != false;
    String perms(Object? l) => [for (final x in l as List? ?? const []) labels['$x'] ?? x].join('، ');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('المتجر'),
      Card(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('الأصناف المعروضة: ${fmtNum(d['items'])} • بمكونات أو مقبلات: ${fmtNum(d['withMenu'])} • طلبات السلة: ${fmtNum(d['orders'])}'),
              const SizedBox(height: 8),
              sections.isEmpty
                  ? const Text('بلا أقسام')
                  : Wrap(spacing: 8, runSpacing: 8, children: [for (final s in sections) Pill('${s['name']} (${s['count']})')]),
            ]),
          ),
          SwitchListTile(
            value: !closed,
            onChanged: edit ? (v) => _patch('/store', {'closed': !v}, v ? 'عاد المتجر لاستقبال الطلبات' : 'توقف استقبال الطلبات') : null,
            title: const Text('استقبال الطلبات'),
            subtitle: Text(open ? 'المتجر يستقبل الطلبات الآن' : '${state['text'] ?? 'المتجر مغلق الآن'}'),
          ),
          SwitchListTile(
            value: d['delivery'] != false,
            onChanged: edit ? (v) => _patch('/store', {'delivery': v}, v ? 'عاد التوصيل في المتجر' : 'أُوقف التوصيل في المتجر') : null,
            title: const Text('توصيل الطلبات'),
            subtitle: const Text('إيقافه يجعل كل طلبات المتجر استلاماً منه'),
          ),
          ListTile(
            leading: const Icon(Icons.schedule_rounded),
            title: const Text('ساعات العمل'),
            subtitle: Text(hours == null
                ? 'بلا ساعات محددة، يستقبل كل الوقت'
                : [for (var i = 0; i < 7 && i < hours.length; i++) '${_days[i]}: ${hours[i] == null ? 'مغلق' : '${asMap(hours[i])['from']} - ${asMap(hours[i])['to']}'}'].join('\n')),
            trailing: edit ? const Icon(Icons.edit_rounded) : null,
            onTap: edit ? () => _sheet(_HoursEditor(hours: hours, save: (h) => _patch('/store', {'hours': h}, 'حُفظت ساعات العمل'))) : null,
          ),
          ListTile(
            leading: const Icon(Icons.percent_rounded),
            title: const Text('خصم على كل المتجر'),
            subtitle: Text(sale.isEmpty ? 'لا يوجد' : '${sale['percent']}%${_dateOf(sale['until']).isEmpty ? '' : ' حتى ${_dateOf(sale['until'])}'}'),
            trailing: edit ? const Icon(Icons.edit_rounded) : null,
            onTap: edit ? () => _sheet(_SaleEditor(sale: sale, save: (s, _) => _patch('/store', {'sale': s}, 'حُفظ الخصم'))) : null,
          ),
        ]),
      ),
      if (items.isNotEmpty)
        Card(
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            title: Text('مخزون الأصناف وعروضها (${fmtNum(items.length)})'),
            children: [
              for (final l in items)
                ListTile(
                  title: Text('${l['title']}'),
                  subtitle: Text([
                    '${fmtNum(l['price'])} ر.س${l['price'] != l['priceSar'] ? ' بدلاً من ${fmtNum(l['priceSar'])}' : ''}',
                    l['stock'] == null ? 'بلا حد للكمية' : l['stock'] == 0 ? 'نفدت الكمية' : 'المتبقي ${fmtNum(l['stock'])}',
                    'المباع ${fmtNum(l['sold'] ?? 0)}',
                  ].join(' • ')),
                  trailing: edit ? const Icon(Icons.edit_rounded) : null,
                  onTap: edit
                      ? () => _sheet(_SaleEditor(
                            item: l,
                            sale: asMap(l['sale']),
                            save: (s, stock) => _patch('/store/items/${Uri.encodeComponent('${l['id']}')}', {'sale': s, 'stock': stock}, 'حُفظ الصنف'),
                          ))
                      : null,
                ),
            ],
          ),
        ),
      if (staff.isNotEmpty) const SectionHeader('الموظفون'),
      for (final m in staff)
        Card(
          child: ListTile(
            title: Text([m['name'], m['job']].where((x) => '${x ?? ''}'.isNotEmpty).join(' • ')),
            subtitle: Text('${ltr(m['phone'])}\n${perms(m['perms'])}'),
            isThreeLine: true,
            trailing: switch (m['status']) {
              'invited' => const Pill('لم يقبل بعد'),
              'declined' => const Pill('رفض الدعوة'),
              _ when !stop => Pill(m['stopped'] == true ? 'أوقفته الإدارة' : m['status'] == 'paused' ? 'أوقفه المتجر' : 'يعمل'),
              _ => TextButton(
                  onPressed: () => _patch('/staff/${m['id']}', {'stopped': m['stopped'] != true}, m['stopped'] != true ? 'أُوقف الموظف' : 'عاد الموظف للعمل'),
                  child: Text(m['stopped'] == true ? 'إعادة' : 'إيقاف'),
                ),
            },
          ),
        ),
      if (_screens.isNotEmpty) const SectionHeader('شاشات الطلبات'),
      for (final s in _screens)
        Card(
          child: ListTile(
            leading: const Icon(Icons.tablet_android_rounded),
            title: Text('${s['name']}'),
            subtitle: Text([
              s['linked'] == true ? 'مرتبطة بجهاز${'${s['lastSeenAt'] ?? ''}'.isEmpty ? '' : ' • آخر ظهور ${fmtDate(s['lastSeenAt'])}'}' : 'لم تُربط بجهاز بعد',
              if (perms(s['perms']).isNotEmpty) perms(s['perms']),
            ].join('\n')),
            trailing: stop
                ? TextButton(
                    onPressed: () => _patch('/screens/${s['id']}', {'stopped': s['stopped'] != true}, s['stopped'] != true ? 'أُوقفت الشاشة' : 'عادت الشاشة للعمل'),
                    child: Text(s['stopped'] == true ? 'إعادة' : 'إيقاف'),
                  )
                : Pill(s['stopped'] == true ? 'أوقفتها الإدارة' : 'تعمل'),
          ),
        ),
    ]);
  }
}

class _HoursEditor extends StatefulWidget {
  final List? hours;
  final Future<bool> Function(List<Map<String, String>?>? hours) save;
  const _HoursEditor({required this.hours, required this.save});

  @override
  State<_HoursEditor> createState() => _HoursEditorState();
}

class _HoursEditorState extends State<_HoursEditor> {
  late bool _on = widget.hours != null;
  late final List<Map<String, String>?> _h = [
    for (var i = 0; i < 7; i++)
      if (widget.hours == null)
        {'from': '09:00', 'to': '23:00'}
      else if (i < widget.hours!.length && widget.hours![i] is Map)
        {'from': '${asMap(widget.hours![i])['from']}', 'to': '${asMap(widget.hours![i])['to']}'}
      else
        null,
  ];

  Future<void> _pick(int i, String k) async {
    final p = _h[i]![k]!.split(':');
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])));
    if (t != null) setState(() => _h[i]![k] = '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}');
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SectionHeader('ساعات العمل'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _on,
          onChanged: (v) => setState(() => _on = v),
          title: const Text('تحديد ساعات العمل'),
          subtitle: const Text('بتوقيت دولة المتجر. الإغلاق بعد منتصف الليل يُحسب لليوم نفسه'),
        ),
        if (_on)
          for (var i = 0; i < 7; i++)
            Row(children: [
              Checkbox(value: _h[i] != null, onChanged: (v) => setState(() => _h[i] = v == true ? {'from': '09:00', 'to': '23:00'} : null)),
              Expanded(child: Text(_days[i])),
              if (_h[i] == null)
                const Text('مغلق')
              else ...[
                TextButton(onPressed: () => _pick(i, 'from'), child: Text(_h[i]!['from']!)),
                const Text('-'),
                TextButton(onPressed: () => _pick(i, 'to'), child: Text(_h[i]!['to']!)),
              ],
            ]),
        const SizedBox(height: 12),
        ActionButton(
          label: 'حفظ ساعات العمل',
          icon: Icons.check_rounded,
          onPressed: () async {
            if (await widget.save(_on ? _h : null) && context.mounted) Navigator.pop(context);
          },
        ),
      ]);
}

/// خصم المتجر كله (نسبة)، أو كمية صنف وسعر عرضه حين يُمرَّر [item].
class _SaleEditor extends StatefulWidget {
  final Map<String, dynamic>? item;
  final Map<String, dynamic> sale;
  final Future<bool> Function(Map<String, dynamic>? sale, int? stock) save;
  const _SaleEditor({required this.sale, required this.save, this.item});

  @override
  State<_SaleEditor> createState() => _SaleEditorState();
}

class _SaleEditorState extends State<_SaleEditor> {
  String get _key => widget.item == null ? 'percent' : 'price';
  late final _value = TextEditingController(text: '${widget.sale[_key] ?? ''}');
  late final _stock = TextEditingController(text: '${widget.item?['stock'] ?? ''}');
  late DateTime? _until = DateTime.tryParse('${widget.sale['until'] ?? ''}');

  @override
  void dispose() {
    _value.dispose();
    _stock.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final v = toLatinDigits(_value.text.trim()), s = toLatinDigits(_stock.text.trim());
    final n = num.tryParse(v), stock = int.tryParse(s);
    if ((v.isNotEmpty && (n == null || n <= 0)) || (s.isNotEmpty && (stock == null || stock < 0))) {
      return showMsg(context, 'اكتب أرقاماً صحيحة، أو اترك الخانة فارغة', error: true);
    }
    final ok = await widget.save(n == null ? null : {_key: n, if (_until != null) 'until': _until!.toUtc().toIso8601String()}, stock);
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SectionHeader(widget.item == null ? 'خصم على كل المتجر' : '${widget.item!['title']}'),
        if (widget.item != null) ...[
          TextField(controller: _stock, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الكمية المتوفرة', helperText: 'فارغة: بلا حد')),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _value,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: widget.item == null ? 'نسبة الخصم' : 'سعر العرض', suffixText: widget.item == null ? '%' : 'ر.س', helperText: 'فارغة: بلا خصم'),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_rounded),
          title: const Text('موعد انتهاء العرض'),
          subtitle: Text(_until == null ? 'بلا موعد' : '${fmtRiyadh(_until!.toIso8601String())} بتوقيت الرياض'),
          trailing: _until == null ? null : IconButton(tooltip: 'إزالة الموعد', icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _until = null)),
          onTap: () async {
            final t = await pickRiyadhTime(context, initial: _until);
            if (t != null) setState(() => _until = t);
          },
        ),
        const SizedBox(height: 8),
        ActionButton(label: 'حفظ', icon: Icons.check_rounded, onPressed: _save),
      ]);
}
