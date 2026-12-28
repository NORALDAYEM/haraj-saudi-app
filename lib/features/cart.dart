import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show listEquals;

import 'pay_methods.dart';
import '../core/api_client.dart';
import '../core/fine_look.dart';
import '../core/geo.dart';
import '../core/ui_text.dart';
import '../main.dart';
import 'menu.dart';
import 'requests_pages.dart' show PurchaseRequestsPage, ensureSignedIn;
import 'rides/ride_request_page.dart' show MapPointPickerPage;
import 'shared/uia_widgets.dart';

/// صنف في السلة كما عُرض وقت إضافته. السعر المعتمد يحسبه الخادم.
class CartLine {
  final String id, title, imageUrl;

  /// سعر الواحد مع إضافاته.
  final double price;
  final int qty;
  final List<({String id, String name})> options;
  const CartLine({required this.id, required this.title, required this.imageUrl, required this.price, this.qty = 1, this.options = const []});

  /// الصنف نفسه بإضافات أخرى سطر آخر.
  String get key => [id, ...[for (final o in options) o.id]..sort()].join('+');
  String get optionsLabel => options.map((o) => o.name).join('، ');

  CartLine copy({String? title, double? price, int? qty}) =>
      CartLine(id: id, title: title ?? this.title, imageUrl: imageUrl, price: price ?? this.price, qty: qty ?? this.qty, options: options);

  static CartLine? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? raw['listingId'] ?? ''}', qty = raw['qty'], price = raw['price'];
    if (id.isEmpty || qty is! int || qty < 1 || price is! num) return null;
    return CartLine(id: id, title: '${raw['title'] ?? ''}', imageUrl: '${raw['imageUrl'] ?? ''}', price: price.toDouble(), qty: qty, options: [
      if (raw['options'] case final List all) for (final o in all) if (o is Map) (id: '${o['id']}', name: '${o['name'] ?? ''}'),
    ]);
  }

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'imageUrl': imageUrl, 'price': price, 'qty': qty, if (options.isNotEmpty) 'options': [for (final o in options) {'id': o.id, 'name': o.name}]};
}

/// طلب سلة أُرسل: يراه المشتري والمطعم.
class CartOrder {
  final String paymentLabel, id, userId, userName, sellerId, sellerName, phone, mode, address, note, reason, adminNote, status, handledBy;
  final List<CartLine> items;
  final double total, deliveryFee;

  /// رقم الطلب في المتجر، صفر للطلبات القديمة.
  final int no;
  final GeoPoint? location;
  final DateTime createdAt;
  final DateTime? readyAt;
  final String shippingId;

  /// مندوب التطبيق: {status, vehicleLabel, km, code, driverName, driverPhone}، أو فارغ إن كان التوصيل على البائع.
  final Map<String, dynamic> delivery;
  CartOrder._(Map<String, dynamic> j, this.items)
      : paymentLabel = '${j['paymentLabel'] ?? ''}',
        id = '${j['id']}',
        userId = '${j['userId'] ?? ''}',
        userName = '${j['userName'] ?? ''}',
        sellerId = '${j['sellerId'] ?? ''}',
        sellerName = '${j['sellerName'] ?? ''}',
        phone = '${j['phone'] ?? ''}',
        mode = '${j['mode'] ?? ''}',
        address = '${j['address'] ?? ''}',
        note = '${j['note'] ?? ''}',
        reason = '${j['reason'] ?? ''}',
        adminNote = '${j['adminNote'] ?? ''}',
        status = '${j['status'] ?? ''}',
        handledBy = '${(j['handledBy'] as Map?)?['name'] ?? ''}',
        total = (j['total'] as num? ?? 0).toDouble(),
        deliveryFee = (j['deliveryFee'] as num? ?? 0).toDouble(),
        no = (j['no'] as num? ?? 0).toInt(),
        readyAt = DateTime.tryParse('${j['readyAt'] ?? ''}')?.toLocal(),
        shippingId = '${j['shippingId'] ?? ''}',
        delivery = j['delivery'] is Map ? Map<String, dynamic>.from(j['delivery'] as Map) : const {},
        location = GeoPoint.fromJson(j['location']),
        createdAt = DateTime.tryParse('${j['createdAt'] ?? ''}')?.toLocal() ?? DateTime.now();

  static CartOrder? fromJson(Object? raw) => raw is Map<String, dynamic> && raw['id'] != null
      ? CartOrder._(raw, [if (raw['items'] case final List items) for (final x in items) if (CartLine.fromJson(x) case final line?) line])
      : null;

  bool get byCourier => delivery.isNotEmpty;
  String get courierStatus => '${delivery['status'] ?? ''}';

  /// المندوب استلم المهمة، فيكتمل الطلب برمز التسليم لا بزر.
  bool get courierBusy => courierStatus == 'assigned' || courierStatus == 'onTheWay';

  bool get isOpen => const {'pending', 'accepted', 'ready'}.contains(status);
}

/// سلة من مطعم أو متجر واحد، تبقى في الجوال حتى تُرسل. والطلبات المرسلة والواردة من الخادم.
class Cart extends ChangeNotifier {
  final HarajState st;
  Cart(this.st);

  static const maxQty = 50, maxLines = 30, _key = 'cart';

  String sellerId = '', sellerName = '';

  /// أوقف المتجر توصيله، فالاستلام منه فقط.
  bool pickupOnly = false;
  bool get canDeliver => !pickupOnly && setting('cart.delivery', true);
  List<CartLine> lines = [];
  // رقم الطلب يبقى نفسه عند إعادة الإرسال بعد انقطاع، فلا يصل الطلب مرتين.
  String? _orderId;

  List<CartOrder> mine = const [], incoming = const [];
  bool loaded = false;
  String? error;

  int get count => lines.fold(0, (n, l) => n + l.qty);
  double get total => lines.fold(0.0, (n, l) => n + l.price * l.qty);
  /// عدد الصنف بكل إضافاته.
  int qtyOf(String id) => lines.fold(0, (n, l) => l.id == id ? n + l.qty : n);

  /// الأقسام التي فعّلت لها الإدارة السلة.
  bool get available => st.liveMode && st.mains.any((m) => m.cart);
  bool allows(ListingItem l) =>
      st.liveMode && !l.isAuction && !l.isRental && l.sellerId.isNotEmpty && st.may('buy') && !st.isOwnListing(l) && st.mains.any((m) => m.cart && m.items.contains(l.categoryId));

  void _changed() {
    _orderId = null;
    if (lines.isEmpty) {
      sellerId = sellerName = '';
      pickupOnly = false;
    }
    unawaited(st.saveLocal(_key, lines.isEmpty ? null : jsonEncode({'sellerId': sellerId, 'sellerName': sellerName, if (pickupOnly) 'pickupOnly': true, 'lines': [for (final l in lines) l.toJson()]})));
    notifyListeners();
  }

  void restore(String? raw) {
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      lines = [for (final x in j['lines'] as List) if (CartLine.fromJson(x) case final line?) line];
      sellerId = lines.isEmpty ? '' : '${j['sellerId']}';
      sellerName = lines.isEmpty ? '' : '${j['sellerName']}';
      pickupOnly = lines.isNotEmpty && j['pickupOnly'] == true;
    } catch (_) {
      lines = [];
    }
    notifyListeners();
  }

  /// يضيف واحداً. يبدأ سلة جديدة إن كان من مطعم آخر، فاسأل المستخدم قبلها.
  void add(ListingItem l, [List<MenuOption> options = const []]) {
    if (sellerId != l.sellerId) {
      lines = [];
      sellerId = l.sellerId;
      sellerName = l.storeName;
    }
    pickupOnly = l.pickupOnly;
    final line = CartLine(
      id: l.id,
      title: l.title,
      imageUrl: l.primaryImage,
      price: _money(options.fold(l.displayPrice, (s, o) => s + o.price)),
      options: [for (final o in options) (id: o.id, name: o.name)],
    );
    final same = lines.where((x) => x.key == line.key).firstOrNull;
    if (same != null) return setQty(same.key, same.qty + 1);
    lines = [...lines, line];
    _changed();
  }

  static double _money(double v) => (v * 100).round() / 100;

  void setQty(String key, int qty) {
    lines = [for (final l in lines) if (l.key != key) l else if (qty > 0) l.copy(qty: qty > maxQty ? maxQty : qty)];
    _changed();
  }

  void clear() {
    lines = [];
    _changed();
  }

  /// عند الخروج من الحساب.
  void forget({bool keepLines = false}) {
    mine = incoming = const [];
    loaded = false;
    if (!keepLines) clear();
  }

  /// يحدّث الأسعار ويحذف ما لم يعد متاحاً. يعيد true إن تغيّر شيء.
  Future<bool> refresh() async {
    final fresh = <CartLine>[], wasPickup = pickupOnly;
    for (final l in lines) {
      try {
        final item = ListingItem.fromJson((await st.api.get('/api/listings/${Uri.encodeComponent(l.id)}'))['listing']);
        if (item != null && item.status == 'active' && item.sellerId == sellerId && allows(item)) {
          pickupOnly = item.pickupOnly;
          final all = [for (final g in item.menu?.groups ?? const <MenuGroup>[]) for (final o in g.options) if (o.active) o];
          final picked = [for (final o in l.options) all.where((x) => x.id == o.id).firstOrNull];
          final complete = (item.menu?.groups ?? const <MenuGroup>[]).every((g) {
            final n = g.options.where((o) => l.options.any((x) => x.id == o.id)).length;
            return n >= g.min && n <= g.max;
          });
          if (!picked.contains(null) && complete) fresh.add(l.copy(title: item.title, price: _money(picked.fold(item.displayPrice, (s, o) => s + o!.price))));
        }
      } on ApiException catch (e) {
        if (e.statusCode != 404) rethrow;
      }
    }
    String look(CartLine l) => jsonEncode(l.toJson());
    if (wasPickup == pickupOnly && listEquals([for (final l in fresh) look(l)], [for (final l in lines) look(l)])) return false;
    lines = fresh;
    _changed();
    return true;
  }

  List<Map<String, dynamic>> get _items => [for (final l in lines) {'id': l.id, 'qty': l.qty, if (l.options.isNotEmpty) 'options': [for (final o in l.options) o.id]}];

  /// أجرة مندوب التطبيق لهذه السلة وهذا الموقع، أو null إن كان التوصيل على البائع.
  Future<({double fee, String vehicle, num km})?> quote(GeoPoint at) async {
    final d = await st.api.post('/api/requests/cart/quote', {'items': _items, 'total': total, 'location': at.toJson()});
    final c = d['courier'];
    return c is Map ? (fee: (c['fee'] as num).toDouble(), vehicle: '${c['vehicleLabel'] ?? ''}', km: c['km'] as num? ?? 0) : null;
  }

  Future<void> send({required bool delivery, double fee = 0, GeoPoint? location, String address = '', String note = '', String payment = ''}) async {
    final d = await st.api.post('/api/requests/cart', {
      'id': _orderId ??= 'ct${DateTime.now().microsecondsSinceEpoch}${st.currentUserId.hashCode.abs() % 10000}',
      'items': _items,
      'total': total,
      'mode': delivery ? 'delivery' : 'pickup',
      if (delivery) ...{'location': location?.toJson(), 'deliveryFee': fee},
      'address': address,
      'note': note,
      if (payment.isNotEmpty) 'paymentMethod': payment,
    });
    if (CartOrder.fromJson(d['order']) case final o?) mine = [o, ...mine.where((x) => x.id != o.id)];
    clear();
  }

  Future<void> load() async {
    if (!st.canSyncWithServer) return;
    List<CartOrder> read(Object? raw) => [if (raw is List) for (final x in raw) if (CartOrder.fromJson(x) case final o?) o];
    try {
      final d = await st.api.get('/api/requests/cart');
      mine = read(d['mine']);
      incoming = read(d['incoming']);
      error = null;
      loaded = true;
    } catch (e) {
      error = friendlyError(e);
    }
    notifyListeners();
  }

  Future<void> setStatus(String id, String status, {String reason = '', int? prep}) async {
    final o = CartOrder.fromJson((await st.api.post('/api/requests/cart/${Uri.encodeComponent(id)}/status', {'status': status, 'reason': reason, if (prep != null) 'prepMinutes': prep}))['order']);
    if (o == null) return;
    List<CartOrder> put(List<CartOrder> all) => [for (final x in all) x.id == id ? o : x];
    mine = put(mine);
    incoming = put(incoming);
    notifyListeners();
  }
}

/// يضيف الوجبة، ويسأل قبل ترك سلة مطعم آخر.
Future<void> addToCart(BuildContext context, HarajState st, ListingItem item) async {
  final cart = st.cart;
  if (item.soldOut || (item.stock != null && cart.qtyOf(item.id) >= item.stock!)) {
    showAppSnack(context, item.soldOut ? 'نفدت كمية هذا الصنف' : 'المتبقي ${item.stock} فقط من هذا الصنف', error: true);
    return;
  }
  // المغلق الآن: يجهز سلته، ولا يُقبل الإرسال قبل الفتح.
  if (item.closedText.isNotEmpty) showAppSnack(context, item.closedText);
  if (cart.lines.isNotEmpty && cart.sellerId != item.sellerId) {
    if (!await confirmAction(context,
        title: 'سلة جديدة؟', body: 'في سلتك أصناف من مطعم آخر، وكل طلب يكون من مطعم واحد. هل تفرغ السلة وتبدأ من جديد؟', ok: 'ابدأ سلة جديدة')) {
      return;
    }
  } else if (cart.lines.length >= Cart.maxLines && (cart.qtyOf(item.id) == 0 || item.menu?.hasChoices == true)) {
    showAppSnack(context, 'وصلت السلة لأكبر عدد من الأصناف', error: true);
    return;
  }
  if (item.menu?.hasChoices != true) return cart.add(item);
  if (!context.mounted) return;
  final picked = await pickMenuOptions(context, item);
  if (picked != null) cart.add(item, picked);
}

/// شراء فوري: يضيف الصنف إن لم يكن في السلة ثم يفتح إتمام الطلب مباشرة.
Future<void> buyNow(BuildContext context, HarajState st, ListingItem item) async {
  if (st.cart.qtyOf(item.id) == 0) await addToCart(context, st, item);
  if (context.mounted && st.cart.qtyOf(item.id) > 0) await openCart(context, st);
}

/// زر الإضافة على البطاقة، ثم العدد مع زيادة وإنقاص.
class CartStepper extends StatelessWidget {
  final HarajState st;
  final ListingItem item;
  const CartStepper({super.key, required this.st, required this.item});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: st.cart,
        builder: (context, _) {
          final n = st.cart.qtyOf(item.id);
          return QtyStepper(qty: n, onAdd: () => addToCart(context, st, item), onRemove: () {
            final mine = [for (final l in st.cart.lines) if (l.id == item.id) l];
            // بإضافات مختلفة: يختار من السلة ما ينقصه.
            mine.length == 1 ? st.cart.setQty(mine.first.key, mine.first.qty - 1) : openCart(context, st);
          });
        },
      );
}

class QtyStepper extends StatelessWidget {
  final int qty;
  final VoidCallback onAdd, onRemove;
  final String addTip;
  const QtyStepper({super.key, required this.qty, required this.onAdd, required this.onRemove, this.addTip = 'أضف إلى السلة'});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final size = fine('cartAddSize');
    final bg = fineColor('cartAddBg') ?? p.primary;
    Widget tap(IconData icon, String tip, VoidCallback onTap) => Tooltip(
          message: uiText(tip)!,
          child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: SizedBox.square(dimension: size, child: Icon(icon, size: size * 0.62, color: Colors.white))),
        );
    return Material(
      color: bg,
      elevation: 2,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        tap(Icons.add_rounded, addTip, onAdd),
        if (qty > 0) ...[
          RawText('$qty', style: TextStyle(color: Colors.white, fontSize: size * 0.46, fontWeight: FontWeight.w900)),
          tap(qty == 1 ? Icons.delete_outline_rounded : Icons.remove_rounded, 'إنقاص', onRemove),
        ],
      ]),
    );
  }
}

/// شريط السلة أسفل الشاشة: يظهر عند اختيار أول وجبة.
class CartBar extends StatelessWidget {
  final HarajState st;

  /// تحته شريط التبويبات، وإلا يراعي حافة الجوال بنفسه.
  final bool aboveNav;
  const CartBar({super.key, required this.st, this.aboveNav = false});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: st.cart,
        builder: (context, _) {
          final cart = st.cart;
          if (cart.lines.isEmpty) return const SizedBox(width: double.infinity);
          final p = context.palette;
          final ink = fineColor('cartBarInk') ?? Colors.white;
          final size = fine('cartBarText');
          return Padding(
            padding: EdgeInsets.fromLTRB(fine('cartBarSide'), 4, fine('cartBarSide'), aboveNav ? 6 : 6 + MediaQuery.viewPaddingOf(context).bottom),
            child: Material(
              color: fineColor('cartBarBg') ?? p.primaryDark,
              elevation: 6,
              borderRadius: BorderRadius.circular(fine('cartBarRadius')),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => openCart(context, st),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: fine('cartBarHeight')),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(children: [
                      Badge(
                        label: RawText('${cart.count}'),
                        backgroundColor: p.gold,
                        child: Icon(Icons.shopping_bag_rounded, color: ink, size: size * 1.8),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          RawText(cart.lines.last.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: ink, fontSize: size, fontWeight: FontWeight.w900)),
                          RawText(cart.sellerName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: ink.withValues(alpha: 0.85), fontSize: size * 0.84)),
                        ]),
                      ),
                      const SizedBox(width: 8),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                        RawText(formatSar(cart.total), style: TextStyle(color: ink, fontSize: size, fontWeight: FontWeight.w900)),
                        Text('عرض السلة', style: TextStyle(color: ink.withValues(alpha: 0.85), fontSize: size * 0.84, fontWeight: FontWeight.w700)),
                      ]),
                    ]),
                  ),
                ),
              ),
            ),
          );
        },
      );
}

Future<void> openCart(BuildContext context, HarajState st) async {
  final sent = await showUiaSheet<bool>(context, builder: (_) => CartSheet(st));
  if (sent == true && context.mounted) {
    showAppSnack(context, 'أُرسل طلبك، وسيصلك إشعار عند قبوله');
    await Navigator.push(context, stateRoute(st, () => PurchaseRequestsPage(st, tab: 'cart')));
  }
}

class CartSheet extends StatefulWidget {
  final HarajState st;
  const CartSheet(this.st, {super.key});

  @override
  State<CartSheet> createState() => _CartSheetState();
}

class _CartSheetState extends State<CartSheet> {
  HarajState get st => widget.st;
  final _address = TextEditingController(), _note = TextEditingController();
  late GeoPoint? _at = st.userLocation;
  bool _wantsDelivery = true, _busy = false;
  bool get _delivery => _wantsDelivery && st.cart.canDeliver;
  String? _error, _quoteError;
  ({double fee, String vehicle, num km})? _courier;

  /// السلة والموقع اللذان حُسبت لهما الأجرة، فلا تُرسل أجرة قديمة.
  String _quoted = '';
  int _seq = 0;
  bool _quoting = false;

  String get _key => jsonEncode([st.cart.total, _at?.latitude, _at?.longitude, for (final l in st.cart.lines) [l.key, l.qty]]);

  /// زائر أو بلا موقع: لا أجرة بعد.
  bool get _needsQuote => _delivery && _at != null && st.canSyncWithServer && st.cart.lines.isNotEmpty && _quoted != _key;

  Future<void> _quote() async {
    final key = _quoted = _key, seq = ++_seq;
    setState(() {
      _quoting = true;
      _quoteError = null;
    });
    try {
      final c = await st.cart.quote(_at!);
      if (mounted && seq == _seq && key == _quoted) _courier = c;
    } catch (e) {
      if (e is ApiException && const {'CART_CHANGED', 'DELIVERY_OFF'}.contains(e.code)) await st.cart.refresh().catchError((_) => false);
      if (mounted && seq == _seq) _quoteError = friendlyError(e);
    }
    if (mounted && seq == _seq) setState(() => _quoting = false);
  }

  @override
  void dispose() {
    _address.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final point = await Navigator.push<GeoPoint>(
        context, MaterialPageRoute(builder: (_) => MapPointPickerPage(st: st, initial: _at, title: uiText('موقع التوصيل')!)));
    if (point != null && mounted) {
      setState(() {
        _at = point;
        _error = null;
      });
    }
  }

  late String _pay = st.firstPay('orders');

  Future<void> _send() async {
    if (!await ensureSignedIn(context, st) || !mounted) return;
    if (_delivery && _at == null) {
      setState(() => _error = 'حدد موقع التوصيل');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_needsQuote || (_delivery && _quoteError != null)) await _quote();
      if (_delivery && _quoteError != null) throw AppValidationException(_quoteError!);
      await st.cart.send(delivery: _delivery, fee: _courier?.fee ?? 0, location: _at, address: _address.text.trim(), note: _note.text.trim(), payment: _pay);
      if (mounted) Navigator.pop(context, true);
      return;
    } catch (e) {
      var message = friendlyError(e);
      if (e is ApiException && e.code == 'DELIVERY_OFF') await st.cart.refresh().catchError((_) => false);
      if (e is ApiException && e.code == 'CART_CHANGED') {
        try {
          await st.cart.refresh();
          _quoted = '';
          message = 'تغيّرت أصناف أو أسعار أو أجرة التوصيل وحُدّثت. راجعها ثم أعد الإرسال.';
        } catch (_) {}
      }
      if (mounted) setState(() => _error = message);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: st.cart,
        builder: (context, _) {
          final p = context.palette;
          final cart = st.cart;
          if (cart.lines.isEmpty) {
            return SheetBody(title: 'السلة', children: [
              const StateView.empty(Icons.shopping_bag_outlined, 'السلة فارغة'),
              if (_error != null) Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: p.danger)),
            ]);
          }
          if (_needsQuote && !_busy) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _needsQuote) unawaited(_quote());
            });
          }
          final fee = _delivery && _at != null ? _courier?.fee ?? 0 : 0.0;
          return SheetBody(children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('السلة', style: context.txTitle),
                  RawText(cart.sellerName, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.txSub),
                ]),
              ),
              TextButton.icon(
                onPressed: _busy ? null : cart.clear,
                style: TextButton.styleFrom(foregroundColor: p.danger),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: const Text('إفراغ'),
              ),
            ]),
            const SizedBox(height: 8),
            for (final l in cart.lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  NetworkPhoto(url: l.imageUrl, width: 52, height: 52, borderRadius: BorderRadius.circular(12)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      RawText(l.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txStrong),
                      if (l.options.isNotEmpty) RawText(l.optionsLabel, style: context.txSub),
                      RawText(formatSar(l.price * l.qty), style: context.txSub.copyWith(color: p.primary, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  IgnorePointer(
                    ignoring: _busy,
                    child: QtyStepper(qty: l.qty, onAdd: () => cart.setQty(l.key, l.qty + 1), onRemove: () => cart.setQty(l.key, l.qty - 1)),
                  ),
                ]),
              ),
            const Divider(height: 24),
            if (!cart.canDeliver) const InfoNote(Icons.storefront_rounded, 'هذا المتجر لا يوصل الآن. تستلم طلبك من المتجر.') else SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, icon: Icon(Icons.location_on_rounded), label: Text('توصيل')),
                ButtonSegment(value: false, icon: Icon(Icons.storefront_rounded), label: Text('استلام من المتجر')),
              ],
              selected: {_delivery},
              onSelectionChanged: _busy ? null : (v) => setState(() => _wantsDelivery = v.first),
            ),
            if (_delivery) ...[
              const SizedBox(height: 10),
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: Icon(Icons.place_rounded, color: p.primary),
                  title: Text('موقع التوصيل'),
                  subtitle: _at == null ? Text('اضغط لتحديده على الخريطة') : RawText(_at!.label),
                  trailing: const Icon(Icons.map_rounded),
                  onTap: _busy ? null : _pick,
                ),
              ),
              const SizedBox(height: 10),
              TextField(controller: _address, maxLength: 150, decoration: InputDecoration(labelText: uiText('رقم المبنى أو الشقة (اختياري)'), counterText: '')),
            ],
            const SizedBox(height: 10),
            TextField(controller: _note, maxLength: 300, minLines: 1, maxLines: 3, decoration: InputDecoration(labelText: uiText('ملاحظة للبائع (اختياري)'), counterText: '')),
            const SizedBox(height: 12),
            if (fee > 0) ...[
              Row(children: [Expanded(child: Text('الأصناف', style: context.txSub)), RawText(formatSar(cart.total), style: context.txSub)]),
              const SizedBox(height: 4),
              Row(children: [
                Icon(Icons.delivery_dining_rounded, size: 18, color: p.primary),
                const SizedBox(width: 6),
                Expanded(child: Text('توصيل بالمندوب • ${_courier!.vehicle} • ${_courier!.km} كم', style: context.txSub)),
                RawText(formatSar(fee), style: context.txSub),
              ]),
              const SizedBox(height: 6),
            ],
            Row(children: [
              Expanded(child: Text('المجموع', style: context.txStrong)),
              if (_quoting) const Padding(padding: EdgeInsetsDirectional.only(end: 8), child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))),
              RawText(formatSar(cart.total + fee), style: context.txTitle.copyWith(color: p.primary)),
            ]),
            const SizedBox(height: 8),
            PayMethodTile(methods: st.payMethods('orders'), selected: _pay, onPick: _busy ? null : (id) => setState(() => _pay = id)),
            Text(fee > 0 ? 'تدفع للمندوب عند الاستلام' : _delivery ? 'التوصيل من البائع نفسه وقد يضيف أجرته' : 'تدفع في المتجر عند الاستلام', style: context.txSub),
            if (_delivery && _quoteError != null && _error == null)
              InfoNote(Icons.info_outline_rounded, _quoteError!, color: p.danger, trailing: TextButton(onPressed: _quoting ? null : _quote, child: const Text('إعادة المحاولة'))),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: p.danger, fontWeight: FontWeight.w700))),
            const SizedBox(height: 12),
            BusyButton(onPressed: _send, busy: _busy, icon: Icons.send_rounded, label: 'إرسال الطلب'),
          ]);
        },
      );
}
