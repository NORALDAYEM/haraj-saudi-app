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

  Future<void> init() async {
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
      await android?.requestNotificationsPermission();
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
            _channelId,
            'تنبيهات حراج',
            channelDescription: 'الرسائل والمزادات والطلبات والدعم',
            importance: Importance.high,
            priority: Priority.high,
            playSound: sound,
            sound: const RawResourceAndroidNotificationSound('haraj_notify'),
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
