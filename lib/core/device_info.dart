import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';

const appVersion = '1.0.0';

/// نوع الجهاز ونظامه لإظهاره في لوحة الإدارة.
Map<String, String>? _cached;

Future<Map<String, String>> readDeviceInfo() async {
  final c = _cached;
  if (c != null) return c;
  final info = await _read();
  _cached = info;
  return info;
}

Future<Map<String, String>> _read() async {
  try {
    if (kIsWeb) return {'platform': 'web', 'appVersion': appVersion};
    final plugin = DeviceInfoPlugin();
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        final a = await plugin.androidInfo;
        return {
          'platform': 'android',
          'brand': a.manufacturer,
          'model': a.model,
          'osVersion': 'Android ${a.version.release}',
          'appVersion': appVersion,
        };
      case TargetPlatform.iOS:
        final i = await plugin.iosInfo;
        return {
          'platform': 'ios',
          'brand': 'Apple',
          'model': i.utsname.machine,
          'osVersion': '${i.systemName} ${i.systemVersion}',
          'appVersion': appVersion,
        };
      default:
        return {'platform': defaultTargetPlatform.name, 'appVersion': appVersion};
    }
  } catch (_) {
    return {'platform': defaultTargetPlatform.name, 'appVersion': appVersion};
  }
}
