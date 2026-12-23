import '../core/ui_text.dart';

import '../main.dart';
import 'coin_store_page.dart';
import 'requests_pages.dart' show ensureSignedIn;
import 'shared/uib_widgets.dart';

/// متجر شحن العملات.
///
/// يفتح للرصيد وسجل العمليات حتى مع إيقاف الشحن، وعندها تختفي باقات الشراء كلياً.
Future<void> openCoinStore(BuildContext context, HarajState st) async {
  if (st.isGuest && !await ensureSignedIn(context, st)) return;
  if (context.mounted) await Navigator.push(context, stateRoute(st, () => CoinStorePage(st)));
}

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
  if (st.isGuest && !await ensureSignedIn(context, st)) return false;
  if (!context.mounted) return false;
  final r = await showUiaSheet<bool>(
    context,
    builder: (ctx) {
      final p = ctx.palette;
      final balance = st.goldCoins;
      final enough = !st.liveMode || cost <= 0 || balance >= cost;
      return SheetBody(
        children: [
          Center(
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [p.gold, Color.lerp(p.gold, Colors.black, 0.25)!]),
              ),
              child: Icon(icon, color: Colors.white, size: 32),
            ),
          ),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: ctx.txTitle),
          const SizedBox(height: 4),
          Text(description, textAlign: TextAlign.center, style: ctx.txBody.copyWith(color: p.muted)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: p.gold.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.gold.withValues(alpha: 0.4)),
            ),
            // السعر والرصيد متجاوران، وينزل الرصيد سطراً عند ضيق العرض.
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 16,
              runSpacing: 4,
              children: [
                Text(cost > 0 ? 'التكلفة: $cost عملة' : 'مجاناً', style: ctx.txStrong),
                Text('رصيدك: $balance', style: ctx.txStrong.copyWith(color: enough ? p.success : p.danger)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (enough)
            BusyButton(
              color: p.gold,
              onPressed: () => Navigator.pop(ctx, true),
              icon: icon,
              label: cost > 0 ? '$confirmLabel ($cost عملة)' : confirmLabel,
            )
          else ...[
            Text('رصيدك لا يكفي — تحتاج ${cost - balance} عملة إضافية.',
                textAlign: TextAlign.center, style: ctx.txStrong.copyWith(color: p.danger)),
            if (st.enablePayPal) ...[
              const SizedBox(height: 8),
              BusyButton(
                color: p.gold,
                onPressed: () {
                  Navigator.pop(ctx, false);
                  openCoinStore(context, st);
                },
                icon: Icons.add_card_rounded,
                label: 'اشحن العملات',
              ),
            ],
          ],
          const SizedBox(height: 4),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ليس الآن')),
        ],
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
          if (st.enablePayPal) FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              openCoinStore(context, st);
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
          onPressed: () => openCoinStore(context, st),
        ),
      ),
    );
  }
}
