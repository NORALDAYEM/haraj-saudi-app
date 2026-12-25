import 'dart:async';
import 'dart:math' as math;

import '../../core/fine_look.dart';
import '../../core/ui_text.dart';
import '../../theme/app_theme.dart';
import 'refresh_art.dart';

/// السحب للتحديث في كل صفحات التطبيق. الشكل والحركة والسرعة والمكان من الاستوديو (الخانات `ref*`).
class AppRefresh extends StatefulWidget {
  final RefreshCallback onRefresh;
  final Widget child;
  const AppRefresh({super.key, required this.onRefresh, required this.child});

  @override
  State<AppRefresh> createState() => _AppRefreshState();
}

/// داخل معاينة الإدارة تبقى العلامة ظاهرة وتتحرك ليظهر أثر الخانات.
class RefreshPreview extends InheritedWidget {
  final bool on;
  const RefreshPreview({super.key, required this.on, required super.child});

  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<RefreshPreview>()?.on ?? false;

  @override
  bool updateShouldNotify(RefreshPreview old) => old.on != on;
}

class _AppRefreshState extends State<AppRefresh> {
  bool _visible = false;
  DateTime _since = DateTime.now();
  Timer? _hide;

  void _status(RefreshIndicatorStatus? s) {
    if (!mounted) return;
    final on = s != null && s != RefreshIndicatorStatus.done && s != RefreshIndicatorStatus.canceled;
    _hide?.cancel();
    if (on) {
      if (_visible) return;
      _since = DateTime.now();
      setState(() => _visible = true);
      return;
    }
    if (!_visible) return;
    // التحديث السريع لا يخطف العلامة قبل أن تُرى.
    final left = s == RefreshIndicatorStatus.done ? Duration(milliseconds: (fine('refMin') * 1000).round()) - DateTime.now().difference(_since) : Duration.zero;
    if (left <= Duration.zero) {
      setState(() => _visible = false);
    } else {
      _hide = Timer(left, () => mounted ? setState(() => _visible = false) : null);
    }
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = _visible || RefreshPreview.of(context);
    final y = switch (fineText('refY')) { 'middle' => 0.0, 'bottom' => 1.0, _ => -1.0 };
    final x = switch (fineText('refX')) { 'right' => 1.0, 'left' => -1.0, _ => 0.0 };
    final gap = fine('refGap');
    // خلف الترويسة الشفافة لا تظهر، فتنزل تحت شريط الحالة.
    final safe = MediaQuery.paddingOf(context);
    const time = Duration(milliseconds: 200);
    Widget mark = RefreshMark(running: on);
    mark = switch (fineText('refEnter')) {
      'zoom' => AnimatedScale(scale: on ? 1 : 0, duration: time, curve: Curves.easeOutBack, child: mark),
      'fade' => mark,
      _ => AnimatedSlide(offset: Offset(0, on ? 0 : (y > 0 ? 1.2 : -1.2)), duration: time, curve: Curves.easeOut, child: mark),
    };
    return Stack(children: [
      RefreshIndicator.noSpinner(onRefresh: widget.onRefresh, onStatusChange: _status, semanticsLabel: 'تحديث', child: widget.child),
      Positioned.fill(
        child: IgnorePointer(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, y < 0 ? safe.top + gap : 0, 16, y > 0 ? safe.bottom + gap : 0),
            child: Align(
              alignment: Alignment(x, y),
              child: AnimatedOpacity(opacity: on ? 1 : 0, duration: const Duration(milliseconds: 160), child: mark),
            ),
          ),
        ),
      ),
    ]);
  }
}

/// رموز نمط «لون واحد»، مع الحركة التي تناسب كلاً منها.
const _icons = <String, (IconData, String)>{
  'gavel': (Icons.gavel_rounded, 'swing'),
  'car': (Icons.directions_car_rounded, 'slide'),
  'moto': (Icons.delivery_dining_rounded, 'slide'),
  'cart': (Icons.shopping_cart_rounded, 'slide'),
  'coin': (Icons.monetization_on_rounded, 'flip'),
  'star': (Icons.star_rounded, 'spin'),
  'heart': (Icons.favorite_rounded, 'pulse'),
  'bell': (Icons.notifications_rounded, 'swing'),
  'rocket': (Icons.rocket_launch_rounded, 'bounce'),
  'store': (Icons.storefront_rounded, 'bounce'),
  'coffee': (Icons.local_cafe_rounded, 'swing'),
  'moon': (Icons.nightlight_round, 'swing'),
  'balloon': (Icons.air_rounded, 'slide'),
  'gift': (Icons.card_giftcard_rounded, 'bounce'),
  'palm': (Icons.park_rounded, 'swing'),
  'rainbow': (Icons.looks_rounded, 'pulse'),
};

/// علامة التحديث: الشكل داخل خلفيته، يتحرك ما دام [running].
class RefreshMark extends StatelessWidget {
  final bool running;
  const RefreshMark({super.key, required this.running});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final size = fine('refSize');
    final back = fineText('refBack');
    final ground = (fineColor('refBackColor') ?? p.card).withValues(alpha: fine('refBackOpacity'));
    final glow = fine('refShadow');
    final deco = BoxDecoration(
      color: ground,
      shape: back == 'circle' ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: back == 'box' ? BorderRadius.circular(size * 0.35) : null,
      boxShadow: glow == 0 ? null : [BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: glow, offset: Offset(0, glow * 0.35))],
    );
    // المدة تُقرأ عند الإنشاء، فتغيير السرعة ينشئ حركة جديدة.
    final speed = fine('refSpeed');
    final shape = _Moving(key: ValueKey(speed), running: running, period: Duration(milliseconds: (1600 / speed).round()), size: size);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (back == 'none') shape else Container(padding: EdgeInsets.all(fine('refPad')), decoration: deco, child: ClipRect(child: shape)),
      if (fineOn('refLabel')) ...[
        const SizedBox(height: 6),
        DecoratedBox(
          decoration: BoxDecoration(color: p.card.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(99)),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), child: Text('جارٍ التحديث…', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.ink))),
        ),
      ],
    ]);
  }
}

class _Moving extends StatefulWidget {
  final bool running;
  final Duration period;
  final double size;
  const _Moving({super.key, required this.running, required this.period, required this.size});

  @override
  State<_Moving> createState() => _MovingState();
}

class _MovingState extends State<_Moving> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: widget.period);

  @override
  void initState() {
    super.initState();
    if (widget.running) _turn.repeat();
  }

  @override
  void didUpdateWidget(_Moving old) {
    super.didUpdateWidget(old);
    if (widget.running != old.running) widget.running ? _turn.repeat() : _turn.stop();
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  static Widget _move(String motion, double t, double size, Widget child) {
    final wave = math.sin(t * 2 * math.pi);
    return switch (motion) {
      'spin' => Transform.rotate(angle: t * 2 * math.pi, child: child),
      'swing' => Transform.rotate(angle: wave * 0.45, child: child),
      'bounce' => Transform.translate(offset: Offset(0, -wave.abs() * size * 0.22), child: child),
      'pulse' => Transform.scale(scale: 0.85 + 0.15 * wave, child: child),
      'flip' => Transform(alignment: Alignment.center, transform: Matrix4.identity()..rotateY(t * 2 * math.pi), child: child),
      'slide' => Transform.translate(offset: Offset(wave * size * 0.2, 0), child: child),
      _ => child,
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final kind = fineText('refShape');
    final picked = fineColor('refInk');
    final ink = picked ?? p.primary;
    final second = fineColor('refInk2') ?? p.gold;
    // الرسمة الملونة حركتها داخلها، وما يختاره المشرف يُضاف فوقها.
    final colorful = fineText('refTone') == 'color';
    final icon = colorful ? null : _icons[kind];
    final asked = fineText('refMotion');
    final motion = asked == 'auto' ? icon?.$2 ?? 'none' : asked;
    final size = widget.size;
    return SizedBox.square(
      dimension: size,
      child: AnimatedBuilder(
        animation: _turn,
        child: icon == null ? null : Icon(icon.$1, size: size * (const {'slide', 'bounce', 'spin', 'swing'}.contains(motion) ? 0.76 : 0.95), color: ink),
        builder: (_, child) {
          final t = _turn.value;
          final drawn = child == null
              ? CustomPaint(size: Size.square(size), painter: kind == 'globe' ? GlobePainter(t, sea: picked) : colorful ? RefreshArt(kind, t, picked) : RefreshPainter(kind, t, ink, second))
              : Center(child: child);
          return _move(motion, t, size, drawn);
        },
      ),
    );
  }
}

/// الأشكال المرسومة. [t] من 0 إلى 1 دورة كاملة تعود لبدايتها.
class RefreshPainter extends CustomPainter {
  final String kind;
  final double t;
  final Color ink, second;
  const RefreshPainter(this.kind, this.t, this.ink, this.second);

  static const _full = 2 * math.pi;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final c = size.center(Offset.zero);
    final fill = Paint()..color = ink;
    final line = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = r * 0.2;
    Offset at(double angle, double far) => c + Offset(math.cos(angle), math.sin(angle)) * far;
    switch (kind) {
      case 'dots':
        for (var i = 0; i < 3; i++) {
          final up = math.max(0, math.sin((t - i * 0.14) * _full)) * r * 0.6;
          canvas.drawCircle(c + Offset((i - 1) * r * 0.66, r * 0.3 - up), r * 0.22, Paint()..color = i == 1 ? second : ink);
        }
      case 'bars':
        for (var i = 0; i < 5; i++) {
          final h = r * (0.55 + 0.4 * math.sin((t - i * 0.12) * _full));
          canvas.drawLine(c + Offset((i - 2) * r * 0.4, -h * 0.9), c + Offset((i - 2) * r * 0.4, h * 0.9), line..color = i.isEven ? ink : second);
        }
      case 'orbit':
        canvas.drawCircle(c, r * 0.28, Paint()..color = second);
        for (final (far, speed, dot) in const [(0.55, 2, 0.12), (0.85, 1, 0.15)]) {
          canvas.drawCircle(c, r * far, Paint()..color = ink.withValues(alpha: 0.25)..style = PaintingStyle.stroke..strokeWidth = r * 0.05);
          canvas.drawCircle(at(t * _full * speed, r * far), r * dot, fill);
        }
      case 'ripple':
        for (var i = 0; i < 3; i++) {
          final x = (t + i / 3) % 1;
          canvas.drawCircle(c, r * x * 0.95, Paint()..color = (i == 1 ? second : ink).withValues(alpha: 1 - x)..style = PaintingStyle.stroke..strokeWidth = r * 0.14);
        }
        canvas.drawCircle(c, r * 0.16, fill);
      case 'petals':
        for (var i = 0; i < 8; i++) {
          final light = 1 - ((t - i / 8) % 1);
          canvas.drawLine(at(i / 8 * _full, r * 0.42), at(i / 8 * _full, r * 0.82), line..color = ink.withValues(alpha: 0.2 + 0.8 * light));
        }
      case 'hourglass':
        canvas.save();
        canvas.translate(c.dx, c.dy);
        // ينزل الرمل في ثلاثة أرباع الدورة ثم تُقلب الساعة.
        final sand = math.min(1.0, t / 0.75);
        canvas.rotate(t <= 0.75 ? 0 : Curves.easeInOut.transform((t - 0.75) * 4) * math.pi);
        final w = r * 0.6, h = r * 0.85;
        final glass = Path()
          ..moveTo(-w, -h)
          ..lineTo(w, -h)
          ..lineTo(-w, h)
          ..lineTo(w, h)
          ..close();
        final grain = Paint()..color = second;
        canvas.save();
        canvas.clipPath(glass);
        canvas.drawRect(Rect.fromLTRB(-w, -h * (1 - sand), w, 0), grain);
        canvas.drawRect(Rect.fromLTRB(-w, h * (1 - sand), w, h), grain);
        canvas.restore();
        canvas.drawPath(glass, line..strokeWidth = r * 0.12..strokeJoin = StrokeJoin.round);
        canvas.restore();
      case 'infinity':
        Offset point(double a) => c + Offset(math.sin(a) * r * 0.85, math.sin(a) * math.cos(a) * r * 0.85);
        final path = Path()..moveTo(c.dx, c.dy);
        for (var i = 1; i <= 48; i++) {
          final o = point(i / 48 * _full);
          path.lineTo(o.dx, o.dy);
        }
        canvas.drawPath(path, line..strokeWidth = r * 0.14..color = ink.withValues(alpha: 0.25));
        for (var i = 0; i < 8; i++) {
          canvas.drawCircle(point((t - i * 0.02) * _full), r * (0.17 - i * 0.012), Paint()..color = (i == 0 ? second : ink).withValues(alpha: 1 - i * 0.11));
        }
      case 'squares':
        const corners = [Offset(-1, -1), Offset(1, -1), Offset(1, 1), Offset(-1, 1)];
        for (var i = 0; i < 4; i++) {
          final x = t * 4 + i, k = Curves.easeInOut.transform(x % 1);
          final o = Offset.lerp(corners[x.floor() % 4], corners[(x.floor() + 1) % 4], k)! * r * 0.42;
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: c + o, width: r * 0.56, height: r * 0.56), Radius.circular(r * 0.14)), Paint()..color = i.isEven ? ink : second);
        }
      default:
        final area = Rect.fromCircle(center: c, radius: r * 0.8);
        canvas.drawArc(area, 0, _full, false, line..color = ink.withValues(alpha: 0.15));
        canvas.drawArc(area, t * _full, math.pi * (0.9 + 0.5 * math.sin(t * _full)), false, line..color = ink);
    }
  }

  @override
  bool shouldRepaint(RefreshPainter old) => old.t != t || old.kind != kind || old.ink != ink || old.second != second;
}

/// كرة أرضية بقاراتها تدور حول محورها. [turn] من 0 إلى 1 دورة كاملة.
class GlobePainter extends CustomPainter {
  final double turn;

  /// لون البحر بدل الأزرق المعتاد.
  final Color? sea;
  const GlobePainter(this.turn, {this.sea});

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
          ..shader = RadialGradient(center: const Alignment(-0.35, -0.4), radius: 1.1, colors: sea == null ? const [Color(0xFF7CC8FF), Color(0xFF1E88E5), Color(0xFF0B4A8F)] : [Color.lerp(sea, Colors.white, 0.4)!, sea!, Color.lerp(sea, Colors.black, 0.4)!])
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
  bool shouldRepaint(GlobePainter old) => old.turn != turn || old.sea != sea;
}
