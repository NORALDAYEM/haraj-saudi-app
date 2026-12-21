import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import 'rides/parcel_widgets.dart';

/// متابعة حركة سيارة الشحن مباشرة على الخريطة (تحديث كل 5 ثوانٍ)،
/// مع عروض السائقين قبل التعيين.
class TrackShipmentPage extends StatefulWidget {
  final HarajState st;
  final String requestId;
  final String title;
  const TrackShipmentPage(this.st, {super.key, required this.requestId, required this.title});

  @override
  State<TrackShipmentPage> createState() => _TrackShipmentPageState();
}

class _TrackShipmentPageState extends State<TrackShipmentPage> {
  final _map = MapController();
  Map<String, dynamic>? _data;
  String? _error;
  Timer? _timer;
  bool _follow = true;
  bool _accepting = false;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await widget.st.api.get('/api/requests/shipping/${Uri.encodeComponent(widget.requestId)}/track');
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
      });
      final car = _pt(d['driver']);
      if (car != null && _follow) {
        try {
          _map.move(car, _map.camera.zoom);
        } catch (_) {}
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  LatLng? _pt(Object? raw) {
    if (raw is! Map) return null;
    final lat = (raw['lat'] as num?)?.toDouble();
    final lng = (raw['lng'] as num?)?.toDouble();
    return lat == null || lng == null ? null : LatLng(lat, lng);
  }

  Future<void> _acceptOffer(Map offer) async {
    setState(() => _accepting = true);
    try {
      await widget.st.api.post('/api/requests/shipping/${Uri.encodeComponent(widget.requestId)}/accept-offer',
          {'driverId': offer['driverId']});
      if (mounted) showAppSnack(context, 'تم قبول عرض ${offer['driverName']} ✅');
      await widget.st.syncUserData();
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _accepting = false);
    }
  }

  Future<void> _declineOffer(Map offer) async {
    setState(() => _accepting = true);
    try {
      await widget.st.api.post('/api/requests/shipping/${Uri.encodeComponent(widget.requestId)}/decline-offer',
          {'driverId': offer['driverId']});
      if (mounted) showAppSnack(context, 'رفضت السعر، نرسل طلبك للسائق التالي');
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _accepting = false);
    }
  }

  String _dispatchText(Map<String, dynamic> d) {
    final x = d['dispatch'];
    if (x is! Map) return 'بانتظار قبول سائق...';
    if (x['waitingForYou'] == true) return 'السائق عدّل السعر وينتظر موافقتك';
    if (x['mode'] == 'sequential') {
      return 'نرسل طلبك لأقرب سائق متصل (${x['position']} من ${x['total']})... إذا لم يقبل خلال مهلة قصيرة ينتقل للتالي';
    }
    return 'طلبك متاح الآن لكل السائقين القريبين، بانتظار القبول...';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = _data;
    final car = _pt(d?['driver']);
    final pickup = _pt(d?['pickup']);
    final dropoff = _pt(d?['dropoff']);
    final track = [for (final x in (d?['track'] as List? ?? const [])) _pt(x)].whereType<LatLng>().toList();
    final center = car ?? pickup ?? dropoff ?? const LatLng(24.7136, 46.6753);
    final status = d?['status']?.toString() ?? '';
    final offers = (d?['offers'] as List? ?? const []).whereType<Map>().toList();
    final phone = d?['driverPhone']?.toString() ?? '';
    final isParcel = d?['service'] == 'parcel';
    // الطرود ونقل العفش: كود عند الاستلام يُعطى للمندوب، وكود عند المستلم.
    final hasCodes = (d?['pickupCode'] ?? '').toString().isNotEmpty || (d?['deliveryCode'] ?? '').toString().isNotEmpty;
    final parcel = d?['parcel'] is Map ? Map<String, dynamic>.from(d!['parcel'] as Map) : null;
    final pickupPhotos = [for (final x in (d?['pickupPhotos'] as List? ?? const [])) x.toString()];
    final deliveryPhotos = [for (final x in (d?['deliveryPhotos'] as List? ?? const [])) x.toString()];
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: center,
              initialZoom: 13,
              onPositionChanged: (pos, hasGesture) {
                if (hasGesture && _follow) setState(() => _follow = false);
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'sa.haraj.haraj_saudi_app',
              ),
              if (track.length > 1)
                PolylineLayer(polylines: [Polyline(points: track, strokeWidth: 5, color: p.primary.withValues(alpha: 0.8))]),
              if (pickup != null && dropoff != null)
                PolylineLayer(polylines: [
                  Polyline(points: [pickup, dropoff], strokeWidth: 2, color: p.muted.withValues(alpha: 0.6)),
                ]),
              MarkerLayer(
                markers: [
                  if (pickup != null)
                    Marker(point: pickup, width: 40, height: 40, child: Icon(Icons.trip_origin_rounded, color: p.success, size: 30)),
                  if (dropoff != null)
                    Marker(point: dropoff, width: 44, height: 44, child: Icon(Icons.location_on_rounded, color: p.danger, size: 40)),
                  if (car != null)
                    Marker(
                      point: car,
                      width: 54,
                      height: 54,
                      child: Transform.rotate(
                        angle: (((d?['driver'] as Map?)?['heading'] as num?)?.toDouble() ?? 0) * 3.14159 / 180,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF2563EB),
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: const [BoxShadow(color: Color(0x662563EB), blurRadius: 14, spreadRadius: 3)],
                          ),
                          child: const Icon(Icons.local_shipping_rounded, color: Colors.white, size: 26),
                        ),
                      ),
                    ),
                ],
              ),
              const RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap')]),
            ],
          ),
          if (!_follow && car != null)
            PositionedDirectional(
              top: 12,
              end: 12,
              child: FloatingActionButton.small(
                onPressed: () {
                  setState(() => _follow = true);
                  _map.move(car, 15);
                },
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
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.58),
                  child: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null) Text(_error!, style: TextStyle(color: p.danger)),
                      // الطرد: كودا الاستلام والتسليم لصاحب الطلب.
                      if (d != null && hasCodes && status != 'cancelled') ...[
                        HandoverCodesCard(
                          pickupCode: d['pickupCode']?.toString() ?? '',
                          deliveryCode: d['deliveryCode']?.toString() ?? '',
                          recipientName: parcel?['recipientName']?.toString() ?? '',
                          recipientPhone: parcel?['recipientPhone']?.toString() ?? '',
                          status: status,
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (d == null && _error == null) const Center(child: CircularProgressIndicator()),
                      if (d != null && status == 'pending') ...[
                        Row(
                          children: [
                            Icon(Icons.payments_rounded, color: p.success),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text('${d['price'] ?? ''} ر.س • الدفع كاش عند الاستلام',
                                  style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(_dispatchText(Map<String, dynamic>.from(d)), style: TextStyle(color: p.muted, fontSize: 12.5)),
                        if (offers.isEmpty) ...[
                          const SizedBox(height: 8),
                          const LinearProgressIndicator(minHeight: 3),
                        ],
                        for (final o in offers)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const CircleAvatar(child: Icon(Icons.local_taxi_rounded)),
                            title: Text('${o['driverName']} يعرض ${o['price']} ر.س'),
                            subtitle: const Text('كاش عند الاستلام'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextButton(
                                  onPressed: _accepting ? null : () => _declineOffer(o),
                                  child: Text('رفض', style: TextStyle(color: p.danger)),
                                ),
                                FilledButton(
                                  onPressed: _accepting ? null : () => _acceptOffer(o),
                                  child: const Text('قبول'),
                                ),
                              ],
                            ),
                          ),
                      ],
                      if (d != null && status != 'pending') ...[
                        Row(
                          children: [
                            Icon(Icons.local_shipping_rounded, color: p.primary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${d['driverName']}${(d['vehicle'] as Map?)?['plate'] != null ? ' • ${(d['vehicle'] as Map)['plate']}' : ''}',
                                style: TextStyle(fontWeight: FontWeight.w800, color: p.ink),
                              ),
                            ),
                            if (phone.isNotEmpty)
                              IconButton.filledTonal(
                                onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone)),
                                icon: const Icon(Icons.call_rounded),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          switch (status) {
                            'assigned' => isParcel ? 'السائق في طريقه لاستلام الطرد منك' : 'السائق في طريقه للاستلام',
                            'onTheWay' => isParcel ? 'استلم السائق الطرد وهو في الطريق للمستلم' : 'الشحنة في الطريق إليك',
                            'delivered' => isParcel ? 'تم تسليم الطرد للمستلم ✅' : 'تم التوصيل ✅',
                            'cancelled' => 'أُلغي الطلب',
                            _ => status,
                          },
                          style: TextStyle(color: p.muted),
                        ),
                        if (d['remainingKm'] != null)
                          Text('المتبقي ${d['remainingKm']} كم • الوصول خلال ${d['etaMinutes']} دقيقة تقريباً'
                              '${((d['driver'] as Map?)?['speedKmh']) != null ? ' • ${(d['driver'] as Map)['speedKmh']} كم/س' : ''}',
                              style: TextStyle(color: p.ink, fontWeight: FontWeight.w700)),
                        if (d['stale'] == true)
                          Text('لم يصل تحديث من السائق منذ دقيقتين', style: TextStyle(color: p.gold, fontSize: 12)),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: car == null
                              ? null
                              : () => launchUrl(
                                    Uri.parse('https://www.google.com/maps/search/?api=1&query=${car.latitude},${car.longitude}'),
                                    mode: LaunchMode.externalApplication,
                                  ),
                          icon: const Icon(Icons.map_rounded),
                          label: const Text('فتح موقع السائق في خرائط Google'),
                        ),
                      ],
                      if (d != null && (isParcel || pickupPhotos.isNotEmpty || deliveryPhotos.isNotEmpty)) ...[
                        const SizedBox(height: 10),
                        NetPhotosRow(title: 'صور السائق عند الاستلام', urls: pickupPhotos),
                        if (pickupPhotos.isNotEmpty) const SizedBox(height: 8),
                        NetPhotosRow(title: 'صور السائق عند التسليم', urls: deliveryPhotos),
                        if (parcel != null) ...[
                          const SizedBox(height: 10),
                          ParcelSummary(parcel: parcel),
                        ],
                      ],
                    ],
                  ),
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
