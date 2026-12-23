import 'dart:async';
import 'dart:io';
import 'dart:ui' show Color;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'local_notify.dart';

/// نوع تنبيه كما تضبطه الإدارة: صوته ولونه وصورته وظهوره.
class PushCategory {
  final String id;
  final String label;
  final bool enabled;
  final String tone;
  final Color color;
  final bool popup;
  const PushCategory({required this.id, required this.label, required this.enabled, required this.tone, required this.color, required this.popup});

  static PushCategory? fromJson(Object? raw) {
    if (raw is! Map || !RegExp(r'^[a-z]{2,20}$').hasMatch('${raw['id']}')) return null;
    final hex = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch('${raw['color']}');
    return PushCategory(
      id: '${raw['id']}',
      label: '${raw['label'] ?? 'تنبيهات حراج'}',
      enabled: raw['enabled'] != false,
      tone: playable('${raw['tone'] ?? 'haraj'}'),
      color: Color(hex == null ? 0xFF059669 : int.parse('FF${hex.group(1)}', radix: 16)),
      popup: raw['popup'] != false,
    );
  }

  static List<PushCategory> listFrom(Object? raw) =>
      raw is List ? raw.map(fromJson).whereType<PushCategory>().toList() : const [];

  /// نغمات رفعتها الإدارة ودُمجت في هذه النسخة وقت البناء. ما ليس فيها يُعزف بنغمة حراج حتى التحديث.
  static final Set<String> bundledTones = {
    for (final t in const String.fromEnvironment('PUSH_TONES').split(','))
      if (RegExp(r'^c[0-9a-f]{8}$').hasMatch(t)) t,
  };
  static bool toneReady(String t) => LocalNotify.tones.containsKey(t) || t == 'default' || t == 'none' || bundledTones.contains(t);
  static String playable(String t) => toneReady(t) ? t : 'haraj';

  /// أندرويد يثبّت الصوت والأهمية عند إنشاء القناة، فتغييرهما من الإدارة يعني قناة جديدة.
  String get channelId => 'push_${id}_${tone}_${popup ? 'h' : 'd'}';
}

/// اختيارات المستخدم لإشعاراته (محفوظة في حسابه على الخادم).
class PushPrefs {
  final Set<String> muted;
  final bool hideText;
  const PushPrefs({this.muted = const {}, this.hideText = false});

  factory PushPrefs.fromJson(Object? raw) => raw is Map
      ? PushPrefs(muted: {if (raw['muted'] is List) for (final m in raw['muted'] as List) '$m'}, hideText: raw['hideText'] == true)
      : const PushPrefs();
}

/// إشعارات Firebase: تصل لشاشة الجوال والتطبيق مغلق.
/// إن لم تُربط Firebase بعد، أو لم تتوفر خدمات Google على الجوال، يبقى التنبيه المحلي أثناء تشغيل التطبيق.
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  bool _firebase = false;
  bool _serverActive = false;
  bool _syncing = false;
  String? _token;
  String _registered = '';

  /// سبب عدم تسجيل هذا الجوال، يظهر للمستخدم في إعدادات الإشعارات. فارغ: لا مشكلة.
  String problem = '';
  DateTime? _registeredAt;
  PushPrefs prefs = const PushPrefs();
  List<PushCategory> categories = const [];

  /// المحادثة المفتوحة الآن: رسائلها تظهر أمام المستخدم فلا ننبهه بها.
  String? openThreadId;

  void Function(String kind, String ref)? onOpen;
  void Function()? onReceived;
  void Function()? _onTokenChanged;

  bool get registered => _registered.isNotEmpty;

  /// الإشعارات تصل من Firebase، فلا يكررها التطبيق محلياً.
  bool get active => _serverActive && _registered.isNotEmpty;

  PushCategory? category(String id) {
    for (final c in categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  Future<void> start({required void Function(String kind, String ref) onOpen, required void Function() onReceived, required void Function() onTokenChanged}) async {
    this.onOpen = onOpen;
    this.onReceived = onReceived;
    _onTokenChanged = onTokenChanged;
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await Firebase.initializeApp();
      _firebase = true;
    } catch (e) {
      debugPrint('Push is not configured in this build: $e');
      problem = 'هذه النسخة غير مربوطة بخدمة الإشعارات. ثبّت آخر إصدار.';
      return;
    }
    FirebaseMessaging.onMessage.listen(_onForeground);
    FirebaseMessaging.onMessageOpenedApp.listen(_open);
    FirebaseMessaging.instance.onTokenRefresh.listen((t) {
      _token = t;
      _onTokenChanged?.call();
    });
    onTokenChanged();
    // التطبيق كان مغلقاً وفُتح بالضغط على إشعار.
    final first = await FirebaseMessaging.instance.getInitialMessage();
    if (first != null) _open(first);
  }

  void _open(RemoteMessage m) => onOpen?.call('${m.data['kind'] ?? ''}', '${m.data['ref'] ?? ''}');

  Future<void> _onForeground(RemoteMessage m) async {
    onReceived?.call();
    final kind = '${m.data['kind'] ?? ''}';
    final ref = '${m.data['ref'] ?? ''}';
    if (kind == 'chat' && ref.isNotEmpty && ref == openThreadId) return;
    final n = m.notification;
    if (n == null) return;
    await LocalNotify.instance.show(
      id: (ref.isEmpty ? '${m.data['id']}' : '$kind:$ref').hashCode & 0x7fffffff,
      title: n.title ?? '',
      body: n.body ?? '',
      imageUrl: n.android?.imageUrl ?? '',
      payload: '$kind|$ref',
      category: category('${m.data['category']}'),
      ownTone: '${m.data['tone'] ?? ''}',
      ownColor: '${m.data['color'] ?? ''}',
    );
  }

  /// يسجل هذا الجوال لحساب الجلسة الحالية، ويجهّز قناة لكل نوع بصوته. آمن للاستدعاء المتكرر.
  Future<void> sync(ApiClient api, String userId) async {
    if (!_firebase || _syncing || userId.isEmpty) return;
    _syncing = true;
    try {
      final token = _token ??= await FirebaseMessaging.instance.getToken();
      if (token == null) {
        problem = 'لم تعطِ خدمات Google رمزاً لهذا الجوال. تأكد من الإنترنت وتحديث خدمات Google Play.';
        return;
      }
      // الخادم يعرف أن الجوال مسجل لكن إشعاراته مقفلة، فتراه الإدارة بدل «تم الإرسال».
      final allowed = await LocalNotify.instance.allowed();
      final channels = {for (final c in categories) c.id: c.channelId};
      final key = '$userId|$token|${channels.values.join(',')}|$allowed';
      final at = _registeredAt;
      if (key == _registered && at != null && DateTime.now().difference(at) < const Duration(hours: 6)) return;
      await LocalNotify.instance.createChannels(categories);
      apply(await api.post('/api/me/push/device', {'token': token, 'channels': channels, 'tones': ['none', ...PushCategory.bundledTones], 'allowed': allowed}));
      _registered = key;
      _registeredAt = DateTime.now();
      problem = '';
      // القنوات القديمة تُحذف بعد أن يعرف الخادم الجديدة، حتى لا يصل إشعار لقناة محذوفة.
      if (channels.isNotEmpty) await LocalNotify.instance.removeOldChannels(channels.values.toSet());
    } catch (e) {
      // يُعاد في المزامنة القادمة، ويبقى التنبيه المحلي حتى ينجح.
      debugPrint('Push registration failed: $e');
      problem = e is ApiException ? friendlyError(e) : 'تعذر تسجيل الجوال في خدمة الإشعارات. تأكد من الإنترنت وتحديث خدمات Google Play.';
    } finally {
      _syncing = false;
    }
  }

  /// رد مسارات `/api/me/push`.
  void apply(Map<String, dynamic> data) {
    _serverActive = data['active'] == true;
    prefs = PushPrefs.fromJson(data['prefs']);
    final next = PushCategory.listFrom(data['categories']);
    if (next.isNotEmpty) categories = next;
  }

  /// من `/api/config`: يعيد true إن تغيّر ما يستدعي إعادة التسجيل.
  bool applyConfig(Object? raw) {
    if (raw is! Map) return false;
    _serverActive = raw['active'] == true;
    final next = PushCategory.listFrom(raw['categories']);
    if (next.isEmpty) return false;
    String sign(List<PushCategory> l) => l.map((c) => c.channelId).join(',');
    final changed = sign(next) != sign(categories);
    categories = next;
    return changed;
  }

  /// عند الخروج: هذا الجوال لا يستقبل إشعارات الحساب بعد الآن.
  Future<void> detach(ApiClient api) async {
    final token = _token;
    _registered = '';
    prefs = const PushPrefs();
    openThreadId = null;
    if (token == null) return;
    try {
      await api.post('/api/me/push/device/remove', {'token': token});
    } catch (_) {
      // بلا اتصال: إبطال الرمز نفسه يوقف وصول إشعارات الحساب السابق.
      try {
        await FirebaseMessaging.instance.deleteToken();
        _token = null;
      } catch (_) {}
    }
  }
}
