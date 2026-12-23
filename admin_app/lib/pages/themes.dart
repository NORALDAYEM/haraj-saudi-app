import 'dart:convert';

import 'package:flutter/material.dart';

import '../control_kit.dart';
import '../live_preview.dart';
import '../session.dart';
import '../ui.dart';
import 'color_picker.dart';
import 'push_settings.dart' show ColorDot;

/// مكتبة الثيمات التي يختار منها المستخدمون: إنشاء وتعديل وترتيب وجدولة موسمية واختيار الافتراضي.
class ThemesPage extends StatefulWidget {
  final AdminSession session;
  const ThemesPage({super.key, required this.session});

  @override
  State<ThemesPage> createState() => _ThemesPageState();
}

class _ThemesPageState extends State<ThemesPage> {
  final _key = GlobalKey<LoaderState>();
  bool _moving = false;

  Future<void> _run(Future<void> Function() action, String success) async {
    final ok = await runAction(context, widget.session, action, success: success);
    if (ok) _key.currentState?.reload();
  }

  bool _can(String p) => widget.session.can(p);

  Future<void> _edit(Map<String, dynamic> d, Map<String, dynamic> theme) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => ThemeEditorPage(session: widget.session, theme: theme, options: asMap(d['options']))),
    );
    if (saved == true) _key.currentState?.reload();
  }

  Future<void> _move(List<Map<String, dynamic>> themes, int from, int by) async {
    if (_moving) return;
    setState(() => _moving = true);
    final ids = [for (final t in themes) '${t['id']}'];
    ids.insert(from + by, ids.removeAt(from));
    await _run(() => widget.session.api.put('/api/admin/themes/order', {'ids': ids}), 'حُفظ الترتيب');
    if (mounted) setState(() => _moving = false);
  }

  Future<void> _delete(Map<String, dynamic> t) async {
    if (!await confirm(context, 'حذف «${t['name']}»؟', 'من اختار هذا الثيم يعود إلى الثيم الافتراضي.', ok: 'حذف', danger: true) || !mounted) return;
    await _run(() => widget.session.api.delete('/api/admin/themes/${t['id']}'), 'تم حذف الثيم');
  }

  Future<void> _reset(Map<String, dynamic> t) async {
    if (!await confirm(context, 'إرجاع «${t['name']}» لأصله؟', 'تُلغى تعديلاتك على ألوانه واسمه وموعده.', ok: 'إرجاع') || !mounted) return;
    await _run(() => widget.session.api.post('/api/admin/themes/${t['id']}/reset'), 'عاد الثيم لأصله');
  }

  @override
  Widget build(BuildContext context) => Loader(
        key: _key,
        session: widget.session,
        load: () => widget.session.api.get('/api/admin/themes'),
        builder: (context, d, reload) {
          final themes = asMapList(d['themes']);
          return ListView(padding: const EdgeInsets.all(14), children: [
            if (_can('themes.manage')) FilledButton.icon(
              onPressed: () => _edit(d, {'name': '', 'tagline': '', 'enabled': true, 'light': {'primary': '#065F46'}, 'dark': {}, 'style': {}, 'season': null}),
              icon: const Icon(Icons.add_rounded),
              label: const Text('ثيم جديد'),
            ),
            const SizedBox(height: 8),
            Text(
              d['allowUserThemeChange'] == false
                  ? 'اختيار الثيم مقفل على المستخدمين من استوديو التصميم، فيظهر لهم الافتراضي أو الموسمي فقط.'
                  : 'هذا هو ترتيب ظهورها للمستخدمين في «حسابي ← المظهر والثيمات». ألوان استوديو التصميم تُطبّق فوق الثيم الافتراضي وحده.',
              style: const TextStyle(color: AdminColors.muted, fontSize: 12),
            ),
            const SizedBox(height: 10),
            for (final (i, t) in themes.indexed) ...[_card(d, themes, i, t), const SizedBox(height: 10)],
          ]);
        },
      );

  Widget _card(Map<String, dynamic> d, List<Map<String, dynamic>> themes, int i, Map<String, dynamic> t) {
    final isDefault = t['id'] == d['defaultId'];
    final season = t['season'] is Map ? asMap(t['season']) : null;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _can('themes.manage') ? () => _edit(d, t) : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              SizedBox(width: 92, child: ThemeMiniPreview(colors: ThemeColors.of(t, dark: false), style: asMap(t['style']))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${t['name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  if ('${t['tagline'] ?? ''}'.isNotEmpty) Text('${t['tagline']}', style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    if (isDefault) const Pill('الافتراضي'),
                    if (t['enabled'] != true) const Pill('مخفي', color: AdminColors.muted),
                    if (t['id'] == d['seasonalId']) const Pill('يظهر الآن', color: AdminColors.gold),
                    if (season != null) Pill('${fmtRiyadh(season['from'])} ← ${fmtRiyadh(season['to'])}', color: AdminColors.gold),
                  ]),
                ]),
              ),
            ]),
            const SizedBox(height: 4),
            Row(children: [
              IconButton(tooltip: 'أعلى', onPressed: i == 0 || _moving || !_can('themes.manage') ? null : () => _move(themes, i, -1), icon: const Icon(Icons.arrow_upward_rounded)),
              IconButton(tooltip: 'أسفل', onPressed: i == themes.length - 1 || _moving || !_can('themes.manage') ? null : () => _move(themes, i, 1), icon: const Icon(Icons.arrow_downward_rounded)),
              const Spacer(),
              PopupMenuButton<VoidCallback>(
                tooltip: 'خيارات',
                onSelected: (run) => run(),
                itemBuilder: (_) => [
                  if (!isDefault && _can('themes.default'))
                    PopupMenuItem(
                      value: () => _run(() => widget.session.api.post('/api/admin/themes/${t['id']}/default'), 'أصبح «${t['name']}» الثيم الافتراضي'),
                      child: const Text('جعله الافتراضي'),
                    ),
                  if (!isDefault && _can('themes.manage'))
                    PopupMenuItem(
                      value: () => _run(() => widget.session.api.put('/api/admin/themes/${t['id']}', {'enabled': t['enabled'] != true}), t['enabled'] == true ? 'أُخفي الثيم' : 'ظهر الثيم للمستخدمين'),
                      child: Text(t['enabled'] == true ? 'إخفاء' : 'إظهار'),
                    ),
                  if (_can('themes.manage')) PopupMenuItem(value: () => _edit(d, {...t, 'id': null, 'name': 'نسخة من ${t['name']}', 'season': null, 'enabled': true}), child: const Text('نسخ كثيم جديد')),
                  if (t['builtin'] == true && _can('themes.manage'))
                    PopupMenuItem(value: () => _reset(t), child: const Text('إرجاع لأصله'))
                  else if (t['builtin'] != true && !isDefault && _can('themes.delete'))
                    PopupMenuItem(value: () => _delete(t), child: const Text('حذف', style: TextStyle(color: AdminColors.danger))),
                ],
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// ألوان الثيم بعد اشتقاق الفارغ منها، بالقواعد نفسها في تطبيق المستخدمين (`ThemePreset.fromJson` و`HarajPalette.from`).
class ThemeColors {
  final Map<String, Color> _c;
  const ThemeColors(this._c);
  Color operator [](String k) => _c[k]!;

  factory ThemeColors.of(Map<String, dynamic> theme, {required bool dark}) {
    Map<String, Color> read(Object? raw) => {
          for (final e in asMap(raw).entries)
            if (hexToColor('${e.value}') != null) e.key: hexToColor('${e.value}')!,
        };
    final light = read(theme['light']);
    final primary = light['primary'] ?? const Color(0xFF065F46);
    Color shift(double by) {
      final h = HSLColor.fromColor(primary);
      return h.withLightness((h.lightness + by).clamp(0.0, 1.0)).toColor();
    }

    final primaryLight = light['primaryLight'] ?? shift(0.14);
    final accent = light['accent'] ?? shift(0.22);
    final primaryDark = light['primaryDark'] ?? shift(-0.08);
    return ThemeColors(dark
        ? {
            'primary': primaryLight, 'primaryLight': accent, 'primaryDark': primaryDark, 'accent': accent, 'gold': const Color(0xFFF59E0B),
            'surface': const Color(0xFF0B1120), 'card': const Color(0xFF151C2C), 'inputFill': const Color(0xFF1B2437),
            'ink': const Color(0xFFE5E9F0), 'muted': const Color(0xFF94A3B8), 'border': const Color(0xFF273349), ...read(theme['dark']), //
          }
        : {
            'primary': primary, 'primaryLight': primaryLight, 'primaryDark': primaryDark, 'accent': accent, 'gold': const Color(0xFFB45309),
            'surface': const Color(0xFFF3F6F5), 'card': Colors.white, 'inputFill': Colors.white,
            'ink': const Color(0xFF0F172A), 'muted': const Color(0xFF64748B), 'border': const Color(0xFFE2E8F0), ...light, //
          });
  }
}

/// نسبة التباين بين لونين (WCAG): 4.5 فأكثر تعني نصاً مريحاً للقراءة.
double contrastOf(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

/// رسم مصغّر لشاشة بألوان الثيم (للعرض فقط).
class ThemeMiniPreview extends StatelessWidget {
  final ThemeColors colors;
  final Map<String, dynamic> style;
  const ThemeMiniPreview({super.key, required this.colors, required this.style});

  @override
  Widget build(BuildContext context) {
    final c = colors;
    const k = 0.45;
    double radius(String key, double def) => ((style[key] as num?)?.toDouble() ?? def) * 0.4;
    final button = '${style['buttonStyle'] ?? 'filled'}';
    Widget line(Color color, double width) =>
        Container(width: width, height: 5, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)));
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: ColoredBox(
        color: c['surface'],
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: EdgeInsets.all(12 * k),
            decoration: BoxDecoration(gradient: LinearGradient(colors: [c['primaryDark'], c['primary'], c['primaryLight']])),
            child: Row(children: [
              CircleAvatar(radius: 11 * k, backgroundColor: c['accent']),
              SizedBox(width: 8 * k),
              line(Colors.white, 26),
              const Spacer(),
              CircleAvatar(radius: 8 * k, backgroundColor: c['gold']),
            ]),
          ),
          Container(
            margin: EdgeInsets.all(14 * k),
            padding: EdgeInsets.all(14 * k),
            decoration: BoxDecoration(color: c['card'], border: Border.all(color: c['border']), borderRadius: BorderRadius.circular(radius('cardRadius', 18))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              line(c['ink'], 42),
              SizedBox(height: 6 * k),
              line(c['muted'], 28),
              SizedBox(height: 12 * k),
              Container(
                width: double.infinity,
                alignment: Alignment.center,
                padding: EdgeInsets.symmetric(vertical: 5),
                decoration: BoxDecoration(
                  color: switch (button) { 'soft' => c['primary'].withValues(alpha: 0.14), 'outlined' => Colors.transparent, _ => c['primary'] },
                  border: button == 'outlined' ? Border.all(color: c['primary']) : null,
                  borderRadius: BorderRadius.circular(radius('buttonRadius', 14)),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// محرر ثيم واحد: ألوان الوضعين والشكل والموعد الموسمي بمعاينة فورية قبل الحفظ.
class ThemeEditorPage extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> theme;
  final Map<String, dynamic> options;
  const ThemeEditorPage({super.key, required this.session, required this.theme, required this.options});

  @override
  State<ThemeEditorPage> createState() => _ThemeEditorPageState();
}

class _ThemeEditorPageState extends State<ThemeEditorPage> {
  late final _name = TextEditingController(text: '${widget.theme['name'] ?? ''}')..addListener(_touch);
  late final _tagline = TextEditingController(text: '${widget.theme['tagline'] ?? ''}')..addListener(_touch);
  late Map<String, dynamic> _light, _dark, _style;
  Map<String, dynamic>? _season;
  bool _darkMode = false;
  bool _busy = false;
  bool _saved = false;
  late Map<String, String> _base;

  bool get _isNew => widget.theme['id'] == null;

  @override
  void initState() {
    super.initState();
    _light = Map.of(asMap(widget.theme['light']));
    _dark = Map.of(asMap(widget.theme['dark']));
    _style = Map.of(asMap(widget.theme['style']));
    _season = widget.theme['season'] is Map ? Map.of(asMap(widget.theme['season'])) : null;
    _base = _encoded();
  }

  @override
  void dispose() {
    _name.dispose();
    _tagline.dispose();
    super.dispose();
  }

  void _touch() => setState(() {});

  Map<String, dynamic> get _body => {'name': _name.text.trim(), 'tagline': _tagline.text.trim(), 'light': _light, 'dark': _dark, 'style': _style, 'season': _season};
  Map<String, String> _encoded() => {for (final e in _body.entries) e.key: jsonEncode(e.value)};
  int get _count => _saved ? 0 : _encoded().entries.where((e) => _base[e.key] != e.value).length;

  Future<void> _save() async {
    if (_name.text.trim().length < 2) {
      showMsg(context, 'اكتب اسم الثيم', error: true);
      return;
    }
    if (_season != null && (_season!['from'] == null || _season!['to'] == null)) {
      showMsg(context, 'حدد بداية الموعد ونهايته', error: true);
      return;
    }
    setState(() => _busy = true);
    final api = widget.session.api;
    final ok = await runAction(
      context,
      widget.session,
      () => _isNew ? api.post('/api/admin/themes', _body) : api.put('/api/admin/themes/${widget.theme['id']}', _body),
      success: 'حُفظ الثيم. يصل للمستخدمين خلال دقائق',
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _saved = ok;
    });
    if (ok) Navigator.pop(context, true);
  }

  /// بقية الألوان تُحسب من اللون الأساسي: تُمسح القيم المكتوبة فيعود الاشتقاق التلقائي.
  void _derive() => setState(() {
        _light = {'primary': _light['primary']};
        _dark = {};
      });

  @override
  Widget build(BuildContext context) {
    final names = asMap(widget.options['colors']);
    final edited = _darkMode ? _dark : _light;
    final colors = ThemeColors.of({'light': _light, 'dark': _dark}, dark: _darkMode);
    final warnings = [
      for (final (a, b, label, min) in [
        ('ink', 'card', 'النصوص على البطاقات', 4.5),
        ('ink', 'surface', 'النصوص على الخلفية', 4.5),
        ('muted', 'card', 'النصوص الثانوية على البطاقات', 3.0),
        ('primary', 'card', 'اللون الأساسي على البطاقات', 3.0),
      ])
        if (contrastOf(colors[a], colors[b]) < min) label,
      if ('${_style['buttonStyle'] ?? ''}'.isEmpty || _style['buttonStyle'] == 'filled')
        if (contrastOf(Colors.white, colors['primary']) < 3) 'نص الأزرار الأبيض على اللون الأساسي',
    ];
    return Scaffold(
      appBar: AppBar(title: Text(_isNew ? 'ثيم جديد' : 'تعديل «${widget.theme['name']}»')),
      body: UnsavedScope(
        count: _busy ? 0 : _count,
        onDiscard: () {},
        child: Column(children: [
          Expanded(
            child: ListView(padding: const EdgeInsets.all(14), children: [
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, icon: Icon(Icons.light_mode_rounded), label: Text('الوضع الفاتح')),
                  ButtonSegment(value: true, icon: Icon(Icons.dark_mode_rounded), label: Text('الوضع الداكن')),
                ],
                selected: {_darkMode},
                onSelectionChanged: (v) => setState(() => _darkMode = v.first),
              ),
              const SizedBox(height: 10),
              PreviewCard(
                preview: LivePreview(
                  session: widget.session,
                  focus: 'app',
                  patch: (config) {
                    config['themes'] = {'items': [{..._body, 'id': 'preview'}], 'defaultId': 'preview'};
                    config['appearance'] = {
                      ...asMap(config['appearance']),
                      'defaultPreset': 'preview',
                      'defaultMode': _darkMode ? 'dark' : 'light',
                      // الثيم الافتراضي تتقدم عليه ألوان الاستوديو؛ هنا نعرض ألوان هذا الثيم نفسه.
                      'primaryColor': '',
                      'accentColor': '',
                      'colorOverrides': <String, dynamic>{},
                    };
                  },
                ),
              ),
              if (warnings.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('قد تصعب القراءة: ${warnings.join('، ')}. اختر لوناً أغمق أو أفتح.', style: const TextStyle(color: AdminColors.danger)),
              ],
              const SizedBox(height: 10),
              SectionCard(title: 'الاسم', icon: Icons.badge_rounded, children: [
                TextField(controller: _name, maxLength: 30, decoration: const InputDecoration(labelText: 'اسم الثيم كما يراه المستخدم')),
                TextField(controller: _tagline, maxLength: 50, decoration: const InputDecoration(labelText: 'وصف قصير (اختياري)')),
              ]),
              const SizedBox(height: 10),
              SectionCard(
                title: _darkMode ? 'ألوان الوضع الداكن' : 'ألوان الوضع الفاتح',
                subtitle: 'الفارغ يُحسب تلقائياً من اللون الأساسي',
                icon: Icons.palette_rounded,
                children: [
                  for (final n in names.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${n.value}', style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text(edited[n.key] == null ? 'تلقائي' : ltr(edited[n.key]), style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
                          ]),
                        ),
                        if (edited[n.key] != null && (_darkMode || n.key != 'primary'))
                          IconButton(tooltip: 'إرجاع للتلقائي', onPressed: () => setState(() => edited.remove(n.key)), icon: const Icon(Icons.undo_rounded)),
                        ColorDot(
                          color: '${edited[n.key] ?? colorToHex(colors[n.key])}',
                          title: '${n.value}',
                          onChanged: (v) => setState(() => edited[n.key] = v),
                        ),
                      ]),
                    ),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(onPressed: _derive, icon: const Icon(Icons.auto_fix_high_rounded), label: const Text('توليد كل الألوان من اللون الأساسي')),
                ],
              ),
              const SizedBox(height: 10),
              SectionCard(title: 'الشكل', subtitle: 'يخص هذا الثيم، والفارغ يتبع استوديو التصميم', icon: Icons.rounded_corner_rounded, children: [
                _pick('شكل الأزرار', 'buttonStyle', asMap(widget.options['buttons'])),
                const SizedBox(height: 10),
                _pick('الخط', 'fontFamily', asMap(widget.options['fonts'])),
                _radius('استدارة الأزرار', 'buttonRadius', 14),
                _radius('استدارة البطاقات', 'cardRadius', 18),
              ]),
              const SizedBox(height: 10),
              SectionCard(
                title: 'ثيم موسمي',
                subtitle: 'يظهر تلقائياً في موعده ثم يعود الثيم السابق',
                icon: Icons.celebration_rounded,
                trailing: Switch(value: _season != null, onChanged: (v) => setState(() => _season = v ? {'from': null, 'to': null, 'force': false} : null)),
                children: [
                  if (_season == null)
                    const Text('مناسب لليوم الوطني ويوم التأسيس ورمضان.', style: TextStyle(color: AdminColors.muted, fontSize: 12))
                  else ...[
                    _when('البداية', 'from'),
                    _when('النهاية', 'to'),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('للجميع'),
                      subtitle: const Text('يظهر حتى لمن اختار ثيماً آخر. وإن أوقفته يظهر لمن على الثيم الافتراضي فقط.'),
                      value: _season!['force'] == true,
                      onChanged: (v) => setState(() => _season!['force'] = v),
                    ),
                  ],
                ],
              ),
            ]),
          ),
          SaveBar(count: _count, busy: _busy, onDiscard: () => Navigator.maybePop(context), onSave: _save),
        ]),
      ),
    );
  }

  Widget _pick(String label, String key, Map<String, dynamic> options) => DropdownButtonFormField<String>(
        initialValue: '${_style[key] ?? ''}',
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [for (final o in options.entries) DropdownMenuItem(value: o.key, child: Text('${o.value}'))],
        onChanged: (v) => setState(() => (v ?? '').isEmpty ? _style.remove(key) : _style[key] = v),
      );

  Widget _radius(String label, String key, double def) {
    final v = (_style[key] as num?)?.toDouble();
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 10),
          Text('$label: ${v == null ? 'من الاستوديو' : v.round()}', style: const TextStyle(fontWeight: FontWeight.w700)),
          Slider(value: v ?? def, max: 60, divisions: 60, onChanged: (x) => setState(() => _style[key] = x.round())),
        ]),
      ),
      if (v != null) IconButton(tooltip: 'إرجاع للاستوديو', onPressed: () => setState(() => _style.remove(key)), icon: const Icon(Icons.undo_rounded)),
    ]);
  }

  Widget _when(String label, String key) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.event_rounded),
        title: Text(label),
        subtitle: Text(_season![key] == null ? 'اضغط لاختيار اليوم والوقت' : '${fmtRiyadh(_season![key])} بتوقيت الرياض'),
        onTap: () async {
          final t = await pickRiyadhTime(context, initial: DateTime.tryParse('${_season![key] ?? ''}'));
          if (t != null && mounted) setState(() => _season![key] = t.toIso8601String());
        },
      );
}
