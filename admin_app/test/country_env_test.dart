// بيئة الدولة في تطبيق الإدارة: القائمة أعلى التطبيق، وما يظهر داخلها، ورمز الدولة مع كل طلب.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/main.dart';
import 'package:haraj_admin/nav.dart';
import 'package:haraj_admin/pages/admins.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:haraj_admin/sections.dart';
import 'package:haraj_admin/session.dart';
import 'package:haraj_admin/ui.dart';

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

Set<String> _pages(AdminSession s) => {for (final g in adminTree) for (final p in g.leaves(s)) p.last.id};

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
    PermissionCatalog.apply(asMap(_fx['/api/admin/me']));
    AdminApi.testTransport = (method, path, body) async {
      if (path == '/api/admin/me') return (404, '{}');
      return _fx[path] == null ? (404, '{}') : (200, jsonEncode(_fx[path]));
    };
  });

  AdminNode page(String id) => adminTree.expand((g) => g.children).expand((c) => c.isLeaf ? [c] : c.children).firstWhere((c) => c.id == id);

  test('المالك يرى اللوحة كاملة داخل أي دولة، والصفحات المشتركة معلَّمة', () async {
    final s = _session();
    final all = _pages(s);
    await s.setCountry('SD', 'السودان');
    expect(_pages(s), all);
    expect(s.can('keys.manage'), isTrue);
    for (final id in ['keys', 'admins', 'backups', 'categories', 'packages', 'maps', 'branding', 'badges', 'ids', 'pushSettings']) {
      expect(page(id).sharedIn(s), isTrue, reason: id);
    }
    for (final id in ['content', 'texts', 'music', 'permissions', 'messages', 'sounds', 'themes', 'trips', 'studio', 'bars', 'mapLook', 'deliveryLook', 'deliveryOrder', 'deliveryCodes', 'controlCenter', 'tiles', 'users', 'payments', 'popups', 'account']) {
      expect(page(id).sharedIn(s), isFalse, reason: id);
    }
  });

  test('مدير دولة بكل الصلاحيات: لوحة كاملة لدولته بلا ما يخص كل الدول', () async {
    final s = _session(perms: [...PermissionCatalog.scoped], env: [...PermissionCatalog.env], countries: ['SD']);
    await s.setCountry('SD', 'السودان');
    final mine = _pages(s);
    expect(mine, containsAll(['dashboard', 'users', 'kyc', 'partners', 'listings', 'jobs', 'mainSections', 'listingFields', 'requests', 'live', 'trips', 'tickets', 'reports', 'chats', 'payments', 'dues', 'popups', 'push', 'sounds', 'messages', 'controlCenter', 'features', 'actions', 'permissions', 'geo', 'countryRules', 'bars', 'studio', 'mapLook', 'deliveryLook', 'deliveryOrder', 'deliveryCodes', 'themes', 'content', 'appTexts', 'texts', 'layouts', 'boards', 'landmarks', 'tiles', 'options', 'music', 'audit']));
    for (final id in ['keys', 'admins', 'backups', 'build', 'branding', 'dbTables', 'adminSecurity', 'packages', 'categories']) {
      expect(mine, isNot(contains(id)), reason: id);
    }
    expect([for (final g in adminTree) for (final p in g.leaves(s)) p.last.sharedIn(s)], everyElement(isFalse));
  });

  test('مدير دولتين: إعداداتهما ظاهرة وتطلب اختيار الدولة، وبصلاحياته فقط', () async {
    final s = _session(perms: ['users.view'], env: ['texts.edit', 'layout.edit'], countries: ['SD', 'EG']);
    expect(_pages(s), containsAll(['users', 'appTexts', 'layouts']));
    expect(page('appTexts').needsCountry(s), isTrue);
    expect(page('users').needsCountry(s), isFalse);
    expect(s.canSwitchCountry, isTrue);
    await s.setCountry('SD', 'السودان');
    expect(_pages(s), containsAll(['users', 'appTexts', 'layouts']));
    expect(page('appTexts').needsCountry(s), isFalse);
    expect(_pages(s), isNot(contains('controlCenter')));
    expect(_pages(s), isNot(contains('studio')));
    expect(_session(countries: ['SD']).canSwitchCountry, isFalse);
  });

  Future<void> show(WidgetTester t, Widget child, {double w = 390, double scale = 1}) async {
    t.view.physicalSize = Size(w, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(RepaintBoundary(
      key: _shot,
      child: MaterialApp(
        key: UniqueKey(),
        debugShowCheckedModeBanner: false,
        theme: _theme(),
        builder: (context, c) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: Directionality(textDirection: TextDirection.rtl, child: c!)),
        home: Scaffold(body: child),
      ),
    ));
    await _settle(t);
  }

  testWidgets('إضافة مدير دولة: الدولة أولاً ثم كل الصلاحيات أو محددة، وتُرسل كما اختيرت', (t) async {
    final sent = <Map<String, dynamic>>[];
    final base = AdminApi.testTransport!;
    AdminApi.testTransport = (method, path, body) async {
      if (method == 'POST' && path == '/api/admin/admins') {
        sent.add(body!);
        return (200, '{"ok":true}');
      }
      return base(method, path, body);
    };
    for (final (w, scale) in [(320.0, 1.3), (390.0, 1.0)]) {
      await show(t, AdminsPage(session: _session()), w: w, scale: scale);
      await t.tap(find.byKey(const ValueKey('add-country-admin')));
      await _settle(t);
      await t.enterText(find.widgetWithText(TextField, 'اسم المستخدم'), 'sudan');
      await t.enterText(find.widgetWithText(TextField, 'كلمة المرور'), 'fake-pass-1');
      Future<void> save() async {
        await t.ensureVisible(find.text('حفظ'));
        await t.tap(find.text('حفظ'));
        await _settle(t);
      }

      await save();
      expect(sent, isEmpty, reason: 'لا حفظ بلا دولة');
      await t.pump(const Duration(seconds: 5));
      await t.ensureVisible(find.byKey(const ValueKey('admin-country')));
      await t.tap(find.byKey(const ValueKey('admin-country')));
      await _settle(t);
      await t.enterText(find.byType(TextField).last, 'السودان');
      await _settle(t);
      await t.tap(find.byKey(const ValueKey('SD')));
      await _settle(t);
      await t.tap(find.widgetWithText(FilledButton, 'اختيار').evaluate().isEmpty ? find.byType(FilledButton).last : find.widgetWithText(FilledButton, 'اختيار'));
      await _settle(t);
      if (w == 390) await _save(t, 'country_admin');
      if (w == 390) {
        await t.ensureVisible(find.text('صلاحيات محددة'));
        await t.tap(find.text('صلاحيات محددة'));
        await _settle(t);
        await _save(t, 'country_admin_custom');
        await t.ensureVisible(find.text('تحديد الكل'));
        await t.tap(find.text('تحديد الكل'));
        await _settle(t);
      }
      await save();
      expect(sent, hasLength(1));
      final b = sent.removeLast();
      expect((b['limits'] as Map)['countries'], ['SD']);
      expect(b['role'], w == 390 ? 'custom' : 'country');
      if (w == 390) expect({...b['permissions'] as List}, {...PermissionCatalog.scoped, ...PermissionCatalog.env});
      await t.pump(const Duration(seconds: 5));
    }
  });

  testWidgets('سطر الصفحة يوضح أين يصل التعديل، ويعيدها كما في كل الدول', (t) async {
    final reset = <String>[];
    final base = AdminApi.testTransport!;
    AdminApi.testTransport = (method, path, body) async {
      if (path == '/api/admin/control/reset') {
        reset.add('$path $body');
        return (200, '{"ok":true}');
      }
      return base(method, path, body);
    };
    final s = _session();
    await s.setCountry('SD', 'السودان');
    for (final (w, scale) in [(320.0, 1.3), (390.0, 1.0)]) {
      await show(t, NodeView(node: page('branding'), session: s), w: w, scale: scale);
      expect(find.byKey(const ValueKey('page-shared')), findsOneWidget);
      if (w == 390) await _save(t, 'page_shared');
      await show(t, NodeView(node: page('content'), session: s), w: w, scale: scale);
      expect(find.byKey(const ValueKey('page-country')), findsOneWidget);
      if (w == 390) await _save(t, 'page_country');
    }
    await t.tap(find.text('كما في كل الدول'));
    await _settle(t);
    await t.tap(find.text('إرجاع'));
    await _settle(t);
    expect(reset.single, contains('page:content'));
    final two = _session(env: ['texts.edit'], countries: ['SD', 'EG']);
    await show(t, NodeView(node: page('appTexts'), session: two));
    expect(find.text('اختيار الدولة'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('القائمة المنسدلة تختار الدولة وتعود لكل الدول، بلا تداخل', (t) async {
    SharedPreferences.setMockInitialValues({});
    final issues = <String>[];
    final old = FlutterError.onError;
    FlutterError.onError = (d) => issues.add(d.exceptionAsString().split('\n').first);
    try {
    for (final (w, scale) in [(320.0, 1.3), (390.0, 1.0)]) {
      t.view.physicalSize = Size(w, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      NavMemory.selected.clear();
      final s = _session();
      await t.pumpWidget(RepaintBoundary(
        key: _shot,
        child: MaterialApp(
          key: ValueKey(w),
          debugShowCheckedModeBanner: false,
          theme: _theme(),
          builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: Directionality(textDirection: TextDirection.rtl, child: child!)),
          home: AdminShell(session: s),
        ),
      ));
      await _settle(t);
      expect(find.text('كل الدول'), findsOneWidget);
      if (w == 390) await _save(t, 'env_all');
      await t.tap(find.byKey(const ValueKey('env-bar')));
      await _settle(t);
      await t.enterText(find.byType(TextField).last, 'السودان');
      await _settle(t);
      if (w == 390) await _save(t, 'env_pick');
      await t.tap(find.byKey(const ValueKey('SD')));
      await _settle(t);
      expect(s.country, 'SD');
      expect(s.api.country, 'SD');
      expect(find.text('لوحة تطبيق هذه الدولة'), findsOneWidget);
      if (w == 390) await _save(t, 'env_sudan');
      final design = adminTree.firstWhere((g) => g.id == 'market');
      await NavMemory.select([design, design.children.firstWhere((c) => c.id == 'mainSections')]);
      await t.tap(find.byTooltip('Open navigation menu').evaluate().isEmpty ? find.byIcon(Icons.menu) : find.byTooltip('Open navigation menu'));
      await _settle(t);
      if (w == 390) await _save(t, 'env_menu');
      await t.scrollUntilVisible(find.text('الأمان والصلاحيات'), 200, scrollable: find.descendant(of: find.byType(Drawer), matching: find.byType(Scrollable)).last);
      expect(find.text('الأمان والصلاحيات'), findsOneWidget);
      await t.tapAt(const Offset(4, 400));
      await _settle(t);
      await t.tap(find.byKey(const ValueKey('env-bar')));
      await _settle(t);
      await t.tap(find.byKey(const ValueKey('')));
      await _settle(t);
      expect(s.country, '');
    }
    } finally {
      FlutterError.onError = old;
    }
    expect(issues, isEmpty);
  });
}
