import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../main.dart';
import '../requests_pages.dart' show ensureSignedIn;
import '../track_page.dart';
import '../maps/app_map.dart';
import 'parcel_widgets.dart';
import 'ride_request_page.dart' show MapPointPickerPage, vehicleIcon;

/// مسار القيادة الحقيقي بين نقطتين (OSRM)، ومع تعذّره خط مستقيم.
class RoutePath {
  final List<LatLng> points;
  final double km;
  final int minutes;
  final bool real;
  const RoutePath(this.points, this.km, this.minutes, this.real);

  static Future<RoutePath> fetch(LatLng a, LatLng b) async {
    final straightKm = const Distance().as(LengthUnit.Meter, a, b) / 1000;
    final fallback = RoutePath([a, b], straightKm * 1.25, math.max(1, (straightKm * 1.25 / 32 * 60).round()), false);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final uri = Uri.parse('https://router.project-osrm.org/route/v1/driving/'
          '${a.longitude},${a.latitude};${b.longitude},${b.latitude}?overview=full&geometries=geojson');
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 6));
      req.headers.set(HttpHeaders.userAgentHeader, 'haraj-saudi-app');
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return fallback;
      final body = jsonDecode(await res.transform(utf8.decoder).join()) as Map;
      final route = (body['routes'] as List?)?.firstOrNull;
      if (route is! Map) return fallback;
      final coords = ((route['geometry'] as Map?)?['coordinates'] as List? ?? const [])
          .whereType<List>()
          .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
          .toList();
      if (coords.length < 2) return fallback;
      return RoutePath(
        coords,
        ((route['distance'] as num?) ?? 0) / 1000,
        math.max(1, (((route['duration'] as num?) ?? 60) / 60).round()),
        true,
      );
    } catch (_) {
      return fallback;
    } finally {
      client.close(force: true);
    }
  }
}

const _recentKey = 'ride.recentDestinations.v1';

Future<List<GeoPoint>> loadRecentDestinations() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_recentKey);
    if (raw == null) return const [];
    return (jsonDecode(raw) as List).map(GeoPoint.fromJson).whereType<GeoPoint>().toList();
  } catch (_) {
    return const [];
  }
}

Future<void> saveRecentDestination(GeoPoint g) async {
  try {
    final list = [...await loadRecentDestinations()]..removeWhere((x) => x.distanceTo(g) < 120);
    list.insert(0, g);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_recentKey, jsonEncode([for (final x in list.take(6)) x.toJson()]));
  } catch (_) {}
}

/// طلب مشوار أو توصيل طرد بأسلوب أوبر: خريطة كاملة، المسار الحقيقي،
/// خيارات السيارات بأسعارها ووقت الوصول، ثم البحث عن كابتن والمتابعة المباشرة.
class UberRidePage extends StatefulWidget {
  final HarajState st;
  final String service; // ride | parcel
  const UberRidePage(this.st, {super.key, this.service = 'ride'});

  @override
  State<UberRidePage> createState() => _UberRidePageState();
}

class _UberRidePageState extends State<UberRidePage> {
  final _map = MapController();
  final _sheet = DraggableScrollableController();
  /// ارتفاع اللوح السفلي الحالي (لتبقى أزرار الخريطة فوقه دائماً).
  final _sheetExtent = ValueNotifier<double>(0.34);
  bool _mapReady = false;
  late String _service = widget.service == 'parcel' ? 'parcel' : 'ride';
  GeoPoint? _pickup;
  GeoPoint? _dropoff;
  RoutePath? _route;
  bool _routing = false;
  List<Map<String, dynamic>> _quotes = const [];
  bool _quoting = false;
  int _seq = 0;
  String? _vehicle;
  ShippingSchedule _schedule = ShippingSchedule.now;
  String _note = '';
  Map<String, dynamic>? _parcel;
  List<GeoPoint> _recent = const [];
  bool _busy = false;

  HarajState get st => widget.st;
  bool get _isParcel => _service == 'parcel';

  @override
  void initState() {
    super.initState();
    _pickup = st.userLocation;
    if (_pickup == null) unawaited(_locateMe(silent: true));
    loadRecentDestinations().then((v) {
      if (mounted) setState(() => _recent = v);
    });
    _requote();
  }

  @override
  void dispose() {
    _sheet.dispose();
    _sheetExtent.dispose();
    super.dispose();
  }

  LatLng? _ll(GeoPoint? g) => g == null ? null : LatLng(g.latitude, g.longitude);

  Future<void> _locateMe({bool silent = false}) async {
    try {
      final loc = await st.captureLocation();
      if (!mounted) return;
      setState(() => _pickup = loc);
      _afterPoints();
    } catch (e) {
      if (mounted && !silent) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  void _afterPoints() {
    _requote();
    _loadRoute();
    _fit();
  }

  void _fit() {
    if (!_mapReady) return;
    final pts = <LatLng>[
      ...?_route?.points,
      if (_ll(_pickup) != null) _ll(_pickup)!,
      if (_ll(_dropoff) != null) _ll(_dropoff)!,
    ];
    try {
      if (pts.length >= 2) {
        _map.fitCamera(CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(pts),
          padding: EdgeInsets.fromLTRB(50, 210, 50, MediaQuery.of(context).size.height * 0.5),
          maxZoom: 16,
        ));
      } else if (pts.length == 1) {
        _map.move(pts.first, 15);
      }
    } catch (_) {}
  }

  Future<void> _loadRoute() async {
    final a = _ll(_pickup);
    final b = _ll(_dropoff);
    if (a == null || b == null) {
      setState(() => _route = null);
      return;
    }
    setState(() => _routing = true);
    final r = await RoutePath.fetch(a, b);
    if (!mounted || _ll(_pickup) != a || _ll(_dropoff) != b) return;
    setState(() {
      _route = r;
      _routing = false;
    });
    _fit();
  }

  Future<void> _requote() async {
    final seq = ++_seq;
    setState(() => _quoting = true);
    try {
      final d = await st.api.post('/api/rides/quotes', {
        'vehicles': kServiceVehicles[_service],
        if (_pickup != null) 'pickup': _pickup!.toJson(),
        if (_dropoff != null) 'dropoff': _dropoff!.toJson(),
      });
      if (!mounted || seq != _seq) return;
      final list = (d['quotes'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      setState(() {
        _quotes = list;
        if (list.isNotEmpty && !list.any((q) => q['vehicle'] == _vehicle)) _vehicle = list.first['vehicle'].toString();
      });
    } catch (_) {
      if (!mounted || seq != _seq) return;
      setState(() => _quotes = const []);
    } finally {
      if (mounted && seq == _seq) setState(() => _quoting = false);
    }
  }

  String get _pickupTitle => _isParcel ? 'موقع استلام الطرد' : 'موقع الالتقاء';
  String get _dropoffTitle => _isParcel ? 'موقع تسليم الطرد' : 'إلى أين؟';

  Future<void> _pick(bool pickup) async {
    final res = await Navigator.push<GeoPoint>(
      context,
      MaterialPageRoute(
        builder: (_) => MapPointPickerPage(
          st: st,
          initial: pickup ? _pickup : (_dropoff ?? _pickup),
          title: pickup ? _pickupTitle : (_isParcel ? 'موقع تسليم الطرد' : 'موقع الذهاب'),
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
    _afterPoints();
    if (!pickup) {
      if (_sheet.isAttached) {
        unawaited(_sheet.animateTo(0.42, duration: const Duration(milliseconds: 300), curve: Curves.easeOut));
      }
    }
  }

  void _useRecent(GeoPoint g) {
    setState(() => _dropoff = g);
    _afterPoints();
  }

  void _swap() {
    if (_pickup == null || _dropoff == null) return;
    setState(() {
      final t = _pickup;
      _pickup = _dropoff;
      _dropoff = t;
    });
    _afterPoints();
  }

  Map<String, dynamic>? get _selected {
    for (final q in _quotes) {
      if (q['vehicle'] == _vehicle) return q;
    }
    return null;
  }

  Future<void> _editNote() async {
    final ctrl = TextEditingController(text: _note);
    final v = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('ملاحظة للكابتن', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              autofocus: true,
              maxLines: 3,
              maxLength: 300,
              decoration: const InputDecoration(hintText: 'مثال: أنا عند البوابة الشمالية'),
            ),
            FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (v != null && mounted) setState(() => _note = v);
  }

  Future<void> _editParcel() async {
    final res = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (_) => ParcelDetailsPage(st: st, initial: _parcel)),
    );
    if (res != null && mounted) setState(() => _parcel = res);
  }

  Future<void> _submit() async {
    if (!await ensureSignedIn(context, st)) return;
    if (!mounted) return;
    if (_pickup == null || _dropoff == null) {
      showAppSnack(context, _isParcel ? 'حدد موقع الاستلام وموقع التوصيل بدقة' : 'حدد موقع الالتقاء وموقع الذهاب بدقة',
          error: true);
      return;
    }
    if (_pickup!.distanceTo(_dropoff!) < 50) {
      showAppSnack(context, 'الموقعان متطابقان تقريباً. حدد الوجهة بدقة على الخريطة', error: true);
      return;
    }
    if (_isParcel && _parcel == null) {
      await _editParcel();
      if (_parcel == null || !mounted) return;
    }
    final q = _selected;
    setState(() => _busy = true);
    try {
      final vehicle = VehicleType.values.firstWhere((v) => v.name == _vehicle, orElse: () => VehicleType.sedan);
      final contents = (_parcel?['contents'] ?? '').toString();
      final req = st.createShippingRequest(
        itemTitle: _isParcel
            ? 'طرد: ${contents.length > 60 ? contents.substring(0, 60) : contents}'
            : 'مشوار ${q?['label'] ?? ''} إلى ${_dropoff!.label}',
        vehicle: vehicle,
        pickup: _pickup,
        dropoff: _dropoff!,
        pickupLabel: _pickup!.fullLabel,
        schedule: _schedule,
        note: _note,
        service: _service,
        parcel: _parcel,
        push: false,
      );
      await st.confirmShippingRequest(req);
      unawaited(saveRecentDestination(_dropoff!));
      if (!mounted) return;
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

  // ───────────────────────── الواجهة ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = _ll(_pickup);
    final b = _ll(_dropoff);
    final route = _route;
    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: a ?? const LatLng(24.7136, 46.6753),
              initialZoom: 14,
              onMapReady: () {
                _mapReady = true;
                _fit();
              },
            ),
            children: [
              AppTileLayer(st: st),
              if (route != null)
                PolylineLayer(polylines: [
                  Polyline(
                    points: route.points,
                    strokeWidth: 6,
                    color: p.ink.withValues(alpha: 0.88),
                    borderStrokeWidth: 2,
                    borderColor: Colors.white,
                    pattern: route.real ? const StrokePattern.solid() : StrokePattern.dashed(segments: const [12, 8]),
                  ),
                ]),
              MarkerLayer(markers: [
                if (a != null) Marker(point: a, width: 26, height: 26, child: const _Dot(square: false)),
                if (b != null) Marker(point: b, width: 26, height: 26, child: const _Dot(square: true)),
              ]),
              const AppMapAttribution(),
            ],
          ),
          // البطاقة العلوية: من وإلى.
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Material(
                    color: p.card,
                    shape: const CircleBorder(),
                    elevation: 4,
                    child: IconButton(onPressed: () => Navigator.maybePop(context), icon: Icon(Icons.arrow_forward_rounded, color: p.ink)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: _whereCard(p)),
                ],
              ),
            ),
          ),
          ValueListenableBuilder<double>(
            valueListenable: _sheetExtent,
            builder: (context, extent, child) => PositionedDirectional(
              end: 14,
              bottom: MediaQuery.of(context).size.height * extent + 10,
              child: child!,
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              MapLayerToggle(st: st),
              const SizedBox(height: 8),
              FloatingActionButton.small(
                heroTag: 'ride-me',
                backgroundColor: p.card,
                onPressed: () => _locateMe(),
                child: Icon(Icons.my_location_rounded, color: p.primary),
              ),
            ]),
          ),
          // لوح سفلي صغير يترك الخريطة ظاهرة، ويُسحب للأعلى عند الحاجة.
          NotificationListener<DraggableScrollableNotification>(
            onNotification: (n) {
              _sheetExtent.value = n.extent;
              return false;
            },
            child: DraggableScrollableSheet(
            controller: _sheet,
            initialChildSize: 0.34,
            minChildSize: 0.14,
            maxChildSize: 0.85,
            snap: true,
            builder: (context, scroll) => DecoratedBox(
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
                boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 24, offset: Offset(0, -4))],
              ),
              child: ListView(
                controller: scroll,
                padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.of(context).padding.bottom),
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 5,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(color: p.border, borderRadius: BorderRadius.circular(3)),
                    ),
                  ),
                  if (st.enableRides && st.enableParcels) ...[
                    _serviceTabs(p),
                    const SizedBox(height: 12),
                  ],
                  if (_dropoff == null) ..._destinationPrompt(p) else ..._options(p),
                ],
              ),
            ),
          ),
          ),
        ],
      ),
    );
  }

  Widget _whereCard(HarajPalette p) {
    Widget row(bool pickup) {
      final g = pickup ? _pickup : _dropoff;
      return InkWell(
        onTap: () => _pick(pickup),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          // سطر واحد مضغوط لكل نقطة: لا يغطي الخريطة.
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
          child: Row(
            children: [
              _Dot(square: !pickup, size: 9),
              const SizedBox(width: 8),
              Text(pickup ? (_isParcel ? 'الاستلام' : 'الالتقاء') : (_isParcel ? 'التسليم' : 'الوجهة'),
                  style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w800)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  g?.fullLabel ?? (pickup ? 'جاري تحديد موقعك...' : _dropoffTitle),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: g == null ? p.muted : p.ink),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Material(
      color: p.card,
      elevation: 4,
      shadowColor: Colors.black38,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 2, 0, 2),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  row(true),
                  Divider(height: 1, indent: 18, color: p.border),
                  row(false),
                ],
              ),
            ),
            IconButton(
              tooltip: 'تبديل',
              visualDensity: VisualDensity.compact,
              iconSize: 20,
              onPressed: _pickup != null && _dropoff != null ? _swap : null,
              icon: const Icon(Icons.swap_vert_rounded),
            ),
          ],
        ),
      ),
    );
  }

  Widget _serviceTabs(HarajPalette p) {
    Widget tab(String id, String label, IconData icon) {
      final on = _service == id;
      return Expanded(
        child: GestureDetector(
          onTap: () {
            if (on) return;
            setState(() {
              _service = id;
              _vehicle = null;
            });
            _requote();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: on ? p.ink : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: on ? p.card : p.muted),
                const SizedBox(width: 6),
                Text(label, style: TextStyle(fontWeight: FontWeight.w900, color: on ? p.card : p.muted)),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: p.border.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        tab('ride', 'مشوار', Icons.local_taxi_rounded),
        tab('parcel', 'توصيل طرد', Icons.inventory_2_rounded),
      ]),
    );
  }

  List<Widget> _destinationPrompt(HarajPalette p) => [
        Text(_isParcel ? 'إلى أين نوصل الطرد؟' : st.tx('ride.whereTo', 'إلى أين تريد الذهاب؟'),
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: p.ink)),
        const SizedBox(height: 10),
        InkWell(
          onTap: () => _pick(false),
          borderRadius: BorderRadius.circular(16),
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(color: p.border.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(16)),
            child: Row(
              children: [
                Icon(Icons.search_rounded, color: p.ink),
                const SizedBox(width: 10),
                Expanded(
                    child: Text('حدد الوجهة على الخريطة أو من القوائم',
                        style: TextStyle(fontWeight: FontWeight.w800, color: p.muted))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(20)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.schedule_rounded, size: 16, color: p.ink),
                    const SizedBox(width: 4),
                    Text(_schedule.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: p.ink)),
                  ]),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (_recent.isNotEmpty) ...[
          Text('وجهات سابقة', style: TextStyle(fontWeight: FontWeight.w800, color: p.muted, fontSize: 12.5)),
          for (final g in _recent)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(backgroundColor: p.border.withValues(alpha: 0.6), child: Icon(Icons.history_rounded, color: p.ink)),
              title: Text(g.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(g.fullLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 12)),
              onTap: () => _useRecent(g),
            ),
        ] else
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(backgroundColor: p.primary.withValues(alpha: 0.12), child: Icon(Icons.map_rounded, color: p.primary)),
            title: const Text('اختر من الخريطة', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text('حرّك الخريطة وضع الدبوس على الوجهة بدقة', style: TextStyle(color: p.muted, fontSize: 12)),
            onTap: () => _pick(false),
          ),
      ];

  List<Widget> _options(HarajPalette p) {
    final sel = _selected;
    final route = _route;
    return [
      Row(
        children: [
          Expanded(
            child: Text(_isParcel ? 'اختر سيارة التوصيل' : 'اختر رحلتك',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: p.ink)),
          ),
          if (_routing || _quoting) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          if (route != null && !_routing)
            Text('${route.km.toStringAsFixed(1)} كم • ${route.minutes} د',
                style: TextStyle(color: p.muted, fontWeight: FontWeight.w800, fontSize: 12.5)),
        ],
      ),
      const SizedBox(height: 8),
      if (_quotes.isEmpty && !_quoting)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(children: [
            Text('تعذّر تحميل الأسعار', style: TextStyle(color: p.muted)),
            TextButton.icon(onPressed: _requote, icon: const Icon(Icons.refresh_rounded), label: const Text('إعادة المحاولة')),
          ]),
        ),
      for (final q in _quotes) _optionTile(p, q, route),
      const SizedBox(height: 6),
      if (_isParcel)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: Icon(_parcel == null ? Icons.add_box_outlined : Icons.check_box_rounded,
                color: _parcel == null ? p.gold : p.success),
            title: Text(_parcel == null ? 'أضف تفاصيل الطرد (إجباري)' : 'تفاصيل الطرد',
                style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(
              _parcel == null
                  ? 'الصور، المحتوى، المستلم، والإقرار'
                  : '${_parcel!['contents']} • المستلم ${_parcel!['recipientName']}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(Icons.chevron_left_rounded),
            onTap: _editParcel,
          ),
        ),
      Row(
        children: [
          _pill(p, Icons.payments_rounded, 'كاش', null, color: p.success),
          const SizedBox(width: 6),
          _pill(p, Icons.schedule_rounded, _schedule.label, () async {
            final v = await showModalBottomSheet<ShippingSchedule>(
              context: context,
              showDragHandle: true,
              builder: (ctx) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final s in ShippingSchedule.values)
                    ListTile(
                      leading: Icon(s == _schedule ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded),
                      title: Text(s.label),
                      onTap: () => Navigator.pop(ctx, s),
                    ),
                ]),
              ),
            );
            if (v != null && mounted) setState(() => _schedule = v);
          }),
          const SizedBox(width: 6),
          Expanded(child: _pill(p, Icons.sticky_note_2_outlined, _note.isEmpty ? 'ملاحظة للكابتن' : _note, _editNote, expand: true)),
        ],
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 56,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: p.ink,
            foregroundColor: p.card,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          onPressed: _busy || sel == null ? null : _submit,
          child: _busy
              ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: p.card))
              : FittedBox(
                  child: Text(
                    sel == null
                        ? 'اختر سيارة'
                        : 'اطلب ${sel['label']} • ${formatSar((sel['price'] as num).toDouble())}',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
                  ),
                ),
        ),
      ),
      const SizedBox(height: 8),
      Text('السعر تقديري بالكيلو ويُدفع كاش للكابتن • قد يعدّله الكابتن ضمن حد معقول بموافقتك',
          textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 11.5)),
    ];
  }

  Widget _optionTile(HarajPalette p, Map<String, dynamic> q, RoutePath? route) {
    final id = q['vehicle'].toString();
    final on = id == _vehicle;
    final online = (q['driversOnline'] as num?)?.toInt() ?? 0;
    // وقت وصول الكابتن تقديري حسب عدد المتصلين، ووقت الوصول للوجهة من المسار.
    final pickupMin = online == 0 ? null : (online > 5 ? 3 : online > 2 ? 5 : 8);
    final arrive = route == null ? null : DateTime.now().add(Duration(minutes: (pickupMin ?? 8) + route.minutes));
    String hhmm(DateTime t) {
      final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
      return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'ص' : 'م'}';
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => setState(() => _vehicle = id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: on ? p.ink.withValues(alpha: 0.05) : p.card,
            border: Border.all(color: on ? p.ink : p.border, width: on ? 2 : 1),
          ),
          child: Row(
            children: [
              Container(
                width: 58,
                height: 46,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: LinearGradient(colors: [p.primaryLight.withValues(alpha: 0.25), p.primary.withValues(alpha: 0.12)]),
                ),
                child: Icon(vehicleIcon(id), size: 30, color: p.ink),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Flexible(
                        child: Text('${q['label']}',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: p.ink)),
                      ),
                      if (id == 'family') ...[
                        const SizedBox(width: 6),
                        Icon(Icons.person_rounded, size: 14, color: p.muted),
                        Text('7', style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w800)),
                      ] else if (id == 'sedan' || id == 'comfort') ...[
                        const SizedBox(width: 6),
                        Icon(Icons.person_rounded, size: 14, color: p.muted),
                        Text('4', style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w800)),
                      ],
                    ]),
                    Text(
                      [
                        if (arrive != null) 'الوصول ${hhmm(arrive)}',
                        pickupMin == null ? 'لا يوجد كباتن متصلون الآن' : 'كابتن على بعد $pickupMin د',
                      ].join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: pickupMin == null ? p.gold : p.muted, fontSize: 12),
                    ),
                    if (on && (q['hint'] ?? '').toString().isNotEmpty)
                      Text('${q['hint']}', style: TextStyle(color: p.muted, fontSize: 11.5)),
                  ],
                ),
              ),
              Text(formatSar(((q['price'] as num?) ?? 0).toDouble()),
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: p.ink)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(HarajPalette p, IconData icon, String text, VoidCallback? onTap, {Color? color, bool expand = false}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(color: p.border.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(20)),
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color ?? p.ink),
            const SizedBox(width: 4),
            Flexible(
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: color ?? p.ink)),
            ),
          ],
        ),
      ),
    );
  }
}

/// علامة الانطلاق (دائرة) والوجهة (مربع) مثل أوبر.
class _Dot extends StatelessWidget {
  final bool square;
  final double size;
  const _Dot({required this.square, this.size = 22});

  @override
  Widget build(BuildContext context) {
    final inner = size * 0.36;
    return Center(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.black,
          shape: square ? BoxShape.rectangle : BoxShape.circle,
          borderRadius: square ? BorderRadius.circular(size * 0.18) : null,
          boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6)],
        ),
        alignment: Alignment.center,
        child: Container(
          width: inner,
          height: inner,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: square ? BoxShape.rectangle : BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

/// تفاصيل الطرد خطوة مستقلة: الصور والإفصاح عن المحتوى والمستلم والإقرار.
class ParcelDetailsPage extends StatefulWidget {
  final HarajState st;
  final Map<String, dynamic>? initial;
  const ParcelDetailsPage({super.key, required this.st, this.initial});

  @override
  State<ParcelDetailsPage> createState() => _ParcelDetailsPageState();
}

class _ParcelDetailsPageState extends State<ParcelDetailsPage> {
  late final Map<String, dynamic> _i = widget.initial ?? const {};
  late final _contents = TextEditingController(text: (_i['contents'] ?? '').toString());
  late final _value = TextEditingController(text: (_i['declaredValue'] ?? '') == 0 ? '' : '${_i['declaredValue'] ?? ''}');
  late final _name = TextEditingController(text: (_i['recipientName'] ?? '').toString());
  late final _phone = TextEditingController(text: (_i['recipientPhone'] ?? '').toString());
  late List<String> _photos = [for (final x in (_i['photos'] as List? ?? const [])) x.toString()];
  late String _category = (_i['category'] ?? 'other').toString();
  late String _size = (_i['size'] ?? 'small').toString();
  late bool _fragile = _i['fragile'] == true;
  late bool _declared = _i['declared'] == true;
  Map<String, String> _categories = kParcelCategories;
  Map<String, String> _sizes = kParcelSizes;

  @override
  void initState() {
    super.initState();
    widget.st.api.get('/api/rides/pricing').then((d) {
      Map<String, String> pairs(Object? raw) => {
            for (final x in (raw as List? ?? const []).whereType<Map>()) x['id'].toString(): x['label'].toString(),
          };
      final c = pairs(d['parcelCategories']);
      final s = pairs(d['parcelSizes']);
      if (mounted) {
        setState(() {
          if (c.isNotEmpty) _categories = c;
          if (s.isNotEmpty) _sizes = s;
        });
      }
    }).catchError((_) {});
  }

  @override
  void dispose() {
    for (final c in [_contents, _value, _name, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final phone = normalizeDigits(_phone.text).replaceAll(RegExp(r'[^\d+]'), '');
    String? err;
    if (_photos.isEmpty) {
      err = 'أضف صورة واحدة على الأقل للطرد';
    } else if (_contents.text.trim().length < 3) {
      err = 'اكتب ما بداخل الطرد بوضوح';
    } else if (_name.text.trim().length < 2) {
      err = 'اكتب اسم المستلم';
    } else if (!RegExp(r'^\+?\d{7,15}$').hasMatch(phone)) {
      err = 'رقم جوال المستلم غير صحيح';
    } else if (!_declared) {
      err = 'أقرّ بأن الطرد لا يحتوي على ممنوعات';
    }
    if (err != null) {
      showAppSnack(context, err, error: true);
      return;
    }
    Navigator.pop(context, <String, dynamic>{
      'contents': _contents.text.trim(),
      'category': _category,
      'size': _size,
      'fragile': _fragile,
      'declaredValue': double.tryParse(normalizeDigits(_value.text).trim()) ?? 0,
      'photos': _photos,
      'recipientName': _name.text.trim(),
      'recipientPhone': phone,
      'declared': true,
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(title: const Text('تفاصيل الطرد')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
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
                    'بعد الطلب يظهر لك كودان: كود الاستلام تعطيه للكابتن عند استلامه الطرد منك، '
                    'وكود التسليم ترسله للمستلم ليعطيه للكابتن بعد أن يتأكد من الطرد. الكابتن يصوّر الطرد قبل التوصيل وبعده.',
                    style: TextStyle(color: p.ink, fontSize: 12.5, height: 1.45),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_photos.isNotEmpty) ...[
            NetPhotosRow(title: 'الصور المرفقة', urls: _photos),
            const SizedBox(height: 8),
          ],
          PhotoUploadStrip(
            st: widget.st,
            label: _photos.isEmpty ? 'صور الطرد (إجباري)' : 'استبدال صور الطرد',
            onChanged: (v) => setState(() => _photos = v),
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
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final e in _categories.entries)
              ChoiceChip(label: Text(e.value), selected: _category == e.key, onSelected: (_) => setState(() => _category = e.key)),
          ]),
          const SizedBox(height: 10),
          Text('حجم الطرد', style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final e in _sizes.entries)
              ChoiceChip(label: Text(e.value), selected: _size == e.key, onSelected: (_) => setState(() => _size = e.key)),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _fragile,
            onChanged: (v) => setState(() => _fragile = v),
            secondary: const Icon(Icons.warning_amber_rounded),
            title: const Text('قابل للكسر'),
            subtitle: const Text('ينبه الكابتن للتعامل بحذر'),
          ),
          TextField(
            controller: _value,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'القيمة التقريبية بالريال (اختياري)', prefixIcon: Icon(Icons.payments_outlined)),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'اسم المستلم', prefixIcon: Icon(Icons.person_outline_rounded)),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _phone,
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
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: _save,
            icon: const Icon(Icons.check_rounded),
            label: const Text('حفظ تفاصيل الطرد'),
          ),
        ],
      ),
    );
  }
}
