import 'dart:math' as math;

import '../../core/remote_control.dart';
import '../../core/ui_text.dart';
import '../../theme/app_theme.dart';

/// السحب للتحديث في كل صفحات التطبيق: كرة أرضية صغيرة تدور أثناء التحديث.
/// الشكل والحجم من الإدارة (`refresh.style` و`refresh.size`).
class AppRefresh extends StatefulWidget {
  final RefreshCallback onRefresh;
  final Widget child;
  const AppRefresh({super.key, required this.onRefresh, required this.child});

  @override
  State<AppRefresh> createState() => _AppRefreshState();
}

class _AppRefreshState extends State<AppRefresh> with SingleTickerProviderStateMixin {
  late final _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  bool _visible = false;

  void _status(RefreshIndicatorStatus? s) {
    final on = s != null && s != RefreshIndicatorStatus.done && s != RefreshIndicatorStatus.canceled;
    if (on == _visible || !mounted) return;
    setState(() => _visible = on);
    on ? _spin.repeat() : _spin.stop();
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (setting('refresh.style', 'globe') == 'ring') {
      return RefreshIndicator(onRefresh: widget.onRefresh, color: p.primary, child: widget.child);
    }
    final size = setting('refresh.size', 26).toDouble();
    return Stack(children: [
      RefreshIndicator.noSpinner(
        onRefresh: widget.onRefresh,
        onStatusChange: _status,
        semanticsLabel: 'تحديث',
        child: widget.child,
      ),
      // خلف الترويسة الشفافة لا تظهر، فتنزل تحت شريط الحالة.
      PositionedDirectional(
        top: MediaQuery.paddingOf(context).top + 14,
        start: 0,
        end: 0,
        child: IgnorePointer(
          child: AnimatedSlide(
            offset: Offset(0, _visible ? 0 : -1.2),
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            child: AnimatedOpacity(
              opacity: _visible ? 1 : 0,
              duration: const Duration(milliseconds: 160),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.card,
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 8, offset: const Offset(0, 3))],
                  ),
                  child: AnimatedBuilder(
                    animation: _spin,
                    builder: (_, __) => CustomPaint(size: Size.square(size), painter: GlobePainter(_spin.value)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

/// كرة أرضية بقاراتها تدور حول محورها. [turn] من 0 إلى 1 دورة كاملة.
class GlobePainter extends CustomPainter {
  final double turn;
  const GlobePainter(this.turn);

  /// قارات مبسطة: (خط الطول، خط العرض، نصف العرض، نصف الارتفاع) بالدرجات.
  static const _land = <(double, double, double, double)>[
    (-100, 48, 30, 17),
    (-88, 20, 12, 10),
    (-60, -8, 18, 16),
    (-66, -34, 9, 17),
    (12, 10, 20, 16),
    (24, -16, 14, 18),
    (45, 24, 11, 9),
    (15, 50, 18, 10),
    (85, 52, 48, 16),
    (78, 22, 11, 13),
    (108, 28, 20, 14),
    (134, -25, 18, 11),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final c = size.center(Offset.zero);
    final disc = Rect.fromCircle(center: c, radius: r);
    canvas.save();
    canvas.clipPath(Path()..addOval(disc));
    canvas.drawRect(
        disc,
        Paint()
          ..shader = const RadialGradient(center: Alignment(-0.35, -0.4), radius: 1.1, colors: [Color(0xFF7CC8FF), Color(0xFF1E88E5), Color(0xFF0B4A8F)])
              .createShader(disc));
    final green = Paint()..color = const Color(0xFF43A047);
    for (final (lon, lat, w, h) in _land) {
      final a = (lon + turn * 360) * math.pi / 180;
      final depth = math.cos(a);
      if (depth <= 0) continue;
      final y = lat * math.pi / 180;
      canvas.drawOval(
        Rect.fromCenter(
          center: c + Offset(math.sin(a) * math.cos(y) * r, -math.sin(y) * r),
          width: 2 * r * math.sin(w * math.pi / 180) * depth,
          height: 2 * r * math.sin(h * math.pi / 180),
        ),
        green,
      );
    }
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r / 18
      ..color = Colors.white.withValues(alpha: 0.35);
    canvas.drawLine(c - Offset(r, 0), c + Offset(r, 0), line);
    for (var i = 0; i < 3; i++) {
      final x = math.cos((turn * 2 + i / 3) * math.pi).abs();
      canvas.drawOval(Rect.fromCenter(center: c, width: 2 * r * x, height: 2 * r), line);
    }
    // ظل طرف الكرة يعطيها عمقاً.
    canvas.drawRect(
        disc,
        Paint()
          ..shader = RadialGradient(center: const Alignment(-0.35, -0.4), radius: 1.15, colors: [Colors.transparent, Colors.black.withValues(alpha: 0.35)], stops: const [0.6, 1])
              .createShader(disc));
    canvas.restore();
  }

  @override
  bool shouldRepaint(GlobePainter old) => old.turn != turn;
}
