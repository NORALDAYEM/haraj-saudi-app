import 'package:flutter/foundation.dart';
import '../../main.dart';
import 'store_manager.dart' show StoreData;

/// بيانات حساب الجهة في «حساب الأعمال» من السيرفر.
class PartnerState extends ChangeNotifier {
  final HarajState st;
  PartnerState(this.st);

  Map<String, dynamic>? partner;
  Map<String, dynamic> types = const {};
  Map<String, dynamic> config = const {};
  List<Map<String, dynamic>> available = const [];
  List<Map<String, dynamic>> mine = const [];
  List<Map<String, dynamic>> storeListings = const [];
  bool storeLoaded = false;
  String? storeError;
  int acceptFee = 0;
  // نموذج العمولة: الدفع كاش من العميل، وعمولة التطبيق مستحقات على السائق.
  double dues = 0;
  double maxDues = 0;
  bool duesBlocked = false;
  double commissionPercent = 0;
  int counterLimitPercent = 20;
  int dispatchTimeoutSec = 45;
  bool loaded = false;
  String? error;
  Set<String> _seenJobs = {};
  bool _firstJobsLoad = true;

  String get status => partner?['status']?.toString() ?? 'none';
  String get type => partner?['type']?.toString() ?? '';
  bool get isDriver => type == 'driver';
  bool get approved => status == 'approved';
  bool get online => partner?['online'] == true;
  List<String> get sections => [for (final s in (partner?['sections'] as List? ?? const [])) s.toString()];

  static List<Map<String, dynamic>> _maps(Object? v) =>
      v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];

  // العمليات الجارية: تعطّل أزرارها حتى يرد السيرفر فلا تُرسل مرتين.
  final Set<String> _running = {};
  bool busy(String key) => _running.contains(key);
  bool begin(String key) {
    if (!_running.add(key)) return false;
    notifyListeners();
    return true;
  }

  void end(String key) {
    _running.remove(key);
    notifyListeners();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  // قد يصل رد السيرفر بعد إغلاق الشاشة.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  Future<void> load() async {
    try {
      final t = await st.api.get('/api/partner/types');
      types = t['types'] is Map ? Map<String, dynamic>.from(t['types'] as Map) : const {};
      final d = await st.api.get('/api/partner/me');
      partner = d['partner'] is Map ? Map<String, dynamic>.from(d['partner'] as Map) : null;
      config = d['config'] is Map ? Map<String, dynamic>.from(d['config'] as Map) : const {};
      final b = (d['balance'] as num?)?.toInt();
      if (b != null) st.goldCoins = b;
      error = null;
    } catch (e) {
      error = friendlyError(e);
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> apply({
    required String type,
    required String businessName,
    required String city,
    required String description,
    required Map<String, String> docs,
    Map<String, String>? vehicle,
  }) async {
    final d = await st.api.post('/api/partner/apply', {
      'type': type,
      'businessName': businessName,
      'city': city,
      'description': description,
      'docs': docs,
      if (vehicle != null) 'vehicle': vehicle,
    });
    partner = Map<String, dynamic>.from(d['partner'] as Map);
    notifyListeners();
  }

  Future<void> updateProfile(Map<String, dynamic> body) async {
    final d = await st.api.patch('/api/partner/me', body);
    partner = Map<String, dynamic>.from(d['partner'] as Map);
    notifyListeners();
  }

  // ── السائق ──
  bool locationRequired = true;
  bool get hasActiveTrip => mine.any((j) => j['status'] == 'assigned' || j['status'] == 'onTheWay');

  /// يحتاج العميل أو الخادم موقعه الآن.
  bool get needsLocation => online || hasActiveTrip;

  Future<void> setOnline(bool on) async {
    double? lat;
    double? lng;
    if (on) {
      try {
        final loc = await st.captureLocation();
        lat = loc.latitude;
        lng = loc.longitude;
      } catch (_) {
        if (locationRequired) rethrow;
      }
    }
    await st.api.post('/api/partner/online', {'online': on, if (lat != null) 'lat': lat, if (lng != null) 'lng': lng});
    partner = {...?partner, 'online': on};
    notifyListeners();
    if (lat != null) {
      st.driver.sentNow();
      await st.driver.open();
    } else if (!on && !hasActiveTrip) {
      await st.driver.stop();
    }
  }

  /// يعيد عدد الطلبات الجديدة منذ آخر تحديث.
  Future<int> loadJobs() async {
    final d = await st.api.get('/api/partner/jobs');
    available = _maps(d['available']);
    mine = _maps(d['mine']);
    acceptFee = (d['acceptFee'] as num?)?.toInt() ?? 0;
    dues = (d['dues'] as num?)?.toDouble() ?? 0;
    maxDues = (d['maxDues'] as num?)?.toDouble() ?? 0;
    duesBlocked = d['duesBlocked'] == true;
    commissionPercent = (d['commissionPercent'] as num?)?.toDouble() ?? 0;
    counterLimitPercent = (d['counterLimitPercent'] as num?)?.toInt() ?? 20;
    locationRequired = d['locationRequired'] != false;
    dispatchTimeoutSec = (d['dispatchTimeoutSec'] as num?)?.toInt() ?? 45;
    final b = (d['balance'] as num?)?.toInt();
    if (b != null) st.goldCoins = b;
    final ids = {for (final j in available) j['id'].toString()};
    final fresh = _firstJobsLoad ? 0 : ids.difference(_seenJobs).length;
    _seenJobs = ids;
    _firstJobsLoad = false;
    notifyListeners();
    return fresh;
  }

  Future<void> accept(String id) async {
    if (locationRequired) await st.driver.ensure();
    final d = await st.api.post('/api/partner/jobs/${Uri.encodeComponent(id)}/accept', {});
    final b = (d['balance'] as num?)?.toInt();
    if (b != null) st.goldCoins = b;
    await loadJobs();
  }

  Future<void> offer(String id, int price) async {
    if (locationRequired) await st.driver.ensure();
    await st.api.post('/api/partner/jobs/${Uri.encodeComponent(id)}/offer', {'price': price});
    await loadJobs();
  }

  /// سجل مستحقات التطبيق (العمولات والسداد).
  Future<Map<String, dynamic>> loadDues() => st.api.get('/api/partner/dues');

  /// الطلب المعروض عليّ الآن تحديداً (أنا الأقرب) إن وُجد.
  Map<String, dynamic>? get offeredToMe {
    for (final j in available) {
      if (j['offeredToMe'] == true && j['awaitingCustomer'] != true) return j;
    }
    return null;
  }

  Future<void> reject(String id) async {
    await st.api.post('/api/partner/jobs/${Uri.encodeComponent(id)}/reject', {});
    await loadJobs();
  }

  Future<void> setJobStatus(String id, String status, {String? code, List<String> photos = const [], Map<String, dynamic>? receipt}) async {
    if (locationRequired && status == 'onTheWay') await st.driver.ensure();
    await st.api.post('/api/partner/jobs/${Uri.encodeComponent(id)}/status', {
      'status': status,
      if (code != null) 'code': code,
      if (photos.isNotEmpty) 'photos': photos,
      if (receipt != null) 'receipt': receipt,
    });
    await loadJobs();
  }

  /// فاتورة المتجر بعد الاستلام: إضافة أو تصحيح.
  Future<void> setReceipt(String id, Map<String, dynamic> receipt) async {
    await st.api.post('/api/partner/jobs/${Uri.encodeComponent(id)}/receipt', receipt);
    await loadJobs();
  }

  // ── المتجر ──
  /// أقسام المتجر وحدوده وسعر النشر، لنموذج إضافة صنف.
  StoreData? store;

  Future<void> loadStore() async {
    final uid = partner?['userId']?.toString();
    if (uid == null) return;
    try {
      store = StoreData(await st.api.get('/api/business/${Uri.encodeComponent(uid)}'));
      final d = await st.api.get('/api/stores/${Uri.encodeComponent(uid)}');
      storeListings = _maps(d['listings']);
      storeError = null;
    } catch (e) {
      storeError = friendlyError(e);
    }
    storeLoaded = true;
    notifyListeners();
  }
}
