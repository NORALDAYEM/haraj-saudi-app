import 'package:flutter/material.dart';

import '../api.dart';
import '../control_kit.dart';
import '../live_preview.dart';
import '../session.dart';
import '../ui.dart';
import 'ad_boards.dart';
import 'color_picker.dart';
import 'settings.dart' show categoryIconNames;
import 'storage.dart';
import 'pay_methods.dart';
import 'section_rules.dart';

/// ما تنشئه الإدارة من الصفر: خانات نموذج الإعلان (`listingFields`) والمربعات بوجهاتها (`tiles`) والأقسام الرئيسية (`mainSections`).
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
  bool get _mains => widget.id == 'mainSections';
  bool get _boards => widget.id == 'boards';
  bool get _pays => widget.id == 'paymentMethods';
  bool get _shown => _tiles || _mains || _boards;

  /// مكان آخر لوحة عُدّلت، فتعرضه المعاينة.
  String? _place;

  /// أسماء الأقسام الفرعية الممكنة لنوع القسم الرئيسي.
  /// والجديدة منها في المسودة قبل حفظها.
  Map<String, String> _subs(Object? kind) => kind == 'market' ? {..._categories, for (final n in _newSubs) '${n['id']}': '${n['name']}'} : _names('$kind');
  Iterable<Map<String, dynamic>> get _newSubs => _items.expand((i) => asMapList(i['newItems']));
  String get _path => '/api/admin/control/content/${widget.id}';
  List<Map<String, dynamic>> get _saved => asMapList(_data!['items']);
  List<Map<String, dynamic>> get _items => _draft ?? _saved;
  Map<String, String> _names(String key) => {for (final e in asMap(_data![key]).entries) e.key: '${e.value}'};
  late final _access = AccessNames(countries: _names('countries'), accounts: _names('accounts'), people: _names('people'));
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

  /// قسم رئيسي جديد: من قالب جاهز أو فارغ، ثم يُعدّل قبل الحفظ.
  Future<void> _addMain() async {
    final templates = asMapList(_data!['templates']);
    final ops = asMap(_data!['ops']);
    final pick = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(12, 0, 12, 16), children: [
        Text('ابدأ من قالب جاهز', style: Theme.of(ctx).textTheme.titleLarge),
        const Text('يعبئ القالب طريقة العمل والزر والعرض وخانات النشر، وتعدّلها كما تريد قبل الحفظ.', style: TextStyle(color: AdminColors.muted, fontSize: 12.5)),
        const SizedBox(height: 8),
        for (final t in templates)
          ListTile(
            leading: Icon(categoryIconNames[asMap(t['item'])['icon']]?.$1 ?? Icons.label_rounded, color: AdminColors.primary),
            title: Text('${t['title']}', style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text('${asMap(ops[asMap(t['item'])['op']])['hint'] ?? ''}'),
            onTap: () => Navigator.pop(ctx, asMap(t['item'])),
          ),
        ListTile(leading: const Icon(Icons.add_rounded), title: const Text('قسم فارغ'), onTap: () => Navigator.pop(ctx, <String, dynamic>{})),
      ]),
    );
    if (pick == null || !mounted) return;
    // فرعي مستعمل في قسم آخر لا يُؤخذ منه.
    final used = {for (final i in _items) for (final x in i['items'] as List? ?? const []) '${i['kind']}:$x'};
    await _edit(null, pick.isEmpty ? null : {...pick, 'items': [for (final x in pick['items'] as List? ?? const []) if (!used.contains('${pick['kind']}:$x')) x]});
  }

  /// النسخ السابقة لقسم رئيسي: من عدّله ومتى، والرجوع إليها.
  Future<void> _versions(Map<String, dynamic> it) async {
    if (_draft != null) return showMsg(context, 'احفظ التعديلات أو ألغها أولاً', error: true);
    final path = '$_path/${it['id']}';
    Map<String, dynamic>? d;
    if (!await runAction(context, widget.session, () async => d = await widget.session.api.get('$path/versions')) || !mounted) return;
    final ops = asMap(_data!['ops']);
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(12, 0, 12, 16), children: [
        Text('نسخ «${it['label']}»', style: Theme.of(ctx).textTheme.titleLarge),
        const Text('كل طلب يحتفظ بنسخة القسم التي أُنشئ بها. الرجوع ينشئ نسخة جديدة ولا يمحو ما بعدها.', style: TextStyle(color: AdminColors.muted, fontSize: 12.5)),
        const SizedBox(height: 8),
        for (final x in asMapList(d!['versions']))
          ListTile(
            leading: CircleAvatar(child: Text('${x['no']}')),
            title: Text('${x['label']} • ${asMap(ops[x['op']])['label'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text('${fmtDate(x['at'])}${'${x['by'] ?? ''}'.isEmpty ? '' : ' • ${x['by']}'}\n${(x['items'] as List? ?? const []).length} قسم فرعي${x['active'] == false ? ' • موقوف' : ''}'),
            trailing: x['current'] == true ? const Text('الحالية', style: TextStyle(color: AdminColors.muted)) : TextButton(onPressed: () => Navigator.pop(ctx, x), child: const Text('رجوع إليها')),
          ),
      ]),
    );
    if (v == null || !mounted || !await confirm(context, 'الرجوع إلى النسخة ${v['no']}', 'يعود «${v['label']}» بكل إعداداته كما كان، ويظهر للمستخدمين فوراً. متابعة؟') || !mounted) return;
    if (await runAction(context, widget.session, () => widget.session.api.post('$path/restore', {'versionId': v['id']}), success: 'عاد القسم إلى النسخة ${v['no']}') && mounted) {
      _saves++;
      await _load();
    }
  }

  Future<void> _edit([Map<String, dynamic>? item, Map<String, dynamic>? template]) async {
    final r = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => _pays
          ? PayMethodForm(session: widget.session, item: item, kinds: _names('kinds'), uses: _names('uses'))
          : _boards
          ? AdBoardForm(session: widget.session, item: item, names: _names, categories: _categories)
          : _mains
          ? _MainForm(ops: asMap(_data!['ops']), isNew: item == null, session: widget.session, item: item ?? template, others: [for (final i in _items) if (i['id'] != item?['id']) i], subs: _subs, styles: _names('styles'), modes: _names('modes'), video: _names('video'), layouts: _names('layouts'), names: _names, access: _access)
          : _tiles
          ? _TileForm(session: widget.session, item: item, places: _names('places'), targets: _names('targets'), screens: _names('screens'), categories: _categories)
          : _FieldForm(item: item, isNew: item == null || '${item['id']}'.startsWith('new-'), types: _names('types'), categories: _categories),
    );
    if (r == null || !mounted) return;
    if (_boards) _place = '${r['place']}';
    if (_items.any((i) => i['id'] != item?['id'] && !_tiles && !_boards && normalizeArabic('${i['label']}') == normalizeArabic('${r['label']}'))) {
      return showMsg(context, _pays ? 'توجد طريقة دفع بهذا الاسم' : _mains ? 'يوجد قسم رئيسي بهذا الاسم' : 'توجد خانة بهذا الاسم', error: true);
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
        !await confirm(context, 'حذف «${it['label']}»', _pays ? 'تختفي من التطبيق بعد الحفظ. الطلبات السابقة تحتفظ باسمها.' : _boards ? 'تختفي اللوحة وإعلاناتها من التطبيق بعد الحفظ.' : _mains ? 'أقسامه الفرعية وإعلاناتها تبقى وتظهر في أول قسم إعلانات.' : _tiles ? 'يختفي المربع من التطبيق بعد الحفظ.' : 'تختفي الخانة وقيمها من كل الإعلانات بعد الحفظ. لإخفائها مؤقتاً أوقفها بدل الحذف.', ok: 'حذف', danger: true)) {
      return;
    }
    if (mounted) _change((l) => l.removeWhere((x) => x['id'] == it['id']));
  }

  /// يلغي تخصيص هذه الدولة فتتبع «كل الدول».
  Future<void> _follow() async {
    if (!await confirm(context, 'كما في كل الدول', 'يُحذف تخصيص ${widget.session.countryName} لهذه القائمة وتتبع «كل الدول». متابعة؟') || !mounted) return;
    if (await runAction(context, widget.session, () => widget.session.api.put(_path, {'items': null}), success: 'تتبع الآن «كل الدول»') && mounted) {
      _saves++;
      await _load();
    }
  }

  String _details(Map<String, dynamic> it) {
    if (_pays) return '${_names('kinds')[it['kind']] ?? ''}\n${[for (final u in it['uses'] as List? ?? const []) _names('uses')[u] ?? '$u'].join('، ')}';
    if (_boards) {
      final to = DateTime.tryParse('${it['to'] ?? ''}');
      return [
        _names('places')[it['place']] ?? '',
        '${(it['slides'] as List? ?? const []).length} إعلان',
        _names('shapes')[it['shape']] ?? '',
        if (to != null && to.isBefore(DateTime.now())) 'انتهت مدتها',
      ].where((x) => x.isNotEmpty).join(' • ');
    }
    if (_mains) {
      final names = _subs(it['kind']);
      return '${asMap(asMap(_data!['ops'])[it['op']])['label'] ?? ''}: ${[for (final x in it['items'] as List? ?? const []) names['$x'] ?? '$x'].join('، ')}\nالزر: ${'${it['button'] ?? ''}'.isEmpty ? 'أضف إعلان' : it['button']}';
    }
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
        focus: _boards ? const {'listing': 'details', 'profile': 'profileTiles'}[_place ?? _items.firstOrNull?['place']] ?? 'app' : _mains || _items.any((i) => i['place'] == 'home') || _items.isEmpty ? 'app' : 'profileTiles',
        patch: (config) {
          final control = asMap(config['control']);
          control[widget.id] = [for (final i in _items) if (i['active'] != false) i];
          config['control'] = control;
          // الأقسام الفرعية الجديدة تظهر في المعاينة قبل حفظها.
          if (_mains && _newSubs.isNotEmpty) {
            final content = asMap(config['content']);
            content['categories'] = [...asMapList(content['categories']), for (final (i, n) in _newSubs.indexed) {...n, 'iconUrl': '', 'active': true, 'order': 900 + i}];
            config['content'] = content;
          }
        },
      );

  @override
  Widget build(BuildContext context) {
    if (_data == null) return Center(child: _error == null ? const CircularProgressIndicator() : ErrorView(_error!, onRetry: _load));
    final items = _items;
    final wide = _shown && MediaQuery.sizeOf(context).width >= 980;
    final max = (_data!['max'] as num?)?.toInt() ?? (_tiles ? 24 : 40);
    void discard() => setState(() => _draft = null);
    return UnsavedScope(
      count: _count,
      onDiscard: discard,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: Text(
            _pays
                ? 'ما يظهر للمستخدم عند الدفع في هذه الدولة. اختر الدولة من أعلى الصفحة لتخصيص طرقها، وأوقف أي طريقة لإخفائها.'
                : _boards
                ? 'لوحات بحجم وشكل ومكان تختاره، وكل لوحة تعرض صوراً أو فيديو أو كتابة تتقلب. البنر الرئيسي أعلى الصفحة من «البنرات وبيانات التواصل».'
                : _mains
                ? 'كل قسم رئيسي يجمع أقساماً فرعية تظهر تحته، وزر الوسط في الشريط السفلي يأخذ اسمه ورمزه. اسحب للترتيب. قسم سوق لم تضعه في أي رئيسي يظهر في أول قسم إعلانات.'
                : _tiles
                ? 'أضف مربعاً باسم وصورة ووجهة تختارها. مكان المجموعة في الرئيسية يُغيَّر من «ترتيب الشاشات».'
                : 'أضف خانات يعبئها البائع عند إضافة إعلان، مثل الموديل أو عدد الغرف، وتظهر في «المواصفات» داخل الإعلان.',
            style: const TextStyle(color: AdminColors.muted, fontSize: 12.5, height: 1.5),
          ),
        ),
        if (widget.session.country.isNotEmpty && _data!['modified'] == true && _draft == null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(onPressed: _busy ? null : _follow, icon: const Icon(Icons.undo_rounded, size: 18), label: const Text('كما في كل الدول')),
          ),
        if (_shown && !wide) Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: PreviewCard(preview: _preview(), open: false)),
        Expanded(
          child: Row(children: [
            Expanded(
              child: ReorderableListView.builder(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
                buildDefaultDragHandles: false,
                itemCount: items.length,
                onReorder: (a, b) => _change((l) => l.insert(b > a ? b - 1 : b, l.removeAt(a))),
                header: items.isEmpty ? Padding(padding: const EdgeInsets.symmetric(vertical: 30), child: Text(_pays ? 'لا توجد طرق دفع' : _boards ? 'لا توجد لوحات بعد' : _mains ? 'لا توجد أقسام رئيسية' : _tiles ? 'لا توجد مربعات مضافة بعد' : 'لا توجد خانات مضافة بعد', textAlign: TextAlign.center, style: const TextStyle(color: AdminColors.muted))) : null,
                footer: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: FilledButton.icon(
                    onPressed: items.length >= max ? null : () => _mains ? _addMain() : _edit(),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(_pays ? 'إضافة طريقة دفع' : _boards ? 'إضافة لوحة' : _mains ? 'إضافة قسم رئيسي' : _tiles ? 'إضافة مربع' : 'إضافة خانة'),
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
    final image = _boards ? '${asMapList(it['slides']).where((x) => x['type'] == 'image').firstOrNull?['url'] ?? ''}' : '${it['imageUrl'] ?? ''}';
    return Card(
      key: ValueKey('c-${it['id']}'),
      child: Row(children: [
        ReorderableDragStartListener(
          index: i,
          child: const Tooltip(message: 'اسحب لتغيير الترتيب', child: SizedBox(width: 44, height: 64, child: Icon(Icons.drag_indicator_rounded, color: AdminColors.muted))),
        ),
        if (image.isEmpty && _mains) Padding(padding: const EdgeInsetsDirectional.only(end: 10), child: Icon(categoryIconNames[it['icon']]?.$1 ?? Icons.label_rounded, color: AdminColors.primary, size: 30)),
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
        if (_mains && !'${it['id']}'.startsWith('new-')) IconButton(tooltip: 'النسخ السابقة', icon: const Icon(Icons.history_rounded), onPressed: () => _versions(it)),
        IconButton(tooltip: 'حذف', icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger), onPressed: () => _remove(it)),
        Switch(value: on, onChanged: (v) => _change((l) => l.firstWhere((x) => x['id'] == it['id'])['active'] = v)),
        const SizedBox(width: 6),
      ]),
    );
  }
}

/// إطار نافذة التعديل: عنوان وحقول وزر الإضافة للمسودة.
class ContentFormSheet extends StatelessWidget {
  final String title;
  final String doneLabel;
  final List<Widget> children;
  final VoidCallback onDone;
  const ContentFormSheet({super.key, this.doneLabel = 'إضافة للمسودة', required this.title, required this.children, required this.onDone});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          for (final c in children) Padding(padding: const EdgeInsets.only(top: 12), child: c),
          const SizedBox(height: 16),
          FilledButton(onPressed: onDone, child: Text(doneLabel)),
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
  Widget build(BuildContext context) => ContentFormSheet(title: widget.item == null ? 'خانة جديدة' : 'تعديل الخانة', onDone: _done, children: [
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
  Widget build(BuildContext context) => ContentFormSheet(title: widget.item == null ? 'مربع جديد' : 'تعديل المربع', onDone: _done, children: [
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

class _MainForm extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic>? item;
  final List<Map<String, dynamic>> others;

  /// طرق العمل من الخادم: الاسم والمسار ونوع المحتوى والزر.
  final Map<String, dynamic> ops;
  final bool isNew;
  final Map<String, String> Function(Object? kind) subs;
  final Map<String, String> styles, modes, video, layouts;

  /// بقية خيارات النموذج بأسمائها من الخادم: من ينشر، والخانات، وأجزاء الشاشة.
  final Map<String, String> Function(String key) names;
  final AccessNames access;
  const _MainForm({required this.names, required this.access, required this.layouts, required this.styles, required this.modes, required this.video, required this.session, required this.item, required this.others, required this.ops, required this.isNew, required this.subs});

  @override
  State<_MainForm> createState() => _MainFormState();
}

class _MainFormState extends State<_MainForm> {
  late final _label = TextEditingController(text: '${widget.item?['label'] ?? ''}');
  late final _button = TextEditingController(text: '${widget.item?['button'] ?? ''}');
  late String _op = '${widget.item?['op'] ?? 'listing'}';
  String get _kind => '${asMap(widget.ops[_op])['kind'] ?? 'market'}';
  bool get _store => _op == 'store';
  late String _icon = '${widget.item?['icon'] ?? 'label'}';
  late String _buttonIcon = '${widget.item?['buttonIcon'] ?? 'add'}';
  late String _image = '${widget.item?['imageUrl'] ?? ''}';

  late String _buttonColor = '${widget.item?['buttonColor'] ?? ''}';
  late String _buttonInk = '${widget.item?['buttonInk'] ?? ''}';
  late String _buttonStyle = '${widget.item?['buttonStyle'] ?? ''}';
  late String _layout = '${widget.item?['layout'] ?? 'list'}';
  late int _columns = (widget.item?['columns'] as num?)?.toInt() ?? 3;
  late bool _stores = widget.item?['stores'] == true;
  late final _allLabel = TextEditingController(text: '${widget.item?['allLabel'] ?? ''}');
  late int _buttonSize = (widget.item?['buttonSize'] as num?)?.toInt() ?? 0;

  /// خيارات النشر، وتُحفظ معها القيم التي لا يعرضها النموذج.
  late final Map<String, dynamic> _publish = {'mode': 'choose', 'auction': true, 'condition': true, 'minPhotos': null, 'video': '', 'who': 'all', 'description': '', 'feature': true, ...asMap(widget.item?['publish'])};
  static const _texts = {
    'title': ('عنوان نافذة النشر', 'ماذا تريد أن تنشر؟', 40),
    'formTitle': ('عنوان نموذج النشر', 'إضافة إعلان جديد', 40),
    'nameLabel': ('اسم خانة العنوان', 'عنوان الإعلان', 30),
    'priceLabel': ('اسم خانة السعر', 'السعر (ر.س)', 30),
    'descLabel': ('اسم خانة الوصف', 'الوصف', 30),
    'descHint': ('توضيح داخل خانة الوصف', 'المواصفات، سبب البيع، العيوب إن وجدت...', 80),
    'submit': ('اسم زر النشر', 'نشر الإعلان الآن', 24),
  };
  late final Map<String, TextEditingController> _publishTexts = {for (final k in _texts.keys) k: TextEditingController(text: '${_publish[k] ?? ''}')};

  /// أقسام فرعية أُنشئت هنا ولم تُحفظ بعد.
  late final List<Map<String, dynamic>> _fresh = [for (final n in asMapList(widget.item?['newItems'])) {...n}];

  /// بترتيب اختيارها، وهو ترتيب ظهورها.
  late final List<String> _items = [for (final x in widget.item?['items'] as List? ?? const []) '$x'];

  /// من يرى القسم وفروعه، ووضع شاشته، وترتيب خانات نشره.
  late Map<String, dynamic> _access = asMap(widget.item?['access']);
  late final Map<String, dynamic> _subsAccess = {...asMap(widget.item?['subs'])};
  late final Set<String> _hideParts = {for (final x in widget.item?['hideParts'] as List? ?? const []) '$x'};
  late Map<String, dynamic> _look = asMap(widget.item?['look']), _subLook = asMap(widget.item?['subLook']);
  late final Map<String, dynamic> _subLooks = {...asMap(widget.item?['subLooks'])};
  late String _sort = '${widget.item?['sort'] ?? 'newest'}';
  late String _subStyle = '${widget.item?['subStyle'] ?? ''}';
  late final List<String> _fields = () {
    final all = widget.names('fields').keys.toList();
    final saved = [for (final x in _publish['fields'] as List? ?? const []) if (all.contains('$x')) '$x'];
    return saved.isEmpty ? all : [...saved, ...all.where((x) => !saved.contains(x))];
  }();
  late bool _ownOrder = (_publish['fields'] as List? ?? const []).isNotEmpty;

  @override
  void dispose() {
    _label.dispose();
    _button.dispose();
    _allLabel.dispose();
    for (final c in _publishTexts.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// القسم الرئيسي الذي يحمل هذا الفرعي الآن.
  String? _owner(String id) {
    for (final o in widget.others) {
      if (o['kind'] == _kind && (o['items'] as List? ?? const []).contains(id)) return '${o['label']}';
    }
    return null;
  }

  void _done() {
    final label = _label.text.trim();
    if (label.length < 2) return showMsg(context, 'اكتب اسم القسم الرئيسي', error: true);
    if (_items.isEmpty) return showMsg(context, 'اختر قسماً فرعياً واحداً على الأقل', error: true);
    Navigator.pop(context, {'label': label, 'op': _op, 'kind': _kind, 'cart': _store, 'icon': _icon, 'imageUrl': _image, 'items': [..._items], 'button': _button.text.trim(), 'buttonIcon': _buttonIcon,
      'buttonColor': _buttonColor,
      'buttonInk': _buttonInk,
      'buttonStyle': _buttonStyle,
      'buttonSize': _buttonSize,
      'newItems': [for (final n in _fresh) if (_items.contains(n['id'])) n],
      'access': _access.isEmpty ? null : _access,
      'look': _look,
      'subLook': _subLook,
      'subLooks': {for (final e in _subLooks.entries) if (_items.contains(e.key)) e.key: e.value},
      'subs': {for (final e in _subsAccess.entries) if (_items.contains(e.key)) e.key: e.value},
      if (_kind == 'market') ...{'layout': _layout, 'columns': _columns, 'stores': _stores, 'allLabel': _allLabel.text.trim(), 'hideParts': [..._hideParts], 'sort': _sort, 'subStyle': _subStyle},
      if (_kind == 'market') 'publish': {..._publish, if (_store) ...{'auction': false, 'who': 'business'}, 'fields': _ownOrder ? [..._fields] : <String>[], for (final e in _publishTexts.entries) e.key: e.value.text.trim()},
    });
  }

  /// عملية واحدة لكل قسم: تغييرها يغيّر الزر وقواعد النشر معها، والخادم يرفض أي خلط.
  void _setOp(String? v) {
    if (v == null || v == _op) return;
    setState(() {
      final kind = _kind;
      _op = v;
      if (_kind != kind) _items.clear();
      _button.text = '${asMap(widget.ops[v])['button'] ?? ''}';
      _buttonIcon = '${asMap(widget.ops[v])['buttonIcon'] ?? 'add'}';
      if (_store) {
        _layout = 'grid';
        _stores = true;
      } else if (_publish['who'] == 'business') {
        _publish['who'] = 'all';
      }
    });
  }

  Future<void> _newSub() async {
    final taken = {...widget.subs('market').values, for (final n in _fresh) '${n['name']}'};
    final r = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _SubDialog(taken: taken));
    if (r == null || !mounted) return;
    setState(() {
      _fresh.add(r);
      _items.add('${r['id']}');
    });
  }

  Widget _color(String title, String value, ValueChanged<String> onPick) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text(value.isEmpty ? 'كما في الاستوديو' : value, textDirection: value.isEmpty ? null : TextDirection.ltr, textAlign: TextAlign.right),
        trailing: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(shape: BoxShape.circle, color: value.isEmpty ? null : Color(0xFF000000 | int.parse(value.substring(1), radix: 16)), border: Border.all(color: AdminColors.muted.withValues(alpha: 0.5))),
          child: value.isEmpty ? const Icon(Icons.palette_rounded, size: 18, color: AdminColors.muted) : null,
        ),
        onTap: () async {
          final c = await showAdminColorPicker(context, initial: value, title: title);
          if (c != null && mounted) setState(() => onPick(c.toUpperCase()));
        },
      );

  Widget _buttonSection() => ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        leading: const Icon(Icons.radio_button_checked_rounded),
        title: const Text('زر الوسط: الاسم والشكل', style: TextStyle(fontWeight: FontWeight.w800)),
        children: [
          TextField(controller: _button, maxLength: 16, decoration: const InputDecoration(labelText: 'اسم زر الوسط', hintText: 'مثال: طلب سيارة')),
          _icons('رمز زر الوسط', _buttonIcon, (v) => _buttonIcon = v, add: true),
          const SizedBox(height: 12),
          _dropdown('شكل الزر', {'': 'كما في الاستوديو', ...widget.styles}, _buttonStyle, (v) => setState(() => _buttonStyle = v ?? '')),
          _color('لون الزر', _buttonColor, (v) => _buttonColor = v),
          _color('لون الرمز والاسم', _buttonInk, (v) => _buttonInk = v),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('حجم خاص بهذا القسم'),
            subtitle: Text(_buttonSize == 0 ? 'كما في الاستوديو' : 'الحجم $_buttonSize'),
            value: _buttonSize > 0,
            onChanged: (v) => setState(() => _buttonSize = v ? 74 : 0),
          ),
          if (_buttonSize > 0) Slider(min: 36, max: 110, divisions: 74, label: '$_buttonSize', value: _buttonSize.clamp(36, 110).toDouble(), onChanged: (v) => setState(() => _buttonSize = v.round())),
        ],
      );

  Widget _viewSection() => ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8, top: 10),
        leading: const Icon(Icons.grid_view_rounded),
        title: const Text('طريقة عرض الإعلانات', style: TextStyle(fontWeight: FontWeight.w800)),
        children: [
          _dropdown('الشكل', widget.layouts, _layout, (v) => setState(() => _layout = v ?? 'list')),
          if (_layout == 'grid') _dropdown('عدد البطاقات في الصف', const {'2': 'بطاقتان', '3': '3 بطاقات', '4': '4 بطاقات'}, '$_columns', (v) => setState(() => _columns = int.tryParse(v ?? '') ?? 3)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('شريط المطاعم أو المتاجر'),
            subtitle: const Text('يعرض أصحاب الإعلانات ليختار المستخدم واحداً أو الكل'),
            value: _stores,
            onChanged: (v) => setState(() => _stores = v),
          ),
          if (_stores) TextField(controller: _allLabel, maxLength: 20, decoration: const InputDecoration(labelText: 'اسم زر الكل', hintText: 'مثال: كل المأكولات')),
          const Text('أحجام البطاقات وشريط السلة وألوانها من الاستوديو: بطاقات الإعلانات.', style: TextStyle(color: AdminColors.muted, fontSize: 12.5)),
        ],
      );

  Widget _publishSection() => ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8, top: 10),
        leading: const Icon(Icons.post_add_rounded),
        title: const Text('خيارات نشر الإعلان', style: TextStyle(fontWeight: FontWeight.w800)),
        children: [
          _dropdown('عند ضغط الزر يفتح', widget.modes, '${_publish['mode']}', (v) => setState(() => _publish['mode'] = v ?? 'choose')),
          const SizedBox(height: 12),
          if (_store) const Text('الأصناف تُضاف من «إدارة المتجر» في حسابات الأعمال وموظفيها فقط.', style: TextStyle(color: AdminColors.muted, fontSize: 12.5)) else _dropdown('من ينشر في هذا القسم؟', widget.names('who'), '${_publish['who']}', (v) => setState(() => _publish['who'] = v ?? 'all')),
          const SizedBox(height: 12),
          _dropdown('أقل عدد صور', {'': 'كالإعدادات العامة', for (var i = 0; i <= 10; i++) '$i': i == 0 ? 'بلا صور إجبارية' : '$i'}, '${_publish['minPhotos'] ?? ''}', (v) => setState(() => _publish['minPhotos'] = int.tryParse(v ?? ''))),
          const SizedBox(height: 12),
          _dropdown('الفيديو', {'': 'كالإعدادات العامة', ...widget.video}, '${_publish['video'] ?? ''}', (v) => setState(() => _publish['video'] = v ?? '')),
        ],
      );

  static const _always = {'title', 'category', 'price', 'geo'};
  static const _notes = {
    'custom': 'من «خانات إضافة الإعلان»',
    'media': 'العدد والفيديو من «خيارات نشر الإعلان»',
    'rental': 'لأقسام الإيجار فقط',
  };

  /// تبديل عنصر بجاره في قائمة تُرتب بالأسهم.
  void _swap(List<String> l, int a, int b) => setState(() {
        final x = l[a];
        l[a] = l[b];
        l[b] = x;
      });

  Widget _fieldsSection() {
    final names = widget.names('fields');
    Widget? control(String id) => switch (id) {
          'auction' when _store => const Text('لا يجتمع مع السلة', style: TextStyle(color: AdminColors.muted, fontSize: 12)),
          'condition' || 'auction' || 'feature' => Switch(key: ValueKey('field-$id'), value: _publish[id] != false, onChanged: (v) => setState(() => _publish[id] = v)),
          'description' => DropdownButton<String>(
              key: const ValueKey('field-description'),
              value: '${_publish['description'] ?? ''}',
              items: [for (final e in {'': 'العام', ...widget.names('descModes')}.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => _publish['description'] = v ?? ''),
            ),
          _ => null,
        };
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8, top: 10),
      leading: const Icon(Icons.list_alt_rounded),
      title: const Text('مدخلات الإعلان: الخانات وأسماؤها', style: TextStyle(fontWeight: FontWeight.w800)),
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('ترتيب خاص بهذا القسم'),
          subtitle: Text(_ownOrder ? 'رتّب الخانات بالأسهم' : 'كما في «ترتيب الشاشات»'),
          value: _ownOrder,
          onChanged: (v) => setState(() => _ownOrder = v),
        ),
        for (final (i, id) in _fields.indexed)
          OrderRow(
            title: names[id] ?? id,
            subtitle: _always.contains(id) ? 'إجبارية' : _notes[id] ?? '',
            up: _ownOrder && i > 0 ? () => _swap(_fields, i, i - 1) : null,
            down: _ownOrder && i < _fields.length - 1 ? () => _swap(_fields, i, i + 1) : null,
            trailing: control(id),
          ),
          for (final e in _texts.entries)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: TextField(controller: _publishTexts[e.key], maxLength: e.value.$3, decoration: InputDecoration(labelText: e.value.$1, hintText: e.value.$2)),
            ),
          const Text('خانات إضافية مثل «مدة التوصيل» تُضاف من «خانات إضافة الإعلان» وتُحدد للقسم الفرعي.', style: TextStyle(color: AdminColors.muted, fontSize: 12.5)),
      ],
    );
  }

  Widget _screenSection() => ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8, top: 10),
        leading: const Icon(Icons.smartphone_rounded),
        title: const Text('وضع شاشة القسم', style: TextStyle(fontWeight: FontWeight.w800)),
        children: [
          _dropdown('ترتيب الإعلانات عند فتحه', widget.names('sorts'), _sort, (v) => setState(() => _sort = v ?? 'newest')),
          const SizedBox(height: 12),
          _dropdown('شكل الأقسام الفرعية', {'': 'كما في الاستوديو', ...widget.names('subStyles')}, _subStyle, (v) => setState(() => _subStyle = v ?? '')),
          for (final e in widget.names('parts').entries)
            SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(e.value), value: !_hideParts.contains(e.key), onChanged: (v) => setState(() => v ? _hideParts.remove(e.key) : _hideParts.add(e.key))),
          const Text('ما أُخفي من «ترتيب الشاشات» يبقى مخفياً في كل الأقسام.', style: TextStyle(color: AdminColors.muted, fontSize: 12.5)),
        ],
      );

  Widget _accessTile() => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.visibility_rounded),
        title: const Text('من يرى هذا القسم؟', style: TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(accessSummary(_access, widget.access)),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () async {
          final r = await editAccess(context, session: widget.session, title: 'من يرى القسم الرئيسي؟', rule: _access, names: widget.access);
          if (r != null && mounted) setState(() => _access = r);
        },
      );

  Widget _lookTile(String title, Map<String, dynamic> look, ValueChanged<Map<String, dynamic>> onDone) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.palette_rounded),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(look.isEmpty ? 'كما في الاستوديو' : 'مظهر خاص بهذا القسم'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () async {
          final r = await editLook(context, title: title, look: look);
          if (r != null && mounted) setState(() => onDone(r));
        },
      );

  Widget _subRow(String id, int i, String name) => OrderRow(
        key: ValueKey('sub-$id'),
        title: name,
        subtitle: 'يراه: ${accessSummary(_subsAccess[id], widget.access)}',
        up: i > 0 ? () => _swap(_items, i, i - 1) : null,
        down: i < _items.length - 1 ? () => _swap(_items, i, i + 1) : null,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
            tooltip: 'مظهر $name',
            icon: Icon(Icons.palette_rounded, color: _subLooks[id] == null ? AdminColors.muted : AdminColors.gold),
            onPressed: () async {
              final r = await editLook(context, title: 'مظهر «$name»', look: _subLooks[id]);
              if (r != null && mounted) setState(() => r.isEmpty ? _subLooks.remove(id) : _subLooks[id] = r);
            },
          ),
          IconButton(
            tooltip: 'من يرى $name',
            icon: Icon(_subsAccess[id] == null ? Icons.visibility_rounded : Icons.lock_person_rounded, color: AdminColors.primary),
            onPressed: () async {
              final r = await editAccess(context, session: widget.session, title: 'من يرى «$name»؟', rule: _subsAccess[id], names: widget.access);
              if (r != null && mounted) setState(() => r.isEmpty ? _subsAccess.remove(id) : _subsAccess[id] = r);
            },
          ),
          IconButton(tooltip: 'إزالة $name', icon: const Icon(Icons.close_rounded, color: AdminColors.danger), onPressed: () => setState(() => _items.remove(id))),
        ]),
      );

  Widget _icons(String title, String value, ValueChanged<String> onPick, {bool add = false}) => _IconPicker(title: title, value: value, add: add, onPick: (v) => setState(() => onPick(v)));

  @override
  Widget build(BuildContext context) {
    final subs = {...widget.subs(_kind), if (_kind == 'market') for (final n in _fresh) '${n['id']}': '${n['name']}'};
    return ContentFormSheet(title: widget.isNew ? 'قسم رئيسي جديد' : 'تعديل القسم الرئيسي', onDone: _done, children: [
      TextField(controller: _label, maxLength: 20, decoration: const InputDecoration(labelText: 'اسم القسم الرئيسي', hintText: 'مثال: عقارات')),
      _dropdown('طريقة عمل القسم', {for (final e in widget.ops.entries) e.key: '${asMap(e.value)['label']}'}, _op, _setOp, helper: '${asMap(widget.ops[_op])['hint'] ?? ''}'),
      _accessTile(),
      _lookTile('مظهر القسم الرئيسي', _look, (r) => _look = r),
      _lookTile('مظهر شريط أقسامه الفرعية', _subLook, (r) => _subLook = r),
      const Text('الأقسام الفرعية بترتيب ظهورها', style: TextStyle(fontWeight: FontWeight.w700)),
      if (_items.isNotEmpty) Column(children: [for (final (i, id) in _items.indexed) _subRow(id, i, subs[id] ?? id)]),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final e in subs.entries)
          if (_owner(e.key) case final String owner)
            FilterChip(label: Text('${e.value} (في $owner)'), selected: false, onSelected: null)
          else if (!_items.contains(e.key))
            FilterChip(avatar: const Icon(Icons.add_rounded, size: 18), label: Text(e.value), selected: false, onSelected: (_) => setState(() => _items.add(e.key))),
      ]),
      if (_kind == 'market' && widget.session.country.isEmpty) OutlinedButton.icon(onPressed: _newSub, icon: const Icon(Icons.add_rounded), label: const Text('قسم فرعي جديد')),
      _icons('رمز القسم', _icon, (v) => _icon = v),
      Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (_image.isNotEmpty) ClipRRect(borderRadius: BorderRadius.circular(10), child: NetImage(_image, width: 48, height: 48)),
        OutlinedButton.icon(
          onPressed: () async {
            final url = await pickMedia(context, widget.session, square: true, title: 'صورة القسم');
            if (url != null && mounted) setState(() => _image = url);
          },
          icon: const Icon(Icons.photo_library_rounded),
          label: Text(_image.isEmpty ? 'صورة بدل الرمز' : 'تغيير الصورة'),
        ),
        if (_image.isNotEmpty) TextButton(onPressed: () => setState(() => _image = ''), child: const Text('إزالة')),
      ]),
      if (_kind == 'market') ...[_screenSection(), _viewSection()],
      _buttonSection(),
      if (_kind == 'market') ...[_publishSection(), _fieldsSection()],
    ]);
  }
}

/// اختيار رمز من رموز الأقسام.
class _IconPicker extends StatelessWidget {
  final String title, value;
  final bool add;
  final ValueChanged<String> onPick;
  const _IconPicker({required this.title, required this.value, required this.onPick, this.add = false});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (id, icon, name) in [if (add) ...[('add', Icons.add_rounded, 'إضافة'), ('search', Icons.search_rounded, 'بحث')], for (final e in categoryIconNames.entries) (e.key, e.value.$1, e.value.$2)])
            Tooltip(
              message: name,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onPick(id),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: value == id ? AdminColors.primary.withValues(alpha: 0.14) : null,
                    border: Border.all(color: value == id ? AdminColors.primary : AdminColors.muted.withValues(alpha: 0.3)),
                  ),
                  child: Icon(icon, color: value == id ? AdminColors.primary : AdminColors.muted),
                ),
              ),
            ),
        ]),
      ]);
}

/// قسم فرعي جديد من داخل نموذج القسم الرئيسي. يُنشأ في الخادم مع حفظ القسم.
class _SubDialog extends StatefulWidget {
  final Set<String> taken;
  const _SubDialog({required this.taken});

  @override
  State<_SubDialog> createState() => _SubDialogState();
}

class _SubDialogState extends State<_SubDialog> {
  final _name = TextEditingController();
  String _icon = 'label';
  bool _rental = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _add() {
    final name = _name.text.trim();
    final error = name.length < 2
        ? 'اكتب اسم القسم الفرعي'
        : widget.taken.any((x) => normalizeArabic(x) == normalizeArabic(name))
            ? 'يوجد قسم فرعي بهذا الاسم'
            : null;
    if (error != null) return setState(() => _error = error);
    Navigator.pop(context, {'id': 'new:${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}', 'name': name, 'icon': _icon, 'rental': _rental});
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('قسم فرعي جديد'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(controller: _name, maxLength: 40, decoration: InputDecoration(labelText: 'اسم القسم الفرعي', hintText: 'مثال: مشويات', errorText: _error)),
              _IconPicker(title: 'الرمز', value: _icon, onPick: (v) => setState(() => _icon = v)),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('إعلاناته إيجار بمدة'), value: _rental, onChanged: (v) => setState(() => _rental = v)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(onPressed: _add, child: const Text('إضافة القسم')),
        ],
      );
}
