import 'dart:async';

import '../core/ui_text.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../main.dart';
import 'ids_store.dart' show IdChip;
import 'shared/uib_widgets.dart';
import 'ui_kit.dart';
import 'user_profile_page.dart';

String _base(HarajState st) => publicBase(st.api.baseUrl);

/// رابط الملف الشخصي العام (يفتح صفحة ويب بها زر تحميل التطبيق، ويقرؤه ماسح التطبيق).
String profileLink(HarajState st, String userId) => '${_base(st)}/u/${Uri.encodeComponent(userId)}';
String listingLink(HarajState st, String listingId) => '${_base(st)}/l/${Uri.encodeComponent(listingId)}';

Future<void> _share(BuildContext context, String text, String subject) async {
  final box = context.findRenderObject() as RenderBox?;
  try {
    await SharePlus.instance.share(ShareParams(
      text: text,
      subject: subject,
      sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
    ));
  } catch (_) {
    // بدون واجهة مشاركة: ننسخ الرابط.
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) showAppSnack(context, 'تم نسخ الرابط للمشاركة');
  }
}

/// يملأ قالب المشاركة الذي كتبته الإدارة. السطر الذي كل كلماته المتغيرة بلا قيمة يُحذف،
/// والرابط يُضاف في الآخر إن نسيته الإدارة.
String fillShareTemplate(String template, Map<String, String> values, String link) {
  final all = {...values, 'الرابط': link};
  final out = <String>[];
  for (final line in template.replaceAll('\r', '').split('\n')) {
    final vars = [for (final m in RegExp(r'\{([^{}]+)\}').allMatches(line)) m.group(1)!.trim()].where(all.containsKey);
    if (vars.isNotEmpty && vars.every((v) => all[v]!.trim().isEmpty)) continue;
    out.add(line.replaceAllMapped(RegExp(r'\{([^{}]+)\}'), (m) => all[m.group(1)!.trim()] ?? m.group(0)!));
  }
  final text = out.join('\n').trim();
  return text.contains(link) ? text : '$text\n$link'.trim();
}

const _listingText = '✨ {العنوان}\n💰 السعر: {السعر}\n📍 {الموقع}\n\nشاهد الصور والتفاصيل وراسل البائع مباشرة في {التطبيق} 👇\n{الرابط}';
const _profileText = '🌟 {الاسم} على {التطبيق}\n🆔 {المعرف}\n\nتابع إعلاناته وراسله مباشرة 👇\n{الرابط}';

/// مشاركة إعلان في واتساب وسناب وتويتر وغيرها.
Future<void> shareListing(BuildContext context, HarajState st, ListingItem it) => _share(
      context,
      fillShareTemplate(
        setting('share.listingText', _listingText),
        {
          'العنوان': it.title,
          'السعر': it.displayPrice > 0 ? it.priceLabel(it.displayPrice) : '',
          'الموقع': it.locationLabel,
          'البائع': it.seller,
          'التطبيق': st.displayAppName,
        },
        listingLink(st, it.id),
      ),
      it.title,
    );

/// مشاركة ملف شخصي.
Future<void> shareProfile(BuildContext context, HarajState st,
        {required String userId, required String name, String pid = ''}) =>
    _share(
      context,
      fillShareTemplate(
        setting('share.profileText', _profileText),
        {'الاسم': name, 'المعرف': pid, 'التطبيق': st.displayAppName},
        profileLink(st, userId),
      ),
      name,
    );

/// بطاقة رمز QR مميزة للملف الشخصي: من يمسحها يفتح الملف مباشرة.
Future<void> showProfileQr(
  BuildContext context,
  HarajState st, {
  required String userId,
  required String name,
  String avatar = '',
  PublicIdInfo? pid,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    showDragHandle: false, // المقبض مرسوم داخل البطاقة
    builder: (ctx) => ProfileQrSheet(st: st, userId: userId, name: name, avatar: avatar, pid: pid),
  );
}

class ProfileQrSheet extends StatelessWidget {
  final HarajState st;
  final String userId;
  final String name;
  final String avatar;
  final PublicIdInfo? pid;
  const ProfileQrSheet(
      {super.key, required this.st, required this.userId, required this.name, this.avatar = '', this.pid});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final link = profileLink(st, userId);
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [p.primaryDark, p.primary, Color.lerp(p.primary, p.gold, 0.35)!],
          ),
          boxShadow: [BoxShadow(color: p.primary.withValues(alpha: 0.45), blurRadius: 30, offset: const Offset(0, 10))],
        ),
        // قابلة للتمرير على الشاشات القصيرة والخط الكبير.
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(color: Colors.white38, borderRadius: BorderRadius.circular(3))),
              const SizedBox(height: 16),
              AppAvatar(source: avatar, name: name, radius: 30, ring: true),
              const SizedBox(height: 8),
              RawText(name, textAlign: TextAlign.center, style: context.txTitle.copyWith(color: Colors.white)),
              if (pid != null) ...[
                const SizedBox(height: 4),
                // الورقة داكنة دائماً، فلون الرقم للخلفية الداكنة.
                Theme(data: ThemeData.dark(), child: IdChip(pid: pid!, size: 12)),
              ],
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: p.gold, width: 3),
                ),
                child: QrImageView(
                  data: link,
                  version: QrVersions.auto,
                  size: 210,
                  errorCorrectionLevel: QrErrorCorrectLevel.H,
                  eyeStyle: QrEyeStyle(eyeShape: QrEyeShape.circle, color: p.primaryDark),
                  dataModuleStyle: QrDataModuleStyle(dataModuleShape: QrDataModuleShape.circle, color: p.primaryDark),
                  embeddedImage: const AssetImage('assets/icon/app_icon.png'),
                  embeddedImageStyle: const QrEmbeddedImageStyle(size: Size(44, 44)),
                ),
              ),
              const SizedBox(height: 10),
              Text(st.tx('profile.qrHint', 'امسح الرمز لفتح الملف الشخصي'),
                  textAlign: TextAlign.center, style: context.txSub.copyWith(color: Colors.white)),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: p.primaryDark,
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: () => shareProfile(context, st, userId: userId, name: name, pid: pid?.id ?? ''),
                icon: const Icon(Icons.ios_share_rounded),
                label: const Text('مشاركة'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white70),
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: () {
                  final nav = Navigator.of(context);
                  nav.pop();
                  openQrScanner(nav.context, st);
                },
                icon: const Icon(Icons.qr_code_scanner_rounded),
                label: const Text('مسح رمز'),
              ),
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: link));
                  if (context.mounted) showAppSnack(context, 'تم نسخ رابط الملف الشخصي');
                },
                icon: const Icon(Icons.link_rounded, color: Colors.white, size: 20),
                label: const Text('نسخ الرابط', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> openQrScanner(BuildContext context, HarajState st) =>
    Navigator.push(context, stateRoute(st, () => QrScanPage(st)));

/// يفهم الرموز: رابط ملف شخصي /u/ أو إعلان /l/ أو رقم ID.
Future<bool> openScannedCode(BuildContext context, HarajState st, String raw) async {
  final text = raw.trim();
  final uri = Uri.tryParse(text);
  final segs = uri?.pathSegments ?? const <String>[];
  if (segs.length >= 2 && segs[segs.length - 2] == 'u') {
    final id = segs.last;
    await Navigator.pushReplacement(
        context, stateRoute(st, () => UserProfilePage(st, userId: id, name: '', avatar: '')));
    return true;
  }
  if (segs.length >= 2 && segs[segs.length - 2] == 'l') {
    final item = await st.fetchListing(segs.last);
    if (!context.mounted) return true;
    if (item == null) {
      showAppSnack(context, 'هذا الإعلان غير متاح', error: true);
      return false;
    }
    await Navigator.pushReplacement(context, stateRoute(st, () => ListingDetailPage(st, item)));
    return true;
  }
  final digits = normalizeDigits(text).replaceAll(RegExp(r'\D'), '');
  if (digits.isNotEmpty && digits.length <= 8 && digits == normalizeDigits(text)) {
    try {
      final d = await st.api.get('/api/ids/lookup/$digits');
      if (!context.mounted) return true;
      await Navigator.pushReplacement(
        context,
        stateRoute(
            st,
            () => UserProfilePage(st,
                userId: d['userId'].toString(),
                name: d['name']?.toString() ?? '',
                avatar: d['avatarUrl']?.toString() ?? '')),
      );
      return true;
    } catch (_) {}
  }
  if (context.mounted) showAppSnack(context, 'هذا الرمز ليس من ${st.displayAppName}', error: true);
  return false;
}

/// ماسح رموز QR: يفتح ملف صاحب الرمز أو الإعلان مباشرة.
class QrScanPage extends StatefulWidget {
  final HarajState st;
  const QrScanPage(this.st, {super.key});

  @override
  State<QrScanPage> createState() => _QrScanPageState();
}

class _QrScanPageState extends State<QrScanPage> {
  final _ctrl =
      MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates, formats: const [BarcodeFormat.qrCode]);
  bool _handling = false;
  bool _torch = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_handling) return;
    String? raw;
    for (final b in capture.barcodes) {
      if ((b.rawValue ?? '').isNotEmpty) {
        raw = b.rawValue;
        break;
      }
    }
    if (raw == null) return;
    _handling = true;
    unawaited(HapticFeedback.mediumImpact());
    final ok = await openScannedCode(context, widget.st, raw);
    if (!ok) {
      await Future<void>.delayed(const Duration(seconds: 2));
      _handling = false;
    }
  }

  Future<void> _byId() async {
    final ctrl = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('البحث برقم الـ ID'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: 'مثال: 1234567'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('بحث')),
        ],
      ),
    );
    ctrl.dispose();
    if (v == null || v.trim().isEmpty || !mounted) return;
    await openScannedCode(context, widget.st, v);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final w = MediaQuery.of(context).size.width * 0.7;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: const Text('مسح رمز QR'),
        actions: [
          IconButton(
            tooltip: 'الفلاش',
            onPressed: () {
              _ctrl.toggleTorch();
              setState(() => _torch = !_torch);
            },
            icon: Icon(_torch ? Icons.flash_on_rounded : Icons.flash_off_rounded),
          ),
        ],
      ),
      extendBodyBehindAppBar: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(controller: _ctrl, onDetect: _onDetect),
          // إطار التصويب.
          Center(
            child: Container(
              width: w,
              height: w,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: p.gold, width: 4),
                boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 0, spreadRadius: 2000)],
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: SafeArea(
              child: Column(
                children: [
                  Text('وجّه الكاميرا نحو رمز QR لملف شخصي أو إعلان',
                      textAlign: TextAlign.center, style: context.txStrong.copyWith(color: Colors.white)),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      if (!widget.st.isGuest)
                        FilledButton.tonalIcon(
                          onPressed: () => showProfileQr(context, widget.st,
                              userId: widget.st.verifiedUserId ?? '',
                              name: widget.st.userName,
                              avatar: widget.st.avatarSource,
                              pid: widget.st.myPid),
                          icon: const Icon(Icons.qr_code_2_rounded),
                          label: const Text('رمزي'),
                        ),
                      FilledButton.tonalIcon(
                        onPressed: _byId,
                        icon: const Icon(Icons.tag_rounded),
                        label: const Text('بحث بالرقم'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
