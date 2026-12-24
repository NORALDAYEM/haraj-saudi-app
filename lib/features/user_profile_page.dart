import 'dart:io';

import '../core/ui_text.dart';

import '../main.dart';
import 'badges_ui.dart';
import 'chats_page.dart';
import 'cosmetic_fx.dart';
import 'ids_store.dart';
import 'report_sheet.dart';
import 'requests_pages.dart';
import 'profile_details.dart' show ProfileAboutCard;
import 'share_qr.dart';
import 'shared/uib_widgets.dart';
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
    // الغلاف ينزل حتى ثلاثة أرباع الصورة الشخصية تقريباً، وباقيها فوق صف الاسم.
    final coverH = (coverHeight ?? (compact ? 152 : 192)) + avatarRadius * 0.75;
    final below = avatarRadius * 0.55 + 8;
    return Column(
      children: [
        // الارتفاع يحدده المحتوى نفسه، فلا يخرج الاسم أو الرقم فوق النبذة مهما كبر الخط.
        Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: coverH,
                  child: ClipRRect(
                    borderRadius: BorderRadius.vertical(bottom: Radius.circular(fine('profCoverRound'))),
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
                      if (fineOn('profCoverLine')) Positioned(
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
                Container(
                  constraints: BoxConstraints(minHeight: below + 8),
                  padding: EdgeInsetsDirectional.only(start: 18 + avatarRadius * 2 + 24, end: 12, top: 8),
                  child: _nameBlock(context, p),
                ),
              ],
            ),
            if (onEditCover != null)
              Positioned(
                top: MediaQuery.of(context).padding.top,
                left: 4,
                child: _EditDot(
                    tooltip: 'تغيير صورة الغلاف', color: Colors.black.withValues(alpha: 0.4), onTap: onEditCover!),
              ),
            PositionedDirectional(
              start: 18,
              top: coverH + below - (avatarRadius * 2 + 10),
              child: Stack(
                children: [
                  // حلقة ذهبية متدرجة ثم فاصل بلون السطح لإبراز الصورة الشخصية.
                  Container(
                    padding: EdgeInsets.all(fine('profRing')),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: SweepGradient(colors: [p.gold, p.goldLight, p.primary, p.goldLight, p.gold]),
                      boxShadow: [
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
                        frame: cosmetics['frame'],
                      ),
                    ),
                  ),
                  if (onEditAvatar != null)
                    Positioned(
                      top: 0,
                      left: 0,
                      child: _EditDot(tooltip: 'تغيير الصورة الشخصية', color: p.primary, onTap: onEditAvatar!),
                    ),
                ],
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (bio.isNotEmpty) RawText(bio, style: context.txBody.fine('profBio', context.tint('profBioColor') ?? p.muted)),
              const SizedBox(height: 8),
              _stats(context, p),
            ],
          ),
        ),
        if (showBadges && (onBadgeTap != null ? badges.isNotEmpty : badges.any((b) => !b.hidden))) ...[
          BadgesShowcase(badges: badges, onTap: onBadgeTap, showHidden: onBadgeTap != null, margin: const EdgeInsets.fromLTRB(14, 0, 14, 6)),
        ],
      ],
    );
  }

  /// الاسم في سطره، وتحته المستوى والرقم والمحفظة تلتف حسب العرض.
  Widget _nameBlock(BuildContext context, HarajPalette p) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: StyledName(
                  name: name,
                  style: cosmetics['nameStyle'],
                  badge: cosmetics['nameBadge'],
                  maxLines: compact ? 1 : 2,
                  textStyle: context.txCard.copyWith(fontSize: nameSize, fontWeight: FontWeight.w800, color: context.tint('profNameColor')),
                ),
              ),
              if (gender == 'male' || gender == 'female') ...[
                const SizedBox(width: 4),
                GenderMark(gender: gender, size: fine('profGender')),
              ],
              if (flag.isNotEmpty && fineOn('profFlagShow')) ...[
                const SizedBox(width: 4),
                Text(flag, style: TextStyle(fontSize: fine('profFlag'))),
              ],
              if (onEditProfile != null)
                IconButton(
                  tooltip: 'تعديل الاسم والنبذة',
                  onPressed: onEditProfile,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.edit_rounded, size: fine('profPen'), color: p.primary),
                ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if ((tier > 0 || staff) && fineOn('profTierShow')) FineZoom('profTier', child: _TierChip(tier: tier, staff: staff, staffTitle: staffTitle)),
              if (idChip != null) FittedBox(fit: BoxFit.scaleDown, child: idChip!),
              if (nameTrailing != null) FineZoom('profWallet', child: nameTrailing!),
            ],
          ),
        ],
      );

  /// صف الإحصاءات: خلفية داكنة بإطار ذهبي، وكل رقم يفتح قائمته.
  Widget _stats(BuildContext context, HarajPalette p) => Center(
        child: FractionallySizedBox(
          widthFactor: (fine('profStatsWidth') * statsScale).clamp(0.4, 1.0),
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(MediaQuery.textScalerOf(context).scale(1) * statsScale.clamp(1.0, 1.2))),
            child: Container(
              padding: EdgeInsets.all(fine('profStatsPad')),
              decoration: BoxDecoration(
                color: fineColor('profStatsColor'),
                gradient: fineColor('profStatsColor') != null ? null : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color.lerp(p.primaryDark, Colors.black, 0.2)!,
                    Color.lerp(p.primaryDark, Colors.black, 0.5)!,
                  ],
                ),
                borderRadius: BorderRadius.circular(fine('profStatsRadius')),
                border: fine('profStatsBorder') == 0 ? null : Border.all(color: fineColor('profStatsBorderColor') ?? p.gold, width: fine('profStatsBorder')),
                boxShadow: [
                  BoxShadow(color: p.primaryDark.withValues(alpha: 0.35), blurRadius: 14, offset: const Offset(0, 6)),
                ],
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Count(value: followers, label: 'متابِع', icon: Icons.people_alt_rounded, onTap: onFollowers),
                    _Count(value: following, label: 'يتابع', icon: Icons.person_add_alt_1_rounded, onTap: onFollowing),
                    if (sold >= 0) _Count(value: sold, label: 'مباع', icon: Icons.sell_rounded, onTap: onSold),
                    if (bought != null)
                      _Count(value: bought!, label: 'مشترى', icon: Icons.shopping_bag_rounded, onTap: onBought)
                    else
                      _Count(value: listings, label: 'إعلان', icon: Icons.storefront_rounded, onTap: onListings),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// قلم تعديل فوق الصور: دائرة صغيرة بمساحة لمس مريحة.
class _EditDot extends StatelessWidget {
  final String tooltip;
  final Color color;
  final VoidCallback onTap;
  const _EditDot({required this.tooltip, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: Container(
          padding: EdgeInsets.all(fine('profEditPad')),
          decoration: BoxDecoration(shape: BoxShape.circle, color: color, border: Border.all(color: Colors.white, width: 1.2)),
          child: Icon(Icons.edit_rounded, color: Colors.white, size: fine('profEdit')),
        ),
      );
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: colors.take(3).toList()),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: colors[1].withValues(alpha: 0.4), blurRadius: 8)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(staff ? Icons.shield_rounded : Icons.workspace_premium_rounded, size: 16, color: Colors.black87),
          const SizedBox(width: 4),
          Flexible(
            child: Text(staff ? (staffTitle.isNotEmpty ? staffTitle : 'الإدارة') : labels[tier.clamp(0, 4)],
                style: context.txTiny.copyWith(color: Colors.black87)),
          ),
        ],
      ),
    );
  }
}

/// خانة إحصاء: زر بارز فوق الخلفية الداكنة.
class _Count extends StatelessWidget {
  final int value;
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  const _Count({required this.value, required this.label, required this.icon, this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final radius = BorderRadius.circular(fine('profCellRadius'));
    final own = fineColor('profCellColor');
    return Expanded(
      child: Container(
        margin: EdgeInsets.symmetric(horizontal: fine('profCellGap')),
        decoration: BoxDecoration(
          borderRadius: radius,
          color: own,
          gradient: own != null ? null : LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(p.primary, Colors.white, 0.14)!, p.primaryDark],
          ),
          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: fine('profStatsHeight'), horizontal: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // الرقم الكبير جداً يصغر ليبقى كاملاً داخل خانته.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('$value', style: context.txCard.fine('profCount', fineColor('profCountColor') ?? Colors.white)),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [
                        if (fineOn('profCountIconShow')) ...[
                          Icon(icon, size: fine('profCountIcon'), color: fineColor('profLabelColor') ?? Colors.white70),
                          const SizedBox(width: 4),
                        ],
                        Text(label, style: context.txTiny.fine('profLabel', fineColor('profLabelColor') ?? Colors.white)),
                      ],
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
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 220,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        // صورة ثابتة الارتفاع، ونص يكبر مع حجم الخط.
        mainAxisExtent: 140 + MediaQuery.textScalerOf(context).scale(76),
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
                          child: TagChip(l.isAuction ? 'مزاد' : 'مميز', solid: true, color: l.isAuction ? p.danger : p.gold),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RawText(l.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: context.txStrong),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(formatSar(l.displayPrice), style: context.txStrong.copyWith(color: p.primary)),
                      ),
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

class _UserProfilePageState extends State<UserProfilePage> with BusyGuard {
  PublicProfile? profile;
  List<ListingItem> listings = const [];
  bool _loading = true;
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
      final ok = await confirmAction(
        context,
        title: status == 'friends' ? 'إلغاء الصداقة؟' : 'سحب طلب الصداقة؟',
        body: status == 'friends' ? 'لن يعود ${current.name} من أصدقائك.' : 'سيُلغى الطلب المرسل إلى ${current.name}.',
        ok: 'تأكيد',
        cancel: 'تراجع',
      );
      if (!ok || !mounted) return;
    }
    await guarded(() async {
      final next = await st.setFriend(current.id, status == 'none' || status == 'incoming');
      if (!mounted || next == null) return;
      setState(() => profile = next);
      showAppSnack(
        context,
        switch (next.friendStatus) {
          'friends' => 'أصبحتما صديقين',
          'outgoing' => 'تم إرسال طلب الصداقة',
          _ => status == 'friends' ? 'أُلغيت الصداقة' : 'سُحب طلب الصداقة',
        },
      );
    });
  }

  Future<void> _declineFriend() async {
    final current = profile;
    if (current == null || current.friendRequestId.isEmpty) return;
    await guarded(() async {
      final next = await st.respondFriendRequest(current.friendRequestId, false);
      if (!mounted || next == null) return;
      setState(() => profile = next);
      showAppSnack(context, 'تم رفض الطلب');
    });
  }

  Future<void> _block(PublicProfile pr, bool block) async {
    if (!await ensureSignedIn(context, st)) return;
    if (!mounted) return;
    if (block && !await confirmBlock(context, pr.name)) return;
    if (!mounted) return;
    await guarded(() async {
      if (block) {
        await blockUser(st, pr.id);
      } else {
        await st.api.delete('/api/users/${Uri.encodeComponent(pr.id)}/block');
        st.fetchListings();
        st.fetchChats();
      }
      if (!mounted) return;
      showAppSnack(context, block ? 'تم حظر ${pr.name}' : 'أُلغي حظر ${pr.name}');
      await _load();
    });
  }

  /// نفس خيارات «المزيد» كقائمة منسدلة صغيرة بجانب زر الرجوع (يمين الشاشة).
  Widget _menuButton(PublicProfile pr) {
    final p = context.palette;
    PopupMenuItem<String> row(IconData icon, String title, String value, {Color? color}) => PopupMenuItem<String>(
          value: value,
          child: IconLine(icon, title, color: color, style: context.txBody.copyWith(color: color)),
        );
    return PopupMenuButton<String>(
      tooltip: 'المزيد',
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      icon: const Icon(Icons.more_vert_rounded, size: 20),
      onSelected: (v) {
        switch (v) {
          case 'share':
            shareProfile(context, widget.st, userId: pr.id, name: pr.name, pid: pr.pid?.id ?? '');
          case 'qr':
            showProfileQr(context, widget.st, userId: pr.id, name: pr.name, avatar: pr.avatarUrl, pid: pr.pid);
          case 'call':
            contactPhone(context, pr.phone);
          case 'wa':
            openExternal(context, 'https://wa.me/${pr.phone.replaceAll(RegExp(r'[^0-9]'), '')}');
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

  /// شريط تواصل بارز: أيقونات دائرية صغيرة واضحة (متابعة، صداقة، نكز، رسالة).
  /// خيارات المشاركة والحظر والإبلاغ في زر النقاط الثلاث أعلى الصفحة فقط.
  Widget _actionBar(PublicProfile pr) {
    final p = context.palette;
    final status = pr.friendStatus ?? 'none';
    final (friendLabel, friendIcon) = switch (status) {
      'friends' => ('أصدقاء', Icons.people_alt_rounded),
      'outgoing' => ('أُرسل الطلب', Icons.schedule_send_rounded),
      'incoming' => ('قبول', Icons.how_to_reg_rounded),
      _ => ('إضافة', Icons.person_add_alt_1_rounded),
    };
    final canMessage = st.enableDirectChats && (status == 'friends' || pr.isFollowing) && pr.allows('message');
    final canFollow = pr.isFollowing || (st.may('follow') && pr.allows('follow'));
    final canPoke = st.enablePokes && pr.allows('poke');
    // خيار الصداقة يظهر إذا كانت الطلبات مفعّلة، أو كانت هناك صداقة/طلب قائم يحتاج إدارة.
    final showFriend = status != 'none' || (st.enableFriendRequests && pr.allows('friend'));
    if (!canMessage && !canFollow && !canPoke && !showFriend) return const SizedBox.shrink();
    Widget action(String label, IconData icon, Color color, VoidCallback onTap, {bool active = true}) => Expanded(
          child: MotionBox(
            radius: 16,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: busy ? null : onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: active ? color : color.withValues(alpha: 0.1),
                        border: Border.all(color: color),
                      ),
                      child: Icon(icon, size: 20, color: active ? Colors.white : color),
                    ),
                    const SizedBox(height: 4),
                    Text(label, textAlign: TextAlign.center, style: context.txTiny.copyWith(color: p.ink)),
                  ],
                ),
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: p.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: p.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (canFollow) action(pr.isFollowing ? 'تتابعه' : 'متابعة',
                    pr.isFollowing ? Icons.how_to_reg_rounded : Icons.person_add_rounded, p.primary, _toggleFollow,
                    active: !pr.isFollowing),
                if (showFriend)
                  action(friendLabel, friendIcon, p.verifiedBlue, _friend,
                      active: status == 'none' || status == 'incoming'),
                if (canPoke) action('نكز', Icons.waving_hand_rounded, p.gold, () => _poke(pr)),
                if (canMessage) action('رسالة', Icons.forum_rounded, p.primaryDark, () => _message(pr)),
              ],
            ),
          ),
          if (status == 'incoming')
            TextButton(
              style: TextButton.styleFrom(foregroundColor: p.danger),
              onPressed: busy ? null : _declineFriend,
              child: const Text('رفض طلب الصداقة'),
            ),
        ],
      ),
    );
  }

  Future<void> _poke(PublicProfile pr) async {
    if (!await ensureSignedIn(context, st)) return;
    await guarded(() async {
      await st.pokeUser(pr.id);
      if (mounted) showAppSnack(context, 'نكزت ${pr.name} 👋');
    });
  }

  Future<void> _message(PublicProfile pr) async {
    if (!await ensureSignedIn(context, st)) return;
    await guarded(() async {
      final id = await st.openDirectChat(pr.id);
      if (!mounted) return;
      Navigator.push(context, stateRoute(st, () => ChatThreadPage(st, threadId: id, title: pr.name)));
    });
  }

  Future<void> _toggleFollow() async {
    final current = profile;
    if (current == null) return;
    if (!await ensureSignedIn(context, st)) return;
    await guarded(() async {
      final next = await st.setFollowing(current.id, !current.isFollowing);
      if (!mounted || next == null) return;
      setState(() => profile = next);
      showAppSnack(context, next.isFollowing ? 'أصبحت تتابع ${next.name}' : 'ألغيت المتابعة');
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pr = profile;
    if (pr != null && pr.blockedByMe) {
      return Scaffold(
        appBar: AppBar(title: RawText(pr.name)),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Icon(Icons.block_rounded, size: 64, color: p.danger),
                const SizedBox(height: 12),
                Text('لقد حظرت ${pr.name}', textAlign: TextAlign.center, style: context.txTitle),
                const SizedBox(height: 8),
                Text('لا يظهر لك شيء من إعلاناته أو تعليقاته، ولا يرى شيئاً يخصك.',
                    textAlign: TextAlign.center, style: context.txBody.copyWith(color: p.muted)),
                const SizedBox(height: 16),
                BusyButton(
                  busy: busy,
                  onPressed: () => _block(pr, false),
                  icon: Icons.lock_open_rounded,
                  label: 'إلغاء الحظر',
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
      body: AppRefresh(
        onRefresh: _load,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: ProfileHero(
                nameSize: fine('visName'),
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
                sold: pr?.allows('stats') ?? true ? pr?.sold ?? 0 : -1,
                tier: pr?.tier ?? 0,
                staff: pr?.staff ?? false,
                cosmetics: pr?.cosmetics ?? const {},
                badges: pr?.badges ?? const [],
                idChip: pr?.pid == null ? null : IdChip(pid: pr!.pid!, size: fine('visId')),
                gender: pr?.gender ?? '',
                onFollowers: pr == null
                    ? null
                    : () => !pr.allows('followers')
                        ? showAppSnack(context, 'أخفى صاحب الحساب هذه القائمة')
                        : Navigator.push(context,
                            stateRoute(widget.st, () => FollowListPage(widget.st, userId: pr.id, followers: true))),
                onFollowing: pr == null
                    ? null
                    : () => !pr.allows('following')
                        ? showAppSnack(context, 'أخفى صاحب الحساب هذه القائمة')
                        : Navigator.push(context,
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
              SliverToBoxAdapter(child: StateView.error(_error!, _load))
            else ...[
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverToBoxAdapter(child: SectionTitle('الإعلانات (${listings.length})')),
              ),
              if (listings.isEmpty)
                const SliverToBoxAdapter(child: StateView.empty(Icons.storefront_outlined, 'لا توجد إعلانات نشطة'))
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
    _load();
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final v = await widget.st.fetchFollowList(widget.userId, followers: widget.followers);
      if (mounted) setState(() => users = v);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = users;
    return Scaffold(
      appBar: AppBar(title: Text(widget.followers ? 'المتابِعون' : 'يتابع')),
      body: _error != null
          ? StateView.error(_error!, _load)
          : list == null
              ? const StateView.loading()
              : list.isEmpty
                  ? const StateView.empty(Icons.people_outline_rounded, 'القائمة فارغة')
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final u = list[i];
                        return PersonRow(
                          avatar: PersonAvatar(source: u.avatarUrl, name: u.name),
                          name: u.name,
                          verified: u.verified,
                          trailing: [Icon(Icons.chevron_right_rounded, color: context.palette.muted)],
                          onTap: () => openUserProfile(context, widget.st, u.id, name: u.name, avatar: u.avatarUrl),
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
