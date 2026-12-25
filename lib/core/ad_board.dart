/// لوحات الإعلانات التي تنشئها الإدارة، ومعالم الدولة التي تظهر حين لا يوجد بنر مرفوع (`control.boards` و`control.landmarks`).
library;

import 'dart:ui' show Color;

String _s(Object? v) => '${v ?? ''}'.trim();
double _n(Object? v, double def) => v is num ? v.toDouble() : def;
String _https(Object? v) => _s(v).startsWith('https://') ? _s(v) : '';
Color? _color(Object? v) {
  final m = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(_s(v));
  return m == null ? null : Color(int.parse('FF${m[1]}', radix: 16));
}

/// إعلان واحد داخل اللوحة: صورة أو فيديو أو كتابة.
class AdSlide {
  final String type, url, title, body, button, target, value, spot, align, credit;
  final double size, shade;
  final Color? ink, bg, bg2;
  final bool contain;
  const AdSlide({
    this.type = 'image',
    this.url = '',
    this.title = '',
    this.body = '',
    this.button = '',
    this.target = 'none',
    this.value = '',
    this.spot = 'bottom',
    this.align = 'start',
    this.credit = '',
    this.size = 17,
    this.shade = 45,
    this.ink,
    this.bg,
    this.bg2,
    this.contain = false,
  });

  static AdSlide? fromJson(Object? x) {
    if (x is! Map) return null;
    final type = _s(x['type']), url = _https(x['url']);
    if (type != 'text' && url.isEmpty) return null;
    return AdSlide(
      type: type,
      url: url,
      title: _s(x['title']),
      body: _s(x['body']),
      button: _s(x['button']),
      target: _s(x['target']),
      value: _s(x['value']),
      spot: _s(x['spot']),
      align: _s(x['align']),
      size: _n(x['size'], 17),
      shade: _n(x['shade'], 45),
      ink: _color(x['ink']),
      bg: _color(x['bg']),
      bg2: _color(x['bg2']),
      contain: x['contain'] == true,
    );
  }
}

class AdBoard {
  final String id, place, align, shape, motion;
  final List<String> sections;
  final int after, every;
  final double height, width, radius, gap, border, shadow, opacity, seconds;
  final Color? borderColor;
  final bool dots, close;
  final DateTime? from, to;
  final List<AdSlide> slides;
  const AdBoard({
    required this.id,
    required this.slides,
    this.place = 'home',
    this.align = 'center',
    this.shape = 'card',
    this.motion = 'slide',
    this.sections = const [],
    this.after = 4,
    this.every = 0,
    this.height = 140,
    this.width = 100,
    this.radius = 18,
    this.gap = 10,
    this.border = 0,
    this.shadow = 8,
    this.opacity = 100,
    this.seconds = 5,
    this.borderColor,
    this.dots = true,
    this.close = false,
    this.from,
    this.to,
  });

  /// داخل مدة عرضها، وفي القسم الرئيسي المفتوح إن حُصرت بأقسام.
  bool showsIn(String place, String? section) {
    final now = DateTime.now();
    return this.place == place &&
        (from == null || !now.isBefore(from!)) &&
        (to == null || now.isBefore(to!)) &&
        (sections.isEmpty || section == null || sections.contains(section));
  }

  static List<AdBoard> listFrom(Object? raw) => [
        for (final x in raw is List ? raw : const [])
          if (x is Map)
            if ([for (final s in x['slides'] as List? ?? const []) AdSlide.fromJson(s)].whereType<AdSlide>().toList() case final slides when slides.isNotEmpty)
              AdBoard(
                id: _s(x['id']),
                slides: slides,
                place: _s(x['place']),
                align: _s(x['align']),
                shape: _s(x['shape']),
                motion: _s(x['motion']),
                sections: [for (final s in x['sections'] as List? ?? const []) '$s'],
                after: _n(x['after'], 4).round().clamp(1, 60),
                every: _n(x['every'], 0).round().clamp(0, 60),
                height: _n(x['height'], 140).clamp(40, 600),
                width: _n(x['width'], 100).clamp(30, 100),
                radius: _n(x['radius'], 18).clamp(0, 60),
                gap: _n(x['gap'], 10).clamp(0, 60),
                border: _n(x['border'], 0).clamp(0, 8),
                shadow: _n(x['shadow'], 8).clamp(0, 40),
                opacity: _n(x['opacity'], 100).clamp(10, 100),
                seconds: _n(x['seconds'], 5).clamp(2, 60),
                borderColor: _color(x['borderColor']),
                dots: x['dots'] != false,
                close: x['close'] == true,
                from: DateTime.tryParse(_s(x['from'])),
                to: DateTime.tryParse(_s(x['to'])),
              ),
      ];
}

/// معلم سياحي للدولة: صورته محفوظة في مخزن التطبيق، ومعها اسم مصورها كما تشترط رخصتها.
class Landmark {
  final String id, label, place, credit, imageUrl;
  const Landmark({required this.id, required this.label, this.place = '', this.credit = '', required this.imageUrl});

  static List<Landmark> listFrom(Object? raw) => [
        for (final x in raw is List ? raw : const [])
          if (x is Map && RegExp(r'^(https://|/)').hasMatch(_s(x['imageUrl'])))
            Landmark(id: _s(x['id']), label: _s(x['label']), place: _s(x['place']), credit: _s(x['credit']), imageUrl: _s(x['imageUrl'])),
      ];
}
