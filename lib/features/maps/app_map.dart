import 'dart:async';

import '../../core/ui_text.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../main.dart';
import '../shared/uia_widgets.dart';

/// وسط الخريطة حين لا يُعرف موقع المستخدم (الرياض).
const kDefaultMapCenter = LatLng(24.7136, 46.6753);

/// لون المسار ونقاطه: بلاطات الخريطة فاتحة في الوضعين، فالحبر الداكن ثابت ليبقى واضحاً في الوضع الداكن.
const kMapInk = Color(0xFF0F172A);

extension GeoPointLatLng on GeoPoint {
  LatLng get latLng => LatLng(latitude, longitude);
}

/// إعداد الخرائط من السيرفر: Google أو TomTom (عادي/قمر صناعي) حسب اختيار الإدارة،
/// وإلا OpenStreetMap. كل خرائط التطبيق تقرأ من هنا لتبقى بنفس الشكل.
class MapConfig {
  /// مصدر بلاطات بديل في الاختبارات فقط، حتى لا تطلب الشبكة.
  @visibleForTesting
  static TileProvider Function()? testTiles;

  final String provider;
  final String roadUrl;
  final String? satelliteUrl;
  /// طبقة أسماء الشوارع فوق صور القمر الصناعي (TomTom).
  final String? satelliteOverlayUrl;
  final String attribution;
  final int roadMaxZoom;
  final int satelliteMaxZoom;

  const MapConfig({
    required this.provider,
    required this.roadUrl,
    this.satelliteUrl,
    this.satelliteOverlayUrl,
    required this.attribution,
    this.roadMaxZoom = 19,
    this.satelliteMaxZoom = 19,
  });

  bool get isGoogle => provider == 'google';
  bool get hasSatellite => satelliteUrl != null && satelliteUrl!.isNotEmpty;
  String get attributionText => switch (provider) {
        'google' => '© Google',
        'tomtom' => '© TomTom',
        _ => '© OpenStreetMap',
      };

  static const osm = MapConfig(
    provider: 'osm',
    roadUrl: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    attribution: 'OpenStreetMap',
  );

  static final ValueNotifier<MapConfig> current = ValueNotifier(osm);
  static final ValueNotifier<bool> satellite = ValueNotifier(false);
  static DateTime? _loadedAt;
  static Future<void>? _loading;

  /// تحميل الإعداد مرة كل 6 ساعات (جلسة بلاطات Google تبقى صالحة أياماً).
  static Future<void> ensure(HarajState st) {
    if (!st.liveMode) return Future.value();
    final at = _loadedAt;
    if (at != null && DateTime.now().difference(at) < const Duration(hours: 6)) return Future.value();
    return _loading ??= _load(st).whenComplete(() => _loading = null);
  }

  static Future<void> _load(HarajState st) async {
    try {
      final d = await st.api.get('/api/maps/config');
      final tiles = d['tiles'];
      if (tiles is! Map) return;
      final road = tiles['roadmap']?.toString() ?? '';
      if (!road.startsWith('https://')) return;
      final sat = tiles['satellite']?.toString();
      final overlay = tiles['satelliteOverlay']?.toString();
      final prov = d['provider']?.toString() ?? 'osm';
      final mz = d['maxZoom'] is Map ? d['maxZoom'] as Map : const {};
      final isGoogle = prov == 'google';
      current.value = MapConfig(
        provider: const ['google', 'tomtom'].contains(prov) ? prov : 'osm',
        roadUrl: road,
        satelliteUrl: sat != null && sat.startsWith('https://') ? sat : null,
        satelliteOverlayUrl: overlay != null && overlay.startsWith('https://') ? overlay : null,
        attribution: d['attribution']?.toString() ?? 'OpenStreetMap',
        roadMaxZoom: (mz['roadmap'] as num?)?.toInt() ?? (isGoogle ? 22 : 19),
        satelliteMaxZoom: (mz['satellite'] as num?)?.toInt() ?? (isGoogle ? 22 : 19),
      );
      if (!current.value.hasSatellite) satellite.value = false;
      _loadedAt = DateTime.now();
    } catch (_) {
      // تبقى OpenStreetMap عند تعذر الاتصال.
    }
  }
}

/// ألوان الخريطة التي تختارها الإدارة (مصفوفات ألوان).
const _tints = <String, List<double>>{
  'soft': [0.75, 0.18, 0.02, 0, 22, 0.08, 0.85, 0.02, 0, 22, 0.08, 0.18, 0.69, 0, 22, 0, 0, 0, 1, 0],
  'gray': [0.33, 0.59, 0.08, 0, 0, 0.33, 0.59, 0.08, 0, 0, 0.33, 0.59, 0.08, 0, 0, 0, 0, 0, 1, 0],
  'dark': [-0.55, -0.2, -0.05, 0, 235, -0.15, -0.6, -0.05, 0, 240, -0.15, -0.2, -0.45, 0, 250, 0, 0, 0, 1, 0],
  'warm': [0.95, 0.12, 0, 0, 12, 0.05, 0.92, 0, 0, 4, 0.02, 0.1, 0.72, 0, 0, 0, 0, 0, 1, 0],
};

/// خط المسار بسماكته وألوانه من الاستوديو، لكل خرائط التطبيق.
Polyline routeLine(List<LatLng> points, {Color? color, double extra = 0, bool real = true}) => Polyline(
      points: points,
      strokeWidth: fine('routeWidth') + extra,
      color: fineColor('routeColor') ?? color ?? kMapInk.withValues(alpha: 0.85),
      borderStrokeWidth: fine('routeLine'),
      borderColor: fineColor('routeLineInk') ?? Colors.white,
      pattern: real ? const StrokePattern.solid() : StrokePattern.dashed(segments: const [12, 8]),
    );

/// أزرار الخريطة بترتيب الإدارة وجهتها: موقعي، والقمر الصناعي، والتكبير والتصغير.
class MapButtons extends StatelessWidget {
  final HarajState st;
  final MapController map;
  final VoidCallback onMe;
  const MapButtons({super.key, required this.st, required this.map, required this.onMe});

  void _zoom(double by) => map.move(map.camera.center, (map.camera.zoom + by).clamp(map.camera.minZoom ?? 2, map.camera.maxZoom ?? 20));

  @override
  Widget build(BuildContext context) {
    final down = fineText('mapBtnLay') != 'row', gap = fine('mapBtnGap');
    final space = SizedBox(width: gap, height: gap);
    // الزر الذي لا يعمل على مزود الخريطة الحالي لا يترك مسافة.
    return ListenableBuilder(
      listenable: MapConfig.current,
      builder: (context, _) {
        final buttons = laidOut(st.layoutIds('map.buttons'), {
          if (st.shows('maps.satellite') && MapConfig.current.value.hasSatellite) 'layer': [MapLayerToggle(st: st)],
          'zoom': [
            MapButton(tooltip: 'تكبير', icon: Icons.add_rounded, onPressed: () => _zoom(1)),
            MapButton(tooltip: 'تصغير', icon: Icons.remove_rounded, onPressed: () => _zoom(-1)),
          ],
          'me': [MapButton(tooltip: 'موقعي', icon: Icons.my_location_rounded, color: context.palette.primary, onPressed: onMe)],
        });
        return Flex(direction: down ? Axis.vertical : Axis.horizontal, mainAxisSize: MainAxisSize.min, children: [
          for (final (i, b) in buttons.indexed) ...[if (i > 0) space, b],
        ]);
      },
    );
  }
}

/// طبقة البلاطات الموحدة لكل خرائط التطبيق.
class AppTileLayer extends StatefulWidget {
  final HarajState? st;
  const AppTileLayer({super.key, this.st});

  @override
  State<AppTileLayer> createState() => _AppTileLayerState();
}

class _AppTileLayerState extends State<AppTileLayer> {
  TileLayer _tiles(String url, int maxZoom) => TileLayer(
        key: ValueKey(url),
        urlTemplate: url,
        maxNativeZoom: maxZoom,
        userAgentPackageName: 'sa.haraj.haraj_saudi_app',
        tileProvider: MapConfig.testTiles?.call(),
      );

  @override
  void initState() {
    super.initState();
    final st = widget.st;
    if (st != null) unawaited(MapConfig.ensure(st));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([MapConfig.current, MapConfig.satellite]),
      builder: (context, _) {
        final c = MapConfig.current.value;
        final sat = MapConfig.satellite.value && c.hasSatellite;
        final url = sat ? c.satelliteUrl! : c.roadUrl;
        final plain = _tiles(url, sat ? c.satelliteMaxZoom : c.roadMaxZoom);
        // صور القمر الصناعي تبقى بألوانها.
        final tint = sat ? null : _tints[fineText('mapTint')];
        final base = tint == null ? plain : ColorFiltered(colorFilter: ColorFilter.matrix(tint), child: plain);
        final overlay = c.satelliteOverlayUrl;
        if (!sat || overlay == null) return base;
        // صور القمر الصناعي ثم أسماء الشوارع والأحياء فوقها.
        return Stack(fit: StackFit.expand, children: [base, _tiles(overlay, c.roadMaxZoom)]);
      },
    );
  }
}

/// نسبة الخريطة لمصدرها (مطلوبة من Google وOpenStreetMap).
class AppMapAttribution extends StatelessWidget {
  const AppMapAttribution({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<MapConfig>(
      valueListenable: MapConfig.current,
      builder: (context, c, _) => SimpleAttributionWidget(
        source: RawText(c.attributionText, style: const TextStyle(fontSize: 11, color: Colors.black87)),
        backgroundColor: Colors.white.withValues(alpha: 0.8),
      ),
    );
  }
}

/// زر تبديل عادي/قمر صناعي (يظهر فقط إن توفرت خرائط Google الفضائية).
class MapLayerToggle extends StatelessWidget {
  final HarajState st;
  const MapLayerToggle({super.key, required this.st});

  @override
  Widget build(BuildContext context) {
    if (!st.shows('maps.satellite')) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([MapConfig.current, MapConfig.satellite]),
      builder: (context, _) {
        if (!MapConfig.current.value.hasSatellite) return const SizedBox.shrink();
        final on = MapConfig.satellite.value;
        return MapButton(
          tooltip: on ? 'الخريطة العادية' : 'القمر الصناعي',
          onPressed: () => MapConfig.satellite.value = !on,
          icon: on ? Icons.map_rounded : Icons.satellite_alt_rounded,
        );
      },
    );
  }
}

class MapPlace {
  final String name, address;
  final double lat, lng;
  const MapPlace({required this.name, required this.address, required this.lat, required this.lng});
  LatLng get point => LatLng(lat, lng);
}

/// البحث عن مكان (Google Places إن توفر المفتاح، وإلا OpenStreetMap).
Future<List<MapPlace>> searchPlaces(HarajState st, String q, {LatLng? near}) async {
  if (!st.liveMode || q.trim().length < 2) return const [];
  final params = <String>['q=${Uri.encodeQueryComponent(q.trim())}'];
  if (near != null) {
    params.add('lat=${near.latitude.toStringAsFixed(5)}');
    params.add('lng=${near.longitude.toStringAsFixed(5)}');
  }
  final d = await st.api.get('/api/maps/search?${params.join('&')}');
  final raw = d['results'];
  if (raw is! List) return const [];
  final out = <MapPlace>[];
  for (final r in raw) {
    if (r is! Map) continue;
    final lat = (r['lat'] as num?)?.toDouble();
    final lng = (r['lng'] as num?)?.toDouble();
    if (lat == null || lng == null) continue;
    out.add(MapPlace(name: r['name']?.toString() ?? '', address: r['address']?.toString() ?? '', lat: lat, lng: lng));
  }
  return out;
}

/// اسم المكان من الإحداثيات عبر السيرفر (أدق من مكتبة الجهاز ويعمل بلا خدمات Google على الهاتف).
Future<Map<String, String>?> reverseGeocode(HarajState st, LatLng c) async {
  if (!st.liveMode) return null;
  final d = await st.api.get('/api/maps/reverse?lat=${c.latitude.toStringAsFixed(6)}&lng=${c.longitude.toStringAsFixed(6)}');
  final a = d['address'];
  if (a is! Map) return null;
  return {for (final e in a.entries) e.key.toString(): e.value?.toString() ?? ''};
}

/// شريط بحث عن مكان فوق الخريطة مع قائمة نتائج.
class MapSearchBar extends StatefulWidget {
  final HarajState st;
  final LatLng Function() near;
  final ValueChanged<MapPlace> onPick;
  const MapSearchBar({super.key, required this.st, required this.near, required this.onPick});

  @override
  State<MapSearchBar> createState() => _MapSearchBarState();
}

class _MapSearchBarState extends State<MapSearchBar> {
  final _q = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  List<MapPlace> _results = const [];
  bool _busy = false;
  bool _noResults = false;
  int _seq = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed(String v) {
    _debounce?.cancel();
    if (v.trim().length < 2) {
      _seq++;
      setState(() {
        _results = const [];
        _noResults = false;
        _busy = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 450), () => _search(v));
  }

  Future<void> _search(String v) async {
    final seq = ++_seq;
    setState(() => _busy = true);
    try {
      final r = await searchPlaces(widget.st, v, near: widget.near());
      if (!mounted || seq != _seq) return;
      setState(() {
        _results = r;
        _noResults = r.isEmpty && v.trim().length >= 2;
      });
    } catch (e) {
      if (mounted && seq == _seq) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted && seq == _seq) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          elevation: fine('mapPlaceShadow'),
          borderRadius: BorderRadius.circular(fine('mapPlaceRadius')),
          color: context.tint('mapPlaceBg') ?? p.card,
          child: TextField(
            controller: _q,
            style: TextStyle(fontSize: fine('mapPlaceText'), color: context.tint('mapPlaceInk') ?? p.ink),
            focusNode: _focus,
            textInputAction: TextInputAction.search,
            onChanged: _changed,
            onSubmitted: _search,
            decoration: InputDecoration(
              hintText: 'ابحث عن حي، شارع، معلم أو محل...',
              hintStyle: TextStyle(fontSize: fine('mapPlaceText'), color: (context.tint('mapPlaceInk') ?? p.muted).withValues(alpha: 0.8)),
              prefixIcon: Icon(Icons.search_rounded, size: fine('mapPlaceIcon'), color: context.tint('mapPlaceInk')),
              suffixIcon: _busy
                  ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))
                  : _q.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'مسح البحث',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            _q.clear();
                            _changed('');
                          },
                        ),
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(vertical: fine('mapPlaceHeight')),
            ),
          ),
        ),
        if (_noResults)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Material(
              color: p.card,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text('لم نجد مكاناً بهذا الاسم. جرّب اسماً آخر أو حرّك الخريطة.', style: context.txSub),
              ),
            ),
          ),
        if (_results.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 8),
            constraints: const BoxConstraints(maxHeight: 260),
            decoration: BoxDecoration(
              color: context.tint('mapPlaceBg') ?? p.card,
              borderRadius: BorderRadius.circular(fine('mapPlaceRadius')),
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 10, offset: Offset(0, 4))],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: _results.length,
              separatorBuilder: (_, __) => Divider(height: 1, color: p.border),
              itemBuilder: (context, i) {
                final r = _results[i];
                return ListTile(
                  leading: Icon(Icons.place_outlined, color: p.primary),
                  title: RawText(r.name.isEmpty ? r.address : r.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txStrong),
                  subtitle: r.name.isEmpty ? null : RawText(r.address, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txSub),
                  onTap: () {
                    _focus.unfocus();
                    setState(() => _results = const []);
                    _q.text = r.name.isEmpty ? r.address : r.name;
                    widget.onPick(r);
                  },
                );
              },
            ),
          ),
      ],
    );
  }
}
