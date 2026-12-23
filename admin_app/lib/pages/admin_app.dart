import 'package:flutter/material.dart';

import '../brand.dart';
import '../session.dart';
import '../ui.dart';
import 'control_center.dart';
import 'storage.dart' show pickMedia;

/// أجهزة الإدارة: من أي جوال أو متصفح يدخل كل مسؤول، مع الاعتماد والحظر.
class AdminDevicesPage extends StatefulWidget {
  final AdminSession session;
  const AdminDevicesPage({super.key, required this.session});

  @override
  State<AdminDevicesPage> createState() => _AdminDevicesPageState();
}

class _AdminDevicesPageState extends State<AdminDevicesPage> {
  final _key = GlobalKey<LoaderState>();
  bool _busy = false;

  Future<void> _set(Map<String, dynamic> d, String status, String title, String body, String done) async {
    if (_busy) return;
    if (status != 'approved' && !await confirm(context, title, body, ok: title, danger: true)) return;
    if (!mounted) return;
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.patch('/api/admin/devices/${Uri.encodeComponent('${d['username']}')}/${Uri.encodeComponent('${d['id']}')}', {'status': status}),
      success: done,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) await _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Loader(
        key: _key,
        session: widget.session,
        load: () => widget.session.api.get('/api/admin/devices'),
        builder: (context, d, reload) {
          final devices = asMapList(d['devices']);
          return ListView(padding: const EdgeInsets.all(14), children: [
            Text(
              d['approval'] == true
                  ? 'الأجهزة الجديدة لا تدخل إلا بعد اعتمادها هنا.'
                  : 'كل جهاز يدخل بكلمة مرور صحيحة يُعتمد تلقائياً. لاشتراط موافقتك فعّل «الأجهزة الجديدة تحتاج موافقة» من صفحة «قيود الدخول».',
              style: const TextStyle(color: AdminColors.muted, fontSize: 12.5, height: 1.5),
            ),
            SelectableText('عنوان شبكتك الآن: ${ltr(d['ip'])}', style: const TextStyle(color: AdminColors.muted, fontSize: 12.5)),
            const SizedBox(height: 10),
            if (devices.isEmpty) const EmptyView('لا توجد أجهزة مسجلة بعد. يُسجَّل الجهاز عند أول دخول من هذا الإصدار.', icon: Icons.devices_rounded),
            for (final x in devices) ...[_card(x), const SizedBox(height: 8)],
          ]);
        },
      );

  Widget _card(Map<String, dynamic> d) {
    final status = '${d['status']}';
    final name = '${d['deviceName']}';
    final editable = d['canEdit'] == true && d['current'] != true;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(d['web'] == true ? Icons.language_rounded : Icons.smartphone_rounded),
            const SizedBox(width: 10),
            Expanded(child: Text('${d['name']} • $name', style: const TextStyle(fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            switch (status) {
              'approved' => const Pill('معتمد'),
              'blocked' => const Pill('محظور', color: AdminColors.danger),
              _ => const Pill('ينتظر موافقتك', color: AdminColors.gold),
            },
            if (d['current'] == true) const Pill('جهازك الحالي', color: AdminColors.info),
            if (d['owner'] == true) const Pill('المالك', color: AdminColors.gold),
          ]),
          const SizedBox(height: 6),
          Text('آخر استخدام: ${fmtDate(d['lastAt'])} • أول دخول: ${fmtDate(d['firstAt'])}', style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
          Text('الشبكة: ${ltr(d['ip'])}', style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
          if (editable) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (status != 'approved')
                ActionButton(label: status == 'blocked' ? 'رفع الحظر' : 'اعتماد', icon: Icons.check_rounded, onPressed: _busy ? null : () => _set(d, 'approved', '', '', 'اعتُمد الجهاز')),
              if (status != 'blocked')
                ActionButton(label: 'حظر', icon: Icons.block_rounded, outlined: true, danger: true, onPressed: _busy ? null : () => _set(d, 'blocked', 'حظر الجهاز', 'يخرج «$name» فوراً ولا يستطيع الدخول ولو بكلمة مرور صحيحة.', 'حُظر الجهاز')),
              ActionButton(label: 'إزالة', icon: Icons.delete_outline_rounded, outlined: true, onPressed: _busy ? null : () => _set(d, 'removed', 'إزالة الجهاز', 'يخرج «$name» ويُعامل كجهاز جديد عند دخوله.', 'أُزيل الجهاز')),
            ]),
          ],
        ]),
      ),
    );
  }
}

const _securityKeys = [
  ControlSection('الأجهزة والجلسات', Icons.devices_rounded, {
    'adminApp.deviceApproval': '', 'adminApp.maxDevices': '', 'adminApp.singleSession': '', 'adminApp.idleMinutes': '', //
  }),
  ControlSection('من أين يُدخل', Icons.public_rounded, {
    'adminApp.web': 'إيقافه يقصر الدخول على تطبيق الجوال.', 'adminApp.staffPortal': '', 'adminApp.ipAllow': '', //
  }),
  ControlSection('متى يُدخل', Icons.schedule_rounded, {'adminApp.hourFrom': '', 'adminApp.hourTo': ''}),
  ControlSection('حماية المالك', Icons.verified_user_rounded, {'adminApp.ownerExempt': ''}),
];

class AdminSecurityPage extends StatelessWidget {
  final AdminSession session;
  const AdminSecurityPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) => ControlCenterPage(
        session: session,
        sections: _securityKeys,
        intro: 'يطبقها الخادم على كل طلب، فتسري فوراً على من هو داخل الآن. ملف التطبيق يمكن تنزيله، لكن لا يفتحه إلا من تسمح له هذه القيود.',
      );
}

const _identityKeys = [
  ControlSection('الاسم والنصوص', Icons.badge_rounded, {
    'adminApp.title': '', 'adminApp.subtitle': '', 'adminApp.note': '', 'adminApp.installName': '', //
  }),
  ControlSection('الألوان', Icons.palette_rounded, {
    'adminApp.accent': 'لون محدد يسري على كل المسؤولين بدل اختيارهم.', 'adminApp.tone': '', //
  }),
];

class AdminIdentityPage extends StatefulWidget {
  final AdminSession session;
  const AdminIdentityPage({super.key, required this.session});

  @override
  State<AdminIdentityPage> createState() => _AdminIdentityPageState();
}

class _AdminIdentityPageState extends State<AdminIdentityPage> {
  bool _busy = false;

  @override
  void dispose() {
    // ما حُفظ هنا يظهر في التطبيق نفسه دون إعادة فتحه.
    AdminBrand.refresh(widget.session.api);
    super.dispose();
  }

  Future<void> _logo(String url) async {
    setState(() => _busy = true);
    final s = widget.session;
    await runAction(context, s, () async {
      final rev = (await s.api.get('/api/admin/control'))['rev'];
      await s.api.put('/api/admin/control', {'baseRev': rev, 'changes': {'adminApp.logoUrl': url}, 'note': ''});
      await AdminBrand.refresh(s.api);
    }, success: url.isEmpty ? 'عاد الشعار الأصلي' : 'تغيّر شعار صفحة الدخول');
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _pick() async {
    final url = await pickMedia(context, widget.session, square: true, title: 'شعار تطبيق الإدارة');
    if (url != null && url.isNotEmpty && mounted) await _logo(url);
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        ValueListenableBuilder<AdminBrand>(
          valueListenable: AdminBrand.current,
          builder: (context, b, _) => Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(children: [
                  AdminLogo(url: b.logoUrl, size: 52),
                  const SizedBox(width: 12),
                  Expanded(child: Text(b.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800))),
                  if (b.logoUrl.isNotEmpty)
                    IconButton(tooltip: 'الشعار الأصلي', onPressed: _busy ? null : () => _logo(''), icon: const Icon(Icons.restart_alt_rounded)),
                  IconButton(tooltip: 'تغيير الشعار', onPressed: _busy ? null : _pick, icon: const Icon(Icons.add_photo_alternate_rounded)),
                ]),
              ),
            ),
          ),
        ),
        Expanded(child: ControlCenterPage(session: widget.session, sections: _identityKeys)),
      ]);
}

/// شعار الإدارة: صورة من المخزن أو الأيقونة الرسمية.
class AdminLogo extends StatelessWidget {
  final String url;
  final double size;
  const AdminLogo({super.key, required this.url, this.size = 84});

  @override
  Widget build(BuildContext context) {
    // التطبيق المنشور يُبنى من جذر المستودع، وهذه الحزمة جزء منه.
    final official = Image.asset(
      'packages/haraj_admin/assets/icon/admin_icon.png',
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Icon(Icons.admin_panel_settings_rounded, color: Colors.white, size: size * 0.52),
    );
    return SizedBox.square(
      dimension: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.31),
        child: url.isEmpty ? official : Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => official),
      ),
    );
  }
}
