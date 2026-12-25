// قسم المراقبة وتحديث تطبيق الإدارة: ما يُعرض وما يُرسل فعلاً، وعدم التداخل على الجوال الصغير.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/brand.dart';
import 'package:haraj_admin/pages/admin_updates.dart';
import 'package:haraj_admin/pages/monitor.dart';
import 'package:haraj_admin/session.dart';
import 'package:haraj_admin/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

final Map<String, dynamic> _fx = jsonDecode(File('test/fixtures/admin_fixtures.json').readAsStringSync()) as Map<String, dynamic>;
final List<(String, String, Map<String, dynamic>)> calls = [];
(int, Map<String, dynamic>) Function(String method, String path, Map<String, dynamic> body)? _answer;

AdminSession _session([List<String>? perms]) => AdminSession(defaultBaseUrl: 'https://fixture.test')
  ..api.token = 'fixture-token'
  ..profile = AdminProfile(username: 'fixture', role: perms == null ? 'owner' : 'custom', roleLabel: '', permissions: perms ?? const []);

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(WidgetTester t, Widget page, {double width = 412, double scale = 1}) async {
  t.view.physicalSize = Size(width, 5200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    key: UniqueKey(),
    theme: buildAdminTheme(),
    builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: Directionality(textDirection: TextDirection.rtl, child: child!)),
    home: Scaffold(body: page),
  ));
  await _settle(t);
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.tap(f.last);
  await _settle(t);
}

void main() {
  setUp(() {
    calls.clear();
    _answer = null;
    AdminApi.testTransport = (method, path, body) async {
      if (method == 'GET') {
        final x = _fx[path] ?? _fx[path.split('?').first];
        return x == null ? (404, '{}') : (200, jsonEncode(x));
      }
      final sent = body == null ? <String, dynamic>{} : jsonDecode(jsonEncode(body)) as Map<String, dynamic>;
      calls.add((method, path, sent));
      final (status, data) = _answer?.call(method, path, sent) ?? (200, const {'ok': true});
      return (status, jsonEncode(data));
    };
  });
  tearDown(() {
    AdminApi.testTransport = null;
    AdminBrand.build = 0;
    AdminBrand.current.value = const AdminBrand();
  });

  testWidgets('الصفحات بلا تداخل، وتعرض بيانات الخادم', (t) async {
    await t.runAsync(() async {
      final font = File('../assets/fonts/Tajawal-Regular.ttf').readAsBytes().then((b) => ByteData.sublistView(b));
      await (FontLoader('Tajawal')..addFont(font)).load();
    });
    final pages = <String, (Widget Function(), String)>{
      'security': (() => MonitorSecurityPage(session: _session()), 'المحاولات'),
      'abuse': (() => MonitorAbusePage(session: _session()), 'تمت المراجعة'),
      'words': (() => MonitorWordsPage(session: _session()), 'جرّب جملة على القائمة المحفوظة'),
      'performance': (() => MonitorPerformancePage(session: _session()), 'التخزين المؤقت'),
      'errors': (() => MonitorErrorsPage(session: _session()), 'تطبيق المستخدمين 1'),
      'tune': (() => MonitorTunePage(session: _session()), 'الحظر التلقائي'),
      'updates': (() => AdminUpdatesPage(session: _session()), 'آخر نسخة منشورة: 172'),
    };
    for (final (width, scale) in const [(320.0, 1.3), (412.0, 1.0)]) {
      for (final e in pages.entries) {
        await _pump(t, e.value.$1(), width: width, scale: scale);
        expect(t.takeException(), isNull, reason: '${e.key} $width');
        expect(find.text(e.value.$2), findsWidgets, reason: '${e.key} $width');
      }
    }
  });

  testWidgets('حظر شبكة عليها مستخدمون يحتاج تأكيداً ثانياً', (t) async {
    _answer = (m, p, b) => b['confirm'] == true ? (200, {'ok': true}) : (409, {'code': 'SHARED_NETWORK', 'error': 'على هذه الشبكة 4 مستخدمين.', 'users': 4});
    await _pump(t, MonitorSecurityPage(session: _session()));
    await _tap(t, find.text('حظر شبكة'));
    await t.enterText(find.widgetWithText(TextField, 'عنوان الشبكة IP'), '٢٠٣.0.113.9');
    await t.enterText(find.widgetWithText(TextField, 'المدة بالساعات'), '٦');
    await _tap(t, find.text('متابعة'));
    expect(calls.single.$3, {'ip': '203.0.113.9', 'hours': 6, 'reason': ''});
    expect(find.text('على هذه الشبكة 4 مستخدمين.'), findsOneWidget);
    await _tap(t, find.text('حظر الشبكة'));
    expect(calls.last.$3['confirm'], true);
    expect(calls.length, 2);
  });

  testWidgets('من يرى الأمان فقط لا يظهر له الحظر', (t) async {
    await _pump(t, MonitorSecurityPage(session: _session(const ['monitor.security'])));
    expect(find.text('حظر شبكة'), findsNothing);
    expect(find.text('حظر الشبكة'), findsNothing);
  });

  testWidgets('إغلاق المخالفة ومسح الخطأ وتحديث النسخة المخزنة', (t) async {
    await _pump(t, MonitorAbusePage(session: _session()));
    await _tap(t, find.text('تمت المراجعة'));
    await _pump(t, MonitorErrorsPage(session: _session()));
    await _tap(t, find.byTooltip('مسح'));
    await _pump(t, MonitorPerformancePage(session: _session()));
    await _tap(t, find.byTooltip('تحديث الآن'));
    expect([for (final c in calls) c.$1], ['POST', 'DELETE', 'POST']);
    expect(calls[0].$2, matches(r'^/api/admin/monitor/abuse/.+/close$'));
    expect(calls[1].$2, matches(r'^/api/admin/monitor/errors/.+$'));
    expect(calls[2].$2, matches(r'^/api/admin/monitor/cache/\w+/refresh$'));
  });

  testWidgets('بطاقة التحديث: اختيارية تؤجَّل، وإلزامية لا تؤجَّل، ولا تظهر لمن حدّث', (t) async {
    Map<String, dynamic> up(String mode, int min) => {'update': {'mode': mode, 'latest': 172, 'min': min, 'message': 'حدّث الآن', 'url': 'https://fixture.test/download/admin'}};
    AdminBrand.build = 170;
    AdminBrand.apply(up('optional', 0));
    await _pump(t, const AdminUpdateBanner());
    expect(find.text('نسخة 172 جاهزة'), findsOneWidget);
    await _tap(t, find.text('لاحقاً'));
    expect(find.text('تنزيل التحديث'), findsNothing);
    AdminBrand.apply(up('required', 172));
    await _settle(t);
    expect(find.text('التحديث مطلوب للمتابعة'), findsOneWidget);
    expect(find.text('لاحقاً'), findsNothing);
    AdminBrand.build = 172;
    await _pump(t, const AdminUpdateBanner());
    expect(find.text('تنزيل التحديث'), findsNothing);
  });

  testWidgets('رسالة التحديث المنبثقة: «لاحقاً» تؤجلها، والإلزامية لا تُغلق، وبكل شكل', (t) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => AdminBrand.apply({'update': <String, dynamic>{}}));
    Map<String, dynamic> up(String style, int min, {int latest = 180}) => {'update': {'mode': 'optional', 'latest': latest, 'min': min, 'message': 'حدّث الآن', 'title': 'نسخة جديدة', 'style': style, 'remindHours': 24, 'url': 'https://fixture.test/download/admin'}};
    AdminBrand.build = 170;
    AdminBrand.apply(up('sheet', 0));
    await _pump(t, const AdminUpdatePrompt(child: SizedBox()));
    await _settle(t);
    expect(find.text('نسخة جديدة'), findsOneWidget);
    await _tap(t, find.text('لاحقاً'));
    await _settle(t);
    expect(find.text('نسخة جديدة'), findsNothing);
    AdminBrand.apply(up('sheet', 0));
    await _settle(t);
    expect(find.text('نسخة جديدة'), findsNothing, reason: 'لا تتكرر قبل مدة التذكير');
    AdminBrand.apply(up('bar', 0, latest: 181));
    await _settle(t);
    expect(find.text('نسخة جديدة'), findsNothing);
    AdminBrand.apply(up('dialog', 182, latest: 182));
    await _settle(t);
    expect(find.text('نسخة جديدة'), findsOneWidget);
    expect(find.text('لاحقاً'), findsNothing);
    await t.tapAt(const Offset(4, 4));
    await _settle(t);
    expect(find.text('تحديث الآن'), findsOneWidget);
  });
}
