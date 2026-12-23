import 'dart:async';

import '../../core/ui_text.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:latlong2/latlong.dart';

import '../../main.dart';
import '../address_picker.dart';
import '../maps/app_map.dart';
import '../requests_pages.dart' show ensureSignedIn;
import '../shared/uia_widgets.dart';
import '../track_page.dart';
import 'parcel_widgets.dart';
import 'uber_ride_page.dart';

export 'parcel_widgets.dart' show TransportOffers, serviceLabel, serviceIcon;

/// قسم «مشاوير» في الرئيسية: توصيل مشوار أو توصيل طرد (حسب ما تفعّله الإدارة).
/// [transport] يضيف نقل العفش والبضائع بلا إعلان (من صفحة «طلبات السيارة»).
Future<void> showRideChooser(BuildContext context, HarajState st, {bool transport = false}) async {
  final services = [
    if (st.enableShipping && st.enableRides) 'ride',
    if (st.enableShipping && st.enableParcels) 'parcel',
    if (st.enableShipping && transport) 'transport',
  ];
  if (services.isEmpty) {
    showAppSnack(context, 'خدمة المشاوير متوقفة مؤقتاً', error: true);
    return;
  }
  final picked = services.length == 1
      ? services.first
      : await showUiaSheet<String>(
          context,
          builder: (ctx) => SheetBody(
            title: st.tx('home.rideCategory', 'مشاوير'),
            subtitle: 'السعر بالكيلو تلقائياً • يصل الطلب لأقرب سائق • الدفع كاش',
            children: [
              for (final s in services)
                Card(
                  child: ListTile(
                    minVerticalPadding: 16,
                    leading: CircleAvatar(
                      radius: 24,
                      backgroundColor: ctx.palette.primary.withValues(alpha: 0.12),
                      child: Icon(serviceIcon(s), color: ctx.palette.primary),
                    ),
                    title: Text(serviceLabel(s), style: ctx.txCard),
                    subtitle: Text(
                      switch (s) {
                        'parcel' => 'استلام وتسليم بكود مع صور الطرد',
                        'transport' => 'ونيت، دينا، لوري، سطحة',
                        _ => 'سيارة توصلك لوجهتك',
                      },
                      style: ctx.txSub,
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.pop(ctx, s),
                  ),
                ),
            ],
          ),
        );
  if (picked == null || !context.mounted) return;
  await Navigator.push(
    context,
    stateRoute(st, () => picked == 'transport' ? RideRequestPage(st) : UberRidePage(st, service: picked)),
  );
}

/// اختيار نقطة على الخريطة: الدبوس ثابت في الوسط، والمستخدم يحرك الخريطة.
class MapPointPickerPage extends StatefulWidget {
  final HarajState st;
  final GeoPoint? initial;
  final String title;
  const MapPointPickerPage({super.key, required this.st, this.initial, required this.title});

  @override
  State<MapPointPickerPage> createState() => _MapPointPickerPageState();
}

class _MapPointPickerPageState extends State<MapPointPickerPage> {
  final _map = MapController();
  late LatLng _center = (widget.initial ?? widget.st.userLocation)?.latLng ?? kDefaultMapCenter;
  GeoPoint? _resolved;
  LatLng? _resolvedFor;
  double? _accuracy;
  bool _resolving = true;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    // تحديد اسم المكان بعد أول رسم للشاشة.
    WidgetsBinding.instance.addPostFrameCallback((_) => _resolve());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _moved(LatLng c) {
    if (c != _center) _accuracy = null;
    _center = c;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _resolve);
  }

  Future<void> _resolve() async {
    final c = _center;
    if (!mounted) return;
    setState(() => _resolving = true);
    var point = GeoPoint(latitude: c.latitude, longitude: c.longitude);
    var done = false;
    String? clean(String? v) => (v ?? '').trim().isEmpty ? null : v!.trim();
    // أولاً من السيرفر (Google Geocoding إن توفر مفتاحها)، ثم من مكتبة الجهاز.
    try {
      final a = await reverseGeocode(widget.st, c).timeout(const Duration(seconds: 7));
      if (a != null) {
        point = point.copyWith(
          district: clean(a['district']) ?? clean(a['street']),
          city: clean(a['city']),
          region: clean(a['region']),
          country: clean(a['country']),
        );
        done = point.city != null || point.district != null;
      }
    } catch (_) {}
    if (!done) {
      try {
        final marks = await geocoding.placemarkFromCoordinates(c.latitude, c.longitude).timeout(const Duration(seconds: 6));
        if (marks.isNotEmpty) {
          final m = marks.first;
          point = point.copyWith(
            district: clean(m.subLocality) ?? clean(m.street),
            city: clean(m.locality) ?? clean(m.subAdministrativeArea),
            region: clean(m.administrativeArea),
            country: clean(m.country),
          );
        }
      } catch (_) {}
    }
    if (!mounted || c != _center) return;
    setState(() {
      _resolved = point;
      _resolvedFor = c;
      _resolving = false;
    });
  }

  Future<void> _myLocation() async {
    try {
      final loc = await widget.st.captureLocation();
      if (!mounted) return;
      final c = loc.latLng;
      _map.move(c, 18);
      _moved(c);
      _accuracy = loc.accuracyMeters;
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  /// العنوان من القوائم (الدولة، المنطقة، المدينة، الحي) ثم ضبط الدبوس بدقة.
  Future<void> _fromLists() async {
    final a = await showAddressPicker(context, widget.st, title: widget.title);
    if (a == null || !mounted) return;
    final pt = await a.locate();
    if (!mounted) return;
    if (pt == null) {
      showAppSnack(context, 'تعذر إيجاد العنوان على الخريطة، حرّك الدبوس يدوياً', error: true);
      return;
    }
    final c = pt.latLng;
    _map.move(c, a.district.isNotEmpty ? 16 : (a.city.isNotEmpty ? 13 : 9));
    _moved(c);
    showAppSnack(context, 'حرّك الخريطة حتى يكون الدبوس على المكان بالضبط');
  }

  /// النقطة المؤكدة: إحداثيات الدبوس الحالية مع العنوان إن كان محسوباً لنفس النقطة.
  GeoPoint _current() {
    final base = _resolved != null && _resolvedFor == _center
        ? _resolved!
        : GeoPoint(latitude: _center.latitude, longitude: _center.longitude);
    return GeoPoint(
      latitude: _center.latitude,
      longitude: _center.longitude,
      accuracyMeters: _accuracy,
      district: base.district,
      city: base.city,
      region: base.region,
      country: base.country,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          TextButton.icon(
            // لون الشريط العلوي نفسه حتى يبقى الزر مقروءاً فوقه.
            style: TextButton.styleFrom(foregroundColor: Theme.of(context).appBarTheme.foregroundColor),
            onPressed: _fromLists,
            icon: const Icon(Icons.list_alt_rounded),
            label: const Text('من القوائم'),
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: widget.initial != null ? 17 : 15,
              maxZoom: 21,
              onPositionChanged: (camera, hasGesture) => _moved(camera.center),
            ),
            children: [
              AppTileLayer(st: widget.st),
              const AppMapAttribution(),
            ],
          ),
          // الدبوس في منتصف الخريطة.
          IgnorePointer(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 44),
                child: Icon(Icons.location_on_rounded, size: 52, color: p.danger, shadows: const [
                  Shadow(color: Colors.black38, blurRadius: 8, offset: Offset(0, 3)),
                ]),
              ),
            ),
          ),
          // البحث عن مكان بالاسم ثم ضبط الدبوس، وبجانبه أزرار الخريطة.
          PositionedDirectional(
            top: 12,
            start: 12,
            end: 12,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: !widget.st.shows('maps.search')
                      ? const SizedBox.shrink()
                      : MapSearchBar(
                          st: widget.st,
                          near: () => _center,
                          onPick: (r) {
                            _map.move(r.point, 17);
                            _moved(r.point);
                          },
                        ),
                ),
                const SizedBox(width: 8),
                Column(mainAxisSize: MainAxisSize.min, children: [
                  MapButton(tooltip: 'موقعي الحالي', onPressed: _myLocation, icon: Icons.my_location_rounded, color: p.primary),
                  const SizedBox(height: 8),
                  MapLayerToggle(st: widget.st),
                ]),
              ],
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: SafeArea(
              // مستطيل صغير: العنوان في سطر وزر التأكيد بجانبه، والخريطة تبقى ظاهرة.
              child: Card(
                elevation: 8,
                margin: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      Icon(Icons.place_rounded, color: p.primary, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _resolving ? 'جاري تحديد العنوان...' : (_resolved?.fullLabel ?? 'حرّك الخريطة لاختيار النقطة'),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: context.txStrong,
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: () => Navigator.pop(context, _current()),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('تأكيد'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// نقل عفش وبضائع: لمنتج في إعلان [listing] أو لأغراض المستخدم. الاستلام والتسليم على الخريطة،
/// والسعر يحسبه السيرفر بالكيلو، ويُرسل الطلب لأقرب سائق متصل، والدفع كاش عند الاستلام.
/// المشاوير والطرود لها شاشتها [UberRidePage].
class RideRequestPage extends StatefulWidget {
  final HarajState st;
  final ListingItem? listing;
  final String? initialVehicle;
  const RideRequestPage(this.st, {super.key, this.listing, this.initialVehicle});

  @override
  State<RideRequestPage> createState() => _RideRequestPageState();
}

class _RideRequestPageState extends State<RideRequestPage> {
  static const _service = 'transport';
  late final _what = TextEditingController(text: widget.listing?.title ?? '');
  final _note = TextEditingController();
  late GeoPoint? _pickup = widget.listing == null ? widget.st.userLocation : widget.listing!.location;
  late GeoPoint? _dropoff = widget.listing == null ? null : widget.st.userLocation;
  late String _vehicle = widget.initialVehicle ?? ShippingPricing.suggestFor(widget.listing?.categoryId ?? '').name;
  int _helpers = 0;
  ShippingSchedule _schedule = ShippingSchedule.now;
  Map<String, dynamic>? _quote;
  List<Map<String, dynamic>> _quotes = const [];
  bool _busy = false;

  HarajState get st => widget.st;

  @override
  void dispose() {
    _what.dispose();
    _note.dispose();
    super.dispose();
  }

  void _useQuotes(List<Map<String, dynamic>> list) => setState(() {
        _quotes = list;
        _quote = list.where((q) => q['vehicle'] == _vehicle).firstOrNull ?? list.firstOrNull;
        if (_quote != null) _vehicle = '${_quote!['vehicle']}';
      });

  void _setPoint(bool pickup, GeoPoint point) => setState(() {
        // إعادة تأكيد النقطة نفسها لا تطلب تسعيرًا جديدًا، فيبقى السعر الحالي.
        final old = pickup ? _pickup : _dropoff;
        if (old?.latitude != point.latitude || old?.longitude != point.longitude) _quote = null;
        if (pickup) {
          _pickup = point;
        } else {
          _dropoff = point;
        }
      });

  Future<void> _pick(bool pickup) async {
    final res = await Navigator.push<GeoPoint>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            MapPointPickerPage(st: st, initial: pickup ? _pickup : (_dropoff ?? _pickup), title: pointTitle(_service, pickup)),
      ),
    );
    if (res != null && mounted) _setPoint(pickup, res);
  }

  Future<void> _here(bool pickup) async {
    try {
      final loc = await st.captureLocation();
      if (mounted) _setPoint(pickup, loc);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (!await ensureSignedIn(context, st) || !mounted) return;
    final err = checkRoute(_pickup, _dropoff, _service);
    if (err != null) {
      showAppSnack(context, err, error: true);
      return;
    }
    setState(() => _busy = true);
    late ShippingRequest req;
    final ok = await sendShippingRequest(
      context,
      st,
      () => req = st.createShippingRequest(
        itemTitle: _what.text.trim().isEmpty ? 'نقل أغراض' : _what.text.trim(),
        vehicle: VehicleType.values.firstWhere((v) => v.name == _vehicle, orElse: () => VehicleType.pickup),
        pickup: _pickup,
        dropoff: _dropoff!,
        listing: widget.listing,
        pickupLabel: _pickup!.fullLabel,
        schedule: _schedule,
        helpers: _helpers,
        note: _note.text,
        service: _service,
        push: false,
      ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    showAppSnack(context, 'أُرسل طلبك لأقرب سائق • السعر ${formatSar(req.estimatedCost)} كاش');
    Navigator.pushReplacement(context, stateRoute(st, () => TrackShipmentPage(st, requestId: req.id, title: req.itemTitle)));
  }

  Widget _pointTile(bool pickup) {
    final p = context.palette;
    final point = pickup ? _pickup : _dropoff;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _pick(pickup),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 12, 12),
          child: Row(
            children: [
              RouteDot(end: !pickup, size: 16),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(pointTitle(_service, pickup), style: context.txSub),
                    Text(point?.fullLabel ?? 'اضغط هنا وحدد المكان بدقة على الخريطة',
                        style: context.txStrong.copyWith(color: point == null ? p.muted : null)),
                    if (point?.accuracyMeters != null)
                      Text('دقة التحديد ±${point!.accuracyMeters!.round()} م',
                          style: context.txTiny.copyWith(color: point.accuracyMeters! <= 30 ? p.success : null)),
                  ],
                ),
              ),
              IconButton(
                  tooltip: 'موقعي الحالي',
                  onPressed: () => _here(pickup),
                  icon: Icon(Icons.my_location_rounded, color: p.primary)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _helpersCard(num fee) => Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('عمال تحميل وتنزيل', style: context.txStrong),
                    Text('${formatSar(fee.toDouble())} للعامل', style: context.txSub),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'إنقاص عامل',
                onPressed: _helpers > 0 ? () => setState(() => _helpers--) : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text('$_helpers', style: context.txCard),
              IconButton(
                tooltip: 'إضافة عامل',
                onPressed: _helpers < 4 ? () => setState(() => _helpers++) : null,
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
        ),
      );

  Widget _priceCard(Map<String, dynamic> q) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: p.primary.withValues(alpha: 0.08),
        border: Border.all(color: p.primary.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('سعر التوصيل', style: context.txSub),
          Text(formatSar((q['price'] as num).toDouble()), style: context.txTitle.copyWith(fontSize: 28, color: p.primary)),
          Text(
            q['measured'] == true
                ? 'المسافة ${q['distanceKm']} كم • ${(q['breakdown'] as Map?)?['perKm']} ر.س للكيلو'
                : 'حدد نقطتي الاستلام والتسليم لحساب المسافة الدقيقة',
            style: context.txSub,
          ),
          Text('قد يعدّل السائق السعر بين ${sarText(q['minPrice'])} و${sarText(q['maxPrice'])} بموافقتك', style: context.txSub),
          const SizedBox(height: 8),
          TagChip('الدفع كاش عند الاستلام', icon: Icons.payments_rounded, color: p.success),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _quote;
    final fee = (q?['breakdown'] as Map?)?['helperFee'] as num?;
    return Scaffold(
      appBar: AppBar(title: Text(serviceLabel(_service))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          _pointTile(true),
          _pointTile(false),
          const SectionTitle('نوع السيارة'),
          TransportOffers(
            st: st,
            pickup: _pickup,
            dropoff: _dropoff,
            helpers: _helpers,
            vehicles: kServiceVehicles[_service]!,
            selected: _vehicle,
            onQuotes: _useQuotes,
            onSelect: (v) {
              _vehicle = v;
              _useQuotes(_quotes);
            },
          ),
          const SectionTitle('تفاصيل النقل'),
          TextField(
            controller: _what,
            maxLength: 150,
            decoration: const InputDecoration(
              labelText: 'ما الذي سيتم نقله؟',
              hintText: 'مثال: غرفة نوم وثلاجة',
              prefixIcon: Icon(Icons.inventory_2_outlined),
            ),
          ),
          const SizedBox(height: 8),
          ChoiceWrap(
            label: 'موعد النقل',
            options: {for (final s in ShippingSchedule.values) s.name: s.label},
            value: _schedule.name,
            onChanged: (v) => setState(() => _schedule = ShippingSchedule.values.byName(v)),
          ),
          const SizedBox(height: 8),
          if (fee != null) _helpersCard(fee),
          const SizedBox(height: 8),
          TextField(
            controller: _note,
            minLines: 1,
            maxLines: 3,
            maxLength: 300,
            decoration: const InputDecoration(labelText: 'ملاحظات للسائق (اختياري)', prefixIcon: Icon(Icons.notes_rounded)),
          ),
          const SizedBox(height: 8),
          if (q != null) _priceCard(q),
          const SizedBox(height: 16),
          BusyButton(
            onPressed: q == null ? null : _submit,
            busy: _busy,
            icon: Icons.local_shipping_rounded,
            label: _busy ? 'جاري الإرسال...' : 'اطلب الآن من أقرب سائق',
          ),
        ],
      ),
    );
  }
}
