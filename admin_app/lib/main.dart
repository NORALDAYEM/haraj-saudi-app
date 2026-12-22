import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'api.dart';
import 'sections.dart';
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
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => MaterialApp(
        navigatorKey: adminNavigatorKey,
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
        builder: (context, child) {
          // التكيف مع حجم الشاشة: خط متوازن على الجوال الصغير والتابلت.
          final mq = MediaQuery.of(context);
          final w = mq.size.shortestSide;
          final screen = w < 330 ? 0.88 : (w < 370 ? 0.94 : (w >= 600 ? 1.06 : 1.0));
          final scale = (mq.textScaler.scale(1).clamp(0.85, 1.25) * screen).toDouble();
          return MediaQuery(
            data: mq.copyWith(textScaler: TextScaler.linear(scale)),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: child ?? const SizedBox.shrink(),
            ),
          );
        },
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
                        // أيقونة تطبيق الإدارة الرسمية.
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(26),
                          child: Image.asset(
                            'assets/icon/admin_icon.png',
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stack) => const Icon(
                                Icons.admin_panel_settings_rounded,
                                color: Colors.white,
                                size: 44),
                          ),
                        ),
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
    final allowed = adminSections
        .where((x) => x.permission == null ||
            (x.permission == '#owner' ? (s.profile?.isOwner ?? false) : s.can(x.permission!)))
        .toList();
    // ترتيب الأقسام بالمجموعة (حسب adminGroups ثم بترتيب الظهور) حتى لا يتكرر عنوان المجموعة.
    final groupOrder = <String>[for (final g in adminGroups.keys) if (allowed.any((x) => x.group == g)) g];
    for (final x in allowed) {
      if (!groupOrder.contains(x.group)) groupOrder.add(x.group);
    }
    final visible = [
      for (final g in groupOrder) ...allowed.where((x) => x.group == g),
    ];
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
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 6),
              child: Row(children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: (adminGroups[visible[i].group]?.$2 ?? AdminColors.muted).withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Icon(adminGroups[visible[i].group]?.$1 ?? Icons.folder_rounded,
                      size: 15, color: adminGroups[visible[i].group]?.$2 ?? AdminColors.muted),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(visible[i].group,
                      style: TextStyle(
                          color: adminGroups[visible[i].group]?.$2 ?? AdminColors.muted, fontSize: 12.5, fontWeight: FontWeight.w900)),
                ),
                Text('${visible.where((x) => x.group == visible[i].group).length}',
                    style: const TextStyle(color: AdminColors.muted, fontSize: 11)),
              ]),
            ),
          NavigationDrawerDestination(icon: Icon(visible[i].icon), label: Text(visible[i].title)),
        ],
      ],
    );

    final body = KeyedSubtree(key: ValueKey(current.title), child: current.page(s));
    final actions = [
      IconButton(
        tooltip: 'بحث سريع في الأقسام',
        icon: const Icon(Icons.search_rounded),
        onPressed: () async {
          final picked = await showModalBottomSheet<int>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            showDragHandle: true,
            builder: (_) => _SectionSearch(sections: visible),
          );
          if (picked != null && mounted) setState(() => _index = picked);
        },
      ),
    ];
    final title = Row(
      children: [
        Icon(current.icon, size: 22, color: AdminColors.primary),
        const SizedBox(width: 8),
        Flexible(child: Text(current.title, overflow: TextOverflow.fade, softWrap: false)),
      ],
    );
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            SizedBox(width: 290, child: nav),
            const VerticalDivider(width: 1),
            Expanded(
              child: Scaffold(appBar: AppBar(title: title, actions: actions), body: body),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: title, actions: actions),
      drawer: nav,
      body: body,
    );
  }
}

/// بحث سريع: اكتب جزءاً من اسم القسم أو مجموعته وانتقل إليه مباشرة.
class _SectionSearch extends StatefulWidget {
  final List<AdminSection> sections;
  const _SectionSearch({required this.sections});

  @override
  State<_SectionSearch> createState() => _SectionSearchState();
}

class _SectionSearchState extends State<_SectionSearch> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final list = [
      for (var i = 0; i < widget.sections.length; i++)
        if (_q.isEmpty || widget.sections[i].title.contains(_q) || widget.sections[i].group.contains(_q)) i,
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _q = v.trim()),
                decoration: const InputDecoration(hintText: 'ابحث عن قسم...', prefixIcon: Icon(Icons.search_rounded)),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final i in list)
                    ListTile(
                      leading: Icon(widget.sections[i].icon, color: AdminColors.primary),
                      title: Text(widget.sections[i].title),
                      subtitle: Text(widget.sections[i].group, style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
                      onTap: () => Navigator.pop(context, i),
                    ),
                ],
              ),
            ),
          ],
        ),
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
    return Theme(
      data: buildAdminTheme(),
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) => session.isLoggedIn ? AdminShell(session: session) : AdminLoginPage(session: session),
      ),
    );
  }
}
