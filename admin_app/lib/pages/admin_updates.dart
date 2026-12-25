import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../brand.dart';
import '../session.dart';
import '../ui.dart';
import 'control_center.dart';

const _keys = [
  ControlSection('التحديث', Icons.system_update_rounded, {'adminApp.updateMode': '', 'adminApp.updateStyle': '', 'adminApp.remindHours': '', 'adminApp.updateTitle': '', 'adminApp.updateMessage': '', 'adminApp.minBuild': ''}),
  ControlSection('التثبيت', Icons.download_rounded, {'adminApp.installLink': ''}),
];

/// تثبيت تطبيق الإدارة نفسه وتحديثه: آخر نسخة، ورابطها، ونسخة كل جهاز، وطريقة الإلزام.
class AdminUpdatesPage extends StatefulWidget {
  final AdminSession session;
  const AdminUpdatesPage({super.key, required this.session});

  @override
  State<AdminUpdatesPage> createState() => _AdminUpdatesPageState();
}

class _AdminUpdatesPageState extends State<AdminUpdatesPage> {
  final _key = GlobalKey<LoaderState>();
  bool _force = false;

  @override
  void dispose() {
    AdminBrand.refresh(widget.session.api);
    super.dispose();
  }

  Future<void> _check() async {
    _force = true;
    await _key.currentState?.reload();
    _force = false;
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Column(children: [
          const TabBar(tabs: [Tab(text: 'النسخ والأجهزة'), Tab(text: 'خيارات التحديث')]),
          Expanded(
            child: TabBarView(children: [
              Loader(
                key: _key,
                session: widget.session,
                load: () => widget.session.api.get('/api/admin/admin-release${_force ? '?refresh=1' : ''}'),
                builder: (context, d, reload) => _info(d),
              ),
              ControlCenterPage(session: widget.session, sections: _keys),
            ]),
          ),
        ]),
      );

  Widget _info(Map<String, dynamic> d) {
    final rel = asMap(d['release']);
    final up = asMap(d['update']);
    final latest = (rel['build'] as num?)?.toInt() ?? 0;
    final min = (up['min'] as num?)?.toInt() ?? 0;
    final url = '${up['url'] ?? ''}';
    final size = (rel['size'] as num?) ?? 0;
    final devices = asMapList(d['devices']);
    const muted = TextStyle(color: AdminColors.muted, fontSize: 12.5, height: 1.5);
    return ListView(padding: const EdgeInsets.all(14), children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(latest == 0 ? 'رقم آخر نسخة غير معروف بعد' : 'آخر نسخة منشورة: $latest', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            Text(
              [
                if (kAdminBuild > 0) 'نسختك: $kAdminBuild',
                if (size > 0) 'الحجم ${(size / 1048576).toStringAsFixed(0)} ميجا',
                if ('${rel['publishedAt'] ?? ''}'.isNotEmpty) 'نُشرت ${fmtDate(rel['publishedAt'])}',
                if (min > 0) 'أقل نسخة مسموحة: $min',
                if ('${rel['error'] ?? ''}'.isNotEmpty) 'تعذر الفحص الأخير',
              ].join(' • '),
              style: muted,
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              ActionButton(label: 'فحص الآن', icon: Icons.refresh_rounded, outlined: true, onPressed: _check),
              if (url.isNotEmpty) ...[
                ActionButton(label: 'تنزيل', icon: Icons.download_rounded, onPressed: () => openAdminDownload(context, url)),
                ActionButton(
                  label: 'نسخ الرابط',
                  icon: Icons.copy_rounded,
                  outlined: true,
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: url));
                    if (mounted) showMsg(context, 'نُسخ رابط التثبيت');
                  },
                ),
              ],
            ]),
            if (url.isEmpty) const Padding(padding: EdgeInsets.only(top: 6), child: Text('رابط التثبيت متوقف من «خيارات التحديث».', style: muted)),
          ]),
        ),
      ),
      const SectionHeader('نسخة كل جهاز'),
      if (devices.isEmpty) const Text('لا توجد جوالات إدارة مسجلة.', style: muted),
      for (final x in devices)
        Card(
          child: ListTile(
            leading: const Icon(Icons.smartphone_rounded),
            title: Text('${x['name']} • ${x['device']}'),
            subtitle: Text('آخر استخدام ${fmtDate(x['lastAt'])}'),
            trailing: switch ((x['build'] as num?)?.toInt() ?? 0) {
              0 => const Pill('قديمة', color: AdminColors.gold),
              final b when latest > 0 && b < latest => Pill('$b', color: AdminColors.gold),
              final b => Pill('$b'),
            },
          ),
        ),
    ]);
  }
}

/// يفتح رابط ملف التطبيق في متصفح الجوال، فينزل ويُثبَّت فوق الموجود.
Future<void> openAdminDownload(BuildContext context, String url) async {
  final uri = Uri.tryParse(url);
  final ok = uri != null && uri.scheme == 'https' && await launchUrl(uri, mode: LaunchMode.externalApplication).catchError((Object _) => false);
  if (!ok && context.mounted) showMsg(context, 'تعذر فتح رابط التنزيل', error: true);
}

/// بطاقة التحديث في صفحة الدخول وأعلى الصفحات. لا تظهر في المتصفح ولا لمن حدّث.
class AdminUpdateBanner extends StatefulWidget {
  const AdminUpdateBanner({super.key});

  @override
  State<AdminUpdateBanner> createState() => _AdminUpdateBannerState();
}

class _AdminUpdateBannerState extends State<AdminUpdateBanner> {
  static int _later = 0;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AdminBrand>(
        valueListenable: AdminBrand.current,
        builder: (context, b, _) {
          if (!b.hasUpdate || (!b.mustUpdate && _later == b.latestBuild)) return const SizedBox.shrink();
          return Card(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            color: AdminColors.gold.withValues(alpha: 0.15),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(b.mustUpdate ? 'التحديث مطلوب للمتابعة' : 'نسخة ${b.latestBuild} جاهزة', style: const TextStyle(fontWeight: FontWeight.w800)),
                if (b.updateMessage.isNotEmpty) Text(b.updateMessage, style: const TextStyle(fontSize: 12.5)),
                const SizedBox(height: 6),
                OverflowBar(alignment: MainAxisAlignment.end, spacing: 8, children: [
                  if (!b.mustUpdate) TextButton(onPressed: () => setState(() => _later = b.latestBuild), child: const Text('لاحقاً')),
                  if (b.updateUrl.isNotEmpty) FilledButton.icon(onPressed: () => openAdminDownload(context, b.updateUrl), icon: const Icon(Icons.download_rounded, size: 18), label: const Text('تنزيل التحديث')),
                ]),
              ]),
            ),
          );
        },
      );
}

String _laterKey(int build) => 'admin_update_later_$build';

/// رسالة التحديث المنبثقة: تظهر فوق أي صفحة عند صدور نسخة أحدث، بالشكل الذي اختارته الإدارة.
/// من ضغط «لاحقاً» يُذكَّر بعد المدة المضبوطة، والإلزامية لا تُغلق.
class AdminUpdatePrompt extends StatefulWidget {
  final Widget child;
  const AdminUpdatePrompt({super.key, required this.child});

  @override
  State<AdminUpdatePrompt> createState() => _AdminUpdatePromptState();
}

class _AdminUpdatePromptState extends State<AdminUpdatePrompt> {
  bool _open = false;

  @override
  void initState() {
    super.initState();
    AdminBrand.current.addListener(_offer);
    _offer();
  }

  @override
  void dispose() {
    AdminBrand.current.removeListener(_offer);
    super.dispose();
  }

  void _offer() {
    if (_open) return;
    WidgetsBinding.instance.ensureVisualUpdate();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final b = AdminBrand.current.value;
      if (_open || !mounted || !b.hasUpdate || (b.updateStyle == 'bar' && !b.mustUpdate)) return;
      _open = true;
      try {
        final prefs = await SharedPreferences.getInstance();
        final at = prefs.getInt(_laterKey(b.latestBuild));
        final passed = at == null ? null : DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(at));
        final due = b.mustUpdate || passed == null || passed.isNegative || passed >= Duration(hours: b.updateRemindHours);
        if (!due || !mounted) return;
        if (!b.mustUpdate) await prefs.setInt(_laterKey(b.latestBuild), DateTime.now().millisecondsSinceEpoch);
        if (mounted) await showAdminUpdate(context, b);
      } finally {
        _open = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

Future<void> showAdminUpdate(BuildContext context, AdminBrand b) {
  final free = !b.mustUpdate;
  Widget guard(Widget child) => PopScope(canPop: free, child: child);
  return switch (b.updateStyle) {
    'dialog' => showDialog<void>(
        context: context,
        barrierDismissible: free,
        builder: (_) => guard(Dialog(child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: _UpdateBody(b)))),
      ),
    'full' => Navigator.push<void>(
        context,
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => guard(Scaffold(body: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: _UpdateBody(b)))))),
        ),
      ),
    _ => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        isDismissible: free,
        enableDrag: free,
        builder: (_) => guard(SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 22, 20, 12), child: _UpdateBody(b)))),
      ),
  };
}

class _UpdateBody extends StatelessWidget {
  final AdminBrand b;
  const _UpdateBody(this.b);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.primary;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(
        child: Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(shape: BoxShape.circle, color: c.withValues(alpha: 0.16), border: Border.all(color: c.withValues(alpha: 0.6))),
          child: Icon(Icons.system_update_rounded, size: 34, color: c),
        ),
      ),
      const SizedBox(height: 14),
      Text(b.updateTitle.isEmpty ? 'تحديث جديد لتطبيق الإدارة' : b.updateTitle, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 19)),
      const SizedBox(height: 8),
      Center(child: Pill('الإصدار ${b.latestBuild} • نسختك ${AdminBrand.build}', color: AdminColors.gold)),
      const SizedBox(height: 12),
      if (b.updateMessage.isNotEmpty) Text(b.updateMessage, textAlign: TextAlign.center, style: const TextStyle(color: AdminColors.muted, height: 1.6)),
      if (b.mustUpdate) const Padding(padding: EdgeInsets.only(top: 6), child: Text('هذا التحديث مطلوب للمتابعة.', textAlign: TextAlign.center, style: TextStyle(color: AdminColors.gold, fontWeight: FontWeight.w700))),
      const SizedBox(height: 18),
      if (b.updateUrl.isEmpty)
        const Text('رابط التنزيل متوقف. اطلبه من مالك التطبيق.', textAlign: TextAlign.center, style: TextStyle(color: AdminColors.muted))
      else
        FilledButton.icon(onPressed: () => openAdminDownload(context, b.updateUrl), icon: const Icon(Icons.download_rounded), label: const Text('تحديث الآن')),
      if (!b.mustUpdate) TextButton(onPressed: () => Navigator.pop(context), child: const Text('لاحقاً')),
    ]);
  }
}
