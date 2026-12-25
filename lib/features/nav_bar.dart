import 'dart:math';
import 'dart:ui' show ImageFilter;

import '../core/app_icons.dart';
import '../core/fine_look.dart';
import '../core/ui_text.dart';
import '../main.dart';
import 'auction_live.dart' show HammerSwing;
import 'bar_skins.dart';

class NavItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  /// كرة منفصلة داخل فجوة في الشريط (زر الوسط) بدل مربع عادي، وهذا قطرها.
  final double? ball;
  final int badge;
  final Color color;

  /// لون الرمز والاسم في الكرة وشكلها إن خصّهما القسم المفتوح.
  final Color? ink;
  final String style;

  /// أخفته الإدارة: مكانه يبقى فارغاً فلا يتحرك ما حوله.
  final bool blank;

  /// مزادات تعمل الآن: المطرقة تتحرك.
  final bool live;

  /// معرّف صورة الأيقونة في «أيقونات التطبيق».
  final String? slot;
  const NavItem(this.slot, this.icon, this.selectedIcon, this.label, {this.ball, this.ink, this.style = '', this.badge = 0, this.live = false, this.blank = false, required this.color});
}

/// فجوة دائرية في أعلى الشريط: مركزها ونصف قطرها.
typedef NavHole = ({double x, double y, double r});

/// حد الشريط: مستطيل مستدير تنزل حافته العليا حول كل كرة بكتف أملس [f]، وبين الكرتين المتجاورتين قمة مستديرة.
Path navBarPath(Size s, double corner, List<NavHole> holes, double f) {
  final path = Path()
    ..moveTo(0, corner)
    ..arcToPoint(Offset(corner, 0), radius: Radius.circular(corner));
  void arc(Offset c, double r, double from, double sweep) => path.arcTo(Rect.fromCircle(center: c, radius: r), from, sweep, false);
  double angle(Offset from, Offset to) => atan2(to.dy - from.dy, to.dx - from.dx);
  double reach(NavHole h) => sqrt(max(0, pow(h.r + f, 2) - pow(f - h.y, 2)));

  // مركز استدارة القمة بين فجوتين متقاربتين، أو null إن بقي بينهما سطح مستوٍ.
  Offset? tip(NavHole a, NavHole b) {
    if (reach(a) + reach(b) <= b.x - a.x) return null;
    final d = Offset(b.x - a.x, b.y - a.y), len = d.distance;
    final ra = a.r + f, rb = b.r + f;
    final along = (len * len + ra * ra - rb * rb) / (2 * len);
    final side = sqrt(max(0, ra * ra - along * along));
    return Offset(a.x + (d.dx * along - d.dy * side) / len, a.y + (d.dy * along + d.dx * side) / len);
  }

  for (final (i, h) in holes.indexed) {
    final c = Offset(h.x, h.y);
    final before = i == 0 ? null : tip(holes[i - 1], h);
    final after = i == holes.length - 1 ? null : tip(h, holes[i + 1]);
    final left = before ?? Offset(h.x - reach(h), f), right = after ?? Offset(h.x + reach(h), f);
    if (before == null) arc(left, f, -pi / 2, angle(left, c) + pi / 2);
    arc(c, h.r, angle(c, left), angle(c, right) - angle(c, left));
    final from = angle(right, c);
    final to = after == null ? -pi / 2 : angle(right, Offset(holes[i + 1].x, holes[i + 1].y));
    arc(right, f, from, to - from);
  }
  return path
    ..lineTo(s.width - corner, 0)
    ..arcToPoint(Offset(s.width, corner), radius: Radius.circular(corner))
    ..lineTo(s.width, s.height - corner)
    ..arcToPoint(Offset(s.width - corner, s.height), radius: Radius.circular(corner))
    ..lineTo(corner, s.height)
    ..arcToPoint(Offset(0, s.height - corner), radius: Radius.circular(corner))
    ..close();
}

/// الشريط مقطوع بالكامل حول الكرات: كل جزء منفصل وحافته تحتضن الكرة المجاورة.
Path navSplitPath(Size s, double corner, List<NavHole> holes, double f) {
  final path = Path();
  double positive(double a) => a % (2 * pi);
  void arc(Offset c, double r, double from, double sweep) => path.arcTo(Rect.fromCircle(center: c, radius: r), from, sweep, false);
  double angle(Offset from, Offset to) => atan2(to.dy - from.dy, to.dx - from.dx);

  // حافة تحتضن الفجوة: القوس أوسع من الشريط دائماً فيقطعه مهما صغرت الكرة. [dir] جهة الجزء من الكرة.
  (Offset, double, Offset, Offset) hug(NavHole h, int dir) {
    final r = max(h.r, max(h.y, s.height - h.y) * 1.2);
    final c = Offset(h.x + dir * (h.r - r), h.y);
    double out(double y) => sqrt(max(0, pow(r + f, 2) - pow(y - h.y, 2)));
    return (c, r, Offset(c.dx + dir * out(f), f), Offset(c.dx + dir * out(s.height - f), s.height - f));
  }

  for (var i = 0; i <= holes.length; i++) {
    final left = i == 0 ? null : hug(holes[i - 1], 1);
    final right = i == holes.length ? null : hug(holes[i], -1);
    final from = left == null ? 0.0 : max(left.$3.dx, left.$4.dx), to = right == null ? s.width : min(right.$3.dx, right.$4.dx);
    // لا مكان لجزء بين كرتين متجاورتين.
    if (to - from < (left != null && right != null ? 24 : corner)) continue;
    path.moveTo(left == null ? corner : left.$3.dx, 0);
    if (right == null) {
      path
        ..lineTo(s.width - corner, 0)
        ..arcToPoint(Offset(s.width, corner), radius: Radius.circular(corner))
        ..lineTo(s.width, s.height - corner)
        ..arcToPoint(Offset(s.width - corner, s.height), radius: Radius.circular(corner));
    } else {
      final (c, r, top, low) = right;
      arc(top, f, -pi / 2, positive(angle(top, c) + pi / 2));
      arc(c, r, angle(c, top), -positive(angle(c, top) - angle(c, low)));
      arc(low, f, angle(low, c), positive(pi / 2 - angle(low, c)));
    }
    if (left == null) {
      path
        ..lineTo(corner, s.height)
        ..arcToPoint(Offset(0, s.height - corner), radius: Radius.circular(corner))
        ..lineTo(0, corner)
        ..arcToPoint(Offset(corner, 0), radius: Radius.circular(corner));
    } else {
      final (c, r, top, low) = left;
      arc(low, f, pi / 2, positive(angle(low, c) - pi / 2));
      arc(c, r, angle(c, low), -positive(angle(c, low) - angle(c, top)));
      arc(top, f, angle(top, c), positive(-pi / 2 - angle(top, c)));
    }
    path.close();
  }
  return path;
}

class _BarShape extends CustomClipper<Path> {
  final double corner, shoulder;
  final List<NavHole> holes;
  final bool split;
  const _BarShape(this.corner, this.holes, this.shoulder, this.split);

  @override
  Path getClip(Size size) => split ? navSplitPath(size, corner, holes, shoulder) : navBarPath(size, corner, holes, shoulder);

  @override
  bool shouldReclip(_BarShape old) => old.corner != corner || old.shoulder != shoulder || old.split != split || !_same(old.holes, holes);

  static bool _same(List<NavHole> a, List<NavHole> b) => a.length == b.length && [for (final (i, h) in a.indexed) h == b[i]].every((x) => x);
}

class _BarEdge extends CustomPainter {
  final _BarShape shape;
  final Color line, shadow;
  final double width, blur, depth;
  final Color edge;

  /// الظل خلف الشريط، والإطار فوقه.
  final bool behind;
  const _BarEdge(this.shape, {required this.line, required this.width, required this.shadow, required this.blur, required this.depth, required this.edge, required this.behind});

  @override
  void paint(Canvas canvas, Size size) {
    final path = shape.getClip(size);
    if (behind) {
      if (blur > 0) canvas.drawPath(path.shift(Offset(0, min(8, blur * 2 / 3) + depth)), Paint()..color = shadow..maskFilter = MaskFilter.blur(BlurStyle.normal, blur));
      if (depth > 0) canvas.drawPath(path.shift(Offset(0, depth)), Paint()..color = edge);
    } else if (width > 0) {
      canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = width..color = line);
    }
  }

  @override
  bool shouldRepaint(_BarEdge old) => old.line != line || old.width != width || old.shadow != shadow || old.blur != blur || old.depth != depth || old.edge != edge || old.shape.shouldReclip(shape);
}

/// إخفاء الشريط السفلي وعودته بالطريقة والسرعة المحددتين من الاستوديو.
class NavHider extends StatelessWidget {
  final bool visible;
  final Widget child;
  const NavHider({super.key, required this.visible, required this.child});

  @override
  Widget build(BuildContext context) {
    final way = fineText('navHideWay');
    return TweenAnimationBuilder<double>(
      tween: Tween(end: visible ? 1 : 0),
      duration: Duration(milliseconds: (fine(visible ? 'navShowTime' : 'navHideTime') * 1000).round()),
      curve: Curves.easeOut,
      child: child,
      builder: (context, t, child) {
        if (way != 'dim' && t == 0) return const SizedBox(width: double.infinity);
        final dim = fine('navDim');
        return ClipRect(
          clipBehavior: t == 1 || way == 'dim' ? Clip.none : Clip.hardEdge,
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: way == 'dim' ? 1 : t,
            child: Opacity(
              opacity: switch (way) { 'fade' => t, 'dim' => dim + (1 - dim) * t, _ => 1 },
              child: Transform.scale(scale: way == 'shrink' ? t : 1, child: SizedBox(width: double.infinity, child: child)),
            ),
          ),
        );
      },
    );
  }
}

/// الشريط السفلي: لوح عائم فيه فجوة تستقر داخلها كرة زر الوسط منفصلة عنه، واسمها ورمزها ووظيفتها من القسم الرئيسي المفتوح.
/// الأبعاد والألوان والحركة من استوديو التصميم.
class LuxNavBar extends StatelessWidget {
  final HarajState st;
  final int index;
  final ValueChanged<int> onSelect;
  final List<NavItem> items;
  const LuxNavBar({super.key, required this.st, required this.index, required this.onSelect, required this.items});

  /// يرتفع الشريط مع تكبير خط الجهاز حتى لا تُقص أسماء التبويبات.
  /// بُعد الشريط عن أسفل الشاشة، ولا بُعد للملتصق.
  static double get _drop => _docked ? 0 : fine('navDrop');
  static bool get _docked => fineText('navShape') == 'dock';

  /// أيقونات عائمة وحدها: لا لوح خلفها، والصفحة تمتد تحتها.
  static bool get bare => fineText('navShape') == 'bare';

  /// ما يحجبه الشريط من أسفل الشاشة بلا بروز الكرتين.
  static double footprint(BuildContext context, HarajState st) => MediaQuery.viewPaddingOf(context).bottom + _drop + barHeight(context, st);

  static double barHeight(BuildContext context, HarajState st) {
    final label = MediaQuery.textScalerOf(context).scale(_navLabelSize);
    final h = st.navBarHeight + max(0.0, (label - 10.5) * 1.6);
    // العائمة تأخذ ما تحتاجه الأيقونة بحجمها وبروزها.
    return bare ? max(h, _BareIcon.extent + (fineOn('navBareText') ? label * 1.5 : 0)) : h;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final docked = _docked;
    final inset = MediaQuery.paddingOf(context).bottom;
    final bottom = inset + _drop;
    final h = barHeight(context, st);
    final corner = min(fine('navCorner'), h / 2);
    final cut = fineText('navCut');
    // فجوة من أعلى: الاسم تحت الكرة داخل الشريط. غيرها: الكرة في وسط الشريط واسمها داخلها.
    final dip = cut == 'dip' && !bare;
    final skin = _skin(context);
    final side = docked ? 0.0 : fine('navSide'), gap = fine('navGap'), shoulder = fine('navShoulder');
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth - side * 2;
      // على الشاشة الضيقة تصغر الكرات حتى تبقى أسماء التبويبات مقروءة.
      final size = [for (final x in items) x.ball == null ? 0.0 : min(x.ball!, w * (items.where((x) => x.ball != null).length > 1 ? 0.17 : 0.22))];
      final wide = size.fold(0.0, (a, d) => a + (d == 0 ? 0 : d + gap * 2));
      // أول اسم وآخره بعيدان عن استدارة الزوايا.
      final pad = min(corner * 0.35, 10.0);
      final slim = (w - pad * 2 - wide) / max(1, size.where((d) => d == 0).length);
      final slots = [for (final d in size) d == 0 ? slim : d + gap * 2];
      final biggest = size.fold(0.0, max);
      // الكرة فوق اسمها دائماً مهما كان حجمها أو حجم الخط.
      final label = MediaQuery.textScalerOf(context).scale(_navLabelSize) * 1.5 + 6;
      final y = (dip ? min(0.0, h - label - gap - biggest / 2) : h / 2) - fine('navRise');
      final rtl = Directionality.of(context) == TextDirection.rtl;
      final holes = <NavHole>[];
      final balls = <(int, double)>[];
      var at = pad;
      for (final (i, d) in size.indexed) {
        if (d > 0 && !items[i].blank) {
          final r = d / 2 + gap;
          final edge = corner + (dip ? sqrt(max(0, pow(r + shoulder, 2) - pow(shoulder - y, 2))) : r);
          final mid = at + slots[i] / 2;
          final x = edge * 2 > w ? mid : mid.clamp(edge, w - edge);
          balls.add((i, x));
          if (cut != 'none' && !bare) holes.add((x: rtl ? w - x : x, y: y, r: r));
        }
        at += slots[i];
      }
      holes.sort((a, b) => a.x.compareTo(b.x));
      final shape = _BarShape(corner, holes, shoulder, !dip);
      _BarEdge edge(bool behind) => _BarEdge(
            shape,
            behind: behind,
            line: skin.line,
            width: fine('navLine'),
            shadow: skin.shadow,
            blur: skin.clear ? 0 : fine('navShadow'),
            depth: skin.clear ? 0 : fine('navDepth'),
            edge: skin.edge,
          );
      final row = Row(
        children: [
          SizedBox(width: pad),
          for (final (i, x) in items.indexed)
            SizedBox(
              width: slots[i],
              child: x.blank
                  ? null
                  : x.ball != null
                  ? (dip ? _BallLabel(label: x.label, color: skin.ink ?? (index == i ? p.primary : p.ink), onTap: () => onSelect(i)) : null)
                  : bare
                  ? _BareIcon(item: x, selected: index == i, colorful: st.navColorful && !FineLook.themed, onTap: () => onSelect(i))
                  : _NavTile(item: x, ink: skin.ink, selected: index == i, colorful: st.navColorful && !FineLook.themed, iconSize: st.navIconSize, onTap: () => onSelect(i)),
            ),
        ],
      );
      return SizedBox(
        height: bottom + h + max(0.0, biggest / 2 - y),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: side,
              right: side,
              // الملتصق: زواياه السفلى خارج الشاشة.
              bottom: docked ? -corner : bottom,
              height: docked ? h + inset + corner : h,
              child: bare ? Material(type: MaterialType.transparency, child: row) : CustomPaint(
                painter: edge(true),
                foregroundPainter: edge(false),
                child: ClipPath(
                  clipper: shape,
                  // خلفية الشريط من استوديو التصميم (لون أو تدرج أو صورة).
                  child: Material(
                    type: MaterialType.transparency,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        BarFill(skin, begin: skin.colors.length > 2 ? Alignment.centerRight : Alignment.topCenter, end: skin.colors.length > 2 ? Alignment.centerLeft : Alignment.bottomCenter),
                        if (context.surface('bottomNav') != null) SurfaceFill(context.surface('bottomNav')!),
                        Padding(
                          padding: EdgeInsets.only(bottom: docked ? inset + corner : 0),
                          child: row,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            for (final (n, (i, x)) in balls.indexed)
              PositionedDirectional(
                start: side + x - size[i] / 2,
                bottom: bottom + h - y - size[i] / 2,
                child: NavBall(item: items[i], size: size[i], named: !dip && fineOn('navBallText') && (!bare || fineOn('navBareText')), selected: index == i, phase: n / 2, onTap: () => onSelect(i)),
              ),
          ],
        ),
      );
    });
  }
}

BarSkin _skin(BuildContext context) {
  final p = context.palette;
  final own = FineLook.theme.containsKey('navSkin');
  final a = own ? null : context.tint('navBg1'), b = own ? null : context.tint('navBg2');
  return BarSkin.of(
    fineText('navSkin'),
    p,
    BarSkin([p.surface, Color.lerp(p.surface, p.primary, 0.06)!], p.gold.withValues(alpha: 0.45), null, p.primaryDark.withValues(alpha: 0.24), sheen: 0),
  ).copyWith(colors: a == null && b == null ? null : [a ?? b!, b ?? a!], line: own ? null : context.tint('navLineInk'), ink: own ? null : context.tint('navInk')).finish('nav');
}

/// حجم اسم التبويب مع تحكم الإدارة بخط التنقل.
double get _navLabelSize => 11 * TypographySpec.current.factor('nav');

class _NavTile extends StatelessWidget {
  final NavItem item;
  final bool selected;
  final bool colorful;
  final double iconSize;
  final VoidCallback onTap;
  /// لون غير المختار فوق كسوة ملونة.
  final Color? ink;
  const _NavTile({this.ink, required this.item, required this.selected, required this.colorful, required this.iconSize, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pick = fineColor('navPickInk');
    final c = selected && pick != null ? pick : (colorful ? item.color : p.primary);
    final style = fineText('navTile');
    final faded = ink?.withValues(alpha: 0.82) ?? p.muted;
    // فوق كسوة ملونة يبقى اسم المختار بلون كتابتها حتى يُقرأ.
    final active = pick ?? ink ?? c;
    final box = iconSize + 14;
    // الصورة بألوانها على أرضية خفيفة، والرمز البسيط على لونه.
    final image = AppIcon.has(item.selectedIcon, item.slot);
    final raw = style != 'box'
        ? SizedBox(
            height: box - 4,
            child: HammerSwing(
              active: item.live,
              child: image
                  ? Center(widthFactor: 1, child: AppIcon(item.selectedIcon, slot: item.slot, size: iconSize + 5))
                  : Icon(selected ? item.selectedIcon : item.icon, size: selected ? iconSize + 3 : iconSize, color: selected ? active : (colorful && ink == null ? c : faded)),
            ),
          )
        : AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      curve: selected ? Curves.easeOutBack : Curves.easeOut,
      width: selected ? box + 10 : box,
      height: box,
      transform: Matrix4.translationValues(0, selected ? -2 : 0, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(box * 0.38),
        color: image && selected ? c.withValues(alpha: 0.16) : null,
        gradient: image
            ? null
            : selected
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color.lerp(c, Colors.white, 0.25)!, c, Color.lerp(c, Colors.black, 0.25)!],
              )
            : (colorful
                ? LinearGradient(colors: [c.withValues(alpha: 0.10), c.withValues(alpha: 0.18)])
                : null),
        boxShadow: selected && !image
            ? [BoxShadow(color: c.withValues(alpha: 0.45), blurRadius: 12, offset: const Offset(0, 5))]
            : null,
        border: selected ? Border.all(color: image ? c.withValues(alpha: 0.35) : Colors.white.withValues(alpha: 0.7), width: 1) : null,
      ),
      child: HammerSwing(
        active: item.live,
        child: image
            ? Center(child: AppIcon(item.selectedIcon, slot: item.slot, size: selected ? iconSize + 9 : iconSize + 5))
            : Icon(selected ? item.selectedIcon : item.icon,
                size: iconSize, color: selected ? Colors.white : (colorful && ink == null ? c : faded)),
      ),
    );
    final icon = _NavMotion(selected: selected, child: raw);
    final mark = AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      width: selected ? (style == 'dot' ? 5 : 22) : 0,
      height: style == 'dot' ? 5 : 3,
      margin: const EdgeInsets.only(top: 2),
      decoration: BoxDecoration(color: active, borderRadius: BorderRadius.circular(3)),
    );
    final column = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          item.badge > 0 ? Badge(label: Text('${item.badge}'), backgroundColor: p.danger, child: icon) : icon,
          if (fineOn('navNames')) const SizedBox(height: 2),
          // النص كاملاً: يصغر قليلاً إذا ضاق المكان بدل قصه.
          if (fineOn('navNames')) Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1.5),
            child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              item.label,
              maxLines: 1,
              style: TextStyle(
                fontSize: _navLabelSize,
                fontWeight: TypographySpec.current.roles['nav']?.weight ?? (selected ? FontWeight.w900 : FontWeight.w600),
                color: selected ? active : (ink == null ? TypographySpec.current.roles['nav']?.color ?? faded : faded),
              ),
            ),
          ),
          ),
          if (style == 'dot' || style == 'line') mark,
        ],
      );
    // شريط أقصر من الرمز واسمه: يصغران معاً بدل أن يُقصا.
    final body = LayoutBuilder(builder: (_, box) => Center(child: FittedBox(fit: BoxFit.scaleDown, child: SizedBox(width: box.maxWidth, child: column))));
    return Semantics(label: fineOn('navNames') ? null : item.label, button: true, selected: selected, child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: style == 'pill' && selected
          ? Container(
              margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 1),
              decoration: BoxDecoration(color: active.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(16)),
              child: body,
            )
          : body,
    ));
  }
}

/// حركة الأيقونة حين تُختار: مرة واحدة، أو مستمرة ما دامت مختارة. تتوقف مع «تقليل الحركة» في الجهاز.
class _NavMotion extends StatefulWidget {
  final bool selected;
  final Widget child;
  const _NavMotion({required this.selected, required this.child});

  @override
  State<_NavMotion> createState() => _NavMotionState();
}

class _NavMotionState extends State<_NavMotion> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this);
  String _kind = 'none';

  void _sync(bool picked) {
    final kind = widget.selected && !MediaQuery.disableAnimationsOf(context) ? fineText('navMove') : 'none';
    final loop = const {'pulse', 'float'}.contains(kind);
    final time = Duration(milliseconds: (fine('navMoveSec') * 1000).round());
    if (kind == _kind && !picked && (!loop || _c.duration == time)) return;
    _kind = kind;
    _c.duration = time;
    if (kind == 'none') {
      _c.value = 0;
    } else {
      loop ? _c.repeat(reverse: true) : _c.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync(false);
  }

  @override
  void didUpdateWidget(_NavMotion old) {
    super.didUpdateWidget(old);
    _sync(widget.selected && !old.selected);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) {
          final t = _c.value;
          final m = switch (_kind) {
            'bounce' => Matrix4.translationValues(0, -12 * sin(pi * t), 0),
            'flip' => Matrix4.identity()..setEntry(3, 2, 0.004)..rotateY(2 * pi * Curves.easeInOut.transform(t)),
            'spin' => Matrix4.rotationZ(2 * pi * Curves.easeInOut.transform(t)),
            'shake' => Matrix4.rotationZ(0.3 * sin(6 * pi * t) * (1 - t)),
            'pulse' => Matrix4.diagonal3Values(1 + 0.14 * t, 1 + 0.14 * t, 1),
            'float' => Matrix4.translationValues(0, -6 * Curves.easeInOut.transform(t), 0),
            _ => Matrix4.identity(),
          };
          return Transform(transform: m, alignment: Alignment.center, child: child);
        },
      );
}

/// أيقونة عائمة بلا لوح: مجسّمة أو على زر بارز، وتنزل عند الضغط. صورتها تُستبدل من «أيقونات التطبيق».
class _BareIcon extends StatefulWidget {
  final NavItem item;
  final bool selected, colorful;
  final VoidCallback onTap;
  const _BareIcon({required this.item, required this.selected, required this.colorful, required this.onTap});

  static double get extent => fine('navBareSize') * fine('navBareGrow') + fine('navBareLift') + 10;

  @override
  State<_BareIcon> createState() => _BareIconState();
}

class _BareIconState extends State<_BareIcon> {
  bool _down = false;
  void _press(bool v) => setState(() => _down = v);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final item = widget.item, selected = widget.selected;
    final style = fineText('navBareStyle');
    final size = fine('navBareSize'), lift = fine('navBareLift'), shade = fine('navBareShade');
    final sunk = _down ? lift : 0.0;
    final ink = selected ? fineColor('navPickInk') ?? (widget.colorful ? item.color : p.primary) : fineColor('navInk') ?? (widget.colorful ? item.color : p.ink);
    final halo = [Shadow(color: p.surface, blurRadius: 3), Shadow(color: p.surface, blurRadius: 8), Shadow(color: Colors.black.withValues(alpha: shade * .6), blurRadius: 6, offset: Offset(0, lift))];
    final image = AppIcon.has(item.selectedIcon, item.slot);
    AppIcon art(double s, [Color? color]) => AppIcon(item.selectedIcon, slot: item.slot, size: s, color: color, solid: style != 'flat');

    final Widget icon;
    if (style == 'flat' && !image) {
      // الرمز المصمت أوضح من المفرّغ فوق الصور والنصوص.
      icon = Icon(item.selectedIcon, size: size * .8, color: ink, shadows: halo);
    } else if (style == 'coin' || style == 'tile') {
      final face = fineColor('navBareFace') ?? (selected ? Color.lerp(p.surface, ink, .22)! : p.surface);
      final radius = BorderRadius.circular(style == 'coin' ? size : size * .3);
      icon = Container(
        // الحافة السفلى سماكة الزر، وتختفي حين ينزل.
        padding: EdgeInsets.only(bottom: lift - sunk),
        margin: EdgeInsets.only(top: sunk),
        decoration: BoxDecoration(
          color: Color.lerp(face, Colors.black, .28),
          borderRadius: radius,
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: shade * .7), blurRadius: 10, offset: Offset(0, lift + 2))],
        ),
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: Colors.white.withValues(alpha: .7)),
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(face, Colors.white, .6)!, face, Color.lerp(face, Colors.black, .1)!]),
          ),
          child: art(size * .66),
        ),
      );
    } else {
      // ظل بشكل الصورة نفسها: حافة قريبة تفصلها عما خلفها، وظل أبعد يرفعها.
      Widget cast(double blur, double alpha) => ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
            child: ColorFiltered(colorFilter: ColorFilter.mode(Colors.black.withValues(alpha: alpha), BlendMode.srcIn), child: art(size)),
          );
      icon = Stack(clipBehavior: Clip.none, children: [
        if (shade > 0) ...[
          Transform.translate(offset: Offset(0, lift), child: cast(4, shade)),
          Transform.translate(offset: const Offset(0, .5), child: cast(1.2, shade * .8)),
        ],
        Transform.translate(offset: Offset(0, sunk), child: art(size)),
      ]);
    }
    final live = AnimatedScale(scale: selected ? fine('navBareGrow') : 1, duration: const Duration(milliseconds: 220), curve: Curves.easeOutBack, child: _NavMotion(selected: selected, child: HammerSwing(active: item.live, child: icon)));
    return Semantics(
      label: item.label,
      button: true,
      selected: selected,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: EdgeInsets.fromLTRB(4, 4, 4, 4 + size * (fine('navBareGrow') - 1) / 2),
                child: item.badge > 0 ? Badge(label: Text('${item.badge}'), backgroundColor: p.danger, child: live) : live,
              ),
              if (fineOn('navBareText'))
                Text(item.label, maxLines: 1, style: TextStyle(fontSize: _navLabelSize, height: 1.2, fontWeight: selected ? FontWeight.w900 : FontWeight.w700, color: ink, shadows: halo)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// اسم الكرة أسفلها داخل الشريط.
class _BallLabel extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _BallLabel({required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, maxLines: 1, style: TextStyle(fontSize: _navLabelSize, fontWeight: FontWeight.w900, color: color)),
            ),
          ),
        ),
      );
}

/// كرة مجسّمة تكبر وتصغر بهدوء داخل فجوتها، وتنضغط عند اللمس.
class NavBall extends StatefulWidget {
  final NavItem item;
  final double size;
  final bool selected;

  /// بداية الحركة من دورتها (0 إلى 1): كرتان متجاورتان تتناوبان.
  final double phase;
  final VoidCallback onTap;

  /// الاسم داخل الكرة تحت رمزها.
  final bool named;
  const NavBall({super.key, this.named = false, required this.item, required this.size, required this.onTap, this.selected = false, this.phase = 0});

  @override
  State<NavBall> createState() => _NavBallState();
}

class _NavBallState extends State<NavBall> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, value: widget.phase);
  bool _down = false;

  void _sync() {
    final on = fine('navPulse') > 0 && !MediaQuery.disableAnimationsOf(context);
    final time = Duration(milliseconds: (fine('navPulseSec') * 1000).round());
    if (!on) {
      _c
        ..stop()
        ..value = 0;
    } else if (!_c.isAnimating || _c.duration != time) {
      _c.duration = time;
      _c.repeat();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(NavBall old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _press(bool v) => setState(() => _down = v);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // زر الوسط بلون الثيم المختار، فلا يتعارض معه لونه الأساسي.
    final d = widget.size, dark = Theme.of(context).brightness == Brightness.dark;
    final c = !FineLook.themed ? widget.item.color : dark ? Color.lerp(p.primary, Colors.black, 0.3)! : p.primary;
    final style = widget.item.style.isEmpty ? fineText('navBallStyle') : widget.item.style;
    final round = style == 'sphere';
    final ink = widget.item.ink ?? fineColor('navBallInk') ?? (style == 'ring' ? c : Colors.white);
    final ball = Container(
      width: d,
      height: d,
      padding: EdgeInsets.all(d * 0.045),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: fineOn('navRing') ? [p.goldLight, p.gold, Color.lerp(p.gold, Colors.black, 0.25)!] : [c, c],
        ),
        boxShadow: [BoxShadow(color: c.withValues(alpha: widget.selected ? 0.6 : 0.4), blurRadius: 14, offset: const Offset(0, 6))],
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: style == 'ring' ? p.surface : null,
          border: style == 'ring' ? Border.all(color: c, width: d * 0.05) : null,
          gradient: switch (style) {
            'ring' => null,
            'flat' => LinearGradient(colors: [c, c]),
            'glass' => LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color.lerp(c, Colors.white, 0.35)!, c, Color.lerp(c, Colors.white, 0.2)!],
              ),
            _ => RadialGradient(
                center: const Alignment(-0.35, -0.5),
                radius: 1.05,
                colors: [Color.lerp(c, Colors.white, 0.6)!, c, Color.lerp(c, Colors.black, 0.42)!],
                stops: const [0, 0.5, 1],
              ),
          },
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // لمعة أعلى الكرة.
            if (round || style == 'glass') Align(
              alignment: const Alignment(0, -0.82),
              child: Container(
                width: d * 0.56,
                height: d * 0.28,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.all(Radius.elliptical(d * 0.28, d * 0.14)),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white.withValues(alpha: 0.6), Colors.white.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
            if (!widget.named)
              AppIcon(widget.item.icon, slot: widget.item.slot, color: ink, size: d * 0.5)
            else
              Padding(
                padding: EdgeInsets.fromLTRB(d * 0.09, d * 0.08, d * 0.09, d * 0.14),
                child: Column(
                  children: [
                    Expanded(flex: 5, child: FittedBox(child: AppIcon(widget.item.icon, slot: widget.item.slot, color: ink, size: d * 0.5))),
                    Expanded(
                      flex: 3,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(widget.item.label, maxLines: 1, style: TextStyle(color: ink, fontSize: _navLabelSize, height: 1.3, fontWeight: FontWeight.w900)),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
    final grow = fine('navPulse');
    final count = widget.item.badge;
    return Semantics(
      button: true,
      label: count > 0 ? '${widget.item.label} $count' : widget.item.label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: widget.onTap,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        child: AnimatedScale(
          scale: _down ? 0.9 : 1,
          duration: const Duration(milliseconds: 110),
          child: AnimatedBuilder(
            animation: _c,
            child: RepaintBoundary(
              child: count == 0
                  ? ball
                  : Badge(
                      label: RawText('$count'),
                      backgroundColor: p.danger,
                      largeSize: 20,
                      offset: Offset(-d * 0.06, d * 0.04),
                      child: ball,
                    ),
            ),
            builder: (_, child) => Transform.scale(scale: 1 + sin(_c.value * 2 * pi) * grow / 100, child: child),
          ),
        ),
      ),
    );
  }
}
