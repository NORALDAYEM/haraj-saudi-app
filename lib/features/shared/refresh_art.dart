import 'dart:math' as math;

import 'package:flutter/material.dart';

const _red = Color(0xFFE53935), _orange = Color(0xFFFB8C00), _yellow = Color(0xFFFFCA28), _green = Color(0xFF43A047);
const _cyan = Color(0xFF00ACC1), _blue = Color(0xFF1E88E5), _violet = Color(0xFF8E24AA), _pink = Color(0xFFEC407A);
const _dark = Color(0xFF263238), _wood = Color(0xFF8D5524), _woodDark = Color(0xFF5D3516), _gold = Color(0xFFFFB300);
const _rainbow = [_red, _orange, _yellow, _green, _cyan, _blue, _violet, _pink];

/// رسومات ملونة متحركة للسحب للتحديث. [t] من 0 إلى 1 دورة كاملة تعود لبدايتها، والإحداثيات من -1 إلى 1.
/// [main] لون اختارته الإدارة يحل محل اللون الرئيسي للرسمة، أو null لألوانها الأصلية.
class RefreshArt extends CustomPainter {
  final String kind;
  final double t;
  final Color? main;
  const RefreshArt(this.kind, this.t, this.main);

  static const _full = 2 * math.pi;
  double get _wave => math.sin(t * _full);

  @override
  void paint(Canvas canvas, Size size) {
    // هامش يُبقي الأطراف المتحركة داخل المساحة.
    final r = size.shortestSide / 2 * 0.9;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(r);
    _draw(canvas);
    canvas.restore();
  }

  // ───── أدوات الرسم ─────
  static Paint _fill(Color c) => Paint()..color = c;
  static Paint _line(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static Paint _shade(Color c, Rect area) => Paint()
    ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(c, Colors.white, 0.35)!, c, Color.lerp(c, Colors.black, 0.25)!]).createShader(area);
  static RRect _box(double l, double top, double r, double b, double corner) => RRect.fromLTRBR(l, top, r, b, Radius.circular(corner));
  static Path _poly(List<Offset> points) => Path()..addPolygon(points, true);
  static Offset _at(double angle, double far) => Offset(math.cos(angle), math.sin(angle)) * far;
  static Path _starPath(Offset c, double far, [double near = 0.45]) => _poly([for (var i = 0; i < 10; i++) c + _at(-math.pi / 2 + i * math.pi / 5, i.isEven ? far : far * near)]);
  static Path _heartPath(Offset c, double s) => Path()
    ..moveTo(c.dx, c.dy + 0.8 * s)
    ..cubicTo(c.dx - 1.5 * s, c.dy - 0.2 * s, c.dx - 0.75 * s, c.dy - 1.15 * s, c.dx, c.dy - 0.4 * s)
    ..cubicTo(c.dx + 0.75 * s, c.dy - 1.15 * s, c.dx + 1.5 * s, c.dy - 0.2 * s, c.dx, c.dy + 0.8 * s);

  void _wheel(Canvas k, Offset c, double r) {
    k.drawCircle(c, r, _fill(_dark));
    k.drawCircle(c, r * 0.55, _fill(const Color(0xFFCFD8DC)));
    for (var i = 0; i < 3; i++) {
      final a = t * _full * 2 + i * math.pi / 3;
      k.drawLine(c - _at(a, r * 0.5), c + _at(a, r * 0.5), _line(_dark, r * 0.12));
    }
  }

  /// طريق تجري خطوطه للخلف.
  void _road(Canvas k, double y) {
    k.save();
    k.clipRect(Rect.fromLTRB(-0.95, y - 0.1, 0.95, y + 0.1));
    for (var i = -1; i < 4; i++) {
      final x = -0.95 + (i + 1 - (t * 2) % 1) * 0.6;
      k.drawLine(Offset(x, y), Offset(x + 0.3, y), _line(const Color(0xFF90A4AE), 0.07));
    }
    k.restore();
  }

  void _twinkle(Canvas k, Offset c, double phase, Color color) =>
      k.drawPath(_starPath(c, 0.16 * (0.35 + 0.65 * math.sin((t + phase) * _full).abs()), 0.3), _fill(color));

  void _draw(Canvas k) {
    final area = Rect.fromCircle(center: Offset.zero, radius: 1);
    switch (kind) {
      case 'dots':
        for (var i = 0; i < 4; i++) {
          final up = math.max(0.0, math.sin((t - i * 0.12) * _full));
          final x = (i - 1.5) * 0.46;
          k.drawOval(Rect.fromCenter(center: Offset(x, 0.66), width: 0.34 * (1 - up * 0.5), height: 0.09), _fill(Colors.black.withValues(alpha: 0.14)));
          final ball = Rect.fromCenter(center: Offset(x, 0.44 - up * 0.85), width: 0.38, height: 0.38 + (up > 0 && up < 0.35 ? 0.06 : 0));
          k.drawOval(ball, _shade(i == 0 ? main ?? _red : const [_red, _yellow, _green, _blue][i], ball));
        }
      case 'bars':
        for (var i = 0; i < 6; i++) {
          final h = 0.5 + 0.36 * math.sin((t - i * 0.11) * _full);
          final bar = Rect.fromLTRB(-0.86 + i * 0.3, -h, -0.86 + i * 0.3 + 0.21, h);
          k.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(0.1)), _shade(main ?? _rainbow[i], bar));
        }
      case 'orbit':
        k.drawCircle(Offset.zero, 0.42 + 0.04 * _wave, _fill(_yellow.withValues(alpha: 0.3)));
        k.drawCircle(Offset.zero, 0.32, Paint()..shader = RadialGradient(colors: [const Color(0xFFFFF59D), main ?? _orange]).createShader(Rect.fromCircle(center: Offset.zero, radius: 0.32)));
        for (final (far, speed, dot, color) in const [(0.56, 3, 0.1, _pink), (0.74, 2, 0.13, _blue), (0.9, 1, 0.1, _green)]) {
          k.drawCircle(Offset.zero, far, _line(color.withValues(alpha: 0.25), 0.03));
          k.drawCircle(_at(t * _full * speed, far), dot, _fill(color));
        }
        final saturn = _at(t * _full * 2, 0.74);
        k.drawOval(Rect.fromCenter(center: saturn, width: 0.42, height: 0.12), _line(_yellow, 0.035));
      case 'ripple':
        for (var i = 0; i < 4; i++) {
          final x = (t + i / 4) % 1;
          k.drawCircle(Offset.zero, x * 0.95, _line((main ?? const [_pink, _orange, _cyan, _violet][i]).withValues(alpha: 1 - x), 0.13));
        }
        k.drawPath(_heartPath(Offset.zero, 0.18), _fill(main ?? _pink));
      case 'petals':
        k.save();
        k.rotate(t * _full / 4);
        for (var i = 0; i < 8; i++) {
          k.save();
          k.rotate(i * math.pi / 4);
          final far = 0.62 + 0.07 * math.sin((t - i / 8) * _full);
          k.drawOval(Rect.fromCenter(center: Offset(0, -far), width: 0.36, height: 0.58), _fill((main ?? _rainbow[i % 2 == 0 ? 7 : 6]).withValues(alpha: i.isEven ? 0.95 : 0.8)));
          k.restore();
        }
        k.restore();
        k.drawCircle(Offset.zero, 0.27, Paint()..shader = const RadialGradient(colors: [Color(0xFFFFF176), _orange]).createShader(Rect.fromCircle(center: Offset.zero, radius: 0.27)));
      case 'hourglass':
        k.save();
        final sand = math.min(1.0, t / 0.75);
        k.rotate(t <= 0.75 ? 0 : Curves.easeInOut.transform((t - 0.75) * 4) * math.pi);
        final glass = _poly(const [Offset(-0.5, -0.7), Offset(0.5, -0.7), Offset(0.06, 0), Offset(0.5, 0.7), Offset(-0.5, 0.7), Offset(-0.06, 0)]);
        k.drawPath(glass, _fill(const Color(0xFFB3E5FC)));
        k.save();
        k.clipPath(glass);
        k.drawRect(Rect.fromLTRB(-0.6, -0.62 * (1 - sand), 0.6, 0), _fill(main ?? _gold));
        k.drawRect(Rect.fromLTRB(-0.6, 0.7 - 0.62 * sand, 0.6, 0.7), _fill(main ?? _gold));
        if (sand < 1) k.drawLine(Offset.zero, const Offset(0, 0.68), _line(main ?? _gold, 0.06));
        k.restore();
        k.drawPath(glass, _line(const Color(0xFF4FC3F7), 0.05));
        for (final y in const [-0.78, 0.78]) {
          k.drawRRect(_box(-0.62, y - 0.1, 0.62, y + 0.1, 0.08), _shade(_wood, Rect.fromLTRB(-0.62, y - 0.1, 0.62, y + 0.1)));
        }
        k.restore();
      case 'infinity':
        Offset point(double a) => Offset(math.sin(a) * 0.88, math.sin(a) * math.cos(a) * 0.95);
        for (var i = 0; i < 64; i++) {
          k.drawLine(point(i / 64 * _full), point((i + 1) / 64 * _full), _line((main ?? HSVColor.fromAHSV(1, (i / 64 * 360 + t * 360) % 360, 0.7, 0.95).toColor()).withValues(alpha: 0.45), 0.13));
        }
        for (var i = 7; i >= 0; i--) {
          k.drawCircle(point((t - i * 0.018) * _full), 0.19 - i * 0.017, _fill((i == 0 ? Colors.white : main ?? HSVColor.fromAHSV(1, i * 40.0, 0.75, 0.95).toColor()).withValues(alpha: 1 - i * 0.1)));
        }
        k.drawCircle(point(t * _full), 0.19, _line(main ?? _violet, 0.06));
      case 'squares':
        const corners = [Offset(-1, -1), Offset(1, -1), Offset(1, 1), Offset(-1, 1)];
        for (var i = 0; i < 4; i++) {
          final x = t * 4 + i, step = Curves.easeInOut.transform(x % 1);
          final o = Offset.lerp(corners[x.floor() % 4], corners[(x.floor() + 1) % 4], step)! * 0.43;
          final cell = Rect.fromCenter(center: o, width: 0.62, height: 0.62);
          k.drawRRect(RRect.fromRectAndRadius(cell, const Radius.circular(0.16)), _shade(i == 0 ? main ?? _red : const [_red, _yellow, _blue, _green][i], cell));
        }
      case 'gavel':
        // يرتفع ببطء ثم يضرب، ومع الضربة شرر.
        final lift = t < 0.6 ? Curves.easeInOut.transform(t / 0.6) : t < 0.72 ? 1 - Curves.easeIn.transform((t - 0.6) / 0.12) : 0.0;
        if (t > 0.7 && t < 0.95) {
          final far = (t - 0.7) / 0.25;
          for (var i = 0; i < 5; i++) {
            final a = math.pi + i * math.pi / 4;
            k.drawLine(const Offset(-0.36, 0.5) + _at(a, 0.3 + far * 0.2), const Offset(-0.36, 0.5) + _at(a, 0.38 + far * 0.3), _line([_yellow, _orange, _red, _orange, _yellow][i].withValues(alpha: 1 - far), 0.07));
          }
        }
        k.drawRRect(_box(-0.82, 0.62, 0.1, 0.84, 0.08), _shade(_woodDark, const Rect.fromLTRB(-0.82, 0.62, 0.1, 0.84)));
        k.drawRRect(_box(-0.68, 0.5, -0.04, 0.66, 0.06), _fill(_gold));
        k.save();
        k.translate(0.8, 0.35);
        k.rotate(lift * 0.75);
        k.drawRRect(_box(-1.05, -0.09, 0.06, 0.09, 0.09), _shade(_wood, const Rect.fromLTRB(-1.05, -0.09, 0.06, 0.09)));
        k.drawRRect(_box(-1.4, -0.44, -0.92, 0.14, 0.08), _shade(main ?? const Color(0xFFA0602B), const Rect.fromLTRB(-1.4, -0.44, -0.92, 0.14)));
        k.drawRect(const Rect.fromLTRB(-1.4, -0.33, -0.92, -0.25), _fill(_gold));
        k.drawRect(const Rect.fromLTRB(-1.4, -0.05, -0.92, 0.03), _fill(_gold));
        k.restore();
      case 'car':
        _road(k, 0.78);
        k.save();
        k.translate(0, 0.03 * math.sin(t * _full * 3));
        final body = Path()
          ..moveTo(-0.92, 0.45)
          ..lineTo(-0.92, 0.1)
          ..quadraticBezierTo(-0.9, -0.02, -0.6, -0.04)
          ..lineTo(-0.36, -0.42)
          ..quadraticBezierTo(-0.3, -0.5, -0.18, -0.5)
          ..lineTo(0.22, -0.5)
          ..quadraticBezierTo(0.34, -0.5, 0.42, -0.4)
          ..lineTo(0.64, -0.04)
          ..quadraticBezierTo(0.92, 0, 0.94, 0.16)
          ..lineTo(0.94, 0.45)
          ..close();
        k.drawPath(body, _shade(main ?? _red, const Rect.fromLTRB(-0.92, -0.5, 0.94, 0.45)));
        k.drawPath(_poly(const [Offset(-0.42, -0.06), Offset(-0.22, -0.38), Offset(-0.02, -0.38), Offset(-0.02, -0.06)]), _fill(const Color(0xFFB3E5FC)));
        k.drawPath(_poly(const [Offset(0.07, -0.06), Offset(0.07, -0.38), Offset(0.24, -0.38), Offset(0.46, -0.06)]), _fill(const Color(0xFFB3E5FC)));
        k.drawCircle(const Offset(0.85, 0.16), 0.08, _fill(const Color(0xFFFFF59D)));
        k.drawRRect(_box(-0.93, 0.1, -0.84, 0.24, 0.03), _fill(_orange));
        k.restore();
        _wheel(k, const Offset(-0.5, 0.46), 0.23);
        _wheel(k, const Offset(0.52, 0.46), 0.23);
      case 'moto':
        _road(k, 0.82);
        for (var i = 0; i < 3; i++) {
          final x = (t * 2 + i / 3) % 1;
          k.drawLine(Offset(-0.7 - x * 0.25, -0.05 + i * 0.2), Offset(-0.85 - x * 0.1, -0.05 + i * 0.2), _line(_cyan.withValues(alpha: 1 - x), 0.05));
        }
        k.save();
        k.translate(0, 0.03 * math.sin(t * _full * 3));
        k.drawLine(const Offset(0.6, 0.5), const Offset(0.4, -0.42), _line(_dark, 0.09));
        k.drawLine(const Offset(0.4, -0.42), const Offset(0.22, -0.48), _line(_dark, 0.09));
        final frame = Path()
          ..moveTo(-0.72, 0.4)
          ..quadraticBezierTo(-0.7, 0.05, -0.35, 0.05)
          ..lineTo(-0.08, 0.05)
          ..quadraticBezierTo(0, 0.34, 0.2, 0.34)
          ..lineTo(0.4, -0.12)
          ..lineTo(0.54, 0.02)
          ..lineTo(0.36, 0.5)
          ..lineTo(-0.3, 0.5)
          ..close();
        k.drawPath(frame, _shade(main ?? _orange, const Rect.fromLTRB(-0.72, -0.12, 0.54, 0.5)));
        k.drawRRect(_box(-0.42, -0.05, 0, 0.07, 0.06), _fill(_dark));
        k.drawRRect(_box(-0.84, -0.6, -0.36, -0.06, 0.07), _shade(_green, const Rect.fromLTRB(-0.84, -0.6, -0.36, -0.06)));
        k.drawPath(_heartPath(const Offset(-0.6, -0.32), 0.12), _fill(Colors.white));
        k.drawCircle(const Offset(0.5, -0.22), 0.08, _fill(const Color(0xFFFFF59D)));
        k.restore();
        _wheel(k, const Offset(-0.48, 0.54), 0.2);
        _wheel(k, const Offset(0.62, 0.54), 0.2);
      case 'cart':
        // ثلاث سلع تقفز إلى السلة.
        k.save();
        k.clipRect(const Rect.fromLTRB(-1, -1, 1, 0.24));
        for (var i = 0; i < 3; i++) {
          final x = (t + i / 3) % 1;
          final o = Offset(0.02 + (i - 1) * 0.32, -0.95 + Curves.bounceOut.transform(math.min(1, x * 1.6)) * 0.92);
          final item = Rect.fromCenter(center: o, width: 0.28, height: 0.28);
          final paint = _shade(const [_red, _yellow, _violet][i], item);
          i == 1 ? k.drawOval(item, paint) : k.drawRRect(RRect.fromRectAndRadius(item, const Radius.circular(0.06)), paint);
        }
        k.restore();
        k.drawPath(Path()..moveTo(-0.92, -0.46)..lineTo(-0.7, -0.46)..lineTo(-0.46, 0.38)..lineTo(0.62, 0.38), _line(_dark, 0.09));
        final basket = _poly(const [Offset(-0.66, -0.2), Offset(0.88, -0.2), Offset(0.66, 0.24), Offset(-0.52, 0.24)]);
        k.drawPath(basket, _shade(main ?? _blue, const Rect.fromLTRB(-0.66, -0.2, 0.88, 0.24)));
        for (var i = 0; i < 4; i++) {
          k.drawLine(Offset(-0.34 + i * 0.3, -0.1), Offset(-0.28 + i * 0.26, 0.16), _line(Colors.white70, 0.05));
        }
        _wheel(k, const Offset(-0.3, 0.64), 0.16);
        _wheel(k, const Offset(0.48, 0.64), 0.16);
      case 'coin':
        final turn = math.cos(t * _full);
        k.drawOval(Rect.fromCenter(center: const Offset(0, 0.9), width: 0.5 + turn.abs() * 0.5, height: 0.1), _fill(Colors.black.withValues(alpha: 0.14)));
        k.save();
        k.translate(0, -0.05 - 0.06 * math.sin(t * _full * 2));
        final wide = math.max(0.08, turn.abs());
        k.save();
        k.translate(turn >= 0 ? 0.07 : -0.07, 0);
        k.scale(wide, 1);
        k.drawCircle(Offset.zero, 0.78, _fill(const Color(0xFFB26A00)));
        k.restore();
        k.scale(wide, 1);
        k.drawCircle(Offset.zero, 0.78, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: main == null ? const [Color(0xFFFFF59D), _gold, Color(0xFFE08600)] : [Colors.white, main!, main!]).createShader(area));
        k.drawCircle(Offset.zero, 0.6, _line(const Color(0xFFFFF8E1), 0.06));
        k.drawPath(_starPath(Offset.zero, 0.42, 0.48), _fill(const Color(0xFFFFF8E1)));
        k.restore();
        _twinkle(k, const Offset(0.72, -0.7), 0, _orange);
        _twinkle(k, const Offset(-0.78, -0.5), 0.25, _yellow);
      case 'star':
        k.save();
        k.rotate(_wave * 0.3);
        k.scale(0.92 + 0.08 * math.cos(t * _full * 2));
        k.drawPath(_starPath(Offset.zero, 0.82, 0.5), _line(main ?? _orange, 0.16));
        k.drawPath(_starPath(Offset.zero, 0.82, 0.5), _shade(main ?? _yellow, area));
        k.drawCircle(const Offset(-0.17, -0.04), 0.065, _fill(_dark));
        k.drawCircle(const Offset(0.17, -0.04), 0.065, _fill(_dark));
        k.drawArc(Rect.fromCenter(center: const Offset(0, 0.1), width: 0.3, height: 0.24), 0.2, math.pi - 0.4, false, _line(_dark, 0.055));
        k.drawCircle(const Offset(-0.31, 0.1), 0.06, _fill(_pink.withValues(alpha: 0.6)));
        k.drawCircle(const Offset(0.31, 0.1), 0.06, _fill(_pink.withValues(alpha: 0.6)));
        k.restore();
        _twinkle(k, const Offset(0.82, -0.72), 0, _cyan);
        _twinkle(k, const Offset(-0.82, 0.72), 0.25, _pink);
      case 'heart':
        for (var i = 0; i < 3; i++) {
          final x = (t + i / 3) % 1;
          k.drawPath(_heartPath(Offset((i - 1) * 0.6 + 0.08 * math.sin(x * _full), 0.1 - x * 0.95), 0.13), _fill(const [_orange, _violet, _cyan][i].withValues(alpha: math.sin(x * math.pi))));
        }
        final beat = 0.6 + 0.08 * math.max(0.0, math.sin(t * _full * 2));
        k.drawPath(_heartPath(const Offset(0, 0.22), beat), _shade(main ?? _pink, const Rect.fromLTRB(-0.8, -0.5, 0.8, 0.8)));
        k.drawOval(Rect.fromCenter(center: Offset(-0.36 * beat / 0.6, -0.08), width: 0.2, height: 0.13), _fill(Colors.white60));
      case 'bell':
        for (final side in const [-1.0, 1.0]) {
          final on = (side * _wave).clamp(0.0, 1.0);
          k.drawArc(Rect.fromCenter(center: Offset(side * 0.55, -0.1), width: 0.6, height: 0.8), side > 0 ? -0.7 : math.pi - 0.7, 1.4, false, _line(_cyan.withValues(alpha: on), 0.08));
        }
        k.save();
        k.translate(0, -0.75);
        k.rotate(_wave * 0.35);
        k.drawCircle(Offset(-_wave * 0.16, 1.36), 0.15, _fill(_red));
        final bell = Path()
          ..moveTo(-0.62, 1.22)
          ..quadraticBezierTo(-0.42, 1, -0.42, 0.6)
          ..cubicTo(-0.42, -0.05, 0.42, -0.05, 0.42, 0.6)
          ..quadraticBezierTo(0.42, 1, 0.62, 1.22)
          ..close();
        k.drawCircle(const Offset(0, 0.08), 0.1, _fill(const Color(0xFFE08600)));
        k.drawPath(bell, _shade(main ?? _yellow, const Rect.fromLTRB(-0.62, 0, 0.62, 1.22)));
        k.drawRRect(_box(-0.68, 1.16, 0.68, 1.3, 0.07), _fill(const Color(0xFFE08600)));
        k.drawLine(const Offset(-0.24, 0.5), const Offset(-0.26, 0.85), _line(Colors.white70, 0.08));
        k.restore();
      case 'rocket':
        for (var i = 0; i < 5; i++) {
          final y = ((t * 2 + i * 0.37) % 1) * 2 - 1;
          final x = const [-0.8, 0.75, -0.55, 0.6, -0.9][i];
          k.drawLine(Offset(x, y - 0.1), Offset(x, y + 0.06), _line(const [_cyan, _yellow, _pink, _violet, _orange][i].withValues(alpha: 1 - y.abs()), 0.06));
        }
        k.save();
        k.translate(0.03 * math.sin(t * _full * 4), -0.12 + 0.05 * _wave);
        final flame = 0.42 + 0.14 * math.sin(t * _full * 5);
        k.drawPath(_poly([const Offset(-0.2, 0.5), const Offset(0.2, 0.5), Offset(0, 0.55 + flame)]), _fill(_orange));
        k.drawPath(_poly([const Offset(-0.11, 0.5), const Offset(0.11, 0.5), Offset(0, 0.5 + flame * 0.6)]), _fill(_yellow));
        k.drawPath(_poly(const [Offset(-0.28, 0.08), Offset(-0.6, 0.56), Offset(-0.24, 0.46)]), _fill(_blue));
        k.drawPath(_poly(const [Offset(0.28, 0.08), Offset(0.6, 0.56), Offset(0.24, 0.46)]), _fill(_blue));
        final hull = Path()
          ..moveTo(0, -0.86)
          ..cubicTo(0.42, -0.5, 0.36, 0.2, 0.22, 0.52)
          ..lineTo(-0.22, 0.52)
          ..cubicTo(-0.36, 0.2, -0.42, -0.5, 0, -0.86);
        k.drawPath(hull, _shade(const Color(0xFFECEFF1), const Rect.fromLTRB(-0.4, -0.86, 0.4, 0.52)));
        k.save();
        k.clipPath(hull);
        k.drawRect(const Rect.fromLTRB(-0.5, -0.9, 0.5, -0.45), _fill(main ?? _red));
        k.drawRect(const Rect.fromLTRB(-0.5, 0.36, 0.5, 0.6), _fill(main ?? _red));
        k.restore();
        k.drawCircle(const Offset(0, -0.14), 0.19, _fill(_dark));
        k.drawCircle(const Offset(0, -0.14), 0.13, _fill(const Color(0xFF4FC3F7)));
        k.restore();
      case 'store':
        k.drawRRect(_box(-0.72, -0.3, 0.72, 0.8, 0.06), _shade(const Color(0xFFFFE0B2), const Rect.fromLTRB(-0.72, -0.3, 0.72, 0.8)));
        k.drawRRect(_box(-0.56, 0.12, 0.04, 0.54, 0.05), _fill(Color.lerp(const Color(0xFF81D4FA), const Color(0xFFFFF59D), (_wave + 1) / 2)!));
        k.drawRRect(_box(0.18, 0.1, 0.56, 0.8, 0.05), _fill(_wood));
        k.drawCircle(const Offset(0.27, 0.46), 0.045, _fill(_gold));
        for (var i = 0; i < 6; i++) {
          final l = -0.9 + i * 0.3, drop = 0.03 * math.sin((t * 2 - i / 6) * _full);
          k.drawPath(
              Path()
                ..moveTo(l * 0.82, -0.8)
                ..lineTo((l + 0.3) * 0.82, -0.8)
                ..lineTo(l + 0.3, -0.24 + drop)
                ..arcToPoint(Offset(l, -0.24 + drop), radius: const Radius.circular(0.15))
                ..close(),
              _fill(i.isEven ? main ?? _red : Colors.white));
        }
        k.drawRRect(_box(-0.8, -0.88, 0.8, -0.74, 0.05), _fill(main ?? _red));
      case 'coffee':
        for (var i = 0; i < 3; i++) {
          final x = (t + i / 3) % 1;
          final o = Offset(0.62 + (i - 1) * 0.1, -0.34 - x * 0.5);
          k.drawArc(Rect.fromCenter(center: o, width: 0.14, height: 0.24), i.isEven ? -1.4 : 1.7, 2.8, false, _line(const Color(0xFF90A4AE).withValues(alpha: math.sin(x * math.pi)), 0.06));
        }
        // دلة تميل لتصب في الفنجان.
        k.save();
        k.translate(-0.25, 0.1);
        k.rotate(0.1 + 0.1 * _wave);
        k.drawArc(const Rect.fromLTRB(-0.68, -0.42, -0.12, 0.4), math.pi / 2, math.pi, false, _line(_wood, 0.11));
        k.drawPath(Path()..moveTo(0.18, -0.3)..quadraticBezierTo(0.56, -0.5, 0.72, -0.34)..quadraticBezierTo(0.5, -0.24, 0.24, 0.05), _fill(const Color(0xFFE08600)));
        final pot = Path()
          ..moveTo(-0.2, -0.4)
          ..lineTo(0.2, -0.4)
          ..cubicTo(0.14, -0.1, 0.5, 0.2, 0.36, 0.62)
          ..lineTo(-0.36, 0.62)
          ..cubicTo(-0.5, 0.2, -0.14, -0.1, -0.2, -0.4);
        k.drawPath(pot, _shade(main ?? _gold, const Rect.fromLTRB(-0.5, -0.4, 0.5, 0.62)));
        k.drawPath(_poly(const [Offset(-0.24, -0.4), Offset(0.24, -0.4), Offset(0, -0.8)]), _shade(main ?? _gold, const Rect.fromLTRB(-0.24, -0.8, 0.24, -0.4)));
        k.drawCircle(const Offset(0, -0.84), 0.07, _fill(_red));
        for (var i = -1; i < 2; i++) {
          k.drawPath(_starPath(Offset(i * 0.22, 0.34), 0.09), _fill(_red));
        }
        k.restore();
        k.drawPath(Path()..moveTo(0.4, 0.28)..lineTo(0.86, 0.28)..quadraticBezierTo(0.82, 0.74, 0.63, 0.74)..quadraticBezierTo(0.44, 0.74, 0.4, 0.28), _shade(Colors.white, const Rect.fromLTRB(0.4, 0.28, 0.86, 0.74)));
        k.drawOval(const Rect.fromLTRB(0.4, 0.22, 0.86, 0.34), _fill(_wood));
        k.drawLine(const Offset(0.47, 0.5), const Offset(0.79, 0.5), _line(_green, 0.05));
      case 'moon':
        k.drawCircle(Offset.zero, 0.95, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1A237E), Color(0xFF7B1FA2)]).createShader(area));
        k.save();
        k.rotate(_wave * 0.18);
        final crescent = Path.combine(PathOperation.difference, Path()..addOval(Rect.fromCircle(center: const Offset(-0.06, 0.04), radius: 0.56)), Path()..addOval(Rect.fromCircle(center: const Offset(0.2, -0.08), radius: 0.47)));
        k.drawPath(crescent, _shade(main ?? _yellow, const Rect.fromLTRB(-0.62, -0.52, 0.5, 0.6)));
        k.restore();
        _twinkle(k, const Offset(0.28, -0.1), 0, Colors.white);
        _twinkle(k, const Offset(0.56, -0.46), 0.17, _yellow);
        _twinkle(k, const Offset(0.5, 0.42), 0.33, const Color(0xFF80DEEA));
        _twinkle(k, const Offset(-0.5, -0.58), 0.4, const Color(0xFFF8BBD0));
      case 'balloon':
        for (final (x, y, speed) in const [(-0.7, 0.45, 1), (0.6, -0.5, 1)]) {
          final o = Offset(((x + 1 + t * 2 * speed) % 2) - 1, y);
          final cloud = _fill(const Color(0xFFB3E5FC).withValues(alpha: 1 - o.dx.abs()));
          k.drawOval(Rect.fromCenter(center: o, width: 0.5, height: 0.18), cloud);
          k.drawCircle(o + const Offset(0.03, -0.08), 0.13, cloud);
        }
        k.save();
        k.translate(0, 0.07 * _wave);
        k.rotate(0.06 * math.cos(t * _full));
        k.drawLine(const Offset(-0.3, 0.22), const Offset(-0.15, 0.58), _line(_wood, 0.04));
        k.drawLine(const Offset(0.3, 0.22), const Offset(0.15, 0.58), _line(_wood, 0.04));
        final envelope = Path()
          ..moveTo(-0.24, 0.34)
          ..cubicTo(-1.1, -0.3, -0.6, -0.92, 0, -0.92)
          ..cubicTo(0.6, -0.92, 1.1, -0.3, 0.24, 0.34)
          ..close();
        k.save();
        k.clipPath(envelope);
        for (var i = 0; i < 5; i++) {
          k.drawRect(Rect.fromLTRB(-0.75 + i * 0.3, -1, -0.45 + i * 0.3, 0.4), _fill([_red, _yellow, main ?? _blue, _yellow, _red][i]));
        }
        k.drawOval(const Rect.fromLTRB(-0.5, -0.8, -0.2, -0.4), _fill(Colors.white30));
        k.restore();
        k.drawRRect(_box(-0.2, 0.56, 0.2, 0.86, 0.06), _shade(_wood, const Rect.fromLTRB(-0.2, 0.56, 0.2, 0.86)));
        k.restore();
      case 'gift':
        // تهتز وهي مغلقة، ثم يرتفع الغطاء وتطير منه القصاصات.
        final open = math.max(0.0, math.sin(t * _full));
        final shake = math.max(0.0, -math.sin(t * _full)) * math.sin(t * _full * 6);
        k.save();
        k.translate(0, 0.8);
        k.rotate(shake * 0.1);
        k.translate(0, -0.8);
        for (var i = 0; i < 7; i++) {
          final a = -math.pi / 2 + (i - 3) * 0.3;
          final o = const Offset(0, -0.05) + _at(a, 0.2 + open * 0.75);
          final paint = _fill(_rainbow[i].withValues(alpha: open));
          i.isEven ? k.drawCircle(o, 0.07, paint) : k.drawPath(_starPath(o, 0.11), paint);
        }
        k.drawRRect(_box(-0.6, 0, 0.6, 0.82, 0.07), _shade(main ?? _violet, const Rect.fromLTRB(-0.6, 0, 0.6, 0.82)));
        k.drawRect(const Rect.fromLTRB(-0.11, 0, 0.11, 0.82), _fill(_yellow));
        k.save();
        k.translate(0, -open * 0.3);
        k.rotate(-open * 0.18);
        k.drawRRect(_box(-0.7, -0.2, 0.7, 0.06, 0.06), _shade(main ?? _violet, const Rect.fromLTRB(-0.7, -0.2, 0.7, 0.06)));
        k.drawRect(const Rect.fromLTRB(-0.11, -0.2, 0.11, 0.06), _fill(_yellow));
        k.drawOval(const Rect.fromLTRB(-0.4, -0.46, -0.02, -0.18), _line(_yellow, 0.09));
        k.drawOval(const Rect.fromLTRB(0.02, -0.46, 0.4, -0.18), _line(_yellow, 0.09));
        k.restore();
        k.restore();
      case 'palm':
        k.drawCircle(const Offset(0.45, -0.45), 0.24 + 0.03 * _wave, _fill(_orange));
        k.drawOval(const Rect.fromLTRB(-0.9, 0.62, 0.9, 1), _fill(const Color(0xFFFFD180)));
        k.drawPath(Path()..moveTo(-0.12, 0.78)..quadraticBezierTo(-0.2, 0.2, 0.02 * _wave, -0.3), _line(_wood, 0.15));
        k.save();
        k.translate(0.02 * _wave, -0.32);
        k.rotate(_wave * 0.08);
        for (var i = 0; i < 7; i++) {
          final a = math.pi * (1.12 - i * 0.207);
          final tip = Offset(math.cos(a) * 0.78, -math.sin(a) * 0.45 + 0.22 + 0.03 * math.sin((t + i / 7) * _full));
          final mid = Offset(math.cos(a) * 0.42, -math.sin(a) * 0.5 - 0.12);
          k.drawPath(Path()..moveTo(0, 0)..quadraticBezierTo(mid.dx, mid.dy, tip.dx, tip.dy)..quadraticBezierTo(mid.dx * 0.8, mid.dy + 0.2, 0, 0.06)..close(), _fill(i.isEven ? main ?? _green : const Color(0xFF66BB6A)));
        }
        for (final x in const [-0.12, 0.02, 0.14]) {
          k.drawCircle(Offset(x, 0.12), 0.08, _fill(const Color(0xFFBF5B16)));
        }
        k.restore();
      case 'rainbow':
        // تُرسم الأقواس ثم تنسحب من بدايتها.
        for (var i = 0; i < 6; i++) {
          final x = (t * 1.3 - i * 0.05).clamp(0.0, 1.0);
          final from = Curves.easeInOut.transform(((x - 0.5) * 2).clamp(0.0, 1.0)), to = Curves.easeInOut.transform((x * 2).clamp(0.0, 1.0));
          if (to > from) k.drawArc(Rect.fromCircle(center: const Offset(0, 0.4), radius: 0.88 - i * 0.12), math.pi * (1 + from), math.pi * (to - from), false, _line(_rainbow[i], 0.105));
        }
        for (final x in const [-0.62, 0.62]) {
          final o = Offset(x + 0.04 * _wave, 0.5);
          final cloud = _fill(const Color(0xFFB3E5FC));
          k.drawOval(Rect.fromCenter(center: o, width: 0.66, height: 0.26), cloud);
          k.drawCircle(o + const Offset(-0.06, -0.12), 0.17, cloud);
          k.drawCircle(o + const Offset(0.14, -0.06), 0.12, cloud);
        }
      default:
        k.drawCircle(Offset.zero, 0.78, _line(const Color(0x22000000), 0.2));
        k.save();
        k.rotate(t * _full);
        k.drawArc(
            Rect.fromCircle(center: Offset.zero, radius: 0.78),
            0.15,
            math.pi * 1.5,
            false,
            _line(Colors.black, 0.2)
              ..shader = SweepGradient(colors: main == null ? const [_blue, _cyan, _green, _yellow, _orange, _pink, _violet, _blue] : [main!.withValues(alpha: 0.1), main!, main!]).createShader(area));
        k.restore();
    }
  }

  @override
  bool shouldRepaint(RefreshArt old) => old.t != t || old.kind != kind || old.main != main;
}
