import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../main.dart';
import '../ui_kit.dart' show imageMimeOf;

// ─────────────────────────── الخدمات ───────────────────────────

const kRideServices = ['ride', 'parcel', 'transport'];

/// السيارات المناسبة لكل خدمة (السيرفر يرسل القائمة الفعلية ويتحقق منها).
const Map<String, List<String>> kServiceVehicles = {
  'ride': ['sedan', 'comfort', 'family'],
  'parcel': ['sedan', 'pickup'],
  'transport': ['pickup', 'dyna', 'lorry', 'carCarrier'],
};

String serviceLabel(String id) => switch (id) {
      'parcel' => 'توصيل طرد',
      'transport' => 'نقل عفش وبضائع',
      _ => 'مشوار',
    };

String serviceHint(String id) => switch (id) {
      'parcel' => 'صوّر الطرد واذكر محتواه، والتسليم بكود',
      'transport' => 'ونيت، دينا، لوري، سطحة',
      _ => 'سيارة صغيرة لمشوارك',
    };

IconData serviceIcon(String id) => switch (id) {
      'parcel' => Icons.inventory_2_rounded,
      'transport' => Icons.local_shipping_rounded,
      _ => Icons.local_taxi_rounded,
    };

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

/// اختيار الخدمة: ثلاث بطاقات متساوية ونصوصها كاملة بلا قص.
class ServiceSelector extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onChanged;
  final List<String> services;
  const ServiceSelector({super.key, required this.selected, required this.onChanged, this.services = kRideServices});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in services) ...[
          if (s != services.first) const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => onChanged(s),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: s == selected ? LinearGradient(colors: [p.primaryDark, p.primary]) : null,
                  color: s == selected ? null : p.card,
                  border: Border.all(color: s == selected ? p.primary : p.border, width: s == selected ? 1.8 : 1),
                  boxShadow: s == selected
                      ? [BoxShadow(color: p.primary.withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 4))]
                      : null,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(serviceIcon(s), color: s == selected ? Colors.white : p.primary, size: 28),
                    const SizedBox(height: 6),
                    Text(
                      serviceLabel(s),
                      textAlign: TextAlign.center,
                      softWrap: true,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5,
                        height: 1.25,
                        color: s == selected ? Colors.white : p.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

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
    ImageSource? source = ImageSource.camera;
    if (!widget.cameraOnly) {
      source = await showModalBottomSheet<ImageSource>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        builder: (ctx) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('تصوير بالكاميرا'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('اختيار من المعرض'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    }
    if (source == null) return;
    try {
      final f = await ImagePicker().pickImage(source: source, maxWidth: 1400, maxHeight: 1400, imageQuality: 80);
      if (f == null || !mounted) return;
      final shot = _Shot(await f.readAsBytes());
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
        Text(widget.label, style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
        const SizedBox(height: 8),
        SizedBox(
          height: 92,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final s in _shots)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.memory(Uint8List.fromList(s.bytes), width: 92, height: 92, fit: BoxFit.cover),
                      ),
                      if (s.url == null)
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(14),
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
                        top: 4,
                        end: 4,
                        child: InkWell(
                          onTap: () {
                            setState(() => _shots.remove(s));
                            _emit();
                          },
                          child: const CircleAvatar(
                            radius: 12,
                            backgroundColor: Colors.black54,
                            child: Icon(Icons.close_rounded, size: 15, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (_shots.length < widget.max)
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _add,
                  child: Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: p.primary.withValues(alpha: 0.06),
                      border: Border.all(color: p.primary.withValues(alpha: 0.5), width: 1.4),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(widget.cameraOnly ? Icons.photo_camera_rounded : Icons.add_a_photo_rounded, color: p.primary),
                        const SizedBox(height: 4),
                        Text(widget.cameraOnly ? 'صوّر' : 'أضف صورة',
                            textAlign: TextAlign.center, style: TextStyle(color: p.primary, fontSize: 12, fontWeight: FontWeight.w800)),
                      ],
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

// ─────────────────────────── عرض الصور ───────────────────────────

void openPhotoViewer(BuildContext context, String url) {
  showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(12),
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          InteractiveViewer(child: Center(child: Image.network(url, fit: BoxFit.contain))),
          PositionedDirectional(
            top: 6,
            end: 6,
            child: IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: Colors.white)),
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
        Text(title, style: TextStyle(fontWeight: FontWeight.w800, color: p.ink, fontSize: 13)),
        const SizedBox(height: 6),
        SizedBox(
          height: size,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final u in urls)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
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
    Widget chip(IconData icon, String text, Color color) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 4),
              Flexible(child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12))),
            ],
          ),
        );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: p.gold.withValues(alpha: 0.07),
        border: Border.all(color: p.gold.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.inventory_2_rounded, color: p.gold),
              const SizedBox(width: 6),
              Text('محتوى الطرد (إفصاح المرسل)', style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
            ],
          ),
          const SizedBox(height: 6),
          Text('${parcel['contents'] ?? ''}', style: TextStyle(color: p.ink, fontSize: 14.5, height: 1.45)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (cat.isNotEmpty) chip(Icons.category_rounded, cat, p.primary),
              if (size.isNotEmpty) chip(Icons.straighten_rounded, size, p.primary),
              if (parcel['fragile'] == true) chip(Icons.warning_amber_rounded, 'قابل للكسر', p.danger),
              if (value > 0) chip(Icons.payments_outlined, 'القيمة $value ر.س', p.success),
            ],
          ),
          if (photos.isNotEmpty) ...[
            const SizedBox(height: 10),
            NetPhotosRow(title: 'صور الطرد من المرسل', urls: photos),
          ],
          if (rName.isNotEmpty || rPhone.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.person_pin_circle_rounded, color: p.primary, size: 20),
                const SizedBox(width: 6),
                Expanded(child: Text('المستلم: $rName${rPhone.isNotEmpty ? ' • $rPhone' : ''}', style: TextStyle(color: p.ink))),
                if (rPhone.isNotEmpty)
                  IconButton.filledTonal(
                    tooltip: 'اتصال بالمستلم',
                    onPressed: () => launchUrl(Uri(scheme: 'tel', path: rPhone)),
                    icon: const Icon(Icons.call_rounded, size: 20),
                  ),
              ],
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
  const HandoverCodesCard({
    super.key,
    required this.pickupCode,
    required this.deliveryCode,
    this.recipientName = '',
    this.recipientPhone = '',
    this.status = 'pending',
  });

  Future<void> _sendToRecipient(BuildContext context) async {
    final msg = 'مرحباً ${recipientName.isEmpty ? '' : recipientName}، ستصلك طلبية عبر تطبيق حراج السعودية. '
        'كود التسليم: $deliveryCode — أعطه للمندوب فقط بعد استلام الطلبية والتأكد منها.';
    final uri = Uri.parse('sms:$recipientPhone?body=${Uri.encodeComponent(msg)}');
    if (!await launchUrl(uri)) {
      await Clipboard.setData(ClipboardData(text: msg));
      if (context.mounted) showAppSnack(context, 'نسخنا الرسالة، أرسلها للمستلم');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget box(String title, String hint, String code, Color color, bool done) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: color.withValues(alpha: 0.08),
              border: Border.all(color: color.withValues(alpha: 0.5)),
            ),
            child: Column(
              children: [
                Text(title, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, color: color)),
                const SizedBox(height: 4),
                InkWell(
                  onTap: code.isEmpty
                      ? null
                      : () {
                          Clipboard.setData(ClipboardData(text: code));
                          showAppSnack(context, 'نُسخ الكود');
                        },
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      done ? '✓' : (code.isEmpty ? '----' : code),
                      style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 6, color: p.ink),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(hint, textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 11.5, height: 1.3)),
              ],
            ),
          ),
        );
    final picked = status == 'onTheWay' || status == 'delivered';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            box('كود الاستلام', 'يُعطى للمندوب عند استلامه الطلبية', pickupCode, p.success, picked),
            const SizedBox(width: 8),
            box('كود التسليم', 'عند المستلم: يعطيه للمندوب عند وصول الطلبية', deliveryCode, p.primary, status == 'delivered'),
          ],
        ),
        if (deliveryCode.isNotEmpty && status != 'delivered') ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _sendToRecipient(context),
            icon: const Icon(Icons.sms_rounded),
            label: const Text('أرسل كود التسليم للمستلم برسالة'),
          ),
        ],
      ],
    );
  }
}

/// نتيجة التسليم أو الاستلام من السائق: الكود والصور.
class HandoverProof {
  final String code;
  final List<String> photos;
  const HandoverProof(this.code, this.photos);
}

/// نافذة السائق لإثبات الاستلام أو التسليم: إدخال الكود وتصوير الطرد.
Future<HandoverProof?> showHandoverSheet(BuildContext context, HarajState st, {required bool pickup, bool needsCode = true}) {
  return showModalBottomSheet<HandoverProof>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _HandoverSheet(st: st, pickup: pickup, needsCode: needsCode),
  );
}

class _HandoverSheet extends StatefulWidget {
  final HarajState st;
  final bool pickup;
  final bool needsCode;
  const _HandoverSheet({required this.st, required this.pickup, required this.needsCode});

  @override
  State<_HandoverSheet> createState() => _HandoverSheetState();
}

class _HandoverSheetState extends State<_HandoverSheet> {
  final _code = TextEditingController();
  List<String> _photos = const [];

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  bool get _ready => (!widget.needsCode || normalizeDigits(_code.text).trim().length == 4) && _photos.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.pickup ? 'استلام الطلبية' : 'تسليم الطلبية للمستلم',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: p.ink)),
            const SizedBox(height: 4),
            Text(
              widget.pickup
                  ? 'اطلب كود الاستلام عند استلام الطلبية، وصوّرها قبل التحرك.'
                  : 'اطلب من المستلم كود التسليم بعد أن يتأكد من الطلبية، وصوّرها عند التسليم.',
              style: TextStyle(color: p.muted, height: 1.4),
            ),
            const SizedBox(height: 14),
            if (widget.needsCode) ...[
              TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                maxLength: 4,
                textAlign: TextAlign.center,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 12),
                decoration: InputDecoration(
                  labelText: widget.pickup ? 'كود الاستلام' : 'كود التسليم',
                  counterText: '',
                  prefixIcon: const Icon(Icons.pin_rounded),
                ),
              ),
              const SizedBox(height: 12),
            ],
            PhotoUploadStrip(
              st: widget.st,
              max: 4,
              cameraOnly: true,
              label: widget.pickup ? 'صور الطلبية عند الاستلام (إجباري)' : 'صور الطلبية عند التسليم (إجباري)',
              onChanged: (v) => setState(() => _photos = v),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: _ready
                  ? () => Navigator.pop(context, HandoverProof(normalizeDigits(_code.text).trim(), _photos))
                  : null,
              icon: Icon(widget.pickup ? Icons.inventory_rounded : Icons.check_circle_rounded),
              label: Text(widget.pickup ? 'تأكيد الاستلام والانطلاق' : 'تأكيد التسليم'),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────── عروض النقل ───────────────────────────

/// عروض السيارات والنقل بأسعار السيرفر (تظهر مباشرة عند شراء عفش).
class TransportOffers extends StatefulWidget {
  final HarajState st;
  final GeoPoint? pickup;
  final GeoPoint? dropoff;
  final List<String> vehicles;
  final String? selected;
  final ValueChanged<String>? onSelect;
  final void Function(String vehicle)? onOrder;
  const TransportOffers({
    super.key,
    required this.st,
    this.pickup,
    this.dropoff,
    this.vehicles = const ['pickup', 'dyna', 'lorry'],
    this.selected,
    this.onSelect,
    this.onOrder,
  });

  @override
  State<TransportOffers> createState() => _TransportOffersState();
}

class _TransportOffersState extends State<TransportOffers> {
  List<Map<String, dynamic>>? _quotes;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant TransportOffers old) {
    super.didUpdateWidget(old);
    if (old.dropoff?.latitude != widget.dropoff?.latitude || old.pickup?.latitude != widget.pickup?.latitude) _load();
  }

  Future<void> _load() async {
    try {
      final d = await widget.st.api.post('/api/rides/quotes', {
        'vehicles': widget.vehicles,
        if (widget.pickup != null) 'pickup': widget.pickup!.toJson(),
        if (widget.dropoff != null) 'dropoff': widget.dropoff!.toJson(),
      });
      if (!mounted) return;
      setState(() {
        _quotes = [for (final q in (d['quotes'] as List? ?? const [])) if (q is Map) Map<String, dynamic>.from(q)];
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      // بدون اتصال: أسعار تقديرية من التطبيق.
      setState(() {
        _failed = true;
        _quotes = [
          for (final id in widget.vehicles)
            for (final v in VehicleType.values)
              if (v.name == id)
                {
                  'vehicle': id,
                  'label': v.info.name,
                  'hint': v.info.fits,
                  'price': ShippingPricing.estimate(
                    vehicle: v,
                    distanceKm: widget.pickup != null && widget.dropoff != null
                        ? widget.pickup!.distanceTo(widget.dropoff!) / 1000
                        : null,
                  ),
                  'measured': false,
                },
        ];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final quotes = _quotes;
    if (quotes == null) {
      return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final q in quotes)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: widget.selected == q['vehicle'] ? p.primary.withValues(alpha: 0.1) : p.card,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: widget.onSelect == null ? null : () => widget.onSelect!(q['vehicle'].toString()),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: widget.selected == q['vehicle'] ? p.primary : p.border,
                      width: widget.selected == q['vehicle'] ? 1.8 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: p.primary.withValues(alpha: 0.12),
                        child: Icon(
                          switch (q['vehicle']) {
                            'sedan' || 'comfort' => Icons.directions_car_rounded,
                            'family' => Icons.airport_shuttle_rounded,
                            'carCarrier' => Icons.car_repair_rounded,
                            'lorry' => Icons.fire_truck_rounded,
                            _ => Icons.local_shipping_rounded,
                          },
                          color: p.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${q['label']}', style: TextStyle(fontWeight: FontWeight.w900, color: p.ink, fontSize: 15)),
                            Text('${q['hint'] ?? ''}', style: TextStyle(color: p.muted, fontSize: 12, height: 1.3)),
                            if (q['driversOnline'] != null)
                              Text(
                                (q['driversOnline'] as num) > 0 ? '${q['driversOnline']} سائق متاح الآن' : 'يصل الطلب لأقرب سائق عند اتصاله',
                                style: TextStyle(color: (q['driversOnline'] as num) > 0 ? p.success : p.muted, fontSize: 11.5, fontWeight: FontWeight.w700),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(formatSar((q['price'] as num? ?? 0).toDouble()),
                              style: TextStyle(color: p.gold, fontWeight: FontWeight.w900, fontSize: 15)),
                          Text(q['measured'] == true ? '${q['distanceKm']} كم • كاش' : 'تقديري • كاش',
                              style: TextStyle(color: p.muted, fontSize: 11)),
                          if (widget.onOrder != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                  minimumSize: const Size(0, 34),
                                ),
                                onPressed: () => widget.onOrder!(q['vehicle'].toString()),
                                child: const Text('اطلب'),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (_failed || quotes.any((q) => q['measured'] != true))
          Text(
            widget.dropoff == null ? 'السعر الدقيق يُحسب بعد تحديد موقع التسليم.' : 'أسعار تقديرية، والسعر النهائي من السيرفر عند الطلب.',
            style: TextStyle(color: p.muted, fontSize: 11.5),
          ),
      ],
    );
  }
}
