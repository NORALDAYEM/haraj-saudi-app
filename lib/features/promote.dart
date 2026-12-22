import 'package:flutter/material.dart';

import '../main.dart';
import 'coin_store_page.dart';

/// شراء ميزة بالعملات الذهبية (تمييز، رفع لأعلى، نشر...): السعر والرصيد واضحان،
/// ومع رصيد غير كافٍ يظهر زر «اشحن العملات» بدل التأكيد. يعيد true عند التأكيد.
Future<bool> confirmCoinPurchase(
  BuildContext context,
  HarajState st, {
  required String title,
  required String description,
  required int cost,
  IconData icon = Icons.workspace_premium_rounded,
  String confirmLabel = 'تأكيد',
}) async {
  final r = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      final p = ctx.palette;
      final balance = st.goldCoins;
      final enough = !st.liveMode || cost <= 0 || balance >= cost;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [p.gold, Color.lerp(p.gold, Colors.black, 0.25)!])),
                child: Icon(icon, color: Colors.white, size: 32),
              ),
            ),
            const SizedBox(height: 12),
            Text(title, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: p.ink)),
            const SizedBox(height: 6),
            Text(description, textAlign: TextAlign.center, style: TextStyle(color: p.muted, height: 1.45)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: p.gold.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14), border: Border.all(color: p.gold.withValues(alpha: 0.4))),
              child: Row(children: [
                Icon(Icons.monetization_on_rounded, color: p.gold),
                const SizedBox(width: 8),
                Expanded(child: Text(cost > 0 ? 'التكلفة: $cost عملة ذهبية' : 'مجاناً', style: TextStyle(fontWeight: FontWeight.w900, color: p.ink))),
                Text('رصيدك: $balance', style: TextStyle(fontWeight: FontWeight.w800, color: enough ? p.success : p.danger)),
              ]),
            ),
            const SizedBox(height: 14),
            if (enough)
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: p.gold),
                onPressed: () => Navigator.pop(ctx, true),
                icon: Icon(icon),
                label: Text(cost > 0 ? '$confirmLabel ($cost عملة)' : confirmLabel),
              )
            else ...[
              Text('رصيدك لا يكفي — تحتاج ${cost - balance} عملة إضافية.', textAlign: TextAlign.center, style: TextStyle(color: p.danger, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: p.gold),
                onPressed: () {
                  Navigator.pop(ctx, false);
                  Navigator.push(context, stateRoute(st, () => CoinStorePage(st)));
                },
                icon: const Icon(Icons.add_card_rounded),
                label: const Text('اشحن العملات الذهبية'),
              ),
            ],
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ليس الآن')),
          ]),
        ),
      );
    },
  );
  return r == true;
}

/// خطأ عملية مدفوعة: الرصيد غير الكافي يعرض الشحن مباشرة، وغيره رسالة عادية.
void showCoinError(BuildContext context, HarajState st, Object e) {
  if (!context.mounted) return;
  if (e is ApiException && e.code == ApiErrorCodes.insufficientCoins) {
    final needed = (e.data['needed'] as num?)?.toInt();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.monetization_on_rounded, color: ctx.palette.gold, size: 40),
        title: const Text('رصيد العملات لا يكفي'),
        content: Text(needed == null ? 'اشحن عملات ذهبية لإتمام العملية.' : 'تحتاج $needed عملة ذهبية لإتمام العملية.', textAlign: TextAlign.center),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('لاحقاً')),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.push(context, stateRoute(st, () => CoinStorePage(st)));
            },
            icon: const Icon(Icons.add_card_rounded),
            label: const Text('اشحن العملات'),
          ),
        ],
      ),
    );
    return;
  }
  showAppSnack(context, friendlyError(e), error: true);
}

/// رصيد العملات الذهبية في شريط الصفحة: يفتح الشحن مباشرة.
class CoinBalanceChip extends StatelessWidget {
  final HarajState st;
  const CoinBalanceChip(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 6),
        child: ActionChip(
          visualDensity: VisualDensity.compact,
          avatar: Icon(Icons.monetization_on_rounded, color: p.gold, size: 18),
          label: Text('${st.goldCoins}', style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
          side: BorderSide(color: p.gold.withValues(alpha: 0.5)),
          onPressed: () => Navigator.push(context, stateRoute(st, () => CoinStorePage(st))),
        ),
      ),
    );
  }
}
