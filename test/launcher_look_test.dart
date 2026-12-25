import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/launcher_look.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('يطلب من النظام الشكل الذي اختارته الإدارة، ولا شيء قبل رد الخادم', () async {
    final calls = <Object?>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(LauncherLook.channel, (c) async {
      calls.add(c.arguments);
      return true;
    });
    LauncherLook.supported = true;
    LauncherLook.wanted = LauncherLook.parse(null);
    await LauncherLook.apply();
    expect(calls, isEmpty);
    LauncherLook.wanted = LauncherLook.parse({'slot': 2, 'rev': 'rabc'});
    // رد خادم أقدم بلا الخانة لا يغيّر ما قبله.
    LauncherLook.wanted = LauncherLook.parse(null);
    await LauncherLook.apply();
    expect(calls, [{'slot': 2, 'rev': 'rabc'}]);
  });

  test('عدد المداخل واحد في الخادم والبناء والتطبيق', () {
    final kt = File('branding/user/kotlin/MainActivity.kt').readAsStringSync();
    final py = File('.github/scripts/app_identity.py').readAsStringSync();
    final js = File('backend/admin_v3.js').readAsStringSync();
    final n = int.parse(RegExp(r'LOOK_SLOTS = (\d+)').firstMatch(js)!.group(1)!);
    expect(kt, contains('slots = 1..$n'));
    expect(py, contains('range(1, ${n + 1})'));
  });
}
