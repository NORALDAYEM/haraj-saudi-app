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
        Widget text = Text(widget.name, overflow: TextOverflow.ellipsis, style: widget.textStyle);
        if (cols.isNotEmpty) {
          final colors = cols.length == 1 ? [cols.first, cols.first] : cols;
          final effect = widget.style!.effect;
          text = ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (r) => LinearGradient(
              colors: effect == 'rainbow' ? [...colors, colors.first] : colors,
              begin: Alignment(-1 + 2 * t * (effect == 'none' ? 0 : 1) - 1, 0),
              end: Alignment(1 + 2 * t * (effect == 'none' ? 0 : 1), 0),
              tileMode: TileMode.mirror,
            ).createShader(r),
            child: text,
          );
          if (effect == 'glow' || effect == 'rainbow') {
            text = DecoratedBox(
              decoration: BoxDecoration(
                boxShadow: [BoxShadow(color: colors.first.withValues(alpha: 0.25 + 0.2 * math.sin(t * 2 * math.pi).abs()), blurRadius: 14)],
              ),
              child: text,
            );
          }
        }
        final b = widget.badge;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: text),
            if (b != null) ...[
              const SizedBox(width: 4),
              Transform.scale(
                scale: b.effect == 'pulse' ? 1 + 0.15 * math.sin(t * 2 * math.pi).abs() : 1,
                child: b.imageUrl.startsWith('https://')
                    ? Image.network(b.imageUrl, width: 22, height: 22, errorBuilder: (context, error, stack) => const SizedBox())
                    : Text(b.emoji, style: TextStyle(fontSize: (widget.textStyle.fontSize ?? 18) * 0.95)),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// متجر زينة البروفايل: إطارات وألوان أسماء وعلامات بالعملات الذهبية.
class CosmeticStorePage extends StatefulWidget {
  final HarajState st;
  const CosmeticStorePage(this.st, {super.key});

  @override
  State<CosmeticStorePage> createState() => _CosmeticStorePageState();
}

class _CosmeticStorePageState extends State<CosmeticStorePage> {
  bool _loading = true;
  String? _busy;

  @override
  void initState() {
    super.initState();
    _load();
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

  Future<void> _act(CosmeticItem it) async {
    final st = widget.st;
    final owned = st.ownedCosmetics.contains(it.id);
    final equipped = st.myCosmetics[it.type]?.id == it.id;
    if (!owned) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('شراء «${it.name}»؟'),
          content: Text('السعر ${it.price} عملة ذهبية. رصيدك ${st.goldCoins}.'),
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
        if (mounted) showAppSnack(context, 'مبروك! «${it.name}» صار في ملفك ✨');
      } else {
        await st.equipCosmetic(it.type, equipped ? null : it.id);
      }
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final p = context.palette;
    const tabs = {'frame': 'إطارات الصورة', 'nameStyle': 'ألوان الاسم', 'nameBadge': 'علامات مميزة'};
    return AnimatedBuilder(
      animation: st,
      builder: (context, _) => DefaultTabController(
        length: tabs.length,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('متجر الزينة'),
            actions: [
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: Center(
                  child: Row(children: [Text('${st.goldCoins}', style: const TextStyle(fontWeight: FontWeight.w900)), const SizedBox(width: 6), const GoldCoin3D(size: 22)]),
                ),
              ),
            ],
            bottom: TabBar(tabs: [for (final t in tabs.values) Tab(text: t)]),
          ),
          body: Column(
            children: [
              // معاينة البروفايل بالزينة الحالية.
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    TierAvatar(
                      source: st.avatarSource,
                      name: st.userName,
                      radius: 30,
                      tier: st.myTier,
                      staff: st.myStaff,
                      verified: st.kycStatus == KycStatus.verified,
                      frame: st.myCosmetics['frame'],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: StyledName(
                        name: st.userName,
                        style: st.myCosmetics['nameStyle'],
                        badge: st.myCosmetics['nameBadge'],
                        textStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: p.ink),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : TabBarView(
                        children: [
                          for (final type in tabs.keys)
                            GridView.count(
                              padding: const EdgeInsets.all(12),
                              crossAxisCount: 2,
                              mainAxisSpacing: 10,
                              crossAxisSpacing: 10,
                              childAspectRatio: 0.82,
                              children: [for (final it in st.cosmeticCatalog.where((x) => x.type == type)) _card(it)],
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _card(CosmeticItem it) {
    final st = widget.st;
    final p = context.palette;
    final owned = st.ownedCosmetics.contains(it.id);
    final equipped = st.myCosmetics[it.type]?.id == it.id;
    final cols = cosmeticColors(it);
    final accent = cols.isEmpty ? p.gold : cols.first;
    Widget preview;
    if (it.type == 'frame') {
      preview = TierAvatar(source: st.avatarSource, name: st.userName, radius: 32, frame: it);
    } else if (it.type == 'nameStyle') {
      preview = StyledName(name: st.userName.isEmpty ? 'اسمك' : st.userName, style: it, textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900));
    } else {
      preview = StyledName(name: 'اسمك', badge: it, textStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: p.ink));
    }
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: p.card,
        border: Border.all(color: equipped ? accent : p.border, width: equipped ? 2 : 1),
        boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.08 * it.rarity), blurRadius: 4.0 * it.rarity)],
      ),
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          Text('★' * it.rarity, style: TextStyle(color: accent, fontSize: 12, letterSpacing: 1)),
          Expanded(child: Center(child: preview)),
          Text(it.name, style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 8),
                backgroundColor: owned ? (equipped ? p.success : p.primary) : const Color(0xFFB8860B),
                foregroundColor: Colors.white,
              ),
              onPressed: _busy == it.id ? null : () => _act(it),
              child: _busy == it.id
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (!owned) ...[const GoldCoin3D(size: 16), const SizedBox(width: 4)],
                        Text(owned ? (equipped ? 'مُستخدم ✓' : 'استخدام') : '${it.price}'),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
