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
import 'requests_pages.dart' show ShippingRequestsPage, ensureSignedIn;
import 'rides/ride_request_page.dart';
import 'shared/uia_widgets.dart';
import 'ui_kit.dart' show CoinsPill;

/// رمز قسم رئيسي أو زره من معرّفه في الإدارة.
IconData sectionIcon(String id) => id == 'add' ? Icons.add_rounded : HarajState.categoryIcons[id] ?? Icons.label_rounded;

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

  double _natural(BuildContext context, MainSection m) {
    final text = TextPainter(
      text: TextSpan(text: m.label, style: DefaultTextStyle.of(context).style.merge(TextStyle(fontSize: fine('mainText'), height: 1.3, fontWeight: FontWeight.w900))),
      textDirection: TextDirection.rtl,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = text.width;
    text.dispose();
    return width + 24 + (fineOn('mainIconShow') ? fine('mainIcon') * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5) + 6 : 0);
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
      final ink = on ? context.tint('mainPickInk') ?? headTone(context) : context.tint('mainInk') ?? p.muted;
      final wash = context.tint('mainPickBg') ?? gold.withValues(alpha: 0.13);
      final size = fine('mainIcon') * scale;
      return Semantics(
        key: on ? _picked : null,
        button: true,
        selected: on,
        child: SizedBox(width: width, child: InkWell(
          onTap: () => st.setMain(m.id),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            margin: style == 'pill' ? const EdgeInsets.symmetric(horizontal: 4, vertical: 5) : null,
            decoration: BoxDecoration(color: on && style != 'plain' ? wash : wash.withValues(alpha: 0), borderRadius: style == 'pill' ? BorderRadius.circular(40) : null),
            child: Column(children: [
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(6, line, 6, 0),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (fineOn('mainIconShow')) ...[
                        m.imageUrl.isEmpty
                            ? AppIcon(sectionIcon(m.icon), size: size, color: ink)
                            : NetworkPhoto(url: m.imageUrl, width: size, height: size, fit: BoxFit.contain),
                        const SizedBox(width: 6),
                      ],
                      Text(m.label, maxLines: 1, style: TextStyle(color: ink, fontSize: fine('mainText'), height: 1.3, fontWeight: on ? FontWeight.w900 : FontWeight.w700)),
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

/// محتوى قسم رئيسي ليس إعلانات: خدمات السيارات بطاقات، والوظائف قائمتها.
class MainSectionBody extends StatelessWidget {
  final HarajState st;
  final MainSection section;

  /// ما يحجبه زر الوسط من آخر القائمة.
  final double bottom;
  const MainSectionBody({super.key, required this.st, required this.section, this.bottom = 0});

  @override
  Widget build(BuildContext context) => section.kind == 'jobs' ? _jobs(context) : _services(context);

  Widget _jobs(BuildContext context) {
    final kind = section.items.contains(st.jobKind) ? st.jobKind : section.items.first;
    return Column(children: [
      CategoryStrip(
        entries: [
          for (final k in section.items)
            k == 'offer'
                ? const CategoryEntry(id: 'offer', label: 'وظائف شاغرة', icon: Icons.work_rounded)
                : const CategoryEntry(id: 'seeker', label: 'باحثون عن عمل', icon: Icons.person_search_rounded),
          const CategoryEntry(id: '__mine', label: 'إعلاناتي وطلباتي', icon: Icons.folder_shared_rounded),
        ],
        selectedId: kind,
        shape: st.categoryIconShape,
        margin: EdgeInsets.fromLTRB(st.homeSideMargin, fine('homeStack'), st.homeSideMargin, 0),
        onSelect: (id) async {
          if (id != '__mine') return st.setJobKind(id);
          if (!await ensureSignedIn(context, st) || !context.mounted) return;
          await Navigator.push(context, stateRoute(st, () => MyJobsPage(st)));
        },
      ),
      Expanded(child: JobsFeed(key: ValueKey(kind), st: st, kind: kind)),
    ]);
  }

  Widget _services(BuildContext context) {
    final cards = [
      for (final s in section.items) _ServiceCard(icon: serviceIcon(s), title: serviceLabel(s), hint: serviceHint(s), onTap: () => openRideService(context, st, s)),
    ];
    return ListView(
      padding: EdgeInsets.fromLTRB(st.homeSideMargin, 14, st.homeSideMargin, 16 + bottom),
      children: [
        Text('السعر بالكيلو تلقائياً • يصل الطلب لأقرب سائق • الدفع كاش', textAlign: TextAlign.center, style: context.txSub),
        const SizedBox(height: 12),
        for (var i = 0; i < cards.length; i += 2) ...[
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: cards[i]),
              if (i + 1 < cards.length) ...[const SizedBox(width: 10), Expanded(child: cards[i + 1])],
            ]),
          ),
          const SizedBox(height: 10),
        ],
        Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: Icon(Icons.receipt_long_rounded, color: context.palette.primary),
            title: Text('طلباتي', style: context.txStrong),
            subtitle: Text('متابعة الطلب الجاري والطلبات السابقة', style: context.txSub),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              if (!await ensureSignedIn(context, st) || !context.mounted) return;
              await Navigator.push(context, stateRoute(st, () => ShippingRequestsPage(st)));
            },
          ),
        ),
      ],
    );
  }
}

class _ServiceCard extends StatelessWidget {
  final IconData icon;
  final String title, hint;
  final VoidCallback onTap;
  const _ServiceCard({required this.icon, required this.title, required this.hint, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette, tone = headTone(context);
    return Material(
      color: p.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: p.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 16, 10, 14),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(
              width: 60,
              height: 60,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: p.gold.withValues(alpha: 0.12), border: Border.all(color: p.gold.withValues(alpha: 0.5))),
              child: AppIcon(icon, size: 32, color: tone),
            ),
            const SizedBox(height: 10),
            Text(title, textAlign: TextAlign.center, style: context.txCard),
            const SizedBox(height: 2),
            Text(hint, textAlign: TextAlign.center, style: context.txSub),
          ]),
        ),
      ),
    );
  }
}
