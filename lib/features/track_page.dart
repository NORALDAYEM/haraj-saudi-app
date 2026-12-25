import 'dart:async';
import 'dart:math' as math;

import '../core/ui_text.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../main.dart';
import 'maps/app_map.dart';
import 'rides/parcel_widgets.dart';
import 'rides/uber_ride_page.dart' show RoutePath;
import 'shared/uia_widgets.dart';
import 'shared/vehicle_plate.dart';
import 'ui_kit.dart' show AppAvatar;

/// متابعة الرحلة بأسلوب أوبر: خريطة كاملة بالمسار وسيارة الكابتن،
/// البحث عن كابتن مع رادار، بطاقة الكابتن والسيارة واللوحة، الإلغاء، ثم التقييم.
class TrackShipmentPage extends StatefulWidget {
  final HarajState st;
  final String requestId;
  final String title;
  const TrackShipmentPage(this.st, {super.key, required this.requestId, required this.title});

  @override
  State<TrackShipmentPage> createState() => _TrackShipmentPageState();
}

class _TrackShipmentPageState extends State<TrackShipmentPage> with SingleTickerProviderStateMixin {
  final _map = MapController();
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();
  final _started = DateTime.now();
  Map<String, dynamic>? _data;
  String? _error;
  RemotePoller? _timer;
  Timer? _clock;
  bool _follow = true;
  bool _busy = false;
  bool _mapReady = false;
  bool _ratingAsked = false;
  bool _loading = false;
  RoutePath? _route;
  String _routeFor = '';

  HarajState get st => widget.st;
  String get _base => '/api/requests/shipping/${Uri.encodeComponent(widget.requestId)}';

  @override
  void initState() {
    super.initState();
    _load();
    _timer = RemotePoller('client.trackPollSec', 5, () {
      // لا نكدّس طلبات فوق بعضها على الشبكة البطيئة.
      if (!_loading) _load();
    });
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _data?['status'] == 'pending') setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _clock?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    _loading = true;
    try {
      final d = await st.api.get('$_base/track');
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
      });
      final pickup = _pt(d['pickup']);
      final dropoff = _pt(d['dropoff']);
      // قبل الاستلام نرسم طريق السيارة إلى نقطة الالتقاء، ثم طريق الرحلة إلى الوجهة.
      final at = _pt(d['driver']);
      final coming = d['status'] == 'assigned' && at != null && pickup != null;
      final from = coming ? at : pickup ?? at;
      final to = coming ? pickup : dropoff;
      final key = '$coming$pickup$dropoff${pickup == null && at != null}';
      if (from != null && to != null && key != _routeFor) {
        _routeFor = key;
        (st.previewFocus == null ? RoutePath.fetch(from, to) : Future.value(RoutePath.straight(from, to))).then((r) {
          if (!mounted) return;
          setState(() => _route = r);
          _fitAll();
        });
      }
      final car = _pt(d['driver']);
      if (car != null && _follow && _mapReady) {
        try {
          _map.move(car, math.max(_map.camera.zoom, 14));
        } catch (_) {}
      }
      final status = d['status'];
      if (status == 'pending') {
        if (!_pulse.isAnimating) _pulse.repeat();
      } else if (_pulse.isAnimating) {
        _pulse.stop();
      }
      if (st.may('rateRide') && status == 'delivered' && d['rated'] != true && !_ratingAsked && d['driverId'] != null) {
        _ratingAsked = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _rate());
      }
      if (status == 'delivered' || status == 'cancelled') _timer?.cancel();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      _loading = false;
    }
  }

  void _fitAll() {
    if (!_mapReady) return;
    final pts = <LatLng>[...?_route?.points, ...[_pt(_data?['pickup']), _pt(_data?['dropoff'])].whereType<LatLng>()];
    if (pts.length < 2) return;
    try {
      _map.fitCamera(CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(pts),
        padding: EdgeInsets.fromLTRB(50, 120, 50, MediaQuery.of(context).size.height * (fine('trackOpen') / 100 + 0.04)),
        maxZoom: 16,
      ));
    } catch (_) {}
  }

  LatLng? _pt(Object? raw) {
    if (raw is! Map) return null;
    final lat = (raw['lat'] as num?)?.toDouble();
    final lng = (raw['lng'] as num?)?.toDouble();
    return lat == null || lng == null ? null : LatLng(lat, lng);
  }

  Future<void> _offer(Map offer, bool accept) async {
    setState(() => _busy = true);
    try {
      await st.api.post('$_base/${accept ? 'accept' : 'decline'}-offer', {'driverId': offer['driverId']});
      if (mounted) {
        showAppSnack(context, accept ? 'تم قبول عرض ${offer['driverName']} ✅' : 'رفضت السعر، نرسل طلبك للكابتن التالي');
      }
      if (accept) await st.syncUserData();
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    final reason = await pickOption<String>(
      context,
      title: 'لماذا تريد الإلغاء؟',
      options: [for (final r in st.control.activeOptions('rides.cancelReasons')) (r.label, r.label)],
      dismiss: 'الرجوع دون إلغاء',
    );
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await st.api.post('$_base/cancel', {'reason': reason});
      await st.syncUserData();
      if (!mounted) return;
      showAppSnack(context, 'أُلغي الطلب');
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rate() async {
    if (!mounted) return;
    final d = _data;
    var stars = 5;
    final comment = TextEditingController();
    final ok = await showUiaSheet<bool>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SheetBody(
          children: [
            Center(child: _avatar(d, 32)),
            const SizedBox(height: 8),
            Text('كيف كانت رحلتك مع ${d?['driverName'] ?? 'الكابتن'}؟', textAlign: TextAlign.center, style: ctx.txTitle),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(
                      tooltip: '$i من 5',
                      iconSize: 36,
                      onPressed: () => set(() => stars = i),
                      icon: Icon(i <= stars ? Icons.star_rounded : Icons.star_outline_rounded, color: ctx.palette.gold),
                    ),
                ],
              ),
            ),
            Text(const ['', 'سيئة', 'مقبولة', 'جيدة', 'ممتازة', 'رائعة جداً'][stars], textAlign: TextAlign.center, style: ctx.txSub),
            const SizedBox(height: 12),
            TextField(
              controller: comment,
              maxLength: 300,
              maxLines: 2,
              decoration: const InputDecoration(hintText: 'تعليق اختياري للكابتن'),
            ),
            const SizedBox(height: 8),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إرسال التقييم')),
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لاحقاً')),
          ],
        ),
      ),
    );
    final text = comment.text.trim();
    // بعد انتهاء حركة إغلاق النافذة، فالحقل ما زال معروضًا أثناءها.
    Future.delayed(const Duration(seconds: 1), comment.dispose);
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await st.api.post('$_base/rate', {'stars': stars, 'comment': text});
      if (!mounted) return;
      showAppSnack(context, 'شكراً لتقييمك ⭐');
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _avatar(Map<String, dynamic>? d, double r) =>
      AppAvatar(source: '${d?['driverAvatar'] ?? ''}', name: '${d?['driverName'] ?? 'الكابتن'}', radius: r);

  // ───────────────────────── الواجهة ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = _data;
    final car = _pt(d?['driver']);
    final pickup = _pt(d?['pickup']);
    final dropoff = _pt(d?['dropoff']);
    final track = [for (final x in (d?['track'] as List? ?? const [])) _pt(x)].whereType<LatLng>().toList();
    final status = d?['status']?.toString() ?? '';
    final isRide = d?['service'] == 'ride';
    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: car ?? pickup ?? kDefaultMapCenter,
              initialZoom: 14,
              onMapReady: () {
                _mapReady = true;
                _fitAll();
              },
              onPositionChanged: (pos, hasGesture) {
                if (hasGesture && _follow) setState(() => _follow = false);
              },
            ),
            children: [
              AppTileLayer(st: st),
              if (_route != null)
                PolylineLayer(polylines: [
                  Polyline(
                    points: _route!.points,
                    strokeWidth: fine('routeWidth'),
                    color: fineColor('routeColor') ?? kMapInk.withValues(alpha: 0.75),
                    borderStrokeWidth: 2,
                    borderColor: Colors.white,
                  ),
                ]),
              if (track.length > 1)
                PolylineLayer(polylines: [Polyline(points: track, strokeWidth: fine('routeWidth'), color: p.primary)]),
              MarkerLayer(
                markers: [
                  if (pickup != null && status == 'pending')
                    Marker(
                      point: pickup,
                      width: 240,
                      height: 240,
                      child: AnimatedBuilder(
                        animation: _pulse,
                        builder: (_, __) => CustomPaint(painter: _RadarPainter(_pulse.value, p.primary)),
                      ),
                    ),
                  if (pickup != null) Marker(point: pickup, width: fine('routePoint'), height: fine('routePoint'), child: RouteDot(end: false, size: fine('routePoint') * 24 / 28, onMap: true)),
                  if (dropoff != null) Marker(point: dropoff, width: fine('routePoint'), height: fine('routePoint'), child: RouteDot(end: true, size: fine('routePoint') * 24 / 28, onMap: true)),
                ],
              ),
              // تنتقل السيارة بسلاسة بين تحديث وآخر بدل القفز.
              if (car != null)
                TweenAnimationBuilder<LatLng>(
                  tween: _LatLngTween(end: car),
                  duration: const Duration(milliseconds: 1500),
                  builder: (context, at, _) => MarkerLayer(markers: [
                    Marker(
                      point: at,
                      width: fine('trackCar'),
                      height: fine('trackCar'),
                      child: Transform.rotate(
                        angle: (((d?['driver'] as Map?)?['heading'] as num?)?.toDouble() ?? 0) * math.pi / 180,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: fineColor('trackCarBg') ?? p.ink,
                            border: Border.all(color: fineColor('trackCarInk') ?? p.card, width: 3),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 10, spreadRadius: 2)],
                          ),
                          child: Icon(isRide ? Icons.local_taxi_rounded : Icons.local_shipping_rounded, color: fineColor('trackCarInk') ?? p.card, size: fine('trackCar') * 0.48),
                        ),
                      ),
                    ),
                  ]),
                ),
              const AppMapAttribution(),
            ],
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                children: [
                  MapButton(tooltip: 'رجوع', onPressed: () => Navigator.maybePop(context), icon: Icons.arrow_back_rounded),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Material(
                      color: context.tint('trackHeadBg') ?? p.card,
                      elevation: 4,
                      borderRadius: BorderRadius.circular(24),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        child: Text(
                          _headline(status, isRide, d),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.txStrong.fine('trackHeadText'),
                        ),
                      ),
                    ),
                  ),
                  if (!_follow && car != null) ...[
                    const SizedBox(width: 8),
                    MapButton(
                      tooltip: 'متابعة الكابتن',
                      icon: Icons.my_location_rounded,
                      color: p.primary,
                      onPressed: () {
                        setState(() => _follow = true);
                        _map.move(car, 16);
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
          DraggableScrollableSheet(
            key: ValueKey(fine('trackOpen')),
            initialChildSize: fine('trackOpen') / 100,
            minChildSize: 0.2,
            maxChildSize: 0.88,
            snap: true,
            builder: (context, scroll) => MapPanel(
              scroll: scroll,
              children: [
                if (d == null)
                  _error == null ? const StateView.loading() : StateView.error(_error!, _load)
                else ...[
                  if (_error != null) ...[
                    InfoNote(Icons.cloud_off_rounded, 'تعذر تحديث الحالة الآن. نحاول تلقائياً. $_error', color: p.gold),
                    const SizedBox(height: 12),
                  ],
                  ..._sheet(p, d, status, isRide),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _headline(String status, bool isRide, Map<String, dynamic>? d) {
    final eta = d?['etaMinutes'];
    return switch (status) {
      'pending' => 'جاري البحث عن كابتن قريب...',
      'assigned' => eta != null ? 'الكابتن يصل خلال $eta د' : 'الكابتن في الطريق إليك',
      'onTheWay' => eta != null ? (isRide ? 'تصل وجهتك خلال $eta د' : 'يصل الطرد خلال $eta د') : (isRide ? 'في الطريق لوجهتك' : 'الطرد في الطريق'),
      'delivered' => isRide ? 'وصلت وجهتك ✅' : 'تم التسليم ✅',
      'cancelled' => 'أُلغي الطلب',
      _ => widget.title,
    };
  }

  List<Widget> _sheet(HarajPalette p, Map<String, dynamic> d, String status, bool isRide) {
    final offers = (d['offers'] as List? ?? const []).whereType<Map>().toList();
    final hasCodes = (d['pickupCode'] ?? '').toString().isNotEmpty || (d['deliveryCode'] ?? '').toString().isNotEmpty || d['pickupWith'] != null;
    final parcel = d['parcel'] is Map ? Map<String, dynamic>.from(d['parcel'] as Map) : null;
    final pickupPhotos = [for (final x in (d['pickupPhotos'] as List? ?? const [])) x.toString()];
    final deliveryPhotos = [for (final x in (d['deliveryPhotos'] as List? ?? const [])) x.toString()];
    final price = d['price'];
    // المستلم والبائع يتتبعان المندوب بلا سعر الطلب.
    final mine = d['viewer'] == null || d['viewer'] == 'owner';
    final gap = fine('trackGap');
    final moving = status == 'assigned' || status == 'onTheWay' || status == 'delivered';
    final parts = <String, List<Widget>>{
      if (moving) 'steps': [_steps(p, status, isRide)],
      if (moving) 'driver': [_driverCard(p, d, status)],
      // الرمز أول ما يحتاجه العميل عند وصول الكابتن.
      if (hasCodes && status != 'cancelled' && !(isRide && status == 'delivered'))
        'codes': [
        HandoverCodesCard(
          pickupCode: d['pickupCode']?.toString() ?? '',
          deliveryCode: d['deliveryCode']?.toString() ?? '',
          recipientName: parcel?['recipientName']?.toString() ?? '',
          recipientPhone: parcel?['recipientPhone']?.toString() ?? '',
          status: status,
          ride: isRide,
          pickupElsewhere: d['pickupWith'] == 'other',
          deliveryElsewhere: d['deliveryWith'] == 'other',
          onRemind: !mine ? null : () => widget.st.api.post('/api/requests/shipping/${Uri.encodeComponent(widget.requestId)}/remind-code', {}),
        ),
      ],
      // ملخص الرحلة: من وإلى، والسعر، وطريقة الدفع.
      'summary': [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: p.border)),
        child: Column(
          children: [
            IconLine(isRide ? Icons.local_taxi_rounded : Icons.inventory_2_rounded, widget.title, style: context.txStrong, raw: true),
            if (_route != null && status != 'assigned')
              IconLine(Icons.route_rounded, '${_route!.km.toStringAsFixed(1)} كم • نحو ${_route!.minutes} دقيقة', style: context.txSub),
            if (mine) ...[
              const Divider(height: 16),
              IconLine(
                Icons.payments_rounded,
                'الدفع كاش للكابتن',
                color: p.success,
                style: context.txStrong,
                trailing: Text(price == null ? '—' : formatSar((price as num).toDouble()), style: context.txCard.fine('trackPrice')),
              ),
            ],
          ],
        ),
      ),
      ],
      if (pickupPhotos.isNotEmpty || deliveryPhotos.isNotEmpty)
        'photos': [
        NetPhotosRow(title: 'صور الكابتن عند الاستلام', urls: pickupPhotos),
        if (pickupPhotos.isNotEmpty) const SizedBox(height: 8),
        NetPhotosRow(title: 'صور الكابتن عند التسليم', urls: deliveryPhotos),
      ],
      if (parcel != null) 'parcel': [ParcelSummary(parcel: parcel)],
      'rating': [
        if (st.may('rateRide') && status == 'delivered' && d['rated'] != true && d['driverId'] != null)
        BusyButton(onPressed: _rate, busy: _busy, icon: Icons.star_rounded, label: 'قيّم الكابتن'),
        if (status == 'delivered' && d['myRating'] is Map)
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('تقييمك: ', style: context.txSub),
          for (var i = 1; i <= 5; i++)
            Icon(i <= ((d['myRating'] as Map)['stars'] as num? ?? 0) ? Icons.star_rounded : Icons.star_outline_rounded,
                color: p.gold, size: 20),
        ]),
      ],
    };
    final body = laidOut(st.control.visibleIds('track.sections'), parts, gap: gap);
    return [
      if (status == 'pending') ...[..._searching(p, d, offers), if (body.isNotEmpty) SizedBox(height: gap)],
      if (status == 'cancelled') ...[InfoNote(Icons.cancel_rounded, 'أُلغي هذا الطلب', color: p.danger), SizedBox(height: gap)],
      ...body,
      if (d['cancelable'] == true) ...[
        const SizedBox(height: 16),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: p.danger,
            side: BorderSide(color: p.danger.withValues(alpha: 0.5)),
            minimumSize: const Size(48, 48),
          ),
          onPressed: _busy ? null : _cancel,
          icon: const Icon(Icons.close_rounded),
          label: Text(status == 'pending' ? 'إلغاء البحث' : 'إلغاء الرحلة'),
        ),
      ],
    ];
  }

  List<Widget> _searching(HarajPalette p, Map<String, dynamic> d, List<Map> offers) {
    final elapsed = DateTime.now().difference(_started);
    final mm = elapsed.inMinutes.toString().padLeft(2, '0');
    final ss = (elapsed.inSeconds % 60).toString().padLeft(2, '0');
    final slow = elapsed.inSeconds > st.rideSearchTimeoutSec;
    final x = d['dispatch'];
    final hint = x is Map && x['waitingForYou'] == true
        ? 'الكابتن عدّل السعر وينتظر موافقتك'
        : x is Map && x['mode'] == 'sequential'
            ? 'نرسل طلبك لأقرب كابتن (${x['position']} من ${x['total']})'
            : 'طلبك ظاهر لكل الكباتن القريبين';
    return [
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(st.tx('ride.searching', 'نبحث لك عن كابتن'), style: context.txTitle),
                Text(hint, style: context.txSub),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text('$mm:$ss', textDirection: TextDirection.ltr, style: context.txCard.copyWith(color: p.primary)),
        ],
      ),
      const SizedBox(height: 12),
      ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(minHeight: 4, color: p.primary, backgroundColor: p.border)),
      if (slow) ...[
        const SizedBox(height: 12),
        InfoNote(Icons.hourglass_bottom_rounded, 'الكباتن مشغولون حالياً. يمكنك الانتظار أكثر أو إلغاء الطلب والمحاولة لاحقاً.', color: p.gold),
      ],
      for (final o in offers)
        Card(
          margin: const EdgeInsets.only(top: 12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: RawText('${o['driverName']}', style: context.txCard)),
                    const SizedBox(width: 8),
                    Text(formatSar((o['price'] as num? ?? 0).toDouble()), style: context.txCard.copyWith(color: p.primary)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(foregroundColor: p.danger),
                        onPressed: _busy ? null : () => _offer(o, false),
                        child: const Text('رفض'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: FilledButton(onPressed: _busy ? null : () => _offer(o, true), child: const Text('قبول'))),
                  ],
                ),
              ],
            ),
          ),
        ),
    ];
  }

  Widget _steps(HarajPalette p, String status, bool isRide) {
    final labels = isRide
        ? const ['تم القبول', 'الكابتن قادم', 'في الرحلة', 'وصلت']
        : const ['تم القبول', 'في الطريق للاستلام', 'في الطريق للتسليم', 'تم التسليم'];
    final at = switch (status) { 'assigned' => 1, 'onTheWay' => 2, 'delivered' => 3, _ => 0 };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          Expanded(
            child: Column(
              children: [
                Container(
                  height: fine('trackStep'),
                  decoration: BoxDecoration(
                    color: i <= at ? fineColor('trackStepOn') ?? p.primary : p.border,
                    borderRadius: BorderRadius.circular(fine('trackStep') / 2),
                  ),
                ),
                const SizedBox(height: 4),
                Text(labels[i],
                    textAlign: TextAlign.center,
                    style: context.txTiny.copyWith(color: i <= at ? p.ink : p.muted)),
              ],
            ),
          ),
          if (i < labels.length - 1) const SizedBox(width: 4),
        ],
      ],
    );
  }

  Widget _driverCard(HarajPalette p, Map<String, dynamic> d, String status) {
    final v = d['vehicle'] is Map ? Map<String, dynamic>.from(d['vehicle'] as Map) : const <String, dynamic>{};
    final rating = d['driverRating'] is Map ? d['driverRating'] as Map : const {};
    final phone = d['driverPhone']?.toString() ?? '';
    final plate = (v['plate'] ?? '').toString();
    final carLine = [
      (v['color'] ?? '').toString(),
      (v['model'] ?? '').toString(),
      (d['vehicleLabel'] ?? '').toString(),
    ].where((x) => x.trim().isNotEmpty).join(' • ');
    final reviews = (rating['count'] as num?)?.toInt() ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _avatar(d, fine('trackFace')),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RawText('${d['driverName'] ?? uiText('الكابتن')}', style: context.txCard.fine('trackName')),
                  if (carLine.isNotEmpty) RawText(carLine, style: context.txSub),
                  if (fineOn('trackRate') && rating['avg'] != null && reviews > 0)
                    Text('★ ${rating['avg']} • $reviews تقييم', style: context.txSub.copyWith(color: p.gold)),
                ],
              ),
            ),
          ],
        ),
        if (phone.isNotEmpty && status != 'delivered') ...[
          const SizedBox(height: 12),
          EvenGrid(columns: fineOn('trackSms') ? 2 : 1, children: [
            FilledButton.icon(
              onPressed: () => contactPhone(context, phone),
              icon: const Icon(Icons.call_rounded, size: 20),
              label: const Text('اتصال'),
            ),
            if (fineOn('trackSms')) OutlinedButton.icon(
              onPressed: () => contactPhone(context, phone, sms: true),
              icon: const Icon(Icons.sms_rounded, size: 20),
              label: const Text('رسالة'),
            ),
          ]),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            // بشكل لوحة الدولة ليسهل التعرف على السيارة.
            if (plate.isNotEmpty)
              VehiclePlate(plate: plate, iso: '${v['country'] ?? widget.st.countryIso}', kind: '${v['kind'] ?? ''}', scale: fine('trackPlate')),
            if (d['remainingKm'] != null && status != 'delivered') TagChip('على بعد ${d['remainingKm']} كم', icon: Icons.near_me_rounded),
            if (d['driver'] != null && d['stale'] == true)
              TagChip('انقطع موقع الكابتن منذ ${math.max(1, ((d['locationAgeSec'] as num? ?? 120) / 60).round())} د', icon: Icons.location_off_rounded, color: p.gold)
            else if (d['driver'] != null)
              TagChip('الموقع مباشر الآن', icon: Icons.my_location_rounded, color: p.success),
          ],
        ),
      ],
    );
  }
}

class _LatLngTween extends Tween<LatLng> {
  _LatLngTween({super.end});

  @override
  LatLng lerp(double t) =>
      LatLng(begin!.latitude + (end!.latitude - begin!.latitude) * t, begin!.longitude + (end!.longitude - begin!.longitude) * t);
}

/// رادار البحث عن كابتن: دوائر تتسع وتتلاشى حول نقطة الالتقاء.
class _RadarPainter extends CustomPainter {
  final double t;
  final Color color;
  _RadarPainter(this.t, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final maxR = size.shortestSide / 2;
    for (var i = 0; i < 3; i++) {
      final v = (t + i / 3) % 1;
      final paint = Paint()
        ..color = color.withValues(alpha: (1 - v) * 0.35)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(c, maxR * v, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter old) => old.t != t || old.color != color;
}
