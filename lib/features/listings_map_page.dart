import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/api_client.dart' show friendlyError;
import '../core/fine_look.dart';
import '../core/listing_finder.dart';
import '../core/remote_control.dart';
import '../core/ui_text.dart';
import '../main.dart';
import 'listing_search.dart';
import 'location_gate.dart';
import 'maps/app_map.dart';
import 'shared/uia_widgets.dart';

/// نطاقات «القريبة مني» بالكيلومتر، ويُضاف إليها ما تختاره الإدارة.
const kNearKm = <double>[5, 10, 25, 50, 100];

/// إعلانات متقاربة على الشاشة تظهر كصورة واحدة عليها العدد.
class PinGroup {
  final LatLng point;
  final List<ListingItem> items;
  PinGroup(this.point, this.items);
}

/// يجمع ما تقل المسافة بينه عن مساحة الصورة وسعرها [cell] عند هذا التقريب. أول إعلان في المجموعة يحدد مكانها وصورتها.
List<PinGroup> groupPins(List<ListingItem> items, double zoom, Size cell) {
  final scale = 256 * math.pow(2, zoom);
  math.Point<double> px(LatLng p) {
    final s = math.sin(p.latitudeInRad).clamp(-0.9999, 0.9999);
    return math.Point((p.longitude + 180) / 360 * scale, (0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * scale);
  }

  final groups = <(math.Point<double>, PinGroup)>[];
  for (final l in items) {
    final at = l.location!.latLng;
    final p = px(at);
    final near = groups.where((g) => (g.$1.x - p.x).abs() < cell.width && (g.$1.y - p.y).abs() < cell.height).firstOrNull;
    if (near != null) {
      near.$2.items.add(l);
    } else {
      groups.add((p, PinGroup(at, [l])));
    }
  }
  return [for (final g in groups) g.$2];
}

/// خريطة الإعلانات: صورة كل منتج وسعره في مكانه، لكل ما في المنطقة الظاهرة أو ضمن نطاق من موقعي.
class ListingsMapPage extends StatefulWidget {
  final HarajState st;

  /// تُفتح على «القريبة مني» بالنطاق الذي حددته الإدارة.
  final bool near;
  const ListingsMapPage(this.st, {super.key, this.near = false});

  @override
  State<ListingsMapPage> createState() => _ListingsMapPageState();
}

class _ListingsMapPageState extends State<ListingsMapPage> {
  final _map = MapController();
  final _cards = PageController(viewportFraction: fine('mapCardWidth'));
  Timer? _wait;
  int _run = 0;
  bool _ready = false;

  List<ListingItem> _items = const [];
  int _total = 0;
  bool _loading = false;
  String? _error;
  String? _selected;

  /// مجموعة ضُغطت ولا تتفرق بالتقريب: تُعرض بطاقاتها وحدها.
  List<String>? _only;
  double _km = 0;
  double _zoom = 11;
  String _filters = '';

  HarajState get st => widget.st;
  String _filterKey() => st.listingFilters.toString();

  @override
  void initState() {
    super.initState();
    _filters = _filterKey();
    _km = st.nearbyKm;
    st.addListener(_onState);
  }

  @override
  void dispose() {
    st.removeListener(_onState);
    _wait?.cancel();
    _run++;
    _map.dispose();
    _cards.dispose();
    super.dispose();
  }

  void _onState() {
    if (!mounted) return;
    if (!st.mapOnline) return setState(_showLoaded);
    if (_filters == _filterKey()) return;
    _filters = _filterKey();
    _later();
  }

  void _later() {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 400), _load);
  }

  /// بلا خادم (المعاينة والوضع التجريبي): المحمّل نفسه.
  void _showLoaded() {
    _items = [
      for (final l in st.filtered)
        if (l.location != null && (_km == 0 || (st.distanceKmTo(l) ?? double.infinity) <= _km)) l,
    ];
    _total = _items.length;
  }

  Future<void> _load() async {
    _wait?.cancel();
    if (!mounted || !_ready) return;
    if (!st.mapOnline) return setState(_showLoaded);
    final run = ++_run;
    final b = _map.camera.visibleBounds;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ListingBatch r = await st.findOnMap(
        // من الرئيسية: أقسام القسم المفتوح. من «القريبة مني»: كل الإعلانات.
        section: !widget.near,
        km: _km,
        box: [b.south.clamp(-90, 90), b.west.clamp(-180, 180), b.north.clamp(-90, 90), b.east.clamp(-180, 180)],
      );
      if (!mounted || run != _run) return;
      setState(() {
        _items = [for (final l in r.items) if (l.location != null) l];
        _total = r.total;
        _only = null;
        if (!_items.any((l) => l.id == _selected)) _selected = null;
      });
      _toCard();
    } catch (e) {
      if (mounted && run == _run) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted && run == _run) setState(() => _loading = false);
    }
  }

  Future<void> _start() async {
    _ready = true;
    if (widget.near && _km == 0) return _pickNear(setting('client.nearKm', 25).toDouble());
    if (_km > 0) _fitNear();
    await _load();
  }

  Future<void> _pickNear(double km) async {
    if (km > 0 && st.userLocation == null) {
      final pt = await requireLocation(context, st, reason: 'نحتاج موقعك لعرض الإعلانات القريبة منك.');
      if (!mounted) return;
      if (pt == null) return _load();
    }
    setState(() {
      _km = km;
      _selected = null;
    });
    if (km > 0) _fitNear();
    await _load();
  }

  void _fitNear() {
    final me = st.userLocation;
    if (me == null) return;
    const d = Distance();
    final reach = _km * 1000 * math.sqrt2;
    _map.fitCamera(CameraFit.bounds(
      bounds: LatLngBounds(d.offset(me.latLng, reach, 45), d.offset(me.latLng, reach, 225)),
      padding: const EdgeInsets.fromLTRB(8, 90, 8, 130),
    ));
    _zoom = _map.camera.zoom;
  }

  Future<void> _toMe() async {
    final pt = st.userLocation ?? await requireLocation(context, st, reason: 'نحتاج موقعك لعرض الإعلانات القريبة منك.');
    if (pt == null || !mounted) return;
    _map.move(pt.latLng, 13);
    await _load();
  }

  void _tap(PinGroup g) {
    if (g.items.length > 1) {
      final at = g.items.first.location!;
      final apart = g.items.any((l) => at.distanceTo(l.location!) > 40);
      if (apart && _zoom < 17) {
        _map.move(g.point, math.min(_zoom + 2, 18));
        _later();
        return;
      }
      setState(() => _only = [for (final l in g.items) l.id]);
    } else {
      setState(() => _only = null);
    }
    setState(() => _selected = g.items.first.id);
    _toCard();
  }

  /// تقليب البطاقات يحدد صورة الإعلان، ويُحضرها إن كانت خارج المنطقة الظاهرة.
  void _onCard(ListingItem l) {
    setState(() => _selected = l.id);
    final at = l.location!.latLng;
    if (!_map.camera.visibleBounds.contains(at)) _map.move(at, _map.camera.zoom);
  }

  List<ListingItem> get _shownCards => _only == null ? _items : [for (final l in _items) if (_only!.contains(l.id)) l];

  void _toCard() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_cards.hasClients) return;
        final i = _shownCards.indexWhere((l) => l.id == _selected);
        _cards.jumpToPage(math.max(0, i));
      });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final me = st.userLocation;
    final center = me?.latLng ?? st.filtered.where((l) => l.location != null).firstOrNull?.location!.latLng ?? kDefaultMapCenter;
    final pin = fine('mapPin');
    final priceH = fineOn('mapPriceShow') ? MediaQuery.textScalerOf(context).scale(fine('mapPriceText')) * 1.5 + 8 : 0.0;
    final groups = fineOn('mapGroup')
        ? groupPins(_items, _zoom, Size(math.max(pin, priceH == 0 ? 0 : 76), pin + priceH))
        : [for (final l in _items) PinGroup(l.location!.latLng, [l])];
    // المختار فوق غيره.
    bool picked(PinGroup g) => g.items.any((l) => l.id == _selected);
    groups.sort((a, b) => (picked(a) ? 1 : 0) - (picked(b) ? 1 : 0));
    final cards = _shownCards;
    final empty = _items.isEmpty && !_loading && _ready;
    return Scaffold(
      appBar: AppBar(title: Text('الإعلانات على الخريطة ($_total)')),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: center,
              initialZoom: _zoom,
              maxZoom: 19,
              onMapReady: () => WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _start();
              }),
              onTap: (_, __) => setState(() {
                _selected = null;
                _only = null;
              }),
              onPositionChanged: (camera, byHand) {
                // التجميع يتغير مع التقريب، لا مع كل حركة.
                if ((camera.zoom - _zoom).abs() >= 0.25) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) setState(() => _zoom = camera.zoom);
                  });
                }
                if (byHand && _km == 0) _later();
              },
            ),
            children: [
              AppTileLayer(st: st),
              if (_km > 0 && me != null && fineOn('mapCircleShow'))
                CircleLayer(circles: [
                  CircleMarker(
                    point: me.latLng,
                    radius: _km * 1000,
                    useRadiusInMeter: true,
                    color: p.primary.withValues(alpha: 0.08),
                    borderColor: p.primary.withValues(alpha: 0.6),
                    borderStrokeWidth: 2,
                  ),
                ]),
              MarkerLayer(
                markers: [
                  if (me != null)
                    Marker(
                      point: me.latLng,
                      width: 28,
                      height: 28,
                      child: Container(
                        decoration: BoxDecoration(
                          color: p.verifiedBlue,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: [BoxShadow(color: p.verifiedBlue.withValues(alpha: 0.4), blurRadius: 10, spreadRadius: 4)],
                        ),
                      ),
                    ),
                  for (final g in groups)
                    Marker(
                      key: ValueKey(g.items.first.id),
                      point: g.point,
                      width: math.max(104, pin + 24),
                      height: pin + 16 + priceH,
                      alignment: Alignment.topCenter,
                      child: Semantics(
                        button: true,
                        child: GestureDetector(onTap: () => _tap(g), child: _ProductPin(group: g, selected: picked(g))),
                      ),
                    ),
                ],
              ),
              const AppMapAttribution(),
            ],
          ),
          PositionedDirectional(
            end: fine('mapTopSide'),
            top: 12,
            start: fine('mapTopSide'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (fineOn('mapSearchShow')) ...[
                  Material(elevation: fine('mapFieldShadow'), borderRadius: BorderRadius.circular(fine('mapFieldRadius')), child: ListingSearchField(st, look: 'mapField')),
                  SizedBox(height: fine('mapTopGap')),
                ],
                if (fineOn('mapNearShow') || st.listingFilters.isNotEmpty) ...[
                  _NearBar(st: st, km: _km, onPick: _pickNear),
                  SizedBox(height: fine('mapTopGap')),
                ],
                if (_loading) ...[const LinearProgressIndicator(minHeight: 3), const SizedBox(height: 8)],
                if (_error != null || empty) ...[
                  Material(
                    color: p.card,
                    borderRadius: BorderRadius.circular(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InfoNote(_error != null ? Icons.wifi_off_rounded : Icons.search_off_rounded,
                            _error ?? (_km > 0 ? 'لا توجد إعلانات ضمن هذا النطاق. جرّب نطاقاً أوسع.' : 'لا توجد إعلانات في هذه المنطقة. حرّك الخريطة أو صغّرها.')),
                        if (_error != null) TextButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                MapButton(tooltip: 'موقعي', icon: Icons.my_location_rounded, color: p.primary, onPressed: _toMe),
                const SizedBox(height: 8),
                MapLayerToggle(st: st),
              ],
            ),
          ),
          if (cards.isNotEmpty && (fineOn('mapCardsShow') || _selected != null))
            PositionedDirectional(
              start: 0,
              end: 0,
              // فوق سطر مصدر الخريطة، فإظهاره شرط من مزوديها.
              bottom: fine('mapCardLift'),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_total > _items.length)
                    Container(
                      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(color: p.card.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(20)),
                      child: _km > 0
                          ? Text('يظهر أقرب ${_items.length} من $_total إعلان', style: context.txSub)
                          : Text('يظهر ${_items.length} من $_total. قرّب الخريطة لترى البقية.', style: context.txSub),
                    ),
                  SizedBox(
                    height: math.max(fine('mapCardPhoto'), MediaQuery.textScalerOf(context).scale(84 * math.max(1, fine('mapCardText')))) + 8,
                    child: PageView.builder(
                      controller: _cards,
                      itemCount: cards.length,
                      onPageChanged: (i) => _onCard(cards[i]),
                      itemBuilder: (_, i) => _ListingMapCard(st: st, item: cards[i], selected: cards[i].id == _selected),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// «كل المنطقة» أو نطاق من موقعي، ومسح التصفية القادمة من الرئيسية.
class _NearBar extends StatefulWidget {
  final HarajState st;
  final double km;
  final ValueChanged<double> onPick;
  const _NearBar({required this.st, required this.km, required this.onPick});

  @override
  State<_NearBar> createState() => _NearBarState();
}

class _NearBarState extends State<_NearBar> {
  final _picked = GlobalKey();

  /// النطاق المختار يبقى ظاهراً داخل الشريط.
  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _picked.currentContext;
        if (mounted && c != null) Scrollable.ensureVisible(c, alignment: 0.5, duration: const Duration(milliseconds: 200));
      });

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(_NearBar old) {
    super.didUpdateWidget(old);
    if (old.km != widget.km) _reveal();
  }

  @override
  Widget build(BuildContext context) {
    final _NearBar(:st, :km, :onPick) = widget;
    final options = {0.0, ...kNearKm, setting('client.nearKm', 25).toDouble(), km}.toList()..sort();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          if (st.listingFilters.isNotEmpty) ...[
            _NearChip(icon: Icons.clear_all_rounded, label: const Text('مسح التصفية'), onTap: st.clearFilters),
            SizedBox(width: fine('mapNearGap')),
          ],
          if (fineOn('mapNearShow'))
            for (final v in options) ...[
              _NearChip(
                key: km == v ? _picked : null,
                icon: v == 0 ? null : Icons.near_me_rounded,
                label: v == 0 ? const Text('المنطقة الظاهرة') : Text('${v.toInt()} كم'),
                tooltip: v == 0 ? null : 'القريبة مني',
                on: km == v,
                onTap: () => onPick(v),
              ),
              SizedBox(width: fine('mapNearGap')),
            ],
        ],
      ),
    );
  }
}

/// زر في شريط «القريبة مني»، بمقاسه وخطه وألوانه من الاستوديو.
class _NearChip extends StatelessWidget {
  final IconData? icon;
  final Widget label;
  final String? tooltip;
  final bool on;
  final VoidCallback onTap;
  const _NearChip({super.key, this.icon, required this.label, this.tooltip, this.on = false, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    final ink = on ? fineColor('mapNearPickInk') ?? Colors.white : context.tint('mapNearInk') ?? p.ink;
    final line = fine('mapNearLine');
    final radius = BorderRadius.circular(fine('mapNearRadius'));
    final chip = Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? fineColor('mapNearPickBg') ?? p.primary : context.tint('mapNearBg') ?? p.card,
        shape: RoundedRectangleBorder(borderRadius: radius, side: line == 0 ? BorderSide.none : BorderSide(color: on ? Colors.transparent : p.border, width: line)),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: SizedBox(
            height: fine('mapNearHeight') * scale,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: fine('mapNearPad')),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null && fineOn('mapNearIconShow')) ...[Icon(icon, size: fine('mapNearIcon'), color: on ? ink : p.primary), const SizedBox(width: 6)],
                DefaultTextStyle.merge(style: TextStyle(fontSize: fine('mapNearText'), height: 1.2, color: ink, fontWeight: on ? FontWeight.w800 : FontWeight.w600).fineFont('mapNear'), child: label),
              ]),
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? chip : Tooltip(message: tooltip!, child: chip);
  }
}

/// صورة المنتج في مكانه وتحتها السعر، وعليها العدد إن كانت مجموعة.
class _ProductPin extends StatelessWidget {
  final PinGroup group;
  final bool selected;
  const _ProductPin({required this.group, required this.selected});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final item = group.items.first;
    final base = fine('mapPin');
    final size = selected ? base + 8 : base;
    final edge = fine('mapPinBorder');
    final radius = fine('mapPinRadius');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Badge(
          isLabelVisible: group.items.length > 1,
          backgroundColor: fineColor('mapGroupBg') ?? p.danger,
          textColor: Colors.white,
          label: Text('${group.items.length}'),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(radius),
              border: edge == 0 ? null : Border.all(color: selected ? p.gold : fineColor('mapPinInk') ?? Colors.white, width: edge),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 3))],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(math.max(0, radius - edge)),
              child: NetworkPhoto(
                url: item.primaryImage,
                width: size,
                height: size,
                decodeWidth: (base * 1.5 * MediaQuery.devicePixelRatioOf(context)).ceil(),
              ),
            ),
          ),
        ),
        if (fineOn('mapPriceShow')) ...[
          const SizedBox(height: 3),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: selected ? p.gold : fineColor('mapPriceBg') ?? p.primary,
              borderRadius: BorderRadius.circular(8),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(formatSar(item.displayPrice), maxLines: 1,
                  style: TextStyle(fontSize: fine('mapPriceText'), height: 1.2, fontWeight: FontWeight.w800, color: fineColor('mapPriceInk') ?? Colors.white)),
            ),
          ),
        ],
      ],
    );
  }
}

class _ListingMapCard extends StatelessWidget {
  final HarajState st;
  final ListingItem item;
  final bool selected;
  const _ListingMapCard({required this.st, required this.item, required this.selected});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final km = st.distanceKmTo(item);
    final photo = fine('mapCardPhoto');
    return Card(
      elevation: 6,
      // غير شفافة: تحتها خريطة لا خلفية التطبيق.
      color: p.card.withValues(alpha: 1),
      margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(fine('mapCardRadius')),
        side: selected ? BorderSide(color: p.gold, width: 2) : BorderSide.none,
      ),
      child: InkWell(
        onTap: () => Navigator.push(context, stateRoute(st, () => ListingDetailPage(st, item))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NetworkPhoto(url: item.primaryImage, width: photo, decodeWidth: (photo * 1.5 * MediaQuery.devicePixelRatioOf(context)).ceil()),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  RawText(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.txStrong.fine('mapCardText')),
                  const SizedBox(height: 2),
                  Text(formatSar(item.displayPrice), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.txCard.fine('mapCardText', p.primary)),
                  RawText(
                    [
                      if (km != null) km < 1 ? '${(km * 1000).round()} م' : '${km.toStringAsFixed(1)} كم',
                      if (item.district.isNotEmpty) item.district,
                      if (item.gov.isNotEmpty) item.gov,
                    ].join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.txSub.fine('mapCardText'),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}
