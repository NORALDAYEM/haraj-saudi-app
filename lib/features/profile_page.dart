import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../auth/phone_auth_pages.dart';
import '../main.dart';
import 'address_picker.dart';
import 'rides/ride_request_page.dart' show MapPointPickerPage;
import 'badges_ui.dart';
import 'business/business_pages.dart';
import 'change_phone_page.dart';
import 'moderation/moderation_pages.dart';
import 'support_hub_page.dart';
import '../theme/theme_settings_page.dart';
import 'kyc_page.dart';
import 'live_edit.dart';
import 'location_gate.dart';
import 'coin_store_page.dart';
import 'ids_store.dart';
import 'requests_pages.dart';
import 'share_qr.dart';
import 'ui_kit.dart';
import 'listings_map_page.dart';
import 'user_profile_page.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// تغيير الصورة الشخصية أو الغلاف: تُرفع للسيرفر وتظهر لكل المستخدمين.
Future<void> changeProfileImage(BuildContext context, HarajState st, {required bool cover}) async {
  final hasImage = cover ? st.coverSource.isNotEmpty : st.avatarSource.isNotEmpty;
  final bytes = await pickImageBytes(context, cover: cover, allowRemove: hasImage);
  if (bytes == null || !context.mounted) return;
  try {
    if (bytes.isEmpty) {
      if (st.liveMode) {
        await st.updateMyProfile(avatarUrl: cover ? null : '', coverUrl: cover ? '' : null);
      } else if (cover) {
        st.setCoverPath('');
      } else {
        st.setAvatarPath(null);
      }
      if (context.mounted) showAppSnack(context, 'تمت إزالة الصورة');
      return;
    }
    if (st.liveMode) {
      showAppSnack(context, 'جاري رفع الصورة...');
      final url = await st.uploadImage(bytes, contentType: imageMimeOf(bytes));
      await st.updateMyProfile(avatarUrl: cover ? null : url, coverUrl: cover ? url : null);
    } else {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/${cover ? 'cover' : 'avatar'}_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await file.writeAsBytes(bytes);
      if (cover) {
        st.setCoverPath(file.path);
      } else {
        st.setAvatarPath(file.path);
      }
    }
    if (context.mounted) showAppSnack(context, cover ? 'تم تحديث صورة الغلاف' : 'تم تحديث صورتك الشخصية');
  } catch (e) {
    if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
  }
}

/// تعديل الاسم والنبذة.
const _phoneVis = {
  'nobody': ('لا أحد (مخفي)', Icons.visibility_off_rounded),
  'contacts': ('من أتحدث معهم فقط', Icons.forum_rounded),
  'followers': ('متابعيني فقط', Icons.group_rounded),
  'everyone': ('الجميع', Icons.public_rounded),
};

String phoneVisibilityLabel(String v) => (_phoneVis[v] ?? _phoneVis['nobody']!).$1;

Future<void> choosePhoneVisibility(BuildContext context, HarajState st) async {
  final picked = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Text('من يرى رقم جوالي؟', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          ),
          for (final e in _phoneVis.entries)
            ListTile(
              leading: Icon(e.value.$2),
              title: Text(e.value.$1),
              trailing: st.phoneVisibility == e.key ? Icon(Icons.check_circle_rounded, color: ctx.palette.success) : null,
              onTap: () => Navigator.pop(ctx, e.key),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (picked == null || picked == st.phoneVisibility) return;
  try {
    await st.setPhoneVisibility(picked);
    if (context.mounted) showAppSnack(context, 'تم الحفظ: ${phoneVisibilityLabel(picked)}');
  } catch (e) {
    if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
  }
}

/// تفعيل أو إيقاف مشاركة الموقع المباشر بموافقة واضحة من المستخدم.
Future<void> toggleLiveTracking(BuildContext context, HarajState st, bool on) async {
  if (!on) {
    await st.stopLiveTracking();
    if (context.mounted) showAppSnack(context, 'تم إيقاف مشاركة الموقع');
    return;
  }
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('مشاركة موقعك المباشر؟'),
      content: const Text(
        'سيُرسل موقعك كل نصف دقيقة تقريباً إلى فريق إدارة حراج لمتابعة الشحن والدعم، '
        'ويستمر ذلك حتى بعد إغلاق التطبيق مع إشعار دائم يوضح أن المشاركة تعمل.\n\n'
        'لا يظهر موقعك لبقية المستخدمين، ويمكنك الإيقاف في أي وقت من هنا.',
        style: TextStyle(height: 1.6),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تفعيل')),
      ],
    ),
  );
  if (yes != true) return;
  try {
    await st.startLiveTracking();
    if (context.mounted) showAppSnack(context, 'تم تفعيل مشاركة الموقع المباشر');
  } catch (e) {
    if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
  }
}

Future<void> editProfileInfo(BuildContext context, HarajState st) async {
  final nameCtrl = TextEditingController(text: st.userName);
  final bioCtrl = TextEditingController(text: st.bio);
  var gender = st.myGender;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
      title: const Text('تعديل الملف الشخصي'),
      content: SingleChildScrollView(
        child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameCtrl,
            maxLength: 40,
            decoration: InputDecoration(
              labelText: 'الاسم',
              helperText: st.liveMode ? 'تغيير الاسم لا يُعتمد إلا بعد موافقة الإدارة' : null,
            ),
          ),
          if (st.pendingName != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('بانتظار الموافقة: «${st.pendingName}»',
                  style: TextStyle(color: ctx.palette.gold, fontWeight: FontWeight.w700)),
            ),
          TextField(
            controller: bioCtrl,
            maxLength: 300,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'نبذة عنك', hintText: 'مثال: معرض سيارات في الرياض'),
          ),
          // علامة الذكر أو الأنثى بجانب اسمك.
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text('الجنس', style: TextStyle(fontWeight: FontWeight.w800, color: ctx.palette.ink)),
          ),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'male', icon: Icon(Icons.male_rounded, color: Color(0xFF3B82F6)), label: Text('ذكر')),
              ButtonSegment(value: 'female', icon: Icon(Icons.female_rounded, color: Color(0xFFEC4899)), label: Text('أنثى')),
            ],
            emptySelectionAllowed: true,
            selected: {if (gender.isNotEmpty) gender},
            onSelectionChanged: (v) => setLocal(() => gender = v.isEmpty ? '' : v.first),
          ),
        ],
      ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
      ],
    ),
    ),
  );
  final name = nameCtrl.text.trim();
  final bio = bioCtrl.text;
  nameCtrl.dispose();
  bioCtrl.dispose();
  if (ok != true || !context.mounted) return;
  final nameChanged = name != st.userName.trim();
  try {
    await st.updateMyProfile(
      name: nameChanged ? name : null,
      bio: bio,
      gender: gender != st.myGender ? gender : null,
    );
    if (context.mounted) {
      showAppSnack(
          context,
          nameChanged && st.liveMode
              ? 'تم إرسال طلب تغيير الاسم للإدارة، وسيصلك إشعار بعد المراجعة'
              : 'تم حفظ ملفك الشخصي');
    }
  } catch (e) {
    if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
  }
}

/// قائمة ملفي: المشاركة، رمز QR، المسح، المحظورون، ومسح التأثيرات.
Future<void> showMyProfileMenu(BuildContext context, HarajState st) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (st.shows('profile.qr'))
          ListTile(
            leading: const Icon(Icons.ios_share_rounded),
            title: const Text('مشاركة ملفي الشخصي'),
            subtitle: const Text('واتساب، سناب، تويتر وغيرها'),
            onTap: () {
              Navigator.pop(ctx);
              shareProfile(context, st, userId: st.verifiedUserId ?? '', name: st.userName, pid: st.myPid?.id ?? '');
            },
          ),
          if (st.shows('profile.qr'))
          ListTile(
            leading: const Icon(Icons.qr_code_2_rounded),
            title: const Text('رمز QR الخاص بي'),
            onTap: () {
              Navigator.pop(ctx);
              showProfileQr(context, st, userId: st.verifiedUserId ?? '', name: st.userName, avatar: st.avatarSource, pid: st.myPid);
            },
          ),
          if (st.shows('profile.qr'))
          ListTile(
            leading: const Icon(Icons.qr_code_scanner_rounded),
            title: const Text('مسح رمز QR'),
            subtitle: const Text('افتح ملف أي مستخدم أو إعلان بمسح رمزه'),
            onTap: () {
              Navigator.pop(ctx);
              openQrScanner(context, st);
            },
          ),
          ListTile(
            leading: const Icon(Icons.block_rounded),
            title: const Text('المحظورون'),
            onTap: () {
              Navigator.pop(ctx);
              Navigator.push(context, stateRoute(st, () => BlockedUsersPage(st)));
            },
          ),
          if (st.shows('profile.resetEffects'))
          ListTile(
            leading: const Icon(Icons.auto_fix_off_rounded),
            title: const Text('مسح التأثيرات'),
            subtitle: const Text('إرجاع البروفايل للوضع الافتراضي (رقم الـ ID لا يتغير)'),
            onTap: () async {
              Navigator.pop(ctx);
              final ok = await showDialog<bool>(
                context: context,
                builder: (d) => AlertDialog(
                  title: const Text('مسح كل التأثيرات؟'),
                  content: const Text(
                      'سيُلغى تفعيل الإطار ولون الاسم والعلامة وتأثير الغلاف، ويعود ملفك للشكل الافتراضي. '
                      'مشترياتك تبقى في «مشترياتي» ويمكنك إعادة تفعيلها، ورقم الـ ID لا يتغير.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('تراجع')),
                    FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('مسح')),
                  ],
                ),
              );
              if (ok != true || !context.mounted) return;
              try {
                await st.resetCosmetics();
                if (context.mounted) showAppSnack(context, 'عاد ملفك للوضع الافتراضي');
              } catch (e) {
                if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
              }
            },
          ),
        ],
      ),
    ),
  );
}

/// المستخدمون المحظورون مع إلغاء الحظر.
class BlockedUsersPage extends StatefulWidget {
  final HarajState st;
  const BlockedUsersPage(this.st, {super.key});

  @override
  State<BlockedUsersPage> createState() => _BlockedUsersPageState();
}

class _BlockedUsersPageState extends State<BlockedUsersPage> {
  List<Map<String, dynamic>>? _users;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await widget.st.api.get('/api/me/blocks');
      if (mounted) {
        setState(() => _users = (d['users'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList());
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _unblock(Map u) async {
    try {
      await widget.st.api.delete('/api/users/${Uri.encodeComponent(u['id'].toString())}/block');
      if (!mounted) return;
      showAppSnack(context, 'أُلغي حظر ${u['name']}');
      widget.st.fetchListings();
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final users = _users;
    return Scaffold(
      appBar: AppBar(title: const Text('المحظورون')),
      body: users == null
          ? Center(child: _error == null ? const CircularProgressIndicator() : Text(_error!, style: TextStyle(color: p.muted)))
          : users.isEmpty
              ? Center(child: Text('لا يوجد مستخدمون محظورون', style: TextStyle(color: p.muted)))
              : ListView.separated(
                  itemCount: users.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final u = users[i];
                    return ListTile(
                      leading: AppAvatar(source: (u['avatarUrl'] ?? '').toString(), name: (u['name'] ?? '').toString()),
                      title: Text('${u['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      trailing: OutlinedButton(onPressed: () => _unblock(u), child: const Text('إلغاء الحظر')),
                    );
                  },
                ),
    );
  }
}

class ProfilePage extends StatelessWidget {
  final HarajState st;
  const ProfilePage(this.st, {super.key});

  String _themeSummary() {
    final mode = switch (st.themeMode) {
      ThemeMode.light => 'فاتح',
      ThemeMode.dark => 'داكن',
      ThemeMode.system => 'تلقائي',
    };
    return '${st.themePreset.name} • $mode';
  }

  Future<void> _updateLocation(BuildContext context) async {
    final point = await requireLocation(
      context,
      st,
      reason: 'نحفظ موقعك لحساب المسافة إلى الإعلانات وتسريع طلبات الشراء والشحن.',
    );
    if (point != null && context.mounted) {
      showAppSnack(context, 'تم حفظ موقعك: ${point.label}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final openPurchases = st.purchaseRequests.where((r) => r.isOpen).length;
    final openShipping = st.shippingRequests.where((r) => r.isOpen).length;
    final location = st.userLocation;
    void onBadge(BadgeInfo b) => showBadgeDetails(context, b, onToggleHidden: (hidden) async {
          try {
            await st.setBadgeHidden(b.id, hidden);
          } catch (e) {
            if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
          }
        });
    return Scaffold(
      // الجزء العلوي ثابت (الغلاف والاسم والإحصاءات)، والتصفح أسفله فقط.
      body: Column(
        children: [
          Stack(
            children: [
          Container(
            // حافة ذهبية سفلية بتدرج (بدل إطار غير متساوٍ مع زوايا دائرية، وهو غير مدعوم).
            padding: const EdgeInsets.only(bottom: 1.6),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
              gradient: LinearGradient(colors: [p.gold.withValues(alpha: 0.2), p.gold, p.gold.withValues(alpha: 0.2)]),
              boxShadow: [
                BoxShadow(color: p.primaryDark.withValues(alpha: 0.18), blurRadius: 22, offset: const Offset(0, 8)),
              ],
            ),
            child: Container(
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: SurfaceClip(
              surfaceKey: 'profileHeader',
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
              child: EditableRegion(
              st: st,
              spec: EditSpecs.profileHeader,
              child: ProfileHero(
              staffTitle: st.myStaffTitle,
              flag: st.isGuest ? '' : st.country.flag,
              // رصيد المحفظة بعملة ذهبية صغيرة في طرف سطر الاسم.
              // محفظة مصغّرة بعملة صغيرة في أقصى يسار سطر الاسم.
              nameTrailing: st.isGuest || !st.shows('profile.coins')
                  ? null
                  : WalletChip(
                      st: st,
                      onTap: () => Navigator.push(context, stateRoute(st, () => CoinStorePage(st))),
                    ),
              nameSize: 16.5,
              gender: st.isGuest ? '' : st.myGender,
              // رقم المعرّف المرتبط بالجوال، والضغط يفتح متجر الأرقام المميزة.
              idChip: st.isGuest || st.myPid == null || !st.shows('profile.id')
                  ? null
                  : IdChip(
                      pid: st.myPid!,
                      size: 11,
                      onTap: st.enableIdStore && st.enableCosmeticStore
                          ? () => Navigator.push(context, stateRoute(st, () => CosmeticStorePage(st, initialTab: 'ids')))
                          : null,
                    ),
              compact: true,
              showBadges: false,
              coverHeight: st.profileCoverHeight * 0.62,
              avatarRadius: st.profileAvatarRadius * 0.86,
              statsScale: st.profileStatsScale,
              bought: st.purchaseRequests.where((r) => r.status == PurchaseStatus.accepted).length,
              onSold: st.isGuest ? null : () => Navigator.push(context, stateRoute(st, () => MyListingsPage(st))),
              onBought: st.isGuest ? null : () => Navigator.push(context, stateRoute(st, () => PurchaseRequestsPage(st))),
              name: st.isGuest ? 'زائر' : st.userName,
              avatar: st.avatarSource,
              cover: st.coverSource,
              bio: st.bio,
              verified: st.kycStatus == KycStatus.verified,
              followers: st.followersCount,
              following: st.followingCount,
              listings: st.myListings.length,
              sold: st.myListings.where((l) => l.status == 'sold').length,
              onEditAvatar: st.isGuest ? null : () => changeProfileImage(context, st, cover: false),
              onEditCover: st.isGuest ? null : () => changeProfileImage(context, st, cover: true),
              onEditProfile: st.isGuest ? null : () => editProfileInfo(context, st),
              tier: st.myTier,
              staff: st.myStaff,
              cosmetics: st.myCosmetics,
              badges: st.myBadges,
              onBadgeTap: onBadge,
              onFollowers: st.verifiedUserId == null
                  ? null
                  : () => Navigator.push(context,
                      stateRoute(st, () => FollowListPage(st, userId: st.verifiedUserId!, followers: true))),
              onFollowing: st.verifiedUserId == null
                  ? null
                  : () => Navigator.push(context,
                      stateRoute(st, () => FollowListPage(st, userId: st.verifiedUserId!, followers: false))),
            ),
            ),
            ),
          ),
          ),
              // ثلاث نقاط: مشاركة ملفي، رمز QR، مسح رمز، المحظورون، مسح التأثيرات.
              if (!st.isGuest)
                PositionedDirectional(
                  top: MediaQuery.of(context).padding.top + 6,
                  end: 8,
                  child: Material(
                    color: Colors.black.withValues(alpha: 0.35),
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: 'المزيد',
                      onPressed: () => showMyProfileMenu(context, st),
                      icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
                    ),
                  ),
                ),
            ],
          ),
          Expanded(
            child: CustomScrollView(
              slivers: [
          if (st.myBadges.isNotEmpty)
            SliverToBoxAdapter(
              child: BadgesShowcase(badges: st.myBadges, onTap: onBadge, showHidden: true),
            ),
          if (st.pendingName != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: p.gold.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.hourglass_top_rounded, color: p.gold, size: 20),
                      const SizedBox(width: 8),
                      Expanded(child: Text('طلب تغيير الاسم إلى «${st.pendingName}» بانتظار موافقة الإدارة')),
                    ],
                  ),
                ),
              ),
            ),
          // قوائم «حسابي» أطول ومرتبة: مسافات أوسع وعناوين واضحة وأيقونات ملونة.
          ListTileTheme(
            data: ListTileThemeData(
              minVerticalPadding: 12,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              iconColor: p.primary,
              titleTextStyle: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: p.ink),
              subtitleTextStyle: TextStyle(fontSize: 12.5, color: p.muted, height: 1.4),
              leadingAndTrailingTextStyle: TextStyle(fontSize: 13, color: p.muted),
            ),
            child: SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            sliver: SliverList.list(
              children: [
                // كل مربع يفتح وجهة واحدة لا تتكرر في باقي الصفحة.
                EditableRegion(
                  st: st,
                  spec: EditSpecs.profileTiles,
                  child: GridView.count(
                  // مربعات صغيرة بارزة: العدد في الصف من الإدارة (الافتراضي 3).
                  crossAxisCount: st.profileTileColumns,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: st.profileTileAspect * 2 / st.profileTileColumns,
                  children: [
                    _PhotoAction(
                      st: st,
                      tileKey: 'listings',
                      colors: const [Color(0xFF34D399), Color(0xFF059669)],
                      image: AppImages.sofa,
                      title: 'إعلاناتي',
                      value: '${st.myListings.length}',
                      icon: Icons.storefront_rounded,
                      onTap: () => Navigator.push(context, stateRoute(st, () => MyListingsPage(st))),
                    ),
                    _PhotoAction(
                      st: st,
                      tileKey: 'purchases',
                      colors: const [Color(0xFF60A5FA), Color(0xFF1D4ED8)],
                      image: AppImages.landCruiser,
                      title: 'طلبات الشراء',
                      value: '$openPurchases',
                      icon: Icons.shopping_bag_rounded,
                      onTap: () => Navigator.push(context, stateRoute(st, () => PurchaseRequestsPage(st))),
                    ),
                    _PhotoAction(
                      st: st,
                      tileKey: 'shipping',
                      colors: const [Color(0xFF818CF8), Color(0xFF4338CA)],
                      image: AppImages.landCruiserRoad,
                      title: 'طلبات السيارة',
                      value: '$openShipping',
                      icon: Icons.local_taxi_rounded,
                      onTap: () => Navigator.push(context, stateRoute(st, () => ShippingRequestsPage(st))),
                    ),
                    if (st.liveMode && !st.isGuest && st.enableCosmeticStore)
                      _PhotoAction(
                        st: st,
                        tileKey: 'cosmetics',
                        colors: const [Color(0xFFF472B6), Color(0xFF9333EA)],
                        image: AppImages.homeBanner,
                        title: 'متجر الزينة',
                        value: '✨',
                        icon: Icons.auto_awesome_rounded,
                        gold: true,
                        onTap: () => Navigator.push(context, stateRoute(st, () => CosmeticStorePage(st))),
                      ),
                    // حساب الأعمال: «ترقية الحساب» قبل الموافقة، ثم اسم الحساب (رحلاتي، متجري، معرضي...).
                    if (st.liveMode && !st.isGuest)
                      _PhotoAction(
                        st: st,
                        tileKey: 'business',
                        colors: st.partnerStatus == 'approved'
                            ? const [Color(0xFFFBBF24), Color(0xFFB45309)]
                            : const [Color(0xFF94A3B8), Color(0xFF334155)],
                        image: AppImages.landCruiserRoad,
                        title: st.businessTileTitle,
                        value: switch (st.partnerStatus) {
                          'approved' => '★',
                          'pending' => '⏳',
                          _ => '+',
                        },
                        icon: switch (st.partnerStatus == 'approved' ? st.partnerType : '') {
                          'driver' => Icons.local_taxi_rounded,
                          'merchant' => Icons.store_rounded,
                          'car_showroom' => Icons.directions_car_rounded,
                          'furniture_showroom' => Icons.chair_rounded,
                          'real_estate' => Icons.apartment_rounded,
                          'hotel' => Icons.hotel_rounded,
                          'apartment_owner' => Icons.meeting_room_rounded,
                          _ => Icons.business_center_rounded,
                        },
                        gold: st.partnerStatus == 'approved',
                        onTap: () async {
                          await Navigator.push(context, stateRoute(st, () => BusinessModePage(st)));
                          await st.refreshAccountStatus();
                        },
                      ),
                    if (st.isModerator)
                      _PhotoAction(
                        st: st,
                        tileKey: 'moderation',
                        colors: const [Color(0xFF7C3AED), Color(0xFF4C1D95)],
                        image: AppImages.homeBanner,
                        title: 'لوحة الإشراف',
                        value: '🛡',
                        icon: Icons.shield_rounded,
                        gold: true,
                        onTap: () => Navigator.push(context, stateRoute(st, () => ModeratorHubPage(st))),
                      ),
                  ],
                ),
                ),
                const SizedBox(height: 12),
                if (st.isGuest || !st.phoneVerified)
                  Card(
                    color: p.primary.withValues(alpha: 0.08),
                    child: ListTile(
                      leading: const Icon(Icons.sms_outlined),
                      title: const Text('سجّل بالجوال ووثّق رقمك'),
                      subtitle: const Text(
                          'برسالة SMS — يزيد ثقة المشترين بإعلاناتك'),
                      trailing: const Icon(Icons.chevron_left_rounded),
                      onTap: st.logout,
                    ),
                  ),
                const _SectionTitle('موقعي'),
                _MyLocationCard(
                  st: st,
                  location: location,
                  onUpdate: () => _updateLocation(context),
                ),
                if (st.liveMode && !st.isGuest) ...[
                  const _SectionTitle('الحساب والأمان'),
                  Card(
                    child: Column(
                      children: [
                        // بيانات الملف: الاسم والنبذة والنوع (تظهر علامة ذكر/أنثى للمستخدمين).
                        ListTile(
                          leading: Icon(
                            st.myGender == 'female'
                                ? Icons.female_rounded
                                : st.myGender == 'male'
                                    ? Icons.male_rounded
                                    : Icons.badge_outlined,
                            color: st.myGender == 'female'
                                ? const Color(0xFFEC4899)
                                : st.myGender == 'male'
                                    ? const Color(0xFF3B82F6)
                                    : null,
                          ),
                          title: const Text('بيانات الملف الشخصي'),
                          subtitle: Text(
                              'النوع: ${st.myGender == 'female' ? 'أنثى' : st.myGender == 'male' ? 'ذكر' : 'غير محدد'} • الاسم والنبذة'),
                          trailing: const Icon(Icons.edit_rounded, size: 18),
                          onTap: () => editProfileInfo(context, st),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.verified_user_outlined),
                          title: const Text('توثيق الهوية'),
                          subtitle: Text(switch (st.kycStatus) {
                            KycStatus.unverified => 'غير موثق',
                            KycStatus.pendingReview => 'قيد المراجعة',
                            KycStatus.verified => 'موثق ✓',
                            KycStatus.rejected => 'مرفوض — أعد الإرسال',
                          }),
                          trailing: const Icon(Icons.chevron_left_rounded),
                          onTap: () => Navigator.push(context, stateRoute(st, () => KycPage(st))),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.phone_iphone_rounded),
                          title: Text('رقم الجوال ${st.country.flag}'),
                          subtitle: Text(st.userPhone, textDirection: TextDirection.ltr, textAlign: TextAlign.end),
                          trailing: const Icon(Icons.edit_rounded, size: 18),
                          onTap: () => Navigator.push(context, stateRoute(st, () => ChangePhonePage(st))),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.phone_locked_rounded),
                          title: const Text('من يرى رقم جوالي'),
                          subtitle: Text(phoneVisibilityLabel(st.phoneVisibility)),
                          trailing: const Icon(Icons.chevron_left_rounded),
                          onTap: () => choosePhoneVisibility(context, st),
                        ),
                        if (st.passwordLogin && st.phoneVerified) ...[
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(Icons.password_rounded),
                            title: Text(st.hasPassword ? 'تغيير كلمة المرور' : 'تعيين كلمة مرور للدخول'),
                            subtitle: const Text('ادخل برقمك وكلمة المرور بدون رسائل SMS'),
                            trailing: const Icon(Icons.chevron_left_rounded),
                            onTap: () => Navigator.push(
                                context, stateRoute(st, () => SetPasswordPage(st, change: st.hasPassword))),
                          ),
                        ],
                        if (st.enableLiveTracking) ...[
                          const Divider(height: 1),
                          SwitchListTile(
                            secondary: Icon(Icons.my_location_rounded,
                                color: st.liveTracking ? context.palette.success : null),
                            title: const Text('مشاركة موقعي المباشر'),
                            subtitle: Text(st.liveTracking
                                ? 'مفعّلة${st.liveTrackingLastSent == null ? '' : ' • آخر تحديث ${TimeOfDay.fromDateTime(st.liveTrackingLastSent!).format(context)}'}'
                                : 'لتتبع الشحنات والدعم، وتستمر حتى بعد إغلاق التطبيق'),
                            value: st.liveTracking,
                            onChanged: (on) => toggleLiveTracking(context, st, on),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const _SectionTitle('التطبيق'),
                Card(
                  child: Column(
                    children: [
                      if (st.allowUserThemeChange) ...[
                        ListTile(
                          leading: const Icon(Icons.palette_outlined),
                          title: const Text('المظهر والثيمات'),
                          subtitle: Text(_themeSummary()),
                          trailing: const Icon(Icons.chevron_left_rounded),
                          onTap: () => Navigator.push(context,
                              stateRoute(st, () => ThemeSettingsPage(st))),
                        ),
                        const Divider(height: 1),
                      ],
                      // الدعم الفني في مكان واحد فقط.
                      if (st.shows('profile.support')) ...[
                        ListTile(
                          leading: const Icon(Icons.support_agent_rounded),
                          title: const Text('الدعم الفني والمساعدة'),
                          subtitle: const Text('محادثة مباشرة، تذاكر برقم للمتابعة، اتصال وواتساب، والشروط'),
                          trailing: const Icon(Icons.chevron_left_rounded),
                          onTap: () => Navigator.push(context, stateRoute(st, () => SupportHubPage(st))),
                        ),
                        const Divider(height: 1),
                      ],
                      ListTile(
                        leading: Icon(Icons.logout_rounded, color: p.danger),
                        title: Text('تسجيل الخروج',
                            style: TextStyle(color: p.danger)),
                        onTap: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('تسجيل الخروج'),
                              content:
                                  const Text('هل تريد تسجيل الخروج من حسابك؟'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('إلغاء'),
                                ),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                      backgroundColor: p.danger),
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('خروج'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) st.logout();
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// زر بارز بصورة حقيقية خلفه.
/// مربع خيار في «حسابي»: ملوّن بأيقونة بارزة (افتراضي)، أو صورة حقيقية،
/// أو صورة يرفعها المسؤول. الأيقونة والخط يتكيفان تلقائياً مع حجم المربع.
class _PhotoAction extends StatelessWidget {
  final HarajState st;
  final String tileKey;
  final List<Color> colors;
  final String image;
  final String title;
  final String value;
  final IconData icon;
  final bool gold;
  final VoidCallback onTap;
  const _PhotoAction({
    required this.st,
    required this.tileKey,
    required this.colors,
    required this.image,
    required this.title,
    required this.value,
    required this.icon,
    required this.onTap,
    this.gold = false,
  });

  @override
  Widget build(BuildContext context) {
    final custom = st.profileTileImages[tileKey] ?? '';
    final usePhoto = custom.isNotEmpty || st.profileTileStyle == 'photo';
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      elevation: 4,
      shadowColor: colors.last.withValues(alpha: 0.5),
      child: InkWell(
        onTap: onTap,
        child: LayoutBuilder(
          builder: (context, c) {
            final side = c.biggest.shortestSide;
            final iconBox = (side * 0.36).clamp(28.0, 64.0);
            final valueSize = (side * 0.2).clamp(14.0, 30.0);
            final titleSize = (side * 0.12).clamp(11.0, 17.0);
            return Stack(
              fit: StackFit.expand,
              children: [
                if (usePhoto) ...[
                  NetworkPhoto(url: custom.isNotEmpty ? custom : image, width: double.infinity),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.black.withValues(alpha: 0.05), colors.last.withValues(alpha: 0.9)],
                      ),
                    ),
                  ),
                ] else ...[
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: colors,
                      ),
                    ),
                  ),
                  // لمعة علوية ودائرة زخرفية تعطي عمقاً.
                  Positioned(
                    top: -side * 0.35,
                    left: -side * 0.25,
                    child: Container(
                      width: side * 0.9,
                      height: side * 0.9,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.12)),
                    ),
                  ),
                  PositionedDirectional(
                    end: -side * 0.08,
                    bottom: -side * 0.1,
                    child: Icon(icon, size: side * 0.62, color: Colors.white.withValues(alpha: 0.16)),
                  ),
                ],
                Padding(
                  padding: EdgeInsets.all((side * 0.09).clamp(8.0, 14.0)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: iconBox,
                        height: iconBox,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(iconBox * 0.32),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Colors.white.withValues(alpha: 0.45), Colors.white.withValues(alpha: 0.18)],
                          ),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.6)),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 8, offset: const Offset(0, 3))],
                        ),
                        child: Icon(icon, color: Colors.white, size: iconBox * 0.58),
                      ),
                      const Spacer(),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(value,
                            maxLines: 1,
                            style: TextStyle(color: Colors.white, fontSize: valueSize, fontWeight: FontWeight.w900, height: 1.1)),
                      ),
                      // اسم المربع كاملاً دائماً: يصغر الخط عند الحاجة بدل القص.
                      SizedBox(
                        width: double.infinity,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(title,
                              maxLines: 1,
                              style: TextStyle(color: Colors.white, fontSize: titleSize, fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: context.palette.ink,
        ),
      ),
    );
  }
}


/// خانة الموقع: خريطة مصغّرة لموقعي، العنوان والدقة ووقت التحديد،
/// وأزرار التحديث وعرض الإعلانات القريبة على الخريطة.
class _MyLocationCard extends StatelessWidget {
  final HarajState st;
  final GeoPoint? location;
  final VoidCallback onUpdate;
  const _MyLocationCard({required this.st, required this.location, required this.onUpdate});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final loc = location;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // بدون موقع: لا مساحة فارغة، فقط سطر مختصر وأزرار؛ ومع الموقع خريطة مصغّرة.
          if (loc != null)
          SizedBox(
            height: 130,
            child: IgnorePointer(
                    child: FlutterMap(
                      options: MapOptions(initialCenter: LatLng(loc.latitude, loc.longitude), initialZoom: 14),
                      children: [
                        TileLayer(
                          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'sa.haraj.haraj_saudi_app',
                        ),
                        MarkerLayer(markers: [
                          Marker(
                            point: LatLng(loc.latitude, loc.longitude),
                            width: 40,
                            height: 40,
                            child: Icon(Icons.location_on_rounded, color: p.danger, size: 40),
                          ),
                        ]),
                      ],
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: (loc == null ? p.gold : p.primary).withValues(alpha: 0.14),
                  ),
                  child: Icon(loc == null ? Icons.location_searching_rounded : Icons.place_rounded,
                      size: 20, color: loc == null ? p.gold : p.primary),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(loc == null ? 'لم تحدد موقعك بعد' : loc.fullLabel,
                          style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
                      if (loc == null)
                        Text('مطلوب عند نشر إعلان أو طلب شراء أو شحن',
                            style: TextStyle(fontSize: 11.5, color: p.muted)),
                      if (loc != null)
                        Text(
                          '${st.country.flag} ${loc.coordinatesText}'
                          '${loc.accuracyMeters != null ? ' • دقة ${loc.accuracyMeters!.round()} م' : ''}'
                          ' • ${formatAgo(loc.capturedAt)}',
                          style: TextStyle(fontSize: 11.5, color: p.muted),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            child: Wrap(
              alignment: WrapAlignment.spaceAround,
              children: [
                TextButton.icon(
                  onPressed: onUpdate,
                  icon: const Icon(Icons.my_location_rounded),
                  label: Text(loc == null ? 'تحديد موقعي' : 'تحديث موقعي'),
                ),
                // العنوان كاملاً من القوائم: الدولة، المنطقة، المدينة، الحي، ثم ضبطه على الخريطة.
                TextButton.icon(
                  onPressed: () async {
                    final a = await showAddressPicker(context, st, title: 'عنواني');
                    if (a == null || !context.mounted) return;
                    final pt = await a.locate();
                    if (!context.mounted) return;
                    if (pt == null) {
                      showAppSnack(context, 'تعذر إيجاد العنوان، حدده على الخريطة', error: true);
                      return;
                    }
                    final exact = await Navigator.push<GeoPoint>(
                      context,
                      MaterialPageRoute(builder: (_) => MapPointPickerPage(st: st, initial: pt, title: 'عنواني بالضبط')),
                    );
                    st.setManualLocation(exact ?? pt);
                    if (context.mounted) showAppSnack(context, 'تم حفظ عنوانك: ${(exact ?? pt).fullLabel}');
                  },
                  icon: const Icon(Icons.list_alt_rounded),
                  label: const Text('اختيار العنوان'),
                ),
                TextButton.icon(
                  onPressed: () => Navigator.push(context, stateRoute(st, () => ListingsMapPage(st))),
                  icon: const Icon(Icons.map_rounded),
                  label: const Text('الإعلانات القريبة'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
