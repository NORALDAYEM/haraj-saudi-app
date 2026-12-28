import 'dart:math' as math;

import 'package:flutter/rendering.dart' show ScrollDirection;

import '../core/app_icons.dart';
import '../core/custom_content.dart';
import '../core/fine_look.dart';
import '../core/ui_text.dart';
import '../main.dart';
import 'bar_skins.dart';
import 'home_banners.dart';
import 'shared/uia_widgets.dart';

/// أعلى الرئيسية الثابت وتحته الإعلانات. عند النزول تُطوى أجزاء من الأعلى لتتسع مساحة الإعلانات، وتعود عند الصعود.
class HomeStage extends StatefulWidget {
  /// يبني الجزء الثابت، و[folded] تعني أن المستخدم نزل في الإعلانات.
  final Widget Function(bool folded) top;
  final Widget list;
  const HomeStage({super.key, required this.top, required this.list});

  @override
  State<HomeStage> createState() => _HomeStageState();
}

class _HomeStageState extends State<HomeStage> {
  bool _folded = false;

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    var next = _folded;
    if (n is UserScrollNotification) {
      // القائمة القصيرة لا تُطوى: لا فائدة من المساحة، وتغيّر الطول يعيدها فوراً.
      if (n.direction == ScrollDirection.reverse && n.metrics.maxScrollExtent > 260) next = true;
      if (n.direction == ScrollDirection.forward) next = false;
    } else if (n.metrics.pixels <= 0) {
      next = false;
    }
    if (next != _folded) setState(() => _folded = next);
    return false;
  }

  @override
  Widget build(BuildContext context) => Column(
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: widget.top(_folded),
          ),
          Expanded(child: NotificationListener<ScrollNotification>(onNotification: _onScroll, child: widget.list)),
        ],
      );
}

/// صورة القسم المرفوعة، أو أيقونته.
class _EntryIcon extends StatelessWidget {
  final CategoryEntry entry;
  final double size;
  final Color color;
  const _EntryIcon(this.entry, this.size, this.color);

  @override
  Widget build(BuildContext context) => entry.iconUrl.startsWith('https://')
      ? NetworkPhoto(url: entry.iconUrl, width: size, height: size, fit: BoxFit.contain)
      : AppIcon(entry.icon, size: size, color: color);
}

/// الأقسام في شريط من سطر واحد: يُمرَّر بالسحب، والمختار يبقى ظاهراً، وزر في آخره يعرضها كلها.
class CategoryStrip extends StatefulWidget {
  final List<CategoryEntry> entries;
  final String selectedId;
  final String shape;
  final ValueChanged<String> onSelect;
  final EdgeInsetsGeometry margin;
  const CategoryStrip({
    super.key,
    required this.entries,
    required this.selectedId,
    required this.onSelect,
    this.shape = 'rounded',
    this.margin = EdgeInsets.zero,
    this.looks,
  });

  /// مظهر خاص لكل فرعي من قسمه الرئيسي.
  final SectionLook Function(String id)? looks;

  @override
  State<CategoryStrip> createState() => _CategoryStripState();
}

class _CategoryStripState extends State<CategoryStrip> {
  final _picked = GlobalKey();

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _picked.currentContext;
        if (mounted && c != null) Scrollable.ensureVisible(c, alignment: 0.5, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
      });

  @override
  void initState() {
    super.initState();
    if (widget.selectedId != 'all') _reveal();
  }

  @override
  void didUpdateWidget(CategoryStrip old) {
    super.didUpdateWidget(old);
    if (old.selectedId != widget.selectedId) _reveal();
  }

  Future<void> _showAll() async {
    final id = await showUiaSheet<String>(context, builder: (ctx) => _AllCategories(entries: widget.entries, selectedId: widget.selectedId, shape: widget.shape));
    if (id != null && mounted) widget.onSelect(id);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    final column = fineText('catLay') == 'column';
    final looks = widget.looks ?? (_) => const SectionLook();
    // الأيقونة فوق الاسم والأحجام الخاصة تحتاج ارتفاعاً يكفيها.
    double need(SectionLook l) {
      final icon = fineOn('catIconShow') && !l.hideIcon || l.hideName ? l.icon ?? fine('catIcon') : 0.0;
      final text = l.hideName ? 0.0 : (l.text ?? fine('catText')) * 1.3;
      return column ? icon + text + 8 : math.max(icon, text) + 6;
    }

    final h = widget.entries.fold(fine('catHeight'), (a, e) => math.max(a, need(looks(e.id)))) * scale;
    final radius = BorderRadius.circular(fine('catRadius'));
    final shade = fine('catShadow');
    final line = fine('catLine');
    final gap = fine('catGap');
    final tone = headTone(context);

    Widget chip(CategoryEntry e) {
      final on = e.id == widget.selectedId;
      final look = looks(e.id);
      final ink = on ? look.pickInk ?? fineColor('catPickInk') ?? Colors.white : look.ink ?? context.tint('catInk') ?? p.ink;
      final pick = look.pickBg ?? fineColor('catPickBg');
      final round = look.radius == null ? radius : BorderRadius.circular(look.radius!);
      final icon = fineOn('catIconShow') && !look.hideIcon || look.hideName;
      return Semantics(
        key: on ? _picked : null,
        button: true,
        selected: on,
        label: look.hideName ? e.label : null,
        child: Material(
          type: MaterialType.transparency,
          child: Ink(
            height: h,
            decoration: BoxDecoration(
              borderRadius: round,
              boxShadow: shade == 0 ? null : [BoxShadow(color: Colors.black.withValues(alpha: 0.16), blurRadius: shade, offset: Offset(0, shade / 3))],
              gradient: on ? LinearGradient(colors: pick != null ? [pick, pick] : tone == headNavy ? [tone, tone] : [p.primaryDark, p.primary]) : null,
              color: on ? null : look.bg ?? context.tint('catBg') ?? p.card,
              border: line == 0 ? null : Border.all(color: on ? Colors.transparent : context.tint('catLineInk') ?? p.border, width: line),
            ),
            child: InkWell(
              borderRadius: round,
              onTap: () => widget.onSelect(e.id),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: fine('catPad')),
                child: Flex(
                  direction: column ? Axis.vertical : Axis.horizontal,
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon) ...[
                      _EntryIcon(e, (look.icon ?? fine('catIcon')) * scale, on ? ink : look.ink ?? context.tint('catInk') ?? tone),
                      if (!look.hideName) SizedBox(width: column ? 0 : fine('catIconGap')),
                    ],
                    if (!look.hideName) Text(e.label, maxLines: 1, style: TextStyle(color: ink, fontSize: look.text ?? fine('catText'), height: 1.3, fontWeight: on ? FontWeight.w900 : FontWeight.w700).fineFont('cat')),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: widget.margin,
      child: SizedBox(
        height: h,
        child: Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: radius,
                // كل الأقسام مبنية (وليست عند الظهور فقط) ليصل التمرير إلى المختار أينما كان.
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (i, e) in widget.entries.indexed) ...[if (i > 0) SizedBox(width: gap), chip(e)],
                    ],
                  ),
                ),
              ),
            ),
            if (fineOn('catAllShow') && widget.entries.length > 3) ...[
              SizedBox(width: gap),
              Tooltip(
                message: 'كل الأقسام',
                child: Material(
                  color: context.tint('catBg') ?? p.card,
                  shape: RoundedRectangleBorder(borderRadius: radius, side: line == 0 ? BorderSide.none : BorderSide(color: context.tint('catLineInk') ?? p.border, width: line)),
                  child: InkWell(
                    borderRadius: radius,
                    onTap: _showAll,
                    child: SizedBox(width: h, height: h, child: Icon(Icons.expand_more_rounded, color: tone)),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AllCategories extends StatelessWidget {
  final List<CategoryEntry> entries;
  final String selectedId;
  final String shape;
  const _AllCategories({required this.entries, required this.selectedId, required this.shape});

  @override
  Widget build(BuildContext context) {
    final width = 84 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: Column(
        children: [
          Text('كل الأقسام', style: context.txTitle),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 14,
            children: [
              for (final e in entries)
                CategoryTile(
                  size: 74,
                  width: width,
                  label: e.label,
                  icon: e.icon,
                  iconUrl: e.iconUrl,
                  shape: shape,
                  selected: e.id == selectedId,
                  onTap: () => Navigator.pop(context, e.id),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// ارتفاع البنر حسب مكانه: أقصر وهو ثابت أعلى الصفحة.
double homeBannerHeight(BuildContext context, HarajState st) =>
    (fineText('homeBannerSpot') == 'top' ? fine('homeBannerTopHeight') : st.bannerHeight) * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4);
