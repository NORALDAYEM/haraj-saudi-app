import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../session.dart';
import '../ui.dart';
import 'color_picker.dart';
import 'storage.dart' show MediaField;

Color? _hex(Object? v) {
  final s = '${v ?? ''}';
  if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(s)) return null;
  return Color(int.parse('FF${s.substring(1)}', radix: 16));
}

Widget _colorTile(BuildContext context, String label, String value, ValueChanged<String> onChanged, {bool allowEmpty = true}) {
  final c = _hex(value);
  return ListTile(
    contentPadding: EdgeInsets.zero,
    leading: CircleAvatar(backgroundColor: c ?? AdminColors.surface, child: c == null ? const Icon(Icons.auto_awesome_rounded, size: 16) : null),
    title: Text(label),
    subtitle: Text(c == null ? 'تلقائي' : value),
    trailing: TextButton(
      onPressed: () async {
        final v = await showAdminColorPicker(context, initial: value, allowEmpty: allowEmpty, title: label);
        if (v != null) onChanged(v);
      },
      child: const Text('اختيار'),
    ),
  );
}

const _placeOptions = {'all': 'كل التطبيق', 'home': 'الرئيسية', 'login': 'شاشة الدخول'};

// ═══════════════════════ الخلفيات الحية ═══════════════════════

/// محرر مشترك للخلفيات الحية: يحمّل الإعدادات ويعرض قسماً واحداً (موسيقى/فيديو/تأثيرات).
class _AmbienceEditor extends StatefulWidget {
  final AdminSession session;
  final String part;
  final Map<String, dynamic> data;
  final VoidCallback onSaved;
  const _AmbienceEditor({super.key, required this.session, required this.part, required this.data, required this.onSaved});

  @override
  State<_AmbienceEditor> createState() => _AmbienceEditorState();
}

class _AmbienceEditorState extends State<_AmbienceEditor> {
  late final Map<String, dynamic> _v = Map<String, dynamic>.from(asMap(widget.data[widget.part]));
  bool _busy = false;

  Future<void> _save() async {
    setState(() => _busy = true);
    final ok = await runAction(context, widget.session, () => widget.session.api.put('/api/admin/ambience', {widget.part: _v}), success: 'تم الحفظ والتطبيق على المستخدمين');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) widget.onSaved();
  }

  Widget _places(String key, {Map<String, String> options = _placeOptions}) {
    final list = [for (final x in (_v[key] as List? ?? const [])) '$x'];
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final e in options.entries)
        FilterChip(
          label: Text(e.value),
          selected: list.contains(e.key),
          onSelected: (on) => setState(() {
            on ? list.add(e.key) : list.remove(e.key);
            _v[key] = list;
          }),
        ),
    ]);
  }

  Widget _slider(String label, String key, double min, double max, {int? divisions, String Function(double)? fmt}) {
    final v = ((_v[key] as num?)?.toDouble() ?? min).clamp(min, max).toDouble();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('$label: ${fmt != null ? fmt(v) : v.toStringAsFixed(2)}'),
      Slider(value: v, min: min, max: max, divisions: divisions, onChanged: (x) => setState(() => _v[key] = x)),
    ]);
  }

  String _pct(double v) => '${(v * 100).round()}%';

  @override
  Widget build(BuildContext context) {
    final on = _v['enabled'] == true;
    final children = switch (widget.part) {
      'music' => [
          SwitchListTile(contentPadding: EdgeInsets.zero, value: on, onChanged: (x) => setState(() => _v['enabled'] = x), title: const Text('تشغيل موسيقى الخلفية', style: TextStyle(fontWeight: FontWeight.w800))),
          MediaField(session: widget.session, kind: 'audio', label: 'ملف الموسيقى (MP3/M4A)', value: '${_v['url'] ?? ''}', onChanged: (x) => setState(() => _v['url'] = x)),
          const LuxDivider(label: 'أين تُشغَّل', icon: Icons.place_rounded),
          _places('screens'),
          const LuxDivider(label: 'الصوت', icon: Icons.volume_up_rounded),
          _slider('مستوى الصوت', 'volume', 0, 1, fmt: _pct),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: _v['loop'] != false, onChanged: (x) => setState(() => _v['loop'] = x), title: const Text('تكرار المقطع')),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: _v['userCanMute'] != false, onChanged: (x) => setState(() => _v['userCanMute'] = x), title: const Text('السماح للمستخدم بكتم الموسيقى'), subtitle: const Text('يظهر خيار «موسيقى الخلفية» في حسابه')),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: _v['startMuted'] == true, onChanged: (x) => setState(() => _v['startMuted'] = x), title: const Text('تبدأ مكتومة حتى يشغّلها المستخدم')),
        ],
      'video' => [
          SwitchListTile(contentPadding: EdgeInsets.zero, value: on, onChanged: (x) => setState(() => _v['enabled'] = x), title: const Text('فيديو في الخلفية', style: TextStyle(fontWeight: FontWeight.w800))),
          MediaField(session: widget.session, kind: 'video', label: 'مقطع الفيديو (MP4 قصير ومتكرر)', value: '${_v['url'] ?? ''}', onChanged: (x) => setState(() => _v['url'] = x)),
          const LuxDivider(label: 'مكان الظهور', icon: Icons.place_rounded),
          _places('targets', options: const {'login': 'خلفية شاشة الدخول', 'home': 'رأس الصفحة الرئيسية', 'appBackground': 'خلفية التطبيق كاملة'}),
          const LuxDivider(label: 'الشكل', icon: Icons.tune_rounded),
          _slider('الشفافية', 'opacity', 0, 1, fmt: _pct),
          _slider('التمويه', 'blur', 0, 20, divisions: 20, fmt: (v) => v.round().toString()),
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'cover', label: Text('ملء الشاشة')), ButtonSegment(value: 'contain', label: Text('بدون قص'))],
            selected: {'${_v['fit'] ?? 'cover'}'},
            onSelectionChanged: (x) => setState(() => _v['fit'] = x.first),
          ),
          _colorTile(context, 'لون التظليل فوق الفيديو', '${_v['tint'] ?? ''}', (x) => setState(() => _v['tint'] = x.isEmpty ? '#000000' : x), allowEmpty: false),
          _slider('قوة التظليل', 'tintOpacity', 0, 0.9, fmt: _pct),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: _v['muted'] != false, onChanged: (x) => setState(() => _v['muted'] = x), title: const Text('بدون صوت الفيديو')),
        ],
      _ => [
          SwitchListTile(contentPadding: EdgeInsets.zero, value: on, onChanged: (x) => setState(() => _v['enabled'] = x), title: const Text('تأثيرات متحركة على الشاشة', style: TextStyle(fontWeight: FontWeight.w800))),
          const LuxDivider(label: 'نوع التأثير', icon: Icons.auto_awesome_rounded),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in const {
              'snow': '❄️ ثلج',
              'stars': '⭐ نجوم',
              'confetti': '🎊 قصاصات احتفال',
              'bubbles': '🫧 فقاعات',
              'hearts': '❤️ قلوب',
              'rain': '🌧️ مطر',
              'sparkles': '✨ لمعان',
              'leaves': '🍂 أوراق',
              'balloons': '🎈 بالونات',
              'lanterns': '🏮 فوانيس',
            }.entries)
              ChoiceChip(label: Text(e.value), selected: _v['type'] == e.key, onSelected: (_) => setState(() => _v['type'] = e.key)),
          ]),
          const LuxDivider(label: 'أين يظهر', icon: Icons.place_rounded),
          _places('screens'),
          const LuxDivider(label: 'التفاصيل', icon: Icons.tune_rounded),
          _slider('الكثافة', 'density', 5, 150, divisions: 145, fmt: (v) => v.round().toString()),
          _slider('السرعة', 'speed', 0.2, 3, fmt: (v) => '${v.toStringAsFixed(1)}×'),
          _slider('الحجم', 'size', 0.5, 3, fmt: (v) => '${v.toStringAsFixed(1)}×'),
          _slider('الوضوح', 'opacity', 0.1, 1, fmt: _pct),
          _colorTile(context, 'لون التأثير', '${_v['color'] ?? ''}', (x) => setState(() => _v['color'] = x)),
          const LuxDivider(label: 'مدة الظهور (للمواسم والأعياد)', icon: Icons.event_rounded),
          for (final k in const ['startAt', 'endAt'])
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(k == 'startAt' ? Icons.play_circle_outline_rounded : Icons.stop_circle_outlined),
              title: Text(k == 'startAt' ? 'من' : 'إلى'),
              subtitle: Text('${_v[k] ?? ''}'.isEmpty ? (k == 'startAt' ? 'الآن' : 'بدون انتهاء') : fmtDate(_v[k])),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                if ('${_v[k] ?? ''}'.isNotEmpty) IconButton(onPressed: () => setState(() => _v[k] = ''), icon: const Icon(Icons.close_rounded)),
                TextButton(
                  onPressed: () async {
                    final d = await showDatePicker(context: context, firstDate: DateTime.now().subtract(const Duration(days: 1)), lastDate: DateTime.now().add(const Duration(days: 365)));
                    if (d != null) setState(() => _v[k] = d.toUtc().toIso8601String());
                  },
                  child: const Text('تحديد'),
                ),
              ]),
            ),
        ],
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
      children: [
        ...children,
        const SizedBox(height: 16),
        FilledButton.icon(onPressed: _busy ? null : _save, icon: const Icon(Icons.save_rounded), label: const Text('حفظ وتطبيق')),
      ],
    );
  }
}

class AmbiencePartPage extends StatelessWidget {
  final AdminSession session;
  final String part;
  const AmbiencePartPage({super.key, required this.session, required this.part});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/ambience'),
      builder: (context, d, reload) => _AmbienceEditor(key: ValueKey('$part-${d.hashCode}'), session: session, part: part, data: asMap(d['ambience']), onSaved: reload),
    );
  }
}

// ═══════════════════════ أذونات الجهاز ═══════════════════════

const _permIcons = {
  'location': Icons.location_on_rounded,
  'notifications': Icons.notifications_active_rounded,
  'camera': Icons.photo_camera_rounded,
  'photos': Icons.photo_library_rounded,
  'microphone': Icons.mic_rounded,
};
const _permNames = {'location': 'الموقع', 'notifications': 'الإشعارات', 'camera': 'الكاميرا', 'photos': 'الصور والملفات', 'microphone': 'الميكروفون'};

class AppPermissionsPage extends StatelessWidget {
  final AdminSession session;
  const AppPermissionsPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/app-permissions'),
      builder: (context, d, reload) => _PermsEditor(key: ValueKey(d.hashCode), session: session, data: asMap(d['appPermissions']), onSaved: reload),
    );
  }
}

class _PermsEditor extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> data;
  final VoidCallback onSaved;
  const _PermsEditor({super.key, required this.session, required this.data, required this.onSaved});

  @override
  State<_PermsEditor> createState() => _PermsEditorState();
}

class _PermsEditorState extends State<_PermsEditor> {
  late final Map<String, dynamic> _v = {
    ...widget.data,
    'style': Map<String, dynamic>.from(asMap(widget.data['style'])),
    'intro': Map<String, dynamic>.from(asMap(widget.data['intro'])),
    'items': [for (final x in asMapList(widget.data['items'])) Map<String, dynamic>.from(x)],
  };
  bool _busy = false;

  Map<String, dynamic> get _style => _v['style'] as Map<String, dynamic>;
  Map<String, dynamic> get _intro => _v['intro'] as Map<String, dynamic>;
  List<Map<String, dynamic>> get _items => (_v['items'] as List).cast<Map<String, dynamic>>();

  Future<void> _save({bool reask = false}) async {
    for (var i = 0; i < _items.length; i++) {
      _items[i]['order'] = i;
    }
    setState(() => _busy = true);
    final ok = await runAction(context, widget.session, () => widget.session.api.put('/api/admin/app-permissions', {..._v, if (reask) 'reaskAll': true}),
        success: reask ? 'سيُعرض طلب الأذونات من جديد على كل الأجهزة' : 'تم الحفظ');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) widget.onSaved();
  }

  Future<void> _editItem(Map<String, dynamic> it) async {
    final title = TextEditingController(text: '${it['title'] ?? ''}');
    final msg = TextEditingController(text: '${it['message'] ?? ''}');
    final icon = TextEditingController(text: '${it['icon'] ?? ''}');
    final allow = TextEditingController(text: '${it['allowText'] ?? ''}');
    final deny = TextEditingController(text: '${it['denyText'] ?? ''}');
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('رسالة إذن ${_permNames[it['id']] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            const SizedBox(height: 10),
            TextField(controller: icon, maxLength: 8, decoration: const InputDecoration(labelText: 'الرمز (إيموجي)')),
            TextField(controller: title, maxLength: 60, decoration: const InputDecoration(labelText: 'العنوان')),
            TextField(controller: msg, maxLength: 300, maxLines: 3, decoration: const InputDecoration(labelText: 'الشرح للمستخدم')),
            Row(children: [
              Expanded(child: TextField(controller: allow, maxLength: 24, decoration: const InputDecoration(labelText: 'زر الموافقة'))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: deny, maxLength: 24, decoration: const InputDecoration(labelText: 'زر التخطي'))),
            ]),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تم')),
          ]),
        ),
      ),
    );
    if (ok == true) {
      setState(() {
        it['title'] = title.text.trim();
        it['message'] = msg.text.trim();
        it['icon'] = icon.text.trim();
        it['allowText'] = allow.text.trim();
        it['denyText'] = deny.text.trim();
      });
    }
    for (final c in [title, msg, icon, allow, deny]) {
      c.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _v['enabled'] == true,
          onChanged: (x) => setState(() => _v['enabled'] = x),
          title: const Text('شاشة طلب الأذونات المخصصة', style: TextStyle(fontWeight: FontWeight.w800)),
          subtitle: const Text('يشرح التطبيق سبب كل إذن بأسلوبك قبل طلبه من النظام'),
        ),
        const LuxDivider(label: 'متى تُطلب', icon: Icons.schedule_rounded),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'first-launch', label: Text('عند أول فتح بعد التثبيت'), icon: Icon(Icons.install_mobile_rounded)),
            ButtonSegment(value: 'after-login', label: Text('بعد تسجيل الدخول'), icon: Icon(Icons.login_rounded)),
          ],
          selected: {'${_v['timing']}'},
          onSelectionChanged: (x) => setState(() => _v['timing'] = x.first),
        ),
        const LuxDivider(label: 'شكل الرسالة', icon: Icons.dashboard_customize_rounded),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'fullscreen', label: Text('شاشة كاملة')),
            ButtonSegment(value: 'sheet', label: Text('لوحة سفلية')),
            ButtonSegment(value: 'dialog', label: Text('نافذة')),
          ],
          selected: {'${_style['layout']}'},
          onSelectionChanged: (x) => setState(() => _style['layout'] = x.first),
        ),
        _colorTile(context, 'لون الأزرار', '${_style['accent'] ?? ''}', (x) => setState(() => _style['accent'] = x)),
        MediaField(session: widget.session, label: 'صورة أعلى الشاشة (اختياري)', value: '${_style['imageUrl'] ?? ''}', onChanged: (x) => setState(() => _style['imageUrl'] = x)),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: _style['showSkip'] != false, onChanged: (x) => setState(() => _style['showSkip'] = x), title: const Text('زر «تخطي الكل»')),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: _style['stepIndicator'] != false, onChanged: (x) => setState(() => _style['stepIndicator'] = x), title: const Text('مؤشر الخطوات (1 من 3)')),
        TextFormField(initialValue: '${_intro['title'] ?? ''}', maxLength: 60, decoration: const InputDecoration(labelText: 'عنوان الترحيب'), onChanged: (x) => _intro['title'] = x),
        TextFormField(initialValue: '${_intro['message'] ?? ''}', maxLength: 300, maxLines: 2, decoration: const InputDecoration(labelText: 'نص الترحيب'), onChanged: (x) => _intro['message'] = x),
        const LuxDivider(label: 'الأذونات (اسحب للترتيب)', icon: Icons.verified_user_rounded),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: true,
          onReorder: (a, b) => setState(() {
            if (b > a) b -= 1;
            _items.insert(b, _items.removeAt(a));
          }),
          children: [
            for (final it in _items)
              Card(
                key: ValueKey(it['id']),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Icon(_permIcons[it['id']] ?? Icons.lock_rounded),
                      const SizedBox(width: 8),
                      Expanded(child: Text('${it['icon'] ?? ''}  ${_permNames[it['id']] ?? it['id']}', style: const TextStyle(fontWeight: FontWeight.w900))),
                      Switch(value: it['enabled'] == true, onChanged: (x) => setState(() => it['enabled'] = x)),
                    ]),
                    if (it['enabled'] == true) ...[
                      Text('${it['title']}: ${it['message']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
                      const SizedBox(height: 6),
                      Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        for (final w in const {'launch': 'مع شاشة الترحيب', 'before': 'قبل استخدام الميزة', 'off': 'يتركه للنظام'}.entries)
                          ChoiceChip(label: Text(w.value), selected: it['when'] == w.key, onSelected: (_) => setState(() => it['when'] = w.key)),
                        FilterChip(label: const Text('إلزامي'), selected: it['required'] == true, onSelected: (x) => setState(() => it['required'] = x)),
                        TextButton.icon(onPressed: () => _editItem(it), icon: const Icon(Icons.edit_rounded, size: 16), label: const Text('تعديل الرسالة')),
                      ]),
                    ],
                  ]),
                ),
              ),
          ],
        ),
        const LuxDivider(label: 'عند الرفض', icon: Icons.block_rounded),
        TextFormField(initialValue: '${_v['deniedMessage'] ?? ''}', maxLength: 200, decoration: const InputDecoration(labelText: 'رسالة عند رفض إذن إلزامي'), onChanged: (x) => _v['deniedMessage'] = x),
        TextFormField(initialValue: '${_v['settingsButtonText'] ?? ''}', maxLength: 30, decoration: const InputDecoration(labelText: 'زر فتح إعدادات الجهاز'), onChanged: (x) => _v['settingsButtonText'] = x),
        const SizedBox(height: 14),
        FilledButton.icon(onPressed: _busy ? null : () => _save(), icon: const Icon(Icons.save_rounded), label: const Text('حفظ')),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: _busy ? null : () => _save(reask: true), icon: const Icon(Icons.replay_rounded), label: const Text('حفظ وإعادة الطلب من كل الأجهزة')),
      ],
    );
  }
}

// ═══════════════════════ هوية التطبيق: الاسم والأيقونة ═══════════════════════

class BrandingPage extends StatelessWidget {
  final AdminSession session;
  const BrandingPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/branding'),
      builder: (context, d, reload) => _BrandingEditor(key: ValueKey(d.hashCode), session: session, data: asMap(d['branding']), inAppName: '${d['inAppName'] ?? ''}', onSaved: reload),
    );
  }
}

class _BrandingEditor extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> data;
  final String inAppName;
  final VoidCallback onSaved;
  const _BrandingEditor({super.key, required this.session, required this.data, required this.inAppName, required this.onSaved});

  @override
  State<_BrandingEditor> createState() => _BrandingEditorState();
}

class _BrandingEditorState extends State<_BrandingEditor> {
  late final Map<String, dynamic> _v = Map<String, dynamic>.from(widget.data);
  late final _name = TextEditingController(text: '${_v['appName'] ?? ''}');
  bool _sync = true;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bg = _hex(_v['iconBg']) ?? Colors.white;
    final icon = '${_v['iconUrl'] ?? ''}';
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
      children: [
        Center(
          child: Column(children: [
            Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(_v['adaptive'] == false ? 22 : 55), boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 16)]),
              clipBehavior: Clip.antiAlias,
              child: icon.isEmpty ? const Icon(Icons.apps_rounded, size: 52, color: Colors.black26) : Padding(padding: const EdgeInsets.all(14), child: Image.network(icon, fit: BoxFit.contain)),
            ),
            const SizedBox(height: 8),
            Text(_name.text.isEmpty ? 'اسم التطبيق' : _name.text, style: const TextStyle(fontWeight: FontWeight.w800)),
            const Text('معاينة على شاشة الجوال', style: TextStyle(color: AdminColors.muted, fontSize: 11.5)),
          ]),
        ),
        const LuxDivider(label: 'الاسم تحت الأيقونة', icon: Icons.text_fields_rounded),
        TextField(controller: _name, maxLength: 30, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'اسم التطبيق على الجوال')),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _sync,
          onChanged: (x) => setState(() => _sync = x == true),
          title: const Text('نفس الاسم داخل التطبيق'),
          subtitle: Text('الاسم الحالي داخل التطبيق: ${widget.inAppName}'),
        ),
        const LuxDivider(label: 'الأيقونة', icon: Icons.apps_rounded),
        MediaField(session: widget.session, label: 'صورة الأيقونة', square: true, help: 'PNG مربعة 1024×1024 بخلفية شفافة', value: icon, onChanged: (x) => setState(() => _v['iconUrl'] = x)),
        _colorTile(context, 'لون خلفية الأيقونة', '${_v['iconBg'] ?? ''}', (x) => setState(() => _v['iconBg'] = x.isEmpty ? '#FFFFFF' : x), allowEmpty: false),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: _v['adaptive'] != false, onChanged: (x) => setState(() => _v['adaptive'] = x), title: const Text('أيقونة تكيفية (دائرية حسب الجهاز)')),
        _colorTile(context, 'لون شاشة البداية', '${_v['splashColor'] ?? ''}', (x) => setState(() => _v['splashColor'] = x)),
        const SizedBox(height: 8),
        Card(
          color: AdminColors.gold.withValues(alpha: 0.10),
          child: const ListTile(
            leading: Icon(Icons.info_outline_rounded, color: AdminColors.gold),
            title: Text('الأيقونة واسم الجوال يُطبَّقان في الإصدار التالي'),
            subtitle: Text('نظام أندرويد يثبّتهما داخل ملف التطبيق. بعد الحفظ اضغط «بناء إصدار جديد» من «التثبيت والإصدارات ← البناء والنشر».'),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  final ok = await runAction(
                    context,
                    widget.session,
                    () => widget.session.api.put('/api/admin/branding', {..._v, 'appName': _name.text.trim(), 'syncInApp': _sync}),
                    success: 'تم الحفظ',
                  );
                  if (!mounted) return;
                  setState(() => _busy = false);
                  if (ok) widget.onSaved();
                },
          icon: const Icon(Icons.save_rounded),
          label: const Text('حفظ الهوية'),
        ),
      ],
    );
  }
}

// ═══════════════════════ بيانات التحديث (حساسة) ═══════════════════════

class ReleaseDataPage extends StatelessWidget {
  final AdminSession session;
  const ReleaseDataPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/overview'),
      builder: (context, d, reload) => _ReleaseEditor(key: ValueKey(d.hashCode), session: session, cfg: asMap(d['appConfig']), onSaved: reload),
    );
  }
}

class _ReleaseEditor extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> cfg;
  final VoidCallback onSaved;
  const _ReleaseEditor({super.key, required this.session, required this.cfg, required this.onSaved});

  @override
  State<_ReleaseEditor> createState() => _ReleaseEditorState();
}

class _ReleaseEditorState extends State<_ReleaseEditor> {
  late final _c = {
    for (final k in const ['latestBuild', 'minBuild', 'latestVersionName', 'updateTitle', 'updateMessage', 'releaseNotes', 'updateUrl'])
      k: TextEditingController(text: '${widget.cfg[k] ?? ''}'.replaceAll('null', '')),
  };
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final latest = int.tryParse(_c['latestBuild']!.text.trim()) ?? 0;
    final min = int.tryParse(_c['minBuild']!.text.trim()) ?? 0;
    if (min > latest && latest > 0) {
      showMsg(context, 'الحد الأدنى لا يكون أكبر من أحدث إصدار', error: true);
      return;
    }
    if (!await confirm(context, 'حفظ بيانات التحديث؟', min > 0 ? 'الأجهزة الأقدم من البناء $min ستُجبر على التحديث.' : 'سيظهر إشعار التحديث للأجهزة الأقدم.')) return;
    if (!mounted) return;
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put('/api/admin/app-config', {
        'latestBuild': latest,
        'minBuild': min,
        'latestVersionName': _c['latestVersionName']!.text.trim(),
        'updateTitle': _c['updateTitle']!.text.trim(),
        'updateMessage': _c['updateMessage']!.text.trim(),
        'releaseNotes': _c['releaseNotes']!.text.trim(),
        'updateUrl': _c['updateUrl']!.text.trim(),
      }),
      success: 'تم حفظ بيانات التحديث',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
      children: [
        Card(
          color: AdminColors.danger.withValues(alpha: 0.08),
          child: const ListTile(
            leading: Icon(Icons.shield_rounded, color: AdminColors.danger),
            title: Text('بيانات حساسة'),
            subtitle: Text('الحفظ يطلب تأكيد كلمة المرور، ويُسجَّل في سجل العمليات.'),
          ),
        ),
        const LuxDivider(label: 'أرقام البناء', icon: Icons.numbers_rounded),
        Row(children: [
          Expanded(child: TextField(controller: _c['latestBuild'], keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'أحدث رقم بناء'))),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: _c['minBuild'], keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الحد الأدنى (تحديث إجباري)'))),
        ]),
        const SizedBox(height: 10),
        TextField(controller: _c['latestVersionName'], maxLength: 30, decoration: const InputDecoration(labelText: 'اسم الإصدار الظاهر', hintText: 'مثل 2.4 أو «إصدار رمضان»')),
        const LuxDivider(label: 'رسالة التحديث', icon: Icons.system_update_rounded),
        TextField(controller: _c['updateTitle'], maxLength: 60, decoration: const InputDecoration(labelText: 'العنوان', hintText: 'تحديث جديد متاح')),
        TextField(controller: _c['updateMessage'], maxLength: 300, maxLines: 2, decoration: const InputDecoration(labelText: 'الرسالة')),
        TextField(controller: _c['releaseNotes'], maxLength: 2000, minLines: 4, maxLines: 10, decoration: const InputDecoration(labelText: 'ما الجديد (كل سطر نقطة)', alignLabelWithHint: true)),
        TextField(controller: _c['updateUrl'], textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'رابط التحميل (اتركه فارغاً لصفحة الإصدارات)', hintText: 'https://')),
        const SizedBox(height: 14),
        FilledButton.icon(onPressed: _busy ? null : _save, icon: const Icon(Icons.save_rounded), label: const Text('حفظ')),
      ],
    );
  }
}

// ═══════════════════════ البناء والنشر ═══════════════════════

class BuildsPage extends StatelessWidget {
  final AdminSession session;
  const BuildsPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/versions/builds'),
      builder: (context, d, reload) {
        final runs = asMapList(d['runs']);
        final configured = d['configured'] == true;
        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
          children: [
            SectionCard(
              title: 'بناء إصدار جديد',
              subtitle: 'يبني تطبيق المستخدمين وتطبيق الإدارة وينشرهما (15–20 دقيقة)',
              icon: Icons.rocket_launch_rounded,
              children: [
                if (!configured)
                  const Text('أضف «مفتاح GitHub» من «الأمان والصلاحيات ← المفاتيح والربط ← البناء والنشر» ليعمل هذا الزر.', style: TextStyle(color: AdminColors.gold))
                else
                  const Text('يُطبَّق في البناء الجديد: أيقونة واسم التطبيق من «هوية التطبيق» وكل التحديثات الأخيرة.', style: TextStyle(color: AdminColors.muted)),
                if ('${d['error'] ?? ''}'.isNotEmpty) Text('${d['error']}', style: const TextStyle(color: AdminColors.danger)),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: !configured
                      ? null
                      : () async {
                          if (!await confirm(context, 'بناء إصدار جديد؟', 'سيُبنى التطبيقان من آخر نسخة وتُنشر روابط جديدة.')) return;
                          if (!context.mounted) return;
                          final ok = await runAction(context, session, () => session.api.post('/api/admin/versions/build'), success: 'بدأ البناء ✅');
                          if (ok) reload();
                        },
                  icon: const Icon(Icons.rocket_launch_rounded),
                  label: const Text('بناء ونشر الآن'),
                ),
              ],
            ),
            const LuxDivider(label: 'آخر عمليات البناء', icon: Icons.history_rounded),
            if (runs.isEmpty) const EmptyView('لا توجد بيانات', icon: Icons.build_circle_outlined),
            for (final r in runs)
              Card(
                child: ListTile(
                  leading: Icon(
                    r['status'] != 'completed'
                        ? Icons.hourglass_top_rounded
                        : r['conclusion'] == 'success'
                            ? Icons.check_circle_rounded
                            : Icons.error_rounded,
                    color: r['status'] != 'completed'
                        ? AdminColors.gold
                        : r['conclusion'] == 'success'
                            ? AdminColors.primary
                            : AdminColors.danger,
                  ),
                  title: Text('بناء #${r['number']} — ${r['title'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${r['status'] == 'completed' ? (r['conclusion'] == 'success' ? 'نجح' : 'فشل') : 'جارٍ'} • ${fmtDate(r['createdAt'])}'),
                  trailing: IconButton(icon: const Icon(Icons.open_in_new_rounded), onPressed: () => launchUrl(Uri.parse('${r['url']}'), mode: LaunchMode.externalApplication)),
                ),
              ),
          ],
        );
      },
    );
  }
}

// ═══════════════════════ ثيم الإدارة ═══════════════════════

class AdminThemePage extends StatefulWidget {
  final AdminSession session;
  const AdminThemePage({super.key, required this.session});

  @override
  State<AdminThemePage> createState() => _AdminThemePageState();
}

class _AdminThemePageState extends State<AdminThemePage> {
  @override
  Widget build(BuildContext context) {
    final accent = AdminTheme.accent.value;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
      children: [
        SectionCard(
          title: 'اللون المميز',
          subtitle: 'الأزرار والمؤشرات والعناوين البارزة',
          icon: Icons.palette_rounded,
          children: [
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final o in AdminTheme.options)
                Tooltip(
                  message: o.$1,
                  child: InkWell(
                    onTap: () => AdminTheme.setAccent(o.$2).then((_) => setState(() {})),
                    borderRadius: BorderRadius.circular(30),
                    child: CircleAvatar(
                      radius: 22,
                      backgroundColor: o.$2,
                      child: accent.toARGB32() == o.$2.toARGB32() ? const Icon(Icons.check_rounded, color: Colors.white) : null,
                    ),
                  ),
                ),
              InkWell(
                onTap: () async {
                  final hex = '#${accent.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
                  final v = await showAdminColorPicker(context, initial: hex, allowEmpty: false, title: 'لون مخصص');
                  final c = _hex(v);
                  if (c != null) {
                    await AdminTheme.setAccent(c);
                    if (mounted) setState(() {});
                  }
                },
                borderRadius: BorderRadius.circular(30),
                child: const CircleAvatar(radius: 22, backgroundColor: AdminColors.surface, child: Icon(Icons.colorize_rounded)),
              ),
            ]),
          ],
        ),
        SectionCard(
          title: 'درجة الخلفية',
          icon: Icons.dark_mode_rounded,
          children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final t in AdminTheme.tones.entries)
                ChoiceChip(
                  avatar: CircleAvatar(backgroundColor: t.value.$4, radius: 9),
                  label: Text(t.value.$1),
                  selected: AdminTheme.tone == t.key,
                  onSelected: (_) => AdminTheme.update(tone: t.key).then((_) => setState(() {})),
                ),
            ]),
          ],
        ),
        SectionCard(
          title: 'الأشكال والأحجام',
          icon: Icons.rounded_corner_rounded,
          children: [
            Text('استدارة الزوايا: ${AdminTheme.radius.round()}'),
            Slider(value: AdminTheme.radius, min: 6, max: 28, divisions: 22, onChanged: (v) => setState(() => AdminTheme.radius = v), onChangeEnd: (v) => AdminTheme.update(radius: v)),
            Text('حجم الخط: ${(AdminTheme.fontScale * 100).round()}%'),
            Slider(value: AdminTheme.fontScale, min: 0.85, max: 1.25, divisions: 8, onChanged: (v) => setState(() => AdminTheme.fontScale = v), onChangeEnd: (v) => AdminTheme.update(fontScale: v)),
            SegmentedButton<String>(
              segments: const [ButtonSegment(value: 'comfortable', label: Text('مريح'), icon: Icon(Icons.density_medium_rounded)), ButtonSegment(value: 'compact', label: Text('مضغوط'), icon: Icon(Icons.density_small_rounded))],
              selected: {AdminTheme.density},
              onSelectionChanged: (v) => AdminTheme.update(density: v.first).then((_) => setState(() {})),
            ),
          ],
        ),
        SectionCard(
          title: 'البطاقات والعناوين',
          icon: Icons.view_agenda_rounded,
          children: [
            SegmentedButton<String>(
              segments: const [ButtonSegment(value: 'outlined', label: Text('بإطار')), ButtonSegment(value: 'filled', label: Text('ملونة')), ButtonSegment(value: 'glass', label: Text('زجاجية'))],
              selected: {AdminTheme.cardStyle},
              onSelectionChanged: (v) => AdminTheme.update(cardStyle: v.first).then((_) => setState(() {})),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: AdminTheme.gradientHeaders,
              onChanged: (v) => AdminTheme.update(gradientHeaders: v).then((_) => setState(() {})),
              title: const Text('تدرجات لونية في العناوين والأشرطة'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => AdminTheme.reset().then((_) => setState(() {})),
          icon: const Icon(Icons.restart_alt_rounded),
          label: const Text('إرجاع الثيم الافتراضي'),
        ),
        const SizedBox(height: 6),
        const Text('الثيم يُحفظ على هذا الجهاز فقط، ولكل مسؤول ثيمه.', textAlign: TextAlign.center, style: TextStyle(color: AdminColors.muted, fontSize: 12)),
      ],
    );
  }
}
