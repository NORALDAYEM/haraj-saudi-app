import 'package:flutter/material.dart';

import '../ui.dart';

/// ألوان بأسماء عربية شائعة.
const List<(String, int)> kArabicColors = [
  ('أحمر', 0xFFDC2626),
  ('قرمزي', 0xFFB91C1C),
  ('عنابي', 0xFF7F1D1D),
  ('خمري', 0xFF881337),
  ('وردي', 0xFFEC4899),
  ('وردي فاتح', 0xFFF9A8D4),
  ('زهري فوشي', 0xFFD946EF),
  ('برتقالي', 0xFFF97316),
  ('مشمشي', 0xFFFDBA74),
  ('مرجاني', 0xFFFB7185),
  ('ذهبي', 0xFFD4A017),
  ('ذهبي فاتح', 0xFFFFE08A),
  ('عسلي', 0xFFB45309),
  ('أصفر', 0xFFFACC15),
  ('ليموني', 0xFFD9F99D),
  ('زيتوني', 0xFF556B2F),
  ('أخضر', 0xFF16A34A),
  ('أخضر غامق', 0xFF14532D),
  ('زمردي', 0xFF059669),
  ('نعناعي', 0xFF6EE7B7),
  ('فيروزي', 0xFF14B8A6),
  ('تركوازي', 0xFF06B6D4),
  ('سماوي', 0xFF38BDF8),
  ('أزرق', 0xFF2563EB),
  ('أزرق ملكي', 0xFF1E3A8A),
  ('كحلي', 0xFF172554),
  ('نيلي', 0xFF4F46E5),
  ('لافندر', 0xFFA78BFA),
  ('بنفسجي', 0xFF7C3AED),
  ('أرجواني', 0xFF6D28D9),
  ('بني', 0xFF78350F),
  ('شوكولاتة', 0xFF451A03),
  ('كراميل', 0xFFC2410C),
  ('بيج', 0xFFF5F5DC),
  ('رملي', 0xFFE7D3A8),
  ('عاجي', 0xFFFFFFF0),
  ('كريمي', 0xFFFFF8E7),
  ('فضي', 0xFFC0C0C0),
  ('رمادي فاتح', 0xFFE2E8F0),
  ('رمادي', 0xFF64748B),
  ('رمادي داكن', 0xFF334155),
  ('فحمي', 0xFF1E293B),
  ('أسود', 0xFF000000),
  ('أبيض', 0xFFFFFFFF),
  ('لؤلؤي', 0xFFF8FAFC),
  ('نحاسي', 0xFFB87333),
  ('برونزي', 0xFFCD7F32),
  ('بلاتيني', 0xFFE5E4E2),
];

/// كل ألوان الويب المسماة (140 لوناً).
const List<(String, int)> kNamedColors = [
  ('aliceblue', 0xFFF0F8FF),
  ('antiquewhite', 0xFFFAEBD7),
  ('aqua', 0xFF00FFFF),
  ('aquamarine', 0xFF7FFFD4),
  ('azure', 0xFFF0FFFF),
  ('beige', 0xFFF5F5DC),
  ('bisque', 0xFFFFE4C4),
  ('black', 0xFF000000),
  ('blanchedalmond', 0xFFFFEBCD),
  ('blue', 0xFF0000FF),
  ('blueviolet', 0xFF8A2BE2),
  ('brown', 0xFFA52A2A),
  ('burlywood', 0xFFDEB887),
  ('cadetblue', 0xFF5F9EA0),
  ('chartreuse', 0xFF7FFF00),
  ('chocolate', 0xFFD2691E),
  ('coral', 0xFFFF7F50),
  ('cornflowerblue', 0xFF6495ED),
  ('cornsilk', 0xFFFFF8DC),
  ('crimson', 0xFFDC143C),
  ('cyan', 0xFF00FFFF),
  ('darkblue', 0xFF00008B),
  ('darkcyan', 0xFF008B8B),
  ('darkgoldenrod', 0xFFB8860B),
  ('darkgray', 0xFFA9A9A9),
  ('darkgreen', 0xFF006400),
  ('darkkhaki', 0xFFBDB76B),
  ('darkmagenta', 0xFF8B008B),
  ('darkolivegreen', 0xFF556B2F),
  ('darkorange', 0xFFFF8C00),
  ('darkorchid', 0xFF9932CC),
  ('darkred', 0xFF8B0000),
  ('darksalmon', 0xFFE9967A),
  ('darkseagreen', 0xFF8FBC8F),
  ('darkslateblue', 0xFF483D8B),
  ('darkslategray', 0xFF2F4F4F),
  ('darkturquoise', 0xFF00CED1),
  ('darkviolet', 0xFF9400D3),
  ('deeppink', 0xFFFF1493),
  ('deepskyblue', 0xFF00BFFF),
  ('dimgray', 0xFF696969),
  ('dodgerblue', 0xFF1E90FF),
  ('firebrick', 0xFFB22222),
  ('floralwhite', 0xFFFFFAF0),
  ('forestgreen', 0xFF228B22),
  ('fuchsia', 0xFFFF00FF),
  ('gainsboro', 0xFFDCDCDC),
  ('ghostwhite', 0xFFF8F8FF),
  ('gold', 0xFFFFD700),
  ('goldenrod', 0xFFDAA520),
  ('gray', 0xFF808080),
  ('green', 0xFF008000),
  ('greenyellow', 0xFFADFF2F),
  ('honeydew', 0xFFF0FFF0),
  ('hotpink', 0xFFFF69B4),
  ('indianred', 0xFFCD5C5C),
  ('indigo', 0xFF4B0082),
  ('ivory', 0xFFFFFFF0),
  ('khaki', 0xFFF0E68C),
  ('lavender', 0xFFE6E6FA),
  ('lavenderblush', 0xFFFFF0F5),
  ('lawngreen', 0xFF7CFC00),
  ('lemonchiffon', 0xFFFFFACD),
  ('lightblue', 0xFFADD8E6),
  ('lightcoral', 0xFFF08080),
  ('lightcyan', 0xFFE0FFFF),
  ('lightgoldenrodyellow', 0xFFFAFAD2),
  ('lightgray', 0xFFD3D3D3),
  ('lightgreen', 0xFF90EE90),
  ('lightpink', 0xFFFFB6C1),
  ('lightsalmon', 0xFFFFA07A),
  ('lightseagreen', 0xFF20B2AA),
  ('lightskyblue', 0xFF87CEFA),
  ('lightslategray', 0xFF778899),
  ('lightsteelblue', 0xFFB0C4DE),
  ('lightyellow', 0xFFFFFFE0),
  ('lime', 0xFF00FF00),
  ('limegreen', 0xFF32CD32),
  ('linen', 0xFFFAF0E6),
  ('magenta', 0xFFFF00FF),
  ('maroon', 0xFF800000),
  ('mediumaquamarine', 0xFF66CDAA),
  ('mediumblue', 0xFF0000CD),
  ('mediumorchid', 0xFFBA55D3),
  ('mediumpurple', 0xFF9370DB),
  ('mediumseagreen', 0xFF3CB371),
  ('mediumslateblue', 0xFF7B68EE),
  ('mediumspringgreen', 0xFF00FA9A),
  ('mediumturquoise', 0xFF48D1CC),
  ('mediumvioletred', 0xFFC71585),
  ('midnightblue', 0xFF191970),
  ('mintcream', 0xFFF5FFFA),
  ('mistyrose', 0xFFFFE4E1),
  ('moccasin', 0xFFFFE4B5),
  ('navajowhite', 0xFFFFDEAD),
  ('navy', 0xFF000080),
  ('oldlace', 0xFFFDF5E6),
  ('olive', 0xFF808000),
  ('olivedrab', 0xFF6B8E23),
  ('orange', 0xFFFFA500),
  ('orangered', 0xFFFF4500),
  ('orchid', 0xFFDA70D6),
  ('palegoldenrod', 0xFFEEE8AA),
  ('palegreen', 0xFF98FB98),
  ('paleturquoise', 0xFFAFEEEE),
  ('palevioletred', 0xFFDB7093),
  ('papayawhip', 0xFFFFEFD5),
  ('peachpuff', 0xFFFFDAB9),
  ('peru', 0xFFCD853F),
  ('pink', 0xFFFFC0CB),
  ('plum', 0xFFDDA0DD),
  ('powderblue', 0xFFB0E0E6),
  ('purple', 0xFF800080),
  ('rebeccapurple', 0xFF663399),
  ('red', 0xFFFF0000),
  ('rosybrown', 0xFFBC8F8F),
  ('royalblue', 0xFF4169E1),
  ('saddlebrown', 0xFF8B4513),
  ('salmon', 0xFFFA8072),
  ('sandybrown', 0xFFF4A460),
  ('seagreen', 0xFF2E8B57),
  ('seashell', 0xFFFFF5EE),
  ('sienna', 0xFFA0522D),
  ('silver', 0xFFC0C0C0),
  ('skyblue', 0xFF87CEEB),
  ('slateblue', 0xFF6A5ACD),
  ('slategray', 0xFF708090),
  ('snow', 0xFFFFFAFA),
  ('springgreen', 0xFF00FF7F),
  ('steelblue', 0xFF4682B4),
  ('tan', 0xFFD2B48C),
  ('teal', 0xFF008080),
  ('thistle', 0xFFD8BFD8),
  ('tomato', 0xFFFF6347),
  ('turquoise', 0xFF40E0D0),
  ('violet', 0xFFEE82EE),
  ('wheat', 0xFFF5DEB3),
  ('white', 0xFFFFFFFF),
  ('whitesmoke', 0xFFF5F5F5),
  ('yellow', 0xFFFFFF00),
  ('yellowgreen', 0xFF9ACD32),
];

String colorToHex(Color c) {
  final v = c.toARGB32() & 0xFFFFFF;
  return '#${v.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

Color? hexToColor(String? hex) {
  final s = (hex ?? '').trim();
  if (!RegExp(r'^#?[0-9a-fA-F]{6}$').hasMatch(s)) return null;
  return Color(int.parse('FF${s.replaceAll('#', '')}', radix: 16));
}

/// كل درجات ألوان Material (الأساسية والمميزة والرماديات).
List<Color> materialShades() {
  final out = <Color>[];
  for (final m in [...Colors.primaries, Colors.grey, Colors.blueGrey]) {
    for (final shade in const [50, 100, 200, 300, 400, 500, 600, 700, 800, 900]) {
      final c = m[shade];
      if (c != null) out.add(c);
    }
  }
  for (final a in Colors.accents) {
    for (final shade in const [100, 200, 400, 700]) {
      final c = a[shade];
      if (c != null) out.add(c);
    }
  }
  return out;
}

/// منتقي الألوان: عجلة الألوان (تدرج وتشبع وسطوع)، كود اللون، ومئات الألوان الجاهزة والمسماة.
/// يعيد #RRGGBB، أو '' لـ«الافتراضي» إذا سُمح به، أو null عند الإلغاء.
Future<String?> showAdminColorPicker(BuildContext context, {String initial = '', bool allowEmpty = true, String title = 'اختر اللون'}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.9,
      child: _ColorPickerSheet(initial: initial, allowEmpty: allowEmpty, title: title),
    ),
  );
}

class _ColorPickerSheet extends StatefulWidget {
  final String initial;
  final bool allowEmpty;
  final String title;
  const _ColorPickerSheet({required this.initial, required this.allowEmpty, required this.title});

  @override
  State<_ColorPickerSheet> createState() => _ColorPickerSheetState();
}

class _ColorPickerSheetState extends State<_ColorPickerSheet> {
  late HSVColor _hsv = HSVColor.fromColor(hexToColor(widget.initial) ?? const Color(0xFF10B981));
  late final _hex = TextEditingController(text: colorToHex(_hsv.toColor()));
  String _query = '';
  late final List<Color> _material = materialShades();

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _set(Color c, {bool fromText = false}) {
    setState(() => _hsv = HSVColor.fromColor(c));
    if (!fromText) _hex.text = colorToHex(c);
  }

  Widget _swatch(Color c, {String? tip}) {
    final selected = colorToHex(c) == colorToHex(_hsv.toColor());
    final box = Semantics(
      button: true,
      selected: selected,
      label: 'لون ${ltr(colorToHex(c))}',
      child: InkResponse(
        onTap: () => _set(c),
        child: Container(
          width: 38,
          height: 38,
          margin: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: selected ? Colors.white : AdminColors.border, width: selected ? 3 : 1),
          ),
        ),
      ),
    );
    return tip == null ? box : Tooltip(message: tip, child: box);
  }

  @override
  Widget build(BuildContext context) {
    final color = _hsv.toColor();
    final q = _query.trim().toLowerCase();
    return DefaultTabController(
      length: 4,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 12 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AdminColors.border),
                    boxShadow: [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 12)],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _hex,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(isDense: true, labelText: 'كود اللون', hintText: '#10B981'),
                        onChanged: (v) {
                          final c = hexToColor(v);
                          if (c != null) _set(c, fromText: true);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const TabBar(
              isScrollable: true,
              tabs: [Tab(text: 'عجلة الألوان'), Tab(text: 'ألوان Material'), Tab(text: 'بالعربي'), Tab(text: 'كل الأسماء')],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: TabBarView(
                children: [
                  // عجلة الألوان: مربع التشبع والسطوع + شريط التدرج.
                  SingleChildScrollView(
                    child: Column(
                      children: [
                        _SvPad(hsv: _hsv, onChanged: (h) => _set(h.toColor())),
                        const SizedBox(height: 12),
                        _HueBar(hue: _hsv.hue, onChanged: (h) => _set(_hsv.withHue(h).toColor())),
                        const SizedBox(height: 8),
                        Text('التدرج ${_hsv.hue.round()}° • التشبع ${(_hsv.saturation * 100).round()}% • السطوع ${(_hsv.value * 100).round()}%',
                            style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
                      ],
                    ),
                  ),
                  SingleChildScrollView(
                    child: Wrap(children: [for (final c in _material) _swatch(c, tip: colorToHex(c))]),
                  ),
                  SingleChildScrollView(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final e in kArabicColors)
                          InkWell(
                            onTap: () => _set(Color(e.$2)),
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 48),
                              padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 12, 4),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: AdminColors.border),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircleAvatar(radius: 11, backgroundColor: Color(e.$2)),
                                  const SizedBox(width: 6),
                                  Text(e.$1, style: const TextStyle(fontSize: 12.5)),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Column(
                    children: [
                      TextField(
                        decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.search_rounded), hintText: 'ابحث بالاسم الإنجليزي'),
                        onChanged: (v) => setState(() => _query = v),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: ListView(
                          children: [
                            for (final e in kNamedColors.where((x) => q.isEmpty || x.$1.contains(q)))
                              ListTile(
                                dense: true,
                                onTap: () => _set(Color(e.$2)),
                                leading: CircleAvatar(radius: 13, backgroundColor: Color(e.$2)),
                                title: Text(e.$1, textDirection: TextDirection.ltr),
                                trailing: Text(colorToHex(Color(e.$2)), textDirection: TextDirection.ltr, style: const TextStyle(color: AdminColors.muted)),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: 6,
              overflowAlignment: OverflowBarAlignment.end,
              children: [
                if (widget.allowEmpty)
                  TextButton.icon(
                    onPressed: () => Navigator.pop(context, ''),
                    icon: const Icon(Icons.restart_alt_rounded),
                    label: const Text('الافتراضي'),
                  ),
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
                FilledButton.icon(
                  onPressed: () => Navigator.pop(context, colorToHex(color)),
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('اعتماد اللون'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// مربع التشبع (أفقياً) والسطوع (عمودياً).
class _SvPad extends StatelessWidget {
  final HSVColor hsv;
  final ValueChanged<HSVColor> onChanged;
  const _SvPad({required this.hsv, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        const h = 200.0;
        void pick(Offset p) {
          final s = (p.dx / w).clamp(0.0, 1.0).toDouble();
          final v = (1 - p.dy / h).clamp(0.0, 1.0).toDouble();
          onChanged(hsv.withSaturation(s).withValue(v));
        }

        return GestureDetector(
          onPanDown: (d) => pick(d.localPosition),
          onPanUpdate: (d) => pick(d.localPosition),
          child: SizedBox(
            width: w,
            height: h,
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      gradient: LinearGradient(colors: [Colors.white, HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor()]),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: hsv.saturation * w - 10,
                  top: (1 - hsv.value) * h - 10,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// شريط درجات الألوان (0–360).
class _HueBar extends StatelessWidget {
  final double hue;
  final ValueChanged<double> onChanged;
  const _HueBar({required this.hue, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        void pick(Offset p) => onChanged((p.dx / w).clamp(0.0, 1.0).toDouble() * 360);
        return GestureDetector(
          onPanDown: (d) => pick(d.localPosition),
          onPanUpdate: (d) => pick(d.localPosition),
          child: SizedBox(
            width: w,
            height: 30,
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      gradient: LinearGradient(
                        colors: [for (var i = 0; i <= 6; i++) HSVColor.fromAHSV(1, i * 60.0, 1, 1).toColor()],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: hue / 360 * w - 6,
                  top: 0,
                  bottom: 0,
                  child: Container(
                    width: 12,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
