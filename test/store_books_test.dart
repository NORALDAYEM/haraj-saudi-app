import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/features/business/debts_page.dart';
import 'package:haraj_saudi_app/features/business/finance_page.dart';
import 'package:haraj_saudi_app/features/business/invoice_pdf.dart';
import 'package:haraj_saudi_app/features/business/store_books.dart';
import 'package:haraj_saudi_app/features/cart.dart';
import 'package:haraj_saudi_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'user_harness.dart';

/// دفتر المتجر: السعر من التكلفة والنسبة، والسلة حين يوقف المتجر توصيله.
void main() {
  setUpAll(() async {
    HttpOverrides.global = FakeServer();
    await loadUiFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FakeServer.calls.clear();
    mockPlugins();
  });

  Future<void> pump(WidgetTester t, HarajState st, Widget page) async {
    t.view.physicalSize = const Size(420, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: st.buildTheme(ThemePreset.emerald, Brightness.light), home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: page))));
    await settle(t);
  }

  testWidgets('التكلفة والنسبة تكتبان سعر البيع، والسعر اليدوي يغير النسبة ولا يرسلها', (t) async {
    final st = HarajState();
    final price = TextEditingController();
    final key = GlobalKey<CostFieldsState>();
    await pump(t, st, Column(children: [CostFields(key: key, price: price), TextField(key: const Key('price'), controller: price)]));
    expect(key.currentState!.changes, isEmpty);
    await t.enterText(find.byType(TextField).at(0), '٢٠');
    await t.enterText(find.byType(TextField).at(1), '25');
    await t.pump();
    expect(price.text, '25');
    expect(key.currentState!.changes, {'cost': 20.0, 'margin': 25.0});
    expect(find.textContaining('ربحك من القطعة'), findsOneWidget);
    await t.enterText(find.byKey(const Key('price')), '30');
    await t.pump();
    expect(find.text('50'), findsOneWidget);
    expect(key.currentState!.changes, {'cost': 20.0, 'margin': null});
    await t.enterText(find.byKey(const Key('price')), '15');
    await t.pump();
    expect(find.textContaining('خسارتك من القطعة'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(0), '0');
    await t.pump();
    expect(key.currentState!.validate(), isNotNull);
    price.dispose();
    st.dispose();
  });

  testWidgets('متجر أوقف توصيله: السلة استلام فقط ولا تُطلب أجرة توصيل', (t) async {
    final st = HarajState()..paypalBackendUrl = 'https://server.test';
    ListingItem item(bool pickup) => ListingItem.fromJson({'id': 'd1', 'title': 'أرز', 'categoryId': 'x', 'priceSar': 25, 'sellerId': 's1', 'pickupOnly': pickup, 'createdAt': '2026-01-01T00:00:00Z'})!;
    st.cart.add(item(true));
    await pump(t, st, SingleChildScrollView(child: CartSheet(st)));
    expect(find.text('توصيل'), findsNothing);
    expect(find.textContaining('لا يوصل الآن'), findsOneWidget);
    expect(FakeServer.calls.where((c) => c.contains('quote')), isEmpty);
    st.cart.clear();
    st.cart.add(item(false));
    await settle(t);
    expect(find.text('توصيل'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('طلب ربط دين يفتح تبويب ما عليّ، والقبول والدفعة والاعتراض تصل لمسار السجل نفسه', (t) async {
    final st = HarajState()..paypalBackendUrl = 'https://server.test';
    Map<String, Object?> view(String link) => {
          'customers': <Object>[], 'total': 0, 'owingTotal': 0,
          'owing': [{'id': 'w1', 'name': 'بقالة الحي', 'link': link, 'balance': 120, 'entries': [{'id': 'x1', 'type': 'debt', 'amount': 120, 'status': 'done', 'at': '2026-12-28T10:00:00Z'}]}],
        };
    FakeServer.routes = {'/api/me/debts': view('pending')};
    await pump(t, st, DebtsPage(st));
    expect(find.text('أبلغ عن دفعة'), findsNothing);
    FakeServer.routes = {'/api/me/debts': view('accepted')};
    await t.tap(find.text('قبول الربط'));
    await settle(t);
    expect(FakeServer.calls, contains('POST /api/debts/w1/link'));
    await t.tap(find.text('أبلغ عن دفعة'));
    await settle(t);
    await t.enterText(find.byType(TextField).first, '٤٠');
    await t.tap(find.text('إرسال'));
    await settle(t);
    expect(FakeServer.calls, contains('POST /api/debts/w1/pay'));
    await t.tap(find.text('اعتراض'));
    await settle(t);
    await t.enterText(find.byType(TextField).first, 'لم آخذ المبلغ');
    await t.tap(find.text('إرسال'));
    await settle(t);
    expect(FakeServer.calls, contains('POST /api/debts/w1/entries/x1/dispute'));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('الفاتورة صفحة A4، والطويلة تنقسم إلى صفحات، والملف PDF سليم', (t) async {
    Map<String, dynamic> invoice(int lines) => {
          'id': 'INV-2026-000123', 'sellerName': 'بقالة الحي', 'buyerName': 'سالم المطيري', 'at': '2026-12-28T10:00:00Z', 'status': 'issued', 'subtotal': 1000.0, 'discount': 50.0, 'total': 950.0, 'left': 200.0, 'dueAt': '2027-01-15',
          'items': [for (var i = 0; i < lines; i++) {'title': 'صنف ${i + 1} باسم متوسط الطول', 'qty': 2, 'price': 12.5, 'total': 25.0}],
        };
    await t.runAsync(() async {
      final one = await drawInvoice(invoice(3));
      expect([one.length, one.first.width, one.first.height], [1, 1240, 1754]);
      final many = await drawInvoice(invoice(60));
      expect(many.length, greaterThan(1));
      final report = await drawReport({
        'name': 'بقالة الحي', 'summary': {'sales': 950, 'units': 6}, 'sold': [for (var i = 0; i < 30; i++) invoice(2)],
        'items': [{'title': 'أرز', 'qty': 4, 'total': 100}], 'debts': [{'side': 'mine', 'name': 'سالم', 'type': 'debt', 'amount': 200, 'at': '2026-12-28T10:00:00Z', 'dueAt': '2027-01-15'}],
      }, '30 يوماً');
      final pdf = await sheetPdf(many);
      expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
      final dir = Platform.environment['UI_SHOTS'];
      if (dir != null) {
        for (final (n, x) in [('invoice', one.first), ('invoice2', many.last), ('report', report.first)]) {
          File('$dir/$n.png').writeAsBytesSync((await x.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        }
      }
    });
  });

  testWidgets('التقرير يطلب مدته من الخادم، والضغط على الفاتورة يفتحها', (t) async {
    final st = HarajState()..paypalBackendUrl = 'https://server.test';
    FakeServer.routes = {
      '/api/me/finance': {'name': 'علي', 'summary': {'sales': 60}, 'sold': [{'id': 'INV-2026-000001', 'at': '2026-12-28T10:00:00Z', 'buyerName': 'سعد', 'total': 60, 'left': 0, 'status': 'issued', 'items': [{'title': 'أرز', 'qty': 2}]}]},
      '/api/invoices/INV-2026-000001': {'_status': 404, 'error': 'الفاتورة غير موجودة.', 'code': 'NOT_FOUND'},
    };
    await pump(t, st, FinancePage(st));
    await t.tap(find.text('7 أيام'));
    await settle(t);
    expect(FakeServer.calls.where((c) => c == 'GET /api/me/finance').length, 2);
    await t.tap(find.text('سعد'));
    await settle(t);
    expect(FakeServer.calls, contains('GET /api/invoices/INV-2026-000001'));
    expect(find.byType(InvoicePage), findsOneWidget);
    expect(find.text('مشاركة PDF عبر واتساب'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
