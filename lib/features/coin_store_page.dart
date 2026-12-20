import 'package:flutter/material.dart';

import '../main.dart';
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
    widget.st.refreshWallet();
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
                          Text('رصيدك الحالي', style: TextStyle(color: p.goldLight, fontWeight: FontWeight.w700)),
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
                                    style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                              ],
                            ),
                          ),
                          if (st.liveMode && !st.canSyncWithServer)
                            const Text('سجّل دخولك برقم جوالك ليُحفظ رصيدك',
                                style: TextStyle(color: Colors.white, fontSize: 12)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
        onRefresh: () async {
          await st.refreshWallet();
          await st.refreshBackend();
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          children: [
            Text('ماذا تفعل بالعملات؟', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: p.ink)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Use(icon: Icons.post_add_rounded, label: 'نشر إعلان', coins: st.standardAdCostCoins),
                _Use(icon: Icons.star_rounded, label: 'تمييز ${st.featuredDurationDays} أيام', coins: st.featuredAdCostCoins),
                _Use(icon: Icons.arrow_upward_rounded, label: 'رفع للأعلى', coins: st.bumpCostCoins),
                _Use(icon: Icons.gavel_rounded, label: 'دخول مزاد', coins: st.auctionEntryFeeCoins),
              ],
            ),
            const SizedBox(height: 18),
            Text('اشحن رصيدك', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: p.ink)),
            const SizedBox(height: 8),
            PayPalTopUpSection(st),
            const SizedBox(height: 18),
            Text('سجل العمليات', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: p.ink)),
            const SizedBox(height: 8),
            if (st.coinGrants.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text('لا توجد عمليات بعد', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                ),
              )
            else
              Card(
                child: Column(
                  children: [
                    for (final g in st.coinGrants.take(50))
                      ListTile(
                        dense: true,
                        leading: Icon(
                          g.amount >= 0 ? Icons.add_circle_outline_rounded : Icons.remove_circle_outline_rounded,
                          color: g.amount >= 0 ? p.success : p.danger,
                        ),
                        title: Text(g.reason),
                        subtitle: Text(formatAgo(g.grantedAt)),
                        trailing: Text(
                          '${g.amount >= 0 ? '+' : ''}${g.amount}',
                          style: TextStyle(fontWeight: FontWeight.w800, color: g.amount >= 0 ? p.success : p.danger),
                        ),
                      ),
                  ],
                ),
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

class _Use extends StatelessWidget {
  final IconData icon;
  final String label;
  final int coins;
  const _Use({required this.icon, required this.label, required this.coins});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: p.primary),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: p.ink)),
          const SizedBox(width: 6),
          Text('$coins', style: TextStyle(color: p.gold, fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }
}
