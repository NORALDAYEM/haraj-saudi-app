import 'dart:convert';

import 'package:flutter/material.dart';

import '../control_kit.dart';
import '../id_emblem.dart';
import '../session.dart';
import '../ui.dart';
import 'users.dart' show readNumber, userName;

/// الأرقام المميزة: أسعار ومدد كل درجة، الأرقام المحجوزة، المالكون، ومنح رقم أو لون دور لمستخدم.
class IdsAdminPage extends StatelessWidget {
  final AdminSession session;
  const IdsAdminPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/ids'),
      builder: (context, d, reload) => _IdsView(key: ValueKey(jsonEncode([d['tiers'], d['reserved']])), session: session, data: d, onReload: reload),
    );
  }
}

const _roleColors = {
  'user': Color(0xFF64748B),
  'business': Color(0xFF0EA5E9),
  'moderator': Color(0xFF10B981),
  'admin': Color(0xFFDC2626),
};

class _IdsView extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> data;
  final VoidCallback onReload;
  const _IdsView({super.key, required this.session, required this.data, required this.onReload});

  @override
  State<_IdsView> createState() => _IdsViewState();
}

class _IdsViewState extends State<_IdsView> {
  late final List<Map<String, dynamic>> _tiers = asMapList(widget.data['tiers']);
  late final Map<String, TextEditingController> _price = {
    for (final t in _tiers) t['id'].toString(): TextEditingController(text: '${t['price'] ?? 0}'),
  };
  late final Map<String, TextEditingController> _days = {
    for (final t in _tiers) t['id'].toString(): TextEditingController(text: '${t['durationDays'] ?? 0}'),
  };
  late final Map<String, bool> _active = {for (final t in _tiers) t['id'].toString(): t['active'] != false};
  late final _reserved = TextEditingController(text: [for (final x in (widget.data['reserved'] as List? ?? const [])) '$x'].join('، '));
  bool _saving = false;

  // منح رقم
  Map<String, dynamic>? _user;
  final _grantId = TextEditingController();
  final _grantDays = TextEditingController(text: '0');
  /// null = لا يتغير لون الدور، والفارغ = تلقائي حسب الحساب.
  String? _role;
  int _pickerKey = 0;

  @override
  void dispose() {
    for (final c in [..._price.values, ..._days.values, _reserved, _grantId, _grantDays]) {
      c.dispose();
    }
    super.dispose();
  }

  late final String _before = _snapshot;
  String get _snapshot => jsonEncode([
        for (final t in _tiers) [_price[t['id']]!.text, _days[t['id']]!.text, _active[t['id']]],
        _reserved.text,
      ]);
  bool get _dirty => _snapshot != _before;

  @override
  void initState() {
    super.initState();
    _before;
    for (final c in [..._price.values, ..._days.values, _reserved]) {
      c.addListener(() => setState(() {}));
    }
  }

  Future<void> _save() async {
    final tiers = <String, Map<String, dynamic>>{};
    for (final t in _tiers) {
      final id = '${t['id']}';
      final price = readNumber(context, 'سعر «${t['label']}»', _price[id]!.text);
      if (price == null) return;
      final days = readNumber(context, 'مدة «${t['label']}»', _days[id]!.text, max: 3650);
      if (days == null) return;
      tiers[id] = {'price': price, 'durationDays': days, 'active': _active[id] ?? true};
    }
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put('/api/admin/ids/settings', {
        'tiers': tiers,
        'reserved': _reserved.text.split(RegExp(r'[\s,،]+')).where((x) => x.trim().isNotEmpty).toList(),
      }),
      success: 'تم حفظ إعدادات الأرقام المميزة',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) widget.onReload();
  }

  Future<void> _grant({bool revoke = false}) async {
    final u = _user;
    if (u == null) {
      showMsg(context, 'اختر المستخدم أولاً', error: true);
      return;
    }
    final name = userName(u);
    final uid = '${u['userId'] ?? u['id']}';
    final id = toLatinDigits(_grantId.text).replaceAll(RegExp(r'\D'), '');
    final body = <String, dynamic>{'userId': uid};
    final String ask;
    if (revoke) {
      body['id'] = null;
      ask = 'سيفقد «$name» رقمه المميز ويعود لرقمه الأساسي.';
    } else if (id.isNotEmpty) {
      final days = readNumber(context, 'المدة بالأيام', _grantDays.text, max: 3650);
      if (days == null) return;
      body
        ..['id'] = id
        ..['durationDays'] = days;
      if (_role != null) body['role'] = _role;
      ask = 'منح الرقم ${ltr(id)} لـ «$name» ${days == 0 ? 'بشكل دائم' : 'لمدة ${fmtNum(days)} يوم'}؟';
    } else {
      // السيرفر يشترط الرقم حتى مع تغيير اللون وحده.
      showMsg(context, _role == null ? 'اكتب الرقم المميز' : 'اكتب رقم المستخدم مع لون الدور', error: true);
      return;
    }
    if (!await confirm(context, revoke ? 'سحب الرقم المميز' : 'منح رقم مميز', ask, ok: revoke ? 'سحب' : 'حفظ', danger: revoke) || !mounted) return;
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.post('/api/admin/ids/assign', body),
      success: revoke ? 'سُحب الرقم المميز وعاد المستخدم لرقمه الأساسي' : 'تم الحفظ للمستخدم',
    );
    if (!ok || !mounted) return;
    setState(() {
      _user = null;
      _role = null;
      _grantId.clear();
      _grantDays.text = '0';
      _pickerKey++;
    });
    widget.onReload();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final owners = asMapList(d['owners']);
    final sales = asMapList(d['sales']);
    final roles = asMapList(d['roles']);
    final reserved = asMapList(d['adminNumbers']);
    final canManage = widget.session.can('ids.manage');
    final canGrant = widget.session.can('ids.grant');
    return UnsavedScope(
      count: canManage && _dirty ? 1 : 0,
      onDiscard: () {},
      child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            SizedBox(width: 160, child: StatTile(label: 'أرقام مميزة متاحة', value: fmtNum(d['totalPatterns']), icon: Icons.tag_rounded)),
            SizedBox(width: 160, child: StatTile(label: 'مالكون حالياً', value: fmtNum(owners.length), icon: Icons.people_alt_rounded)),
            SizedBox(
              width: 160,
              child: StatTile(label: 'إيراد العملات', value: fmtNum(d['revenue']), icon: Icons.monetization_on_rounded, color: AdminColors.gold),
            ),
          ],
        ),
        if (canManage) ...[
        const SectionHeader('الدرجات: السعر والمدة (0 = دائم)'),
        for (final t in _tiers)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IdTierEmblem('${t['id']}', size: 44),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${t['label']}', style: const TextStyle(fontWeight: FontWeight.w900)),
                            Text(t['id'] == 'custom' ? 'رقم يكتبه المستخدم بلا نمط مميز' : '${fmtNum(t['available'])} رقم للبيع', style: const TextStyle(color: AdminColors.muted)),
                          ],
                        ),
                      ),
                      Switch(value: _active[t['id']] ?? true, onChanged: (v) => setState(() => _active[t['id'].toString()] = v)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _price[t['id']],
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'السعر بالعملات', prefixIcon: Icon(Icons.monetization_on_outlined)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _days[t['id']],
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'المدة بالأيام', prefixIcon: Icon(Icons.timer_outlined)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        TextField(
          controller: _reserved,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'أرقام إضافية تحجزها للإداريين (افصل بفاصلة)',
            helperText: 'الأقصر من الحد والمتشابهة كلها محجوزة تلقائياً، ويُضبط ذلك من مركز التحكم.',
            helperMaxLines: 2,
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _saving || !_dirty ? null : _save,
          icon: const Icon(Icons.save_rounded),
          label: Text(_saving ? 'جاري الحفظ...' : 'حفظ الدرجات والأسعار'),
        ),
        ],
        SectionHeader('أرقام الإداريين المحجوزة (${reserved.length})'),
        const Text('لا تظهر للبيع. اضغط رقماً متاحاً لمنحه من الخانة أدناه.', style: TextStyle(color: AdminColors.muted)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final x in reserved)
              ActionChip(
                avatar: IdTierEmblem('${x['tier']}', size: 22, stars: false),
                label: Text('${x['holder']}'.isEmpty ? ltr('${x['id']}') : '${ltr('${x['id']}')} • ${x['holder']}'),
                onPressed: !canGrant || '${x['holder']}'.isNotEmpty ? null : () => setState(() => _grantId.text = '${x['id']}'),
              ),
          ],
        ),
        if (canGrant) const SectionHeader('منح رقم لمستخدم'),
        if (canGrant) Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                UserPickerField(key: ValueKey(_pickerKey), session: widget.session, onSelected: (u) => setState(() => _user = u)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _grantId,
                        keyboardType: TextInputType.number,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(labelText: 'الرقم', helperText: 'حتى المحجوز أو القصير', helperMaxLines: 2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _grantDays,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'أيام (0 دائم)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('لون الدور بجانب الرقم (اختياري)', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(label: const Text('دون تغيير'), selected: _role == null, onSelected: (_) => setState(() => _role = null)),
                    ChoiceChip(label: const Text('تلقائي حسب الحساب'), selected: _role == '', onSelected: (_) => setState(() => _role = '')),
                    for (final r in roles)
                      ChoiceChip(
                        avatar: CircleAvatar(backgroundColor: _roleColors[r['id']] ?? Colors.grey, radius: 7),
                        label: Text('${r['label']}'),
                        selected: _role == r['id'],
                        onSelected: (_) => setState(() => _role = r['id'].toString()),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                ActionButton(label: 'منح الرقم', icon: Icons.card_giftcard_rounded, onPressed: _grant),
                const SizedBox(height: 8),
                ActionButton(label: 'سحب الرقم المميز', icon: Icons.undo_rounded, outlined: true, danger: true, onPressed: () => _grant(revoke: true)),
              ],
            ),
          ),
        ),
        SectionHeader('المالكون (${owners.length})'),
        if (owners.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('لا يوجد بعد', style: TextStyle(color: AdminColors.muted))),
        for (final o in owners)
          Card(
            child: ListTile(
              leading: IdTierEmblem('${o['tier']}', size: 42),
              title: Text('${o['id']}', textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.2)),
              subtitle: Text('${o['name']} • منذ ${fmtDate(o['since'])}${o['expiresAt'] != null ? ' • حتى ${fmtDate(o['expiresAt'])}' : ' • دائم'}'),
              trailing: Text(o['grantedBy'] != null ? 'منحة' : '${fmtNum(o['price'])} عملة'),
            ),
          ),
        if (sales.isNotEmpty) ...[
          const SectionHeader('آخر المبيعات'),
          Card(
            child: Column(
              children: [
                for (final s in sales.take(30))
                  ListTile(
                    dense: true,
                    title: Text('${s['id']}', textDirection: TextDirection.ltr),
                    subtitle: Text(fmtDate(s['at'])),
                    trailing: Text('${fmtNum(s['price'])} عملة'),
                  ),
              ],
            ),
          ),
        ],
      ],
      ),
    );
  }
}
