import '../core/ui_text.dart';
import 'package:flutter_map/flutter_map.dart';

import '../main.dart';
import 'location_gate.dart';
import 'maps/app_map.dart';
import 'shared/uia_widgets.dart';

/// خريطة الإعلانات: صورة المنتج وسعره على موقعه، مع موقعي والإعلانات القريبة.
class ListingsMapPage extends StatefulWidget {
  final HarajState st;
  const ListingsMapPage(this.st, {super.key});

  @override
  State<ListingsMapPage> createState() => _ListingsMapPageState();
}

class _ListingsMapPageState extends State<ListingsMapPage> {
  final _map = MapController();
  ListingItem? _selected;

  Future<void> _toMe() async {
    final pt = widget.st.userLocation ??
        await requireLocation(context, widget.st, reason: 'نحتاج موقعك لعرض الإعلانات القريبة منك.');
    if (pt != null && mounted) _map.move(pt.latLng, 13);
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final p = context.palette;
    return AnimatedBuilder(
      animation: st,
      builder: (context, _) {
        final items = st.filtered.where((l) => l.location != null).toList();
        final me = st.userLocation;
        final center = me?.latLng ?? items.firstOrNull?.location!.latLng ?? kDefaultMapCenter;
        return Scaffold(
          appBar: AppBar(title: Text('الإعلانات على الخريطة (${items.length})')),
          body: Stack(
            children: [
              FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: center,
                  initialZoom: me != null ? 12 : 10,
                  onTap: (_, __) => setState(() => _selected = null),
                ),
                children: [
                  AppTileLayer(st: st),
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
                      for (final l in items)
                        Marker(
                          point: l.location!.latLng,
                          width: 104,
                          height: 96,
                          alignment: Alignment.topCenter,
                          child: GestureDetector(
                            onTap: () => setState(() => _selected = l),
                            child: _ProductPin(item: l, selected: _selected?.id == l.id),
                          ),
                        ),
                    ],
                  ),
                  const AppMapAttribution(),
                ],
              ),
              PositionedDirectional(
                end: 12,
                top: 12,
                start: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (items.isEmpty) ...[
                      Material(
                        color: p.card,
                        borderRadius: BorderRadius.circular(16),
                        child: const InfoNote(Icons.search_off_rounded, 'لا توجد إعلانات بموقع ضمن التصفية الحالية'),
                      ),
                      const SizedBox(height: 8),
                    ],
                    MapButton(tooltip: 'موقعي', icon: Icons.my_location_rounded, color: p.primary, onPressed: _toMe),
                    const SizedBox(height: 8),
                    MapLayerToggle(st: st),
                  ],
                ),
              ),
              if (_selected != null)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 16,
                  child: _SelectedCard(st: st, item: _selected!),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// دبوس المنتج: صورة مصغّرة مستديرة وتحتها السعر.
class _ProductPin extends StatelessWidget {
  final ListingItem item;
  final bool selected;
  const _ProductPin({required this.item, required this.selected});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final size = selected ? 56.0 : 48.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? p.gold : Colors.white, width: 3),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 3))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: NetworkPhoto(url: item.primaryImage, width: size, height: size),
          ),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: selected ? p.gold : p.primary,
            borderRadius: BorderRadius.circular(8),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(formatSar(item.displayPrice), maxLines: 1, style: context.txTiny.copyWith(color: Colors.white)),
          ),
        ),
      ],
    );
  }
}

class _SelectedCard extends StatelessWidget {
  final HarajState st;
  final ListingItem item;
  const _SelectedCard({required this.st, required this.item});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final km = st.distanceKmTo(item);
    return Card(
      elevation: 8,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(context, stateRoute(st, () => ListingDetailPage(st, item))),
        child: Row(
          children: [
            NetworkPhoto(url: item.primaryImage, width: 96, height: 96),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RawText(item.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: context.txStrong),
                    const SizedBox(height: 4),
                    Text(formatSar(item.displayPrice), style: context.txCard.copyWith(color: p.primary)),
                    Text(
                      [
                        if (item.district.isNotEmpty) item.district,
                        if (item.gov.isNotEmpty) item.gov,
                        if (km != null) km < 1 ? '${(km * 1000).round()} م' : '${km.toStringAsFixed(1)} كم',
                      ].join(' • '),
                      style: context.txSub,
                    ),
                  ],
                ),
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
