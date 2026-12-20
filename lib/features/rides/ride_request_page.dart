import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:latlong2/latlong.dart';

import '../../main.dart';
import '../requests_pages.dart' show ensureSignedIn;
import '../track_page.dart';

IconData vehicleIcon(String id) => switch (id) {
      'sedan' => Icons.directions_car_rounded,
      'pickup' => Icons.local_shipping_outlined,
      'lorry' => Icons.fire_truck_rounded,
      'carCarrier' => Icons.car_repair_rounded,
      _ => Icons.local_shipping_rounded,
    };

/// بطاقة «اطلب سيارة» في الصفحة الرئيسية.
class RideRequestEntry extends StatelessWidget {
  final HarajState st;
  const RideRequestEntry({super.key, required this.st});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => Navigator.push(context, stateRoute(st, () => RideRequestPage(st))),
          child: Ink(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(colors: [p.card, Color.lerp(p.card, p.gold, 0.12)!]),
              border: Border.all(color: p.gold.withValues(alpha: 0.55), width: 1.2),
              boxShadow: [BoxShadow(color: p.gold.withValues(alpha: 0.18), blurRadius: 14, offset: const Offset(0, 5))],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(colors: [p.primaryLight, p.primary]),
                    boxShadow: [BoxShadow(color: p.primary.withValues(alpha: 0.35), blurRadius: 10)],
                  ),
                  child: const Icon(Icons.local_taxi_rounded, color: Colors.white, size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(st.tx('home.rideTitle', 'اطلب سيارة'),
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: p.ink)),
                      Text(st.tx('home.rideSubtitle', 'حدد الاستلام والتسليم، والسعر بالكيلو تلقائياً • الدفع كاش'),
                          style: TextStyle(color: p.muted, fontSize: 12)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_left_rounded, color: p.gold),
              ],
            ),
          ),
        ),
      ),
    );
  }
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
    _center = c;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _resolve);
  }

  Future<void> _resolve() async {
    final c = _center;
    if (!mounted) return;
    setState(() => _resolving = true);
    var point = GeoPoint(latitude: c.latitude, longitude: c.longitude);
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
    if (!mounted || c != _center) return;
    setState(() {
      _resolved = point;
      _resolving = false;
    });
  }

  Future<void> _myLocation() async {
    try {
      final loc = await widget.st.captureLocation();
      final c = LatLng(loc.latitude, loc.longitude);
      _map.move(c, 16);
      _moved(c);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: 15,
              onPositionChanged: (camera, hasGesture) => _moved(camera.center),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'sa.haraj.haraj_saudi_app',
              ),
              const RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap')]),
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
          PositionedDirectional(
            top: 12,
            end: 12,
            child: FloatingActionButton.small(
              heroTag: 'my-loc',
              onPressed: _myLocation,
              child: const Icon(Icons.my_location_rounded),
            ),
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
                            child: Text(
                              _resolving ? 'جاري تحديد العنوان...' : (_resolved?.label ?? 'حرّك الخريطة لاختيار النقطة'),
                              style: TextStyle(fontWeight: FontWeight.w800, color: p.ink),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: () => Navigator.pop(
                          context,
                          _resolved ?? GeoPoint(latitude: _center.latitude, longitude: _center.longitude),
                        ),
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

/// طلب سيارة: الاستلام والتسليم على الخريطة، نوع السيارة، والسعر يحسبه السيرفر بالكيلو.
/// يُرسل الطلب لأقرب سائق متصل، والدفع كاش عند الاستلام.
class RideRequestPage extends StatefulWidget {
  final HarajState st;
  final ListingItem? listing;
  const RideRequestPage(this.st, {super.key, this.listing});

  @override
  State<RideRequestPage> createState() => _RideRequestPageState();
}

class _RideRequestPageState extends State<RideRequestPage> {
  late final _what = TextEditingController(text: widget.listing?.title ?? '');
  final _note = TextEditingController();
  GeoPoint? _pickup;
  GeoPoint? _dropoff;
  late String _vehicle = widget.listing == null ? 'sedan' : ShippingPricing.suggestFor(widget.listing!.categoryId).name;
  int _helpers = 0;
  ShippingSchedule _schedule = ShippingSchedule.now;
  List<Map<String, dynamic>> _vehicles = const [];
  double _helperFee = ShippingPricing.helperFee;
  Map<String, dynamic>? _quote;
  bool _quoting = false;
  bool _busy = false;
  int _quoteSeq = 0;

  HarajState get st => widget.st;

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
    _what.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _loadPricing() async {
    try {
      final d = await st.api.get('/api/rides/pricing');
      final list = (d['vehicles'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      if (!mounted) return;
      setState(() {
        _vehicles = list;
        _helperFee = (d['helperFee'] as num?)?.toDouble() ?? _helperFee;
        if (list.isNotEmpty && !list.any((v) => v['id'] == _vehicle)) _vehicle = list.first['id'].toString();
      });
    } catch (_) {
      if (!mounted) return;
      // بدون اتصال: نعرض الأنواع المعروفة بالأسعار الافتراضية.
      setState(() => _vehicles = [
            for (final v in VehicleType.values)
              {'id': v.name, 'label': v.info.name, 'hint': v.info.fits, 'base': v.info.baseFare, 'perKm': v.info.perKm},
          ]);
    }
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
          title: pickup ? 'موقع الاستلام' : 'موقع التسليم',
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

  Future<void> _submit() async {
    if (!await ensureSignedIn(context, st)) return;
    if (!mounted) return;
    if (_pickup == null || _dropoff == null) {
      showAppSnack(context, 'حدد موقع الاستلام وموقع التسليم', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final vehicle = VehicleType.values.firstWhere((v) => v.name == _vehicle, orElse: () => VehicleType.pickup);
      final req = st.createShippingRequest(
        itemTitle: _what.text.trim().isEmpty ? 'مشوار' : _what.text.trim(),
        vehicle: vehicle,
        pickup: _pickup,
        dropoff: _dropoff!,
        listing: widget.listing,
        pickupLabel: _pickup!.label,
        schedule: _schedule,
        helpers: _helpers,
        note: _note.text,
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
                  Text(pickup ? 'الاستلام من' : 'التسليم إلى', style: TextStyle(color: p.muted, fontSize: 12)),
                  Text(point?.label ?? 'لم يُحدد بعد',
                      style: TextStyle(fontWeight: FontWeight.w800, color: point == null ? p.muted : p.ink)),
                ],
              ),
            ),
            IconButton(tooltip: 'موقعي الحالي', onPressed: () => _here(pickup), icon: const Icon(Icons.my_location_rounded)),
            FilledButton.tonalIcon(
              onPressed: () => _pick(pickup),
              icon: const Icon(Icons.map_rounded, size: 18),
              label: const Text('الخريطة'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = _quote;
    return Scaffold(
      appBar: AppBar(title: const Text('اطلب سيارة')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          _pointTile(true),
          _pointTile(false),
          const SizedBox(height: 10),
          Text('نوع السيارة', style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
          const SizedBox(height: 8),
          SizedBox(
            height: 118,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _vehicles.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final v = _vehicles[i];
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
                    width: 128,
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
                        Text('${v['hint'] ?? ''}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.muted, fontSize: 10.5)),
                        const Spacer(),
                        Text('${v['perKm']} ر.س/كم',
                            style: TextStyle(color: p.gold, fontWeight: FontWeight.w800, fontSize: 11.5)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _what,
            decoration: const InputDecoration(
              labelText: 'وصف المشوار أو الحمولة (اختياري)',
              hintText: 'مثال: توصيل ثلاجة، أو مشوار للمطار',
              prefixIcon: Icon(Icons.inventory_2_outlined),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final s in ShippingSchedule.values)
                ChoiceChip(label: Text(s.label), selected: _schedule == s, onSelected: (_) => setState(() => _schedule = s)),
            ],
          ),
          if (_vehicle != 'sedan')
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
                    const Expanded(child: Text('سعر المشوار', style: TextStyle(color: Colors.white70))),
                    if (_quoting) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(q == null ? '—' : formatSar((q['price'] as num).toDouble()),
                    style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900)),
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
                      Text('الدفع كاش عند الاستلام', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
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
                : const Icon(Icons.local_taxi_rounded),
            label: Text(_busy ? 'جاري الإرسال...' : 'اطلب الآن من أقرب سائق'),
          ),
        ],
      ),
    );
  }
}
