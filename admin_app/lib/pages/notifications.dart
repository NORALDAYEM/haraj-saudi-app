import 'package:flutter/material.dart';

import '../session.dart';
import '../ui.dart';
import 'color_picker.dart' show hexToColor;
import 'push_settings.dart' show ColorDot;
import 'settings.dart' show pickAndUploadAdminImage;
import 'sound_player.dart';
import 'users.dart' show userName;

/// إرسال إشعار: داخلي (الجرس فقط) أو عام (الجرس وشاشة الجوال)، بصورة ونغمة ولون وتأثير وأزرار.
class NotificationsPage extends StatelessWidget {
  final AdminSession session;
  const NotificationsPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) => Loader(
        session: session,
        load: () async {
          final r = await Future.wait([session.api.get('/api/admin/notifications'), session.api.get('/api/admin/notifications/options')]);
          return {...r[0], 'options': r[1]};
        },
        builder: (context, d, reload) => _SendForm(session: session, options: asMap(d['options']), sent: asMapList(d['notifications']), onSent: reload),
      );
}

class _Btn {
  final text = TextEditingController();
  final value = TextEditingController();
  String action = 'screen';
  String? screen;

  String get target => action == 'screen' || action == 'category' ? screen ?? '' : value.text.trim();
  void dispose() {
    text.dispose();
    value.dispose();
  }
}

class _SendForm extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> options;
  final List<Map<String, dynamic>> sent;
  final VoidCallback onSent;
  const _SendForm({required this.session, required this.options, required this.sent, required this.onSent});

  @override
  State<_SendForm> createState() => _SendFormState();
}

class _SendFormState extends State<_SendForm> {
  static const _groups = {'all': 'كل المستخدمين', 'group:customer': 'العملاء فقط', 'group:driver': 'السائقون فقط', 'group:business': 'حسابات الأعمال فقط'};
  static const _actions = {'screen': 'شاشة في التطبيق', 'listing': 'إعلان', 'category': 'قسم', 'url': 'رابط'};
  final _title = TextEditingController();
  final _body = TextEditingController();
  final List<_Btn> _buttons = [];
  late final bool _canAll = widget.session.can('notifications.broadcast');
  late String _audience = _canAll ? 'all' : 'user';
  Map<String, dynamic>? _user;
  int _picker = 0;
  String _scope = 'all';
  bool _ad = false;
  String _image = '';
  String _tone = '';
  String _color = '';
  String _effect = '';
  bool _uploading = false;
  bool _sending = false;

  Map<String, String> _names(String key) => {for (final e in asMap(widget.options[key]).entries) e.key: '${e.value}'};
  late final Map<String, String> _audiences = {
    if (_canAll) ..._groups,
    if (_canAll) for (final c in asMapList(widget.options['countries'])) 'country:${c['id']}': 'مستخدمو ${c['label']}',
    'user': 'مستخدم محدد',
  };

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    for (final b in _buttons) {
      b.dispose();
    }
    super.dispose();
  }

  String _toneSource(String id) {
    for (final t in asMapList(widget.options['customTones'])) {
      if (t['id'] == id) return '${t['url']}';
    }
    return id;
  }

  Future<void> _send() async {
    final title = _title.text.trim();
    if (title.isEmpty) return showMsg(context, 'اكتب عنوان الإشعار', error: true);
    final one = _audience == 'user';
    if (one && _user == null) return showMsg(context, 'اختر المستخدم', error: true);
    for (final b in _buttons) {
      if (b.text.text.trim().isEmpty || b.target.isEmpty) return showMsg(context, 'أكمل نص كل زر ووجهته، أو احذفه', error: true);
    }
    final who = one ? userName(_user!) : _audiences[_audience]!;
    if (!one && !await confirm(context, 'إرسال إلى: $who', 'سيصل الإشعار «$title» ${_scope == 'bell' ? 'إلى الجرس داخل التطبيق فقط' : 'إلى الجرس وشاشة الجوال'}. لا يمكن سحبه بعد الإرسال.', ok: 'إرسال')) return;
    if (!mounted) return;
    setState(() => _sending = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.post('/api/admin/notifications', {
        'title': title,
        'body': _body.text.trim(),
        'audience': one ? _user!['userId'] : _audience,
        'scope': _scope,
        'layout': _ad ? 'ad' : 'normal',
        if (_image.isNotEmpty) 'imageUrl': _image,
        if (_tone.isNotEmpty && _scope == 'all') 'tone': _tone,
        if (_color.isNotEmpty) 'color': _color,
        if (_effect.isNotEmpty) 'effect': _effect,
        if (_buttons.isNotEmpty) 'buttons': [for (final b in _buttons) {'text': b.text.text.trim(), 'action': b.action, 'value': b.target}],
      }),
      success: 'أُرسل الإشعار إلى: $who',
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (!ok) return;
    for (final b in _buttons) {
      b.dispose();
    }
    setState(() {
      _buttons.clear();
      _image = _tone = _color = _effect = '';
      _ad = false;
      _user = null;
      _picker++;
      _title.clear();
      _body.clear();
    });
    widget.onSent();
  }

  Widget _drop(String label, Map<String, String> items, String value, ValueChanged<String> onChanged) => DropdownButtonFormField<String>(
        key: ValueKey('$label-$value-$_picker'),
        isExpanded: true,
        initialValue: items.containsKey(value) ? value : null,
        decoration: InputDecoration(labelText: label),
        items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
        onChanged: (v) => v == null ? null : onChanged(v),
      );

  Widget _buttonCard(_Btn b) => Card(
        key: ObjectKey(b),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: TextField(controller: b.text, maxLength: 30, decoration: const InputDecoration(labelText: 'نص الزر'), onChanged: (_) => setState(() {}))),
              IconButton(
                tooltip: 'حذف الزر',
                icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger),
                onPressed: () => setState(() {
                  _buttons.remove(b);
                  WidgetsBinding.instance.addPostFrameCallback((_) => b.dispose());
                }),
              ),
            ]),
            _drop('ماذا يفتح؟', _actions, b.action, (v) => setState(() {
                  b.action = v;
                  b.screen = null;
                })),
            const SizedBox(height: 8),
            if (b.action == 'screen' || b.action == 'category')
              _drop(b.action == 'screen' ? 'الشاشة' : 'القسم', _names(b.action == 'screen' ? 'screens' : 'categories'), b.screen ?? '', (v) => setState(() => b.screen = v))
            else
              TextField(
                controller: b.value,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: b.action == 'url' ? 'الرابط (https)' : 'معرّف الإعلان'),
              ),
          ]),
        ),
      );

  /// شكل الإشعار كما يظهر في صفحة الجرس.
  Widget _preview() {
    final accent = hexToColor(_color) ?? AdminColors.gold;
    final title = _title.text.trim().isEmpty ? 'عنوان الإشعار' : _title.text.trim();
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: accent.withValues(alpha: 0.6))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_ad && _image.isNotEmpty) NetImage(_image, height: 140, width: double.infinity),
        ListTile(
          leading: Icon(Icons.campaign_rounded, color: accent),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: _body.text.trim().isEmpty ? null : Text(_body.text.trim()),
          trailing: !_ad && _image.isNotEmpty ? ClipRRect(borderRadius: BorderRadius.circular(8), child: NetImage(_image, width: 52, height: 52)) : null,
        ),
        for (final b in _buttons)
          Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: OutlinedButton(onPressed: null, child: Text(b.text.text.trim().isEmpty ? 'زر' : b.text.text.trim()))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    const muted = TextStyle(color: AdminColors.muted, fontSize: 12.5, height: 1.5);
    const gap = SizedBox(height: 10);
    return ListView(padding: const EdgeInsets.all(14), children: [
      SectionCard(title: 'أين يظهر؟', icon: Icons.place_rounded, children: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'all', label: Text('عام'), icon: Icon(Icons.phonelink_ring_rounded)),
            ButtonSegment(value: 'bell', label: Text('داخلي'), icon: Icon(Icons.notifications_rounded)),
          ],
          selected: {_scope},
          onSelectionChanged: (v) => setState(() => _scope = v.first),
        ),
        const SizedBox(height: 8),
        Text(_scope == 'all' ? 'في الجرس وعلى شاشة الجوال، ويصل والتطبيق مغلق.' : 'في الجرس داخل التطبيق فقط، بلا تنبيه على شاشة الجوال.', style: muted),
      ]),
      gap,
      SectionCard(title: 'المحتوى', icon: Icons.edit_note_rounded, children: [
        TextField(controller: _title, maxLength: 120, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'العنوان')),
        TextField(controller: _body, maxLines: 3, maxLength: 500, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'النص')),
        Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          TextButton.icon(
            onPressed: _uploading
                ? null
                : () async {
                    setState(() => _uploading = true);
                    final url = await pickAndUploadAdminImage(context, widget.session);
                    if (!mounted) return;
                    setState(() {
                      _uploading = false;
                      if (url != null && url.isNotEmpty) _image = url;
                    });
                  },
            icon: const Icon(Icons.image_rounded),
            label: Text(_uploading ? 'جاري الرفع...' : _image.isEmpty ? 'إضافة صورة' : 'تغيير الصورة'),
          ),
          if (_image.isNotEmpty) IconButton(tooltip: 'إزالة الصورة', onPressed: () => setState(() => _image = ''), icon: const Icon(Icons.close_rounded)),
        ]),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: _ad, onChanged: (v) => setState(() => _ad = v), title: const Text('بطاقة إعلان'), subtitle: const Text('صورة كبيرة وأزرار ظاهرة في صفحة الجرس')),
      ]),
      gap,
      SectionCard(title: 'الشكل والصوت', icon: Icons.auto_awesome_rounded, children: [
        if (_scope == 'all') ...[
          Row(children: [
            Expanded(child: _drop('نغمة الجوال', {'': 'النغمة المعتادة', ..._names('tones')}, _tone, (v) => setState(() => _tone = v))),
            const SizedBox(width: 8),
            SoundPlayButton(_toneSource(_tone)),
          ]),
          gap,
        ],
        Row(children: [
          Expanded(child: _drop('تأثير عند فتحه', {'': 'بدون تأثير', ..._names('effects')}, _effect, (v) => setState(() => _effect = v))),
          const SizedBox(width: 8),
          ColorDot(color: _color, title: 'لون الإشعار', allowEmpty: true, onChanged: (v) => setState(() => _color = v)),
        ]),
      ]),
      gap,
      SectionCard(title: 'الأزرار', subtitle: 'حتى 3 أزرار، تظهر عند فتح الإشعار', icon: Icons.smart_button_rounded, children: [
        for (final b in _buttons) _buttonCard(b),
        OutlinedButton.icon(onPressed: _buttons.length >= 3 ? null : () => setState(() => _buttons.add(_Btn())), icon: const Icon(Icons.add_rounded), label: const Text('إضافة زر')),
      ]),
      gap,
      SectionCard(title: 'المستلمون', icon: Icons.groups_rounded, children: [
        if (_audiences.length > 1) _drop('إلى من؟', _audiences, _audience, (v) => setState(() {
              _audience = v;
              _user = null;
            })),
        if (_audience == 'user') ...[
          gap,
          UserPickerField(key: ValueKey(_picker), session: widget.session, label: 'المستخدم المستهدف', onSelected: (u) => _user = u),
        ],
      ]),
      const SectionHeader('معاينة'),
      _preview(),
      const SizedBox(height: 14),
      FilledButton.icon(onPressed: _sending ? null : _send, icon: const Icon(Icons.send_rounded), label: Text(_sending ? 'جاري الإرسال...' : 'إرسال')),
      const SectionHeader('الإشعارات المرسلة'),
      if (widget.sent.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('لا توجد إشعارات بعد', textAlign: TextAlign.center, style: TextStyle(color: AdminColors.muted))),
      for (final n in widget.sent)
        Card(
          child: ListTile(
            leading: Icon(n['scope'] == 'bell' ? Icons.notifications_rounded : Icons.phonelink_ring_rounded, color: hexToColor('${n['color'] ?? ''}') ?? AdminColors.gold),
            title: Text('${n['title'] ?? ''}'),
            subtitle: Text('${n['body'] ?? ''}\n${n['scope'] == 'bell' ? 'داخلي' : 'عام'} • ${_groups[n['audience']] ?? _audiences[n['audience']] ?? 'إلى ${ltr(n['audience'])}'} • ${n['by']} • ${fmtDate(n['createdAt'])}'),
            isThreeLine: true,
          ),
        ),
    ]);
  }
}
