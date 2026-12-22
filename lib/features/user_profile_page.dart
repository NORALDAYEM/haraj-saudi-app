import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import 'badges_ui.dart';
import 'chats_page.dart';
import 'cosmetic_fx.dart';
import 'ids_store.dart';
import 'report_sheet.dart';
import 'requests_pages.dart';
import 'share_qr.dart';
import 'ui_kit.dart';
import 'profile_details.dart' show ProfileAboutCard;

/// رأس الملف الشخصي: صورة الغلاف، الصورة الشخصية، الاسم، النبذة، والإحصاءات.
class ProfileHero extends StatelessWidget {
  final String name;
  final String avatar;
  final String cover;
  final String bio;
  final bool verified;
  final int followers;
  final int following;
  final int listings;
  final int sold;
  final VoidCallback? onEditAvatar;
  final VoidCallback? onEditProfile;
  
  final VoidCallback? onEditCover;
  final VoidCallback? onFollowers;
  final VoidCallback? onFollowing;
  final List<Widget> actions;
  final int tier;
  final bool staff;
  final List<BadgeInfo> badges;
  final void Function(BadgeInfo)? onBadgeTap;
  final Map<String, CosmeticItem> cosmetics;
  /// عدد المشتريات (لحسابي فقط)؛ عند تحديده يظهر بدل عدد الإعلانات.
  final int? bought;
  final VoidCallback? onSold;
  final VoidCallback? onBought;
  final VoidCallback? onListings;
  /// رأس مختصر يُثبَّت أعلى الشاشة.
  final bool compact;
  final bool showBadges;
  /// أبعاد يتحكم بها تطبيق الإدارة.
  final double? coverHeight;
  final double avatarRadius;
  final double statsScale;
  /// علم دولة صاحب الحساب (رمز صغير بجوار الاسم).
  final String flag;
  /// مسمى الشارة الإدارية (مثل «مشرف دعم») بدل «الإدارة».
  final String staffTitle;
  /// عنصر يظهر في أقصى طرف سطر الاسم (مثل المحفظة).
  final Widget? nameTrailing;
  /// حجم خط الاسم.
  final double nameSize;
  /// رقم المعرّف (ID) أسفل الاسم.
  final Widget? idChip;
  /// male | female: علامة بجانب الاسم.
  final String gender;

  const ProfileHero({
    super.key,
    required this.name,
    required this.avatar,
    required this.cover,
    this.bio = '',
    this.verified = false,
    this.followers = 0,
    this.following = 0,
    this.listings = 0,
    this.sold = 0,
    this.onEditAvatar,
    this.onEditProfile,
    this.onEditCover,
    this.onFollowers,
    this.onFollowing,
    this.actions = const [],
    this.tier = 0,
    this.staff = false,
    this.badges = const [],
    this.onBadgeTap,
    this.cosmetics = const {},
    this.bought,
    this.onSold,
    this.onBought,
    this.onListings,
    this.compact = false,
    this.showBadges = true,
    this.coverHeight,
    this.avatarRadius = 46,
    this.statsScale = 1,
    this.flag = '',
    this.staffTitle = '',
    this.nameTrailing,
    this.nameSize = 19,
    this.idChip,
    this.gender = '',
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget coverImage;
    if (cover.startsWith('https://')) {
      coverImage = Image.network(cover, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink());
    } else if (cover.isNotEmpty && File(cover).existsSync()) {
      coverImage = Image.file(File(cover), fit: BoxFit.cover);
    } else {
      coverImage = NetworkPhoto(url: AppImages.riyadhHero, height: 210, width: double.infinity);
    }
    return Column(
      children: [
        SizedBox(
          // الصورة الشخصية تنزل أسفل الغلاف: ثلثاها تقريباً تحت حافة الغلاف.
          height: (coverHeight ?? (compact ? 152 : 192)) +
              avatarRadius * 0.75 +
              math.max(avatarRadius * 0.55 + 8, 42.0) +
              (idChip != null ? 24 : 0),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                // الغلاف ينزل حتى ثلاثة أرباع الصورة الشخصية تقريباً.
                height: (coverHeight ?? (compact ? 152 : 192)) + avatarRadius * 0.75,
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      coverImage,
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.black.withValues(alpha: 0.05), p.primaryDark.withValues(alpha: 0.55)],
                          ),
                        ),
                      ),
                      // لمسات زخرفية: لمعة قطرية ودوائر ضوئية ناعمة.
                      IgnorePointer(child: CustomPaint(painter: _CoverDecorPainter(gold: p.gold))),
                      // تأثير الغلاف المشترى من متجر الزينة (مطر ذهبي، قلوب، نجوم...).
                      if (cosmetics['coverEffect'] != null && kCoverFx.contains(cosmetics['coverEffect']!.effect))
                        CoverFx(key: ValueKey(cosmetics['coverEffect']!.id), item: cosmetics['coverEffect']!),
                      // خط ذهبي رفيع على حافة الغلاف السفلية.
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: 2.4,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: [
                              p.gold.withValues(alpha: 0),
                              p.goldLight,
                              p.gold,
                              p.goldLight,
                              p.gold.withValues(alpha: 0),
                            ]),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (onEditCover != null)
                // قلم صغير أعلى يسار الغلاف لتغيير الصورة.
                Positioned(
                  top: MediaQuery.of(context).padding.top + 8,
                  left: 12,
                  child: Tooltip(
                    message: 'تغيير صورة الغلاف',
                    child: Material(
                      color: Colors.black.withValues(alpha: 0.35),
                      shape: CircleBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.6))),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: onEditCover,
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(Icons.edit_rounded, color: Colors.white, size: 15),
                        ),
                      ),
                    ),
                  ),
                ),
              PositionedDirectional(
                start: 18,
                bottom: idChip != null ? 24 : 0,
                child: Stack(
                  children: [
                    // حلقة بيضاء وتوهج ذهبي لإبراز الصورة الشخصية.
                    // حلقة ذهبية متدرجة ثم فاصل أبيض لإبراز الصورة الشخصية.
                    Container(
                      padding: const EdgeInsets.all(2.6),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: SweepGradient(colors: [p.gold, p.goldLight, p.primary, p.goldLight, p.gold]),
                        boxShadow: [
                          BoxShadow(color: p.gold.withValues(alpha: 0.55), blurRadius: 18, spreadRadius: 1),
                          BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 10, offset: const Offset(0, 5)),
                        ],
                      ),
                      child: Container(
                      padding: const EdgeInsets.all(2.4),
                      decoration: BoxDecoration(shape: BoxShape.circle, color: p.surface),
                      child: TierAvatar(
                          source: avatar,
                          name: name,
                          radius: avatarRadius,
                          tier: tier,
                          staff: staff,
                          verified: verified,
                          frame: cosmetics['frame']),
                    ),
                    ),
                    if (onEditAvatar != null)
                      Positioned(
                        top: 2,
                        left: 2,
                        child: Material(
                          color: p.primary,
                          elevation: 3,
shape: CircleBorder(side: BorderSide(color: p.surface, width: 2)),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: onEditAvatar,
                            child: const Padding(
                              padding: EdgeInsets.all(5.5),
                              child: Icon(Icons.edit_rounded, color: Colors.white, size: 14),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              PositionedDirectional(
                end: 16,
                bottom: 8,
                child: Row(mainAxisSize: MainAxisSize.min, children: actions),
              ),
              // الاسم ورصيد المحفظة بجوار الصورة الشخصية مباشرة تحت حافة الغلاف.
              PositionedDirectional(
                start: 18 + avatarRadius * 2 + 20,
                end: 10,
                top: (coverHeight ?? (compact ? 152 : 192)) + avatarRadius * 0.75 + 6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                      children: [
                        Flexible(
                          child: StyledName(
                              name: name,
                              style: cosmetics['nameStyle'],
                              badge: cosmetics['nameBadge'],
                              textStyle: TextStyle(fontSize: nameSize, fontWeight: FontWeight.w900, color: p.ink)),
                        ),
                        if (gender == 'male' || gender == 'female') ...[
                          const SizedBox(width: 4),
                          GenderMark(gender: gender, size: nameSize * 0.85),
                        ],
                        if (flag.isNotEmpty) ...[
                          const SizedBox(width: 4),
                          Text(flag, style: const TextStyle(fontSize: 12)),
                        ],
                        if (tier > 0 || staff) ...[
                          const SizedBox(width: 4),
                          _TierChip(tier: tier, staff: staff, staffTitle: staffTitle),
                        ],
                        if (onEditProfile != null) ...[
                          const SizedBox(width: 4),
                          Tooltip(
                            message: 'تعديل الاسم والنبذة',
                            child: Material(
                              color: p.primary.withValues(alpha: 0.12),
                              shape: const CircleBorder(),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: onEditProfile,
                                child: Padding(
                                  padding: const EdgeInsets.all(5),
                                  child: Icon(Icons.edit_rounded, size: 13, color: p.primary),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                          ),
                        ),
                        // المحفظة في أقصى طرف السطر (يسار الاسم).
                        if (nameTrailing != null) ...[const SizedBox(width: 6), nameTrailing!],
                      ],
                    ),
                    if (idChip != null) Padding(padding: const EdgeInsets.only(top: 4), child: idChip!),
                  ],
                ),
              ),

            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (bio.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(bio, style: TextStyle(color: p.muted, height: 1.4)),
              ],
              const SizedBox(height: 8),
              // مستطيل الإحصاءات: صغير وبارز (خلفية داكنة بإطار ذهبي)، وكل رقم قابل للضغط.
              Center(
                child: FractionallySizedBox(
                widthFactor: (0.94 * statsScale).clamp(0.6, 1.0),
                child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(MediaQuery.textScalerOf(context).scale(1) * statsScale.clamp(0.8, 1.2))),
                // إطار ذهبي بتوهج وظل عميق، وبداخله أزرار منفصلة بارزة.
                child: Container(
                padding: const EdgeInsets.all(1.8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: LinearGradient(colors: [p.goldLight, p.gold, p.goldLight, p.gold]),
                  boxShadow: [
                    BoxShadow(color: p.gold.withValues(alpha: 0.35), blurRadius: 14, spreadRadius: 0.5),
                    BoxShadow(color: p.primaryDark.withValues(alpha: 0.45), blurRadius: 18, offset: const Offset(0, 8)),
                  ],
                ),
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color.lerp(p.primaryDark, Colors.black, 0.2)!,
                        Color.lerp(p.primaryDark, Colors.black, 0.5)!,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(16.2),
                  ),
                  child: _StatsOnDark(child: Row(
                    children: [
                      _Count(value: followers, label: 'متابِع', icon: Icons.people_alt_rounded, onTap: onFollowers),
                      _Count(value: following, label: 'يتابع', icon: Icons.person_add_alt_1_rounded, onTap: onFollowing),
                      _Count(value: sold, label: 'مباع', icon: Icons.sell_rounded, onTap: onSold),
                      if (bought != null)
                        _Count(value: bought!, label: 'مشترى', icon: Icons.shopping_bag_rounded, onTap: onBought)
                      else
                        _Count(value: listings, label: 'إعلان', icon: Icons.storefront_rounded, onTap: onListings),
                    ],
                  )),
                ),
              ),
                ),
                ),
              ),
            ],
          ),
        ),
        if (showBadges && (onBadgeTap != null ? badges.isNotEmpty : badges.any((b) => !b.hidden))) ...[
          BadgesShowcase(badges: badges, onTap: onBadgeTap, showHidden: onBadgeTap != null, margin: const EdgeInsets.fromLTRB(14, 0, 14, 6)),
        ],
      ],
    );
  }
}

/// علامة الذكر أو الأنثى بجانب الاسم.
class GenderMark extends StatelessWidget {
  final String gender;
  final double size;
  const GenderMark({super.key, required this.gender, this.size = 16});

  @override
  Widget build(BuildContext context) {
    final male = gender == 'male';
    final color = male ? const Color(0xFF3B82F6) : const Color(0xFFEC4899);
    return Tooltip(
      message: male ? 'ذكر' : 'أنثى',
      child: Container(
        width: size + 4,
        height: size + 4,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: 0.14),
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Icon(male ? Icons.male_rounded : Icons.female_rounded, size: size * 0.85, color: color),
      ),
    );
  }
}

/// شارة مستوى الحساب بجانب الاسم.
class _TierChip extends StatelessWidget {
  final int tier;
  final bool staff;
  final String staffTitle;
  const _TierChip({required this.tier, required this.staff, this.staffTitle = ''});

  @override
  Widget build(BuildContext context) {
    final colors = tierColors(tier, staff);
    const labels = ['', 'برونزي', 'فضي', 'ذهبي', 'ماسي'];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: colors.take(3).toList()),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: colors[1].withValues(alpha: 0.4), blurRadius: 8)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(staff ? Icons.shield_rounded : Icons.workspace_premium_rounded, size: 13, color: Colors.black87),
          const SizedBox(width: 3),
          Text(staff ? (staffTitle.isNotEmpty ? staffTitle : 'الإدارة') : labels[tier.clamp(0, 4)],
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.black87)),
        ],
      ),
    );
  }
}

/// يجعل أرقام الإحصاءات بيضاء فوق الخلفية الداكنة.
class _StatsOnDark extends InheritedWidget {
  const _StatsOnDark({required super.child});

  @override
  bool updateShouldNotify(_StatsOnDark oldWidget) => false;
}

class _Count extends StatelessWidget {
  final int value;
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  const _Count({required this.value, required this.label, this.icon, this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dark = context.dependOnInheritedWidgetOfExactType<_StatsOnDark>() != null;
    if (dark) return _buttonTile(context, p);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[Icon(icon, size: 11, color: p.gold), const SizedBox(width: 2)],
                  Text('$value',
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: dark ? Colors.white : p.ink)),
                ],
              ),
              Text(label,
                  style: TextStyle(
                      color: dark ? p.goldLight : (onTap != null ? p.primary : p.muted),
                      fontSize: 11,
                      fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }

  /// خانة الإحصاء بشكل زر بارز: تدرج وحافة ذهبية رفيعة ولمعة علوية وظل.
  Widget _buttonTile(BuildContext context, HarajPalette p) {
    final radius = BorderRadius.circular(12);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2.5),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color.lerp(p.primary, Colors.white, 0.14)!, p.primaryDark],
            ),
            border: Border.all(color: p.goldLight.withValues(alpha: 0.5), width: 0.8),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 4, offset: const Offset(0, 3)),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: radius,
              splashColor: p.gold.withValues(alpha: 0.3),
              highlightColor: Colors.white.withValues(alpha: 0.08),
              child: Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 8,
                    right: 8,
                    height: 1.2,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [
                          Colors.white.withValues(alpha: 0),
                          Colors.white.withValues(alpha: 0.6),
                          Colors.white.withValues(alpha: 0),
                        ]),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (icon != null) ...[Icon(icon, size: 12, color: p.gold), const SizedBox(width: 3)],
                              Text('$value',
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
                            ],
                          ),
                          Text(label,
                              maxLines: 1,
                              style: TextStyle(color: p.goldLight, fontSize: 11, fontWeight: FontWeight.w800)),
                        ],
                      ),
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
}

/// شبكة إعلانات بصور حقيقية.
class ListingGrid extends StatelessWidget {
  final HarajState st;
  final List<ListingItem> items;
  const ListingGrid({super.key, required this.st, required this.items});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SliverGrid.builder(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 220,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.78,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final l = items[i];
        return Card(
          clipBehavior: Clip.antiAlias,
          margin: EdgeInsets.zero,
          child: InkWell(
            onTap: () => Navigator.push(context, stateRoute(st, () => ListingDetailPage(st, l))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      NetworkPhoto(url: l.primaryImage, width: double.infinity),
                      if (l.isFeatured || l.isAuction)
                        PositionedDirectional(
                          top: 8,
                          start: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: l.isAuction ? p.danger : p.gold,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(l.isAuction ? 'مزاد' : 'مميز',
                                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
                      const SizedBox(height: 2),
                      Text(formatSar(l.displayPrice),
                          style: TextStyle(color: p.primary, fontWeight: FontWeight.w900)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// صفحة أي مستخدم: ملفه، زر المتابعة، وإعلاناته.
class UserProfilePage extends StatefulWidget {
  final HarajState st;
  final String userId;
  final String name;
  final String avatar;
  const UserProfilePage(this.st, {super.key, required this.userId, this.name = '', this.avatar = ''});

  @override
  State<UserProfilePage> createState() => _UserProfilePageState();
}

class _UserProfilePageState extends State<UserProfilePage> {
  PublicProfile? profile;
  List<ListingItem> listings = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;
  HarajState get st => widget.st;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        widget.st.fetchUserProfile(widget.userId),
        widget.st.fetchUserListings(widget.userId),
      ]);
      if (!mounted) return;
      setState(() {
        profile = results[0] as PublicProfile?;
        listings = results[1] as List<ListingItem>;
        _error = profile == null ? 'هذا الحساب غير متاح' : null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _friend() async {
    final st = widget.st;
    final current = profile;
    if (current == null) return;
    if (!await ensureSignedIn(context, st)) return;
    if (!mounted) return;
    final status = current.friendStatus ?? 'none';
    if (status == 'friends' || status == 'outgoing') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(status == 'friends' ? 'إلغاء الصداقة؟' : 'سحب طلب الصداقة؟'),
          content: Text(status == 'friends' ? 'لن يعود ${current.name} من أصدقائك.' : 'سيُلغى الطلب المرسل إلى ${current.name}.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      final next = await st.setFriend(current.id, status == 'none' || status == 'incoming');
      if (mounted && next != null) {
        setState(() => profile = next);
        showAppSnack(
          context,
          switch (next.friendStatus) {
            'friends' => 'أصبحتما صديقين',
            'outgoing' => 'تم إرسال طلب الصداقة',
            _ => 'تم',
          },
        );
      }
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _declineFriend() async {
    final current = profile;
    if (current == null || current.friendRequestId.isEmpty) return;
    setState(() => _busy = true);
    try {
      final next = await widget.st.respondFriendRequest(current.friendRequestId, false);
      if (mounted && next != null) setState(() => profile = next);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _block(PublicProfile pr, bool block) async {
    final st = widget.st;
    if (!await ensureSignedIn(context, st)) return;
    if (!mounted) return;
    if (block) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: Icon(Icons.block_rounded, color: ctx.palette.danger, size: 36),
          title: Text('حظر ${pr.name}؟'),
          content: const Text(
              'ستُلغى الصداقة والمتابعة وطلبات الصداقة بينكما، ولن يرى أي منكما إعلانات الآخر أو تعليقاته أو ملفه، ولن يستطيع مراسلتك.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: ctx.palette.danger),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حظر'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      final path = '/api/users/${Uri.encodeComponent(pr.id)}/block';
      if (block) {
        await st.api.post(path, {});
      } else {
        await st.api.delete(path);
      }
      if (!mounted) return;
      showAppSnack(context, block ? 'تم حظر ${pr.name}' : 'أُلغي حظر ${pr.name}');
      unawaited(st.fetchListings());
      unawaited(st.fetchChats());
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// نفس خيارات «المزيد» كقائمة منسدلة صغيرة بجانب زر الرجوع (يمين الشاشة).
  Widget _menuButton(PublicProfile pr) {
    final p = context.palette;
    PopupMenuItem<String> row(IconData icon, String title, String value, {Color? color}) => PopupMenuItem<String>(
          value: value,
          height: 42,
          child: Row(children: [
            Icon(icon, size: 20, color: color ?? p.primary),
            const SizedBox(width: 10),
            Text(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: color ?? p.ink)),
          ]),
        );
    return PopupMenuButton<String>(
      tooltip: 'المزيد',
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (v) {
        switch (v) {
          case 'share':
            shareProfile(context, widget.st, userId: pr.id, name: pr.name, pid: pr.pid?.id ?? '');
          case 'qr':
            showProfileQr(context, widget.st, userId: pr.id, name: pr.name, avatar: pr.avatarUrl, pid: pr.pid);
          case 'call':
            launchUrl(Uri(scheme: 'tel', path: pr.phone));
          case 'wa':
            launchUrl(Uri.parse('https://wa.me/${pr.phone.replaceAll(RegExp(r'[^0-9]'), '')}'), mode: LaunchMode.externalApplication);
          case 'block':
            _block(pr, true);
          case 'report':
            showReportSheet(context, widget.st, type: 'user', id: pr.id);
        }
      },
      itemBuilder: (_) => [
        row(Icons.ios_share_rounded, 'مشاركة الملف', 'share'),
        row(Icons.qr_code_2_rounded, 'رمز QR للملف', 'qr'),
        if (pr.phone.isNotEmpty) ...[
          row(Icons.call_rounded, 'اتصال', 'call'),
          row(Icons.chat_rounded, 'واتساب', 'wa'),
        ],
        if (!pr.isMe) ...[
          const PopupMenuDivider(height: 8),
          row(Icons.block_rounded, 'حظر المستخدم', 'block', color: p.danger),
          row(Icons.flag_outlined, 'إبلاغ', 'report', color: p.danger),
        ],
      ],
    );
  }

  void _more(PublicProfile pr) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.ios_share_rounded),
              title: const Text('مشاركة الملف الشخصي'),
              onTap: () {
                Navigator.pop(ctx);
                shareProfile(context, widget.st, userId: pr.id, name: pr.name, pid: pr.pid?.id ?? '');
              },
            ),
            ListTile(
              leading: const Icon(Icons.qr_code_2_rounded),
              title: const Text('رمز QR للملف'),
              onTap: () {
                Navigator.pop(ctx);
                showProfileQr(context, widget.st, userId: pr.id, name: pr.name, avatar: pr.avatarUrl, pid: pr.pid);
              },
            ),
            if (pr.phone.isNotEmpty) ...[
              ListTile(
                leading: const Icon(Icons.call_rounded),
                title: const Text('اتصال'),
                onTap: () {
                  Navigator.pop(ctx);
                  launchUrl(Uri(scheme: 'tel', path: pr.phone));
                },
              ),
              ListTile(
                leading: const Icon(Icons.chat_rounded),
                title: const Text('واتساب'),
                onTap: () {
                  Navigator.pop(ctx);
                  launchUrl(Uri.parse('https://wa.me/${pr.phone.replaceAll(RegExp(r'[^0-9]'), '')}'),
                      mode: LaunchMode.externalApplication);
                },
              ),
            ],
            if (!pr.isMe) ...[
              ListTile(
                leading: Icon(Icons.block_rounded, color: context.palette.danger),
                title: Text('حظر المستخدم', style: TextStyle(color: context.palette.danger)),
                onTap: () {
                  Navigator.pop(ctx);
                  _block(pr, true);
                },
              ),
              ListTile(
                leading: Icon(Icons.flag_outlined, color: context.palette.danger),
                title: Text('إبلاغ عن المستخدم', style: TextStyle(color: context.palette.danger)),
                onTap: () {
                  Navigator.pop(ctx);
                  showReportSheet(context, widget.st, type: 'user', id: pr.id);
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// أزرار صغيرة: متابعة، إضافة صديق، نكز، رسالة (للأصدقاء ومن تتابعهم)، والمزيد.
  Widget _actionBar(PublicProfile pr) {
    final p = context.palette;
    final status = pr.friendStatus ?? 'none';
    final (friendLabel, friendIcon) = switch (status) {
      'friends' => ('أصدقاء', Icons.people_alt_rounded),
      'outgoing' => ('أُرسل الطلب', Icons.schedule_send_rounded),
      'incoming' => ('قبول', Icons.how_to_reg_rounded),
      _ => ('إضافة', Icons.person_add_alt_1_rounded),
    };
    final friendFilled = status == 'none' || status == 'incoming';
    final canMessage = st.enableDirectChats && (status == 'friends' || pr.isFollowing);
    // خيار الصداقة يظهر إذا كانت الطلبات مفعّلة، أو كانت هناك صداقة/طلب قائم يحتاج إدارة.
    final showFriend = st.enableFriendRequests || status != 'none';
    Widget chip(String label, IconData icon, Color color, bool filled, VoidCallback? onTap) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 6),
          child: Material(
            color: filled ? color : p.card,
            shape: StadiumBorder(side: BorderSide(color: color.withValues(alpha: filled ? 0 : 0.7))),
            elevation: filled ? 1.5 : 0,
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 15, color: filled ? Colors.white : color),
                    const SizedBox(width: 4),
                    Text(label,
                        style: TextStyle(
                            color: filled ? Colors.white : color, fontWeight: FontWeight.w800, fontSize: 12)),
                  ],
                ),
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                chip(pr.isFollowing ? 'تتابعه' : 'متابعة', pr.isFollowing ? Icons.check_rounded : Icons.add_rounded, p.primary,
                    !pr.isFollowing, _busy ? null : _toggleFollow),
                if (showFriend)
                  chip(friendLabel, friendIcon, const Color(0xFF2563EB), friendFilled, _busy ? null : _friend),
                if (st.enablePokes)
                  chip('نكز', Icons.waving_hand_rounded, const Color(0xFFF59E0B), false, _busy ? null : () => _poke(pr)),
                if (canMessage)
                  chip('رسالة', Icons.chat_bubble_rounded, const Color(0xFF10B981), false, _busy ? null : () => _message(pr)),
                chip('المزيد', Icons.more_horiz_rounded, p.muted, false, () => _more(pr)),
              ],
            ),
          ),
          if (status == 'incoming')
            TextButton(
              onPressed: _busy ? null : _declineFriend,
              child: Text('رفض طلب الصداقة', style: TextStyle(color: p.muted, fontSize: 12)),
            ),
        ],
      ),
    );
  }

  Future<void> _poke(PublicProfile pr) async {
    final st = widget.st;
    if (!await ensureSignedIn(context, st)) return;
    try {
      await st.pokeUser(pr.id);
      if (mounted) showAppSnack(context, 'نكزت ${pr.name} 👋');
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _message(PublicProfile pr) async {
    final st = widget.st;
    if (!await ensureSignedIn(context, st)) return;
    try {
      final id = await st.openDirectChat(pr.id);
      if (!mounted) return;
      Navigator.push(context, stateRoute(st, () => ChatThreadPage(st, threadId: id, title: pr.name)));
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _toggleFollow() async {
    final st = widget.st;
    final current = profile;
    if (current == null) return;
    if (!await ensureSignedIn(context, st)) return;
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      final next = await st.setFollowing(current.id, !current.isFollowing);
      if (mounted && next != null) {
        setState(() => profile = next);
        showAppSnack(context, next.isFollowing ? 'أصبحت تتابع ${next.name}' : 'ألغيت المتابعة');
      }
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pr = profile;
    if (pr != null && pr.blockedByMe) {
      return Scaffold(
        appBar: AppBar(title: Text(pr.name)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.block_rounded, size: 64, color: p.danger),
                const SizedBox(height: 12),
                Text('لقد حظرت ${pr.name}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: p.ink)),
                const SizedBox(height: 6),
                Text('لا يظهر لك شيء من إعلاناته أو تعليقاته، ولا يرى شيئاً يخصك.',
                    textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _block(pr, false),
                  icon: const Icon(Icons.lock_open_rounded),
                  label: const Text('إلغاء الحظر'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        // زر الرجوع ثم ثلاث نقاط (مشاركة، QR، اتصال، حظر، إبلاغ) في يمين الشاشة.
        leadingWidth: pr != null ? 100 : null,
        leading: pr == null
            ? null
            : Row(mainAxisSize: MainAxisSize.min, children: [
                if (Navigator.canPop(context)) const BackButton(),
                _menuButton(pr),
              ]),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: ProfileHero(
                staffTitle: profile?.staffTitle ?? '',
                flag: (profile?.country ?? '').length == 2 ? Countries.byIso(profile!.country).flag : '',
                coverHeight: widget.st.profileCoverHeight,
                avatarRadius: widget.st.profileAvatarRadius,
                statsScale: widget.st.profileStatsScale,
                name: pr?.name ?? widget.name,
                avatar: pr?.avatarUrl ?? widget.avatar,
                cover: pr?.coverUrl ?? '',
                bio: pr?.bio ?? '',
                verified: pr?.verified ?? false,
                followers: pr?.followers ?? 0,
                following: pr?.following ?? 0,
                listings: pr?.listings ?? listings.length,
                sold: pr?.sold ?? 0,
                tier: pr?.tier ?? 0,
                staff: pr?.staff ?? false,
                cosmetics: pr?.cosmetics ?? const {},
                badges: pr?.badges ?? const [],
                idChip: pr?.pid == null ? null : IdChip(pid: pr!.pid!, size: 11.5),
                gender: pr?.gender ?? '',
                onFollowers: pr == null
                    ? null
                    : () => Navigator.push(context,
                        stateRoute(widget.st, () => FollowListPage(widget.st, userId: pr.id, followers: true))),
                onFollowing: pr == null
                    ? null
                    : () => Navigator.push(context,
                        stateRoute(widget.st, () => FollowListPage(widget.st, userId: pr.id, followers: false))),
              ),
            ),
            // أزرار المتابعة والصداقة والتواصل تحت الإحصاءات.
            if (pr != null && !pr.isMe) SliverToBoxAdapter(child: _actionBar(pr)),
            if (pr != null && (pr.details.isNotEmpty || pr.cvId.isNotEmpty))
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: ProfileAboutCard(st: widget.st, details: pr.details, cvId: pr.cvId),
                ),
              ),
            if (_loading && pr == null)
              const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: Text(_error!, style: TextStyle(color: p.muted))),
              )
            else ...[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                sliver: SliverToBoxAdapter(
                  child: Text('الإعلانات (${listings.length})',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: p.ink)),
                ),
              ),
              if (listings.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(30),
                    child: Text('لا توجد إعلانات نشطة', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  sliver: ListingGrid(st: widget.st, items: listings),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// قائمة المتابعين أو من يتابعهم المستخدم.
class FollowListPage extends StatefulWidget {
  final HarajState st;
  final String userId;
  final bool followers;
  const FollowListPage(this.st, {super.key, required this.userId, required this.followers});

  @override
  State<FollowListPage> createState() => _FollowListPageState();
}

class _FollowListPageState extends State<FollowListPage> {
  List<UserMini>? users;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.st.fetchFollowList(widget.userId, followers: widget.followers).then(
      (v) {
        if (mounted) setState(() => users = v);
      },
      onError: (Object e) {
        if (mounted) setState(() => _error = friendlyError(e));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final list = users;
    return Scaffold(
      appBar: AppBar(title: Text(widget.followers ? 'المتابِعون' : 'يتابع')),
      body: _error != null
          ? Center(child: Text(_error!, style: TextStyle(color: p.muted)))
          : list == null
              ? const Center(child: CircularProgressIndicator())
              : list.isEmpty
                  ? Center(child: Text('القائمة فارغة', style: TextStyle(color: p.muted)))
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final u = list[i];
                        return ListTile(
                          leading: AppAvatar(source: u.avatarUrl, name: u.name),
                          title: Row(children: [
                            Flexible(child: Text(u.name)),
                            if (u.verified) ...[
                              const SizedBox(width: 4),
                              Icon(Icons.verified_rounded, size: 16, color: p.verifiedBlue),
                            ],
                          ]),
                          trailing: const Icon(Icons.chevron_left_rounded),
                          onTap: () => Navigator.push(
                            context,
                            stateRoute(widget.st,
                                () => UserProfilePage(widget.st, userId: u.id, name: u.name, avatar: u.avatarUrl)),
                          ),
                        );
                      },
                    ),
    );
  }
}


/// زخرفة الغلاف: لمعة قطرية ناعمة ودوائر ضوئية خفيفة وقوس ذهبي.
class _CoverDecorPainter extends CustomPainter {
  final Color gold;
  const _CoverDecorPainter({required this.gold});

  @override
  void paint(Canvas canvas, Size size) {
    final sheen = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0),
          Colors.white.withValues(alpha: 0.10),
          Colors.white.withValues(alpha: 0),
        ],
        stops: const [0.25, 0.45, 0.65],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, sheen);
    final dot = Paint()..color = Colors.white.withValues(alpha: 0.07);
    canvas.drawCircle(Offset(size.width * 0.86, size.height * 0.18), size.height * 0.34, dot);
    canvas.drawCircle(Offset(size.width * 0.70, size.height * 0.05), size.height * 0.16, dot);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = gold.withValues(alpha: 0.35);
    canvas.drawCircle(Offset(size.width * 0.86, size.height * 0.18), size.height * 0.42, arc);
  }

  @override
  bool shouldRepaint(_CoverDecorPainter old) => old.gold != gold;
}
