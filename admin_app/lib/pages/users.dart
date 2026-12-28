import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../control_kit.dart';
import '../nav.dart';
import '../session.dart';
import '../flag.dart';
import '../ui.dart';
import 'access_fields.dart';
import 'account_forms.dart';
import 'pay_methods.dart' show changeAccountType;
import 'admins.dart' show PermissionGroupsEditor, grantablePermissions, loadRoles;
import 'ops.dart' show UserDossierPage;
import 'storage.dart' show MediaField;
import 'wallet_statement.dart';
import 'section_access.dart';
import 'user_actions.dart' show RestrictSheet, restrictionOf;

class UsersPage extends StatefulWidget {
  final AdminSession session;
  const UsersPage({super.key, required this.session});

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  final _loaderKey = GlobalKey<LoaderState>();
  final _search = TextEditingController();
  String _q = '';
  late bool _bannedOnly = NavArgs.of('users', 'filter') == 'banned';
  late String _type = NavArgs.of('users', 'type') ?? '';
  late String _country = NavArgs.of('users', 'country') ?? '';

  /// من التقارير: جدد أو نشطون أو متصلون أو موثقون.
  late String _report = _bannedOnly ? '' : NavArgs.of('users', 'filter') ?? '';
  late final String _days = NavArgs.of('users', 'days') ?? '7';
  late final String _reportLabel = NavArgs.of('users', 'label') ?? '';
  List<Map<String, dynamic>> _countries = const [];
  static const _types = {'': 'الكل', 'customer': 'عملاء', 'driver': 'سائقون', 'business': 'حسابات أعمال', 'moderator': 'مشرفون', 'pending': 'طلبات أعمال'};
  Map<String, dynamic> _counts = const {};

  @override
  void dispose() {
    _search.dispose();
    _typing?.cancel();
    super.dispose();
  }

  Timer? _typing;

  void _apply() {
    setState(() => _q = _search.text.trim());
    _loaderKey.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return Column(
      children: [
        if (s.canAny(const ['users.create', 'partners.create']))
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () async {
                  final done = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => NewAccountPage(session: s)));
                  if (done == true && mounted) _loaderKey.currentState?.reload();
                },
                icon: const Icon(Icons.person_add_rounded),
                label: const Text('إضافة حساب'),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _apply(),
                  // بحث تلقائي أثناء الكتابة (بداية الرقم أو الاسم).
                  onChanged: (_) {
                    _typing?.cancel();
                    _typing = Timer(const Duration(milliseconds: 350), _apply);
                  },
                  decoration: InputDecoration(
                    hintText: 'بحث بالجوال أو الاسم أو المعرّف',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: IconButton(
                        tooltip: 'بحث',
                        icon: const Icon(Icons.arrow_back_rounded), onPressed: _apply),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: const Text('المحظورون'),
                selected: _bannedOnly,
                onSelected: (v) {
                  setState(() {
                    _bannedOnly = v;
                    if (v) _report = '';
                  });
                  _loaderKey.currentState?.reload();
                },
              ),
            ],
          ),
        ),
        SizedBox(
          height: 50,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              if (_countries.length > 1 || _country.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: PopupMenuButton<String>(
                    tooltip: 'تصفية حسب الدولة',
                    onSelected: (v) {
                      setState(() => _country = v);
                      _loaderKey.currentState?.reload();
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: '', child: Text('🌍 كل الدول')),
                      for (final c in _countries) PopupMenuItem(value: '${c['id']}', child: FlagName('${c['id']}', '${c['label']}')),
                    ],
                    child: Chip(
                      avatar: FlagImage(_country, size: 16),
                      label: Text(_country.isEmpty ? 'كل الدول' : '${_countries.where((c) => c['id'] == _country).firstOrNull?['label'] ?? _country}'),
                    ),
                  ),
                ),
              for (final t in _types.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text([t.value, if (_counts[t.key.isEmpty ? 'all' : t.key] != null) '(${fmtNum(_counts[t.key.isEmpty ? 'all' : t.key])})'].join(' ')),
                    selected: _type == t.key,
                    onSelected: (_) {
                      setState(() => _type = t.key);
                      _loaderKey.currentState?.reload();
                    },
                  ),
                ),
            ],
          ),
        ),
        if (_report.isNotEmpty)
          ReportFilterChip(_reportLabel, onClear: () {
            setState(() => _report = '');
            _loaderKey.currentState?.reload();
          }),
        Expanded(
          child: Loader(
            key: _loaderKey,
            session: s,
            cacheKey: () => 'users|$_q|$_bannedOnly|$_type|$_country|$_report|$_days',
            load: () async {
              final d = await s.api.get('/api/admin/users?limit=200&q=${Uri.encodeQueryComponent(_q)}${_bannedOnly ? '&filter=banned' : _report.isEmpty ? '' : '&filter=$_report&days=$_days'}${_type.isEmpty ? '' : '&type=$_type'}${_country.isEmpty ? '' : '&country=$_country'}');
              if (mounted && d['counts'] is Map) {
                setState(() {
                  _counts = asMap(d['counts']);
                  _countries = asMapList(d['countries']);
                });
              }
              return d;
            },
            builder: (context, d, reload) {
              final users = asMapList(d['users']);
              if (users.isEmpty) return const EmptyView('لا يوجد مستخدمون مطابقون', icon: Icons.person_search_rounded);
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                itemCount: users.length + 1,
                itemBuilder: (_, i) {
                  if (i == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text('${fmtNum(d['total'])} مستخدم',
                          style: const TextStyle(color: AdminColors.muted)),
                    );
                  }
                  final u = users[i - 1];
                  final banned = u['banned'] == true;
                  final name = (u['name']?.toString() ?? '').isEmpty ? 'بدون اسم' : u['name'].toString();
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: (banned ? AdminColors.danger : AdminColors.primary)
                            .withValues(alpha: 0.2),
                        child: Icon(banned ? Icons.block_rounded : AccountPill.icon(asMap(u['account'])['kind']),
                            color: banned ? AdminColors.danger : AdminColors.primary),
                      ),
                      title: Text.rich(TextSpan(children: [
                        if ('${u['country'] ?? ''}'.isNotEmpty) WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: FlagImage('${u['country']}', size: 14))),
                        TextSpan(text: '$name  '),
                        if (u['account'] is Map) WidgetSpan(alignment: PlaceholderAlignment.middle, child: AccountPill(asMap(u['account']))),
                      ])),
                      subtitle: Text(
                          [
                            ltr(u['phone']),
                            if (u['premiumId'] is Map) 'رقمه ${(u['premiumId'] as Map)['id']} ★' else if (u['publicId'] != null) 'رقمه ${u['publicId']}',
                            if (u['device'] is Map) ltr('${(u['device'] as Map)['brand'] ?? ''} ${(u['device'] as Map)['model'] ?? ''}'),
                            if (u['mustChangePassword'] == true) 'لم يغيّر كلمة المرور المؤقتة',
                          ].where((e) => e.trim().isNotEmpty).join(' • ')),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('${fmtNum(u['balance'])} عملة',
                              style: const TextStyle(color: AdminColors.gold, fontWeight: FontWeight.w700)),
                          if (banned) const Pill('محظور', color: AdminColors.danger),
                        ],
                      ),
                      onTap: () async {
                        await showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          useSafeArea: true,
                          backgroundColor: AdminColors.surface,
                          builder: (_) => UserSheet(session: s, user: u, limits: asMap(d['limits'])),
                        );
                        reload();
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

class UserSheet extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> user;

  /// الإجراءات التي يمكن منع المستخدم منها، من الخادم.
  final Map<String, dynamic> limits;
  const UserSheet({super.key, required this.session, required this.user, this.limits = const {}});

  @override
  State<UserSheet> createState() => _UserSheetState();
}

class _UserSheetState extends State<UserSheet> {
  final coinsCtrl = TextEditingController();
  final reasonCtrl = TextEditingController();
  final titleCtrl = TextEditingController();
  final bodyCtrl = TextEditingController();

  @override
  void dispose() {
    coinsCtrl.dispose();
    reasonCtrl.dispose();
    titleCtrl.dispose();
    bodyCtrl.dispose();
    super.dispose();
  }

  String get _id => widget.user['userId'].toString();

  Future<void> _toggleBan() async {
    final banned = widget.user['banned'] == true;
    String reason = '';
    if (!banned) {
      final r = await askText(context, 'حظر المستخدم', label: 'سبب الحظر', body: 'لن يستطيع «${userName(widget.user)}» الدخول إلى حسابه.', ok: 'حظر', danger: true);
      if (r == null) return;
      reason = r;
    }
    if (!mounted) return;
    final done = await runAction(
      context,
      widget.session,
      () => widget.session.api.post('/api/admin/users/$_id/ban', {'banned': !banned, 'reason': reason}),
      success: banned ? 'تم فك الحظر' : 'تم حظر المستخدم',
    );
    if (done && mounted) Navigator.pop(context);
  }

  Future<void> _grant(int sign) async {
    final amount = int.tryParse(toLatinDigits(coinsCtrl.text.trim()));
    if (amount == null || amount <= 0) {
      showMsg(context, 'أدخل عدد عملات صحيحاً', error: true);
      return;
    }
    if (!await confirmCoins(context, widget.user, amount * sign, reasonCtrl.text.trim()) || !mounted) return;
    final done = await runAction(
      context,
      widget.session,
      () => widget.session.api.post('/api/admin/grants', {
        'userId': _id,
        'coins': amount * sign,
        'reason': reasonCtrl.text.trim(),
      }),
      success: sign > 0 ? 'تم منح $amount عملة' : 'تم خصم $amount عملة',
    );
    if (done && mounted) Navigator.pop(context);
  }

  Future<void> _revokeSessions() async {
    if (!await confirm(context, 'إنهاء الجلسات', 'سيخرج «${userName(widget.user)}» من كل أجهزته ويحتاج لتسجيل الدخول من جديد.', ok: 'إنهاء الجلسات', danger: true)) return;
    if (!mounted) return;
    await runAction(context, widget.session, () => widget.session.api.post('/api/admin/users/${Uri.encodeComponent(_id)}/sessions/revoke'), success: 'أُنهيت كل جلسات المستخدم');
  }

  Future<void> _notify() async {
    if (titleCtrl.text.trim().isEmpty) {
      showMsg(context, 'اكتب عنوان الإشعار', error: true);
      return;
    }
    final done = await runAction(
      context,
      widget.session,
      () => widget.session.api.post('/api/admin/notifications', {
        'title': titleCtrl.text.trim(),
        'body': bodyCtrl.text.trim(),
        'audience': _id,
      }),
      success: 'تم إرسال الإشعار',
    );
    if (done && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.user;
    final s = widget.session;
    final banned = u['banned'] == true;
    final account = asMap(u['account']);
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 16, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text((u['name']?.toString() ?? '').isEmpty ? 'بدون اسم' : u['name'].toString(),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            PhoneText(u['phone'], selectable: true),
            SelectableText(_id, textDirection: TextDirection.ltr, style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (account.isNotEmpty) AccountPill(account),
                if ('${account['businessName'] ?? ''}'.isNotEmpty) Pill('النشاط: ${account['businessName']}', color: AdminColors.muted),
                if (account['partnerStatus'] == 'pending') Pill('طلب ${account['partnerLabel']} بانتظار المراجعة', color: AdminColors.gold),
                Pill('الرصيد: ${fmtNum(u['balance'])}', color: AdminColors.gold),
                Pill('طلبات شراء: ${fmtNum(u['purchaseRequests'])}', color: AdminColors.info),
                Pill('طلبات شحن: ${fmtNum(u['shippingRequests'])}'),
                Pill('انضم: ${fmtDate(u['createdAt'])}', color: AdminColors.muted),
                Pill(u['hasPassword'] == true ? 'لديه كلمة مرور' : 'دخول برمز SMS فقط', color: AdminColors.info),
                if (banned) Pill('محظور: ${u['bannedReason'] ?? ''}', color: AdminColors.danger),
                if (restrictionOf(u) case final r?) Pill(r, color: AdminColors.gold),
              ],
            ),
            if (s.canAny(const ['users.edit', 'users.photos', 'users.bio', 'users.privacy', 'users.phoneEdit'])) ...[
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () async {
                  final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => UserEditPage(session: s, userId: '$_id')));
                  if (changed == true && context.mounted) Navigator.pop(context);
                },
                icon: const Icon(Icons.manage_accounts_rounded),
                label: const Text('تعديل كل بيانات المستخدم'),
              ),
            ],
            if (s.can('users.dossier')) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => UserDossierPage(session: s, userId: '$_id', name: userName(u)))),
                icon: const Icon(Icons.folder_shared_rounded),
                label: const Text('الملف الكامل: الطلبات والإعلانات والمدفوعات'),
              ),
            ],
            const SectionHeader('الجهاز والموقع'),
            _DeviceCard(user: u),
            if (s.canAny(const ['admins.manage', 'moderators.manage'])) ...[
              const SectionHeader('الإشراف'),
              if (u['moderator'] is Map)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Pill('مشرف: ${(u['moderator'] as Map)['title'] ?? ''}', color: AdminColors.gold),
                ),
              OutlinedButton.icon(
                onPressed: () async {
                  final changed = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(builder: (_) => ModeratorEditPage(session: s, user: u)),
                  );
                  if (changed == true && context.mounted) Navigator.pop(context);
                },
                icon: const Icon(Icons.shield_rounded),
                label: Text(u['moderator'] is Map ? 'تعديل صلاحيات المشرف' : 'ترقية لمشرف (يدخل بنفس حسابه)'),
              ),
            ],
            if (s.can(banned ? 'users.unban' : 'users.ban')) ...[
              const SizedBox(height: 14),
              ActionButton(
                label: banned ? 'فك الحظر' : 'حظر المستخدم',
                icon: banned ? Icons.lock_open_rounded : Icons.block_rounded,
                danger: !banned,
                onPressed: _toggleBan,
              ),
            ],
            if (s.can('users.restrict')) ...[
              const SizedBox(height: 8),
              ActionButton(
                label: restrictionOf(u) == null ? 'تقييد عن إجراءات محددة' : 'تعديل القيود أو رفعها',
                icon: Icons.do_not_disturb_on_rounded,
                outlined: true,
                onPressed: () async {
                  final done = await showModalBottomSheet<bool>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    backgroundColor: AdminColors.surface,
                    builder: (_) => RestrictSheet(session: s, user: u, limits: widget.limits),
                  );
                  if (done == true && context.mounted) Navigator.pop(context);
                },
              ),
            ],
            if (s.can('users.restrict')) ...[
              const SizedBox(height: 8),
              ActionButton(
                label: 'الأقسام الظاهرة له',
                icon: Icons.visibility_rounded,
                outlined: true,
                onPressed: () async => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => UserSectionsPage(session: s, userId: '$_id', name: userName(u)))),
              ),
            ],
            if (s.can('partners.create') && u['banned'] != true && asMap(u['account'])['test'] != true) ...[
              const SizedBox(height: 8),
              ActionButton(
                label: 'ترقية الحساب أو تغيير نوعه',
                icon: Icons.upgrade_rounded,
                outlined: true,
                onPressed: () async {
                  if (await changeAccountType(context, s, u, userName(u)) == true && context.mounted) Navigator.pop(context, true);
                },
              ),
              const SizedBox(height: 8),
              ActionButton(
                label: asMap(u['account'])['tester'] == true ? 'إيقاف حسابات التجربة' : 'فتح حسابات التجربة له',
                icon: Icons.science_rounded,
                outlined: true,
                onPressed: () async {
                  final on = asMap(u['account'])['tester'] != true;
                  if (!await confirm(context, on ? 'فتح حسابات التجربة؟' : 'إيقاف حسابات التجربة؟',
                          on ? 'يظهر له في «حسابي» التنقل بين عميل وسائق وتاجر ومطعم. طلباتها معزولة ولا يراها المستخدمون.' : 'يخرج من حسابات التجربة ولا يستطيع التنقل إليها.') ||
                      !context.mounted) {
                    return;
                  }
                  if (await runAction(context, s, () => s.api.post('/api/admin/users/${Uri.encodeComponent(_id)}/tester', {'on': on}), success: on ? 'فُتحت حسابات التجربة' : 'أُوقفت حسابات التجربة') && context.mounted) Navigator.pop(context, true);
                },
              ),
            ],
            if (s.can('users.password')) ...[
              const SizedBox(height: 8),
              ActionButton(label: 'كلمة مرور جديدة', icon: Icons.password_rounded, outlined: true, onPressed: () => resetUserPassword(context, s, u, userName(u))),
            ],
            if (s.can('users.sessions')) ...[
              const SizedBox(height: 8),
              ActionButton(label: 'إنهاء كل جلساته', icon: Icons.phonelink_erase_rounded, outlined: true, onPressed: _revokeSessions),
            ],
            if (s.canAny(kWalletPermissions)) ...[
              const SizedBox(height: 8),
              ActionButton(label: 'كشف حساب المحفظة', icon: Icons.receipt_long_rounded, outlined: true, onPressed: () async => openWalletStatement(context, s, '${u['userId']}', userName(u))),
            ],
            if (s.can('coins.grant') || s.can('coins.deduct')) ...[
              const SectionHeader('العملات'),
              TextField(
                controller: coinsCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'عدد العملات'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: reasonCtrl,
                decoration: const InputDecoration(labelText: 'السبب (يظهر للمستخدم)'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (s.can('coins.grant'))
                  Expanded(
                    child: ActionButton(label: 'منح', icon: Icons.add_rounded, onPressed: () => _grant(1)),
                  ),
                  if (s.can('coins.grant') && s.can('coins.deduct')) const SizedBox(width: 8),
                  if (s.can('coins.deduct'))
                  Expanded(
                    child: ActionButton(label: 'خصم', icon: Icons.remove_rounded, outlined: true, danger: true, onPressed: () => _grant(-1)),
                  ),
                ],
              ),
            ],
            if (s.can('notifications.send')) ...[
              const SectionHeader('إشعار خاص'),
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'العنوان')),
              const SizedBox(height: 8),
              TextField(
                controller: bodyCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'النص'),
              ),
              const SizedBox(height: 8),
              ActionButton(label: 'إرسال للمستخدم', icon: Icons.send_rounded, outlined: true, onPressed: _notify),
            ],
          ],
        ),
      ),
    );
  }
}


/// اسم المستخدم كما يظهر في رسائل التأكيد.
String userName(Map<String, dynamic> u) => '${u['name'] ?? ''}'.trim().isEmpty ? 'مستخدم بدون اسم' : '${u['name']}';

/// نافذة تطلب نصاً قصيراً (سبب، ملاحظة) قبل العملية. تعيد null عند الإلغاء.
Future<String?> askText(BuildContext context, String title, {required String label, String? body, String ok = 'تأكيد', bool danger = false}) =>
    showDialog<String>(context: context, builder: (_) => _AskText(title: title, label: label, body: body, ok: ok, danger: danger));

class _AskText extends StatefulWidget {
  final String title;
  final String label;
  final String? body;
  final String ok;
  final bool danger;
  const _AskText({required this.title, required this.label, required this.body, required this.ok, required this.danger});

  @override
  State<_AskText> createState() => _AskTextState();
}

class _AskTextState extends State<_AskText> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (widget.body != null) ...[Text(widget.body!), const SizedBox(height: 12)],
          TextField(controller: _c, minLines: 1, maxLines: 3, decoration: InputDecoration(labelText: widget.label)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(
            style: widget.danger ? FilledButton.styleFrom(backgroundColor: AdminColors.danger) : null,
            onPressed: () => Navigator.pop(context, _c.text.trim()),
            child: Text(widget.ok),
          ),
        ],
      );
}

/// يقرأ رقماً من خانة. الفارغ والخطأ وما خرج عن الحدود يعرض رسالة ويعيد null (لا يُرسل صفراً بدلاً منه).
num? readNumber(BuildContext context, String label, String text, {num min = 0, num max = 100000000, bool decimal = false}) {
  final (v, error) = ControlField(key: '', label: label, type: decimal ? 'number' : 'int', min: min, max: max).parse(text);
  if (error == null) return v as num;
  showMsg(context, '$label: $error', error: true);
  return null;
}

/// تأكيد منح أو خصم عملات يذكر الاسم والعدد.
Future<bool> confirmCoins(BuildContext context, Map<String, dynamic> user, int coins, String reason) => confirm(
      context,
      coins > 0 ? 'منح عملات' : 'خصم عملات',
      '${coins > 0 ? 'منح' : 'خصم'} ${fmtNum(coins.abs())} عملة ${coins > 0 ? 'لـ' : 'من'} «${userName(user)}»؟${reason.isEmpty ? '' : '\nالسبب: $reason'}',
      ok: coins > 0 ? 'منح' : 'خصم',
      danger: coins < 0,
    );

const _countryNames = {
  'SA': 'السعودية', 'AE': 'الإمارات', 'KW': 'الكويت', 'QA': 'قطر', 'BH': 'البحرين', 'OM': 'عُمان',
  'YE': 'اليمن', 'EG': 'مصر', 'JO': 'الأردن', 'SY': 'سوريا', 'IQ': 'العراق', 'LB': 'لبنان',
  'PS': 'فلسطين', 'SD': 'السودان', 'MA': 'المغرب', 'DZ': 'الجزائر', 'TN': 'تونس', 'LY': 'ليبيا',
  'TR': 'تركيا', 'PK': 'باكستان', 'IN': 'الهند', 'BD': 'بنغلاديش', 'PH': 'الفلبين', 'ID': 'إندونيسيا',
  'US': 'أمريكا', 'GB': 'بريطانيا',
};

class _DeviceCard extends StatelessWidget {
  final Map<String, dynamic> user;
  const _DeviceCard({required this.user});

  Widget _liveRow(Map<String, dynamic> live) {
    final on = live['sharing'] == true;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: (on ? AdminColors.primary : AdminColors.muted).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(on ? Icons.my_location_rounded : Icons.location_disabled_rounded,
              color: on ? AdminColors.primary : AdminColors.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              on
                  ? 'يشارك موقعه المباشر • آخر تحديث ${fmtDate(live['at'])}${live['speed'] != null ? ' • ${live['speed']} كم/س' : ''}'
                  : 'أوقف مشاركة الموقع • ${fmtDate(live['stoppedAt'] ?? live['at'])}',
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
          TextButton(
            onPressed: () => launchUrl(
              Uri.parse('https://www.google.com/maps/search/?api=1&query=${live['lat']},${live['lng']}'),
              mode: LaunchMode.externalApplication,
            ),
            child: const Text('الخريطة'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = user['device'] is Map ? Map<String, dynamic>.from(user['device'] as Map) : const <String, dynamic>{};
    final loc = user['location'] is Map ? Map<String, dynamic>.from(user['location'] as Map) : const <String, dynamic>{};
    final iso = user['country']?.toString() ?? '';
    final platform = d['platform']?.toString() ?? '';
    Widget row(IconData icon, String label, String value) => ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon, color: AdminColors.primary),
          title: Text(label, style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
          subtitle: Text(value.isEmpty ? 'غير متوفر' : value,
              style: const TextStyle(color: AdminColors.ink, fontWeight: FontWeight.w700)),
        );
    final lat = loc['lat'];
    final lng = loc['lng'];
    final place = [loc['district'], loc['city'], loc['country']]
        .map((e) => e?.toString() ?? '')
        .where((e) => e.isNotEmpty)
        .join('، ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            row(Icons.public_rounded, 'الدولة (من رقم الجوال)',
                iso.isEmpty ? '' : '${flagOf(iso)} ${_countryNames[iso] ?? iso}'),
            row(platform == 'ios' ? Icons.phone_iphone_rounded : Icons.phone_android_rounded, 'نوع الجوال',
                '${d['brand'] ?? ''} ${d['model'] ?? ''}'.trim()),
            row(Icons.settings_cell_rounded, 'النظام وإصدار التطبيق',
                [d['osVersion'], d['appVersion'] == null ? null : 'التطبيق ${d['appVersion']}']
                    .where((e) => e != null && e.toString().isNotEmpty)
                    .join(' • ')),
            row(Icons.location_on_rounded, 'آخر موقع محفوظ', place.isEmpty && lat != null ? '$lat, $lng' : place),
            if (lat is num && lng is num)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton.icon(
                  onPressed: () => launchUrl(
                    Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng'),
                    mode: LaunchMode.externalApplication,
                  ),
                  icon: const Icon(Icons.map_rounded),
                  label: Text('فتح في الخرائط • ${fmtDate(loc['updatedAt'])}'),
                ),
              ),
            if (user['liveLocation'] is Map) _liveRow(Map<String, dynamic>.from(user['liveLocation'] as Map)),
            if (user['lastSeenAt'] != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('آخر نشاط: ${fmtDate(user['lastSeenAt'])}',
                    style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
              ),
          ],
        ),
      ),
    );
  }
}


/// ترقية مستخدم عادي لمشرف: يدخل من تطبيق المستخدمين بنفس حسابه وتظهر له الصلاحيات الممنوحة فقط.
class ModeratorEditPage extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> user;
  const ModeratorEditPage({super.key, required this.session, required this.user});

  @override
  State<ModeratorEditPage> createState() => _ModeratorEditPageState();
}

class _ModeratorEditPageState extends State<ModeratorEditPage> {
  static const _presets = {
    'مشرف دعم': ['support.chat', 'users.view', 'users.phone', 'requests.view'],
    'مشرف محتوى': ['listings.view', 'listings.manage', 'reports.view', 'reports.manage', 'comments.moderate', 'comments.delete', 'users.view', 'users.ban', 'users.names'],
    'مراجع توثيق': ['kyc.view', 'kyc.review', 'partners.view', 'partners.manage', 'users.view'],
    'مراقب (عرض فقط)': ['listings.view', 'reports.view', 'support.view', 'kyc.view', 'partners.view', 'users.view'],
  };

  List<Map<String, dynamic>> _grantable = const [];
  late final Set<String> _perms = {
    ...(((widget.user['moderator'] as Map?)?['permissions'] as List?) ?? const []).map((e) => e.toString()),
  };
  late final TextEditingController _title =
      TextEditingController(text: (widget.user['moderator'] as Map?)?['title']?.toString() ?? 'مشرف');
  late bool _showBadge = (widget.user['moderator'] as Map?)?['showBadge'] != false;
  String? _error;
  bool _busy = false;
  List<Map<String, dynamic>> _roles = const [];
  late final Map<String, dynamic> _mod = asMap(widget.user['moderator']);
  late String _roleId = '${_mod['roleId'] ?? ''}';
  late final AccessLimits _limits = AccessLimits.from(_mod);
  late final String _before = _snapshot;

  /// بصمة الحقول لمعرفة وجود تغيير غير محفوظ.
  String get _snapshot => '${_title.text.trim()}|$_roleId|$_showBadge|${(_perms.toList()..sort()).join(',')}';
  Set<String> get _allowed {
    final all = {for (final g in _grantable) '${g['key']}'};
    final mine = grantablePermissions(widget.session);
    return mine.isEmpty ? all : all.intersection(mine);
  }

  int get _changes => (_snapshot != _before ? 1 : 0) + _limits.changes;

  @override
  void initState() {
    super.initState();
    _before;
    _title.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _limits.dispose();
    _title.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await widget.session.guard(() => widget.session.api.get('/api/admin/moderators'));
      final roles = await loadRoles(widget.session);
      if (!mounted) return;
      setState(() {
        _grantable = asMapList(d['grantable']);
        _roles = roles;
      });
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    }
  }

  Future<void> _save({bool remove = false}) async {
    if (!remove && _limits.error != null) return showMsg(context, _limits.error!, error: true);
    if (remove && !await confirm(context, 'إلغاء الإشراف', 'سيفقد «${userName(widget.user)}» كل صلاحيات الإشراف. متابعة؟', ok: 'إلغاء الإشراف', danger: true)) return;
    if (!mounted) return;
    if (!remove && _roleId.isEmpty && _perms.isEmpty) {
      showMsg(context, 'اختر صلاحية واحدة على الأقل', error: true);
      return;
    }
    setState(() => _busy = true);
    final id = widget.user['userId'];
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put(
        '/api/admin/users/$id/moderator',
        remove
            ? {'active': false}
            : {
                'title': _title.text.trim(),
                // roleId فارغ صراحة يفك ارتباط الحساب بدوره السابق.
                if (_roleId.isNotEmpty) 'roleId': _roleId else ...{'permissions': _perms.toList(), if ('${_mod['roleId'] ?? ''}'.isNotEmpty) 'roleId': null},
                'showBadge': _showBadge,
                ..._limits.body(),
              },
      ),
      success: remove ? 'تم إلغاء الإشراف' : 'تم حفظ صلاحيات المشرف',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final isMod = widget.user['moderator'] is Map;
    return UnsavedScope(
      count: _changes,
      onDiscard: () {},
      child: Scaffold(
      appBar: AppBar(title: Text('مشرف: ${widget.user['name'] ?? ''}')),
      body: _grantable.isEmpty
          ? Center(child: _error == null ? const CircularProgressIndicator() : ErrorView(_error!, onRetry: _load))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'يدخل المشرف من تطبيق المستخدمين بنفس رقمه وكلمة مروره، وتظهر له «لوحة الإشراف» بالصلاحيات المختارة فقط. '
                  'تستطيع منح الصلاحيات التي تملكها فقط، وصلاحية «إدارة المسؤولين» يمنحها المالك وحده.',
                  style: TextStyle(color: AdminColors.muted, height: 1.6),
                ),
                const SizedBox(height: 14),
                TextField(controller: _title, decoration: const InputDecoration(labelText: 'المسمى (يظهر للمشرف)')),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final pr in _presets.entries)
                      ActionChip(
                        label: Text(pr.key),
                        onPressed: () => setState(() {
                          _title.text = pr.key;
                          _perms
                            ..clear()
                            ..addAll(pr.value.where((k) => _grantable.any((g) => g['key'] == k)));
                        }),
                      ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.shield_rounded, color: AdminColors.gold),
                  title: const Text('إظهار شارة المشرف في بروفايله'),
                  subtitle: const Text('يستطيع المشرف أيضاً إخفاءها من لوحة الإشراف'),
                  value: _showBadge,
                  onChanged: (v) => setState(() => _showBadge = v),
                ),
                if (_roles.isNotEmpty) ...[
                  const SectionHeader('الدور'),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    ChoiceChip(label: const Text('صلاحيات يدوية'), selected: _roleId.isEmpty, onSelected: (_) => setState(() => _roleId = '')),
                    for (final r in _roles)
                      ChoiceChip(
                        avatar: const Icon(Icons.badge_rounded, size: 16),
                        label: Text('${r['name']}'),
                        selected: _roleId == '${r['id']}',
                        onSelected: (_) => setState(() => _roleId = '${r['id']}'),
                      ),
                  ]),
                ],
                AccessLimitsFields(session: widget.session, value: _limits, onChanged: () => setState(() {})),
                const SectionHeader('الصلاحيات'),
                if (_roleId.isNotEmpty)
                  const Text('صلاحياته من الدور المختار، وتتغير تلقائياً عند تعديل الدور.', style: TextStyle(color: AdminColors.muted))
                else
                PermissionGroupsEditor(
                  allowed: _allowed,
                  labels: {for (final g in _grantable) g['key'].toString(): g['label']?.toString() ?? g['key'].toString()},
                  selected: _perms,
                  onChanged: () => setState(() {}),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _busy ? null : () => _save(),
                  icon: const Icon(Icons.save_rounded),
                  label: Text(isMod ? 'حفظ التعديلات' : 'ترقية لمشرف'),
                ),
                if (isMod) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: AdminColors.danger),
                    onPressed: _busy ? null : () => _save(remove: true),
                    icon: const Icon(Icons.remove_moderator_rounded),
                    label: const Text('إلغاء الإشراف'),
                  ),
                ],
              ],
            ),
      ),
    );
  }
}

/// طلبات تغيير الأسماء: لا يتغير اسم أي مستخدم إلا بعد الموافقة هنا.
class NameRequestsPage extends StatelessWidget {
  final AdminSession session;
  const NameRequestsPage({super.key, required this.session});

  Future<void> _decide(BuildContext context, Map<String, dynamic> r, bool approve, VoidCallback reload) async {
    String note = '';
    if (!approve) {
      final r2 = await askText(context, 'رفض الاسم «${r['name']}»', label: 'السبب (يصل للمستخدم)', ok: 'رفض', danger: true);
      if (r2 == null || !context.mounted) return;
      note = r2;
    }
    final done = await runAction(
      context,
      session,
      () => session.api.post('/api/admin/users/${r['userId']}/name-request', {'approve': approve, 'note': note}),
      success: approve ? 'تم اعتماد الاسم' : 'تم رفض الاسم واسترداد الرسوم',
    );
    if (done) reload();
  }

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      cacheKey: () => '/api/admin/name-requests',
      load: () => session.api.get('/api/admin/name-requests'),
      builder: (context, d, reload) {
        final list = asMapList(d['requests']);
        if (list.isEmpty) return const EmptyView('لا توجد طلبات تغيير أسماء', icon: Icons.badge_outlined);
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          itemBuilder: (_, i) {
            final r = list[i];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('«${r['currentName']}» ← «${r['name']}»',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 4),
                    Text('${ltr(r['phone'])}  •  ${fmtDate(r['at'])}',
                        style: const TextStyle(color: AdminColors.muted)),
                    if ((r['fee'] as num? ?? 0) > 0) Text('الرسوم المدفوعة: ${fmtNum(r['fee'])} عملة', style: const TextStyle(color: AdminColors.gold)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ActionButton(label: 'اعتماد', onPressed: () => _decide(context, r, true, reload)),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ActionButton(label: 'رفض', outlined: true, danger: true, onPressed: () => _decide(context, r, false, reload)),
                        ),
                      ],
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


/// تعديل كل بيانات المستخدم: الاسم، الجنس، الدولة، المدينة، النبذة، الصور، العمل، الخصوصية، ورقم الجوال.
const _audience = {'everyone': 'الجميع', 'followers': 'المتابعون والأصدقاء', 'friends': 'الأصدقاء فقط', 'nobody': 'لا أحد'};
const _privacyFields = {
  'follow': 'من يتابعه', 'friend': 'من يرسل له طلب صداقة', 'message': 'من يراسله مباشرة', 'poke': 'من ينكزه', //
  'details': 'من يرى بيانات ملفه', 'followers': 'من يرى متابعيه', 'following': 'من يرى من يتابعهم', 'stats': 'من يرى عدد مبيعاته', //
};

class UserEditPage extends StatefulWidget {
  final AdminSession session;
  final String userId;
  const UserEditPage({super.key, required this.session, required this.userId});

  @override
  State<UserEditPage> createState() => _UserEditPageState();
}

class _UserEditPageState extends State<UserEditPage> {
  Map<String, dynamic>? _u;
  bool _canEdit = false;
  bool _canPhone = false;
  bool _busy = false;
  String? _error;
  final _c = <String, TextEditingController>{};
  String _gender = '';
  String _country = 'SA';
  String _avatar = '';
  String _cover = '';
  bool _hideOnline = false;
  Map<String, dynamic> _privacy = const {};
  final _phone = TextEditingController();

  TextEditingController _t(String k) => _c.putIfAbsent(k, () => TextEditingController());

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _phone.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await widget.session.guard(() => widget.session.api.get('/api/admin/users/${widget.userId}/profile'));
      if (!mounted) return;
      final u = asMap(d['user']);
      final det = asMap(u['details']);
      setState(() {
        _u = u;
        _canEdit = d['canEdit'] == true;
        _canPhone = d['canEditPhone'] == true;
        _t('name').text = '${u['name'] ?? ''}';
        _t('bio').text = '${u['bio'] ?? ''}';
        _t('city').text = '${u['city'] ?? ''}';
        for (final k in const ['occupation', 'workplace', 'specialty', 'region', 'district']) {
          _t(k).text = '${det[k] ?? ''}';
        }
        _gender = '${u['gender'] ?? ''}';
        _country = '${u['country'] ?? 'SA'}';
        _avatar = '${u['avatarUrl'] ?? ''}';
        _cover = '${u['coverUrl'] ?? ''}';
        _hideOnline = u['hideOnline'] == true;
        _privacy = asMap(d['privacy']);
        _phone.text = '${u['phone'] ?? ''}';
        _saved = _body();
        for (final c in _c.values) {
          c.addListener(_touch);
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    }
  }

  void _touch() => setState(() {});

  Map<String, dynamic> _saved = const {};
  Map<String, dynamic> _body() => {
        'name': _t('name').text.trim(),
        'gender': _gender,
        'country': _country,
        'bio': _t('bio').text.trim(),
        'city': _t('city').text.trim(),
        'avatarUrl': _avatar,
        'coverUrl': _cover,
        'hideOnline': _hideOnline,
        if (_privacy.isNotEmpty) 'privacy': _privacy,
        'details': {for (final k in const ['occupation', 'workplace', 'specialty', 'region', 'district']) k: _t(k).text.trim(), 'city': _t('city').text.trim()},
      };

  /// المتغير فقط (بيانات العمل والعنوان وحدة واحدة عند السيرفر).
  Map<String, dynamic> get _changed => {
        for (final e in _body().entries)
          if ('${_saved[e.key]}' != '${e.value}') e.key: e.value,
      };

  Future<void> _save() async {
    final body = _changed;
    if (body.isEmpty) return Navigator.pop(context, false);
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.patch('/api/admin/users/${widget.userId}/profile', body),
      success: 'تم حفظ بيانات المستخدم',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _savePhone() async {
    final p = _phone.text.trim();
    if (p.isEmpty) return;
    if (!await confirm(context, 'تغيير رقم الجوال؟', 'سيدخل المستخدم بالرقم الجديد $p ويبقى حسابه وبياناته كما هي. يُطلب تأكيد كلمة مرورك.')) return;
    if (!mounted) return;
    await runAction(context, widget.session, () => widget.session.api.patch('/api/admin/users/${widget.userId}/phone', {'phone': p, 'country': _country}), success: 'تم تغيير رقم الجوال');
  }

  @override
  Widget build(BuildContext context) {
    final u = _u;
    return UnsavedScope(
      count: u == null || !_canEdit ? 0 : _changed.length,
      onDiscard: () {},
      child: Scaffold(
      appBar: AppBar(title: Text(u == null ? 'تعديل المستخدم' : 'تعديل: ${u['name'] ?? ''}')),
      bottomNavigationBar: u == null || !_canEdit
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                child: FilledButton.icon(onPressed: _busy ? null : _save, icon: const Icon(Icons.save_rounded), label: const Text('حفظ كل التعديلات')),
              ),
            ),
      body: u == null
          ? Center(child: _error != null ? ErrorView(_error!, onRetry: _load) : const CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
              children: [
                if (_canEdit) ...[
                  if (!widget.session.can('users.edit')) const Text('تستطيع تعديل الأقسام الظاهرة فقط حسب صلاحياتك.', style: TextStyle(color: AdminColors.muted)),
                  if (widget.session.can('users.edit'))
                  SectionCard(title: 'البيانات الأساسية', icon: Icons.person_rounded, children: [
                    TextField(controller: _t('name'), maxLength: 40, decoration: const InputDecoration(labelText: 'الاسم (يُعتمد مباشرة)')),
                    const Text('الجنس', style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'male', label: Text('ذكر'), icon: Icon(Icons.male_rounded)),
                        ButtonSegment(value: 'female', label: Text('أنثى'), icon: Icon(Icons.female_rounded)),
                        ButtonSegment(value: '', label: Text('غير محدد')),
                      ],
                      selected: {_gender},
                      onSelectionChanged: (v) => setState(() => _gender = v.first),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _countryNames.containsKey(_country) ? _country : 'SA',
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'الدولة'),
                      items: [for (final e in _countryNames.entries) DropdownMenuItem(value: e.key, child: FlagName(e.key, e.value))],
                      onChanged: (v) => setState(() => _country = v ?? 'SA'),
                    ),
                    const SizedBox(height: 10),
                  ]),
                  if (widget.session.can('users.bio'))
                  SectionCard(title: 'النبذة', icon: Icons.notes_rounded, children: [
                    TextField(controller: _t('bio'), maxLength: 300, maxLines: 3, decoration: const InputDecoration(labelText: 'النبذة')),
                  ]),
                  if (widget.session.can('users.bio'))
                  SectionCard(title: 'العنوان', icon: Icons.location_on_rounded, children: [
                    TextField(controller: _t('region'), decoration: const InputDecoration(labelText: 'المنطقة')),
                    const SizedBox(height: 8),
                    TextField(controller: _t('city'), decoration: const InputDecoration(labelText: 'المدينة')),
                    const SizedBox(height: 8),
                    TextField(controller: _t('district'), decoration: const InputDecoration(labelText: 'الحي')),
                  ]),
                  if (widget.session.can('users.bio'))
                  SectionCard(title: 'العمل والتعليم', icon: Icons.work_rounded, children: [
                    TextField(controller: _t('occupation'), decoration: const InputDecoration(labelText: 'المهنة')),
                    const SizedBox(height: 8),
                    TextField(controller: _t('workplace'), decoration: const InputDecoration(labelText: 'جهة العمل')),
                    const SizedBox(height: 8),
                    TextField(controller: _t('specialty'), decoration: const InputDecoration(labelText: 'التخصص')),
                  ]),
                  if (widget.session.can('users.photos'))
                  SectionCard(title: 'الصور', icon: Icons.image_rounded, children: [
                    MediaField(session: widget.session, label: 'الصورة الشخصية', square: true, value: _avatar, onChanged: (v) => setState(() => _avatar = v)),
                    MediaField(session: widget.session, label: 'صورة الغلاف', value: _cover, onChanged: (v) => setState(() => _cover = v)),
                  ]),
                  if (widget.session.can('users.privacy'))
                  SectionCard(title: 'الخصوصية', icon: Icons.lock_rounded, children: [
                    for (final e in _privacyFields.entries)
                      if (_privacy.containsKey(e.key)) ...[
                        DropdownButtonFormField<String>(
                          initialValue: _audience.containsKey('${_privacy[e.key]}') ? '${_privacy[e.key]}' : null,
                          isExpanded: true,
                          decoration: InputDecoration(labelText: e.value),
                          items: [
                            for (final a in _audience.entries)
                              if (!const ['follow', 'friend'].contains(e.key) || const ['everyone', 'nobody'].contains(a.key)) DropdownMenuItem(value: a.key, child: Text(a.value)),
                          ],
                          onChanged: (v) => setState(() => _privacy = {..._privacy, e.key: v}),
                        ),
                        const SizedBox(height: 8),
                      ],
                    if (_privacy['readReceipts'] is bool)
                      SwitchListTile(contentPadding: EdgeInsets.zero, value: _privacy['readReceipts'] == true, onChanged: (v) => setState(() => _privacy = {..._privacy, 'readReceipts': v}), title: const Text('علامات قراءة الرسائل')),
                    SwitchListTile(contentPadding: EdgeInsets.zero, value: _hideOnline, onChanged: (v) => setState(() => _hideOnline = v), title: const Text('إخفاء حالة «متصل الآن»')),
                  ]),
                ],
                if (_canPhone)
                  SectionCard(
                    title: 'رقم الجوال (حساس)',
                    icon: Icons.phone_iphone_rounded,
                    color: AdminColors.danger,
                    children: [
                      TextField(controller: _phone, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'الرقم الجديد', hintText: '05xxxxxxxx أو +9665...')),
                      const SizedBox(height: 8),
                      ActionButton(label: 'تغيير الرقم', icon: Icons.swap_horiz_rounded, outlined: true, onPressed: _savePhone),
                    ],
                  ),
                if (!_canEdit && !_canPhone) const EmptyView('لا تملك صلاحية تعديل بيانات المستخدمين', icon: Icons.lock_outline_rounded),
              ],
            ),
      ),
    );
  }
}
