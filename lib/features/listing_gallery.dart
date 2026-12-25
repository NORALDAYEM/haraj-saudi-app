import 'dart:math' as math;

import '../core/ui_text.dart';
import '../main.dart';
import 'location_gate.dart' show openInMaps;
import 'media.dart' show VideoPlayerPage;
import 'shared/uib_widgets.dart';
import 'ui_kit.dart';

/// معرض الإعلان: الصور ومعها الفيديو كشريحة مميزة، وشارة على الصورة الأولى تدل عليه.
class ListingGallery extends StatefulWidget {
  final ListingItem item;
  final bool showVideo;

  /// شارات أعلى المعرض: مميز، مزاد، إيجار.
  final Widget badges;
  const ListingGallery({super.key, required this.item, required this.showVideo, required this.badges});

  @override
  State<ListingGallery> createState() => _ListingGalleryState();
}

class _ListingGalleryState extends State<ListingGallery> {
  final _pages = PageController();
  int _current = 0;

  bool get _hasVideo => widget.showVideo && widget.item.videoUrl.isNotEmpty;
  int get _videoAt => !_hasVideo ? -1 : setting('listing.videoFirst', false) ? 0 : 1;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int i) => _pages.animateToPage(i, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);

  void _play() => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => VideoPlayerPage(url: widget.item.videoUrl)));

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final photos = widget.item.allImages;
    final videoAt = _videoAt;
    final count = photos.length + (_hasVideo ? 1 : 0);
    String photo(int i) => photos[videoAt >= 0 && i > videoAt ? i - 1 : i];
    final current = _current.clamp(0, count - 1);

    Widget cover({double icon = 44}) => Stack(fit: StackFit.expand, children: [
          NetworkPhoto(url: widget.item.primaryImage),
          ColoredBox(color: Colors.black.withValues(alpha: 0.45)),
          Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: icon)),
        ]);

    return Column(children: [
      SizedBox(
        height: fine('detPhoto'),
        child: Stack(children: [
          PageView.builder(
            controller: _pages,
            itemCount: count,
            onPageChanged: (i) => setState(() => _current = i),
            itemBuilder: (_, i) => i == videoAt
                ? Semantics(
                    button: true,
                    label: 'تشغيل فيديو الإعلان',
                    child: InkWell(
                      onTap: _play,
                      child: Stack(fit: StackFit.expand, children: [
                        cover(icon: 72),
                        PositionedDirectional(
                          bottom: 48,
                          start: 0,
                          end: 0,
                          child: Text('شاهد فيديو الإعلان', textAlign: TextAlign.center, style: context.txStrong.copyWith(color: Colors.white)),
                        ),
                      ]),
                    ),
                  )
                : NetworkPhoto(url: photo(i), height: fine('detPhoto'), width: double.infinity),
          ),
          PositionedDirectional(top: 14, start: 14, end: 14, child: widget.badges),
          PositionedDirectional(
            bottom: 14,
            end: 14,
            child: _Pill(child: Text('${current + 1} / $count', style: context.txSub.copyWith(color: Colors.white))),
          ),
          if (_hasVideo && current != videoAt)
            PositionedDirectional(
              bottom: 8,
              start: 14,
              child: Semantics(
                button: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => _go(videoAt),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Center(
                      widthFactor: 1,
                      child: _Pill(
                        color: p.danger,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 18),
                          const SizedBox(width: 6),
                          Text('يوجد فيديو', style: context.txSub.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
      if (count > 1 && fineOn('detThumbShow'))
        SizedBox(
          height: fine('detThumb') + 20,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            itemCount: count,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) => GestureDetector(
              onTap: () => _go(i),
              child: Container(
                width: fine('detThumb') + 16,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(fine('detThumbRadius')),
                  border: Border.all(
                    color: i == current ? p.primary : i == videoAt ? p.danger : p.border,
                    width: i == current || i == videoAt ? 2.2 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: i == videoAt ? cover(icon: 30) : NetworkPhoto(url: photo(i)),
              ),
            ),
          ),
        ),
    ]);
  }
}

class _Pill extends StatelessWidget {
  final Widget child;
  final Color? color;
  const _Pill({required this.child, this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: color ?? Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(14)),
        child: child,
      );
}

/// بيانات الإعلان في بطاقة واحدة: السعر، ثم الموقع، ثم صاحب الإعلان.
class ListingSummaryCard extends StatelessWidget {
  final HarajState st;
  final ListingItem item;
  final bool location;
  final bool seller;
  const ListingSummaryCard({super.key, required this.st, required this.item, required this.location, required this.seller});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final point = item.location;
    final far = st.distanceToListing(item);
    final profile = item.sellerId.isNotEmpty && st.liveMode;
    Widget row({required Widget lead, required List<Widget> text, Widget? end, VoidCallback? onTap}) => InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: fine('detRowPad')),
            child: Row(children: [
              SizedBox(width: math.max(44, math.max(fine('detAvatar') * 2, fine('detRowIcon'))), child: Center(child: lead)),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: text)),
              if (end != null) end,
            ]),
          ),
        );
    return Material(
      color: p.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(fine('detCardRadius')), side: BorderSide(color: p.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ColoredBox(
          color: context.tint('detPriceBg') ?? p.primary.withValues(alpha: 0.08),
          child: row(
            lead: Icon(item.isAuction ? Icons.gavel_rounded : Icons.payments_rounded, color: context.tint('detPriceInk') ?? p.primary, size: fine('detRowIcon') + 2),
            text: [
              Text(item.isAuction ? 'أعلى مزايدة' : 'السعر', style: context.txSub.fine('detRowText')),
              Text(item.priceLabel(item.priceSar), style: context.txTitle.copyWith(fontSize: fine('detPrice'), color: context.tint('detPriceInk') ?? p.primary)),
            ],
          ),
        ),
        if (location) ...[
          Divider(height: 1, color: p.border),
          row(
            lead: Icon(Icons.location_on_rounded, color: p.danger, size: fine('detRowIcon')),
            text: [
              RawText(item.locationLabel, style: context.txStrong.fine('detRowText')),
              Text(
                far != null ? 'يبعد عنك ${formatDistance(far)}' : point != null ? 'اضغط لعرض الموقع على الخريطة' : 'الموقع الدقيق يُحدد مع البائع',
                style: context.txSub.fine('detRowText'),
              ),
            ],
            end: point == null ? null : Icon(Icons.map_outlined, color: p.primary),
            onTap: point == null ? null : () => openInMaps(context, point),
          ),
        ],
        if (seller) ...[
          Divider(height: 1, color: p.border),
          row(
            lead: AppAvatar(source: st.isOwnListing(item) ? st.avatarSource : item.sellerAvatar, name: item.seller, radius: fine('detAvatar')),
            text: [
              Text('صاحب الإعلان', style: context.txSub.fine('detRowText')),
              Row(children: [
                Flexible(child: RawText(item.seller, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.txStrong.fine('detRowText'))),
                if (item.sellerVerified) ...[const SizedBox(width: 4), Icon(Icons.verified_rounded, size: 16, color: p.verifiedBlue)],
              ]),
            ],
            end: profile ? Icon(Icons.chevron_right_rounded, color: p.muted) : null,
            onTap: profile ? () => openUserProfile(context, st, item.sellerId, name: item.seller, avatar: item.sellerAvatar) : null,
          ),
        ],
      ]),
    );
  }
}
