import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HardwareKeyboard, KeyEvent;
import 'package:flutter_localizations/flutter_localizations.dart';

import 'api.dart';
import 'brand.dart';
import 'control_kit.dart';
import 'country_env.dart';
import 'nav.dart';
import 'pages/admin_app.dart' show AdminLogo;
import 'pages/admin_updates.dart' show AdminUpdateBanner, AdminUpdatePrompt;
import 'pages/control_center.dart' show ControlCenterPage;
import 'pages/storage.dart' show uploadMyAvatar;
import 'sections.dart';
import 'session.dart';
import 'ui.dart';

/// رابط السيرفر الافتراضي يُمرَّر وقت البناء: --dart-define=BACKEND_URL=https://...
/// في المتصفح السيرفر هو الموقع نفسه الذي فُتحت منه الصفحة.
final String kDefaultBackendUrl = kIsWeb ? Uri.base.origin : const String.fromEnvironment('BACKEND_URL');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AdminTheme.load();
  await AdminBrand.restore();
  final session = AdminSession(defaultBaseUrl: kDefaultBackendUrl);
  await session.restore();
  // إيقاظ السيرفر المجاني مبكراً بالخلفية: يكون جاهزاً عند أول طلب.
  unawaited(session.api.warmUp());
  unawaited(AdminBrand.refresh(session.api));
  runApp(HarajAdminApp(session: session));
}

final adminNavigatorKey = GlobalKey<NavigatorState>();

/// نافذة تأكيد كلمة مرور المدير قبل العمليات الحساسة (حذف/إضافة مفتاح، المشرفون، الصلاحيات).
Future<String?> _askAdminPassword(String? error) async {
  final ctx = adminNavigatorKey.currentContext;
  if (ctx == null) return null;
  final ctrl = TextEditingController();
  var hide = true;
  final r = await showDialog<String>(
    context: ctx,
    barrierDismissible: false,
    builder: (d) => StatefulBuilder(
      builder: (d, set) => AlertDialog(
        icon: const Icon(Icons.lock_rounded),
        title: const Text('تأكيد كلمة المرور'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('هذه عملية حساسة. اكتب كلمة مرورك للمتابعة (يبقى التأكيد صالحاً 5 دقائق).', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          TextField(
            controller: ctrl,
            autofocus: true,
            obscureText: hide,
            onSubmitted: (v) => Navigator.pop(d, v),
            decoration: InputDecoration(
              labelText: 'كلمة المرور',
              errorText: error,
              prefixIcon: const Icon(Icons.password_rounded),
              suffixIcon: IconButton(
                tooltip: hide ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
                icon: Icon(hide ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                onPressed: () => set(() => hide = !hide),
              ),
            ),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(d, ctrl.text), child: const Text('تأكيد')),
        ],
      ),
    ),
  );
  ctrl.dispose();
  return r;
}

class HarajAdminApp extends StatelessWidget {
  final AdminSession session;
  const HarajAdminApp({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    AdminSession.reauthPrompt = _askAdminPassword;
    // التطبيق يُبنى مرة واحدة؛ تغيّر الجلسة يبدّل الصفحة الرئيسية فقط، وتغيّر الثيم يعيد التلوين فقط.
    return IdleGuard(
      session: session,
      child: ValueListenableBuilder<AdminBrand>(
      valueListenable: AdminBrand.current,
      builder: (context, brand, _) => MaterialApp(
        navigatorKey: adminNavigatorKey,
        debugShowCheckedModeBanner: false,
        title: brand.title,
        locale: const Locale('ar', 'SA'),
        supportedLocales: const [Locale('ar', 'SA'), Locale('en', 'US')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: buildAdminTheme(),
        builder: (context, child) => ValueListenableBuilder<int>(
          valueListenable: AdminTheme.version,
          child: child,
          builder: (context, _, c) {
            // التكيف مع حجم الشاشة: خط متوازن على الجوال الصغير والتابلت.
            final mq = MediaQuery.of(context);
            final w = mq.size.shortestSide;
            final screen = w < 330 ? 0.88 : (w < 370 ? 0.94 : (w >= 600 ? 1.06 : 1.0));
            final scale = (mq.textScaler.scale(1).clamp(0.85, 1.25) * screen * AdminTheme.fontScale).toDouble();
            return MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear(scale)),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Theme(data: buildAdminTheme(), child: c ?? const SizedBox.shrink()),
              ),
            );
          },
        ),
        home: ListenableBuilder(
          listenable: session,
          builder: (context, _) => session.isLoggedIn ? AdminShell(session: session) : AdminLoginPage(session: session),
        ),
      ),
      ),
    );
  }
}

/// يخرج المسؤول بعد مدة بلا لمس أو كتابة (adminApp.idleMinutes)، ويشمل ذلك وقت بقاء التطبيق في الخلفية.
class IdleGuard extends StatefulWidget {
  final AdminSession session;
  final Widget child;
  const IdleGuard({super.key, required this.session, required this.child});

  @override
  State<IdleGuard> createState() => _IdleGuardState();
}

class _IdleGuardState extends State<IdleGuard> with WidgetsBindingObserver {
  Timer? _timer;
  DateTime _last = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_key);
    AdminBrand.current.addListener(_arm);
    widget.session.addListener(_touch);
    _arm();
  }

  bool _key(KeyEvent _) {
    _touch();
    return false;
  }

  void _touch() {
    _last = DateTime.now();
    if (_timer == null) _arm();
  }

  void _arm() {
    _timer?.cancel();
    _timer = null;
    final minutes = AdminBrand.current.value.idleMinutes;
    if (minutes <= 0 || !widget.session.isLoggedIn) return;
    final left = Duration(minutes: minutes) - DateTime.now().difference(_last);
    if (left <= Duration.zero) {
      adminNavigatorKey.currentState?.popUntil((r) => r.isFirst);
      unawaited(widget.session.logout());
      return;
    }
    _timer = Timer(left, _arm);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _arm();
    // من ترك التطبيق مفتوحاً تصله رسالة النسخة الجديدة عند عودته.
    if (!widget.session.staffPortal && widget.session.isLoggedIn) unawaited(AdminBrand.refresh(widget.session.api));
  }

  @override
  void dispose() {
    _timer?.cancel();
    HardwareKeyboard.instance.removeHandler(_key);
    AdminBrand.current.removeListener(_arm);
    widget.session.removeListener(_touch);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _touch(),
        onPointerSignal: (_) => _touch(),
        child: widget.child,
      );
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
    if (urlCtrl.text.isNotEmpty) unawaited(widget.session.api.warmUp());
    if (urlCtrl.text.isNotEmpty && !widget.session.staffPortal) _detectSetup();
  }

  /// منفذ طوارئ مخفي: ضغطة مطولة على الشعار لتغيير رابط السيرفر قبل الدخول.
  Future<void> _editServer() async {
    final ctrl = TextEditingController(text: urlCtrl.text);
    final url = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        icon: const Icon(Icons.dns_rounded),
        title: const Text('رابط السيرفر'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.url,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(hintText: 'https://your-service.onrender.com'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(d, ctrl.text), child: const Text('حفظ')),
        ],
      ),
    );
    ctrl.dispose();
    if (url == null || !mounted) return;
    try {
      final norm = AdminApi.normalizeBaseUrl(url);
      setState(() {
        urlCtrl.text = norm;
        _error = null;
      });
      widget.session.api.baseUrl = norm;
      unawaited(widget.session.api.warmUp());
    } on AdminApiException catch (e) {
      setState(() => _error = e.message);
    }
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
  Widget build(BuildContext context) => ValueListenableBuilder<AdminBrand>(valueListenable: AdminBrand.current, builder: _page);

  Widget _page(BuildContext context, AdminBrand brand, Widget? _) {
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
                      child: GestureDetector(
                        onLongPress: kIsWeb || widget.session.staffPortal ? null : _editServer,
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
                        child: AdminLogo(url: widget.session.staffPortal ? '' : brand.logoUrl),
                      ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(widget.session.staffPortal ? 'دخول المشرفين' : brand.title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 28, fontWeight: FontWeight.w800, color: AdminColors.ink)),
                    const SizedBox(height: 6),
                    Text(
                        widget.session.staffPortal
                            ? 'للمشرفين فقط بصلاحيات الإشراف. الإدارة العليا تدخل من تطبيق الإدارة.'
                            : brand.subtitle,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AdminColors.muted)),
                    if (brand.note.isNotEmpty && !widget.session.staffPortal) ...[
                      const SizedBox(height: 10),
                      Text(brand.note, textAlign: TextAlign.center, style: const TextStyle(color: AdminColors.gold, fontWeight: FontWeight.w700)),
                    ],
                    if (!widget.session.staffPortal) const AdminUpdateBanner(),
                    const SizedBox(height: 26),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: AutofillGroup(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // رابط السيرفر مخفي (يُضبط من داخل التطبيق: حسابي ← الاتصال بالسيرفر)،
                              // ويظهر فقط إن لم يكن هناك رابط محفوظ أو افتراضي.
                              if (urlCtrl.text.isEmpty) ...[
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
                              ],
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
                                    tooltip: 'إظهار أو إخفاء كلمة المرور',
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
                          : 'الدخول محمي: يُقفل الحساب مؤقتاً بعد عدة محاولات خاطئة.',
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

class AdminShell extends StatefulWidget {
  final AdminSession session;
  const AdminShell({super.key, required this.session});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  String _groupId = '';
  final _scaffold = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    // تحديث الصلاحيات والكتالوج عند الفتح (قد يكون المالك عدّلها).
    widget.session.refreshProfile().catchError((Object _) {});
  }

  /// كل انتقال يمر من هنا: لا ينتقل إن اختار المستخدم البقاء لحفظ تغييراته.
  Future<bool> _open(List<AdminNode> path) async {
    _scaffold.currentState?.closeDrawer();
    if (!await NavMemory.select(path) || !mounted) return false;
    setState(() => _groupId = path.first.id);
    return true;
  }

  Future<void> _logout() async {
    if (!await confirm(context, 'تسجيل الخروج', 'الخروج من تطبيق الإدارة؟', ok: 'خروج')) return;
    if (await UnsavedGuard.canLeave()) await widget.session.logout();
  }

  Future<void> _search(List<AdminNode> groups) async {
    final leaves = [for (final g in groups) ...g.leaves(widget.session)];
    final picked = await showModalBottomSheet<List<AdminNode>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _DeepSearch(paths: leaves, session: widget.session),
    );
    if (picked == null || !mounted) return;
    // نتيجة من خيارات مركز التحكم: تُفتح الصفحة على الخيار نفسه.
    if (picked.last is _OptionHit) {
      final path = leaves.firstWhere((p) => p.last.id == 'controlCenter');
      if (await _open(path)) ControlCenterPage.openQuery.value = picked.last.title;
      return;
    }
    await _open(picked);
  }

  void _profileSheet() {
    final s = widget.session;
    final p = s.profile;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AdminAvatar(url: p?.avatarUrl ?? '', name: p?.displayName ?? '', radius: 36),
          const SizedBox(height: 8),
          Text(p?.displayName ?? '', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
          Text(p?.roleLabel ?? '', style: const TextStyle(color: AdminColors.muted)),
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.photo_camera_rounded),
            title: const Text('تغيير الصورة الشخصية'),
            onTap: () async {
              Navigator.pop(ctx);
              final url = await uploadMyAvatar(context, s);
              if (url != null && mounted) await runAction(context, s, () => s.updateMyProfile(avatarUrl: url), success: 'تم تحديث الصورة');
            },
          ),
          ListTile(
            leading: const Icon(Icons.manage_accounts_rounded),
            title: const Text('ملفي: الاسم وكلمة المرور والصلاحيات'),
            onTap: () {
              Navigator.pop(ctx);
              final me = adminTree.firstWhere((g) => g.id == 'me');
              _open([me, me.children.first]);
            },
          ),
          ListTile(
            leading: const Icon(Icons.format_paint_rounded),
            title: const Text('ثيم الإدارة'),
            onTap: () {
              Navigator.pop(ctx);
              final me = adminTree.firstWhere((g) => g.id == 'me');
              _open([me, me.children.firstWhere((c) => c.id == 'theme')]);
            },
          ),
          ListTile(
            leading: const Icon(Icons.logout_rounded, color: AdminColors.danger),
            title: const Text('تسجيل الخروج', style: TextStyle(color: AdminColors.danger)),
            onTap: () async {
              Navigator.pop(ctx);
              await _logout();
            },
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    // الهيكل يُعاد بناؤه عند تغيّر الجلسة فقط؛ التنقل الفرعي يحدّث المسار والقائمة وحدهما.
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final groups = adminTree.where((g) => g.visibleFor(s)).toList();
        if (groups.isEmpty) return const Scaffold(body: EmptyView('لا توجد صلاحيات', icon: Icons.lock_outline_rounded));
        final group = groups.firstWhere((g) => g.id == _groupId, orElse: () => groups.first);
        final wide = MediaQuery.of(context).size.width >= 900;
        final p = s.profile;
        final accent = Theme.of(context).colorScheme.primary;

        final drawer = Drawer(
          width: wide ? 300 : null,
          shape: wide ? const RoundedRectangleBorder() : null,
          child: SafeArea(
            child: Column(children: [
              // رأس الحساب: الصورة والاسم والدور؛ الضغط يفتح الملف.
              InkWell(
                onTap: _profileSheet,
                child: Container(
                  margin: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AdminTheme.radius),
                    gradient: LinearGradient(colors: [accent.withValues(alpha: 0.35), accent.withValues(alpha: 0.08)], begin: Alignment.topRight, end: Alignment.bottomLeft),
                    border: Border.all(color: accent.withValues(alpha: 0.35)),
                  ),
                  child: Row(children: [
                    AdminAvatar(url: p?.avatarUrl ?? '', name: p?.displayName ?? '', radius: 26),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(p?.displayName ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                        Text(p?.roleLabel ?? '', style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
                      ]),
                    ),
                    const Icon(Icons.expand_more_rounded, color: AdminColors.muted),
                  ]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(40)),
                  onPressed: () => _search(groups),
                  icon: const Icon(Icons.search_rounded, size: 18),
                  label: const Text('بحث في كل الأقسام'),
                ),
              ),
              const LuxDivider(label: 'الأقسام الرئيسية', icon: Icons.dashboard_rounded, padding: EdgeInsets.fromLTRB(12, 10, 12, 4)),
              Expanded(
                child: ValueListenableBuilder<int>(
                  valueListenable: NavMemory.changes,
                  builder: (context, _, __) => ListView(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 16),
                    children: [
                      for (final g in groups) _drawerGroup(g, g.id == group.id),
                    ],
                  ),
                ),
              ),
            ]),
          ),
        );

        final appBar = AppBar(
          centerTitle: false,
          title: ValueListenableBuilder<int>(
            valueListenable: NavMemory.changes,
            builder: (context, _, __) => Breadcrumb(path: NavMemory.pathFrom(group, s)),
          ),
          actions: [
            IconButton(tooltip: 'بحث في كل الأقسام', icon: const Icon(Icons.search_rounded), onPressed: () => _search(groups)),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 10),
              child: InkWell(onTap: _profileSheet, borderRadius: BorderRadius.circular(40), child: AdminAvatar(url: p?.avatarUrl ?? '', name: p?.displayName ?? '', radius: 17)),
            ),
          ],
        );
        final body = Column(children: [
          const AdminUpdatePrompt(child: AdminUpdateBanner()),
          EnvironmentBar(session: s),
          Expanded(child: NodeView(key: ValueKey('group-${group.id}-${s.country}'), node: group, session: s)),
        ]);
        if (wide) {
          return Scaffold(
            body: Row(children: [
              drawer,
              const VerticalDivider(width: 1),
              Expanded(child: Scaffold(appBar: appBar, body: body)),
            ]),
          );
        }
        return Scaffold(key: _scaffold, appBar: appBar, drawer: drawer, body: body);
      },
    );
  }

  /// فتح قسم رئيسي من القائمة (تبقى القائمة مفتوحة لاختيار فرعه).
  Future<void> _switchGroup(AdminNode g) async {
    if (await UnsavedGuard.canLeave() && mounted) setState(() => _groupId = g.id);
  }

  /// قسم رئيسي في القائمة: أيقونة ملونة وعدد الأقسام الفرعية، ويتوسع ليعرض فروعه.
  Widget _drawerGroup(AdminNode g, bool selected) {
    final s = widget.session;
    final col = g.color ?? Theme.of(context).colorScheme.primary;
    final kids = g.visibleChildren(s);
    final current = NavMemory.pathFrom(g, s);
    // Material (لا حاوية ملونة) حتى تظهر لمسة الضغط على عناصر القائمة.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
      color: selected ? col.withValues(alpha: 0.12) : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AdminTheme.radius * 0.8),
        side: BorderSide(color: selected ? col.withValues(alpha: 0.45) : Colors.transparent),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: ValueKey('dg-${g.id}'),
          initiallyExpanded: selected,
          tilePadding: const EdgeInsets.symmetric(horizontal: 10),
          childrenPadding: const EdgeInsetsDirectional.only(start: 18, end: 6, bottom: 6),
          leading: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [col, Color.lerp(col, Colors.black, 0.3)!]),
              borderRadius: BorderRadius.circular(AdminTheme.radius * 0.55),
            ),
            child: Icon(g.icon, color: Colors.white, size: 19),
          ),
          title: Text(g.title, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: selected ? col : AdminColors.ink)),
          subtitle: Text('${kids.length} أقسام', style: const TextStyle(color: AdminColors.muted, fontSize: 11)),
          onExpansionChanged: (open) {
            if (open && !selected) _switchGroup(g);
          },
          children: [
            for (final k in kids)
              ListTile(
                dense: true,
                leading: Icon(k.icon, size: 18, color: current.contains(k) ? col : AdminColors.muted),
                title: Text(k.title, style: TextStyle(fontWeight: current.contains(k) ? FontWeight.w900 : FontWeight.w600, color: current.contains(k) ? col : AdminColors.ink)),
                trailing: k.isLeaf ? null : Text('${k.visibleChildren(s).length}', style: const TextStyle(color: AdminColors.muted, fontSize: 11)),
                onTap: () => _open([g, k]),
              ),
          ],
        ),
      ),
      ),
    );
  }
}

/// نتيجة بحث تشير إلى خيار داخل مركز التحكم.
class _OptionHit extends AdminNode {
  const _OptionHit(super.id, super.title, super.icon, {super.hint});
}

/// بحث شامل: أي قسم بأي عمق، يظهر مع مساره الكامل.
class _DeepSearch extends StatefulWidget {
  final List<List<AdminNode>> paths;
  final AdminSession session;
  const _DeepSearch({required this.paths, required this.session});

  @override
  State<_DeepSearch> createState() => _DeepSearchState();
}

class _DeepSearchState extends State<_DeepSearch> {
  String _q = '';

  @override
  void initState() {
    super.initState();
    ControlCatalog.load(widget.session).then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.paths.where((p) => matchesArabic(p.map((n) => '${n.title} ${n.hint ?? ''}').join(' '), _q)).toList();
    final options = [
      if (_q.isNotEmpty && widget.paths.any((p) => p.last.id == 'controlCenter'))
        for (final g in ControlCatalog.groups)
          for (final f in g.fields)
            if (matchesArabic('${f.label} ${f.help}', _q)) _OptionHit(f.key, f.label, g.icon, hint: g.title),
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: true,
              onChanged: (v) => setState(() => _q = v.trim()),
              decoration: const InputDecoration(hintText: 'ابحث عن أي قسم أو خيار...', prefixIcon: Icon(Icons.search_rounded)),
            ),
          ),
          Expanded(
            child: ListView(children: [
              for (final p in list)
                ListTile(
                  leading: Icon(p.last.icon, color: p.first.color ?? Theme.of(context).colorScheme.primary),
                  title: Text(p.last.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(p.take(p.length - 1).map((n) => n.title).join('  ›  '), style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
                  onTap: () => Navigator.pop(context, p),
                ),
              if (options.isNotEmpty) const LuxDivider(label: 'خيارات مركز التحكم', icon: Icons.tune_rounded),
              for (final o in options)
                ListTile(
                  leading: Icon(o.icon),
                  title: Text(o.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('مركز التحكم  ›  ${o.hint}', style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
                  onTap: () => Navigator.pop(context, <AdminNode>[o]),
                ),
              if (list.isEmpty && options.isEmpty) const EmptyView('لا توجد نتائج', icon: Icons.search_off_rounded),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// لوحة المشرفين داخل تطبيق المستخدمين (بصلاحيات الإشراف فقط).
class AdminPortal extends StatelessWidget {
  final AdminSession session;
  const AdminPortal({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: AdminTheme.version,
      builder: (context, _, __) => Theme(
        data: buildAdminTheme(),
        child: ListenableBuilder(
          listenable: session,
          builder: (context, _) => session.isLoggedIn ? AdminShell(session: session) : AdminLoginPage(session: session),
        ),
      ),
    );
  }
}
