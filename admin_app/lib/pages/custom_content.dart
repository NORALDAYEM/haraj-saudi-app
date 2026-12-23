import 'package:flutter/material.dart';

import '../api.dart';
import '../control_kit.dart';
import '../live_preview.dart';
import '../session.dart';
import '../ui.dart';
import 'storage.dart';

/// ما تنشئه الإدارة من الصفر: خانات نموذج الإعلان (`listingFields`) والمربعات بوجهاتها (`tiles`).
/// إضافة وتعديل وترتيب وإيقاف وحذف في مسودة واحدة تُحفظ معاً، ولها تراجع من سجل التغييرات.
class CustomContentPage extends StatefulWidget {
  final AdminSession session;
  final String id;
  const CustomContentPage({super.key, required this.session, required this.id});

  @override
  State<CustomContentPage> createState() => _CustomContentPageState();
}

class _CustomContentPageState extends State<CustomContentPage> {
  Map<String, dynamic>? _data;
  List<Map<String, dynamic>>? _draft;
  String? _error;
  bool _busy = false;
  int _newSeq = 0;
  int _saves = 0;

  bool get _tiles => widget.id == 'tiles';
  String get _path => '/api/admin/control/content/${widget.id}';
  List<Map<String, dynamic>> get _saved => asMapList(_data!['items']);
  List<Map<String, dynamic>> get _items => _draft ?? _saved;
  Map<String, String> _names(String key) => {for (final e in asMap(_data![key]).entries) e.key: '${e.value}'};
  Map<String, String> get _categories => {for (final c in asMapList(_data!['categories'])) '${c['id']}': '${c['name'] ?? c['label'] ?? c['id']}'};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await widget.session.guard(() => widget.session.api.get(_path));
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    }
  }

  static bool _same(Map a, Map b) => a.keys.every((k) => '${a[k]}' == '${b[k]}');

  int get _count {
    final now = _draft;
    if (now == null) return 0;
    final old = {for (final i in _saved) '${i['id']}': i};
    var n = now.where((i) => old['${i['id']}'] == null || !_same(old['${i['id']}']!, i)).length;
    n += old.keys.where((id) => !now.any((i) => i['id'] == id)).length;
    final order = [for (final i in now) if (old.containsKey('${i['id']}')) '${i['id']}'];
    if (order.join('|') != old.keys.where(order.contains).join('|')) n++;
    return n;
  }

  void _change(void Function(List<Map<String, dynamic>> items) edit) {
    final items = [for (final i in _items) Map<String, dynamic>.of(i)];
    edit(items);
    setState(() {
      _draft = items;
      if (_count == 0) _draft = null;
    });
  }

  List<Map<String, dynamic>> _payload() => [
        for (final i in _items) {...i, 'id': '${i['id']}'.startsWith('new-') ? '' : i['id']},
      ];

  Future<void> _save() async {
    if (_busy) return;
    String line(List<Map<String, dynamic>> l) => l.isEmpty ? 'لا يوجد' : l.map((i) => '${i['label']}${i['active'] == false ? ' (موقوف)' : ''}').join('، ');
    final note = await showChangeSummary(context, [ChangeRow('${_data!['title']}', line(_saved), line(_items))]);
    if (note == null || !mounted) return;
    setState(() => _busy = true);
    final ok = await runAction(context, widget.session, () => widget.session.api.put(_path, {'items': _payload(), 'note': note}), success: 'تم الحفظ، ويظهر للمستخدمين عند تحديث التطبيق');
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        _draft = null;
        _saves++;
      }
    });
    if (ok) await _load();
  }

  Future<void> _edit([Map<String, dynamic>? item]) async {
    final r = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => _tiles
          ? _TileForm(session: widget.session, item: item, places: _names('places'), targets: _names('targets'), screens: _names('screens'), categories: _categories)
          : _FieldForm(item: item, isNew: item == null || '${item['id']}'.startsWith('new-'), types: _names('types'), categories: _categories),
    );
    if (r == null || !mounted) return;
    if (_items.any((i) => i['id'] != item?['id'] && !_tiles && normalizeArabic('${i['label']}') == normalizeArabic('${r['label']}'))) {
      return showMsg(context, 'توجد خانة بهذا الاسم', error: true);
    }
    _change((l) {
      if (item == null) {
        l.add({'id': 'new-${++_newSeq}', 'active': true, ...r});
      } else {
        l.firstWhere((i) => i['id'] == item['id']).addAll(r);
      }
    });
  }

  Future<void> _remove(Map<String, dynamic> it) async {
    if (!'${it['id']}'.startsWith('new-') &&
        !await confirm(context, 'حذف «${it['label']}»', _tiles ? 'يختفي المربع من التطبيق بعد الحفظ.' : 'تختفي الخانة وقيمها من كل الإعلانات بعد الحفظ. لإخفائها مؤقتاً أوقفها بدل الحذف.', ok: 'حذف', danger: true)) {
      return;
    }
    if (mounted) _change((l) => l.removeWhere((x) => x['id'] == it['id']));
  }

  String _details(Map<String, dynamic> it) {
    if (_tiles) {
      final v = '${it['value']}';
      final to = switch (it['target']) {
        'screen' => _names('screens')[v] ?? v,
        'category' => 'قسم ${_categories[v] ?? v}',
        'listing' => 'الإعلان $v',
        _ => v,
      };
      return '${_names('places')[it['place']] ?? ''} • يفتح: $to';
    }
    final cats = [for (final c in it['categories'] as List? ?? const []) _categories['$c'] ?? '$c'];
    return [
      _names('types')[it['type']] ?? '${it['type']}',
      if (it['required'] == true) 'إلزامية',
      cats.isEmpty ? 'كل الأقسام' : cats.join('، '),
    ].join(' • ');
  }

  Widget _preview() => LivePreview(
        session: widget.session,
        revision: _saves,
        focus: _items.any((i) => i['place'] == 'home') || _items.isEmpty ? 'app' : 'profileTiles',
        patch: (config) {
          final control = asMap(config['control']);
          control['tiles'] = [for (final i in _items) if (i['active'] != false) i];
          config['control'] = control;
        },
      );

  @override
  Widget build(BuildContext context) {
    if (_data == null) return Center(child: _error == null ? const CircularProgressIndicator() : ErrorView(_error!, onRetry: _load));
    final items = _items;
    final wide = _tiles && MediaQuery.sizeOf(context).width >= 980;
    final max = (_data!['max'] as num?)?.toInt() ?? (_tiles ? 24 : 40);
    void discard() => setState(() => _draft = null);
    return UnsavedScope(
      count: _count,
      onDiscard: discard,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: Text(
            _tiles
                ? 'أضف مربعاً باسم وصورة ووجهة تختارها. مكان المجموعة في الرئيسية يُغيَّر من «ترتيب الشاشات».'
                : 'أضف خانات يعبئها البائع عند إضافة إعلان، مثل الموديل أو عدد الغرف، وتظهر في «المواصفات» داخل الإعلان.',
            style: const TextStyle(color: AdminColors.muted, fontSize: 12.5, height: 1.5),
          ),
        ),
        if (_tiles && !wide) Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: PreviewCard(preview: _preview(), open: false)),
        Expanded(
          child: Row(children: [
            Expanded(
              child: ReorderableListView.builder(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
                buildDefaultDragHandles: false,
                itemCount: items.length,
                onReorder: (a, b) => _change((l) => l.insert(b > a ? b - 1 : b, l.removeAt(a))),
                header: items.isEmpty ? Padding(padding: const EdgeInsets.symmetric(vertical: 30), child: Text(_tiles ? 'لا توجد مربعات مضافة بعد' : 'لا توجد خانات مضافة بعد', textAlign: TextAlign.center, style: const TextStyle(color: AdminColors.muted))) : null,
                footer: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: FilledButton.icon(
                    onPressed: items.length >= max ? null : () => _edit(),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(_tiles ? 'إضافة مربع' : 'إضافة خانة'),
                  ),
                ),
                itemBuilder: (_, i) => _row(items[i], i),
              ),
            ),
            if (wide) SizedBox(width: 360, child: Padding(padding: const EdgeInsets.all(12), child: _preview())),
          ]),
        ),
        SaveBar(count: _count, busy: _busy, onDiscard: discard, onSave: _save),
      ]),
    );
  }

  Widget _row(Map<String, dynamic> it, int i) {
    final on = it['active'] != false;
    final image = '${it['imageUrl'] ?? ''}';
    return Card(
      key: ValueKey('c-${it['id']}'),
      child: Row(children: [
        ReorderableDragStartListener(
          index: i,
          child: const Tooltip(message: 'اسحب لتغيير الترتيب', child: SizedBox(width: 44, height: 64, child: Icon(Icons.drag_indicator_rounded, color: AdminColors.muted))),
        ),
        if (image.isNotEmpty) Padding(padding: const EdgeInsetsDirectional.only(end: 10), child: ClipRRect(borderRadius: BorderRadius.circular(8), child: NetImage(image, width: 40, height: 40))),
        Expanded(
          child: InkWell(
            onTap: () => _edit(it),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${it['label']}', style: TextStyle(fontWeight: FontWeight.w800, color: on ? AdminColors.ink : AdminColors.muted)),
                const SizedBox(height: 2),
                Text(_details(it), style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
              ]),
            ),
          ),
        ),
        IconButton(tooltip: 'حذف', icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger), onPressed: () => _remove(it)),
        Switch(value: on, onChanged: (v) => _change((l) => l.firstWhere((x) => x['id'] == it['id'])['active'] = v)),
        const SizedBox(width: 6),
      ]),
    );
  }
}

/// إطار نافذة التعديل: عنوان وحقول وزر الإضافة للمسودة.
class _FormSheet extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final VoidCallback onDone;
  const _FormSheet({required this.title, required this.children, required this.onDone});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          for (final c in children) Padding(padding: const EdgeInsets.only(top: 12), child: c),
          const SizedBox(height: 16),
          FilledButton(onPressed: onDone, child: const Text('إضافة للمسودة')),
        ]),
      );
}

DropdownButtonFormField<String> _dropdown(String label, Map<String, String> items, String? value, ValueChanged<String?>? onChanged, {String? helper}) => DropdownButtonFormField<String>(
      key: ValueKey('$label-${items.length}-${items.containsKey(value)}'),
      isExpanded: true,
      initialValue: items.containsKey(value) ? value : null,
      decoration: InputDecoration(labelText: label, helperText: helper, helperMaxLines: 3),
      items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
      onChanged: onChanged,
    );

class _FieldForm extends StatefulWidget {
  final Map<String, dynamic>? item;
  final bool isNew;
  final Map<String, String> types;
  final Map<String, String> categories;
  const _FieldForm({required this.item, required this.isNew, required this.types, required this.categories});

  @override
  State<_FieldForm> createState() => _FieldFormState();
}

class _FieldFormState extends State<_FieldForm> {
  late final _label = TextEditingController(text: '${widget.item?['label'] ?? ''}');
  late final _hint = TextEditingController(text: '${widget.item?['hint'] ?? ''}');
  late final _unit = TextEditingController(text: '${widget.item?['unit'] ?? ''}');
  late final _options = TextEditingController(text: (widget.item?['options'] as List? ?? const []).join('\n'));
  late String _type = '${widget.item?['type'] ?? 'text'}';
  late bool _required = widget.item?['required'] == true;
  late final Set<String> _cats = {for (final c in widget.item?['categories'] as List? ?? const []) '$c'};

  @override
  void dispose() {
    for (final c in [_label, _hint, _unit, _options]) {
      c.dispose();
    }
    super.dispose();
  }

  void _done() {
    final label = _label.text.trim();
    final options = _options.text.split('\n').map((o) => o.trim()).where((o) => o.isNotEmpty).toSet().toList();
    if (label.length < 2) return showMsg(context, 'اكتب اسم الخانة', error: true);
    if (_type == 'choice' && options.length < 2) return showMsg(context, 'اكتب خيارين على الأقل، كل خيار في سطر', error: true);
    Navigator.pop(context, {
      'label': label,
      'type': _type,
      'hint': _hint.text.trim(),
      'unit': _type == 'number' ? _unit.text.trim() : '',
      'options': _type == 'choice' ? options : <String>[],
      'required': _required && _type != 'bool',
      'categories': _cats.toList(),
    });
  }

  @override
  Widget build(BuildContext context) => _FormSheet(title: widget.item == null ? 'خانة جديدة' : 'تعديل الخانة', onDone: _done, children: [
        TextField(controller: _label, maxLength: 40, decoration: const InputDecoration(labelText: 'اسم الخانة', hintText: 'مثال: الموديل')),
        _dropdown('نوع الخانة', widget.types, _type, widget.isNew ? (v) => setState(() => _type = v ?? _type) : null, helper: widget.isNew ? null : 'لا يتغير النوع بعد الحفظ حتى تبقى قيم الإعلانات سليمة. أضف خانة جديدة بدلها.'),
        if (_type == 'choice') TextField(controller: _options, minLines: 3, maxLines: 8, decoration: const InputDecoration(labelText: 'الخيارات', helperText: 'كل خيار في سطر', alignLabelWithHint: true)),
        if (_type == 'number') TextField(controller: _unit, maxLength: 12, decoration: const InputDecoration(labelText: 'الوحدة (اختياري)', hintText: 'مثال: كم')),
        TextField(controller: _hint, maxLength: 80, decoration: const InputDecoration(labelText: 'توضيح للبائع (اختياري)')),
        if (_type != 'bool')
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('إلزامية'),
            subtitle: const Text('لا يُنشر الإعلان قبل تعبئتها'),
            value: _required,
            onChanged: (v) => setState(() => _required = v),
          ),
        const Text('الأقسام التي تظهر فيها (بدون اختيار تظهر في كل الأقسام)', style: TextStyle(color: AdminColors.muted, fontSize: 12.5)),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final c in widget.categories.entries)
            FilterChip(label: Text(c.value), selected: _cats.contains(c.key), onSelected: (v) => setState(() => v ? _cats.add(c.key) : _cats.remove(c.key))),
        ]),
      ]);
}

class _TileForm extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic>? item;
  final Map<String, String> places, targets, screens, categories;
  const _TileForm({required this.session, required this.item, required this.places, required this.targets, required this.screens, required this.categories});

  @override
  State<_TileForm> createState() => _TileFormState();
}

class _TileFormState extends State<_TileForm> {
  late final _label = TextEditingController(text: '${widget.item?['label'] ?? ''}');
  late String _place = '${widget.item?['place'] ?? 'home'}';
  late String _target = '${widget.item?['target'] ?? 'screen'}';
  late String _image = '${widget.item?['imageUrl'] ?? ''}';
  late String? _pick = widget.item?['value']?.toString();
  late final _value = TextEditingController(text: _typed(_target) ? _pick ?? '' : '');

  static bool _typed(String target) => target == 'listing' || target == 'url';

  @override
  void dispose() {
    _label.dispose();
    _value.dispose();
    super.dispose();
  }

  void _done() {
    final label = _label.text.trim();
    if (label.length < 2) return showMsg(context, 'اكتب اسم المربع', error: true);
    final value = _typed(_target) ? _value.text.trim() : _pick ?? '';
    final list = _target == 'screen' ? widget.screens : widget.categories;
    if (_target == 'url' && !RegExp(r'^https://\S+$').hasMatch(value)) return showMsg(context, 'اكتب رابطاً يبدأ بـ https://', error: true);
    if (value.isEmpty || (!_typed(_target) && !list.containsKey(value))) return showMsg(context, 'اختر الوجهة التي يفتحها المربع', error: true);
    Navigator.pop(context, {'label': label, 'place': _place, 'target': _target, 'value': value, 'imageUrl': _image});
  }

  @override
  Widget build(BuildContext context) => _FormSheet(title: widget.item == null ? 'مربع جديد' : 'تعديل المربع', onDone: _done, children: [
        TextField(controller: _label, maxLength: 24, decoration: const InputDecoration(labelText: 'اسم المربع', hintText: 'مثال: سيارات للإيجار')),
        _dropdown('مكانه', widget.places, _place, (v) => setState(() => _place = v ?? _place)),
        _dropdown('ماذا يفتح؟', widget.targets, _target, (v) => setState(() {
              _target = v ?? _target;
              _pick = null;
              _value.clear();
            })),
        switch (_target) {
          'screen' => _dropdown('الشاشة', widget.screens, _pick, (v) => setState(() => _pick = v)),
          'category' => _dropdown('القسم', widget.categories, _pick, (v) => setState(() => _pick = v)),
          _ => TextField(
              controller: _value,
              textDirection: TextDirection.ltr,
              keyboardType: _target == 'url' ? TextInputType.url : TextInputType.text,
              decoration: InputDecoration(labelText: _target == 'url' ? 'الرابط' : 'معرّف الإعلان', hintText: _target == 'url' ? 'https://' : null),
            ),
        },
        Row(children: [
          if (_image.isNotEmpty) ClipRRect(borderRadius: BorderRadius.circular(10), child: NetImage(_image, width: 56, height: 56)) else const Icon(Icons.image_outlined, size: 40, color: AdminColors.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Wrap(spacing: 8, runSpacing: 6, children: [
              OutlinedButton.icon(
                onPressed: () async {
                  final url = await pickMedia(context, widget.session, square: true, title: 'صورة المربع');
                  if (url != null && mounted) setState(() => _image = url);
                },
                icon: const Icon(Icons.photo_library_rounded),
                label: Text(_image.isEmpty ? 'اختيار صورة' : 'تغيير الصورة'),
              ),
              if (_image.isNotEmpty) TextButton(onPressed: () => setState(() => _image = ''), child: const Text('إزالة')),
            ]),
          ),
        ]),
        const Text('بدون صورة تظهر أيقونة مناسبة للوجهة.', style: TextStyle(color: AdminColors.muted, fontSize: 12.5)),
      ]);
}
