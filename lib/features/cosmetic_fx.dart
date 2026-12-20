import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../main.dart';

/// حركات الزينة الفاخرة، مرسومة كلها بالكود (بدون رموز تعبيرية)
/// على طريقة إطارات وتأثيرات الغرف الصوتية.
const kFrameFx = {'crown', 'wings', 'flames', 'orbit', 'hearts', 'galaxy', 'lightning', 'halo'};
const kNameFx = {'sparkle', 'fire', 'neon', 'aurora'};
const kBadgeFx = {'vip', 'crown', 'diamond', 'flame', 'star', 'wings'};
const kCoverFx = {'goldRain', 'hearts', 'stars', 'snow', 'petals', 'bubbles'};

const _goldLight = Color(0xFFFFF4C2);
const _gold = Color(0xFFF5B942);
const _goldDeep = Color(0xFFB8860B);

double _wave(double t, int k, [double phase = 0]) => math.sin(2 * math.pi * k * t + phase);
Color _pick(List<Color> cols, int i, Color fallback) => cols.isEmpty ? fallback : cols[i % cols.length];

/// رقم شبه عشوائي ثابت لكل جسيم (حتى لا تقفز الحركة بين الإطارات).
double _hash(int i, int k) {
  final v = math.sin(i * 12.9898 + k * 78.233) * 43758.5453;
  return v - v.floorToDouble();
}

Offset _polar(Offset c, double r, double a) => c + Offset(math.cos(a), math.sin(a)) * r;

/// نجمة بريق رباعية.
void paintSparkle(Canvas canvas, Offset c, double s, Color color, [double alpha = 1]) {
  if (s <= 0.3 || alpha <= 0.02) return;
  final a = alpha.clamp(0.0, 1.0);
  final path = Path()
    ..moveTo(c.dx, c.dy - s)
    ..quadraticBezierTo(c.dx, c.dy, c.dx + s, c.dy)
    ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + s)
    ..quadraticBezierTo(c.dx, c.dy, c.dx - s, c.dy)
    ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - s)
    ..close();
  canvas.drawCircle(c, s * 0.7, Paint()
    ..color = color.withValues(alpha: 0.35 * a)
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.5));
  canvas.drawPath(path, Paint()..color = color.withValues(alpha: a));
  canvas.drawCircle(c, s * 0.2, Paint()..color = Colors.white.withValues(alpha: a));
}

Path _heartPath(Offset c, double w) {
  final h = w * 0.9;
  final x = c.dx;
  final y = c.dy - h * 0.5;
  return Path()
    ..moveTo(x, y + h * 0.3)
    ..cubicTo(x - w * 0.05, y, x - w * 0.5, y, x - w * 0.5, y + h * 0.33)
    ..cubicTo(x - w * 0.5, y + h * 0.6, x - w * 0.1, y + h * 0.75, x, y + h)
    ..cubicTo(x + w * 0.1, y + h * 0.75, x + w * 0.5, y + h * 0.6, x + w * 0.5, y + h * 0.33)
    ..cubicTo(x + w * 0.5, y, x + w * 0.05, y, x, y + h * 0.3)
    ..close();
}

void _paintHeart(Canvas canvas, Offset c, double w, Color color, [double alpha = 1]) {
  if (w <= 0.5 || alpha <= 0.02) return;
  final a = alpha.clamp(0.0, 1.0);
  final path = _heartPath(c, w);
  final rect = Rect.fromCenter(center: c, width: w, height: w);
  canvas.drawPath(
    path,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color.lerp(color, Colors.white, 0.45)!.withValues(alpha: a), color.withValues(alpha: a)],
      ).createShader(rect),
  );
  canvas.drawCircle(c.translate(-w * 0.18, -w * 0.18), w * 0.08, Paint()..color = Colors.white.withValues(alpha: 0.8 * a));
}

Path _starPath(Offset c, double r, double rot) {
  final p = Path();
  for (var i = 0; i < 10; i++) {
    final rr = i.isEven ? r : r * 0.45;
    final o = _polar(c, rr, -math.pi / 2 + rot + i * math.pi / 5);
    if (i == 0) {
      p.moveTo(o.dx, o.dy);
    } else {
      p.lineTo(o.dx, o.dy);
    }
  }
  return p..close();
}

/// تاج من خمس قمم بجواهر ولمعة متحركة. base: خط القاعدة، h: ارتفاع القمة الوسطى.
void paintCrown(Canvas canvas, double cx, double base, double w, double h, List<Color> gems, double t) {
  final body = Path()..moveTo(cx - w / 2, base);
  const xs = [-0.5, -0.375, -0.25, -0.125, 0.0, 0.125, 0.25, 0.375, 0.5];
  const hs = [0.8, 0.35, 0.65, 0.35, 1.0, 0.35, 0.65, 0.35, 0.8];
  for (var i = 0; i < xs.length; i++) {
    body.lineTo(cx + xs[i] * w, base - hs[i] * h);
  }
  body
    ..lineTo(cx + w / 2, base)
    ..close();
  final band = RRect.fromRectAndRadius(
    Rect.fromLTWH(cx - w * 0.52, base - h * 0.06, w * 1.04, h * 0.28),
    Radius.circular(h * 0.08),
  );
  final rect = Rect.fromLTWH(cx - w / 2, base - h, w, h * 1.3);
  final fill = Paint()
    ..shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [_goldLight, _gold, _goldDeep],
    ).createShader(rect);
  final edge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = math.max(0.7, w * 0.018)
    ..color = const Color(0xFF7A5300);
  canvas.drawPath(
    body.shift(Offset(0, h * 0.06)),
    Paint()
      ..color = Colors.black.withValues(alpha: 0.28)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(1.0, w * 0.04)),
  );
  canvas.drawPath(body, fill);
  canvas.drawPath(body, edge);
  canvas.drawRRect(band, fill);
  canvas.drawRRect(band, edge);
  const tips = [-0.5, -0.25, 0.0, 0.25, 0.5];
  const tipH = [0.8, 0.65, 1.0, 0.65, 0.8];
  for (var i = 0; i < tips.length; i++) {
    final o = Offset(cx + tips[i] * w, base - tipH[i] * h);
    canvas.drawCircle(o, w * 0.055, Paint()..color = _goldLight);
    canvas.drawCircle(o, w * 0.055, edge);
  }
  for (var i = -1; i <= 1; i++) {
    final o = Offset(cx + i * w * 0.28, base + h * 0.08);
    final g = _pick(gems, i + 1, const Color(0xFFE11D48));
    canvas.drawCircle(o, w * (i == 0 ? 0.075 : 0.055), Paint()..color = g);
    canvas.drawCircle(o.translate(-w * 0.015, -w * 0.015), w * 0.022, Paint()..color = Colors.white.withValues(alpha: 0.9));
  }
  // لمعة تعبر التاج.
  final sx = ((t * 2) % 1.0) * 2 - 0.6;
  canvas.save();
  canvas.clipPath(Path()
    ..addPath(body, Offset.zero)
    ..addRRect(band));
  final shine = Rect.fromLTWH(cx - w / 2 + sx * w - w * 0.18, base - h * 1.1, w * 0.36, h * 1.6);
  canvas.drawRect(
    shine,
    Paint()
      ..shader = LinearGradient(colors: [
        Colors.white.withValues(alpha: 0),
        Colors.white.withValues(alpha: 0.65),
        Colors.white.withValues(alpha: 0),
      ]).createShader(shine),
  );
  canvas.restore();
}

/// جوهرة بأوجه مقطوعة.
void paintGem(Canvas canvas, Offset c, double w, Color color, [double alpha = 1]) {
  final a = alpha.clamp(0.0, 1.0);
  final h = w * 0.9;
  final top = c.dy - h * 0.4;
  final mid = c.dy - h * 0.12;
  final bot = c.dy + h * 0.5;
  final outline = Path()
    ..moveTo(c.dx - w * 0.5, mid)
    ..lineTo(c.dx - w * 0.28, top)
    ..lineTo(c.dx + w * 0.28, top)
    ..lineTo(c.dx + w * 0.5, mid)
    ..lineTo(c.dx, bot)
    ..close();
  final rect = Rect.fromCenter(center: c, width: w, height: h);
  final light = Color.lerp(color, Colors.white, 0.7)!;
  final dark = Color.lerp(color, Colors.black, 0.3)!;
  canvas.drawPath(
    outline,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [light.withValues(alpha: a), color.withValues(alpha: a), dark.withValues(alpha: a)],
      ).createShader(rect),
  );
  final facet = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = math.max(0.5, w * 0.035)
    ..color = Colors.white.withValues(alpha: 0.75 * a);
  canvas.drawLine(Offset(c.dx - w * 0.5, mid), Offset(c.dx + w * 0.5, mid), facet);
  canvas.drawLine(Offset(c.dx - w * 0.28, top), Offset(c.dx - w * 0.12, mid), facet);
  canvas.drawLine(Offset(c.dx + w * 0.28, top), Offset(c.dx + w * 0.12, mid), facet);
  canvas.drawLine(Offset(c.dx - w * 0.12, mid), Offset(c.dx, bot), facet);
  canvas.drawLine(Offset(c.dx + w * 0.12, mid), Offset(c.dx, bot), facet);
  canvas.drawPath(
    outline,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.5, w * 0.03)
      ..color = dark.withValues(alpha: a),
  );
}

Path _flamePath(Offset base, double w, double h, double sway) {
  return Path()
    ..moveTo(base.dx - w / 2, base.dy)
    ..cubicTo(base.dx - w * 0.6, base.dy - h * 0.45, base.dx - w * 0.1 + sway * 0.5, base.dy - h * 0.6, base.dx + sway,
        base.dy - h)
    ..cubicTo(base.dx + w * 0.15 + sway * 0.5, base.dy - h * 0.55, base.dx + w * 0.6, base.dy - h * 0.45, base.dx + w / 2,
        base.dy)
    ..quadraticBezierTo(base.dx, base.dy + w * 0.35, base.dx - w / 2, base.dy)
    ..close();
}

/// جناح أيمن من ريشات متدرجة (يُعكس للجهة اليسرى). R: مقياس الطول.
void paintWing(Canvas canvas, double R, List<Color> cols, double flap) {
  canvas.save();
  canvas.rotate(flap);
  const angles = [-1.3, -0.98, -0.66, -0.34, -0.02];
  final c0 = _pick(cols, 0, Colors.white);
  final c1 = _pick(cols, 1, _goldLight);
  final c2 = _pick(cols, 2, _gold);
  final feathers = <Path>[];
  final tips = <Offset>[];
  for (var k = 0; k < angles.length; k++) {
    final a = angles[k];
    final len = R * (1.0 - k * 0.11);
    final wd = R * (0.27 - k * 0.025);
    final tip = Offset(len * math.cos(a), len * math.sin(a));
    final n = Offset(-math.sin(a), math.cos(a));
    feathers.add(Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(tip.dx * 0.5 - n.dx * wd, tip.dy * 0.5 - n.dy * wd, tip.dx, tip.dy)
      ..quadraticBezierTo(tip.dx * 0.55 + n.dx * wd * 0.35, tip.dy * 0.55 + n.dy * wd * 0.35, 0, 0)
      ..close());
    tips.add(tip);
  }
  final glow = Paint()
    ..color = c2.withValues(alpha: 0.45)
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, R * 0.12);
  for (final f in feathers) {
    canvas.drawPath(f, glow);
  }
  for (var k = 0; k < feathers.length; k++) {
    canvas.drawPath(
      feathers[k],
      Paint()..shader = ui.Gradient.linear(Offset.zero, tips[k], [c2, c1, c0], const [0, 0.55, 1]),
    );
    canvas.drawPath(
      feathers[k],
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.5, R * 0.012)
        ..color = Colors.white.withValues(alpha: 0.55),
    );
    canvas.drawLine(
      Offset.zero,
      tips[k] * 0.85,
      Paint()
        ..strokeWidth = math.max(0.5, R * 0.01)
        ..color = Colors.white.withValues(alpha: 0.6),
    );
  }
  canvas.drawCircle(Offset.zero, R * 0.09, Paint()..color = _gold);
  canvas.drawCircle(Offset.zero, R * 0.05, Paint()..color = _goldLight);
  canvas.restore();
}

/// يرسم حركة إطار الصورة؛ front=false خلف الصورة، true أمامها.
class FrameFxPainter extends CustomPainter {
  final String effect;
  final List<Color> colors;
  final Animation<double> anim;
  final bool front;
  FrameFxPainter({required this.effect, required this.colors, required this.anim, required this.front})
      : super(repaint: anim);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final t = anim.value;
    switch (effect) {
      case 'crown':
        if (front) {
          _crownFront(canvas, c, r, t);
        } else {
          _aura(canvas, c, r, _gold, 0.4);
        }
      case 'wings':
        if (front) {
          _twinkles(canvas, c, r * 1.15, t, 6, _pick(colors, 2, _gold));
        } else {
          _wings(canvas, c, r, t);
        }
      case 'flames':
        if (front) {
          _embers(canvas, c, r, t);
        } else {
          _flames(canvas, c, r, t);
        }
      case 'orbit':
        _orbit(canvas, c, r, t);
      case 'hearts':
        if (front) {
          _hearts(canvas, c, r, t);
        } else {
          _aura(canvas, c, r, _pick(colors, 0, Colors.pink), 0.45);
        }
      case 'galaxy':
        if (front) {
          _stars(canvas, c, r, t);
        } else {
          _nebula(canvas, c, r, t);
        }
      case 'lightning':
        if (front) {
          _lightning(canvas, c, r, t);
        } else {
          _aura(canvas, c, r, _pick(colors, 0, Colors.cyan), 0.3 + 0.25 * _wave(t, 6).abs());
        }
      case 'halo':
        if (front) {
          _halo(canvas, c, r, t);
        } else {
          _rays(canvas, c, r, t);
        }
    }
  }

  void _aura(Canvas canvas, Offset c, double r, Color color, double alpha) {
    canvas.drawCircle(
      c,
      r * 1.32,
      Paint()
        ..shader = RadialGradient(colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: c, radius: r * 1.32)),
    );
  }

  void _twinkles(Canvas canvas, Offset c, double dist, double t, int n, Color color) {
    for (var i = 0; i < n; i++) {
      final s = math.max(0.0, _wave(t, 4, i * 1.9)) * dist * 0.11;
      paintSparkle(canvas, _polar(c, dist, i * 2 * math.pi / n + 0.4), s, color);
    }
  }

  void _crownFront(Canvas canvas, Offset c, double r, double t) {
    // جواهر تدور على الحلقة.
    for (var i = 0; i < 6; i++) {
      final o = _polar(c, r * 0.94, 2 * math.pi * (t + i / 6));
      canvas.drawCircle(o, r * 0.07, Paint()..color = _pick(colors, i, _gold));
      canvas.drawCircle(o.translate(-r * 0.02, -r * 0.02), r * 0.025, Paint()..color = Colors.white);
    }
    _twinkles(canvas, c, r * 1.12, t, 8, _goldLight);
    final bob = _wave(t, 2) * r * 0.035;
    paintCrown(canvas, c.dx, c.dy - r * 0.8 + bob, r * 1.05, r * 0.6, colors.length > 1 ? colors.sublist(1) : colors, t);
  }

  void _wings(Canvas canvas, Offset c, double r, double t) {
    final flap = -(0.04 + 0.16 * (0.5 + 0.5 * _wave(t, 4)));
    for (final s in const [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(c.dx + s * r * 0.62, c.dy - r * 0.12);
      canvas.scale(s, 1);
      paintWing(canvas, r * 1.05, colors, flap);
      canvas.restore();
    }
  }

  void _flames(Canvas canvas, Offset c, double r, double t) {
    const n = 26;
    final c0 = _pick(colors, 0, const Color(0xFFB91C1C));
    final c1 = _pick(colors, 1, const Color(0xFFF97316));
    final c2 = _pick(colors, 2, const Color(0xFFFDE047));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.18
        ..color = c1.withValues(alpha: 0.55)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.12),
    );
    final bw = r * math.sin(math.pi / n) * 1.3;
    for (var i = 0; i < n; i++) {
      final flick = 0.55 + 0.45 * _wave(t, 10, i * 1.7).abs();
      final len = r * 0.42 * flick * (i.isEven ? 1 : 0.8);
      final sway = _wave(t, 6, i * 0.9) * bw * 0.6;
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(2 * math.pi * i / n + 0.15 * _wave(t, 1));
      final path = Path()
        ..moveTo(r * 0.9, -bw)
        ..quadraticBezierTo(r + len * 0.55, -bw * 1.1, r + len, sway)
        ..quadraticBezierTo(r + len * 0.55, bw * 1.1, r * 0.9, bw)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(r * 0.9, 0),
            Offset(r + len, 0),
            [c0, c1, c2, c2.withValues(alpha: 0)],
            const [0, 0.35, 0.75, 1],
          ),
      );
      canvas.restore();
    }
  }

  void _embers(Canvas canvas, Offset c, double r, double t) {
    final c2 = _pick(colors, 2, const Color(0xFFFDE047));
    for (var i = 0; i < 12; i++) {
      final p = (t * 3 + _hash(i, 1)) % 1.0;
      final a = -math.pi / 2 + (_hash(i, 2) - 0.5) * 2.6;
      final start = _polar(c, r * 1.05, a);
      final o = start + Offset(_wave(p, 2, i.toDouble()) * r * 0.08, -p * r * 0.9);
      canvas.drawCircle(o, r * 0.035 * (1 - p) + 0.6, Paint()..color = c2.withValues(alpha: (1 - p) * 0.9));
    }
  }

  void _orbit(Canvas canvas, Offset c, double r, double t) {
    const tilt = -0.32;
    final rx = r * 1.2;
    final ry = r * 0.36;
    Offset pos(double th) {
      final x = rx * math.cos(th);
      final y = ry * math.sin(th);
      return c + Offset(x * math.cos(tilt) - y * math.sin(tilt), x * math.sin(tilt) + y * math.cos(tilt));
    }

    if (!front) {
      _aura(canvas, c, r, _pick(colors, 0, Colors.cyan), 0.35);
      final orbit = Path();
      for (var i = 0; i <= 48; i++) {
        final o = pos(2 * math.pi * i / 48);
        if (i == 0) {
          orbit.moveTo(o.dx, o.dy);
        } else {
          orbit.lineTo(o.dx, o.dy);
        }
      }
      canvas.drawPath(
        orbit,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Colors.white.withValues(alpha: 0.35),
      );
    }
    for (var i = 0; i < 5; i++) {
      final th = 2 * math.pi * (2 * t + i / 5);
      final depth = math.sin(th);
      if ((depth >= 0) != front) continue;
      final o = pos(th);
      final w = r * 0.2 * (0.78 + 0.22 * depth);
      final color = _pick(colors, i, Colors.cyan);
      for (var k = 1; k <= 3; k++) {
        final tr = pos(th - k * 0.12);
        canvas.drawCircle(tr, w * 0.12 * (4 - k) / 3, Paint()..color = color.withValues(alpha: 0.25 * (4 - k) / 3));
      }
      paintGem(canvas, o, w, color, front ? 1 : 0.65);
      if (_wave(t, 6, i * 1.3) > 0.75) paintSparkle(canvas, o.translate(-w * 0.25, -w * 0.3), w * 0.45, Colors.white);
    }
  }

  void _hearts(Canvas canvas, Offset c, double r, double t) {
    for (var i = 0; i < 10; i++) {
      final p = (t * 3 + i / 10) % 1.0;
      final a = math.pi / 2 + (i - 4.5) * 0.42;
      final start = _polar(c, r * 0.95, a);
      final o = start + Offset(_wave(p, 2, i.toDouble()) * r * 0.12, -p * r * 1.35);
      final w = r * (0.16 + 0.06 * (i % 3)) * (0.5 + 0.5 * math.sin(math.pi * p));
      _paintHeart(canvas, o, w, _pick(colors, i, Colors.pink), math.sin(math.pi * p));
    }
    for (var i = 0; i < 3; i++) {
      final o = _polar(c, r * 0.98, math.pi * (0.2 + i * 0.3) + math.pi);
      _paintHeart(canvas, o, r * 0.2 * (1 + 0.15 * _wave(t, 6, i.toDouble())), _pick(colors, i + 1, Colors.pink));
    }
  }

  void _nebula(Canvas canvas, Offset c, double r, double t) {
    final cols = colors.isEmpty ? const [Color(0xFF4C1D95), Color(0xFFEC4899), Color(0xFF22D3EE)] : colors;
    final sweep = SweepGradient(colors: [...cols, cols.first], transform: GradientRotation(2 * math.pi * t))
        .createShader(Rect.fromCircle(center: c, radius: r * 1.2));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.32
        ..shader = sweep
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.1),
    );
    canvas.drawCircle(
      c,
      r * 0.97,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.08
        ..shader = sweep,
    );
  }

  void _stars(Canvas canvas, Offset c, double r, double t) {
    for (var i = 0; i < 18; i++) {
      final a = i * 2 * math.pi / 18 + 2 * math.pi * t;
      final o = _polar(c, r * (1 + ((i % 3) - 1) * 0.1), a);
      final s = r * 0.07 * (0.3 + 0.7 * _wave(t, 5, i * 1.3).abs());
      paintSparkle(canvas, o, s, i.isEven ? Colors.white : _pick(colors, i, Colors.white));
    }
    final p = (t * 2) % 1.0;
    if (p < 0.3) {
      final q = p / 0.3;
      final start = c + Offset(-r * 1.4, -r * 1.2);
      final head = start + Offset(r * 2.6, r * 1.1) * q;
      final tail = head - Offset(r * 0.6, r * 0.25);
      canvas.drawLine(
        tail,
        head,
        Paint()
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..shader = ui.Gradient.linear(tail, head, [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 1 - q)]),
      );
    }
  }

  void _lightning(Canvas canvas, Offset c, double r, double t) {
    final rnd = math.Random((t * 36).floor());
    final c0 = _pick(colors, 0, Colors.cyan);
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.09
      ..strokeJoin = StrokeJoin.round
      ..color = c0.withValues(alpha: 0.7)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.06);
    final core = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, r * 0.03)
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white;
    for (var k = 0; k < 3; k++) {
      final start = rnd.nextDouble() * 2 * math.pi;
      final span = 0.7 + rnd.nextDouble() * 0.9;
      final path = Path();
      const seg = 9;
      for (var i = 0; i <= seg; i++) {
        final jitter = i == 0 || i == seg ? 0.0 : (rnd.nextDouble() - 0.5) * r * 0.3;
        final o = _polar(c, r + jitter, start + span * i / seg);
        if (i == 0) {
          path.moveTo(o.dx, o.dy);
        } else {
          path.lineTo(o.dx, o.dy);
        }
      }
      canvas.drawPath(path, glow);
      canvas.drawPath(path, core);
    }
  }

  void _rays(Canvas canvas, Offset c, double r, double t) {
    const n = 12;
    final color = _pick(colors, 0, _gold);
    final paint = Paint()
      ..shader = RadialGradient(colors: [color.withValues(alpha: 0.5), color.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: c, radius: r * 1.55));
    for (var i = 0; i < n; i++) {
      final a = (i + t) * 2 * math.pi / n;
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(_polar(c, r * 1.55, a - 0.09).dx, _polar(c, r * 1.55, a - 0.09).dy)
        ..lineTo(_polar(c, r * 1.55, a + 0.09).dx, _polar(c, r * 1.55, a + 0.09).dy)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  void _halo(Canvas canvas, Offset c, double r, double t) {
    final color = _pick(colors, 0, _gold);
    final hc = Offset(c.dx, c.dy - r * 1.05 + _wave(t, 2) * r * 0.05);
    final rect = Rect.fromCenter(center: hc, width: r * 1.25, height: r * 0.34);
    canvas.drawOval(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.16
        ..color = color.withValues(alpha: 0.55)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.08),
    );
    canvas.drawOval(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.08
        ..shader = SweepGradient(
          colors: [_goldLight, color, _goldDeep, color, _goldLight],
          transform: GradientRotation(2 * math.pi * t),
        ).createShader(rect),
    );
    paintSparkle(canvas, rect.centerLeft, r * 0.1 * (0.4 + 0.6 * _wave(t, 3).abs()), _goldLight);
    paintSparkle(canvas, rect.centerRight, r * 0.1 * (0.4 + 0.6 * _wave(t, 3, 1.5).abs()), _goldLight);
  }

  @override
  bool shouldRepaint(FrameFxPainter old) =>
      old.effect != effect || old.front != front || !_sameColors(old.colors, colors);
}

bool _sameColors(List<Color> a, List<Color> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// شارة متحركة بجانب الاسم (VIP، تاج، ماسة، شعلة، نجمة، أجنحة).
class BadgeFxPainter extends CustomPainter {
  final String effect;
  final List<Color> colors;
  final double t;
  BadgeFxPainter({required this.effect, required this.colors, required this.t});

  /// عرض الشارة بالنسبة لارتفاعها.
  static double aspect(String effect) => switch (effect) {
        'vip' => 1.8,
        'wings' => 1.7,
        _ => 1.0,
      };

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final c = size.center(Offset.zero);
    switch (effect) {
      case 'vip':
        final rr = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(h * 0.3));
        canvas.drawRRect(
          rr,
          Paint()
            ..shader = LinearGradient(colors: [
              _pick(colors, 0, const Color(0xFF6D28D9)),
              _pick(colors, 1, const Color(0xFF1E1B4B)),
            ]).createShader(Offset.zero & size),
        );
        final tp = TextPainter(
          text: TextSpan(
            text: 'VIP',
            style: TextStyle(
              fontSize: h * 0.62,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              color: _goldLight,
              letterSpacing: 0.6,
              shadows: const [Shadow(color: Colors.black54, blurRadius: 2)],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
        canvas.save();
        canvas.clipRRect(rr);
        final x = ((t * 2) % 1.0) * w * 1.8 - w * 0.4;
        final band = Rect.fromLTWH(x - w * 0.15, 0, w * 0.3, h);
        canvas.drawRect(
          band,
          Paint()
            ..shader = LinearGradient(colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: 0.55),
              Colors.white.withValues(alpha: 0),
            ]).createShader(band),
        );
        canvas.restore();
        canvas.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.0, h * 0.07)
            ..shader = const LinearGradient(colors: [_goldDeep, _goldLight, _gold]).createShader(Offset.zero & size),
        );
        paintSparkle(canvas, Offset(w * 0.92, h * 0.12), h * 0.22 * math.max(0.0, _wave(t, 2)), Colors.white);
      case 'crown':
        paintCrown(canvas, c.dx, h * 0.8 + _wave(t, 2) * h * 0.03, w * 0.9, h * 0.62, colors, t);
        paintSparkle(canvas, Offset(w * 0.85, h * 0.12), h * 0.2 * math.max(0.0, _wave(t, 2, 1)), Colors.white);
      case 'diamond':
        final col = Color.lerp(_pick(colors, 0, Colors.cyan), _pick(colors, 1, Colors.purple), 0.5 + 0.5 * _wave(t, 1))!;
        canvas.drawCircle(c, w * 0.45, Paint()
          ..color = col.withValues(alpha: 0.35)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.15));
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.scale(1 + 0.06 * _wave(t, 2));
        canvas.translate(-c.dx, -c.dy);
        paintGem(canvas, c, w * 0.92, col);
        canvas.restore();
        paintSparkle(canvas, Offset(w * 0.28, h * 0.22), w * 0.22 * math.max(0.0, _wave(t, 2, 0.5)), Colors.white);
      case 'flame':
        final c0 = _pick(colors, 0, const Color(0xFFDC2626));
        final c1 = _pick(colors, 1, const Color(0xFFF97316));
        final c2 = _pick(colors, 2, const Color(0xFFFDE047));
        final fh = h * (0.86 + 0.1 * _wave(t, 8));
        final sway = _wave(t, 5) * w * 0.08;
        final base = Offset(c.dx, h * 0.95);
        canvas.drawCircle(c.translate(0, h * 0.1), w * 0.4, Paint()
          ..color = c1.withValues(alpha: 0.45)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.15));
        final outer = _flamePath(base, w * 0.72, fh, sway);
        canvas.drawPath(outer, Paint()..shader = ui.Gradient.linear(base, base.translate(0, -fh), [c0, c1, c2]));
        final inner = _flamePath(base.translate(0, -h * 0.04), w * 0.36, fh * 0.55, sway * 0.6);
        canvas.drawPath(inner, Paint()..color = Color.lerp(c2, Colors.white, 0.5)!);
      case 'star':
        final col = _pick(colors, 1, _gold);
        canvas.drawCircle(c, w * 0.42, Paint()
          ..color = col.withValues(alpha: 0.3 + 0.25 * _wave(t, 2).abs())
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.18));
        final star = _starPath(c, w * 0.48, 2 * math.pi / 5 * t);
        canvas.drawPath(star, Paint()..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_goldLight, _gold, _goldDeep],
        ).createShader(Offset.zero & size));
        canvas.drawPath(star, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.6, w * 0.035)
          ..color = const Color(0xFF7A5300));
      case 'wings':
        final flap = -(0.05 + 0.2 * (0.5 + 0.5 * _wave(t, 3)));
        for (final s in const [-1.0, 1.0]) {
          canvas.save();
          canvas.translate(c.dx + s * w * 0.1, c.dy + h * 0.12);
          canvas.scale(s, 1);
          paintWing(canvas, h * 0.82, colors.isEmpty ? const [_goldLight, _gold, _goldDeep] : colors, flap);
          canvas.restore();
        }
        paintGem(canvas, c.translate(0, h * 0.08), h * 0.42, const Color(0xFFE11D48));
    }
  }

  @override
  bool shouldRepaint(BadgeFxPainter old) => true;
}

/// تأثير متحرك فوق صورة الغلاف (مطر ذهبي، قلوب، نجوم، ثلج، بتلات، فقاعات).
class CoverFx extends StatefulWidget {
  final CosmeticItem item;
  const CoverFx({super.key, required this.item});

  @override
  State<CoverFx> createState() => _CoverFxState();
}

class _CoverFxState extends State<CoverFx> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 10))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cols = [
      for (final h in widget.item.colors)
        if (RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(h)) Color(int.parse('FF${h.substring(1)}', radix: 16)),
    ];
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _CoverFxPainter(effect: widget.item.effect, colors: cols, anim: _c),
        ),
      ),
    );
  }
}

class _CoverFxPainter extends CustomPainter {
  final String effect;
  final List<Color> colors;
  final Animation<double> anim;
  _CoverFxPainter({required this.effect, required this.colors, required this.anim}) : super(repaint: anim);

  @override
  void paint(Canvas canvas, Size size) {
    final t = anim.value;
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;
    switch (effect) {
      case 'goldRain':
        for (var i = 0; i < 20; i++) {
          final k = 1 + i % 2;
          final p = (t * k * 2 + _hash(i, 2)) % 1.0;
          final x = _hash(i, 1) * w + _wave(p, 1, i.toDouble()) * 8;
          final y = -14 + p * (h + 28);
          final rr = 4.0 + _hash(i, 4) * 4;
          final flip = math.cos(2 * math.pi * (t * 6 + _hash(i, 3))).abs().clamp(0.15, 1.0);
          final rect = Rect.fromCenter(center: Offset(x, y), width: rr * 2 * flip, height: rr * 2);
          canvas.drawOval(rect, Paint()..shader = const LinearGradient(colors: [_goldLight, _gold, _goldDeep]).createShader(rect));
          canvas.drawOval(rect.deflate(rr * 0.3 * flip), Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8
            ..color = const Color(0xFF8A6500));
          if (flip > 0.92) paintSparkle(canvas, Offset(x + rr * 0.4, y - rr * 0.5), rr * 0.8, Colors.white);
        }
      case 'hearts':
        for (var i = 0; i < 14; i++) {
          final p = (t * (2 + i % 2) + _hash(i, 2)) % 1.0;
          final x = _hash(i, 1) * w + _wave(p, 2, i.toDouble()) * 10;
          final y = h + 12 - p * (h + 24);
          _paintHeart(canvas, Offset(x, y), 9 + _hash(i, 3) * 9, _pick(colors, i, Colors.pink), math.sin(math.pi * p));
        }
      case 'stars':
        for (var i = 0; i < 28; i++) {
          final o = Offset(_hash(i, 1) * w, _hash(i, 2) * h);
          final s = (1.5 + _hash(i, 3) * 3.5) * (0.25 + 0.75 * _wave(t, 3 + i % 4, i * 2.1).abs());
          paintSparkle(canvas, o, s, _pick(colors, i, Colors.white));
        }
        final p = (t * 3) % 1.0;
        if (p < 0.25) {
          final q = p / 0.25;
          final head = Offset(w * (0.15 + 0.7 * q), h * (0.1 + 0.35 * q));
          final tail = head - Offset(w * 0.12, h * 0.06);
          canvas.drawLine(tail, head, Paint()
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round
            ..shader = ui.Gradient.linear(tail, head, [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 1 - q)]));
        }
      case 'snow':
        for (var i = 0; i < 34; i++) {
          final p = (t * (1 + i % 2) + _hash(i, 2)) % 1.0;
          final x = _hash(i, 1) * w + _wave(p, 2, i.toDouble()) * 12;
          final y = -6 + p * (h + 12);
          final rr = 1.2 + _hash(i, 3) * 2.6;
          canvas.drawCircle(Offset(x, y), rr, Paint()..color = _pick(colors, i, Colors.white).withValues(alpha: 0.9));
        }
      case 'petals':
        for (var i = 0; i < 16; i++) {
          final p = (t * (1 + i % 2) + _hash(i, 2)) % 1.0;
          final x = _hash(i, 1) * w + _wave(p, 2, i.toDouble()) * 16;
          final y = -10 + p * (h + 20);
          final rr = 5 + _hash(i, 3) * 4;
          final col = _pick(colors, i, Colors.pink);
          canvas.save();
          canvas.translate(x, y);
          canvas.rotate(2 * math.pi * (t * 3 + _hash(i, 4)));
          final rect = Rect.fromCenter(center: Offset.zero, width: rr * 1.8, height: rr);
          canvas.drawOval(rect, Paint()
            ..shader = LinearGradient(colors: [Color.lerp(col, Colors.white, 0.5)!, col]).createShader(rect));
          canvas.restore();
        }
      case 'bubbles':
        for (var i = 0; i < 16; i++) {
          final p = (t * (1 + i % 2) + _hash(i, 2)) % 1.0;
          final x = _hash(i, 1) * w + _wave(p, 2, i.toDouble()) * 10;
          final y = h + 10 - p * (h + 20);
          final rr = 4 + _hash(i, 3) * 8;
          final col = _pick(colors, i, Colors.lightBlueAccent);
          canvas.drawCircle(Offset(x, y), rr, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = col.withValues(alpha: 0.85));
          canvas.drawCircle(Offset(x - rr * 0.35, y - rr * 0.35), rr * 0.22, Paint()..color = Colors.white.withValues(alpha: 0.8));
        }
    }
  }

  @override
  bool shouldRepaint(_CoverFxPainter old) => old.effect != effect || !_sameColors(old.colors, colors);
}

/// بريق أو جمرات فوق الاسم (للأسماء «ذهب متلألئ» و«لهب»).
class NameFxPainter extends CustomPainter {
  final String effect;
  final List<Color> colors;
  final double t;
  NameFxPainter({required this.effect, required this.colors, required this.t});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (effect == 'sparkle') {
      const xs = [0.06, 0.28, 0.5, 0.72, 0.94];
      const ys = [0.2, 0.85, 0.1, 0.8, 0.3];
      for (var i = 0; i < xs.length; i++) {
        final s = h * 0.24 * math.max(0.0, _wave(t, 2, i * 1.9));
        paintSparkle(canvas, Offset(xs[i] * w, ys[i] * h), s, i.isEven ? Colors.white : _goldLight);
      }
    } else if (effect == 'fire') {
      final c2 = _pick(colors, 2, const Color(0xFFFDE047));
      for (var i = 0; i < 8; i++) {
        final p = (t * 3 + i / 8) % 1.0;
        final x = (_hash(i, 1) * 0.9 + 0.05) * w + _wave(p, 1, i.toDouble()) * 3;
        final y = h * 0.25 - p * h * 0.7;
        canvas.drawCircle(Offset(x, y), 1.6 * (1 - p) + 0.4, Paint()..color = c2.withValues(alpha: 1 - p));
      }
    }
  }

  @override
  bool shouldRepaint(NameFxPainter old) => true;
}
