import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import 'fine_look.dart';

/// شكل الأزرار من الاستوديو («الأزرار والتأثيرات»): بارز ثلاثي الأبعاد ينزل عند الضغط، أو لامع، أو منتفخ، أو محفور...
/// يُضاف لأسلوب الثيم، فيشمل كل أزرار التطبيق مهما كان لونها.
ButtonStyle withButtonFx(ButtonStyle base, {Color? outlineFill}) {
  final outlined = outlineFill != null;
  final fx = fineText('btnFx');
  final active = fx != 'flat' && (!outlined || fineOn('btnOutline'));
  final width = fine('btnBorderWidth');
  final side = width > 0 ? BorderSide(color: fineColor('btnBorder') ?? Colors.black26, width: width) : null;
  final shadow = active && (fx == 'glow' || fx == 'raised') ? fine('btnGlow') : 0.0;
  return base.copyWith(
    backgroundColor: outlined ? (active ? WidgetStatePropertyAll(outlineFill) : null) : _enabled(base.backgroundColor, fineColor('btnFace')),
    foregroundColor: outlined ? null : _enabled(base.foregroundColor, fineColor('btnInk')),
    side: side == null || outlined ? null : WidgetStatePropertyAll(side),
    elevation: shadow == 0 ? null : WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? 0 : shadow / (s.contains(WidgetState.pressed) ? 6 : 2.5)),
    shadowColor: shadow == 0 ? null : WidgetStatePropertyAll(fx == 'glow' ? fineColor('btnGlowColor') ?? base.backgroundColor?.resolve({}) : Colors.black54),
    backgroundBuilder: active || fineOn('btnHaptic') ? _background : null,
  );
}

WidgetStateProperty<Color?>? _enabled(WidgetStateProperty<Color?>? base, Color? color) =>
    color == null ? null : WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? base?.resolve(s) : color);

Widget _background(BuildContext context, Set<WidgetState> states, Widget? child) {
  final shape = Theme.of(context).filledButtonTheme.style?.shape?.resolve({});
  final radius = shape is RoundedRectangleBorder ? shape.borderRadius.resolve(Directionality.of(context)).topLeft.x : 14.0;
  return FxBox(
    pressed: states.contains(WidgetState.pressed),
    enabled: !states.contains(WidgetState.disabled),
    radius: radius,
    haptic: fineOn('btnHaptic'),
    child: child ?? const SizedBox.shrink(),
  );
}

/// يرسم التأثير فوق لون الزر نفسه، ويُنزل محتواه عند الضغط.
class FxBox extends StatefulWidget {
  final bool pressed;
  final bool enabled;
  final double radius;
  final bool haptic;
  /// تأثير محدد بدل المختار للأزرار.
  final String? fx;
  final Widget child;
  const FxBox({super.key, required this.pressed, required this.radius, required this.child, this.enabled = true, this.haptic = false, this.fx});

  @override
  State<FxBox> createState() => _FxBoxState();
}

class _FxBoxState extends State<FxBox> {
  @override
  void didUpdateWidget(FxBox old) {
    super.didUpdateWidget(old);
    if (widget.haptic && widget.enabled && widget.pressed && !old.pressed) HapticFeedback.lightImpact();
  }

  @override
  Widget build(BuildContext context) {
    final fx = widget.enabled ? widget.fx ?? fineText('btnFx') : 'flat';
    final depth = fx == 'raised' ? fine('btnDepth') : 0.0;
    final still = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: widget.pressed ? 1 : 0),
      duration: Duration(milliseconds: still ? 0 : fine('btnSpeed').round()),
      curve: Curves.easeOut,
      builder: (context, t, child) {
        final down = depth * fine('btnSink') * t;
        return CustomPaint(
          painter: FxPainter(fx: fx, t: t, depth: depth, down: down, radius: widget.radius, shine: fine('btnShine'), edge: fine('btnEdge')),
          child: Padding(padding: EdgeInsets.only(top: down, bottom: depth - down), child: child),
        );
      },
      child: widget.child,
    );
  }
}

class FxPainter extends CustomPainter {
  final String fx;
  /// 0 مرفوع، 1 مضغوط.
  final double t;
  final double depth;
  final double down;
  final double radius;
  final double shine;
  final double edge;
  const FxPainter({required this.fx, required this.t, required this.depth, required this.down, required this.radius, required this.shine, required this.edge});

  @override
  void paint(Canvas canvas, Size size) {
    if (fx == 'flat' || size.isEmpty) return;
    final all = Offset.zero & size;
    RRect round(Rect r) => RRect.fromRectAndRadius(r, Radius.circular(radius.clamp(0, r.shortestSide / 2)));
    final face = Rect.fromLTRB(0, down, size.width, (size.height - depth + down).clamp(down, size.height));
    Paint wash(List<Color> colors, [List<double>? stops, Alignment from = Alignment.topCenter, Alignment to = Alignment.bottomCenter]) =>
        Paint()..shader = LinearGradient(begin: from, end: to, colors: colors, stops: stops).createShader(face);
    Color white(double a) => Colors.white.withValues(alpha: a.clamp(0, 1));
    Color black(double a) => Colors.black.withValues(alpha: a.clamp(0, 1));
    final lit = shine * (1 - 0.6 * t);
    switch (fx) {
      case 'raised':
        // حافة الزر الجانبية: ما حول وجهه بلون أغمق.
        canvas.drawPath(Path.combine(PathOperation.difference, Path()..addRRect(round(all)), Path()..addRRect(round(face))), Paint()..color = black(edge));
        canvas.drawRRect(round(face), wash([white(lit), white(0), black(shine * 0.4)], const [0, 0.55, 1]));
        canvas.drawRRect(round(face.deflate(0.6)), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.center, colors: [white(lit * 1.6), white(0)]).createShader(face));
      case 'glossy':
        canvas.drawRRect(round(face), wash([white(lit * 1.5), white(lit * 0.5), white(0), black(shine * 0.3)], const [0, 0.48, 0.5, 1]));
      case 'soft':
        canvas.drawRRect(
            round(face),
            t < 0.5
                ? wash([white(shine), white(0), black(edge * 0.6)], const [0, 0.5, 1], Alignment.topRight, Alignment.bottomLeft)
                : wash([black(edge * 0.6), white(0), white(shine)], const [0, 0.5, 1], Alignment.topRight, Alignment.bottomLeft));
      case 'sunken':
        canvas.drawRRect(round(face), wash([black(edge * (0.7 + 0.3 * t)), black(0), white(shine * 0.5)], const [0, 0.45, 1]));
      case 'gradient':
        canvas.drawRRect(round(face), wash([white(lit * 1.3), black(edge * 0.7)], null, Alignment.centerRight, Alignment.centerLeft));
    }
  }

  @override
  bool shouldRepaint(FxPainter old) =>
      old.fx != fx || old.t != t || old.depth != depth || old.down != down || old.radius != radius || old.shine != shine || old.edge != edge;
}
