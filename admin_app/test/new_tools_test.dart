// الصوتيات، وإرسال الإشعار الداخلي والعام، والدول، وحساب أعمال جديد، وكلمة المرور، والأذونات: ما يُرسل فعلاً وعدم التداخل.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/pages/account_forms.dart';
import 'package:haraj_admin/pages/countries.dart';
import 'package:haraj_admin/pages/experience.dart';
import 'package:haraj_admin/pages/notifications.dart';
import 'package:haraj_admin/pages/sounds.dart';
import 'package:haraj_admin/pages/users.dart';
import 'package:haraj_admin/pages/versions.dart';
import 'package:haraj_admin/session.dart';
import 'package:haraj_admin/ui.dart';

final Map<String, dynamic> _fx = jsonDecode(File('test/fixtures/admin_fixtures.json').readAsStringSync()) as Map<String, dynamic>;
final List<(String, String, Map<String, dynamic>)> calls = [];
Map<String, dynamic> _reply = const {'ok': true};

AdminSession _session([List<String>? perms]) => AdminSession(defaultBaseUrl: 'https://fixture.test')
  ..api.token = 'fixture-token'
  ..profile = AdminProfile(username: 'fixture', role: perms == null ? 'owner' : 'custom', roleLabel: '', permissions: perms ?? const []);

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(WidgetTester t, Widget page, {double width = 412, double scale = 1}) async {
  t.view.physicalSize = Size(width, 4200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: buildAdminTheme(),
    builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: Directionality(textDirection: TextDirection.rtl, child: child!)),
    home: Scaffold(body: page),
  ));
  await _settle(t);
}

Future<void> _tap(WidgetTester t, String text) async {
  await t.tap(find.text(text).last);
  await _settle(t);
}

void main() {
  setUp(() {
    calls.clear();
    _reply = const {'ok': true};
    AdminApi.testTransport = (method, path, body) async {
      if (method == 'GET') {
        final x = _fx[path] ?? _fx[path.split('?').first];
        return x == null ? (404, '{}') : (200, jsonEncode(x));
      }
      calls.add((method, path, body == null ? const {} : jsonDecode(jsonEncode(body)) as Map<String, dynamic>));
      return (200, jsonEncode(_reply));
    };
  });

  testWidgets('الصفحات الجديدة بلا تداخل', (t) async {
    await t.runAsync(() async {
      final font = File('../assets/fonts/Tajawal-Regular.ttf').readAsBytes().then((b) => ByteData.sublistView(b));
      await (FontLoader('Tajawal')..addFont(font)).load();
    });
    final pages = <String, Widget Function()>{
      'sounds': () => SoundsPage(session: _session()),
      'notifications': () => NotificationsPage(session: _session()),
      'countries': () => CountriesPage(session: _session()),
      'business': () => NewAccountPage(session: _session(), business: true),
      'new_user': () => NewAccountPage(session: _session()),
      'permissions': () => AppPermissionsPage(session: _session()),
      'versions': () => VersionsPage(session: _session()),
      'release': () => ReleaseDataPage(session: _session()),
      'users': () => UsersPage(session: _session()),
    };
    for (final p in pages.entries) {
      for (final (w, s) in [(320.0, 1.3), (412.0, 1.0)]) {
        await _pump(t, p.value(), width: w, scale: s);
        expect(t.takeException(), isNull, reason: '${p.key} $w');
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 1));
      }
    }
  });

  testWidgets('إشعار داخلي يُرسل للجرس فقط بلا نغمة', (t) async {
    await _pump(t, NotificationsPage(session: _session()));
    await _tap(t, 'داخلي');
    expect(find.text('نغمة الجوال'), findsNothing);
    await t.enterText(find.widgetWithText(TextField, 'العنوان'), 'تنبيه');
    await _tap(t, 'إرسال');
    await _tap(t, 'إرسال');
    expect(calls.single.$2, '/api/admin/notifications');
    expect(calls.single.$3, {'title': 'تنبيه', 'body': '', 'audience': 'all', 'scope': 'bell', 'layout': 'normal'});
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('زر ناقص يمنع الإرسال، ومن لا يملك الإرسال للجميع يختار مستخدماً', (t) async {
    await _pump(t, NotificationsPage(session: _session()));
    await t.enterText(find.widgetWithText(TextField, 'العنوان'), 'تنبيه');
    await _tap(t, 'إضافة زر');
    await _tap(t, 'إرسال');
    expect(calls, isEmpty);
    await t.pump(const Duration(seconds: 6));
    await _pump(t, NotificationsPage(key: UniqueKey(), session: _session(['notifications.send'])));
    expect(find.text('المستخدم المستهدف'), findsOneWidget);
    expect(find.text('كل المستخدمين'), findsNothing);
  });

  testWidgets('إيقاف دولة يُحفظ مع القائمة كاملة', (t) async {
    await _pump(t, CountriesPage(session: _session()));
    await t.tap(find.byType(Switch).first);
    await _settle(t);
    await _tap(t, 'حفظ');
    await t.tap(find.descendant(of: find.byWidgetPredicate((w) => w is AlertDialog || w is BottomSheet), matching: find.byType(FilledButton)).last);
    await _settle(t);
    final items = calls.single.$3['items'] as List;
    expect(calls.single.$2, '/api/admin/control/content/countries');
    expect((items.first as Map)['active'], false);
    expect(items.length, 2);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('كلمة المرور الجديدة تظهر مرة واحدة ولا تُرسل كلمة فارغة', (t) async {
    _reply = {'ok': true, 'password': 'TestOnly23', 'passwordLogin': true};
    await _pump(t, Builder(builder: (c) => TextButton(onPressed: () => resetUserPassword(c, _session(), {'userId': 'u1', 'phone': '+966500000000'}, 'سالم'), child: const Text('افتح'))));
    await _tap(t, 'افتح');
    await _tap(t, 'تغيير كلمة المرور');
    expect(calls.single.$2, '/api/admin/users/u1/password');
    expect(calls.single.$3, isEmpty);
    expect(find.text('TestOnly23'), findsOneWidget);
    await _tap(t, 'تم');
    expect(find.text('TestOnly23'), findsNothing);
  });

  testWidgets('حساب أعمال: لا يُرسل بلا رقم، ثم يُرسل النوع والبيانات', (t) async {
    _reply = {'ok': true, 'password': 'TestOnly23', 'phone': '+966500000000'};
    await _pump(t, NewAccountPage(session: _session(), business: true));
    await _tap(t, 'إنشاء الحساب واعتماده');
    expect(calls, isEmpty);
    await t.enterText(find.widgetWithText(TextField, 'رقم الجوال'), '٠٥٠٠٠٠٠٠٠٠');
    await t.enterText(find.widgetWithText(TextField, 'اسم النشاط (اختياري)'), 'معرض النور');
    if (find.widgetWithText(TextField, 'رقم اللوحة (اختياري)').evaluate().isNotEmpty) await t.enterText(find.widgetWithText(TextField, 'رقم اللوحة (اختياري)'), 'أ ب ج 123');
    await _tap(t, 'إنشاء الحساب واعتماده');
    expect(calls.single.$3['phone'], '0500000000');
    expect(calls.single.$3['businessName'], 'معرض النور');
    expect(find.text('TestOnly23'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('إضافة عميل: لا يُرسل بلا رقم، ثم تظهر كلمة المرور المؤقتة مرة واحدة', (t) async {
    _reply = {'ok': true, 'password': 'TestOnly23', 'phone': '+966500000000'};
    await _pump(t, NewAccountPage(session: _session()));
    expect(find.widgetWithText(TextField, 'اسم النشاط (اختياري)'), findsNothing);
    await _tap(t, 'إنشاء الحساب');
    expect(calls, isEmpty);
    await t.enterText(find.widgetWithText(TextField, 'رقم الجوال'), '٠٥٠٠٠٠٠٠٠٠');
    await _tap(t, 'إنشاء الحساب');
    expect(calls.single.$2, '/api/admin/accounts/user');
    expect(calls.single.$3, {'phone': '0500000000', 'country': 'SA', 'name': ''});
    expect(find.text('TestOnly23'), findsOneWidget);
    expect(find.text('سيطلب منه التطبيق تغييرها عند أول دخول.'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('إضافة عميل من دولة أخرى: تُختار الدولة بالبحث وتُرسل مع الرقم', (t) async {
    _reply = {'ok': true, 'password': 'TestOnly23', 'phone': '+249912345678'};
    await _pump(t, NewAccountPage(session: _session()));
    await _tap(t, 'دولة رقم الجوال');
    await t.enterText(find.widgetWithText(TextField, 'ابحث باسم الدولة أو مفتاحها'), '249');
    await _settle(t);
    await _tap(t, 'السودان');
    expect(find.textContaining('+249'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'رقم الجوال'), '0912345678');
    await _tap(t, 'إنشاء الحساب');
    expect(calls.single.$3, {'phone': '0912345678', 'country': 'SD', 'name': ''});
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('الأذونات: الطلب المباشر يُحفظ ويخفي رسائل التطبيق', (t) async {
    await _pump(t, AppPermissionsPage(session: _session()));
    expect(find.text('عنوان الترحيب'), findsOneWidget);
    await _tap(t, 'مباشرة من النظام');
    expect(find.text('عنوان الترحيب'), findsNothing);
    await _tap(t, 'حفظ');
    expect(calls.single.$3['mode'], 'system');
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('صوت حدث: يُرسل ما تغيّر فقط', (t) async {
    await _pump(t, SoundsPage(session: _session()));
    await t.tap(find.byType(DropdownButtonFormField<String>).at(3));
    await _settle(t);
    await _tap(t, 'فقاعة');
    await _tap(t, 'حفظ');
    expect(calls.single.$3, {'events': {'chatOut': {'tone': 'pop'}}});
    await t.pump(const Duration(seconds: 6));
  });
}
