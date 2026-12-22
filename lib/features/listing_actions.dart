import 'dart:math' as math;

import '../core/ui_text.dart';

import '../main.dart';
import 'promote.dart';
import 'report_sheet.dart' show showReportSheet;
import 'share_qr.dart' show shareListing;

/// زر النقاط الثلاث على الإعلان (قائمة منسدلة صغيرة): لصاحبه (تعديل، إخفاء، تمييز، مزاد، حذف)،
/// وللمشرف حسب صلاحياته، ولغيرهما (مشاركة، إبلاغ).
class ListingActionsButton extends StatelessWidget {
  final HarajState st;
  final ListingItem item;
  final Color? color;
  final bool onImage;
  final VoidCallback? onChanged;

  /// داخل صفحة التفاصيل: ما له زر ظاهر في الصفحة لا يتكرر في القائمة.
  final bool inDetails;
  const ListingActionsButton(
      {super.key, required this.st, required this.item, this.color, this.onImage = false, this.onChanged, this.inDetails = false});

  @override
  Widget build(BuildContext context) {
    final btn = PopupMenuButton<String>(
      tooltip: 'خيارات الإعلان',
      padding: EdgeInsets.zero,
      iconSize: 22,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      icon: Icon(Icons.more_vert_rounded, color: color ?? (onImage ? Colors.white : null)),
      itemBuilder: (ctx) => _entries(ctx, st, item, inDetails),
      onSelected: (a) => runListingAction(context, st, item, a, onChanged: onChanged),
    );
    if (!onImage) return btn;
    return Material(
      color: Colors.black.withValues(alpha: 0.42),
      shape: const CircleBorder(),
      child: SizedBox(width: 34, height: 34, child: Center(child: btn)),
    );
  }
}

bool _isOwner(HarajState st, ListingItem item) =>
    st.isOwnListing(item) || (st.verifiedUserId != null && item.sellerId.isNotEmpty && item.sellerId == st.verifiedUserId);

List<PopupMenuEntry<String>> _entries(BuildContext context, HarajState st, ListingItem item, bool inDetails) {
  final owner = _isOwner(st, item);
  final canHide = st.hasModPermission('listings.manage');
  final canFeature = st.hasModPermission('listings.feature');
  final canEdit = st.hasModPermission('listings.edit');
  final shown = st.control.visibleIds('listing.ownerActions');
  // الرفع والتمييز يختفيان هنا أيضاً إن أخفتهما الإدارة، والحذف يبقى متاحاً دائماً في أحد المكانين.
  bool coinAction(String id, String flag) =>
      item.status == 'active' && st.shows(flag) && shown.contains(id) && !inDetails;
  final paused = item.status == 'paused';
  final auction = item.auction;
  // مزاد مفتوح بلا مزايدات (يمكن إلغاؤه).
  final cancellable = item.isAuction && auction != null && auction.open && auction.bidCount == 0;
  final p = context.palette;
  PopupMenuItem<String> row(IconData icon, String title, String value, {Color? color}) => PopupMenuItem<String>(
        value: value,
        height: 42,
        child: Row(children: [
          Icon(icon, size: 20, color: color ?? p.primary),
          const SizedBox(width: 10),
          Flexible(child: Text(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: color ?? p.ink))),
        ]),
      );
  return [
    if (owner) ...[
      row(Icons.edit_rounded, 'تعديل الإعلان', 'edit'),
      // كل إعلان في أي قسم: تمييز ورفع لأعلى بالعملات الذهبية.
      if (coinAction('feature', 'listing.featureAction'))
        row(Icons.workspace_premium_rounded, '${item.isFeatured ? 'تمديد التمييز' : 'تمييز الإعلان'} (${st.featuredAdCostCoins} عملة)', 'feature', color: p.gold),
      if (coinAction('bump', 'listing.bumpAction'))
        row(Icons.keyboard_double_arrow_up_rounded, 'رفع لأعلى القائمة (${st.bumpCostCoins} عملة)', 'bump', color: p.gold),
      if (!item.isAuction && !item.isRental && st.enableAuctions) row(Icons.gavel_rounded, 'رفع في المزاد', 'auction'),
      if (cancellable) row(Icons.gavel_outlined, 'إلغاء المزاد', 'cancelAuction'),
      row(paused ? Icons.visibility_rounded : Icons.visibility_off_rounded, paused ? 'إظهار الإعلان' : 'إخفاء الإعلان', 'pause'),
      if (!inDetails || !shown.contains('delete')) row(Icons.delete_rounded, 'حذف الإعلان', 'delete', color: p.danger),
      const PopupMenuDivider(height: 8),
    ] else if (canHide || canFeature || canEdit) ...[
      if (canEdit) row(Icons.edit_note_rounded, 'تعديل (إشراف)', 'modEdit'),
      if (canFeature) row(Icons.workspace_premium_rounded, item.isFeatured ? 'إلغاء التمييز' : 'تمييز 7 أيام', item.isFeatured ? 'modUnfeature' : 'modFeature', color: p.gold),
      if (canEdit && cancellable) row(Icons.gavel_outlined, 'إلغاء المزاد', 'modCancelAuction'),
      if (canHide) row(Icons.visibility_off_rounded, 'إخفاء (إشراف)', 'modHide', color: p.danger),
      if (canEdit) row(Icons.delete_forever_rounded, 'حذف (إشراف)', 'modDelete', color: p.danger),
      const PopupMenuDivider(height: 8),
    ],
    if (st.shows('listing.share') && !inDetails) row(Icons.ios_share_rounded, 'مشاركة', 'share'),
    if (!owner) row(Icons.flag_outlined, 'إبلاغ', 'report', color: p.danger),
  ];
}

Future<void> runListingAction(BuildContext context, HarajState st, ListingItem item, String action, {VoidCallback? onChanged}) async {
  final paused = item.status == 'paused';
  if (!context.mounted) return;
  Future<void> run(Future<void> Function() fn, String ok) async {
    try {
      await fn();
      if (context.mounted) showAppSnack(context, ok);
      onChanged?.call();
    } catch (e) {
      if (context.mounted) showCoinError(context, st, e);
    }
  }

  switch (action) {
    case 'edit':
      final changes = await _editSheet(context, item);
      if (changes != null && changes.isNotEmpty) await run(() => st.editMyListing(item, changes), 'تم حفظ التعديلات');
    case 'feature':
      if (await confirmCoinPurchase(
        context,
        st,
        title: item.isFeatured ? 'تمديد التمييز' : 'تمييز الإعلان',
        description: 'يظهر إعلانك في أول القائمة بإطار ذهبي مميز لمدة ${st.featuredDurationDays} أيام${item.isFeatured ? ' إضافية' : ''}، فيصل لمشترين أكثر.',
        cost: st.featuredAdCostCoins,
        confirmLabel: 'ميّز إعلاني',
      )) {
        await run(() => st.featureMyListing(item), 'تم تمييز الإعلان ⭐');
      }
    case 'bump':
      if (await confirmCoinPurchase(
        context,
        st,
        title: 'رفع الإعلان لأعلى',
        description: 'يعود إعلانك لأول القائمة في قسمه كأنه نُشر الآن.',
        cost: st.bumpCostCoins,
        icon: Icons.keyboard_double_arrow_up_rounded,
        confirmLabel: 'ارفع إعلاني',
      )) {
        await run(() => st.bumpMyListing(item), 'رُفع إعلانك لأعلى القائمة ⬆️');
      }
    case 'auction':
      final a = await _auctionSheet(context, item);
      if (a != null) {
        await run(
          () => st.startListingAuction(item, hours: a.$1, minIncrement: a.$2, startPrice: a.$3, buyNowPrice: a.$4),
          'تم رفع الإعلان في المزاد 🔨',
        );
      }
    case 'cancelAuction':
      if (await _confirm(context, 'إلغاء المزاد؟', 'يعود الإعلان إعلاناً عادياً بسعره.')) {
        await run(() => st.cancelListingAuction(item), 'أُلغي المزاد');
      }
    case 'pause':
      await run(() => st.setListingPaused(item, !paused), paused ? 'الإعلان ظاهر الآن' : 'أُخفي الإعلان، ويمكنك إظهاره من «إعلاناتي»');
    case 'delete':
      if (await _confirm(context, 'حذف الإعلان نهائياً؟', 'لا يمكن التراجع عن الحذف.', danger: true)) {
        await run(() => st.deleteMyListing(item), 'حُذف الإعلان');
      }
    case 'modFeature':
      await run(() => st.moderateListing(item, {'featuredDays': 7}), 'تم تمييز الإعلان');
    case 'modUnfeature':
      await run(() => st.moderateListing(item, {'featuredDays': 0}), 'أُلغي التمييز');
    case 'modEdit':
      final changes = await _editSheet(context, item);
      if (changes != null && changes.isNotEmpty) await run(() => st.moderateListing(item, changes), 'تم حفظ التعديلات');
    case 'modCancelAuction':
      if (await _confirm(context, 'إلغاء المزاد؟', 'يعود الإعلان إعلاناً عادياً.')) {
        await run(() => st.moderatorCancelAuction(item), 'أُلغي المزاد');
      }
    case 'modDelete':
      if (await _confirm(context, 'حذف الإعلان؟', 'سيُحذف ويُشعر صاحبه.', danger: true)) {
        await run(() => st.moderatorDeleteListing(item), 'حُذف الإعلان');
      }
    case 'modHide':
      if (await _confirm(context, 'إخفاء الإعلان؟', 'سيُخفى عن الجميع ويُشعر صاحبه.', danger: true)) {
        await run(() => st.moderateListing(item, {'status': 'hidden'}), 'أُخفي الإعلان');
      }
    case 'share':
      await shareListing(context, st, item);
    case 'report':
      showReportSheet(context, st, type: 'listing', id: item.id);
  }
}

Future<bool> _confirm(BuildContext context, String title, String body, {bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: ctx.palette.danger) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('تأكيد'),
        ),
      ],
    ),
  );
  return r == true;
}

Future<Map<String, dynamic>?> _editSheet(BuildContext context, ListingItem item) {
  final title = TextEditingController(text: item.title);
  final price = TextEditingController(text: item.priceSar.toStringAsFixed(0));
  final desc = TextEditingController(text: item.description);
  var cond = item.condition;
  final conditions = RemoteControl.current.activeOptions('listing.conditions', keep: cond);
  final bidsLocked = item.isAuction && (item.auction?.bidCount ?? 0) > 0;
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('تعديل الإعلان', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
              const SizedBox(height: 12),
              TextField(controller: title, maxLength: math.max(item.title.length, setting('listings.titleMax', 100)), decoration: const InputDecoration(labelText: 'العنوان')),
              TextField(
                controller: price,
                enabled: !bidsLocked,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: item.isAuction ? 'سعر بداية المزاد (ر.س)' : 'السعر (ر.س)',
                  helperText: bidsLocked ? 'لا يمكن تغيير سعر البداية بعد وجود مزايدات' : null,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final o in conditions) ChoiceChip(label: Text(o.label), selected: cond == o.id, onSelected: (_) => set(() => cond = o.id)),
              ]),
              const SizedBox(height: 10),
              TextField(controller: desc, maxLines: 5, maxLength: math.max(item.description.length, setting('listings.descMax', 2000)), decoration: const InputDecoration(labelText: 'الوصف', alignLabelWithHint: true)),
              FilledButton.icon(
                onPressed: () {
                  final titleMin = setting('listings.titleMin', 3);
                  if (title.text.trim() != item.title && title.text.trim().length < titleMin) {
                    showAppSnack(ctx, 'اكتب عنواناً واضحاً للإعلان ($titleMin أحرف على الأقل)', error: true);
                    return;
                  }
                  final out = <String, dynamic>{};
                  if (title.text.trim() != item.title) out['title'] = title.text.trim();
                  final pr = double.tryParse(normalizeDigits(price.text).trim());
                  if (!bidsLocked && pr != null && pr != item.priceSar) out['priceSar'] = pr;
                  if (desc.text.trim() != item.description) out['description'] = desc.text.trim();
                  if (cond != item.condition) out['condition'] = cond;
                  Navigator.pop(ctx, out);
                },
                icon: const Icon(Icons.check_rounded),
                label: const Text('حفظ التعديلات'),
              ),
            ],
          ),
        ),
      ),
    ),
  ).whenComplete(() {
    title.dispose();
    price.dispose();
    desc.dispose();
  });
}

/// (المدة بالساعات، أقل زيادة، سعر البداية، سعر الشراء الفوري)
Future<(int, int, int?, int?)?> _auctionSheet(BuildContext context, ListingItem item) {
  final start = TextEditingController(text: item.priceSar.toStringAsFixed(0));
  final inc = TextEditingController(text: '50');
  final buyNow = TextEditingController();
  final durations = auctionDurations(const {6: '6 ساعات', 12: '12 ساعة', 24: 'يوم', 72: '3 أيام', 168: 'أسبوع', 336: 'أسبوعان'});
  var hours = durations.containsKey(24) ? 24 : durations.keys.last;
  return showModalBottomSheet<(int, int, int?, int?)>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('رفع الإعلان في المزاد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
              const SizedBox(height: 4),
              Text('يزايد المشترون حتى نهاية المدة، وأعلى مزايدة تفوز.', style: TextStyle(color: ctx.palette.muted, fontSize: 12.5)),
              const SizedBox(height: 12),
              const Text('مدة المزاد', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final e in durations.entries)
                  ChoiceChip(label: Text(e.value), selected: hours == e.key, onSelected: (_) => set(() => hours = e.key)),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: TextField(controller: start, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر البداية')),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(controller: inc, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'أقل زيادة')),
                ),
              ]),
              const SizedBox(height: 10),
              TextField(
                controller: buyNow,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'سعر الشراء الفوري (اختياري)', helperText: 'من يزايد بهذا السعر يفوز فوراً'),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () {
                  final s = int.tryParse(normalizeDigits(start.text).trim());
                  final i = int.tryParse(normalizeDigits(inc.text).trim());
                  final b = int.tryParse(normalizeDigits(buyNow.text).trim());
                  if (s == null || s <= 0 || i == null || i <= 0) {
                    showAppSnack(ctx, 'اكتب سعر البداية وأقل زيادة بأرقام صحيحة', error: true);
                    return;
                  }
                  if (b != null && b <= s) {
                    showAppSnack(ctx, 'سعر الشراء الفوري يجب أن يكون أعلى من سعر البداية', error: true);
                    return;
                  }
                  Navigator.pop(ctx, (hours, i, s, b));
                },
                icon: const Icon(Icons.gavel_rounded),
                label: const Text('ابدأ المزاد'),
              ),
            ],
          ),
        ),
      ),
    ),
  ).whenComplete(() {
    start.dispose();
    inc.dispose();
    buyNow.dispose();
  });
}
