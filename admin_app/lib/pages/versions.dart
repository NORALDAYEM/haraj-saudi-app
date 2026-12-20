import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../session.dart';
import '../ui.dart';

/// التثبيت والإصدارات والتحديثات: توزيع نسخ التطبيق عند المستخدمين،
/// أحدث نسخة وأقل نسخة مسموحة (تحديث إلزامي)، ورابط ورسالة التحديث.
class VersionsPage extends StatefulWidget {
  final AdminSession session;
  const VersionsPage({super.key, required this.session});

  @override
  State<VersionsPage> createState() => _VersionsPageState();
}

class _VersionsPageState extends State<VersionsPage> {
  final _key = GlobalKey<LoaderState>();
  bool _refresh = false;

  @override
  Widget build(BuildContext context) {
    return Loader(
      key: _key,
      session: widget.session,
      load: () => widget.session.api.get('/api/admin/versions${_refresh ? '?refresh=1' : ''}'),
      builder: (context, d, reload) => _VersionsView(
        key: ValueKey(d.hashCode),
        session: widget.session,
        data: d,
        onReload: reload,
        onCheckGithub: () {
          _refresh = true;
          _key.currentState?.reload().whenComplete(() => _refresh = false);
        },
      ),
    );
  }
}

class _VersionsView extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> data;
  final VoidCallback onReload;
  final VoidCallback onCheckGithub;
  const _VersionsView({super.key, required this.session, required this.data, required this.onReload, required this.onCheckGithub});

  @override
  State<_VersionsView> createState() => _VersionsViewState();
}

class _VersionsViewState extends State<_VersionsView> {
  late final cfg = asMap(widget.data['config']);
  late final _latest = TextEditingController(text: '${cfg['latestBuild'] ?? 0}');
  late final _min = TextEditingController(text: '${cfg['minBuild'] ?? 0}');
  late final _url = TextEditingController(text: '${cfg['updateUrl'] ?? ''}');
  late final _msg = TextEditingController(text: '${cfg['updateMessage'] ?? ''}');

  @override
  void dispose() {
    _latest.dispose();
    _min.dispose();
    _url.dispose();
    _msg.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final latest = int.tryParse(_latest.text.trim()) ?? 0;
    final min = int.tryParse(_min.text.trim()) ?? 0;
    if (min > latest && latest > 0) {
      showMsg(context, 'أقل نسخة مسموحة لا تكون أحدث من آخر نسخة', error: true);
      return;
    }
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put('/api/admin/app-config', {
        'latestBuild': latest,
        'minBuild': min,
        'updateUrl': _url.text.trim(),
        'updateMessage': _msg.text.trim(),
      }),
      success: 'تم حفظ إعدادات التحديث',
    );
    if (ok) widget.onReload();
  }

  Future<void> _useLatest({required bool force}) async {
    if (force &&
        !await confirm(context, 'تحديث إلزامي؟', 'كل من لديه نسخة أقدم سيُطلب منه التحديث قبل استخدام التطبيق.', ok: 'نعم، إلزامي')) {
      return;
    }
    if (!mounted) return;
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.post('/api/admin/versions/use-latest', {'force': force}),
      success: force ? 'اعتُمدت آخر نسخة كتحديث إلزامي' : 'اعتُمدت آخر نسخة كتحديث متاح',
    );
    if (ok) widget.onReload();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final rel = asMap(d['latestRelease']);
    final builds = asMapList(d['builds']);
    final total = (d['activeDevices'] as num?)?.toInt() ?? 0;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            SizedBox(width: 170, child: StatTile(label: 'أجهزة نشطة (30 يوماً)', value: fmtNum(total), icon: Icons.phone_android_rounded)),
            SizedBox(width: 170, child: StatTile(label: 'كل التثبيتات', value: fmtNum(d['totalDevices']), icon: Icons.download_done_rounded)),
            if (d['upToDate'] != null)
              SizedBox(width: 170, child: StatTile(label: 'على آخر نسخة', value: fmtNum(d['upToDate']), icon: Icons.verified_rounded)),
          ],
        ),
        const SectionHeader('آخر نسخة منشورة'),
        Card(
          child: ListTile(
            leading: const Icon(Icons.new_releases_rounded, color: AdminColors.gold),
            title: Text(rel.isEmpty ? 'لم يُفحص بعد' : 'النسخة ${rel['build']} • ${rel['tag']}'),
            subtitle: Text(rel.isEmpty
                ? (d['releaseError']?.toString() ?? 'اضغط «فحص» لجلب آخر إصدار من GitHub')
                : 'نُشرت ${fmtDate(rel['publishedAt'])}'),
            trailing: OutlinedButton(onPressed: widget.onCheckGithub, child: const Text('فحص')),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => _useLatest(force: false),
              icon: const Icon(Icons.system_update_rounded),
              label: const Text('اعتمادها كتحديث متاح'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AdminColors.danger),
              onPressed: () => _useLatest(force: true),
              icon: const Icon(Icons.priority_high_rounded),
              label: const Text('اعتمادها كتحديث إلزامي'),
            ),
            if ((rel['apkUrl'] ?? '').toString().isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse('${rel['apkUrl']}'), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('رابط التحميل'),
              ),
          ],
        ),
        const SectionHeader('إعدادات التحديث'),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _latest,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'أحدث نسخة (رقم البناء)', helperText: 'من لديه أقدم يرى «تحديث متاح»'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _min,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'أقل نسخة مسموحة', helperText: 'الأقدم منها يُطلب منه التحديث إلزامياً (0 = بلا)'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _url,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'رابط التحديث (https)', helperText: 'فارغ = صفحة آخر إصدار على GitHub'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _msg,
          maxLines: 2,
          maxLength: 300,
          decoration: const InputDecoration(labelText: 'رسالة التحديث للمستخدمين'),
        ),
        FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save_rounded), label: const Text('حفظ')),
        const SectionHeader('النسخ المثبتة عند المستخدمين'),
        if (builds.isEmpty) const EmptyView('لا توجد بيانات أجهزة بعد', icon: Icons.phone_android_rounded),
        for (final b in builds)
          Card(
            child: ListTile(
              leading: Icon(
                b['blocked'] == true
                    ? Icons.block_rounded
                    : (b['outdated'] == true ? Icons.update_rounded : Icons.check_circle_rounded),
                color: b['blocked'] == true
                    ? AdminColors.danger
                    : (b['outdated'] == true ? AdminColors.gold : AdminColors.primary),
              ),
              title: Text('النسخة ${b['build']}'),
              subtitle: Text(b['blocked'] == true
                  ? 'مطلوب منها تحديث إلزامي'
                  : (b['outdated'] == true ? 'يظهر لها «تحديث متاح»' : 'محدّثة')),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(fmtNum(b['count']), style: const TextStyle(fontWeight: FontWeight.w900)),
                  if (total > 0)
                    Text('${((b['count'] as num) * 100 / total).round()}%', style: const TextStyle(color: AdminColors.muted, fontSize: 11)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
