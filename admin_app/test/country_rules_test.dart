// التحكم حسب الدولة وحدود الحسابات: ما يُرسل للخادم فعلاً، وعدم التداخل.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/pages/country_rules.dart';
import 'package:haraj_admin/pages/custom_content.dart';
import 'package:haraj_admin/pages/access_fields.dart';
import 'package:haraj_admin/pages/section_access.dart';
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
      path = path.replaceFirst('/users/u1/', '/users/:id/');
      if (method == 'GET') return _fx[path] == null ? (404, '{}') : (200, jsonEncode(_fx[path]));
      calls.add((method, path, body == null ? const {} : jsonDecode(jsonEncode(body)) as Map<String, dynamic>));
      return (200, '{"ok":true}');
    };
  });

  setUpAll(() async {
    final font = File('../assets/fonts/Tajawal-Regular.ttf').readAsBytes().then((b) => ByteData.sublistView(b));
    await (FontLoader('Tajawal')..addFont(font)).load();
  });

  final data = asMap(_fx['/api/admin/countries']);
  Widget rule(String id) => CountryRulePage(session: _session(), data: data, id: id);

  testWidgets('بلا تداخل على الشاشات الصغيرة والخط الكبير', (t) async {
    final issues = <String>[];
    final old = FlutterError.onError;
    FlutterError.onError = (d) => issues.add(d.exceptionAsString().split('\n').first);
    for (final (w, s) in [(320.0, 1.0), (360.0, 1.3), (412.0, 1.0)]) {
      await _pump(t, CountryRulesPage(session: _session()), width: w, scale: s);
      if (w == 412) await _save(t, 'admin_countries');
      await _pump(t, rule('EG'), width: w, scale: s);
      if (w == 412) await _save(t, 'admin_country');
      final limits = AccessLimits.from(const {'limits': {'countries': ['SA', 'EG'], 'readOnly': true, 'hours': {'from': 8, 'to': 17}}});
      await _pump(t, SingleChildScrollView(padding: const EdgeInsets.all(16), child: AccessLimitsFields(session: _session(), value: limits, onChanged: () {})), width: w, scale: s);
      if (w == 412) await _save(t, 'admin_limits');
    }
    FlutterError.onError = old;
    expect(issues, isEmpty);
  });

  testWidgets('محرر القسم الرئيسي: من يراه وخاناته بلا قص على الجوال', (t) async {
    final issues = <String>[];
    final old = FlutterError.onError;
    FlutterError.onError = (d) => issues.add(d.exceptionAsString().split('\n').first);
    for (final (w, s) in [(320.0, 1.3), (412.0, 1.0)]) {
      await _pump(t, CustomContentPage(session: _session(), id: 'mainSections'), width: w, scale: s);
      await t.tap(find.text('حراج').first);
      await _settle(t);
      if (w == 412) await _save(t, 'admin_section');
      for (final title in ['مدخلات الإعلان: الخانات وأسماؤها', 'وضع شاشة القسم']) {
        await t.ensureVisible(find.text(title));
        await _settle(t);
        await t.tap(find.text(title));
        await _settle(t);
        await t.ensureVisible(find.text(title));
        await _settle(t);
        if (w == 412) await _save(t, title.startsWith('مد') ? 'admin_section_fields' : 'admin_section_screen');
      }
      await t.ensureVisible(find.text('من يرى هذا القسم؟'));
      await _settle(t);
      await t.tap(find.text('من يرى هذا القسم؟'));
      await _settle(t);
      expect(find.text('يظهر لـ: الجميع'), findsOneWidget);
      if (w == 412) await _save(t, 'admin_section_access');
      await t.tap(find.text('إلغاء'));
      await _settle(t);
    }
    FlutterError.onError = old;
    expect(issues, isEmpty);
    expect(calls, isEmpty);
  });

  testWidgets('قسم رئيسي من قالب جاهز بلا قص على الجوال', (t) async {
    // القوالب والنسخ السابقة على أصغر شاشة وأكبرها.
    for (final (w, s) in [(320.0, 1.3), (412.0, 1.0)]) {
      await t.pumpWidget(const SizedBox());
      await _pump(t, CustomContentPage(session: _session(), id: 'mainSections'), width: w, scale: s);
      if (w == 412) await _save(t, 'admin_mains');
      await t.dragUntilVisible(find.text('إضافة قسم رئيسي'), find.byType(ReorderableListView), const Offset(0, -200));
      await _settle(t);
      await t.tap(find.text('إضافة قسم رئيسي'));
      await _settle(t);
      expect(find.text('ابدأ من قالب جاهز'), findsOneWidget);
      if (w == 412) await _save(t, 'admin_templates');
      await t.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('مطاعم')));
      await _settle(t);
      expect(find.text('طريقة عمل القسم'), findsWidgets);
      if (w == 412) await _save(t, 'admin_store_form');
    }
    expect(t.takeException(), isNull);
    expect(calls, isEmpty);
  });

  testWidgets('إخفاء الأقسام عن دولة وعن مستخدم', (t) async {
    final groups = asMapList(data['hideGroups']);
    final group = groups.firstWhere((g) => '${g['id']}'.isNotEmpty || asMapList(g['items']).isNotEmpty);
    final item = '${asMapList(group['items']).first['id']}';
    await _pump(t, rule('EG'), width: 412);
    await t.ensureVisible(find.byKey(ValueKey('hide-$item')));
    await t.tap(find.byKey(ValueKey('hide-$item')));
    await _settle(t);
    await _save(t, 'admin_country_hide');
    await t.tap(find.text('حفظ'));
    await _settle(t);
    expect(calls.single.$3, {'hide': [item]});
    calls.clear();
    final issues = <String>[];
    final old = FlutterError.onError;
    FlutterError.onError = (d) => issues.add(d.exceptionAsString().split('\n').first);
    for (final (w, s) in [(320.0, 1.3), (412.0, 1.0)]) {
      await _pump(t, UserSectionsPage(session: _session(), userId: 'u1', name: 'سارة'), width: w, scale: s);
    }
    FlutterError.onError = old;
    expect(issues, isEmpty);
    await t.tap(find.byKey(ValueKey('hide-$item')));
    await _settle(t);
    await _save(t, 'admin_user_sections');
    await t.tap(find.text('حفظ'));
    await _settle(t);
    expect(calls.single.$1, 'PUT');
    expect(calls.single.$2, '/api/admin/users/:id/sections');
    expect(calls.single.$3, {'off': <Object>[], 'hide': [item]});
  });

  testWidgets('السماح لمستخدم برؤية كل الدول', (t) async {
    await _pump(t, UserSectionsPage(session: _session(), userId: 'u1', name: 'سارة'), width: 412);
    await t.tap(find.byKey(const ValueKey('see-all')));
    await _settle(t);
    await t.tap(find.text('حفظ'));
    await _settle(t);
    expect(calls.single.$3, {'off': <Object>[], 'hide': <Object>[], 'see': 'all', 'seeList': <Object>[]});
  });

  testWidgets('المتغير فقط يُرسل، والحظر يحتاج تأكيداً', (t) async {
    await _pump(t, rule('EG'), width: 412);
    await t.tap(find.text('إعلانات كل الدول'));
    await _settle(t);
    await t.tap(find.text('المزادات'));
    await _settle(t);
    await t.tap(find.text('حفظ'));
    await _settle(t);
    expect(calls.single.$1, 'PUT');
    expect(calls.single.$2, '/api/admin/countries/EG');
    expect(calls.single.$3, {'see': 'all', 'off': ['auctions']});
    calls.clear();
    await t.tap(find.text('حظر الدولة بالكامل'));
    await _settle(t);
    await t.tap(find.text('حفظ'));
    await _settle(t);
    expect(calls, isEmpty);
    await t.tap(find.text('حظر الدولة'));
    await _settle(t);
    expect(calls.single.$3, {'blocked': true});
  });

  test('حدود الحساب: تُرسل عند تغيّرها فقط، وساعة واحدة ناقصة تُرفض', () {
    final l = AccessLimits.from(const {'limits': {'coinsPerDay': 5, 'countries': ['SA']}});
    expect(l.changes, 0);
    expect(l.body(), isEmpty);
    l.countries = ['SA', 'EG'];
    l.from = 8;
    expect(l.error, isNotNull);
    l.to = 17;
    expect(l.error, isNull);
    expect(l.body()['limits'], {'coinsPerDay': 5, 'coinsPerGrant': 0, 'countries': ['SA', 'EG'], 'support': [], 'readOnly': false, 'actionsPerDay': 0, 'hours': {'from': 8, 'to': 17}});
  });
}
