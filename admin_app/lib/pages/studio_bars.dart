import '../ui.dart';

/// خانات الشريطين وأيقوناتهما من مخطط الاستوديو نفسه، مجمعة في قسم مستقل. تُعرض هنا وحدها فلا تتكرر في الاستوديو.
/// صلاحية كل خانة تبقى كما يحددها الخادم.
(String, String)? _place(String group, Map<String, dynamic> f) {
  final key = '${f['key']}', section = '${f['section'] ?? ''}';
  if (key == 'surfaces.topBar') return ('top', 'الشريط العلوي: الخلفية (لون أو صورة)');
  if (key == 'topBarHeight') return ('top', 'الشريط العلوي: النمط والشكل');
  if (key.startsWith('fine.top')) return ('top', section);
  if (key.startsWith('fine.pill')) return ('user', section);
  if (key == 'appIcons.general') return ('user', 'صور الجرس والعملة والمستخدم');
  if (key == 'surfaces.bottomNav') return ('nav', 'خلفية الشريط (لون أو صورة)');
  if (key == 'appIcons.nav') return ('icons', 'صور الأيقونات');
  if (key.startsWith('text.nav')) return ('icons', 'أسماء التبويبات');
  if (group != 'nav') return null;
  return switch (section) {
    'زر الوسط' || 'فجوة زر الوسط' => ('ball', section),
    'أيقونات الشريط' || 'الأيقونات العائمة بلا شريط' => ('icons', section),
    'اختفاء الشريط عند التمرير' => ('hide', section),
    _ => ('nav', section),
  };
}

const _titles = {
  'nav': ('الشريط السفلي', 'space_bar'),
  'icons': ('الأيقونات', 'apps'),
  'top': ('الشريط العلوي', 'view_agenda'),
  'user': ('محتوى الشريط العلوي', 'account_circle'),
  'ball': ('زر الوسط', 'smart_button'),
  'hide': ('الاختفاء والظهور', 'swipe'),
};

/// [bars] صحيح: قسم الشريطين وحده. خطأ: بقية الاستوديو من دونه.
List<Map<String, dynamic>> splitBars(List<Map<String, dynamic>> groups, {required bool bars}) {
  final parts = {for (final id in _titles.keys) id: <Map<String, dynamic>>[]};
  final rest = <Map<String, dynamic>>[];
  for (final g in groups) {
    final keep = <Map<String, dynamic>>[];
    for (final f in asMapList(g['fields'])) {
      final at = _place('${g['id']}', f);
      at == null ? keep.add(f) : parts[at.$1]!.add({...f, 'section': at.$2});
    }
    if (keep.isEmpty) continue;
    final left = {for (final f in keep) f['section']};
    rest.add({...g, 'fields': keep, 'sections': [for (final s in g['sections'] as List? ?? const []) if (left.contains(s)) s]});
  }
  if (!bars) return rest;
  // ترتيب الأقسام داخل كل مجموعة: الأهم أولاً.
  const order = [
    'الألوان والنمط', 'خلفية الشريط (لون أو صورة)', 'الشفافية والبروز', 'الشكل والأبعاد', //
    'صور الأيقونات', 'أيقونات الشريط', 'الأيقونات العائمة بلا شريط', 'أسماء التبويبات', 'زر الوسط', 'فجوة زر الوسط',
    'الشريط العلوي: النمط والشكل', 'الشريط العلوي: الخلفية (لون أو صورة)', 'الشريط العلوي: الشفافية والبروز',
    'ترتيب المحتوى وتكيفه', 'الصورة الشخصية', 'نص الترحيب', 'الاسم وعلم الدولة', 'الجرس', 'المحفظة', 'صور الجرس والعملة والمستخدم',
  ];
  return [
    for (final e in parts.entries)
      if (e.value.isNotEmpty)
        {
          'id': 'bars_${e.key}',
          'title': _titles[e.key]!.$1,
          'icon': _titles[e.key]!.$2,
          'fields': e.value,
          'sections': [for (final s in order) if (e.value.any((f) => f['section'] == s)) s],
        },
  ];
}

/// خانات قسم واحد من الاستوديو. كل خانة تظهر في قسم واحد فقط.
List<Map<String, dynamic>> studioPart(List<Map<String, dynamic>> groups, String part) {
  const own = ['map', 'rides'];
  if (own.contains(part)) return [for (final g in groups) if (g['id'] == part) g];
  return splitBars([for (final g in groups) if (!own.contains(g['id'])) g], bars: part == 'bars');
}

/// أشكال جاهزة تملأ الخانات دفعة واحدة، وتُعدّل بعدها كما تريد. ما لا يُذكر هنا من [_look] يعود لأساسه.
const barPresets = <String, Map<String, Map<String, Object>>>{
  'bars_nav': {
    'زجاجي عائم': {'navSkin': 'glass', 'navCorner': 28, 'navTile': 'pill'},
    'لؤلؤي بارز': {'navSkin': 'pearl', 'navDepth': 6, 'navShadow': 18, 'navCorner': 26},
    'ذهبي مجسّم': {'navSkin': 'gold', 'navDepth': 5, 'navShadow': 20, 'navTile': 'dot'},
    'كحلي ملتصق': {'navShape': 'dock', 'navSkin': 'navy', 'navTile': 'line', 'navMove': 'bounce'},
    'نيون مضيء': {'navSkin': 'neon', 'navShadow': 24, 'navTile': 'dot', 'navMove': 'pulse'},
    'أيقونات مجسّمة بلا شريط': {'navShape': 'bare', 'navBareStyle': 'solid'},
    'أزرار مستديرة بلا شريط': {'navShape': 'bare', 'navBareStyle': 'coin', 'navBareLift': 6},
    'أزرار مربعة بلا شريط': {'navShape': 'bare', 'navBareStyle': 'tile', 'navBareLift': 6},
  },
  'bars_top': {
    'كحلي كامل': {},
    'زجاجي عائم': {'topShape': 'pill', 'topSkin': 'glass'},
    'ملكي بارز': {'topShape': 'round', 'topSkin': 'royal', 'topDepth': 5, 'topShadow': 18, 'topSheen': 0.25},
    'ذهبي مجسّم': {'topShape': 'round', 'topSkin': 'gold', 'topDepth': 5, 'topShadow': 16},
    'زمردي مقوس': {'topShape': 'curve', 'topSkin': 'emerald'},
    'نيون مضيء': {'topShape': 'pill', 'topSkin': 'neon', 'topShadow': 24},
  },
  'bars_user': {
    'المعتاد': {},
    'صورة كبيرة': {'pillAvatar': 30, 'pillName': 18, 'pillHello': 13, 'pillAvatarRing': 3},
    'مربعات بارزة': {'pillAvatarRound': 0.45, 'pillBellBox': 'raised', 'pillBell': 20, 'pillCoinsRound': 12, 'pillCoinsDepth': 3},
    'هادئ مختصر': {'pillHelloShow': false, 'pillNameMode': 'first', 'pillAvatarGlow': 0, 'pillAvatarRing': 1, 'pillCoinsGlow': 0, 'pillCoinsShort': true},
    'الاسم في الوسط': {'pillLayout': 'center', 'pillHelloMode': 'time', 'pillBellBox': 'circle', 'pillBell': 20},
    'معكوس': {'pillLayout': 'mirror', 'pillBellBox': 'circle', 'pillBell': 20},
  },
  'map': {
    'دائري أبيض': {},
    'كبير واضح': {'mapBtn': 58, 'mapBtnIcon': 30, 'mapBtnGap': 12, 'mapBtnShadow': 8},
    'مربع بإطار': {'mapBtnRadius': 12, 'mapBtnLine': 1.5, 'mapBtnShadow': 0},
    'كحلي': {'mapBtnBg': '#0F2A4A', 'mapBtnInk': '#FFFFFF', 'mapBtnRadius': 16, 'mapBtnShadow': 6},
    'شفاف خفيف': {'mapBtnClear': 0.7, 'mapBtnShadow': 0, 'mapBtnLine': 1, 'mapBtn': 44},
  },
  'rides': {
    'المعتاد': {},
    'خريطة أوسع': {'trackOpen': 30, 'ridePanel': 220, 'trackGap': 8, 'jobMap': 55},
    'خط كبير وواضح': {'trackCode': 40, 'trackHeadText': 1.25, 'trackName': 1.25, 'trackPrice': 1.25, 'jobPrice': 34, 'trackStep': 8, 'routeWidth': 8},
    'زوايا مربعة': {'panelRadius': 8, 'rideCardRadius': 8, 'rideWhereRadius': 8},
    'مختصر': {'trackOpen': 36, 'trackGap': 6, 'trackFace': 22, 'trackCode': 24, 'rideCardPad': 6, 'jobPad': 8},
  },
};
const _look = {
  'bars_nav': ['Skin', 'Shape', 'Corner', 'Tile', 'Bg1', 'Bg2', 'Opacity', 'Blur', 'Sheen', 'Depth', 'Shadow', 'GlowInk', 'Move', 'BareStyle', 'BareLift'],
  'bars_top': ['Skin', 'Shape', 'Corner', 'Bg1', 'Bg2', 'Opacity', 'Blur', 'Sheen', 'Depth', 'Shadow', 'GlowInk'],
  'map': ['', 'Icon', 'Bg', 'Ink', 'Radius', 'Gap', 'Shadow', 'Clear', 'Line'],
  'rides': ['trackOpen', 'trackGap', 'trackCode', 'trackHeadText', 'trackName', 'trackPrice', 'trackStep', 'trackFace', 'ridePanel', 'rideCardRadius', 'rideWhereRadius', 'rideCardPad', 'jobMap', 'jobPrice', 'jobPad', 'routeWidth', 'panelRadius'],
  'bars_user': ['Layout', 'Avatar', 'AvatarRound', 'AvatarRing', 'AvatarGlow', 'HelloShow', 'HelloMode', 'Hello', 'NameMode', 'Name', 'Bell', 'BellBox', 'CoinsRound', 'CoinsDepth', 'CoinsGlow', 'CoinsShort'],
};

/// قيم الشكل الجاهز كاملة: مفتاح الخانة ← القيمة، أو null لأساسها.
Map<String, Object?> presetValues(String group, String name) {
  final set = barPresets[group]![name]!;
  final bar = switch (group) { 'bars_nav' => 'nav', 'bars_user' => 'pill', 'map' => 'mapBtn', 'rides' => '', _ => 'top' };
  return {for (final k in _look[group]!) 'fine.$bar$k': set['$bar$k']};
}
