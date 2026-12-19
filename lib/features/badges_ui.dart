import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../main.dart';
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
  });

  @override
  State<TierAvatar> createState() => _TierAvatarState();
}

class _TierAvatarState extends State<TierAvatar> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 6));

  bool get _animated => widget.staff || widget.tier >= 3;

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
    final colors = tierColors(widget.tier, widget.staff);
    final ring = colors.isEmpty ? 0.0 : (widget.tier >= 3 || widget.staff ? 4.0 : 3.0);
    final size = (widget.radius + ring + 2) * 2;
    final glow = colors.isEmpty ? null : colors[1];
    final avatar = AppAvatar(source: widget.source, name: widget.name, radius: widget.radius, ring: colors.isEmpty);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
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
                            alpha: widget.tier >= 3 || widget.staff
                                ? 0.35 + 0.25 * math.sin(_c.value * 2 * math.pi).abs()
                                : 0.25),
                        blurRadius: widget.tier >= 4 ? 22 : 14,
                        spreadRadius: widget.tier >= 4 ? 2 : 0,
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
          if (widget.verified)
            PositionedDirectional(
              end: ring,
              bottom: ring,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(color: p.surface, shape: BoxShape.circle),
                child: Icon(Icons.verified_rounded, color: p.verifiedBlue, size: widget.radius * 0.5),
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
            Text(b.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: context.palette.ink)),
            Text(b.levelName,
                maxLines: 1, style: TextStyle(fontSize: 10, color: dark, fontWeight: FontWeight.w700)),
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
  const BadgesStrip({super.key, required this.badges, this.onTap, this.showHidden = false});

  @override
  Widget build(BuildContext context) {
    final visible = badges.where((b) => showHidden || !b.hidden).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 104,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        itemCount: visible.length,
        separatorBuilder: (context, index) => const SizedBox(width: 6),
        itemBuilder: (context, i) => Opacity(
          opacity: visible[i].hidden ? 0.4 : 1,
          child: BadgeMedal(
            badge: visible[i],
            onTap: () => onTap != null ? onTap!(visible[i]) : showBadgeDetails(context, visible[i]),
          ),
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
