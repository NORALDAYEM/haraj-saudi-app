import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import '../../core/fine_look.dart';
import '../../core/ui_text.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../main.dart';
import '../requests_pages.dart' show ensureSignedIn;
import '../track_page.dart';
import '../maps/app_map.dart';
import '../shared/uia_widgets.dart';
import 'parcel_widgets.dart';
import 'ride_request_page.dart' show MapPointPickerPage;

/// مسار القيادة الحقيقي بين نقطتين (OSRM)، ومع تعذّره خط مستقيم.
class RoutePath {
  final List<LatLng> points;
  final double km;
  final int minutes;
  final bool real;
  const RoutePath(this.points, this.km, this.minutes, this.real);

  factory RoutePath.straight(LatLng a, LatLng b) {
    final km = const Distance().as(LengthUnit.Meter, a, b) / 1000 * 1.25;
    return RoutePath([a, b], km, math.max(1, (km / 32 * 60).round()), false);
  }

  static Future<RoutePath> fetch(LatLng a, LatLng b) async {
    final fallback = RoutePath.straight(a, b);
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

/// الطلب بأسلوب أوبر: خريطة كاملة، المسار الحقيقي،
/// خيارات السيارات بأسعارها ووقت الوصول، ثم البحث عن كابتن والمتابعة المباشرة.
class UberRidePage extends StatefulWidget {
  final HarajState st;
  final String service; // ride | parcel، ومعهما transport | flatbed داخل الرئيسية

  /// داخل الرئيسية تحت شريط الخدمات: بلا زر رجوع ولا زر طلب، فالبحث من زر الوسط عبر [HarajState.rideSearch].
  final bool embedded;

  /// ما يحجبه الشريط السفلي من آخر المساحة.
  final double bottom;
  const UberRidePage(this.st, {super.key, this.service = 'ride', this.embedded = false, this.bottom = 0});

  @override
  State<UberRidePage> createState() => _UberRidePageState();
}

class _UberRidePageState extends State<UberRidePage> {
  final _map = MapController();
  final _sheet = DraggableScrollableController();
  /// ارتفاع اللوح السفلي الحالي (لتبقى أزرار الخريطة فوقه دائماً).
  final _sheetExtent = ValueNotifier<double>(0.34);
  bool _mapReady = false;
  late String _service = kServiceVehicles.containsKey(widget.service) ? widget.service : 'ride';
  GeoPoint? _pickup;
  GeoPoint? _dropoff;
  RoutePath? _route;
  bool _routing = false;
  List<Map<String, dynamic>> _quotes = const [];
  bool _quoting = false;
  String? _quoteError;
  int _seq = 0;
  String? _vehicle;
  ShippingSchedule _schedule = ShippingSchedule.now;
  String _note = '';
  Map<String, dynamic>? _parcel;
  List<GeoPoint> _recent = const [];
  bool _busy = false;

  HarajState get st => widget.st;
  bool get _isParcel => _service == 'parcel';
  bool get _isTransport => _service == 'transport';
  bool get _isFlatbed => _service == 'flatbed';

  /// ما يُنقل: أغراض النقل، أو المركبة على السطحة.
  final _what = TextEditingController();
  final _car = TextEditingController();
  int _helpers = 0;
  bool _carRuns = true;

  /// ارتفاع المساحة الفعلي (الشاشة كلها، أو ما بين الشريطين).
  double _height = 0;

  /// السطحة خدمة مستقلة في الشريط، فلا تتكرر داخل النقل.
  List<String> get _vehicles => [
        for (final v in kServiceVehicles[_service]!)
          if (!(widget.embedded && _isTransport && v == 'carCarrier' && (st.main?.items.contains('flatbed') ?? false))) v,
      ];

  @override
  void initState() {
    super.initState();
    if (widget.embedded) st.rideSearch = _search;
    _pickup = st.userLocation;
    if (_pickup == null && st.previewFocus == null) unawaited(_locateMe(silent: true));
    loadRecentDestinations().then((v) {
      if (mounted) setState(() => _recent = v);
    });
    _requote();
  }

  @override
  void didUpdateWidget(UberRidePage old) {
    super.didUpdateWidget(old);
    // خدمة أخرى من الشريط: تبقى النقطتان، وتتغير السيارات والتفاصيل.
    if (old.service != widget.service) _setService(widget.service);
  }

  void _setService(String id) {
    setState(() {
      _service = id;
      _vehicle = null;
      _quotes = const [];
    });
    _requote();
  }

  /// زر الوسط: يكمل الناقص أولاً، ثم يرسل الطلب ويبدأ البحث عن سائق.
  Future<void> _search() async {
    if (_busy) return;
    if (_pickup == null || _dropoff == null) return _pick(_pickup == null);
    if (_selected == null) {
      showAppSnack(context, _quoting ? 'لحظة، يُحسب السعر' : 'لا توجد سيارات متاحة لهذه الخدمة حالياً.', error: !_quoting);
      return;
    }
    await _submit();
  }

  @override
  void dispose() {
    if (st.rideSearch == _search) st.rideSearch = null;
    _what.dispose();
    _car.dispose();
    _sheet.dispose();
    _sheetExtent.dispose();
    super.dispose();
  }

  LatLng? _ll(GeoPoint? g) => g?.latLng;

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
          padding: widget.embedded
              ? EdgeInsets.fromLTRB(40, 150, 40, math.max(40, _height * _sheetExtent.value + 20))
              : EdgeInsets.fromLTRB(50, 210, 50, _height * 0.5),
          maxZoom: 16,
        ));
      } else if (pts.length == 1) {
        // في وسط الظاهر من الخريطة بين بطاقة العناوين ولوح التفاصيل.
        _map.move(pts.first, 15, offset: widget.embedded ? Offset(0, (130 - _height * _sheetExtent.value) / 2) : Offset.zero);
      }
    } catch (_) {}
  }

  Future<void> _loadRoute() async {
    final a = _ll(_pickup);
    final b = _ll(_dropoff);
    if (a == null || b == null) {
      setState(() {
        _route = null;
        _routing = false;
      });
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
        'vehicles': _vehicles,
        if (_isTransport) 'helpers': _helpers,
        if (_pickup != null) 'pickup': _pickup!.toJson(),
        if (_dropoff != null) 'dropoff': _dropoff!.toJson(),
      });
      if (!mounted || seq != _seq) return;
      final list = (d['quotes'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).where((q) => _vehicles.contains(q['vehicle'])).toList();
      setState(() {
        _quotes = list;
        _quoteError = null;
        if (list.isNotEmpty && !list.any((q) => q['vehicle'] == _vehicle)) _vehicle = list.first['vehicle'].toString();
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _quotes = const [];
        _quoteError = friendlyError(e);
      });
    } finally {
      if (mounted && seq == _seq) setState(() => _quoting = false);
    }
  }

  Future<void> _pick(bool pickup) async {
    final res = await Navigator.push<GeoPoint>(
      context,
      MaterialPageRoute(
        builder: (_) => MapPointPickerPage(
          st: st,
          initial: pickup ? _pickup : (_dropoff ?? _pickup),
          title: pointTitle(_service, pickup),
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
      if (_sheet.isAttached && !widget.embedded) {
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
    final v = await showUiaSheet<String>(
      context,
      builder: (ctx) => SheetBody(
        title: 'ملاحظة للكابتن',
        children: [
          TextField(
            controller: ctrl,
            autofocus: true,
            maxLines: 3,
            maxLength: 300,
            decoration: const InputDecoration(hintText: 'مثال: أنا عند البوابة الشمالية'),
          ),
          const SizedBox(height: 8),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('حفظ')),
        ],
      ),
    );
    // بعد انتهاء حركة إغلاق النافذة، فالحقل ما زال معروضًا أثناءها.
    Future.delayed(const Duration(seconds: 1), ctrl.dispose);
    if (v != null && mounted) setState(() => _note = v);
  }

  Future<void> _editParcel() async {
    final res = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (_) => PageLook(id: 'parcel', child: ParcelDetailsPage(st: st, initial: _parcel))),
    );
    if (res != null && mounted) setState(() => _parcel = res);
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (!await ensureSignedIn(context, st) || !mounted) return;
    final err = checkRoute(_pickup, _dropoff, _service);
    if (err != null) {
      showAppSnack(context, err, error: true);
      return;
    }
    if (_isParcel && _parcel == null) {
      await _editParcel();
      if (_parcel == null || !mounted) return;
    }
    setState(() => _busy = true);
    late ShippingRequest req;
    final contents = (_parcel?['contents'] ?? '').toString();
    final ok = await sendShippingRequest(
      context,
      st,
      () => req = st.createShippingRequest(
        itemTitle: switch (_service) {
          'parcel' => 'طرد: ${contents.length > 60 ? contents.substring(0, 60) : contents}',
          'transport' => _what.text.trim().isEmpty ? 'نقل أغراض' : _what.text.trim(),
          'flatbed' => _car.text.trim().isEmpty ? 'نقل سيارة على سطحة' : _car.text.trim(),
          _ => 'مشوار ${_selected?['label'] ?? ''} إلى ${_dropoff!.label}',
        },
        vehicle: VehicleType.values.firstWhere((v) => v.name == _vehicle, orElse: () => VehicleType.sedan),
        pickup: _pickup,
        dropoff: _dropoff!,
        pickupLabel: _pickup!.fullLabel,
        schedule: _schedule,
        helpers: _isTransport ? _helpers : 0,
        note: [if (_isFlatbed) _carRuns ? 'المركبة تعمل' : 'المركبة لا تتحرك', if (_note.isNotEmpty) _note].join(' • '),
        // السطحة في الخادم سيارة من سيارات النقل.
        service: _isFlatbed ? 'transport' : _service,
        parcel: _isParcel ? _parcel : null,
        push: false,
      ),
    );
    if (ok) unawaited(saveRecentDestination(_dropoff!));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    final track = stateRoute(st, () => TrackShipmentPage(st, requestId: req.id, title: req.itemTitle));
    if (!widget.embedded) {
      Navigator.pushReplacement(context, track);
      return;
    }
    // الرئيسية باقية تحت المتابعة، فتعود جاهزة لطلب جديد.
    setState(() {
      _dropoff = null;
      _route = null;
      _parcel = null;
      _note = '';
      _helpers = 0;
      _what.clear();
      _car.clear();
    });
    _afterPoints();
    unawaited(Navigator.push(context, track));
  }

  Future<void> _pickSchedule() async {
    final v = await pickOption<ShippingSchedule>(
      context,
      title: 'موعد الطلب',
      selected: _schedule,
      options: [for (final s in ShippingSchedule.values) (s, s.label)],
    );
    if (v != null && mounted) setState(() => _schedule = v);
  }

  // ───────────────────────── الواجهة ─────────────────────────

  @override
  Widget build(BuildContext context) => widget.embedded
      // تمرير التفاصيل لا يخفي الشريط السفلي، ففيه زر البحث.
      ? NotificationListener<UserScrollNotification>(onNotification: (_) => true, child: LayoutBuilder(builder: (context, box) => _stage(context, box.maxHeight)))
      : Scaffold(body: _stage(context, MediaQuery.of(context).size.height));

  Widget _stage(BuildContext context, double height) {
    _height = height;
    final low = widget.embedded ? ((widget.bottom + 56) / height).clamp(0.1, 0.4) : 0.14;
    final open = widget.embedded ? ((widget.bottom + fine('ridePanel')) / height).clamp(low, 0.6) : 0.34;
    if (widget.embedded && !_sheet.isAttached) _sheetExtent.value = open;
    final p = context.palette;
    final a = _ll(_pickup);
    final b = _ll(_dropoff);
    final route = _route;
    return Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: a ?? kDefaultMapCenter,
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
                    strokeWidth: fine('routeWidth') + 1,
                    color: fineColor('routeColor') ?? kMapInk.withValues(alpha: 0.88),
                    borderStrokeWidth: 2,
                    borderColor: Colors.white,
                    pattern: route.real ? const StrokePattern.solid() : StrokePattern.dashed(segments: const [12, 8]),
                  ),
                ]),
              MarkerLayer(markers: [
                if (a != null) Marker(point: a, width: fine('routePoint'), height: fine('routePoint'), child: RouteDot(end: false, size: fine('routePoint') * 24 / 28, onMap: true)),
                if (b != null) Marker(point: b, width: fine('routePoint'), height: fine('routePoint'), child: RouteDot(end: true, size: fine('routePoint') * 24 / 28, onMap: true)),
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
                  if (!widget.embedded) ...[
                    MapButton(tooltip: 'رجوع', onPressed: () => Navigator.maybePop(context), icon: Icons.arrow_back_rounded),
                    const SizedBox(width: 8),
                  ],
                  Expanded(child: _whereCard(p)),
                ],
              ),
            ),
          ),
          ValueListenableBuilder<double>(
            valueListenable: _sheetExtent,
            builder: (context, extent, child) => PositionedDirectional(
              end: 12,
              bottom: height * extent + 10,
              child: child!,
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              MapLayerToggle(st: st),
              const SizedBox(height: 8),
              MapButton(tooltip: 'موقعي الحالي', onPressed: _locateMe, icon: Icons.my_location_rounded, color: p.primary),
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
              initialChildSize: open,
              minChildSize: low,
              maxChildSize: 0.85,
              snap: true,
              builder: (context, scroll) => MapPanel(
                scroll: scroll,
                children: [
                  if (!widget.embedded && st.enableRides && st.enableParcels) ...[_serviceTabs(p), const SizedBox(height: 16)],
                  if (_dropoff == null && !widget.embedded) ..._destinationPrompt(p) else ..._options(p),
                  if (widget.embedded) SizedBox(height: widget.bottom),
                ],
              ),
            ),
          ),
        ],
    );
  }

  Widget _whereCard(HarajPalette p) {
    Widget row(bool pickup) {
      final g = pickup ? _pickup : _dropoff;
      return InkWell(
        onTap: () => _pick(pickup),
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: fine('rideWhereH')),
          child: Row(
            children: [
              RouteDot(end: !pickup, size: 12),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(pointTitle(_service, pickup), style: context.txTiny),
                    Text(
                      g?.fullLabel ?? (pickup ? 'حدد موقعك على الخريطة' : 'إلى أين؟'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.txStrong.copyWith(color: g == null ? p.muted : null),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Material(
      color: context.tint('rideWhereBg') ?? p.card,
      elevation: 6,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(fine('rideWhereRadius')),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 0, 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  row(true),
                  Divider(height: 8, color: p.border),
                  row(false),
                ],
              ),
            ),
            IconButton(
              tooltip: 'تبديل الانطلاق والوجهة',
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
            _setService(id);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            decoration: BoxDecoration(
              color: on ? p.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 20, color: on ? Colors.white : p.muted),
                const SizedBox(width: 8),
                Flexible(child: Text(label, textAlign: TextAlign.center, style: context.txStrong.copyWith(color: on ? Colors.white : p.muted))),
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
        tab('ride', serviceLabel('ride'), serviceIcon('ride')),
        tab('parcel', serviceLabel('parcel'), serviceIcon('parcel')),
      ]),
    );
  }

  List<Widget> _destinationPrompt(HarajPalette p) => [
        Text(_isParcel ? 'إلى أين نوصل الطرد؟' : st.tx('ride.whereTo', 'إلى أين تريد الذهاب؟'), style: context.txTitle),
        const SizedBox(height: 12),
        BusyButton(onPressed: () => _pick(false), icon: Icons.search_rounded, label: 'حدد الوجهة على الخريطة أو من القوائم'),
        if (_recent.isNotEmpty) ...[
          const SectionTitle('وجهات سابقة'),
          for (final g in _recent)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                  backgroundColor: p.primary.withValues(alpha: 0.12), child: Icon(Icons.history_rounded, color: p.primary)),
              title: Text(g.label, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txStrong),
              subtitle: g.fullLabel == g.label ? null : Text(g.fullLabel, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txSub),
              onTap: () => _useRecent(g),
            ),
        ],
      ];

  /// خيار سريع: رمزه واسمه وقيمته الحالية.
  Widget _quick(HarajPalette p, IconData icon, String title, String value, VoidCallback? onTap) => Expanded(
        child: Material(
          color: context.tint('rideQuickBg') ?? p.border.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: fine('rideQuickPad')),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(icon, size: 16, color: p.primary),
                  const SizedBox(width: 4),
                  Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.txTiny)),
                ]),
                const SizedBox(height: 2),
                RawText(value, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: context.txStrong),
              ]),
            ),
          ),
        ),
      );

  /// ملخص السعر من الخادم للسيارة المختارة.
  Widget _total(HarajPalette p, Map<String, dynamic> q) {
    final measured = q['measured'] == true;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: p.primary.withValues(alpha: 0.07),
        border: Border.all(color: p.primary.withValues(alpha: 0.25)),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(measured ? 'السعر التقديري' : 'السعر يبدأ من', style: context.txStrong),
            Text(
              measured ? 'قد يعدّله السائق بين ${sarText(q['minPrice'])} و${sarText(q['maxPrice'])} بموافقتك' : 'حدد الوجهة لحساب السعر الدقيق بالكيلو',
              style: context.txSub,
            ),
          ]),
        ),
        const SizedBox(width: 10),
        Text(formatSar((q['price'] as num? ?? 0).toDouble()), style: context.txTitle.fine('rideTotalText', context.tint('rideTotalInk') ?? p.primary)),
      ]),
    );
  }

  List<Widget> _options(HarajPalette p) {
    final sel = _selected;
    final route = _route;
    final parcel = _parcel;
    final parts = <String, List<Widget>>{
      'recent': [
      if (_dropoff == null && _recent.isNotEmpty) ...[
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _recent.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) => ActionChip(avatar: const Icon(Icons.history_rounded, size: 16), label: RawText(_recent[i].label), onPressed: () => _useRecent(_recent[i])),
          ),
        ),
        const SizedBox(height: 12),
      ],
      ],
      'service': [
      Row(
        children: [
          Container(
            width: fine('rideHeadIcon'),
            height: fine('rideHeadIcon'),
            alignment: Alignment.center,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(13), gradient: LinearGradient(colors: [p.primaryDark, p.primary])),
            child: Icon(serviceIcon(_service), color: Colors.white, size: fine('rideHeadIcon') * 0.57),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(serviceLabel(_service), style: context.txCard),
              Text(serviceHint(_service), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.txSub),
            ]),
          ),
          if (_routing || _quoting)
            const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
          else if (route != null)
            TagChip('${route.km.toStringAsFixed(1)} كم • ${route.minutes} د', icon: Icons.route_rounded),
        ],
      ),
      const SizedBox(height: 14),
      ],
      'details': [
      if (_isParcel)
        Card(
          child: ListTile(
            leading: Icon(parcel == null ? Icons.add_box_outlined : Icons.check_box_rounded, color: parcel == null ? p.gold : p.success),
            title: Text(parcel == null ? 'أضف تفاصيل الطرد (إجباري)' : 'تفاصيل الطرد', style: context.txStrong),
            subtitle: RawText(
              parcel == null
                  ? uiText('الصور، المحتوى، المستلم، والإقرار')!
                  : '${parcel['contents']} • المستلم ${parcel['recipientName']}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.txSub,
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _editParcel,
          ),
        ),
      if (_isTransport) ...[
        TextField(
          controller: _what,
          maxLength: 150,
          decoration: const InputDecoration(labelText: 'ما الذي سيتم نقله؟', hintText: 'مثال: غرفة نوم وثلاجة', prefixIcon: Icon(Icons.inventory_2_outlined), counterText: ''),
        ),
        const SizedBox(height: 8),
        HelpersCard(
          fee: (_selected?['breakdown'] as Map?)?['helperFee'] as num?,
          count: _helpers,
          onChanged: (v) {
            setState(() => _helpers = v);
            _requote();
          },
        ),
        const SizedBox(height: 8),
      ],
      if (_isFlatbed) ...[
        TextField(
          controller: _car,
          maxLength: 150,
          decoration: const InputDecoration(labelText: 'ما المركبة أو المعدة؟', hintText: 'مثال: كامري 2020 بيضاء', prefixIcon: Icon(Icons.directions_car_rounded), counterText: ''),
        ),
        const SizedBox(height: 8),
        ChoiceWrap(label: 'حالة المركبة', options: const {'runs': 'تعمل', 'stuck': 'لا تتحرك'}, value: _carRuns ? 'runs' : 'stuck', onChanged: (v) => setState(() => _carRuns = v == 'runs')),
        const SizedBox(height: 8),
      ],
      ],
      'vehicles': [
      if (_quoteError != null && !_quoting)
        InfoNote(Icons.cloud_off_rounded, _quoteError!,
            color: p.danger, trailing: TextButton(onPressed: _requote, child: const Text('إعادة المحاولة')))
      else if (_quotes.isEmpty && !_quoting)
        const InfoNote(Icons.no_crash_outlined, 'لا توجد سيارات متاحة لهذه الخدمة حالياً.'),
      if (_quotes.isNotEmpty)
        VehicleStrip(quotes: _quotes, selected: _vehicle, onSelect: (v) => setState(() => _vehicle = v)),
      const SizedBox(height: 10),
      ],
      'quick': [
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _quick(p, Icons.schedule_rounded, 'الموعد', _schedule.label, _pickSchedule),
          const SizedBox(width: 8),
          _quick(p, Icons.sticky_note_2_outlined, 'ملاحظة', _note.isEmpty ? uiText('إضافة')! : _note, _editNote),
          const SizedBox(width: 8),
          _quick(p, Icons.payments_rounded, 'الدفع', uiText('كاش')!, null),
        ]),
      ),
      const SizedBox(height: 10),
      ],
      if (sel != null) 'total': [_total(p, sel), const SizedBox(height: 10)],
    };
    return [
      ...laidOut(st.control.visibleIds('ride.sections'), parts),
      if (_busy && widget.embedded)
        const LinearProgressIndicator()
      // زر الوسط يكفي، إلا إن أخفته الإدارة من الشريط السفلي.
      else if (!widget.embedded || !st.layoutIds('nav.tabs').contains('add'))
        BusyButton(
          onPressed: sel == null || _quoting ? null : (widget.embedded ? _search : _submit),
          busy: _busy,
          label: sel == null ? 'اختر سيارة' : 'اطلب ${sel['label']} • ${formatSar((sel['price'] as num? ?? 0).toDouble())}',
        ),
    ];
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
          if (!_categories.containsKey(_category)) _category = _categories.keys.first;
          if (!_sizes.containsKey(_size)) _size = _sizes.keys.first;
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
    return Scaffold(
      appBar: AppBar(title: const Text('تفاصيل الطرد')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          const InfoNote(
            Icons.verified_user_rounded,
            'بعد الطلب يظهر لك كودان: كود الاستلام تعطيه للكابتن عند استلامه الطرد منك، '
            'وكود التسليم ترسله للمستلم ليعطيه للكابتن بعد أن يتأكد من الطرد. الكابتن يصوّر الطرد قبل التوصيل وبعده.',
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
            minLines: 2,
            maxLines: 5,
            maxLength: 300,
            decoration: const InputDecoration(
              labelText: 'ماذا يوجد داخل الطرد؟ (إفصاح إجباري)',
              hintText: 'مثال: ملابس وعطر مغلّف',
              prefixIcon: Icon(Icons.fact_check_outlined),
            ),
          ),
          ChoiceWrap(label: 'نوع المحتوى', options: _categories, value: _category, onChanged: (v) => setState(() => _category = v)),
          const SizedBox(height: 12),
          ChoiceWrap(label: 'حجم الطرد', options: _sizes, value: _size, onChanged: (v) => setState(() => _size = v)),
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
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'اسم المستلم', prefixIcon: Icon(Icons.person_outline_rounded)),
          ),
          const SizedBox(height: 12),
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
          BusyButton(onPressed: _save, icon: Icons.check_rounded, label: 'حفظ تفاصيل الطرد'),
        ],
      ),
    );
  }
}
