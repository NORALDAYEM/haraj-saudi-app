import 'dart:async';

import '../core/ui_text.dart';

import '../main.dart';
import 'auction_live.dart';
import 'chats_page.dart' show openChatWithSeller;
import 'kyc_page.dart';
import 'promote.dart';
import 'requests_pages.dart';
import 'shared/uib_widgets.dart';
import 'ui_kit.dart';

String formatCountdown(Duration d) {
  if (d <= Duration.zero) return 'انتهى';
  final days = d.inDays;
  final h = d.inHours % 24;
  final m = (d.inMinutes % 60).toString().padLeft(2, '0');
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  if (days > 0) return '$days يوم ${h.toString().padLeft(2, '0')}:$m';
  return '${d.inHours.toString().padLeft(2, '0')}:$m:$s';
}

/// تبويب المزادات: كل المزادات الجارية من السيرفر.
class AuctionsPage extends StatefulWidget {
  final HarajState st;
  const AuctionsPage(this.st, {super.key});

  @override
  State<AuctionsPage> createState() => _AuctionsPageState();
}

class _AuctionsPageState extends State<AuctionsPage> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    if (widget.st.liveMode && widget.st.listings.isEmpty) unawaited(widget.st.fetchListings());
    unawaited(widget.st.fetchAuctions());
  }

  Future<void> _refresh() async {
    await widget.st.fetchListings();
    await widget.st.fetchAuctions();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final items = st.auctionListings.where((l) => l.isActive).toList()
      ..sort((a, b) {
        final ea = a.auction?.endsAt ?? DateTime(2100);
        final eb = b.auction?.endsAt ?? DateTime(2100);
        return ea.compareTo(eb);
      });
    final Widget body;
    if (!st.enableAuctions) {
      body = const StateView.empty(Icons.gavel_rounded, 'المزادات متوقفة مؤقتاً من الإدارة');
    } else if (items.isEmpty) {
      body = st.marketLoading
          ? const StateView.loading()
          : st.marketError != null
              ? StateView.error(st.marketError!, _refresh)
              : AppRefresh(
                  onRefresh: _refresh,
                  child: const StateView.empty(Icons.gavel_rounded, 'لا توجد مزادات جارية الآن', scrollable: true),
                );
    } else {
      body = AppRefresh(
        onRefresh: _refresh,
        child: ListView.separated(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
          itemCount: items.length,
          separatorBuilder: (_, __) => SizedBox(height: fine('aucGap')),
          itemBuilder: (_, i) => _AuctionCard(
            st,
            items[i],
            onTap: () => Navigator.push(context, stateRoute(st, () => AuctionDetailPage(st, items[i]))),
          ),
        ),
      );
    }
    return Scaffold(appBar: AppBar(title: const Text('المزادات')), body: body);
  }
}

class _AuctionCard extends StatelessWidget {
  final HarajState st;
  final ListingItem l;
  final VoidCallback onTap;
  const _AuctionCard(this.st, this.l, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = l.auction;
    final left = a?.remaining ?? Duration.zero;
    final tone = left.inMinutes < 10 ? p.danger : p.muted;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(fine('aucPad')),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(fine('aucPhotoRadius')),
                child: NetworkPhoto(url: l.primaryImage, width: fine('aucPhoto'), height: fine('aucPhoto')),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RawText(l.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txStrong),
                    const SizedBox(height: 4),
                    Text(a?.currentBid == null ? 'يبدأ من' : 'أعلى مزايدة', style: context.txSub),
                    Text(formatSar(l.displayPrice), style: context.txCard.fine('aucPrice', context.tint('aucPriceInk') ?? p.primary)),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        if (fineOn('aucTimer')) TagChip(formatCountdown(left), icon: Icons.timer_outlined, color: tone),
                        if (fineOn('aucCount')) HammerSwing(active: a?.isRunning ?? false, child: TagChip('${a?.bidCount ?? 0} مزايدة', icon: Icons.gavel_rounded, color: p.primary)),
                      ],
                    ),
                    if (fineOn('aucTop') && TopBidderChip.shows(l)) ...[const SizedBox(height: 8), TopBidderChip(st: st, item: l)],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AuctionDetailPage extends StatefulWidget {
  final HarajState st;
  final ListingItem item;
  const AuctionDetailPage(this.st, this.item, {super.key});

  @override
  State<AuctionDetailPage> createState() => _AuctionDetailPageState();
}

class _AuctionDetailPageState extends State<AuctionDetailPage> {
  late ListingItem item = widget.item;
  List<BidView> bids = const [];
  bool _loading = true;
  bool _bidding = false;
  bool _hiding = false;
  String? _error;
  Timer? _tick;
  RemotePoller? _poll;
  final amountCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _poll = RemotePoller('client.auctionPollSec', 10, () => _load(silent: true));
    _load();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _poll?.cancel();
    amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final fresh = await widget.st.fetchListing(item.id);
      final list = await widget.st.fetchBids(item);
      if (!mounted) return;
      setState(() {
        if (fresh != null) item = fresh;
        bids = list;
        _error = null;
        if (amountCtrl.text.isEmpty) {
          amountCtrl.text = (item.auction?.minimumNextBid ?? item.priceSar).round().toString();
        }
      });
    } catch (e) {
      if (mounted && !silent) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  Future<void> _setHidden(bool hide) async {
    setState(() => _hiding = true);
    try {
      await widget.st.setBiddersHidden(item, hide);
      await _load(silent: true);
      if (mounted) showAppSnack(context, hide ? 'أُخفيت أسماء المزايدين' : 'أسماء المزايدين ظاهرة الآن');
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _hiding = false);
    }
  }

  Future<void> _bid({bool buyNow = false}) async {
    if (_bidding) return;
    final st = widget.st;
    if (!await ensureSignedIn(context, st)) return;
    if (!mounted) return;
    if (st.requireKycToBid && st.kyc.status != 'verified') {
      showAppSnack(context, 'المزايدة تتطلب توثيق الهوية أولاً', error: true);
      Navigator.push(context, stateRoute(st, () => KycPage(st)));
      return;
    }
    final a = item.auction;
    final amount =
        buyNow ? a?.buyNowPrice : double.tryParse(normalizeDigits(amountCtrl.text).replaceAll(',', '').trim());
    if (amount == null || a == null) {
      showAppSnack(context, 'أدخل مبلغاً صحيحاً', error: true);
      return;
    }
    if (amount < a.minimumNextBid) {
      showAppSnack(context, 'أقل مزايدة مسموحة ${formatSar(a.minimumNextBid)}', error: true);
      return;
    }
    // الشراء الفوري يغلق المزاد نهائياً، فلا يتم بضغطة واحدة.
    if (buyNow) {
      final sure = await confirmAction(
        context,
        title: 'شراء فوري؟',
        body: 'تشتري السلعة بـ ${formatSar(amount)} ويُغلق المزاد فوراً.',
        ok: 'اشترِ الآن',
      );
      if (!sure || !mounted) return;
    }
    if (!a.joined && st.auctionEntryFeeCoins > 0) {
      final ok = await confirmCoinPurchase(
        context,
        st,
        title: 'رسوم دخول المزاد',
        description: 'تُخصم مرة واحدة فقط لدخول هذا المزاد.',
        cost: st.auctionEntryFeeCoins,
        icon: Icons.gavel_rounded,
        confirmLabel: 'دخول المزاد',
      );
      if (!ok || !mounted) return;
    }
    setState(() => _bidding = true);
    try {
      final next = await st.placeBidOn(item, amount);
      if (!mounted) return;
      setState(() {
        item = next;
        amountCtrl.text = (next.auction?.minimumNextBid ?? amount).round().toString();
      });
      showAppSnack(
          context,
          next.auction?.closedByBuyNow == true
              ? 'مبروك! فزت بالمزاد 🏆 تواصل مع البائع من الدردشة'
              : 'تم تسجيل مزايدتك ${formatSar(amount)}');
      await _load(silent: true);
    } catch (e) {
      if (mounted) showCoinError(context, st, e);
    } finally {
      if (mounted) setState(() => _bidding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = item.auction;
    final left = a?.remaining ?? Duration.zero;
    final running = a?.isRunning ?? false;
    final own = widget.st.isOwnListing(item);
    final tone = running ? p.danger : p.muted;
    return Scaffold(
      appBar: AppBar(title: const Text('تفاصيل المزاد')),
      body: AppRefresh(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: laidOut(widget.st.control.visibleIds('auction.sections'), {
            'photo': [ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: NetworkPhoto(url: item.primaryImage, height: fine('aucCover'), width: double.infinity),
            ),
            const SizedBox(height: 12)],
            'title': [RawText(item.title, style: context.txTitle),
            const SizedBox(height: 4),
            RawText('${item.seller} • ${item.locationLabel}', style: context.txSub),
            // الوصف وبقية الصور والتعليقات في صفحة الإعلان.
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => Navigator.push(context, stateRoute(widget.st, () => ListingDetailPage(widget.st, item))),
                icon: const Icon(Icons.article_outlined, size: 20),
                label: const Text('الوصف والصور والتعليقات'),
              ),
            ),
            const SizedBox(height: 4)],
            'figures': [Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: tone.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: tone.withValues(alpha: 0.3)),
              ),
              // العمودان متجاوران، وينزل الوقت سطراً إن ضاق العرض بدل أن ينكسر السعر.
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 24,
                runSpacing: 12,
                children: [
                  _figure(a?.currentBid == null ? 'سعر البداية' : 'أعلى مزايدة', formatSar(item.displayPrice), p.primary),
                  _figure('الوقت المتبقي', formatCountdown(left), tone),
                  if (a?.leading == true && running)
                    TagChip('أنت صاحب أعلى مزايدة', icon: Icons.emoji_events_rounded, color: p.success),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              InfoNote(
                Icons.cloud_off_rounded,
                _error!,
                color: p.danger,
                trailing: TextButton(onPressed: _load, child: const Text('إعادة المحاولة')),
              ),
            ],
            const SizedBox(height: 16)],
            'bid': [if (own)
              Column(children: [
                InfoNote(Icons.storefront_rounded, 'هذا مزادك • عدد المزايدات: ${a?.bidCount ?? 0}'),
                if (sellerControlsBidders && a != null) HideBiddersSwitch(value: a.hideBidders, onChanged: _hiding ? null : _setHidden),
              ])
            else if (running) ...[
              Text('الحد الأدنى للمزايدة التالية: ${formatSar(a!.minimumNextBid)} '
                  '(الزيادة ${formatSar(a.minIncrement)})', style: context.txBody),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: amountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'مبلغ مزايدتك (ر.س)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'زيادة بالحد الأدنى',
                    onPressed: () {
                      final current = double.tryParse(normalizeDigits(amountCtrl.text)) ?? a.minimumNextBid;
                      final base = current < a.minimumNextBid ? a.minimumNextBid : current + a.minIncrement;
                      amountCtrl.text = base.round().toString();
                    },
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              BusyButton(
                color: fineColor('aucBtn') ?? p.danger,
                busy: _bidding,
                onPressed: _loading ? null : _bid,
                icon: Icons.gavel_rounded,
                label: 'زايد الآن',
              ),
              if (a.buyNowPrice != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: p.gold, side: BorderSide(color: p.gold, width: 1.6)),
                  onPressed: _bidding || _loading ? null : () => _bid(buyNow: true),
                  icon: const Icon(Icons.flash_on_rounded),
                  label: Text('اشترِ الآن وأغلق المزاد بـ ${formatSar(a.buyNowPrice!)}', textAlign: TextAlign.center),
                ),
              ],
              if (!(a.joined) && widget.st.auctionEntryFeeCoins > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('رسوم الدخول ${widget.st.auctionEntryFeeCoins} عملة مرة واحدة',
                      textAlign: TextAlign.center, style: context.txSub),
                ),
            ] else ...[
              InfoNote(
                a?.closedByBuyNow == true ? Icons.flash_on_rounded : Icons.lock_clock,
                '${a?.closedByBuyNow == true ? 'أُغلق المزاد بسعر الإغلاق الفوري' : 'انتهى هذا المزاد'}'
                '${(a?.winnerName ?? '').isEmpty ? '' : '\nالفائز: ${a!.winnerName}'}',
                color: p.gold,
              ),
              if (a?.leading == true) ...[
                const SizedBox(height: 12),
                BusyButton(
                  onPressed: () => openChatWithSeller(context, widget.st, item),
                  icon: Icons.chat_rounded,
                  label: 'مراسلة البائع لإتمام الشراء',
                ),
              ],
            ],
            ],
            'history': [SectionTitle(bids.isEmpty
                ? 'سجل المزايدات'
                : 'سجل المزايدات • ${{for (final b in bids) b.userId.isEmpty ? b.name : b.userId}.length} مزايد'),
            if (_loading && bids.isEmpty)
              const StateView.loading()
            else if (bids.isEmpty)
              const StateView.empty(Icons.gavel_rounded, 'لا توجد مزايدات بعد — كن أول المزايدين')
            else
              Card(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final b in bids)
                      PersonRow(
                        onTap: b.userId.isEmpty
                            ? null
                            : () => openUserProfile(context, widget.st, b.userId, name: b.name, avatar: b.avatarUrl),
                        avatar: AppAvatar(source: b.avatarUrl, name: b.name, radius: fine('aucFace')),
                        name: b.name,
                        verified: b.verified,
                        subtitle: formatAgo(b.at),
                        trailing: [Text(formatSar(b.amount), style: context.txStrong.copyWith(color: p.primary))],
                      ),
                  ],
                ),
              ),
            ],
          }),
        ),
      ),
    );
  }

  Widget _figure(String label, String value, Color color) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: context.txSub),
          Text(value,
              style: context.txTitle.fine('aucFigure').copyWith(color: color, fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      );
}
