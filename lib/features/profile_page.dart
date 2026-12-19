import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import '../theme/theme_settings_page.dart';
import 'kyc_page.dart';
import 'location_gate.dart';
import 'requests_pages.dart';

/// صورة المستخدم: من الملف المحفوظ، أو الحرف الأول من الاسم.
class UserAvatar extends StatelessWidget {
  final String? path;
  final String name;
  final double radius;

  const UserAvatar({
    super.key,
    required this.path,
    required this.name,
    this.radius = 26,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    ImageProvider? image;
    final current = path;
    if (current != null && current.isNotEmpty) {
      final f = File(current);
      if (f.existsSync()) image = FileImage(f);
    }
    final trimmed = name.trim();
    final initial =
        trimmed.isEmpty ? '؟' : String.fromCharCode(trimmed.runes.first);
    return CircleAvatar(
      radius: radius,
      backgroundColor: p.primary.withValues(alpha: 0.14),
      foregroundImage: image,
      onForegroundImageError: image == null ? null : (_, __) {},
      child: Text(
        initial,
        style: TextStyle(
          color: p.primary,
          fontSize: radius * 0.8,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// اختيار صورة الملف الشخصي من المعرض أو الكاميرا، ونسخها لمجلد التطبيق.
Future<void> pickProfilePhoto(BuildContext context, HarajState st) async {
  final source = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('اختيار من المعرض'),
            onTap: () => Navigator.pop(ctx, 'gallery'),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('التقاط بالكاميرا'),
            onTap: () => Navigator.pop(ctx, 'camera'),
          ),
          if (st.avatarPath != null)
            ListTile(
              leading: Icon(Icons.delete_outline_rounded,
                  color: ctx.palette.danger),
              title: Text('إزالة الصورة',
                  style: TextStyle(color: ctx.palette.danger)),
              onTap: () => Navigator.pop(ctx, 'remove'),
            ),
        ],
      ),
    ),
  );
  if (source == null) return;
  if (source == 'remove') {
    st.setAvatarPath(null);
    return;
  }
  try {
    final picked = await ImagePicker().pickImage(
      source: source == 'camera' ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 85,
      preferredCameraDevice: CameraDevice.front,
    );
    if (picked == null) return;
    final dir = await getApplicationDocumentsDirectory();
    final ext = picked.path.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
    final target =
        '${dir.path}/avatar_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await File(picked.path).copy(target);
    final old = st.avatarPath;
    st.setAvatarPath(target);
    if (old != null && old != target) {
      try {
        await File(old).delete();
      } catch (_) {}
    }
    if (context.mounted) showAppSnack(context, 'تم تحديث صورتك الشخصية');
  } catch (_) {
    if (context.mounted) {
      showAppSnack(
        context,
        'تعذر الوصول إلى الصور أو الكاميرا. تحقق من أذونات التطبيق.',
        error: true,
      );
    }
  }
}

Future<void> _editName(BuildContext context, HarajState st) async {
  final ctrl = TextEditingController(text: st.userName);
  final name = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('تعديل الاسم'),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'الاسم الكامل'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text),
          child: const Text('حفظ'),
        ),
      ],
    ),
  );
  ctrl.dispose();
  if (name == null || !context.mounted) return;
  try {
    st.setUserName(name);
    showAppSnack(context, 'تم حفظ الاسم');
  } on AppValidationException catch (e) {
    showAppSnack(context, e.message, error: true);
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
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _ProfileHeader(st: st)),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: SliverList.list(
              children: [
                Transform.translate(
                  offset: const Offset(0, -26),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          _Stat(
                            value: '${st.myListings.length}',
                            label: 'إعلاناتي',
                            icon: Icons.storefront_rounded,
                            onTap: () => Navigator.push(context,
                                stateRoute(st, () => MyListingsPage(st))),
                          ),
                          _Stat(
                            value: '${st.purchaseRequests.length}',
                            label: 'طلبات الشراء',
                            icon: Icons.shopping_bag_outlined,
                            onTap: () => Navigator.push(
                                context,
                                stateRoute(
                                    st, () => PurchaseRequestsPage(st))),
                          ),
                          _Stat(
                            value: '${st.shippingRequests.length}',
                            label: 'طلبات الشحن',
                            icon: Icons.local_shipping_outlined,
                            onTap: () => Navigator.push(
                                context,
                                stateRoute(
                                    st, () => ShippingRequestsPage(st))),
                          ),
                          _Stat(
                            value: '${st.goldCoins}',
                            label: 'العملات',
                            icon: Icons.monetization_on_rounded,
                            color: p.gold,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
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
                const _SectionTitle('موقعي المحفوظ'),
                if (location != null)
                  LocationSummaryCard(point: location)
                else
                  Card(
                    child: ListTile(
                      leading: Icon(Icons.location_searching_rounded,
                          color: p.muted),
                      title: const Text('لم تحدد موقعك بعد'),
                      subtitle: const Text(
                          'الموقع مطلوب عند نشر إعلان أو طلب شراء أو شحن'),
                    ),
                  ),
                const SizedBox(height: 6),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    onPressed: () => _updateLocation(context),
                    icon: const Icon(Icons.my_location_rounded),
                    label: Text(location == null ? 'تحديد موقعي' : 'تحديث موقعي'),
                  ),
                ),
                const _SectionTitle('طلباتي'),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.shopping_bag_outlined),
                        title: const Text('طلبات الشراء'),
                        subtitle: Text(openPurchases == 0
                            ? 'لا توجد طلبات مفتوحة'
                            : '$openPurchases طلب بانتظار الرد'),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => Navigator.push(context,
                            stateRoute(st, () => PurchaseRequestsPage(st))),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.local_shipping_outlined),
                        title: const Text('طلبات عربية الشحن'),
                        subtitle: Text(openShipping == 0
                            ? 'لا توجد طلبات شحن نشطة'
                            : '$openShipping طلب شحن نشط'),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => Navigator.push(context,
                            stateRoute(st, () => ShippingRequestsPage(st))),
                      ),
                      if (st.enableShipping) ...[
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.add_road_rounded),
                        title: const Text('طلب عربية شحن جديد'),
                        subtitle: const Text('ونيت، دينا، لوري أو سطحة'),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => Navigator.push(context,
                            stateRoute(st, () => ShippingRequestPage(st))),
                      ),
                      ],
                    ],
                  ),
                ),
                const _SectionTitle('الإعدادات'),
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
                      ListTile(
                        leading: const Icon(Icons.verified_user_outlined),
                        title: const Text('توثيق الهوية (KYC)'),
                        subtitle: Text(switch (st.kycStatus) {
                          KycStatus.unverified => 'غير موثق',
                          KycStatus.pendingReview => 'قيد المراجعة',
                          KycStatus.verified => 'موثق',
                          KycStatus.rejected => 'مرفوض — أعد الإرسال',
                        }),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => Navigator.push(
                            context, stateRoute(st, () => KycPage(st))),
                      ),
                      const Divider(height: 1),
                      _AboutTile(st: st),
                      const Divider(height: 1),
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
                const _SectionTitle('شحن العملات الذهبية'),
                PayPalTopUpSection(st),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// الدعم والشروط وحالة الخدمة. لا يعرض أي بيانات للسيرفر.
class _AboutTile extends StatelessWidget {
  final HarajState st;
  const _AboutTile({required this.st});

  Future<void> _open(BuildContext context, Uri uri) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر فتح الرابط على هذا الجهاز')));
    }
  }

  void _showSupport(BuildContext context) {
    final phone = st.supportPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    final wa = st.supportWhatsapp.replaceAll(RegExp(r'[^0-9]'), '');
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('الدعم والمساعدة',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            if (phone.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.call_rounded),
                title: const Text('اتصال بالدعم'),
                subtitle: Text(st.supportPhone, textDirection: TextDirection.ltr),
                onTap: () => _open(context, Uri(scheme: 'tel', path: phone)),
              ),
            if (wa.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.chat_rounded),
                title: const Text('واتساب الدعم'),
                subtitle: Text(st.supportWhatsapp, textDirection: TextDirection.ltr),
                onTap: () => _open(context, Uri.parse('https://wa.me/$wa')),
              ),
            if (st.termsUrl.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: const Text('الشروط والأحكام'),
                onTap: () => _open(context, Uri.parse(st.termsUrl)),
              ),
            if (phone.isEmpty && wa.isEmpty && st.termsUrl.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('لم تُضف الإدارة وسائل تواصل بعد.'),
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  /// للمطورين فقط: ربط السيرفر في نسخة بُنيت بدون رابط مثبّت (ضغطة مطوّلة).
  Future<void> _linkServer(BuildContext context) async {
    if (HarajState.hasBuiltInBackend) return;
    final ctrl = TextEditingController(text: st.paypalBackendUrl);
    final url = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ربط السيرفر'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.url,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(hintText: 'https://...'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text),
              child: const Text('حفظ')),
        ],
      ),
    );
    ctrl.dispose();
    if (url == null || !context.mounted) return;
    final error = st.setPaypalBackendUrl(url);
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    await st.refreshBackend();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (Color color, String status) = switch (st.backendStatus) {
      BackendStatus.online || BackendStatus.degraded => (p.success, 'الخدمة متصلة'),
      BackendStatus.checking => (p.gold, 'جاري الاتصال...'),
      BackendStatus.offline => (p.danger, 'الخدمة غير متاحة حالياً'),
      BackendStatus.notConfigured => (p.muted, 'وضع تجريبي بدون اتصال'),
    };
    return ListTile(
      leading: const Icon(Icons.support_agent_rounded),
      title: const Text('الدعم وعن التطبيق'),
      subtitle: Row(
        children: [
          Icon(Icons.circle, size: 9, color: color),
          const SizedBox(width: 6),
          Text(status),
        ],
      ),
      trailing: const Icon(Icons.chevron_left_rounded),
      onTap: () => _showSupport(context),
      onLongPress: () => _linkServer(context),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  final HarajState st;
  const _ProfileHeader({required this.st});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final record = st.isGuest ? null : st.usersDb[st.currentUserId];
    final since = record?.createdAt;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [p.primaryDark, p.primary, p.primaryLight],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius:
            const BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 44),
          child: Column(
            children: [
              const Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  'حسابي',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: UserAvatar(
                      path: st.avatarPath,
                      name: st.isGuest ? 'زائر' : st.userName,
                      radius: 46,
                    ),
                  ),
                  if (!st.isGuest)
                    PositionedDirectional(
                      end: -2,
                      bottom: -2,
                      child: Material(
                        color: p.gold,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => pickProfilePhoto(context, st),
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(Icons.photo_camera_rounded,
                                color: Colors.white, size: 18),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      st.isGuest ? 'زائر' : st.userName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (st.phoneVerified) ...[
                    const SizedBox(width: 6),
                    const Icon(Icons.verified_rounded,
                        color: Colors.white, size: 20),
                  ],
                  if (!st.isGuest)
                    IconButton(
                      tooltip: 'تعديل الاسم',
                      icon: const Icon(Icons.edit_outlined,
                          color: Colors.white70, size: 18),
                      onPressed: () => _editName(context, st),
                    ),
                ],
              ),
              if (!st.isGuest)
                Text(
                  st.userPhone,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(color: Colors.white70),
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  _HeaderChip(
                    icon: st.phoneVerified
                        ? Icons.verified_user_rounded
                        : Icons.error_outline_rounded,
                    label: st.phoneVerified ? 'رقم موثّق' : 'رقم غير موثّق',
                  ),
                  if (st.kycStatus == KycStatus.verified)
                    const _HeaderChip(
                        icon: Icons.badge_outlined, label: 'هوية موثّقة'),
                  if (since != null)
                    _HeaderChip(
                      icon: Icons.calendar_month_outlined,
                      label: 'عضو منذ ${since.year}/${since.month}',
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _HeaderChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 14),
          const SizedBox(width: 4),
          Text(label,
              style: const TextStyle(color: Colors.white, fontSize: 12)),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  final IconData icon;
  final Color? color;
  final VoidCallback? onTap;

  const _Stat({
    required this.value,
    required this.label,
    required this.icon,
    this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              Icon(icon, color: color ?? p.primary, size: 20),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: p.ink,
                ),
              ),
              Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.muted, fontSize: 11)),
            ],
          ),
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
