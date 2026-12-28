import 'dart:convert';

import 'package:flutter/material.dart';

import '../control_kit.dart' show UnsavedScope, changesLabel;
import '../live_preview.dart';
import '../session.dart';
import '../ui.dart';
import 'color_picker.dart';
import '../nav.dart';
import '../sections.dart' show adminTree;
import 'settings.dart' show pickAndUploadAdminImage;
import 'studio_bars.dart';

/// استوديو التصميم: كل خانات مظهر تطبيق المستخدمين من مخطط السيرفر،
/// بأدوات دقيقة (ألوان، صور بدل الألوان، أرقام ونسب)، ومعاينة حية لكل خانة،
/// وإعادة ضبط لكل خانة أو للتطبيق كله.
class DesignStudioPage extends StatelessWidget {
  final AdminSession session;

  /// دولة واحدة: يُحفظ الفرق عن تصميم التطبيق لمستخدميها فقط.
  final String country;
  final String countryName;
  /// 'bars': الشريطان وأيقوناتهما. 'map' و'rides': الخرائط وشاشات التوصيل. 'studio': الباقي. null: كل الخانات معاً.
  final String? part;
  const DesignStudioPage({super.key, required this.session, this.country = '', this.countryName = '', this.part});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get(country.isEmpty ? '/api/admin/appearance/schema' : '/api/admin/countries/$country/appearance'),
      builder: (context, d, reload) => _Studio(
        session: session,
        groups: part == null ? asMapList(d['groups']) : studioPart(asMapList(d['groups']), part!),
        tools: part != null && part != 'studio',
        saved: asMap(d['appearance']),
        onReload: reload,
        country: country,
        countryName: countryName,
      ),
    );
  }
}

/// مقارنة بالمحتوى: خريطة الصور والخلفيات كائنات، والرقم 1 يساوي 1.0.
bool _same(Object? a, Object? b) => a == b || (a is! num && b is! num && jsonEncode(a) == jsonEncode(b));

dynamic _getPath(Map<String, dynamic> m, String key) {
  Object? o = m;
  for (final k in key.split('.')) {
    if (o is Map) {
      o = o[k];
    } else {
      return null;
    }
  }
  return o;
}

const _iconByName = {
  'palette': Icons.palette_rounded,
  'format_color_fill': Icons.format_color_fill_rounded,
  'wallpaper': Icons.wallpaper_rounded,
  'rounded_corner': Icons.rounded_corner_rounded,
  'space_bar': Icons.space_bar_rounded,
  'home': Icons.home_rounded,
  'account_circle': Icons.account_circle_rounded,
  'login': Icons.login_rounded,
  'view_agenda': Icons.view_agenda_rounded,
  'text_fields': Icons.text_fields_rounded,
  'crop_square': Icons.crop_square_rounded,
  'apps': Icons.apps_rounded,
  'smart_button': Icons.smart_button_rounded,
  'menu_open': Icons.menu_open_rounded,
  'map': Icons.map_rounded,
  'refresh': Icons.refresh_rounded,
  'forum': Icons.forum_rounded,
  'local_taxi': Icons.local_taxi_rounded,
  'receipt_long': Icons.receipt_long_rounded,
  'gavel': Icons.gavel_rounded,
  'notifications': Icons.notifications_rounded,
  'article': Icons.article_rounded,
  'devices': Icons.devices_rounded,
  'swipe': Icons.swipe_vertical_rounded,
};

class _Studio extends StatefulWidget {
  final AdminSession session;
  final List<Map<String, dynamic>> groups;
  final Map<String, dynamic> saved;
  final VoidCallback onReload;
  final String country;
  final String countryName;
  /// قسم متخصص: معه أشكاله الجاهزة وروابطه، و«الأساسي» يعيد خاناته وحدها.
  final bool tools;
  const _Studio({this.tools = false, required this.session, required this.groups, required this.saved, required this.onReload, this.country = '', this.countryName = ''});

  String get path => country.isEmpty ? '/api/admin/appearance' : '/api/admin/countries/$country/appearance';

  @override
  State<_Studio> createState() => _StudioState();
}

class _StudioState extends State<_Studio> {
  String _groupId = '';
  String _section = '';
  Map<String, dynamic>? get _currentGroup {
    if (widget.groups.isEmpty) return null;
    return widget.groups.firstWhere((g) => g['id'] == _groupId, orElse: () => widget.groups.first);
  }

  List<String> _sectionsOf(Map<String, dynamic> g) {
    final list = [for (final x in (g['sections'] as List? ?? const [])) '$x'];
    for (final f in asMapList(g['fields'])) {
      final sec = '${f['section'] ?? 'أخرى'}';
      if (!list.contains(sec)) list.add(sec);
    }
    return list;
  }

  /// التعديلات غير المحفوظة: مفتاح الخانة ← القيمة الجديدة.
  final Map<String, dynamic> _draft = {};
  String _search = '';
  String _focus = 'app';
  String? _focusKey;
  bool _saving = false;
  /// يتغير عند ضبط القيم من خارج المحرر (افتراضي، تراجع، حفظ) ليُعاد بناء خانات النص والأرقام.
  int _stamp = 0;

  List<Map<String, dynamic>> get _fields => [for (final g in widget.groups) ...asMapList(g['fields'])];

  dynamic valueOf(String key) => _draft.containsKey(key) ? _draft[key] : _savedOf(key);

  /// الخانة الدقيقة غير المحفوظة تعني قيمتها الأساسية.
  dynamic _savedOf(String key) => _getPath(widget.saved, key) ?? (key.startsWith('fine.') ? defaultOf(key) : null);

  dynamic defaultOf(String key) => _fields.firstWhere((f) => f['key'] == key, orElse: () => const {})['default'];

  /// ما يساوي المحفوظ ليس تعديلاً.
  void _put(String key, dynamic v) {
    final old = _savedOf(key);
    if (_same(v, old) || (key.startsWith('fine.') && v == '' && old == null)) {
      _draft.remove(key);
    } else {
      _draft[key] = v;
    }
  }

  /// القيمة الأساسية كما يقبلها السيرفر.
  dynamic _defaultFor(Map<String, dynamic> f) =>
      f['default'] ??
      switch (f['type']) {
        'surface' => null,
        'imageMap' => <String, dynamic>{},
        'bool' => false,
        'number' || 'percent' => f['min'],
        _ => '',
      };

  void _discard() => setState(() {
        _draft.clear();
        _stamp++;
      });

  void _set(Map<String, dynamic> field, dynamic v) {
    final key = field['key'].toString();
    setState(() {
      _put(key, v);
      _focus = field['preview']?.toString() ?? 'app';
      _focusKey = key;
    });
  }

  Map<String, dynamic> _body() {
    final body = <String, dynamic>{};
    for (final e in _draft.entries) {
      final parts = e.key.split('.');
      if (parts.length == 1) {
        body[e.key] = e.value;
      } else {
        final inner = (body[parts[0]] as Map<String, dynamic>?) ?? <String, dynamic>{};
        inner[parts[1]] = e.value;
        body[parts[0]] = inner;
      }
    }
    return body;
  }

  /// واجهة التطبيق الحقيقية بالمحفوظ وفوقه المسودة.
  int _saves = 0;

  Widget _preview() => LivePreview(
        session: widget.session,
        revision: _saves,
        focus: _focus,
        patch: (config) {
          final look = widget.country.isEmpty ? asMap(config['appearance']) : {...asMap(config['appearance']), ...widget.saved};
          for (final e in _body().entries) {
            final v = e.value;
            look[e.key] = v is Map && look[e.key] is Map ? {...look[e.key] as Map, ...v} : v;
          }
          config['appearance'] = look;
        },
      );

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put(widget.path, _body()),
      success: 'تم حفظ ${_draft.length} تعديل وتطبيقها على ${widget.country.isEmpty ? 'تطبيق المستخدمين' : 'مستخدمي ${widget.countryName}'}',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      _saves++;
      _discard();
      widget.onReload();
    }
  }

  /// «الافتراضي» لخانة أو قسم: يدخل المسودة ويُحفظ مع بقية التعديلات.
  void _resetFields(List<Map<String, dynamic>> fields) => setState(() {
        for (final f in fields) {
          _put(f['key'].toString(), _defaultFor(f));
        }
        _stamp++;
      });

  /// شكل جاهز يدخل المسودة ويظهر في المعاينة قبل الحفظ.
  void _applyPreset(String group, String name) {
    final byKey = {for (final f in _fields) '${f['key']}': f};
    setState(() {
      for (final e in presetValues(group, name).entries) {
        final f = byKey[e.key];
        if (f != null) _put(e.key, e.value ?? _defaultFor(f));
      }
      _focus = switch (group) { 'bars_nav' => 'bottomNav', 'map' => 'map', 'rides' => 'track', _ => 'topBar' };
      _stamp++;
    });
  }

  bool _isPreset(String group, String name) {
    final byKey = {for (final f in _fields) '${f['key']}': f};
    return presetValues(group, name).entries.every((e) {
      final f = byKey[e.key];
      if (f == null) return true;
      final v = valueOf(e.key), want = e.value ?? _defaultFor(f);
      return _same(v, want) || ((v == null || v == '') && (want == null || want == ''));
    });
  }

  Widget _barTools(String group) {
    final presets = barPresets[group];
    final order = openNodePage(context, widget.session, adminTree, 'layouts', const {'id': 'nav.tabs'});
    final parts = openNodePage(context, widget.session, adminTree, 'deliveryOrder', {'id': group == 'map' ? 'map.buttons' : 'track.sections'});
    final mains = openNodePage(context, widget.session, adminTree, 'mainSections');
    final hello = openNodePage(context, widget.session, adminTree, 'appTexts', {'q': valueOf('fine.pillHelloMode') == 'time' ? 'الخير' : 'أهلاً بك'});
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (presets != null) ...[
        const Padding(padding: EdgeInsets.only(top: 12, bottom: 6), child: Text('أشكال جاهزة', style: TextStyle(fontWeight: FontWeight.w800))),
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final name in presets.keys)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(label: Text(name), visualDensity: VisualDensity.compact, selected: _isPreset(group, name), onSelected: (_) => _applyPreset(group, name)),
              ),
          ]),
        ),
      ],
      if (group == 'bars_user' && hello != null)
        Align(alignment: AlignmentDirectional.centerStart, child: TextButton.icon(onPressed: hello, icon: const Icon(Icons.edit_note_rounded, size: 18), label: const Text('تعديل كلمات الترحيب'))),
      if (group == 'bars_icons' && order != null)
        Align(alignment: AlignmentDirectional.centerStart, child: TextButton.icon(onPressed: order, icon: const Icon(Icons.reorder_rounded, size: 18), label: const Text('ترتيب التبويبات وإخفاؤها'))),
      if ((group == 'map' || group == 'rides') && parts != null)
        Align(alignment: AlignmentDirectional.centerStart, child: TextButton.icon(onPressed: parts, icon: const Icon(Icons.reorder_rounded, size: 18), label: Text(group == 'map' ? 'ترتيب أزرار الخريطة وإخفاؤها' : 'ترتيب أجزاء الشاشات وإخفاؤها'))),
      if (group == 'bars_ball' && mains != null)
        Align(alignment: AlignmentDirectional.centerStart, child: TextButton.icon(onPressed: mains, icon: const Icon(Icons.dashboard_customize_rounded, size: 18), label: const Text('اسم الزر ورمزه ولونه لكل قسم رئيسي'))),
    ]);
  }

  Future<void> _resetAll() async {
    if (widget.tools) return _resetFields(_fields);
    final yes = await confirm(
      context,
      widget.country.isEmpty ? 'إعادة الضبط الأساسي للتطبيق؟' : 'إلغاء تصميم ${widget.countryName}؟',
      widget.country.isNotEmpty ? 'يعود مستخدموها إلى تصميم التطبيق العام، وتُحذف تعديلات هذه الدولة. لا يمكن التراجع.' : 'تعود كل الألوان والخلفيات والأحجام والخطوط إلى الوضع الأصلي للتطبيق فوراً، وتُلغى تعديلاتك غير المحفوظة. لا يمكن التراجع.',
      ok: 'إعادة الضبط',
      danger: true,
    );
    if (!yes || !mounted) return;
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.post('${widget.path}/reset', {}),
      success: 'تمت إعادة الضبط الأساسي',
    );
    if (ok && mounted) {
      _saves++;
      _discard();
      widget.onReload();
    }
  }

  List<Map<String, dynamic>> _fieldsOf(String sec) => [
        for (final f in asMapList(_currentGroup?['fields']))
          if ('${f['section'] ?? 'أخرى'}' == sec) f,
      ];

  bool _changedFromDefault(Map<String, dynamic> f) {
    final v = valueOf(f['key'].toString());
    final d = _defaultFor(f);
    if (v == null || v == '') return !(d == null || d == '');
    return !_same(v, d);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 980;
    final q = _search.trim();
    final list = ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.search_rounded), hintText: 'ابحث عن خانة'),
                onChanged: (v) => setState(() => _search = v),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: widget.tools ? 'إعادة خانات هذا القسم للأساسي' : 'إعادة ضبط التطبيق كله',
              onPressed: _resetAll,
              icon: const Icon(Icons.settings_backup_restore_rounded, color: AdminColors.danger),
            ),
          ],
        ),
        if (!wide) ...[
          const SizedBox(height: 10),
          PreviewCard(preview: _preview()),
        ],
        if (q.isNotEmpty) ...[
          // بحث: كل الخانات المطابقة من كل الأقسام.
          for (final g in widget.groups)
            for (final f in asMapList(g['fields']))
              if (f['label'].toString().contains(q) || '${f['help'] ?? ''}'.contains(q)) _fieldCard(f),
        ] else ...[
          const SizedBox(height: 12),
          // المستوى الثاني: مجموعات التصميم، والمستوى الثالث: أقسامها الفرعية.
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final g in widget.groups)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      avatar: Icon(_iconByName[g['icon']] ?? Icons.tune_rounded, size: 17, color: _currentGroup?['id'] == g['id'] ? Colors.white : AdminColors.gold),
                      label: Text('${g['title']}'),
                      selected: _currentGroup?['id'] == g['id'],
                      selectedColor: Theme.of(context).colorScheme.primary,
                      labelStyle: TextStyle(fontWeight: FontWeight.w800, color: _currentGroup?['id'] == g['id'] ? Colors.white : AdminColors.ink),
                      showCheckmark: false,
                      onSelected: (_) => setState(() {
                        _groupId = '${g['id']}';
                        _section = '';
                      }),
                    ),
                  ),
              ],
            ),
          ),
          if (_currentGroup != null) ...[
            const SizedBox(height: 6),
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final sec in ['الكل', ..._sectionsOf(_currentGroup!)])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 4),
                      child: InkWell(
                        onTap: () => setState(() => _section = sec == 'الكل' ? '' : sec),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: (_section.isEmpty ? 'الكل' : _section) == sec ? Theme.of(context).colorScheme.primary : Colors.transparent,
                                width: 2.4,
                              ),
                            ),
                          ),
                          child: Text(sec,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: (_section.isEmpty ? 'الكل' : _section) == sec ? FontWeight.w900 : FontWeight.w600,
                                color: (_section.isEmpty ? 'الكل' : _section) == sec ? Theme.of(context).colorScheme.primary : AdminColors.muted,
                              )),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (widget.tools) _barTools('${_currentGroup!['id']}'),
            for (final sec in _sectionsOf(_currentGroup!))
              if (_section.isEmpty || _section == sec) ...[
                Row(children: [
                  Expanded(child: LuxDivider(label: sec, icon: Icons.label_important_outline_rounded, padding: const EdgeInsets.only(top: 14, bottom: 6))),
                  if (_fieldsOf(sec).any(_changedFromDefault))
                    TextButton(
                      onPressed: () => _resetFields(_fieldsOf(sec)),
                      child: Text('افتراضي القسم', semanticsLabel: 'إعادة قسم $sec للقيم الأساسية'),
                    ),
                ]),
                for (final f in _fieldsOf(sec)) _fieldCard(f),
              ],
          ],
        ],
      ],
    );
    final body = wide
        ? Row(
            children: [
              Expanded(child: list),
              Container(
                width: 360,
                decoration: const BoxDecoration(border: BorderDirectional(start: BorderSide(color: AdminColors.border))),
                // أسفلها مساحة شريط الحفظ حتى لا يغطي الشريط السفلي للتطبيق.
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 92),
                child: _preview(),
              ),
            ],
          )
        : list;
    return UnsavedScope(
      count: _draft.length,
      onDiscard: _discard,
      child: Stack(
      children: [
        Positioned.fill(child: body),
        if (_draft.isNotEmpty)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Material(
              elevation: 10,
              borderRadius: BorderRadius.circular(16),
              color: AdminColors.card,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    Expanded(child: Text(changesLabel(_draft.length))),
                    TextButton(onPressed: _saving ? null : _discard, child: const Text('تراجع')),
                    FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.save_rounded),
                      label: const Text('حفظ'),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
      ),
    );
  }

  Widget _fieldCard(Map<String, dynamic> f) {
    final key = f['key'].toString();
    final dirty = _draft.containsKey(key);
    final changed = _changedFromDefault(f);
    // Material بدل لون الحاوية: مفاتيح التشغيل والقوائم داخل البطاقة تظهر لمستها بشكل صحيح.
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
      color: AdminColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: _focusKey == key ? AdminColors.gold : (dirty ? AdminColors.info : AdminColors.border)),
      ),
      child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (dirty) const Padding(padding: EdgeInsetsDirectional.only(end: 6), child: Icon(Icons.circle, size: 9, color: AdminColors.info)),
              Expanded(child: Text('${f['label']}', style: const TextStyle(fontWeight: FontWeight.w800))),
              IconButton(
                tooltip: 'معاينة مكان هذه الخانة',
                onPressed: () => setState(() {
                  _focus = f['preview']?.toString() ?? 'app';
                  _focusKey = key;
                }),
                icon: const Icon(Icons.visibility_rounded, size: 20),
              ),
              if (changed)
                IconButton(
                  tooltip: 'إعادة للقيمة الأساسية',
                    onPressed: () => _resetFields([f]),
                  icon: const Icon(Icons.restart_alt_rounded, size: 20, color: AdminColors.muted),
                ),
            ],
          ),
          if ((f['help'] ?? '').toString().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('${f['help']}', style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
            ),
          _editor(f),
        ],
      ),
      ),
      ),
    );
  }

  Widget _editor(Map<String, dynamic> f) => StudioFieldEditor(
        session: widget.session,
        field: f,
        value: valueOf(f['key'].toString()),
        stamp: _stamp,
        iconsColorful: valueOf('iconStyle') == 'color',
        onChanged: (x) => _set(f, x),
      );
}

/// محرر خانة واحدة من مخطط المظهر حسب نوعها (نص، لون، رقم/نسبة، صورة، خلفية...).
/// يُستخدم في استوديو التصميم وفي وضع التحرير المباشر داخل تطبيق المستخدمين.
class StudioFieldEditor extends StatelessWidget {
  final AdminSession session;
  final Map<String, dynamic> field;
  final dynamic value;
  final ValueChanged<dynamic> onChanged;
  /// يتغير بعد الحفظ لإعادة بناء الخانات النصية والرقمية بالقيم الجديدة.
  final int stamp;
  const StudioFieldEditor({
    super.key,
    required this.session,
    required this.field,
    required this.value,
    required this.onChanged,
    this.stamp = 0,
    this.iconsColorful = false,
  });
  /// شكل الأيقونات المختار الآن، لعرض الأصلية به.
  final bool iconsColorful;

  @override
  Widget build(BuildContext context) {
    final f = field;
    final key = f['key'].toString();
    final v = value;
    switch (f['type']) {
      case 'text':
        return TextFormField(
          key: ValueKey('t-$key-$stamp'),
          initialValue: '${v ?? ''}',
          maxLength: (f['max'] as num?)?.toInt(),
          decoration: const InputDecoration(isDense: true, counterText: ''),
          onChanged: onChanged,
        );
      case 'bool':
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: v == true,
          title: Text(v == true ? 'مفعّل' : 'متوقف'),
          onChanged: onChanged,
        );
      case 'select':
        final opts = asMap(f['options']);
        return Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final e in opts.entries)
              ChoiceChip(label: Text('${e.value}'), selected: v == e.key, onSelected: (_) => onChanged(e.key)),
          ],
        );
      case 'color':
        return _ColorRow(
          value: '${v ?? ''}',
          allowEmpty: f['allowEmpty'] == true,
          title: '${f['label']}',
          onChanged: onChanged,
        );
      case 'number':
      case 'percent':
        return _NumberRow(
          key: ValueKey('n-$key-$stamp'),
          value: (v as num?)?.toDouble() ?? (f['default'] as num?)?.toDouble() ?? (f['min'] as num).toDouble(),
          min: (f['min'] as num).toDouble(),
          max: (f['max'] as num).toDouble(),
          step: (f['step'] as num?)?.toDouble() ?? 1,
          unit: '${f['unit'] ?? ''}',
          percent: f['type'] == 'percent',
          onChanged: onChanged,
        );
      case 'image':
        return _ImageRow(session: session, url: '${v ?? ''}', onChanged: onChanged);
      case 'imageMap':
        final opts = asMap(f['options']);
        // الأيقونة الأصلية كما تظهر بالشكل المختار الآن.
        final originals = iconsColorful ? 'imagesColor' : 'images';
        final cur = Map<String, dynamic>.from(v is Map ? v : const {});
        Widget row(MapEntry<String, dynamic> e) =>Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(flex: 2, child: Text('${e.value}')),
                    Expanded(
                      flex: 3,
                      child: _ImageRow(
                        session: session,
                        original: '${asMap(f[originals])[e.key] ?? ''}',
                        url: '${cur[e.key] ?? ''}',
                        onChanged: (x) {
                          final next = Map<String, dynamic>.from(cur);
                          if (x.isEmpty) {
                            next.remove(e.key);
                          } else {
                            next[e.key] = x;
                          }
                          onChanged(next);
                        },
                      ),
                    ),
                  ],
                ),
              );
        if (opts.length <= 60) return Column(children: [for (final e in opts.entries) row(e)]);
        return _SearchableRows(entries: opts.entries.toList(), first: cur.keys.toSet(), row: row);
      case 'surface':
        return SurfaceEditor(
          session: session,
          value: v is Map ? Map<String, dynamic>.from(v) : null,
          onChanged: onChanged,
        );
      default:
        return Text('$v');
    }
  }
}

class _ColorRow extends StatelessWidget {
  final String value;
  final bool allowEmpty;
  final String title;
  final ValueChanged<String> onChanged;
  const _ColorRow({required this.value, required this.allowEmpty, required this.title, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final c = hexToColor(value);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final picked = await showAdminColorPicker(context, initial: value, allowEmpty: allowEmpty, title: title);
        if (picked != null) onChanged(picked);
      },
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: AdminColors.border)),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: c ?? Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AdminColors.border),
              ),
              child: c == null ? const Icon(Icons.auto_awesome_rounded, size: 18, color: AdminColors.muted) : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(c == null ? 'الافتراضي (حسب الهوية)' : value, textDirection: TextDirection.ltr, textAlign: TextAlign.end),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.colorize_rounded, color: AdminColors.gold),
          ],
        ),
      ),
    );
  }
}

/// رقم دقيق: شريط + كتابة القيمة مباشرة، مع الوحدة أو النسبة المئوية.
class _NumberRow extends StatefulWidget {
  final double value;
  final double min;
  final double max;
  final double step;
  final String unit;
  final bool percent;
  final ValueChanged<double> onChanged;
  const _NumberRow({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.unit,
    required this.percent,
    required this.onChanged,
  });

  @override
  State<_NumberRow> createState() => _NumberRowState();
}

class _NumberRowState extends State<_NumberRow> {
  late double _v = widget.value.clamp(widget.min, widget.max).toDouble();
  late final _ctrl = TextEditingController(text: _fmt(_v));

  String _fmt(double v) => widget.percent ? (v * 100).toStringAsFixed(0) : (widget.step >= 1 ? v.round().toString() : v.toStringAsFixed(2));

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _apply(double v, {bool fromText = false}) {
    final clamped = v.clamp(widget.min, widget.max).toDouble();
    setState(() => _v = clamped);
    if (!fromText) _ctrl.text = _fmt(clamped);
    widget.onChanged(widget.step >= 1 ? clamped.roundToDouble() : double.parse(clamped.toStringAsFixed(3)));
  }

  @override
  Widget build(BuildContext context) {
    final divisions = ((widget.max - widget.min) / widget.step).round();
    return Row(
      children: [
        Expanded(
          child: Slider(
            value: _v,
            min: widget.min,
            max: widget.max,
            divisions: divisions > 0 && divisions <= 1000 ? divisions : null,
            label: widget.percent ? '${(_v * 100).round()}%' : _fmt(_v),
            onChanged: _apply,
          ),
        ),
        SizedBox(
          width: 96,
          child: TextField(
            controller: _ctrl,
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(isDense: true, suffixText: widget.percent ? '%' : widget.unit),
            onSubmitted: (t) {
              final n = double.tryParse(t.trim());
              if (n != null) _apply(widget.percent ? n / 100 : n);
            },
            onChanged: (t) {
              final n = double.tryParse(t.trim());
              if (n == null) return;
              final real = widget.percent ? n / 100 : n;
              if (real >= widget.min && real <= widget.max) _apply(real, fromText: true);
            },
          ),
        ),
      ],
    );
  }
}

class _ImageRow extends StatelessWidget {
  final AdminSession session;
  final String url;
  final ValueChanged<String> onChanged;
  /// الصورة المدمجة التي تظهر ما لم تُستبدل (مسار على السيرفر).
  final String original;
  const _ImageRow({required this.session, required this.url, required this.onChanged, this.original = ''});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 64,
            height: 44,
            padding: EdgeInsets.all(original.isEmpty ? 0 : 5),
            // الأيقونات داكنة أو ملوّنة، فتظهر على أرضية فاتحة.
            color: original.isEmpty ? AdminColors.card : const Color(0xFFE8EDF3),
            child: url.startsWith('https://')
                ? NetImage(url, fit: original.isEmpty ? BoxFit.cover : BoxFit.contain, error: const Icon(Icons.broken_image_rounded))
                : original.isNotEmpty
                ? NetImage('${session.api.baseUrl}$original', fit: BoxFit.contain, error: const Icon(Icons.image_outlined, color: AdminColors.muted))
                : const Icon(Icons.image_outlined, color: AdminColors.muted),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () async {
              final u = await pickAndUploadAdminImage(context, session);
              if (u != null) onChanged(u);
            },
            icon: const Icon(Icons.upload_rounded, size: 18),
            label: Text(url.isEmpty && original.isEmpty ? 'اختيار' : 'تغيير', maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
        if (url.isNotEmpty)
          IconButton(
              tooltip: original.isEmpty ? 'إزالة' : 'إرجاع الأصلية',
              onPressed: () => onChanged(''),
              icon: Icon(original.isEmpty ? Icons.delete_outline_rounded : Icons.undo_rounded, color: original.isEmpty ? AdminColors.danger : null)),
      ],
    );
  }
}

/// محرر خلفية عنصر: افتراضي، لون، تدرج، أو صورة — مع الشفافية والحجم وطريقة الملء.
class SurfaceEditor extends StatelessWidget {
  final AdminSession session;
  final Map<String, dynamic>? value;
  final ValueChanged<Map<String, dynamic>?> onChanged;
  const SurfaceEditor({super.key, required this.session, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final v = value ?? const {};
    final mode = v['mode']?.toString() ?? 'default';
    void patch(Map<String, dynamic> m) => onChanged({...v, ...m});
    double n(String k, double d) => (v[k] as num?)?.toDouble() ?? d;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'default', label: Text('افتراضي'), icon: Icon(Icons.auto_awesome_rounded)),
            ButtonSegment(value: 'color', label: Text('لون'), icon: Icon(Icons.format_color_fill_rounded)),
            ButtonSegment(value: 'gradient', label: Text('تدرج'), icon: Icon(Icons.gradient_rounded)),
            ButtonSegment(value: 'image', label: Text('صورة'), icon: Icon(Icons.image_rounded)),
          ],
          selected: {mode},
          onSelectionChanged: (s) {
            final m = s.first;
            if (m == 'default') {
              onChanged(null);
            } else {
              onChanged({
                'opacity': 1,
                ...v,
                'mode': m,
                if (m != 'image' && v['color'] == null) 'color': '#065F46',
                if (m == 'gradient' && v['color2'] == null) 'color2': '#10B981',
              });
            }
          },
        ),
        if (mode == 'color' || mode == 'gradient') ...[
          const SizedBox(height: 8),
          _ColorRow(value: '${v['color'] ?? ''}', allowEmpty: false, title: 'اللون', onChanged: (x) => patch({'color': x})),
        ],
        if (mode == 'gradient') ...[
          const SizedBox(height: 6),
          _ColorRow(value: '${v['color2'] ?? ''}', allowEmpty: false, title: 'اللون الثاني', onChanged: (x) => patch({'color2': x})),
          const SizedBox(height: 6),
          const Text('اتجاه التدرج', style: TextStyle(color: AdminColors.muted, fontSize: 12)),
          _NumberRow(value: n('angle', 135), min: 0, max: 360, step: 1, unit: '°', percent: false, onChanged: (x) => patch({'angle': x})),
        ],
        if (mode == 'image') ...[
          const SizedBox(height: 8),
          _ImageRow(session: session, url: '${v['imageUrl'] ?? ''}', onChanged: (x) => patch({'imageUrl': x})),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: '${v['fit'] ?? 'cover'}',
                  decoration: const InputDecoration(isDense: true, labelText: 'طريقة الملء'),
                  items: const [
                    DropdownMenuItem(value: 'cover', child: Text('تغطية كاملة')),
                    DropdownMenuItem(value: 'contain', child: Text('احتواء بدون قص')),
                    DropdownMenuItem(value: 'fill', child: Text('تمديد')),
                    DropdownMenuItem(value: 'repeat', child: Text('تكرار (نقش)')),
                  ],
                  onChanged: (x) => patch({'fit': x}),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: '${v['align'] ?? 'center'}',
                  decoration: const InputDecoration(isDense: true, labelText: 'المحاذاة'),
                  items: const [
                    DropdownMenuItem(value: 'center', child: Text('الوسط')),
                    DropdownMenuItem(value: 'top', child: Text('الأعلى')),
                    DropdownMenuItem(value: 'bottom', child: Text('الأسفل')),
                  ],
                  onChanged: (x) => patch({'align': x}),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text('حجم الصورة (تكبير)', style: TextStyle(color: AdminColors.muted, fontSize: 12)),
          _NumberRow(value: n('scale', 1), min: 0.3, max: 3, step: 0.05, unit: '×', percent: false, onChanged: (x) => patch({'scale': x})),
          const SizedBox(height: 6),
          _ColorRow(
            value: '${v['tint'] ?? ''}',
            allowEmpty: true,
            title: 'طبقة لونية فوق الصورة (اختياري)',
            onChanged: (x) => onChanged({...v, 'tint': x.isEmpty ? null : x}..removeWhere((k, val) => val == null)),
          ),
          if (v['tint'] != null) ...[
            const Text('شفافية الطبقة اللونية', style: TextStyle(color: AdminColors.muted, fontSize: 12)),
            _NumberRow(value: n('tintOpacity', 0.3), min: 0, max: 1, step: 0.01, unit: '', percent: true, onChanged: (x) => patch({'tintOpacity': x})),
          ],
        ],
        if (mode != 'default') ...[
          const SizedBox(height: 6),
          const Text('الشفافية', style: TextStyle(color: AdminColors.muted, fontSize: 12)),
          _NumberRow(value: n('opacity', 1), min: 0, max: 1, step: 0.01, unit: '', percent: true, onChanged: (x) => patch({'opacity': x})),
        ],
      ],
    );
  }
}

/// قائمة صور طويلة: بحث بالاسم، والمعدّل أولاً، ودفعة صغيرة في كل مرة حتى لا تُحمّل كل الصور معاً.
class _SearchableRows extends StatefulWidget {
  final List<MapEntry<String, dynamic>> entries;
  final Set<String> first;
  final Widget Function(MapEntry<String, dynamic> e) row;
  const _SearchableRows({required this.entries, required this.first, required this.row});

  @override
  State<_SearchableRows> createState() => _SearchableRowsState();
}

class _SearchableRowsState extends State<_SearchableRows> {
  static const _page = 20;
  String _q = '';
  int _shown = _page;

  /// المعدّل عند الفتح فقط، حتى لا يقفز الصف من مكانه لحظة تعديله.
  late final Set<String> _first = {...widget.first};

  @override
  Widget build(BuildContext context) {
    final list = [
      for (final top in const [true, false])
        for (final e in widget.entries)
          if (_first.contains(e.key) == top && '${e.value}'.contains(_q)) e,
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        decoration: InputDecoration(isDense: true, prefixIcon: const Icon(Icons.search_rounded), hintText: 'ابحث في ${widget.entries.length} أيقونة، مثل: بحث، إغلاق'),
        onChanged: (v) => setState(() {
          _q = v.trim();
          _shown = _page;
        }),
      ),
      const SizedBox(height: 10),
      if (list.isEmpty) const Text('لا توجد أيقونة بهذا الاسم', style: TextStyle(color: AdminColors.muted)),
      for (final e in list.take(_shown)) KeyedSubtree(key: ValueKey(e.key), child: widget.row(e)),
      if (list.length > _shown)
        OutlinedButton(onPressed: () => setState(() => _shown += _page), child: Text('عرض المزيد (${list.length - _shown})')),
    ]);
  }
}
