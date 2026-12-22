import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// إشعارات منبثقة في شريط الجوال بنغمة حراج الخاصة وصورة.
class LocalNotify {
  LocalNotify._();
  static final LocalNotify instance = LocalNotify._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  void Function(String? payload)? onTap;

  static const _channelId = 'haraj_alerts_v1';

  /// قنوات النغمات: لكل نغمة قناة (أندرويد يربط الصوت بالقناة).
  static const tones = {'haraj': 'haraj_notify', 'chime': 'chime', 'bell': 'bell', 'pop': 'pop'};
  static String _channelFor(String tone) => tone == 'default' ? 'haraj_default_v1' : tones.containsKey(tone) ? 'haraj_tone_${tone}_v1' : _channelId;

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
      await _plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(),
        ),
        onDidReceiveNotificationResponse: (r) => onTap?.call(r.payload),
      );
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
  }) async {
    if (!_ready) return;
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
      await _plugin.show(
        id,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            tone == 'haraj' ? _channelId : _channelFor(tone),
            tone == 'haraj' ? 'تنبيهات حراج' : 'إشعارات بنغمة $tone',
            channelDescription: 'الرسائل والمزادات والطلبات والدعم',
            importance: Importance.high,
            priority: Priority.high,
            playSound: sound && tone != 'none',
            sound: tone == 'default' || tone == 'none' ? null : RawResourceAndroidNotificationSound(tones[tone] ?? 'haraj_notify'),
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
