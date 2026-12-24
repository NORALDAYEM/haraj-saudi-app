import 'package:flutter/material.dart';

import '../api.dart' show AdminApiException;
import '../control_kit.dart' show toLatinDigits;
import '../session.dart';
import '../ui.dart';
import 'control_center.dart';
import 'user_actions.dart' show RestrictSheet, restrictionOf;

/// قسم المراقبة: كل الأرقام من الخادم (`backend/monitor.js`)، ولكل باب صلاحيته.

const _muted = TextStyle(color: AdminColors.muted, fontSize: 12.5, height: 1.5);
const _strong = TextStyle(fontWeight: FontWeight.w800);

num _n(Object? v) => v is num ? v : 0;
String _mb(Object? v) => '${(_n(v) / 1048576).toStringAsFixed(_n(v) < 10485760 ? 1 : 0)} ميجا';
String _ms(Object? v) => _n(v) >= 1000 ? '${(_n(v) / 1000).toStringAsFixed(1)} ثانية' : '${fmtNum(v)} مللي';

/// شبكة بطاقات أرقام تتسع لحجم الخط والشاشة.
class _Tiles extends StatelessWidget {
  final List<Widget> tiles;
  const _Tiles(this.tiles);

  @override
  Widget build(BuildContext context) => GridView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 210,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          mainAxisExtent: MediaQuery.textScalerOf(context).scale(88),
        ),
        children: tiles,
      );
}

// ───────────────────────── محاولات الاختراق ─────────────────────────

class MonitorSecurityPage extends StatefulWidget {
  final AdminSession session;
  const MonitorSecurityPage({super.key, required this.session});

  @override
  State<MonitorSecurityPage> createState() => _MonitorSecurityPageState();
}

class _MonitorSecurityPageState extends State<MonitorSecurityPage> {
  final _key = GlobalKey<LoaderState>();
  bool _onlyHigh = false;

  AdminSession get _s => widget.session;

  Future<void> _block([String ip = '', String reason = '']) async {
    final r = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _BlockDialog(ip: ip, reason: reason));
    if (r == null || !mounted) return;
    Map<String, dynamic>? shared;
    Future<void> send(Map<String, dynamic> body) async {
      try {
        await _s.api.post('/api/admin/monitor/blocks', body);
      } on AdminApiException catch (e) {
        if (e.code != 'SHARED_NETWORK') rethrow;
        shared = e.data;
      }
    }

    var ok = await runAction(context, _s, () => send(r));
    if (!mounted || !ok) return;
    if (shared != null) {
      if (!await confirm(context, 'حظر شبكة عليها مستخدمون؟', '${shared!['error'] ?? ''}', ok: 'حظر الشبكة', danger: true) || !mounted) return;
      ok = await runAction(context, _s, () => _s.api.post('/api/admin/monitor/blocks', {...r, 'confirm': true}));
      if (!mounted || !ok) return;
    }
    showMsg(context, 'حُظرت الشبكة');
    await _key.currentState?.reload();
  }

  Future<void> _unblock(String ip) async {
    final ok = await runAction(context, _s, () => _s.api.delete('/api/admin/monitor/blocks/${Uri.encodeComponent(ip)}'), success: 'رُفع الحظر');
    if (ok && mounted) await _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Loader(
        key: _key,
        session: _s,
        load: () => _s.api.get('/api/admin/monitor/security'),
        builder: (context, d, reload) {
          final day = asMap(d['day']);
          final kinds = asMap(d['kinds']);
          final all = asMapList(d['events']);
          final events = _onlyHigh ? all.where((e) => e['level'] == 'high').toList() : all;
          final blocks = asMapList(d['blocks']);
          final canBlock = _s.can('monitor.block');
          return ListView(padding: const EdgeInsets.all(14), children: [
            if (_s.can('monitor.security')) ...[
              _Tiles([
                StatTile(label: 'محاولات خلال يوم', value: fmtNum(day['attempts']), icon: Icons.gpp_maybe_rounded, color: AdminColors.gold),
                StatTile(label: 'محاولات خطرة', value: fmtNum(day['high']), icon: Icons.warning_rounded, color: AdminColors.danger),
                StatTile(label: 'شبكات مختلفة', value: fmtNum(day['networks']), icon: Icons.lan_rounded, color: AdminColors.info),
                StatTile(label: 'شبكات محظورة', value: fmtNum(blocks.length), icon: Icons.block_rounded),
              ]),
              const SizedBox(height: 8),
              const Text('كل المحاولات هنا رفضها الخادم، ولم تنجح. تُجمع المحاولات المتتابعة من الشبكة نفسها في سطر واحد.', style: _muted),
            ],
            SectionHeader('الشبكات المحظورة', trailing: canBlock ? TextButton.icon(onPressed: _block, icon: const Icon(Icons.add_rounded), label: const Text('حظر شبكة')) : null),
            if (blocks.isEmpty) const Text('لا توجد شبكات محظورة.', style: _muted),
            for (final b in blocks)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.block_rounded, color: AdminColors.danger),
                  title: Text(ltr(b['ip']), style: _strong),
                  subtitle: Text([
                    b['until'] == null ? 'حتى ترفع الحظر' : 'حتى ${fmtDate(b['until'])}',
                    if ('${b['reason'] ?? ''}'.isNotEmpty) '${b['reason']}',
                    'أوقف ${fmtNum(b['hits'])} طلب',
                    'بواسطة ${b['by']}',
                  ].join(' • ')),
                  trailing: canBlock ? IconButton(tooltip: 'رفع الحظر', onPressed: () => _unblock('${b['ip']}'), icon: const Icon(Icons.lock_open_rounded)) : null,
                ),
              ),
            if (_s.can('monitor.security')) ...[
              SectionHeader('المحاولات', trailing: FilterChip(label: const Text('الخطرة فقط'), selected: _onlyHigh, onSelected: (v) => setState(() => _onlyHigh = v))),
              if (events.isEmpty) const EmptyView('لا توجد محاولات مسجلة', icon: Icons.verified_user_rounded),
              for (final e in events) _event(e, '${kinds[e['kind']] ?? e['kind']}', canBlock),
            ],
          ]);
        },
      );

  Widget _event(Map<String, dynamic> e, String title, bool canBlock) {
    final (text, color) = switch (e['level']) {
      'high' => ('خطرة', AdminColors.danger),
      'medium' => ('متوسطة', AdminColors.gold),
      _ => ('منخفضة', AdminColors.info),
    };
    final users = _n(e['users']);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(title, style: _strong)),
            const SizedBox(width: 8),
            Pill(text, color: color),
          ]),
          const SizedBox(height: 6),
          Text('${fmtNum(e['count'])} مرة • آخرها ${fmtDate(e['lastAt'])}', style: _muted),
          if ('${e['who'] ?? ''}'.isNotEmpty) Text('الحساب المستهدف: ${e['who']}', style: _muted),
          Text('الشبكة: ${ltr(e['ip'])}${users > 0 ? ' • عليها ${fmtNum(users)} من المستخدمين' : ''}', style: _muted),
          Text(ltr(e['path']), style: _muted),
          if (e['blocked'] == true)
            const Padding(padding: EdgeInsets.only(top: 6), child: Pill('محظورة الآن', color: AdminColors.danger))
          else if (canBlock)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(onPressed: () => _block('${e['ip']}', title), icon: const Icon(Icons.block_rounded, size: 18), label: const Text('حظر الشبكة')),
            ),
        ]),
      ),
    );
  }
}

class _BlockDialog extends StatefulWidget {
  final String ip;
  final String reason;
  const _BlockDialog({required this.ip, required this.reason});

  @override
  State<_BlockDialog> createState() => _BlockDialogState();
}

class _BlockDialogState extends State<_BlockDialog> {
  late final _ip = TextEditingController(text: widget.ip);
  late final _reason = TextEditingController(text: widget.reason);
  final _hours = TextEditingController(text: '24');
  String? _error;

  @override
  void dispose() {
    _ip.dispose();
    _reason.dispose();
    _hours.dispose();
    super.dispose();
  }

  void _ok() {
    final hours = int.tryParse(toLatinDigits(_hours.text.trim()));
    if (_ip.text.trim().isEmpty) return setState(() => _error = 'اكتب عنوان الشبكة');
    if (hours == null || hours < 0 || hours > 8760) return setState(() => _error = 'المدة من 0 إلى 8760 ساعة');
    Navigator.pop(context, {'ip': toLatinDigits(_ip.text.trim()), 'hours': hours, 'reason': _reason.text.trim()});
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('حظر شبكة'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('يتوقف التطبيق والإدارة عن كل من يستخدم هذه الشبكة. جلسة المالك لا تتوقف.', style: _muted),
          const SizedBox(height: 12),
          TextField(controller: _ip, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'عنوان الشبكة IP')),
          const SizedBox(height: 10),
          TextField(controller: _hours, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'المدة بالساعات', helperText: '0 = حتى ترفع الحظر')),
          const SizedBox(height: 10),
          TextField(controller: _reason, maxLength: 120, decoration: const InputDecoration(labelText: 'السبب (اختياري)')),
          if (_error != null) Text(_error!, style: const TextStyle(color: AdminColors.danger)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(onPressed: _ok, child: const Text('متابعة')),
        ],
      );
}

// ───────────────────────── السب والإساءة ─────────────────────────

class MonitorAbusePage extends StatefulWidget {
  final AdminSession session;
  const MonitorAbusePage({super.key, required this.session});

  @override
  State<MonitorAbusePage> createState() => _MonitorAbusePageState();
}

class _MonitorAbusePageState extends State<MonitorAbusePage> {
  final _key = GlobalKey<LoaderState>();
  bool _all = false;

  Future<void> _close(Map<String, dynamic> x) async {
    final s = widget.session;
    final ok = await runAction(context, s, () => s.api.post('/api/admin/monitor/abuse/${x['id']}/close'), success: 'أُغلقت المخالفة');
    if (ok && mounted) await _key.currentState?.reload();
  }

  Future<void> _restrict(Map<String, dynamic> x) async {
    final s = widget.session;
    Map<String, dynamic> found = const {};
    // الإجراءات القابلة للتقييد تأتي مع بحث المستخدمين نفسه.
    final ok = await runAction(context, s, () async => found = await s.api.get('/api/admin/users?q=${Uri.encodeQueryComponent('${x['userId']}')}'));
    if (!ok || !mounted) return;
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AdminColors.surface,
      builder: (_) => RestrictSheet(session: s, user: {'userId': x['userId'], 'name': x['userName'], 'restriction': x['restriction']}, limits: asMap(found['limits'])),
    );
    if (done == true && mounted) await _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Loader(
        key: _key,
        session: widget.session,
        load: () => widget.session.api.get('/api/admin/monitor/abuse${_all ? '?status=all' : ''}'),
        builder: (context, d, reload) {
          final items = asMapList(d['items']);
          final places = asMap(d['places']);
          return ListView(padding: const EdgeInsets.all(14), children: [
            Row(children: [
              Expanded(child: Text('${fmtNum(d['open'])} بانتظار المراجعة من ${fmtNum(d['total'])}', style: _strong)),
              FilterChip(
                label: const Text('مع المغلقة'),
                selected: _all,
                onSelected: (v) {
                  setState(() => _all = v);
                  _key.currentState?.reload();
                },
              ),
            ]),
            const Text('ما كتبه المستخدمون وفيه كلمة من قائمتك. القائمة وما يحدث عند كل مكان في صفحة «الكلمات المحظورة».', style: _muted),
            const SizedBox(height: 8),
            if (items.isEmpty) const EmptyView('لا توجد مخالفات بانتظارك', icon: Icons.sentiment_satisfied_rounded),
            for (final x in items) _card(x, '${places[x['place']] ?? ''}'),
          ]);
        },
      );

  Widget _card(Map<String, dynamic> x, String place) {
    final (what, color) = switch (x['action']) {
      'block' => ('رُفض', AdminColors.danger),
      'mask' => ('أُخفيت الكلمة', AdminColors.gold),
      _ => ('نُشر', AdminColors.info),
    };
    final limited = restrictionOf(x);
    final name = '${x['userName'] ?? ''}'.isEmpty ? '${x['userId']}' : '${x['userName']}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            AdminAvatar(url: '${x['avatarUrl'] ?? ''}', name: name, radius: 18),
            const SizedBox(width: 10),
            Expanded(child: Text(name, style: _strong)),
            Pill(what, color: color),
          ]),
          const SizedBox(height: 8),
          Text('${x['excerpt'] ?? ''}'),
          const SizedBox(height: 6),
          Text('$place • ${fmtDate(x['at'])} • ${fmtNum(x['month'])} مخالفة خلال 30 يوماً', style: _muted),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final w in (x['words'] as List? ?? const [])) Pill('$w', color: AdminColors.danger),
            if (x['banned'] == true) const Pill('محظور', color: AdminColors.danger),
            if (limited != null) Pill(limited, color: AdminColors.gold),
          ]),
          if (x['status'] == 'open')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                ActionButton(label: 'تمت المراجعة', icon: Icons.check_rounded, onPressed: () => _close(x)),
                if (widget.session.can('users.restrict')) ActionButton(label: 'تقييد المستخدم', icon: Icons.person_off_rounded, outlined: true, danger: true, onPressed: () => _restrict(x)),
              ]),
            ),
        ]),
      ),
    );
  }
}

// ───────────────────────── الكلمات المحظورة ─────────────────────────

const _wordKeys = [
  ControlSection('القائمة', Icons.block_rounded, {'words.list': ''}),
  ControlSection('ماذا يحدث في كل مكان', Icons.rule_rounded, {'words.chat': '', 'words.comments': '', 'words.listings': '', 'words.profile': '', 'words.jobs': ''}),
  ControlSection('من يكرر المخالفة', Icons.person_off_rounded, {'words.strikes': '', 'words.strikeDays': ''}),
];

class MonitorWordsPage extends StatefulWidget {
  final AdminSession session;
  const MonitorWordsPage({super.key, required this.session});

  @override
  State<MonitorWordsPage> createState() => _MonitorWordsPageState();
}

class _MonitorWordsPageState extends State<MonitorWordsPage> {
  final _text = TextEditingController();
  String? _result;
  bool _bad = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    if (_text.text.trim().isEmpty) return;
    Map<String, dynamic> r = const {};
    final ok = await runAction(context, widget.session, () async => r = await widget.session.api.post('/api/admin/monitor/words/test', {'text': _text.text}));
    if (!ok || !mounted) return;
    final hits = [for (final h in (r['hits'] as List? ?? const [])) '$h'];
    setState(() {
      _bad = hits.isNotEmpty;
      _result = hits.isEmpty ? 'النص مقبول، ولا كلمة فيه من القائمة المحفوظة.' : 'اكتُشف: ${hits.join('، ')}';
    });
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                TextField(
                  controller: _text,
                  onSubmitted: (_) => _test(),
                  decoration: InputDecoration(labelText: 'جرّب جملة على القائمة المحفوظة', suffixIcon: IconButton(tooltip: 'فحص الجملة', onPressed: _test, icon: const Icon(Icons.search_rounded))),
                ),
                if (_result != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_result!, style: TextStyle(color: _bad ? AdminColors.danger : AdminColors.primary, fontWeight: FontWeight.w700))),
              ]),
            ),
          ),
        ),
        Expanded(child: ControlCenterPage(session: widget.session, sections: _wordKeys)),
      ]);
}

// ───────────────────────── الأداء والتخزين المؤقت ─────────────────────────

class MonitorPerformancePage extends StatefulWidget {
  final AdminSession session;
  const MonitorPerformancePage({super.key, required this.session});

  @override
  State<MonitorPerformancePage> createState() => _MonitorPerformancePageState();
}

class _MonitorPerformancePageState extends State<MonitorPerformancePage> {
  final _key = GlobalKey<LoaderState>();
  bool _allRoutes = false;

  Future<void> _refresh(Map<String, dynamic> c) async {
    final s = widget.session;
    final ok = await runAction(context, s, () => s.api.post('/api/admin/monitor/cache/${c['id']}/refresh'), success: 'حُدّثت النسخة');
    if (ok && mounted) await _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Loader(
        key: _key,
        session: widget.session,
        load: () => widget.session.api.get('/api/admin/monitor/performance'),
        builder: (context, d, reload) => ListView(padding: const EdgeInsets.all(14), children: [
          if (d['now'] is Map) ..._server(d),
          if (asMapList(d['caches']).isNotEmpty) ...[
            const SectionHeader('التخزين المؤقت'),
            const Text('نسخ يحتفظ بها الخادم حتى لا يطلبها في كل مرة. حدّثها إن لم يظهر إصدار جديد.', style: _muted),
            for (final c in asMapList(d['caches']))
              Card(
                child: ListTile(
                  leading: Icon(Icons.cached_rounded, color: '${c['error'] ?? ''}'.isEmpty ? AdminColors.primary : AdminColors.danger),
                  title: Text('${c['label']}', style: _strong),
                  subtitle: Text([
                    if ('${c['info'] ?? ''}'.isNotEmpty) '${c['info']}',
                    c['at'] == null ? 'لم تُطلب منذ التشغيل' : 'آخر فحص ${fmtDate(c['at'])}',
                    if ('${c['error'] ?? ''}'.isNotEmpty) '${c['error']}',
                  ].join(' • ')),
                  trailing: IconButton(tooltip: 'تحديث الآن', onPressed: () => _refresh(c), icon: const Icon(Icons.refresh_rounded)),
                ),
              ),
          ],
        ]),
      );

  List<Widget> _server(Map<String, dynamic> d) {
    final now = asMap(d['now']);
    final req = asMap(d['requests']);
    final saves = asMap(d['saves']);
    final db = asMap(d['database']);
    final app = asMap(d['app']);
    final slow = _n(req['slowMs']);
    final limit = _n(now['memoryLimit']);
    final used = limit <= 0 ? 0.0 : (_n(now['rss']) / limit).clamp(0, 1).toDouble();
    final routes = asMapList(d['routes']);
    final series = asMapList(d['series']);
    Color bad(bool v) => v ? AdminColors.danger : AdminColors.primary;
    return [
      _Tiles([
        StatTile(label: 'متوسط الرد', value: _ms(req['avg']), icon: Icons.speed_rounded, color: bad(_n(req['avg']) >= slow), hint: '${fmtNum(req['total'])} طلب'),
        StatTile(label: 'أعطال الخادم', value: fmtNum(req['errors']), icon: Icons.error_rounded, color: bad(_n(req['errors']) > 0), hint: 'من الطلبات نفسها'),
        StatTile(label: 'المعالج الآن', value: '${fmtNum(now['cpu'])}%', icon: Icons.memory_rounded, color: bad(_n(now['cpu']) > 80), hint: '${fmtNum(now['active'])} طلب جارٍ'),
        StatTile(label: 'تأخر الخادم', value: _ms(now['lag']), icon: Icons.hourglass_bottom_rounded, color: bad(_n(now['lag']) > 500), hint: 'المعتاد أقل من 200'),
      ]),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('الذاكرة: ${_mb(now['rss'])} من ${_mb(limit)}', style: _strong),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: used, minHeight: 8, borderRadius: BorderRadius.circular(8), color: used > 0.85 ? AdminColors.danger : AdminColors.primary),
            const SizedBox(height: 6),
            Text('يعمل منذ ${fmtDate(d['upSince'])}. القياسات تبدأ من جديد مع كل تشغيل، وتغطي آخر 24 ساعة على الأكثر.', style: _muted),
          ]),
        ),
      ),
      if (series.length > 1) ...[
        const SectionHeader('سير العمل كل 5 دقائق'),
        _Bars('عدد الطلبات', series, (x) => _n(x['n']), (v) => fmtNum(v)),
        _Bars('متوسط زمن الرد', series, (x) => _n(x['avg']), _ms, limit: slow),
        _Bars('الذاكرة', series, (x) => _n(x['rss']), _mb, limit: limit * 0.85),
      ],
      const SectionHeader('حالة الخدمات'),
      Card(
        child: Column(children: [
          for (final x in asMapList(d['services']))
            ListTile(
              dense: true,
              leading: Icon(x['ok'] == true ? Icons.check_circle_rounded : Icons.cancel_rounded, color: x['ok'] == true ? AdminColors.primary : AdminColors.danger),
              title: Text('${x['label']}'),
              subtitle: Text([x['ok'] == true ? 'تعمل' : 'لا تعمل', if ('${x['note'] ?? ''}'.isNotEmpty) '${x['note']}', if (x['at'] != null) fmtDate(x['at'])].join(' • ')),
            ),
        ]),
      ),
      const SectionHeader('الحفظ وقاعدة البيانات'),
      _Tiles([
        StatTile(label: 'حجم البيانات', value: _mb(saves['bytes']), icon: Icons.storage_rounded, color: AdminColors.info, hint: db['bytes'] == null ? null : 'القاعدة ${_mb(db['bytes'])}'),
        StatTile(label: 'آخر حفظ', value: _ms(saves['ms']), icon: Icons.save_rounded, hint: 'الأبطأ ${_ms(saves['maxMs'])}'),
        StatTile(label: 'حفظ فاشل', value: fmtNum(saves['failed']), icon: Icons.sd_card_alert_rounded, color: bad(_n(saves['failed']) > 0), hint: 'من ${fmtNum(saves['count'])}'),
        StatTile(label: 'رد القاعدة', value: db['ms'] == null ? '—' : _ms(db['ms']), icon: Icons.dns_rounded, color: bad(db['ok'] != true)),
      ]),
      if ('${saves['error'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${saves['error']}', style: const TextStyle(color: AdminColors.danger))),
      const SectionHeader('سرعة التطبيق على الجوالات'),
      if (_n(app['samples']) == 0)
        const Text('لا توجد قياسات خلال آخر يوم. يرسلها التطبيق من الإصدار الجديد فقط.', style: _muted)
      else
        _Tiles([
          StatTile(label: 'فتح التطبيق', value: _ms(app['open']), icon: Icons.rocket_launch_rounded, hint: 'الأبطأ ${_ms(app['openSlow'])}'),
          StatTile(label: 'رد الخادم عندهم', value: _ms(app['api']), icon: Icons.network_check_rounded, color: AdminColors.info, hint: 'الأبطأ ${_ms(app['apiSlow'])}'),
        ]),
      SectionHeader('أبطأ المسارات', trailing: routes.length > 8 ? TextButton(onPressed: () => setState(() => _allRoutes = !_allRoutes), child: Text(_allRoutes ? 'اختصار' : 'عرض ${routes.length}')) : null),
      const Text('الزمن الظاهر ينتهي خلاله 95% من طلبات المسار.', style: _muted),
      Card(
        child: Column(children: [
          for (final x in routes.take(_allRoutes ? routes.length : 8))
            ListTile(
              dense: true,
              title: Text(ltr(x['route']), style: _strong),
              subtitle: Text('${fmtNum(x['n'])} طلب • المتوسط ${_ms(x['avg'])} • الأبطأ ${_ms(x['max'])}${_n(x['errors']) > 0 ? ' • ${fmtNum(x['errors'])} عطل' : ''}'),
              trailing: Text(_ms(x['p95']), style: TextStyle(fontWeight: FontWeight.w800, color: bad(_n(x['p95']) >= slow))),
            ),
        ]),
      ),
      const SectionHeader('حجم السجلات'),
      Wrap(spacing: 6, runSpacing: 6, children: [for (final e in asMap(d['records']).entries) Pill('${e.key}: ${fmtNum(e.value)}', color: AdminColors.info)]),
      const SectionHeader('آخر مرات تشغيل الخادم'),
      Text([for (final b in (d['boots'] as List? ?? const [])) fmtDate(b)].join('\n'), style: _muted),
      const Text('التشغيل المتكرر بلا نشر جديد يعني أن الخادم يتوقف، وغالباً من امتلاء الذاكرة.', style: _muted),
    ];
  }
}

/// أعمدة بسيطة لآخر الفترات، والضغط على عمود يعرض قيمته ووقته.
class _Bars extends StatefulWidget {
  final String title;
  final List<Map<String, dynamic>> series;
  final num Function(Map<String, dynamic>) value;
  final String Function(Object?) format;
  final num? limit;
  const _Bars(this.title, this.series, this.value, this.format, {this.limit});

  @override
  State<_Bars> createState() => _BarsState();
}

class _BarsState extends State<_Bars> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final all = widget.series.length > 48 ? widget.series.sublist(widget.series.length - 48) : widget.series;
    final values = [for (final x in all) widget.value(x)];
    final top = values.fold<num>(1, (a, b) => a > b ? a : b);
    final i = _picked == null || _picked! >= all.length ? all.length - 1 : _picked!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.title, style: _strong),
          Text('${widget.format(values[i])} • ${fmtDate(all[i]['t'])}', style: _muted),
          const SizedBox(height: 8),
          SizedBox(
            height: 64,
            child: LayoutBuilder(
              builder: (context, c) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) {
                  final x = Directionality.of(context) == TextDirection.rtl ? c.maxWidth - d.localPosition.dx : d.localPosition.dx;
                  setState(() => _picked = (x / c.maxWidth * all.length).floor().clamp(0, all.length - 1));
                },
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (var k = 0; k < all.length; k++)
                    Expanded(
                      child: Container(
                        height: 2 + 62 * (values[k] / top).toDouble(),
                        margin: const EdgeInsets.symmetric(horizontal: 0.7),
                        decoration: BoxDecoration(
                          color: (widget.limit != null && values[k] >= widget.limit! ? AdminColors.danger : AdminColors.primary).withValues(alpha: k == i ? 1 : 0.55),
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

// ───────────────────────── الأخطاء البرمجية ─────────────────────────

class MonitorErrorsPage extends StatefulWidget {
  final AdminSession session;
  const MonitorErrorsPage({super.key, required this.session});

  @override
  State<MonitorErrorsPage> createState() => _MonitorErrorsPageState();
}

class _MonitorErrorsPageState extends State<MonitorErrorsPage> {
  final _key = GlobalKey<LoaderState>();
  String _source = '';

  Future<void> _clear(String id) async {
    final s = widget.session;
    if (id == 'all' && !await confirm(context, 'مسح كل الأخطاء؟', 'يبدأ السجل من جديد، ويعود الخطأ إن تكرر.', ok: 'مسح', danger: true)) return;
    if (!mounted) return;
    final ok = await runAction(context, s, () => s.api.delete('/api/admin/monitor/errors/$id'), success: 'مُسح من السجل');
    if (ok && mounted) await _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Loader(
        key: _key,
        session: widget.session,
        load: () => widget.session.api.get('/api/admin/monitor/errors'),
        builder: (context, d, reload) {
          final all = asMapList(d['errors']);
          final list = _source.isEmpty ? all : all.where((e) => e['source'] == _source).toList();
          return ListView(padding: const EdgeInsets.all(14), children: [
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final (id, label) in [('', 'الكل ${fmtNum(all.length)}'), ('server', 'الخادم ${fmtNum(d['server'])}'), ('app', 'تطبيق المستخدمين ${fmtNum(d['app'])}')])
                ChoiceChip(label: Text(label), selected: _source == id, onSelected: (_) => setState(() => _source = id)),
              if (all.isNotEmpty) TextButton.icon(onPressed: () => _clear('all'), icon: const Icon(Icons.delete_sweep_rounded), label: const Text('مسح الكل')),
            ]),
            const Text('أخطاء برمجية بلا بيانات المستخدمين. أرسل صورتها لمن يطوّر التطبيق.', style: _muted),
            const SizedBox(height: 8),
            if (list.isEmpty) const EmptyView('لا توجد أخطاء مسجلة', icon: Icons.task_alt_rounded),
            for (final e in list)
              Card(
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 4, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Pill(e['source'] == 'app' ? 'التطبيق' : 'الخادم', color: e['source'] == 'app' ? AdminColors.info : AdminColors.gold),
                      const SizedBox(width: 6),
                      Expanded(child: Text('${fmtNum(e['count'])} مرة', style: _strong)),
                      IconButton(tooltip: 'مسح', onPressed: () => _clear('${e['id']}'), icon: const Icon(Icons.close_rounded)),
                    ]),
                    SelectableText(ltr(e['message'])),
                    if ('${e['where'] ?? ''}'.isNotEmpty) Text('المكان: ${ltr(e['where'])}', style: _muted),
                    Text('آخرها ${fmtDate(e['lastAt'])} • أولها ${fmtDate(e['firstAt'])}${e['build'] == null ? '' : ' • النسخة ${e['build']}'}', style: _muted),
                  ]),
                ),
              ),
          ]);
        },
      );
}

// ───────────────────────── الضبط ─────────────────────────

const _tuneKeys = [
  ControlSection('التنبيه والخطورة', Icons.notifications_active_rounded, {'monitor.alerts': '', 'monitor.alertCount': ''}),
  ControlSection('الحظر التلقائي', Icons.block_rounded, {'monitor.autoBlock': '', 'monitor.autoBlockCount': '', 'monitor.autoBlockMinutes': ''}),
  ControlSection('الأداء والسجلات', Icons.speed_rounded, {'monitor.slowMs': '', 'monitor.memoryMb': '', 'monitor.keepDays': ''}),
];

class MonitorTunePage extends StatelessWidget {
  final AdminSession session;
  const MonitorTunePage({super.key, required this.session});

  @override
  Widget build(BuildContext context) => ControlCenterPage(session: session, sections: _tuneKeys, intro: 'التنبيه يصل لجوال المشرفين في تطبيق المستخدمين، لكل من يملك صلاحية الباب نفسه.');
}
