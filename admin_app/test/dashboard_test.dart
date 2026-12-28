// الرئيسية: كل رقم يفتح مكانه، ولا تداخل على جوال صغير، ومن لا يملك صلاحية لا يُنقل.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/pages/ad_boards.dart';
import 'package:haraj_admin/pages/custom_content.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/brand.dart';
import 'package:haraj_admin/pages/admin_updates.dart';
import 'package:haraj_admin/pages/country_rules.dart';
import 'package:haraj_admin/pages/dashboard.dart';
import 'package:haraj_admin/pages/experience.dart';
import 'package:haraj_admin/pages/commerce.dart';
import 'package:haraj_admin/pages/market.dart';
import 'package:haraj_admin/pages/studio.dart';
import 'package:haraj_admin/pages/requests.dart';
import 'package:haraj_admin/pages/users.dart';
import 'package:haraj_admin/nav.dart';
import 'package:haraj_admin/sections.dart';
import 'package:haraj_admin/session.dart';
import 'package:haraj_admin/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

final Map<String, dynamic> _fx = jsonDecode(File('test/fixtures/admin_fixtures.json').readAsStringSync()) as Map<String, dynamic>;
final _shot = GlobalKey();

AdminSession _session({List<String> perms = const [], List<String> env = const [], List<String> countries = const []}) => AdminSession(defaultBaseUrl: 'https://fixture.test')
  ..api.token = 'fixture-token'
  ..profile = AdminProfile(username: 'fixture', role: countries.isEmpty ? 'owner' : 'custom', roleLabel: '', permissions: perms, envPermissions: env, countries: countries);

/// للقطات: خط الأعلام احتياطي للنصوص.
ThemeData _theme() {
  final t = buildAdminTheme();
  return t.copyWith(textTheme: t.textTheme.apply(fontFamilyFallback: const ['NotoColorEmoji']));
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _save(WidgetTester t, String name) async {
  final dir = Platform.environment['UI_SHOTS'] ?? '';
  if (dir.isEmpty) return;
  await t.runAsync(() async {
    final img = await (_shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
    File('$dir/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
  });
}

final paths = <String>[];

Map<String, dynamic> _data() {
  final labels = [for (var i = 0; i < 7; i++) '2026-12-${19 + i}'];
  return {
    ...asMap(_fx['/api/admin/dashboard']),
    'labels': labels,
    'series': {'users': [12, 18, 9, 22, 31, 27, 40], 'listings': [30, 41, 28, 52, 44, 61, 58], 'orders': [5, 9, 7, 12, 15, 11, 19], 'opens': [210, 260, 240, 300, 340, 390, 420]},
    'todo': [
      {'id': 'late', 'page': 'requests', 'count': 2, 'args': {'kind': 'shipping', 'status': 'late'}},
      {'id': 'support', 'page': 'tickets', 'count': 5, 'args': {'status': 'waiting'}},
      {'id': 'partners', 'page': 'partners', 'count': 3, 'args': {'status': 'pending'}},
      {'id': 'monSecurity', 'page': 'monSecurity', 'count': 1, 'args': <String, dynamic>{}},
    ],
    'users': {'total': 4820, 'fresh': 159, 'before': 121, 'online': 64, 'active': 1310, 'banned': 17, 'verified': 382, 'idle': 640, 'restricted': 9, 'types': {'customer': 4390, 'driver': 268, 'business': 162, 'moderator': 6}},
    'market': {'active': 2140, 'fresh': 314, 'before': 352, 'auctions': 36, 'featured': 88, 'hidden': 21, 'sold': 940, 'comments': 512, 'bids': 188, 'expiring': 57, 'nophoto': 12, 'noplace': 140, 'top': [
      {'id': 'cars', 'name': 'سيارات', 'count': 820}, {'id': 'furniture', 'name': 'أثاث', 'count': 410}, {'id': 'phones', 'name': 'هواتف', 'count': 260},
    ]},
    'flows': [
      {'kind': 'shipping', 'total': 610, 'fresh': 42, 'before': 30, 'open': 9, 'minutes': 64, 'status': {'pending': 4, 'assigned': 2, 'onTheWay': 3, 'delivered': 29, 'cancelled': 4}},
      {'kind': 'cart', 'total': 330, 'fresh': 31, 'before': 22, 'open': 6, 'minutes': 47, 'status': {'pending': 2, 'accepted': 3, 'ready': 1, 'delivered': 22, 'rejected': 1, 'cancelled': 2}},
      {'kind': 'purchase', 'total': 120, 'fresh': 5, 'before': 8, 'open': 2, 'status': {'pending': 2, 'accepted': 3}},
    ],
    'hours': [2, 1, 0, 0, 1, 3, 6, 9, 14, 18, 20, 17, 15, 16, 19, 24, 30, 36, 41, 47, 52, 44, 28, 12],
    'services': {'ride': 18, 'parcel': 11, 'transport': 5, 'delivery': 8},
    'care': {'tickets': {'total': 300, 'fresh': 24, 'before': 30, 'open': 9, 'waiting': 5}, 'reports': {'total': 80, 'fresh': 6, 'before': 4, 'open': 2}},
    'jobs': {'total': 90, 'fresh': 12, 'before': 9, 'active': 48},
    'drivers': {'online': 23, 'total': 268},
    'countries': [
      {'id': 'SA', 'name': 'السعودية', 'users': 3100, 'fresh': 92, 'online': 41, 'listings': 1490, 'orders': 51},
      {'id': 'SD', 'name': 'السودان', 'users': 1120, 'fresh': 48, 'online': 17, 'listings': 430, 'orders': 18},
      {'id': 'EG', 'name': 'مصر', 'users': 600, 'fresh': 19, 'online': 6, 'listings': 220, 'orders': 9},
    ],
    'money': {'revenue': 18450, 'revenueFresh': 1260, 'completed': 412, 'refunded': 6, 'coinsSold': 73800, 'granted': 1500, 'spent': 9200},
    'app': {'devices': 5900, 'activeDevices': 2100, 'installs': 240, 'chats': 3300},
  };
}

Future<void> _pump(WidgetTester t, Widget page, {double width = 390, double height = 4200, double scale = 1}) async {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(RepaintBoundary(
    key: _shot,
    child: MaterialApp(
      key: UniqueKey(),
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: Directionality(textDirection: TextDirection.rtl, child: child!)),
      home: Scaffold(body: page),
    ),
  ));
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
  await _settle(t);
}

StatTile tester(WidgetTester t, String label) => t.widget<StatTile>(find.widgetWithText(StatTile, label));

void main() {
  setUpAll(() async {
    final font = File('../assets/fonts/Tajawal-Regular.ttf').readAsBytes().then((b) => ByteData.sublistView(b));
    await (FontLoader('Tajawal')..addFont(font)).load();
    // للقطات فقط: الرموز والأعلام بشكلها الحقيقي.
    for (final (name, path) in [('MaterialIcons', Platform.environment['ICONS_FONT']), ('NotoColorEmoji', Platform.environment['EMOJI_FONT'])]) {
      if (path != null) await (FontLoader(name)..addFont(File(path).readAsBytes().then((b) => ByteData.sublistView(b)))).load();
    }
  });

  setUp(() {
    paths.clear();
    SharedPreferences.setMockInitialValues({});
    PermissionCatalog.apply(asMap(_fx['/api/admin/me']));
    AdminApi.testTransport = (method, path, body) async {
      paths.add(path);
      final base = path.split('?').first;
      if (base == '/api/admin/dashboard') return (200, jsonEncode(_data()));
      final x = _fx[path] ?? _fx[base];
      return x == null ? (404, '{}') : (200, jsonEncode(x));
    };
  });

  testWidgets('كل رقم يفتح صفحته بتصفيته، والمدة تُطلب من الخادم', (t) async {
    await _pump(t, DashboardPage(session: _session()));
    expect(t.takeException(), isNull);
    await _save(t, 'home');
    Future<void> opens(Finder f, Type page, String query) async {
      await t.tap(f.first);
      await _settle(t);
      expect(find.byType(page), findsOneWidget);
      expect(paths.any((p) => p.contains(query)), isTrue, reason: '$query في $paths');
      Navigator.of(t.element(find.byType(page))).pop();
      await _settle(t);
      paths.clear();
    }

    await opens(find.text('مندوبون متأخرون بلا متابعة'), RequestsPage, 'kind=shipping&status=late');
    await opens(find.text('حسابات أعمال وسائقون جدد'), PartnersPage, 'status=pending');
    await opens(find.widgetWithText(StatTile, 'محظورون'), UsersPage, 'filter=banned');
    await opens(find.widgetWithText(StatTile, 'متصلون الآن'), UsersPage, 'filter=online');
    await opens(find.text('سائقون ومندوبون'), UsersPage, 'type=driver');
    await opens(find.text('يُحضَّر'), RequestsPage, 'kind=cart&status=accepted');
    await opens(find.text('السودان'), CountryRulePage, '/api/admin/countries');
    Navigator.of(t.element(find.byType(CountryRulesPage))).pop();
    await _settle(t);
    await opens(find.text('1,120'), UsersPage, 'country=SD');
    await opens(find.text('بلا صور'), ListingsPage, 'only=nophoto');
    await opens(find.text('طرود'), RequestsPage, 'service=parcel');
    await t.tap(find.byIcon(Icons.tune_rounded));
    await _settle(t);
    await _save(t, 'options');
    await t.tap(find.text('30 يوماً'));
    await _settle(t);
    expect(paths.last, '/api/admin/dashboard?days=30');
    await t.tap(find.descendant(of: find.byType(SwitchListTile), matching: find.text('المال')));
    await _settle(t);
    await t.tap(find.byIcon(Icons.close_rounded));
    await _settle(t);
    expect(find.text('الإيرادات (ر.س)'), findsNothing, reason: 'أُخفي من الخيارات');
    expect((await SharedPreferences.getInstance()).getStringList('dashHidden'), ['money']);
    await t.tap(find.byKey(const ValueKey('bar3')));
    await t.pump();
    expect(find.text('يوم 22/12'), findsOneWidget);
    await t.ensureVisible(find.widgetWithText(ChoiceChip, 'السوق'));
    await _settle(t);
    await t.tap(find.widgetWithText(ChoiceChip, 'السوق'));
    await _settle(t);
    expect(find.text('مزادات جارية'), findsOneWidget);
    expect(find.text('متصلون الآن'), findsNothing, reason: 'القسم المختار وحده');
  });

  testWidgets('لا تداخل على جوال صغير بخط كبير، ولا انتقال بلا صلاحية', (t) async {
    await _pump(t, DashboardPage(session: _session()), width: 320, height: 4200, scale: 1.3);
    expect(t.takeException(), isNull);
    await _save(t, 'home_small');
    await _pump(t, DashboardPage(session: _session(perms: ['dashboard.view'], countries: ['SD'])));
    expect(tester(t, 'المستخدمون').onTap, isNull);
  });

  testWidgets('لوحة الدولة ورسالة التحديث', (t) async {
    final d = asMap(_fx['/api/admin/countries']);
    await _pump(t, CountryRulePage(session: _session(), data: d, id: 'SA'), height: 1000);
    expect(t.takeException(), isNull);
    await _save(t, 'desk');
    addTearDown(() => AdminBrand.apply({'update': <String, dynamic>{}}));
    AdminBrand.build = 170;
    for (final style in ['sheet', 'dialog', 'full']) {
      SharedPreferences.setMockInitialValues({});
      AdminBrand.apply({'update': {'mode': 'optional', 'latest': 197, 'min': 0, 'message': 'الرئيسية الجديدة وبيئة مستقلة لكل دولة.', 'title': 'نسخة جديدة جاهزة', 'style': style, 'remindHours': 24, 'url': 'https://fixture.test/x'}});
      await _pump(t, AdminUpdatePrompt(key: UniqueKey(), child: DashboardPage(session: _session())), height: 820);
      expect(find.text('نسخة جديدة جاهزة'), findsOneWidget);
      expect(t.takeException(), isNull);
      await _save(t, 'update_$style');
    }
  });

  testWidgets('قسم الشريطين بلا تداخل على الجوال الضيق', (t) async {
    for (final (w, scale, name) in [(390.0, 1.0, 'bars'), (320.0, 1.3, 'bars_small')]) {
      await _pump(t, DesignStudioPage(key: UniqueKey(), session: _session(), part: 'bars'), width: w, height: 2600, scale: scale);
      expect(t.takeException(), isNull);
      await _save(t, name);
      await t.tap(find.text('الأيقونات').first);
      await _settle(t);
      expect(t.takeException(), isNull);
      expect(find.text('ترتيب التبويبات وإخفاؤها'), findsOneWidget);
      await _save(t, '${name}_icons');
      await t.dragUntilVisible(find.text('محتوى الشريط العلوي'), find.ancestor(of: find.text('الأيقونات').first, matching: find.byType(ListView)).first, const Offset(80, 0));
      await _settle(t);
      await t.tap(find.text('محتوى الشريط العلوي'));
      await _settle(t);
      expect(t.takeException(), isNull);
      await _save(t, '${name}_user');
      expect(find.text('تعديل كلمات الترحيب'), findsOneWidget);
    }
  });

  testWidgets('قسم الخرائط وشاشات التوصيل: كل صفحاته بلا تداخل على الجوال الضيق', (t) async {
    for (final (w, scale, size) in [(390.0, 1.0, ''), (320.0, 1.3, '_small')]) {
      for (final id in ['mapLook', 'deliveryLook', 'deliveryOrder', 'deliveryCodes']) {
        final node = [for (final g in adminTree) for (final p in g.leaves(_session())) if (p.last.id == id) p.last].single;
        await _pump(t, NodeView(key: UniqueKey(), node: node, session: _session()), width: w, height: 1500, scale: scale);
        expect(t.takeException(), isNull, reason: '$id $w');
        final must = {'mapLook': 'أشكال جاهزة', 'deliveryLook': 'أشكال جاهزة', 'deliveryOrder': 'أزرار الخرائط', 'deliveryCodes': 'خطوات الرمز'}[id]!;
        expect(find.textContaining(must), findsWidgets, reason: id);
        await _save(t, '$id$size');
      }
    }
  });

  testWidgets('هوية التطبيق: تبديل الشكل دون تحديث، وتجربته على حساب واحد', (t) async {
    final sent = <Map<String, dynamic>>[];
    const url = 'https://fixture.test/api/media/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
    final before = AdminApi.testTransport;
    addTearDown(() => AdminApi.testTransport = before);
    AdminApi.testTransport = (method, path, body) async {
      if (method == 'PUT') sent.add(jsonDecode(jsonEncode(body)) as Map<String, dynamic>);
      return (200, jsonEncode({
        'ok': true,
        'inAppName': 'حراج السعودية',
        'lookSlots': 6,
        'trialName': '',
        'branding': {
          'appName': 'حراج السعودية', 'iconUrl': '', 'iconBg': '#FFFFFF', 'adaptive': true, 'splashColor': '', 'activeLook': 0, 'trialUserId': '',
          'looks': [
            {'slot': 1, 'name': 'حراج رمضان', 'iconUrl': url, 'iconBg': '#0A7A5A'},
            {'slot': 2, 'name': 'حراج اليوم الوطني', 'iconUrl': url, 'iconBg': '#166534'},
          ],
        },
      }));
    };
    for (final (w, scale, name) in [(320.0, 1.3, 'brand_small'), (390.0, 1.0, 'brand')]) {
      await _pump(t, BrandingPage(key: UniqueKey(), session: _session()), width: w, height: 1900, scale: scale);
      await t.tap(find.text('حراج رمضان'));
      await _settle(t);
      expect(t.takeException(), isNull);
      expect(find.text('تجربة على حساب واحد أولاً'), findsOneWidget);
      await _save(t, name);
    }
    // تشغيل التجربة بلا حساب لا ينشر الشكل للجميع بالخطأ.
    await t.tap(find.text('تجربة على حساب واحد أولاً'));
    await _settle(t);
    await t.tap(find.text('حفظ'));
    await _settle(t);
    expect(sent, isEmpty);
    await t.tap(find.text('تجربة على حساب واحد أولاً'));
    await _settle(t);
    await t.tap(find.text('حفظ'));
    await _settle(t);
    expect(sent, [{'activeLook': 1}]);
  });

  testWidgets('لوحات الإعلانات ومعالم الدول: بلا تداخل على الشاشات الصغيرة', (t) async {
    final fx = jsonDecode(File('test/fixtures/admin_fixtures.json').readAsStringSync()) as Map;
    AdminApi.testTransport = (m, path, b) async => (200, jsonEncode(fx[path] ?? {'ok': true}));
    for (final (w, scale, name) in [(320.0, 1.3, 'small'), (390.0, 1.0, 'wide')]) {
      await _pump(t, LandmarksPage(key: UniqueKey(), session: _session()), width: w, height: 1500, scale: scale);
      expect(t.takeException(), isNull);
      expect(find.text('جبل الفيل'), findsOneWidget);
      await _save(t, 'landmarks_$name');
      await _pump(t, CustomContentPage(key: UniqueKey(), session: _session(), id: 'boards'), width: w, height: 1500, scale: scale);
      await t.tap(find.text('إضافة لوحة'));
      await _settle(t);
      for (final part in ['المكان والموعد', 'الحجم والشكل', 'الحركة']) {
        await t.ensureVisible(find.text(part));
        await _settle(t);
        await t.tap(find.text(part));
        await _settle(t);
      }
      expect(t.takeException(), isNull);
      await _save(t, 'board_$name');
    }
  });
}
