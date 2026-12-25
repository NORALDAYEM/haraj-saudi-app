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

  test('داخل بيئة دولة لا يظهر ما يخص كل الدول', () async {
    final s = _session();
    expect(_pages(s), containsAll(['keys', 'controlCenter', 'studio', 'geo', 'backups', 'admins']));
    await s.setCountry('SD', 'السودان');
    final inside = _pages(s);
    expect(inside, containsAll(['controlCenter', 'bars', 'studio', 'mainSections', 'tiles', 'layouts', 'appTexts', 'priceRules', 'countryRules', 'users', 'listings', 'account']));
    for (final id in ['keys', 'admins', 'backups', 'versions', 'categories', 'packages', 'maps', 'content', 'branding', 'build', 'schedule', 'dbTables']) {
      expect(inside, isNot(contains(id)), reason: id);
    }
    expect(s.can('keys.manage'), isFalse);
  });

  test('مدير دولتين: إعداداتهما تُفتح بعد اختيار الدولة، وبصلاحياته فقط', () async {
    final s = _session(perms: ['users.view'], env: ['texts.edit', 'layout.edit'], countries: ['SD', 'EG']);
    expect(_pages(s), contains('users'));
    expect(_pages(s), isNot(contains('appTexts')));
    expect(s.canSwitchCountry, isTrue);
    await s.setCountry('SD', 'السودان');
    expect(_pages(s), containsAll(['users', 'appTexts', 'layouts']));
    expect(_pages(s), isNot(contains('controlCenter')));
    expect(_pages(s), isNot(contains('studio')));
    expect(_session(countries: ['SD']).canSwitchCountry, isFalse);
  });

  testWidgets('القائمة المنسدلة تختار الدولة وتعود لكل الدول، بلا تداخل', (t) async {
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
      expect(find.text('التعديل لهذه الدولة وحدها'), findsOneWidget);
      if (w == 390) await _save(t, 'env_sudan');
      final design = adminTree.firstWhere((g) => g.id == 'market');
      await NavMemory.select([design, design.children.firstWhere((c) => c.id == 'mainSections')]);
      await t.tap(find.byTooltip('Open navigation menu').evaluate().isEmpty ? find.byIcon(Icons.menu) : find.byTooltip('Open navigation menu'));
      await _settle(t);
      if (w == 390) await _save(t, 'env_menu');
      expect(find.text('الأمان والصلاحيات'), findsNothing);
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
