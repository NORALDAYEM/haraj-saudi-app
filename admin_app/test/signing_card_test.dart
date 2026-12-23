import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/pages/signing_card.dart';
import 'package:haraj_admin/session.dart';
import 'package:haraj_admin/ui.dart';

void main() {
  final puts = <Map<String, dynamic>>[];
  var state = <String, dynamic>{};
  final shot = GlobalKey();

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pump(WidgetTester t, {double width = 360, double scale = 1}) async {
    puts.clear();
    AdminApi.testTransport = (method, path, body) async {
      if (method == 'GET') return (200, jsonEncode(state));
      puts.add(jsonDecode(jsonEncode(body)) as Map<String, dynamic>);
      return (200, '{"ok":true}');
    };
    t.view.physicalSize = Size(width, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      final font = File('../assets/fonts/Tajawal-Regular.ttf').readAsBytes().then((b) => ByteData.sublistView(b));
      await (FontLoader('Tajawal')..addFont(font)).load();
    });
    final session = AdminSession(defaultBaseUrl: 'https://fixture.test')
      ..api.token = 'fixture-token'
      ..profile = const AdminProfile(username: 'fixture', role: 'owner', roleLabel: '', permissions: []);
    await t.pumpWidget(RepaintBoundary(
      key: shot,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAdminTheme(),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
          child: Directionality(textDirection: TextDirection.rtl, child: child!),
        ),
        home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: SigningCard(session: session))),
      ),
    ));
    await settle(t);
  }

  Map<String, dynamic> configured(bool set) => {
        'ok': true,
        'configured': true,
        'keystore': {'set': set},
        'password': {'set': set},
      };

  testWidgets('بلا مفتاح GitHub تبقى الخانتان مقفلتين مع سبب واضح', (t) async {
    state = {'ok': true, 'configured': false};
    await pump(t, width: 320, scale: 1.3);
    expect(t.takeException(), isNull);
    expect(find.textContaining('أضف مفتاح GitHub'), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField).first).enabled, isFalse);
  });

  testWidgets('الاستبدال يحتاج تأكيداً ثم يُرسل للخادم وتُفرغ الخانتان', (t) async {
    state = configured(true);
    await pump(t);
    final dir = Platform.environment['UI_SHOTS'] ?? '';
    if (dir.isNotEmpty) {
      await t.runAsync(() async {
        final img = await (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        File('$dir/signing.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }
    await t.enterText(find.byType(TextField).first, 'QUJD');
    await t.enterText(find.byType(TextField).last, 'test-pass');
    await t.tap(find.text('فحص المفتاح وحفظه'));
    await settle(t);
    expect(puts, isEmpty);
    await t.tap(find.text('استبدال'));
    await settle(t);
    expect(puts.single, {'keystore': 'QUJD', 'password': 'test-pass', 'replace': true});
    expect(find.text('QUJD'), findsNothing);
    await t.pump(const Duration(seconds: 6));
  });
}
