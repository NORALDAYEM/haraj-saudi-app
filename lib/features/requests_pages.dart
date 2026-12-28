import '../core/orders.dart';
import '../core/remote_control.dart' show RemotePoller;
import '../core/ui_text.dart';

import '../main.dart';
import 'cart.dart';
import 'business/finance_page.dart' show openInvoice;
import 'business/order_parts.dart';
import 'rides/parcel_widgets.dart' show IncomingHandoverCard, ReceiptView, kServiceVehicles;
import 'rides/ride_request_page.dart';
import 'location_gate.dart';
import 'shared/uia_widgets.dart';
import 'support_link.dart';
import 'track_page.dart';

/// يطلب تسجيل الدخول من الزائر قبل العمليات التي تحتاج حساباً.
Future<bool> ensureSignedIn(BuildContext context, HarajState st) async {
  // في الوضع الحقيقي يلزم رقم جوال موثّق بجلسة سارية على السيرفر.
  if (!st.isGuest && (!st.liveMode || st.canSyncWithServer)) return true;
  final register = await showDialog<bool>(context: context, builder: (_) => _SignInDialog(st: st));
  if (register != null) {
    if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    st.openLogin(register: register);
  }
  return false;
}

/// نافذة الزائر: تسجيل الدخول أو حساب جديد. تعيد true للتسجيل وfalse للدخول وnull للإغلاق.
class _SignInDialog extends StatelessWidget {
  final HarajState st;
  const _SignInDialog({required this.st});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // بلا كلمة مرور يدخل الجميع برمز الجوال نفسه، فلا معنى لزرين.
    final two = st.passwordLogin;
    return AlertDialog(
      scrollable: true,
      icon: Icon(Icons.lock_person_rounded, size: 48, color: p.primary),
      title: Text(st.tx('guest.title', 'سجّل الدخول أولاً'), textAlign: TextAlign.center),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(st.tx('guest.body', 'هذه الخطوة تحتاج حساباً. سجّل الدخول، أو أنشئ حساباً جديداً برقم جوالك.'),
              textAlign: TextAlign.center, style: context.txBody),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, false),
            icon: const Icon(Icons.login_rounded),
            label: Text(two ? 'تسجيل الدخول' : 'الدخول أو إنشاء حساب'),
          ),
          if (two) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('إنشاء حساب جديد'),
            ),
          ],
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('لاحقاً')),
        ],
      ),
    );
  }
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
  await showUiaSheet<void>(context, builder: (_) => _PurchaseSheet(st: st, listing: listing));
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
      text: widget.listing.displayPrice.round().toString());
  final noteCtrl = TextEditingController();
  late bool _needsShipping = widget.st.enableShipping &&
      (widget.listing.categoryId == 'furniture' ||
          widget.listing.categoryId == 'cars');
  late VehicleType _vehicle =
      _small ? VehicleType.motorcycle : ShippingPricing.suggestFor(widget.listing.categoryId);

  /// غير الأثاث والسيارات غرض صغير يوصله مندوب بالدباب أو السيارة.
  bool get _small => !const {'cars', 'furniture'}.contains(widget.listing.categoryId);
  List<String> get _vehicles => _small ? kServiceVehicles['delivery']! : widget.listing.categoryId == 'cars' ? const ['carCarrier', 'lorry'] : const ['pickup', 'dyna', 'lorry'];
  bool _busy = false;
  // آخر سعر نقل من السيرفر للسيارة المختارة.
  List<Map<String, dynamic>> _quotes = const [];
  String? _offerError;

  @override
  void dispose() {
    offerCtrl.dispose();
    noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final st = widget.st;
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
            ? 'نحتاج موقعك لإرساله للبائع وتحديد مكان تسليم السيارة.'
            : 'نحتاج موقعك لإرساله للبائع مع طلب الشراء وترتيب الاستلام.',
      );
      if (point == null || !mounted) return;
      // طلب السيارة يُرسل بعد قبول السيرفر لطلب الشراء، حتى لا يبقى طلب نقل بلا شراء.
      final shipping = !_needsShipping
          ? null
          : st.createShippingRequest(
              itemTitle: widget.listing.title,
              vehicle: _vehicle,
              dropoff: point,
              listing: widget.listing,
              service: _small ? 'delivery' : 'transport',
              push: false,
            );
      PurchaseRequest? purchase;
      try {
        purchase = st.createPurchaseRequest(
          listing: widget.listing,
          offerPrice: offer,
          location: point,
          note: noteCtrl.text,
          shippingRequestId: shipping?.id,
        );
        // الإرسال بالرقم نفسه آمن التكرار في السيرفر، وننتظره هنا لنعرف النتيجة.
        if (st.canSyncWithServer) {
          final d = await st.api.post('/api/requests/purchase', purchase.toJson());
          final raw = d['request'];
          if (raw is Map<String, dynamic>) st.applyRequestUpdate('purchase', raw);
        }
      } catch (_) {
        // لم يُقبل الشراء: لا نترك طلباً محلياً ناقصاً ليعيد المستخدم المحاولة.
        st.purchaseRequests.removeWhere((r) => r.id == purchase?.id && !r.synced);
        st.shippingRequests.removeWhere((r) => r.id == shipping?.id);
        rethrow;
      }
      Object? shippingError;
      if (shipping != null) {
        try {
          await st.confirmShippingRequest(shipping);
        } catch (e) {
          st.shippingRequests.removeWhere((r) => r.id == shipping.id && !r.synced);
          shippingError = e;
        }
      }
      if (!mounted) return;
      if (shippingError != null) {
        showAppSnack(context, 'أُرسل طلب الشراء، وتعذر طلب السيارة: ${friendlyError(shippingError)}', error: true);
      } else {
        showAppSnack(context, _needsShipping ? 'تم إرسال طلب الشراء وطلب السيارة' : 'تم إرسال طلب الشراء للبائع');
      }
      Navigator.pop(context);
    } on AppValidationException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final listing = widget.listing;
    final quote = _quotes.where((q) => q['vehicle'] == _vehicle.name).firstOrNull;
    return SheetBody(
      title: 'طلب شراء',
      children: [
        Row(
          children: [
            NetworkPhoto(url: listing.primaryImage, width: 64, height: 64, borderRadius: BorderRadius.circular(12)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RawText(listing.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txStrong),
                  RawText('${listing.seller} • ${formatSar(listing.priceSar)}', style: context.txSub),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: offerCtrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'سعرك المعروض (ر.س)',
            errorText: _offerError,
            prefixIcon: const Icon(Icons.payments_outlined),
          ),
        ),
        const SizedBox(height: 12),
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
            title: Text(_small ? 'توصيل بالمندوب' : 'أحتاج سيارة لنقل المنتج'),
            subtitle: const Text('من موقع البائع إلى موقعك، ويستلمه أقرب من يناسبه'),
            secondary: const Icon(Icons.local_shipping_outlined),
          ),
        if (_needsShipping) ...[
          // عروض السيارات والنقل مباشرة بأسعار السيرفر (من موقع البائع إلى موقعك).
          TransportOffers(
            st: widget.st,
            pickup: listing.location,
            dropoff: widget.st.userLocation,
            vehicles: _vehicles,
            selected: _vehicle.name,
            onQuotes: (q) => setState(() => _quotes = q),
            onSelect: (v) => setState(() => _vehicle = VehicleType.values.firstWhere((x) => x.name == v, orElse: () => _vehicle)),
          ),
          if (quote != null)
            Text('التكلفة التقديرية للنقل: ${formatSar((quote['price'] as num).toDouble())}', style: context.txSub),
        ],
        const SizedBox(height: 16),
        BusyButton(
          onPressed: _submit,
          busy: _busy,
          icon: Icons.my_location_rounded,
          label: _busy ? 'جاري الإرسال...' : 'تحديد موقعي وإرسال الطلب',
        ),
      ],
    );
  }
}

/// طلب سيارة (يحل محل نموذج «عربية الشحن» القديم): الاستلام والتسليم على الخريطة،
/// والسعر يحسبه السيرفر بالكيلو، والطلب يصل لأقرب سائق، والدفع كاش.
class ShippingRequestPage extends StatelessWidget {
  final HarajState st;
  final ListingItem? listing;
  const ShippingRequestPage(this.st, {super.key, this.listing});

  @override
  Widget build(BuildContext context) => RideRequestPage(st, listing: listing);
}

// ─────────────────────────────── القوائم ───────────────────────────────

/// يلغي الطلب في السيرفر أولاً ثم يحدّث القائمة. الطلب الذي لم يصل السيرفر بعد يُلغى محلياً.
Future<void> _cancelRequest(BuildContext context, HarajState st,
    {required String kind, required String id, required bool synced, required String what}) async {
  if (!await confirmAction(context,
      title: 'إلغاء $what', body: 'هل تريد إلغاء $what؟ لا يمكن التراجع عن الإلغاء.', ok: 'إلغاء الطلب', danger: true)) {
    return;
  }
  if (!synced || !st.canSyncWithServer) {
    kind == 'purchase' ? st.cancelPurchaseRequest(id) : st.cancelShippingRequest(id);
    return;
  }
  try {
    final d = await st.api.post('/api/requests/$kind/${Uri.encodeComponent(id)}/cancel', {});
    final raw = d['request'];
    if (raw is Map<String, dynamic>) st.applyRequestUpdate(kind, raw);
    if (context.mounted) showAppSnack(context, 'أُلغي الطلب');
  } catch (e) {
    if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
  }
}

/// زر إلغاء ينتظر رد السيرفر ويمنع الضغط المزدوج.
class _CancelButton extends StatefulWidget {
  final Future<void> Function() onCancel;
  const _CancelButton(this.onCancel);

  @override
  State<_CancelButton> createState() => _CancelButtonState();
}

class _CancelButtonState extends State<_CancelButton> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) => TextButton(
        style: TextButton.styleFrom(foregroundColor: context.palette.danger),
        onPressed: _busy
            ? null
            : () async {
                setState(() => _busy = true);
                await widget.onCancel();
                if (mounted) setState(() => _busy = false);
              },
        child: Text(_busy ? 'جاري الإلغاء...' : 'إلغاء الطلب'),
      );
}

/// قائمة طلبات: سحب للتحديث، وحالة فارغة، وبطاقات متباعدة.
class _RequestList extends StatelessWidget {
  final HarajState st;
  final int count;
  final IconData emptyIcon;
  final String emptyText;
  final double bottom;
  final IndexedWidgetBuilder itemBuilder;
  final Future<void> Function()? onRefresh;
  const _RequestList(
      {required this.st,
      this.onRefresh,
      required this.count,
      required this.emptyIcon,
      required this.emptyText,
      this.bottom = 16,
      required this.itemBuilder});

  @override
  Widget build(BuildContext context) => AppRefresh(
        onRefresh: () async {
          try {
            await (onRefresh ?? st.syncUserData)();
          } catch (e) {
            if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
          }
        },
        child: count == 0
            ? StateView.empty(emptyIcon, emptyText, scrollable: true)
            : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(16, 16, 16, bottom),
                itemCount: count,
                separatorBuilder: (_, __) => SizedBox(height: fine('ordGap')),
                itemBuilder: itemBuilder,
              ),
      );
}

/// رأس بطاقة الطلب: صورة أو أيقونة، وعنوان، وسطر ثانوي، والحالة تحتهما.
class _RequestHeader extends StatelessWidget {
  final Widget leading;
  final String title;
  final String subtitle;
  final String status;
  final bool open;
  const _RequestHeader({required this.leading, required this.title, required this.subtitle, required this.status, required this.open});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        leading,
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RawText(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txStrong.fine('ordTitle')),
              const SizedBox(height: 4),
              Text(subtitle, style: context.txSub),
              const SizedBox(height: 8),
              TagChip(status, color: open ? context.tint('ordOpen') ?? p.gold : context.tint('ordDone') ?? p.muted),
            ],
          ),
        ),
      ],
    );
  }
}

class PurchaseRequestsPage extends StatefulWidget {
  final HarajState st;

  /// ما يُعرض: all | purchase | cart | shipping | incoming. و[orderId] يفتح تصفية ذلك الطلب.
  final String tab, orderId;
  const PurchaseRequestsPage(this.st, {super.key, this.tab = 'purchase', this.orderId = ''});

  @override
  State<PurchaseRequestsPage> createState() => _PurchaseRequestsPageState();
}

/// «طلباتي»: صفحة واحدة لكل ما طلبه المستخدم أو وصله، بتصفية واحدة بدل صفحة لكل نوع.
class _PurchaseRequestsPageState extends State<PurchaseRequestsPage> {
  HarajState get st => widget.st;
  late String _tab = widget.tab;
  RemotePoller? _poll;

  @override
  void initState() {
    super.initState();
    _poll = RemotePoller('client.homePollSec', 45, st.cart.load);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.wait([st.cart.load(), st.fetchIncomingHandovers()]);
      if (mounted) setState(() => widget.orderId.isEmpty ? null : _tab = st.cart.incoming.any((o) => o.id == widget.orderId) ? 'incoming' : 'cart');
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: st.cart,
        builder: (context, _) {
          final cart = st.cart;
          final tabs = {
            'all': 'الكل',
            // بلا سلة في التطبيق ولا طلبات سابقة لا تظهر تصفيتها.
            if (cart.available || cart.mine.isNotEmpty || _tab == 'cart') 'cart': 'المتاجر',
            if (st.screenOn('shipping') || st.shippingRequests.isNotEmpty || _tab == 'shipping') 'shipping': 'المشاوير والتوصيل',
            'purchase': 'عروض الشراء',
            if (cart.incoming.isNotEmpty || _tab == 'incoming') 'incoming': 'الواردة إليك',
          };
          return Scaffold(
            appBar: AppBar(title: const Text('طلباتي')),
            floatingActionButton: _tab != 'shipping' || !st.ridesOn
                ? null
                : FloatingActionButton.extended(
                    onPressed: () => showRideChooser(context, st),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('طلب جديد'),
                  ),
            body: Column(children: [
              PickRow([
                for (final e in tabs.entries) PickChip(key: ValueKey('orders-${e.key}'), label: e.value, selected: _tab == e.key, onSelected: (_) => setState(() => _tab = e.key)),
              ]),
              Expanded(
                child: switch (_tab) {
                  'cart' => _orders(cart.mine, false),
                  'incoming' => _orders(cart.incoming, true),
                  'shipping' => ShippingRequestsList(st),
                  'purchase' => _offers(context),
                  _ => _all(context),
                },
              ),
            ]),
          );
        },
      );

  /// كل طلبات المستخدم بالأحدث أولاً. الواردة إليه تبقى في تصفيتها.
  Widget _all(BuildContext context) {
    final cart = st.cart;
    final list = <(DateTime, Widget)>[
      for (final o in cart.mine) (o.createdAt, _OrderCard(key: ValueKey(o.id), st: st, order: o, selling: false)),
      for (final r in st.shippingRequests) (r.createdAt, ShippingRequestCard(st, r)),
      for (final r in st.purchaseRequests) (r.createdAt, _card(context, r)),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    // تعذر طلبات المتاجر لا يحجب بقية الطلبات.
    if (list.isEmpty && !cart.loaded) {
      if (cart.error != null) return StateView.error(cart.error!, cart.load);
      if (st.canSyncWithServer) return const StateView.loading();
    }
    return _RequestList(
      st: st,
      count: list.length,
      onRefresh: () => Future.wait([cart.load(), st.syncUserData()]),
      emptyIcon: Icons.receipt_long_rounded,
      emptyText: 'لا توجد طلبات بعد.\nما تطلبه من المتاجر والمشاوير والإعلانات يظهر هنا.',
      itemBuilder: (context, i) => list[i].$2,
    );
  }

  Widget _orders(List<CartOrder> list, bool selling) {
    final cart = st.cart;
    if (!cart.loaded && cart.error != null) return StateView.error(cart.error!, cart.load);
    if (!cart.loaded && st.canSyncWithServer) return const StateView.loading();
    return _RequestList(
      st: st,
      count: list.length,
      onRefresh: cart.load,
      emptyIcon: Icons.shopping_bag_outlined,
      emptyText: selling ? 'لا توجد طلبات واردة إليك.' : 'لا توجد طلبات من السلة بعد.',
      itemBuilder: (context, i) => _OrderCard(key: ValueKey(list[i].id), st: st, order: list[i], selling: selling),
    );
  }

  Widget _offers(BuildContext context) {
    final items = st.purchaseRequests;
    return _RequestList(
      st: st,
      count: items.length,
      emptyIcon: Icons.shopping_bag_outlined,
      emptyText: 'لا توجد طلبات شراء بعد.\nافتح أي إعلان واضغط «طلب شراء».',
      itemBuilder: (context, i) => _card(context, items[i]),
    );
  }

  Widget _card(BuildContext context, PurchaseRequest r) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: EdgeInsets.all(fine('ordPad')),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _RequestHeader(
                leading: NetworkPhoto(url: r.imageUrl, width: fine('ordPhoto'), height: fine('ordPhoto'), borderRadius: BorderRadius.circular(fine('ordPhotoRadius'))),
                title: r.listingTitle,
                subtitle: 'البائع: ${r.sellerName} • ${formatAgo(r.createdAt)}',
                status: r.status.label,
                open: r.isOpen,
              ),
              const SizedBox(height: 12),
              Text('عرضك: ${formatSar(r.offerPrice)}', style: context.txStrong.fine('ordPrice', context.tint('ordPriceInk') ?? context.palette.primary)),
              Text('سعر الإعلان: ${formatSar(r.listedPrice)}', style: context.txSub),
              if (r.note.isNotEmpty) IconLine(Icons.notes_rounded, r.note, raw: true),
              if (r.adminNote.isNotEmpty) _AdminNote(r.adminNote),
              const SizedBox(height: 8),
              LocationSummaryCard(point: r.location, title: 'موقعك المرسل للبائع'),
              if (r.shippingRequestId != null) IconLine(Icons.local_shipping_outlined, 'مرتبط بطلب سيارة', style: context.txSub),
              if (r.isOpen)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: _CancelButton(
                      () => _cancelRequest(context, st, kind: 'purchase', id: r.id, synced: r.synced, what: 'طلب الشراء')),
                ),
              if (r.synced) SupportButton(st, kind: 'purchase', id: r.id, title: r.listingTitle),
            ],
          ),
        ),
      );
}

/// طلب سلة: أصنافه وحالته، وأزرار البائع (قبول، جاهز، اكتمل) أو إلغاء المشتري قبل القبول.
class _OrderCard extends StatefulWidget {
  final HarajState st;
  final CartOrder order;
  final bool selling;
  const _OrderCard({super.key, required this.st, required this.order, required this.selling});

  @override
  State<_OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends State<_OrderCard> {
  bool _busy = false;

  Future<void> _set(String status) async {
    if (status == 'cancelled') {
      if (!await confirmAction(context, title: 'إلغاء الطلب', body: 'لا يمكن التراجع بعد التأكيد.', ok: 'إلغاء الطلب', danger: true)) return;
    }
    final reply = switch (status) {
      'accepted' => await askAccept(context),
      'rejected' => await askDecline(context),
      _ => OrderReply(status),
    };
    if (reply == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.st.cart.setStatus(widget.order.id, reply.status, reason: reply.reason, prep: reply.prep);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
      await widget.st.cart.load();
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final o = widget.order;
    final delivery = o.mode != 'pickup';
    Widget act(String label, String to, {bool danger = false}) => danger
        ? TextButton(style: TextButton.styleFrom(foregroundColor: p.danger), onPressed: _busy ? null : () => _set(to), child: Text(label))
        : FilledButton(onPressed: _busy ? null : () => _set(to), child: Text(label));
    final actions = [
      if (widget.selling) ...switch (o.status) {
        'pending' => [act('قبول الطلب', 'accepted'), act('اعتذار', 'rejected', danger: true)],
        'accepted' => [act('الطلب جاهز', 'ready')],
        // المندوب يكمله برمز التسليم.
        'ready' => [if (!o.courierBusy) act('سُلّم الطلب', 'delivered')],
        _ => const <Widget>[],
      },
      if (!widget.selling && o.status == 'pending') act('إلغاء الطلب', 'cancelled', danger: true),
      if (o.status == 'delivered' && setting('store.invoicesOn', true))
        OutlinedButton.icon(onPressed: () => openInvoice(context, widget.st, o.id), icon: const Icon(Icons.receipt_long_rounded, size: 18), label: const Text('الفاتورة')),
      if (widget.selling && o.phone.isNotEmpty)
        OutlinedButton.icon(onPressed: () => contactPhone(context, o.phone), icon: const Icon(Icons.phone_rounded, size: 18), label: const Text('اتصال')),
      if (widget.selling && delivery && o.isOpen && o.location != null)
        OutlinedButton.icon(onPressed: () => openExternal(context, o.location!.mapsUri), icon: const Icon(Icons.map_rounded, size: 18), label: const Text('موقع التوصيل')),
      if (!widget.selling && o.shippingId.isNotEmpty && o.courierStatus != 'cancelled')
        FilledButton.tonalIcon(
          onPressed: () => Navigator.push(context, stateRoute(widget.st, () => TrackShipmentPage(widget.st, requestId: o.shippingId, title: o.sellerName))),
          icon: const Icon(Icons.near_me_rounded, size: 18),
          label: const Text('تتبع المندوب'),
        ),
    ];
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: EdgeInsets.all(fine('ordPad')),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _RequestHeader(
            leading: NetworkPhoto(url: o.items.firstOrNull?.imageUrl ?? '', width: fine('ordPhoto'), height: fine('ordPhoto'), borderRadius: BorderRadius.circular(fine('ordPhotoRadius'))),
            title: widget.selling ? o.userName : o.sellerName,
            subtitle: '${o.no > 0 ? '#${o.no} • ' : ''}${delivery ? uiText('توصيل') : uiText('استلام من المتجر')} • ${formatAgo(o.createdAt)}',
            status: orderStatusLabel(o),
            open: o.isOpen,
          ),
          const Divider(height: 20),
          ...laidOut(widget.st.control.visibleIds('order.parts'), {
          'items': [OrderItems(o), const SizedBox(height: 6)],
          'total': [Row(children: [
            Expanded(child: Text(o.deliveryFee > 0 ? 'المجموع مع التوصيل (${formatSar(o.deliveryFee)})' : 'المجموع', style: context.txStrong)),
            RawText(formatSar(o.total + o.deliveryFee), style: context.txStrong.fine('ordPrice', context.tint('ordPriceInk') ?? p.primary)),
          ])],
          'state': [if (o.readyAt != null && o.status == 'accepted') IconLine(Icons.schedule_rounded, 'يجهز تقريباً الساعة ${TimeOfDay.fromDateTime(o.readyAt!).format(context)}', color: p.gold),
          if (o.reason.isNotEmpty) IconLine(Icons.info_outline_rounded, 'السبب: ${o.reason}', color: p.danger)],
          'courier': [if (o.byCourier && o.isOpen) CourierBox(o, selling: widget.selling),
          ReceiptView(o.delivery['receipt'])],
          'address': [if (o.address.isNotEmpty) IconLine(Icons.place_rounded, o.address, raw: true)],
          'note': [if (o.note.isNotEmpty) IconLine(Icons.notes_rounded, o.note, raw: true)],
          'staff': [if (widget.selling && o.handledBy.isNotEmpty) IconLine(Icons.badge_rounded, o.handledBy, raw: true)],
          'actions': [if (actions.isNotEmpty) ...[const SizedBox(height: 10), Wrap(spacing: 8, runSpacing: 4, children: actions)]],
          'support': [SupportButton(widget.st, kind: 'cart', id: o.id, title: widget.selling ? o.userName : o.sellerName)],
          }),
          if (o.adminNote.isNotEmpty) _AdminNote(o.adminNote),
        ]),
      ),
    );
  }
}

/// المشاوير والطرود والتوصيل، ومعها ما ينتظر المستخدم استلامه.
class ShippingRequestsList extends StatelessWidget {
  final HarajState st;
  const ShippingRequestsList(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    final items = st.shippingRequests;
    final incoming = st.incomingHandovers;
    return _RequestList(
      st: st,
      count: incoming.length + items.length,
      bottom: 96,
      emptyIcon: Icons.local_shipping_outlined,
      emptyText: 'لا توجد طلبات بعد.\nاطلب مشواراً أو توصيل طرد أو سيارة لنقل مشترياتك.',
      itemBuilder: (context, i) => i >= incoming.length
          ? ShippingRequestCard(st, items[i - incoming.length])
          : IncomingHandoverCard(
              incoming[i],
              onTrack: incoming[i]['trackable'] != true
                  ? null
                  : () => Navigator.push(context, stateRoute(st, () => TrackShipmentPage(st, requestId: '${incoming[i]['id']}', title: '${incoming[i]['itemTitle']}'))),
            ),
    );
  }
}

class ShippingRequestCard extends StatelessWidget {
  final HarajState st;
  final ShippingRequest r;
  const ShippingRequestCard(this.st, this.r, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: EdgeInsets.all(fine('ordPad')),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _RequestHeader(
              leading: CircleAvatar(
                backgroundColor: p.primary.withValues(alpha: 0.12),
                child: Icon(serviceIcon(r.service), color: p.primary),
              ),
              title: '${r.vehicle.info.name} • ${r.itemTitle}',
              subtitle: '${r.schedule.label} • ${formatAgo(r.createdAt)}',
              status: r.status.label,
              open: r.isOpen,
            ),
            const SizedBox(height: 8),
            ...laidOut(st.control.visibleIds('trip.parts'), {
            'route': [IconLine(Icons.trip_origin_rounded, 'من: ${r.pickupLabel}'),
            IconLine(
              Icons.flag_rounded,
              'إلى: ${r.dropoff.label}',
              trailing: IconButton(
                tooltip: 'موقع التسليم على الخريطة',
                icon: Icon(Icons.map_outlined, color: p.primary),
                onPressed: () => openInMaps(context, r.dropoff),
              ),
            ),
            ],
            'distance': [if (r.distanceKm != null || r.helpers > 0)
              IconLine(
                Icons.straighten_rounded,
                [
                  if (r.distanceKm != null) formatDistance(r.distanceKm! * 1000),
                  if (r.helpers > 0) 'عمال التحميل: ${r.helpers}',
                ].join(' • '),
              ),
            ],
            'driver': [if (r.driverName.isNotEmpty)
              IconLine(Icons.badge_outlined, 'السائق: ${[r.driverName, if (r.driverPhone.isNotEmpty) r.driverPhone].join(' • ')}'),
            ],
            'cost': [const SizedBox(height: 4),
            Text(
              r.finalCost != null ? 'التكلفة المعتمدة: ${formatSar(r.cost)}' : 'التكلفة التقديرية: ${formatSar(r.estimatedCost)}',
              style: context.txStrong.fine('ordPrice', context.tint('ordPriceInk') ?? p.primary),
            )],
            'actions': [const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (st.liveMode && r.status != ShippingStatus.cancelled)
                  FilledButton.tonalIcon(
                    onPressed: () => Navigator.push(
                      context,
                      stateRoute(
                          st, () => TrackShipmentPage(st, requestId: r.id, title: r.itemTitle.isEmpty ? 'تتبع الشحنة' : r.itemTitle)),
                    ),
                    icon: Icon(r.status == ShippingStatus.pending ? Icons.local_offer_rounded : Icons.near_me_rounded, size: 20),
                    label: Text(switch (r.status) {
                      ShippingStatus.pending => 'العروض',
                      ShippingStatus.delivered => 'التفاصيل والتقييم',
                      _ => 'تتبع مباشر',
                    }),
                  ),
                if (r.isOpen)
                  _CancelButton(
                      () => _cancelRequest(context, st, kind: 'shipping', id: r.id, synced: r.synced, what: 'طلب السيارة')),
              ],
            )],
            'support': [if (r.synced) SupportButton(st, kind: 'shipping', id: r.id, title: r.itemTitle)],
            }),
            if (r.adminNote.isNotEmpty) _AdminNote(r.adminNote),
          ],
        ),
      ),
    );
  }
}

class _AdminNote extends StatelessWidget {
  final String text;
  const _AdminNote(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: InfoNote(Icons.support_agent_rounded, 'من الإدارة: $text', color: context.palette.gold),
      );
}

class MyListingsPage extends StatelessWidget {
  final HarajState st;
  const MyListingsPage(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    final items = st.myListings;
    return Scaffold(
      appBar: AppBar(title: const Text('إعلاناتي')),
      body: _RequestList(
        st: st,
        count: items.length,
        emptyIcon: Icons.storefront_outlined,
        emptyText: 'لم تنشر أي إعلان بعد.\nاضغط «أضف إعلان» من الشريط السفلي.',
        itemBuilder: (context, i) => ListingCard(
          st: st,
          item: items[i],
          onTap: () => Navigator.push(context, stateRoute(st, () => ListingDetailPage(st, items[i]))),
        ),
      ),
    );
  }
}
