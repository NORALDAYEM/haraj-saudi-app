import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../control_kit.dart';
import '../session.dart';
import '../ui.dart';
import 'color_picker.dart';
import 'control_center.dart';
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
  final VoidCallback onReset;
  const _AmbienceEditor({super.key, required this.session, required this.part, required this.data, required this.onSaved, required this.onReset});

  @override
  State<_AmbienceEditor> createState() => _AmbienceEditorState();
}

class _AmbienceEditorState extends State<_AmbienceEditor> with DraftState {
  late final Map<String, dynamic> _v = Map<String, dynamic>.from(asMap(widget.data[widget.part]));

  @override
  Map<String, dynamic> body() => _v;

  Future<void> _save() async {
    final ok = await sendDraft(widget.session, (c) => widget.session.api.put('/api/admin/ambience', {widget.part: c}), success: 'تم الحفظ والتطبيق على المستخدمين');
    if (ok && mounted) widget.onSaved();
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
              'lanterns': '🏮 فوانيس حمراء',
              'fanous': '🕌 فوانيس رمضان',
              'crescents': '🌙 أهلّة',
              'petals': '🌸 بتلات ورد',
              'fireflies': '🌟 يراعات مضيئة',
              'sand': '🏜️ رمال',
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
                if ('${_v[k] ?? ''}'.isNotEmpty) IconButton(tooltip: 'مسح التاريخ', onPressed: () => setState(() => _v[k] = ''), icon: const Icon(Icons.close_rounded)),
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
    return UnsavedScope(
      count: changed.length,
      onDiscard: widget.onReset,
      child: Column(children: [
        Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 30), children: children)),
        SaveBar(count: changed.length, busy: busy, onDiscard: widget.onReset, onSave: _save),
      ]),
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
      builder: (context, d, reload) => Resettable(
        builder: (key, reset) => _AmbienceEditor(key: key, session: session, part: part, data: asMap(d['ambience']), onSaved: reload, onReset: reset),
      ),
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
      builder: (context, d, reload) => Resettable(
        builder: (key, reset) => _PermsEditor(key: key, session: session, data: asMap(d['appPermissions']), onSaved: reload, onReset: reset),
      ),
    );
  }
}

class _PermsEditor extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> data;
  final VoidCallback onSaved;
  final VoidCallback onReset;
  const _PermsEditor({super.key, required this.session, required this.data, required this.onSaved, required this.onReset});

  @override
  State<_PermsEditor> createState() => _PermsEditorState();
}

class _PermsEditorState extends State<_PermsEditor> with DraftState {
  late final Map<String, dynamic> _v = {
    ...widget.data,
    'style': Map<String, dynamic>.from(asMap(widget.data['style'])),
    'intro': Map<String, dynamic>.from(asMap(widget.data['intro'])),
    'block': Map<String, dynamic>.from(asMap(widget.data['block'])),
    'items': [for (final x in asMapList(widget.data['items'])) Map<String, dynamic>.from(x)],
  };

  @override
  Map<String, dynamic> body() => {
        ..._v,
        'items': [for (var i = 0; i < _items.length; i++) {..._items[i], 'order': i}],
      };

  Map<String, dynamic> get _style => _v['style'] as Map<String, dynamic>;
  Map<String, dynamic> get _intro => _v['intro'] as Map<String, dynamic>;
  Map<String, dynamic> get _block => _v['block'] as Map<String, dynamic>;
  int get _repeat => (_v['repeatDays'] as num?)?.toInt() ?? 0;
  bool get _direct => _v['mode'] == 'system';
  List<Map<String, dynamic>> get _items => (_v['items'] as List).cast<Map<String, dynamic>>();

  Future<void> _save() async {
    final ok = await sendDraft(widget.session, (c) => widget.session.api.put('/api/admin/app-permissions', c));
    if (ok && mounted) widget.onSaved();
  }

  Future<void> _reask() async {
    if (!await confirm(context, 'إعادة طلب الأذونات؟', 'ستظهر شاشة الأذونات من جديد لكل المستخدمين عند فتح التطبيق.', ok: 'إعادة الطلب') || !mounted) return;
    final ok = await sendDraft(widget.session, (c) => widget.session.api.put('/api/admin/app-permissions', {...c, 'reaskAll': true}), success: 'سيُعرض طلب الأذونات من جديد على كل الأجهزة');
    if (ok && mounted) widget.onSaved();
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
    return UnsavedScope(
      count: changed.length,
      onDiscard: widget.onReset,
      child: Column(children: [
        Expanded(child: _form()),
        SaveBar(count: changed.length, busy: busy, onDiscard: widget.onReset, onSave: _save),
      ]),
    );
  }

  Widget _form() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _v['enabled'] == true,
          onChanged: (x) => setState(() => _v['enabled'] = x),
          title: const Text('طلب الأذونات عند فتح التطبيق', style: TextStyle(fontWeight: FontWeight.w800)),
          subtitle: const Text('إيقافه يترك كل إذن حتى تُستخدم ميزته، ويوقف الإجبار'),
        ),
        const LuxDivider(label: 'طريقة الطلب', icon: Icons.touch_app_rounded),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'system', label: Text('مباشرة من النظام'), icon: Icon(Icons.bolt_rounded)),
            ButtonSegment(value: 'custom', label: Text('شرح ثم طلب'), icon: Icon(Icons.chat_bubble_outline_rounded)),
          ],
          selected: {_direct ? 'system' : 'custom'},
          onSelectionChanged: (x) => setState(() => _v['mode'] = x.first),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(_direct ? 'تظهر رسالة أندرويد وحدها، بلا أي رسالة من التطبيق.' : 'يشرح التطبيق سبب كل إذن بأسلوبك قبل طلبه من النظام.', style: const TextStyle(color: AdminColors.muted, fontSize: 12.5)),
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
        if (!_direct) ...[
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
        TextFormField(initialValue: '${_intro['title'] ?? ''}', maxLength: 60, decoration: const InputDecoration(labelText: 'عنوان الترحيب'), onChanged: (x) => setState(() => _intro['title'] = x)),
        TextFormField(initialValue: '${_intro['message'] ?? ''}', maxLength: 300, maxLines: 2, decoration: const InputDecoration(labelText: 'نص الترحيب'), onChanged: (x) => setState(() => _intro['message'] = x)),
        ],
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
                        FilterChip(label: const Text('إجباري'), selected: it['required'] == true, onSelected: (x) => setState(() => it['required'] = x)),
                        if (!_direct || it['required'] == true) TextButton.icon(onPressed: () => _editItem(it), icon: const Icon(Icons.edit_rounded, size: 16), label: const Text('تعديل الرسالة')),
                      ]),
                      if (it['required'] == true)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            it['when'] == 'launch' ? 'إذا رُفض يتوقف التطبيق حتى يُمنح.' : it['when'] == 'before' ? 'إذا رُفض لا تُفتح الميزة التي تحتاجه، ويبقى باقي التطبيق يعمل.' : 'الإجبار لا يعمل مع «يتركه للنظام».',
                            style: const TextStyle(color: AdminColors.gold, fontSize: 12),
                          ),
                        ),
                    ],
                  ]),
                ),
              ),
          ],
        ),
        const LuxDivider(label: 'عند الرفض', icon: Icons.block_rounded),
        Text('إعادة طلب الإذن المرفوض: ${_repeat == 0 ? 'لا يُعاد' : 'كل $_repeat يوم'}'),
        Slider(value: _repeat.toDouble().clamp(0, 90), max: 90, divisions: 90, label: '$_repeat', onChanged: (x) => setState(() => _v['repeatDays'] = x.round())),
        const Text('شاشة توقف التطبيق عند رفض إذن إجباري', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        for (final (key, label, max) in const [('title', 'العنوان', 60), ('message', 'الشرح', 300), ('buttonText', 'زر المنح', 30), ('exitText', 'زر الخروج', 30)])
          TextFormField(initialValue: '${_block[key] ?? ''}', maxLength: max, decoration: InputDecoration(labelText: label), onChanged: (x) => setState(() => _block[key] = x)),
        TextFormField(initialValue: '${_v['deniedMessage'] ?? ''}', maxLength: 200, decoration: const InputDecoration(labelText: 'رسالة عند رفض إذن إلزامي'), onChanged: (x) => setState(() => _v['deniedMessage'] = x)),
        TextFormField(initialValue: '${_v['settingsButtonText'] ?? ''}', maxLength: 30, decoration: const InputDecoration(labelText: 'زر فتح إعدادات الجهاز'), onChanged: (x) => setState(() => _v['settingsButtonText'] = x)),
        const SizedBox(height: 14),
        ActionButton(label: 'إعادة الطلب من كل الأجهزة', icon: Icons.replay_rounded, outlined: true, onPressed: _reask),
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
      builder: (context, d, reload) => Resettable(
        builder: (key, reset) => _BrandingEditor(key: key, session: session, data: asMap(d['branding']), inAppName: '${d['inAppName'] ?? ''}', slots: (d['lookSlots'] as num?)?.toInt() ?? 0, trialName: '${d['trialName'] ?? ''}', onSaved: reload, onReset: reset),
      ),
    );
  }
}

class _BrandingEditor extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> data;
  final String inAppName;
  final int slots;
  final String trialName;
  final VoidCallback onSaved;
  final VoidCallback onReset;
  const _BrandingEditor({super.key, required this.session, required this.data, required this.inAppName, required this.slots, required this.trialName, required this.onSaved, required this.onReset});

  @override
  State<_BrandingEditor> createState() => _BrandingEditorState();
}

class _BrandingEditorState extends State<_BrandingEditor> with DraftState {
  late final Map<String, dynamic> _v = Map<String, dynamic>.from(widget.data);
  late final _name = TextEditingController(text: '${_v['appName'] ?? ''}');
  bool _sync = true;
  bool _trial = false;
  late String _trialName = widget.trialName;

  @override
  Map<String, dynamic> body() => {..._v, 'appName': _name.text.trim()};

  Future<void> _save() async {
    if (_trial && '${_v['trialUserId'] ?? ''}'.isEmpty && _v['activeLook'] != 0) return showMsg(context, 'اختر حساب التجربة، أو أوقف التجربة ليظهر الشكل للجميع.', error: true);
    final ok = await sendDraft(widget.session, (c) => widget.session.api.put('/api/admin/branding', {...c, if (_sync && c.containsKey('appName')) 'syncInApp': true}));
    if (ok && mounted) widget.onSaved();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _looks => asMapList(_v['looks']);

  Future<void> _editLook([Map<String, dynamic>? old]) async {
    final used = {for (final x in _looks) x['slot']};
    final slot = old?['slot'] ?? [for (var i = 1; i <= widget.slots; i++) if (!used.contains(i)) i].first;
    final look = {'slot': slot, 'name': _name.text.trim(), 'iconUrl': '', 'iconBg': '#FFFFFF', ...?old};
    final name = TextEditingController(text: '${look['name']}');
    final done = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(old == null ? 'شكل جديد' : 'تعديل الشكل'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, maxLength: 30, decoration: const InputDecoration(labelText: 'الاسم تحت الأيقونة')),
              MediaField(session: widget.session, label: 'صورة الأيقونة', square: true, value: '${look['iconUrl']}', onChanged: (x) => set(() => look['iconUrl'] = x)),
              _colorTile(ctx, 'لون الخلفية', '${look['iconBg']}', (x) => set(() => look['iconBg'] = x.isEmpty ? '#FFFFFF' : x), allowEmpty: false),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                if (name.text.trim().length < 2 || '${look['iconUrl']}'.isEmpty) return showMsg(ctx, 'اكتب الاسم واختر الصورة.', error: true);
                Navigator.pop(ctx, true);
              },
              child: const Text('تم'),
            ),
          ],
        ),
      ),
    );
    look['name'] = name.text.trim();
    // النافذة تُغلق بحركة وفيها الحقل نفسه.
    Future<void>.delayed(const Duration(seconds: 1), name.dispose);
    if (done != true || !mounted) return;
    setState(() => _v['looks'] = [for (final x in _looks) if (x['slot'] != slot) x, look]..sort((a, b) => (a['slot'] as int).compareTo(b['slot'] as int)));
  }

  List<Widget> _launcher() {
    final active = (_v['activeLook'] as num?)?.toInt() ?? 0;
    final trial = '${_v['trialUserId'] ?? ''}';
    Widget tile(int slot, String name, String icon, Object? bg, {Widget? menu}) => ListTile(
          contentPadding: EdgeInsets.zero,
          onTap: () => setState(() => _v['activeLook'] = slot),
          leading: Container(
            width: 44,
            height: 44,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: _hex(bg) ?? Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: active == slot ? AdminColors.primary : AdminColors.border, width: active == slot ? 2 : 1)),
            child: icon.isEmpty ? const Icon(Icons.apps_rounded, color: Colors.black26) : NetImage(icon, fit: BoxFit.contain),
          ),
          title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(active == slot ? 'المختار' : 'اضغط لاختياره', style: TextStyle(color: active == slot ? AdminColors.primary : AdminColors.muted, fontSize: 12)),
          trailing: menu,
        );
    return [
      const LuxDivider(label: 'تبديل الأيقونة والاسم دون تحديث', icon: Icons.swap_horiz_rounded),
      const Text(
        'جهّز أشكالاً (رمضان، اليوم الوطني...) لتُدمج في الإصدار التالي مرة واحدة. بعدها بدّل بينها من هنا متى أردت، فتتغير على جوالات المستخدمين حين يخرجون من التطبيق. شكل جديد أو معدّل يحتاج إصداراً جديداً.',
        style: TextStyle(color: AdminColors.muted, fontSize: 12.5, height: 1.6),
      ),
      tile(0, 'الأساسي: ${_name.text}', '${_v['iconUrl'] ?? ''}', _v['iconBg']),
      for (final x in _looks)
        tile(x['slot'] as int, '${x['name']}', '${x['iconUrl']}', x['iconBg'],
            menu: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(tooltip: 'تعديل', icon: const Icon(Icons.edit_rounded, size: 20), onPressed: () => _editLook(x)),
              IconButton(
                tooltip: 'حذف',
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                onPressed: () => setState(() {
                  _v['looks'] = [for (final y in _looks) if (y['slot'] != x['slot']) y];
                  if (active == x['slot']) _v['activeLook'] = 0;
                }),
              ),
            ])),
      if (_looks.length < widget.slots)
        Align(alignment: AlignmentDirectional.centerStart, child: TextButton.icon(onPressed: _editLook, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('إضافة شكل'))),
      if (active > 0) ...[
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _trial || trial.isNotEmpty,
          onChanged: (x) => setState(() {
            _trial = x;
            if (!x) _v['trialUserId'] = '';
          }),
          title: const Text('تجربة على حساب واحد أولاً'),
          subtitle: Text(trial.isEmpty ? 'يظهر الشكل لحساب واحد تختاره، ثم أوقفها ليظهر للجميع' : 'يظهر الآن لهذا الحساب فقط: ${_trialName.isEmpty ? trial : _trialName}'),
        ),
        if (_trial)
          UserPickerField(
            session: widget.session,
            label: 'حساب التجربة',
            onSelected: (u) => setState(() {
              _v['trialUserId'] = '${u?['userId'] ?? ''}';
              _trialName = '${u?['name'] ?? ''}';
            }),
          ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final bg = _hex(_v['iconBg']) ?? Colors.white;
    final icon = '${_v['iconUrl'] ?? ''}';
    return UnsavedScope(
      count: changed.length,
      onDiscard: widget.onReset,
      child: Column(children: [
        Expanded(child: _form(bg, icon)),
        SaveBar(count: changed.length, busy: busy, onDiscard: widget.onReset, onSave: _save),
      ]),
    );
  }

  Widget _form(Color bg, String icon) {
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
              child: icon.isEmpty ? const Icon(Icons.apps_rounded, size: 52, color: Colors.black26) : Padding(padding: const EdgeInsets.all(14), child: NetImage(icon, fit: BoxFit.contain)),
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
          title: const Text('طبّق الاسم الجديد داخل التطبيق أيضاً'),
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
            title: Text('الأيقونة الأساسية واسمها يُطبَّقان في الإصدار التالي'),
            subtitle: Text('نظام أندرويد يثبّتهما داخل ملف التطبيق. بعد الحفظ اضغط «بناء إصدار جديد» من «التثبيت والإصدارات ← البناء والنشر».'),
          ),
        ),
        ..._launcher(),
      ],
    );
  }
}

// ═══════════════════════ بيانات التحديث (حساسة) ═══════════════════════

/// أرقام ورسائل التحديث. هذا مكانها الوحيد خارج مركز التحكم.
class ReleaseDataPage extends StatelessWidget {
  final AdminSession session;
  const ReleaseDataPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) => ControlCenterPage(session: session, sections: _release);
}

const _release = [
  ControlSection('التحديث التلقائي', Icons.autorenew_rounded, {
    'update.auto': '',
    'update.mode': '',
    'update.graceHours': 'تُستخدم مع «اختياري ثم إلزامي بعد مهلة».',
    'update.delayMin': '',
    'update.push': '',
  }),
  ControlSection('ظهور الرسالة', Icons.web_asset_rounded, {'update.style': '', 'update.remindHours': ''}),
  ControlSection('أرقام البناء', Icons.numbers_rounded, {
    'appConfig.latestBuild': 'من لديه نسخة أقدم يرى «تحديث متاح».',
    'appConfig.minBuild': 'النسخ الأقدم منه تُجبر على التحديث (0 = بلا إجبار).',
    'appConfig.latestVersionName': 'الاسم الظاهر للمستخدم، مثل 2.4.',
  }),
  ControlSection('رسالة التحديث', Icons.system_update_rounded, {
    'appConfig.updateTitle': '',
    'appConfig.updateMessage': '',
    'appConfig.releaseNotes': 'ما الجديد: كل سطر نقطة.',
    'appConfig.updateUrl': 'اتركه فارغاً لتحميل آخر إصدار مباشرة.',
  }),
];

// ═══════════════════════ البناء والنشر ═══════════════════════

class BuildsPage extends StatelessWidget {
  final AdminSession session;
  const BuildsPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      cacheKey: () => '/api/admin/versions/builds',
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
                if (session.can('versions.build')) ActionButton(
                  label: 'بناء ونشر الآن',
                  icon: Icons.rocket_launch_rounded,
                  onPressed: !configured
                      ? null
                      : () async {
                          if (!await confirm(context, 'بناء إصدار جديد؟', 'سيُبنى التطبيقان من آخر نسخة وتُنشر روابط جديدة.') || !context.mounted) return;
                          if (await runAction(context, session, () => session.api.post('/api/admin/versions/build'), success: 'بدأ البناء')) reload();
                        },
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
                  trailing: IconButton(tooltip: 'فتح تفاصيل البناء', icon: const Icon(Icons.open_in_new_rounded), onPressed: () => launchUrl(Uri.parse('${r['url']}'), mode: LaunchMode.externalApplication)),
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
        if (AdminTheme.forcedAccent != null || AdminTheme.forcedTone != null)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text('حددت الإدارة اللون أو الخلفية لكل المسؤولين من «هوية تطبيق الإدارة»، فاختيارك هنا يظهر عند إلغاء ذلك.', style: TextStyle(color: AdminColors.gold)),
          ),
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
