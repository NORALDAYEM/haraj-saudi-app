import 'dart:math';

import '../core/custom_content.dart';
import '../core/fine_look.dart';
import '../core/listing_finder.dart' show ListingStore;
import '../core/ui_text.dart';
import '../main.dart';
import 'shared/sale_tag.dart';
import 'shared/uib_widgets.dart' show openUserProfile;
import 'cart.dart';
import 'ui_kit.dart' show AppAvatar;

/// بطاقات مربعة صغيرة، عدة في الصف: عرض قسم اختارت له الإدارة «شبكة» مثل المطاعم.
class ProductGrid extends StatelessWidget {
  final HarajState st;
  final List<ListingItem> items;
  final int columns;
  final double side;
  const ProductGrid({super.key, required this.st, required this.items, required this.columns, required this.side});

  @override
  Widget build(BuildContext context) {
    final gap = fine('gridGap');
    final width = (MediaQuery.sizeOf(context).width - side * 2 - gap * (columns - 1)) / columns;
    // ارتفاع النص حسب حجم خط الجوال، فلا يُقص اسم ولا سعر.
    double line(String key) => MediaQuery.textScalerOf(context).scale(fine(key)) * 1.35;
    final text = 12 +
        line('gridTitle') * fine('gridTitleLines').round() +
        line('gridPrice') +
        (fineOn('gridStoreShow') ? line('gridStore') : 0) +
        (fineOn('gridPlaceShow') ? line('gridInfo') : 0) +
        (fineOn('gridFactsShow') ? line('gridInfo') : 0);
    return SliverGrid.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: gap,
        mainAxisSpacing: gap,
        mainAxisExtent: width * fine('gridPhoto') / 100 + text.ceilToDouble() + 2,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) => _ProductTile(st: st, item: items[i]),
    );
  }
}

class _ProductTile extends StatelessWidget {
  final HarajState st;
  final ListingItem item;
  const _ProductTile({required this.st, required this.item});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    TextStyle look(String size, Color color, FontWeight w) => TextStyle(fontSize: fine(size), height: 1.35, color: color, fontWeight: w);
    final line = fine('gridLine');
    final info = look('gridInfo', p.muted, FontWeight.w600);
    final place = [item.district, item.gov].where((x) => x.trim().isNotEmpty).join('، ');
    Widget icon(IconData i) => Padding(padding: const EdgeInsetsDirectional.only(end: 2), child: Icon(i, size: fine('gridInfo') + 1, color: p.muted));
    return Material(
      color: p.card.withValues(alpha: p.card.a * fine('gridOpacity')),
      clipBehavior: Clip.antiAlias,
      elevation: fine('gridShadow'),
      shadowColor: Colors.black26,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(fine('gridRadius')),
        side: line == 0 && !item.isFeatured
            ? BorderSide.none
            : BorderSide(color: item.isFeatured ? p.gold : context.tint('gridLineInk') ?? p.border, width: item.isFeatured ? max(1.6, line) : line),
      ),
      child: InkWell(
        onTap: () => Navigator.push(context, stateRoute(st, () => ListingDetailPage(st, item))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              NetworkPhoto(url: item.primaryImage),
              if (item.isFeatured)
                PositionedDirectional(
                  top: 5,
                  start: 5,
                  child: CircleAvatar(radius: 11, backgroundColor: p.gold, child: const Icon(Icons.workspace_premium_rounded, size: 14, color: Colors.white)),
                ),
              if (SaleTag.shows(item)) PositionedDirectional(bottom: 5, start: 5, child: SaleTag(item)),
              if (st.cart.allows(item) && !item.soldOut) PositionedDirectional(bottom: 5, end: 5, child: CartStepper(st: st, item: item)),
              if (item.videoUrl.isNotEmpty)
                const PositionedDirectional(top: 5, end: 5, child: Icon(Icons.play_circle_fill_rounded, size: 20, color: Colors.white)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(7, 5, 7, 7),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              RawText(item.title, maxLines: fine('gridTitleLines').round(), overflow: TextOverflow.ellipsis, style: look('gridTitle', p.ink, FontWeight.w800)),
              if (fineOn('gridStoreShow'))
                RawText(item.storeName, maxLines: 1, overflow: TextOverflow.ellipsis, style: look('gridStore', fineColor('gridStoreInk') ?? p.muted, FontWeight.w700)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  RawText(item.priceLabel(item.displayPrice), maxLines: 1, style: look('gridPrice', fineColor('gridPriceInk') ?? p.primary, FontWeight.w900)),
                  OldPrice(item, size: fine('gridPrice') * 0.8),
                ]),
              ),
              if (fineOn('gridPlaceShow'))
                Row(children: [icon(Icons.place_rounded), Expanded(child: RawText(place, maxLines: 1, overflow: TextOverflow.ellipsis, style: info))]),
              if (fineOn('gridFactsShow'))
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    icon(Icons.schedule_rounded),
                    Text(ListingCard.ago(item.bumpedAt), style: info),
                    const SizedBox(width: 6),
                    icon(Icons.visibility_outlined),
                    Text(ListingCard.compact(item.views), style: info),
                  ]),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// شريط المطاعم: كل المأكولات أو مطعم محدد. يتحرك مع القائمة ولا يأخذ من مساحتها.
class StoreStrip extends StatelessWidget {
  final HarajState st;
  final MainSection section;
  final double side;
  const StoreStrip({super.key, required this.st, required this.section, required this.side});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final stores = st.stores;
    final picked = st.pickedStore;
    // الأقسام من آخر رد، فتظهر الجديدة دون إعادة اختيار المطعم.
    final sections = picked == null ? const <({String name, String imageUrl})>[] : (stores.where((s) => s.id == picked.id).firstOrNull ?? picked).sections;
    if (stores.isEmpty && picked == null) return const SizedBox.shrink();
    final all = section.allLabel.isEmpty ? uiText('الكل')! : section.allLabel;
    final size = fine('storeSize');
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    Widget entry(String label, Widget face, bool on, VoidCallback onTap) => Semantics(
          button: true,
          selected: on,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: SizedBox(
              width: max(size + 14, 74 * scale),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on ? p.primary : p.border, width: on ? 2.4 : 1)),
                  child: SizedBox.square(dimension: size, child: face),
                ),
                const SizedBox(height: 3),
                RawText(label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: fine('storeText'), height: 1.35, color: on ? p.primary : p.ink, fontWeight: on ? FontWeight.w900 : FontWeight.w700)),
              ]),
            ),
          ),
        );
    Widget face(ListingStore s) => AppAvatar(source: s.avatar, name: s.name, radius: size / 2);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.fromLTRB(side, 8, side, 2),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          entry(all, CircleAvatar(backgroundColor: p.primary, child: Icon(Icons.apps_rounded, color: Colors.white, size: size * 0.5)), picked == null, () => st.setStore(null)),
          if (picked != null && !stores.any((s) => s.id == picked.id)) entry(picked.name, face(picked), true, () => st.setStore(null)),
          for (final s in stores) entry(s.name, face(s), s.id == picked?.id, () => st.setStore(s.id == picked?.id ? null : s)),
        ]),
      ),
      if (picked != null)
        Padding(
          padding: EdgeInsets.symmetric(horizontal: side),
          child: Row(children: [
            Expanded(child: RawText(picked.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.ink, fontSize: fine('homeListText'), fontWeight: FontWeight.w900))),
            TextButton.icon(
              onPressed: () => openUserProfile(context, st, picked.id, name: picked.name, avatar: picked.avatar),
              icon: const Icon(Icons.storefront_rounded, size: 18),
              label: const Text('صفحة البائع'),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            ),
          ]),
        ),
      if (sections.isNotEmpty)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: side),
          child: Row(children: [
            for (final s in [(name: '', imageUrl: ''), ...sections])
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  avatar: s.imageUrl.isEmpty ? null : AppAvatar(source: s.imageUrl, name: s.name, radius: 12),
                  label: s.name.isEmpty ? const Text('كل الأصناف') : RawText(s.name),
                  selected: st.storeSection == s.name,
                  onSelected: (_) => st.setStoreSection(s.name),
                ),
              ),
          ]),
        ),
    ]);
  }
}
