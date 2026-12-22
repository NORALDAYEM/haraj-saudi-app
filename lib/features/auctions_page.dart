import 'dart:async';

import '../core/ui_text.dart';

import '../main.dart';
import 'kyc_page.dart';
import 'requests_pages.dart';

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
    if (widget.st.liveMode && widget.st.listings.isEmpty) {
      unawaited(widget.st.fetchListings());
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final p = context.palette;
    final items = st.listings.where((l) => l.isAuction && l.isActive).toList()
      ..sort((a, b) {
        final ea = a.auction?.endsAt ?? DateTime(2100);
        final eb = b.auction?.endsAt ?? DateTime(2100);
        return ea.compareTo(eb);
      });
    return Scaffold(
      appBar: AppBar(title: const Text('المزادات')),
      body: !st.enableAuctions
          ? const _Empty(icon: Icons.gavel_rounded, text: 'المزادات متوقفة مؤقتاً من الإدارة')
          : RefreshIndicator(
              onRefresh: st.fetchListings,
              child: items.isEmpty
                  ? ListView(
                      children: [
                        const SizedBox(height: 120),
                        _Empty(
                          icon: Icons.gavel_rounded,
                          text: st.marketLoading
                              ? 'جاري التحميل...'
                              : st.marketError ?? 'لا توجد مزادات جارية الآن',
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final l = items[i];
                        final a = l.auction;
                        final left = a?.remaining ?? Duration.zero;
                        return Card(
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => Navigator.push(
                                context, stateRoute(st, () => AuctionDetailPage(st, l))),
                            child: Row(
                              children: [
                                NetworkPhoto(url: l.primaryImage, width: 110, height: 110),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        RawText(l.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontWeight: FontWeight.w800)),
                                        const SizedBox(height: 6),
                                        Text(
                                          a?.currentBid == null
                                              ? 'يبدأ من ${formatSar(l.displayPrice)}'
                                              : 'أعلى مزايدة ${formatSar(l.displayPrice)}',
                                          style: TextStyle(color: p.primary, fontWeight: FontWeight.w800),
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            Icon(Icons.timer_outlined,
                                                size: 16,
                                                color: left.inMinutes < 10 ? p.danger : p.muted),
                                            const SizedBox(width: 4),
                                            Text(formatCountdown(left),
                                                style: TextStyle(
                                                    color: left.inMinutes < 10 ? p.danger : p.muted,
                                                    fontFeatures: const [FontFeature.tabularFigures()])),
                                            const Spacer(),
                                            Text('${a?.bidCount ?? 0} مزايدة',
                                                style: TextStyle(color: p.muted, fontSize: 12)),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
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

  Future<void> _bid() async {
    final st = widget.st;
    if (!await ensureSignedIn(context, st)) return;
    if (!mounted) return;
    if (st.requireKycToBid && st.kyc.status != 'verified') {
      showAppSnack(context, 'المزايدة تتطلب توثيق الهوية أولاً', error: true);
      Navigator.push(context, stateRoute(st, () => KycPage(st)));
      return;
    }
    final amount = double.tryParse(normalizeDigits(amountCtrl.text).replaceAll(',', '').trim());
    final a = item.auction;
    if (amount == null || a == null) {
      showAppSnack(context, 'أدخل مبلغاً صحيحاً', error: true);
      return;
    }
    if (amount < a.minimumNextBid) {
      showAppSnack(context, 'أقل مزايدة مسموحة ${formatSar(a.minimumNextBid)}', error: true);
      return;
    }
    if (!a.joined && st.auctionEntryFeeCoins > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('رسوم دخول المزاد'),
          content: Text(
              'يُخصم ${st.auctionEntryFeeCoins} عملة مرة واحدة لدخول هذا المزاد.\nرصيدك الحالي ${st.goldCoins} عملة.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('موافق')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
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
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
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
    return Scaffold(
      appBar: AppBar(title: const Text('تفاصيل المزاد')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: NetworkPhoto(url: item.primaryImage, height: 200, width: double.infinity),
            ),
            const SizedBox(height: 12),
            RawText(item.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            RawText('${item.seller} • ${item.locationLabel}', style: TextStyle(color: p.muted)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: (running ? p.danger : p.muted).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: (running ? p.danger : p.muted).withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a?.currentBid == null ? 'سعر البداية' : 'أعلى مزايدة',
                            style: TextStyle(color: p.muted)),
                        Text(formatSar(item.displayPrice),
                            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: p.primary)),
                        if (a?.leading == true)
                          Text('أنت صاحب أعلى مزايدة 🎉',
                              style: TextStyle(color: p.success, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('الوقت المتبقي', style: TextStyle(color: p.muted)),
                      Text(formatCountdown(left),
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: running ? p.danger : p.muted,
                              fontFeatures: const [FontFeature.tabularFigures()])),
                    ],
                  ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: TextStyle(color: p.danger)),
            ],
            const SizedBox(height: 14),
            if (own)
              Card(
                child: ListTile(
                  leading: Icon(Icons.storefront_rounded, color: p.primary),
                  title: const Text('هذا مزادك'),
                  subtitle: Text('عدد المزايدات: ${a?.bidCount ?? 0}'),
                ),
              )
            else if (running) ...[
              Text('الحد الأدنى للمزايدة التالية: ${formatSar(a!.minimumNextBid)} '
                  '(الزيادة ${formatSar(a.minIncrement)})'),
              const SizedBox(height: 8),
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
              const SizedBox(height: 10),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: p.danger),
                onPressed: _bidding || _loading ? null : _bid,
                icon: const Icon(Icons.gavel_rounded),
                label: Text(_bidding ? 'جاري الإرسال...' : 'زايد الآن'),
              ),
              if (a.buyNowPrice != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: p.gold,
                    side: BorderSide(color: p.gold, width: 1.6),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  onPressed: _bidding || _loading
                      ? null
                      : () {
                          amountCtrl.text = a.buyNowPrice!.round().toString();
                          _bid();
                        },
                  icon: const Icon(Icons.flash_on_rounded),
                  label: Text('اشترِ الآن وأغلق المزاد بـ ${formatSar(a.buyNowPrice!)}'),
                ),
              ],
              if (!(a.joined) && widget.st.auctionEntryFeeCoins > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('رسوم الدخول ${widget.st.auctionEntryFeeCoins} عملة مرة واحدة',
                      textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12)),
                ),
            ] else
              Card(
                child: ListTile(
                  leading: Icon(a?.closedByBuyNow == true ? Icons.flash_on_rounded : Icons.lock_clock, color: p.gold),
                  title: Text(a?.closedByBuyNow == true ? 'أُغلق المزاد بسعر الإغلاق الفوري' : 'انتهى هذا المزاد'),
                  subtitle: (a?.winnerName ?? '').isEmpty ? null : Text('الفائز: ${a!.winnerName}'),
                ),
              ),
            const SizedBox(height: 18),
            Text('سجل المزايدات', style: TextStyle(fontWeight: FontWeight.w800, color: p.ink, fontSize: 16)),
            const SizedBox(height: 8),
            if (_loading && bids.isEmpty)
              const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
            else if (bids.isEmpty)
              Text('لا توجد مزايدات بعد — كن أول المزايدين', style: TextStyle(color: p.muted))
            else
              ...bids.map((b) => Card(
                    child: ListTile(
                      leading: CircleAvatar(child: RawText(b.name.isEmpty ? '؟' : b.name.characters.first)),
                      title: Row(
                        children: [
                          Flexible(child: RawText(b.name)),
                          if (b.verified) ...[
                            const SizedBox(width: 4),
                            Icon(Icons.verified_rounded, size: 16, color: p.verifiedBlue),
                          ],
                        ],
                      ),
                      subtitle: Text(formatAgo(b.at)),
                      trailing: Text(formatSar(b.amount),
                          style: TextStyle(fontWeight: FontWeight.w800, color: p.primary)),
                    ),
                  )),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Empty({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: p.muted),
            const SizedBox(height: 10),
            Text(text, textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
          ],
        ),
      ),
    );
  }
}
