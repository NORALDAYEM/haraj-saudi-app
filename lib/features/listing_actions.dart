import 'dart:math' as math;

import '../core/ui_text.dart';

import '../main.dart';
import 'auction_live.dart';
import 'custom_content.dart';
import 'feature_days.dart';
import 'promote.dart';
import 'report_sheet.dart' show showReportSheet;
import 'share_qr.dart' show shareListing;
import 'shared/uia_widgets.dart';
import 'support_link.dart';
import 'shared/uic_widgets.dart';

/// زر النقاط الثلاث على الإعلان (قائمة منسدلة صغيرة): لصاحبه (تعديل، إخفاء، تمييز، مزاد، حذف)،
/// وللمشرف حسب صلاحياته، ولغيرهما (مشاركة، إبلاغ).
class ListingActionsButton extends StatelessWidget {
  final HarajState st;
  final ListingItem item;
  final Color? color;
  final bool onImage;
  final VoidCallback? onChanged;

  /// داخل صفحة التفاصيل: المشاركة لها زر ظاهر فلا تتكرر في القائمة.
  final bool inDetails;
  const ListingActionsButton(
      {super.key, required this.st, required this.item, this.color, this.onImage = false, this.onChanged, this.inDetails = false});

  @override
  Widget build(BuildContext context) {
    final btn = PopupMenuButton<String>(
      tooltip: 'خيارات الإعلان',
      padding: EdgeInsets.zero,
      iconSize: 24,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
  final canEdit = st.hasModPermission('listings.edit') || st.hasModPermission('listings.price');
  final canCancelAuction = st.hasModPermission('auctions.cancel');
  final canDelete = st.hasModPermission('listings.delete');
  final shown = st.control.visibleIds('listing.ownerActions');
  // الرفع والتمييز يختفيان إن أخفتهما الإدارة، والحذف متاح دائماً.
  bool coinAction(String id, String flag) => item.status == 'active' && st.shows(flag) && shown.contains(id);
  final paused = item.status == 'paused';
  final auction = item.auction;
  // مزاد مفتوح بلا مزايدات (يمكن إلغاؤه).
  final cancellable = item.isAuction && auction != null && auction.open && auction.bidCount == 0;
  final p = context.palette;
  PopupMenuItem<String> row(IconData icon, String title, String value, {Color? color}) => PopupMenuItem<String>(
        value: value,
        child: IconLine(icon, title, color: color ?? p.primary, style: context.txStrong.copyWith(color: color == p.danger ? color : null)),
      );
  final items = <PopupMenuEntry<String>>[
    if (owner) ...[
      if (st.may('editListing')) row(Icons.edit_rounded, 'تعديل الإعلان', 'edit'),
      // بترتيب الإدارة (listing.ownerActions): التمييز والرفع والغلاف وتم البيع.
      for (final id in shown)
        if (id == 'feature' && st.may('feature') && st.publishRules(item.categoryId).feature && coinAction('feature', 'listing.featureAction'))
          row(Icons.workspace_premium_rounded, featureByDays ? (item.isFeatured ? 'تمديد التمييز' : 'تمييز الإعلان') : '${item.isFeatured ? 'تمديد التمييز' : 'تمييز الإعلان'} (${st.featuredAdCostCoins} عملة)', 'feature', color: p.gold)
        else if (id == 'bump' && st.may('bump') && coinAction('bump', 'listing.bumpAction'))
          row(Icons.keyboard_double_arrow_up_rounded, 'رفع لأعلى القائمة (${st.bumpCostCoins} عملة)', 'bump', color: p.gold)
        else if (id == 'cover' && st.may('editListing') && st.liveMode && item.gallery.length > 1)
          row(Icons.photo_rounded, 'تغيير صورة الغلاف', 'cover')
        else if (id == 'sold' && !item.isAuction && item.status == 'active')
          row(Icons.sell_rounded, 'تم البيع', 'sold', color: p.success),
      if (!item.isAuction && !item.isRental && st.enableAuctions && st.publishRules(item.categoryId).auction && st.may('toAuction')) row(Icons.gavel_rounded, 'رفع في المزاد', 'auction'),
      if (cancellable) row(Icons.gavel_outlined, 'إلغاء المزاد', 'cancelAuction'),
      row(paused ? Icons.visibility_rounded : Icons.visibility_off_rounded, paused ? 'إظهار الإعلان' : 'إخفاء الإعلان', 'pause'),
      if (st.may('deleteListing')) row(Icons.delete_rounded, 'حذف الإعلان', 'delete', color: p.danger),
      const PopupMenuDivider(),
    ] else if (canHide || canFeature || canEdit || canDelete || canCancelAuction) ...[
      if (canEdit) row(Icons.edit_note_rounded, 'تعديل (إشراف)', 'modEdit'),
      if (canFeature) row(Icons.workspace_premium_rounded, item.isFeatured ? 'إلغاء التمييز' : 'تمييز (إشراف)', item.isFeatured ? 'modUnfeature' : 'modFeature', color: p.gold),
      if (canCancelAuction && cancellable) row(Icons.gavel_outlined, 'إلغاء المزاد', 'modCancelAuction'),
      if (canHide) row(Icons.visibility_off_rounded, 'إخفاء (إشراف)', 'modHide', color: p.danger),
      if (canDelete) row(Icons.delete_forever_rounded, 'حذف (إشراف)', 'modDelete', color: p.danger),
      const PopupMenuDivider(),
    ],
    if (st.shows('listing.share') && !inDetails) row(Icons.ios_share_rounded, 'مشاركة', 'share'),
    if (supportLinks(st)) row(Icons.support_agent_rounded, 'الدعم الفني لهذا الإعلان', 'support'),
    if (!owner) row(Icons.flag_outlined, 'إبلاغ', 'report', color: p.danger),
  ];
  // لا خط فاصل في آخر القائمة حين لا يأتي بعده خيار.
  if (items.isNotEmpty && items.last is PopupMenuDivider) items.removeLast();
  return items;
}

/// إعلانات عليها طلب جارٍ للسيرفر: يمنع تنفيذ العملية مرتين من القائمة أو من صفحة التفاصيل.
final _running = <String>{};

Future<void> runListingAction(BuildContext context, HarajState st, ListingItem item, String action, {VoidCallback? onChanged}) async {
  final paused = item.status == 'paused';
  Future<void> run(Future<void> Function() fn, String ok) async {
    if (!_running.add(item.id)) return;
    try {
      await fn();
      if (context.mounted) showAppSnack(context, ok);
      onChanged?.call();
    } catch (e) {
      if (context.mounted) showCoinError(context, st, e);
    } finally {
      _running.remove(item.id);
    }
  }

  switch (action) {
    case 'support':
      await openSupportFor(context, st, 'listing', item.id, item.title);
    case 'edit':
      await _editSheet(context, item, (changes) => st.editMyListing(item, changes), onChanged);
    case 'feature':
      final body = await confirmFeature(context, st,
          extend: item.isFeatured, base: st.featuredAdCostCoins, span: st.featuredDurationDays, benefit: uiText('يظهر إعلانك في أول القائمة بإطار ذهبي مميز، فيصل لمشترين أكثر.')!);
      if (body != null) await run(() => st.featureMyListing(item, body), 'تم تمييز الإعلان ⭐');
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
    case 'cover':
      final url = await _pickCover(context, item);
      if (url != null && url != item.gallery.first) await run(() => st.setListingCover(item, url), 'تم تغيير صورة الغلاف');
    case 'sold':
      if (await _confirm(context, 'تم بيع السلعة؟', 'يظهر الإعلان مباعاً ولا يستقبل طلبات جديدة.')) {
        await run(() => st.markSold(item), 'تم تعليم الإعلان كمباع');
      }
    case 'auction':
      await _auctionSheet(context, st, item, onChanged);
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
      final days = await showUiaSheet<int>(context,
          builder: (_) => FeatureDaysSheet(st: st, title: 'تمييز (إشراف)', benefit: 'بلا خصم من رصيد صاحب الإعلان.', initial: 7));
      if (days != null) await run(() => st.moderateListing(item, {'featuredDays': days}), 'تم تمييز الإعلان');
    case 'modUnfeature':
      await run(() => st.moderateListing(item, {'featuredDays': 0}), 'أُلغي التمييز');
    case 'modEdit':
      await _editSheet(context, item, (changes) => st.moderateListing(item, changes), onChanged);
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
      await showReportSheet(context, st, type: 'listing', id: item.id);
  }
}

/// صورة الغلاف الجديدة من صور الإعلان، أو null.
Future<String?> _pickCover(BuildContext context, ListingItem item) => showUiaSheet<String>(
      context,
      builder: (ctx) => SheetBody(
        title: 'اختر صورة الغلاف',
        children: [
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 3,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            children: [
              for (final (i, url) in item.gallery.indexed)
                InkWell(
                  onTap: () => Navigator.pop(ctx, url),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(fit: StackFit.expand, children: [
                      NetworkPhoto(url: url, width: double.infinity),
                      if (i == 0) PositionedDirectional(bottom: 4, start: 4, child: TagChip('الحالي', solid: true, color: ctx.palette.gold)),
                    ]),
                  ),
                ),
            ],
          ),
        ],
      ),
    );

Future<bool> _confirm(BuildContext context, String title, String body, {bool danger = false}) =>
    confirmAction(context, title: title, body: body, ok: 'تأكيد', cancel: 'تراجع', danger: danger);

/// تعديل الإعلان: لا تُغلق النافذة إلا بعد حفظ السيرفر، فلا يضيع ما كُتب عند الخطأ.
Future<void> _editSheet(
    BuildContext context, ListingItem item, Future<void> Function(Map<String, dynamic>) save, VoidCallback? onChanged) async {
  var changed = false;
  final ok = await showUiaSheet<bool>(
    context,
    builder: (_) => _EditSheet(
      item: item,
      save: (changes) async {
        if (changes.isEmpty) return;
        await save(changes);
        changed = true;
        onChanged?.call();
      },
    ),
  );
  if (ok == true && changed && context.mounted) showAppSnack(context, 'تم حفظ التعديلات');
}

class _EditSheet extends StatefulWidget {
  final ListingItem item;
  final Future<void> Function(Map<String, dynamic>) save;
  const _EditSheet({required this.item, required this.save});

  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  late final _title = TextEditingController(text: widget.item.title);
  late final _price = TextEditingController(text: widget.item.priceSar.toStringAsFixed(0));
  late final _desc = TextEditingController(text: widget.item.description);
  late String _cond = widget.item.condition;
  final _fieldsKey = GlobalKey<ListingFieldsFormState>();
  late final _fields = [for (final f in RemoteControl.current.listingFields) if (f.showsIn(widget.item.categoryId)) f];

  @override
  void dispose() {
    _title.dispose();
    _price.dispose();
    _desc.dispose();
    super.dispose();
  }

  bool get _bidsLocked => widget.item.isAuction && (widget.item.auction?.bidCount ?? 0) > 0;

  Future<String?> _submit() async {
    final item = widget.item;
    final title = _title.text.trim();
    final desc = _desc.text.trim();
    final titleMin = setting('listings.titleMin', 3);
    if (title != item.title && title.length < titleMin) return 'اكتب عنواناً واضحاً للإعلان ($titleMin أحرف على الأقل)';
    final out = <String, dynamic>{};
    if (title != item.title) out['title'] = title;
    if (!_bidsLocked) {
      final price = double.tryParse(normalizeDigits(_price.text).trim());
      if (price == null || price < 0) return 'اكتب السعر بأرقام صحيحة';
      if (price != item.priceSar) out['priceSar'] = price;
    }
    if (desc != item.description) out['description'] = desc;
    if (_cond != item.condition) out['condition'] = _cond;
    final form = _fieldsKey.currentState;
    if (form != null) {
      final problem = form.validate();
      if (problem != null) return problem;
      out['attributes'] = form.values;
    }
    await widget.save(out);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return SheetBody(
      title: 'تعديل الإعلان',
      children: [
        TextField(
            controller: _title,
            minLines: 1,
            maxLines: 2,
            maxLength: math.max(item.title.length, setting('listings.titleMax', 100)),
            decoration: const InputDecoration(labelText: 'العنوان')),
        const SizedBox(height: 8),
        TextField(
          controller: _price,
          enabled: !_bidsLocked,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: item.isAuction ? 'سعر بداية المزاد (ر.س)' : 'السعر (ر.س)',
            helperText: _bidsLocked ? 'لا يمكن تغيير سعر البداية بعد وجود مزايدات' : null,
            helperMaxLines: 2,
          ),
        ),
        const SizedBox(height: 16),
        if (RemoteControl.current.publishRules(item.categoryId).condition) ChoiceWrap(
          label: 'الحالة',
          options: {for (final o in RemoteControl.current.activeOptions('listing.conditions', keep: item.condition)) o.id: o.label},
          value: _cond,
          onChanged: (v) => setState(() => _cond = v),
        ),
        if (_fields.isNotEmpty) ListingFieldsForm(key: _fieldsKey, fields: _fields, initial: item.attributes),
        const SizedBox(height: 16),
        TextField(
            controller: _desc,
            minLines: 3,
            maxLines: 6,
            maxLength: math.max(item.description.length, setting('listings.descMax', 2000)),
            decoration: const InputDecoration(labelText: 'الوصف', alignLabelWithHint: true)),
        const SizedBox(height: 8),
        SheetSubmit(label: 'حفظ التعديلات', icon: Icons.check_rounded, onSubmit: _submit),
      ],
    );
  }
}

Future<void> _auctionSheet(BuildContext context, HarajState st, ListingItem item, VoidCallback? onChanged) async {
  final ok = await showUiaSheet<bool>(context, builder: (_) => _AuctionSheet(st: st, item: item, onStarted: onChanged));
  if (ok == true && context.mounted) showAppSnack(context, 'تم رفع الإعلان في المزاد 🔨');
}

class _AuctionSheet extends StatefulWidget {
  final HarajState st;
  final ListingItem item;
  final VoidCallback? onStarted;
  const _AuctionSheet({required this.st, required this.item, this.onStarted});

  @override
  State<_AuctionSheet> createState() => _AuctionSheetState();
}

class _AuctionSheetState extends State<_AuctionSheet> {
  late final _start = TextEditingController(text: widget.item.priceSar.toStringAsFixed(0));
  final _inc = TextEditingController(text: '50');
  final _buyNow = TextEditingController();
  final _hoursText = TextEditingController();
  bool _hide = setting('auction.hideBiddersDefault', false);
  final _durations =
      auctionDurations();
  late int _hours = _durations.containsKey(24) ? 24 : _durations.keys.last;

  @override
  void dispose() {
    _start.dispose();
    _inc.dispose();
    _buyNow.dispose();
    _hoursText.dispose();
    super.dispose();
  }

  Future<String?> _submit() async {
    int? n(TextEditingController c) => int.tryParse(normalizeDigits(c.text).trim());
    final start = n(_start);
    final inc = n(_inc);
    final buyNow = n(_buyNow);
    if (start == null || start <= 0 || inc == null || inc <= 0) return 'اكتب سعر البداية وأقل زيادة بأرقام صحيحة';
    if (_buyNow.text.trim().isNotEmpty && buyNow == null) return 'اكتب سعر الشراء الفوري بأرقام صحيحة';
    if (buyNow != null && buyNow <= start) return 'سعر الشراء الفوري يجب أن يكون أعلى من سعر البداية';
    final (typed, problem) = AuctionHoursField.read(_hoursText);
    if (problem != null) return problem;
    await widget.st.startListingAuction(widget.item,
        hours: typed ?? _hours, minIncrement: inc, startPrice: start, buyNowPrice: buyNow, hideBidders: sellerControlsBidders ? _hide : null);
    widget.onStarted?.call();
    return null;
  }

  @override
  Widget build(BuildContext context) {
    Widget money(TextEditingController c, String label, [String? help]) => TextField(
          controller: c,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: label, helperText: help, helperMaxLines: 2),
        );
    return SheetBody(
      title: 'رفع الإعلان في المزاد',
      subtitle: 'يزايد المشترون حتى نهاية المدة، وأعلى مزايدة تفوز.',
      children: [
        ChoiceWrap(
          label: 'مدة المزاد',
          options: {for (final e in _durations.entries) '${e.key}': e.value},
          value: '$_hours',
          onChanged: (v) => setState(() => _hours = int.parse(v)),
        ),
        if (setting('auction.freeHours', false)) ...[const SizedBox(height: 12), AuctionHoursField(_hoursText)],
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: money(_start, 'سعر البداية')),
          const SizedBox(width: 12),
          Expanded(child: money(_inc, 'أقل زيادة')),
        ]),
        const SizedBox(height: 12),
        money(_buyNow, 'سعر الشراء الفوري (اختياري)', 'من يزايد بهذا السعر يفوز فوراً'),
        if (sellerControlsBidders) HideBiddersSwitch(value: _hide, onChanged: (v) => setState(() => _hide = v)),
        const SizedBox(height: 16),
        SheetSubmit(label: 'ابدأ المزاد', icon: Icons.gavel_rounded, onSubmit: _submit),
      ],
    );
  }
}
