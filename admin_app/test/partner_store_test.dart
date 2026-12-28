// متجر حساب الأعمال وأقسام الدعم من الإدارة: ما يُرسل فعلاً، ومن يراه، وعدم التداخل.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/pages/access_fields.dart';
import 'package:haraj_admin/pages/ops.dart';
import 'package:haraj_admin/pages/partner_store.dart';
import 'package:haraj_admin/session.dart';
import 'package:haraj_admin/ui.dart';

const _categories = {'orders': 'الطلبات', 'listing': 'الإعلانات', 'payment': 'الدفع'};
const _ticket = {
  'id': 't1', 'number': 1204, 'userName': 'عبدالرحمن بن عبدالعزيز', 'subject': 'مطعم البيت الشامي', 'status': 'open', 'agent': 'fixture', 'agentName': 'سارة', 'category': 'orders', 'categoryLabel': 'الطلبات',
  'partyLabel': 'العميل', 'ref': {'kind': 'cart', 'id': 'o1', 'title': 'مطعم البيت الشامي'}, 'updatedAt': '2026-12-20T10:00:00.000Z',
  'messages': [{'from': 'user', 'text': 'الطلب ناقص علبة عصير', 'at': '2026-12-20T10:00:00.000Z'}],
};
final Map<String, dynamic> _routes = {
  '/api/admin/partners/p1/store': {
    'closed': false, 'hours': [for (var i = 0; i < 7; i++) i == 5 ? null : {'from': '12:00', 'to': '01:30'}], 'sale': {'percent': 10, 'until': '2027-02-01T20:59:00.000Z'},
    'state': {'open': false, 'text': 'المتجر مغلق الآن، ويفتح غداً الساعة 12:00.'}, 'items': 2, 'withMenu': 1, 'orders': 42, 'permLabels': {'orders': 'استقبال الطلبات', 'prices': 'الأسعار'},
    'sections': [{'id': 's1', 'name': 'شاورما', 'count': 2}],
    'list': [{'id': 'l1', 'title': 'شاورما عربي دجاج', 'priceSar': 22, 'price': 17.5, 'stock': 4, 'sale': {'price': 17.5}}, {'id': 'l2', 'title': 'عصير برتقال', 'priceSar': 9, 'price': 9, 'stock': null, 'sale': null}],
    'staff': [{'id': 'm1', 'name': 'خالد', 'job': 'كاشير', 'phone': '+966500000003', 'perms': ['orders'], 'status': 'active', 'stopped': false}],
  },
  '/api/admin/partners/p1/screens': {'screens': [{'id': 'sc1', 'name': 'شاشة المطبخ', 'perms': ['orders'], 'linked': true, 'stopped': false, 'lastSeenAt': '2026-12-20T10:00:00.000Z'}]},
  '/api/admin/roles': {'roles': [], 'supportCategories': _categories},
  '/api/admin/support': {'categories': _categories, 'tickets': [_ticket]},
  '/api/admin/support/t1': {'categories': _categories, 'ticket': _ticket, 'dossier': null},
};
final List<(String, String, Map<String, dynamic>)> calls = [];
final List<String> gets = [];

AdminSession _session([List<String>? perms]) => AdminSession(defaultBaseUrl: 'https://fixture.test')
  ..api.token = 'fixture-token'
  ..profile = AdminProfile(username: 'fixture', role: perms == null ? 'owner' : 'custom', roleLabel: '', permissions: perms ?? const []);

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

final _shot = GlobalKey();
Future<void> _pump(WidgetTester t, Widget page, {double width = 412, double scale = 1, double height = 1500, String? name}) async {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(RepaintBoundary(
    key: _shot,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAdminTheme(),
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: Directionality(textDirection: TextDirection.rtl, child: child!)),
      home: Scaffold(body: page),
    ),
  ));
  await _settle(t);
  final dir = Platform.environment['UI_SHOTS'];
  if (dir == null || name == null) return;
  await t.runAsync(() async {
    final image = await (_shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _tap(WidgetTester t, String text) async {
  await t.tap(find.text(text).last);
  await _settle(t);
}

Widget _store([List<String>? perms]) => ListView(padding: const EdgeInsets.all(16), children: [PartnerStore(session: _session(perms), userId: 'p1')]);

void main() {
  setUpAll(() async {
    final font = File('../assets/fonts/Tajawal-Regular.ttf').readAsBytes().then((b) => ByteData.sublistView(b));
    await (FontLoader('Tajawal')..addFont(font)).load();
    final icons = File('${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) await (FontLoader('MaterialIcons')..addFont(icons.readAsBytes().then((b) => ByteData.sublistView(b)))).load();
  });
  setUp(() {
    calls.clear();
    gets.clear();
    AdminApi.testTransport = (method, path, body) async {
      if (method == 'GET') {
        gets.add(path);
        final x = _routes[path.split('?').first];
        return x == null ? (404, '{}') : (200, jsonEncode(x));
      }
      calls.add((method, path, body == null ? const {} : jsonDecode(jsonEncode(body)) as Map<String, dynamic>));
      return (200, '{"ok":true}');
    };
  });

  testWidgets('المتجر والدعم بلا تداخل على جوال صغير وخط كبير', (t) async {
    for (final (w, s) in [(320.0, 1.3), (412.0, 1.0)]) {
      for (final (n, p) in <(String, Widget)>[
        ('store', _store()),
        ('support', SupportPage(session: _session())),
        ('ticket', SupportTicketPage(session: _session(), id: 't1')),
      ]) {
        await _pump(t, p, width: w, scale: s, height: n == 'store' ? 1500 : 800, name: '${n}_${w.toInt()}');
        expect(t.takeException(), isNull, reason: '$n $w');
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 1));
      }
    }
  });

  testWidgets('الاستقبال والساعات والخصم تُرسل كما اختيرت', (t) async {
    await _pump(t, _store());
    await t.tap(find.byType(Switch).first);
    await _settle(t);
    expect([calls.single.$1, calls.single.$2, calls.single.$3], ['PATCH', '/api/admin/partners/p1/store', {'closed': true}]);
    calls.clear();
    await _tap(t, 'ساعات العمل');
    await t.tap(find.byType(Checkbox).first);
    await _settle(t);
    await _tap(t, 'حفظ ساعات العمل');
    final h = calls.single.$3['hours'] as List;
    expect([h.length, h[0], h[1], h[5]], [7, null, {'from': '12:00', 'to': '01:30'}, null]);
    calls.clear();
    await _tap(t, 'خصم على كل المتجر');
    await t.enterText(find.byType(TextField), '٢٥');
    await _tap(t, 'حفظ');
    expect(calls.single.$3, {'sale': {'percent': 25, 'until': '2027-02-01T20:59:00.000Z'}});
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('مخزون الصنف وعرضه يُعدّلان ويُزالان', (t) async {
    await _pump(t, _store());
    await _tap(t, 'مخزون الأصناف وعروضها (2)');
    await _tap(t, 'شاورما عربي دجاج');
    await t.enterText(find.widgetWithText(TextField, 'الكمية المتوفرة'), 'x');
    await _tap(t, 'حفظ');
    expect(calls, isEmpty);
    await t.enterText(find.widgetWithText(TextField, 'الكمية المتوفرة'), '');
    await t.enterText(find.widgetWithText(TextField, 'سعر العرض'), '');
    await _tap(t, 'حفظ');
    expect([calls.single.$2, calls.single.$3], ['/api/admin/partners/p1/store/items/l1', {'sale': null, 'stock': null}]);
    await t.pump(const Duration(seconds: 12));
  });

  testWidgets('إيقاف شاشة طلبات لصاحب صلاحية الإيقاف، والمشاهد لا يعدّل', (t) async {
    await _pump(t, _store(['partners.suspend']));
    await _tap(t, 'إيقاف');
    expect([calls.single.$2, calls.single.$3], ['/api/admin/partners/p1/screens/sc1', {'stopped': true}]);
    await t.pump(const Duration(seconds: 6));
    await t.pumpWidget(const SizedBox());
    await _pump(t, _store(['partners.view']));
    expect(find.text('إيقاف'), findsNothing);
    final switches = t.widgetList<SwitchListTile>(find.byType(SwitchListTile));
    expect([switches.length, switches.every((s) => s.onChanged == null)], [2, true]);
    expect(find.byIcon(Icons.edit_rounded), findsNothing);
  });

  testWidgets('الدعم: التصفية بالقسم، والتحويل إلى قسم آخر', (t) async {
    await _pump(t, SupportPage(session: _session()), height: 900);
    await _tap(t, 'كل الأقسام');
    await _tap(t, 'الدفع');
    expect(gets.last, '/api/admin/support?status=active&category=payment');
    await t.pumpWidget(const SizedBox());
    await _pump(t, SupportTicketPage(session: _session(), id: 't1'), height: 900);
    expect(find.text('الطلبات • العميل • مطعم البيت الشامي'), findsOneWidget);
    await t.tap(find.byTooltip('تحويل إلى قسم آخر'));
    await _settle(t);
    await _tap(t, 'الدفع');
    expect([calls.single.$2, calls.single.$3], ['/api/admin/support/t1/transfer', {'category': 'payment'}]);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('الشحن من محادثة الدعم: المطلوب جاهز، ورقم الإيصال إلزامي، وبصلاحيته', (t) async {
    final was = _routes['/api/admin/support/t1'];
    addTearDown(() => _routes['/api/admin/support/t1'] = was!);
    _routes['/api/admin/support/t1'] = {'categories': _categories, 'ticket': {..._ticket, 'userId': 'u1', 'want': {'coins': 150, 'sar': 48.75}}, 'dossier': null};
    await _pump(t, SupportTicketPage(session: _session(['support.chat', 'support.view']), id: 't1'), height: 800);
    expect(find.textContaining('يريد شحن 150 عملة'), findsOneWidget);
    expect(find.text('شحن'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await _pump(t, SupportTicketPage(session: _session(), id: 't1'), height: 800, width: 360, name: 'support_topup');
    await _tap(t, 'شحن');
    FilledButton add() => t.widget(find.ancestor(of: find.text('إضافة العملات'), matching: find.byWidgetPredicate((w) => w is FilledButton)).first);
    expect(add().onPressed, isNull);
    await t.enterText(find.byType(TextField).last, 'RC-9001');
    await _settle(t);
    await _tap(t, 'إضافة العملات');
    expect([calls.single.$2, calls.single.$3], ['/api/admin/support/t1/topup', {'coins': 150, 'reference': 'RC-9001'}]);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('حصر حساب إداري في أقسام دعم يُرسل مع حدوده', (t) async {
    final l = AccessLimits.from({'limits': {'support': ['orders']}});
    await _pump(t, SingleChildScrollView(child: StatefulBuilder(builder: (c, set) => AccessLimitsFields(session: _session(), value: l, onChanged: () => set(() {})))));
    expect(l.changes, 0);
    await _tap(t, 'أقسام الدعم التي يعالجها');
    await _tap(t, 'الدفع');
    await _tap(t, 'اختيار');
    expect(l.changes, 1);
    expect((l.body()['limits'] as Map)['support'], unorderedEquals(['orders', 'payment']));
  });
}
