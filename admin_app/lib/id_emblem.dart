import 'dart:math' as math;

import 'package:flutter/material.dart';

/// شعار درجة الرقم المميز وألوانها. مشترك بين تطبيق المستخدمين وتطبيق الإدارة.

/// ألوان درجة الرقم المميز، والثاني منها لونها الظاهر.
List<Color> idTierColors(String tier) => switch (tier) {
      'legend' => const [Color(0xFF7C3AED), Color(0xFFF5B942), Color(0xFFEC4899), Color(0xFF7C3AED)],
      'royal' => const [Color(0xFF8A6200), Color(0xFFFFE08A), Color(0xFFF5B942), Color(0xFF8A6200)],
      'diamond' => const [Color(0xFF0E7490), Color(0xFFBAE6FD), Color(0xFF818CF8), Color(0xFF0E7490)],
      'gold' => const [Color(0xFFB45309), Color(0xFFFDE68A), Color(0xFFB45309)],
      'silver' => const [Color(0xFF64748B), Color(0xFFF1F5F9), Color(0xFF64748B)],
      'custom' => const [Color(0xFF0F766E), Color(0xFF99F6E4), Color(0xFF0F766E)],
      _ => const [Color(0xFF334155), Color(0xFF64748B)],
    };

/// شعار التميز: إطار يزداد فخامة مع الدرجة، وداخله تاج أو ماسة أو نجمة، وتحته نجوم بعددها.
class IdTierEmblem extends StatelessWidget {
  final String tier;
  final double size;

  /// النجوم أسفل الشعار، وتُخفى في المقاس الصغير بجانب الاسم.
  final bool stars;
  const IdTierEmblem(this.tier, {super.key, this.size = 40, this.stars = true});

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(size, size), painter: _EmblemPainter(tier, stars));
}

class _EmblemPainter extends CustomPainter {
  final String tier;
  final bool stars;
  const _EmblemPainter(this.tier, this.stars);

  static const _rank = {'legend': 5, 'royal': 4, 'diamond': 3, 'gold': 2, 'silver': 1};

  Path _burst(Offset c, double r, int points, double depth) {
    final p = Path();
    for (var i = 0; i < points * 2; i++) {
      final a = -math.pi / 2 + i * math.pi / points;
      final d = i.isEven ? r : r * depth;
      final o = c + Offset(math.cos(a), math.sin(a)) * d;
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    return p..close();
  }

  Path _shape(List<(double, double)> at, Offset c, double r) {
    final p = Path();
    for (final (i, (x, y)) in at.indexed) {
      final o = c + Offset(x, y) * r;
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    return p..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rank = _rank[tier] ?? 0;
    final colors = idTierColors(tier);
    final showStars = stars && rank > 0;
    final r = size.width * (showStars ? 0.42 : 0.5);
    final c = Offset(size.width / 2, r);
    final box = Rect.fromCircle(center: c, radius: r);
    final frame = switch (tier) {
      'legend' => _burst(c, r, 12, 0.84),
      'royal' => _burst(c, r, 8, 0.86),
      'diamond' => _burst(c, r, 6, 0.9),
      'gold' => _burst(c, r, 5, 0.88),
      _ => Path()..addOval(box),
    };
    canvas.drawPath(frame, Paint()..shader = SweepGradient(colors: [...colors, colors.first]).createShader(box));
    final inner = Rect.fromCircle(center: c, radius: r * 0.7);
    canvas.drawOval(
      inner,
      Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(colors.first, Colors.black, 0.25)!, Color.lerp(colors.first, Colors.black, 0.65)!]).createShader(inner),
    );
    canvas.drawOval(inner, Paint()..style = PaintingStyle.stroke..strokeWidth = r * 0.06..color = colors[1]);
    final mark = switch (tier) {
      'legend' || 'royal' => _shape(const [(-.42, .3), (-.48, -.22), (-.2, .02), (0, -.42), (.2, .02), (.48, -.22), (.42, .3)], c, r),
      'diamond' => _shape(const [(-.44, -.1), (-.24, -.34), (.24, -.34), (.44, -.1), (0, .42)], c, r),
      'custom' => _shape(const [(-.32, -.32), (.32, -.32), (.32, .32), (-.32, .32)], c, r * 0.8),
      _ => _burst(c, r * 0.46, 5, 0.45),
    };
    final ink = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, colors[1]]).createShader(inner);
    canvas.drawPath(mark, Paint()..shader = ink..strokeJoin = StrokeJoin.round);
    if (tier == 'legend') {
      for (final (x, y) in const [(-.48, -.28), (0.0, -.48), (.48, -.28)]) {
        canvas.drawCircle(c + Offset(x, y) * r, r * 0.07, Paint()..color = colors[2]);
      }
    }
    if (!showStars) return;
    final star = size.width * 0.075;
    for (var i = 0; i < rank; i++) {
      final o = Offset(size.width / 2 + (i - (rank - 1) / 2) * star * 2.2, size.height - star);
      canvas.drawPath(_burst(o, star, 5, 0.45), Paint()..color = tier == 'silver' ? const Color(0xFF94A3B8) : const Color(0xFFF5B942));
    }
  }

  @override
  bool shouldRepaint(_EmblemPainter old) => old.tier != tier || old.stars != stars;
}
