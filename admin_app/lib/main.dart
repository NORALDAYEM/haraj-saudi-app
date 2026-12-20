import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'api.dart';
import 'pages/admins.dart';
import 'pages/badges.dart';
import 'pages/commerce.dart';
import 'pages/dashboard.dart';
import 'pages/market.dart';
import 'pages/notifications.dart';
import 'pages/ops.dart';
import 'pages/payments.dart';
import 'pages/requests.dart';
import 'pages/settings.dart';
import 'pages/users.dart';
import 'session.dart';
import 'ui.dart';

/// رابط السيرفر الافتراضي يُمرَّر وقت البناء: --dart-define=BACKEND_URL=https://...
const String kDefaultBackendUrl = String.fromEnvironment('BACKEND_URL');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final session = AdminSession(defaultBaseUrl: kDefaultBackendUrl);
  await session.restore();
  runApp(HarajAdminApp(session: session));
}

class HarajAdminApp extends StatelessWidget {
  final AdminSession session;
  const HarajAdminApp({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'حراج — الإدارة',
        locale: const Locale('ar', 'SA'),
        supportedLocales: const [Locale('ar', 'SA'), Locale('en', 'US')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: buildAdminTheme(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: session.isLoggedIn ? AdminShell(session: session) : AdminLoginPage(session: session),
      ),
    );
  }
}

// ─────────────────────────────── الدخول ───────────────────────────────

class AdminLoginPage extends StatefulWidget {
  final AdminSession session;
  const AdminLoginPage({super.key, required this.session});

  @override
  State<AdminLoginPage> createState() => _AdminLoginPageState();
}

class _AdminLoginPageState extends State<AdminLoginPage> {
  late final TextEditingController urlCtrl =
      TextEditingController(text: widget.session.api.baseUrl);
  final userCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  final confirmCtrl = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  bool _setup = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (urlCtrl.text.isNotEmpty && !widget.session.staffPortal) _detectSetup();
  }

  @override
  void dispose() {
    urlCtrl.dispose();
    userCtrl.dispose();
    passCtrl.dispose();
    confirmCtrl.dispose();
    super.dispose();
  }

  /// أول تشغيل: السيرفر بلا مسؤولين → نعرض إنشاء حساب المالك.
  Future<void> _detectSetup() async {
    try {
      final suggested = await widget.session.checkSetup(urlCtrl.text);
      if (!mounted) return;
      setState(() {
        _setup = suggested != null;
        if (_setup && userCtrl.text.isEmpty) userCtrl.text = suggested!;
      });
    } catch (_) {
      // السيرفر قد يكون نائماً؛ المحاولة تتكرر عند الضغط على الزر.
    }
  }

  Future<void> _createOwner() async {
    FocusScope.of(context).unfocus();
    if (userCtrl.text.trim().length < 3) {
      setState(() => _error = 'اسم المستخدم 3 أحرف على الأقل');
      return;
    }
    if (passCtrl.text.length < 6) {
      setState(() => _error = 'كلمة المرور 6 خانات على الأقل');
      return;
    }
    if (passCtrl.text != confirmCtrl.text) {
      setState(() => _error = 'تأكيد كلمة المرور غير مطابق');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.session.setupOwner(
        baseUrl: urlCtrl.text,
        username: userCtrl.text,
        password: passCtrl.text,
      );
    } on AdminApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        if (e.code == 'SETUP_DONE') _setup = false;
      });
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _login() async {
    FocusScope.of(context).unfocus();
    if (userCtrl.text.trim().isEmpty || passCtrl.text.isEmpty) {
      setState(() => _error = 'أدخل اسم المستخدم وكلمة المرور');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.session.login(
        baseUrl: urlCtrl.text,
        username: userCtrl.text,
        password: passCtrl.text,
      );
    } on AdminApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        if (e.code == 'ADMIN_NOT_CONFIGURED') {
          _setup = true;
          if (userCtrl.text.trim().isEmpty) userCtrl.text = 'ADMIN';
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF052E2B), AdminColors.bg, Color(0xFF0E1A33)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(26),
                          gradient: const LinearGradient(
                            colors: [AdminColors.primary, Color(0xFF065F46)],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AdminColors.primary.withValues(alpha: 0.35),
                              blurRadius: 30,
                            ),
                          ],
                        ),
                        child: const Icon(Icons.admin_panel_settings_rounded,
                            color: Colors.white, size: 44),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(widget.session.staffPortal ? 'دخول المشرفين' : 'حراج — الإدارة',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 28, fontWeight: FontWeight.w800, color: AdminColors.ink)),
                    const SizedBox(height: 6),
                    Text(
                        widget.session.staffPortal
                            ? 'للمشرفين فقط بصلاحيات الإشراف. الإدارة العليا تدخل من تطبيق الإدارة.'
                            : 'لوحة التحكم الكاملة بالتطبيق والمستخدمين والطلبات',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AdminColors.muted)),
                    const SizedBox(height: 26),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: AutofillGroup(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (!widget.session.staffPortal || urlCtrl.text.isEmpty)
                              TextField(
                                controller: urlCtrl,
                                keyboardType: TextInputType.url,
                                textDirection: TextDirection.ltr,
                                decoration: const InputDecoration(
                                  labelText: 'رابط السيرفر',
                                  hintText: 'https://your-service.onrender.com',
                                  prefixIcon: Icon(Icons.dns_outlined),
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: userCtrl,
                                textDirection: TextDirection.ltr,
                                autofillHints: const [AutofillHints.username],
                                decoration: const InputDecoration(
                                  labelText: 'اسم المستخدم',
                                  prefixIcon: Icon(Icons.person_outline_rounded),
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: passCtrl,
                                obscureText: _hide,
                                textDirection: TextDirection.ltr,
                                autofillHints: const [AutofillHints.password],
                                onSubmitted: (_) => _setup ? null : _login(),
                                decoration: InputDecoration(
                                  labelText: _setup ? 'كلمة المرور الجديدة' : 'كلمة المرور',
                                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                                  suffixIcon: IconButton(
                                    icon: Icon(_hide
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined),
                                    onPressed: () => setState(() => _hide = !_hide),
                                  ),
                                ),
                              ),
                              if (_setup) ...[
                                const SizedBox(height: 12),
                                TextField(
                                  controller: confirmCtrl,
                                  obscureText: _hide,
                                  textDirection: TextDirection.ltr,
                                  onSubmitted: (_) => _createOwner(),
                                  decoration: const InputDecoration(
                                    labelText: 'تأكيد كلمة المرور',
                                    prefixIcon: Icon(Icons.lock_reset_rounded),
                                  ),
                                ),
                              ],
                              if (_error != null) ...[
                                const SizedBox(height: 12),
                                Text(_error!,
                                    style: const TextStyle(color: AdminColors.danger)),
                              ],
                              const SizedBox(height: 18),
                              if (_setup)
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(backgroundColor: AdminColors.gold),
                                  onPressed: _busy ? null : _createOwner,
                                  icon: const Icon(Icons.workspace_premium_rounded),
                                  label: Text(_busy ? 'جاري الإنشاء...' : 'إنشاء حساب المالك'),
                                )
                              else
                              FilledButton.icon(
                                onPressed: _busy ? null : _login,
                                icon: _busy
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2, color: Colors.white),
                                      )
                                    : const Icon(Icons.login_rounded),
                                label: Text(_busy ? 'جاري الدخول...' : 'دخول'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _setup
                          ? 'أول تشغيل: أنشئ حساب المالك. يمكنك تغيير كلمة المرور لاحقاً من «حسابي».'
                          : 'الدخول محمي: يُقفل الحساب مؤقتاً بعد 5 محاولات خاطئة.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AdminColors.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────── الهيكل والتنقل ───────────────────────────

class _Section {
  final String title;
  final IconData icon;
  final String? permission;
  final Widget Function(AdminSession s) page;
  final String group;
  const _Section(this.title, this.icon, this.permission, this.page, [this.group = '']);
}

final List<_Section> _sections = [
  _Section('لوحة الإحصائيات', Icons.space_dashboard_rounded, 'dashboard.view',
      (s) => DashboardPage(session: s), 'نظرة عامة'),
  _Section('التثبيت والمتصلون', Icons.insights_rounded, 'stats.view', (s) => StatsPage(session: s), 'نظرة عامة'),
  _Section('الدعم الفني', Icons.support_agent_rounded, 'support.chat', (s) => SupportPage(session: s), 'الدعم والمراقبة'),
  _Section('المواقع المباشرة', Icons.my_location_rounded, 'users.view', (s) => LiveLocationsPage(session: s), 'الدعم والمراقبة'),
  _Section('مراقبة الدردشات', Icons.forum_rounded, 'chats.monitor', (s) => ChatMonitorPage(session: s), 'الدعم والمراقبة'),
  _Section('المستخدمون', Icons.groups_rounded, 'users.view', (s) => UsersPage(session: s), 'السوق والعمليات'),
  _Section('طلبات تغيير الأسماء', Icons.badge_rounded, 'users.names', (s) => NameRequestsPage(session: s), 'السوق والعمليات'),
  _Section('التعليقات', Icons.forum_rounded, 'comments.moderate', (s) => CommentsPage(session: s), 'الدعم والمراقبة'),
  _Section('الإعلانات والمزادات', Icons.storefront_rounded, 'listings.manage',
      (s) => ListingsPage(session: s), 'السوق والعمليات'),
  _Section('الطلبات والشحن', Icons.local_shipping_rounded, 'requests.view',
      (s) => RequestsPage(session: s), 'السوق والعمليات'),
  _Section('الشارات والمستويات', Icons.military_tech_rounded, 'badges.manage', (s) => BadgesPage(session: s), 'السوق والعمليات'),
  _Section('الجهات والسائقون', Icons.business_center_rounded, 'partners.manage', (s) => PartnersPage(session: s), 'حسابات الأعمال'),
  _Section('متجر زينة البروفايل', Icons.storefront_rounded, 'store.manage', (s) => CosmeticsPage(session: s), 'السوق والعمليات'),
  _Section('البلاغات والشكاوى', Icons.flag_rounded, 'reports.manage', (s) => ReportsPage(session: s), 'الدعم والمراقبة'),
  _Section('توثيق الهوية', Icons.verified_user_rounded, 'kyc.review',
      (s) => KycReviewPage(session: s), 'السوق والعمليات'),
  _Section('المدفوعات والعملات', Icons.account_balance_wallet_rounded, 'payments.view',
      (s) => PaymentsPage(session: s), 'السوق والعمليات'),
  _Section('إعدادات التطبيق', Icons.tune_rounded, 'settings.edit', (s) => SettingsPage(session: s), 'التحكم بالتطبيق'),
  _Section('النصوص والأقسام', Icons.text_fields_rounded, 'content.edit', (s) => UiTextsPage(session: s), 'التحكم بالتطبيق'),
  _Section('المظهر والثيم', Icons.palette_rounded, 'appearance.edit',
      (s) => AppearancePage(session: s), 'التحكم بالتطبيق'),
  _Section('التصميم والأبعاد', Icons.straighten_rounded, 'appearance.edit', (s) => DesignPage(session: s), 'التحكم بالتطبيق'),
  _Section('المناطق والمدن والأحياء', Icons.map_rounded, 'geo.edit', (s) => GeoPage(session: s), 'التحكم بالتطبيق'),
  _Section('المحتوى والأقسام', Icons.dashboard_customize_rounded, 'content.edit',
      (s) => ContentPage(session: s), 'التحكم بالتطبيق'),
  _Section('الإشعارات', Icons.notifications_active_rounded, 'notifications.send',
      (s) => NotificationsPage(session: s), 'التحكم بالتطبيق'),
  _Section('المسؤولون والصلاحيات', Icons.admin_panel_settings_rounded, 'admins.manage',
      (s) => AdminsPage(session: s), 'الأمان والحساب'),
  _Section('المفاتيح والربط', Icons.key_rounded, '#owner', (s) => KeysPage(session: s), 'الأمان والحساب'),
  _Section('سجل العمليات', Icons.history_rounded, 'audit.view', (s) => AuditPage(session: s), 'الأمان والحساب'),
  _Section('حسابي', Icons.account_circle_rounded, null, (s) => AccountPage(session: s), 'الأمان والحساب'),
];

class AdminShell extends StatefulWidget {
  final AdminSession session;
  const AdminShell({super.key, required this.session});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    // تحديث الصلاحيات عند الفتح (قد يكون المالك عدّلها).
    widget.session.refreshProfile().catchError((Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final visible = _sections
        .where((x) => x.permission == null ||
            (x.permission == '#owner' ? (s.profile?.isOwner ?? false) : s.can(x.permission!)))
        .toList();
    if (_index >= visible.length) _index = 0;
    final current = visible[_index];
    final wide = MediaQuery.of(context).size.width >= 900;

    final nav = NavigationDrawer(
      selectedIndex: _index,
      onDestinationSelected: (i) {
        setState(() => _index = i);
        if (!wide) Navigator.of(context).maybePop();
      },
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Row(
            children: [
              const CircleAvatar(
                backgroundColor: AdminColors.primary,
                child: Icon(Icons.shield_rounded, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.profile?.username ?? '',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text(s.profile?.roleLabel ?? '',
                        style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(),
        for (var i = 0; i < visible.length; i++) ...[
          if (i == 0 || visible[i].group != visible[i - 1].group)
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 14, 28, 6),
              child: Text(visible[i].group,
                  style: const TextStyle(color: AdminColors.muted, fontSize: 12, fontWeight: FontWeight.w800)),
            ),
          NavigationDrawerDestination(icon: Icon(visible[i].icon), label: Text(visible[i].title)),
        ],
      ],
    );

    final body = KeyedSubtree(key: ValueKey(current.title), child: current.page(s));
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            SizedBox(width: 290, child: nav),
            const VerticalDivider(width: 1),
            Expanded(
              child: Scaffold(appBar: AppBar(title: Text(current.title)), body: body),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(current.title)),
      drawer: nav,
      body: body,
    );
  }
}

/// لوحة المشرفين داخل تطبيق المستخدمين (بصلاحيات الإشراف فقط).
class AdminPortal extends StatelessWidget {
  final AdminSession session;
  const AdminPortal({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: buildAdminTheme(),
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) => session.isLoggedIn ? AdminShell(session: session) : AdminLoginPage(session: session),
      ),
    );
  }
}
