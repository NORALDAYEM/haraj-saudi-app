// تطبيق الإدارة نفسه: الأجهزة، والهوية، ومعرّف الجهاز عند الدخول، والخروج عند الخمول، والأزرار حسب الصلاحيات الدقيقة.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/brand.dart';
import 'package:haraj_admin/main.dart';
import 'package:haraj_admin/pages/admin_app.dart';
import 'package:haraj_admin/pages/market.dart';
import 'package:haraj_admin/pages/users.dart';
import 'package:haraj_admin/session.dart';
import 'package:haraj_admin/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

final Map<String, dynamic> _fx = jsonDecode(File('test/fixtures/admin_fixtures.json').readAsStringSync()) as Map<String, dynamic>;
final List<(String, String, Map<String, dynamic>)> calls = [];
final Map<String, Object> _over = {};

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

Map<String, dynamic> _device(String id, String status, {bool current = false}) => {
      'id': id, 'username': 'sara', 'name': 'مشرفة المحتوى بالاسم الطويل', 'deviceName': 'متصفح على ويندوز', 'status': status, 'web': true, 'ip': '203.0.113.7', //
      'firstAt': '2026-12-01T10:00:00Z', 'lastAt': '2026-12-20T10:00:00Z', 'owner': false, 'current': current, 'canEdit': true,
    };

void main() {
  setUp(() {
    calls.clear();
    _over.clear();
    SharedPreferences.setMockInitialValues({});
    AdminBrand.current.value = const AdminBrand();
    AdminTheme.force();
    AdminApi.testTransport = (method, path, body) async {
      final sent = body == null ? const <String, dynamic>{} : jsonDecode(jsonEncode(body)) as Map<String, dynamic>;
      if (method != 'GET') calls.add((method, path, sent));
      final x = _over[path] ?? _over[path.split('?').first] ?? (method == 'GET' ? _fx[path] ?? _fx[path.split('?').first] : const {'ok': true});
      return x == null ? (404, '{}') : (200, jsonEncode(x));
    };
  });
  tearDown(() => AdminApi.testTransport = null);

  testWidgets('الصفحات الثلاث بلا تجاوز في الجوال الصغير والخط الكبير', (t) async {
    _over['/api/admin/devices'] = {'devices': [_device('a' * 20, 'pending'), _device('b' * 20, 'approved', current: true), _device('c' * 20, 'blocked')], 'approval': true, 'ip': '203.0.113.9'};
    for (final (w, s) in [(320.0, 1.0), (320.0, 1.3), (412.0, 1.0)]) {
      for (final page in [AdminDevicesPage(session: _session()), AdminSecurityPage(session: _session()), AdminIdentityPage(session: _session())]) {
        await _pump(t, page, width: w, scale: s);
        final e = t.takeException();
        expect(e, isNull, reason: '${page.runtimeType} $w $s ${e is FlutterError ? e.toStringDeep() : ''}');
      }
    }
    expect(find.text('اسم تطبيق الإدارة'), findsWidgets);
  });

  testWidgets('اعتماد جهاز وحظره يصلان للخادم، والجهاز الحالي بلا أزرار', (t) async {
    _over['/api/admin/devices'] = {'devices': [_device('a' * 20, 'pending')], 'approval': true, 'ip': '1.1.1.1'};
    await _pump(t, AdminDevicesPage(session: _session()));
    await t.tap(find.text('اعتماد'));
    await _settle(t);
    expect((calls.last.$1, calls.last.$2), ('PATCH', '/api/admin/devices/sara/${'a' * 20}'));
    expect(calls.last.$3, {'status': 'approved'});
    await t.tap(find.text('حظر'));
    await _settle(t);
    expect(calls, hasLength(1), reason: 'الحظر ينتظر التأكيد');
    await t.tap(find.text('حظر الجهاز').last);
    await _settle(t);
    expect(calls.last.$3, {'status': 'blocked'});

    _over['/api/admin/devices'] = {'devices': [_device('b' * 20, 'approved', current: true)], 'approval': false, 'ip': '1.1.1.1'};
    await _pump(t, AdminDevicesPage(key: UniqueKey(), session: _session()));
    expect(find.text('جهازك الحالي'), findsOneWidget);
    expect(find.text('حظر'), findsNothing);
  });

  testWidgets('الدخول يرسل معرّفاً ثابتاً للجهاز، ويطبّق الهوية القادمة', (t) async {
    _over['/api/admin/login'] = {
      'token': 't', 'admin': {'username': 'sara', 'role': 'custom', 'permissions': <String>[]},
      'adminApp': {'title': 'إدارة السوق', 'accent': 'EF4444', 'tone': 'black', 'idleMinutes': 5}, //
    };
    await t.runAsync(() async {
      final s = AdminSession(defaultBaseUrl: 'https://fixture.test');
      await s.login(baseUrl: 'https://fixture.test', username: 'sara', password: 'fixture-pass');
      await s.logout();
      await s.login(baseUrl: 'https://fixture.test', username: 'sara', password: 'fixture-pass');
    });
    final ids = [for (final c in calls) if (c.$2 == '/api/admin/login') c.$3['deviceId']];
    expect(ids, hasLength(2));
    expect(ids.first, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(ids.toSet(), hasLength(1));
    expect(AdminBrand.current.value.title, 'إدارة السوق');
    expect(AdminTheme.color, const Color(0xFFEF4444));
    AdminBrand.apply({'title': '', 'accent': 'user', 'tone': 'user'});
    expect(AdminBrand.current.value.title, 'حراج — الإدارة');
    expect(AdminTheme.forcedAccent, isNull);
    expect(AdminTheme.forcedTone, isNull);
  });

  testWidgets('الخروج التلقائي بعد عدم الاستخدام، واللمس يؤجله', (t) async {
    final s = _session();
    AdminBrand.apply({'idleMinutes': 2});
    await t.pumpWidget(IdleGuard(session: s, child: const Directionality(textDirection: TextDirection.rtl, child: SizedBox.expand())));
    expect(find.byType(Listener), findsWidgets);
    await t.pump(const Duration(minutes: 1));
    expect(s.isLoggedIn, isTrue);
    AdminBrand.apply({'idleMinutes': 0});
    await t.pump(const Duration(minutes: 9));
    expect(s.isLoggedIn, isTrue, reason: 'صفر يعني بلا خروج');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('كل صلاحية دقيقة تُظهر زرها وحده', (t) async {
    final list = asMapList((_fx['/api/admin/listings'] as Map)['listings'] ?? (_fx['/api/admin/listings'] as Map)['items']);
    final auction = {...list.first, 'status': 'active', 'isAuction': true, 'featured': false, 'auction': {'currentBid': 500, 'bidCount': 2, 'status': 'active'}};
    _over['/api/admin/listings'] = {..._fx['/api/admin/listings'] as Map, 'listings': [auction]};
    Future<void> open(List<String> perms, Map<String, dynamic> l) async {
      await t.pumpWidget(const SizedBox());
      await _pump(t, ListingsPage(key: UniqueKey(), session: _session(perms)));
      await t.tap(find.textContaining('${l['title']}').first);
      await _settle(t);
    }
    await open(['listings.view'], auction);
    for (final x in ['إلغاء المزاد', 'المزايدون (2)', 'تعديل الإعلان', 'تمييز بعدد أيام تكتبه', 'حفظ الملاحظة فقط']) {
      expect(find.text(x), findsNothing, reason: x);
    }
    await open(['listings.view', 'auctions.bidders'], auction);
    expect(find.text('المزايدون (2)'), findsOneWidget);
    expect(find.text('إلغاء المزاد'), findsNothing);
    _over['/api/admin/listings/${auction['id']}/bids'] = {'bids': [
      {'id': 'b2', 'amount': 500, 'at': '2026-12-20T10:00:00Z', 'userId': 'u2', 'name': 'سالم', 'avatarUrl': ''},
      {'id': 'b1', 'amount': 450, 'at': '2026-12-20T09:00:00Z', 'userId': 'u2', 'name': 'سالم', 'avatarUrl': ''},
    ]};
    await t.tap(find.text('المزايدون (2)'));
    await _settle(t);
    expect(find.text('1 مزايد • 2 مزايدة'), findsOneWidget);

    await open(['listings.view', 'listings.feature'], auction);
    await t.tap(find.text('تمييز بعدد أيام تكتبه'));
    await _settle(t);
    await t.enterText(find.byType(TextField).last, '45');
    await t.pump();
    await t.tap(find.text('تمييز').last);
    await _settle(t);
    expect(calls.last.$3['featuredDays'], 45);
  });

  testWidgets('تعديل المستخدم: كل قسم بصلاحيته، والخصوصية تُحفظ', (t) async {
    _over['/api/admin/users/u1/profile'] = _fx['/api/admin/users/:id/profile']!;
    await _pump(t, UserEditPage(session: _session(['users.view', 'users.edit']), userId: 'u1'));
    expect(find.text('من يتابعه'), findsNothing);
    expect(find.text('صورة الغلاف'), findsNothing);
    await _pump(t, UserEditPage(key: UniqueKey(), session: _session(['users.view', 'users.edit', 'users.privacy', 'users.photos']), userId: 'u1'));
    expect(t.takeException(), isNull);
    expect(find.text('من يتابعه'), findsWidgets);
    expect(find.text('صورة الغلاف'), findsWidgets);
  });
}
