// تنبيهات شاشة الجوال ومكتبة الثيمات: ما يُرسل للخادم فعلاً، ومطابقة الألوان المشتقة، وعدم التداخل.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/pages/push_settings.dart';
import 'package:haraj_admin/pages/themes.dart';
import 'package:haraj_admin/session.dart';
import 'package:haraj_admin/ui.dart';

final Map<String, dynamic> _fx = jsonDecode(File('test/fixtures/admin_fixtures.json').readAsStringSync()) as Map<String, dynamic>;
final List<(String, String, Map<String, dynamic>)> calls = [];
final _shot = GlobalKey();

AdminSession _session() => AdminSession(defaultBaseUrl: 'https://fixture.test')
  ..api.token = 'fixture-token'
  ..profile = const AdminProfile(username: 'fixture', role: 'owner', roleLabel: '', permissions: []);

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(WidgetTester t, Widget page, {double width = 360, double scale = 1}) async {
  t.view.physicalSize = Size(width, 3200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(RepaintBoundary(
    key: _shot,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAdminTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: Scaffold(body: page),
    ),
  ));
  await _settle(t);
}

Future<void> _save(WidgetTester t, String name) async {
  final dir = Platform.environment['UI_SHOTS'] ?? '';
  if (dir.isEmpty) return;
  await t.runAsync(() async {
    final img = await (_shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
    File('$dir/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
  });
}

void main() {
  setUp(() {
    calls.clear();
    AdminApi.testTransport = (method, path, body) async {
      if (method == 'GET') return _fx[path] == null ? (404, '{}') : (200, jsonEncode(_fx[path]));
      calls.add((method, path, body == null ? const {} : jsonDecode(jsonEncode(body)) as Map<String, dynamic>));
      return (200, '{"ok":true}');
    };
  });

  testWidgets('الصفحات بلا تداخل على الشاشات الصغيرة والخط الكبير', (t) async {
    // بالخط الحقيقي: خط الاختبار الافتراضي مربعات عريضة تعطي تداخلاً وهمياً.
    await t.runAsync(() async {
      final font = File('../assets/fonts/Tajawal-Regular.ttf').readAsBytes().then((b) => ByteData.sublistView(b));
      await (FontLoader('Tajawal')..addFont(font)).load();
    });
    final d = asMap(_fx['/api/admin/themes']);
    final pages = <String, Widget Function()>{
      'push': () => PushSettingsPage(session: _session()),
      'themes': () => ThemesPage(session: _session()),
      'editor': () => ThemeEditorPage(session: _session(), theme: {...asMapList(d['themes']).first, 'season': {'from': '2026-09-22T21:00:00Z', 'to': '2026-09-24T21:00:00Z', 'force': true}}, options: asMap(d['options'])),
      'editor_scene': () => ThemeEditorPage(session: _session(), theme: asMapList(d['themes']).firstWhere((t) => t['id'] == 'ramadan'), options: asMap(d['options'])),
    };
    for (final p in pages.entries) {
      for (final (w, s) in [(320.0, 1.3), (412.0, 1.0)]) {
        await _pump(t, p.value(), width: w, scale: s);
        expect(t.takeException(), isNull, reason: '${p.key} $w');
        await _save(t, '${p.key}_${w.toInt()}');
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 2));
      }
    }
  });

  testWidgets('حفظ صوت نوع واحد يرسل ما تغيّر فقط', (t) async {
    await _pump(t, PushSettingsPage(session: _session()));
    await t.tap(find.text('داخلي').first);
    await _settle(t);
    await t.tap(find.text('حفظ'));
    await _settle(t);
    expect(calls.single.$1, 'PUT');
    expect(calls.single.$2, '/api/admin/push');
    expect(calls.single.$3, {
      'categories': {
        'chat': {'enabled': false}
      }
    });
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('ثيم جديد يحتاج اسماً ثم يُنشأ في الخادم', (t) async {
    await _pump(t, ThemesPage(session: _session()));
    await t.tap(find.text('ثيم جديد'));
    await _settle(t);
    await t.enterText(find.byType(TextField).first, 'ر');
    await _settle(t);
    await t.tap(find.text('حفظ'));
    await _settle(t);
    expect(calls, isEmpty);
    await t.enterText(find.byType(TextField).first, 'رمضان');
    await t.pump(const Duration(seconds: 6));
    await t.tap(find.text('حفظ'));
    await _settle(t);
    expect((calls.single.$1, calls.single.$2, calls.single.$3['name']), ('POST', '/api/admin/themes', 'رمضان'));
    expect(find.byType(ThemeEditorPage), findsNothing);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('الأقسام والبحث يصفّيان القائمة، وإخفاء قسم كامل يحتاج تأكيداً', (t) async {
    final all = asMapList(asMap(_fx['/api/admin/themes'])['themes']);
    await _pump(t, ThemesPage(session: _session()));
    final nature = all.where((x) => x['group'] == 'nature').toList();
    expect(nature.length, greaterThan(9));
    await t.dragUntilVisible(find.text('طبيعة (${nature.length})'), find.byType(SingleChildScrollView).first, const Offset(80, 0));
    await t.tap(find.text('طبيعة (${nature.length})'));
    await _settle(t);
    expect(find.text('${nature.first['name']}'), findsOneWidget);
    expect(find.text('الزمردي'), findsNothing);
    await t.tap(find.text('إخفاء القسم كله'));
    await _settle(t);
    expect(calls, isEmpty);
    await t.tap(find.widgetWithText(FilledButton, 'إخفاء'));
    await _settle(t);
    expect((calls.single.$2, calls.single.$3['enabled']), ('/api/admin/themes/groups/nature', false));
    // السهم ينقل الثيم إلى مكان جاره الظاهر، لا جاره في القائمة الكاملة.
    calls.clear();
    await t.tap(find.byTooltip('أسفل').first);
    await _settle(t);
    final ids = [for (final x in calls.single.$3['ids'] as List) '$x'];
    expect(ids.length, all.length);
    expect(ids.indexOf('${nature[0]['id']}'), ids.indexOf('${nature[1]['id']}') + 1);
    await t.enterText(find.byType(TextField), 'لا يوجد هذا');
    await _settle(t);
    expect(find.text('لا يوجد ثيم بهذا البحث.'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('محرر الخلفية: الحركة والمناسبة تُحفظ مع الثيم', (t) async {
    final d = asMap(_fx['/api/admin/themes']);
    final theme = asMapList(d['themes']).firstWhere((x) => x['id'] == 'ramadan');
    await _pump(t, ThemesPage(session: _session()));
    await t.enterText(find.byType(TextField), '${theme['name']}');
    await _settle(t);
    await t.tap(find.text('${theme['name']}').last);
    await _settle(t);
    await t.scrollUntilVisible(find.text('حركة الصورة'), 300, scrollable: find.descendant(of: find.byType(ThemeEditorPage), matching: find.byType(Scrollable)).first);
    await t.tap(find.text('تكبير بطيء').first);
    await _settle(t);
    await t.tap(find.text('طفو هادئ').last);
    await _settle(t);
    await t.scrollUntilVisible(find.text('مناسبة سنوية'), 300, scrollable: find.descendant(of: find.byType(ThemeEditorPage), matching: find.byType(Scrollable)).first);
    expect(find.text('شهر رمضان'), findsOneWidget);
    await t.tap(find.text('حفظ'));
    await _settle(t);
    final body = calls.single.$3;
    expect(asMap(body['scene'])['motion'], 'float');
    expect(asMap(body['scene'])['image'], 'scene:ramadan');
    expect(asMap(body['yearly'])['when'], 'ramadan');
    await t.pump(const Duration(seconds: 6));
  });

  test('التباين والاشتقاق', () {
    expect(contrastOf(Colors.black, Colors.white), closeTo(21, 0.1));
    final c = ThemeColors.of({'light': {'primary': '#006C35'}, 'dark': {'surface': '#001A0D'}}, dark: true);
    expect(c['surface'], const Color(0xFF001A0D));
    expect(c['primary'], isNot(const Color(0xFF006C35)));
  });
}
