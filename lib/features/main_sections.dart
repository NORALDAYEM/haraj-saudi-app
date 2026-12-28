import 'dart:math';

import '../core/app_icons.dart';
import '../core/custom_content.dart';
import '../core/fine_look.dart';
import '../core/ui_text.dart';
import '../main.dart';
import 'bar_skins.dart';
import 'home_banners.dart';
import 'home_layout.dart';
import 'jobs_page.dart';
import 'requests_pages.dart' show PurchaseRequestsPage, ensureSignedIn;
import 'rides/uber_ride_page.dart' show UberRidePage;
import 'rides/parcel_widgets.dart' show serviceIcon, serviceLabel;
import 'ui_kit.dart' show CoinsPill;

/// رمز قسم رئيسي أو زره من معرّفه في الإدارة.
IconData sectionIcon(String id) => id == 'add' ? Icons.add_rounded : id == 'search' ? Icons.search_rounded : HarajState.categoryIcons[id] ?? Icons.label_rounded;

/// صف الأقسام الرئيسية بعرض الشاشة تحت الشريط العلوي. ما لا يتسع يُمرَّر بالسحب.
class MainTabs extends StatefulWidget {
  final HarajState st;
  const MainTabs(this.st, {super.key});

  @override
  State<MainTabs> createState() => _MainTabsState();
}

class _MainTabsState extends State<MainTabs> {
  final _picked = GlobalKey();
  String? _seen;

  /// المختار يبقى ظاهراً ولو تغيّر من مكان آخر.
  void _reveal(String? id) {
    if (_seen == id) return;
    _seen = id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _picked.currentContext;
      if (mounted && c != null) Scrollable.ensureVisible(c, alignment: 0.5, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
    });
  }

  static bool _icon(MainSection m) => (fineOn('mainIconShow') && !m.look.hideIcon) || m.look.hideName;

  double _natural(BuildContext context, MainSection m) {
    final text = TextPainter(
      text: TextSpan(text: m.label, style: DefaultTextStyle.of(context).style.merge(TextStyle(fontSize: m.look.text ?? fine('mainText'), height: 1.3, fontWeight: FontWeight.w900).fineFont('main'))),
      textDirection: TextDirection.rtl,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = text.width;
    text.dispose();
    final name = m.look.hideName ? 0.0 : width;
    final icon = _icon(m) ? (m.look.icon ?? fine('mainIcon')) * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5) : 0.0;
    return 12 + fine('mainPad') * 2 + (fineText('mainLay') == 'column' ? max(name, icon) : name + icon + (icon > 0 && name > 0 ? fine('mainIconGap') : 0));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final st = widget.st;
    final mains = st.mains, now = st.main;
    _reveal(now?.id);
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);
    final style = fineText('mainStyle');
    final gold = context.tint('mainLineInk') ?? CoinsPill.gold;
    final line = style == 'line' ? fine('mainLine') : 0.0;
    final shadow = fine('mainShadow');

    Widget tab(MainSection m, double width) {
      final on = m.id == now?.id;
      final look = m.look;
      final ink = on ? look.pickInk ?? context.tint('mainPickInk') ?? headTone(context) : look.ink ?? context.tint('mainInk') ?? p.muted;
      final wash = look.pickBg ?? context.tint('mainPickBg') ?? gold.withValues(alpha: 0.13);
      final size = (look.icon ?? fine('mainIcon')) * scale;
      return Semantics(
        key: on ? _picked : null,
        button: true,
        selected: on,
        label: m.look.hideName ? m.label : null,
        child: SizedBox(width: width, child: InkWell(
          onTap: () => st.setMain(m.id),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            margin: style == 'pill' ? const EdgeInsets.symmetric(horizontal: 4, vertical: 5) : null,
            decoration: BoxDecoration(color: on && style != 'plain' ? wash : look.bg ?? wash.withValues(alpha: 0), borderRadius: style == 'pill' || look.radius != null ? BorderRadius.circular(look.radius ?? fine('mainRadius')) : null),
            child: Column(children: [
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(fine('mainPad'), line, fine('mainPad'), 0),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Flex(direction: fineText('mainLay') == 'column' ? Axis.vertical : Axis.horizontal, mainAxisSize: MainAxisSize.min, children: [
                      if (_icon(m)) ...[
                        m.imageUrl.isEmpty
                            ? AppIcon(sectionIcon(m.icon), size: size, color: ink)
                            : NetworkPhoto(url: m.imageUrl, width: size, height: size, fit: BoxFit.contain),
                        if (!look.hideName) SizedBox(width: fine('mainIconGap'), height: fine('mainIconGap') / 3),
                      ],
                      if (!look.hideName) Text(m.label, maxLines: 1, style: TextStyle(color: ink, fontSize: look.text ?? fine('mainText'), height: 1.3, fontWeight: on ? FontWeight.w900 : FontWeight.w700).fineFont('main')),
                    ]),
                  ),
                ),
              ),
              if (line > 0)
                AnimatedScale(
                  duration: const Duration(milliseconds: 220),
                  scale: on ? 1 : 0,
                  child: Container(
                    height: line,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.vertical(top: Radius.circular(line)),
                      gradient: LinearGradient(colors: [gold, Color.lerp(gold, Colors.white, 0.45)!, gold]),
                    ),
                  ),
                ),
            ]),
          ),
        )),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.tint('mainBg') ?? p.card,
        boxShadow: shadow == 0 ? null : [BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: shadow, offset: Offset(0, shadow / 3))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SizedBox(
          height: fine('mainHeight') * scale,
          child: LayoutBuilder(builder: (context, box) {
            // العرض حسب طول الاسم، فتبقى الأسماء كلها بحجم واحد. المتسع يتوزع، والزائد يصغر قليلاً ثم يُمرَّر.
            final gap = style == 'pill' ? 8.0 : 0.0;
            final widths = [for (final m in mains) _natural(context, m) + gap];
            final sum = widths.fold(0.0, (a, b) => a + b);
            final fit = (box.maxWidth / sum).clamp(0.8, 1.0);
            final spare = max(0.0, box.maxWidth - sum * fit) / mains.length;
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, m) in mains.indexed) tab(m, widths[i] * fit + spare)]),
            );
          }),
        ),
      ),
    );
  }
}

/// محتوى قسم رئيسي ليس إعلانات: شريط فرعياته يُمرَّر تحت الأقسام الرئيسية، وتحته المختار منها.
class MainSectionBody extends StatelessWidget {
  final HarajState st;
  final MainSection section;

  /// ما يحجبه زر الوسط من آخر القائمة.
  final double bottom;
  const MainSectionBody({super.key, required this.st, required this.section, this.bottom = 0});

  @override
  Widget build(BuildContext context) {
    final jobs = section.kind == 'jobs', now = st.subItemOf(section);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CategoryStrip(
        entries: [
          for (final x in section.items)
            switch (x) {
              'offer' => const CategoryEntry(id: 'offer', label: 'وظائف شاغرة', icon: Icons.work_rounded),
              'seeker' => const CategoryEntry(id: 'seeker', label: 'باحثون عن عمل', icon: Icons.person_search_rounded),
              _ => CategoryEntry(id: x, label: serviceLabel(x), icon: serviceIcon(x)),
            },
          jobs
              ? const CategoryEntry(id: '__mine', label: 'إعلاناتي وطلباتي', icon: Icons.folder_shared_rounded)
              : const CategoryEntry(id: '__mine', label: 'طلباتي', icon: Icons.receipt_long_rounded),
        ],
        looks: section.subLookOf,
        selectedId: now,
        shape: st.categoryIconShape,
        margin: EdgeInsets.fromLTRB(st.homeSideMargin, fine('homeStack'), st.homeSideMargin, 0),
        onSelect: (id) async {
          if (id != '__mine') return st.setSubItem(id);
          if (!await ensureSignedIn(context, st) || !context.mounted) return;
          await Navigator.push(context, stateRoute(st, () => jobs ? MyJobsPage(st) : PurchaseRequestsPage(st, tab: 'shipping')));
        },
      ),
      Expanded(
        child: jobs
            ? JobsFeed(key: ValueKey(now), st: st, kind: now)
            : UberRidePage(st, service: now, embedded: true, bottom: bottom),
      ),
    ]);
  }
}
