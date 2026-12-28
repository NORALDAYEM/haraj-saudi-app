import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../flag.dart';
import '../nav.dart';
import '../sections.dart' show adminTree;
import '../session.dart';
import '../ui.dart';

/// ما ينتظر إجراءً: عنوانه ورمزه. المعرّف من `todo` في backend/dashboard.js.
const _todo = <String, (String, IconData, Color)>{
  'late': ('مندوبون متأخرون بلا متابعة', Icons.timer_off_rounded, AdminColors.danger),
  'support': ('محادثات دعم بالانتظار', Icons.support_agent_rounded, AdminColors.gold),
  'reports': ('بلاغات مفتوحة', Icons.flag_rounded, AdminColors.danger),
  'kyc': ('طلبات توثيق هوية', Icons.verified_user_rounded, AdminColors.info),
  'partners': ('حسابات أعمال وسائقون جدد', Icons.business_center_rounded, AdminColors.info),
  'names': ('طلبات تغيير الاسم', Icons.badge_rounded, AdminColors.info),
  'payments': ('مدفوعات تحتاج مراجعة', Icons.rule_rounded, AdminColors.gold),
  'monSecurity': ('محاولات مشبوهة', Icons.gpp_maybe_rounded, AdminColors.danger),
  'monAbuse': ('مخالفات ألفاظ', Icons.sentiment_very_dissatisfied_rounded, AdminColors.danger),
  'scheduleFailed': ('تغييرات مجدولة فشلت', Icons.event_busy_rounded, AdminColors.danger),
};

const _periods = {1: 'يوم', 7: '7 أيام', 30: '30 يوماً', 90: '90 يوماً'};

const _flows = <String, (String, IconData, Map<String, String>)>{
  'shipping': ('النقل والتوصيل', Icons.local_shipping_rounded, {'pending': 'جديد', 'assigned': 'مع سائق', 'onTheWay': 'في الطريق', 'delivered': 'تم', 'cancelled': 'ملغي'}),
  'cart': ('طلبات المتاجر', Icons.shopping_basket_rounded, {'pending': 'جديد', 'accepted': 'يُحضَّر', 'ready': 'جاهز', 'delivered': 'تم', 'rejected': 'مرفوض', 'cancelled': 'ملغي'}),
  'purchase': ('طلبات الشراء', Icons.shopping_bag_rounded, {'pending': 'جديد', 'accepted': 'مقبول', 'rejected': 'مرفوض', 'cancelled': 'ملغي'}),
};

/// أقسام التقرير بترتيبها: شريط الانتقال أعلى الصفحة، وإظهارها من الخيارات الجانبية.
const _parts = <String, (String, IconData)>{
  'todo': ('يحتاج إجراءً', Icons.notifications_active_rounded),
  'sum': ('نظرة عامة', Icons.insights_rounded),
  'trend': ('الحركة', Icons.bar_chart_rounded),
  'people': ('المستخدمون', Icons.people_alt_rounded),
  'work': ('سير العمل', Icons.route_rounded),
  'market': ('السوق', Icons.sell_rounded),
  'care': ('الدعم والبلاغات', Icons.support_agent_rounded),
  'lands': ('الدول', Icons.public_rounded),
  'money': ('المال', Icons.account_balance_wallet_rounded),
  'app': ('التطبيق والخادم', Icons.dns_rounded),
  'audit': ('آخر العمليات', Icons.history_rounded),
};

const _services = {'ride': 'مشاوير', 'parcel': 'طرود', 'transport': 'نقل وسطحة', 'delivery': 'توصيل طلبات'};

int _n(Object? v) => (v as num? ?? 0).round();

/// الرئيسية: تقرير الدول التي يعمل عليها الحساب. كل رقم يفتح مكان بياناته بتصفيته.
class DashboardPage extends StatefulWidget {
  final AdminSession session;
  const DashboardPage({super.key, required this.session});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final _key = GlobalKey<LoaderState>();
  int _days = 7;

  /// القسم المعروض وحده، أو فارغ للكل.
  String _part = '';
  Set<String> _hidden = const {};

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _hidden = {...p.getStringList('dashHidden') ?? const []});
    });
  }

  Future<void> _hide(String id, bool off) async {
    setState(() {
      _hidden = off ? {..._hidden, id} : ({..._hidden}..remove(id));
      if (_hidden.contains(_part)) _part = '';
    });
    await (await SharedPreferences.getInstance()).setStringList('dashHidden', [..._hidden]);
  }

  void _setDays(int v) {
    setState(() => _days = v);
    _key.currentState?.reload();
  }

  /// لوحة جانبية: المدة وما يظهر من أقسام التقرير، وتُحفظ على هذا الجهاز.
  Future<void> _options() => showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'إغلاق',
        transitionDuration: const Duration(milliseconds: 200),
        transitionBuilder: (c, a, _, child) => SlideTransition(position: Tween(begin: Offset(Directionality.of(c) == TextDirection.rtl ? -1 : 1, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOut)), child: child),
        pageBuilder: (c, _, __) => Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Material(
            color: Theme.of(context).canvasColor,
            child: SafeArea(
              child: SizedBox(
                width: 290,
                child: StatefulBuilder(
                  builder: (c, redraw) => ListView(padding: const EdgeInsets.fromLTRB(14, 10, 14, 20), children: [
                    Row(children: [
                      const Expanded(child: Text('خيارات التقرير', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                      IconButton(tooltip: 'إغلاق', onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close_rounded)),
                    ]),
                    const SectionHeader('المدة'),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final p in _periods.entries)
                        ChoiceChip(
                          label: Text(p.value),
                          visualDensity: VisualDensity.compact,
                          selected: _days == p.key,
                          onSelected: (_) {
                            _setDays(p.key);
                            redraw(() {});
                          },
                        ),
                    ]),
                    const SectionHeader('الأقسام الظاهرة'),
                    for (final p in _parts.entries)
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                        secondary: Icon(p.value.$2, size: 19, color: AdminColors.muted),
                        title: Text(p.value.$1, style: const TextStyle(fontSize: 13.5)),
                        value: !_hidden.contains(p.key),
                        onChanged: (v) {
                          _hide(p.key, !v);
                          redraw(() {});
                        },
                      ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );

  String get _path => '/api/admin/dashboard${_days == 7 ? '' : '?days=$_days'}';
  String get _since => _days == 1 ? 'آخر يوم' : 'آخر ${_periods[_days]}';

  /// null إن لم يملك المشرف صلاحية الصفحة، فيبقى الرقم للعرض.
  VoidCallback? _open(String id, [Map<String, String> args = const {}]) => openNodePage(context, widget.session, adminTree, id, args);

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
          child: Row(children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final (id, name) in [('', 'الكل'), for (final p in _parts.entries) if (!_hidden.contains(p.key)) (p.key, p.value.$1)])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: ChoiceChip(label: Text(name), showCheckmark: false, visualDensity: VisualDensity.compact, selected: _part == id, onSelected: (_) => setState(() => _part = id)),
                    ),
                ]),
              ),
            ),
            IconButton(tooltip: 'خيارات التقرير', visualDensity: VisualDensity.compact, onPressed: _options, icon: const Icon(Icons.tune_rounded)),
            IconButton(tooltip: 'تحديث', visualDensity: VisualDensity.compact, onPressed: () => _key.currentState?.reload(), icon: const Icon(Icons.refresh_rounded)),
          ]),
        ),
        Expanded(
          child: Loader(
            key: _key,
            session: widget.session,
            cacheKey: () => _path,
            load: () => widget.session.api.get(_path),
            builder: (context, d, reload) => _report(d),
          ),
        ),
      ]);

  Widget _report(Map<String, dynamic> d) {
    final users = asMap(d['users']), market = asMap(d['market']), jobs = asMap(d['jobs']), drivers = asMap(d['drivers']);
    final types = asMap(users['types']);
    final flows = asMapList(d['flows']);
    final countries = asMapList(d['countries']);
    final top = asMapList(market['top']);
    final money = d['money'] is Map ? asMap(d['money']) : null;
    final app = d['app'] is Map ? asMap(d['app']) : null;
    final sys = d['system'] is Map ? asMap(d['system']) : null;
    final audit = asMapList(d['audit']);
    final days = {'days': '$_days'};
    final orders = flows.fold<int>(0, (a, f) => a + _n(f['fresh']));
    final ordersBefore = flows.fold<int>(0, (a, f) => a + _n(f['before']));

    final care = asMap(d['care']);
    final tickets = asMap(care['tickets']), reports = asMap(care['reports']);
    final services = asMap(d['services']);
    bool on(String id) => _part.isEmpty ? !_hidden.contains(id) : _part == id;
    return ListView(
      key: ValueKey('part-$_part'),
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 28),
      children: [
        if (on('todo')) _attention(asMapList(d['todo']), sys),
        if (on('sum')) _Section('نظرة عامة $_since', Icons.insights_rounded, AdminColors.primary, [
          _grid([
            StatTile(label: 'المستخدمون', value: fmtNum(users['total']), icon: Icons.groups_rounded, hint: 'نشطون: ${fmtNum(users['active'])}', onTap: _open('users')),
            StatTile(label: 'مستخدمون جدد', value: fmtNum(users['fresh']), icon: Icons.person_add_alt_1_rounded, color: AdminColors.info, delta: _delta(users), hint: _since, onTap: _open('users', {'filter': 'new', ...days, 'label': 'جدد $_since'})),
            StatTile(label: 'إعلانات نشطة', value: fmtNum(market['active']), icon: Icons.storefront_rounded, hint: 'جديدة: ${fmtNum(market['fresh'])}', color: AdminColors.gold, onTap: _open('listings', {'only': 'live', 'label': 'غير المنتهية'})),
            StatTile(label: 'الطلبات', value: fmtNum(orders), icon: Icons.receipt_long_rounded, color: AdminColors.info, delta: _change(orders, ordersBefore), onTap: _open('requests')),
          ]),
        ]),
        if (on('trend')) _Section('الحركة', Icons.bar_chart_rounded, AdminColors.info, [
          _Trend(
            labels: [for (final x in d['labels'] as List? ?? const []) '$x'],
            series: {for (final e in asMap(d['series']).entries) e.key: [for (final v in e.value as List) _n(v)]},
            weekly: _n(d['step']) == 7,
            open: {
              'users': _open('users', {'filter': 'new', ...days, 'label': 'جدد $_since'}),
              'listings': _open('listings', {'status': 'all', 'only': 'new', ...days, 'label': 'جديدة $_since'}),
              'orders': _open('requests'),
              'opens': _open('stats'),
            },
          ),
          const Padding(padding: EdgeInsets.fromLTRB(4, 16, 4, 0), child: Text('ساعات النشاط (إعلانات وطلبات)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800))),
          _Bars(values: [for (final v in d['hours'] as List? ?? const []) _n(v)], label: (i) => '$i:00', height: 70, prefix: 'hour'),
        ]),
        if (on('people')) _Section('المستخدمون', Icons.people_alt_rounded, const Color(0xFF3B82F6), onOpen: _open('users'), [
          _grid([
            StatTile(label: 'متصلون الآن', value: fmtNum(users['online']), icon: Icons.wifi_tethering_rounded, onTap: _open('users', {'filter': 'online', 'label': 'متصلون الآن'})),
            StatTile(label: 'نشطون', value: fmtNum(users['active']), icon: Icons.insights_rounded, color: AdminColors.info, hint: _since, onTap: _open('users', {'filter': 'active', ...days, 'label': 'نشطون $_since'})),
            StatTile(label: 'موثقون', value: fmtNum(users['verified']), icon: Icons.verified_rounded, color: AdminColors.info, onTap: _open('users', {'filter': 'verified', 'label': 'موثقون'})),
            StatTile(label: 'محظورون', value: fmtNum(users['banned']), icon: Icons.block_rounded, color: AdminColors.danger, onTap: _open('users', {'filter': 'banned'})),
            StatTile(label: 'مقيّدون', value: '${_n(users['restricted'])}', icon: Icons.do_not_disturb_on_rounded, color: AdminColors.gold, onTap: _open('users', {'filter': 'restricted', 'label': 'مقيّدون'})),
            StatTile(label: 'بلا نشاط', value: '${_n(users['idle'])}', hint: 'منذ 30 يوماً', icon: Icons.bedtime_rounded, color: AdminColors.muted, onTap: _open('users', {'filter': 'idle', 'label': 'بلا نشاط منذ 30 يوماً'})),
          ]),
          const SizedBox(height: 6),
          _bars([
            for (final (id, name) in const [('customer', 'عملاء'), ('driver', 'سائقون ومندوبون'), ('business', 'حسابات أعمال'), ('moderator', 'مشرفون')])
              (name, _n(types[id]), _open('users', {'type': id})),
          ], _n(users['total']), const Color(0xFF3B82F6)),
        ]),
        if (on('work')) _Section('سير العمل $_since', Icons.route_rounded, const Color(0xFF8B5CF6), onOpen: _open('requests'), [
          for (final f in flows) _flow(f),
          if (services.isNotEmpty) ...[
            const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text('طلبات النقل حسب الخدمة', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800))),
            _bars([
              for (final s in _services.entries)
                if (_n(services[s.key]) > 0) (s.value, _n(services[s.key]), _open('requests', {'kind': 'shipping', 'service': s.key, 'label': s.value})),
            ], services.values.fold<int>(0, (a, v) => a + _n(v)), const Color(0xFF8B5CF6)),
            const SizedBox(height: 6),
          ],
          _grid([
            StatTile(label: 'سائقون متصلون', value: fmtNum(drivers['online']), hint: 'من ${fmtNum(drivers['total'])}', icon: Icons.local_taxi_rounded, color: const Color(0xFF8B5CF6), onTap: _open('live') ?? _open('partners', {'status': 'approved'})),
            StatTile(label: 'وظائف نشطة', value: fmtNum(jobs['active']), delta: _delta(jobs), icon: Icons.work_rounded, color: const Color(0xFF8B5CF6), onTap: _open('jobs', {'status': 'active'})),
          ]),
        ]),
        if (on('market')) _Section('السوق', Icons.sell_rounded, AdminColors.gold, onOpen: _open('listings'), [
          _grid([
            StatTile(label: 'مزادات جارية', value: fmtNum(market['auctions']), icon: Icons.gavel_rounded, color: AdminColors.gold, onTap: _open('listings', {'only': 'auction', 'label': 'مزادات جارية'})),
            StatTile(label: 'إعلانات مميزة', value: fmtNum(market['featured']), icon: Icons.star_rounded, color: AdminColors.gold, onTap: _open('listings', {'only': 'featured', 'label': 'مميزة'})),
            StatTile(label: 'مخفية', value: fmtNum(market['hidden']), icon: Icons.visibility_off_rounded, color: AdminColors.danger, onTap: _open('listings', {'status': 'hidden'})),
            StatTile(label: 'تعليقات', value: fmtNum(market['comments']), hint: _since, icon: Icons.mode_comment_rounded, color: AdminColors.info, onTap: _open('comments')),
            StatTile(label: 'مزايدات', value: '${_n(market['bids'])}', hint: _since, icon: Icons.trending_up_rounded, color: AdminColors.gold, onTap: _open('listings', {'only': 'auction', 'label': 'مزادات جارية'})),
            StatTile(label: 'مباعة', value: '${_n(market['sold'])}', icon: Icons.handshake_rounded, onTap: _open('listings', {'status': 'sold'})),
          ]),
          const SizedBox(height: 4),
          for (final (id, name, icon) in const [('expiring', 'تنتهي خلال 3 أيام', Icons.hourglass_bottom_rounded), ('nophoto', 'بلا صور', Icons.image_not_supported_rounded), ('noplace', 'بلا موقع على الخريطة', Icons.location_off_rounded)])
            if (_n(market[id]) > 0) _Line(icon: icon, color: AdminColors.gold, label: name, value: fmtNum(market[id]), strong: true, onTap: _open('listings', {'only': id, 'label': name})),
          if (top.isNotEmpty) ...[
            const SizedBox(height: 6),
            _bars([
              for (final c in top) ('${c['name']}', _n(c['count']), _open('listings', {'only': 'live', 'category': '${c['id']}', 'label': '${c['name']}'})),
            ], _n(market['active']), AdminColors.gold),
          ],
        ]),
        if (on('care') && care.isNotEmpty)
          _Section('الدعم والبلاغات', Icons.support_agent_rounded, const Color(0xFF06B6D4), [
            _grid([
              if (tickets.isNotEmpty) ...[
                StatTile(label: 'محادثات مفتوحة', value: '${_n(tickets['open'])}', hint: 'بالانتظار: ${_n(tickets['waiting'])}', icon: Icons.headset_mic_rounded, color: const Color(0xFF06B6D4), onTap: _open('tickets')),
                StatTile(label: 'محادثات جديدة', value: '${_n(tickets['fresh'])}', delta: _delta(tickets), hint: _since, icon: Icons.mark_chat_unread_rounded, color: const Color(0xFF06B6D4), onTap: _open('tickets')),
              ],
              if (reports.isNotEmpty) ...[
                StatTile(label: 'بلاغات مفتوحة', value: '${_n(reports['open'])}', icon: Icons.flag_rounded, color: AdminColors.danger, onTap: _open('reports')),
                StatTile(label: 'بلاغات جديدة', value: '${_n(reports['fresh'])}', delta: _delta(reports), hint: _since, icon: Icons.outlined_flag_rounded, color: AdminColors.danger, onTap: _open('reports', {'status': 'all'})),
              ],
            ]),
          ]),
        if (on('lands') && (countries.length > 1 || _part == 'lands')) _Section('الدول', Icons.public_rounded, const Color(0xFF14B8A6), onOpen: _open('countryRules'), [_countries(countries)]),
        if (on('money') && money != null)
          _Section('المال', Icons.account_balance_wallet_rounded, const Color(0xFF22C55E), onOpen: _open('payments'), [
            _grid([
              StatTile(label: 'الإيرادات (ر.س)', value: fmtNum(money['revenue']), hint: '$_since: ${fmtNum(money['revenueFresh'])}', icon: Icons.payments_rounded, color: const Color(0xFF22C55E), onTap: _open('payments')),
              StatTile(label: 'عمليات مكتملة', value: fmtNum(money['completed']), hint: 'مستردة: ${fmtNum(money['refunded'])}', icon: Icons.check_circle_rounded, color: const Color(0xFF22C55E), onTap: _open('payments')),
              StatTile(label: 'عملات مُباعة', value: fmtNum(money['coinsSold']), icon: Icons.monetization_on_rounded, color: AdminColors.gold, onTap: _open('payments')),
              StatTile(label: 'عملات صُرفت', value: fmtNum(money['spent']), hint: 'مُنحت: ${fmtNum(money['granted'])}', icon: Icons.toll_rounded, color: AdminColors.gold, onTap: _open('payments')),
            ]),
          ]),
        if (on('app') && app != null && sys != null)
          _Section('التطبيق والخادم', Icons.dns_rounded, const Color(0xFF0EA5E9), [
            _grid([
              StatTile(label: 'أجهزة نشطة', value: fmtNum(app['activeDevices']), hint: 'من ${fmtNum(app['devices'])}', icon: Icons.phone_android_rounded, color: const Color(0xFF0EA5E9), onTap: _open('devices')),
              StatTile(label: 'تثبيتات جديدة', value: fmtNum(app['installs']), hint: _since, icon: Icons.download_rounded, color: const Color(0xFF0EA5E9), onTap: _open('stats')),
              StatTile(label: 'محادثات', value: fmtNum(app['chats']), icon: Icons.forum_rounded, color: const Color(0xFF0EA5E9), onTap: _open('chats')),
              StatTile(label: 'حسابات الإدارة', value: fmtNum(sys['admins']), icon: Icons.admin_panel_settings_rounded, color: const Color(0xFF0EA5E9), onTap: _open('admins')),
            ]),
            const SizedBox(height: 4),
            _sysRow('رسائل التحقق', switch (sys['smsProvider']) {'twilio' => 'Twilio', 'infobip' => 'Infobip', 'textbee' => 'textbee', 'dev' => 'وضع تجريبي', _ => 'غير مفعّل'}, sys['smsProvider'] != 'none' && sys['smsProvider'] != 'dev', 'keys'),
            _sysRow('الدفع عبر PayPal', sys['paypalConfigured'] != true ? 'غير مضبوط' : sys['paypalMode'] == 'live' ? 'حقيقي' : 'تجريبي', sys['paypalConfigured'] == true && sys['paypalMode'] == 'live', 'keys'),
            _sysRow('قاعدة البيانات', sys['storage'] == 'postgres' ? 'PostgreSQL' : 'ملف مؤقت', sys['storage'] == 'postgres', 'dbTables'),
            _sysRow('تخزين الصور والفيديو', sys['mediaStorage'] == 'cloud' ? 'سحابي' : 'داخل القاعدة', sys['mediaStorage'] == 'cloud', 'cloud'),
            _sysRow('مدة التشغيل', '${(_n(sys['uptimeSec']) / 3600).toStringAsFixed(1)} ساعة', true, 'monPerf'),
          ]),
        if (on('audit') && audit.isNotEmpty)
          _Section('آخر العمليات', Icons.history_rounded, AdminColors.muted, onOpen: _open('audit'), [
            for (final e in audit) _Line(label: auditLabel('${e['action'] ?? ''}'), value: '${e['by']} • ${fmtDate(e['at'])}', onTap: _open('audit')),
          ]),
      ],
    );
  }

  /// التغيّر عن المدة السابقة المماثلة.
  static (int, bool)? _change(int now, int before) => before == 0 || now == before ? null : (((now - before).abs() * 100 / before).round(), now > before);
  static (int, bool)? _delta(Map<String, dynamic> m) => _change(_n(m['fresh']), _n(m['before']));

  Widget _attention(List<Map<String, dynamic>> todo, Map<String, dynamic>? sys) {
    final rows = <Widget>[
      if (sys?['maintenanceMode'] == true)
        _Line(icon: Icons.construction_rounded, color: AdminColors.gold, label: 'التطبيق في وضع الصيانة', value: 'مفعّل', onTap: _open('features') ?? _open('controlCenter')),
      if (sys != null && (sys['smsProvider'] == 'none' || sys['smsProvider'] == 'dev'))
        _Line(icon: Icons.sms_failed_rounded, color: AdminColors.danger, label: sys['smsProvider'] == 'dev' ? 'رمز الدخول يظهر داخل التطبيق' : 'رسائل التحقق متوقفة', value: 'أضف المفتاح', onTap: _open('keys')),
      if (sys != null && sys['storage'] == 'file')
        _Line(icon: Icons.storage_rounded, color: AdminColors.danger, label: 'البيانات في ملف مؤقت', value: 'اربط قاعدة', onTap: _open('dbTables')),
      for (final t in todo)
        if (_todo[t['id']] case final x?)
          _Line(icon: x.$2, color: x.$3, label: x.$1, value: fmtNum(t['count']), strong: true, onTap: _open('${t['page']}', {for (final e in asMap(t['args']).entries) e.key: '${e.value}'})),
    ];
    return _Section('يحتاج إجراءً الآن', Icons.notifications_active_rounded, rows.isEmpty ? AdminColors.primary : AdminColors.danger, rows.isEmpty
        ? const [_Line(icon: Icons.task_alt_rounded, color: AdminColors.primary, label: 'لا شيء بانتظارك', value: '')]
        : rows);
  }

  Widget _grid(List<Widget> tiles) => LayoutBuilder(
        builder: (context, box) => GridView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 4),
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: box.maxWidth > 640 ? 4 : 2,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            mainAxisExtent: 16 + MediaQuery.textScalerOf(context).scale(66),
          ),
          children: tiles,
        ),
      );

  /// أشرطة مقارنة: الاسم والعدد ونصيبه من الكل.
  Widget _bars(List<(String, int, VoidCallback?)> rows, int total, Color color) => Column(children: [
        for (final (name, n, onTap) in rows)
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
              child: Column(children: [
                Row(children: [
                  Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5))),
                  Text('${fmtNum(n)}${total > 0 ? '  (${(n * 100 / total).round()}%)' : ''}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AdminColors.ink)),
                ]),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: total > 0 ? (n / total).clamp(0, 1).toDouble() : 0, minHeight: 5, color: color, backgroundColor: AdminColors.border.withValues(alpha: .6)),
                ),
              ]),
            ),
          ),
      ]);

  Widget _flow(Map<String, dynamic> f) {
    final kind = '${f['kind']}';
    final (title, icon, statuses) = _flows[kind]!;
    final counts = asMap(f['status']);
    final minutes = f['minutes'] as num?;
    final fresh = _n(f['fresh']);
    String share(String k) => '${(_n(counts[k]) * 100 / fresh).round()}%';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: _open('requests', {'kind': kind}),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Row(children: [
              Icon(icon, size: 17, color: AdminColors.muted),
              const SizedBox(width: 6),
              Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800))),
              Text(['${_n(f['fresh'])} طلب', if (fresh > 0 && statuses.containsKey('delivered')) 'اكتمل ${share('delivered')}', if (minutes != null) 'التسليم ${minutes < 90 ? '$minutes د' : '${(minutes / 60).toStringAsFixed(1)} س'}'].join(' • '), style: const TextStyle(fontSize: 11.5, color: AdminColors.muted)),
            ]),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final s in statuses.entries)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: Material(
                  color: AdminColors.border.withValues(alpha: .45),
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: _open('requests', {'kind': kind, 'status': s.key}),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 62),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Column(children: [
                          Text('${_n(counts[s.key])}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _n(counts[s.key]) == 0 ? AdminColors.muted : AdminColors.ink)),
                          Text(s.value, style: const TextStyle(fontSize: 11, color: AdminColors.muted)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _countries(List<Map<String, dynamic>> list) {
    Widget cell(Object? v, VoidCallback? onTap, {String? extra}) => Expanded(
          flex: 2,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(children: [
                FittedBox(child: Text(fmtNum(v), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800))),
                if (extra != null) FittedBox(child: Text(extra, style: const TextStyle(fontSize: 10.5, color: AdminColors.primary))),
              ]),
            ),
          ),
        );
    const head = TextStyle(fontSize: 11, color: AdminColors.muted);
    return Column(children: [
      const Row(children: [
        Expanded(flex: 4, child: Text('الدولة', style: head)),
        Expanded(flex: 2, child: Text('مستخدمون', textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: head)),
        Expanded(flex: 2, child: Text('إعلانات', textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: head)),
        Expanded(flex: 2, child: Text('طلبات', textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: head)),
      ]),
      for (final c in list) ...[
        const Divider(height: 1),
        Row(children: [
          Expanded(
            flex: 4,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: _open('countryRules', {'country': '${c['id']}'}),
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: FlagName('${c['id']}', '${c['name']}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
            ),
          ),
          cell(c['users'], _open('users', {'country': '${c['id']}'}), extra: _n(c['fresh']) > 0 ? '+${fmtNum(c['fresh'])}' : null),
          cell(c['listings'], _open('listings', {'only': 'live', 'country': '${c['id']}', 'label': '${c['name']}'})),
          cell(c['orders'], _open('requests', {'kind': 'shipping', 'country': '${c['id']}', 'label': '${c['name']}'})),
        ]),
      ],
    ]);
  }

  Widget _sysRow(String label, String value, bool ok, String page) =>
      _Line(icon: ok ? Icons.check_circle_rounded : Icons.error_outline_rounded, color: ok ? AdminColors.primary : AdminColors.gold, label: label, value: value, onTap: _open(page));
}

/// قسم مستقل بعنوانه ورمزه، وعنوانه يفتح صفحته.
class _Section extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final List<Widget> children;
  final VoidCallback? onOpen;
  const _Section(this.title, this.icon, this.color, this.children, {this.onOpen});

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(top: 10),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Icon(icon, size: 19, color: color),
                  const SizedBox(width: 8),
                  Expanded(child: Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AdminColors.ink))),
                  if (onOpen != null) const Icon(Icons.chevron_right_rounded, size: 20, color: AdminColors.muted),
                ]),
              ),
            ),
            const SizedBox(height: 2),
            ...children,
          ]),
        ),
      );
}

class _Line extends StatelessWidget {
  final IconData? icon;
  final Color color;
  final String label;
  final String value;
  final bool strong;
  final VoidCallback? onTap;
  const _Line({this.icon, this.color = AdminColors.muted, required this.label, required this.value, this.strong = false, this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
          child: Row(children: [
            if (icon != null) ...[Icon(icon, size: 18, color: color), const SizedBox(width: 10)],
            Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: strong ? 80 : 150),
              child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: strong ? 15 : 12, fontWeight: strong ? FontWeight.w800 : FontWeight.w600, color: strong ? AdminColors.ink : AdminColors.muted)),
            ),
            if (onTap != null) const Icon(Icons.chevron_right_rounded, size: 18, color: AdminColors.muted),
          ]),
        ),
      );
}

/// أعمدة الأيام لقياس واحد يُختار، وضغط العمود يعرض رقمه.
class _Trend extends StatefulWidget {
  final List<String> labels;
  final Map<String, List<int>> series;
  final bool weekly;
  final Map<String, VoidCallback?> open;
  const _Trend({required this.labels, required this.series, required this.weekly, required this.open});

  @override
  State<_Trend> createState() => _TrendState();
}

class _TrendState extends State<_Trend> {
  static const _names = {'users': 'مستخدمون جدد', 'listings': 'إعلانات جديدة', 'orders': 'طلبات', 'opens': 'فتح التطبيق'};
  String _id = 'users';
  int? _at;

  @override
  void didUpdateWidget(_Trend old) {
    super.didUpdateWidget(old);
    if (old.labels.length != widget.labels.length) _at = null;
  }

  @override
  Widget build(BuildContext context) {
    final values = widget.series[_id] ?? const <int>[];
    final labels = widget.labels;
    if (values.isEmpty || labels.length != values.length) return const SizedBox();
    final sum = values.fold<int>(0, (a, b) => a + b);
    final at = _at;
    String day(int i) => labels[i].substring(5).split('-').reversed.join('/');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final id in widget.series.keys)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: ChoiceChip(label: Text(_names[id] ?? id), visualDensity: VisualDensity.compact, selected: _id == id, onSelected: (_) => setState(() {
                    _id = id;
                    _at = null;
                  })),
            ),
        ]),
      ),
      InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: widget.open[_id],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Text(fmtNum(at == null ? sum : values[at]), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(width: 8),
            Expanded(child: Text(at == null ? 'المجموع' : widget.weekly ? 'أسبوع ينتهي ${day(at)}' : 'يوم ${day(at)}', style: const TextStyle(fontSize: 12, color: AdminColors.muted))),
            if (widget.open[_id] != null) const Icon(Icons.chevron_right_rounded, size: 20, color: AdminColors.muted),
          ]),
        ),
      ),
      _Bars(key: ValueKey(_id), values: values, label: day, height: 110, onPick: (i) => setState(() => _at = i)),
    ]);
  }
}

/// أعمدة زمنية: الأقدم يساراً والأحدث يميناً، والضغط يبرز عموداً ويظهر رقمه.
class _Bars extends StatefulWidget {
  final List<int> values;
  final String Function(int i) label;
  final double height;
  final String prefix;

  /// يعرض الأب الرقم المختار؛ وبدونه يظهر فوق الأعمدة.
  final ValueChanged<int?>? onPick;
  const _Bars({super.key, required this.values, required this.label, required this.height, this.prefix = 'bar', this.onPick});

  @override
  State<_Bars> createState() => _BarsState();
}

class _BarsState extends State<_Bars> {
  int? _at;

  @override
  void didUpdateWidget(_Bars old) {
    super.didUpdateWidget(old);
    if (old.values.length != widget.values.length) _at = null;
  }

  @override
  Widget build(BuildContext context) {
    final values = widget.values;
    if (values.isEmpty) return const SizedBox();
    final peak = values.fold<int>(0, (a, b) => b > a ? b : a);
    final at = _at ?? (widget.onPick == null && peak > 0 ? values.indexOf(peak) : null);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.onPick == null)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
          child: Text(peak == 0 ? 'لا نشاط في هذه المدة' : '${_at == null ? 'الذروة' : 'الساعة'} ${widget.label(at!)} • ${fmtNum(values[at])}', style: const TextStyle(fontSize: 12, color: AdminColors.muted)),
        ),
      Directionality(
        textDirection: TextDirection.ltr,
        child: Column(children: [
          SizedBox(
            height: widget.height,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < values.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    label: '${widget.label(i)}: ${values[i]}',
                    child: GestureDetector(
                      key: ValueKey('${widget.prefix}$i'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        setState(() => _at = _at == i ? null : i);
                        widget.onPick?.call(_at);
                      },
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          margin: EdgeInsets.symmetric(horizontal: values.length > 14 ? 1 : 4),
                          constraints: const BoxConstraints(maxWidth: 26),
                          height: 2 + (widget.height - 6) * values[i] / (peak == 0 ? 1 : peak),
                          decoration: BoxDecoration(
                            color: AdminColors.info.withValues(alpha: at == null || at == i ? 1 : .45),
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
          const Divider(height: 1),
          const SizedBox(height: 4),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (final i in {0, values.length ~/ 2, values.length - 1}) Text(widget.label(i), style: const TextStyle(fontSize: 11, color: AdminColors.muted)),
          ]),
        ]),
      ),
    ]);
  }
}

String auditLabel(String action) => switch (action) {
      'admin.login' => 'تسجيل دخول مسؤول',
      'admin.password.change' => 'تغيير كلمة المرور',
      'admins.create' => 'إضافة مسؤول',
      'admins.update' => 'تعديل مسؤول',
      'admins.delete' => 'حذف مسؤول',
      'user.restrict' => 'تقييد مستخدم',
      'user.sections' => 'تغيير الأقسام الظاهرة لمستخدم',
      'user.unrestrict' => 'رفع قيود مستخدم',
      'user.ban' => 'حظر مستخدم',
      'user.unban' => 'فك حظر مستخدم',
      'coins.grant' => 'منح عملات',
      'coins.deduct' => 'خصم عملات',
      'coins.refund' => 'إعادة عملات',
      'database.source' => 'تغيير مصدر بيانات التطبيق',
      'database.sync' => 'مطابقة جداول القاعدة',
      'database.link.add' => 'إضافة ربط بين الجداول',
      'database.link.remove' => 'حذف ربط بين الجداول',
      'database.table.add' => 'إنشاء جدول خاص',
      'database.table.edit' => 'تعديل جدول خاص',
      'database.table.delete' => 'حذف جدول خاص',
      'database.row.add' => 'إضافة سجل في جدول خاص',
      'database.row.edit' => 'تعديل سجل في جدول خاص',
      'database.row.delete' => 'حذف سجل من جدول خاص',
      'database.report.add' => 'حفظ تقرير من الجداول',
      'database.report.delete' => 'حذف تقرير محفوظ',
      'admin.owner.env' => 'اعتماد بيانات المالك من Render',
      'user.create' => 'إضافة مستخدم',
      'database.optimize' => 'صيانة قاعدة البيانات',
      'database.mirror' => 'نسخ إلى القاعدة الثانية',
      'app-config.update' => 'تعديل إعدادات التطبيق',
      'country.update' => 'تعديل إعدادات دولة',
      'country.copy' => 'نسخ بيئة دولة أو إرجاعها',
      'country.design' => 'تعديل تصميم دولة',
      'appearance.update' => 'تعديل المظهر',
      'content.update' => 'تعديل المحتوى',
      'notifications.send' => 'إرسال إشعار',
      'request.shipping.update' => 'تحديث طلب شحن',
      'request.purchase.update' => 'تحديث طلب شراء',
      'admin.profile.update' => 'تعديل ملف مسؤول',
      'reauth.failed' => 'محاولة تأكيد كلمة مرور خاطئة',
      'keys.update' => 'تعديل المفاتيح',
      'user.edit' => 'تعديل بيانات مستخدم',
      'user.phone' => 'تغيير رقم جوال مستخدم',
      'library.upload' => 'رفع ملف للمخازن',
      'library.update' => 'تعديل ملف في المخازن',
      'library.delete' => 'حذف ملف من المخازن',
      'storage.delete' => 'حذف ملف مرفوع',
      'popup.create' => 'إنشاء إشعار منبثق',
      'popup.update' => 'تعديل إشعار منبثق',
      'popup.delete' => 'حذف إشعار منبثق',
      'theme.create' => 'إضافة ثيم',
      'theme.update' || 'theme.order' || 'theme.group' || 'theme.reset' => 'تعديل مكتبة الثيمات',
      'theme.default' => 'تغيير الثيم الافتراضي',
      'theme.delete' => 'حذف ثيم',
      'ambience.update' => 'تعديل الخلفيات الحية',
      'appPermissions.update' => 'تعديل أذونات الجهاز',
      'branding.update' => 'تعديل هوية التطبيق',
      'versions.build' => 'بدء بناء إصدار جديد',
      'versions.useLatest' => 'اعتماد آخر إصدار',
      'maps.update' => 'تعديل مزوّد الخرائط',
      'listing.update' => 'تعديل إعلان (إشراف)',
      'listing.delete' => 'حذف إعلان (إشراف)',
      'listing.auction.cancel' => 'إلغاء مزاد (إشراف)',
      'cv.hide' => 'إخفاء سيرة ذاتية',
      'integrations.update' => 'تعديل الربط',
      'admin.login.denied' => 'رفض دخول الإدارة',
      'admin.setup' => 'إنشاء حساب المالك',
      'admins.device' => 'جهاز مشرف',
      'admins.sessions.revoke' => 'إنهاء جلسات مشرف',
      'backup.delete' => 'حذف نسخة احتياطية',
      'backup.permanent' => 'نسخة دائمة',
      'backup.plan' => 'جدول النسخ الاحتياطي',
      'backup.run' => 'نسخة احتياطية',
      'badge.delete' => 'حذف شارة',
      'badge.grant' => 'منح شارة',
      'badge.revoke' => 'سحب شارة',
      'badge.save' => 'حفظ شارة',
      'chat.monitor' => 'مراقبة محادثة',
      'control.export' => 'تصدير الإعدادات',
      'control.schedule' => 'جدولة تعديل',
      'control.schedule.cancel' => 'إلغاء جدولة',
      'control.schedule.failed' => 'فشل تعديل مجدول',
      'cosmetic.disable' => 'إيقاف إضافة مظهر',
      'cosmetic.save' => 'حفظ إضافة مظهر',
      'geo.update' => 'تعديل المدن والمناطق',
      'ids.assign' => 'تغيير رقم مستخدم',
      'ids.settings' => 'إعداد أرقام المستخدمين',
      'jobs.update' => 'تعديل وظيفة',
      'messages.update' => 'تعديل الرسائل',
      'moderator.remove' => 'إزالة مشرف',
      'monitor.abuse.close' => 'إغلاق إساءة',
      'monitor.block' => 'حظر شبكة',
      'monitor.cache' => 'التخزين المؤقت',
      'monitor.errors.clear' => 'مسح الأخطاء',
      'monitor.unblock' => 'رفع حظر شبكة',
      'partner.create' => 'إنشاء حساب أعمال',
      'user.accountType' => 'تغيير نوع حساب',
      'user.tester' => 'حسابات التجربة',
      'support.topup' => 'شحن عملات من الدعم الفني',
      'request.shipping.codes' => 'تغيير رموز طلب توصيل',
      'topup.decide' => 'مراجعة شحن بالتحويل',
      'partner.item' => 'تعديل صنف متجر',
      'partner.review' => 'مراجعة حساب أعمال',
      'partner.screen' => 'شاشة طلبات متجر',
      'partner.staff' => 'موظفو متجر',
      'partner.store' => 'إعدادات متجر',
      'payment.review' => 'مراجعة دفعة',
      'payment.review.resolve' => 'إنهاء مراجعة دفعة',
      'pricing.update' => 'تعديل الأسعار',
      'push.config' => 'إعداد إشعارات الجوال',
      'push.test' => 'تجربة إشعار',
      'report.close' => 'إغلاق بلاغ',
      'request.shipping.lateAck' => 'متابعة تأخر مندوب',
      'rides.dues.settle' => 'تسوية مستحقات سائق',
      'rides.pricing' => 'أسعار المشاوير',
      'roles.create' => 'إنشاء دور',
      'roles.delete' => 'حذف دور',
      'roles.update' => 'تعديل دور',
      'signing.partial' => 'مفتاح التوقيع (غير مكتمل)',
      'signing.update' => 'تحديث مفتاح التوقيع',
      'sounds.events' => 'أصوات الأحداث',
      'sounds.tone.add' => 'إضافة نغمة',
      'sounds.tone.delete' => 'حذف نغمة',
      'sounds.tone.rename' => 'تسمية نغمة',
      'storage.backup' => 'نسخ إلى السحابة',
      'storage.migrate' => 'نقل الملفات',
      'storage.restore' => 'استرداد نسخة',
      'support.claim' => 'استلام محادثة دعم',
      'support.close' => 'إغلاق محادثة دعم',
      'support.transfer' => 'تحويل محادثة دعم',
      'ui.update' => 'تعديل الواجهة',
      'user.countries' => 'دول المستخدم',
      'user.password' => 'كلمة مرور مستخدم',
      'user.sessions.revoke' => 'إنهاء جلسات مستخدم',
      'control.content' => 'تعديل الأقسام والمحتوى',
      'control.layout' => 'ترتيب شاشة',
      'control.texts' => 'تعديل النصوص',
      'control.options' => 'تعديل قائمة اختيار',
      'control.copy' => 'نسخ إعدادات دولة',
      'control.update' => 'تعديل مركز التحكم',
      _ => action,
    };
