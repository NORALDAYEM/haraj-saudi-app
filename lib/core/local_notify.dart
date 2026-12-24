import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'push.dart' show PushCategory;

/// إشعارات منبثقة في شريط الجوال بنغمة حراج الخاصة وصورة.
class LocalNotify {
  LocalNotify._();
  static final LocalNotify instance = LocalNotify._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  void Function(String? payload)? onTap;

  static const _channelId = 'haraj_alerts_v1';

  /// قنوات النغمات: لكل نغمة قناة (أندرويد يربط الصوت بالقناة).
  static const tones = {'haraj': 'haraj_notify', 'chime': 'chime', 'bell': 'bell', 'pop': 'pop', 'ring': 'ring'};
  static String _channelFor(String tone) => tone == 'default'
      ? 'haraj_default_v1'
      : tone != 'haraj' && PushCategory.toneReady(tone)
          ? 'haraj_tone_${tone}_v1'
          : _channelId;

  /// اسم ملف النغمة في موارد أندرويد: المرفوعة تُدمج باسم tone_المعرّف.
  static String? rawOf(String tone) => tones[tone] ?? (PushCategory.bundledTones.contains(tone) ? 'tone_$tone' : null);

  /// [requestPermission]: طلب إذن الإشعارات فوراً (يُترك لشاشة الأذونات المخصصة إن كانت مفعّلة).
  Future<void> requestPermission() async {
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
    } catch (_) {}
  }

  Future<void> init({bool requestPermission = true}) async {
    if (_ready || kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    try {
      Future<void> start(String icon) => _plugin.initialize(
            InitializationSettings(android: AndroidInitializationSettings(icon), iOS: const DarwinInitializationSettings()),
            onDidReceiveNotificationResponse: (r) => onTap?.call(r.payload),
          );
      try {
        await start('ic_stat_haraj');
      } on PlatformException {
        // بناء محلي بلا موارد CI.
        await start('@mipmap/ic_launcher');
      }
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(const AndroidNotificationChannel(
        _channelId,
        'تنبيهات حراج',
        description: 'الرسائل والمزادات والطلبات والدعم',
        importance: Importance.high,
        sound: RawResourceAndroidNotificationSound('haraj_notify'),
        playSound: true,
        enableVibration: true,
      ));
      for (final t in tones.entries) {
        if (t.key == 'haraj') continue;
        await android?.createNotificationChannel(AndroidNotificationChannel(
          'haraj_tone_${t.key}_v1',
          'إشعارات بنغمة ${t.key}',
          description: 'الإشعارات المنبثقة من الإدارة',
          importance: Importance.high,
          sound: RawResourceAndroidNotificationSound(t.value),
          playSound: true,
        ));
      }
      for (final t in PushCategory.bundledTones) {
        await android?.createNotificationChannel(AndroidNotificationChannel(
          'haraj_tone_${t}_v1',
          'إشعارات بنغمة خاصة',
          description: 'الإشعارات المنبثقة من الإدارة',
          importance: Importance.high,
          sound: RawResourceAndroidNotificationSound('tone_$t'),
          playSound: true,
        ));
      }
      await android?.createNotificationChannel(const AndroidNotificationChannel(
        'haraj_tone_none_v1',
        'إشعارات صامتة',
        description: 'الإشعارات المنبثقة من الإدارة',
        importance: Importance.high,
        playSound: false,
        enableVibration: false,
      ));
      await android?.createNotificationChannel(const AndroidNotificationChannel(
        'haraj_default_v1',
        'إشعارات بنغمة الجهاز',
        description: 'الإشعارات المنبثقة من الإدارة',
        importance: Importance.high,
        playSound: true,
      ));
      if (requestPermission) await android?.requestNotificationsPermission();
      _ready = true;
    } catch (e) {
      debugPrint('LocalNotify init failed: $e');
    }
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _ready ? _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>() : null;

  /// هل يسمح الجوال بإشعارات التطبيق؟ (true إن تعذرت المعرفة)
  Future<bool> allowed() async {
    try {
      return await _android?.areNotificationsEnabled() ?? true;
    } catch (_) {
      return true;
    }
  }

  /// قناة لكل نوع تنبيه بصوته، ويراها المستخدم باسمها في إعدادات الجوال.
  Future<void> createChannels(List<PushCategory> categories) async {
    for (final c in categories) {
      await _android?.createNotificationChannel(AndroidNotificationChannel(
        c.channelId,
        c.label,
        importance: c.popup ? Importance.high : Importance.defaultImportance,
        playSound: c.tone != 'none',
        sound: rawOf(c.tone) == null ? null : RawResourceAndroidNotificationSound(rawOf(c.tone)),
        enableVibration: c.tone != 'none',
      ));
    }
  }

  Future<void> removeOldChannels(Set<String> keep) async {
    for (final c in await _android?.getNotificationChannels() ?? const <AndroidNotificationChannel>[]) {
      if (c.id.startsWith('push_') && !keep.contains(c.id)) await _android?.deleteNotificationChannel(c.id);
    }
  }

  /// بيانات الإشعار المحلي الذي فتح التطبيق وهو مغلق.
  Future<String?> launchPayload() async {
    if (!_ready) return null;
    try {
      final d = await _plugin.getNotificationAppLaunchDetails();
      return d?.didNotificationLaunchApp == true ? d?.notificationResponse?.payload : null;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> _download(String url) async {
    if (!url.startsWith('https://')) return null;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final b = BytesBuilder();
      await for (final chunk in res) {
        b.add(chunk);
        if (b.length > 2 * 1024 * 1024) return null;
      }
      return b.takeBytes();
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> show({
    required int id,
    required String title,
    required String body,
    String imageUrl = '',
    String largeIconUrl = '',
    String? payload,
    bool sound = true,
    String tone = 'haraj',
    Color color = const Color(0xFF059669),
    PushCategory? category,
    String ownTone = '',
    String ownColor = '',
  }) async {
    if (!_ready) return;
    if (category != null) {
      tone = category.tone;
      color = category.color;
    }
    // نغمة ولون اختارتهما الإدارة لهذا الإشعار وحده.
    final special = ownTone.isNotEmpty && PushCategory.toneReady(ownTone);
    if (special) tone = ownTone;
    final hex = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(ownColor);
    if (hex != null) color = Color(int.parse('FF${hex.group(1)}', radix: 16));
    try {
      final image = await _download(imageUrl);
      final icon = await _download(largeIconUrl);
      final style = image != null
          ? BigPictureStyleInformation(
              ByteArrayAndroidBitmap(image),
              largeIcon: icon != null ? ByteArrayAndroidBitmap(icon) : null,
              contentTitle: title,
              summaryText: body,
              hideExpandedLargeIcon: true,
            )
          : BigTextStyleInformation(body, contentTitle: title);
      if (category != null) await createChannels([category]);
      await _plugin.show(
        id,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            special ? _channelFor(tone) : category?.channelId ?? _channelFor(tone),
            category?.label ?? (tone == 'haraj' ? 'تنبيهات حراج' : 'إشعارات بنغمة $tone'),
            channelDescription: 'الرسائل والمزادات والطلبات والدعم',
            importance: category?.popup == false ? Importance.defaultImportance : Importance.high,
            priority: category?.popup == false ? Priority.defaultPriority : Priority.high,
            playSound: sound && tone != 'none',
            sound: tone == 'default' || tone == 'none' ? null : RawResourceAndroidNotificationSound(rawOf(tone) ?? 'haraj_notify'),
            color: color,
            colorized: false,
            largeIcon: icon != null ? ByteArrayAndroidBitmap(icon) : null,
            styleInformation: style,
            category: AndroidNotificationCategory.message,
            ticker: title,
          ),
          iOS: const DarwinNotificationDetails(presentSound: true),
        ),
        payload: payload,
      );
    } catch (e) {
      debugPrint('LocalNotify show failed: $e');
    }
  }
}
