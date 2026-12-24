import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/app_sounds.dart';
import '../../core/remote_control.dart';
import '../../core/ui_text.dart';
import '../../main.dart';
import '../cart.dart';
import 'order_parts.dart';
import 'receipt.dart';

/// الشاشات التي تأخذ عرض الجهاز كاملاً بدل العمود المتوسط على التابلت.
final fullWidthScreens = ValueNotifier<int>(0);

/// ضبط شاشة الطلبات على هذا الجهاز وحده.
class BoardPrefs {
  bool ring = true, awake = true, fullscreen = false, prices = true, contact = true;

  /// الطباعة التلقائية: ‏off أو new (عند وصوله) أو accepted (عند قبوله).
  String auto = 'off';
  int paper = 80, copies = 1;
  double text = 1;

  /// عنوان طابعة الشبكة، وفارغ لنافذة الطباعة في الجهاز.
  String host = '';
  List<String> printed = [];

  static const _key = 'orderBoard';

  static Future<BoardPrefs> load() async {
    final p = BoardPrefs();
    try {
      final j = jsonDecode((await SharedPreferences.getInstance()).getString(_key) ?? '{}');
      if (j is Map) {
        p
          ..ring = j['ring'] != false
          ..awake = j['awake'] != false
          ..fullscreen = j['fullscreen'] == true
          ..prices = j['prices'] != false
          ..contact = j['contact'] != false
          ..auto = const ['new', 'accepted'].contains(j['auto']) ? '${j['auto']}' : 'off'
          ..paper = const [58, 80, 210].contains(j['paper']) ? j['paper'] as int : 80
          ..copies = j['copies'] is int ? (j['copies'] as int).clamp(1, 5) : 1
          ..text = j['text'] is num ? (j['text'] as num).toDouble().clamp(0.8, 1.8) : 1
          ..host = '${j['host'] ?? ''}'
          ..printed = [if (j['printed'] case final List l) for (final x in l) '$x'];
      }
    } catch (_) {}
    return p;
  }

  Future<void> save() async {
    if (printed.length > 300) printed = printed.sublist(printed.length - 300);
    try {
      await (await SharedPreferences.getInstance()).setString(
          _key,
          jsonEncode({
            'ring': ring, 'awake': awake, 'fullscreen': fullscreen, 'prices': prices, 'contact': contact, 'auto': auto, //
            'paper': paper, 'copies': copies, 'text': text, 'host': host, 'printed': printed,
          }));
    } catch (_) {}
  }

  ReceiptStyle get style => ReceiptStyle(paper: paper, copies: copies, prices: prices, contact: contact, host: host);
}

/// طلبات متجر واحد: من جهاز مفعّل برمز ([token])، أو من حساب صاحبه وموظف الطلبات ([ownerId]).
class BoardState extends ChangeNotifier {
  final HarajState st;
  final String ownerId, token;
  BoardState(this.st, {this.ownerId = '', this.token = ''});

  bool get device => token.isNotEmpty;
  ApiClient get _api => device ? ApiClient(baseUrl: st.paypalBackendUrl, appKey: st.appApiKey, userToken: token) : st.api;

  BoardPrefs prefs = BoardPrefs();
  bool ready = false;
  String? error;

  /// رفض الخادم هذه الشاشة: انتهى ربطها أو أُوقفت.
  String blocked = '';
  List<CartOrder> orders = const [], done = const [];
  Set<String> perms = const {};
  String name = '', phone = '', logo = '', screenName = '';
  bool closed = false;
  Map<String, dynamic> state = const {};
  final Set<String> busy = {};
  Set<String> _known = {};

  /// سكت الرنين حتى يصل طلب جديد.
  bool muted = false;
  String? printError;
  final Set<String> _failed = {};
  Future<void> _printing = Future.value();
  RemotePoller? _poll;
  bool _disposed = false, _loading = false;

  bool can(String perm) => perms.contains(perm);
  List<CartOrder> of(String status) => [for (final o in orders) if (o.status == status) o];

  Future<void> start() async {
    fullWidthScreens.value++;
    prefs = await BoardPrefs.load();
    if (_disposed) return;
    applyDevice();
    _poll = RemotePoller('store.pollSec', 10, load);
    await load();
  }

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    AppSounds.stop();
    _device(awake: false, fullscreen: false);
    // خارج مرحلة البناء: يعيد رسم إطار التطبيق.
    scheduleMicrotask(() => fullWidthScreens.value--);
    super.dispose();
  }

  void _tell() {
    if (!_disposed) notifyListeners();
  }

  void applyDevice() => _device(awake: prefs.awake, fullscreen: prefs.fullscreen);
  void _device({required bool awake, required bool fullscreen}) {
    unawaited(WakelockPlus.toggle(enable: awake).catchError((_) {}));
    unawaited(SystemChrome.setEnabledSystemUIMode(fullscreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge).catchError((_) {}));
  }

  Future<void> setPrefs(void Function(BoardPrefs p) change) async {
    final auto = prefs.auto;
    change(prefs);
    // تشغيل الطباعة التلقائية لا يطبع ما وصل قبله.
    if (prefs.auto != auto) prefs.printed.addAll([for (final o in orders) if (!prefs.printed.contains(o.id)) o.id]);
    applyDevice();
    _ring();
    _tell();
    await prefs.save();
  }

  Future<void> load() async {
    if (_loading || _disposed) return;
    _loading = true;
    try {
      _read(await _api.get(device ? '/api/screen' : '/api/business/${Uri.encodeComponent(ownerId)}/board'));
    } catch (e) {
      _fail(e);
    } finally {
      _loading = false;
    }
    _tell();
  }

  void _fail(Object e) {
    if (e is ApiException && const ['SCREEN_EXPIRED', 'SCREEN_STOPPED'].contains(e.code)) {
      blocked = e.code!;
      orders = const [];
      AppSounds.stop();
    }
    error = friendlyError(e);
  }

  void _read(Map<String, dynamic> d) {
    List<CartOrder> list(Object? v) => [if (v is List) for (final x in v) if (CartOrder.fromJson(x) case final o?) o];
    final shop = d['store'] is Map ? d['store'] as Map : const {};
    name = '${shop['name'] ?? ''}';
    phone = '${shop['phone'] ?? ''}';
    logo = '${shop['logoUrl'] ?? ''}';
    screenName = '${(d['screen'] as Map?)?['name'] ?? ''}';
    perms = {if (d['perms'] case final List l) for (final x in l) '$x'};
    closed = d['closed'] == true;
    state = d['state'] is Map ? Map<String, dynamic>.from(d['state'] as Map) : const {};
    orders = list(d['orders']);
    done = list(d['done']);
    error = null;
    blocked = '';
    ready = true;
    final waiting = {for (final o in of('pending')) o.id};
    if (waiting.difference(_known).isNotEmpty) muted = false;
    _known = waiting;
    _ring();
    _autoPrint();
  }

  void _ring() => prefs.ring && !muted && !_disposed && _known.isNotEmpty && setting('store.alert', true) ? AppSounds.loop('orderIn') : AppSounds.stop();

  void mute() {
    muted = true;
    _ring();
    _tell();
  }

  /// يعيد رسالة الخطأ أو null.
  Future<String?> _act(String key, Future<Map<String, dynamic>?> Function() run) async {
    if (!busy.add(key)) return null;
    _tell();
    String? fail;
    try {
      final d = await run();
      if (d != null) {
        _read(d);
      } else {
        await load();
      }
    } catch (e) {
      fail = friendlyError(e);
      if (e is ApiException && '${e.code}'.startsWith('SCREEN_')) {
        _fail(e);
      } else {
        await load();
      }
    } finally {
      busy.remove(key);
      _tell();
    }
    return fail;
  }

  Future<String?> reply(CartOrder o, OrderReply r) => _act(o.id, () async {
        if (!device) {
          await st.cart.setStatus(o.id, r.status, reason: r.reason, prep: r.prep);
          return null;
        }
        return _api.post('/api/screen/orders/${Uri.encodeComponent(o.id)}/status', {'status': r.status, 'reason': r.reason, if (r.prep != null) 'prepMinutes': r.prep});
      });

  Future<String?> setClosed(bool v) => _act('closed', () async {
        if (device) return _api.patch('/api/screen', {'closed': v});
        await _api.patch('/api/business/${Uri.encodeComponent(ownerId)}', {'closed': v});
        return null;
      });

  Future<List<Map<String, dynamic>>> items() async => _items(await _api.get('/api/screen/items'));
  Future<List<Map<String, dynamic>>> setItem(String id, bool active) async => _items(await _api.patch('/api/screen/items/${Uri.encodeComponent(id)}', {'active': active}));
  static List<Map<String, dynamic>> _items(Map<String, dynamic> d) => [if (d['items'] case final List l) for (final x in l) if (x is Map) Map<String, dynamic>.from(x)];

  Future<void> logout() async {
    try {
      await _api.post('/api/screen/logout', {});
    } catch (_) {}
    await st.setOrderScreen('');
  }

  // ── الطباعة ──
  bool get canPrint => setting('store.printOn', true);

  /// تلقائياً على طابعة الشبكة فقط: نافذة النظام تحتاج ضغطة في كل مرة.
  void _autoPrint() {
    if (!canPrint || prefs.auto == 'off' || printerAddress(prefs.host) == null) return;
    final due = [
      ...of('accepted'),
      ...of('ready'),
      if (prefs.auto == 'new') ...of('pending'),
    ].where((o) => !prefs.printed.contains(o.id) && !_failed.contains(o.id));
    for (final o in due) {
      unawaited(print(o));
    }
  }

  Future<void> print(CartOrder o) {
    // يُسجّل فوراً فلا يُطبع مرتين مع التحديث التالي.
    if (!prefs.printed.contains(o.id)) prefs.printed.add(o.id);
    _failed.remove(o.id);
    return _printing = _printing.then((_) async {
      if (_disposed) return;
      try {
        await printOrder(o, ReceiptStore(name, phone), prefs.style);
        printError = null;
      } catch (_) {
        prefs.printed.remove(o.id);
        _failed.add(o.id);
        printError = o.no > 0 ? '#${o.no}' : o.userName;
      }
      await prefs.save();
      _tell();
    });
  }

  /// ما فشلت طباعته، بعد إصلاح الطابعة.
  void retryPrint() {
    printError = null;
    for (final o in [...orders, ...done]) {
      if (_failed.contains(o.id)) unawaited(print(o));
    }
    _tell();
  }
}
