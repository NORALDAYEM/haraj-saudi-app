import 'package:flutter/material.dart';

import '../control_kit.dart';
import '../session.dart';
import '../ui.dart';
import 'color_picker.dart';
import 'sound_player.dart';

/// تنبيهات شاشة الجوال (Firebase): حالة الربط، وصوت كل نوع ولونه وصورته، وتجربة حقيقية على جوال مستخدم.
class PushSettingsPage extends StatefulWidget {
  final AdminSession session;
  const PushSettingsPage({super.key, required this.session});

  @override
  State<PushSettingsPage> createState() => _PushSettingsPageState();
}

class _PushSettingsPageState extends State<PushSettingsPage> {
  final _key = GlobalKey<LoaderState>();

  @override
  Widget build(BuildContext context) => Loader(
        key: _key,
        session: widget.session,
        load: () => widget.session.api.get('/api/admin/push'),
        builder: (context, d, reload) => _PushForm(session: widget.session, data: d, reload: reload),
      );
}

class _PushForm extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> data;
  final VoidCallback reload;
  const _PushForm({required this.session, required this.data, required this.reload});

  @override
  State<_PushForm> createState() => _PushFormState();
}

class _PushFormState extends State<_PushForm> {
  /// التعديلات غير المحفوظة: «نوع.حقل» أو حقل عام.
  final Map<String, Object> _draft = {};
  bool _busy = false;
  Map<String, dynamic>? _user;
  String _testCategory = 'chat';

  Map<String, dynamic> get _config => asMap(widget.data['config']);
  Map<String, dynamic> get _tones => asMap(widget.data['tones']);

  Map<String, String> get _toneUrls => {for (final t in asMapList(widget.data['customTones'])) '${t['id']}': '${t['url']}'};

  Object? _value(String key, Object? saved) => _draft[key] ?? saved;

  void _set(String key, Object value, Object? saved) => setState(() => value == saved ? _draft.remove(key) : _draft[key] = value);

  Future<void> _save() async {
    final flat = <String, dynamic>{for (final e in _draft.entries) if (e.key.contains('.')) e.key: e.value};
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put('/api/admin/push', {
        for (final e in _draft.entries)
          if (!e.key.contains('.')) e.key: e.value,
        if (flat.isNotEmpty) 'categories': nestKeys(flat),
      }),
      success: 'حُفظ. الصوت الجديد يصل لكل جوال بعد أول فتح للتطبيق',
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _draft.clear();
    });
    if (ok) widget.reload();
  }

  Future<void> _test() async {
    final user = _user;
    if (user == null) {
      showMsg(context, 'اختر المستخدم الذي سيصله الإشعار', error: true);
      return;
    }
    await runAction(
      context,
      widget.session,
      () => widget.session.api.post('/api/admin/push/test', {'userId': user['userId'], 'category': _testCategory}),
      success: 'قبلت Firebase الإشعار. يظهر على الجوال خلال ثوانٍ',
    );
    if (mounted) widget.reload();
  }

  @override
  Widget build(BuildContext context) {
    final s = asMap(widget.data['status']);
    final categories = asMapList(_config['categories']);
    return UnsavedScope(
      count: _draft.length,
      onDiscard: () => setState(_draft.clear),
      child: Column(children: [
        Expanded(
          child: ListView(padding: const EdgeInsets.all(14), children: [
            _status(s),
            const SizedBox(height: 10),
            SectionCard(title: 'إعدادات عامة', icon: Icons.tune_rounded, children: [
              _switch('enabled', 'تنبيهات شاشة الجوال', _config['enabled'], 'إيقافها يوقف كل الأنواع، وتبقى الإشعارات داخل التطبيق.'),
              _switch('hideText', 'إخفاء محتوى الإشعار للجميع', _config['hideText'], 'يظهر نوع التنبيه فقط دون نص الرسالة. ويستطيع كل مستخدم اختياره لنفسه.'),
            ]),
            const SizedBox(height: 10),
            for (final c in categories) ...[_category(c), const SizedBox(height: 10)],
            SectionCard(title: 'تجربة على جوال حقيقي', icon: Icons.send_to_mobile_rounded, children: [
              UserPickerField(session: widget.session, onSelected: (u) => setState(() => _user = u)),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _testCategory,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'نوع التنبيه'),
                items: [for (final c in categories) DropdownMenuItem(value: '${c['id']}', child: Text('${c['label']}'))],
                onChanged: (v) => setState(() => _testCategory = v ?? _testCategory),
              ),
              const SizedBox(height: 10),
              ActionButton(label: 'إرسال إشعار تجريبي', icon: Icons.send_rounded, onPressed: s['server'] == true && widget.session.can('push.test') ? _test : null),
              const SizedBox(height: 6),
              const Text('احفظ التعديلات أولاً. ولتجربته والتطبيق مغلق: أغلق التطبيق في ذلك الجوال ثم أرسل.', style: TextStyle(color: AdminColors.muted, fontSize: 12)),
            ]),
          ]),
        ),
        SaveBar(count: _draft.length, busy: _busy, onDiscard: () => setState(_draft.clear), onSave: _save),
      ]),
    );
  }

  Widget _status(Map<String, dynamic> s) {
    final server = s['server'] == true;
    final android = s['android'] == true;
    Widget row(bool ok, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(ok ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, size: 20, color: ok ? AdminColors.primary : AdminColors.gold),
            const SizedBox(width: 8),
            Expanded(child: Text(text)),
          ]),
        );
    return SectionCard(
      title: server && android ? 'الربط مع Firebase مكتمل' : 'أكمل الربط مع Firebase',
      subtitle: 'الخدمة المجانية التي توصل الإشعار والتطبيق مغلق',
      icon: Icons.cloud_sync_rounded,
      children: [
        row(server, 'ملف حساب الخدمة في «المفاتيح والربط»'),
        row(android, 'ملف google-services.json لتطبيق أندرويد باسم الحزمة ${ltr(s['packageName'])}'),
        row((s['devices'] as num? ?? 0) > 0, 'نسخة جديدة من تطبيق المستخدمين بُنيت بعد إضافة الملفين وثُبّتت على جوال واحد على الأقل'),
        if (s['sameProject'] == false)
          const Text('الملفان من مشروعين مختلفين في Firebase، فلن يصل أي إشعار. حمّلهما من المشروع نفسه.', style: TextStyle(color: AdminColors.danger)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 6, children: [
          Pill('الجوالات: ${fmtNum(s['devices'])}'),
          Pill('المستخدمون: ${fmtNum(s['users'])}'),
          if ((s['blocked'] as num? ?? 0) > 0) Pill('إشعاراتها مقفلة من الجوال: ${fmtNum(s['blocked'])}', color: AdminColors.danger),
          Pill('أُرسل اليوم: ${fmtNum(s['sentToday'])}'),
          if ((s['failedToday'] as num? ?? 0) > 0) Pill('فشل اليوم: ${fmtNum(s['failedToday'])}', color: AdminColors.danger),
        ]),
        if ('${s['lastError'] ?? ''}'.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('آخر خطأ: ${ltr(s['lastError'])} • ${fmtRiyadh(s['lastErrorAt'])}', style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
        ],
      ],
    );
  }

  Widget _switch(String key, String title, Object? saved, [String? help]) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: help == null ? null : Text(help),
        value: _value(key, saved) == true,
        onChanged: (v) => _set(key, v, saved == true),
      );

  Widget _category(Map<String, dynamic> c) {
    final id = '${c['id']}';
    final color = '${_value('$id.color', c['color'])}';
    final on = _value('$id.enabled', c['enabled']) == true;
    return SectionCard(
      title: '${c['label']}',
      icon: Icons.notifications_active_rounded,
      color: hexToColor(color),
      children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('عام'), icon: Icon(Icons.phonelink_ring_rounded)),
            ButtonSegment(value: false, label: Text('داخلي'), icon: Icon(Icons.notifications_rounded)),
          ],
          selected: {on},
          onSelectionChanged: (v) => _set('$id.enabled', v.first, c['enabled'] == true),
        ),
        const SizedBox(height: 8),
        if (!on)
          const Text('يظهر في الجرس داخل التطبيق فقط، ولا يظهر على شاشة الجوال.', style: TextStyle(color: AdminColors.muted, fontSize: 12))
        else ...[
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                key: ValueKey('$id.tone.${_value('$id.tone', c['tone'])}'),
                initialValue: '${_value('$id.tone', c['tone'])}',
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'الصوت'),
                items: [for (final t in _tones.entries) DropdownMenuItem(value: t.key, child: Text('${t.value}'))],
                onChanged: (v) => v == null ? null : _set('$id.tone', v, c['tone']),
              ),
            ),
            const SizedBox(width: 6),
            SoundPlayButton(_toneUrls['${_value('$id.tone', c['tone'])}'] ?? '${_value('$id.tone', c['tone'])}'),
            const SizedBox(width: 6),
            ColorDot(color: color, title: 'لون ${c['label']}', onChanged: (v) => _set('$id.color', v, c['color'])),
          ]),
          _switch('$id.popup', 'ينبثق أعلى الشاشة', c['popup'], 'إيقافه: يصل بهدوء إلى شريط الإشعارات.'),
          _switch('$id.image', 'إظهار الصورة', c['image'], 'صورة الإعلان أو صورة المرسل.'),
        ],
      ],
    );
  }
}

/// مربع لون يفتح منتقي الألوان.
class ColorDot extends StatelessWidget {
  final String color;
  final String title;
  final bool allowEmpty;
  final ValueChanged<String> onChanged;
  const ColorDot({super.key, required this.color, required this.title, required this.onChanged, this.allowEmpty = false});

  @override
  Widget build(BuildContext context) {
    final c = hexToColor(color);
    return Tooltip(
      message: title,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          final v = await showAdminColorPicker(context, initial: color, allowEmpty: allowEmpty, title: title);
          if (v != null) onChanged(v);
        },
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: c ?? Colors.transparent, borderRadius: BorderRadius.circular(12), border: Border.all(color: AdminColors.border)),
          child: c == null ? const Icon(Icons.auto_awesome_rounded, size: 18, color: AdminColors.muted) : null,
        ),
      ),
    );
  }
}
