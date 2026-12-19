import 'package:flutter/foundation.dart';
import 'package:haraj_saudi_app/main.dart';

/// بيانات حساب الجهة في «حراج أعمال» من السيرفر.
class PartnerState extends ChangeNotifier {
  final HarajState st;
  PartnerState(this.st);

  Map<String, dynamic>? partner;
  Map<String, dynamic> types = const {};
  Map<String, dynamic> config = const {};
  List<Map<String, dynamic>> available = const [];
  List<Map<String, dynamic>> mine = const [];
  List<Map<String, dynamic>> storeListings = const [];
  int acceptFee = 0;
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
  Future<void> setOnline(bool on) async {
    double? lat;
    double? lng;
    if (on) {
      final loc = await st.captureLocation();
      lat = loc.latitude;
      lng = loc.longitude;
    }
    await st.api.post('/api/partner/online', {'online': on, if (lat != null) 'lat': lat, if (lng != null) 'lng': lng});
    partner = {...?partner, 'online': on};
    notifyListeners();
  }

  Future<void> sendLocation(double lat, double lng, {double? speed, double? heading}) async {
    try {
      await st.api.post('/api/partner/online', {
        'lat': lat,
        'lng': lng,
        if (speed != null) 'speed': speed,
        if (heading != null) 'heading': heading,
      });
    } catch (_) {}
  }

  /// يعيد عدد الطلبات الجديدة منذ آخر تحديث.
  Future<int> loadJobs() async {
    final d = await st.api.get('/api/partner/jobs');
    available = _maps(d['available']);
    mine = _maps(d['mine']);
    acceptFee = (d['acceptFee'] as num?)?.toInt() ?? 0;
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
    final d = await st.api.post('/api/partner/jobs/${Uri.encodeComponent(id)}/accept', {});
    final b = (d['balance'] as num?)?.toInt();
    if (b != null) st.goldCoins = b;
    await loadJobs();
  }

  Future<void> offer(String id, int price) async {
    await st.api.post('/api/partner/jobs/${Uri.encodeComponent(id)}/offer', {'price': price});
    await loadJobs();
  }

  Future<void> reject(String id) async {
    await st.api.post('/api/partner/jobs/${Uri.encodeComponent(id)}/reject', {});
    await loadJobs();
  }

  Future<void> setJobStatus(String id, String status) async {
    await st.api.post('/api/partner/jobs/${Uri.encodeComponent(id)}/status', {'status': status});
    await loadJobs();
  }

  // ── المتجر ──
  Future<void> loadStore() async {
    final uid = partner?['userId']?.toString();
    if (uid == null) return;
    try {
      final d = await st.api.get('/api/stores/${Uri.encodeComponent(uid)}');
      storeListings = _maps(d['listings']);
    } catch (_) {
      storeListings = const [];
    }
    notifyListeners();
  }
}
