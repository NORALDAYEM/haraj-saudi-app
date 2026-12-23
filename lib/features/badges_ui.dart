import 'dart:math' as math;

import '../core/ui_text.dart';

import '../main.dart';
import 'cosmetic_fx.dart';
import 'ids_store.dart';
import 'ui_kit.dart';

Color badgeColor(String hex, [Color fallback = const Color(0xFFF5B942)]) {
  if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) return fallback;
  return Color(int.parse('FF${hex.substring(1)}', radix: 16));
}

IconData badgeIcon(String name) => switch (name) {
      'shopping_bag' => Icons.shopping_bag_rounded,
      'storefront' => Icons.storefront_rounded,
      'local_shipping' => Icons.local_shipping_rounded,
      'bolt' => Icons.bolt_rounded,
      'shield' => Icons.shield_rounded,
      'support' => Icons.support_agent_rounded,
      'star' => Icons.star_rounded,
      'crown' => Icons.workspace_premium_rounded,
      'heart' => Icons.favorite_rounded,
      'gavel' => Icons.gavel_rounded,
      _ => Icons.military_tech_rounded,
    };

/// ألوان إطار البروفايل حسب المستوى.
List<Color> tierColors(int tier, bool staff) {
  if (staff) return const [Color(0xFF7C3AED), Color(0xFFF5B942), Color(0xFFA78BFA), Color(0xFF7C3AED)];
  return switch (tier) {
    1 => const [Color(0xFF8C5A2B), Color(0xFFCD7F32), Color(0xFFE8B184), Color(0xFF8C5A2B)],
    2 => const [Color(0xFF8E99A6), Color(0xFFE5E9EE), Color(0xFFB8C1CC), Color(0xFF8E99A6)],
    3 => const [Color(0xFFB8860B), Color(0xFFFFE08A), Color(0xFFF5B942), Color(0xFFB8860B)],
    4 => const [Color(0xFF38BDF8), Color(0xFFE0F7FF), Color(0xFFA78BFA), Color(0xFF38BDF8)],
    _ => const [],
  };
}

/// صورة البروفايل مع إطار فخم حسب مستوى الحساب، وشارة التوثيق على الصورة نفسها.
/// الذهبي والماسي والإدارة: حلقة متدرجة تدور مع توهج.
class TierAvatar extends StatefulWidget {
  final String source;
  final String name;
  final double radius;
  final int tier;
  final bool staff;
  final bool verified;
  const TierAvatar({
    super.key,
    required this.source,
    required this.name,
    this.radius = 46,
    this.tier = 0,
    this.staff = false,
    this.verified = false,
    this.frame,
  });

  /// إطار مشترى من متجر الزينة (يتقدم على إطار المستوى).
  final CosmeticItem? frame;

  @override
  State<TierAvatar> createState() => _TierAvatarState();
}

class _TierAvatarState extends State<TierAvatar> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 6));

  bool get _animated =>
      widget.staff || widget.tier >= 3 || (widget.frame != null && widget.frame!.effect != 'none');

  @override
  void initState() {
    super.initState();
    if (_animated) _c.repeat();
  }

  @override
  void didUpdateWidget(covariant TierAvatar old) {
    super.didUpdateWidget(old);
    if (_animated && !_c.isAnimating) _c.repeat();
    if (!_animated && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fc = cosmeticColors(widget.frame);
    final colors = fc.isNotEmpty ? [...fc, fc.first] : tierColors(widget.tier, widget.staff);
    final strong = widget.tier >= 3 || widget.staff || (widget.frame != null && widget.frame!.rarity >= 3);
    final ring = colors.isEmpty ? 0.0 : (strong ? 4.0 : 3.0) + (widget.frame?.rarity ?? 0) * 0.4;
    final size = (widget.radius + ring + 2) * 2;
    final glow = colors.isEmpty ? null : colors[1];
    final avatar = AppAvatar(source: widget.source, name: widget.name, radius: widget.radius, ring: colors.isEmpty);
    // حركة فاخرة مرسومة (تاج، أجنحة، نار...) خلف الصورة وأمامها.
    final fx = widget.frame != null && kFrameFx.contains(widget.frame!.effect) ? widget.frame!.effect : null;
    Widget fxLayer(bool front) => Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: FrameFxPainter(effect: fx!, colors: fc, anim: _c, front: front),
            ),
          ),
        );
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          if (fx != null) fxLayer(false),
          if (colors.isNotEmpty)
            AnimatedBuilder(
              animation: _c,
              builder: (context, _) => Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: SweepGradient(colors: colors, transform: GradientRotation(_c.value * 2 * math.pi)),
                  boxShadow: [
                    if (glow != null)
                      BoxShadow(
                        color: glow.withValues(
                            alpha: strong ? 0.35 + 0.25 * math.sin(_c.value * 2 * math.pi).abs() : 0.25),
                        blurRadius: widget.tier >= 4 || (widget.frame?.rarity ?? 0) >= 4 ? 22 : 14,
                        spreadRadius: widget.tier >= 4 || (widget.frame?.rarity ?? 0) >= 4 ? 2 : 0,
                      ),
                  ],
                ),
              ),
            ),
          if (colors.isNotEmpty)
            Container(
              width: (widget.radius + 2) * 2,
              height: (widget.radius + 2) * 2,
              decoration: BoxDecoration(shape: BoxShape.circle, color: p.surface),
            ),
          avatar,
          if (widget.frame != null && widget.frame!.imageUrl.startsWith('https://'))
            IgnorePointer(
              child: Image.network(widget.frame!.imageUrl,
                  width: size + 8, height: size + 8, fit: BoxFit.contain, errorBuilder: (context, error, stack) => const SizedBox()),
            ),
          if (fx != null) fxLayer(true),
          if (widget.verified)
            PositionedDirectional(
              end: ring,
              bottom: ring,
              child: Container(
                padding: const EdgeInsets.all(1.5),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 3)],
                ),
                // شارة التوثيق واضحة حتى على الصور الصغيرة.
                child: Icon(Icons.verified_rounded,
                    color: p.verifiedBlue, size: (widget.radius * 0.5).clamp(13.0, 40.0)),
              ),
            ),
        ],
      ),
    );
  }
}

/// وسام لامع: كلما ارتفع المستوى زاد اللمعان والحركة.
class BadgeMedal extends StatefulWidget {
  final BadgeInfo badge;
  final double size;
  final VoidCallback? onTap;
  const BadgeMedal({super.key, required this.badge, this.size = 58, this.onTap});

  @override
  State<BadgeMedal> createState() => _BadgeMedalState();
}

class _BadgeMedalState extends State<BadgeMedal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 3400 - widget.badge.level.clamp(0, 3) * 700),
  );

  bool get _shiny => widget.badge.level >= 1 || widget.badge.isStaff;

  @override
  void initState() {
    super.initState();
    if (_shiny) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.badge;
    final c = badgeColor(b.color);
    final hsl = HSLColor.fromColor(c);
    final dark = hsl.withLightness((hsl.lightness - 0.22).clamp(0.0, 1.0)).toColor();
    final light = hsl.withLightness((hsl.lightness + 0.18).clamp(0.0, 1.0)).toColor();
    final s = widget.size;
    final high = b.level >= 2 || b.isStaff;
    return GestureDetector(
      onTap: widget.onTap,
      child: SizedBox(
        width: s + 18,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _c,
              builder: (context, child) {
                final t = _c.value;
                final pulse = high ? 1 + 0.04 * math.sin(t * 2 * math.pi) : 1.0;
                return Transform.scale(
                  scale: pulse,
                  child: Container(
                    width: s,
                    height: s,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [light, c, dark], stops: const [0.0, 0.55, 1.0]),
                      border: Border.all(color: light, width: 2),
                      boxShadow: [
                        BoxShadow(color: c.withValues(alpha: high ? 0.55 : 0.3), blurRadius: high ? 16 : 8, offset: const Offset(0, 3)),
                      ],
                    ),
                    child: ClipOval(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Center(
                            child: b.iconUrl.startsWith('https://')
                                ? Padding(
                                    padding: EdgeInsets.all(s * 0.16),
                                    child: Image.network(b.iconUrl,
                                        fit: BoxFit.contain,
                                        errorBuilder: (context, error, stack) =>
                                            Icon(badgeIcon(b.icon), color: Colors.white, size: s * 0.5)),
                                  )
                                : Icon(badgeIcon(b.icon), color: Colors.white, size: s * 0.5,
                                    shadows: const [Shadow(color: Color(0x66000000), blurRadius: 4)]),
                          ),
                          if (_shiny)
                            // لمعة تمر على الوسام.
                            Transform.translate(
                              offset: Offset((t * 2.4 - 1.2) * s, 0),
                              child: Transform.rotate(
                                angle: -0.5,
                                child: Container(
                                  width: s * 0.28,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(colors: [
                                      Colors.white.withValues(alpha: 0),
                                      Colors.white.withValues(alpha: high ? 0.75 : 0.45),
                                      Colors.white.withValues(alpha: 0),
                                    ]),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(b.name,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: s < 46 ? 9.5 : 11, fontWeight: FontWeight.w800, color: context.palette.ink)),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(b.levelName,
                  maxLines: 1, style: TextStyle(fontSize: s < 46 ? 8.5 : 10, color: dark, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}

/// صف الأوسمة في صفحة المستخدم.
class BadgesStrip extends StatelessWidget {
  final List<BadgeInfo> badges;
  final void Function(BadgeInfo)? onTap;
  /// في ملفي الشخصي تظهر المخفية باهتة لأستطيع إظهارها.
  final bool showHidden;
  /// حجم الوسام (أصغر داخل مستطيل الأوسمة).
  final double medalSize;
  const BadgesStrip({super.key, required this.badges, this.onTap, this.showHidden = false, this.medalSize = 58});

  @override
  Widget build(BuildContext context) {
    final visible = badges.where((b) => showHidden || !b.hidden).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: medalSize + 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: medalSize < 46 ? 10 : 16, vertical: 6),
        itemCount: visible.length,
        separatorBuilder: (context, index) => SizedBox(width: medalSize < 46 ? 2 : 6),
        itemBuilder: (context, i) => Opacity(
          opacity: visible[i].hidden ? 0.4 : 1,
          child: BadgeMedal(
            size: medalSize,
            badge: visible[i],
            onTap: () => onTap != null ? onTap!(visible[i]) : showBadgeDetails(context, visible[i]),
          ),
        ),
      ),
    );
  }
}

/// الأوسمة داخل مستطيل مميز: خلفية متدرجة بإطار ذهبي، وعنوان بعدد الأوسمة، والأوسمة داخله.
class BadgesShowcase extends StatelessWidget {
  final List<BadgeInfo> badges;
  final void Function(BadgeInfo)? onTap;
  final bool showHidden;
  final EdgeInsetsGeometry margin;
  const BadgesShowcase({
    super.key,
    required this.badges,
    this.onTap,
    this.showHidden = false,
    this.margin = const EdgeInsets.fromLTRB(16, 8, 16, 2),
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final visible = badges.where((b) => showHidden || !b.hidden).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    final dark = Theme.of(context).brightness == Brightness.dark;
    // مستطيل صغير بعرض الأوسمة فقط (ولا يتجاوز عرض الشاشة).
    return LayoutBuilder(builder: (context, c) {
      final avail = c.maxWidth - margin.horizontal;
      final upper = avail.isFinite && avail > 0 ? avail : 600.0;
      final want = math.min(math.max(visible.length * 56.0 + 26, 150.0), upper);
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: SizedBox(width: want + margin.horizontal, child: _box(context, p, dark, visible.length)),
      );
    });
  }

  Widget _box(BuildContext context, HarajPalette p, bool dark, int count) {
    return Container(
      margin: margin,
      padding: const EdgeInsets.all(1.2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(colors: [p.goldLight, p.gold, p.primary, p.gold, p.goldLight]),
        boxShadow: [
          BoxShadow(color: p.gold.withValues(alpha: 0.2), blurRadius: 10, offset: const Offset(0, 4)),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: dark
                ? const [Color(0xFF1E1B4B), Color(0xFF0F172A)]
                : [Color.lerp(p.card, p.gold, 0.08)!, Color.lerp(p.card, p.primaryLight, 0.14)!],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(colors: [p.goldLight, p.gold]),
                    ),
                    child: const Icon(Icons.military_tech_rounded, color: Colors.white, size: 13),
                  ),
                  const SizedBox(width: 6),
                  Text('الأوسمة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: p.ink)),
                  const SizedBox(width: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: p.gold.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: p.gold.withValues(alpha: 0.6)),
                    ),
                    child: Text('$count', style: TextStyle(color: p.gold, fontWeight: FontWeight.w900, fontSize: 10.5)),
                  ),
                  const Spacer(),
                  Icon(Icons.auto_awesome_rounded, color: p.gold.withValues(alpha: 0.8), size: 13),
                ],
              ),
            ),
            BadgesStrip(badges: badges, onTap: onTap, showHidden: showHidden, medalSize: 36),
          ],
        ),
      ),
    );
  }
}

Future<void> showBadgeDetails(BuildContext context, BadgeInfo b, {ValueChanged<bool>? onToggleHidden}) {
  final p = context.palette;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BadgeMedal(badge: b, size: 96),
            const SizedBox(height: 10),
            if (b.description.isNotEmpty)
              Text(b.description, textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
            const SizedBox(height: 10),
            if (b.kind == 'auto' && b.value != null)
              Text(
                b.next == null
                    ? 'وصل لأعلى مستوى 🏆 (${b.value})'
                    : 'التقدم: ${b.value} من ${b.next} للمستوى التالي',
                style: TextStyle(color: p.ink, fontWeight: FontWeight.w700),
              ),
            if (b.kind == 'auto' && b.next != null && b.value != null) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: (b.value! / b.next!).clamp(0.0, 1.0),
                  minHeight: 8,
                  color: badgeColor(b.color),
                  backgroundColor: p.border,
                ),
              ),
            ],
            if (onToggleHidden != null) ...[
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('إظهار في ملفي'),
                value: !b.hidden,
                onChanged: (v) {
                  Navigator.pop(ctx);
                  onToggleHidden(!v);
                },
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

// ─────────────────────────── زينة البروفايل ───────────────────────────

List<Color> cosmeticColors(CosmeticItem? it) =>
    it == null ? const [] : [for (final c in it.colors) badgeColor(c, const Color(0xFFF5B942))];

/// اسم المستخدم بلون الزينة المشتراة (تدرج، لمعان، قوس قزح متحرك).
class StyledName extends StatefulWidget {
  final String name;
  final CosmeticItem? style;
  final CosmeticItem? badge;
  final TextStyle textStyle;
  const StyledName({super.key, required this.name, this.style, this.badge, required this.textStyle});

  @override
  State<StyledName> createState() => _StyledNameState();
}

class _StyledNameState extends State<StyledName> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 3));

  bool get _animated =>
      (widget.style != null && widget.style!.effect != 'none') || (widget.badge != null && widget.badge!.effect != 'none');

  @override
  void initState() {
    super.initState();
    if (_animated) _c.repeat();
  }

  @override
  void didUpdateWidget(covariant StyledName oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_animated && !_c.isAnimating) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cols = cosmeticColors(widget.style);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value;
        Widget text = RawText(widget.name, overflow: TextOverflow.ellipsis, style: widget.textStyle);
        if (cols.isNotEmpty) {
          final colors = cols.length == 1 ? [cols.first, Color.lerp(cols.first, Colors.white, 0.45)!] : cols;
          final effect = widget.style!.effect;
          if (effect == 'neon') {
            // أنبوب نيون: قلب فاتح وتوهج متعدد الطبقات مع وميض خاطف.
            final flicker = (t > 0.42 && t < 0.445) || (t > 0.47 && t < 0.49) ? 0.3 : 1.0;
            text = RawText(
              widget.name,
              overflow: TextOverflow.ellipsis,
              style: widget.textStyle.copyWith(
                color: Color.lerp(colors.first, Colors.white, 0.55),
                shadows: [
                  Shadow(color: colors.first.withValues(alpha: flicker), blurRadius: 4),
                  Shadow(color: colors.first.withValues(alpha: 0.85 * flicker), blurRadius: 10),
                  Shadow(color: colors.last.withValues(alpha: 0.6 * flicker), blurRadius: 20),
                ],
              ),
            );
          } else {
            final Gradient gradient;
            if (effect == 'fire') {
              // لهب يصعد للأعلى.
              gradient = LinearGradient(
                colors: [colors.first, colors[1 % colors.length], colors.last, colors[1 % colors.length]],
                begin: Alignment(0, 1 - 4 * t),
                end: Alignment(0, -1 - 4 * t),
                tileMode: TileMode.mirror,
              );
            } else if (effect == 'aurora') {
              gradient = LinearGradient(
                colors: [...colors, colors.first],
                begin: Alignment(-1 - 2 * t, -0.6),
                end: Alignment(1 - 2 * t, 0.6),
                tileMode: TileMode.repeated,
              );
            } else if (effect == 'sparkle') {
              gradient = LinearGradient(
                colors: [colors.first, Color.lerp(colors.last, Colors.white, 0.6)!, colors.last, colors.first],
                begin: Alignment(-1 - 4 * t, 0),
                end: Alignment(1 - 4 * t, 0),
                tileMode: TileMode.mirror,
              );
            } else {
              gradient = LinearGradient(
                colors: effect == 'rainbow' ? [...colors, colors.first] : colors,
                begin: Alignment(-1 + 2 * t * (effect == 'none' ? 0 : 1) - 1, 0),
                end: Alignment(1 + 2 * t * (effect == 'none' ? 0 : 1), 0),
                tileMode: TileMode.mirror,
              );
            }
            final glowing = effect == 'fire' || effect == 'aurora' || effect == 'glow' || effect == 'rainbow';
            text = ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: gradient.createShader,
              child: RawText(
                widget.name,
                overflow: TextOverflow.ellipsis,
                style: glowing
                    ? widget.textStyle.copyWith(shadows: [
                        Shadow(
                          color: Colors.black.withValues(alpha: 0.6 + 0.3 * math.sin(t * 2 * math.pi).abs()),
                          blurRadius: effect == 'fire' ? 10 : 8,
                        ),
                      ])
                    : widget.textStyle,
              ),
            );
          }
          if (effect == 'sparkle' || effect == 'fire') {
            text = Stack(
              clipBehavior: Clip.none,
              children: [
                text,
                Positioned.fill(
                  child: IgnorePointer(child: CustomPaint(painter: NameFxPainter(effect: effect, colors: colors, t: t))),
                ),
              ],
            );
          }
        }
        final b = widget.badge;
        final fontSize = widget.textStyle.fontSize ?? 18;
        Widget? badge;
        if (b != null) {
          if (b.imageUrl.startsWith('https://')) {
            badge = Image.network(b.imageUrl, width: 22, height: 22, errorBuilder: (context, error, stack) => const SizedBox());
          } else if (kBadgeFx.contains(b.effect)) {
            final bh = fontSize * 1.15;
            badge = CustomPaint(
              size: Size(bh * BadgeFxPainter.aspect(b.effect), bh),
              painter: BadgeFxPainter(effect: b.effect, colors: cosmeticColors(b), t: t),
            );
          } else {
            badge = Transform.scale(
              scale: b.effect == 'pulse' ? 1 + 0.15 * math.sin(t * 2 * math.pi).abs() : 1,
              child: Text(b.emoji, style: TextStyle(fontSize: fontSize * 0.95)),
            );
          }
        }
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: text),
            if (badge != null) ...[const SizedBox(width: 5), badge],
          ],
        );
      },
    );
  }
}

/// ندرة قطعة الزينة: الاسم واللون.
({String label, Color color}) rarityOf(int r) => switch (r) {
      1 => (label: 'عادي', color: const Color(0xFF94A3B8)),
      2 => (label: 'مميز', color: const Color(0xFF34D399)),
      3 => (label: 'نادر', color: const Color(0xFF60A5FA)),
      4 => (label: 'أسطوري', color: const Color(0xFFC084FC)),
      _ => (label: 'ملكي', color: const Color(0xFFF5B942)),
    };

const _storeBg = Color(0xFF0B0718);
const _cardTop = Color(0xFF241550);
const _cardBottom = Color(0xFF0E0A1F);
const _storeGold = Color(0xFFF5B942);

/// متجر الزينة الفاخر: إطارات وأسماء وعلامات وتأثيرات غلاف متحركة بالعملات الذهبية.
class CosmeticStorePage extends StatefulWidget {
  final HarajState st;
  /// التبويب المفتوح أولاً: frame | nameStyle | nameBadge | coverEffect | ids | mine.
  final String initialTab;
  const CosmeticStorePage(this.st, {super.key, this.initialTab = 'frame'});

  @override
  State<CosmeticStorePage> createState() => _CosmeticStorePageState();
}

class _CosmeticStorePageState extends State<CosmeticStorePage> with SingleTickerProviderStateMixin {
  bool _loading = true;
  String? _busy;

  // كل ما يُشترى بالعملات في مكان واحد: القطع، والأرقام المميزة، ومشترياتي.
  static const _tabs = {
    'frame': ('الإطارات', Icons.radio_button_checked_rounded),
    'nameStyle': ('الأسماء', Icons.text_fields_rounded),
    'nameBadge': ('العلامات', Icons.workspace_premium_rounded),
    'coverEffect': ('الغلاف', Icons.auto_awesome_rounded),
    'ids': ('الأرقام', Icons.tag_rounded),
    'mine': ('مشترياتي', Icons.receipt_long_rounded),
  };
  static final _keys = _tabs.keys.toList();

  late final TabController _tab = TabController(
    length: _tabs.length,
    vsync: this,
    initialIndex: math.max(0, _keys.indexOf(widget.initialTab)),
  )..addListener(() {
      if (mounted) setState(() {});
    });

  bool get _itemsTab => _tab.index < 4;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      await widget.st.fetchCosmetics();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _act(CosmeticItem it, {BuildContext? sheet, bool renew = false}) async {
    final st = widget.st;
    final owned = st.ownedCosmetics.contains(it.id) && !renew;
    final equipped = st.myCosmetics[it.type]?.id == it.id;
    if (!owned) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(renew ? 'تجديد «${it.name}»؟' : 'شراء «${it.name}»؟'),
          content: Text('السعر ${it.price} عملة ذهبية، ورصيدك ${st.goldCoins}.'
              '${it.durationDays > 0 ? '\nالمدة ${it.durationDays} يوم${renew ? ' تُضاف للمدة المتبقية' : ''}، وتجدها في «مشترياتي».' : '\nملكية دائمة.'}'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('شراء')),
          ],
        ),
      );
      if (yes != true) return;
    }
    setState(() => _busy = it.id);
    try {
      if (!owned) {
        await st.buyCosmetic(it);
        if (mounted) showAppSnack(context, 'مبروك! «${it.name}» صار في ملفك');
      } else {
        await st.equipCosmetic(it.type, equipped ? null : it.id);
      }
      if (sheet != null && sheet.mounted) Navigator.pop(sheet);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    return AnimatedBuilder(
      animation: st,
      builder: (context, _) => Scaffold(
            backgroundColor: _storeBg,
            appBar: AppBar(
              backgroundColor: _storeBg,
              foregroundColor: Colors.white,
              surfaceTintColor: Colors.transparent,
              iconTheme: const IconThemeData(color: Colors.white),
              title: const Text('متجر الزينة', style: TextStyle(fontWeight: FontWeight.w900)),
              actions: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 5, 4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: _storeGold.withValues(alpha: 0.7)),
                        color: Colors.white.withValues(alpha: 0.06),
                      ),
                      child: Row(children: [
                        Text('${st.goldCoins}', style: const TextStyle(fontWeight: FontWeight.w900, color: _storeGold)),
                        const SizedBox(width: 6),
                        const GoldCoin3D(size: 20),
                      ]),
                    ),
                  ),
                ),
              ],
              bottom: TabBar(
                controller: _tab,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: _storeGold,
                unselectedLabelColor: Colors.white60,
                indicatorColor: _storeGold,
                dividerColor: Colors.white12,
                labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                tabs: [
                  for (final t in _tabs.values) Tab(text: t.$1, icon: Icon(t.$2, size: 20), height: 54),
                ],
              ),
            ),
            body: Column(
              children: [
                // منصة العرض لقطع الزينة فقط.
                if (_itemsTab) _stage(st),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator(color: _storeGold))
                      : TabBarView(
                          controller: _tab,
                          children: [
                            for (final type in _keys.take(4))
                              Builder(builder: (context) {
                                final items = st.cosmeticCatalog.where((x) => x.type == type).toList();
                                if (items.isEmpty) {
                                  return const Center(
                                    child: Text('لا توجد قطع في هذا القسم حالياً', style: TextStyle(color: Colors.white60)),
                                  );
                                }
                                return GridView.builder(
                                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
                                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    mainAxisSpacing: 12,
                                    crossAxisSpacing: 12,
                                    childAspectRatio: 0.7,
                                  ),
                                  itemCount: items.length,
                                  itemBuilder: (_, i) => _card(items[i]),
                                );
                              }),
                            if (st.enableIdStore)
                              IdStoreView(st)
                            else
                              const Center(
                                child: Text('متجر الأرقام المميزة متوقف حالياً', style: TextStyle(color: Colors.white60)),
                              ),
                            MyPurchasesView(
                              st: st,
                              // تأثير الغلاف يحتاج مساحة محددة ليعرض حركته.
                              preview: (it) => it.type == 'coverEffect'
                                  ? SizedBox(width: 112, height: 92, child: _preview(it))
                                  : _preview(it, scale: 0.9),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
    );
  }

  /// منصة العرض: صورتك واسمك بالزينة المستخدمة الآن.
  Widget _stage(HarajState st, {CosmeticItem? trying, double avatar = 30, double height = 128}) {
    final eq = {...st.myCosmetics};
    if (trying != null) eq[trying.type] = trying;
    return Container(
      height: height,
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2E1065), Color(0xFF120B2B), Color(0xFF1E1B4B)],
        ),
        border: Border.all(color: _storeGold.withValues(alpha: 0.45)),
        boxShadow: [BoxShadow(color: const Color(0xFF7C3AED).withValues(alpha: 0.35), blurRadius: 20)],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -0.2),
                  radius: 0.9,
                  colors: [Color(0x55F5B942), Color(0x00000000)],
                ),
              ),
            ),
            if (eq['coverEffect'] != null) CoverFx(key: ValueKey(eq['coverEffect']!.id), item: eq['coverEffect']!),
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TierAvatar(
                    key: ValueKey('stage-${eq['frame']?.id}'),
                    source: st.avatarSource,
                    name: st.userName,
                    radius: avatar,
                    tier: st.myTier,
                    staff: st.myStaff,
                    verified: st.kycStatus == KycStatus.verified,
                    frame: eq['frame'],
                  ),
                  const SizedBox(width: 22),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StyledName(
                          key: ValueKey('stage-name-${eq['nameStyle']?.id}-${eq['nameBadge']?.id}'),
                          name: st.userName.isEmpty ? 'اسمك' : st.userName,
                          style: eq['nameStyle'],
                          badge: eq['nameBadge'],
                          textStyle: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Colors.white),
                        ),
                        const SizedBox(height: 4),
                        Text(trying == null ? 'زينتك الحالية' : 'معاينة «${trying.name}»',
                            style: const TextStyle(color: Colors.white60, fontSize: 11.5)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _preview(CosmeticItem it, {double scale = 1}) {
    final st = widget.st;
    switch (it.type) {
      case 'frame':
        return TierAvatar(key: ValueKey('p-${it.id}'), source: st.avatarSource, name: st.userName, radius: 28 * scale, frame: it);
      case 'nameStyle':
        return StyledName(
          key: ValueKey('p-${it.id}'),
          name: st.userName.isEmpty ? 'اسمك' : st.userName,
          style: it,
          textStyle: TextStyle(fontSize: 17 * scale, fontWeight: FontWeight.w900, color: Colors.white),
        );
      case 'nameBadge':
        return StyledName(
          key: ValueKey('p-${it.id}'),
          name: 'اسمك',
          badge: it,
          textStyle: TextStyle(fontSize: 17 * scale, fontWeight: FontWeight.w900, color: Colors.white),
        );
      default:
        return ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: 84 * scale,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF1E3A5F), Color(0xFF0F172A)],
                    ),
                  ),
                ),
                CoverFx(key: ValueKey('p-${it.id}'), item: it),
              ],
            ),
          ),
        );
    }
  }

  Widget _card(CosmeticItem it) {
    final st = widget.st;
    final owned = st.ownedCosmetics.contains(it.id);
    final equipped = st.myCosmetics[it.type]?.id == it.id;
    final rarity = rarityOf(it.rarity);
    final animated = it.effect != 'none';
    return GestureDetector(
      onTap: () => _openSheet(it),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_cardTop, _cardBottom]),
          border: Border.all(
            color: equipped ? _storeGold : rarity.color.withValues(alpha: 0.6),
            width: equipped ? 2 : 1.2,
          ),
          boxShadow: [BoxShadow(color: rarity.color.withValues(alpha: 0.1 + 0.05 * it.rarity), blurRadius: 6.0 + 3 * it.rarity)],
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.15),
                    radius: 0.75,
                    colors: [rarity.color.withValues(alpha: 0.22), Colors.transparent],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                children: [
                  Row(
                    children: [
                      _pill(rarity.label, rarity.color),
                      const Spacer(),
                      if (animated) _pill('متحرك', Colors.white70, icon: Icons.play_circle_fill_rounded),
                    ],
                  ),
                  if (it.durationDays > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: owned && st.cosmeticDaysLeft(it.id) != null
                            ? _pill('متبقي ${st.cosmeticDaysLeft(it.id)} يوم', _storeGold, icon: Icons.timer_outlined)
                            : _pill('${it.durationDays} يوم', Colors.white70, icon: Icons.timer_outlined),
                      ),
                    ),
                  Expanded(child: Center(child: RepaintBoundary(child: _preview(it)))),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(it.name,
                        maxLines: 1,
                        style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white, fontSize: 13.5)),
                  ),
                  const SizedBox(height: 8),
                  _actionButton(it, owned: owned, equipped: equipped),
                ],
              ),
            ),
            if (owned)
              PositionedDirectional(
                top: 0,
                end: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: const BoxDecoration(
                    color: _storeGold,
                    borderRadius: BorderRadiusDirectional.only(topEnd: Radius.circular(19), bottomStart: Radius.circular(12)),
                  ),
                  child: const Text('مملوك', style: TextStyle(color: Colors.black, fontSize: 10.5, fontWeight: FontWeight.w900)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _pill(String text, Color color, {IconData? icon}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: color.withValues(alpha: 0.14),
          border: Border.all(color: color.withValues(alpha: 0.6), width: 0.8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 11, color: color), const SizedBox(width: 3)],
            Text(text, style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w800)),
          ],
        ),
      );

  Widget _actionButton(CosmeticItem it, {required bool owned, required bool equipped, BuildContext? sheet}) {
    final busy = _busy == it.id;
    return SizedBox(
      width: double.infinity,
      height: 36,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(
            colors: owned
                ? (equipped ? const [Color(0xFF059669), Color(0xFF047857)] : const [Color(0xFF7C3AED), Color(0xFF5B21B6)])
                : const [Color(0xFFFFE08A), Color(0xFFF5B942), Color(0xFFB8860B)],
          ),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 4, offset: const Offset(0, 2))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: busy ? null : () => _act(it, sheet: sheet),
            child: Center(
              child: busy
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!owned) ...[const GoldCoin3D(size: 16), const SizedBox(width: 5)],
                        Text(
                          owned ? (equipped ? 'مُستخدم ✓' : 'استخدام') : '${it.price}',
                          style: TextStyle(
                            color: owned ? Colors.white : const Color(0xFF3B2A00),
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  /// معاينة كبيرة للقطعة على صورتك قبل الشراء.
  void _openSheet(CosmeticItem it) {
    final rarity = rarityOf(it.rarity);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _cardBottom,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (sheet) => AnimatedBuilder(
        animation: widget.st,
        builder: (sheet, _) {
          final st = widget.st;
          final owned = st.ownedCosmetics.contains(it.id);
          final equipped = st.myCosmetics[it.type]?.id == it.id;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4))),
                  const SizedBox(height: 6),
                  _stage(st, trying: it, avatar: 46, height: 190),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(it.name, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                      ),
                      _pill(rarity.label, rarity.color),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      owned ? (equipped ? 'تستخدمها الآن' : 'تملكها، يمكنك استخدامها') : 'السعر ${it.price} عملة ذهبية',
                      style: const TextStyle(color: Colors.white60),
                    ),
                  ),
                  if (it.durationDays > 0)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        owned && st.cosmeticDaysLeft(it.id) != null
                            ? 'متبقي ${st.cosmeticDaysLeft(it.id)} يوم، ويمكنك التجديد قبل الانتهاء'
                            : 'المدة ${it.durationDays} يوم من تاريخ الشراء',
                        style: const TextStyle(color: _storeGold, fontWeight: FontWeight.w700),
                      ),
                    ),
                  const SizedBox(height: 14),
                  _actionButton(it, owned: owned, equipped: equipped, sheet: sheet),
                  if (owned && it.durationDays > 0) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(foregroundColor: _storeGold, side: const BorderSide(color: _storeGold)),
                        onPressed: _busy == null ? () => _act(it, sheet: sheet, renew: true) : null,
                        icon: const Icon(Icons.autorenew_rounded),
                        label: Text('تجديد ${it.durationDays} يوم • ${it.price}'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
