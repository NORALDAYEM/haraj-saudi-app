import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// أصوات الأحداث داخل التطبيق (إرسال رسالة، نشر إعلان...) كما تختارها الإدارة من قسم «الصوتيات».
class AppSounds {
  AppSounds._();
  static const assets = {'haraj': 'sounds/haraj_notify.wav', 'chime': 'sounds/chime.wav', 'bell': 'sounds/bell.wav', 'pop': 'sounds/pop.wav', 'ring': 'sounds/ring.wav'};

  static Map<String, (String tone, String url, double volume)> _events = const {};
  static AudioPlayer? _player;

  /// يُستبدل في الاختبارات.
  @visibleForTesting
  static void Function(String event)? probe;

  static void configure(Object? raw) {
    final list = raw is Map ? raw['events'] : null;
    if (list is! List) return;
    _events = {
      for (final e in list)
        if (e is Map) '${e['id']}': ('${e['tone'] ?? 'none'}', '${e['url'] ?? ''}', ((e['volume'] as num?)?.toDouble() ?? 0.8).clamp(0.0, 1.0)),
    };
  }

  static void play(String event) {
    final e = _events[event];
    if (e == null || e.$1 == 'none') return;
    probe?.call(event);
    unawaited(_run(e.$1, e.$2, e.$3));
  }

  static AudioPlayer? _ringer;
  static String _ringing = '';

  /// نغمة متكررة حتى [stop]: طلب جديد ينتظر الرد.
  static void loop(String event) {
    final e = _events[event];
    if (e == null || e.$1 == 'none' || _ringing == event) return;
    _ringing = event;
    probe?.call(event);
    unawaited(_loop(event, e.$1, e.$2, e.$3));
  }

  static Future<void> _loop(String event, String tone, String url, double volume) async {
    final asset = assets[tone];
    if (asset == null && !url.startsWith('https://')) return;
    try {
      final p = _ringer ??= AudioPlayer();
      await p.setReleaseMode(ReleaseMode.loop);
      await p.setVolume(volume);
      // أُوقفت أثناء التجهيز.
      if (_ringing != event) return;
      await p.play(asset != null ? AssetSource(asset) : UrlSource(url));
      if (_ringing != event) await p.stop();
    } catch (_) {}
  }

  static void stop() {
    if (_ringing.isEmpty) return;
    _ringing = '';
    unawaited(_ringer?.stop().catchError((_) {}));
  }

  static Future<void> _run(String tone, String url, double volume) async {
    final asset = assets[tone];
    if (asset == null && !url.startsWith('https://')) return;
    try {
      final p = _player ??= AudioPlayer();
      await p.setVolume(volume);
      await p.play(asset != null ? AssetSource(asset) : UrlSource(url));
    } catch (_) {
      // صوت مساعد: فشله لا يهم المستخدم.
    }
  }
}
