import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import 'rides/parcel_widgets.dart';
import 'rides/uber_ride_page.dart' show RoutePath;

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
  Timer? _timer;
  Timer? _clock;
  bool _follow = true;
  bool _busy = false;
  bool _mapReady = false;
  bool _ratingAsked = false;
  RoutePath? _route;
  String _routeFor = '';

  HarajState get st => widget.st;
  String get _base => '/api/requests/shipping/${Uri.encodeComponent(widget.requestId)}';

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _load());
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
    try {
      final d = await st.api.get('$_base/track');
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
      });
      final pickup = _pt(d['pickup']);
      final dropoff = _pt(d['dropoff']);
      final key = '$pickup$dropoff';
      if (pickup != null && dropoff != null && key != _routeFor) {
        _routeFor = key;
        RoutePath.fetch(pickup, dropoff).then((r) {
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
      if (status == 'delivered' && d['rated'] != true && !_ratingAsked && d['driverId'] != null) {
        _ratingAsked = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _rate());
      }
      if (status == 'delivered' || status == 'cancelled') _timer?.cancel();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  void _fitAll() {
    if (!_mapReady) return;
    final pts = <LatLng>[...?_route?.points, ...[_pt(_data?['pickup']), _pt(_data?['dropoff'])].whereType<LatLng>()];
    if (pts.length < 2) return;
    try {
      _map.fitCamera(CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(pts),
        padding: EdgeInsets.fromLTRB(50, 120, 50, MediaQuery.of(context).size.height * 0.48),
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
    const reasons = ['تأخر الكابتن', 'غيّرت خطتي', 'طلبت بالخطأ', 'وجدت وسيلة أخرى', 'سبب آخر'];
    final reason = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('لماذا تريد الإلغاء؟', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
            ),
            for (final r in reasons)
              ListTile(leading: const Icon(Icons.radio_button_off_rounded), title: Text(r), onTap: () => Navigator.pop(ctx, r)),
            Padding(
              padding: const EdgeInsets.all(12),
              child: OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('الرجوع دون إلغاء')),
            ),
          ],
        ),
      ),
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
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final p = ctx.palette;
          return Padding(
            padding: EdgeInsets.fromLTRB(18, 0, 18, 18 + MediaQuery.of(ctx).viewInsets.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _avatar(d?['driverAvatar']?.toString() ?? '', 34),
                const SizedBox(height: 8),
                Text('كيف كانت رحلتك مع ${d?['driverName'] ?? 'الكابتن'}؟',
                    textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: p.ink)),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 1; i <= 5; i++)
                      IconButton(
                        iconSize: 38,
                        onPressed: () => set(() => stars = i),
                        icon: Icon(i <= stars ? Icons.star_rounded : Icons.star_outline_rounded, color: const Color(0xFFF59E0B)),
                      ),
                  ],
                ),
                Text(const ['', 'سيئة', 'مقبولة', 'جيدة', 'ممتازة', 'رائعة جداً'][stars], style: TextStyle(color: p.muted)),
                const SizedBox(height: 10),
                TextField(
                  controller: comment,
                  maxLength: 300,
                  maxLines: 2,
                  decoration: const InputDecoration(hintText: 'تعليق اختياري للكابتن'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('إرسال التقييم'),
                ),
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لاحقاً')),
              ],
            ),
          );
        },
      ),
    );
    final text = comment.text.trim();
    comment.dispose();
    if (ok != true || !mounted) return;
    try {
      await st.api.post('$_base/rate', {'stars': stars, 'comment': text});
      if (!mounted) return;
      showAppSnack(context, 'شكراً لتقييمك ⭐');
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  Widget _avatar(String url, double r) => CircleAvatar(
        radius: r,
        backgroundColor: const Color(0xFFE5E7EB),
        backgroundImage: url.startsWith('https://') ? NetworkImage(url) : null,
        child: url.startsWith('https://') ? null : Icon(Icons.person_rounded, size: r, color: const Color(0xFF6B7280)),
      );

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
              initialCenter: car ?? pickup ?? const LatLng(24.7136, 46.6753),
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
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'sa.haraj.haraj_saudi_app',
              ),
              if (_route != null)
                PolylineLayer(polylines: [
                  Polyline(
                    points: _route!.points,
                    strokeWidth: 5,
                    color: p.ink.withValues(alpha: 0.75),
                    borderStrokeWidth: 2,
                    borderColor: Colors.white,
                  ),
                ]),
              if (track.length > 1)
                PolylineLayer(polylines: [Polyline(points: track, strokeWidth: 5, color: p.primary)]),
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
                  if (pickup != null) Marker(point: pickup, width: 24, height: 24, child: _pin(false)),
                  if (dropoff != null) Marker(point: dropoff, width: 24, height: 24, child: _pin(true)),
                  if (car != null)
                    Marker(
                      point: car,
                      width: 50,
                      height: 50,
                      child: Transform.rotate(
                        angle: (((d?['driver'] as Map?)?['heading'] as num?)?.toDouble() ?? 0) * math.pi / 180,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: p.ink,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 10, spreadRadius: 2)],
                          ),
                          child: Icon(isRide ? Icons.local_taxi_rounded : Icons.local_shipping_rounded, color: Colors.white, size: 24),
                        ),
                      ),
                    ),
                ],
              ),
              const RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap')]),
            ],
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                children: [
                  Material(
                    color: p.card,
                    shape: const CircleBorder(),
                    elevation: 4,
                    child: IconButton(onPressed: () => Navigator.maybePop(context), icon: Icon(Icons.arrow_forward_rounded, color: p.ink)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Material(
                      color: p.card,
                      elevation: 4,
                      borderRadius: BorderRadius.circular(24),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        child: Text(
                          _headline(status, isRide, d),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w900, color: p.ink),
                        ),
                      ),
                    ),
                  ),
                  if (!_follow && car != null) ...[
                    const SizedBox(width: 8),
                    Material(
                      color: p.card,
                      shape: const CircleBorder(),
                      elevation: 4,
                      child: IconButton(
                        onPressed: () {
                          setState(() => _follow = true);
                          _map.move(car, 16);
                        },
                        icon: Icon(Icons.my_location_rounded, color: p.primary),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          DraggableScrollableSheet(
            initialChildSize: 0.44,
            minChildSize: 0.2,
            maxChildSize: 0.88,
            snap: true,
            builder: (context, scroll) => DecoratedBox(
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
                boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 24, offset: Offset(0, -4))],
              ),
              child: ListView(
                controller: scroll,
                padding: EdgeInsets.fromLTRB(16, 8, 16, 18 + MediaQuery.of(context).padding.bottom),
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 5,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(color: p.border, borderRadius: BorderRadius.circular(3)),
                    ),
                  ),
                  if (_error != null && d == null) ...[
                    Text(_error!, style: TextStyle(color: p.danger)),
                    TextButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                  ],
                  if (d == null && _error == null) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
                  if (d != null) ..._sheet(p, d, status, isRide),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pin(bool square) => Container(
        decoration: BoxDecoration(
          color: Colors.black,
          shape: square ? BoxShape.rectangle : BoxShape.circle,
          borderRadius: square ? BorderRadius.circular(4) : null,
          boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6)],
        ),
        alignment: Alignment.center,
        child: Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: Colors.white, shape: square ? BoxShape.rectangle : BoxShape.circle),
        ),
      );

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
    final hasCodes = (d['pickupCode'] ?? '').toString().isNotEmpty || (d['deliveryCode'] ?? '').toString().isNotEmpty;
    final parcel = d['parcel'] is Map ? Map<String, dynamic>.from(d['parcel'] as Map) : null;
    final pickupPhotos = [for (final x in (d['pickupPhotos'] as List? ?? const [])) x.toString()];
    final deliveryPhotos = [for (final x in (d['deliveryPhotos'] as List? ?? const [])) x.toString()];
    final price = d['price'];
    return [
      if (status == 'pending') ..._searching(p, d, offers),
      if (status == 'assigned' || status == 'onTheWay' || status == 'delivered') ...[
        _steps(p, status, isRide),
        const SizedBox(height: 14),
        _driverCard(p, d, status),
      ],
      if (status == 'cancelled')
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(children: [
            Icon(Icons.cancel_rounded, color: p.danger, size: 44),
            const SizedBox(height: 6),
            Text('أُلغي هذا الطلب', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: p.ink)),
          ]),
        ),
      const SizedBox(height: 12),
      // ملخص الرحلة: من وإلى، والسعر، وطريقة الدفع.
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: p.border)),
        child: Column(
          children: [
            Row(children: [
              _pin(false),
              const SizedBox(width: 10),
              Expanded(child: Text(widget.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.ink, fontWeight: FontWeight.w700))),
            ]),
            if (_route != null) ...[
              const SizedBox(height: 6),
              Row(children: [
                Icon(Icons.route_rounded, size: 18, color: p.muted),
                const SizedBox(width: 8),
                Text('${_route!.km.toStringAsFixed(1)} كم • نحو ${_route!.minutes} دقيقة', style: TextStyle(color: p.muted, fontSize: 12.5)),
              ]),
            ],
            const Divider(height: 18),
            Row(children: [
              Icon(Icons.payments_rounded, color: p.success),
              const SizedBox(width: 8),
              Expanded(child: Text('الدفع كاش للكابتن', style: TextStyle(color: p.ink, fontWeight: FontWeight.w700))),
              Text(price == null ? '—' : formatSar((price as num).toDouble()),
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: p.ink)),
            ]),
          ],
        ),
      ),
      if (hasCodes && status != 'cancelled') ...[
        const SizedBox(height: 12),
        HandoverCodesCard(
          pickupCode: d['pickupCode']?.toString() ?? '',
          deliveryCode: d['deliveryCode']?.toString() ?? '',
          recipientName: parcel?['recipientName']?.toString() ?? '',
          recipientPhone: parcel?['recipientPhone']?.toString() ?? '',
          status: status,
        ),
      ],
      if (pickupPhotos.isNotEmpty || deliveryPhotos.isNotEmpty) ...[
        const SizedBox(height: 12),
        NetPhotosRow(title: 'صور الكابتن عند الاستلام', urls: pickupPhotos),
        if (pickupPhotos.isNotEmpty) const SizedBox(height: 8),
        NetPhotosRow(title: 'صور الكابتن عند التسليم', urls: deliveryPhotos),
      ],
      if (parcel != null) ...[
        const SizedBox(height: 12),
        ParcelSummary(parcel: parcel),
      ],
      if (status == 'delivered' && d['rated'] != true && d['driverId'] != null) ...[
        const SizedBox(height: 12),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: _rate,
          icon: const Icon(Icons.star_rounded),
          label: const Text('قيّم الكابتن'),
        ),
      ],
      if (status == 'delivered' && d['myRating'] is Map) ...[
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('تقييمك: ', style: TextStyle(color: p.muted)),
          for (var i = 1; i <= 5; i++)
            Icon(i <= ((d['myRating'] as Map)['stars'] as num? ?? 0) ? Icons.star_rounded : Icons.star_outline_rounded,
                color: const Color(0xFFF59E0B), size: 20),
        ]),
      ],
      if (d['cancelable'] == true) ...[
        const SizedBox(height: 14),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: p.danger,
            side: BorderSide(color: p.danger.withValues(alpha: 0.5)),
            minimumSize: const Size.fromHeight(48),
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
                Text(st.tx('ride.searching', 'نبحث لك عن كابتن'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 19, color: p.ink)),
                Text(hint, style: TextStyle(color: p.muted, fontSize: 12.5)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: p.border.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(20)),
            child: Text('$mm:$ss', textDirection: TextDirection.ltr, style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
          ),
        ],
      ),
      const SizedBox(height: 12),
      ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(minHeight: 4, color: p.ink, backgroundColor: p.border)),
      if (slow) ...[
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: p.gold.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Icon(Icons.hourglass_bottom_rounded, color: p.gold),
            const SizedBox(width: 8),
            Expanded(
              child: Text('الكباتن مشغولون حالياً. يمكنك الانتظار أكثر أو إلغاء الطلب والمحاولة لاحقاً.',
                  style: TextStyle(color: p.ink, fontSize: 12.5)),
            ),
          ]),
        ),
      ],
      for (final o in offers)
        Card(
          margin: const EdgeInsets.only(top: 10),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                const CircleAvatar(child: Icon(Icons.local_taxi_rounded)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${o['driverName']}', style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
                    Text('يعرض ${o['price']} ر.س • كاش', style: TextStyle(color: p.muted, fontSize: 12.5)),
                  ]),
                ),
                TextButton(onPressed: _busy ? null : () => _offer(o, false), child: Text('رفض', style: TextStyle(color: p.danger))),
                FilledButton(onPressed: _busy ? null : () => _offer(o, true), child: const Text('قبول')),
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
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          Expanded(
            child: Column(
              children: [
                Container(
                  height: 5,
                  decoration: BoxDecoration(
                    color: i <= at ? p.ink : p.border,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 5),
                Text(labels[i],
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: TextStyle(fontSize: 10.5, fontWeight: i == at ? FontWeight.w900 : FontWeight.w600, color: i <= at ? p.ink : p.muted)),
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
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            _avatar(d['driverAvatar']?.toString() ?? '', 30),
            if (rating['avg'] != null)
              PositionedDirectional(
                bottom: -8,
                start: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: p.card,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4)],
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.star_rounded, size: 13, color: Color(0xFFF59E0B)),
                    Text('${rating['avg']}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: p.ink)),
                  ]),
                ),
              ),
          ],
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${d['driverName'] ?? 'الكابتن'}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5, color: p.ink)),
              if (carLine.isNotEmpty) Text(carLine, style: TextStyle(color: p.muted, fontSize: 12.5)),
              if ((rating['count'] ?? 0) is num && (rating['count'] as num) > 0)
                Text('${rating['count']} تقييم', style: TextStyle(color: p.muted, fontSize: 11.5)),
              if (d['remainingKm'] != null && status != 'delivered')
                Text('على بعد ${d['remainingKm']} كم', style: TextStyle(color: p.ink, fontSize: 12.5, fontWeight: FontWeight.w700)),
              if (d['stale'] == true)
                Text('لم يصل تحديث من الكابتن منذ دقيقتين', style: TextStyle(color: p.gold, fontSize: 11.5)),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (plate.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.black87, width: 1.6),
                ),
                child: Text(plate, style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
              ),
            const SizedBox(height: 8),
            if (phone.isNotEmpty && status != 'delivered')
              Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton.filledTonal(
                  tooltip: 'رسالة نصية',
                  onPressed: () => launchUrl(Uri(scheme: 'sms', path: phone)),
                  icon: const Icon(Icons.sms_rounded, size: 20),
                ),
                IconButton.filled(
                  tooltip: 'اتصال',
                  onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone)),
                  icon: const Icon(Icons.call_rounded, size: 20),
                ),
              ]),
          ],
        ),
      ],
    );
  }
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
