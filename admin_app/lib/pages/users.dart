import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../session.dart';
import '../ui.dart';
import 'admins.dart' show PermissionGroupsEditor;
import 'storage.dart' show MediaField;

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
  bool _bannedOnly = false;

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
                        icon: const Icon(Icons.arrow_back_rounded), onPressed: _apply),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: const Text('المحظورون'),
                selected: _bannedOnly,
                onSelected: (v) {
                  setState(() => _bannedOnly = v);
                  _loaderKey.currentState?.reload();
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: Loader(
            key: _loaderKey,
            session: s,
            load: () => s.api.get(
                '/api/admin/users?limit=200&q=${Uri.encodeQueryComponent(_q)}${_bannedOnly ? '&filter=banned' : ''}'),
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
                        child: Icon(banned ? Icons.block_rounded : Icons.person_rounded,
                            color: banned ? AdminColors.danger : AdminColors.primary),
                      ),
                      title: Text(name),
                      subtitle: Text(
                          [
                            '${u['phone']}',
                            if (u['premiumId'] is Map) 'ID ${(u['premiumId'] as Map)['id']} ★' else if (u['publicId'] != null) 'ID ${u['publicId']}',
                            '${flagOf(u['country'])} ${u['country'] ?? ''}',
                            if (u['device'] is Map) '${(u['device'] as Map)['brand'] ?? ''} ${(u['device'] as Map)['model'] ?? ''}'.trim(),
                          ].where((e) => e.trim().isNotEmpty).join(' • '),
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.right),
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
                          builder: (_) => UserSheet(session: s, user: u),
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
  const UserSheet({super.key, required this.session, required this.user});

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
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('حظر المستخدم'),
          content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(labelText: 'سبب الحظر'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AdminColors.danger),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حظر'),
            ),
          ],
        ),
      );
      reason = ctrl.text;
      ctrl.dispose();
      if (ok != true) return;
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
    final amount = int.tryParse(coinsCtrl.text.trim());
    if (amount == null || amount <= 0) {
      showMsg(context, 'أدخل عدد عملات صحيحاً', error: true);
      return;
    }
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
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 16, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text((u['name']?.toString() ?? '').isEmpty ? 'بدون اسم' : u['name'].toString(),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            SelectableText('${u['phone']}  •  $_id', textDirection: TextDirection.ltr),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Pill('الرصيد: ${fmtNum(u['balance'])}', color: AdminColors.gold),
                Pill('طلبات شراء: ${fmtNum(u['purchaseRequests'])}', color: AdminColors.info),
                Pill('طلبات شحن: ${fmtNum(u['shippingRequests'])}'),
                Pill('انضم: ${fmtDate(u['createdAt'])}', color: AdminColors.muted),
                Pill(u['hasPassword'] == true ? 'لديه كلمة مرور' : 'دخول برمز SMS فقط', color: AdminColors.info),
                if (banned) Pill('محظور: ${u['bannedReason'] ?? ''}', color: AdminColors.danger),
              ],
            ),
            if (s.can('users.edit') || s.can('users.phoneEdit')) ...[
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
            const SectionHeader('الجهاز والموقع'),
            _DeviceCard(user: u),
            if (s.can('admins.manage')) ...[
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
            if (s.can('users.ban')) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: banned ? AdminColors.primary : AdminColors.danger),
                onPressed: _toggleBan,
                icon: Icon(banned ? Icons.lock_open_rounded : Icons.block_rounded),
                label: Text(banned ? 'فك الحظر' : 'حظر المستخدم'),
              ),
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
                    child: FilledButton.icon(
                      onPressed: () => _grant(1),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('منح'),
                    ),
                  ),
                  if (s.can('coins.grant') && s.can('coins.deduct')) const SizedBox(width: 8),
                  if (s.can('coins.deduct'))
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _grant(-1),
                      icon: const Icon(Icons.remove_rounded),
                      label: const Text('خصم'),
                    ),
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
              OutlinedButton.icon(
                onPressed: _notify,
                icon: const Icon(Icons.send_rounded),
                label: const Text('إرسال للمستخدم'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}


/// علم الدولة من رمزها (SA → 🇸🇦).
String flagOf(Object? iso) {
  final c = iso?.toString().toUpperCase() ?? '';
  if (!RegExp(r'^[A-Z]{2}$').hasMatch(c)) return '';
  return String.fromCharCodes(c.codeUnits.map((u) => 0x1F1E6 + u - 65));
}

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
    'مشرف محتوى': ['listings.manage', 'reports.manage', 'comments.moderate', 'users.view', 'users.ban', 'users.names'],
    'مراجع توثيق': ['kyc.review', 'partners.manage', 'users.view'],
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await widget.session.guard(() => widget.session.api.get('/api/admin/moderators'));
      if (!mounted) return;
      setState(() => _grantable = (d['grantable'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList());
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    }
  }

  Future<void> _save({bool remove = false}) async {
    if (!remove && _perms.isEmpty) {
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
            : {'title': _title.text.trim(), 'permissions': _perms.toList(), 'showBadge': _showBadge},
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
    return Scaffold(
      appBar: AppBar(title: Text('مشرف: ${widget.user['name'] ?? ''}')),
      body: _grantable.isEmpty
          ? Center(child: _error == null ? const CircularProgressIndicator() : Text(_error!))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'يدخل المشرف من تطبيق المستخدمين بنفس رقمه وكلمة مروره، وتظهر له «لوحة الإشراف» بالصلاحيات المختارة فقط. '
                  'صلاحيات الإدارة العليا (الإعدادات، المظهر، المسؤولون، العملات، المدفوعات، السجل) لا تُمنح للمشرفين.',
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
                const SectionHeader('الصلاحيات'),
                PermissionGroupsEditor(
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
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('رفض الاسم'),
          content: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'السبب (يصل للمستخدم)')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('رفض')),
          ],
        ),
      );
      note = ctrl.text.trim();
      ctrl.dispose();
      if (ok != true || !context.mounted) return;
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
                    Text('${r['phone'] ?? ''}  •  ${fmtDate(r['at'])}', textDirection: TextDirection.ltr,
                        style: const TextStyle(color: AdminColors.muted)),
                    if ((r['fee'] as num? ?? 0) > 0) Text('الرسوم المدفوعة: ${r['fee']} قطعة', style: const TextStyle(color: AdminColors.gold)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            onPressed: () => _decide(context, r, true, reload),
                            child: const Text('اعتماد'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(foregroundColor: AdminColors.danger),
                            onPressed: () => _decide(context, r, false, reload),
                            child: const Text('رفض'),
                          ),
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
        _phone.text = '${u['phone'] ?? ''}';
      });
    } catch (e) {
      setState(() => _error = adminError(e));
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.patch('/api/admin/users/${widget.userId}/profile', {
        'name': _t('name').text.trim(),
        'gender': _gender,
        'country': _country,
        'bio': _t('bio').text.trim(),
        'city': _t('city').text.trim(),
        'avatarUrl': _avatar,
        'coverUrl': _cover,
        'hideOnline': _hideOnline,
        'details': {for (final k in const ['occupation', 'workplace', 'specialty', 'region', 'district']) k: _t(k).text.trim(), 'city': _t('city').text.trim()},
      }),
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
    return Scaffold(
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
          ? Center(child: _error != null ? Text(_error!, style: const TextStyle(color: AdminColors.danger)) : const CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
              children: [
                if (_canEdit) ...[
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
                      items: [for (final e in _countryNames.entries) DropdownMenuItem(value: e.key, child: Text('${flagOf(e.key)} ${e.value}'))],
                      onChanged: (v) => setState(() => _country = v ?? 'SA'),
                    ),
                    const SizedBox(height: 10),
                    TextField(controller: _t('bio'), maxLength: 300, maxLines: 3, decoration: const InputDecoration(labelText: 'النبذة')),
                  ]),
                  SectionCard(title: 'العنوان', icon: Icons.location_on_rounded, children: [
                    TextField(controller: _t('region'), decoration: const InputDecoration(labelText: 'المنطقة')),
                    const SizedBox(height: 8),
                    TextField(controller: _t('city'), decoration: const InputDecoration(labelText: 'المدينة')),
                    const SizedBox(height: 8),
                    TextField(controller: _t('district'), decoration: const InputDecoration(labelText: 'الحي')),
                  ]),
                  SectionCard(title: 'العمل والتعليم', icon: Icons.work_rounded, children: [
                    TextField(controller: _t('occupation'), decoration: const InputDecoration(labelText: 'المهنة')),
                    const SizedBox(height: 8),
                    TextField(controller: _t('workplace'), decoration: const InputDecoration(labelText: 'جهة العمل')),
                    const SizedBox(height: 8),
                    TextField(controller: _t('specialty'), decoration: const InputDecoration(labelText: 'التخصص')),
                  ]),
                  SectionCard(title: 'الصور', icon: Icons.image_rounded, children: [
                    MediaField(session: widget.session, label: 'الصورة الشخصية', square: true, value: _avatar, onChanged: (v) => setState(() => _avatar = v)),
                    MediaField(session: widget.session, label: 'صورة الغلاف', value: _cover, onChanged: (v) => setState(() => _cover = v)),
                  ]),
                  SectionCard(title: 'الخصوصية', icon: Icons.lock_rounded, children: [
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
                      OutlinedButton.icon(onPressed: _savePhone, icon: const Icon(Icons.swap_horiz_rounded), label: const Text('تغيير الرقم')),
                    ],
                  ),
                if (!_canEdit && !_canPhone) const EmptyView('لا تملك صلاحية تعديل بيانات المستخدمين', icon: Icons.lock_outline_rounded),
              ],
            ),
    );
  }
}
