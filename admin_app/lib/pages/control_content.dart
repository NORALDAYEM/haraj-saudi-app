import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../control_kit.dart';
import '../live_preview.dart';
import '../nav.dart';
import '../session.dart';
import '../ui.dart';
import 'color_picker.dart' show hexToColor;
import 'push_settings.dart' show ColorDot;

// ─────────────────────────── نصوص التطبيق ───────────────────────────

/// تعديل أي نص عربي ثابت في تطبيق المستخدمين، مع استعادة الأصلي.
class AppTextsPage extends StatefulWidget {
  final AdminSession session;

  /// مجموعة تُعرض وحدها، مثل «الإشعارات»؛ وبدونها كل النصوص مع اختيار المجموعة.
  final String? group;
  const AppTextsPage({super.key, required this.session, this.group});

  @override
  State<AppTextsPage> createState() => _AppTextsPageState();
}

class _AppTextsPageState extends State<AppTextsPage> {
  static const _limit = 40;
  late final _search = TextEditingController(text: widget.group == null ? NavArgs.of('appTexts', 'q') : null);
  Timer? _typing;
  List<Map<String, dynamic>> _items = const [];
  List<String> _groups = const [];
  int _total = 0;
  int _offset = 0;
  late String _group = widget.group ?? '';
  bool _modifiedOnly = false;
  bool _loading = false;
  bool _busy = false;
  String? _error;
  int _seq = 0;

  /// المسودة: معرّف النص ← (العنصر، القيمة الجديدة أو null للأصلي). تبقى عند تغيير الصفحة أو البحث.
  final Map<String, (Map<String, dynamic>, String?)> _draft = {};

  /// مسودة الشكل: معرّف النص ← (العنصر، شكله الجديد أو null للأصلي).
  final Map<String, (Map<String, dynamic>, Map<String, dynamic>?)> _looks = {};
  int get _count => _draft.length + _looks.length;
  void _clear() {
    _draft.clear();
    _looks.clear();
  }

  static Map<String, dynamic>? _savedLook(Map<String, dynamic> it) => it['style'] is Map ? Map<String, dynamic>.from(it['style'] as Map) : null;
  Map<String, dynamic>? _look(Map<String, dynamic> it) => _looks.containsKey('${it['id']}') ? _looks['${it['id']}']!.$2 : _savedLook(it);
  void _putLook(Map<String, dynamic> it, Map<String, dynamic>? look) => setState(() {
        if (lookText(look) == lookText(_savedLook(it))) {
          _looks.remove('${it['id']}');
        } else {
          _looks['${it['id']}'] = (it, look);
        }
      });

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({int offset = 0}) async {
    final mine = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final qs = {
        if (_search.text.trim().isNotEmpty) 'q': _search.text.trim(),
        if (_group.isNotEmpty) 'group': _group,
        if (_modifiedOnly) 'modified': '1',
        'offset': '$offset',
        'limit': '$_limit',
      };
      final d = await widget.session.guard(() => widget.session.api.get(Uri(path: '/api/admin/control/texts', queryParameters: qs).toString()));
      if (!mounted || mine != _seq) return;
      setState(() {
        _items = asMapList(d['items']);
        _groups = [for (final g in (d['groups'] as List? ?? const [])) g is Map ? '${g['id'] ?? g['title']}' : '$g'];
        _total = (d['total'] as num?)?.toInt() ?? 0;
        _offset = offset;
      });
    } catch (e) {
      if (mounted && mine == _seq) setState(() => _error = adminError(e));
    } finally {
      if (mounted && mine == _seq) setState(() => _loading = false);
    }
  }

  String _saved(Map<String, dynamic> it) => '${it['value'] ?? it['text'] ?? ''}';
  String _current(Map<String, dynamic> it) {
    final d = _draft['${it['id']}'];
    return d == null ? _saved(it) : (d.$2 ?? '${it['text']}');
  }

  void _put(Map<String, dynamic> it, String? value) {
    final id = '${it['id']}';
    final original = '${it['text']}';
    final v = value == original ? null : value;
    setState(() {
      if ((v ?? original) == _saved(it)) {
        _draft.remove(id);
      } else {
        _draft[id] = (it, v);
      }
    });
  }

  /// القيم المتغيرة في النص، مثل {الاسم}: يملؤها التطبيق وقت العرض.
  static List<String> _vars(Map<String, dynamic> it) => [for (final v in (it['vars'] as List? ?? const [])) '$v'];

  Future<void> _edit(Map<String, dynamic> it) async {
    final ctrl = TextEditingController(text: _current(it));
    final vars = _vars(it);
    var look = _look(it);
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تعديل النص'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('النص الأصلي', style: TextStyle(color: AdminColors.muted, fontSize: 12)),
              SelectableText('${it['text']}'),
              const SizedBox(height: 12),
              TextField(controller: ctrl, autofocus: true, minLines: 1, maxLines: 6, maxLength: 1000, decoration: const InputDecoration(labelText: 'النص الجديد')),
              if (vars.isNotEmpty) ...[
                const Text('الكلمات بين القوسين {} قيم يضعها التطبيق، مثل الاسم والسعر. اضغط لإدراجها في موضع المؤشر:', style: TextStyle(color: AdminColors.muted, fontSize: 12.5, height: 1.5)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final v in vars)
                    ActionChip(
                      label: Text('{$v}'),
                      onPressed: () {
                        final sel = ctrl.selection.isValid ? ctrl.selection : TextSelection.collapsed(offset: ctrl.text.length);
                        ctrl.value = TextEditingValue(
                          text: ctrl.text.replaceRange(sel.start, sel.end, '{$v}'),
                          selection: TextSelection.collapsed(offset: sel.start + v.length + 2),
                        );
                      },
                    ),
                ]),
              ],
              if (it['app'] != false) _LookEditor(text: ctrl, look: look, onChanged: (v) => look = v),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('إضافة للمسودة')),
        ],
      ),
    );
    // بعد انتهاء حركة إغلاق النافذة.
    WidgetsBinding.instance.addPostFrameCallback((_) => Future.delayed(const Duration(milliseconds: 400), ctrl.dispose));
    if (r == null || !mounted) return;
    if (r.isEmpty) return showMsg(context, 'النص فارغ. لإعادة الأصلي استخدم زر الاستعادة.', error: true);
    final unknown = RegExp(r'\{([^{}]*)\}').allMatches(r).map((m) => m.group(1)!).where((v) => !vars.contains(v)).firstOrNull;
    if (vars.isNotEmpty && unknown != null) return showMsg(context, 'القيمة {$unknown} غير موجودة في هذا النص', error: true);
    _put(it, r);
    if (it['app'] != false) _putLook(it, look);
  }

  Future<void> _save() async {
    if (_busy) return;
    final rows = [for (final d in _draft.values) ChangeRow('${d.$1['group'] ?? 'نص'}', _saved(d.$1), d.$2 ?? '${d.$1['text']} (الأصلي)'),
      for (final d in _looks.values) ChangeRow('شكل: ${d.$1['text']}', lookText(_savedLook(d.$1)), lookText(d.$2)),
    ];
    if (await showChangeSummary(context, rows, withNote: false) == null || !mounted) return;
    setState(() => _busy = true);
    var ok = true;
    for (final part in splitChanges({for (final e in _draft.entries) e.key: e.value.$2})) {
      if (!mounted) return;
      ok = await runAction(context, widget.session, () => widget.session.api.put('/api/admin/control/texts', {'changes': part}));
      if (!ok) break;
      _draft.removeWhere((k, _) => part.containsKey(k));
    }
    for (final part in ok ? splitChanges({for (final e in _looks.entries) e.key: e.value.$2}) : const <Map<String, Object?>>[]) {
      if (!mounted) return;
      ok = await runAction(context, widget.session, () => widget.session.api.put('/api/admin/control/texts', {'styles': part}));
      if (!ok) break;
      _looks.removeWhere((k, _) => part.containsKey(k));
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) showMsg(context, 'تم حفظ النصوص');
    await _load(offset: _offset);
  }

  @override
  Widget build(BuildContext context) {
    final pages = (_total / _limit).ceil();
    return UnsavedScope(
      count: _count,
      onDiscard: () => setState(_clear),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: TextField(
            controller: _search,
            decoration: const InputDecoration(hintText: 'ابحث عن نص كما يظهر في التطبيق', prefixIcon: Icon(Icons.search_rounded)),
            onChanged: (_) {
              _typing?.cancel();
              _typing = Timer(const Duration(milliseconds: 400), _load);
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
          child: Row(children: [
            if (widget.group != null)
              const Expanded(child: Text('نص كل تنبيه يرسله التطبيق تلقائياً. الكلمات بين القوسين {} قيم متغيرة مثل الاسم.', style: TextStyle(color: AdminColors.muted, fontSize: 12.5, height: 1.5)))
            else
            Expanded(
              child: DropdownButtonFormField<String>(
                key: ValueKey('g-${_groups.length}'),
                initialValue: _group.isEmpty || _groups.contains(_group) ? _group : '',
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'المجموعة', isDense: true),
                items: [
                  const DropdownMenuItem(value: '', child: Text('كل المجموعات')),
                  for (final g in _groups) DropdownMenuItem(value: g, child: Text(g, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) {
                  _group = v ?? '';
                  _load();
                },
              ),
            ),
            const SizedBox(width: 8),
            FilterChip(
              label: const Text('المعدّل فقط'),
              selected: _modifiedOnly,
              onSelected: (v) {
                _modifiedOnly = v;
                _load();
              },
            ),
          ]),
        ),
        if (_loading) const Padding(padding: EdgeInsets.only(top: 6), child: LinearProgressIndicator()),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _load(offset: _offset),
            child: _error != null
                ? ListView(children: [ErrorView(_error!, onRetry: () => _load(offset: _offset))])
                : _items.isEmpty && !_loading
                    ? const EmptyView('لا يوجد نص مطابق', icon: Icons.text_fields_rounded)
                    : ListView(padding: const EdgeInsets.all(14), children: [
                        Text('$_total نص', style: const TextStyle(color: AdminColors.muted)),
                        for (final it in _items) _tile(it),
                        if (pages > 1)
                          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            IconButton(tooltip: 'السابق', onPressed: _offset == 0 || _loading ? null : () => _load(offset: _offset - _limit), icon: const Icon(Icons.chevron_right_rounded)),
                            Text('${_offset ~/ _limit + 1} من $pages'),
                            IconButton(
                                tooltip: 'التالي', onPressed: _offset + _limit >= _total || _loading ? null : () => _load(offset: _offset + _limit), icon: const Icon(Icons.chevron_left_rounded)),
                          ]),
                      ]),
          ),
        ),
        SaveBar(count: _count, busy: _busy, onDiscard: () => setState(_clear), onSave: _save),
      ]),
    );
  }

  Widget _tile(Map<String, dynamic> it) {
    final look = _look(it);
    final pending = _draft.containsKey('${it['id']}') || _looks.containsKey('${it['id']}');
    final cur = _current(it);
    final differs = cur != '${it['text']}';
    final edited = differs || look != null;
    return Card(
      child: ListTile(
        onTap: () => _edit(it),
        title: Text(cur, maxLines: 3, overflow: TextOverflow.ellipsis),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (differs) Text('الأصلي: ${it['text']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
          if (look != null) Text(lookText(look), style: const TextStyle(color: AdminColors.primary, fontSize: 12)),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(spacing: 6, children: [
              Pill('${it['group'] ?? ''}', color: AdminColors.muted),
              if (pending) const Pill('لم يُحفظ', color: AdminColors.gold) else if (it['modified'] == true) const Pill('معدّل'),
            ]),
          ),
        ]),
        trailing: edited
            ? IconButton(
                tooltip: 'استعادة النص الأصلي',
                icon: const Icon(Icons.settings_backup_restore_rounded),
                onPressed: () {
                  _put(it, null);
                  _putLook(it, null);
                })
            : const Icon(Icons.edit_rounded, size: 20),
      ),
    );
  }
}

/// لون النص وحجمه وسماكته وإخفاؤه، مع معاينة فورية.
class _LookEditor extends StatefulWidget {
  final TextEditingController text;
  final Map<String, dynamic>? look;
  final ValueChanged<Map<String, dynamic>?> onChanged;
  const _LookEditor({required this.text, required this.look, required this.onChanged});

  @override
  State<_LookEditor> createState() => _LookEditorState();
}

class _LookEditorState extends State<_LookEditor> {
  late final Map<String, dynamic> _v = {...?widget.look};

  void _set(String key, Object? value) {
    setState(() => value == null ? _v.remove(key) : _v[key] = value);
    widget.onChanged(_v.isEmpty ? null : {..._v});
  }

  @override
  Widget build(BuildContext context) {
    final scale = (_v['scale'] as num?)?.toDouble() ?? 1;
    final bold = _v['bold'] as bool?;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Divider(height: 28),
      Row(children: [
        const Expanded(child: Text('شكل هذا النص', style: TextStyle(fontWeight: FontWeight.w800))),
        if (_v.isNotEmpty)
          TextButton(
            onPressed: () {
              setState(_v.clear);
              widget.onChanged(null);
            },
            child: const Text('الشكل الأصلي'),
          ),
      ]),
      const SizedBox(height: 6),
      ListenableBuilder(
        listenable: widget.text,
        builder: (_, __) => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(border: Border.all(color: AdminColors.border), borderRadius: BorderRadius.circular(12)),
          child: Text(
            _v['hidden'] == true ? 'لن يظهر هذا النص في التطبيق' : widget.text.text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: _v['hidden'] == true ? 13 : 16 * scale,
              color: _v['hidden'] == true ? AdminColors.muted : hexToColor('${_v['color'] ?? ''}'),
              fontWeight: bold == null ? null : (bold ? FontWeight.w800 : FontWeight.w400),
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      Row(children: [
        const Expanded(child: Text('اللون')),
        ColorDot(color: '${_v['color'] ?? ''}', title: 'لون النص', allowEmpty: true, onChanged: (c) => _set('color', c.isEmpty ? null : c)),
      ]),
      Row(children: [
        SizedBox(width: 92, child: Text('الحجم ${(scale * 100).round()}%')),
        Expanded(child: Slider(min: 0.7, max: 1.6, divisions: 18, value: scale.clamp(0.7, 1.6), onChanged: (x) => _set('scale', (x - 1).abs() < 0.01 ? null : (x * 100).round() / 100))),
      ]),
      Wrap(spacing: 6, children: [
        for (final (label, value) in const [('السماكة الأصلية', null), ('عريض', true), ('عادي', false)])
          ChoiceChip(label: Text(label), selected: bold == value, onSelected: (_) => _set('bold', value)),
      ]),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('إخفاء هذا النص'),
        subtitle: const Text('يختفي في كل مكان يظهر فيه. لا تخفِ نص زر يحتاجه المستخدم.'),
        value: _v['hidden'] == true,
        onChanged: (x) => _set('hidden', x ? true : null),
      ),
    ]);
  }
}

// ─────────────────── ترتيب الشاشات وقوائم الاختيار ───────────────────

class LayoutsPage extends StatelessWidget {
  final AdminSession session;

  /// قوائم الخرائط والتوصيل وحدها، في قسمها. وفي «ترتيب الشاشات» بقية القوائم.
  final bool delivery;
  const LayoutsPage({super.key, required this.session, this.delivery = false});

  @override
  Widget build(BuildContext context) => _OrderPage(session: session, options: false, delivery: delivery);
}

class OptionsPage extends StatelessWidget {
  final AdminSession session;
  const OptionsPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) => _OrderPage(session: session, options: true);
}

/// قوائم تُرتّب بالسحب: أقسام الشاشات (إظهار وإخفاء مع القفل)، وعناصر الاختيار (إضافة وتسمية وتعطيل).
class _OrderPage extends StatefulWidget {
  final AdminSession session;
  final bool options;
  final bool delivery;
  const _OrderPage({required this.session, required this.options, this.delivery = false});

  @override
  State<_OrderPage> createState() => _OrderPageState();
}

class _OrderPageState extends State<_OrderPage> {
  List<Map<String, dynamic>>? _lists;
  final Map<String, List<Map<String, dynamic>>> _draft = {};
  late String _id = NavArgs.of(widget.delivery ? 'deliveryOrder' : 'layouts', 'id') ?? '';
  static const _deliveryLists = {'map.buttons', 'track.sections', 'ride.sections', 'job.parts', 'trip.parts'};
  String? _error;
  bool _busy = false;
  int _newSeq = 0;

  bool get _opt => widget.options;
  String get _path => '/api/admin/control/${_opt ? 'options' : 'layouts'}';
  String get _flag => _opt ? 'active' : 'visible';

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
        final all = asMapList(d[_opt ? 'lists' : 'layouts']);
        _lists = _opt
            ? all
            : widget.delivery
                ? [for (final id in _deliveryLists) ...all.where((l) => l['id'] == id)]
                : [for (final l in all) if (!_deliveryLists.contains(l['id'])) l];
        if (!_lists!.any((l) => l['id'] == _id)) _id = _lists!.isEmpty ? '' : '${_lists!.first['id']}';
        _draft.removeWhere((k, _) => !_lists!.any((l) => l['id'] == k));
      });
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    }
  }

  List<Map<String, dynamic>> _saved(String id) => asMapList(_lists!.firstWhere((l) => l['id'] == id)['items']);
  List<Map<String, dynamic>> _items(String id) => _draft[id] ?? _saved(id);

  /// عدد التغييرات في قائمة: كل اسم أو حالة أو إضافة، والترتيب تغيير واحد.
  int _diff(String id) {
    final now = _draft[id];
    if (now == null) return 0;
    final old = {for (final i in _saved(id)) '${i['id']}': i};
    var n = 0;
    for (final i in now) {
      final o = old['${i['id']}'];
      if (o == null || o['label'] != i['label'] || (o[_flag] != false) != (i[_flag] != false)) n++;
    }
    final order = [for (final i in now) if (old.containsKey('${i['id']}')) '${i['id']}'];
    if (order.join('|') != old.keys.join('|')) n++;
    return n;
  }

  int get _count => _draft.keys.fold(0, (a, id) => a + _diff(id));

  void _change(void Function(List<Map<String, dynamic>> items) edit) {
    final items = [for (final i in _items(_id)) Map<String, dynamic>.of(i)];
    edit(items);
    setState(() {
      _draft[_id] = items;
      if (_diff(_id) == 0) _draft.remove(_id);
    });
  }

  Future<void> _nameDialog({Map<String, dynamic>? item}) async {
    final ctrl = TextEditingController(text: '${item?['label'] ?? ''}');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(item == null ? 'إضافة اختيار' : 'تعديل الاسم'),
        content: TextField(controller: ctrl, autofocus: true, maxLength: 60, decoration: const InputDecoration(labelText: 'الاسم كما يظهر للمستخدم')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text(item == null ? 'إضافة' : 'تم')),
        ],
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => Future.delayed(const Duration(milliseconds: 400), ctrl.dispose));
    if (name == null || !mounted) return;
    if (name.length < 2) return showMsg(context, 'الاسم حرفان على الأقل', error: true);
    if (_items(_id).any((i) => i['id'] != item?['id'] && normalizeArabic('${i['label']}') == normalizeArabic(name))) {
      return showMsg(context, 'يوجد اختيار بهذا الاسم', error: true);
    }
    _change((items) {
      if (item == null) {
        // المعرّف المؤقت لا يُرسل؛ السيرفر يولّد المعرّف الدائم.
        items.add({'id': 'new-${++_newSeq}', 'label': name, 'active': true, 'builtin': false, 'isNew': true});
      } else {
        items.firstWhere((i) => i['id'] == item['id'])['label'] = name;
      }
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    for (final id in _draft.keys) {
      if (_opt && _draft[id]!.every((i) => i['active'] == false)) {
        return showMsg(context, 'أبقِ اختياراً واحداً مفعّلاً على الأقل', error: true);
      }
    }
    final rows = [
      for (final id in _draft.keys)
        if (_diff(id) > 0) ChangeRow('${_lists!.firstWhere((l) => l['id'] == id)['title']}', _names(_saved(id)), _names(_draft[id]!)),
    ];
    final note = await showChangeSummary(context, rows);
    if (note == null || !mounted) return;
    setState(() => _busy = true);
    var ok = true;
    for (final id in _draft.keys.toList()) {
      final items = [
        for (final i in _draft[id]!) {if (i['isNew'] != true) 'id': i['id'], if (_opt) 'label': i['label'], _flag: i[_flag] != false},
      ];
      ok = await runAction(context, widget.session, () => widget.session.api.put('$_path/${Uri.encodeComponent(id)}', {'items': items, 'note': note}));
      if (!ok || !mounted) break;
      _draft.remove(id);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _saves++;
    });
    if (ok) showMsg(context, 'تم الحفظ، ويظهر للمستخدمين عند تحديث التطبيق');
    if (ok) await _load();
  }

  /// الشاشة التي يظهر فيها ترتيب القائمة المفتوحة.
  String? get _previewFocus => _opt
      ? null
      : const {'home.sections': 'app', 'nav.tabs': 'bottomNav', 'profile.tiles': 'profileTiles', 'profile.menu': 'profile', 'track.sections': 'track', 'ride.sections': 'ride', 'map.buttons': 'map', 'job.parts': 'driverJob', 'trip.parts': 'orders', 'login.sections': 'login', 'login.quick': 'login', 'auction.sections': 'auctionPage'}[_id];

  int _saves = 0;

  Widget _preview() => LivePreview(
        session: widget.session,
        revision: _saves,
        focus: _previewFocus!,
        patch: (config) {
          final control = asMap(config['control']);
          control['layouts'] = {
            ...asMap(control['layouts']),
            for (final id in _draft.keys) id: [for (final i in _draft[id]!) {'id': i['id'], 'visible': i['visible'] != false}],
          };
          config['control'] = control;
        },
      );

  String _names(List<Map<String, dynamic>> items) => items.map((i) => '${i['label']}${i[_flag] == false ? (_opt ? ' (معطّل)' : ' (مخفي)') : ''}').join('، ');

  Future<void> _reset() async {
    final title = _lists!.firstWhere((l) => l['id'] == _id)['title'];
    if (!await confirm(context, widget.session.country.isEmpty ? 'استعادة الأصلي' : 'كما في كل الدول', widget.session.country.isNotEmpty ? 'تعود «$title» في ${widget.session.countryName} لتتبع «كل الدول». متابعة؟' : _opt ? 'تعود قائمة «$title» لأصلها، وتُعطّل العناصر المضافة. متابعة؟' : 'يعود ترتيب «$title» وإظهار عناصره للوضع الأصلي. متابعة؟', ok: 'استعادة', danger: true)) {
      return;
    }
    if (!mounted) return;
    final ok = await runAction(context, widget.session, () => widget.session.api.put('$_path/${Uri.encodeComponent(_id)}', {'items': null}), success: 'تمت الاستعادة');
    if (!ok || !mounted) return;
    _draft.remove(_id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final lists = _lists;
    if (lists == null) return Center(child: _error == null ? const CircularProgressIndicator() : ErrorView(_error!, onRetry: _load));
    if (lists.isEmpty) return const EmptyView('لا توجد قوائم متاحة');
    final items = _items(_id);
    final wide = MediaQuery.sizeOf(context).width >= 980;
    return UnsavedScope(
      count: _count,
      onDiscard: () => setState(_draft.clear),
      child: Column(children: [
        SizedBox(
          height: 60,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6), children: [
            for (final l in lists)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(
                  label: Text('${l['title']}${_diff('${l['id']}') > 0 ? ' •' : ''}'),
                  selected: l['id'] == _id,
                  onSelected: (_) => setState(() => _id = '${l['id']}'),
                ),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(children: [
            Expanded(
              child: Text(_opt ? 'اسحب للترتيب. الاختيار المعطّل لا يُحذف حتى تبقى البيانات القديمة سليمة.' : 'اسحب للترتيب، وأوقف المفتاح لإخفاء العنصر. العناصر المقفلة لا تُخفى.',
                  style: const TextStyle(color: AdminColors.muted, fontSize: 12.5, height: 1.5)),
            ),
            IconButton(tooltip: widget.session.country.isEmpty ? 'استعادة الأصلي' : 'كما في كل الدول', icon: const Icon(Icons.settings_backup_restore_rounded), onPressed: _busy ? null : _reset),
          ]),
        ),
        if (_previewFocus != null && !wide) Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: PreviewCard(preview: _preview(), open: false)),
        Expanded(
          child: Row(children: [Expanded(child: ReorderableListView.builder(
            key: PageStorageKey('order-$_id'),
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
            buildDefaultDragHandles: false,
            itemCount: items.length,
            onReorder: (a, b) => _change((l) => l.insert(b > a ? b - 1 : b, l.removeAt(a))),
            footer: _opt && widget.session.country.isEmpty && !_lists!.any((l) => l['id'] == _id && l['fixed'] == true)
                ? Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: OutlinedButton.icon(onPressed: items.length >= 40 ? null : () => _nameDialog(), icon: const Icon(Icons.add_rounded), label: const Text('إضافة اختيار')),
                  )
                : null,
            itemBuilder: (_, i) => _row(items[i], i),
          )),
            if (_previewFocus != null && wide) SizedBox(width: 360, child: Padding(padding: const EdgeInsets.all(12), child: _preview())),
          ]),
        ),
        SaveBar(count: _count, busy: _busy, onDiscard: () => setState(_draft.clear), onSave: _save),
      ]),
    );
  }

  Widget _row(Map<String, dynamic> it, int i) {
    final locked = it['locked'] == true;
    final on = it[_flag] != false;
    return Card(
      key: ValueKey('it-$_id-${it['id']}'),
      child: Row(children: [
        ReorderableDragStartListener(
          index: i,
          child: const Tooltip(message: 'اسحب لتغيير الترتيب', child: SizedBox(width: 48, height: 56, child: Icon(Icons.drag_indicator_rounded, color: AdminColors.muted))),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${it['label']}', style: TextStyle(fontWeight: FontWeight.w800, color: on ? AdminColors.ink : AdminColors.muted)),
            if (_opt && it['builtin'] != true) const Text('مضاف', style: TextStyle(color: AdminColors.muted, fontSize: 11.5)),
          ]),
        ),
        if (_opt) IconButton(tooltip: 'تعديل الاسم', icon: const Icon(Icons.edit_rounded), onPressed: () => _nameDialog(item: it)),
        if (_opt && it['isNew'] == true)
          IconButton(tooltip: 'إزالة', icon: const Icon(Icons.close_rounded), onPressed: () => _change((l) => l.removeWhere((x) => x['id'] == it['id'])))
        else if (locked)
          const Tooltip(message: 'عنصر أساسي لا يمكن إخفاؤه', child: SizedBox(width: 60, height: 48, child: Icon(Icons.lock_rounded, color: AdminColors.gold)))
        else
          Switch(
            value: on,
            onChanged: (v) => _change((l) => l.firstWhere((x) => x['id'] == it['id'])[_flag] = v),
          ),
        const SizedBox(width: 6),
      ]),
    );
  }
}
