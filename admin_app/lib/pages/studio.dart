import 'dart:convert';

import 'package:flutter/material.dart';

import '../control_kit.dart' show UnsavedScope, changesLabel;
import '../session.dart';
import '../ui.dart';
import 'color_picker.dart';
import 'settings.dart' show pickAndUploadAdminImage;

/// استوديو التصميم: كل خانات مظهر تطبيق المستخدمين من مخطط السيرفر،
/// بأدوات دقيقة (ألوان، صور بدل الألوان، أرقام ونسب)، ومعاينة حية لكل خانة،
/// وإعادة ضبط لكل خانة أو للتطبيق كله.
class DesignStudioPage extends StatelessWidget {
  final AdminSession session;
  const DesignStudioPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/appearance/schema'),
      builder: (context, d, reload) => _Studio(
        session: session,
        groups: asMapList(d['groups']),
        saved: asMap(d['appearance']),
        onReload: reload,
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

const _presetPrimary = {
  'emerald': Color(0xFF065F46),
  'royal': Color(0xFF1E3A8A),
  'desert': Color(0xFF9A3412),
  'burgundy': Color(0xFF881337),
  'slate': Color(0xFF334155),
};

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
};

class _Studio extends StatefulWidget {
  final AdminSession session;
  final List<Map<String, dynamic>> groups;
  final Map<String, dynamic> saved;
  final VoidCallback onReload;
  const _Studio({required this.session, required this.groups, required this.saved, required this.onReload});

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
  bool _showPreview = true;

  List<Map<String, dynamic>> get _fields => [for (final g in widget.groups) ...asMapList(g['fields'])];

  dynamic valueOf(String key) => _draft.containsKey(key) ? _draft[key] : _getPath(widget.saved, key);

  dynamic defaultOf(String key) => _fields.firstWhere((f) => f['key'] == key, orElse: () => const {})['default'];

  /// ما يساوي المحفوظ ليس تعديلاً.
  void _put(String key, dynamic v) {
    if (_same(v, _getPath(widget.saved, key))) {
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

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put('/api/admin/appearance', _body()),
      success: 'تم حفظ ${_draft.length} تعديل وتطبيقها على تطبيق المستخدمين',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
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

  Future<void> _resetAll() async {
    final yes = await confirm(
      context,
      'إعادة الضبط الأساسي للتطبيق؟',
      'تعود كل الألوان والخلفيات والأحجام والخطوط إلى الوضع الأصلي للتطبيق فوراً، وتُلغى تعديلاتك غير المحفوظة. لا يمكن التراجع.',
      ok: 'إعادة الضبط',
      danger: true,
    );
    if (!yes || !mounted) return;
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.post('/api/admin/appearance/reset', {}),
      success: 'تمت إعادة الضبط الأساسي',
    );
    if (ok && mounted) {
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
              tooltip: 'إعادة ضبط التطبيق كله',
              onPressed: _resetAll,
              icon: const Icon(Icons.settings_backup_restore_rounded, color: AdminColors.danger),
            ),
          ],
        ),
        if (!wide) ...[
          const SizedBox(height: 10),
          Card(
            child: Column(
              children: [
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.phone_android_rounded, color: AdminColors.gold),
                  title: const Text('المعاينة الحية'),
                  subtitle: Text(_focusKey == null ? 'اضغط «معاينة» بجوار أي خانة' : 'تُظهر أثر آخر تعديل'),
                  trailing: Icon(_showPreview ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                  onTap: () => setState(() => _showPreview = !_showPreview),
                ),
                if (_showPreview)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SizedBox(height: 470, child: Center(child: /* معاينة مصغرة بمقياس ثابت */ MediaQuery.withNoTextScaling(child: PhonePreview(values: valueOf, focus: _focus)))),
                  ),
              ],
            ),
          ),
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
                child: Center(child: /* معاينة مصغرة بمقياس ثابت */ MediaQuery.withNoTextScaling(child: PhonePreview(values: valueOf, focus: _focus))),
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
                  _showPreview = true;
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
  });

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
        final cur = Map<String, dynamic>.from(v is Map ? v : const {});
        return Column(
          children: [
            for (final e in opts.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    SizedBox(width: 110, child: Text('${e.value}')),
                    Expanded(
                      child: _ImageRow(
                        session: session,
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
              ),
          ],
        );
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
  const _ImageRow({required this.session, required this.url, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 64,
            height: 44,
            color: AdminColors.card,
            child: url.startsWith('https://')
                ? NetImage(url, error: const Icon(Icons.broken_image_rounded))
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
            label: Text(url.isEmpty ? 'رفع صورة' : 'تغيير الصورة'),
          ),
        ),
        if (url.isNotEmpty)
          IconButton(tooltip: 'إزالة', onPressed: () => onChanged(''), icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger)),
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

/// معاينة حية لشكل تطبيق المستخدمين بالقيم الحالية، مع إبراز العنصر الذي يُعدَّل.
class PhonePreview extends StatefulWidget {
  final dynamic Function(String key) values;
  final String focus;
  const PhonePreview({super.key, required this.values, required this.focus});

  @override
  State<PhonePreview> createState() => _PhonePreviewState();
}

class _PhonePreviewState extends State<PhonePreview> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  dynamic v(String k) => widget.values(k);
  double d(String k, double def) => (v(k) as num?)?.toDouble() ?? def;
  Color? c(String k) => hexToColor('${v(k) ?? ''}');

  Widget _surface(String key, Widget fallback) {
    final s = v('surfaces.$key');
    if (s is! Map) return fallback;
    final op = (s['opacity'] as num?)?.toDouble() ?? 1;
    Widget layer;
    switch (s['mode']) {
      case 'color':
        layer = ColoredBox(color: hexToColor('${s['color']}') ?? Colors.grey);
      case 'gradient':
        layer = DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [hexToColor('${s['color']}') ?? Colors.grey, hexToColor('${s['color2']}') ?? Colors.grey]),
          ),
        );
      case 'image':
        final url = '${s['imageUrl'] ?? ''}';
        layer = url.startsWith('https://')
            ? NetImage(url,
                fit: s['fit'] == 'contain' ? BoxFit.contain : (s['fit'] == 'fill' ? BoxFit.fill : BoxFit.cover),
                error: const SizedBox())
            : const ColoredBox(color: Colors.black12);
      default:
        return fallback;
    }
    return Opacity(opacity: op.clamp(0.0, 1.0), child: layer);
  }

  /// يبرز العنصر المعدَّل بإطار ذهبي نابض.
  Widget _hl(String target, Widget child, {double radius = 12}) {
    if (widget.focus != target) return child;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, ch) => Container(
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: AdminColors.gold.withValues(alpha: 0.4 + 0.6 * _pulse.value), width: 2.5),
        ),
        child: ch,
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = c('primaryColor') ?? _presetPrimary['${v('defaultPreset')}'] ?? const Color(0xFF065F46);
    final gold = c('accentColor') ?? c('colorOverrides.gold') ?? const Color(0xFFB45309);
    final ink = c('colorOverrides.ink') ?? const Color(0xFF0F172A);
    final muted = c('colorOverrides.muted') ?? const Color(0xFF64748B);
    final surface = c('colorOverrides.surface') ?? const Color(0xFFF3F6F5);
    final card = c('colorOverrides.card') ?? Colors.white;
    final border = c('colorOverrides.border') ?? const Color(0xFFE2E8F0);
    final cardR = d('cardRadius', 18) * 0.7;
    final btnR = d('buttonRadius', 14) * 0.7;
    final font = d('fontScale', 1);
    final mode = widget.focus == 'login'
        ? 'login'
        : (widget.focus.startsWith('profile') ? 'profile' : 'home');
    Widget content;
    if (mode == 'login') {
      content = Stack(
        fit: StackFit.expand,
        children: [
          Container(color: primary),
          _hl('login', _surface('loginBackground', const SizedBox())),
          Center(
            child: _hl(
              'login',
              Container(
                margin: const EdgeInsets.all(18),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: d('loginCardOpacity', 0.2)),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c('loginCardBorderColor') ?? Colors.white54),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${v('appName') ?? 'حراج السعودية'}',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16 * font)),
                    Text('${v('tagline') ?? ''}', style: TextStyle(color: Colors.white70, fontSize: 10 * font)),
                    const SizedBox(height: 10),
                    for (final label in const ['رقم الجوال', 'كلمة المرور'])
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: EdgeInsets.symmetric(horizontal: 8, vertical: d('loginFieldHeight', 12) * 0.5),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(d('loginFieldRadius', 14) * 0.7)),
                        child: Row(children: [
                          Text(label,
                              style: TextStyle(
                                  fontSize: d('loginFieldFontSize', 15.5) * 0.7,
                                  color: c('loginFieldTextColor') ?? ink,
                                  fontWeight: v('loginFontWeight') == 'normal' ? FontWeight.w400 : FontWeight.w800)),
                        ]),
                      ),
                    Container(
                      height: d('loginButtonHeight', 46) * 0.7,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: c('loginButtonColor') ?? primary, borderRadius: BorderRadius.circular(btnR)),
                      child: const Text('دخول', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
              radius: 18,
            ),
          ),
        ],
      );
    } else if (mode == 'profile') {
      final avatar = d('profileAvatarRadius', 52) * 0.55;
      final cols = d('profileTileColumns', 3).round().clamp(1, 5).toInt();
      content = Column(
        children: [
          _hl(
            'profileHeader',
            SizedBox(
              height: d('profileCoverHeight', 240) * 0.45 + avatar,
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: d('profileCoverHeight', 240) * 0.45,
                    child: Container(color: primary.withValues(alpha: 0.6)),
                  ),
                  Positioned.fill(child: _surface('profileHeader', const SizedBox())),
                  PositionedDirectional(
                    start: 12,
                    bottom: 0,
                    child: CircleAvatar(radius: avatar, backgroundColor: gold, child: CircleAvatar(radius: avatar - 3, backgroundColor: border)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          _hl(
            'profileHeader',
            Transform.scale(
              scale: d('profileStatsScale', 0.9),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                height: 34,
                decoration: BoxDecoration(color: primary, borderRadius: BorderRadius.circular(12), border: Border.all(color: gold, width: 1.5)),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _hl(
              'profileTiles',
              GridView.count(
                padding: const EdgeInsets.all(10),
                crossAxisCount: cols,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
                childAspectRatio: d('profileTileAspect', 1.6),
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (var i = 0; i < 6; i++)
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(cardR),
                        color: Color.lerp(primary, gold, i / 6),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    } else {
      final nav = d('navBarHeight', 60) * 0.75;
      content = Column(
        children: [
          _hl(
            'topBar',
            SizedBox(
              height: 46,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _surface('topBar', ColoredBox(color: card.withValues(alpha: 0.7))),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(children: [
                      CircleAvatar(radius: 12, backgroundColor: primary, child: const Icon(Icons.storefront, size: 13, color: Colors.white)),
                      const SizedBox(width: 6),
                      Text('${v('appName') ?? ''}', style: TextStyle(fontWeight: FontWeight.w900, color: ink, fontSize: 12 * font)),
                      const Spacer(),
                      Icon(Icons.notifications_rounded, size: 16, color: gold),
                    ]),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(10),
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _hl(
                  'homeHeader',
                  ClipRRect(
                    borderRadius: BorderRadius.circular(cardR + 4),
                    child: SizedBox(
                      height: 74,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [primary, Color.lerp(primary, Colors.white, 0.25)!]))),
                          _surface('homeHeader', const SizedBox()),
                          Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${v('appName') ?? ''}', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13 * font)),
                              const Spacer(),
                              Container(height: 20, decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(10))),
                            ]),
                          ),
                        ],
                      ),
                    ),
                  ),
                  radius: cardR + 4,
                ),
                const SizedBox(height: 8),
                _hl(
                  'categories',
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      for (var i = 0; i < 4; i++)
                        CircleAvatar(radius: d('categoryIconSize', 74) * 0.22, backgroundColor: Color.lerp(primary, gold, i / 4)!.withValues(alpha: 0.85)),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                _hl(
                  'banner',
                  Container(
                    height: d('bannerHeight', 180) * 0.4,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(cardR),
                      gradient: LinearGradient(colors: [gold, primary]),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _hl(
                  'cards',
                  Row(
                    children: [
                      for (var i = 0; i < 2; i++)
                        Expanded(
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            height: 70,
                            decoration: BoxDecoration(
                              color: card.withValues(alpha: d('glassOpacity', 0.72).clamp(0.3, 1.0)),
                              borderRadius: BorderRadius.circular(cardR),
                              border: Border.all(color: border),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('عنوان إعلان', style: TextStyle(color: ink, fontSize: 10 * font, fontWeight: FontWeight.w800)),
                                Text('1,200 ر.س', style: TextStyle(color: gold, fontSize: 9 * font)),
                                Text('الرياض', style: TextStyle(color: muted, fontSize: 8 * font)),
                              ]),
                            ),
                          ),
                        ),
                    ],
                  ),
                  radius: cardR,
                ),
                const SizedBox(height: 8),
                _hl(
                  'buttons',
                  Container(
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: v('buttonStyle') == 'outlined'
                          ? Colors.transparent
                          : (v('buttonStyle') == 'soft' ? primary.withValues(alpha: 0.15) : primary),
                      borderRadius: BorderRadius.circular(btnR),
                      border: v('buttonStyle') == 'outlined' ? Border.all(color: primary, width: 1.5) : null,
                    ),
                    child: Text('زر', style: TextStyle(color: v('buttonStyle') == 'filled' || v('buttonStyle') == null ? Colors.white : primary, fontWeight: FontWeight.w800)),
                  ),
                  radius: btnR,
                ),
              ],
            ),
          ),
          _hl(
            'bottomNav',
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: SizedBox(
                height: nav,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(nav * 0.4),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _surface('bottomNav', ColoredBox(color: card)),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          for (final ic in const [Icons.home_rounded, Icons.gavel_rounded, Icons.add_circle_rounded, Icons.chat_rounded, Icons.person_rounded])
                            Icon(ic,
                                size: ic == Icons.add_circle_rounded ? d('addButtonSize', 62) * 0.45 : d('navIconSize', 22) * 0.85,
                                color: v('navColorful') == false ? muted : (ic == Icons.add_circle_rounded ? primary : gold)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            radius: nav * 0.4,
          ),
        ],
      );
    }
    return Container(
      width: 300,
      height: 450,
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(34),
        border: Border.all(color: AdminColors.border, width: 2),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 20)],
      ),
      padding: const EdgeInsets.all(8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: surface),
              if (mode == 'home') _hl('app', _surface('appBackground', const SizedBox())),
              content,
            ],
          ),
        ),
      ),
    );
  }
}
