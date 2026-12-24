import '../../core/fine_look.dart';
import '../../core/ui_text.dart';
import '../../main.dart';

/// شارة الصنف: مغلق أو نفدت كميته أو عليه خصم. لا شيء للإعلان العادي.
class SaleTag extends StatelessWidget {
  final ListingItem item;
  final double size;
  const SaleTag(this.item, {super.key, this.size = 11});

  static bool shows(ListingItem l) => l.soldOut || l.closedText.isNotEmpty || (l.sale != null && fineOn('saleShow'));

  @override
  Widget build(BuildContext context) {
    if (!shows(item)) return const SizedBox.shrink();
    final p = context.palette;
    final (label, color) = item.soldOut
        ? ('نفدت الكمية', Colors.black87)
        : item.closedText.isNotEmpty
            ? ('مغلق الآن', Colors.black87)
            : ('خصم ${item.sale!.percent}%', fineColor('saleBg') ?? p.danger);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
      child: Text(label, maxLines: 1, style: TextStyle(color: Colors.white, fontSize: size, height: 1.2, fontWeight: FontWeight.w800)),
    );
  }
}

/// السعر الأصلي مشطوباً بجانب سعر العرض.
class OldPrice extends StatelessWidget {
  final ListingItem item;
  final double size;
  const OldPrice(this.item, {super.key, required this.size});

  @override
  Widget build(BuildContext context) => item.sale == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsetsDirectional.only(start: 6),
          child: RawText(formatSar(item.priceSar), maxLines: 1, style: TextStyle(color: context.palette.muted, fontSize: size < 11 ? 11 : size, decoration: TextDecoration.lineThrough, fontWeight: FontWeight.w600)),
        );
}
