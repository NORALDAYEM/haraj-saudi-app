import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
