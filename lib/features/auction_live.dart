import 'dart:async';
import 'dart:math' as math;

import '../core/ui_text.dart';
import '../main.dart';
import 'auctions_page.dart';
import 'shared/uib_widgets.dart';
import 'ui_kit.dart';

/// مطرقة المزاد: ضربتان ثم استراحة، ما دام هناك مزاد يعمل. تتوقف لمن أوقف الحركة في جواله.
class HammerSwing extends StatefulWidget {
  final bool active;
  final Widget child;
  const HammerSwing({super.key, required this.active, required this.child});

  @override
  State<HammerSwing> createState() => _HammerSwingState();
}

class _HammerSwingState extends State<HammerSwing> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this);
  Timer? _rest;

  bool get _on => widget.active && setting('auction.hammer', true) && !MediaQuery.disableAnimationsOf(context);

  void _strike() {
    if (!mounted || !_on) return;
    _c.duration = Duration(milliseconds: setting('auction.hammerMs', 1400));
    _c.forward(from: 0);
    // الاستراحة توفر البطارية وتبقي الحركة لافتة.
    _rest = Timer(_c.duration! + const Duration(milliseconds: 1600), _strike);
  }

  void _sync() {
    if (_on == (_rest?.isActive ?? false)) return;
    _rest?.cancel();
    _on ? _strike() : _c.value = 0;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(HammerSwing old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _rest?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) => Transform.rotate(
          angle: -0.55 * math.pow(math.sin(_c.value * 2 * math.pi), 2).toDouble(),
          alignment: Alignment.bottomRight,
          child: child,
        ),
      );
}

/// هل في السوق مزاد يعمل الآن؟
bool hasLiveAuctions(HarajState st) => st.auctionListings.any((l) => l.isActive && (l.auction?.isRunning ?? false));

void openAuction(BuildContext context, HarajState st, ListingItem item) =>
    Navigator.push(context, stateRoute(st, () => AuctionDetailPage(st, item)));

/// على صورة الإعلان: السعر الحالي مع صورة صاحب أعلى مزايدة واسمه.
/// الضغط يفتح ملفه، أو سجل المزايدات إن كان اسمه مخفياً.
class TopBidderChip extends StatelessWidget {
  final HarajState st;
  final ListingItem item;
  const TopBidderChip({super.key, required this.st, required this.item});

  static bool shows(ListingItem item) => item.auction?.topBidder != null;

  @override
  Widget build(BuildContext context) {
    final a = item.auction;
    final b = a?.topBidder;
    if (a == null || b == null) return const SizedBox.shrink();
    const white = TextStyle(color: Colors.white, fontSize: 11, height: 1.25, fontWeight: FontWeight.w700);
    return Material(
      color: Colors.black.withValues(alpha: 0.62),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: context.palette.gold)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => b.id.isEmpty ? openAuction(context, st, item) : openUserProfile(context, st, b.id, name: b.name, avatar: b.avatarUrl),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            AppAvatar(source: b.avatarUrl, name: b.name, radius: 11),
            const SizedBox(width: 5),
            Flexible(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                RawText(b.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: white),
                FittedBox(fit: BoxFit.scaleDown, child: Text(formatSar(a.displayPrice), style: white.copyWith(color: context.palette.goldLight))),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// صاحب المزاد يقرر ظهور أسماء المزايدين، ما لم تحدده الإدارة.
bool get sellerControlsBidders => setting('auction.bidderNames', 'show') == 'seller';

class HideBiddersSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  const HideBiddersSwitch({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('إخفاء أسماء المزايدين'),
        subtitle: const Text('يظهر «مزايد 1» بدل الاسم والصورة، وتبقى الأسماء ظاهرة لك'),
        value: value,
        onChanged: onChanged,
      );
}

/// مدة المزاد بالكتابة، بجانب المدد الجاهزة. الفارغة تعني المدة المختارة.
class AuctionHoursField extends StatelessWidget {
  final TextEditingController controller;
  const AuctionHoursField(this.controller, {super.key});

  /// (الساعات، نص الخطأ): الساعات null إن كانت الخانة فارغة.
  static (int?, String?) read(TextEditingController c) {
    final text = normalizeDigits(c.text).trim();
    if (text.isEmpty) return (null, null);
    final max = setting('auction.maxHours', 336);
    final n = int.tryParse(text);
    return n == null || n < 1 || n > max ? (null, 'اكتب مدة المزاد بالساعات من 1 إلى $max') : (n, null);
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: 'أو اكتب المدة بالساعات (اختياري)',
          helperText: 'حتى ${setting('auction.maxHours', 336)} ساعة. اليوم 24 ساعة',
          helperMaxLines: 2,
        ),
      );
}
