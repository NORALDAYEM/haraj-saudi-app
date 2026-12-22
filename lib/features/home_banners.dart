import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import 'ui_kit.dart' show MotionBox;

/// شريحة إعلان في الرئيسية (من لوحة الإدارة).
class HomeBanner {
  final String id;
  final String imageUrl;
  final String badge;
  final String title;
  final String subtitle;
  final String buttonText;
  final String linkType; // none | url | listing | category
  final String link;
  const HomeBanner({
    required this.id,
    required this.imageUrl,
    this.badge = '',
    this.title = '',
    this.subtitle = '',
    this.buttonText = '',
    this.linkType = 'none',
    this.link = '',
  });

  static HomeBanner? fromJson(Object? raw) {
    if (raw is! Map || raw['active'] == false) return null;
    final img = raw['imageUrl']?.toString() ?? '';
    if (!img.startsWith('https://')) return null;
    return HomeBanner(
      id: raw['id']?.toString() ?? img,
      imageUrl: img,
      badge: raw['badge']?.toString() ?? '',
      title: raw['title']?.toString() ?? '',
      subtitle: raw['subtitle']?.toString() ?? '',
      buttonText: raw['buttonText']?.toString() ?? '',
      linkType: raw['linkType']?.toString() ?? 'none',
      link: raw['link']?.toString() ?? '',
    );
  }
}

/// إعلانات متحركة فاخرة: تقلب تلقائياً، تكبير ناعم للصورة، مؤشرات، والضغط ينقل للوجهة.
class HomeBannerCarousel extends StatefulWidget {
  final HarajState st;
  const HomeBannerCarousel({super.key, required this.st});

  @override
  State<HomeBannerCarousel> createState() => _HomeBannerCarouselState();
}

class _HomeBannerCarouselState extends State<HomeBannerCarousel> {
  final _ctrl = PageController(viewportFraction: 0.92);
  Timer? _timer;
  int _index = 0;
  double _page = 0;

  List<HomeBanner> get _items => widget.st.homeBanners;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(() => setState(() => _page = _ctrl.page ?? 0));
    _start();
  }

  void _start() {
    _timer?.cancel();
    _timer = Timer.periodic(Duration(seconds: widget.st.bannerIntervalSec), (_) {
      if (!mounted || _items.length < 2 || !_ctrl.hasClients) return;
      final next = (_index + 1) % _items.length;
      _ctrl.animateToPage(next, duration: const Duration(milliseconds: 650), curve: Curves.easeInOutCubic);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _open(HomeBanner b) async {
    final st = widget.st;
    switch (b.linkType) {
      case 'url':
        final uri = Uri.tryParse(b.link);
        if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          if (mounted) showAppSnack(context, 'تعذر فتح الرابط', error: true);
        }
      case 'category':
        st.setCategory(b.link);
      case 'listing':
        try {
          final l = await st.fetchListing(b.link);
          if (l == null || !mounted) return;
          Navigator.push(context, stateRoute(st, () => ListingDetailPage(st, l)));
        } catch (e) {
          if (mounted) showAppSnack(context, friendlyError(e), error: true);
        }
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items.isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    return Column(
      children: [
        SizedBox(
          height: widget.st.bannerHeight,
          child: Listener(
            onPointerDown: (_) => _timer?.cancel(),
            onPointerUp: (_) => _start(),
            child: PageView.builder(
              controller: _ctrl,
              itemCount: items.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) {
                final b = items[i];
                final delta = (_page - i).clamp(-1.0, 1.0);
                final scale = 1 - delta.abs() * 0.06;
                return Transform.scale(
                  scale: scale,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
                    child: GestureDetector(
                      onTap: b.linkType == 'none' ? null : () => _open(b),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(widget.st.bannerRadius),
                          boxShadow: [
                            BoxShadow(color: p.primaryDark.withValues(alpha: 0.3), blurRadius: 16, offset: const Offset(0, 8)),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(widget.st.bannerRadius),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              // حركة بارالاكس خفيفة للصورة أثناء التقليب.
                              Transform.translate(
                                offset: Offset(delta * 40, 0),
                                child: Transform.scale(
                                  scale: 1.12,
                                  child: Image.network(b.imageUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (context, error, stack) => ColoredBox(color: p.primaryDark)),
                                ),
                              ),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.centerRight,
                                    end: Alignment.centerLeft,
                                    colors: [
                                      Colors.black.withValues(alpha: b.title.isEmpty ? 0.0 : 0.62),
                                      Colors.black.withValues(alpha: 0.0),
                                    ],
                                  ),
                                ),
                              ),
                              PositionedDirectional(
                                start: 16,
                                end: 90,
                                top: 16,
                                bottom: 16,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (b.badge.isNotEmpty)
                                      Container(
                                        margin: const EdgeInsets.only(bottom: 8),
                                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(colors: [p.gold, p.goldLight]),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(b.badge,
                                            style: const TextStyle(color: Colors.black87, fontSize: 11, fontWeight: FontWeight.w900)),
                                      ),
                                    if (b.title.isNotEmpty)
                                      Text(b.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900, height: 1.3)),
                                    if (b.subtitle.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(b.subtitle,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                                      ),
                                    if (b.linkType != 'none')
                                      Container(
                                        margin: const EdgeInsets.only(top: 10),
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(b.buttonText.isEmpty ? 'تصفح الآن' : b.buttonText,
                                                style: TextStyle(color: p.primaryDark, fontWeight: FontWeight.w800, fontSize: 12)),
                                            const SizedBox(width: 4),
                                            Icon(Icons.arrow_back_rounded, size: 14, color: p.primaryDark),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        if (items.length > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < items.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _index ? 22 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: i == _index ? p.primary : p.border,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// مربع قسم: صورة مرفوعة من الإدارة أو أيقونة، بشكل دائري/مستدير/مربع حسب الإعداد.
class CategoryTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final String iconUrl;
  final String shape; // circle | rounded | square
  final bool selected;
  final bool highlight;
  final VoidCallback onTap;
  /// عرض المربع كاملاً (يتحكم به من الإدارة)؛ الأيقونة والصورة تتكيف معه تلقائياً.
  final double size;
  const CategoryTile({
    super.key,
    required this.label,
    required this.icon,
    this.iconUrl = '',
    this.shape = 'rounded',
    required this.selected,
    required this.onTap,
    this.size = 74,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final box = size * 0.78;
    final iconSize = box * 0.45;
    final radius = switch (shape) {
      'circle' => BorderRadius.circular(box),
      'square' => BorderRadius.circular(box * 0.1),
      _ => BorderRadius.circular(box * 0.31),
    };
    final accent = highlight && !selected ? p.gold : p.primary;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: MotionBox(
        radius: size / 2,
        child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: size,
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: box,
                height: box,
                decoration: BoxDecoration(
                  borderRadius: radius,
                  gradient: selected
                      ? LinearGradient(colors: [p.primaryDark, p.primary])
                      : highlight
                          ? LinearGradient(colors: [Color.lerp(p.card, p.gold, 0.18)!, Color.lerp(p.card, p.gold, 0.35)!])
                          : LinearGradient(colors: [p.card, Color.lerp(p.card, p.primaryLight, 0.15)!]),
                  border: Border.all(
                      color: selected ? p.primary : (highlight ? p.gold : p.border), width: selected || highlight ? 2 : 1),
                  boxShadow: [
                    BoxShadow(
                      color: (selected ? p.primary : (highlight ? p.gold : Colors.black))
                          .withValues(alpha: selected || highlight ? 0.3 : 0.06),
                      blurRadius: selected ? 12 : 6,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: radius,
                  child: iconUrl.startsWith('https://')
                      ? Padding(
                          padding: EdgeInsets.all(box * 0.12),
                          child: Image.network(iconUrl,
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stack) =>
                                  Icon(icon, color: selected ? Colors.white : accent, size: iconSize)),
                        )
                      : Icon(icon, color: selected ? Colors.white : accent, size: iconSize),
                ),
              ),
              const SizedBox(height: 5),
              // اسم القسم كاملاً على سطرين بدل قصه بنقاط.
              Text(label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.visible,
                  softWrap: true,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.15,
                    fontWeight: selected || highlight ? FontWeight.w900 : FontWeight.w700,
                    color: selected ? p.primary : (highlight ? Color.lerp(p.gold, p.ink, 0.35) : p.ink),
                  )),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

/// عنصر في شريط الأقسام.
class CategoryEntry {
  final String id;
  final String label;
  final IconData icon;
  final String iconUrl;
  final bool highlight;
  const CategoryEntry({required this.id, required this.label, required this.icon, this.iconUrl = '', this.highlight = false});
}

/// الأقسام بشكلها المعتاد داخل مستطيل بارز، مع التمرير يميناً ويساراً بالسحب أو بالأسهم.
class CategoriesPanel extends StatefulWidget {
  final List<CategoryEntry> entries;
  final String selectedId;
  final double size;
  final String shape;
  final ValueChanged<String> onSelect;
  /// من استوديو التصميم: المسافة بين الأيقونات، والمسافة الداخلية، والاستدارة، والهامش.
  final double spacing;
  final double padding;
  final double radius;
  final EdgeInsetsGeometry margin;
  const CategoriesPanel({
    super.key,
    required this.entries,
    required this.selectedId,
    required this.onSelect,
    this.size = 74,
    this.shape = 'rounded',
    this.spacing = 2,
    this.padding = 8,
    this.radius = 22,
    this.margin = const EdgeInsets.fromLTRB(12, 12, 12, 2),
  });

  @override
  State<CategoriesPanel> createState() => _CategoriesPanelState();
}

class _CategoriesPanelState extends State<CategoriesPanel> {
  final _ctrl = ScrollController();
  bool _atStart = true;
  bool _atEnd = false;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_update);
    WidgetsBinding.instance.addPostFrameCallback((_) => _update());
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _update() {
    if (!mounted || !_ctrl.hasClients) return;
    final pos = _ctrl.position;
    final start = pos.pixels <= pos.minScrollExtent + 4;
    final end = pos.pixels >= pos.maxScrollExtent - 4;
    if (start != _atStart || end != _atEnd) {
      setState(() {
        _atStart = start;
        _atEnd = end;
      });
    }
  }

  void _scroll(bool forward) {
    if (!_ctrl.hasClients) return;
    final pos = _ctrl.position;
    final step = pos.viewportDimension * 0.7;
    final target = (pos.pixels + (forward ? step : -step)).clamp(pos.minScrollExtent, pos.maxScrollExtent).toDouble();
    _ctrl.animateTo(target, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  Widget _arrow(bool forward, bool visible) {
    final p = context.palette;
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: visible ? 1 : 0,
        child: Material(
          color: p.card,
          shape: CircleBorder(side: BorderSide(color: p.primary.withValues(alpha: 0.35))),
          elevation: 3,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => _scroll(forward),
            child: Padding(
              padding: const EdgeInsets.all(4),
              // في الواجهة العربية: التقدم يكون نحو اليسار.
              child: Icon(forward ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, size: 20, color: p.primary),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final size = widget.size;
    final r = BorderRadius.circular(widget.radius);
    return Container(
      margin: widget.margin,
      decoration: BoxDecoration(
        borderRadius: r,
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [p.card, Color.lerp(p.card, p.primaryLight, 0.12)!],
        ),
        border: Border.all(color: p.primary.withValues(alpha: 0.25), width: 1.1),
        boxShadow: [BoxShadow(color: p.primary.withValues(alpha: 0.1), blurRadius: 14, offset: const Offset(0, 5))],
      ),
      // لون أو تدرج أو صورة المستطيل وشفافيته من استوديو التصميم.
      child: SurfaceClip(
        surfaceKey: 'homeCategories',
        borderRadius: r,
        child: SizedBox(
        height: size * 0.78 + 32 + widget.padding * 2,
        child: Stack(
          children: [
            ListView.builder(
              controller: _ctrl,
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: widget.padding),
              itemCount: widget.entries.length,
              itemBuilder: (_, i) {
                final e = widget.entries[i];
                return Padding(
                  padding: EdgeInsets.symmetric(horizontal: widget.spacing / 2),
                  child: CategoryTile(
                    size: size,
                    label: e.label,
                    icon: e.icon,
                    iconUrl: e.iconUrl,
                    shape: widget.shape,
                    highlight: e.highlight,
                    selected: e.id == widget.selectedId,
                    onTap: () => widget.onSelect(e.id),
                  ),
                );
              },
            ),
            PositionedDirectional(start: 2, top: 0, bottom: 14, child: Center(child: _arrow(false, !_atStart))),
            PositionedDirectional(end: 2, top: 0, bottom: 14, child: Center(child: _arrow(true, !_atEnd))),
          ],
        ),
      ),
      ),
    );
  }
}
