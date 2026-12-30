import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/pages/ids.dart';
import 'package:haraj_admin/session.dart';
import 'package:haraj_admin/ui.dart';

/// صفحة الأرقام المميزة: الشعارات والأرقام المحجوزة للإداريين.
final _data = {
  'tiers': [
    for (final (id, label, price) in const [('legend', 'أسطوري', 30000), ('royal', 'ملكي', 12000), ('diamond', 'ماسي', 5000), ('gold', 'ذهبي', 2000), ('silver', 'فضي', 800), ('custom', 'خاص', 300)])
      {'id': id, 'label': label, 'price': price, 'durationDays': 0, 'active': true, 'available': 1240}
  ],
  'emblems': [
    for (final (id, label, from) in const [('silver', 'فضي', 500), ('gold', 'ذهبي', 2500), ('diamond', 'ماسي', 8000), ('royal', 'ملكي', 20000), ('legend', 'أسطوري', 50000)]) {'id': id, 'label': label, 'from': from}
  ],
  'roles': const [],
  'reserved': ['65656'],
  'adminNumbers': [
    for (final n in ['1', '7', '77', '777', '7777', '55555', '777777']) {'id': n, 'tier': 'legend', 'why': 'top', 'holder': n == '1' ? 'مدير التطبيق عبدالرحمن' : ''},
    {'id': '65656', 'tier': 'royal', 'why': 'manual', 'holder': ''},
  ],
  'owners': [{'id': '90000', 'userId': 'u1', 'name': 'سالم المطيري', 'emblem': 'royal', 'tier': 'legend', 'price': 30000, 'since': '2026-12-20T10:00:00Z'}],
  'sales': const [],
  'revenue': 30000,
  'totalPatterns': 24000,
};

AdminSession _session([List<String>? perms]) => AdminSession(defaultBaseUrl: 'https://fixture.test')
  ..api.token = 'fixture-token'
  ..profile = AdminProfile(username: 'fixture', role: perms == null ? 'owner' : 'custom', roleLabel: '', permissions: perms ?? const []);

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

final _shot = GlobalKey();
Future<void> _pump(WidgetTester t, Widget page, {double width = 412, double scale = 1, double height = 1500, String? name}) async {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(RepaintBoundary(
    key: _shot,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAdminTheme(),
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: Directionality(textDirection: TextDirection.rtl, child: child!)),
      home: Scaffold(body: page),
    ),
  ));
  await _settle(t);
  final dir = Platform.environment['UI_SHOTS'];
  if (dir == null || name == null) return;
  await t.runAsync(() async {
    final image = await (_shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    final font = File('../assets/fonts/Tajawal-Regular.ttf').readAsBytes().then((b) => ByteData.sublistView(b));
    await (FontLoader('Tajawal')..addFont(font)).load();
    final icons = File('${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) await (FontLoader('MaterialIcons')..addFont(icons.readAsBytes().then((b) => ByteData.sublistView(b)))).load();
  });
  setUp(() => AdminApi.testTransport = (method, path, body) async => (200, jsonEncode(_data)));

  testWidgets('الشعارات والمحجوز بلا تداخل، والضغط على رقم متاح يعبئ خانة المنح', (t) async {
    for (final (w, s) in [(320.0, 1.3), (412.0, 1.0)]) {
      await _pump(t, IdsAdminPage(session: _session()), width: w, scale: s, height: 4200, name: 'ids_${w.toInt()}');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    }
    await _pump(t, IdsAdminPage(session: _session()), height: 4200);
    ActionChip chip(String text) => t.widget(find.ancestor(of: find.textContaining(text), matching: find.byType(ActionChip)).first);
    expect(chip('مدير التطبيق').onPressed, isNull, reason: 'رقم له صاحب');
    chip('55555').onPressed!();
    await _settle(t);
    expect(find.widgetWithText(TextField, '55555'), findsOneWidget);
  });
}
