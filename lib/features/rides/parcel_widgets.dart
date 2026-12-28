import '../../core/fine_look.dart';
import '../../core/ui_text.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../main.dart';
import '../shared/uia_widgets.dart';
import '../ui_kit.dart' show imageMimeOf, pickImageBytes;

// ─────────────────────────── الخدمات ───────────────────────────

/// السيارات المناسبة لكل خدمة (السيرفر يرسل القائمة الفعلية ويتحقق منها).
const Map<String, List<String>> kServiceVehicles = {
  'ride': ['sedan', 'comfort', 'family'],
  'parcel': ['sedan', 'pickup', 'motorcycle'],
  'transport': ['pickup', 'dyna', 'lorry', 'carCarrier'],
  'flatbed': ['carCarrier'],
  'delivery': ['motorcycle', 'sedan', 'pickup'],
};

String serviceLabel(String id) => switch (id) {
      'parcel' => 'توصيل طرد',
      'transport' => 'نقل عفش وبضائع',
      'flatbed' => 'إيجار سطحة',
      'delivery' => 'توصيل طلب',
      _ => 'مشوار',
    };

IconData serviceIcon(String id) => switch (id) {
      'parcel' => Icons.inventory_2_rounded,
      'transport' => Icons.local_shipping_rounded,
      'flatbed' => Icons.car_repair_rounded,
      'delivery' => Icons.delivery_dining_rounded,
      _ => Icons.local_taxi_rounded,
    };

String serviceHint(String id) => switch (id) {
      'parcel' => 'استلام وتسليم بكود مع صور الطرد',
      'transport' => 'ونيت، دينا، لوري',
      'flatbed' => 'نقل السيارات والمعدات',
      'delivery' => 'من المطعم أو البائع إلى العميل',
      _ => 'سيارة توصلك لوجهتك',
    };

IconData vehicleIcon(String id) => switch (id) {
      'sedan' => Icons.directions_car_rounded,
      'comfort' => Icons.local_taxi_rounded,
      'family' => Icons.airport_shuttle_rounded,
      'pickup' => Icons.local_shipping_outlined,
      'lorry' => Icons.fire_truck_rounded,
      'carCarrier' => Icons.car_repair_rounded,
      'motorcycle' => Icons.two_wheeler_rounded,
      _ => Icons.local_shipping_rounded,
    };

/// اسم نقطة الاستلام أو التسليم حسب الخدمة.
String pointTitle(String service, bool pickup) => switch (service) {
      'ride' => pickup ? 'موقع الالتقاء' : 'موقع الذهاب',
      'parcel' => pickup ? 'موقع استلام الطرد' : 'موقع تسليم الطرد',
      _ => pickup ? 'موقع الاستلام' : 'موقع التوصيل',
    };

/// يتحقق من نقطتي المشوار ويعيد رسالة الخطأ، أو null إن كانتا صالحتين.
String? checkRoute(GeoPoint? pickup, GeoPoint? dropoff, String service) {
  if (pickup == null || dropoff == null) {
    return service == 'ride' ? 'حدد موقع الالتقاء وموقع الذهاب بدقة' : 'حدد موقع الاستلام وموقع التوصيل بدقة';
  }
  if (pickup.distanceTo(dropoff) < 50) return 'الموقعان متطابقان تقريباً. حدد الوجهة بدقة على الخريطة';
  return null;
}

/// يرسل الطلب وينتظر تأكيد السيرفر. عند الفشل يُحذف محلياً حتى لا يُرسل مرتين إن أعاد المستخدم المحاولة.
Future<bool> sendShippingRequest(BuildContext context, HarajState st, ShippingRequest Function() create) async {
  ShippingRequest? req;
  try {
    req = create();
    await st.confirmShippingRequest(req);
    return true;
  } catch (e) {
    if (req != null) st.shippingRequests.removeWhere((x) => x.id == req!.id && !x.synced);
    if (context.mounted) showAppSnack(context, e is AppValidationException ? e.message : friendlyError(e), error: true);
    return false;
  }
}

const kParcelCategories = <String, String>{
  'documents': 'مستندات وأوراق',
  'electronics': 'أجهزة إلكترونية',
  'clothes': 'ملابس وأقمشة',
  'food': 'أطعمة مغلّفة',
  'gifts': 'هدايا',
  'parts': 'قطع غيار',
  'other': 'أخرى',
};

const kParcelSizes = <String, String>{
  'small': 'صغير حتى 5 كجم',
  'medium': 'متوسط حتى 20 كجم',
  'large': 'كبير حتى 50 كجم',
};

// ─────────────────────────── رفع الصور ───────────────────────────

class _Shot {
  final List<int> bytes;
  String? url;
  String? error;
  _Shot(this.bytes);
}

/// شريط صور يُرفع كل منها للسيرفر مباشرة، ويعيد روابط الصور الناجحة.
class PhotoUploadStrip extends StatefulWidget {
  final HarajState st;
  final int max;
  final String label;
  final bool cameraOnly;
  final ValueChanged<List<String>> onChanged;
  const PhotoUploadStrip({
    super.key,
    required this.st,
    required this.onChanged,
    this.max = 6,
    this.label = 'الصور',
    this.cameraOnly = false,
  });

  @override
  State<PhotoUploadStrip> createState() => _PhotoUploadStripState();
}

class _PhotoUploadStripState extends State<PhotoUploadStrip> {
  final _shots = <_Shot>[];

  void _emit() => widget.onChanged([for (final s in _shots) if (s.url != null) s.url!]);

  Future<void> _upload(_Shot s) async {
    setState(() => s.error = null);
    try {
      final url = await widget.st.uploadImage(s.bytes, contentType: imageMimeOf(s.bytes));
      if (!mounted) return;
      setState(() => s.url = url);
      _emit();
    } catch (e) {
      if (mounted) setState(() => s.error = friendlyError(e));
    }
  }

  Future<void> _add() async {
    if (_shots.length >= widget.max) {
      showAppSnack(context, 'الحد الأقصى ${widget.max} صور', error: true);
      return;
    }
    try {
      final bytes = widget.cameraOnly
          ? await (await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1400, maxHeight: 1400, imageQuality: 80))?.readAsBytes()
          : await pickImageBytes(context, document: true);
      if (bytes == null || bytes.isEmpty || !mounted) return;
      final shot = _Shot(bytes);
      setState(() => _shots.add(shot));
      await _upload(shot);
    } catch (_) {
      if (mounted) showAppSnack(context, 'تعذر الوصول للكاميرا أو الصور. تحقق من الأذونات.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: context.txStrong),
        const SizedBox(height: 8),
        Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in _shots)
                Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.memory(Uint8List.fromList(s.bytes), width: 96, height: 96, fit: BoxFit.cover),
                      ),
                      if (s.url == null)
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Center(
                              child: s.error == null
                                  ? const SizedBox(
                                      width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                                  : IconButton(
                                      tooltip: s.error,
                                      onPressed: () => _upload(s),
                                      icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                                    ),
                            ),
                          ),
                        ),
                      PositionedDirectional(
                        top: 0,
                        end: 0,
                        child: IconButton(
                          tooltip: 'إزالة الصورة',
                          visualDensity: VisualDensity.compact,
                          style: const ButtonStyle(
                            backgroundColor: WidgetStatePropertyAll(Colors.black54),
                            foregroundColor: WidgetStatePropertyAll(Colors.white),
                          ),
                          onPressed: () {
                            setState(() => _shots.remove(s));
                            _emit();
                          },
                          icon: const Icon(Icons.close_rounded, size: 16),
                        ),
                      ),
                    ],
                  ),
              if (_shots.length < widget.max)
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: _add,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 96, maxWidth: 96, minHeight: 96),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: p.primary.withValues(alpha: 0.06),
                      border: Border.all(color: p.primary.withValues(alpha: 0.5), width: 1.4),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(height: 12),
                        Icon(widget.cameraOnly ? Icons.photo_camera_rounded : Icons.add_a_photo_rounded, color: p.primary),
                        const SizedBox(height: 4),
                        Text(widget.cameraOnly ? 'صوّر' : 'أضف صورة',
                            textAlign: TextAlign.center, style: context.txTiny.copyWith(color: p.primary)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

// ─────────────────────────── عرض الصور ───────────────────────────

void openPhotoViewer(BuildContext context, String url) {
  showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(12),
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          InteractiveViewer(
            child: Center(
              child: Image.network(url,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined, color: Colors.white, size: 48)),
            ),
          ),
          PositionedDirectional(
            top: 6,
            end: 6,
            child: IconButton(tooltip: 'إغلاق', onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: Colors.white)),
          ),
        ],
      ),
    ),
  );
}

/// صور من السيرفر في صف أفقي، وتُفتح بالضغط.
class NetPhotosRow extends StatelessWidget {
  final String title;
  final List<String> urls;
  final double size;
  const NetPhotosRow({super.key, required this.title, required this.urls, this.size = 76});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (urls.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: context.txStrong),
        const SizedBox(height: 8),
        SizedBox(
          height: size,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final u in urls)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: InkWell(
                    onTap: () => openPhotoViewer(context, u),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(u,
                          width: size,
                          height: size,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stack) =>
                              Container(width: size, height: size, color: p.border, child: const Icon(Icons.broken_image_outlined))),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────── بيانات الطرد ───────────────────────────

/// ملخص الطرد: المحتوى والتصنيف والحجم والصور (وبيانات المستلم إن وُجدت).
class ParcelSummary extends StatelessWidget {
  final Map<String, dynamic> parcel;
  const ParcelSummary({super.key, required this.parcel});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final photos = [for (final x in (parcel['photos'] as List? ?? const [])) x.toString()];
    final cat = parcel['categoryLabel']?.toString().isNotEmpty == true
        ? parcel['categoryLabel'].toString()
        : kParcelCategories[parcel['category']] ?? '';
    final size = parcel['sizeLabel']?.toString().isNotEmpty == true
        ? parcel['sizeLabel'].toString()
        : kParcelSizes[parcel['size']] ?? '';
    final value = (parcel['declaredValue'] as num?)?.toInt() ?? 0;
    final rName = parcel['recipientName']?.toString() ?? '';
    final rPhone = parcel['recipientPhone']?.toString() ?? '';
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: p.gold.withValues(alpha: 0.07),
        border: Border.all(color: p.gold.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle('محتوى الطرد (إفصاح المرسل)', icon: Icons.inventory_2_rounded),
          RawText('${parcel['contents'] ?? ''}', style: context.txBody),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (cat.isNotEmpty) TagChip(cat, icon: Icons.category_rounded, color: p.primary),
              if (size.isNotEmpty) TagChip(size, icon: Icons.straighten_rounded, color: p.primary),
              if (parcel['fragile'] == true) TagChip('قابل للكسر', icon: Icons.warning_amber_rounded, color: p.danger),
              if (value > 0) TagChip('القيمة ${sarText(value)}', icon: Icons.payments_outlined, color: p.success),
            ],
          ),
          if (photos.isNotEmpty) ...[
            const SizedBox(height: 10),
            NetPhotosRow(title: 'صور الطرد من المرسل', urls: photos),
          ],
          if (rName.isNotEmpty || rPhone.isNotEmpty) ...[
            const SizedBox(height: 8),
            IconLine(
              Icons.person_pin_circle_rounded,
              'المستلم: $rName${rPhone.isNotEmpty ? ' • $rPhone' : ''}',
              trailing: rPhone.isEmpty
                  ? null
                  : IconButton.filledTonal(
                      tooltip: 'اتصال بالمستلم',
                      onPressed: () => contactPhone(context, rPhone),
                      icon: const Icon(Icons.call_rounded, size: 20),
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

/// كودا الاستلام والتسليم لصاحب الطلب: الأول يعطيه للسائق، والثاني يرسله للمستلم.
class HandoverCodesCard extends StatelessWidget {
  final String pickupCode;
  final String deliveryCode;
  final String recipientName;
  final String recipientPhone;
  final String status;
  final bool ride;
  /// الرمز مع طرف آخر له حساب (البائع أو المستلم): يظهر في تطبيقه هو فقط.
  final bool pickupElsewhere;
  final bool deliveryElsewhere;
  final Future<void> Function()? onRemind;
  const HandoverCodesCard({
    super.key,
    required this.pickupCode,
    required this.deliveryCode,
    this.recipientName = '',
    this.recipientPhone = '',
    this.status = 'pending',
    this.ride = false,
    this.pickupElsewhere = false,
    this.deliveryElsewhere = false,
    this.onRemind,
  });

  Future<void> _sendToRecipient(BuildContext context) async {
    final msg = 'مرحباً ${recipientName.isEmpty ? '' : recipientName}، ستصلك طلبية عبر تطبيق حراج السعودية. '
        'رمز التسليم: $deliveryCode — أعطه للمندوب فقط بعد استلام الطلبية والتأكد منها.';
    final uri = Uri.parse('sms:$recipientPhone?body=${Uri.encodeComponent(msg)}');
    var sent = false;
    try {
      sent = await launchUrl(uri);
    } catch (_) {}
    if (!sent) {
      await Clipboard.setData(ClipboardData(text: msg));
      if (context.mounted) showAppSnack(context, 'نسخنا الرسالة، أرسلها للمستلم');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget box(String title, String hint, String code, Color color, bool done, [bool elsewhere = false]) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: color.withValues(alpha: 0.08),
              border: Border.all(color: color.withValues(alpha: 0.5)),
            ),
            child: Column(
              children: [
                Text(title, textAlign: TextAlign.center, style: context.txStrong.copyWith(color: color)),
                const SizedBox(height: 4),
                InkWell(
                  onTap: code.isEmpty || done
                      ? null
                      : () {
                          Clipboard.setData(ClipboardData(text: code));
                          showAppSnack(context, 'نُسخ الرمز');
                        },
                  child: elsewhere && !done
                      ? Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Icon(Icons.lock_person_rounded, color: color, size: fine('trackCode')))
                      : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      done ? '✓' : (code.isEmpty ? '----' : code),
                      style: context.txTitle.copyWith(fontSize: fine('trackCode'), letterSpacing: 4),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(hint, textAlign: TextAlign.center, style: context.txSub),
              ],
            ),
          ),
        );
    final picked = status == 'onTheWay' || status == 'delivered';
    // الإدارة قد توقف رمز إحدى الخطوتين، فلا يظهر مربعه.
    final hasPickup = pickupCode.isNotEmpty || pickupElsewhere, hasDelivery = deliveryCode.isNotEmpty || deliveryElsewhere;
    final pick = context.tint('trackCodePick') ?? p.success;
    final drop = context.tint('trackCodeDrop') ?? p.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!hasPickup) ...const <Widget>[]
            else if (ride)
              box('رمز الركوب', 'أعطه للكابتن عند ركوبك', pickupCode, pick, picked)
            else
              box('رمز الاستلام', pickupElsewhere ? 'عند البائع: يظهر في تطبيقه' : 'أعطه للمندوب عند استلامه الطلبية', pickupCode, pick, picked,
                  pickupElsewhere),
            if (hasPickup && hasDelivery) const SizedBox(width: 8),
            if (!hasDelivery) ...const <Widget>[]
            else if (ride)
              box('رمز الوصول', 'أعطه للكابتن عند وصولك', deliveryCode, drop, status == 'delivered')
            else
              box('رمز التسليم', deliveryElsewhere ? 'عند المستلم: يظهر في تطبيقه' : 'أعطه للمندوب بعد استلام الطلبية', deliveryCode, drop,
                  status == 'delivered', deliveryElsewhere),
          ],
        ),
        if (deliveryElsewhere && onRemind != null && (status == 'assigned' || status == 'onTheWay')) ...[
          const SizedBox(height: 8),
          _RemindButton(onRemind!),
        ],
        if (!ride && recipientPhone.isNotEmpty && deliveryCode.isNotEmpty && status != 'delivered') ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _sendToRecipient(context),
            icon: const Icon(Icons.sms_rounded),
            label: const Text('أرسل رمز التسليم للمستلم برسالة'),
          ),
        ],
      ],
    );
  }
}

class _RemindButton extends StatefulWidget {
  final Future<void> Function() onRemind;
  const _RemindButton(this.onRemind);

  @override
  State<_RemindButton> createState() => _RemindButtonState();
}

class _RemindButtonState extends State<_RemindButton> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: _busy
            ? null
            : () async {
                setState(() => _busy = true);
                try {
                  await widget.onRemind();
                  if (context.mounted) showAppSnack(context, 'وصل الرمز للمستلم في إشعار');
                } catch (e) {
                  if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
                }
                if (mounted) setState(() => _busy = false);
              },
        icon: const Icon(Icons.notifications_active_rounded),
        label: const Text('ذكّر المستلم برمزه'),
      );
}

/// طلبيات أنا طرف فيها ولم أطلبها: بائع يسلّم للمندوب أو مستلم يستلم منه، مع رمزي فقط.
class IncomingHandoverCard extends StatelessWidget {
  final Map<String, dynamic> data;
  final VoidCallback? onTrack;
  const IncomingHandoverCard(this.data, {super.key, this.onTrack});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pickup = data['role'] == 'pickup';
    final code = '${data['code'] ?? ''}';
    final phone = '${data['driverPhone'] ?? ''}';
    final item = '${data['itemTitle'] ?? ''}';
    final color = pickup ? p.success : p.primary;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              pickup
                  ? 'مندوب قادم لاستلام الطلبية منك'
                  : (data['status'] == 'onTheWay' ? 'طلبية في الطريق إليك' : 'طلبية قادمة لك، بانتظار استلام المندوب لها'),
              style: context.txStrong,
            ),
            if (item.isNotEmpty) IconLine(Icons.inventory_2_rounded, item, raw: true),
            if (!pickup && '${data['senderName'] ?? ''}'.isNotEmpty) IconLine(Icons.person_rounded, 'المرسل: ${data['senderName']}'),
            IconLine(
              Icons.badge_outlined,
              [data['driverName'], data['plate']].where((x) => '${x ?? ''}'.isNotEmpty).join(' • '),
              raw: true,
              trailing: phone.isEmpty
                  ? null
                  : IconButton.filledTonal(
                      tooltip: 'اتصال بالمندوب',
                      onPressed: () => contactPhone(context, phone),
                      icon: const Icon(Icons.call_rounded, size: 20),
                    ),
            ),
            if (code.isNotEmpty) const SizedBox(height: 8),
            if (code.isNotEmpty) Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: color.withValues(alpha: 0.08),
                border: Border.all(color: color.withValues(alpha: 0.5)),
              ),
              child: Column(children: [
                Text(pickup ? 'رمز الاستلام' : 'رمز التسليم', style: context.txStrong.copyWith(color: color)),
                Text(code, style: context.txTitle.copyWith(fontSize: 30, letterSpacing: 6)),
                Text(
                  pickup ? 'أعطه للمندوب عند تسليمه الطلبية فقط' : 'أعطه للمندوب بعد استلام الطلبية والتأكد منها فقط',
                  textAlign: TextAlign.center,
                  style: context.txSub,
                ),
              ]),
            ),
            if (onTrack != null) ...[
              const SizedBox(height: 8),
              FilledButton.tonalIcon(onPressed: onTrack, icon: const Icon(Icons.near_me_rounded, size: 20), label: const Text('تتبع المندوب مباشرة')),
            ],
          ],
        ),
      ),
    );
  }
}

/// نتيجة التسليم أو الاستلام من السائق: الرمز والصور.
class HandoverProof {
  final String code;
  final List<String> photos;

  /// فاتورة المتجر كما تُرسل للخادم، أو null إن لم يُدخل منها شيء.
  final Map<String, dynamic>? receipt;
  const HandoverProof(this.code, this.photos, [this.receipt]);
}

/// فاتورة الدفع للمتجر: المبلغ الذي دفعه المندوب وصورتها.
class ReceiptFields extends StatefulWidget {
  final HarajState st;
  final num goods;
  final bool required;
  final ValueChanged<Map<String, dynamic>?> onChanged;
  const ReceiptFields({super.key, required this.st, required this.goods, this.required = false, required this.onChanged});

  @override
  State<ReceiptFields> createState() => _ReceiptFieldsState();
}

class _ReceiptFieldsState extends State<ReceiptFields> {
  final _amount = TextEditingController();
  List<String> _photos = const [];

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  double? get _value => double.tryParse(normalizeDigits(_amount.text).replaceAll('٫', '.').replaceAll(',', '.').trim());

  void _emit() {
    setState(() {});
    widget.onChanged(_amount.text.trim().isEmpty && _photos.isEmpty ? null : {'amount': _value ?? 0, 'photos': _photos});
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = _value;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: p.gold.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16), border: Border.all(color: p.gold.withValues(alpha: 0.4))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        IconLine(Icons.receipt_long_rounded, widget.required ? 'فاتورة الدفع للمتجر (إجبارية)' : 'فاتورة الدفع للمتجر (اختيارية)', style: context.txStrong),
        const SizedBox(height: 8),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => _emit(),
          decoration: InputDecoration(labelText: 'المبلغ المدفوع', suffixText: 'ر.س', helperText: 'قيمة الطلب ${sarText(widget.goods)}', prefixIcon: const Icon(Icons.payments_rounded)),
        ),
        if (v != null && v > 0 && (v - widget.goods).abs() >= 0.01) ...[
          const SizedBox(height: 8),
          InfoNote(Icons.info_outline_rounded, 'المبلغ مختلف عن قيمة الطلب. تأكد من الفاتورة قبل الدفع.', color: p.danger),
        ],
        const SizedBox(height: 12),
        PhotoUploadStrip(
          st: widget.st,
          max: 3,
          label: 'صورة الفاتورة',
          onChanged: (x) {
            _photos = x;
            _emit();
          },
        ),
      ]),
    );
  }
}

/// الفاتورة المرفوعة: المبلغ وصورها، لكل أطراف الطلب.
class ReceiptView extends StatelessWidget {
  final Object? receipt;
  const ReceiptView(this.receipt, {super.key});

  @override
  Widget build(BuildContext context) {
    final r = receipt;
    if (r is! Map) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        IconLine(Icons.receipt_long_rounded, 'دفع المندوب للمتجر ${sarText(r['amount'])}', style: context.txStrong),
        NetPhotosRow(title: 'صورة الفاتورة', urls: [for (final x in (r['photos'] as List? ?? const [])) '$x']),
      ]),
    );
  }
}

/// إضافة الفاتورة أو تصحيحها بعد الاستلام. تعيد true عند الحفظ في الخادم.
Future<bool> showReceiptSheet(BuildContext context, HarajState st, {required num goods, required Future<void> Function(Map<String, dynamic>) onSubmit}) async =>
    await showUiaSheet<bool>(context, builder: (_) => _ReceiptSheet(st: st, goods: goods, onSubmit: onSubmit)) ?? false;

class _ReceiptSheet extends StatefulWidget {
  final HarajState st;
  final num goods;
  final Future<void> Function(Map<String, dynamic>) onSubmit;
  const _ReceiptSheet({required this.st, required this.goods, required this.onSubmit});

  @override
  State<_ReceiptSheet> createState() => _ReceiptSheetState();
}

class _ReceiptSheetState extends State<_ReceiptSheet> {
  Map<String, dynamic>? _receipt;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(_receipt!);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SheetBody(title: 'فاتورة المتجر', subtitle: 'اكتب المبلغ الذي دفعته وصوّر الفاتورة. يمكنك تصحيحها حتى تسليم الطلب.', children: [
        ReceiptFields(st: widget.st, goods: widget.goods, required: true, onChanged: (r) => setState(() => _receipt = r)),
        if (_error != null) ...[const SizedBox(height: 12), InfoNote(Icons.error_outline_rounded, _error!, color: context.palette.danger)],
        const SizedBox(height: 16),
        BusyButton(busy: _busy, onPressed: _receipt == null ? null : _submit, icon: Icons.receipt_long_rounded, label: 'حفظ الفاتورة'),
      ]);
}

/// نافذة السائق لإثبات الاستلام أو التسليم: إدخال الرمز وتصوير الطرد (المشوار بالرمز فقط).
/// تبقى مفتوحة بما أُدخل فيها حتى يؤكد السيرفر عبر [onSubmit]، وتعيد true عند النجاح.
Future<bool> showHandoverSheet(BuildContext context, HarajState st,
        {required bool pickup, bool ride = false, bool code = true, bool? photos, Map? cart, required Future<void> Function(HandoverProof) onSubmit}) async =>
    await showUiaSheet<bool>(context, builder: (_) => _HandoverSheet(st: st, pickup: pickup, ride: ride, code: code, photos: photos ?? !ride, cart: cart, onSubmit: onSubmit)) ?? false;

class _HandoverSheet extends StatefulWidget {
  final HarajState st;
  final bool pickup;
  final bool ride;
  final bool photos;

  /// خطوة أوقفت الإدارة رمزها تكتمل بالصور وحدها.
  final bool code;

  /// طلب متجر: معه خانة فاتورة الدفع عند الاستلام.
  final Map? cart;
  final Future<void> Function(HandoverProof) onSubmit;
  const _HandoverSheet({required this.st, required this.pickup, required this.ride, this.code = true, required this.photos, this.cart, required this.onSubmit});

  @override
  State<_HandoverSheet> createState() => _HandoverSheetState();
}

class _HandoverSheetState extends State<_HandoverSheet> {
  final _code = TextEditingController();
  List<String> _photos = const [];
  Map<String, dynamic>? _receipt;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  bool get _ready => (!widget.code || normalizeDigits(_code.text).trim().length == 4) && (!widget.photos || _photos.isNotEmpty);

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(HandoverProof(normalizeDigits(_code.text).trim(), _photos, _receipt));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetBody(
      title: widget.ride
          ? (widget.pickup ? 'بدء المشوار' : 'إنهاء المشوار')
          : (widget.pickup ? 'استلام الطلبية' : 'تسليم الطلبية للمستلم'),
      subtitle: !widget.code
          ? (widget.pickup ? 'صوّر الطلبية قبل التحرك.' : 'صوّر الطلبية بعد تسليمها.')
          : widget.ride
          ? (widget.pickup ? 'اطلب من الراكب رمز الركوب قبل التحرك.' : 'اطلب من الراكب رمز الوصول بعد استلام الأجرة كاش.')
          : widget.pickup
          ? (widget.photos ? 'اطلب رمز الاستلام عند استلام الطلبية، وصوّرها قبل التحرك.' : 'اطلب رمز الاستلام من المتجر بعد الدفع واستلام الطلب.')
          : !widget.photos ? 'اطلب من العميل رمز التسليم بعد استلام المبلغ منه.' : 'اطلب من المستلم رمز التسليم بعد أن يتأكد من الطلبية، وصوّرها عند التسليم.',
      children: [
        if (widget.code) TextField(
          controller: _code,
          keyboardType: TextInputType.number,
          maxLength: 4,
          textAlign: TextAlign.center,
          onChanged: (_) => setState(() => _error = null),
          style: context.txTitle.copyWith(fontSize: 28, letterSpacing: 12),
          decoration: InputDecoration(
            labelText: widget.ride
                ? (widget.pickup ? 'رمز الركوب' : 'رمز الوصول')
                : (widget.pickup ? 'رمز الاستلام' : 'رمز التسليم'),
            counterText: '',
            prefixIcon: const Icon(Icons.pin_rounded),
          ),
        ),
        if (widget.photos && widget.code) const SizedBox(height: 12),
        if (widget.photos) PhotoUploadStrip(
          st: widget.st,
          max: 4,
          cameraOnly: true,
          label: widget.pickup ? 'صور الطلبية عند الاستلام (إجباري)' : 'صور الطلبية عند التسليم (إجباري)',
          onChanged: (v) => setState(() => _photos = v),
        ),
        if (widget.cart case final Map c when widget.pickup && const ['required', 'optional'].contains(c['receiptMode'])) ...[
          const SizedBox(height: 12),
          ReceiptFields(st: widget.st, goods: c['goods'] as num? ?? 0, required: c['receiptMode'] == 'required', onChanged: (r) => _receipt = r),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          InfoNote(Icons.error_outline_rounded, _error!, color: context.palette.danger),
        ],
        const SizedBox(height: 16),
        BusyButton(
          busy: _busy,
          onPressed: _ready ? _submit : null,
          icon: widget.pickup ? Icons.inventory_rounded : Icons.check_circle_rounded,
          label: widget.pickup ? (widget.ride ? 'بدء المشوار' : 'تأكيد الاستلام والانطلاق') : (widget.ride ? 'إنهاء المشوار' : 'تأكيد التسليم'),
        ),
      ],
    );
  }
}

// ─────────────────────────── عروض النقل ───────────────────────────

/// بطاقة سيارة بسعرها من السيرفر: تُستعمل للمشاوير والطرود ونقل العفش.
class VehicleOfferTile extends StatelessWidget {
  final Map<String, dynamic> quote;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onOrder;
  const VehicleOfferTile({super.key, required this.quote, this.selected = false, this.onTap, this.onOrder});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final online = (quote['driversOnline'] as num?)?.toInt() ?? 0;
    final hint = '${quote['hint'] ?? ''}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? Color.alphaBlend(p.primary.withValues(alpha: 0.1), p.card) : p.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(fine('rideCardRadius')),
          side: BorderSide(color: selected ? p.primary : p.border, width: selected ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: p.primary.withValues(alpha: 0.12),
                      child: Icon(vehicleIcon('${quote['vehicle']}'), color: p.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text('${quote['label']}', style: context.txCard)),
                    const SizedBox(width: 8),
                    Text(formatSar((quote['price'] as num? ?? 0).toDouble()), style: context.txCard.fine('rideCardPrice', p.primary)),
                  ],
                ),
                const SizedBox(height: 8),
                if (hint.isNotEmpty) Text(hint, style: context.txSub),
                Row(
                  children: [
                    if (!fineOn('rideCardOnline')) const Spacer() else Expanded(
                      child: Text(
                        online > 0 ? 'سائقون متاحون الآن: $online' : 'يصل الطلب لأقرب سائق عند اتصاله',
                        style: context.txSub.copyWith(color: online > 0 ? p.success : null),
                      ),
                    ),
                    if (onOrder != null) ...[
                      const SizedBox(width: 8),
                      FilledButton(onPressed: onOrder, child: const Text('اطلب')),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// السيارات بطاقات أفقية يُمرَّر بينها، والمختارة ملونة. سيارة واحدة تأخذ العرض كله.
class VehicleStrip extends StatelessWidget {
  final List<Map<String, dynamic>> quotes;
  final String? selected;
  final ValueChanged<String> onSelect;
  const VehicleStrip({super.key, required this.quotes, required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    final pick = fineColor('rideCardPick');
    final icon = fine('rideCardIcon');
    Widget card(Map<String, dynamic> q, double width) {
      final id = '${q['vehicle']}', on = id == selected;
      final online = (q['driversOnline'] as num?)?.toInt() ?? 0;
      final ink = on ? Colors.white : p.ink;
      return SizedBox(
        width: width,
        child: Semantics(
          button: true,
          selected: on,
          child: Material(
            type: MaterialType.transparency,
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(fine('rideCardRadius')),
                gradient: on ? LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: pick == null ? [p.primary, p.primaryDark] : [pick, pick]) : null,
                color: on ? null : p.card,
                border: Border.all(color: on ? Colors.transparent : p.border),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(fine('rideCardRadius')),
                onTap: () => onSelect(id),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: fine('rideCardPad') + 2, vertical: fine('rideCardPad')),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(vehicleIcon(id), size: icon, color: on ? Colors.white : p.primary),
                      const Spacer(),
                      if (on) const Icon(Icons.check_circle_rounded, size: 20, color: Colors.white),
                    ]),
                    const SizedBox(height: 6),
                    Text('${q['label']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.txStrong.copyWith(color: ink)),
                    Text(formatSar((q['price'] as num? ?? 0).toDouble()), maxLines: 1, style: context.txCard.fine('rideCardPrice', on ? Colors.white : p.primary)),
                    if (fineOn('rideCardOnline')) Text(online > 0 ? 'متاح الآن: $online' : 'لأقرب سائق',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: context.txTiny.copyWith(color: on ? Colors.white : online > 0 ? p.success : null)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (quotes.length == 1) {
      final q = quotes.first;
      return VehicleOfferTile(quote: q, selected: selected == '${q['vehicle']}', onTap: () => onSelect('${q['vehicle']}'));
    }
    return LayoutBuilder(builder: (context, box) {
      final gap = fine('rideCardGap');
      final least = fine('rideCardW') * scale;
      final even = (box.maxWidth - gap * (quotes.length - 1)) / quotes.length;
      final width = even >= least ? even : least;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [for (final (i, q) in quotes.indexed) ...[if (i > 0) SizedBox(width: gap), card(q, width)]]),
      );
    });
  }
}

/// عروض السيارات والنقل بأسعار السيرفر، مع اختيار سيارة ([onSelect]) أو طلبها مباشرة ([onOrder]).
class TransportOffers extends StatefulWidget {
  final HarajState st;
  final GeoPoint? pickup;
  final GeoPoint? dropoff;
  final int helpers;
  final List<String> vehicles;
  final String? selected;
  final ValueChanged<String>? onSelect;
  final void Function(String vehicle)? onOrder;

  /// كل تسعيرة تصل من السيرفر (لعرض تفاصيل سعر السيارة المختارة).
  final ValueChanged<List<Map<String, dynamic>>>? onQuotes;
  const TransportOffers({
    super.key,
    required this.st,
    this.pickup,
    this.dropoff,
    this.helpers = 0,
    this.vehicles = const ['pickup', 'dyna', 'lorry'],
    this.selected,
    this.onSelect,
    this.onOrder,
    this.onQuotes,
  });

  @override
  State<TransportOffers> createState() => _TransportOffersState();
}

class _TransportOffersState extends State<TransportOffers> {
  List<Map<String, dynamic>>? _quotes;
  String? _error;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  static (double?, double?) _at(GeoPoint? g) => (g?.latitude, g?.longitude);

  @override
  void didUpdateWidget(covariant TransportOffers old) {
    super.didUpdateWidget(old);
    if (_at(old.dropoff) != _at(widget.dropoff) || _at(old.pickup) != _at(widget.pickup) || old.helpers != widget.helpers) _load();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    try {
      final d = await widget.st.api.post('/api/rides/quotes', {
        'vehicles': widget.vehicles,
        'helpers': widget.helpers,
        if (widget.pickup != null) 'pickup': widget.pickup!.toJson(),
        if (widget.dropoff != null) 'dropoff': widget.dropoff!.toJson(),
      });
      if (!mounted || seq != _seq) return;
      setState(() {
        _quotes = [for (final q in (d['quotes'] as List? ?? const [])) if (q is Map) Map<String, dynamic>.from(q)];
        _error = null;
      });
      widget.onQuotes?.call(_quotes!);
    } catch (e) {
      if (!mounted || seq != _seq) return;
      // لا نعرض أسعاراً مخمّنة: السعر من السيرفر فقط.
      setState(() => _error = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final quotes = _quotes;
    if (_error != null) {
      return InfoNote(Icons.cloud_off_rounded, _error!,
          color: context.palette.danger, trailing: TextButton(onPressed: _load, child: const Text('إعادة المحاولة')));
    }
    if (quotes == null) {
      return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
    }
    if (quotes.isEmpty) return const InfoNote(Icons.no_crash_outlined, 'لا توجد سيارات نقل متاحة حالياً.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final q in quotes)
          VehicleOfferTile(
            quote: q,
            selected: widget.selected == q['vehicle'],
            onTap: widget.onSelect == null ? null : () => widget.onSelect!(q['vehicle'].toString()),
            onOrder: widget.onOrder == null ? null : () => widget.onOrder!(q['vehicle'].toString()),
          ),
        Text(
          quotes.any((q) => q['measured'] != true)
              ? 'السعر الدقيق يُحسب بعد تحديد موقع الاستلام والتسليم'
              : 'المسافة ${quotes.first['distanceKm']} كم',
          style: context.txSub,
        ),
      ],
    );
  }
}

/// عدد عمال التحميل والتنزيل في طلب النقل.
class HelpersCard extends StatelessWidget {
  final num? fee;
  final int count;
  final ValueChanged<int> onChanged;
  const HelpersCard({super.key, required this.fee, required this.count, required this.onChanged});

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('عمال تحميل وتنزيل', style: context.txStrong),
                    if (fee != null) Text('${formatSar(fee!.toDouble())} للعامل', style: context.txSub),
                  ],
                ),
              ),
              IconButton(tooltip: 'إنقاص عامل', onPressed: count > 0 ? () => onChanged(count - 1) : null, icon: const Icon(Icons.remove_circle_outline)),
              Text('$count', style: context.txCard),
              IconButton(tooltip: 'إضافة عامل', onPressed: count < 4 ? () => onChanged(count + 1) : null, icon: const Icon(Icons.add_circle_outline)),
            ],
          ),
        ),
      );
}
