import '../core/ui_text.dart';

import '../main.dart';
import 'pay_methods.dart';
import 'shared/uib_widgets.dart';
import 'ui_kit.dart';

/// متجر العملات: الرصيد، باقات الشحن عبر PayPal، أسعار الخدمات، وسجل العمليات.
class CoinStorePage extends StatefulWidget {
  final HarajState st;
  const CoinStorePage(this.st, {super.key});

  @override
  State<CoinStorePage> createState() => _CoinStorePageState();
}

class _CoinStorePageState extends State<CoinStorePage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshWallet());
  }

  Future<void> _refreshWallet() async {
    try {
      await widget.st.refreshWallet(silent: false);
    } catch (e) {
      if (mounted) showAppSnack(context, 'تعذر تحديث الرصيد: ${friendlyError(e)}', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(title: const Text('متجر العملات')),
      body: Column(
        children: [
          // بطاقة الرصيد ثابتة أعلى الصفحة وبارزة بعملة ذهبية.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Container(
              padding: const EdgeInsets.all(1.8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                gradient: LinearGradient(colors: [p.goldLight, p.gold, p.goldLight]),
                boxShadow: [
                  BoxShadow(color: p.gold.withValues(alpha: 0.35), blurRadius: 20, offset: const Offset(0, 8)),
                ],
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [p.primaryDark, p.primary, Color.lerp(p.primary, Colors.black, 0.3)!],
                  ),
                ),
                child: Row(
                  children: [
                    const GoldCoin3D(size: 58),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('رصيدك الحالي', style: context.txStrong.copyWith(color: p.goldLight)),
                          FittedBox(
                            alignment: AlignmentDirectional.centerStart,
                            fit: BoxFit.scaleDown,
                            child: Row(
                              children: [
                                ShaderMask(
                                  shaderCallback: (r) => const LinearGradient(
                                    colors: [Color(0xFFFFE08A), Color(0xFFF5B942), Color(0xFFFFE08A)],
                                  ).createShader(r),
                                  child: Text('${st.goldCoins}',
                                      style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w900)),
                                ),
                                const SizedBox(width: 6),
                                const Text('عملة',
                                    style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                              ],
                            ),
                          ),
                          if (st.liveMode && !st.canSyncWithServer)
                            Text('سجّل دخولك برقم جوالك ليُحفظ رصيدك', style: context.txSub.copyWith(color: Colors.white)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: AppRefresh(
              onRefresh: () async {
                await _refreshWallet();
                await st.refreshBackend();
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  const SectionTitle('ماذا تفعل بالعملات؟'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _Use(icon: Icons.post_add_rounded, label: 'نشر إعلان', coins: st.standardAdCostCoins),
                      _Use(icon: Icons.star_rounded, label: 'تمييز ${st.featuredDurationDays} أيام', coins: st.featuredAdCostCoins),
                      _Use(icon: Icons.arrow_upward_rounded, label: 'رفع للأعلى', coins: st.bumpCostCoins),
                      _Use(icon: Icons.gavel_rounded, label: 'دخول مزاد', coins: st.auctionEntryFeeCoins),
                      // خدمات تُسعّرها الإدارة: لا تظهر ما دامت مجانية.
                      if (st.nameChangeCostCoins > 0)
                        _Use(icon: Icons.badge_rounded, label: 'تغيير الاسم', coins: st.nameChangeCostCoins),
                      if (st.chatMediaCostCoins > 0)
                        _Use(icon: Icons.attach_file_rounded, label: 'وسائط الدردشة', coins: st.chatMediaCostCoins),
                    ],
                  ),
                  // الشحن موقوف من الإدارة: لا باقات ولا رسالة، إلا لمن له دفعة لم تكتمل.
                  if (st.canTopUp || st.pendingOrderId != null) ...[
                    const SectionTitle('اشحن رصيدك'),
                    if (st.payMethods('coins').where((m) => m.kind == 'support').firstOrNull case final m?) SupportTopUpCard(st, m),
                    if (st.payMethods('coins').any((m) => m.kind == 'transfer')) TransferTopUpSection(st),
                    if (st.paypalOn || st.pendingOrderId != null) PayPalTopUpSection(st),
                  ],
                  const SectionTitle('سجل العمليات'),
                  Card(
                    margin: EdgeInsets.zero,
                    child: st.coinGrants.isEmpty
                        ? const StateView.empty(Icons.receipt_long_rounded, 'لا توجد عمليات بعد')
                        : Column(children: [for (final g in st.coinGrants.take(50)) _LedgerRow(g)]),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LedgerRow extends StatelessWidget {
  final CoinGrantItem g;
  const _LedgerRow(this.g);

  @override
  Widget build(BuildContext context) {
    final plus = g.amount >= 0;
    final color = plus ? context.palette.success : context.palette.danger;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Icon(plus ? Icons.add_circle_outline_rounded : Icons.remove_circle_outline_rounded, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RawText(g.reason, style: context.txBody),
                Text(g.balanceAfter == null ? formatAgo(g.grantedAt) : '${formatAgo(g.grantedAt)} • الرصيد بعدها ${g.balanceAfter}', style: context.txSub),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text('${plus ? '+' : ''}${g.amount}',
              textDirection: TextDirection.ltr, style: context.txStrong.copyWith(color: color)),
        ],
      ),
    );
  }
}

class _Use extends StatelessWidget {
  final IconData icon;
  final String label;
  final int coins;
  const _Use({required this.icon, required this.label, required this.coins});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: p.primary),
          const SizedBox(width: 8),
          Flexible(child: Text(label, style: context.txBody)),
          const SizedBox(width: 8),
          Text(coins > 0 ? '$coins' : 'مجاناً', style: context.txStrong.copyWith(color: coins > 0 ? p.gold : p.success)),
        ],
      ),
    );
  }
}
