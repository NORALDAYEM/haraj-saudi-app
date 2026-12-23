// الصفحات لا ترمش: لا مؤشر عابر، ولا تفريغ عند الرجوع، ولا إعادة بناء بعد الحفظ.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/pages/control.dart';
import 'package:haraj_admin/session.dart';
import 'package:haraj_admin/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

AdminSession _session(String token) => AdminSession(defaultBaseUrl: 'https://flicker.test')
  ..api.token = token
  ..profile = const AdminProfile(username: 'o', role: 'owner', roleLabel: '', permissions: []);

Widget _app(Widget page) => MaterialApp(theme: buildAdminTheme(), home: Scaffold(body: page));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget loader(AdminSession s, Duration wait, String value, {String? cache}) => Loader(
        key: UniqueKey(),
        session: s,
        cacheKey: cache == null ? null : () => cache,
        load: () => Future.delayed(wait, () => {'v': value}),
        builder: (_, d, __) => Text('${d['v']}'),
      );
  final spinner = find.byWidgetPredicate((w) => w is ProgressIndicator);

  testWidgets('fast loads never flash a spinner; slow loads show one', (t) async {
    final s = _session('a');
    await t.pumpWidget(_app(loader(s, const Duration(milliseconds: 300), 'أول')));
    for (var i = 0; i < 6; i++) {
      expect(spinner, findsNothing);
      await t.pump(const Duration(milliseconds: 60));
    }
    expect(find.text('أول'), findsOneWidget);
    await t.pumpWidget(_app(loader(s, const Duration(seconds: 2), 'ثانٍ')));
    await t.pump(const Duration(milliseconds: 450));
    expect(spinner, findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    expect(spinner, findsNothing);
  });

  testWidgets('returning to a page shows the last data at once, never to another account', (t) async {
    final a = _session('a');
    await t.pumpWidget(_app(loader(a, const Duration(milliseconds: 10), 'قديم', cache: 'p')));
    await t.pump(const Duration(milliseconds: 20));
    await t.pumpWidget(_app(const SizedBox()));
    await t.pumpWidget(_app(loader(a, const Duration(milliseconds: 100), 'جديد', cache: 'p')));
    expect(find.text('قديم'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 150));
    expect(find.text('جديد'), findsOneWidget);
    await t.pumpWidget(_app(loader(_session('b'), const Duration(milliseconds: 100), 'حساب آخر', cache: 'p')));
    expect(find.text('جديد'), findsNothing);
    await t.pump(const Duration(milliseconds: 150));
  });

  testWidgets('messages: saving keeps the search text and shows the new state', (t) async {
    final fx = jsonDecode(File('test/fixtures/admin_fixtures.json').readAsStringSync()) as Map<String, dynamic>;
    final data = jsonDecode(jsonEncode(fx['/api/admin/messages'])) as Map<String, dynamic>;
    final first = (data['messages'] as List).first as Map<String, dynamic>;
    AdminApi.testTransport = (method, path, body) async {
      if (method != 'GET') first['muted'] = true;
      return (200, jsonEncode(data));
    };
    addTearDown(() => AdminApi.testTransport = null);
    t.view.physicalSize = const Size(1170, 6000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(PopupMessagesPage(session: _session('m'))));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '${first['text']}');
    await t.pumpAndSettle();
    final sw = find.descendant(of: find.byType(ListTile), matching: find.byType(Switch)).last;
    await t.ensureVisible(sw);
    await t.pumpAndSettle();
    await t.tap(sw);
    await t.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 20));
    expect(t.widget<TextField>(find.byType(TextField).first).controller!.text, '${first['text']}');
    expect(first['muted'], isTrue);
  });
}
