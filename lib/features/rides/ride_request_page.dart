import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:latlong2/latlong.dart';

import '../../main.dart';
import '../requests_pages.dart' show ensureSignedIn;
import '../track_page.dart';
import '../address_picker.dart';
import '../maps/app_map.dart';
import 'parcel_widgets.dart';
import 'uber_ride_page.dart';

export 'parcel_widgets.dart' show TransportOffers, ServiceSelector, serviceLabel, serviceIcon;

IconData vehicleIcon(String id) => switch (id) {
      'sedan' => Icons.directions_car_rounded,
      'comfort' => Icons.local_taxi_rounded,
      'family' => Icons.airport_shuttle_rounded,
      'pickup' => Icons.local_shipping_outlined,
      'lorry' => Icons.fire_truck_rounded,
      'carCarrier' => Icons.car_repair_rounded,
      _ => Icons.local_shipping_rounded,
    };

/// قسم «مشاوير» في الرئيسية: يفتح خيارين، توصيل مشوار أو توصيل طرد (حسب ما تفعّله الإدارة).
Future<void> showRideChooser(BuildContext context, HarajState st) async {
  final ride = st.enableRides && st.enableShipping;
  final parcel = st.enableParcels && st.enableShipping;
  if (!ride && !parcel) {
    showAppSnack(context, 'خدمة المشاوير متوقفة مؤقتاً', error: true);
    return;
  }
  if (ride != parcel) {
    await Navigator.push(context, stateRoute(st, () => UberRidePage(st, service: ride ? 'ride' : 'parcel')));
    return;
  }
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (ctx) {
      final p = ctx.palette;
      Widget option(String service, String title, String hint) => Expanded(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, stateRoute(st, () => UberRidePage(st, service: service)));
                },
                child: Ink(
                  padding: const EdgeInsets.fromLTRB(10, 16, 10, 14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [p.card, Color.lerp(p.card, p.primaryLight, 0.18)!],
                    ),
                    border: Border.all(color: p.primary.withValues(alpha: 0.4), width: 1.2),
                    boxShadow: [BoxShadow(color: p.primary.withValues(alpha: 0.12), blurRadius: 12, offset: const Offset(0, 5))],
                  ),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [p.primaryLight, p.primary])),
                        child: Icon(serviceIcon(service), color: Colors.white, size: 30),
                      ),
                      const SizedBox(height: 10),
                      Text(title, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: p.ink)),
                      const SizedBox(height: 4),
                      Text(hint, textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12, height: 1.35)),
                    ],
                  ),
                ),
              ),
            ),
          );
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(st.tx('home.rideCategory', 'مشاوير'),
                textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: p.ink)),
            const SizedBox(height: 4),
            Text('السعر بالكيلو تلقائياً • يصل الطلب لأقرب سائق • الدفع كاش',
                textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12.5)),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                option('ride', 'توصيل مشوار', 'سيارة توصلك لوجهتك'),
                const SizedBox(width: 10),
                option('parcel', 'توصيل طرد', 'استلام وتسليم بكود مع صور الطرد'),
              ],
            ),
          ],
        ),
      );
    },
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
  late LatLng _center = widget.initial != null
      ? LatLng(widget.initial!.latitude, widget.initial!.longitude)
      : widget.st.userLocation != null
          ? LatLng(widget.st.userLocation!.latitude, widget.st.userLocation!.longitude)
          : const LatLng(24.7136, 46.6753);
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
    // أولاً من السيرفر (Google Geocoding إن توفر مفتاحها)، ثم من مكتبة الجهاز.
    try {
      final a = await reverseGeocode(widget.st, c).timeout(const Duration(seconds: 7));
      if (a != null) {
        String? clean(String? v) => (v ?? '').trim().isEmpty ? null : v!.trim();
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
        String? clean(String? v) => (v ?? '').trim().isEmpty ? null : v!.trim();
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
      final c = LatLng(loc.latitude, loc.longitude);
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
    final c = LatLng(pt.latitude, pt.longitude);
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
          // البحث عن مكان بالاسم ثم ضبط الدبوس.
          if (widget.st.shows('maps.search'))
            Positioned(
              top: 10,
              left: 12,
              right: 64,
              child: MapSearchBar(
                st: widget.st,
                near: () => _center,
                onPick: (r) {
                  _map.move(r.point, 17);
                  _moved(r.point);
                },
              ),
            ),
          PositionedDirectional(
            top: 12,
            end: 12,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              FloatingActionButton.small(
                heroTag: 'my-loc',
                tooltip: 'موقعي الحالي',
                onPressed: _myLocation,
                child: const Icon(Icons.my_location_rounded),
              ),
              const SizedBox(height: 8),
              MapLayerToggle(st: widget.st),
            ]),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: SafeArea(
              child: Card(
                elevation: 10,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.place_rounded, color: p.primary),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _resolving ? 'جاري تحديد العنوان...' : (_resolved?.fullLabel ?? 'حرّك الخريطة لاختيار النقطة'),
                                  style: TextStyle(fontWeight: FontWeight.w800, color: p.ink),
                                ),
                                Text(
                                  'كبّر الخريطة وضع الدبوس على المكان بالضبط (المدخل أو البوابة)',
                                  style: TextStyle(color: p.muted, fontSize: 11.5),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: () => Navigator.pop(context, _current()),
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('تأكيد هذه النقطة'),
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

/// طلب سيارة: مشوار أو توصيل طرد أو نقل عفش. الاستلام والتسليم على الخريطة،
/// والسعر يحسبه السيرفر بالكيلو، ويُرسل الطلب لأقرب سائق متصل، والدفع كاش عند الاستلام.
class RideRequestPage extends StatefulWidget {
  final HarajState st;
  final ListingItem? listing;
  final String initialService;
  final String? initialVehicle;
  const RideRequestPage(this.st, {super.key, this.listing, this.initialService = '', this.initialVehicle});

  @override
  State<RideRequestPage> createState() => _RideRequestPageState();
}

class _RideRequestPageState extends State<RideRequestPage> {
  late final _what = TextEditingController(text: widget.listing?.title ?? '');
  final _note = TextEditingController();
  // الطرد
  final _contents = TextEditingController();
  final _value = TextEditingController();
  final _recipientName = TextEditingController();
  final _recipientPhone = TextEditingController();
  List<String> _parcelPhotos = const [];
  String _parcelCategory = 'other';
  String _parcelSize = 'small';
  bool _fragile = false;
  bool _declared = false;
  Map<String, String> _categories = kParcelCategories;
  Map<String, String> _sizes = kParcelSizes;
  Map<String, List<String>> _serviceVehicles = kServiceVehicles;

  GeoPoint? _pickup;
  GeoPoint? _dropoff;
  late String _service = widget.listing != null
      ? 'transport'
      : (kRideServices.contains(widget.initialService) ? widget.initialService : 'ride');
  late String _vehicle = widget.initialVehicle ??
      (widget.listing == null
          ? kServiceVehicles[_service]!.first
          : ShippingPricing.suggestFor(widget.listing!.categoryId).name);
  int _helpers = 0;
  ShippingSchedule _schedule = ShippingSchedule.now;
  List<Map<String, dynamic>> _vehicles = const [];
  double _helperFee = ShippingPricing.helperFee;
  Map<String, dynamic>? _quote;
  bool _quoting = false;
  bool _busy = false;
  int _quoteSeq = 0;

  HarajState get st => widget.st;

  List<Map<String, dynamic>> get _shown {
    final allowed = _serviceVehicles[_service] ?? const <String>[];
    return [for (final v in _vehicles) if (allowed.contains(v['id'])) v];
  }

  @override
  void initState() {
    super.initState();
    final listing = widget.listing;
    if (listing?.location != null) {
      // شراء إعلان: الاستلام من موقع البائع والتسليم إلى موقعي.
      _pickup = listing!.location;
      _dropoff = st.userLocation;
    } else {
      _pickup = st.userLocation;
    }
    _loadPricing();
  }

  @override
  void dispose() {
    for (final c in [_what, _note, _contents, _value, _recipientName, _recipientPhone]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fixVehicle() {
    final shown = _shown;
    if (shown.isNotEmpty && !shown.any((v) => v['id'] == _vehicle)) _vehicle = shown.first['id'].toString();
    if (_service != 'transport') _helpers = 0;
  }

  Future<void> _loadPricing() async {
    try {
      final d = await st.api.get('/api/rides/pricing');
      final list = (d['vehicles'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      final services = <String, List<String>>{};
      for (final x in (d['services'] as List? ?? const []).whereType<Map>()) {
        services[x['id'].toString()] = [for (final v in (x['vehicles'] as List? ?? const [])) v.toString()];
      }
      Map<String, String> pairs(Object? raw) => {
            for (final x in (raw as List? ?? const []).whereType<Map>()) x['id'].toString(): x['label'].toString(),
          };
      if (!mounted) return;
      setState(() {
        _vehicles = list;
        _helperFee = (d['helperFee'] as num?)?.toDouble() ?? _helperFee;
        if (services.isNotEmpty) _serviceVehicles = {...kServiceVehicles, ...services};
        final cats = pairs(d['parcelCategories']);
        final sizes = pairs(d['parcelSizes']);
        if (cats.isNotEmpty) _categories = cats;
        if (sizes.isNotEmpty) _sizes = sizes;
        _fixVehicle();
      });
    } catch (_) {
      if (!mounted) return;
      // بدون اتصال: نعرض الأنواع المعروفة بالأسعار الافتراضية.
      setState(() {
        _vehicles = [
          for (final v in VehicleType.values)
            {'id': v.name, 'label': v.info.name, 'hint': v.info.fits, 'base': v.info.baseFare, 'perKm': v.info.perKm},
        ];
        _fixVehicle();
      });
    }
    _requote();
  }

  void _setService(String s) {
    if (s == _service) return;
    setState(() {
      _service = s;
      _fixVehicle();
    });
    _requote();
  }

  Future<void> _requote() async {
    final seq = ++_quoteSeq;
    setState(() => _quoting = true);
    try {
      final d = await st.api.post('/api/rides/quote', {
        'vehicle': _vehicle,
        'helpers': _helpers,
        if (_pickup != null) 'pickup': _pickup!.toJson(),
        if (_dropoff != null) 'dropoff': _dropoff!.toJson(),
      });
      if (!mounted || seq != _quoteSeq) return;
      setState(() => _quote = d['quote'] is Map ? Map<String, dynamic>.from(d['quote'] as Map) : null);
    } catch (_) {
      if (!mounted || seq != _quoteSeq) return;
      setState(() => _quote = null);
    } finally {
      if (mounted && seq == _quoteSeq) setState(() => _quoting = false);
    }
  }

  Future<void> _pick(bool pickup) async {
    final res = await Navigator.push<GeoPoint>(
      context,
      MaterialPageRoute(
        builder: (_) => MapPointPickerPage(
          st: st,
          initial: pickup ? _pickup : (_dropoff ?? _pickup),
          title: switch (_service) {
            'ride' => pickup ? 'موقع الالتقاء' : 'موقع الذهاب',
            'parcel' => pickup ? 'موقع استلام الطرد' : 'موقع تسليم الطرد',
            _ => pickup ? 'موقع الاستلام' : 'موقع التوصيل',
          },
        ),
      ),
    );
    if (res == null || !mounted) return;
    setState(() {
      if (pickup) {
        _pickup = res;
      } else {
        _dropoff = res;
      }
    });
    _requote();
  }

  Future<void> _here(bool pickup) async {
    try {
      final loc = await st.captureLocation();
      if (!mounted) return;
      setState(() {
        if (pickup) {
          _pickup = loc;
        } else {
          _dropoff = loc;
        }
      });
      _requote();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  /// يتحقق من بيانات الطرد ويعيدها، أو يعرض الخطأ ويعيد null.
  Map<String, dynamic>? _parcelData() {
    String? err;
    final phone = normalizeDigits(_recipientPhone.text).replaceAll(RegExp(r'[^\d+]'), '');
    if (_parcelPhotos.isEmpty) {
      err = 'أضف صورة واحدة على الأقل للطرد';
    } else if (_contents.text.trim().length < 3) {
      err = 'اكتب ما بداخل الطرد بوضوح';
    } else if (_recipientName.text.trim().length < 2) {
      err = 'اكتب اسم المستلم';
    } else if (!RegExp(r'^\+?\d{7,15}$').hasMatch(phone)) {
      err = 'رقم جوال المستلم غير صحيح';
    } else if (!_declared) {
      err = 'أقرّ بأن الطرد لا يحتوي على ممنوعات';
    }
    if (err != null) {
      showAppSnack(context, err, error: true);
      return null;
    }
    return {
      'contents': _contents.text.trim(),
      'category': _parcelCategory,
      'size': _parcelSize,
      'fragile': _fragile,
      'declaredValue': double.tryParse(normalizeDigits(_value.text).trim()) ?? 0,
      'photos': _parcelPhotos,
      'recipientName': _recipientName.text.trim(),
      'recipientPhone': phone,
      'declared': true,
    };
  }

  Future<void> _submit() async {
    if (!await ensureSignedIn(context, st)) return;
    if (!mounted) return;
    if (_pickup == null || _dropoff == null) {
      showAppSnack(
        context,
        _service == 'ride' ? 'حدد موقع الالتقاء وموقع الذهاب بدقة' : 'حدد موقع الاستلام وموقع التوصيل بدقة',
        error: true,
      );
      return;
    }
    if (_pickup!.distanceTo(_dropoff!) < 50) {
      showAppSnack(context, 'الموقعان متطابقان تقريباً. حدد الوجهة بدقة على الخريطة', error: true);
      return;
    }
    Map<String, dynamic>? parcel;
    if (_service == 'parcel') {
      parcel = _parcelData();
      if (parcel == null) return;
    }
    setState(() => _busy = true);
    try {
      final vehicle = VehicleType.values.firstWhere((v) => v.name == _vehicle, orElse: () => VehicleType.pickup);
      final contents = _contents.text.trim();
      final title = switch (_service) {
        'parcel' => 'طرد: ${contents.length > 60 ? contents.substring(0, 60) : contents}',
        'ride' => _what.text.trim().isEmpty ? 'مشوار' : _what.text.trim(),
        _ => _what.text.trim().isEmpty ? 'نقل أغراض' : _what.text.trim(),
      };
      final req = st.createShippingRequest(
        itemTitle: title,
        vehicle: vehicle,
        pickup: _pickup,
        dropoff: _dropoff!,
        listing: widget.listing,
        pickupLabel: _pickup!.fullLabel,
        schedule: _schedule,
        helpers: _helpers,
        note: _note.text,
        service: _service,
        parcel: parcel,
        push: false,
      );
      await st.confirmShippingRequest(req);
      if (!mounted) return;
      showAppSnack(context, 'أُرسل طلبك لأقرب سائق • السعر ${formatSar(req.estimatedCost)} كاش');
      Navigator.pushReplacement(
        context,
        stateRoute(st, () => TrackShipmentPage(st, requestId: req.id, title: req.itemTitle)),
      );
    } on AppValidationException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _pointTile(bool pickup) {
    final p = context.palette;
    final point = pickup ? _pickup : _dropoff;
    final color = pickup ? p.success : p.danger;
    // المشوار: موقع الالتقاء وموقع الذهاب. التوصيل: موقع الاستلام وموقع التوصيل.
    final title = switch (_service) {
      'ride' => pickup ? 'موقع الالتقاء' : 'موقع الذهاب',
      'parcel' => pickup ? 'موقع استلام الطرد' : 'موقع تسليم الطرد',
      _ => pickup ? 'موقع الاستلام' : 'موقع التوصيل',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        child: Row(
          children: [
            Icon(pickup ? Icons.trip_origin_rounded : Icons.location_on_rounded, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w800)),
                  Text(point?.fullLabel ?? 'اضغط الخريطة وحدد المكان بدقة',
                      style: TextStyle(fontWeight: FontWeight.w800, color: point == null ? p.muted : p.ink)),
                  if (point != null && point.accuracyMeters != null)
                    Text('دقة التحديد ±${point.accuracyMeters!.round()} م',
                        style: TextStyle(color: point.accuracyMeters! <= 30 ? p.success : p.gold, fontSize: 11)),
                ],
              ),
            ),
            IconButton(tooltip: 'موقعي الحالي', onPressed: () => _here(pickup), icon: const Icon(Icons.my_location_rounded)),
            IconButton.filledTonal(
              tooltip: 'اختيار من الخريطة',
              onPressed: () => _pick(pickup),
              icon: const Icon(Icons.map_rounded),
            ),
          ],
        ),
      ),
    );
  }

  Widget _parcelForm() {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: p.primary.withValues(alpha: 0.06),
            border: Border.all(color: p.primary.withValues(alpha: 0.3)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.verified_user_rounded, color: p.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'بعد الإرسال يظهر لك كودان: كود الاستلام تعطيه للسائق عند استلامه الطرد منك، '
                  'وكود التسليم ترسله للمستلم ليعطيه للسائق بعد أن يتأكد من الطرد. السائق يصوّر الطرد قبل التوصيل وبعده.',
                  style: TextStyle(color: p.ink, fontSize: 12.5, height: 1.45),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        PhotoUploadStrip(
          st: st,
          label: 'صور الطرد (إجباري)',
          onChanged: (v) => setState(() => _parcelPhotos = v),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _contents,
          maxLines: 2,
          maxLength: 300,
          decoration: const InputDecoration(
            labelText: 'ماذا يوجد داخل الطرد؟ (إفصاح إجباري)',
            hintText: 'مثال: ملابس وعطر مغلّف',
            prefixIcon: Icon(Icons.fact_check_outlined),
          ),
        ),
        Text('نوع المحتوى', style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final e in _categories.entries)
              ChoiceChip(label: Text(e.value), selected: _parcelCategory == e.key, onSelected: (_) => setState(() => _parcelCategory = e.key)),
          ],
        ),
        const SizedBox(height: 10),
        Text('حجم الطرد', style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final e in _sizes.entries)
              ChoiceChip(label: Text(e.value), selected: _parcelSize == e.key, onSelected: (_) => setState(() => _parcelSize = e.key)),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _fragile,
          onChanged: (v) => setState(() => _fragile = v),
          secondary: const Icon(Icons.warning_amber_rounded),
          title: const Text('قابل للكسر'),
          subtitle: const Text('ينبه السائق للتعامل بحذر'),
        ),
        TextField(
          controller: _value,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'القيمة التقريبية بالريال (اختياري)',
            prefixIcon: Icon(Icons.payments_outlined),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _recipientName,
          decoration: const InputDecoration(labelText: 'اسم المستلم', prefixIcon: Icon(Icons.person_outline_rounded)),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _recipientPhone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'جوال المستلم', prefixIcon: Icon(Icons.phone_iphone_rounded)),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _declared,
          onChanged: (v) => setState(() => _declared = v == true),
          title: const Text('أقرّ بأن المحتوى المذكور صحيح، وأن الطرد لا يحتوي على ممنوعات أو مواد خطرة'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = _quote;
    final shown = _shown;
    return Scaffold(
      appBar: AppBar(title: Text(widget.listing != null ? 'نقل «${widget.listing!.title}»' : serviceLabel(_service))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          if (widget.listing == null) ...[
            // من قسم «مشاوير»: توصيل مشوار أو توصيل طرد (النقل الثقيل يُطلب من إعلانات العفش والسيارات).
            ServiceSelector(
              selected: _service,
              onChanged: _setService,
              services: _service == 'transport' ? kRideServices : const ['ride', 'parcel'],
            ),
            const SizedBox(height: 6),
            Text(serviceHint(_service), textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12.5)),
            const SizedBox(height: 8),
          ],
          _pointTile(true),
          _pointTile(false),
          const SizedBox(height: 10),
          Text('نوع السيارة', style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
          const SizedBox(height: 8),
          SizedBox(
            height: 132,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: shown.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final v = shown[i];
                final id = v['id'].toString();
                final on = id == _vehicle;
                return InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    setState(() => _vehicle = id);
                    _requote();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 140,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: on ? p.primary.withValues(alpha: 0.1) : p.card,
                      border: Border.all(color: on ? p.primary : p.border, width: on ? 1.8 : 1),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(vehicleIcon(id), color: on ? p.primary : p.muted, size: 28),
                        const SizedBox(height: 4),
                        Text('${v['label']}', style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
                        Expanded(
                          child: Text('${v['hint'] ?? ''}',
                              maxLines: 3,
                              overflow: TextOverflow.fade,
                              style: TextStyle(color: p.muted, fontSize: 11, height: 1.3)),
                        ),
                        Text('${v['perKm']} ر.س/كم',
                            style: TextStyle(color: p.gold, fontWeight: FontWeight.w800, fontSize: 12)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          if (_service == 'parcel')
            _parcelForm()
          else
            TextField(
              controller: _what,
              decoration: InputDecoration(
                labelText: _service == 'ride' ? 'وصف المشوار (اختياري)' : 'ما الذي سيتم نقله؟',
                hintText: _service == 'ride' ? 'مثال: مشوار للمطار' : 'مثال: غرفة نوم وثلاجة',
                prefixIcon: Icon(_service == 'ride' ? Icons.route_rounded : Icons.inventory_2_outlined),
              ),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final s in ShippingSchedule.values)
                ChoiceChip(label: Text(s.label), selected: _schedule == s, onSelected: (_) => setState(() => _schedule = s)),
            ],
          ),
          if (_service == 'transport')
            Card(
              child: ListTile(
                leading: const Icon(Icons.groups_2_outlined),
                title: const Text('عمال تحميل وتنزيل'),
                subtitle: Text('${formatSar(_helperFee)} للعامل'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: _helpers > 0
                          ? () {
                              setState(() => _helpers--);
                              _requote();
                            }
                          : null,
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    Text('$_helpers', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    IconButton(
                      onPressed: _helpers < 4
                          ? () {
                              setState(() => _helpers++);
                              _requote();
                            }
                          : null,
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
              ),
            ),
          TextField(
            controller: _note,
            maxLines: 2,
            maxLength: 300,
            decoration: const InputDecoration(labelText: 'ملاحظات للسائق (اختياري)'),
          ),
          // السعر من السيرفر.
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(colors: [p.primaryDark, p.primary]),
              boxShadow: [BoxShadow(color: p.primary.withValues(alpha: 0.3), blurRadius: 14, offset: const Offset(0, 6))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.receipt_long_rounded, color: Colors.white),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(_service == 'parcel' ? 'سعر التوصيل' : 'سعر المشوار',
                            style: const TextStyle(color: Colors.white70))),
                    if (_quoting) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
                  ],
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(q == null ? '—' : formatSar((q['price'] as num).toDouble()),
                      style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900)),
                ),
                if (q != null) ...[
                  Text(
                    q['measured'] == true
                        ? 'المسافة ${q['distanceKm']} كم • ${(q['breakdown'] as Map?)?['perKm']} ر.س للكيلو'
                        : 'حدد نقطتي الاستلام والتسليم لحساب المسافة الدقيقة',
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                  ),
                  Text('قد يعدّل السائق السعر بين ${q['minPrice']} و${q['maxPrice']} ر.س بموافقتك',
                      style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ],
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(20)),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.payments_rounded, color: Colors.white, size: 18),
                      SizedBox(width: 6),
                      Flexible(
                        child: Text('الدفع كاش عند الاستلام',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: _busy ? null : _submit,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Icon(serviceIcon(_service)),
            label: Text(_busy ? 'جاري الإرسال...' : 'اطلب الآن من أقرب سائق'),
          ),
        ],
      ),
    );
  }
}
