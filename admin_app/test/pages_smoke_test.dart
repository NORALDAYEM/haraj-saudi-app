// يفتح كل صفحات تطبيق الإدارة ببيانات حقيقية من السيرفر (test/fixtures) ويتأكد أنها
// تُرسم بلا أخطاء وبلا حلقات إعادة رسم، وأن الهيكل والقائمة والبحث تعمل.
// لتحديث البيانات: node backend/scripts/admin_fixtures.js admin_app/test/fixtures/admin_fixtures.json
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/main.dart';
import 'package:haraj_admin/nav.dart';
import 'package:haraj_admin/sections.dart';
import 'package:haraj_admin/session.dart';
import 'package:haraj_admin/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _read(String name) => jsonDecode(File('test/fixtures/$name').readAsStringSync()) as Map<String, dynamic>;

// ردود حقيقية مولّدة من السيرفر. اليدوي: ترتيب الشاشات (كتالوجه يُبنى من تطبيق المستخدم) ومراجعات الدفع (تنشأ من إشعار PayPal موقّع).
final Map<String, dynamic> _fx = {..._read('admin_fixtures.json'), ..._read('manual_fixtures.json')};

Object? _fixtureFor(String path) {
  final p = path.split('?').first;
  if (_fx.containsKey(p)) return _fx[p];
  if (p == '/api/admin/users/lookup') return _fx['/api/admin/users/lookup?q=055'];
  if (RegExp(r'^/api/admin/support/[^/]+$').hasMatch(p)) return _fx['/api/admin/support/:id'];
  if (RegExp(r'^/api/admin/users/[^/]+/profile$').hasMatch(p)) return _fx['/api/admin/users/:id/profile'];
  if (p.startsWith('/api/admin/wallets/')) return _fx['/api/admin/wallets/:id'];
  if (p.startsWith('/api/admin/geo/')) return _fx['/api/admin/geo/SA'];
  return null;
}

AdminSession _ownerSession() {
  final me = _fx['/api/admin/me'] as Map<String, dynamic>;
  PermissionCatalog.apply(me);
  final s = AdminSession(defaultBaseUrl: 'https://fixture.test');
  s.api.token = 'fixture-token';
  s.profile = AdminProfile.fromJson(Map<String, dynamic>.from(me['admin'] as Map));
  return s;
}

/// يجمع كل أخطاء الرسم أثناء [body] (الأخطاء الحقيقية تُفشل الاختبار، وتجاوز المساحة يُطبع تنبيهاً).
Future<void> _expectClean(WidgetTester tester, String name, Future<void> Function() body) async {
  final errors = <FlutterErrorDetails>[];
  final where = <FlutterErrorDetails, String>{};
  final old = FlutterError.onError;
  // مكان الخطأ يُقرأ فوراً (بعد إغلاق الصفحة لا يمكن وصف عناصرها).
  FlutterError.onError = (d) {
    errors.add(d);
    try {
      where[d] = d.toString().split('\n').where((l) => l.contains('/lib/')).take(2).map((l) => l.trim()).join(' | ');
    } catch (_) {}
  };
  try {
    await body();
  } finally {
    FlutterError.onError = old;
  }
  bool benign(FlutterErrorDetails e) {
    final s = e.exceptionAsString();
    return s.contains('overflowed') || s.contains('HTTP request failed') || s.contains('NetworkImageLoadException');
  }

  for (final e in errors.where(benign)) {
    debugPrint('⚠️ $name: ${e.exceptionAsString().split('\n').first} ${where[e] ?? ''}');
  }
  final real = errors.where((e) => !benign(e)).toList();
  expect(real.map((e) => e.exceptionAsString()).toList(), isEmpty,
      reason: '$name:\n${real.map((e) => '${where[e] ?? ''}\n${e.stack.toString().split('\n').take(12).join('\n')}').join('\n---\n')}');
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(() {
    AdminApi.testTransport = (method, path, body) async {
      if (method != 'GET') return (200, '{"ok":true}');
      final d = _fixtureFor(path);
      return d == null ? (404, '{"error":"غير موجود","code":"NOT_FOUND"}') : (200, jsonEncode(d));
    };
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final session = _ownerSession();
  final leaves = [for (final g in adminTree) ...g.leaves(session)];

  test('every page of the tree is reachable for the owner', () {
    expect(leaves.length, greaterThan(48));
    expect(leaves.map((p) => p.last.id).toSet().length, leaves.length, reason: 'duplicate page ids');
  });

  for (final path in leaves) {
    final name = path.map((n) => n.title).join(' › ');
    testWidgets('page opens with data: $name', (tester) async {
      _phone(tester);
      await _expectClean(tester, name, () async {
        await tester.pumpWidget(MaterialApp(
          theme: buildAdminTheme(),
          builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
          home: Scaffold(body: NodeView(node: path.last, session: session)),
        ));
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        // التمرير لأسفل الصفحة يبني بقية العناصر (القوائم كسولة).
        final scrollables = find.byType(Scrollable);
        if (scrollables.evaluate().isNotEmpty) {
          await tester.drag(scrollables.first, const Offset(0, -1500), warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 300));
        }
        await tester.pumpWidget(const SizedBox());
        // تفريغ أي مؤقتات متأخرة بعد إغلاق الصفحة.
        await tester.pump(const Duration(seconds: 70));
      });
    });
  }

  testWidgets('shell: sub navigation, side menu and deep search work', (tester) async {
    _phone(tester);
    await _expectClean(tester, 'shell', () async {
      await tester.pumpWidget(MaterialApp(
        theme: buildAdminTheme(),
        builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
        home: AdminShell(session: session),
      ));
      await tester.pump(const Duration(milliseconds: 500));
      for (final g in adminTree.where((g) => g.visibleFor(session))) {
        for (final k in g.visibleChildren(session)) {
          NavMemory.select(k.isLeaf ? [g, k] : [g, k, k.visibleChildren(session).first]);
          await tester.pump(const Duration(milliseconds: 200));
        }
      }
      // القائمة الجانبية.
      final menu = find.byTooltip('Open navigation menu');
      if (menu.evaluate().isNotEmpty) {
        await tester.tap(menu.first);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.tap(find.text('بحث في كل الأقسام'));
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        final fields = find.byType(TextField);
        if (fields.evaluate().isNotEmpty) {
          await tester.enterText(fields.last, 'المخازن');
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.textContaining('مكتبة التطبيق'), findsWidgets);
        }
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 70));
    });
  });
}
