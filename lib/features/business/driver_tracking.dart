import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/live_tracker.dart';
import '../../core/location_service.dart';
import '../../core/remote_control.dart';
import '../../core/ui_text.dart' show uiText;
import '../../main.dart';

/// الموقع المباشر للسائق والمندوب: يعمل ما دام متصلاً أو لديه طلب جارٍ، ولو خرج من صفحة الأعمال.
/// يتوقف وحده حين يخبره الخادم أنه غير متصل وبلا طلبات جارية.
class DriverTracking extends ChangeNotifier {
  final HarajState st;
  DriverTracking(this.st);

  final LiveTracker _tracker = LiveTracker();
  Timer? _beat;
  DateTime? lastSent;
  LocationException? problem;

  int get _every => setting('client.driverSendSec', 10);
  bool get running => _tracker.running;

  /// يصل الموقع إلى الخادم فعلاً، وليس التتبع مفتوحاً فقط.
  bool get live => running && _sentWithin(_every * 2 + 60);
  bool _sentWithin(int sec) => lastSent != null && DateTime.now().difference(lastSent!).inSeconds < sec;

  /// يبدأ دون سؤال المستخدم: عند فتح التطبيق أو صفحة الأعمال والإذن ممنوح من قبل.
  Future<void> resume() async {
    if (running || st.previewFocus != null) return;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw const LocationException(LocationFailure.serviceDisabled);
      final p = await Geolocator.checkPermission();
      if (p != LocationPermission.always && p != LocationPermission.whileInUse) throw const LocationException(LocationFailure.denied);
      await open();
    } on LocationException catch (e) {
      _fail(e);
    } catch (_) {
      _fail(const LocationException(LocationFailure.unavailable));
    }
  }

  /// يطلب الموقع إن لزم ويرسله الآن، ويرمي سبب التعذر. يُستدعى قبل قبول الطلب وبدء التوصيل.
  Future<void> ensure() async {
    if (live) return;
    try {
      final at = await st.captureLocation();
      await _post(at.latitude, at.longitude);
    } on LocationException catch (e) {
      _fail(e);
      rethrow;
    }
    await open();
  }

  /// وصل الخادم موقع من طلب آخر (تشغيل الاتصال).
  void sentNow() {
    lastSent = DateTime.now();
    problem = null;
    notifyListeners();
  }

  Future<void> open() async {
    if (running) return;
    // مصدر الموقع في الجهاز واحد، فهذا التتبع يغذي مشاركة الموقع الشخصية أيضاً.
    await st.pauseOwnTracker();
    await _tracker.start(
      _onPosition,
      onError: (e) => _fail(LocationException(e is LocationServiceDisabledException ? LocationFailure.serviceDisabled : LocationFailure.unavailable)),
      // السيارة الواقفة ترسل موقعها أيضاً، وإلا بدا موقعها منقطعاً.
      everySec: _every,
      distance: 0,
      title: uiText('موقعك المباشر يعمل'),
      text: uiText('يراك العميل أثناء توصيل طلبه فقط. يتوقف عند إنهاء الطلب وقطع الاتصال.'),
    );
    _beat?.cancel();
    _beat = Timer.periodic(const Duration(seconds: 45), (_) => _check());
    notifyListeners();
  }

  void _onPosition(Position at) {
    problem = null;
    st.feedOwnTracker(at);
    if (_sentWithin(_every - 1)) return;
    unawaited(_post(at.latitude, at.longitude, speed: at.speed, heading: at.heading).catchError((_) {}));
  }

  /// صمت الجهاز: نقرأ الموقع من جديد بدل إعادة إرسال موقع قديم على أنه حديث.
  Future<void> _check() async {
    if (_sentWithin(45)) return;
    try {
      _onPosition(await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(timeLimit: Duration(seconds: 20))));
    } on LocationServiceDisabledException {
      _fail(const LocationException(LocationFailure.serviceDisabled));
    } catch (_) {
      _fail(const LocationException(LocationFailure.unavailable));
    }
  }

  Future<void> _post(double lat, double lng, {double? speed, double? heading}) async {
    final d = await st.api.post('/api/partner/online', {
      'lat': lat,
      'lng': lng,
      if (speed != null && speed >= 0) 'speed': speed,
      if (heading != null && heading >= 0) 'heading': heading,
    });
    sentNow();
    if (d['offer'] != null) unawaited(st.alerts.offered('${d['offer']}'));
    if (running && d['online'] == false && d['activeTrips'] == 0) await stop();
  }

  void _fail(LocationException e) {
    problem = e;
    notifyListeners();
  }

  Future<void> stop() async {
    _beat?.cancel();
    _beat = null;
    if (!running) return;
    await _tracker.stop();
    notifyListeners();
    await st.resumeLiveTrackingIfEnabled();
  }
}
