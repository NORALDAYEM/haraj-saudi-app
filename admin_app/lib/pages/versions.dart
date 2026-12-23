import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../session.dart';
import '../ui.dart';

/// التثبيت والإصدارات والتحديثات: توزيع نسخ التطبيق عند المستخدمين،
/// واعتماد آخر نسخة منشورة. أرقام ورسائل التحديث في صفحة «بيانات التحديث».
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

class _VersionsView extends StatelessWidget {
  final AdminSession session;
  final Map<String, dynamic> data;
  final VoidCallback onReload;
  final VoidCallback onCheckGithub;
  const _VersionsView({required this.session, required this.data, required this.onReload, required this.onCheckGithub});

  Future<void> _useLatest(BuildContext context, {required bool force}) async {
    final build = asMap(data['latestRelease'])['build'];
    final sure = await confirm(
      context,
      force ? 'تحديث إلزامي؟' : 'اعتماد النسخة $build؟',
      force ? 'كل من لديه نسخة أقدم من $build سيُطلب منه التحديث قبل استخدام التطبيق.' : 'يظهر «تحديث متاح» لكل من لديه نسخة أقدم من $build.',
      ok: force ? 'نعم، إلزامي' : 'اعتماد',
      danger: force,
    );
    if (!sure || !context.mounted) return;
    final ok = await runAction(
      context,
      session,
      () => session.api.post('/api/admin/versions/use-latest', {'force': force}),
      success: force ? 'اعتُمدت آخر نسخة كتحديث إلزامي' : 'اعتُمدت آخر نسخة كتحديث متاح',
    );
    if (ok) onReload();
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    final canManage = session.can('versions.manage');
    final rel = asMap(d['latestRelease']);
    final auto = asMap(d['auto']);
    final releases = asMapList(d['releases']);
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
        Card(
          child: ListTile(
            leading: Icon(auto['enabled'] == true ? Icons.autorenew_rounded : Icons.sync_disabled_rounded, color: auto['enabled'] == true ? AdminColors.primary : AdminColors.muted),
            title: Text(auto['enabled'] == true ? 'التحديث التلقائي يعمل' : 'التحديث التلقائي متوقف'),
            subtitle: Text(auto['enabled'] != true
                ? 'فعّله من «التحديث التلقائي ورسالته» لتصل رسالة كل إصدار جديد وحدها.'
                : [
                    const {'optional': 'اختياري', 'grace': 'اختياري ثم إلزامي', 'required': 'إلزامي'}[auto['mode']] ?? '',
                    if ((auto['build'] as num? ?? 0) > 0) 'النسخة المعتمدة ${auto['build']}' else 'ينتظر إصداراً تجاوز مدة الانتظار',
                    if ((auto['minBuild'] as num? ?? 0) > 0) 'إلزامي لما قبل ${auto['minBuild']}',
                  ].join(' • ')),
          ),
        ),
        const SectionHeader('آخر نسخة منشورة'),
        Card(
          child: ListTile(
            leading: const Icon(Icons.new_releases_rounded, color: AdminColors.gold),
            title: Text(rel.isEmpty ? 'لم يُفحص بعد' : 'النسخة ${rel['build']} • ${rel['tag']}'),
            subtitle: Text(rel.isEmpty
                ? (d['releaseError']?.toString() ?? 'اضغط «فحص» لجلب آخر إصدار من GitHub')
                : 'نُشرت ${fmtDate(rel['publishedAt'])}'),
            trailing: OutlinedButton(onPressed: onCheckGithub, child: const Text('فحص')),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (canManage && rel.isNotEmpty) ...[
              ActionButton(label: 'اعتمادها كتحديث متاح', icon: Icons.system_update_rounded, onPressed: () => _useLatest(context, force: false)),
              ActionButton(label: 'اعتمادها كتحديث إلزامي', icon: Icons.priority_high_rounded, danger: true, onPressed: () => _useLatest(context, force: true)),
            ],
            if ((rel['apkUrl'] ?? '').toString().isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse('${rel['apkUrl']}'), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('رابط التحميل'),
              ),
          ],
        ),
        if (releases.length > 1) ...[
          const SectionHeader('الإصدارات السابقة'),
          for (final r in releases.skip(1).take(5))
            Card(
              child: ListTile(
                title: Text('النسخة ${r['build']}'),
                subtitle: Text('نُشرت ${fmtDate(r['publishedAt'])}'),
                trailing: '${r['apkUrl'] ?? ''}'.isEmpty
                    ? null
                    : IconButton(tooltip: 'تحميل', icon: const Icon(Icons.download_rounded), onPressed: () => launchUrl(Uri.parse('${r['apkUrl']}'), mode: LaunchMode.externalApplication)),
              ),
            ),
        ],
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
