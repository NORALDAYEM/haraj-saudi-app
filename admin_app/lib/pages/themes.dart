import 'dart:convert';

import 'package:flutter/material.dart';

import '../control_kit.dart';
import '../live_preview.dart';
import '../session.dart';
import '../ui.dart';
import 'color_picker.dart';
import 'push_settings.dart' show ColorDot;
import 'storage.dart' show pickMedia;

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
  String _group = '';
  final _find = TextEditingController();

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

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

  /// ينقل الثيم إلى مكان جاره الظاهر في القائمة المصفّاة.
  Future<void> _move(List<Map<String, dynamic>> all, Object? id, Object? neighbour) async {
    if (_moving) return;
    setState(() => _moving = true);
    final ids = [for (final t in all) '${t['id']}'];
    final to = ids.indexOf('$neighbour');
    ids.remove('$id');
    ids.insert(to, '$id');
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

  Future<void> _showGroup(String group, String label, bool on) async {
    if (!on && !await confirm(context, 'إخفاء ثيمات «$label»؟', 'لا تظهر للمستخدمين للاختيار، ومن اختار أحدها يعود إلى الافتراضي. تبقى هنا ويمكنك إظهارها.', ok: 'إخفاء')) return;
    if (!mounted) return;
    await _run(() => widget.session.api.put('/api/admin/themes/groups/$group', {'enabled': on}), on ? 'ظهرت ثيمات «$label»' : 'أُخفيت ثيمات «$label»');
  }

  @override
  Widget build(BuildContext context) => Loader(
        key: _key,
        session: widget.session,
        load: () => widget.session.api.get('/api/admin/themes'),
        builder: (context, d, reload) {
          final all = asMapList(d['themes']);
          final groups = asMap(asMap(d['options'])['groups']);
          final word = _find.text.trim();
          final themes = [
            for (final t in all)
              if ((_group.isEmpty || t['group'] == _group) && (word.isEmpty || '${t['name']} ${t['tagline']}'.contains(word))) t,
          ];
          return ListView.builder(
            padding: const EdgeInsets.all(14),
            itemCount: themes.length + 1,
            itemBuilder: (context, i) => i > 0
                ? Padding(padding: const EdgeInsets.only(bottom: 10), child: _card(d, all, themes, i - 1))
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (_can('themes.manage'))
                      FilledButton.icon(
                        onPressed: () => _edit(d, {'name': '', 'tagline': '', 'enabled': true, 'group': _group.isEmpty ? 'basic' : _group, 'light': {'primary': '#065F46'}, 'dark': {}, 'style': {}, 'season': null}),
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
                    TextField(
                      controller: _find,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded),
                        hintText: 'ابحث باسم الثيم',
                        suffixIcon: word.isEmpty ? null : IconButton(tooltip: 'مسح', icon: const Icon(Icons.close_rounded), onPressed: () => setState(_find.clear)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [
                        for (final e in {'': 'الكل', ...groups}.entries)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 6),
                            child: ChoiceChip(
                              label: Text('${e.value} (${e.key.isEmpty ? all.length : all.where((t) => t['group'] == e.key).length})'),
                              selected: _group == e.key,
                              onSelected: (_) => setState(() => _group = e.key),
                            ),
                          ),
                      ]),
                    ),
                    if (_group.isNotEmpty && _can('themes.manage'))
                      Wrap(children: [
                        TextButton(onPressed: () => _showGroup(_group, '${groups[_group]}', true), child: const Text('إظهار القسم كله')),
                        TextButton(onPressed: () => _showGroup(_group, '${groups[_group]}', false), child: const Text('إخفاء القسم كله')),
                      ]),
                    const SizedBox(height: 8),
                    if (themes.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('لا يوجد ثيم بهذا البحث.', textAlign: TextAlign.center)),
                  ]),
          );
        },
      );

  String _url(Object? u) => themeUrl(widget.session, u);

  Widget _card(Map<String, dynamic> d, List<Map<String, dynamic>> all, List<Map<String, dynamic>> themes, int i) {
    final t = themes[i];
    final yearly = t['yearly'] is Map ? asMap(t['yearly']) : null, next = t['next'] is Map ? asMap(t['next']) : null;
    final occasions = asMap(asMap(d['options'])['occasions']);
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
              SizedBox(width: 92, child: ThemeMiniPreview(colors: ThemeColors.of(t, dark: false), style: asMap(t['style']), photo: _url(asMap(t['urls'])['thumb']))),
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
                    if ('${asMap(t['scene'])['video'] ?? ''}'.isNotEmpty) const Pill('فيديو', color: AdminColors.muted),
                    if (yearly != null && yearly['on'] == true && next != null) Pill('${occasions[yearly['when']]}: ${fmtDate(next['from'])}', color: AdminColors.gold),
                    if (season != null) Pill('${fmtRiyadh(season['from'])} ← ${fmtRiyadh(season['to'])}', color: AdminColors.gold),
                  ]),
                ]),
              ),
            ]),
            const SizedBox(height: 4),
            Row(children: [
              IconButton(tooltip: 'أعلى', onPressed: i == 0 || _moving || !_can('themes.manage') ? null : () => _move(all, t['id'], themes[i - 1]['id']), icon: const Icon(Icons.arrow_upward_rounded)),
              IconButton(tooltip: 'أسفل', onPressed: i == themes.length - 1 || _moving || !_can('themes.manage') ? null : () => _move(all, t['id'], themes[i + 1]['id']), icon: const Icon(Icons.arrow_downward_rounded)),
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
                  if (_can('themes.manage')) PopupMenuItem(value: () => _edit(d, {...t, 'id': null, 'name': 'نسخة من ${t['name']}', 'season': null, 'yearly': null, 'enabled': true}), child: const Text('نسخ كثيم جديد')),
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

/// خلفيات المكتبة تصل بمسارها، وما رفعته الإدارة برابطه الكامل.
String themeUrl(AdminSession session, Object? u) {
  final v = '${u ?? ''}';
  return v.startsWith('/') ? '${session.api.baseUrl}$v' : v;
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
  final String photo;
  const ThemeMiniPreview({super.key, required this.colors, required this.style, this.photo = ''});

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
      child: Container(
        decoration: BoxDecoration(
          color: c['surface'],
          image: photo.isEmpty ? null : DecorationImage(image: NetworkImage(photo), fit: BoxFit.cover, onError: (_, __) {}),
        ),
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
  Map<String, dynamic>? _season, _scene, _yearly;
  late String _group = '${widget.theme['group'] ?? 'basic'}', _country = '${widget.theme['country'] ?? ''}';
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
    _scene = widget.theme['scene'] is Map ? Map.of(asMap(widget.theme['scene'])) : null;
    _yearly = widget.theme['yearly'] is Map ? Map.of(asMap(widget.theme['yearly'])) : null;
    _base = _encoded();
  }

  @override
  void dispose() {
    _name.dispose();
    _tagline.dispose();
    super.dispose();
  }

  void _touch() => setState(() {});

  Map<String, dynamic> get _body => {'name': _name.text.trim(), 'tagline': _tagline.text.trim(), 'light': _light, 'dark': _dark, 'style': _style, 'season': _season, 'group': _group, 'country': _country, 'scene': _scene, 'yearly': _yearly};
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
                    config['themes'] = {'items': [{..._body, 'id': 'preview', if (_scene != null) 'scene': {..._scene!, 'image': _sceneUrl('image'), 'video': _sceneUrl('video')}}], 'defaultId': 'preview'};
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
                _choice('القسم', asMap(widget.options['groups']), _group, (v) => _group = v),
                const SizedBox(height: 10),
                _choice('الدولة (لثيمات الدول)', {'': 'لكل الدول', ...asMap(widget.options['countries'])}, _country, (v) => _country = v),
              ]),
              const SizedBox(height: 10),
              SectionCard(
                title: 'الخلفية',
                subtitle: 'صورة أو فيديو خلف كل الشاشات، بحركة وتأثير',
                icon: Icons.wallpaper_rounded,
                trailing: Switch(value: _scene != null, onChanged: (v) => setState(() => _scene = v ? {'image': '', 'video': '', 'motion': 'zoom', 'effect': '', 'density': 26, 'speed': 0.7, 'color': '', 'shadeLight': 70, 'shadeDark': 65, 'card': 90, 'blur': 0} : null)),
                children: _scene == null ? const [Text('بلا خلفية: تظهر خلفية التطبيق المعتادة.', style: TextStyle(color: AdminColors.muted, fontSize: 12))] : _sceneFields(),
              ),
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
                const SizedBox(height: 10),
                _pick('الشريط العلوي', 'topSkin', asMap(widget.options['skins'])),
                const SizedBox(height: 10),
                _pick('الشريط السفلي', 'navSkin', asMap(widget.options['skins'])),
                const SizedBox(height: 10),
                _pick('الأيقونات', 'iconStyle', asMap(widget.options['icons'])),
                _radius('استدارة الأزرار', 'buttonRadius', 14),
                _radius('استدارة البطاقات', 'cardRadius', 18),
              ]),
              const SizedBox(height: 10),
              SectionCard(
                title: 'مناسبة سنوية',
                subtitle: 'يظهر وحده في موعدها من كل عام، بتقويم أم القرى للمناسبات الهجرية',
                icon: Icons.event_repeat_rounded,
                trailing: Switch(value: _yearly != null, onChanged: (v) => setState(() => _yearly = v ? {'when': 'ramadan', 'on': true, 'force': false} : null)),
                children: _yearly == null
                    ? const [Text('مثل رمضان والعيدين والحج واليوم الوطني.', style: TextStyle(color: AdminColors.muted, fontSize: 12))]
                    : [
                        _choice('المناسبة', asMap(widget.options['occasions']), '${_yearly!['when']}', (v) => _yearly!['when'] = v),
                        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('يظهر في موعده تلقائياً'), value: _yearly!['on'] != false, onChanged: (v) => setState(() => _yearly!['on'] = v)),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('للجميع'),
                          subtitle: const Text('يظهر حتى لمن اختار ثيماً آخر. وإن أوقفته يظهر لمن على الثيم الافتراضي فقط.'),
                          value: _yearly!['force'] == true,
                          onChanged: (v) => setState(() => _yearly!['force'] = v),
                        ),
                      ],
              ),
              const SizedBox(height: 10),
              SectionCard(
                title: 'موعد محدد مرة واحدة',
                subtitle: 'يظهر بين تاريخين تختارهما ثم يعود الثيم السابق، ويسبق المناسبة السنوية',
                icon: Icons.celebration_rounded,
                trailing: Switch(value: _season != null, onChanged: (v) => setState(() => _season = v ? {'from': null, 'to': null, 'force': false} : null)),
                children: [
                  if (_season == null)
                    const Text('مناسب للافتتاح والعروض والحملات.', style: TextStyle(color: AdminColors.muted, fontSize: 12))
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

  /// المحفوظ إما خلفية من المكتبة (رابطها جاهز من الخادم) أو ملف من المخزن.
  String _sceneUrl(String key) {
    final v = '${_scene?[key] ?? ''}';
    return v.startsWith('scene:') ? themeUrl(widget.session, asMap(widget.theme['urls'])[key]) : v;
  }

  Widget _file(String key, String label, IconData icon) {
    final has = '${_scene![key] ?? ''}'.isNotEmpty;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: key == 'image' && has ? SizedBox(width: 42, height: 56, child: ClipRRect(borderRadius: BorderRadius.circular(8), child: NetImage(_sceneUrl(key), width: 42, height: 56))) : SizedBox(width: 42, child: Icon(icon, color: AdminColors.primary)),
      title: Text(label),
      subtitle: Text(has ? 'اضغط للتغيير' : 'اضغط للاختيار من المخزن أو الرفع من الجوال'),
      trailing: has ? IconButton(tooltip: 'إزالة $label', icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _scene![key] = '')) : null,
      onTap: () async {
        final url = await pickMedia(context, widget.session, kind: key, title: label);
        if (url != null && mounted) setState(() => _scene![key] = url);
      },
    );
  }

  Widget _range(String key, String label, double min, double max, {String unit = '', bool whole = true}) {
    final v = ((_scene![key] as num?)?.toDouble() ?? min).clamp(min, max);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 8),
      Text('$label: ${whole ? v.round() : v.toStringAsFixed(1)}$unit', style: const TextStyle(fontWeight: FontWeight.w700)),
      Slider(value: v, min: min, max: max, divisions: whole ? (max - min).round() : ((max - min) * 10).round(), onChanged: (x) => setState(() => _scene![key] = whole ? x.round() : double.parse(x.toStringAsFixed(1)))),
    ]);
  }

  List<Widget> _sceneFields() {
    final effect = '${_scene!['effect'] ?? ''}', color = '${_scene!['color'] ?? ''}';
    final low = _scene![_darkMode ? 'shadeDark' : 'shadeLight'] as num? ?? 70;
    return [
      _file('image', 'صورة الخلفية', Icons.image_rounded),
      _file('video', 'فيديو الخلفية', Icons.movie_rounded),
      const Text('الفيديو يعمل بلا صوت ويتكرر، والصورة تظهر حتى يجهز. الأفضل طولي وقصير (أقل من 15 ثانية).', style: TextStyle(color: AdminColors.muted, fontSize: 12)),
      const SizedBox(height: 10),
      _choice('حركة الصورة', asMap(widget.options['motions']), '${_scene!['motion'] ?? 'none'}', (v) => _scene!['motion'] = v),
      const SizedBox(height: 10),
      _choice('تأثير متحرك', {'': 'بلا تأثير', ...asMap(widget.options['effects'])}, effect, (v) => _scene!['effect'] = v),
      _range('speed', 'سرعة الحركة', 0.2, 3, whole: false, unit: '×'),
      if (effect.isNotEmpty) ...[
        _range('density', 'كثافة التأثير', 5, 120),
        Row(children: [
          Expanded(child: Text(color.isEmpty ? 'لون التأثير: تلقائي' : 'لون التأثير', style: const TextStyle(fontWeight: FontWeight.w700))),
          if (color.isNotEmpty) IconButton(tooltip: 'إرجاع للتلقائي', onPressed: () => setState(() => _scene!['color'] = ''), icon: const Icon(Icons.undo_rounded)),
          ColorDot(color: color.isEmpty ? '#F5C451' : color, title: 'لون التأثير', onChanged: (v) => setState(() => _scene!['color'] = v)),
        ]),
      ],
      _range(_darkMode ? 'shadeDark' : 'shadeLight', _darkMode ? 'تغطية الصورة في الوضع الداكن' : 'تغطية الصورة في الوضع الفاتح', 0, 95, unit: '%'),
      if (low < 50) const Text('التغطية القليلة تُظهر الصورة أكثر، لكن قد تصعب قراءة النصوص فوقها.', style: TextStyle(color: AdminColors.danger, fontSize: 12)),
      _range('card', 'وضوح البطاقات', 55, 100, unit: '%'),
      _range('blur', 'تمويه الصورة', 0, 20),
    ];
  }

  Widget _choice(String label, Map<String, dynamic> items, String value, ValueChanged<String> set) => DropdownButtonFormField<String>(
        key: ValueKey('$label-$value'),
        initialValue: items.containsKey(value) ? value : null,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [for (final o in items.entries) DropdownMenuItem(value: o.key, child: Text('${o.value}', overflow: TextOverflow.ellipsis))],
        onChanged: (v) => setState(() => set(v ?? '')),
      );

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
