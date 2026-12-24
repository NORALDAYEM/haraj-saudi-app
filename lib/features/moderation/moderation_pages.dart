import 'dart:async';

import 'package:flutter/material.dart' hide AlertDialog, showDialog, showModalBottomSheet;

import 'package:haraj_admin/sections.dart' as admin;
import 'package:haraj_admin/session.dart' as admin;
import 'package:haraj_admin/ui.dart' as admin show buildAdminTheme;

import '../../core/api_client.dart';
import '../../core/popup_look.dart';
import '../../main.dart';
import '../media.dart';
import '../shared/app_refresh.dart';
import '../ui_kit.dart';

/// لوحة الإشراف داخل تطبيق المستخدمين: للمستخدمين الذين رقّتهم الإدارة العليا لمشرفين.
/// يدخل المشرف بنفس حسابه، وتظهر له الصلاحيات الممنوحة فقط بنفس ثيم التطبيق.
class ModeratorHubPage extends StatefulWidget {
  final HarajState st;
  const ModeratorHubPage(this.st, {super.key});

  @override
  State<ModeratorHubPage> createState() => _ModeratorHubPageState();
}

class _ModSection {
  final String perm;
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget Function(HarajState st, Set<String> perms) page;
  const _ModSection(this.perm, this.icon, this.title, this.subtitle, this.page);
}

final _sections = <_ModSection>[
  _ModSection('support.chat', Icons.support_agent_rounded, 'الدعم الفني', 'رسائل المستخدمين المنتظرة والجارية',
      (st, _) => SupportQueuePage(st)),
  _ModSection('users.view', Icons.people_alt_rounded, 'المستخدمون', 'بحث وعرض البيانات والحظر',
      (st, perms) => UsersModPage(st, canBan: perms.contains('users.ban'))),
  _ModSection('comments.moderate', Icons.forum_rounded, 'التعليقات', 'إخفاء وحذف التعليقات المخالفة',
      (st, _) => CommentsModPage(st)),
  _ModSection('users.names', Icons.badge_rounded, 'طلبات تغيير الأسماء', 'لا يتغير أي اسم إلا بموافقتك',
      (st, _) => NameRequestsModPage(st)),
  _ModSection('reports.manage', Icons.flag_rounded, 'البلاغات والشكاوى', 'إعلانات مزيفة ومستخدمون مخالفون',
      (st, _) => ReportsModPage(st)),
  _ModSection('listings.manage', Icons.storefront_rounded, 'الإعلانات', 'إخفاء وإظهار الإعلانات المخالفة',
      (st, _) => ListingsModPage(st)),
  _ModSection('kyc.review', Icons.verified_user_rounded, 'توثيق الهوية', 'مراجعة الهوية والفيديو الحي',
      (st, _) => KycModPage(st)),
  _ModSection('partners.manage', Icons.business_center_rounded, 'حسابات الأعمال', 'السائقون والمعارض والتجار',
      (st, _) => PartnersModPage(st)),
  _ModSection('chats.monitor', Icons.visibility_rounded, 'مراقبة الدردشات', 'قراءة صامتة لحل مشاكل البيع والشحن',
      (st, _) => ChatsMonitorModPage(st)),
  _ModSection('notifications.send', Icons.campaign_rounded, 'إرسال إشعار', 'لكل المستخدمين أو لمستخدم محدد',
      (st, _) => NotifyModPage(st)),
  _ModSection('stats.view', Icons.insights_rounded, 'الإحصائيات', 'التثبيت والفتح والمتصلون الآن',
      (st, _) => StatsModPage(st)),
];

class _ModeratorHubPageState extends State<ModeratorHubPage> {
  Map<String, dynamic>? _me;
  Map<String, dynamic> _catalog = const {};
  Map<String, dynamic> _groupsRaw = const {};
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final data = await widget.st.api.get('/api/admin/me');
      if (!mounted) return;
      setState(() {
        _me = Map<String, dynamic>.from(data['admin'] as Map);
        _catalog = Map<String, dynamic>.from((data['permissionCatalog'] as Map?) ?? const {});
        _groupsRaw = Map<String, dynamic>.from((data['permissionGroups'] as Map?) ?? const {});
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  admin.AdminSession? _adminSession;

  /// جلسة أدوات الإدارة للمشرف بحسابه نفسه (السيرفر يتحقق من صلاحياته في كل طلب).
  admin.AdminSession _toolsSession(Map<String, dynamic> me, List<String> perms) {
    final s = _adminSession ??= admin.AdminSession(defaultBaseUrl: widget.st.api.baseUrl, staffPortal: true);
    s.api.token = widget.st.api.userToken;
    s.profile = admin.AdminProfile(
      username: me['username']?.toString() ?? '',
      role: 'moderator',
      roleLabel: me['roleLabel']?.toString() ?? 'مشرف',
      permissions: perms,
    );
    return s;
  }

  // أقسام تطبيق الإدارة التي لها صفحة مخصصة في لوحة الإشراف (لا نكررها).
  /// معرّفات أقسام الإدارة التي لها صفحة أصلية هنا. المعرّف ثابت ولو تغيّر عنوان القسم.
  static const _nativeIds = {
    'tickets', 'users', 'comments', 'names', 'reports', 'listings', 'kyc', 'partners', 'chats', 'push', 'stats', //
  };

  /// العناوين القديمة احتياطاً إن تغيّر المعرّف.
  static const _nativeTitles = {
    'الدعم الفني',
    'المستخدمون',
    'التعليقات',
    'طلبات تغيير الأسماء',
    'البلاغات والشكاوى',
    'الإعلانات والمزادات',
    'توثيق الهوية',
    'حسابات الأعمال والسائقون',
    'مراقبة الدردشات',
    'إشعارات الجوال',
    'التثبيت والمتصلون',
  };

  static const _groupIcons = {
    'لوحة التحكم والإحصائيات': Icons.insights_rounded,
    'المستخدمون': Icons.people_alt_rounded,
    'العملات والمدفوعات': Icons.account_balance_wallet_rounded,
    'الإعلانات والتعليقات': Icons.storefront_rounded,
    'الطلبات وحسابات الأعمال': Icons.local_shipping_rounded,
    'الدعم والبلاغات': Icons.support_agent_rounded,
    'المراقبة': Icons.monitor_heart_rounded,
    'التحكم بالتطبيق': Icons.tune_rounded,
    'الإدارة العليا': Icons.admin_panel_settings_rounded,
  };

  void _showMyPermissions(Set<String> perms, Map<String, List<String>> groups) {
    final p = context.palette;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.8,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text('صلاحياتي (${perms.length})', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: p.ink)),
            const SizedBox(height: 8),
            for (final g in groups.entries)
              if (g.value.any(perms.contains))
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Icon(_groupIcons[g.key] ?? Icons.folder_rounded, color: p.gold, size: 20),
                          const SizedBox(width: 6),
                          Expanded(child: Text(g.key, style: TextStyle(fontWeight: FontWeight.w900, color: p.ink))),
                        ]),
                        const SizedBox(height: 6),
                        // الممنوحة فقط: لا يظهر للمشرف ما ليس من صلاحياته.
                        for (final k in g.value.where(perms.contains))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(children: [
                              Icon(Icons.check_circle_rounded, size: 17, color: p.success),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(_catalog[k]?.toString() ?? k, style: TextStyle(color: p.ink, fontSize: 13)),
                              ),
                            ]),
                          ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _tile({required IconData icon, required String title, required String subtitle, required VoidCallback onTap, bool advanced = false}) {
    final p = context.palette;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: advanced ? [p.gold, Color.lerp(p.gold, Colors.black, 0.2)!] : [p.primaryLight, p.primary]),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(icon, color: Colors.white, size: 21),
                  ),
                  const Spacer(),
                  if (advanced)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: p.gold.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(8)),
                      child: Text('متقدم', style: TextStyle(color: p.gold, fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                ],
              ),
              const Spacer(),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(title, maxLines: 1, style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
              ),
              const SizedBox(height: 2),
              Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: p.muted)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final me = _me;
    final perms = <String>{...((me?['permissions'] as List?) ?? const []).map((e) => e.toString())};
    final groups = <String, List<String>>{
      for (final e in _groupsRaw.entries)
        e.key.toString(): [for (final x in (e.value as List? ?? const [])) x.toString()],
    };
    String groupOf(String perm) =>
        groups.entries.firstWhere((g) => g.value.contains(perm), orElse: () => const MapEntry('أخرى', [])).key;
    final native = _sections.where((s) => perms.contains(s.perm)).toList();
    // القسم المخصص للجوال يحل محل صفحة الإدارة لمن يملك صلاحيته الكاملة؛ وغيره (كالعرض فقط) يفتح صفحة الإدارة.
    final nativeTitles = {
      ..._nativeTitles,
      for (final g in admin.adminTree)
        for (final n in g.children)
          if (_nativeIds.contains(n.id)) n.title,
    }.where((t) => !admin.adminSections.any((s) => s.title == t && s.anyOf.any(perms.contains) && !s.anyOf.any((p) => native.any((x) => x.perm == p)))).toSet();
    final advanced = admin.adminSections
        .where((s) =>
            s.permission != null &&
            s.permission != '#owner' &&
            s.anyOf.any(perms.contains) &&
            !nativeTitles.contains(s.title))
        .toList();
    final groupOrder = [...groups.keys, 'أخرى'];
    return Scaffold(
      appBar: AppBar(title: const Text('لوحة الإشراف')),
      body: me == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : _ModError(message: _error!, onRetry: _load),
            )
          : AppRefresh(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: LinearGradient(colors: [p.primaryDark, p.primary]),
                      boxShadow: [BoxShadow(color: p.primary.withValues(alpha: 0.3), blurRadius: 16, offset: const Offset(0, 6))],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 26,
                              backgroundColor: p.gold.withValues(alpha: 0.25),
                              child: Icon(Icons.shield_rounded, color: p.gold, size: 28),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(me['name']?.toString() ?? widget.st.userName,
                                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white)),
                                  const SizedBox(height: 2),
                                  Text(me['roleLabel']?.toString() ?? 'مشرف',
                                      style: TextStyle(color: p.gold, fontWeight: FontWeight.w800)),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        FilledButton.tonalIcon(
                          onPressed: () => _showMyPermissions(perms, groups),
                          icon: const Icon(Icons.verified_user_rounded, size: 18),
                          label: Text('صلاحياتي (${perms.length})'),
                        ),
                        const SizedBox(height: 6),
                        // إظهار أو إخفاء شارة المشرف في البروفايل.
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('إظهار شارة المشرف في بروفايلي', style: TextStyle(color: Colors.white)),
                          subtitle: Text(
                            widget.st.moderator?['showBadge'] == false
                                ? 'الشارة مخفية عن المستخدمين'
                                : 'يرى المستخدمون «${me['roleLabel'] ?? 'مشرف'}» بجوار اسمك',
                            style: const TextStyle(color: Colors.white70),
                          ),
                          value: widget.st.moderator?['showBadge'] != false,
                          onChanged: (v) async {
                            try {
                              await widget.st.setModeratorBadgeVisible(v);
                              if (mounted) setState(() {});
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
                              }
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  if (native.isEmpty && advanced.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text('لا توجد أقسام إشراف متاحة لصلاحياتك حالياً.',
                          textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                    ),
                  for (final g in groupOrder) ...[
                    if (native.any((s) => groupOf(s.perm) == g) || advanced.any((s) => groupOf(s.anyOf.firstWhere(perms.contains)) == g)) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
                        child: Row(children: [
                          Icon(_groupIcons[g] ?? Icons.folder_rounded, color: p.gold, size: 20),
                          const SizedBox(width: 6),
                          Expanded(child: Text(g, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: p.ink))),
                        ]),
                      ),
                      GridView(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        // ارتفاع البطاقة يتبع حجم الخط لا عرض الشاشة، فلا يُقص الوصف.
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          mainAxisExtent: 84 + MediaQuery.textScalerOf(context).scale(48),
                        ),
                        children: [
                          for (final s in native.where((s) => groupOf(s.perm) == g))
                            _tile(
                              icon: s.icon,
                              title: s.title,
                              subtitle: s.subtitle,
                              onTap: () => Navigator.push(context, stateRoute(widget.st, () => s.page(widget.st, perms), look: 'staff')),
                            ),
                          for (final s in advanced.where((s) => groupOf(s.anyOf.firstWhere(perms.contains)) == g))
                            _tile(
                              icon: s.icon,
                              title: s.title,
                              subtitle: 'أداة الإدارة الكاملة',
                              advanced: true,
                              onTap: () {
                                final session = _toolsSession(me, perms.toList());
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => _AdminToolPage(session: session, section: s)),
                                );
                              },
                            ),
                        ],
                      ),
                    ],
                  ],
                ],
              ),
            ),
    );
  }
}

/// أداة من تطبيق الإدارة داخل تطبيق المستخدمين (لصلاحيات المشرف المتقدمة).
class _AdminToolPage extends StatelessWidget {
  final admin.AdminSession session;
  final admin.AdminSection section;
  const _AdminToolPage({required this.session, required this.section});

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: admin.buildAdminTheme(),
      child: Scaffold(
        appBar: AppBar(title: Text(section.title)),
        body: section.page(session),
      ),
    );
  }
}

// ─────────────────────────── أدوات مشتركة ───────────────────────────

class _ModError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ModError({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: onRetry, child: const Text('إعادة المحاولة')),
        ],
      ),
    );
  }
}

/// قائمة تُحمّل من السيرفر مع فلاتر بسيطة وسحب للتحديث.
class _ModList extends StatefulWidget {
  final HarajState st;
  final String title;
  final String Function(String filter, String query) path;
  final String listKey;
  final Map<String, String> filters;
  final bool searchable;
  final Widget Function(BuildContext context, Map<String, dynamic> item, VoidCallback reload) itemBuilder;
  const _ModList({
    required this.st,
    required this.title,
    required this.path,
    required this.listKey,
    required this.itemBuilder,
    this.filters = const {},
    this.searchable = false,
  });

  @override
  State<_ModList> createState() => _ModListState();
}

class _ModListState extends State<_ModList> {
  List<Map<String, dynamic>>? _items;
  String? _error;
  late String _filter = widget.filters.isEmpty ? '' : widget.filters.keys.first;
  final _q = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final data = await widget.st.api.get(widget.path(_filter, Uri.encodeQueryComponent(_q.text.trim())));
      final list = (data[widget.listKey] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (mounted) setState(() => _items = list);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          if (widget.searchable)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: TextField(
                controller: _q,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  hintText: 'بحث بالاسم أو الجوال أو العنوان',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onChanged: (_) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 450), _load);
                },
                onSubmitted: (_) => _load(),
              ),
            ),
          if (widget.filters.isNotEmpty)
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                children: [
                  for (final f in widget.filters.entries)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: ChoiceChip(
                        label: Text(f.value),
                        selected: _filter == f.key,
                        onSelected: (_) {
                          setState(() {
                            _filter = f.key;
                            _items = null;
                          });
                          _load();
                        },
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: items == null
                ? Center(
                    child: _error == null ? const CircularProgressIndicator() : _ModError(message: _error!, onRetry: _load))
                : AppRefresh(
                    onRefresh: _load,
                    child: items.isEmpty
                        ? ListView(children: [
                            const SizedBox(height: 120),
                            Icon(Icons.inbox_rounded, size: 56, color: p.muted),
                            const SizedBox(height: 8),
                            Text('لا توجد عناصر', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                          ])
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                            itemCount: items.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (context, i) => widget.itemBuilder(context, items[i], _load),
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}

Future<void> _run(BuildContext context, Future<void> Function() action, String done) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    messenger.showSnackBar(SnackBar(content: Text(done)));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
  }
}

Future<String?> _askText(BuildContext context, String title, {String hint = 'السبب (اختياري)'}) {
  final ctrl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(controller: ctrl, maxLines: 3, decoration: InputDecoration(hintText: hint)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('تأكيد')),
      ],
    ),
  );
}

/// مستندات التوثيق والجهات خاصة: تُعرض داخل التطبيق مع رمز دخول المشرف.
Future<void> _openMedia(BuildContext context, HarajState st, String url, {bool video = false}) async {
  if (url.isEmpty) return;
  final full = url.startsWith('/') ? '${st.api.baseUrl}$url' : url;
  final headers = {
    if ((st.sessionToken ?? '').isNotEmpty) 'Authorization': 'Bearer ${st.sessionToken}',
  };
  final isVideo = video || RegExp(r'\.(mp4|mov|webm)(\?|$)', caseSensitive: false).hasMatch(full);
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => isVideo
          ? VideoPlayerPage(url: full, headers: headers)
          : Scaffold(
              backgroundColor: Colors.black,
              appBar: AppBar(title: const Text('المستند')),
              body: InteractiveViewer(
                maxScale: 5,
                child: Center(
                  child: Image.network(
                    full,
                    headers: headers,
                    errorBuilder: (_, __, ___) => const Text('تعذر فتح الملف', style: TextStyle(color: Colors.white)),
                  ),
                ),
              ),
            ),
    ),
  );
}

String _shortDate(Object? iso) {
  final d = DateTime.tryParse(iso?.toString() ?? '')?.toLocal();
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}/${two(d.month)}/${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

class _StatusPill extends StatelessWidget {
  final String text;
  final Color color;
  const _StatusPill(this.text, this.color);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w800)),
      );
}

// ─────────────────────────── الدعم الفني ───────────────────────────

class SupportQueuePage extends StatelessWidget {
  final HarajState st;
  const SupportQueuePage(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return _ModList(
      st: st,
      title: 'الدعم الفني',
      listKey: 'tickets',
      filters: const {'active': 'الجارية', 'waiting': 'في الانتظار', 'mine': 'محادثاتي', 'closed': 'المغلقة'},
      path: (f, _) => '/api/admin/support?status=$f',
      itemBuilder: (context, t, reload) {
        final status = t['status']?.toString() ?? '';
        final last = t['lastMessage'] is Map ? (t['lastMessage'] as Map)['text']?.toString() ?? '' : '';
        final unread = (t['unread'] as num?)?.toInt() ?? 0;
        return Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: (status == 'waiting' ? p.gold : p.primary).withValues(alpha: 0.15),
              child: Icon(status == 'waiting' ? Icons.hourglass_top_rounded : Icons.support_agent_rounded,
                  color: status == 'waiting' ? p.gold : p.primary),
            ),
            title: Text('${t['number'] != null ? '#${t['number']} ' : ''}${t['userName'] ?? ''} · ${t['subject'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(last, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _StatusPill(
                  {'waiting': 'بانتظار مشرف', 'open': 'جارية', 'closed': 'مغلقة'}[status] ?? status,
                  status == 'waiting' ? p.gold : (status == 'closed' ? p.muted : p.success),
                ),
                if (unread > 0) ...[
                  const SizedBox(height: 4),
                  CircleAvatar(radius: 10, backgroundColor: p.danger, child: Text('$unread', style: const TextStyle(fontSize: 11, color: Colors.white))),
                ],
              ],
            ),
            onTap: () async {
              await Navigator.push(context, stateRoute(st, () => SupportTicketModPage(st, t['id'].toString())));
              reload();
            },
          ),
        );
      },
    );
  }
}

class SupportTicketModPage extends StatefulWidget {
  final HarajState st;
  final String id;
  const SupportTicketModPage(this.st, this.id, {super.key});

  @override
  State<SupportTicketModPage> createState() => _SupportTicketModPageState();
}

class _SupportTicketModPageState extends State<SupportTicketModPage> {
  Map<String, dynamic>? _ticket;
  Map<String, dynamic>? _dossier;
  String? _error;
  bool _sending = false;
  final _msg = TextEditingController();
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 8), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _msg.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final data = await widget.st.api.get('/api/admin/support/${widget.id}');
      if (!mounted) return;
      setState(() {
        _ticket = Map<String, dynamic>.from(data['ticket'] as Map);
        if (data['dossier'] is Map) _dossier = Map<String, dynamic>.from(data['dossier'] as Map);
        _error = null;
      });
    } catch (e) {
      if (mounted && !silent) setState(() => _error = friendlyError(e));
    }
  }

  void _apply(Map<String, dynamic> data) {
    if (data['ticket'] is Map) setState(() => _ticket = Map<String, dynamic>.from(data['ticket'] as Map));
  }

  Future<void> _claim() => _run(context, () async {
        _apply(await widget.st.api.post('/api/admin/support/${widget.id}/claim', const {}));
      }, 'انضممت إلى المحادثة');

  Future<void> _close() => _run(context, () async {
        _apply(await widget.st.api.post('/api/admin/support/${widget.id}/close', const {}));
      }, 'تم إغلاق المحادثة');

  Future<void> _send() async {
    final text = _msg.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      _apply(await widget.st.api.post('/api/admin/support/${widget.id}/messages', {'text': text}));
      _msg.clear();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _showDossier() {
    final d = _dossier;
    if (d == null) return;
    final u = Map<String, dynamic>.from((d['user'] as Map?) ?? const {});
    final p = context.palette;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        shrinkWrap: true,
        children: [
          Text(u['name']?.toString() ?? '', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: p.ink)),
          Text(u['phone']?.toString() ?? '', textDirection: TextDirection.ltr, style: TextStyle(color: p.muted)),
          const Divider(),
          _kv('الرصيد', '${u['balance'] ?? 0} قطعة'),
          _kv('التوثيق', (d['kyc'] as Map?)?['status']?.toString() ?? ''),
          _kv('الإعلانات النشطة', '${(d['listings'] as Map?)?['active'] ?? 0}'),
          _kv('طلبات شراء معلقة', '${(d['pendingPurchases'] as List?)?.length ?? 0}'),
          _kv('طلبات شحن معلقة', '${(d['pendingShipping'] as List?)?.length ?? 0}'),
          _kv('محظور', u['banned'] == true ? 'نعم' : 'لا'),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [Expanded(child: Text(k)), Text(v, style: const TextStyle(fontWeight: FontWeight.w800))]),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = _ticket;
    final messages = (t?['messages'] as List? ?? const []).whereType<Map>().toList();
    final status = t?['status']?.toString() ?? '';
    return Scaffold(
      appBar: AppBar(
        title: Text(t == null ? 'محادثة دعم' : '${t['userName'] ?? ''}'),
        actions: [
          IconButton(tooltip: 'بيانات المستخدم', onPressed: _showDossier, icon: const Icon(Icons.badge_rounded)),
          if (status != 'closed' && t != null)
            IconButton(tooltip: 'إغلاق المحادثة', onPressed: _close, icon: const Icon(Icons.task_alt_rounded)),
        ],
      ),
      body: t == null
          ? Center(child: _error == null ? const CircularProgressIndicator() : _ModError(message: _error!, onRetry: _load))
          : Column(
              children: [
                if (status == 'waiting')
                  MaterialBanner(
                    content: const Text('المستخدم ينتظر انضمام مشرف دعم.'),
                    actions: [FilledButton(onPressed: _claim, child: const Text('الانضمام'))],
                  ),
                Expanded(
                  child: ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(12),
                    itemCount: messages.length,
                    itemBuilder: (context, i) {
                      final m = messages[messages.length - 1 - i];
                      final from = m['from']?.toString();
                      if (from == 'system') {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(m['text']?.toString() ?? '',
                              textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12)),
                        );
                      }
                      final mine = from == 'agent';
                      return Align(
                        alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.75),
                          decoration: BoxDecoration(
                            color: mine ? p.primary : p.card,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: p.border.withValues(alpha: 0.4)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (mine && (m['agentName'] ?? '').toString().isNotEmpty)
                                Text(m['agentName'].toString(),
                                    style: const TextStyle(fontSize: 11, color: Colors.white70, fontWeight: FontWeight.w700)),
                              Text(m['text']?.toString() ?? '', style: TextStyle(color: mine ? Colors.white : p.ink)),
                              Text(_shortDate(m['at']),
                                  style: TextStyle(fontSize: 11, color: mine ? Colors.white60 : p.muted)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (status != 'closed')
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
                              decoration: const InputDecoration(hintText: 'اكتب ردك للمستخدم'),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton.filled(
                            onPressed: _sending ? null : _send,
                            icon: _sending
                                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.send_rounded),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

// ─────────────────────────── المستخدمون ───────────────────────────

class UsersModPage extends StatelessWidget {
  final HarajState st;
  final bool canBan;
  const UsersModPage(this.st, {super.key, required this.canBan});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return _ModList(
      st: st,
      title: 'المستخدمون',
      listKey: 'users',
      searchable: true,
      filters: const {'': 'الكل', 'banned': 'المحظورون'},
      path: (f, q) => '/api/admin/users?limit=100&filter=$f&q=$q',
      itemBuilder: (context, u, reload) {
        final banned = u['banned'] == true;
        final isMod = u['moderator'] is Map;
        return Card(
          child: ListTile(
            leading: AppAvatar(source: u['avatarUrl']?.toString() ?? '', name: u['name']?.toString() ?? '?', radius: 22),
            title: Row(
              children: [
                Flexible(child: Text(u['name']?.toString().isNotEmpty == true ? u['name'].toString() : 'بدون اسم', overflow: TextOverflow.ellipsis)),
                if (isMod) ...[const SizedBox(width: 6), Icon(Icons.shield_rounded, size: 16, color: p.gold)],
              ],
            ),
            subtitle: Text('${u['phone'] ?? ''} · الرصيد ${u['balance'] ?? 0}', textDirection: TextDirection.ltr, textAlign: TextAlign.end),
            trailing: banned ? _StatusPill('محظور', p.danger) : null,
            onTap: isMod || !(banned ? st.hasModPermission('users.unban') : canBan)
                ? null
                : () async {
                    if (banned) {
                      await _run(context, () => st.api.post('/api/admin/users/${u['userId']}/ban', {'banned': false}),
                          'تم رفع الحظر');
                    } else {
                      final reason = await _askText(context, 'حظر ${u['name'] ?? 'المستخدم'}؟', hint: 'سبب الحظر');
                      if (reason == null || !context.mounted) return;
                      await _run(context,
                          () => st.api.post('/api/admin/users/${u['userId']}/ban', {'banned': true, 'reason': reason}),
                          'تم حظر المستخدم');
                    }
                    reload();
                  },
          ),
        );
      },
    );
  }
}

// ─────────────────────────── البلاغات ───────────────────────────

class ReportsModPage extends StatelessWidget {
  final HarajState st;
  const ReportsModPage(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return _ModList(
      st: st,
      title: 'البلاغات والشكاوى',
      listKey: 'reports',
      filters: const {'open': 'المفتوحة', 'closed': 'المغلقة'},
      path: (f, _) => '/api/admin/reports?status=$f',
      itemBuilder: (context, r, reload) {
        final target = Map<String, dynamic>.from((r['target'] as Map?) ?? const {});
        final isListing = r['targetType'] == 'listing';
        final open = r['status'] == 'open';
        Future<void> act(String status, String action, String done) async {
          await _run(context, () => st.api.patch('/api/admin/reports/${r['id']}', {'status': status, 'action': action}), done);
          reload();
        }

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(isListing ? Icons.storefront_rounded : Icons.person_rounded, color: p.danger),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(r['reasonLabel']?.toString() ?? r['reason']?.toString() ?? '',
                          style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
                    ),
                    if ((r['sameTarget'] as num? ?? 1) > 1) _StatusPill('${r['sameTarget']} بلاغات', p.gold),
                  ],
                ),
                const SizedBox(height: 6),
                Text(isListing
                    ? 'الإعلان: ${target['title'] ?? 'محذوف'} — ${target['ownerName'] ?? ''}'
                    : 'المستخدم: ${target['name'] ?? ''} ${target['banned'] == true ? '(محظور)' : ''}'),
                if ((r['details'] ?? '').toString().isNotEmpty)
                  Padding(padding: const EdgeInsets.only(top: 4), child: Text(r['details'].toString(), style: TextStyle(color: p.muted))),
                Text('المبلّغ: ${r['reporterName'] ?? ''} · ${_shortDate(r['createdAt'])}', style: TextStyle(fontSize: 12, color: p.muted)),
                if (open) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (isListing)
                        FilledButton.tonal(
                            onPressed: () => act('resolved', 'hide_listing', 'تم إخفاء الإعلان'), child: const Text('إخفاء الإعلان')),
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(foregroundColor: p.danger),
                        onPressed: () => act('resolved', 'ban_user', 'تم حظر المخالف'),
                        child: const Text('حظر المخالف'),
                      ),
                      OutlinedButton(onPressed: () => act('resolved', 'none', 'تمت المعالجة'), child: const Text('تمت المعالجة')),
                      TextButton(onPressed: () => act('dismissed', 'none', 'تم رفض البلاغ'), child: const Text('رفض')),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

// ─────────────────────────── الإعلانات ───────────────────────────

class ListingsModPage extends StatelessWidget {
  final HarajState st;
  const ListingsModPage(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return _ModList(
      st: st,
      title: 'الإعلانات',
      listKey: 'listings',
      searchable: true,
      filters: const {'active': 'النشطة', 'hidden': 'المخفية'},
      path: (f, q) => '/api/admin/listings?status=$f&q=$q',
      itemBuilder: (context, l, reload) {
        final hidden = l['rawStatus'] == 'hidden';
        final img = (l['imageUrl'] ?? (l['images'] is List && (l['images'] as List).isNotEmpty ? (l['images'] as List).first : ''))
            .toString();
        return Card(
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 52,
                height: 52,
                child: img.isEmpty
                    ? ColoredBox(color: p.inputFill, child: Icon(Icons.image_rounded, color: p.muted))
                    : Image.network(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Icon(Icons.broken_image_rounded, color: p.muted)),
              ),
            ),
            title: Text(l['title']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${l['seller'] ?? ''} · ${l['price'] ?? ''} ر.س'),
            trailing: TextButton(
              onPressed: !st.hasModPermission(hidden ? 'listings.restore' : 'listings.manage') ? null : () async {
                String? note;
                if (!hidden) {
                  note = await _askText(context, 'إخفاء الإعلان؟', hint: 'سبب الإخفاء يصل للمعلن');
                  if (note == null || !context.mounted) return;
                }
                await _run(
                  context,
                  () => st.api.patch('/api/admin/listings/${l['id']}', {
                    'status': hidden ? 'active' : 'hidden',
                    if (note != null && note.isNotEmpty) 'adminNote': note,
                  }),
                  hidden ? 'تم إظهار الإعلان' : 'تم إخفاء الإعلان',
                );
                reload();
              },
              child: Text(hidden ? 'إظهار' : 'إخفاء', style: TextStyle(color: hidden ? p.success : p.danger)),
            ),
          ),
        );
      },
    );
  }
}

// ─────────────────────────── توثيق الهوية ───────────────────────────

class KycModPage extends StatelessWidget {
  final HarajState st;
  const KycModPage(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return _ModList(
      st: st,
      title: 'توثيق الهوية',
      listKey: 'items',
      filters: const {'pending': 'بانتظار المراجعة', 'verified': 'الموثقة', 'rejected': 'المرفوضة'},
      path: (f, _) => '/api/admin/kyc?status=$f',
      itemBuilder: (context, k, reload) {
        final pending = k['status'] == 'pending';
        Future<void> decide(String status) async {
          String? note;
          if (status == 'rejected') {
            note = await _askText(context, 'سبب الرفض', hint: 'يصل للمستخدم ليعيد الإرسال');
            if (note == null || !context.mounted) return;
          }
          await _run(context, () => st.api.patch('/api/admin/kyc/${k['userId']}', {'status': status, 'note': note ?? ''}),
              status == 'verified' ? 'تم التوثيق' : 'تم الرفض');
          reload();
        }

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('${k['name'] ?? ''}', style: TextStyle(fontWeight: FontWeight.w900, color: p.ink))),
                    if (k['duplicate'] == true) _StatusPill('هوية مكررة!', p.danger),
                  ],
                ),
                Text('${k['phone'] ?? ''} · ${k['maskedId'] ?? ''}', textDirection: TextDirection.ltr, textAlign: TextAlign.end),
                if ((k['livenessCode'] ?? '').toString().isNotEmpty)
                  Text('رمز الفيديو الحي: ${k['livenessCode']}', style: TextStyle(color: p.gold, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    if ((k['documentUrl'] ?? '').toString().isNotEmpty)
                      OutlinedButton.icon(
                          onPressed: () => _openMedia(context, st, k['documentUrl'].toString()),
                          icon: const Icon(Icons.badge_rounded),
                          label: const Text('صورة الهوية')),
                    if ((k['selfieVideoUrl'] ?? '').toString().isNotEmpty)
                      OutlinedButton.icon(
                          onPressed: () => _openMedia(context, st, k['selfieVideoUrl'].toString(), video: true),
                          icon: const Icon(Icons.videocam_rounded),
                          label: const Text('الفيديو الحي')),
                  ],
                ),
                if (pending)
                  Row(
                    children: [
                      Expanded(child: FilledButton(onPressed: () => decide('verified'), child: const Text('توثيق'))),
                      const SizedBox(width: 8),
                      Expanded(
                          child: OutlinedButton(
                              onPressed: () => decide('rejected'),
                              child: Text('رفض', style: TextStyle(color: p.danger)))),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ─────────────────────────── حسابات الأعمال ───────────────────────────

class PartnersModPage extends StatelessWidget {
  final HarajState st;
  const PartnersModPage(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return _ModList(
      st: st,
      title: 'حسابات الأعمال',
      listKey: 'partners',
      filters: const {'pending': 'بانتظار المراجعة', 'approved': 'المعتمدة', 'suspended': 'الموقوفة', 'rejected': 'المرفوضة'},
      path: (f, _) => '/api/admin/partners?status=$f',
      itemBuilder: (context, pa, reload) {
        final docs = Map<String, dynamic>.from((pa['documents'] as Map?) ?? const {});
        final labels = Map<String, dynamic>.from((pa['docLabels'] as Map?) ?? const {});
        final status = pa['status']?.toString() ?? '';
        Future<void> setStatus(String s, String done) async {
          String? note;
          if (s != 'approved') {
            note = await _askText(context, 'ملاحظة للجهة');
            if (note == null || !context.mounted) return;
          }
          await _run(context, () => st.api.patch('/api/admin/partners/${pa['userId']}', {'status': s, 'note': note ?? ''}), done);
          reload();
        }

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${pa['businessName'] ?? pa['name'] ?? ''}', style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
                Text('${pa['typeLabel'] ?? pa['type'] ?? ''} · ${pa['city'] ?? ''}', style: TextStyle(color: p.muted)),
                if (docs.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final d in docs.entries)
                        if (d.value.toString().isNotEmpty)
                          ActionChip(
                            avatar: const Icon(Icons.description_rounded, size: 16),
                            label: Text(labels[d.key]?.toString() ?? d.key),
                            onPressed: () => _openMedia(context, st, d.value.toString()),
                          ),
                    ],
                  ),
                ],
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    if (status == 'suspended' ? st.hasModPermission('partners.suspend') : status != 'approved')
                      FilledButton(onPressed: () => setStatus('approved', 'تم الاعتماد'), child: const Text('اعتماد')),
                    if (status == 'pending')
                      OutlinedButton(onPressed: () => setStatus('rejected', 'تم الرفض'), child: const Text('رفض')),
                    if (status == 'approved' && st.hasModPermission('partners.suspend'))
                      OutlinedButton(
                          onPressed: () => setStatus('suspended', 'تم الإيقاف'),
                          child: Text('إيقاف', style: TextStyle(color: p.danger))),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ─────────────────────────── مراقبة الدردشات ───────────────────────────

class ChatsMonitorModPage extends StatelessWidget {
  final HarajState st;
  const ChatsMonitorModPage(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    return _ModList(
      st: st,
      title: 'مراقبة الدردشات',
      listKey: 'chats',
      searchable: true,
      path: (_, q) => '/api/admin/chats?q=$q',
      itemBuilder: (context, c, reload) {
        final last = c['lastMessage'] is Map ? (c['lastMessage'] as Map)['text']?.toString() ?? '' : '';
        return Card(
          child: ListTile(
            leading: const Icon(Icons.forum_rounded),
            title: Text('${c['buyerName']} ⇄ ${c['sellerName']}', maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${c['listingTitle'] ?? ''}\n$last', maxLines: 2, overflow: TextOverflow.ellipsis),
            isThreeLine: true,
            trailing: Text('${c['messageCount'] ?? 0}'),
            onTap: () => Navigator.push(context, stateRoute(st, () => _ChatReadPage(st, c['id'].toString()))),
          ),
        );
      },
    );
  }
}

class _ChatReadPage extends StatefulWidget {
  final HarajState st;
  final String id;
  const _ChatReadPage(this.st, this.id);

  @override
  State<_ChatReadPage> createState() => _ChatReadPageState();
}

class _ChatReadPageState extends State<_ChatReadPage> {
  Map<String, dynamic>? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await widget.st.api.get('/api/admin/chats/${widget.id}');
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = _data;
    final chat = Map<String, dynamic>.from((d?['chat'] as Map?) ?? const {});
    final msgs = (d?['messages'] as List? ?? const []).whereType<Map>().toList();
    return Scaffold(
      appBar: AppBar(title: Text(d == null ? 'دردشة' : '${chat['listingTitle'] ?? ''}')),
      body: d == null
          ? Center(child: _error == null ? const CircularProgressIndicator() : _ModError(message: _error!, onRetry: _load))
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  color: p.gold.withValues(alpha: 0.12),
                  child: Text('قراءة صامتة: الأطراف لا يعلمون بالمراقبة. المشتري ${chat['buyerName']} · البائع ${chat['sellerName']}',
                      style: TextStyle(fontSize: 12, color: p.ink)),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: msgs.length,
                    itemBuilder: (context, i) {
                      final m = msgs[i];
                      final buyer = m['from'] == 'buyer';
                      final system = m['from'] == 'system';
                      return Align(
                        alignment: system
                            ? Alignment.center
                            : (buyer ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd),
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: system ? Colors.transparent : (buyer ? p.card : p.primary.withValues(alpha: 0.15)),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (!system)
                                Text(buyer ? 'المشتري' : 'البائع', style: TextStyle(fontSize: 11, color: p.muted, fontWeight: FontWeight.w700)),
                              Text(m['text']?.toString() ?? (m['location'] != null ? '📍 موقع' : '')),
                              Text(_shortDate(m['at']), style: TextStyle(fontSize: 11, color: p.muted)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}

// ─────────────────────────── إرسال إشعار ───────────────────────────

class NotifyModPage extends StatefulWidget {
  final HarajState st;
  const NotifyModPage(this.st, {super.key});

  @override
  State<NotifyModPage> createState() => _NotifyModPageState();
}

class _NotifyModPageState extends State<NotifyModPage> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _user = TextEditingController();
  bool _toAll = true;
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _user.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_title.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اكتب عنوان الإشعار')));
      return;
    }
    setState(() => _busy = true);
    await _run(
      context,
      () => widget.st.api.post('/api/admin/notifications', {
        'title': _title.text.trim(),
        'body': _body.text.trim(),
        'audience': _toAll ? 'all' : _user.text.trim(),
      }),
      'تم إرسال الإشعار',
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إرسال إشعار')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('كل المستخدمين'), icon: Icon(Icons.groups_rounded)),
              ButtonSegment(value: false, label: Text('مستخدم محدد'), icon: Icon(Icons.person_rounded)),
            ],
            selected: {_toAll},
            onSelectionChanged: (s) => setState(() => _toAll = s.first),
          ),
          const SizedBox(height: 12),
          if (!_toAll) ...[
            TextField(controller: _user, decoration: const InputDecoration(labelText: 'معرّف المستخدم (userId)')),
            const SizedBox(height: 12),
          ],
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'العنوان')),
          const SizedBox(height: 12),
          TextField(controller: _body, maxLines: 4, decoration: const InputDecoration(labelText: 'النص')),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _busy ? null : _send,
            icon: const Icon(Icons.send_rounded),
            label: const Text('إرسال'),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────── الإحصائيات ───────────────────────────

class StatsModPage extends StatefulWidget {
  final HarajState st;
  const StatsModPage(this.st, {super.key});

  @override
  State<StatsModPage> createState() => _StatsModPageState();
}

class _StatsModPageState extends State<StatsModPage> {
  Map<String, dynamic>? _s;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await widget.st.api.get('/api/admin/stats');
      if (mounted) setState(() => _s = d);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = _s;
    num v(String a, String b) => ((s?[a] as Map?)?[b] as num?) ?? 0;
    final tiles = s == null
        ? const <(String, num, IconData)>[]
        : [
            ('المتصلون الآن', v('active', 'now'), Icons.wifi_tethering_rounded),
            ('مستخدمون متصلون', v('users', 'onlineNow'), Icons.person_pin_circle_rounded),
            ('إجمالي التثبيت', v('installs', 'total'), Icons.download_rounded),
            ('تثبيت اليوم', v('installs', 'today'), Icons.today_rounded),
            ('مرات الفتح اليوم', v('opens', 'today'), Icons.touch_app_rounded),
            ('فتح هذا الأسبوع', v('opens', 'week'), Icons.date_range_rounded),
            ('إجمالي المستخدمين', v('users', 'total'), Icons.groups_rounded),
            ('جدد اليوم', v('users', 'newToday'), Icons.person_add_alt_1_rounded),
            ('غير نشط +30 يوماً', v('installs', 'inactive30d'), Icons.phonelink_erase_rounded),
          ];
    return Scaffold(
      appBar: AppBar(title: const Text('الإحصائيات')),
      body: s == null
          ? Center(child: _error == null ? const CircularProgressIndicator() : _ModError(message: _error!, onRetry: _load))
          : AppRefresh(
              onRefresh: _load,
              child: GridView.count(
                padding: const EdgeInsets.all(16),
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.5,
                children: [
                  for (final t in tiles)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(t.$3, color: p.primary),
                            const Spacer(),
                            Text('${t.$2}', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: p.ink)),
                            Text(t.$1, style: TextStyle(fontSize: 12, color: p.muted)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

// ─────────────────────────── طلبات تغيير الأسماء ───────────────────────────

class NameRequestsModPage extends StatelessWidget {
  final HarajState st;
  const NameRequestsModPage(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return _ModList(
      st: st,
      title: 'طلبات تغيير الأسماء',
      listKey: 'requests',
      path: (_, __) => '/api/admin/name-requests',
      itemBuilder: (context, r, reload) {
        Future<void> decide(bool approve) async {
          String note = '';
          if (!approve) {
            final t = await _askText(context, 'سبب رفض الاسم', hint: 'يصل للمستخدم');
            if (t == null || !context.mounted) return;
            note = t;
          }
          await _run(context,
              () => st.api.post('/api/admin/users/${r['userId']}/name-request', {'approve': approve, 'note': note}),
              approve ? 'تم اعتماد الاسم' : 'تم رفض الاسم واسترداد الرسوم');
          reload();
        }

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('«${r['currentName']}» ← «${r['name']}»', style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
                Text(_shortDate(r['at']), style: TextStyle(fontSize: 12, color: p.muted)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: FilledButton(onPressed: () => decide(true), child: const Text('اعتماد'))),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                          onPressed: () => decide(false), child: Text('رفض', style: TextStyle(color: p.danger))),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ─────────────────────────── التعليقات ───────────────────────────

class CommentsModPage extends StatelessWidget {
  final HarajState st;
  const CommentsModPage(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return _ModList(
      st: st,
      title: 'التعليقات',
      listKey: 'comments',
      searchable: true,
      filters: const {'': 'الأحدث', 'anonymous': 'بهوية مخفية', 'hidden': 'المخفية'},
      path: (f, q) => '/api/admin/comments?filter=$f&q=$q',
      itemBuilder: (context, c, reload) {
        final a = Map<String, dynamic>.from((c['author'] as Map?) ?? const {});
        final hidden = c['hidden'] == true;
        Future<void> act(Map<String, dynamic> body, String done) async {
          await _run(context, () => st.api.patch('/api/admin/comments/${c['id']}', body), done);
          reload();
        }

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('${a['name'] ?? ''}${a['anonymous'] == true ? ' (نشره بهوية مخفية)' : ''}',
                          style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
                    ),
                    if (hidden) _StatusPill('مخفي', p.danger),
                  ],
                ),
                Text('على: ${c['listingTitle'] ?? ''} • ${_shortDate(c['createdAt'])}', style: TextStyle(fontSize: 12, color: p.muted)),
                const SizedBox(height: 6),
                Text(c['text']?.toString() ?? ''),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    if (st.hasModPermission(hidden ? 'comments.restore' : 'comments.moderate')) OutlinedButton(
                      onPressed: () => act({'hidden': !hidden}, hidden ? 'تم إظهار التعليق' : 'تم إخفاء التعليق'),
                      child: Text(hidden ? 'إظهار' : 'إخفاء'),
                    ),
                    if (st.hasModPermission('comments.delete')) TextButton(
                      onPressed: () => act({'delete': true}, 'تم حذف التعليق'),
                      child: Text('حذف', style: TextStyle(color: p.danger)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
