import 'package:flutter/material.dart';

import '../session.dart';
import '../ui.dart';
import 'settings.dart' show pickAndUploadAdminImage;

class NotificationsPage extends StatefulWidget {
  final AdminSession session;
  const NotificationsPage({super.key, required this.session});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final _key = GlobalKey<LoaderState>();
  final titleCtrl = TextEditingController();
  final bodyCtrl = TextEditingController();
  final userCtrl = TextEditingController();
  String _imageUrl = '';
  bool _uploading = false;
  bool _toAll = true;
  bool _sending = false;

  @override
  void dispose() {
    titleCtrl.dispose();
    bodyCtrl.dispose();
    userCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final title = titleCtrl.text.trim();
    if (title.isEmpty) {
      showMsg(context, 'اكتب عنوان الإشعار', error: true);
      return;
    }
    if (!_toAll && userCtrl.text.trim().isEmpty) {
      showMsg(context, 'اكتب معرّف المستخدم', error: true);
      return;
    }
    if (_toAll &&
        !await confirm(context, 'إرسال للجميع', 'سيصل هذا الإشعار لكل مستخدمي التطبيق. متابعة؟',
            ok: 'إرسال')) {
      return;
    }
    if (!mounted) return;
    setState(() => _sending = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.post('/api/admin/notifications', {
        'title': title,
        'body': bodyCtrl.text.trim(),
        'audience': _toAll ? 'all' : userCtrl.text.trim(),
        if (_imageUrl.isNotEmpty) 'imageUrl': _imageUrl,
      }),
      success: 'تم إرسال الإشعار',
    );
    if (mounted) setState(() => _sending = false);
    if (ok) {
      _imageUrl = '';
      titleCtrl.clear();
      bodyCtrl.clear();
      _key.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Loader(
      key: _key,
      session: widget.session,
      load: () => widget.session.api.get('/api/admin/notifications'),
      builder: (context, d, reload) {
        final list = asMapList(d['notifications']);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('إشعار جديد', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 10),
                    TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'العنوان')),
                    const SizedBox(height: 10),
                    TextField(
                      controller: bodyCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(labelText: 'النص'),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (_imageUrl.isNotEmpty)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: NetImage(_imageUrl, width: 72, height: 48),
                          ),
                        TextButton.icon(
                          onPressed: _uploading
                              ? null
                              : () async {
                                  setState(() => _uploading = true);
                                  final url = await pickAndUploadAdminImage(context, widget.session);
                                  if (mounted) {
                                    setState(() {
                                      _uploading = false;
                                      if (url != null && url.isNotEmpty) _imageUrl = url;
                                    });
                                  }
                                },
                          icon: const Icon(Icons.image_rounded),
                          label: Text(_uploading ? 'جاري الرفع...' : _imageUrl.isEmpty ? 'صورة للإشعار (اختياري)' : 'تغيير الصورة'),
                        ),
                        if (_imageUrl.isNotEmpty)
                          IconButton(onPressed: () => setState(() => _imageUrl = ''), icon: const Icon(Icons.close_rounded)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: true, label: Text('كل المستخدمين'), icon: Icon(Icons.public_rounded)),
                        ButtonSegment(value: false, label: Text('مستخدم محدد'), icon: Icon(Icons.person_rounded)),
                      ],
                      selected: {_toAll},
                      onSelectionChanged: (v) => setState(() => _toAll = v.first),
                    ),
                    if (!_toAll) ...[
                      const SizedBox(height: 10),
                      // بحث تلقائي بالرقم أو الاسم بدل كتابة المعرّف.
                      UserPickerField(
                        session: widget.session,
                        label: 'المستخدم المستهدف',
                        onSelected: (u) => userCtrl.text = u?['userId']?.toString() ?? '',
                      ),
                    ],
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _sending ? null : _send,
                      icon: const Icon(Icons.send_rounded),
                      label: Text(_sending ? 'جاري الإرسال...' : 'إرسال'),
                    ),
                  ],
                ),
              ),
            ),
            const SectionHeader('الإشعارات المرسلة'),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('لا توجد إشعارات بعد', textAlign: TextAlign.center, style: TextStyle(color: AdminColors.muted)),
              ),
            for (final n in list)
              Card(
                child: ListTile(
                  leading: Icon(
                    n['audience'] == 'all' ? Icons.campaign_rounded : Icons.person_pin_rounded,
                    color: n['audience'] == 'all' ? AdminColors.gold : AdminColors.info,
                  ),
                  title: Text(n['title']?.toString() ?? ''),
                  subtitle: Text(
                      '${(n['body'] ?? '').toString()}\n${n['audience'] == 'all' ? 'للجميع' : 'إلى ${n['audience']}'} • ${n['by']} • ${fmtDate(n['createdAt'])}'),
                  isThreeLine: true,
                ),
              ),
          ],
        );
      },
    );
  }
}
