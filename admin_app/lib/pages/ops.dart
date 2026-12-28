import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../control_kit.dart' show toLatinDigits;
import '../nav.dart';
import '../session.dart';
import '../ui.dart';
import 'signing_card.dart';

// ─────────────────────────── صفحة المفاتيح (المالك فقط) ───────────────────────────

class KeysPage extends StatefulWidget {
  final AdminSession session;
  const KeysPage({super.key, required this.session});

  @override
  State<KeysPage> createState() => _KeysPageState();
}

class _KeysPageState extends State<KeysPage> {
  final _key = GlobalKey<LoaderState>();
  final Map<String, TextEditingController> _ctrls = {};
  final Map<String, String> _options = {};
  final Set<String> _reveal = {};
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctrl(Map<String, dynamic> k) => _ctrls.putIfAbsent(
        k['id'].toString(),
        () => TextEditingController(text: k['secret'] == true ? '' : k['value']?.toString() ?? ''),
      );

  Future<void> _save(List<Map<String, dynamic>> all) async {
    final values = <String, dynamic>{};
    for (final k in all) {
      if (k['editable'] != true) continue;
      final id = k['id'].toString();
      if (k['options'] is List) {
        final v = _options[id];
        if (v != null && v != k['value']) values[id] = v;
        continue;
      }
      final text = _ctrls[id]?.text.trim() ?? '';
      if (k['secret'] == true) {
        if (text.isNotEmpty) values[id] = text; // السري لا يُرسل إلا إذا كُتب جديد
      } else if (text != (k['value']?.toString() ?? '')) {
        values[id] = text;
      }
    }
    if (values.isEmpty) {
      showMsg(context, 'لا توجد تغييرات');
      return;
    }
    setState(() => _saving = true);
    final ok = await runAction(context, widget.session, () => widget.session.api.put('/api/admin/keys', {'values': values}),
        success: 'تم حفظ المفاتيح وتفعيلها فوراً');
    if (mounted) setState(() => _saving = false);
    if (ok) {
      for (final k in all.where((k) => k['secret'] == true)) {
        _ctrls[k['id'].toString()]?.clear();
      }
      _key.currentState?.reload();
    }
  }

  Future<void> _clear(Map<String, dynamic> k) async {
    if (!await confirm(context, 'حذف ${k['label']}؟', 'ستتوقف الخدمة المرتبطة بهذا المفتاح حتى تضيفه مرة أخرى.', ok: 'حذف', danger: true) || !mounted) return;
    final ok = await runAction(context, widget.session,
        () => widget.session.api.put('/api/admin/keys', {'values': {k['id']: ''}}),
        success: 'تم حذف المفتاح');
    if (ok) {
      _ctrls.remove(k['id'].toString())?.dispose();
      _key.currentState?.reload();
    }
  }

  /// ملف JSON من Firebase: يُرسل للخادم فور اختياره، ولا يُحفظ على الجوال.
  Future<void> _pickFile(Map<String, dynamic> k) async {
    final String text;
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['json'], withData: true);
      final bytes = r == null || r.files.isEmpty ? null : r.files.first.bytes;
      if (bytes == null) return;
      text = utf8.decode(bytes);
    } catch (_) {
      if (mounted) showMsg(context, 'تعذرت قراءة الملف', error: true);
      return;
    }
    if (!mounted) return;
    final ok = await runAction(context, widget.session, () => widget.session.api.put('/api/admin/keys', {'values': {k['id']: text}}),
        success: 'تم فحص الملف وحفظه مشفراً');
    if (ok) _key.currentState?.reload();
  }

  static const _groupIcons = {
    'wallet': Icons.account_balance_wallet_rounded,
    'sms': Icons.sms_rounded,
    'server': Icons.dns_rounded,
    'storage': Icons.cloud_rounded,
    'maps': Icons.map_rounded,
    'push': Icons.phonelink_ring_rounded,
    'build': Icons.rocket_launch_rounded,
  };

  bool _testing = false;

  Future<void> _testStorage() async {
    setState(() => _testing = true);
    await runAction(context, widget.session, () => widget.session.api.post('/api/admin/keys/test-storage'),
        success: 'التخزين السحابي يعمل. الملفات الجديدة تُحفظ فيه، وبدأ نقل الصور القديمة');
    if (mounted) setState(() => _testing = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.session.can('keys.view') && !widget.session.can('keys.manage')) {
      return const EmptyView('لا تملك صلاحية عرض المفاتيح', icon: Icons.lock_rounded);
    }
    final canManage = widget.session.can('keys.manage');
    return Loader(
      key: _key,
      session: widget.session,
      load: () => widget.session.api.get('/api/admin/keys'),
      builder: (context, d, reload) {
        final groups = asMapList(d['groups']);
        final all = [for (final g in groups) ...asMapList(g['keys'])];
        return Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Pill('الرسائل: ${d['smsProvider']}',
                          color: (d['smsProvider'] == 'none' || d['smsProvider'] == 'dev') ? AdminColors.danger : AdminColors.primary),
                      Pill(d['paypalConfigured'] == true ? 'PayPal مفعّل' : 'PayPal غير مفعّل',
                          color: d['paypalConfigured'] == true ? AdminColors.primary : AdminColors.gold),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'المفاتيح تُحفظ مشفرة على السيرفر ولا تظهر كاملة لأحد. القيم المضبوطة في Render تتقدم على هذه الصفحة.',
                    style: TextStyle(color: AdminColors.muted, fontSize: 12),
                  ),
                  for (final g in groups) ...[
                    SectionHeader(g['label'].toString()),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(children: [
                              Icon(_groupIcons[g['id']] ?? Icons.key_rounded, color: AdminColors.primary),
                              const SizedBox(width: 8),
                              Expanded(child: Text(g['label'].toString(), style: const TextStyle(fontWeight: FontWeight.w800))),
                            ]),
                            for (final k in asMapList(g['keys'])) _keyField(k),
                            if (g['id'] == 'build') ...[
                              const Divider(height: 32),
                              SigningCard(session: widget.session),
                            ],
                            if (g['id'] == 'storage') ...[
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                onPressed: _testing || !canManage ? null : _testStorage,
                                icon: const Icon(Icons.cloud_done_rounded),
                                label: Text(_testing ? 'جاري الاختبار...' : 'اختبار الاتصال بالتخزين (بعد الحفظ)'),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'بعد التفعيل تُحفظ كل الصور والفيديو والرسائل الصوتية الجديدة في السحابة، وتُنقل الملفات القديمة إليها تلقائياً. الحالة والنقل والنسخ الاحتياطي في «الصور والملفات › التخزين السحابي».',
                                style: TextStyle(color: AdminColors.muted, fontSize: 12),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _saving || !canManage ? null : () => _save(all),
                    icon: Icon(canManage ? Icons.save_rounded : Icons.lock_rounded),
                    label: Text(!canManage ? 'عرض فقط — لا تملك صلاحية تعديل المفاتيح' : _saving ? 'جاري الحفظ...' : 'حفظ المفاتيح'),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _keyField(Map<String, dynamic> k) {
    final id = k['id'].toString();
    final configured = k['configured'] == true;
    final src = k['source']?.toString() ?? 'none';
    final editable = k['editable'] == true;
    final status = Pill(
      src == 'env' ? 'من Render' : configured ? 'مضبوط' : 'غير مضبوط',
      color: configured ? AdminColors.primary : AdminColors.muted,
    );
    Widget input;
    if (k['options'] is List) {
      final opts = (k['options'] as List).map((e) => e.toString()).toList();
      final current = _options[id] ?? (k['value']?.toString().isNotEmpty == true ? k['value'].toString() : opts.first);
      input = SegmentedButton<String>(
        segments: [for (final o in opts) ButtonSegment(value: o, label: Text(o))],
        selected: {current},
        onSelectionChanged: editable ? (v) => setState(() => _options[id] = v.first) : null,
      );
    } else if (k['file'] == 'json') {
      input = ActionButton(
        label: configured ? 'استبدال الملف' : 'اختيار الملف من الجوال',
        icon: Icons.upload_file_rounded,
        outlined: true,
        onPressed: editable ? () => _pickFile(k) : null,
      );
    } else {
      final secret = k['secret'] == true;
      input = TextField(
        controller: _ctrl(k),
        enabled: editable,
        obscureText: secret && !_reveal.contains(id),
        textDirection: TextDirection.ltr,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: k['label'].toString(),
          hintText: secret
              ? (configured ? 'محفوظ ${k['hint']} — اكتب قيمة جديدة للاستبدال' : 'الصق المفتاح هنا')
              : null,
          suffixIcon: secret && editable
              ? IconButton(
                  tooltip: _reveal.contains(id) ? 'إخفاء' : 'إظهار ما كتبته',
                  icon: Icon(_reveal.contains(id) ? Icons.visibility_off_rounded : Icons.visibility_rounded),
                  onPressed: () => setState(() => _reveal.contains(id) ? _reveal.remove(id) : _reveal.add(id)),
                )
              : null,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(k['label'].toString(), style: const TextStyle(fontWeight: FontWeight.w700))),
              status,
              if (editable && configured && src == 'admin')
                IconButton(
                  tooltip: 'حذف',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _clear(k),
                  icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger, size: 20),
                ),
            ],
          ),
          const SizedBox(height: 6),
          input,
          const SizedBox(height: 4),
          Text(k['help'].toString(), style: const TextStyle(color: AdminColors.muted, fontSize: 12, height: 1.5)),
        ],
      ),
    );
  }
}

// ─────────────────────────── إحصائيات التطبيق ───────────────────────────

class StatsPage extends StatefulWidget {
  final AdminSession session;
  const StatsPage({super.key, required this.session});

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  final _key = GlobalKey<LoaderState>();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _key.currentState?.reload(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Loader(
      key: _key,
      session: widget.session,
      cacheKey: () => '/api/admin/stats',
      load: () => widget.session.api.get('/api/admin/stats'),
      builder: (context, d, reload) {
        Map<String, dynamic> m(String k) => d[k] is Map ? Map<String, dynamic>.from(d[k] as Map) : const {};
        final installs = m('installs'), opens = m('opens'), active = m('active'), users = m('users');
        final admins = m('admins'), support = m('support'), platforms = m('platforms');
        final days = asMapList(d['days']);
        final maxOpens = days.fold<num>(1, (a, x) => (x['opens'] as num? ?? 0) > a ? x['opens'] as num : a);
        Widget grid(List<Widget> tiles) => GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: MediaQuery.of(context).size.width > 700 ? 6 : MediaQuery.of(context).size.width < 380 ? 2 : 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                mainAxisExtent: MediaQuery.textScalerOf(context).scale(82),
              ),
              children: tiles,
            );
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const SectionHeader('الآن'),
            grid([
              StatTile(label: 'متصلون الآن', value: fmtNum(users['onlineNow']), icon: Icons.wifi_tethering_rounded, hint: 'آخر 3 دقائق'),
              StatTile(label: 'أجهزة تعمل الآن', value: fmtNum(active['now']), icon: Icons.phone_android_rounded, color: AdminColors.info),
              StatTile(label: 'مشرفون متصلون', value: '${fmtNum(admins['onlineNow'])} / ${fmtNum(admins['active'])}', icon: Icons.support_agent_rounded, color: AdminColors.gold),
              StatTile(label: 'دعم بالانتظار', value: fmtNum(support['waiting']), icon: Icons.hourglass_top_rounded, color: AdminColors.danger, hint: 'مفتوحة: ${fmtNum(support['open'])}'),
            ]),
            const SectionHeader('التثبيت والحذف'),
            grid([
              StatTile(label: 'إجمالي التثبيتات', value: fmtNum(installs['total']), icon: Icons.download_rounded),
              StatTile(label: 'تثبيتات اليوم', value: fmtNum(installs['today']), icon: Icons.today_rounded, hint: 'الأسبوع: ${fmtNum(installs['week'])}'),
              StatTile(label: 'أجهزة نشطة (30 يوماً)', value: fmtNum(active['month']), icon: Icons.verified_rounded, color: AdminColors.info, hint: 'الأسبوع: ${fmtNum(active['week'])}'),
              StatTile(label: 'محذوف/متوقف (تقدير)', value: fmtNum(installs['inactive30d']), icon: Icons.delete_sweep_rounded, color: AdminColors.danger, hint: 'لم يُفتح منذ 30 يوماً'),
            ]),
            const SectionHeader('مرات الفتح والمستخدمون'),
            grid([
              StatTile(label: 'فتح اليوم', value: fmtNum(opens['today']), icon: Icons.touch_app_rounded),
              StatTile(label: 'فتح هذا الأسبوع', value: fmtNum(opens['week']), icon: Icons.date_range_rounded, hint: 'الإجمالي: ${fmtNum(opens['total'])}'),
              StatTile(label: 'المستخدمون المسجلون', value: fmtNum(users['total']), icon: Icons.groups_rounded, color: AdminColors.info, hint: 'جدد اليوم: ${fmtNum(users['newToday'])}'),
              StatTile(label: 'نشطون اليوم', value: fmtNum(active['day']), icon: Icons.insights_rounded, color: AdminColors.gold, hint: 'محظورون: ${fmtNum(users['banned'])}'),
            ]),
            const SectionHeader('مرات الفتح آخر 14 يوماً'),
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 10),
                child: SizedBox(
                  height: 150,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final day in days)
                        Expanded(
                          child: Tooltip(
                            message: '${day['day']}\nفتح: ${day['opens']} • تثبيت: ${day['installs']}',
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 2),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  FittedBox(child: Text('${day['opens']}', style: const TextStyle(fontSize: 11, color: AdminColors.muted))),
                                  const SizedBox(height: 2),
                                  Container(
                                    height: 96 * ((day['opens'] as num? ?? 0) / maxOpens).toDouble() + 2,
                                    decoration: BoxDecoration(
                                      color: AdminColors.primary,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  FittedBox(child: Text(day['day'].toString().substring(8), style: const TextStyle(fontSize: 11, color: AdminColors.muted))),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SectionHeader('الأنظمة'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final e in platforms.entries) Pill('${e.key}: ${fmtNum(e.value)}', color: AdminColors.info)],
            ),
            const SectionHeader('المشرفون'),
            Card(
              child: Column(
                children: [
                  for (final a in asMapList(admins['list']))
                    ListTile(
                      leading: CircleAvatar(
                        backgroundColor: (a['online'] == true ? AdminColors.primary : AdminColors.muted).withValues(alpha: 0.2),
                        child: Icon(Icons.person_rounded, color: a['online'] == true ? AdminColors.primary : AdminColors.muted),
                      ),
                      title: Text(a['name']?.toString() ?? ''),
                      subtitle: Text('${a['role']} • آخر نشاط: ${fmtDate(a['lastActiveAt'])}'),
                      trailing: a['online'] == true
                          ? const Pill('متصل')
                          : a['active'] == false
                              ? const Pill('موقوف', color: AdminColors.danger)
                              : null,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const Text('الحذف لا يبلغ به أندرويد أي تطبيق، لذلك يُقدّر بالأجهزة التي لم تفتح التطبيق 30 يوماً.',
                style: TextStyle(color: AdminColors.muted, fontSize: 12)),
          ],
        );
      },
    );
  }
}

// ─────────────────────────── الدعم الفني ───────────────────────────

class SupportPage extends StatefulWidget {
  final AdminSession session;
  const SupportPage({super.key, required this.session});

  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> {
  static const _filters = {'active': 'الكل النشط', 'waiting': 'بالانتظار', 'mine': 'محادثاتي', 'closed': 'المغلقة'};
  late String _status = NavArgs.of('tickets', 'status') ?? 'active';
  String _category = '';
  Map<String, dynamic> _categories = const {};
  String get _path => '/api/admin/support?status=$_status${_category.isEmpty ? '' : '&category=$_category'}';
  final _key = GlobalKey<LoaderState>();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _key.currentState?.reload(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            children: [
              for (final e in _filters.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(e.value),
                    selected: _status == e.key,
                    onSelected: (_) {
                      setState(() => _status = e.key);
                      _key.currentState?.reload();
                    },
                  ),
                ),
            ],
          ),
        ),
        if (_categories.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: DropdownButtonFormField<String>(
              initialValue: _category,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'قسم الدعم'),
              items: [
                const DropdownMenuItem(value: '', child: Text('كل الأقسام')),
                for (final e in _categories.entries) DropdownMenuItem(value: e.key, child: Text('${e.value}')),
              ],
              onChanged: (v) {
                setState(() => _category = v ?? '');
                _key.currentState?.reload();
              },
            ),
          ),
        Expanded(
          child: Loader(
            key: _key,
            session: widget.session,
            cacheKey: () => _path,
            load: () async {
              final d = await widget.session.api.get(_path);
              final c = asMap(d['categories']);
              if (mounted && c.length != _categories.length) setState(() => _categories = c);
              return d;
            },
            builder: (context, d, reload) {
              final list = asMapList(d['tickets']);
              if (list.isEmpty) return const EmptyView('لا توجد محادثات', icon: Icons.support_agent_rounded);
              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final t = list[i];
                  final waiting = t['status'] == 'waiting';
                  final last = t['lastMessage'] is Map ? t['lastMessage'] as Map : const {};
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: (waiting ? AdminColors.danger : AdminColors.primary).withValues(alpha: 0.2),
                        child: Icon(waiting ? Icons.hourglass_top_rounded : Icons.support_agent_rounded,
                            color: waiting ? AdminColors.danger : AdminColors.primary),
                      ),
                      title: Text('${t['number'] != null ? '#${t['number']}  ' : ''}${t['userName']}  •  ${t['subject']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${last['text'] ?? ''}\n${[t['categoryLabel'], t['partyLabel']].where((x) => '${x ?? ''}'.isNotEmpty).map((x) => '$x • ').join()}${fmtDate(t['updatedAt'])}'
                          '${(t['agentName']?.toString() ?? '').isNotEmpty ? ' • ${t['agentName']}' : ''}',
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                      isThreeLine: true,
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Pill(waiting ? 'بالانتظار' : t['status'] == 'open' ? 'جارية' : 'مغلقة',
                              color: waiting ? AdminColors.danger : t['status'] == 'open' ? AdminColors.primary : AdminColors.muted),
                          if ((t['unread'] as num? ?? 0) > 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: CircleAvatar(
                                radius: 10,
                                backgroundColor: AdminColors.gold,
                                child: Text('${t['unread']}', style: const TextStyle(fontSize: 11, color: Colors.black)),
                              ),
                            ),
                        ],
                      ),
                      onTap: () async {
                        await Navigator.push(context,
                            MaterialPageRoute(builder: (_) => SupportTicketPage(session: widget.session, id: t['id'].toString())));
                        _key.currentState?.reload();
                      },
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class SupportTicketPage extends StatefulWidget {
  final AdminSession session;
  final String id;
  const SupportTicketPage({super.key, required this.session, required this.id});

  @override
  State<SupportTicketPage> createState() => _SupportTicketPageState();
}

class _SupportTicketPageState extends State<SupportTicketPage> {
  Map<String, dynamic>? _ticket;
  Map<String, dynamic>? _dossier;
  Map<String, dynamic> _categories = const {};
  late final bool _noDossier = !widget.session.canAny(const ['support.chat', 'users.dossier']);
  String? _error;
  final _msg = TextEditingController();
  Timer? _timer;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _msg.dispose();
    super.dispose();
  }

  bool _loadingNow = false;
  String _sig = '';

  Future<void> _load({bool silent = false}) async {
    // تحديث دوري: لا طلب جديد قبل انتهاء السابق، ولا إعادة رسم إن لم يتغير شيء.
    if (silent && _loadingNow) return;
    _loadingNow = true;
    try {
      final d = await widget.session.guard(() => widget.session.api.get('/api/admin/support/${widget.id}'));
      if (!mounted) return;
      final sig = jsonEncode(d);
      if (silent && sig == _sig) return;
      _sig = sig;
      setState(() {
        _ticket = Map<String, dynamic>.from(d['ticket'] as Map);
        _categories = asMap(d['categories']);
        _dossier = d['dossier'] is Map ? Map<String, dynamic>.from(d['dossier'] as Map) : null;
        _error = null;
      });
    } catch (e) {
      if (mounted && !silent) setState(() => _error = adminError(e));
    } finally {
      _loadingNow = false;
    }
  }

  bool _acting = false;

  Future<void> _act(String path, String success) async {
    if (_acting) return;
    setState(() => _acting = true);
    final ok = await runAction(context, widget.session, () => widget.session.api.post('/api/admin/support/${widget.id}$path', {}), success: success);
    if (!mounted) return;
    setState(() => _acting = false);
    if (ok) await _load();
  }

  Future<void> _transfer() async {
    final c = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(title: const Text('تحويل إلى قسم آخر'), children: [
        for (final e in _categories.entries)
          if (e.key != _ticket?['category']) SimpleDialogOption(onPressed: () => Navigator.pop(c, e.key), child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('${e.value}'))),
      ]),
    );
    if (c == null || !mounted) return;
    setState(() => _acting = true);
    final ok = await runAction(context, widget.session, () => widget.session.api.post('/api/admin/support/${widget.id}/transfer', {'category': c}), success: 'حُوّلت المحادثة');
    if (!mounted) return;
    setState(() => _acting = false);
    // قد لا يكون القسم الجديد من أقسام هذا المشرف، فيعود إلى القائمة.
    if (ok) Navigator.pop(context);
  }

  Future<void> _close() async {
    if (!await confirm(context, 'إغلاق المحادثة؟', 'ستُغلق محادثة «${_ticket?['userName'] ?? ''}» ولن يمكن الرد فيها.', ok: 'إغلاق') || !mounted) return;
    await _act('/close', 'تم إغلاق المحادثة');
  }

  /// يضيف العملات لصاحب المحادثة بعد استلام المبلغ منه، برقم إيصال لا يتكرر.
  Future<void> _topup() async {
    final want = asMap(_ticket?['want']);
    final d = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _TopupDialog(want: want, name: '${_ticket?['userName'] ?? ''}'));
    if (d == null || !mounted) return;
    setState(() => _acting = true);
    final ok = await runAction(context, widget.session, () => widget.session.api.post('/api/admin/support/${widget.id}/topup', d), success: 'أُضيفت ${d['coins']} عملة وأُشعر المستخدم');
    if (!mounted) return;
    setState(() => _acting = false);
    if (ok) await _load();
  }

  Future<void> _send() async {
    final text = _msg.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.session.guard(() => widget.session.api.post('/api/admin/support/${widget.id}/messages', {'text': text}));
      _msg.clear();
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, adminError(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _ticket;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t == null ? 'محادثة الدعم' : '${t['userName']}'),
          bottom: const TabBar(tabs: [Tab(text: 'المحادثة'), Tab(text: 'بيانات المستخدم')]),
          actions: [
            if (t != null && _canTopup(t)) IconButton(tooltip: 'شحن عملات', onPressed: _acting ? null : _topup, icon: const Icon(Icons.monetization_on_rounded)),
            if (t != null && t['status'] != 'closed' && _categories.length > 1 && widget.session.can('support.chat'))
              IconButton(tooltip: 'تحويل إلى قسم آخر', onPressed: _acting ? null : _transfer, icon: const Icon(Icons.swap_horiz_rounded)),
            if (t != null && t['status'] != 'closed' && widget.session.can('support.close'))
              IconButton(
                tooltip: 'إغلاق المحادثة',
                onPressed: _acting ? null : _close,
                icon: const Icon(Icons.task_alt_rounded),
              ),
          ],
        ),
        body: t == null
            ? Center(child: _error == null ? const CircularProgressIndicator() : ErrorView(_error!, onRetry: _load))
            : TabBarView(children: [_chat(t), if (_noDossier) const EmptyView('لا تملك صلاحية ملف المستخدم الكامل', icon: Icons.lock_outline_rounded) else UserDossierView(session: widget.session, dossier: _dossier)]),
      ),
    );
  }

  bool _canTopup(Map<String, dynamic> t) => t['status'] != 'closed' && '${t['userId'] ?? ''}'.isNotEmpty && widget.session.can('support.topup');

  Widget _chat(Map<String, dynamic> t) {
    final msgs = asMapList(t['messages']);
    final waiting = t['status'] == 'waiting';
    final closed = t['status'] == 'closed';
    final canReply = widget.session.can('support.chat');
    final mine = t['agent'] == widget.session.profile?.username;
    final about = [t['categoryLabel'], t['partyLabel'], asMap(t['ref'])['title']].where((x) => '${x ?? ''}'.isNotEmpty).join(' • ');
    return Column(
      children: [
        if (about.isNotEmpty) ListTile(dense: true, leading: const Icon(Icons.link_rounded), title: Text(about)),
        if (t['want'] case final Map want)
          Card(
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                const Icon(Icons.monetization_on_rounded, color: AdminColors.gold),
                const SizedBox(width: 10),
                Expanded(child: Text('يريد شحن ${want['coins']} عملة بمبلغ ${fmtNum(want['sar'])} ريال', style: const TextStyle(fontWeight: FontWeight.w800))),
                if (_canTopup(t)) ...[const SizedBox(width: 8), FilledButton(onPressed: _acting ? null : _topup, child: const Text('شحن'))],
              ]),
            ),
          ),
        if (waiting)
          Container(
            width: double.infinity,
            color: AdminColors.danger.withValues(alpha: 0.15),
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(child: Text(canReply ? 'المستخدم بانتظار مشرف. استلم المحادثة للرد عليه.' : 'المستخدم بانتظار مشرف.')),
                if (canReply) ActionButton(label: 'استلام', onPressed: () => _act('/claim', 'استلمت المحادثة')),
              ],
            ),
          )
        else if (!closed && !mine)
          Container(
            width: double.infinity,
            color: AdminColors.gold.withValues(alpha: 0.12),
            padding: const EdgeInsets.all(10),
            child: Text('يتولاها: ${t['agentName']}', textAlign: TextAlign.center),
          ),
        Expanded(
          child: ListView.builder(
            reverse: true,
            padding: const EdgeInsets.all(12),
            itemCount: msgs.length,
            itemBuilder: (_, i) {
              final m = msgs[msgs.length - 1 - i];
              final from = m['from'];
              if (from == 'system') {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(m['text'].toString(),
                      textAlign: TextAlign.center, style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
                );
              }
              final agent = from == 'agent';
              return Align(
                alignment: agent ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.all(10),
                  constraints: const BoxConstraints(maxWidth: 320),
                  decoration: BoxDecoration(
                    color: agent ? AdminColors.primary.withValues(alpha: 0.25) : AdminColors.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AdminColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (agent) Text(m['agentName']?.toString() ?? '', style: const TextStyle(fontSize: 11, color: AdminColors.primary)),
                      Text(m['text'].toString()),
                      Text(fmtDate(m['at']), style: const TextStyle(fontSize: 11, color: AdminColors.muted)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (!closed && canReply)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _msg,
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(hintText: 'اكتب ردك للمستخدم...'),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(tooltip: 'إرسال', onPressed: _sending ? null : _send, icon: const Icon(Icons.send_rounded)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// ملف المستخدم الكامل للمشرف: الحساب، الرصيد، الطلبات المعلقة، الدردشات.
class UserDossierPage extends StatelessWidget {
  final AdminSession session;
  final String userId;
  final String name;
  const UserDossierPage({super.key, required this.session, required this.userId, required this.name});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('ملف $name')),
        body: Loader(
          session: session,
          load: () => session.api.get('/api/admin/users/${Uri.encodeComponent(userId)}/dossier'),
          builder: (context, d, reload) => UserDossierView(session: session, dossier: d),
        ),
      );
}

class UserDossierView extends StatelessWidget {
  final AdminSession session;
  final Map<String, dynamic>? dossier;
  const UserDossierView({super.key, required this.session, required this.dossier});

  @override
  Widget build(BuildContext context) {
    final d = dossier;
    if (d == null) return const EmptyView('المستخدم غير موجود', icon: Icons.person_off_rounded);
    final u = Map<String, dynamic>.from(d['user'] as Map);
    final device = u['device'] is Map ? u['device'] as Map : const {};
    final loc = u['location'] is Map ? u['location'] as Map : const {};
    final kyc = d['kyc'] is Map ? d['kyc'] as Map : const {};
    final listings = d['listings'] is Map ? d['listings'] as Map : const {};
    final purchases = asMapList(d['pendingPurchases']);
    final shipping = asMapList(d['pendingShipping']);
    final chats = asMapList(d['chats']);
    Widget kv(String k, Object? v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 110, child: Text(k, style: const TextStyle(color: AdminColors.muted))),
              Expanded(child: SelectableText('${v ?? '—'}')),
            ],
          ),
        );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (u['account'] is Map) ...[
                  kv('نوع الحساب', asMap(u['account'])['label']),
                  if ('${asMap(u['account'])['businessName'] ?? ''}'.isNotEmpty) kv('النشاط', asMap(u['account'])['businessName']),
                ],
                kv('الاسم', u['name']),
                kv('الجوال', ltr(u['phone'])),
                kv('الدولة', u['country']),
                kv('المعرف', ltr(u['userId'])),
                kv('الرصيد', '${u['balance']} عملة'),
                kv('التوثيق', '${kyc['status']} ${kyc['maskedId'] ?? ''}'),
                kv('الإعلانات', '${listings['active']} نشط من ${listings['total']}'),
                kv('الجوال/النظام', '${device['brand'] ?? ''} ${device['model'] ?? ''} ${device['osVersion'] ?? ''}'.trim()),
                kv('الموقع', [loc['district'], loc['city']].where((e) => e != null && '$e'.isNotEmpty).join('، ')),
                kv('انضم', fmtDate(u['createdAt'])),
                kv('آخر نشاط', fmtDate(u['lastSeenAt'])),
                if (u['banned'] == true) kv('محظور', u['bannedReason']),
              ],
            ),
          ),
        ),
        SectionHeader('طلبات النقل المعلقة (${shipping.length})'),
        if (shipping.isEmpty) const Text('لا يوجد', style: TextStyle(color: AdminColors.muted)),
        for (final r in shipping)
          Card(
            child: ListTile(
              leading: const Icon(Icons.local_shipping_rounded, color: AdminColors.gold),
              title: Text('${r['vehicle'] ?? ''} • ${r['status']}'),
              subtitle: Text('${r['pickup'] is Map ? (r['pickup'] as Map)['city'] ?? '' : ''} ← ${r['dropoff'] is Map ? (r['dropoff'] as Map)['city'] ?? '' : ''}\n'
                  '${r['driverName'] != null ? 'السائق: ${r['driverName']} ${ltr(r['driverPhone'])}\n' : ''}${fmtDate(r['createdAt'])}'),
              isThreeLine: true,
            ),
          ),
        SectionHeader('طلبات الشراء المعلقة (${purchases.length})'),
        if (purchases.isEmpty) const Text('لا يوجد', style: TextStyle(color: AdminColors.muted)),
        for (final r in purchases)
          Card(
            child: ListTile(
              leading: const Icon(Icons.shopping_bag_rounded, color: AdminColors.info),
              title: Text('${r['title'] ?? r['listingTitle'] ?? 'طلب شراء'} • ${r['status']}'),
              subtitle: Text(fmtDate(r['createdAt'])),
            ),
          ),
        SectionHeader('دردشات المستخدم (${chats.length})'),
        for (final c in chats)
          Card(
            child: ListTile(
              leading: const Icon(Icons.forum_rounded),
              title: Text('${c['buyerName']} ↔ ${c['sellerName']}'),
              subtitle: Text('${c['listingTitle']}\n${(c['lastMessage'] is Map ? (c['lastMessage'] as Map)['text'] : '') ?? ''}',
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              isThreeLine: true,
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => ChatViewPage(session: session, id: c['id'].toString()))),
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────── مراقبة الدردشات ───────────────────────────

class ChatMonitorPage extends StatefulWidget {
  final AdminSession session;
  const ChatMonitorPage({super.key, required this.session});

  @override
  State<ChatMonitorPage> createState() => _ChatMonitorPageState();
}

class _ChatMonitorPageState extends State<ChatMonitorPage> {
  final _key = GlobalKey<LoaderState>();
  String _q = '';

  @override
  Widget build(BuildContext context) {
    return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'بحث بالاسم أو الجوال أو عنوان الإعلان'),
              onSubmitted: (v) {
                _q = v.trim();
                _key.currentState?.reload();
              },
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Text('القراءة صامتة: لا تظهر للأطراف ولا تغيّر حالة القراءة، وتُسجل في سجل العمليات.',
                style: TextStyle(color: AdminColors.muted, fontSize: 12)),
          ),
          Expanded(
            child: Loader(
              key: _key,
              session: widget.session,
              cacheKey: () => '/api/admin/chats?q=${Uri.encodeQueryComponent(_q)}',
              load: () => widget.session.api.get('/api/admin/chats?q=${Uri.encodeQueryComponent(_q)}'),
              builder: (context, d, reload) {
                final list = asMapList(d['chats']);
                if (list.isEmpty) return const EmptyView('لا توجد دردشات', icon: Icons.forum_outlined);
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final c = list[i];
                    final last = c['lastMessage'] is Map ? c['lastMessage'] as Map : const {};
                    return Card(
                      child: ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.forum_rounded)),
                        title: Text('${c['buyerName']} ↔ ${c['sellerName']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text('${c['listingTitle']}\n${last['text'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis),
                        isThreeLine: true,
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text('${c['messageCount']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text(fmtDate(c['updatedAt']), style: const TextStyle(fontSize: 11, color: AdminColors.muted)),
                          ],
                        ),
                        onTap: () => Navigator.push(context,
                            MaterialPageRoute(builder: (_) => ChatViewPage(session: widget.session, id: c['id'].toString()))),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
    );
  }
}

class ChatViewPage extends StatelessWidget {
  final AdminSession session;
  final String id;
  const ChatViewPage({super.key, required this.session, required this.id});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مراقبة دردشة')),
      body: Loader(
        session: session,
        load: () => session.api.get('/api/admin/chats/$id'),
        builder: (context, d, reload) {
          final c = Map<String, dynamic>.from(d['chat'] as Map);
          final msgs = asMapList(d['messages']);
          return Column(
            children: [
              Container(
                width: double.infinity,
                color: AdminColors.card,
                padding: const EdgeInsets.all(12),
                child: Text('${c['listingTitle']}\nالمشتري: ${c['buyerName']} • البائع: ${c['sellerName']}', textAlign: TextAlign.center),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: msgs.length,
                  itemBuilder: (_, i) {
                    final m = msgs[i];
                    final seller = m['from'] == 'seller';
                    return Align(
                      alignment: seller ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.all(10),
                        constraints: const BoxConstraints(maxWidth: 320),
                        decoration: BoxDecoration(
                          color: seller ? AdminColors.info.withValues(alpha: 0.2) : AdminColors.card,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AdminColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(seller ? c['sellerName'].toString() : c['buyerName'].toString(),
                                style: TextStyle(fontSize: 11, color: seller ? AdminColors.info : AdminColors.gold)),
                            Text(m['location'] != null ? 'موقع مُرسل' : m['text'].toString()),
                            Text(fmtDate(m['at']), style: const TextStyle(fontSize: 11, color: AdminColors.muted)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}


// ─────────────────────────── المواقع المباشرة ───────────────────────────

/// المستخدمون الذين فعّلوا مشاركة موقعهم المباشر (تتحدث كل 30 ثانية).
class LiveLocationsPage extends StatefulWidget {
  final AdminSession session;
  const LiveLocationsPage({super.key, required this.session});

  @override
  State<LiveLocationsPage> createState() => _LiveLocationsPageState();
}

class _LiveLocationsPageState extends State<LiveLocationsPage> {
  final _key = GlobalKey<LoaderState>();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _key.currentState?.reload(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Loader(
      key: _key,
      session: widget.session,
      cacheKey: () => '/api/admin/live-locations',
      load: () => widget.session.api.get('/api/admin/live-locations'),
      builder: (context, d, reload) {
        final list = asMapList(d['users']);
        if (list.isEmpty) {
          return const EmptyView('لا يوجد مستخدم يشارك موقعه الآن', icon: Icons.location_searching_rounded);
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          itemBuilder: (_, i) {
            final u = list[i];
            final stale = u['stale'] == true;
            final trail = asMapList(u['trail']);
            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: (stale ? AdminColors.gold : AdminColors.primary).withValues(alpha: 0.2),
                  child: Icon(Icons.my_location_rounded, color: stale ? AdminColors.gold : AdminColors.primary),
                ),
                title: Text('${u['name']}  ${ltr(u['phone'])}'),
                subtitle: Text(
                  'آخر تحديث: ${fmtDate(u['at'])}${u['speed'] != null ? ' • ${u['speed']} كم/س' : ''}'
                  '${stale ? '\nلم يصل تحديث منذ أكثر من 10 دقائق (ربما أُغلق الجوال أو انقطع الإنترنت)' : ''}',
                ),
                isThreeLine: stale,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'الموقع الحالي',
                      onPressed: () => launchUrl(
                        Uri.parse('https://www.google.com/maps/search/?api=1&query=${u['lat']},${u['lng']}'),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.map_rounded),
                    ),
                    if (trail.length > 1)
                      IconButton(
                        tooltip: 'المسار',
                        onPressed: () {
                          final pts = trail.length > 20 ? trail.sublist(trail.length - 20) : trail;
                          final path = pts.map((p) => '${p['lat']},${p['lng']}').join('/');
                          launchUrl(Uri.parse('https://www.google.com/maps/dir/$path'), mode: LaunchMode.externalApplication);
                        },
                        icon: const Icon(Icons.route_rounded),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

// ─────────────────────────── نصوص وأقسام الواجهة ───────────────────────────

/// تعديل نصوص تطبيق المستخدمين وإظهار أو إخفاء أقسامه بدون برمجة.
class UiTextsPage extends StatefulWidget {
  final AdminSession session;
  const UiTextsPage({super.key, required this.session});

  @override
  State<UiTextsPage> createState() => _UiTextsPageState();
}

class _UiTextsPageState extends State<UiTextsPage> {
  final Map<String, TextEditingController> _ctrls = {};
  Set<String> _hidden = {};
  bool _loaded = false;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await runAction(
      context,
      widget.session,
      () => widget.session.api.put('/api/admin/ui', {
        'texts': {for (final e in _ctrls.entries) e.key: e.value.text.trim()},
        'hidden': _hidden.toList(),
      }),
      success: 'تم الحفظ، ويظهر في تطبيق المستخدمين عند فتحه',
    );
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: widget.session,
      load: () => widget.session.api.get('/api/admin/ui'),
      builder: (context, d, reload) {
        final texts = d['texts'] is Map ? Map<String, dynamic>.from(d['texts'] as Map) : const <String, dynamic>{};
        final sections = d['sections'] is Map ? Map<String, dynamic>.from(d['sections'] as Map) : const <String, dynamic>{};
        final current = d['current'] is Map ? Map<String, dynamic>.from(d['current'] as Map) : const <String, dynamic>{};
        final curTexts = current['texts'] is Map ? Map<String, dynamic>.from(current['texts'] as Map) : const <String, dynamic>{};
        if (!_loaded) {
          _hidden = {for (final h in (current['hidden'] as List? ?? const [])) h.toString()};
          for (final e in texts.entries) {
            final def = (e.value as Map)['def']?.toString() ?? '';
            _ctrls[e.key] = TextEditingController(text: curTexts[e.key]?.toString() ?? def);
          }
          _loaded = true;
        }
        return Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const SectionHeader('إظهار وإخفاء الأقسام'),
                  Card(
                    child: Column(
                      children: [
                        for (final e in sections.entries)
                          SwitchListTile(
                            title: Text('${e.value}'),
                            value: !_hidden.contains(e.key),
                            onChanged: (v) => setState(() => v ? _hidden.remove(e.key) : _hidden.add(e.key)),
                          ),
                      ],
                    ),
                  ),
                  const SectionHeader('نصوص التطبيق'),
                  for (final e in texts.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: TextField(
                        controller: _ctrls[e.key],
                        maxLength: 80,
                        decoration: InputDecoration(
                          labelText: '${(e.value as Map)['label']}',
                          helperText: 'الافتراضي: ${(e.value as Map)['def']}',
                          suffixIcon: IconButton(
                            tooltip: 'استرجاع الافتراضي',
                            icon: const Icon(Icons.restart_alt_rounded),
                            onPressed: () => setState(() => _ctrls[e.key]!.text = '${(e.value as Map)['def']}'),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.save_rounded),
                    label: Text(_saving ? 'جاري الحفظ...' : 'حفظ النصوص والأقسام'),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TopupDialog extends StatefulWidget {
  final Map<String, dynamic> want;
  final String name;
  const _TopupDialog({required this.want, required this.name});

  @override
  State<_TopupDialog> createState() => _TopupDialogState();
}

class _TopupDialogState extends State<_TopupDialog> {
  late final _coins = TextEditingController(text: '${widget.want['coins'] ?? ''}');
  final _ref = TextEditingController();

  @override
  void dispose() {
    _coins.dispose();
    _ref.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = int.tryParse(toLatinDigits(_coins.text.trim())) ?? 0;
    final same = n == widget.want['coins'];
    return AlertDialog(
      title: Text(widget.name.trim().isEmpty ? 'شحن عملات' : 'شحن عملات لـ${widget.name}'),
      scrollable: true,
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: _coins, keyboardType: TextInputType.number, maxLength: 6, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'عدد العملات')),
        TextField(controller: _ref, maxLength: 60, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'رقم عملية الدفع أو الإيصال', helperText: 'لا يُقبل الرقم نفسه مرتين')),
        const SizedBox(height: 8),
        Text(same ? 'تأكد أولاً من استلام ${fmtNum(widget.want['sar'])} ريال. تُضاف العملات فوراً.' : 'تأكد أولاً من استلام المبلغ. تُضاف العملات فوراً.', style: const TextStyle(color: AdminColors.muted, fontSize: 12.5)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(onPressed: n < 1 || _ref.text.trim().length < 4 ? null : () => Navigator.pop(context, {'coins': n, 'reference': _ref.text.trim()}), child: const Text('إضافة العملات')),
      ],
    );
  }
}
