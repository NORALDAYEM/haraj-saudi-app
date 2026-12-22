import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../session.dart';
import '../ui.dart';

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
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('حذف ${k['label']}؟'),
        content: const Text('ستتوقف الخدمة المرتبطة بهذا المفتاح حتى تضيفه مرة أخرى.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AdminColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final ok = await runAction(context, widget.session,
        () => widget.session.api.put('/api/admin/keys', {'values': {k['id']: ''}}),
        success: 'تم حذف المفتاح');
    if (ok) {
      _ctrls.remove(k['id'].toString())?.dispose();
      _key.currentState?.reload();
    }
  }

  static const _groupIcons = {
    'wallet': Icons.account_balance_wallet_rounded,
    'sms': Icons.sms_rounded,
    'server': Icons.dns_rounded,
    'storage': Icons.cloud_rounded,
    'maps': Icons.map_rounded,
    'build': Icons.rocket_launch_rounded,
  };

  bool _testing = false;

  final _cloudKey = GlobalKey<CloudPanelState>();

  Future<void> _testStorage() async {
    setState(() => _testing = true);
    final ok = await runAction(context, widget.session, () => widget.session.api.post('/api/admin/keys/test-storage'),
        success: 'التخزين السحابي يعمل ✅ الملفات الجديدة تُحفظ فيه، وبدأ نقل الصور القديمة');
    if (mounted) setState(() => _testing = false);
    if (ok) _cloudKey.currentState?.refresh();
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
                            if (g['id'] == 'storage') ...[
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                onPressed: _testing ? null : _testStorage,
                                icon: const Icon(Icons.cloud_done_rounded),
                                label: Text(_testing ? 'جاري الاختبار...' : 'اختبار الاتصال بالتخزين (بعد الحفظ)'),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'بعد التفعيل تُحفظ كل الصور والفيديو والرسائل الصوتية الجديدة في السحابة، وتُنقل الملفات القديمة إليها تلقائياً دون تغيير روابطها.',
                                style: TextStyle(color: AdminColors.muted, fontSize: 12),
                              ),
                              const SizedBox(height: 10),
                              CloudPanel(key: _cloudKey, session: widget.session),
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
                crossAxisCount: MediaQuery.of(context).size.width > 700 ? 6 : 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                mainAxisExtent: 82,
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
                                  Text('${day['opens']}', style: const TextStyle(fontSize: 9, color: AdminColors.muted)),
                                  const SizedBox(height: 2),
                                  Container(
                                    height: 110 * ((day['opens'] as num? ?? 0) / maxOpens).toDouble() + 2,
                                    decoration: BoxDecoration(
                                      color: AdminColors.primary,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(day['day'].toString().substring(8), style: const TextStyle(fontSize: 9, color: AdminColors.muted)),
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
  String _status = 'active';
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
        Expanded(
          child: Loader(
            key: _key,
            session: widget.session,
            load: () => widget.session.api.get('/api/admin/support?status=$_status'),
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
                      subtitle: Text('${last['text'] ?? ''}\n${fmtDate(t['updatedAt'])}'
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
        _dossier = d['dossier'] is Map ? Map<String, dynamic>.from(d['dossier'] as Map) : null;
        _error = null;
      });
    } catch (e) {
      if (mounted && !silent) setState(() => _error = adminError(e));
    } finally {
      _loadingNow = false;
    }
  }

  Future<void> _act(String path, [Map<String, dynamic>? body, String? success]) async {
    final ok = await runAction(context, widget.session,
        () => widget.session.api.post('/api/admin/support/${widget.id}$path', body ?? {}),
        success: success);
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
            if (t != null && t['status'] != 'closed')
              IconButton(
                tooltip: 'إغلاق المحادثة',
                onPressed: () => _act('/close', null, 'تم إغلاق المحادثة'),
                icon: const Icon(Icons.task_alt_rounded),
              ),
          ],
        ),
        body: t == null
            ? Center(child: _error == null ? const CircularProgressIndicator() : Text(_error!))
            : TabBarView(children: [_chat(t), _UserDossier(session: widget.session, dossier: _dossier)]),
      ),
    );
  }

  Widget _chat(Map<String, dynamic> t) {
    final msgs = asMapList(t['messages']);
    final waiting = t['status'] == 'waiting';
    final closed = t['status'] == 'closed';
    final mine = t['agent'] == widget.session.profile?.username;
    return Column(
      children: [
        if (waiting)
          Container(
            width: double.infinity,
            color: AdminColors.danger.withValues(alpha: 0.15),
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Expanded(child: Text('المستخدم بانتظار مشرف. استلم المحادثة للرد عليه.')),
                FilledButton(onPressed: () => _act('/claim', null, 'استلمت المحادثة'), child: const Text('استلام')),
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
                      Text(fmtDate(m['at']), style: const TextStyle(fontSize: 10, color: AdminColors.muted)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (!closed)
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
                  IconButton.filled(onPressed: _sending ? null : _send, icon: const Icon(Icons.send_rounded)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// ملف المستخدم الكامل للمشرف: الحساب، الرصيد، الطلبات المعلقة، الدردشات.
class _UserDossier extends StatelessWidget {
  final AdminSession session;
  final Map<String, dynamic>? dossier;
  const _UserDossier({required this.session, required this.dossier});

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
                kv('الاسم', u['name']),
                kv('الجوال', u['phone']),
                kv('الدولة', u['country']),
                kv('المعرف', u['userId']),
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
        SectionHeader('طلبات الشحن المعلقة (${shipping.length})'),
        if (shipping.isEmpty) const Text('لا يوجد', style: TextStyle(color: AdminColors.muted)),
        for (final r in shipping)
          Card(
            child: ListTile(
              leading: const Icon(Icons.local_shipping_rounded, color: AdminColors.gold),
              title: Text('${r['vehicle'] ?? ''} • ${r['status']}'),
              subtitle: Text('${r['pickup'] is Map ? (r['pickup'] as Map)['city'] ?? '' : ''} ← ${r['dropoff'] is Map ? (r['dropoff'] as Map)['city'] ?? '' : ''}\n'
                  '${r['driverName'] != null ? 'السائق: ${r['driverName']} ${r['driverPhone'] ?? ''}\n' : ''}${fmtDate(r['createdAt'])}'),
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
                            Text(fmtDate(c['updatedAt']), style: const TextStyle(fontSize: 10, color: AdminColors.muted)),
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
                            Text(m['location'] != null ? '📍 موقع مُرسل' : m['text'].toString()),
                            Text(fmtDate(m['at']), style: const TextStyle(fontSize: 10, color: AdminColors.muted)),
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
                title: Text('${u['name']}  ${u['phone']}'),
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


/// حالة التخزين السحابي: عدد الملفات محلياً وفي السحابة، نقل القديمة، والنسخ الاحتياطي.
class CloudPanel extends StatefulWidget {
  final AdminSession session;
  const CloudPanel({super.key, required this.session});

  @override
  State<CloudPanel> createState() => CloudPanelState();
}

class CloudPanelState extends State<CloudPanel> {
  Map<String, dynamic>? _d;
  String? _error;
  Timer? _poll;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    try {
      final d = await widget.session.api.get('/api/admin/storage');
      if (!mounted) return;
      setState(() {
        _d = d;
        _error = null;
      });
      final migrating = asMap(d['migration'])['migrating'] == true;
      _poll?.cancel();
      if (migrating) _poll = Timer(const Duration(seconds: 2), refresh);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _act(String path, String ok) async {
    setState(() => _busy = true);
    await runAction(context, widget.session, () => widget.session.api.post(path), success: ok);
    if (mounted) setState(() => _busy = false);
    await refresh();
  }

  String _size(num bytes) {
    if (bytes >= 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    if (bytes >= 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) {
      return _error == null
          ? const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()))
          : Text(_error!, style: const TextStyle(color: AdminColors.danger, fontSize: 12));
    }
    final configured = d['configured'] == true;
    final c = asMap(d['counts']);
    final m = asMap(d['migration']);
    final backups = asMapList(d['backups']);
    final migrating = m['migrating'] == true;
    final total = (m['total'] as num?)?.toInt() ?? 0;
    final moved = (m['moved'] as num?)?.toInt() ?? 0;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: configured ? AdminColors.primary.withValues(alpha: 0.5) : AdminColors.gold.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(configured ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                color: configured ? AdminColors.primary : AdminColors.gold),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                configured ? 'متصل بالـ Bucket: ${d['bucket']}${d['autoBucket'] == true ? ' (أُنشئ تلقائياً)' : ''}' : 'التخزين السحابي غير مفعّل بعد',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            IconButton(onPressed: refresh, icon: const Icon(Icons.refresh_rounded)),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: StatTile(label: 'في السحابة', value: fmtNum(c['cloud']), icon: Icons.cloud_rounded)),
            const SizedBox(width: 8),
            Expanded(
              child: StatTile(
                label: 'محلياً (${_size((c['localBytes'] as num?) ?? 0)})',
                value: fmtNum(c['local']),
                icon: Icons.storage_rounded,
                color: (c['local'] ?? 0) == 0 ? AdminColors.primary : AdminColors.gold,
              ),
            ),
          ]),
          if (migrating) ...[
            const SizedBox(height: 10),
            Text('جاري نقل الملفات للسحابة: $moved من $total', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            LinearProgressIndicator(value: total == 0 ? null : moved / total),
          ] else if ((m['finishedAt'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('آخر نقل: $moved ملف${(m['failed'] ?? 0) != 0 ? ' • تعذّر ${m['failed']}' : ''} • ${fmtDate(m['finishedAt'])}',
                style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
          ],
          if ((m['lastError'] ?? '').toString().isNotEmpty)
            Text('آخر خطأ: ${m['lastError']}', style: const TextStyle(color: AdminColors.danger, fontSize: 12)),
          if ((d['error'] ?? '').toString().isNotEmpty)
            Text('خطأ في الاتصال: ${d['error']}', style: const TextStyle(color: AdminColors.danger, fontSize: 12)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              onPressed: !configured || _busy || migrating || (c['local'] ?? 0) == 0
                  ? null
                  : () => _act('/api/admin/storage/migrate', 'بدأ نقل الصور والملفات القديمة للسحابة'),
              icon: const Icon(Icons.drive_folder_upload_rounded),
              label: const Text('نقل الملفات القديمة'),
            ),
            OutlinedButton.icon(
              onPressed: !configured || _busy ? null : () => _act('/api/admin/storage/backup', 'تم رفع نسخة احتياطية من كل البيانات ✅'),
              icon: const Icon(Icons.backup_rounded),
              label: const Text('نسخة احتياطية الآن'),
            ),
          ]),
          const SizedBox(height: 8),
          Text(
            backups.isEmpty
                ? 'النسخ الاحتياطي اليومي يبدأ تلقائياً بعد تفعيل التخزين (يُحتفظ بآخر 30 نسخة).'
                : 'آخر نسخة احتياطية: ${fmtDate(backups.first['at'])} • ${_size((backups.first['size'] as num?) ?? 0)} • عدد النسخ ${backups.length}',
            style: const TextStyle(color: AdminColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 4),
          const Text(
            'إذا انتهت قاعدة البيانات المجانية وبدأ السيرفر بقاعدة فارغة، تُستعاد آخر نسخة تلقائياً بشرط ضبط مفاتيح التخزين في متغيرات Render (E2_ENDPOINT و E2_ACCESS_KEY_ID و E2_SECRET_ACCESS_KEY).',
            style: TextStyle(color: AdminColors.muted, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}
