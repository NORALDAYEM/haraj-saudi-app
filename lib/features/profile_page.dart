import 'dart:io';
import 'dart:math' as math;

import '../core/ui_text.dart';
import 'package:path_provider/path_provider.dart';
import '../core/app_icons.dart';

import '../auth/phone_auth_pages.dart';
import '../main.dart';
import 'business/debts_page.dart';
import 'business/finance_page.dart';
import 'business/store_manager.dart' show StoreWorkCard;
import 'ad_board_view.dart';
import 'custom_content.dart';
import 'address_picker.dart';
import 'maps/app_map.dart' show AppTileLayer;
import 'pay_methods.dart' show TestAccountsCard;
import 'rides/ride_request_page.dart' show MapPointPickerPage;
import 'badges_ui.dart';
import 'business/business_pages.dart';
import 'change_phone_page.dart';
import 'jobs/cv_pages.dart' show CvLibraryPage;
import 'profile_details.dart';
import 'moderation/moderation_pages.dart';
import 'support_hub_page.dart';
import 'experience/experience.dart' show AmbienceMusic;
import '../theme/theme_settings_page.dart';
import 'kyc_page.dart';
import 'live_edit.dart';
import 'location_gate.dart';
import 'ids_store.dart';
import 'requests_pages.dart';
import 'share_qr.dart';
import 'ui_kit.dart';
import 'listings_map_page.dart';
import 'promote.dart';
import 'privacy_page.dart';
import 'shared/uia_widgets.dart';
import 'shared/uic_widgets.dart';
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

/// خيارات ظهور رقم الجوال.
const _phoneVis = {
  'nobody': 'لا أحد (مخفي)',
  'contacts': 'من أتحدث معهم فقط',
  'followers': 'متابعيني فقط',
  'everyone': 'الجميع',
};

String phoneVisibilityLabel(String v) => _phoneVis[v] ?? _phoneVis['nobody']!;

Future<void> choosePhoneVisibility(BuildContext context, HarajState st) async {
  final picked = await pickOption<String>(
    context,
    title: 'من يرى رقم جوالي؟',
    options: [for (final e in _phoneVis.entries) (e.key, e.value)],
    selected: st.phoneVisibility,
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
  final yes = await confirmAction(
    context,
    title: 'مشاركة موقعك المباشر؟',
    body: 'سيُرسل موقعك كل نصف دقيقة تقريباً إلى فريق إدارة حراج لمتابعة الشحن والدعم، '
        'ويستمر ذلك حتى بعد إغلاق التطبيق مع إشعار دائم يوضح أن المشاركة تعمل.\n\n'
        'لا يظهر موقعك لبقية المستخدمين، ويمكنك الإيقاف في أي وقت من هنا.',
    ok: 'تفعيل',
    cancel: 'إلغاء',
  );
  if (!yes) return;
  try {
    await st.startLiveTracking();
    if (context.mounted) showAppSnack(context, 'تم تفعيل مشاركة الموقع المباشر');
  } catch (e) {
    if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
  }
}

/// تعديل الملف الشخصي كاملاً: الأساسية، الجنس، العنوان، العمل والتعليم، السيرة، اللغات، روابط التواصل.
Future<void> editProfileInfo(BuildContext context, HarajState st) async {
  await Navigator.push<bool>(context, stateRoute(st, () => EditProfilePage(st)));
}

/// قائمة ملفي المنسدلة: المشاركة، رمز QR، المسح، المحظورون، ومسح التأثيرات.
class MyProfileMenuButton extends StatelessWidget {
  final HarajState st;
  const MyProfileMenuButton({super.key, required this.st});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    PopupMenuItem<String> row(IconData icon, String title, String value, {Color? color}) => PopupMenuItem<String>(
          value: value,
          child: IconLine(icon, title, color: color, style: context.txStrong.copyWith(color: color)),
        );
    return Material(
      color: Colors.black.withValues(alpha: 0.35),
      shape: const CircleBorder(),
      child: PopupMenuButton<String>(
        tooltip: 'المزيد',
        position: PopupMenuPosition.under,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        iconSize: fine('profMenu'),
        padding: EdgeInsets.zero,
        style: const ButtonStyle(visualDensity: VisualDensity(horizontal: -3, vertical: -3)),
        icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
        onSelected: (v) => _runMyProfileAction(context, st, v),
        itemBuilder: (_) => [
          if (st.shows('profile.qr')) ...[
            row(Icons.ios_share_rounded, 'مشاركة ملفي', 'share'),
            row(Icons.qr_code_2_rounded, 'رمز QR الخاص بي', 'qr'),
            row(Icons.qr_code_scanner_rounded, 'مسح رمز QR', 'scan'),
            const PopupMenuDivider(),
          ],
          row(Icons.shield_rounded, 'الخصوصية', 'privacy'),
          row(Icons.block_rounded, 'المحظورون', 'blocked'),
          if (st.shows('profile.resetEffects')) row(Icons.auto_fix_off_rounded, 'مسح التأثيرات', 'reset', color: p.danger),
        ],
      ),
    );
  }
}

Future<void> _runMyProfileAction(BuildContext context, HarajState st, String action) async {
  switch (action) {
    case 'share':
      await shareProfile(context, st, userId: st.verifiedUserId ?? '', name: st.userName, pid: st.myPid?.id ?? '');
    case 'qr':
      showProfileQr(context, st, userId: st.verifiedUserId ?? '', name: st.userName, avatar: st.avatarSource, pid: st.myPid);
    case 'scan':
      openQrScanner(context, st);
    case 'privacy':
      Navigator.push(context, stateRoute(st, () => PrivacyPage(st)));
    case 'blocked':
      Navigator.push(context, stateRoute(st, () => BlockedUsersPage(st)));
    case 'reset':
      final ok = await confirmAction(
        context,
        title: 'مسح كل التأثيرات؟',
        body: 'سيُلغى تفعيل الإطار ولون الاسم والعلامة وتأثير الغلاف، ويعود ملفك للشكل الافتراضي. '
            'مشترياتك تبقى في «مشترياتي» ويمكنك إعادة تفعيلها، ورقم الـ ID لا يتغير.',
        ok: 'مسح',
        cancel: 'تراجع',
        danger: true,
      );
      if (!ok || !context.mounted) return;
      try {
        await st.resetCosmetics();
        if (context.mounted) showAppSnack(context, 'عاد ملفك للوضع الافتراضي');
      } catch (e) {
        if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
      }
  }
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
  final _busy = <String>{};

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
    final id = '${u['id']}';
    if (_busy.contains(id)) return;
    setState(() => _busy.add(id));
    try {
      await widget.st.api.delete('/api/users/${Uri.encodeComponent(id)}/block');
      if (!mounted) return;
      showAppSnack(context, 'أُلغي حظر ${u['name']}');
      widget.st.fetchListings();
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final users = _users;
    return Scaffold(
      appBar: AppBar(title: const Text('المحظورون')),
      body: users == null
          ? _error == null
              ? const StateView.loading()
              : StateView.error(_error!, () {
                  setState(() => _error = null);
                  _load();
                })
          : AppRefresh(
              onRefresh: _load,
              child: users.isEmpty
                  ? const StateView.empty(Icons.block_rounded, 'لا يوجد مستخدمون محظورون', scrollable: true)
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        MenuCard([
                          for (final u in users)
                            ListTile(
                              leading: AppAvatar(source: '${u['avatarUrl'] ?? ''}', name: '${u['name'] ?? ''}'),
                              title: RawText('${u['name'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis),
                              subtitle: Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: OutlinedButton(
                                      onPressed: _busy.contains('${u['id']}') ? null : () => _unblock(u),
                                      child: const Text('إلغاء الحظر')),
                                ),
                              ),
                            ),
                        ]),
                      ],
                    ),
            ),
    );
  }
}

class ProfilePage extends StatelessWidget {
  final HarajState st;
  const ProfilePage(this.st, {super.key});

  static const _appMenu = {'theme', 'music', 'support', 'logout'};

  /// يجمع القوائم في بطاقاتها («موقعي»، «الحساب والأمان»، «التطبيق»): البطاقات بترتيب أول عنصر
  /// فيها، والعناصر داخل البطاقة بترتيب الإدارة.
  List<Widget> _menuCards(Map<String, Widget? Function()> menu) {
    final groups = <String, List<Widget>>{};
    for (final id in st.layoutIds('profile.menu')) {
      final w = menu[id]?.call();
      if (w == null) continue;
      final title = id == 'location' ? 'موقعي' : (_appMenu.contains(id) ? 'التطبيق' : 'الحساب والأمان');
      (groups[title] ??= []).add(w);
    }
    return [
      for (final g in groups.entries) ...[
        SectionTitle(g.key),
        if (g.key == 'موقعي') ...g.value else MenuCard(g.value),
      ],
    ];
  }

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
    void onBadge(BadgeInfo b) => showBadgeDetails(context, b, onToggleHidden: (hidden) async {
          try {
            await st.setBadgeHidden(b.id, hidden);
          } catch (e) {
            if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
          }
        });
    void open(Widget Function() page) => Navigator.push(context, stateRoute(st, page));
    // صفحات الحساب: الزائر تظهر له نافذة الدخول أولاً.
    Future<void> mine(Widget Function() page) async {
      if (st.isGuest && !await ensureSignedIn(context, st)) return;
      if (context.mounted) open(page);
    }
    Widget tile(String key, IconData icon, String title, String image, VoidCallback onTap,
            {int? count, bool gold = false, IconData? mark}) =>
        _ProfileTile(
            st: st, tileKey: key, icon: icon, title: title, image: image, onTap: onTap, count: count, gold: gold, mark: mark);
    final signedIn = st.liveMode && !st.isGuest;
    // كل مربع يفتح وجهة واحدة لا تتكرر في باقي الصفحة؛ الترتيب والإظهار من الإدارة (profile.tiles).
    final tiles = <String, Widget? Function()>{
      'listings': () => tile('listings', Icons.storefront_rounded, 'إعلاناتي', AppImages.sofa, () => mine(() => MyListingsPage(st)),
          count: st.myListings.length),
      'purchases': () => tile('purchases', Icons.shopping_bag_rounded, 'طلبات الشراء', AppImages.landCruiser,
          () => mine(() => PurchaseRequestsPage(st, tab: 'all')),
          count: openPurchases),
      'shipping': () => tile('shipping', Icons.local_taxi_rounded, 'طلبات السيارة', AppImages.landCruiserRoad,
          () => mine(() => PurchaseRequestsPage(st, tab: 'shipping')),
          count: openShipping),
      'cosmetics': () => !(signedIn && st.enableCosmeticStore)
          ? null
          : tile('cosmetics', Icons.auto_awesome_rounded, 'متجر الزينة', AppImages.homeBanner, () => open(() => CosmeticStorePage(st)),
              gold: true),
      // حساب الأعمال: «ترقية الحساب» قبل الموافقة، ثم اسم الحساب (رحلاتي، متجري، معرضي...).
      'business': () => !signedIn
          ? null
          : tile(
              'business',
              switch (st.partnerStatus == 'approved' ? st.partnerType : '') {
                'driver' => Icons.local_taxi_rounded,
                'merchant' => Icons.store_rounded,
                'car_showroom' => Icons.directions_car_rounded,
                'furniture_showroom' => Icons.chair_rounded,
                'real_estate' => Icons.apartment_rounded,
                'hotel' => Icons.hotel_rounded,
                'restaurant' => Icons.restaurant_rounded,
                'apartment_owner' => Icons.meeting_room_rounded,
                _ => Icons.business_center_rounded,
              },
              st.businessTileTitle,
              AppImages.landCruiserRoad,
              () async {
                await Navigator.push(context, stateRoute(st, () => BusinessModePage(st)));
                await st.refreshAccountStatus();
              },
              gold: st.partnerStatus == 'approved',
              mark: switch (st.partnerStatus) {
                'approved' => Icons.star_rounded,
                'pending' => Icons.hourglass_top_rounded,
                _ => Icons.add_rounded,
              },
            ),
      'moderation': () => !st.isModerator
          ? null
          : tile('moderation', Icons.shield_rounded, 'لوحة الإشراف', AppImages.homeBanner, () => open(() => ModeratorHubPage(st)),
              gold: true),
    };
    // قوائم «حسابي» بمعرّفاتها؛ الترتيب والإظهار من الإدارة (profile.menu).
    final menu = <String, Widget? Function()>{
      'location': () => _MyLocationCard(st: st, onUpdate: () => _updateLocation(context)),
      'info': () => !(signedIn && (st.may('editBio') || st.may('changeName')))
          ? null
          : MenuRow(Icons.badge_outlined, 'بيانات الملف الشخصي', () => editProfileInfo(context, st),
              subtitle: 'الاسم والنبذة والعمل والعنوان والروابط • اكتمال ${profileCompletion(st)}%'),
      'cvs': () => !(signedIn && st.enableJobs && st.shows('jobs.cvs'))
          ? null
          : MenuRow(Icons.description_rounded, 'سيري الذاتية (CV)', () => open(() => CvLibraryPage(st)),
              subtitle: st.myPublicCvId.isNotEmpty ? 'سيرة ظاهرة لأصحاب العمل' : 'احفظ أكثر من سيرة وقدّم بها بضغطة'),
      'kyc': () => !signedIn
          ? null
          : MenuRow(Icons.verified_user_outlined, 'توثيق الهوية', () => open(() => KycPage(st)),
              color: st.kycStatus == KycStatus.verified ? p.success : null,
              subtitle: switch (st.kycStatus) {
                KycStatus.unverified => 'غير موثق',
                KycStatus.pendingReview => 'قيد المراجعة',
                KycStatus.verified => 'موثق ✓',
                KycStatus.rejected => 'مرفوض — أعد الإرسال',
              }),
      'finance': () => !signedIn || !st.screenOn('finance')
          ? null
          : MenuRow(Icons.receipt_long_rounded, 'التقارير المالية والفواتير', () => open(() => FinancePage(st)), subtitle: 'بيعك وشراؤك وديونك، وفواتير PDF للمشاركة'),
      'debts': () => !signedIn || !st.screenOn('debts')
          ? null
          : MenuRow(Icons.menu_book_rounded, 'الديون', () => open(() => DebtsPage(st)), subtitle: 'ما لك على غيرك وما عليك، بتأكيد الطرفين'),
      'phone': () => !(signedIn && st.may('changePhone'))
          ? null
          : MenuRow(Icons.phone_iphone_rounded, 'رقم الجوال ${st.country.flag}', () => open(() => ChangePhonePage(st)),
              subtitle: st.userPhone, ltrSubtitle: true),
      'phoneVisibility': () => !signedIn
          ? null
          : MenuRow(Icons.phone_locked_rounded, 'من يرى رقم جوالي', () => choosePhoneVisibility(context, st),
              subtitle: phoneVisibilityLabel(st.phoneVisibility)),
      'password': () => !(signedIn && st.passwordLogin && st.phoneVerified)
          ? null
          : MenuRow(Icons.password_rounded, st.hasPassword ? 'تغيير كلمة المرور' : 'تعيين كلمة مرور للدخول',
              () => open(() => SetPasswordPage(st, change: st.hasPassword)),
              subtitle: 'ادخل برقمك وكلمة المرور بدون رسائل SMS'),
      'liveTracking': () => !(signedIn && st.enableLiveTracking)
          ? null
          : SwitchListTile(
              secondary: SettingIcon(Icons.my_location_rounded, color: st.liveTracking ? p.success : null),
              title: const Text('مشاركة موقعي المباشر'),
              subtitle: Text(st.liveTracking
                  ? '${uiText('مفعّلة')}${st.liveTrackingLastSent == null ? '' : ' • آخر تحديث ${TimeOfDay.fromDateTime(st.liveTrackingLastSent!).format(context)}'}'
                  : 'لتتبع الشحنات والدعم، وتستمر حتى بعد إغلاق التطبيق'),
              value: st.liveTracking,
              onChanged: (on) => toggleLiveTracking(context, st, on),
            ),
      'theme': () => !st.allowUserThemeChange
          ? null
          : MenuRow(Icons.palette_outlined, 'المظهر والثيمات', () => open(() => ThemeSettingsPage(st)), subtitle: _themeSummary()),
      'music': () => !(AmbienceMusic.instance.available && AmbienceMusic.instance.userCanMute)
          ? null
          : ValueListenableBuilder<bool>(
              valueListenable: AmbienceMusic.instance.muted,
              builder: (context, muted, _) => SwitchListTile(
                secondary: const SettingIcon(Icons.music_note_rounded),
                title: const Text('موسيقى الخلفية'),
                value: !muted,
                onChanged: (on) => AmbienceMusic.instance.setMuted(!on),
              ),
            ),
      'support': () => !st.shows('profile.support')
          ? null
          : MenuRow(Icons.support_agent_rounded, 'الدعم الفني والمساعدة', () => open(() => SupportHubPage(st)),
              subtitle: 'محادثة مباشرة، تذاكر برقم للمتابعة، اتصال وواتساب، والشروط'),
      // الزائر لا حساب له ليخرج منه: بطاقة «سجّل بالجوال» أعلاه تنقله للدخول.
      'logout': () => st.isGuest
          ? null
          : MenuRow(Icons.logout_rounded, 'تسجيل الخروج', () async {
              if (await confirmAction(context,
                  title: 'تسجيل الخروج', body: 'هل تريد تسجيل الخروج من حسابك؟', ok: 'خروج', cancel: 'إلغاء', danger: true)) {
                st.logout();
              }
            }, danger: true),
    };
    // تعديل البيانات والإعلانات والمشتريات لها زر واحد: في القائمة أو المربعات، وفي الترويسة إن أخفتها الإدارة منهما.
    final editInMenu = signedIn && st.layoutIds('profile.menu').contains('info');
    final shownTiles = st.layoutIds('profile.tiles');
    final columns = math.max(
        1,
        math.min(st.profileTileColumns,
            (MediaQuery.sizeOf(context).width - 24) ~/ (80 * MediaQuery.textScalerOf(context).scale(1)).clamp(80, 110)));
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
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(fine('profCoverRound'))),
              gradient: LinearGradient(colors: [p.gold.withValues(alpha: 0.2), p.gold, p.gold.withValues(alpha: 0.2)]),
              boxShadow: [
                BoxShadow(color: p.primaryDark.withValues(alpha: 0.18), blurRadius: 22, offset: const Offset(0, 8)),
              ],
            ),
            child: Container(
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(fine('profCoverRound'))),
            ),
            child: SurfaceClip(
              surfaceKey: 'profileHeader',
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(fine('profCoverRound'))),
              child: EditableRegion(
              st: st,
              spec: EditSpecs.profileHeader,
              child: ProfileHero(
              staffTitle: st.myStaffTitle,
              flag: st.isGuest ? '' : st.country.flag,
              // محفظة مصغّرة بعملة صغيرة في أقصى يسار سطر الاسم.
              nameTrailing: st.isGuest || !st.shows('profile.coins')
                  ? null
                  : WalletChip(
                      st: st,
                      onTap: () => openCoinStore(context, st),
                    ),
              nameSize: fine('profName'),
              gender: st.isGuest ? '' : st.myGender,
              // رقم المعرّف المرتبط بالجوال، والضغط يفتح متجر الأرقام المميزة.
              idChip: st.isGuest || st.myPid == null || !st.shows('profile.id')
                  ? null
                  : IdChip(
                      pid: st.myPid!,
                      size: fine('profId'),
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
              onSold: st.isGuest || shownTiles.contains('listings') ? null : () => Navigator.push(context, stateRoute(st, () => MyListingsPage(st))),
              onBought: st.isGuest || shownTiles.contains('purchases') ? null : () => Navigator.push(context, stateRoute(st, () => PurchaseRequestsPage(st))),
              name: st.isGuest ? uiText('زائر')! : st.userName,
              avatar: st.avatarSource,
              cover: st.coverSource,
              bio: st.bio,
              verified: st.kycStatus == KycStatus.verified,
              followers: st.followersCount,
              following: st.followingCount,
              listings: st.myListings.length,
              sold: st.myListings.where((l) => l.status == 'sold').length,
              onEditAvatar: st.isGuest || !st.may('changePhoto') ? null : () => changeProfileImage(context, st, cover: false),
              onEditCover: st.isGuest || !st.may('changePhoto') ? null : () => changeProfileImage(context, st, cover: true),
              onEditProfile: st.isGuest || editInMenu || !st.may('editBio') ? null : () => editProfileInfo(context, st),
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
                  start: 8,
                  child: MyProfileMenuButton(st: st),
                ),
            ],
          ),
          Expanded(
            child: CustomScrollView(
              slivers: [
          if (!st.isGuest)
            SliverToBoxAdapter(
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: StoreWorkCard(st)),
            ),
          if (st.myBadges.isNotEmpty)
            SliverToBoxAdapter(
              child: BadgesShowcase(badges: st.myBadges, onTap: onBadge, showHidden: true),
            ),
          // نبذة: العمل والتعليم والعنوان واللغات وروابط التواصل والسيرة.
          if (!st.isGuest)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                child: ProfileAboutCard(
                  st: st,
                  details: st.myDetails,
                  cvId: st.myPublicCvId,
                  mine: true,
                  onEdit: editInMenu || !st.may('editBio') ? null : () => editProfileInfo(context, st),
                ),
              ),
            ),
          if (st.testInfo != null) SliverToBoxAdapter(child: TestAccountsCard(st)),
          if (st.pendingName != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: InfoNote(Icons.hourglass_top_rounded, 'طلب تغيير الاسم إلى «${st.pendingName}» بانتظار موافقة الإدارة',
                    color: p.gold),
              ),
            ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(12, 12, 12, 24 + MediaQuery.paddingOf(context).bottom),
            sliver: SliverList.list(
              children: [
                EditableRegion(
                  st: st,
                  spec: EditSpecs.profileTiles,
                  // العدد في الصف ونسبة المربع من الإدارة، ويقل العدد تلقائياً إن ضاقت الشاشة عن النص.
                  child: EvenGrid(
                    columns: columns,
                    gap: fine('tileGap'),
                    children: [
                      for (final id in fineOn('hideKeep') ? st.control.allIds('profile.tiles') : shownTiles)
                        if (tiles[id]?.call() case final tile?) shownTiles.contains(id) ? tile : const SizedBox.shrink(),
                      for (final t in st.control.tiles)
                        if (t.place == 'profile' && st.linkOn(t.target, t.value))
                          _ProfileTile(
                              st: st, tileKey: t.id, icon: customTileIcon(t), title: t.label, image: t.imageUrl, photo: t.imageUrl.isNotEmpty, onTap: () => openContentLink(context, st, t.target, t.value)),
                    ],
                  ),
                ),
                for (final b in boardsIn(st, 'profile')) AdBoardView(key: ValueKey(b.id), st: st, board: b),
                const SizedBox(height: 12),
                if (st.isGuest)
                  MenuCard([
                    MenuRow(Icons.sms_outlined, 'سجّل بالجوال ووثّق رقمك', () => st.openLogin(register: true),
                        subtitle: 'برسالة SMS — يزيد ثقة المشترين بإعلاناتك'),
                  ]),
                ..._menuCards(menu),
              ],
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

/// مربع في «حسابي»: لون الثيم (الافتراضي)، أو صورة حقيقية، أو صورة ترفعها الإدارة.
/// الارتفاع حد أدنى من نسبة الإدارة، ويزيد مع النص بدل قصه.
class _ProfileTile extends StatelessWidget {
  final HarajState st;
  final String tileKey;
  final String image;
  final String title;
  final IconData icon;
  final int? count;
  final IconData? mark;
  final bool gold;

  /// صورة اختارتها الإدارة لمربع أضافته، فتظهر مهما كان نمط المربعات.
  final bool photo;
  final VoidCallback onTap;
  const _ProfileTile({
    required this.st,
    required this.tileKey,
    required this.image,
    required this.title,
    required this.icon,
    required this.onTap,
    this.count,
    this.mark,
    this.gold = false,
    this.photo = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final custom = st.profileTileImages[tileKey] ?? '';
    final usePhoto = photo || custom.isNotEmpty || (image.isNotEmpty && st.profileTileStyle == 'photo');
    final width = (MediaQuery.sizeOf(context).width - 24) / st.profileTileColumns;
    final minHeight = (width / (st.profileTileAspect * 2 / st.profileTileColumns)).clamp(88.0, 220.0);
    final ink = fineColor('tileInk') ?? Colors.white;
    final accent = fineColor('tileIconColor') ?? (gold ? p.goldLight : Colors.white);
    final own = fineColor('tileColor');
    final radius = fine('tileRadius');
    final drawn = AppIcon.has(icon);
    return MotionBox(
      radius: radius,
      child: Material(
        color: own ?? p.primary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: gold ? BorderSide(color: p.gold, width: 1.5) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        elevation: 2,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              if (usePhoto)
                Positioned.fill(child: NetworkPhoto(url: custom.isNotEmpty ? custom : image, width: double.infinity)),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: usePhoto
                          ? [p.primaryDark.withValues(alpha: 0.45), p.primaryDark.withValues(alpha: 0.85)]
                          : own != null ? [own, own] : [p.primary, p.primaryDark],
                    ),
                  ),
                ),
              ),
              Container(
                constraints: BoxConstraints(minHeight: minHeight),
                padding: EdgeInsets.all(fine('tilePad')),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: EdgeInsets.all(fine('tileIconPad') * (drawn ? 0.625 : 1)),
                          decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: drawn ? 0.92 : 0.18), borderRadius: BorderRadius.circular(12)),
                          child: AppIcon(icon, color: accent, size: fine('tileIcon') * (drawn ? 1.3 : 1)),
                        ),
                        if (count != null)
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('$count', style: context.txTitle.fine('tileCount', ink)),
                            ),
                          )
                        else if (mark != null)
                          Icon(mark, color: accent, size: 20),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(title, style: context.txTiny.copyWith(fontSize: context.txSub.fontSize).fine('tileTitle', ink)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// خانة الموقع: خريطة مصغّرة لموقعي، العنوان والدقة ووقت التحديد،
/// وأزرار التحديث واختيار العنوان والإعلانات القريبة.
class _MyLocationCard extends StatelessWidget {
  final HarajState st;
  final VoidCallback onUpdate;
  const _MyLocationCard({required this.st, required this.onUpdate});

  Future<void> _pickAddress(BuildContext context) async {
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
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final loc = st.userLocation;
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
                    AppTileLayer(st: st),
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
          ListTile(
            leading: SettingIcon(loc == null ? Icons.location_searching_rounded : Icons.place_rounded, color: loc == null ? p.gold : null),
            title: loc == null ? const Text('لم تحدد موقعك بعد') : RawText(loc.fullLabel),
            subtitle: Text(loc == null
                ? 'مطلوب عند نشر إعلان أو طلب شراء أو شحن'
                : '${st.country.flag} ${loc.coordinatesText}'
                    '${loc.accuracyMeters != null ? ' • دقة ${loc.accuracyMeters!.round()} م' : ''}'
                    ' • ${formatAgo(loc.capturedAt)}'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Wrap(
              alignment: WrapAlignment.spaceAround,
              children: [
                TextButton.icon(
                  onPressed: onUpdate,
                  icon: const Icon(Icons.my_location_rounded),
                  label: Text(loc == null ? 'تحديد موقعي' : 'تحديث موقعي'),
                ),
                TextButton.icon(
                  onPressed: () => _pickAddress(context),
                  icon: const Icon(Icons.list_alt_rounded),
                  label: const Text('اختيار العنوان'),
                ),
                TextButton.icon(
                  onPressed: () => Navigator.push(context, stateRoute(st, () => ListingsMapPage(st, near: true))),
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
