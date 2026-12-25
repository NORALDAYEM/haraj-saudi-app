import 'dart:math';
import 'dart:ui' show ImageFilter;

import '../core/fine_look.dart';
import '../core/ui_text.dart';
import '../theme/app_theme.dart';

const headNavy = Color(0xFF111A33);

/// لون رموز أعلى الرئيسية والقسم المختار: كحلي مع الشريط الكحلي، ولون الثيم مع غيره وفي الوضع الداكن.
Color headTone(BuildContext context) =>
    fineText('topSkin') == 'navy' && Theme.of(context).brightness == Brightness.light ? headNavy : context.palette.primary;

/// إطار خانة البحث وأزرارها: أوضح قليلاً من إطار البطاقات.
Color fieldLine(BuildContext context) => Color.lerp(context.palette.border, context.palette.muted, 0.3)!;

/// كسوة الشريط العلوي أو السفلي: تدرج وإطار ووهج ولون كتابة يناسبها.
class BarSkin {
  final List<Color> colors;
  final Color line;

  /// لون الكتابة والرموز فوقها. فارغ = ألوان الثيم المعتادة.
  final Color? ink;
  final Color shadow;

  /// ضبابية ما خلفها (الزجاجي).
  final double blur;

  /// لمعة تنزل من الحافة العليا.
  final double sheen;
  const BarSkin(this.colors, this.line, this.ink, this.shadow, {this.blur = 0, this.sheen = 0.14});

  bool get light => ink != null && ink!.computeLuminance() < 0.4;

  /// [usual] كسوة «لون الثيم» لهذا الشريط.
  static BarSkin of(String id, HarajPalette p, BarSkin usual) {
    const white = Colors.white, dark = Color(0xFF1F2937), gold = Color(0xFFE8C15A);
    BarSkin deep(int a, int b, int c, {Color line = gold, Color? glow}) =>
        BarSkin([Color(a), Color(b), Color(c)], line, white, (glow ?? Color(a)).withValues(alpha: glow == null ? 0.35 : 0.7));
    return switch (id) {
      'glass' => BarSkin([p.surface.withValues(alpha: 0.55), p.surface.withValues(alpha: 0.3)], white.withValues(alpha: 0.6), p.ink, Colors.black.withValues(alpha: 0.12), blur: 18, sheen: 0.3),
      'pearl' => const BarSkin([Color(0xFFFFFFFF), Color(0xFFF3EDE4), Color(0xFFFDFBF7)], Color(0xFFE2D3B5), dark, Color(0x33A08C64), sheen: 0.5),
      'navy' => const BarSkin([headNavy, headNavy], Colors.transparent, white, Color(0x40101A33), sheen: 0),
      'night' => deep(0xFF05070D, 0xFF111827, 0xFF1F2937),
      'royal' => deep(0xFF0B1B3F, 0xFF1D3B7A, 0xFF12295A),
      'emerald' => deep(0xFF03382B, 0xFF0B7A5B, 0xFF05503C),
      'ruby' => deep(0xFF4A0713, 0xFFA3142F, 0xFF6B0C1F),
      'amethyst' => deep(0xFF2A0E4F, 0xFF6D28D9, 0xFF431577),
      'ocean' => deep(0xFF042F4B, 0xFF0E7FA8, 0xFF07516F),
      'coffee' => deep(0xFF2B1A10, 0xFF6F4A2D, 0xFF442B1A),
      'neon' => deep(0xFF070A18, 0xFF10142B, 0xFF070A18, line: const Color(0xFF22D3EE), glow: const Color(0xFF22D3EE)),
      'carbon' => BarSkin(const [Color(0xFF26282C), Color(0xFF3B3E44), Color(0xFF222428), Color(0xFF383B41), Color(0xFF1E2023)], const Color(0xFF6B7280), white, Colors.black.withValues(alpha: 0.4)),
      'steel' => const BarSkin([Color(0xFFF1F4F8), Color(0xFFB9C2CE), Color(0xFFE9EDF2), Color(0xFFAAB4C1), Color(0xFFDDE3EA)], Color(0xFF8A95A5), dark, Color(0x4D475569), sheen: 0.4),
      'gold' => const BarSkin([Color(0xFFF9E7A8), Color(0xFFD9A93A), Color(0xFFF7DF93), Color(0xFFC8922A), Color(0xFFEFD07A)], Color(0xFF9A6B14), Color(0xFF3B2705), Color(0x66B8860B), sheen: 0.35),
      'rose' => const BarSkin([Color(0xFFFBE3DC), Color(0xFFE3A797), Color(0xFFF7D5CB), Color(0xFFD9988A)], Color(0xFFB76E5D), Color(0xFF4A1F18), Color(0x55B76E5D), sheen: 0.35),
      _ => usual,
    };
  }

  /// يرى الناس ما خلفها: بلا ظل حتى لا يعكّر لونها.
  bool get clear => blur > 0 || colors.any((c) => c.a < 1);

  /// حافة أغمق تعطي الشريط سماكة.
  Color get edge => Color.lerp(colors.last, Colors.black, 0.35)!;

  /// الشفافية والضبابية واللمعة ولون الوهج من الإدارة. [bar] ‏`top` أو `nav`.
  BarSkin finish(String bar) {
    final opacity = fine('${bar}Opacity'), soft = fine('${bar}Blur'), shine = fine('${bar}Sheen');
    return BarSkin([for (final c in colors) c.withValues(alpha: c.a * opacity)], line, ink, fineColor('${bar}GlowInk')?.withValues(alpha: 0.6) ?? shadow,
        blur: soft > 0 ? soft : blur, sheen: max(sheen, shine) * opacity);
  }

  BarSkin copyWith({List<Color>? colors, Color? line, Color? ink}) =>
      BarSkin(colors ?? this.colors, line ?? this.line, ink ?? this.ink, shadow, blur: colors == null ? blur : 0, sheen: sheen);
}

/// أرضية الكسوة داخل حدود يقصّها من يستعملها.
class BarFill extends StatelessWidget {
  final BarSkin skin;
  final Alignment begin, end;
  const BarFill(this.skin, {super.key, this.begin = Alignment.topRight, this.end = Alignment.bottomLeft});

  @override
  Widget build(BuildContext context) {
    final fill = Stack(fit: StackFit.expand, children: [
      DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: begin, end: end, colors: skin.colors))),
      if (skin.sheen > 0)
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.center,
              colors: [Colors.white.withValues(alpha: skin.sheen), Colors.white.withValues(alpha: 0)],
            ),
          ),
        ),
    ]);
    return skin.blur == 0 ? fill : BackdropFilter(filter: ImageFilter.blur(sigmaX: skin.blur, sigmaY: skin.blur), child: fill);
  }
}

/// كسوة الشريط العلوي بعد ألوان الإدارة.
BarSkin topBarSkin(BuildContext context) {
  final p = context.palette;
  final skin = BarSkin.of(
    fineText('topSkin'),
    p,
    BarSkin([p.primaryDark, p.primary, Color.lerp(p.primary, p.primaryLight, 0.5)!], p.gold.withValues(alpha: 0.8), null, p.primaryDark.withValues(alpha: 0.35), sheen: 0),
  );
  // نمط اختاره الثيم يظهر بألوانه، لا بألوان الاستوديو.
  final own = FineLook.theme.containsKey('topSkin');
  final a = own ? null : fineColor('topBg1'), b = own ? null : fineColor('topBg2');
  return skin.copyWith(colors: a == null && b == null ? null : [a ?? b!, b ?? a!], line: fineColor('topLineInk')).finish('top');
}

/// هل يملأ الشريط العلوي عرض الشاشة (وخلف الساعة) بدل شكل عائم؟
bool get topBarFull => const {'full', 'curve'}.contains(fineText('topShape'));

/// ما ينزله قوس الشريط العلوي تحت ارتفاعه.
double get topBarDrop => fineText('topShape') == 'curve' ? 14 : 0;

/// أسفل الشريط مقوس لأسفل بمقدار [drop].
class _CurvedBottom extends ShapeBorder {
  final double drop;
  final BorderSide side;
  const _CurvedBottom(this.drop, this.side);

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;
  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => getOuterPath(rect);
  @override
  Path getOuterPath(Rect r, {TextDirection? textDirection}) => Path()
    ..moveTo(r.left, r.top)
    ..lineTo(r.right, r.top)
    ..lineTo(r.right, r.bottom - drop)
    ..quadraticBezierTo(r.center.dx, r.bottom + drop, r.left, r.bottom - drop)
    ..close();
  @override
  void paint(Canvas canvas, Rect r, {TextDirection? textDirection}) {
    if (side.width == 0) return;
    // الحافة السفلية وحدها: الجوانب عند حافة الشاشة.
    canvas.drawPath(
      Path()
        ..moveTo(r.right, r.bottom - drop)
        ..quadraticBezierTo(r.center.dx, r.bottom + drop, r.left, r.bottom - drop),
      side.toPaint(),
    );
  }

  @override
  ShapeBorder scale(double t) => _CurvedBottom(drop * t, side.scale(t));
}

/// جسم الشريط العلوي بشكله وكسوته. [child] فوقه.
class TopBarBody extends StatelessWidget {
  final Widget? child;
  const TopBarBody({super.key, this.child});

  @override
  Widget build(BuildContext context) {
    final skin = topBarSkin(context);
    final width = fine('topLine');
    final side = width == 0 ? BorderSide.none : BorderSide(color: skin.line, width: width);
    final r = fine('topCorner');
    final shape = switch (fineText('topShape')) {
      'round' => RoundedRectangleBorder(borderRadius: BorderRadius.circular(r), side: side),
      'cut' => BeveledRectangleBorder(borderRadius: BorderRadius.circular(r * 0.7), side: side),
      'leaf' => RoundedRectangleBorder(
          borderRadius: BorderRadiusDirectional.only(topStart: Radius.circular(r * 1.6), bottomEnd: Radius.circular(r * 1.6), topEnd: Radius.circular(r * 0.3), bottomStart: Radius.circular(r * 0.3)),
          side: side,
        ),
      'full' || 'curve' => _CurvedBottom(topBarDrop, side),
      _ => StadiumBorder(side: side),
    };
    final shadow = fine('topShadow'), depth = fine('topDepth');
    final surface = context.surface('topBar');
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        shadows: skin.clear ? null : [if (depth > 0) BoxShadow(color: skin.edge, offset: Offset(0, depth)), if (shadow > 0) BoxShadow(color: skin.shadow, blurRadius: shadow, offset: Offset(0, min(6, shadow / 2) + depth))],
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: ShapeDecoration(shape: shape),
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: shape, textDirection: Directionality.of(context)),
          child: Stack(children: [Positioned.fill(child: BarFill(skin)), if (surface != null) Positioned.fill(child: SurfaceFill(surface)), if (child != null) child!]),
        ),
      ),
    );
  }
}
