import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../main.dart';
import 'location_gate.dart';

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

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final p = context.palette;
    return AnimatedBuilder(
      animation: st,
      builder: (context, _) {
        final items = st.filtered.where((l) => l.location != null).toList();
        final me = st.userLocation;
        final center = me != null
            ? LatLng(me.latitude, me.longitude)
            : items.isNotEmpty
                ? LatLng(items.first.location!.latitude, items.first.location!.longitude)
                : const LatLng(24.7136, 46.6753);
        return Scaffold(
          appBar: AppBar(
            title: Text('الإعلانات على الخريطة (${items.length})'),
            actions: [
              IconButton(
                tooltip: 'موقعي',
                icon: const Icon(Icons.my_location_rounded),
                onPressed: () async {
                  final pt = st.userLocation ??
                      await requireLocation(context, st, reason: 'نحتاج موقعك لعرض الإعلانات القريبة منك.');
                  if (pt != null) _map.move(LatLng(pt.latitude, pt.longitude), 13);
                },
              ),
            ],
          ),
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
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'sa.haraj.haraj_saudi_app',
                  ),
                  MarkerLayer(
                    markers: [
                      if (me != null)
                        Marker(
                          point: LatLng(me.latitude, me.longitude),
                          width: 26,
                          height: 26,
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF2563EB),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: const [BoxShadow(color: Color(0x662563EB), blurRadius: 10, spreadRadius: 4)],
                            ),
                          ),
                        ),
                      for (final l in items)
                        Marker(
                          point: LatLng(l.location!.latitude, l.location!.longitude),
                          width: 74,
                          height: 82,
                          alignment: Alignment.topCenter,
                          child: GestureDetector(
                            onTap: () => setState(() => _selected = l),
                            child: _ProductPin(item: l, selected: _selected?.id == l.id),
                          ),
                        ),
                    ],
                  ),
                  const RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap')]),
                ],
              ),
              if (_selected != null)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 16,
                  child: _SelectedCard(st: st, item: _selected!),
                ),
              if (items.isEmpty)
                Positioned(
                  top: 12,
                  left: 12,
                  right: 12,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text('لا توجد إعلانات بموقع ضمن التصفية الحالية',
                          textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                    ),
                  ),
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
        const SizedBox(height: 2),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: selected ? p.gold : p.primary,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            formatSar(item.displayPrice),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800),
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
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
                    const SizedBox(height: 4),
                    Text(formatSar(item.displayPrice), style: TextStyle(color: p.primary, fontWeight: FontWeight.w900)),
                    Text(
                      [
                        if (item.district.isNotEmpty) item.district,
                        if (item.gov.isNotEmpty) item.gov,
                        if (km != null) km < 1 ? '${(km * 1000).round()} م' : '${km.toStringAsFixed(1)} كم',
                      ].join(' • '),
                      style: TextStyle(color: p.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
            const Icon(Icons.chevron_left_rounded),
            const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }
}
