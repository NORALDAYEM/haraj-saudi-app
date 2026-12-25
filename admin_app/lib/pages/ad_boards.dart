import 'package:flutter/material.dart';

import '../api.dart';
import '../control_kit.dart';
import '../flag.dart';
import '../session.dart';
import '../ui.dart';
import 'color_picker.dart';
import 'custom_content.dart';
import 'storage.dart';

double _n(Object? v, double def) => v is num ? v.toDouble() : def;

/// رقم بشريط وزرّي زيادة ونقصان، يُكتب أيضاً بالضغط على قيمته.
class _Num extends StatelessWidget {
  final String label, unit;
  final double value, min, max;
  final ValueChanged<double> onChanged;
  const _Num(this.label, this.value, this.min, this.max, this.onChanged, {this.unit = ''});

  Future<void> _type(BuildContext context) async {
    final c = TextEditingController(text: '${value.round()}');
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.number, decoration: InputDecoration(helperText: 'من ${min.round()} إلى ${max.round()}')),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('تم'))],
      ),
    );
    final n = double.tryParse(normalizeArabic(v ?? ''));
    if (n != null) onChanged(n.clamp(min, max));
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label)),
          TextButton(onPressed: () => _type(context), child: Text('${value.round()}$unit', style: const TextStyle(fontWeight: FontWeight.w800))),
        ]),
        Row(children: [
          IconButton(tooltip: 'إنقاص $label', onPressed: value <= min ? null : () => onChanged((value - 1).clamp(min, max)), icon: const Icon(Icons.remove_rounded)),
          Expanded(child: Slider(value: value.clamp(min, max), min: min, max: max, divisions: (max - min).round(), onChanged: onChanged)),
          IconButton(tooltip: 'زيادة $label', onPressed: value >= max ? null : () => onChanged((value + 1).clamp(min, max)), icon: const Icon(Icons.add_rounded)),
        ]),
      ]);
}

/// لون اختياري: الفارغ يتبع الثيم.
class _Ink extends StatelessWidget {
  final String label, value;
  final ValueChanged<String> onChanged;
  const _Ink(this.label, this.value, this.onChanged);

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        subtitle: Text(value.isEmpty ? 'لون الثيم' : value, textDirection: value.isEmpty ? null : TextDirection.ltr, textAlign: TextAlign.right),
        trailing: CircleAvatar(radius: 16, backgroundColor: value.isEmpty ? AdminColors.border : Color(0xFF000000 | int.parse(value.substring(1), radix: 16))),
        onTap: () async {
          final c = await showAdminColorPicker(context, initial: value, title: label);
          if (c != null) onChanged(c.toUpperCase());
        },
      );
}

Widget _pick(String label, Map<String, String> items, Object? value, ValueChanged<String> onChanged) => DropdownButtonFormField<String>(
      key: ValueKey('$label-$value'),
      isExpanded: true,
      initialValue: items.containsKey(value) ? '$value' : null,
      decoration: InputDecoration(labelText: label),
      items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
      onChanged: (v) => v == null ? null : onChanged(v),
    );

/// نموذج لوحة إعلانات: مكانها وموعدها، وحجمها وشكلها، وحركتها، وإعلاناتها.
class AdBoardForm extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic>? item;
  final Map<String, String> Function(String key) names;
  final Map<String, String> categories;
  const AdBoardForm({super.key, required this.session, required this.item, required this.names, required this.categories});

  @override
  State<AdBoardForm> createState() => _AdBoardFormState();
}

class _AdBoardFormState extends State<AdBoardForm> {
  late final Map<String, dynamic> _v = {
    'place': 'home', 'shape': 'card', 'motion': 'slide', 'align': 'center', 'after': 4, 'every': 0, 'height': 140, 'width': 100, 'radius': 18, 'gap': 10, 'border': 0, //
    'borderColor': '', 'shadow': 8, 'opacity': 100, 'seconds': 5, 'dots': true, 'close': false, 'from': '', 'to': '',
    ...?widget.item,
  };
  late final _label = TextEditingController(text: '${_v['label'] ?? ''}');
  late final List<Map<String, dynamic>> _slides = asMapList(_v['slides']);
  late final Set<String> _sections = {for (final x in _v['sections'] as List? ?? const []) '$x'};

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  void _set(String k, Object? v) => setState(() => _v[k] = v);
  Widget _num(String key, String label, double min, double max, {String unit = ''}) => _Num(label, _n(_v[key], min), min, max, (v) => _set(key, v.round()), unit: unit);

  void _done() {
    final label = _label.text.trim();
    if (label.length < 2) return showMsg(context, 'اكتب اسم اللوحة', error: true);
    if (_slides.isEmpty) return showMsg(context, 'أضف إعلاناً واحداً على الأقل', error: true);
    Navigator.pop(context, {..._v, 'label': label, 'slides': _slides, 'sections': _sections.toList()}..remove('id')..remove('active'));
  }

  Future<void> _slide([int? i]) async {
    final r = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _SlideForm(session: widget.session, item: i == null ? null : _slides[i], names: widget.names, categories: widget.categories),
    );
    if (r != null && mounted) setState(() => i == null ? _slides.add(r) : _slides[i] = r);
  }

  Widget _when(String key, String label) {
    final at = '${_v[key] ?? ''}';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.event_rounded),
      title: Text(label),
      subtitle: Text(at.isEmpty ? 'بلا تحديد' : fmtRiyadh(at)),
      trailing: at.isEmpty ? null : IconButton(tooltip: 'إلغاء $label', icon: const Icon(Icons.close_rounded), onPressed: () => _set(key, '')),
      onTap: () async {
        final d = await pickRiyadhTime(context, initial: DateTime.tryParse(at));
        if (d != null && mounted) _set(key, d.toUtc().toIso8601String());
      },
    );
  }

  Widget _part(String title, List<Widget> children, {bool open = false}) => Card(
        child: ExpansionTile(
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          initiallyExpanded: open,
          maintainState: true,
          childrenPadding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (final c in children) Padding(padding: const EdgeInsets.only(bottom: 10), child: c)],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final names = widget.names;
    final types = names('types');
    return ContentFormSheet(title: widget.item == null ? 'لوحة جديدة' : 'تعديل اللوحة', onDone: _done, children: [
      TextField(controller: _label, maxLength: 40, decoration: const InputDecoration(labelText: 'اسم اللوحة (للإدارة فقط)', hintText: 'مثال: عروض الصيف')),
      _part('إعلانات اللوحة (${_slides.length})', open: true, [
        for (final (i, s) in _slides.indexed)
          ListTile(
            key: ValueKey('slide-$i'),
            contentPadding: EdgeInsets.zero,
            leading: s['type'] == 'image'
                ? ClipRRect(borderRadius: BorderRadius.circular(8), child: NetImage('${s['url']}', width: 52, height: 40))
                : SizedBox(width: 52, child: Icon(s['type'] == 'video' ? Icons.movie_rounded : Icons.text_fields_rounded, color: AdminColors.primary)),
            title: Text('${s['title'] ?? ''}'.isEmpty ? '${types[s['type']] ?? ''} ${i + 1}' : '${s['title']}', maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${types[s['type']] ?? ''} • ${names('targets')[s['target']] ?? 'لا شيء'}'),
            onTap: () => _slide(i),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (i > 0) IconButton(tooltip: 'تقديم', icon: const Icon(Icons.arrow_upward_rounded, size: 20), onPressed: () => setState(() => _slides.insert(i - 1, _slides.removeAt(i)))),
              IconButton(tooltip: 'حذف الإعلان', icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger, size: 20), onPressed: () => setState(() => _slides.removeAt(i))),
            ]),
          ),
        OutlinedButton.icon(onPressed: _slides.length >= 12 ? null : () => _slide(), icon: const Icon(Icons.add_rounded), label: const Text('إضافة صورة أو فيديو أو كتابة')),
      ]),
      _part('المكان والموعد', [
        _pick('مكان اللوحة', names('places'), _v['place'], (v) => _set('place', v)),
        if (_v['place'] == 'list') ...[
          _num('after', 'تظهر بعد كم إعلان', 1, 60),
          _num('every', 'تتكرر كل كم إعلان (0 = مرة واحدة)', 0, 60),
        ],
        if (const ['home', 'list'].contains(_v['place'])) ...[
          const Text('الأقسام الرئيسية (بدون اختيار تظهر في كلها)', style: TextStyle(color: AdminColors.muted, fontSize: 12.5)),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final m in names('mains').entries) FilterChip(label: Text(m.value), selected: _sections.contains(m.key), onSelected: (v) => setState(() => v ? _sections.add(m.key) : _sections.remove(m.key))),
          ]),
        ],
        _when('from', 'بداية العرض'),
        _when('to', 'نهاية العرض'),
      ]),
      _part('الحجم والشكل', [
        _pick('شكل اللوحة', names('shapes'), _v['shape'], (v) => _set('shape', v)),
        _num('height', 'الطول (الارتفاع)', 40, 600),
        if (_v['shape'] != 'wide') _num('width', 'العرض', 30, 100, unit: '%'),
        if (_v['shape'] != 'wide' && _n(_v['width'], 100) < 100) _pick('محاذاة اللوحة', names('aligns'), _v['align'], (v) => _set('align', v)),
        if (const ['card', 'arch', 'leaf', 'ticket'].contains(_v['shape'])) _num('radius', 'استدارة الحواف', 0, 60),
        _num('gap', 'المسافة فوقها وتحتها', 0, 60),
        _num('border', 'سماكة الإطار', 0, 8),
        if (_n(_v['border'], 0) > 0) _Ink('لون الإطار', '${_v['borderColor'] ?? ''}', (x) => _set('borderColor', x)),
        _num('shadow', 'الظل', 0, 40),
        _num('opacity', 'الوضوح', 10, 100, unit: '%'),
      ]),
      _part('الحركة', [
        _pick('حركة التقليب', names('motions'), _v['motion'], (v) => _set('motion', v)),
        _num('seconds', 'مدة كل إعلان بالثواني', 2, 60),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('نقاط التقليب'), value: _v['dots'] != false, onChanged: (v) => _set('dots', v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero, title: const Text('زر إغلاق للمستخدم'), subtitle: const Text('تختفي عنه حتى يفتح التطبيق من جديد'), value: _v['close'] == true, onChanged: (v) => _set('close', v)),
      ]),
    ]);
  }
}

class _SlideForm extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic>? item;
  final Map<String, String> Function(String key) names;
  final Map<String, String> categories;
  const _SlideForm({required this.session, required this.item, required this.names, required this.categories});

  @override
  State<_SlideForm> createState() => _SlideFormState();
}

class _SlideFormState extends State<_SlideForm> {
  late final Map<String, dynamic> _v = {'type': 'image', 'url': '', 'target': 'none', 'value': '', 'spot': 'bottom', 'align': 'start', 'size': 17, 'shade': 45, 'ink': '', 'bg': '', 'bg2': '', 'contain': false, ...?widget.item};
  late final _title = TextEditingController(text: '${_v['title'] ?? ''}');
  late final _body = TextEditingController(text: '${_v['body'] ?? ''}');
  late final _button = TextEditingController(text: '${_v['button'] ?? ''}');
  late final _value = TextEditingController(text: '${_v['value'] ?? ''}');

  @override
  void dispose() {
    for (final c in [_title, _body, _button, _value]) {
      c.dispose();
    }
    super.dispose();
  }

  void _set(String k, Object? v) => setState(() => _v[k] = v);
  bool get _typed => _v['target'] == 'url' || _v['target'] == 'listing';

  void _done() {
    final type = _v['type'], target = '${_v['target']}';
    final title = _title.text.trim(), body = _body.text.trim(), value = target == 'none' ? '' : _typed ? _value.text.trim() : '${_v['value'] ?? ''}';
    if (type == 'text' && title.isEmpty && body.isEmpty) return showMsg(context, 'اكتب عنواناً أو نصاً', error: true);
    if (type != 'text' && '${_v['url']}'.isEmpty) return showMsg(context, type == 'video' ? 'اختر فيديو من المخازن' : 'اختر صورة من المخازن', error: true);
    if (target == 'url' && !RegExp(r'^https://\S+$').hasMatch(value)) return showMsg(context, 'اكتب رابطاً يبدأ بـ https://', error: true);
    if (target != 'none' && value.isEmpty) return showMsg(context, 'اختر ما يفتحه الضغط', error: true);
    Navigator.pop(context, {..._v, 'title': title, 'body': body, 'button': target == 'none' ? '' : _button.text.trim(), 'value': value, if (type == 'text') 'url': ''});
  }

  @override
  Widget build(BuildContext context) {
    final names = widget.names;
    final type = '${_v['type']}', target = '${_v['target']}';
    return ContentFormSheet(title: widget.item == null ? 'إعلان جديد في اللوحة' : 'تعديل الإعلان', onDone: _done, doneLabel: 'تم', children: [
      SegmentedButton<String>(
        segments: [for (final e in names('types').entries) ButtonSegment(value: e.key, label: Text(e.value))],
        selected: {type},
        onSelectionChanged: (s) => setState(() {
          _v['type'] = s.first;
          _v['url'] = '';
        }),
      ),
      if (type != 'text') ...[
        MediaField(session: widget.session, label: type == 'video' ? 'الفيديو' : 'الصورة', kind: type, value: '${_v['url']}', onChanged: (u) => _set('url', u), help: type == 'video' ? 'MP4 حتى 30 ميجا، يعمل بلا صوت' : 'الأفضل عرض 1920 بكسل'),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('إظهارها كاملة بلا قص'), value: _v['contain'] == true, onChanged: (v) => _set('contain', v)),
      ],
      TextField(controller: _title, maxLength: 80, decoration: const InputDecoration(labelText: 'العنوان')),
      TextField(controller: _body, maxLength: 200, minLines: 1, maxLines: 3, decoration: const InputDecoration(labelText: 'النص')),
      _Num('حجم العنوان', _n(_v['size'], 17), 10, 44, (v) => _set('size', v.round())),
      _pick('مكان الكتابة', names('spots'), _v['spot'], (v) => _set('spot', v)),
      _pick('محاذاة الكتابة', names('aligns'), _v['align'], (v) => _set('align', v)),
      _Ink('لون الكتابة', '${_v['ink'] ?? ''}', (x) => _set('ink', x)),
      _Ink('لون الخلفية', '${_v['bg'] ?? ''}', (x) => _set('bg', x)),
      _Ink('لون الخلفية الثاني (تدرج)', '${_v['bg2'] ?? ''}', (x) => _set('bg2', x)),
      if (type != 'text') _Num('تظليل خلف الكتابة', _n(_v['shade'], 45), 0, 90, (v) => _set('shade', v.round()), unit: '%'),
      _pick('عند الضغط يفتح', names('targets'), target, (v) => setState(() {
            _v['target'] = v;
            _v['value'] = '';
            _value.clear();
          })),
      if (target == 'screen') _pick('الشاشة', names('screens'), _v['value'], (v) => _set('value', v)),
      if (target == 'category') _pick('القسم', widget.categories, _v['value'], (v) => _set('value', v)),
      if (_typed) TextField(controller: _value, textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: target == 'url' ? 'الرابط' : 'معرّف الإعلان', hintText: target == 'url' ? 'https://' : null)),
      if (target != 'none') TextField(controller: _button, maxLength: 24, decoration: const InputDecoration(labelText: 'نص الزر (اختياري)', hintText: 'مثال: تسوّق الآن')),
    ]);
  }
}

/// معالم الدول التي تظهر حين لا يوجد بنر مرفوع: إيقاف الجاهز منها، وإضافة معلم بصورة من المخازن.
class LandmarksPage extends StatefulWidget {
  final AdminSession session;
  const LandmarksPage({super.key, required this.session});

  @override
  State<LandmarksPage> createState() => _LandmarksPageState();
}

class _LandmarksPageState extends State<LandmarksPage> {
  static const _path = '/api/admin/control/content/landmarks';
  Map<String, dynamic>? _data;
  List<Map<String, dynamic>> _items = [];
  String? _error;
  bool _busy = false, _dirty = false;
  late String _cc = widget.session.country.isEmpty ? 'SA' : widget.session.country;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await widget.session.guard(() => widget.session.api.get(_path));
      if (!mounted) return;
      setState(() {
        _data = d;
        _items = asMapList(d['items']);
        _dirty = false;
      });
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    }
  }

  Map<String, String> get _countries => {for (final e in asMap(_data!['countries']).entries) e.key: '${e.value}'};
  bool _on(String id) => !_items.any((x) => x['id'] == id && x['active'] == false);
  String _url(Object? u) => '$u'.startsWith('/') ? '${widget.session.api.baseUrl}$u' : '$u';

  void _change(VoidCallback edit) => setState(() {
        edit();
        _dirty = true;
      });

  void _toggle(String id, bool on, {required bool builtin}) => _change(() {
        if (!builtin) {
          _items = [for (final x in _items) x['id'] == id ? {...x, 'active': on} : x];
        } else {
          _items = [for (final x in _items) if (x['id'] != id) x, if (!on) {'id': id, 'active': false}];
        }
      });

  Future<void> _add() async {
    final r = await showModalBottomSheet<Map<String, dynamic>>(
        context: context, isScrollControlled: true, useSafeArea: true, showDragHandle: true, builder: (_) => _LandmarkForm(session: widget.session));
    if (r != null && mounted) _change(() => _items = [..._items, {'id': 'new-${DateTime.now().microsecondsSinceEpoch}', 'active': true, 'country': _cc, ...r}]);
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final ok = await runAction(context, widget.session,
        () => widget.session.api.put(_path, {'items': [for (final x in _items) {...x, if ('${x['id']}'.startsWith('new-')) 'id': ''}]}),
        success: 'تم الحفظ، ويظهر للمستخدمين عند تحديث التطبيق');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) await _load();
  }

  Widget _card(Map<String, dynamic> x, {required bool builtin}) {
    final id = '${x['id']}', on = _on(id);
    return Card(
      key: ValueKey(id),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AspectRatio(aspectRatio: 16 / 9, child: Opacity(opacity: on ? 1 : 0.35, child: NetImage(_url(x['imageUrl'])))),
        ListTile(
          title: Text('${x['label']}', style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(['${x['place'] ?? ''}', if (builtin) 'جاهز مع التطبيق' else 'أضفته الإدارة', '${x['credit'] ?? ''}'].where((s) => s.isNotEmpty).join(' • ')),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if (!builtin) IconButton(tooltip: 'حذف المعلم', icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger), onPressed: () => _change(() => _items = [for (final i in _items) if (i['id'] != id) i])),
            Switch(value: on, onChanged: (v) => _toggle(id, v, builtin: builtin)),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_data == null) return Center(child: _error == null ? const CircularProgressIndicator() : ErrorView(_error!, onRetry: _load));
    final cards = [
      for (final x in _items) if (x['country'] == _cc) _card(x, builtin: false),
      for (final x in asMapList(_data!['builtin'])) if (x['country'] == _cc) _card(x, builtin: true),
    ];
    return UnsavedScope(
      count: _dirty ? 1 : 0,
      onDiscard: _load,
      child: Column(children: [
        Expanded(
          child: ListView(padding: const EdgeInsets.all(14), children: [
            const Text('تظهر أعلى الرئيسية مكان البنر حين لا ترفع بنراً، ولكل مستخدم معالم دولته. الحركة والسرعة وإظهار الاسم من استوديو التصميم ← الرئيسية.', style: TextStyle(color: AdminColors.muted, height: 1.5)),
            const SizedBox(height: 10),
            if (widget.session.country.isEmpty)
              DropdownButtonFormField<String>(
                initialValue: _countries.containsKey(_cc) ? _cc : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'الدولة'),
                items: [for (final e in _countries.entries) DropdownMenuItem(value: e.key, child: FlagName(e.key, e.value))],
                onChanged: (v) => setState(() => _cc = v ?? _cc),
              ),
            const SizedBox(height: 10),
            if (cards.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('لا توجد معالم لهذه الدولة بعد', textAlign: TextAlign.center)),
            LayoutBuilder(builder: (context, box) {
              final n = (box.maxWidth / 360).floor().clamp(1, 4);
              return Wrap(spacing: 10, runSpacing: 10, children: [for (final c in cards) SizedBox(width: (box.maxWidth - (n - 1) * 10) / n, child: c)]);
            }),
            const SizedBox(height: 10),
            OutlinedButton.icon(onPressed: _add, icon: const Icon(Icons.add_a_photo_rounded), label: const Text('إضافة معلم بصورة')),
          ]),
        ),
        SaveBar(count: _dirty ? 1 : 0, busy: _busy, onDiscard: _load, onSave: _save),
      ]),
    );
  }
}

class _LandmarkForm extends StatefulWidget {
  final AdminSession session;
  const _LandmarkForm({required this.session});

  @override
  State<_LandmarkForm> createState() => _LandmarkFormState();
}

class _LandmarkFormState extends State<_LandmarkForm> {
  final _label = TextEditingController(), _place = TextEditingController(), _credit = TextEditingController();
  String _image = '';

  @override
  void dispose() {
    for (final c in [_label, _place, _credit]) {
      c.dispose();
    }
    super.dispose();
  }

  void _done() {
    if (_label.text.trim().length < 2) return showMsg(context, 'اكتب اسم المعلم', error: true);
    if (_image.isEmpty) return showMsg(context, 'اختر صورة من المخازن', error: true);
    Navigator.pop(context, {'label': _label.text.trim(), 'place': _place.text.trim(), 'credit': _credit.text.trim(), 'imageUrl': _image});
  }

  @override
  Widget build(BuildContext context) => ContentFormSheet(title: 'معلم جديد', onDone: _done, children: [
        MediaField(session: widget.session, label: 'صورة المعلم', value: _image, onChanged: (u) => setState(() => _image = u), help: 'الأفضل 1920×1080'),
        TextField(controller: _label, maxLength: 40, decoration: const InputDecoration(labelText: 'اسم المعلم')),
        TextField(controller: _place, maxLength: 40, decoration: const InputDecoration(labelText: 'المدينة')),
        TextField(controller: _credit, maxLength: 80, decoration: const InputDecoration(labelText: 'اسم المصور (اختياري)', helperText: 'اكتبه إن كانت رخصة الصورة تشترطه')),
      ]);
}
