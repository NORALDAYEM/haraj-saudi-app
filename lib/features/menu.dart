import 'dart:convert';

import '../core/api_client.dart' show friendlyError;
import '../core/ui_text.dart';
import '../main.dart';
import 'shared/uia_widgets.dart';

/// خيار إضافي للصنف: مقبلة أو حجم، بسعره فوق سعر الصنف.
typedef MenuOption = ({String id, String name, double price, bool active});

class MenuGroup {
  final String id, name;
  final int min, max;
  final List<MenuOption> options;
  const MenuGroup({required this.id, required this.name, required this.min, required this.max, required this.options});
}

/// مكونات الصنف ومجموعات إضافاته كما حفظها المتجر.
class MenuData {
  final List<String> ingredients;
  final List<MenuGroup> groups;
  const MenuData({this.ingredients = const [], this.groups = const []});

  static MenuData? fromJson(Object? raw) {
    if (raw is! Map) return null;
    List<Map> maps(Object? v) => [if (v is List) for (final x in v) if (x is Map) x];
    return MenuData(
      ingredients: [if (raw['ingredients'] case final List l) for (final x in l) '$x'],
      groups: [
        for (final g in maps(raw['groups']))
          MenuGroup(
            id: '${g['id']}',
            name: '${g['name']}',
            min: (g['min'] as num?)?.toInt() ?? 0,
            max: (g['max'] as num?)?.toInt() ?? 1,
            options: [
              for (final o in maps(g['options']))
                (id: '${o['id']}', name: '${o['name']}', price: (o['price'] as num?)?.toDouble() ?? 0, active: o['active'] != false),
            ],
          ),
      ],
    );
  }

  /// هل للمشتري ما يختاره قبل الإضافة للسلة؟
  bool get hasChoices => groups.any((g) => g.options.any((o) => o.active));
}

String _range(MenuGroup g) => switch ((g.min, g.max)) {
      (1, 1) => 'اختر واحداً',
      (0, 1) => 'اختياري',
      (0, final n) => 'اختياري، حتى $n',
      (final a, final b) when a == b => 'اختر $a',
      (final a, final b) => 'اختر من $a إلى $b',
    };

String _extra(double price) => price == 0 ? uiText('بلا زيادة')! : '+ ${formatSar(price)}';

/// المكونات والإضافات في صفحة الصنف.
class MenuCardView extends StatelessWidget {
  final MenuData menu;
  const MenuCardView(this.menu, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (menu.ingredients.isNotEmpty) ...[
        const SectionTitle('المكونات'),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final x in menu.ingredients) TagChip(x, raw: true)]),
      ],
      for (final g in menu.groups)
        if (g.options.any((o) => o.active)) ...[
          SectionTitle(g.name, raw: true),
          Text(_range(g), style: context.txSub),
          for (final o in g.options)
            if (o.active)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Expanded(child: RawText(o.name, style: context.txBody)),
                  RawText(_extra(o.price), style: context.txSub.copyWith(color: p.primary, fontWeight: FontWeight.w700)),
                ]),
              ),
        ],
    ]);
  }
}

/// نافذة اختيار الحجم والمقبلات قبل الإضافة للسلة. تعيد المختار، أو null عند الإغلاق.
Future<List<MenuOption>?> pickMenuOptions(BuildContext context, ListingItem item) =>
    showUiaSheet<List<MenuOption>>(context, builder: (_) => _MenuPicker(item));

class _MenuPicker extends StatefulWidget {
  final ListingItem item;
  const _MenuPicker(this.item);

  @override
  State<_MenuPicker> createState() => _MenuPickerState();
}

class _MenuPickerState extends State<_MenuPicker> {
  final _picked = <String>{};
  String? _error;

  List<MenuGroup> get _groups => widget.item.menu?.groups ?? const [];
  List<MenuOption> get _options => [for (final g in _groups) for (final o in g.options) if (_picked.contains(o.id)) o];

  @override
  void initState() {
    super.initState();
    // المجموعة الإلزامية بخيار واحد متاح لا تحتاج ضغطة.
    for (final g in _groups) {
      final open = [for (final o in g.options) if (o.active) o];
      if (g.min > 0 && open.length == 1) _picked.add(open.first.id);
    }
  }

  void _toggle(MenuGroup g, MenuOption o) {
    final mine = [for (final x in g.options) if (_picked.contains(x.id)) x.id];
    setState(() {
      _error = null;
      if (_picked.contains(o.id)) {
        _picked.remove(o.id);
      } else if (g.max == 1) {
        _picked
          ..removeAll(mine)
          ..add(o.id);
      } else if (mine.length >= g.max) {
        _error = 'أكثر عدد في هذه المجموعة ${g.max}';
      } else {
        _picked.add(o.id);
      }
    });
  }

  void _done() {
    final missing = _groups.where((g) => g.options.where((o) => _picked.contains(o.id)).length < g.min).firstOrNull;
    if (missing != null) return setState(() => _error = 'أكمل اختيار «${missing.name}»');
    Navigator.pop(context, _options);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final item = widget.item;
    final total = _options.fold(item.displayPrice, (s, o) => s + o.price);
    return SheetBody(children: [
      Row(children: [
        NetworkPhoto(url: item.primaryImage, width: 60, height: 60, borderRadius: BorderRadius.circular(14)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            RawText(item.title, style: context.txCard),
            if (item.menu!.ingredients.isNotEmpty) RawText(item.menu!.ingredients.join('، '), maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txSub),
          ]),
        ),
      ]),
      for (final g in _groups)
        if (g.options.any((o) => o.active)) ...[
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: RawText(g.name, style: context.txStrong)),
            TagChip(_range(g), color: g.min > 0 ? p.danger : p.muted),
          ]),
          for (final o in g.options)
            if (o.active)
              InkWell(
                onTap: () => _toggle(g, o),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(children: [
                    Icon(
                      switch ((_picked.contains(o.id), g.max == 1)) {
                        (true, true) => Icons.radio_button_checked_rounded,
                        (false, true) => Icons.radio_button_off_rounded,
                        (true, false) => Icons.check_box_rounded,
                        (false, false) => Icons.check_box_outline_blank_rounded,
                      },
                      color: _picked.contains(o.id) ? p.primary : p.muted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: RawText(o.name, style: context.txBody)),
                    RawText(_extra(o.price), style: context.txSub),
                  ]),
                ),
              ),
        ],
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: p.danger, fontWeight: FontWeight.w700))),
      const SizedBox(height: 16),
      BusyButton(onPressed: _done, busy: false, icon: Icons.add_shopping_cart_rounded, label: 'أضف إلى السلة • ${formatSar(total)}'),
    ]);
  }
}

class _OptionDraft {
  final String id;
  final TextEditingController name, price;
  bool active;
  _OptionDraft([MenuOption? o])
      : id = o?.id ?? '',
        name = TextEditingController(text: o?.name ?? ''),
        price = TextEditingController(text: o == null || o.price == 0 ? '' : _plain(o.price)),
        active = o?.active ?? true;
  static String _plain(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';
  void dispose() {
    name.dispose();
    price.dispose();
  }
}

class _GroupDraft {
  final String id;
  final TextEditingController name;
  int min, max;
  final List<_OptionDraft> options;
  _GroupDraft([MenuGroup? g])
      : id = g?.id ?? '',
        name = TextEditingController(text: g?.name ?? ''),
        min = g?.min ?? 0,
        max = g?.max ?? 0,
        options = g == null ? [_OptionDraft()] : [for (final o in g.options) _OptionDraft(o)];
  void dispose() {
    name.dispose();
    for (final o in options) {
      o.dispose();
    }
  }
}

/// محرر المكونات والمقبلات لصاحب المتجر وموظفيه.
class MenuEditor extends StatefulWidget {
  final MenuData? initial;
  final int maxGroups, maxOptions;

  /// صلاحية الأصناف (الأسماء والمكونات والتوفر) وصلاحية الأسعار.
  final bool items, prices;
  const MenuEditor({super.key, this.initial, this.maxGroups = 8, this.maxOptions = 20, this.items = true, this.prices = true});

  @override
  State<MenuEditor> createState() => MenuEditorState();
}

class MenuEditorState extends State<MenuEditor> {
  late final _ingredients = [...?widget.initial?.ingredients];
  late final _groups = [for (final g in widget.initial?.groups ?? const <MenuGroup>[]) _GroupDraft(g)];
  final _ingredient = TextEditingController();
  String _before = '';

  @override
  void initState() {
    super.initState();
    _before = jsonEncode(value);
  }

  @override
  void dispose() {
    _ingredient.dispose();
    for (final g in _groups) {
      g.dispose();
    }
    super.dispose();
  }

  double? _price(_OptionDraft o) {
    final t = normalizeDigits(o.price.text).replaceAll(',', '').trim();
    return t.isEmpty ? 0 : double.tryParse(t);
  }

  /// سبب منع الحفظ، أو null.
  String? validate() {
    _addIngredient();
    for (final g in _groups) {
      final name = g.name.text.trim();
      if (name.isEmpty) return 'اكتب اسم كل مجموعة إضافات، مثل: المقبلات';
      for (final o in g.options) {
        if (o.name.text.trim().isEmpty) return 'اكتب اسم كل خيار في «$name»';
        final v = _price(o);
        if (v == null || v < 0) return 'اكتب أسعار «$name» بأرقام صحيحة';
      }
    }
    return null;
  }

  Map<String, dynamic> get value => {
        'ingredients': [..._ingredients],
        'groups': [
          for (final g in _groups)
            {
              if (g.id.isNotEmpty) 'id': g.id,
              'name': g.name.text.trim(),
              'min': g.min.clamp(0, _most(g)),
              'max': _most(g),
              'options': [
                for (final o in g.options)
                  {if (o.id.isNotEmpty) 'id': o.id, 'name': o.name.text.trim(), 'price': _price(o) ?? 0, 'active': o.active},
              ],
            },
        ],
      };
  bool get changed => jsonEncode(value) != _before;

  // صفر: بلا حد، أي كل الخيارات.
  int _most(_GroupDraft g) => g.max <= 0 || g.max > g.options.length ? g.options.length : g.max;

  void clear() => setState(() {
        for (final g in _groups) {
          g.dispose();
        }
        _groups.clear();
        _ingredients.clear();
        _before = jsonEncode(value);
      });

  void _addIngredient() {
    final fresh = [for (final x in _ingredient.text.split(RegExp('[،,\n]'))) if (x.trim().isNotEmpty) x.trim()];
    if (fresh.isEmpty) return;
    setState(() {
      for (final x in fresh) {
        if (!_ingredients.contains(x) && _ingredients.length < 30) _ingredients.add(x);
      }
      _ingredient.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final full = widget.items && widget.prices;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionTitle('المكونات'),
      if (_ingredients.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final x in _ingredients)
              widget.items ? RemovableChip(x, onRemove: () => setState(() => _ingredients.remove(x))) : TagChip(x, raw: true),
          ]),
        ),
      if (widget.items)
        TextField(
          controller: _ingredient,
          onSubmitted: (_) => _addIngredient(),
          decoration: InputDecoration(
            labelText: 'أضف مكوّناً',
            hintText: 'مثل: دجاج، ثوم، خبز',
            suffixIcon: IconButton(tooltip: 'إضافة المكوّن', onPressed: _addIngredient, icon: const Icon(Icons.add_circle_rounded)),
          ),
        ),
      const SectionTitle('المقبلات والإضافات'),
      Text('مثل: الحجم، المقبلات، الصلصات. سعر كل خيار يُضاف إلى سعر الصنف.', style: context.txSub),
      const SizedBox(height: 8),
      for (final (i, g) in _groups.indexed) _group(context, i, g, full),
      if (full && _groups.length < widget.maxGroups)
        OutlinedButton.icon(
          onPressed: () => setState(() => _groups.add(_GroupDraft())),
          icon: const Icon(Icons.add_rounded),
          label: const Text('إضافة مجموعة'),
        ),
      if (!full && _groups.isNotEmpty)
        Text(widget.items ? 'إضافة الخيارات وأسعارها تحتاج صلاحية الأسعار.' : 'تعديل الأسماء يحتاج صلاحية الأصناف.', style: context.txSub.copyWith(color: p.muted)),
    ]);
  }

  Widget _group(BuildContext context, int i, _GroupDraft g, bool full) {
    final p = context.palette;
    return Card(
      key: ObjectKey(g),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: TextField(
                controller: g.name,
                enabled: widget.items,
                maxLength: 30,
                decoration: const InputDecoration(labelText: 'اسم المجموعة', hintText: 'المقبلات', counterText: ''),
              ),
            ),
            if (full)
              IconButton(
                tooltip: 'حذف المجموعة',
                onPressed: () => setState(() => _groups.removeAt(i)),
                icon: Icon(Icons.delete_outline_rounded, color: p.danger),
              ),
          ]),
          if (widget.items) ...[
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('اختيار إلزامي'),
              value: g.min > 0,
              onChanged: (v) => setState(() => g.min = v == true ? 1 : 0),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('خيار واحد فقط'),
              subtitle: const Text('مثل الحجم. أوقفه ليختار أكثر من واحد.'),
              value: g.max == 1,
              onChanged: (v) => setState(() => g.max = v == true ? 1 : 0),
            ),
          ],
          for (final (n, o) in g.options.indexed)
            Padding(
              key: ObjectKey(o),
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: o.name,
                    enabled: widget.items,
                    maxLength: 40,
                    decoration: const InputDecoration(labelText: 'الخيار', counterText: '', isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: o.price,
                    enabled: widget.prices,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'السعر', hintText: '0', isDense: true),
                  ),
                ),
                if (widget.items)
                  IconButton(
                    tooltip: o.active ? 'متوفر، اضغط لإيقافه' : 'غير متوفر، اضغط لإتاحته',
                    onPressed: () => setState(() => o.active = !o.active),
                    icon: Icon(o.active ? Icons.visibility_rounded : Icons.visibility_off_rounded, color: o.active ? p.success : p.muted),
                  ),
                if (full && g.options.length > 1)
                  InkResponse(
                    onTap: () => setState(() => g.options.removeAt(n)),
                    child: Tooltip(message: uiText('حذف الخيار')!, child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.close_rounded, size: 20, color: p.danger))),
                  ),
              ]),
            ),
          if (full && g.options.length < widget.maxOptions)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => setState(() => g.options.add(_OptionDraft())),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('إضافة خيار'),
              ),
            ),
        ]),
      ),
    );
  }
}

/// ينفّذ إجراءً على الخادم ويعرض خطأه إن رُفض.
Future<bool> tryServer(BuildContext context, Future<void> Function() action, {String? done}) async {
  try {
    await action();
    if (done != null && context.mounted) showAppSnack(context, done);
    return true;
  } catch (e) {
    if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
    return false;
  }
}
