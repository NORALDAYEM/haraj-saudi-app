import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/app_sounds.dart';
import 'package:haraj_saudi_app/features/business/order_board.dart';
import 'package:haraj_saudi_app/features/business/receipt.dart';
import 'package:haraj_saudi_app/features/cart.dart';
import 'package:haraj_saudi_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'user_harness.dart';

/// شاشة طلبات المتجر: التفعيل بالرمز، والنغمة، والقبول والاعتذار، والورقة المطبوعة.
void main() {
  Map<String, Object?> order(int no, String status) => {
        'id': 'o$no', 'no': no, 'userName': 'سارة', 'sellerId': 'u1', 'mode': 'delivery', 'status': status, 'total': 61.5, 'deliveryFee': 12, 'note': 'بدون بصل', 'phone': '+966500000007', 'address': 'حي العليا',
        'createdAt': '2026-01-02T10:00:00Z',
        'items': [{'listingId': 'a', 'title': 'شاورما', 'price': 28.0, 'qty': 2, 'options': [{'id': 'o', 'name': 'كبير', 'price': 6}]}],
      };
  Map<String, Object> board(List<Map<String, Object?>> orders, {List<String> perms = const ['reply', 'progress']}) => {
        'store': {'name': 'مطعم البيت', 'phone': ''}, 'perms': perms, 'closed': false, 'state': {'open': true}, 'orders': orders, 'done': <Object>[], 'screen': {'id': 's', 'name': 'المطبخ'},
      };

  setUpAll(() async {
    HttpOverrides.global = FakeServer();
    await loadUiFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FakeServer.calls.clear();
    mockPlugins();
  });

  Future<HarajState> pump(WidgetTester t, Widget Function(HarajState st) page) async {
    t.view.physicalSize = const Size(420, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final st = HarajState()..paypalBackendUrl = 'https://server.test';
    await t.pumpWidget(MaterialApp(theme: st.buildTheme(ThemePreset.emerald, Brightness.light), home: Directionality(textDirection: TextDirection.rtl, child: page(st))));
    await settle(t);
    return st;
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    // مهلة مشغل الصوت الداخلية: لا جهاز صوت في الاختبار.
    await t.pump(const Duration(seconds: 31));
  }

  testWidgets('الرمز يفتح الجهاز على الطلبات، والخاطئ يبقى في مكانه برسالة', (t) async {
    FakeServer.routes = {'/api/screen/activate': {'_status': 401, 'error': 'رمز التفعيل غير صحيح أو انتهت مدته.', 'code': 'INVALID_CODE'}};
    final st = await pump(t, ScreenLinkPage.new);
    await t.enterText(find.byType(TextField), '123');
    await t.tap(find.text('تفعيل الشاشة'));
    await settle(t);
    expect(FakeServer.calls, isEmpty);
    await t.enterText(find.byType(TextField), '٤٠٧١٨٢٥٣');
    await t.tap(find.text('تفعيل الشاشة'));
    await settle(t);
    expect(find.text('رمز التفعيل غير صحيح أو انتهت مدته.'), findsOneWidget);
    expect(st.orderScreen, isEmpty);
    FakeServer.routes = {'/api/screen/activate': {'token': 'fake-screen', 'name': 'المطبخ'}};
    await t.tap(find.text('تفعيل الشاشة'));
    await settle(t);
    expect(st.orderScreen, 'fake-screen');
    await close(t);
  });

  testWidgets('طلب جديد يرن حتى يُقبل، والقبول يذهب لمسار الجهاز', (t) async {
    final heard = <String>[];
    AppSounds.probe = heard.add;
    AppSounds.configure({'events': [{'id': 'orderIn', 'tone': 'ring'}]});
    addTearDown(() => AppSounds.probe = null);
    FakeServer.routes = {
      '/api/screen': board([order(7, 'pending')]),
      '/api/screen/orders/o7/status': board([order(7, 'accepted')]),
    };
    await pump(t, (st) => OrderBoardPage.device(st, token: 'fake-screen'));
    expect(find.text('#7'), findsOneWidget);
    expect(heard, ['orderIn']);
    expect(find.byTooltip('إسكات النغمة'), findsOneWidget);
    await t.tap(find.text('قبول'));
    await settle(t);
    await t.tap(find.text('قبول الطلب'));
    await settle(t);
    expect(FakeServer.calls.last, 'POST /api/screen/orders/o7/status');
    expect(find.text('#7'), findsNothing);
    expect(find.byTooltip('إسكات النغمة'), findsNothing);
    await t.tap(find.text('تحضير'));
    await settle(t);
    expect(find.text('الطلب جاهز'), findsOneWidget);
    await close(t);
  });

  testWidgets('شاشة بلا صلاحيات تعرض فقط، والموقوفة تُغلق بسببها', (t) async {
    FakeServer.routes = {'/api/screen': board([order(7, 'pending')], perms: const ['history'])};
    final st = await pump(t, (st) => OrderBoardPage.device(st, token: 'fake-screen'));
    expect(find.text('#7'), findsOneWidget);
    expect(find.text('قبول'), findsNothing);
    expect(find.byType(Switch), findsNothing);
    await close(t);
    FakeServer.routes = {'/api/screen': {'_status': 401, 'error': 'انتهى ربط هذه الشاشة. اطلب من صاحب المتجر رمز تفعيل جديداً.', 'code': 'SCREEN_EXPIRED'}};
    await t.pumpWidget(MaterialApp(theme: st.buildTheme(ThemePreset.emerald, Brightness.light), home: OrderBoardPage.device(st, token: 'old')));
    await settle(t);
    expect(find.text('إدخال رمز تفعيل جديد'), findsOneWidget);
    expect(find.text('#7'), findsNothing);
    await close(t);
  });

  Future<HarajState> app(WidgetTester t, void Function(HarajState st) setup) async {
    t.view.physicalSize = const Size(420, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final st = HarajState()
      ..paypalBackendUrl = 'https://server.test'
      ..isLoggedIn = true
      ..isGuest = false
      ..sessionToken = 'fake-session'
      ..verifiedUserId = 'u1'
      ..phoneVerified = true;
    setup(st);
    await t.pumpWidget(MaterialApp(navigatorKey: appNavigatorKey, theme: st.buildTheme(ThemePreset.emerald, Brightness.light), home: const Scaffold(body: Text('صفحة أخرى'))));
    return st;
  }

  testWidgets('المتجر: الطلب يظهر فوق أي صفحة مرة واحدة، و«لاحقاً» لا يعيده', (t) async {
    FakeServer.routes = {'/api/requests/cart/waiting': {'orders': [order(9, 'pending')]}};
    final st = await app(t, (st) => st.partnerInfo = {'status': 'approved', 'type': 'restaurant'});
    st.alerts.sync();
    await t.pump(const Duration(seconds: 11));
    await settle(t);
    expect(find.text('#9'), findsOneWidget);
    await t.tap(find.byTooltip('لاحقاً'));
    await settle(t);
    await t.pump(const Duration(seconds: 11));
    await settle(t);
    expect(find.text('#9'), findsNothing);
    st.alerts.stop();
    await close(t);
  });

  testWidgets('عميل بلا متجر لا يُسأل عن طلبات، وموظف بلا صلاحية الطلبات كذلك', (t) async {
    FakeServer.routes = {};
    final st = await app(t, (st) => st.storeWork = {'jobs': [{'ownerId': 'x', 'perms': ['items']}]});
    st.alerts.sync();
    await t.pump(const Duration(seconds: 30));
    expect(FakeServer.calls, isEmpty);
    await close(t);
  });

  testWidgets('السائق: الطلب المعروض عليه يُفتح بخريطته، والرفض يصل الخادم', (t) async {
    final job = {
      'id': 'j1', 'service': 'delivery', 'itemTitle': 'طلب', 'status': 'pending', 'estimatedCost': 18, 'priceMin': 18, 'priceMax': 18, 'offeredToMe': true,
      'offerExpiresAt': DateTime.now().add(const Duration(minutes: 3)).toUtc().toIso8601String(), 'cart': {'sellerName': 'مطعم البيت', 'goods': 50, 'collect': 68},
    };
    FakeServer.routes = {'/api/partner/jobs': {'available': [job], 'mine': <Object>[], 'locationRequired': false}};
    final st = await app(t, (st) => st.partnerInfo = {'status': 'approved', 'type': 'driver', 'online': true});
    unawaited(st.alerts.offered('j1'));
    await settle(t);
    await settle(t);
    expect(find.text('مطعم البيت'), findsOneWidget);
    expect(find.text('اقتراح سعر آخر'), findsNothing, reason: 'أجرة توصيل الطلبات ثابتة');
    await t.tap(find.text('رفض'));
    await settle(t);
    await settle(t);
    expect(FakeServer.calls, contains('POST /api/partner/jobs/j1/reject'));
    expect(find.text('مطعم البيت'), findsNothing);
    await close(t);
  });

  testWidgets('ورقة الطلب: عرضها حسب الورق، وأوامر الطابعة بطول الصورة', (t) async {
    await t.runAsync(() async {
      final o = CartOrder.fromJson(order(12, 'accepted'))!;
      const shop = ReceiptStore('مطعم البيت الشامي', '+966500000000');
      final full = await drawReceipt(o, shop, const ReceiptStyle());
      final kitchen = await drawReceipt(o, shop, const ReceiptStyle(paper: 58, prices: false, contact: false));
      expect([full.width, kitchen.width], [576, 384]);
      expect(full.height / 576, greaterThan(kitchen.height / 384), reason: 'ورقة المطبخ بلا أسعار ولا عميل');
      final bytes = await receiptBytes(full, const ReceiptStyle(copies: 2));
      final one = await receiptBytes(full, const ReceiptStyle());
      expect(bytes.length, one.length * 2);
      expect(one.sublist(0, 6), [0x1B, 0x40, 0x1D, 0x76, 0x30, 0]);
      expect(one.length, 2 + (full.height / 200).ceil() * 8 + 72 * full.height + 6);
      expect(String.fromCharCodes((await receiptPdf(full, const ReceiptStyle())).take(5)), '%PDF-');
      final dir = Platform.environment['UI_SHOTS'] ?? '';
      if (dir.isNotEmpty) {
        final png = await full.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/receipt.png')
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(png!.buffer.asUint8List());
      }
    });
  });

  test('عنوان الطابعة', () {
    expect(printerAddress('192.168.1.50'), ('192.168.1.50', 9100));
    expect(printerAddress(' 10.0.0.7:9101 '), ('10.0.0.7', 9101));
    for (final bad in ['', 'printer', '192.168.1', '300.1.1.1', '10.0.0.7:99999']) {
      expect(printerAddress(bad), isNull, reason: bad);
    }
  });
}
