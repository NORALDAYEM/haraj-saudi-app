import 'package:flutter/material.dart';

import '../control_kit.dart';
import '../country_env.dart';
import '../flag.dart';
import '../session.dart';
import '../ui.dart';
import 'admins.dart' show openCountryAdmin;
import 'country_rules.dart' show CountryPicker;

/// لوحة الدولة: أرقامها، وفتح بيئتها، ونسخ بيئة دولة أخرى إليها أو إرجاعها، ومن يديرها.
class CountryDesk extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> data;
  final String iso;
  final String name;

  /// تعديلات غير محفوظة في الصفحة: تُحفظ قبل النسخ أو الإرجاع.
  final bool dirty;
  final ValueChanged<Map<String, dynamic>> onData;
  const CountryDesk({super.key, required this.session, required this.data, required this.iso, required this.name, required this.dirty, required this.onData});

  @override
  State<CountryDesk> createState() => _CountryDeskState();
}

class _CountryDeskState extends State<CountryDesk> {
  List<Map<String, dynamic>>? _admins;
  bool _busy = false;

  AdminSession get _s => widget.session;
  Map<String, dynamic> get _row => asMapList(widget.data['countries']).where((c) => c['id'] == widget.iso).firstOrNull ?? const {};
  bool get _canAdmins => _s.can('admins.manage') && !_s.staffPortal;
  static List<String> _countriesOf(Map<String, dynamic> a) => [for (final c in asMap(a['limits'])['countries'] as List? ?? const []) '$c'];

  @override
  void initState() {
    super.initState();
    if (_canAdmins) _loadAdmins();
  }

  Future<void> _loadAdmins() async {
    try {
      final d = await _s.guard(() => _s.api.get('/api/admin/admins'));
      if (mounted) setState(() => _admins = asMapList(d['admins']));
    } catch (_) {
      if (mounted) setState(() => _admins = null);
    }
  }

  Future<void> _openEnv() async {
    if (!await UnsavedGuard.canLeave() || !mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    await openEnvironment(_s, widget.iso, widget.name);
  }

  Future<void> _copy() async {
    final picked = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => CountryPicker(all: [for (final c in asMapList(widget.data['all'])) if (c['iso'] != widget.iso) c], selected: const [], single: true),
    );
    final from = picked?.firstOrNull;
    if (from == null || !mounted) return;
    final name = '${asMapList(widget.data['all']).where((c) => c['iso'] == from).firstOrNull?['name'] ?? from}';
    if (await confirm(context, 'نسخ بيئة $name إلى ${widget.name}؟', 'تصبح إعدادات ${widget.name} وأقسامها ونصوصها وثيمها مثل $name، ويُستبدل ما خصصته لها. لا يتغير حظر الدولة ولا المستخدمون والإعلانات.', ok: 'نسخ')) await _send(from);
  }

  Future<void> _reset() async {
    if (await confirm(context, 'إرجاع ${widget.name} كما في كل الدول؟', 'يُحذف كل ما خصصته لهذه الدولة: الإعدادات والأقسام والنصوص والثيم. لا يتغير حظر الدولة ولا المستخدمون والإعلانات.', ok: 'إرجاع', danger: true)) await _send('');
  }

  Future<void> _send(String from) async {
    if (!mounted) return;
    setState(() => _busy = true);
    Map<String, dynamic>? fresh;
    final was = _s.api.country;
    await runAction(context, _s, () async {
      // الطلب داخل بيئة هذه الدولة، ثم تعود اللوحة إلى ما كانت عليه.
      _s.api.country = widget.iso;
      try {
        fresh = await _s.api.post('/api/admin/control/copy', {'from': from});
      } finally {
        _s.api.country = was;
      }
    }, success: from.isEmpty ? 'عادت ${widget.name} كما في كل الدول' : 'نُسخت البيئة إلى ${widget.name}');
    if (!mounted) return;
    setState(() => _busy = false);
    if (fresh?['countries'] is List) widget.onData(fresh!);
  }

  Future<void> _assign(Map<String, dynamic> a, bool on) async {
    final list = _countriesOf(a);
    final next = on ? [...list, widget.iso] : [for (final c in list) if (c != widget.iso) c];
    // قائمة فارغة تعني «كل الدول»، فلا يُترك الحساب بلا دولة من هنا.
    if (next.isEmpty) return showMsg(context, 'هذه دولته الوحيدة. أضف له دولة أخرى أولاً، أو أوقف حسابه من «المسؤولون».', error: true);
    setState(() => _busy = true);
    await runAction(context, _s, () => _s.api.patch('/api/admin/admins/${Uri.encodeComponent('${a['username']}')}', {'limits': {'countries': next}}), success: on ? 'أصبح يدير ${widget.name}' : 'لم يعد يدير ${widget.name}');
    if (!mounted) return;
    setState(() => _busy = false);
    await _loadAdmins();
  }

  Widget _button(String label, IconData icon, VoidCallback onTap, {bool danger = false}) => OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 12), foregroundColor: danger ? AdminColors.danger : null),
        onPressed: _busy || widget.dirty ? null : onTap,
        icon: Icon(icon, size: 18),
        label: Text(label, style: const TextStyle(fontSize: 13)),
      );

  @override
  Widget build(BuildContext context) {
    const muted = TextStyle(color: AdminColors.muted, fontSize: 12.5, height: 1.5);
    final env = (_row['env'] as num?)?.toInt() ?? 0;
    final custom = env > 0 || _row['custom'] == true;
    final mine = [for (final a in _admins ?? const <Map<String, dynamic>>[]) if (a['role'] != 'owner' && _countriesOf(a).isNotEmpty) a];
    final global = (_admins ?? const []).where((a) => a['role'] == 'owner' || _countriesOf(a).isEmpty).length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            FlagImage(widget.iso, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('بيئة ${widget.name}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                Text('${fmtNum(_row['users'] ?? 0)} مستخدم • ${fmtNum(_row['listings'] ?? 0)} إعلان • ${env == 0 ? 'إعداداتها كما في كل الدول' : '${fmtNum(env)} تخصيص'}', style: muted),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (!_s.staffPortal && _s.country != widget.iso) _button('فتح لوحتها', Icons.dashboard_customize_rounded, _openEnv),
            _button('نسخ من دولة', Icons.copy_all_rounded, _copy),
            if (custom) _button('كما في كل الدول', Icons.restart_alt_rounded, _reset, danger: true),
          ]),
          if (widget.dirty) const Padding(padding: EdgeInsets.only(top: 6), child: Text('احفظ التعديلات أولاً لاستخدام هذه الأزرار.', style: muted)),
          if (_canAdmins && _admins != null) ...[
            const Divider(height: 24),
            const Text('مديرو هذه الدولة', style: TextStyle(fontWeight: FontWeight.w800)),
            Text('$global حساب يدير كل الدول. الحسابات المحصورة بدول:', style: muted),
            if (mine.isEmpty) const Text('لا يوجد حساب محصور بدولة.', style: muted),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _busy ? null : () async {
                  if (await openCountryAdmin(context, _s, countries: [widget.iso])) await _loadAdmins();
                },
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: Text('إضافة مدير لدولة ${widget.name}'),
              ),
            ),
            for (final a in mine)
              SwitchListTile(
                key: ValueKey('desk-${a['username']}'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _countriesOf(a).contains(widget.iso),
                onChanged: _busy ? null : (v) => _assign(a, v),
                title: Text('${a['name'] ?? a['username']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Wrap(spacing: 6, children: [
                  for (final c in _countriesOf(a).take(8)) FlagImage(c, size: 14),
                  Text('${(a['permissions'] as List? ?? const []).length} صلاحية${a['active'] == false ? ' • معطّل' : ''}', style: muted),
                ]),
              ),
          ],
        ]),
      ),
    );
  }
}
