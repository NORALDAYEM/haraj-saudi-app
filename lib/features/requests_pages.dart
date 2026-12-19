import 'package:flutter/material.dart';

import '../main.dart';
import 'location_gate.dart';
import 'track_page.dart';

/// يطلب تسجيل الدخول من الزائر قبل العمليات التي تحتاج حساباً.
Future<bool> ensureSignedIn(BuildContext context, HarajState st) async {
  // في الوضع الحقيقي يلزم رقم جوال موثّق بجلسة سارية على السيرفر.
  if (!st.isGuest && (!st.liveMode || st.canSyncWithServer)) return true;
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('سجّل الدخول أولاً'),
      content: const Text(
          'هذه العملية تحتاج حساباً موثّقاً برقم الجوال لحماية البائعين والمشترين.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('لاحقاً'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('تسجيل الدخول'),
        ),
      ],
    ),
  );
  if (go == true) {
    if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    st.logout();
  }
  return false;
}

double? _parseMoney(String raw) =>
    double.tryParse(normalizeDigits(raw).replaceAll(',', '').trim());

// ───────────────────────────── طلب الشراء ─────────────────────────────

Future<void> showPurchaseRequestSheet(
  BuildContext context,
  HarajState st,
  ListingItem listing,
) async {
  if (!await ensureSignedIn(context, st)) return;
  if (!context.mounted) return;
  if (st.isOwnListing(listing)) {
    showAppSnack(context, 'لا يمكنك إرسال طلب شراء على إعلانك.', error: true);
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _PurchaseSheet(st: st, listing: listing),
  );
}

class _PurchaseSheet extends StatefulWidget {
  final HarajState st;
  final ListingItem listing;
  const _PurchaseSheet({required this.st, required this.listing});

  @override
  State<_PurchaseSheet> createState() => _PurchaseSheetState();
}

class _PurchaseSheetState extends State<_PurchaseSheet> {
  late final TextEditingController offerCtrl = TextEditingController(
      text: widget.listing.priceSar.round().toString());
  final noteCtrl = TextEditingController();
  late bool _needsShipping = widget.st.enableShipping &&
      (widget.listing.categoryId == 'furniture' ||
          widget.listing.categoryId == 'cars');
  late VehicleType _vehicle =
      ShippingPricing.suggestFor(widget.listing.categoryId);
  bool _busy = false;
  String? _offerError;

  @override
  void dispose() {
    offerCtrl.dispose();
    noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final offer = _parseMoney(offerCtrl.text);
    if (offer == null || offer <= 0) {
      setState(() => _offerError = 'أدخل سعراً صحيحاً بالريال');
      return;
    }
    setState(() {
      _offerError = null;
      _busy = true;
    });
    try {
      final point = await requireLocation(
        context,
        widget.st,
        reason: _needsShipping
            ? 'نحتاج موقعك لإرساله للبائع وتحديد مكان تسليم عربية الشحن.'
            : 'نحتاج موقعك لإرساله للبائع مع طلب الشراء وترتيب الاستلام.',
      );
      if (point == null || !mounted) return;
      String? shippingId;
      if (_needsShipping) {
        final shipping = widget.st.createShippingRequest(
          itemTitle: widget.listing.title,
          vehicle: _vehicle,
          dropoff: point,
          listing: widget.listing,
        );
        shippingId = shipping.id;
      }
      widget.st.createPurchaseRequest(
        listing: widget.listing,
        offerPrice: offer,
        location: point,
        note: noteCtrl.text,
        shippingRequestId: shippingId,
      );
      if (!mounted) return;
      Navigator.pop(context);
      showAppSnack(
        context,
        _needsShipping
            ? 'تم إرسال طلب الشراء وطلب عربية الشحن'
            : 'تم إرسال طلب الشراء للبائع',
      );
    } on AppValidationException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final listing = widget.listing;
    final distanceKm = widget.st.distanceToListing(listing);
    final estimate = ShippingPricing.estimate(
      vehicle: _vehicle,
      distanceKm: distanceKm == null ? null : distanceKm / 1000,
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 12, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: p.border,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text('طلب شراء',
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w800, color: p.ink)),
            const SizedBox(height: 10),
            Row(
              children: [
                NetworkPhoto(
                  url: listing.primaryImage,
                  width: 64,
                  height: 64,
                  borderRadius: BorderRadius.circular(12),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(listing.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontWeight: FontWeight.w700, color: p.ink)),
                      Text('${listing.seller} • ${formatSar(listing.priceSar)}',
                          style: TextStyle(color: p.muted, fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: offerCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'سعرك المعروض (ر.س)',
                errorText: _offerError,
                prefixIcon: const Icon(Icons.payments_outlined),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              maxLines: 2,
              maxLength: 300,
              decoration: const InputDecoration(
                labelText: 'ملاحظة للبائع (اختياري)',
                prefixIcon: Icon(Icons.notes_rounded),
              ),
            ),
            if (widget.st.enableShipping)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _needsShipping,
              onChanged: (v) => setState(() => _needsShipping = v),
              title: const Text('أحتاج عربية شحن لنقل المنتج'),
              subtitle: const Text('من موقع البائع إلى موقعك'),
              secondary: const Icon(Icons.local_shipping_outlined),
            ),
            if (_needsShipping) ...[
              VehiclePicker(
                selected: _vehicle,
                onChanged: (v) => setState(() => _vehicle = v),
              ),
              const SizedBox(height: 6),
              Text(
                'التكلفة التقديرية للشحن: ${formatSar(estimate)}${distanceKm == null ? ' (تُحسب بدقة بعد تحديد موقعك)' : ''}',
                style: TextStyle(color: p.muted, fontSize: 12),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _busy ? null : _submit,
              icon: const Icon(Icons.my_location_rounded),
              label: Text(_busy ? 'جاري الإرسال...' : 'تحديد موقعي وإرسال الطلب'),
            ),
          ],
        ),
      ),
    );
  }
}

/// اختيار نوع عربية الشحن.
class VehiclePicker extends StatelessWidget {
  final VehicleType selected;
  final ValueChanged<VehicleType> onChanged;
  const VehiclePicker(
      {super.key, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      children: VehicleType.values.map((v) {
        final info = v.info;
        final isOn = v == selected;
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Material(
            color: isOn ? p.primary.withValues(alpha: 0.1) : p.card,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onChanged(v),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: isOn ? p.primary : p.border,
                      width: isOn ? 1.6 : 1),
                ),
                child: Row(
                  children: [
                    Icon(
                      v == VehicleType.carCarrier
                          ? Icons.car_repair_rounded
                          : Icons.local_shipping_rounded,
                      color: isOn ? p.primary : p.muted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(info.name,
                              style: TextStyle(
                                  fontWeight: FontWeight.w800, color: p.ink)),
                          Text(info.fits,
                              style:
                                  TextStyle(color: p.muted, fontSize: 12)),
                        ],
                      ),
                    ),
                    Text(
                      'من ${formatSar(info.baseFare)}',
                      style: TextStyle(
                          color: p.primary,
                          fontWeight: FontWeight.w700,
                          fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

// ─────────────────────────── طلب عربية شحن ───────────────────────────

class ShippingRequestPage extends StatefulWidget {
  final HarajState st;
  final ListingItem? listing;
  const ShippingRequestPage(this.st, {super.key, this.listing});

  @override
  State<ShippingRequestPage> createState() => _ShippingRequestPageState();
}

class _ShippingRequestPageState extends State<ShippingRequestPage> {
  late final TextEditingController itemCtrl =
      TextEditingController(text: widget.listing?.title ?? '');
  final pickupCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  late VehicleType _vehicle = widget.listing == null
      ? VehicleType.dyna
      : ShippingPricing.suggestFor(widget.listing!.categoryId);
  ShippingSchedule _schedule = ShippingSchedule.now;
  int _helpers = 0;
  bool _busy = false;

  @override
  void dispose() {
    itemCtrl.dispose();
    pickupCtrl.dispose();
    noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!await ensureSignedIn(context, widget.st)) return;
    if (!mounted) return;
    if (itemCtrl.text.trim().isEmpty) {
      showAppSnack(context, 'اكتب وصفاً لما سيتم نقله', error: true);
      return;
    }
    final listing = widget.listing;
    if (listing?.location == null && pickupCtrl.text.trim().isEmpty) {
      showAppSnack(context, 'اكتب موقع الاستلام (الحي والمدينة)', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final dropoff = await requireLocation(
        context,
        widget.st,
        reason: 'موقعك هو مكان تسليم الحمولة، ونحتاجه لحساب المسافة وإرسال السائق.',
      );
      if (dropoff == null || !mounted) return;
      final req = widget.st.createShippingRequest(
        itemTitle: itemCtrl.text,
        vehicle: _vehicle,
        dropoff: dropoff,
        listing: listing,
        pickupLabel: pickupCtrl.text,
        schedule: _schedule,
        helpers: _helpers,
        note: noteCtrl.text,
      );
      if (!mounted) return;
      showAppSnack(context,
          'تم إرسال طلب الشحن • التكلفة التقديرية ${formatSar(req.estimatedCost)}');
      Navigator.pop(context);
    } on AppValidationException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final listing = widget.listing;
    final from = listing?.location;
    final to = widget.st.userLocation;
    final km = (from != null && to != null) ? from.distanceTo(to) / 1000 : null;
    final estimate = ShippingPricing.estimate(
        vehicle: _vehicle, distanceKm: km, helpers: _helpers);
    return Scaffold(
      appBar: AppBar(title: const Text('طلب عربية شحن')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: itemCtrl,
            decoration: const InputDecoration(
              labelText: 'ماذا تريد أن تنقل؟',
              hintText: 'مثال: طقم كنب 7 مقاعد + طاولة',
              prefixIcon: Icon(Icons.inventory_2_outlined),
            ),
          ),
          const SizedBox(height: 12),
          if (from != null)
            LocationSummaryCard(point: from, title: 'الاستلام من (موقع البائع)')
          else
            TextField(
              controller: pickupCtrl,
              decoration: InputDecoration(
                labelText: 'موقع الاستلام',
                hintText: listing?.locationLabel ?? 'الحي والمدينة',
                prefixIcon: const Icon(Icons.trip_origin_rounded),
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.flag_rounded, color: p.primary, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'التسليم إلى موقعك: يُحدد عند الإرسال${to == null ? '' : ' (آخر موقع: ${to.label})'}',
                  style: TextStyle(color: p.muted, fontSize: 12.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('نوع العربية',
              style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
          const SizedBox(height: 8),
          VehiclePicker(
            selected: _vehicle,
            onChanged: (v) => setState(() => _vehicle = v),
          ),
          const SizedBox(height: 12),
          Text('الموعد',
              style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: ShippingSchedule.values
                .map((s) => ChoiceChip(
                      label: Text(s.label),
                      selected: _schedule == s,
                      onSelected: (_) => setState(() => _schedule = s),
                    ))
                .toList(),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.groups_2_outlined),
              title: const Text('عمال تحميل وتنزيل'),
              subtitle: Text(
                  '${formatSar(ShippingPricing.helperFee)} للعامل الواحد'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed:
                        _helpers > 0 ? () => setState(() => _helpers--) : null,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text('$_helpers',
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 16)),
                  IconButton(
                    onPressed:
                        _helpers < 4 ? () => setState(() => _helpers++) : null,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: noteCtrl,
            maxLines: 2,
            maxLength: 300,
            decoration: const InputDecoration(
              labelText: 'ملاحظات للسائق (اختياري)',
              hintText: 'الدور، وجود مصعد، أوقات مناسبة...',
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.goldLight,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(Icons.receipt_long_rounded, color: p.gold),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('التكلفة التقديرية',
                          style: TextStyle(color: p.muted, fontSize: 12)),
                      Text(formatSar(estimate),
                          style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: p.ink)),
                      Text(
                        km == null
                            ? 'تُحدَّث بعد تحديد موقعك وموقع الاستلام'
                            : 'المسافة التقريبية ${formatDistance(km * 1000)}',
                        style: TextStyle(color: p.muted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : _submit,
            icon: const Icon(Icons.local_shipping_rounded),
            label: Text(_busy ? 'جاري الإرسال...' : 'تحديد موقعي وإرسال الطلب'),
          ),
          const SizedBox(height: 6),
          Text(
            'السعر تقديري ويؤكده السائق قبل التحرك.',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────── القوائم ───────────────────────────────

class _StatusChip extends StatelessWidget {
  final String label;
  final bool active;
  const _StatusChip(this.label, {required this.active});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = active ? p.gold : p.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(label,
          style: TextStyle(
              color: color, fontSize: 11.5, fontWeight: FontWeight.w700)),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  const _EmptyState(this.icon, this.text);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: p.muted),
            const SizedBox(height: 10),
            Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(color: p.muted, fontSize: 15)),
          ],
        ),
      ),
    );
  }
}

Future<bool> _confirmCancel(BuildContext context, String what) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('إلغاء $what'),
      content: Text('هل تريد إلغاء $what؟ لا يمكن التراجع عن الإلغاء.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('رجوع'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: ctx.palette.danger),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('إلغاء الطلب'),
        ),
      ],
    ),
  );
  return ok == true;
}

class PurchaseRequestsPage extends StatelessWidget {
  final HarajState st;
  const PurchaseRequestsPage(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final items = st.purchaseRequests;
    return Scaffold(
      appBar: AppBar(title: const Text('طلبات الشراء')),
      body: items.isEmpty
          ? const _EmptyState(Icons.shopping_bag_outlined,
              'لا توجد طلبات شراء بعد.\nافتح أي إعلان واضغط «طلب شراء».')
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final r = items[i];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            NetworkPhoto(
                              url: r.imageUrl,
                              width: 56,
                              height: 56,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(r.listingTitle,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: p.ink)),
                                  Text(
                                      'البائع: ${r.sellerName} • ${formatAgo(r.createdAt)}',
                                      style: TextStyle(
                                          color: p.muted, fontSize: 12)),
                                ],
                              ),
                            ),
                            _StatusChip(r.status.label, active: r.isOpen),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'عرضك: ${formatSar(r.offerPrice)}  •  سعر الإعلان: ${formatSar(r.listedPrice)}',
                          style: TextStyle(
                              color: p.primary, fontWeight: FontWeight.w700),
                        ),
                        if (r.note.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text('ملاحظة: ${r.note}',
                                style: TextStyle(color: p.muted)),
                          ),
                        const SizedBox(height: 8),
                        if (r.adminNote.isNotEmpty)
                          _AdminNote(r.adminNote),
                        LocationSummaryCard(
                            point: r.location, title: 'موقعك المرسل للبائع'),
                        if (r.shippingRequestId != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Row(
                              children: [
                                Icon(Icons.local_shipping_outlined,
                                    size: 16, color: p.muted),
                                const SizedBox(width: 4),
                                Text('مرتبط بطلب عربية شحن',
                                    style: TextStyle(
                                        color: p.muted, fontSize: 12)),
                              ],
                            ),
                          ),
                        if (r.isOpen)
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: TextButton(
                              onPressed: () async {
                                if (await _confirmCancel(
                                    context, 'طلب الشراء')) {
                                  st.cancelPurchaseRequest(r.id);
                                }
                              },
                              child: Text('إلغاء الطلب',
                                  style: TextStyle(color: p.danger)),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class ShippingRequestsPage extends StatelessWidget {
  final HarajState st;
  const ShippingRequestsPage(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final items = st.shippingRequests;
    return Scaffold(
      appBar: AppBar(title: const Text('طلبات عربية الشحن')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
            context, stateRoute(st, () => ShippingRequestPage(st))),
        icon: const Icon(Icons.add_rounded),
        label: const Text('طلب جديد'),
      ),
      body: items.isEmpty
          ? const _EmptyState(Icons.local_shipping_outlined,
              'لا توجد طلبات شحن بعد.\nاطلب ونيت أو دينا أو لوري أو سطحة لنقل مشترياتك.')
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final r = items[i];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              backgroundColor:
                                  p.primary.withValues(alpha: 0.12),
                              child: Icon(Icons.local_shipping_rounded,
                                  color: p.primary),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${r.vehicle.info.name} • ${r.itemTitle}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: p.ink)),
                                  Text(
                                      '${r.schedule.label} • ${formatAgo(r.createdAt)}',
                                      style: TextStyle(
                                          color: p.muted, fontSize: 12)),
                                ],
                              ),
                            ),
                            _StatusChip(r.status.label, active: r.isOpen),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _RouteRow(
                            icon: Icons.trip_origin_rounded,
                            label: 'الاستلام',
                            value: r.pickupLabel),
                        _RouteRow(
                            icon: Icons.flag_rounded,
                            label: 'التسليم',
                            value: r.dropoff.label),
                        if (r.distanceKm != null)
                          _RouteRow(
                              icon: Icons.straighten_rounded,
                              label: 'المسافة',
                              value: formatDistance(r.distanceKm! * 1000)),
                        if (r.helpers > 0)
                          _RouteRow(
                              icon: Icons.groups_2_outlined,
                              label: 'العمال',
                              value: '${r.helpers}'),
                        if (r.driverName.isNotEmpty)
                          _RouteRow(
                              icon: Icons.badge_outlined,
                              label: 'السائق',
                              value: r.driverPhone.isEmpty
                                  ? r.driverName
                                  : '${r.driverName} • ${r.driverPhone}'),
                        if (r.adminNote.isNotEmpty) _AdminNote(r.adminNote),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text(
                                r.finalCost != null
                                    ? 'التكلفة المعتمدة: ${formatSar(r.cost)}'
                                    : 'التكلفة التقديرية: ${formatSar(r.estimatedCost)}',
                                style: TextStyle(
                                    color: p.primary,
                                    fontWeight: FontWeight.w800)),
                            const Spacer(),
                            if (st.liveMode && r.status != ShippingStatus.cancelled)
                              FilledButton.tonalIcon(
                                onPressed: () => Navigator.push(
                                  context,
                                  stateRoute(st, () => TrackShipmentPage(st, requestId: r.id, title: r.itemTitle.isEmpty ? 'تتبع الشحنة' : r.itemTitle)),
                                ),
                                icon: Icon(r.status == ShippingStatus.pending ? Icons.local_offer_rounded : Icons.near_me_rounded, size: 18),
                                label: Text(r.status == ShippingStatus.pending ? 'العروض' : 'تتبع مباشر'),
                              ),
                            IconButton(
                              tooltip: 'موقع التسليم على الخريطة',
                              icon: Icon(Icons.map_outlined, color: p.primary),
                              onPressed: () => openInMaps(context, r.dropoff),
                            ),
                            if (r.isOpen)
                              TextButton(
                                onPressed: () async {
                                  if (await _confirmCancel(
                                      context, 'طلب الشحن')) {
                                    st.cancelShippingRequest(r.id);
                                  }
                                },
                                child: Text('إلغاء',
                                    style: TextStyle(color: p.danger)),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _AdminNote extends StatelessWidget {
  final String text;
  const _AdminNote(this.text);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: p.gold.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.gold.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.support_agent_rounded, size: 18, color: p.gold),
          const SizedBox(width: 6),
          Expanded(child: Text('من الإدارة: $text', style: TextStyle(color: p.ink))),
        ],
      ),
    );
  }
}

class _RouteRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _RouteRow(
      {required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 16, color: p.primary),
          const SizedBox(width: 6),
          Text('$label: ', style: TextStyle(color: p.muted, fontSize: 13)),
          Expanded(
            child: Text(value,
                style: TextStyle(
                    color: p.ink, fontSize: 13, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

class MyListingsPage extends StatelessWidget {
  final HarajState st;
  const MyListingsPage(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    final items = st.myListings;
    return Scaffold(
      appBar: AppBar(title: const Text('إعلاناتي')),
      body: items.isEmpty
          ? const _EmptyState(Icons.storefront_outlined,
              'لم تنشر أي إعلان بعد.\nاضغط «أضف إعلان» من الشريط السفلي.')
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (context, i) => ListingCard(
                item: items[i],
                onTap: () => Navigator.push(
                  context,
                  stateRoute(st, () => ListingDetailPage(st, items[i])),
                ),
              ),
            ),
    );
  }
}
