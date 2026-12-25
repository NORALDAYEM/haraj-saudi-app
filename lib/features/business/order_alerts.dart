import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_sounds.dart';
import '../../core/fine_look.dart';
import '../../core/ui_text.dart';
import '../../main.dart';
import '../cart.dart';
import '../maps/app_map.dart';
import '../rides/parcel_widgets.dart';
import '../rides/uber_ride_page.dart' show RoutePath;
import '../shared/uia_widgets.dart';
import 'board_state.dart' show fullWidthScreens;
import 'business_pages.dart' show JobRoute, pickCounterPrice;
import 'order_board.dart';
import 'order_parts.dart';
import 'partner_state.dart';

/// ضبط تنبيه الطلبات على هذا الجوال.
class AlertPrefs {
  bool ring = true, vibrate = true;
  static const _key = 'orderAlert';

  static Future<AlertPrefs> load() async {
    final p = AlertPrefs();
    try {
      final j = jsonDecode((await SharedPreferences.getInstance()).getString(_key) ?? '{}');
      if (j is Map) {
        p
          ..ring = j['ring'] != false
          ..vibrate = j['vibrate'] != false;
      }
    } catch (_) {}
    return p;
  }

  Future<void> save() async {
    try {
      await (await SharedPreferences.getInstance()).setString(_key, jsonEncode({'ring': ring, 'vibrate': vibrate}));
    } catch (_) {}
  }
}

/// الطلب الوارد فوق أي صفحة: للمتجر وموظف طلباته بالسؤال الدوري، وللسائق مع إرسال موقعه.
class OrderAlerts {
  final HarajState st;
  OrderAlerts(this.st);

  RemotePoller? _poll;
  final Set<String> _seenOrders = {}, _seenJobs = {};
  bool _showing = false, _asking = false;

  bool get _sells {
    final p = st.partnerInfo;
    if (p != null && p['status'] == 'approved' && p['type'] != 'driver') return true;
    final jobs = st.storeWork['jobs'];
    return jobs is List && jobs.any((x) => x is Map && x['perms'] is List && (x['perms'] as List).contains('orders'));
  }

  bool get _visible => WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused && st.previewFocus == null;

  /// بعد معرفة نوع الحساب، وعند الخروج.
  void sync() {
    final on = st.isLoggedIn && !st.isGuest && st.liveMode && st.previewFocus == null && _sells;
    if (!on) return stop();
    _poll ??= RemotePoller('store.pollSec', 10, () => unawaited(_askOrders()));
  }

  void stop() {
    _poll?.cancel();
    _poll = null;
    _seenOrders.clear();
    _seenJobs.clear();
  }

  Future<void> _askOrders() async {
    // شاشة الطلبات مفتوحة: ترن بنفسها.
    if (_asking || _showing || !_visible || fullWidthScreens.value > 0 || !setting('store.alert', true)) return;
    _asking = true;
    try {
      final d = await st.api.get('/api/requests/cart/waiting');
      final list = [if (d['orders'] case final List l) for (final x in l) if (CartOrder.fromJson(x) case final o?) o];
      _seenOrders.retainAll({for (final o in list) o.id});
      final fresh = list.where((o) => !_seenOrders.contains(o.id)).toList();
      if (fresh.isEmpty || _poll == null) return;
      _seenOrders.addAll([for (final o in fresh) o.id]);
      await _open(() => IncomingOrderPage(st, orders: fresh));
    } catch (_) {
      // بلا اتصال: يُعاد السؤال في الدورة التالية، ويصل إشعار الجوال.
    } finally {
      _asking = false;
    }
  }

  /// عرض الخادم على هذا السائق طلباً.
  Future<void> offered(String id) async {
    if (id.isEmpty || _showing || !_visible || _seenJobs.contains(id) || !setting('rides.jobAlert', true)) return;
    final ps = PartnerState(st);
    try {
      await ps.loadJobs();
      final job = ps.offeredToMe;
      if (job != null) await showJob(ps, job);
    } catch (_) {
    } finally {
      ps.dispose();
    }
  }

  Future<void> showJob(PartnerState ps, Map<String, dynamic> job) async {
    final id = '${job['id']}';
    if (_showing || !_visible || !setting('rides.jobAlert', true) || !_seenJobs.add(id)) return;
    await _open(() => IncomingJobPage(st, ps: ps, job: job));
  }

  Future<void> _open(Widget Function() page) async {
    final nav = appNavigatorKey.currentState;
    if (nav == null) return;
    _showing = true;
    try {
      await nav.push(PageRouteBuilder<void>(
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, __, ___) => Directionality(textDirection: TextDirection.rtl, child: page()),
        transitionsBuilder: (_, a, __, child) => SlideTransition(position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child),
      ));
    } finally {
      _showing = false;
    }
  }
}

/// نغمة واهتزاز ما دامت الشاشة مفتوحة، مع زر إسكات.
mixin _Ringing<T extends StatefulWidget> on State<T> {
  String get event;
  AlertPrefs? prefs;
  bool muted = false;
  Timer? _shake;

  @override
  void initState() {
    super.initState();
    AlertPrefs.load().then((p) {
      if (!mounted) return;
      setState(() => prefs = p);
      if (p.ring) AppSounds.loop(event);
      if (p.vibrate) {
        unawaited(HapticFeedback.heavyImpact());
        _shake = Timer.periodic(const Duration(seconds: 2), (_) => HapticFeedback.heavyImpact());
      }
    });
  }

  void quiet() {
    AppSounds.stop();
    _shake?.cancel();
    if (mounted) setState(() => muted = true);
  }

  @override
  void dispose() {
    AppSounds.stop();
    _shake?.cancel();
    super.dispose();
  }

  Widget muteButton(Color color) => muted || prefs == null || (!prefs!.ring && !prefs!.vibrate)
      ? const SizedBox(width: 48)
      : IconButton(tooltip: 'إسكات النغمة', color: color, onPressed: quiet, icon: const Icon(Icons.notifications_off_rounded));
}

/// ضبط تنبيه الطلبات، ومنه تجربة النغمة.
Future<void> showAlertSettings(BuildContext context, {required String event}) async {
  final p = await AlertPrefs.load();
  if (!context.mounted) return;
  await showUiaSheet<void>(
    context,
    builder: (_) => StatefulBuilder(builder: (context, set) {
      void save(void Function() change) {
        set(change);
        unawaited(p.save());
      }

      return SheetBody(title: 'ضبط استقبال الطلبات', subtitle: 'يُحفظ على هذا الجوال وحده.', children: [
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('نغمة الطلب الجديد'), subtitle: const Text('تتكرر حتى القبول أو الرفض أو الإسكات'), value: p.ring, onChanged: (v) => save(() => p.ring = v)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('الاهتزاز'), value: p.vibrate, onChanged: (v) => save(() => p.vibrate = v)),
        OutlinedButton.icon(onPressed: () => AppSounds.play(event), icon: const Icon(Icons.volume_up_rounded), label: const Text('تجربة النغمة')),
      ]);
    }),
  );
}

/// طلب وارد لمتجر: تفاصيله كاملة مع القبول أو الاعتذار.
class IncomingOrderPage extends StatefulWidget {
  final HarajState st;
  final List<CartOrder> orders;
  const IncomingOrderPage(this.st, {super.key, required this.orders});

  @override
  State<IncomingOrderPage> createState() => _IncomingOrderPageState();
}

class _IncomingOrderPageState extends State<IncomingOrderPage> with _Ringing {
  late final _left = [...widget.orders];
  bool _busy = false;

  @override
  String get event => 'orderIn';

  Future<void> _reply(OrderReply? r) async {
    if (r == null || !mounted) return;
    quiet();
    setState(() => _busy = true);
    try {
      await widget.st.cart.setStatus(_left.first.id, r.status, reason: r.reason, prep: r.prep);
      if (!mounted) return;
      showAppSnack(context, r.status == 'accepted' ? 'قُبل الطلب ووصل العميل إشعار' : 'أُرسل اعتذارك للعميل');
      _next();
    } catch (e) {
      if (!mounted) return;
      showAppSnack(context, friendlyError(e), error: true);
      // ألغاه العميل أو رد عليه موظف آخر.
      if (e is ApiException && e.statusCode == 409) _next();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _next() {
    _left.removeAt(0);
    if (_left.isEmpty) Navigator.of(context).pop();
  }

  void _board() {
    final o = _left.first;
    Navigator.of(context).pushReplacement(stateRoute(widget.st, () => OrderBoardPage(widget.st, ownerId: o.sellerId)));
  }

  @override
  Widget build(BuildContext context) {
    if (_left.isEmpty) return const Scaffold();
    final p = context.palette;
    final o = _left.first;
    final head = orderColor(context, 'pending');
    final ink = ThemeData.estimateBrightnessForColor(head) == Brightness.dark ? Colors.white : Colors.black87;
    return Scaffold(
      backgroundColor: p.card,
      body: Column(children: [
        Container(
          color: head,
          padding: EdgeInsets.fromLTRB(8, MediaQuery.paddingOf(context).top + 8, 8, 18),
          child: Column(children: [
            Row(children: [
              IconButton(tooltip: 'لاحقاً', color: ink, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close_rounded)),
              Expanded(child: Text(_left.length > 1 ? 'طلبات جديدة: ${_left.length}' : 'طلب جديد', textAlign: TextAlign.center, style: context.txTitle.copyWith(color: ink))),
              muteButton(ink),
            ]),
            if (o.no > 0) RawText('#${o.no}', style: context.txTitle.copyWith(color: ink, fontSize: 54, height: 1.1)),
            RawText(o.sellerName, textAlign: TextAlign.center, style: context.txStrong.copyWith(color: ink)),
            Text(o.mode == 'pickup' ? 'استلام من المتجر' : o.byCourier ? 'توصيل بالمندوب' : 'توصيل', style: context.txBody.copyWith(color: ink)),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            OrderItems(o, scale: 1.1),
            if (o.note.isNotEmpty) ...[const Divider(height: 24), IconLine(Icons.sticky_note_2_rounded, o.note, raw: true, color: p.gold, style: context.txStrong)],
            const Divider(height: 24),
            RawText(o.userName, style: context.txStrong),
            const SizedBox(height: 4),
            Text('مجموع الأصناف: ${formatSar(o.total)}', style: context.txTitle.copyWith(color: p.primary)),
            const SizedBox(height: 12),
            TextButton.icon(onPressed: _board, icon: const Icon(Icons.dashboard_rounded), label: const Text('فتح شاشة الطلبات')),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Row(children: [
              Expanded(flex: 2, child: BusyButton(busy: _busy, color: fineColor('boardYes') ?? p.success, icon: Icons.check_rounded, label: 'قبول', onPressed: () async => _reply(await askAccept(context)))),
              const SizedBox(width: 10),
              Expanded(child: BusyButton(color: fineColor('boardNo2') ?? p.danger, label: 'اعتذار', onPressed: _busy ? null : () async => _reply(await askDecline(context)))),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// خريطة طلب السائق: الاستلام والتسليم وموقعه، والطريق بينها.
class JobMap extends StatefulWidget {
  final HarajState st;
  final List<Map<String, dynamic>> jobs;

  /// طلب واحد: يُرسم طريقه ووجهته.
  final bool route;
  const JobMap(this.st, {super.key, required this.jobs, this.route = false});

  static LatLng? point(Object? raw) => switch (GeoPoint.fromJson(raw)) { final g? => LatLng(g.latitude, g.longitude), _ => null };

  @override
  State<JobMap> createState() => _JobMapState();
}

class _JobMapState extends State<JobMap> {
  final _map = MapController();
  RoutePath? _path;
  bool _ready = false;

  LatLng? get _me => switch (widget.st.userLocation) { final g? => LatLng(g.latitude, g.longitude), _ => null };
  LatLng? get _to => widget.route ? JobMap.point(widget.jobs.first['dropoff']) : null;
  List<LatLng> get _from => [for (final j in widget.jobs) if (JobMap.point(j['pickup']) case final at?) at];

  @override
  void initState() {
    super.initState();
    final to = _to;
    if (to != null && _from.isNotEmpty) {
      RoutePath.fetch(_from.first, to).then((r) {
        if (mounted) setState(() => _path = r);
      });
    }
  }

  @override
  void didUpdateWidget(JobMap old) {
    super.didUpdateWidget(old);
    if (old.jobs.length != widget.jobs.length) WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
  }

  void _fit() {
    final all = [..._from, if (_to != null) _to!, if (_me != null) _me!];
    if (!_ready || !mounted || all.isEmpty) return;
    try {
      if (all.toSet().length == 1) {
        _map.move(all.first, 14);
      } else {
        _map.fitCamera(CameraFit.bounds(bounds: LatLngBounds.fromPoints(all), padding: EdgeInsets.fromLTRB(48, widget.route ? 100 : 48, 48, 48), maxZoom: 15));
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final me = _me, to = _to;
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: _from.firstOrNull ?? me ?? kDefaultMapCenter,
        initialZoom: 13,
        onMapReady: () {
          _ready = true;
          WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
        },
      ),
      children: [
        AppTileLayer(st: widget.st),
        if (_path != null) PolylineLayer(polylines: [Polyline(points: _path!.points, strokeWidth: 5, color: p.primary, borderStrokeWidth: 2, borderColor: Colors.white)]),
        MarkerLayer(markers: [
          for (final at in _from) Marker(point: at, width: 30, height: 30, child: const RouteDot(end: false, size: 28, onMap: true)),
          if (to != null) Marker(point: to, width: 30, height: 30, child: const RouteDot(end: true, size: 28, onMap: true)),
          if (me != null)
            Marker(
              point: me,
              width: 38,
              height: 38,
              child: DecoratedBox(
                decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
                child: Icon(Icons.navigation_rounded, size: 20, color: Colors.white),
              ),
            ),
        ]),
        const AppMapAttribution(),
      ],
    );
  }
}

/// طلب معروض على هذا السائق: الخريطة والمبلغ والمهلة، ثم قبول أو رفض أو سعر آخر.
class IncomingJobPage extends StatefulWidget {
  final HarajState st;
  final PartnerState ps;
  final Map<String, dynamic> job;
  const IncomingJobPage(this.st, {super.key, required this.ps, required this.job});

  @override
  State<IncomingJobPage> createState() => _IncomingJobPageState();
}

class _IncomingJobPageState extends State<IncomingJobPage> with _Ringing {
  Timer? _clock;
  late final int _total = _remaining();
  late int _left = _total;
  bool _busy = false;

  Map<String, dynamic> get j => widget.job;
  String get _id => '${j['id']}';
  DateTime? get _until => DateTime.tryParse('${j['offerExpiresAt'] ?? ''}');
  int _remaining() => _until == null ? 0 : _until!.difference(DateTime.now()).inSeconds;

  @override
  String get event => 'jobIn';

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (!mounted || _until == null) return;
    final left = _remaining();
    if (left <= 0 && !_busy) {
      // انتهت المهلة: ينتقل الطلب للسائق التالي. تُغلق معه أي نافذة سعر فوقه.
      _clock?.cancel();
      _close();
      return;
    }
    setState(() => _left = math.max(0, left));
  }

  void _close() {
    final route = ModalRoute.of(context);
    if (route == null) return;
    Navigator.of(context)
      ..popUntil((r) => r == route || r.isFirst)
      ..pop();
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _do(Future<void> Function() action, String? done) async {
    if (_busy) return;
    quiet();
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      if (done != null) showAppSnack(context, done);
      _close();
    } catch (e) {
      if (!mounted) return;
      showAppSnack(context, friendlyError(e), error: true);
      setState(() => _busy = false);
    }
  }

  Future<void> _price() async {
    final price = await pickCounterPrice(context, j);
    if (price != null && mounted) await _do(() => widget.ps.offer(_id, price), 'أُرسل سعرك للعميل، سنبلغك بقراره');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final service = '${j['service'] ?? ''}';
    final cart = j['cart'] is Map ? j['cart'] as Map : null;
    final fixed = j['priceMin'] != null && j['priceMin'] == j['priceMax'];
    final h = MediaQuery.sizeOf(context).height;
    return Scaffold(
      backgroundColor: p.card,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: h * (fineValue('jobMap') / 100),
          child: Stack(children: [
            Positioned.fill(child: JobMap(widget.st, jobs: [j], route: true)),
            PositionedDirectional(
              top: MediaQuery.paddingOf(context).top + 8,
              end: 12,
              child: Material(color: p.card, shape: const CircleBorder(), elevation: 3, child: muteButton(p.ink)),
            ),
            if (_left > 0)
              PositionedDirectional(
                top: MediaQuery.paddingOf(context).top + 8,
                start: 12,
                child: Material(
                  color: p.card,
                  shape: const CircleBorder(),
                  elevation: 3,
                  child: SizedBox(
                    width: fineValue('jobRing'),
                    height: fineValue('jobRing'),
                    child: Stack(alignment: Alignment.center, children: [
                      SizedBox(width: fineValue('jobRing') - 8, height: fineValue('jobRing') - 8, child: CircularProgressIndicator(value: _total <= 0 ? null : (_left / _total).clamp(0.0, 1.0), strokeWidth: 5, color: _left > 10 ? p.success : p.danger, backgroundColor: p.border)),
                      RawText('$_left', style: context.txTitle.copyWith(color: _left > 10 ? p.ink : p.danger)),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 8), children: [
            Row(children: [
              CircleAvatar(radius: fineValue('jobFace'), backgroundColor: p.primary.withValues(alpha: 0.12), child: Icon(serviceIcon(service), size: fineValue('jobFace'), color: p.primary)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(serviceLabel(service), style: context.txSub),
                  RawText('${(cart?['sellerName'] ?? '') != '' ? cart!['sellerName'] : j['itemTitle'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txStrong),
                ]),
              ),
              const SizedBox(width: 8),
              Text(sarText(j['estimatedCost']), style: context.txTitle.copyWith(fontSize: fineValue('jobPrice'), color: fineColor('jobYes') ?? p.success)),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (j['fromMeKm'] != null) TagChip('يبعد عنك ${j['fromMeKm']} كم', icon: Icons.near_me_rounded, color: p.gold),
              if (j['distanceKm'] != null) TagChip('مسافة التوصيل ${j['distanceKm']} كم', icon: Icons.route_rounded),
              if (((j['helpers'] as num?) ?? 0) > 0) TagChip('عمال التحميل: ${j['helpers']}', icon: Icons.groups_rounded),
            ]),
            const SizedBox(height: 10),
            JobRoute(j),
            if (cart != null)
              InfoNote(Icons.payments_rounded, 'تدفع للمتجر ${sarText(cart['goods'])} عند الاستلام، وتستلم من العميل ${sarText(cart['collect'])}', color: p.gold)
            else
              Text('الدفع كاش من العميل', style: context.txSub),
            if ('${j['note'] ?? ''}'.isNotEmpty) IconLine(Icons.notes_rounded, '${j['note']}', raw: true),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(flex: 2, child: BusyButton(busy: _busy, color: fineColor('jobYes') ?? p.success, icon: Icons.check_rounded, label: 'قبول', onPressed: () => _do(() => widget.ps.accept(_id), 'تم قبول الطلب ✅ تجده في «رحلاتي»'))),
                const SizedBox(width: 10),
                Expanded(child: BusyButton(color: fineColor('jobNo') ?? p.danger, label: 'رفض', onPressed: _busy ? null : () => _do(() => widget.ps.reject(_id), null))),
              ]),
              if (!fixed) TextButton(onPressed: _busy ? null : _price, child: const Text('اقتراح سعر آخر')),
            ]),
          ),
        ),
      ]),
    );
  }
}
