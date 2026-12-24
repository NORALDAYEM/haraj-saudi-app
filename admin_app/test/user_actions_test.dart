// تقييد مستخدم من صفحته، وأن كل صلاحية تفتح صفحة وحدها.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/nav.dart';
import 'package:haraj_admin/pages/color_picker.dart';
import 'package:haraj_admin/pages/user_actions.dart';
import 'package:haraj_admin/sections.dart';
import 'package:haraj_admin/session.dart';
import 'package:haraj_admin/ui.dart';

List<AdminNode> _leaves(AdminNode n) => n.children.isEmpty ? [n] : [for (final c in n.children) ..._leaves(c)];

AdminSession _session([List<String>? perms]) => AdminSession(defaultBaseUrl: 'https://fixture.test')
  ..api.token = 'fixture-token'
  ..profile = AdminProfile(username: 'fixture', role: perms == null ? 'owner' : 'custom', roleLabel: '', permissions: perms ?? const []);

Future<void> _pump(WidgetTester t, Widget page) async {
  t.view.physicalSize = const Size(360, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    key: UniqueKey(),
    theme: buildAdminTheme(),
    builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.2)), child: Directionality(textDirection: TextDirection.rtl, child: w!)),
    home: Scaffold(body: page),
  ));
  await t.pumpAndSettle();
}

void main() {
  final calls = <(String, String, Object?)>[];
  setUp(() {
    calls.clear();
    AdminApi.testTransport = (m, p, b) async {
      calls.add((m, p, b));
      return (200, jsonEncode({'ok': true, 'items': <Object>[], 'groups': <Object>[], 'sets': <Object>[]}));
    };
  });
  tearDown(() => AdminApi.testTransport = null);

  test('كل صلاحية تفتح صفحة وحدها', () {
    // مكمّلات لصلاحية أخرى في الصفحة نفسها، ولا معنى لها وحدها.
    const addons = {'notifications.broadcast'};
    final pages = [for (final g in adminTree) ..._leaves(g)];
    final dead = [
      for (final p in kPermissionLabels.keys)
        if (!addons.contains(p) && !pages.any((n) => n.permission == p || n.anyOf.contains(p))) p,
    ];
    expect(dead, isEmpty);
  });

  testWidgets('التقييد يرسل الإجراءات والمدة والسبب، والرفع يرسل قائمة فارغة', (t) async {
    final user = {
      'userId': 'u1',
      'restriction': {'ids': ['chat'], 'until': null, 'reason': 'إزعاج'},
    };
    await _pump(t, RestrictSheet(session: _session(), user: user, limits: const {'publish': 'نشر الإعلانات', 'chat': 'المراسلة'}));
    await t.tap(find.text('نشر الإعلانات'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'عدد الأيام من الآن'), '٣');
    await t.tap(find.text('تطبيق القيود'));
    await t.pumpAndSettle();
    var (m, p, b) = calls.last;
    var sent = b is String ? jsonDecode(b) as Map : b as Map;
    expect([m, p], ['POST', '/api/admin/users/u1/restrict']);
    expect([(sent['ids'] as List).toSet(), sent['days'], sent['reason']], [{'publish', 'chat'}, 3, 'إزعاج']);

    await _pump(t, RestrictSheet(key: UniqueKey(), session: _session(), user: user, limits: const {'chat': 'المراسلة'}));
    await t.tap(find.text('رفع كل القيود'));
    await t.pumpAndSettle();
    (m, p, b) = calls.last;
    sent = b is String ? jsonDecode(b) as Map : b as Map;
    expect(sent['ids'], isEmpty);
    expect(restrictionOf(user), contains('مقيّد'));
    expect(restrictionOf({'restriction': {'ids': ['chat'], 'until': '2020-01-01T00:00:00Z'}}), isNull);
  });

  testWidgets('منتقي الألوان لا يتجاوز عرض الجوال مع خط مكبّر', (t) async {
    await _pump(t, Builder(builder: (c) => TextButton(onPressed: () => showAdminColorPicker(c), child: const Text('افتح'))));
    await t.tap(find.text('افتح'));
    await t.pumpAndSettle();
    expect(find.text('اعتماد اللون'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
