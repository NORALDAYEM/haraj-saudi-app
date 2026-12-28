// صفحات العمليات: جسم الطلبات، رفض السعر الفارغ، إخفاء الأزرار حسب الصلاحية، ومنع الضغط المزدوج.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/nav.dart';
import 'package:haraj_admin/pages/backups.dart';
import 'package:haraj_admin/pages/badges.dart';
import 'package:haraj_admin/pages/dashboard.dart';
import 'package:haraj_admin/pages/ids.dart';
import 'package:haraj_admin/pages/market.dart';
import 'package:haraj_admin/pages/notifications.dart';
import 'package:haraj_admin/pages/payments.dart';
import 'package:haraj_admin/pages/requests.dart';
import 'package:haraj_admin/pages/rides.dart';
import 'package:haraj_admin/pages/storage.dart';
import 'package:haraj_admin/pages/studio.dart';
import 'package:haraj_admin/pages/studio_bars.dart';
import 'package:haraj_admin/sections.dart';
import 'package:haraj_admin/session.dart';
import 'package:haraj_admin/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

final Map<String, dynamic> _fx = jsonDecode(File('test/fixtures/admin_fixtures.json').readAsStringSync()) as Map<String, dynamic>;

typedef Call = ({String method, String path, Map<String, dynamic> body});
final List<Call> calls = [];

void _server({Map<String, Object> reads = const {}, Future<void>? hold}) {
  calls.clear();
  AdminApi.testTransport = (method, path, body) async {
    final p = path.split('?').first;
    if (method == 'GET') {
      final d = reads[p] ?? _fx[p];
      return d == null ? (404, '{"error":"غير موجود","code":"NOT_FOUND"}') : (200, jsonEncode(d));
    }
    calls.add((method: method, path: path, body: body == null ? const {} : jsonDecode(jsonEncode(body)) as Map<String, dynamic>));
    if (hold != null) await hold;
    return (200, '{"ok":true}');
  };
}

AdminSession _session([List<String>? perms]) => AdminSession(defaultBaseUrl: 'https://fixture.test')
  ..api.token = 'fixture-token'
  ..profile = AdminProfile(username: 'fixture', role: perms == null ? 'owner' : 'custom', roleLabel: '', permissions: perms ?? const []);

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(WidgetTester t, Widget page, {Size size = const Size(420, 2400), double scale = 1}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: buildAdminTheme(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: Directionality(textDirection: TextDirection.rtl, child: child!),
    ),
    home: Scaffold(body: page),
  ));
  await _settle(t);
}

Future<void> _tap(WidgetTester t, String text) async {
  await t.ensureVisible(find.text(text).last);
  await t.tap(find.text(text).last);
  await _settle(t);
}

Finder _field(String label) => find.byWidgetPredicate((w) => w is TextField && w.decoration?.labelText == label);

const _user = {'userId': 'u-1', 'name': 'سالم التجريبي', 'avatarUrl': '', 'phone': '+966500000001'};
const _lookup = {'/api/admin/users/lookup': {'ok': true, 'users': [_user]}};

Future<void> _pickUser(WidgetTester t) async {
  await t.enterText(find.descendant(of: find.byType(UserPickerField), matching: find.byType(TextField)).first, 'سالم');
  await t.pump(const Duration(milliseconds: 400));
  await _settle(t);
  await _tap(t, 'سالم التجريبي');
}

const _dues = {
  '/api/admin/driver-dues': {
    'ok': true,
    'totals': {'due': 50, 'total': 80, 'settled': 30},
    'drivers': [
      {'driverId': 'd-1', 'name': 'سائق تجريبي', 'phone': '+966500000002', 'due': 50, 'total': 80, 'settled': 30, 'blocked': false}
    ],
  },
};

Map<String, Object> _listing({int bids = 0}) => {
      '/api/admin/listings': {
        'ok': true,
        'total': 1,
        'listings': [
          {
            'id': 'l-1', 'title': 'إعلان تجريبي', 'seller': 'بائع', 'phone': '+966500000003', 'priceSar': 900, 'status': 'active', 'rawStatus': 'active', //
            'isFeatured': false, 'isAuction': true, 'auction': {'open': true, 'bidCount': bids}, 'adminNote': 'ملاحظة سابقة', 'description': 'وصف',
          }
        ],
      },
    };

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    NavMemory.selected.clear();
  });

  group('driver dues', () {
    testWidgets('settle sends the typed amount once; empty amount is refused', (t) async {
      final gate = Completer<void>();
      _server(reads: _dues, hold: gate.future);
      await _pump(t, DuesPage(session: _session(['dues.settle'])));
      await _tap(t, 'تسجيل سداد');
      await t.enterText(_field('المبلغ المستلم'), '');
      await _tap(t, 'تسجيل');
      expect(calls, isEmpty);
      await t.enterText(_field('المبلغ المستلم'), '٢٠');
      await _tap(t, 'تسجيل');
      // الطلب ما زال معلقاً: الزر مقفل.
      await t.tap(find.byType(ActionButton).first, warnIfMissed: false);
      await _settle(t);
      expect(find.byType(AlertDialog), findsNothing);
      gate.complete();
      await _settle(t);
      expect(calls.single.path, '/api/admin/driver-dues/d-1/settle');
      expect(calls.single.body, {'amount': 20});
    });

    testWidgets('no settle button without dues.settle', (t) async {
      _server(reads: _dues);
      await _pump(t, DuesPage(session: _session(['payments.view'])));
      expect(find.text('سائق تجريبي'), findsOneWidget);
      expect(find.text('تسجيل سداد'), findsNothing);
    });
  });

  group('ride pricing', () {
    testWidgets('empty price is refused and only the change is sent', (t) async {
      _server();
      await _pump(t, RidesPage(session: _session(['ridePricing.edit'])), size: const Size(420, 6000));
      final price = find.byWidgetPredicate((w) => w is TextField && w.decoration?.suffixText == 'ر.س').first;
      await t.enterText(price, '');
      await _settle(t);
      await t.tap(find.byWidgetPredicate((w) => w is FilledButton).last);
      await _settle(t);
      expect(calls, isEmpty);
      await t.enterText(price, '77');
      await _settle(t);
      await t.tap(find.byWidgetPredicate((w) => w is FilledButton).last);
      await _settle(t);
      expect(calls.single.method, 'PUT');
      expect(calls.single.body.keys, ['vehicles']);
      final v = calls.single.body['vehicles'] as Map;
      expect(v.length, 1);
      expect(v.values.single, {'base': 77});
    });

    testWidgets('read only without ridePricing.edit', (t) async {
      _server();
      await _pump(t, RidesPage(session: _session(['settings.edit'])), size: const Size(420, 6000));
      expect(find.text('للعرض فقط'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });
  });

  testWidgets('premium id: empty tier price is refused', (t) async {
    _server();
    await _pump(t, IdsAdminPage(session: _session(['ids.manage'])), size: const Size(420, 6000));
    await t.enterText(_field('السعر بالعملات').first, '');
    await _settle(t);
    await t.tap(find.byType(FilledButton).last);
    await _settle(t);
    expect(calls, isEmpty);
    expect(find.text('منح الرقم'), findsNothing);
  });

  group('listing sheet', () {
    Future<void> open(WidgetTester t, List<String> perms, {int bids = 0}) async {
      _server(reads: _listing(bids: bids));
      await _pump(t, ListingsPage(session: _session(perms)));
      await _tap(t, 'إعلان تجريبي');
    }

    testWidgets('feature permission shows only the feature button', (t) async {
      await open(t, ['listings.feature']);
      expect(find.text('تمييز بعدد أيام تكتبه'), findsOneWidget);
      for (final x in ['إخفاء الإعلان', 'تعديل الإعلان', 'حذف الإعلان', 'إلغاء المزاد']) {
        expect(find.text(x), findsNothing, reason: x);
      }
      await _tap(t, 'تمييز بعدد أيام تكتبه');
      expect(calls, isEmpty);
      await t.enterText(_field('عدد الأيام'), '7');
      await t.pump();
      await _tap(t, 'تمييز');
      expect(calls.single.body, {'featuredDays': 7});
    });

    testWidgets('hiding does not resend an unchanged note', (t) async {
      await open(t, ['listings.manage']);
      await _tap(t, 'إخفاء الإعلان');
      expect(calls.single.method, 'PATCH');
      expect(calls.single.body, {'status': 'hidden'});
    });

    testWidgets('edit refuses an empty price and sends the change only', (t) async {
      await open(t, ['listings.edit']);
      await _tap(t, 'تعديل الإعلان');
      expect(t.widget<TextField>(_field('السعر')).enabled, isFalse, reason: 'السعر بصلاحية مستقلة');
      await t.pumpWidget(const SizedBox());
      await open(t, ['listings.manage', 'listings.edit', 'listings.price']);
      await _tap(t, 'تعديل الإعلان');
      await t.enterText(_field('السعر'), '');
      await _tap(t, 'حفظ');
      expect(calls, isEmpty);
      await t.enterText(_field('السعر'), '850');
      await _tap(t, 'حفظ');
      expect(calls.single.body, {'priceSar': 850});
    });

    testWidgets('cancel auction names the listing; locked with bids', (t) async {
      await open(t, ['listings.manage', 'listings.edit', 'auctions.cancel']);
      await _tap(t, 'إلغاء المزاد');
      expect(find.textContaining('«إعلان تجريبي»'), findsWidgets);
      expect(calls, isEmpty);
      await _tap(t, 'إلغاء المزاد');
      expect((calls.single.method, calls.single.path), ('DELETE', '/api/admin/listings/l-1/auction'));
      await t.pumpWidget(const SizedBox());
      await open(t, ['listings.manage', 'listings.edit', 'auctions.cancel'], bids: 3);
      expect(find.text('إلغاء المزاد'), findsNothing);
      expect(find.text('حذف الإعلان'), findsNothing);
    });
  });

  group('notifications', () {
    testWidgets('broadcast is confirmed with its title', (t) async {
      _server();
      await _pump(t, NotificationsPage(session: _session(['notifications.send', 'notifications.broadcast'])));
      await t.enterText(_field('العنوان'), 'عرض تجريبي');
      await _tap(t, 'إرسال');
      expect(calls, isEmpty);
      expect(find.textContaining('«عرض تجريبي»'), findsOneWidget);
      expect(find.text('إرسال إلى: كل المستخدمين'), findsOneWidget);
      await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('إرسال')));
      await t.pump(const Duration(milliseconds: 400));
      expect(calls.single.body, {'title': 'عرض تجريبي', 'body': '', 'audience': 'all', 'scope': 'all', 'layout': 'normal'});
    });

    testWidgets('without broadcast only a chosen user', (t) async {
      _server(reads: _lookup);
      await _pump(t, NotificationsPage(session: _session(['notifications.send'])));
      expect(find.text('كل المستخدمين'), findsNothing);
      await t.enterText(_field('العنوان'), 'تنبيه');
      await _tap(t, 'إرسال');
      expect(calls, isEmpty);
      await t.pump(const Duration(seconds: 5));
      await _pickUser(t);
      await _tap(t, 'إرسال');
      expect(calls.single.body['audience'], 'u-1');
    });
  });

  testWidgets('badge grant sends user and level after a named confirm', (t) async {
    _server(reads: {
      ..._lookup,
      '/api/admin/badges': {
        'ok': true,
        'metrics': <String, dynamic>{},
        'badges': [
          {'id': 'vip_test', 'name': 'شارة تجريبية', 'kind': 'manual', 'icon': 'star', 'active': true, 'holders': 0, 'levels': [{'name': 'ذهبي', 'threshold': 0, 'color': '#F5B942'}]}
        ],
      },
    });
    await _pump(t, BadgesPage(session: _session(['badges.grant'])));
    expect(find.text('شارة جديدة'), findsNothing);
    await _tap(t, 'شارة تجريبية');
    expect(find.text('حفظ الشارة'), findsNothing);
    await _pickUser(t);
    await _tap(t, 'منح الشارة');
    expect(find.textContaining('«سالم التجريبي»'), findsOneWidget);
    await _tap(t, 'منح');
    expect(calls.single.path, '/api/admin/badges/vip_test/grant');
    expect(calls.single.body, {'userId': 'u-1', 'level': 0, 'hidden': false});
  });

  testWidgets('cloud actions need storage.backup', (t) async {
    _server();
    await _pump(t, CloudStoragePage(session: _session(['storage.view'])));
    expect(find.text('نقل الملفات القديمة'), findsNothing);
    await _pump(t, const SizedBox());
    await _pump(t, CloudStoragePage(session: _session(['storage.view', 'storage.backup'])));
    expect(find.text('نقل الملفات القديمة'), findsOneWidget);
  });

  group('backups', () {
    const groups = [
      {'id': 'accounts', 'label': 'المستخدمون والمحافظ', 'hint': 'الحسابات'},
      {'id': 'market', 'label': 'الإعلانات والطلبات', 'hint': 'المزادات'},
    ];
    const keep = 'backups/keep-2026-12-24T09-39-00-000Z_eA.json.gz';
    const reads = <String, Object>{
      '/api/admin/backups': {
        'ok': true, 'configured': true, 'groups': groups, 'nextAt': '2026-12-25T00:00:00.000Z', 'safety': [], //
        'plan': {'enabled': true, 'mode': 'hours', 'hours': 6, 'time': '03:00', 'days': [0, 1, 2, 3, 4, 5, 6], 'groups': ['accounts', 'market'], 'keep': 30},
        'last': {'at': '2026-12-24T09:39:00.000Z', 'same': false, 'changed': ['listings'], 'bytes': 900},
        'permanent': [{'key': keep, 'name': 'قبل العيد', 'size': 52000, 'at': '2026-12-24T09:39:00.000Z'}],
        'points': [{'key': 'backups/auto-2026-12-24T09-39-00-000Z.json.gz', 'size': 300, 'at': '2026-12-24T09:39:00.000Z'}],
      },
      '/api/admin/storage/backup-info': {
        'ok': true,
        'info': {'groups': ['accounts', 'market'], 'users': 37, 'listings': 12, 'chats': 4, 'coins': 90, 'keys': 0, 'readableKeys': 0, 'current': {'users': 0, 'listings': 0}},
      },
    };

    testWidgets('restore shows what the copy holds and sends the chosen sections only', (t) async {
      _server(reads: reads);
      await _pump(t, BackupsPage(session: _session(['storage.backup'])));
      expect(find.byTooltip('استرداد'), findsNothing);
      await _pump(t, const SizedBox());
      await _pump(t, BackupsPage(session: _session()), scale: 1.4);
      await t.tap(find.byTooltip('استرداد').last);
      await _settle(t);
      expect(find.textContaining('37 مستخدم'), findsOneWidget);
      expect(calls, isEmpty);
      await _tap(t, 'المستخدمون والمحافظ');
      await _tap(t, 'استرداد');
      expect(calls.single.path, '/api/admin/storage/restore');
      expect(calls.single.body, {'key': keep, 'groups': ['market']});
    });

    testWidgets('small phone with large text: nothing overflows', (t) async {
      _server(reads: reads);
      await _pump(t, BackupsPage(session: _session()), size: const Size(360, 740), scale: 1.4);
      await t.ensureVisible(find.byTooltip('استرداد').first);
      await _settle(t);
      await t.tap(find.byTooltip('استرداد').first);
      await _settle(t);
      expect(t.takeException(), isNull);
      await _tap(t, 'إلغاء');
      await t.drag(find.byType(ListView).first, const Offset(0, 900));
      await _settle(t);
      await _tap(t, 'ضبط الجدول والأقسام');
      await _tap(t, 'وقت محدد');
      expect(t.takeException(), isNull);
    });

    testWidgets('a permanent copy needs a name, and the plan saves the chosen time, days and sections', (t) async {
      _server(reads: reads);
      await _pump(t, BackupsPage(session: _session()));
      await _tap(t, 'حفظ نسخة دائمة');
      await _tap(t, 'حفظ النسخة');
      expect(calls, isEmpty);
      await t.enterText(_field('اسم النسخة'), 'رمضان');
      await _settle(t);
      await _tap(t, 'حفظ النسخة');
      expect(calls.single.body, {'name': 'رمضان', 'groups': ['accounts', 'market']});
      calls.clear();
      await t.pump(const Duration(seconds: 6));
      await _settle(t);
      await _tap(t, 'ضبط الجدول والأقسام');
      await _tap(t, 'وقت محدد');
      await _tap(t, 'الجمعة');
      await _tap(t, 'الإعلانات والطلبات');
      await t.enterText(_field('كم نسخة دورية تبقى'), '١٠');
      await _tap(t, 'حفظ الجدول');
      expect(calls.single.path, '/api/admin/backups/plan');
      expect(calls.single.body, {'enabled': true, 'mode': 'time', 'hours': 6, 'time': '03:00', 'days': [0, 1, 2, 3, 4, 6], 'groups': ['accounts'], 'keep': 10});
    });
  });

  testWidgets('studio default goes to the draft and keeps other edits', (t) async {
    _server(reads: {
      '/api/admin/appearance/schema': {
        'ok': true,
        'groups': [
          {
            'id': 'g', 'title': 'مجموعة', 'icon': 'home', 'sections': ['أول', 'ثاني'], //
            'fields': [
              {'key': 'a.one', 'label': 'نص أول', 'type': 'text', 'section': 'أول', 'default': 'أساسي'},
              {'key': 'a.two', 'label': 'نص ثاني', 'type': 'text', 'section': 'ثاني', 'default': 'ب'},
            ],
          }
        ],
        'appearance': {'a': {'one': 'مخصص', 'two': 'ب'}},
      },
    });
    await _pump(t, DesignStudioPage(session: _session(['appearance.edit'])), size: const Size(1200, 2000));
    await t.enterText(find.byType(TextFormField).last, 'جديد');
    await _settle(t);
    await t.tap(find.text('افتراضي القسم').first);
    await _settle(t);
    expect(calls, isEmpty);
    expect(find.text('جديد'), findsOneWidget);
    await _tap(t, 'حفظ');
    expect(calls.single.body, {'a': {'one': 'أساسي', 'two': 'جديد'}});
  });

  test('قسم الشريطين: كل خانة في مكان واحد، والأشكال الجاهزة بمفاتيح وقيم صحيحة', () {
    final d = jsonDecode(File('test/fixtures/admin_fixtures.json').readAsStringSync()) as Map<String, dynamic>;
    final groups = asMapList(asMap(d['GET /api/admin/appearance/schema'] ?? d['/api/admin/appearance/schema'])['groups']);
    List<String> keys(List<Map<String, dynamic>> gs) => [for (final g in gs) for (final f in asMapList(g['fields'])) '${f['key']}'];
    final all = keys(groups), bars = studioPart(groups, 'bars'), rest = keys(studioPart(groups, 'studio'));
    final maps = keys(studioPart(groups, 'map')), rides = keys(studioPart(groups, 'rides'));
    expect(maps, contains('fine.mapBtn'));
    expect(rides, contains('fine.trackCode'));
    expect([...keys(bars), ...rest, ...maps, ...rides]..sort(), all..sort());
    expect([for (final g in bars) g['title']], ['الشريط السفلي', 'الأيقونات', 'الشريط العلوي', 'محتوى الشريط العلوي', 'زر الوسط', 'الاختفاء والظهور']);
    expect(rest.where((k) => k.startsWith('fine.nav') || k.startsWith('fine.top') || k.startsWith('fine.pill')), isEmpty);
    final byKey = {for (final g in groups) for (final f in asMapList(g['fields'])) '${f['key']}': f};
    for (final g in barPresets.entries) {
      for (final name in g.value.keys) {
        final values = presetValues(g.key, name);
        for (final k in g.value[name]!.keys) {
          expect(values, contains('fine.$k'), reason: '$name: $k');
        }
        for (final e in values.entries) {
          final f = byKey[e.key];
          expect(f, isNotNull, reason: e.key);
          final v = e.value;
          if (v is num) expect(v >= (f!['min'] as num) && v <= (f['max'] as num), isTrue, reason: e.key);
          if (v is String && v.startsWith('#')) {
            expect(f!['type'], 'color', reason: e.key);
          } else if (v is String) expect(asMap(f!['options']), contains(v), reason: '${e.key}=$v');
        }
      }
    }
  });

  testWidgets('قسم الشريطين: شكل جاهز يدخل المسودة ويُحفظ وحده', (t) async {
    _server();
    await _pump(t, DesignStudioPage(session: _session(['appearance.edit']), part: 'bars'), size: const Size(1200, 2000));
    await _tap(t, 'كحلي ملتصق');
    await _tap(t, 'حفظ');
    expect(calls.single.body, {'fine': {'navSkin': 'navy', 'navShape': 'dock', 'navTile': 'line', 'navMove': 'bounce'}});
  });

  testWidgets('محتوى الشريط العلوي: شكل جاهز يُحفظ، ومنه تُعدّل كلمات الترحيب', (t) async {
    _server();
    await _pump(t, DesignStudioPage(session: _session(['appearance.edit', 'texts.edit']), part: 'bars'), size: const Size(1200, 2000));
    final chip = find.widgetWithText(ChoiceChip, 'محتوى الشريط العلوي');
    await t.dragUntilVisible(chip, find.ancestor(of: find.widgetWithText(ChoiceChip, 'الأيقونات'), matching: find.byType(ListView)).first, const Offset(80, 0));
    await Scrollable.ensureVisible(t.element(chip), alignment: 0.5);
    await _settle(t);
    await t.tap(chip);
    await _settle(t);
    expect(find.text('تعديل كلمات الترحيب'), findsOneWidget);
    await _tap(t, 'هادئ مختصر');
    await _tap(t, 'حفظ');
    expect(calls.single.body, {'fine': {'pillHelloShow': false, 'pillNameMode': 'first', 'pillAvatarGlow': 0, 'pillAvatarRing': 1, 'pillCoinsGlow': 0, 'pillCoinsShort': true}});
  });

  testWidgets('dashboard cards open their page only with permission', (t) async {
    _server();
    await _pump(t, DashboardPage(session: _session(['dashboard.view', 'listings.manage'])), size: const Size(420, 4000));
    expect(t.widget<StatTile>(find.widgetWithText(StatTile, 'محظورون')).onTap, isNull);
    final paths = <String>[];
    final serve = AdminApi.testTransport!;
    AdminApi.testTransport = (m, p, b) {
      paths.add(p);
      return serve(m, p, b);
    };
    await _tap(t, 'مزادات جارية');
    expect(find.byType(ListingsPage), findsOneWidget);
    expect(paths.last, contains('only=auction'), reason: 'تُفتح الصفحة بتصفية الرقم');
    await t.tap(find.byType(InputChip));
    await _settle(t);
    expect(paths.last, isNot(contains('only=')), reason: 'وتُزال التصفية بضغطة');
  });

  testWidgets('a network failure shows an error with retry, not an empty list', (t) async {
    AdminApi.testTransport = (m, p, b) async => (500, '{"error":"تعذر التحميل","code":"SERVER"}');
    await _pump(t, RequestsPage(session: _session()));
    expect(find.text('إعادة المحاولة'), findsWidgets);
    AdminApi.testTransport = (m, p, b) async => (500, '{"error":"تعذر التحميل","code":"SERVER"}');
    await _pump(t, PaymentsPage(session: _session(['payments.view'])));
    expect(find.text('إعادة المحاولة'), findsWidgets);
  });

  testWidgets('late delivery: badge, details, and taking over the follow-up', (t) async {
    _server(reads: {
      '/api/admin/requests': {
        'ok': true,
        'requests': [
          {'id': 'R1', 'status': 'onTheWay', 'service': 'parcel', 'vehicle': 'pickup', 'itemTitle': 'ثلاجة', 'userName': 'سالم', 'late': {'stage': 'delivery', 'since': '2026-12-20T10:00:00Z', 'ackBy': null}},
        ],
      },
    });
    await _pump(t, RequestsPage(session: _session(['requests.view', 'requests.manage'])), size: const Size(420, 1600));
    await _tap(t, 'ونيت • ثلاجة');
    expect(find.text('لم يسلّم المندوب الطلبية في وقتها'), findsOneWidget);
    await _tap(t, 'أتابع هذا الطلب');
    expect(calls.single.path, '/api/admin/requests/shipping/R1/late-ack');
  });

  testWidgets('رموز طلب محدد: الإلغاء بسبب، والطلب المنتهي بلا أزرار', (t) async {
    Map<String, dynamic> row(String id, String status, String item) => {'id': id, 'status': status, 'service': 'parcel', 'vehicle': 'pickup', 'itemTitle': item, 'userName': 'سالم', 'codeSteps': {'pickup': true, 'delivery': true}};
    _server(reads: {'/api/admin/requests': {'ok': true, 'requests': [row('R1', 'assigned', 'ثلاجة'), row('R2', 'delivered', 'كرسي')]}});
    await _pump(t, RequestsPage(session: _session(['requests.view', 'requests.manage'])), size: const Size(420, 1600));
    await _tap(t, 'ونيت • كرسي');
    expect(find.text('إلغاء الرموز'), findsNothing);
    Navigator.of(t.element(find.textContaining('طلب توصيل طرد').last)).pop();
    await _settle(t);
    await _tap(t, 'ونيت • ثلاجة');
    expect(find.text('رمز الاستلام والتسليم مفعّل'), findsOneWidget);
    await _tap(t, 'إلغاء الرموز');
    await t.enterText(find.byType(TextField).last, 'هاتف العميل مغلق');
    await _settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'إلغاء الرموز'));
    await _settle(t);
    expect([calls.single.path, calls.single.body], ['/api/admin/requests/shipping/R1/codes', {'on': false, 'reason': 'هاتف العميل مغلق'}]);
  });

  // لا تجاوز مساحة على أضيق شاشة وبخط مكبر.
  const mine = ['dashboard', 'stats', 'users', 'names', 'kyc', 'partners', 'badges', 'listings', 'comments', 'requests', 'trips', 'dues', 'live', 'mapLook', 'deliveryLook', 'deliveryOrder', 'deliveryCodes', 'tickets', 'reports', 'chats', 'payments', 'cosmetics', 'ids', 'popups', 'push', 'studio', 'library', 'files', 'cloud', 'keys'];
  final owner = _session();
  for (final path in [for (final g in adminTree) ...g.leaves(owner)].where((p) => mine.contains(p.last.id))) {
    testWidgets('fits 320 wide at 1.3 text: ${path.last.id}', (t) async {
      _server();
      await _pump(t, NodeView(node: path.last, session: owner), size: const Size(320, 640), scale: 1.3);
      final s = find.byType(Scrollable);
      if (s.evaluate().isNotEmpty) await t.drag(s.first, const Offset(0, -900), warnIfMissed: false);
      await _settle(t);
      final e = t.takeException();
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 70));
      expect(e, isNull);
    });
  }
}
