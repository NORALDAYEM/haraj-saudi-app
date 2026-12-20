import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import 'badges_ui.dart';
import 'report_sheet.dart';
import 'requests_pages.dart';
import 'ui_kit.dart';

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
  /// عنصر يظهر في طرف سطر الاسم (مثل رصيد المحفظة).
  final Widget? nameTrailing;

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
              math.max(avatarRadius * 0.55 + 8, nameTrailing != null ? 74.0 : 40.0),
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
                bottom: 0,
                child: Stack(
                  children: [
                    // حلقة بيضاء وتوهج ذهبي لإبراز الصورة الشخصية.
                    Container(
                      padding: const EdgeInsets.all(3.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: p.surface,
                        boxShadow: [
                          BoxShadow(color: p.gold.withValues(alpha: 0.55), blurRadius: 18, spreadRadius: 1),
                          BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 10, offset: const Offset(0, 5)),
                        ],
                      ),
                      child: TierAvatar(
                          source: avatar,
                          name: name,
                          radius: avatarRadius,
                          tier: tier,
                          staff: staff,
                          verified: verified,
                          frame: cosmetics['frame']),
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
                        Flexible(
                          child: StyledName(
                              name: name,
                              style: cosmetics['nameStyle'],
                              badge: cosmetics['nameBadge'],
                              textStyle: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: p.ink)),
                        ),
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
                    if (nameTrailing != null) ...[
                      const SizedBox(height: 6),
                      // خانة المحفظة بعرض ثابت بارز.
                      SizedBox(width: 132, child: nameTrailing!),
                    ],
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
                widthFactor: (0.84 * statsScale).clamp(0.55, 1.0),
                child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(MediaQuery.textScalerOf(context).scale(1) * statsScale.clamp(0.8, 1.2))),
                child: Container(
                padding: const EdgeInsets.all(1.6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: LinearGradient(colors: [p.gold, p.goldLight, p.gold]),
                  boxShadow: [
                    BoxShadow(color: p.primaryDark.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6)),
                  ],
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [p.primaryDark, Color.lerp(p.primaryDark, Colors.black, 0.35)!],
                    ),
                    borderRadius: BorderRadius.circular(14.4),
                  ),
                  child: _StatsOnDark(child: Row(
                    children: [
                      _Count(value: followers, label: 'متابِع', icon: Icons.people_alt_rounded, onTap: onFollowers),
                      _CountDivider(color: Colors.white.withValues(alpha: 0.35)),
                      _Count(value: following, label: 'يتابع', icon: Icons.person_add_alt_1_rounded, onTap: onFollowing),
                      _CountDivider(color: Colors.white.withValues(alpha: 0.35)),
                      _Count(value: sold, label: 'مباع', icon: Icons.sell_rounded, onTap: onSold),
                      _CountDivider(color: Colors.white.withValues(alpha: 0.35)),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: Row(
              children: [
                Icon(Icons.military_tech_rounded, color: p.gold, size: 20),
                const SizedBox(width: 6),
                Text('الأوسمة', style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
              ],
            ),
          ),
          BadgesStrip(badges: badges, onTap: onBadgeTap, showHidden: onBadgeTap != null),
        ],
      ],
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

class _CountDivider extends StatelessWidget {
  final Color color;
  const _CountDivider({required this.color});

  @override
  Widget build(BuildContext context) => Container(width: 1, height: 22, color: color.withValues(alpha: 0.7));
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
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(backgroundColor: Colors.transparent, foregroundColor: Colors.white),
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
                onFollowers: pr == null
                    ? null
                    : () => Navigator.push(context,
                        stateRoute(widget.st, () => FollowListPage(widget.st, userId: pr.id, followers: true))),
                onFollowing: pr == null
                    ? null
                    : () => Navigator.push(context,
                        stateRoute(widget.st, () => FollowListPage(widget.st, userId: pr.id, followers: false))),
                actions: [
                  if (pr != null && !pr.isMe)
                    IconButton.filledTonal(
                      tooltip: 'إبلاغ عن المستخدم',
                      onPressed: () => showReportSheet(context, widget.st, type: 'user', id: pr.id),
                      icon: const Icon(Icons.flag_outlined),
                    ),
                  if (pr != null && !pr.isMe && pr.phone.isNotEmpty) ...[
                    IconButton.filledTonal(
                      tooltip: 'اتصال',
                      onPressed: () => launchUrl(Uri(scheme: 'tel', path: pr.phone)),
                      icon: const Icon(Icons.call_rounded),
                    ),
                    IconButton.filledTonal(
                      tooltip: 'واتساب',
                      onPressed: () => launchUrl(Uri.parse('https://wa.me/${pr.phone.replaceAll(RegExp(r'[^0-9]'), '')}'),
                          mode: LaunchMode.externalApplication),
                      icon: const Icon(Icons.chat_rounded),
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (pr != null && !pr.isMe)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: pr.isFollowing ? p.card : p.primary,
                        foregroundColor: pr.isFollowing ? p.primary : Colors.white,
                        side: pr.isFollowing ? BorderSide(color: p.primary) : null,
                      ),
                      onPressed: _busy ? null : _toggleFollow,
                      icon: Icon(pr.isFollowing ? Icons.check_rounded : Icons.person_add_alt_1_rounded),
                      label: Text(pr.isFollowing ? 'تتابعه' : 'متابعة'),
                    ),
                ],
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
