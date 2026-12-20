import 'package:flutter/material.dart';

import '../session.dart';
import '../ui.dart';

/// الأرقام المميزة: أسعار ومدد كل درجة، الأرقام المحجوزة، المالكون، ومنح رقم أو لون دور لمستخدم.
class IdsAdminPage extends StatelessWidget {
  final AdminSession session;
  const IdsAdminPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/ids'),
      builder: (context, d, reload) => _IdsView(key: ValueKey(d.hashCode), session: session, data: d, onReload: reload),
    );
  }
}

const _tierColors = {
  'legend': [Color(0xFF7C3AED), Color(0xFFF5B942)],
  'royal': [Color(0xFF8A6200), Color(0xFFF5B942)],
  'diamond': [Color(0xFF0E7490), Color(0xFF818CF8)],
  'gold': [Color(0xFFB45309), Color(0xFFFDE68A)],
  'silver': [Color(0xFF64748B), Color(0xFFE2E8F0)],
};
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
  String _role = '';

  @override
  void dispose() {
    for (final c in [..._price.values, ..._days.values, _reserved, _grantId, _grantDays]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put('/api/admin/ids/settings', {
        'tiers': {
          for (final t in _tiers)
            t['id'].toString(): {
              'price': int.tryParse(_price[t['id']]!.text.trim()) ?? 0,
              'durationDays': int.tryParse(_days[t['id']]!.text.trim()) ?? 0,
              'active': _active[t['id']] ?? true,
            },
        },
        'reserved': _reserved.text.split(RegExp(r'[\s,،]+')).where((x) => x.trim().isNotEmpty).toList(),
      }),
      success: 'تم حفظ إعدادات الأرقام المميزة',
    );
    if (mounted) setState(() => _saving = false);
    if (ok) widget.onReload();
  }

  Future<void> _grant({bool revoke = false}) async {
    final u = _user;
    if (u == null) {
      showMsg(context, 'اختر المستخدم أولاً', error: true);
      return;
    }
    final id = _grantId.text.replaceAll(RegExp(r'\D'), '');
    if (!revoke && id.isEmpty && _role.isEmpty) {
      showMsg(context, 'اكتب الرقم أو اختر لون الدور', error: true);
      return;
    }
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.post('/api/admin/ids/assign', {
        'userId': u['userId'] ?? u['id'],
        if (revoke) 'id': null else if (id.isNotEmpty) 'id': id,
        if (id.isNotEmpty && !revoke) 'durationDays': int.tryParse(_grantDays.text.trim()) ?? 0,
        'role': _role,
      }),
      success: revoke ? 'سُحب الرقم المميز وعاد المستخدم لرقمه الأساسي' : 'تم الحفظ للمستخدم',
    );
    if (ok) widget.onReload();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final owners = asMapList(d['owners']);
    final sales = asMapList(d['sales']);
    final roles = asMapList(d['roles']);
    return ListView(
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
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: LinearGradient(colors: _tierColors[t['id']] ?? const [Colors.grey, Colors.white]),
                        ),
                        child: Text('${t['label']}', style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1F1300))),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text('${fmtNum(t['available'])} رقم بهذا النمط', style: const TextStyle(color: AdminColors.muted))),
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
            labelText: 'أرقام محجوزة لا تُباع (افصل بفاصلة)',
            helperText: 'مثال: 1، 2، 100، 777 — يمكن منحها فقط من هنا',
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.save_rounded),
          label: const Text('حفظ الدرجات والأسعار'),
        ),
        const SectionHeader('منح رقم أو لون دور لمستخدم'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                UserPickerField(session: widget.session, onSelected: (u) => setState(() => _user = u)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _grantId,
                        keyboardType: TextInputType.number,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(labelText: 'الرقم (حتى المحجوز أو القصير)'),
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
                const Text('لون الدور بجانب الرقم', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(label: const Text('تلقائي حسب الحساب'), selected: _role.isEmpty, onSelected: (_) => setState(() => _role = '')),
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
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(onPressed: _grant, icon: const Icon(Icons.card_giftcard_rounded), label: const Text('منح / حفظ')),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: AdminColors.danger),
                      onPressed: () => _grant(revoke: true),
                      icon: const Icon(Icons.undo_rounded),
                      label: const Text('سحب الرقم'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        SectionHeader('المالكون (${owners.length})'),
        if (owners.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('لا يوجد بعد', style: TextStyle(color: AdminColors.muted))),
        for (final o in owners)
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: (_tierColors[o['tier']] ?? const [Colors.grey, Colors.white]).first,
                child: const Icon(Icons.tag_rounded, color: Colors.white),
              ),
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
    );
  }
}
