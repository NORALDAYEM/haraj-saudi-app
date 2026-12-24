import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/features/cart.dart';
import 'package:haraj_saudi_app/features/menu.dart';
import 'package:haraj_saudi_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// مكونات الصنف ومقبلاته: ما يختاره المشتري، وما يحفظه صاحب المتجر أو موظفه.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Map<String, dynamic> option(String id, String name, num price, [bool active = true]) => {'id': id, 'name': name, 'price': price, 'active': active};
  final json = {
    'ingredients': ['دجاج', 'خبز'],
    'groups': [
      {'id': 'g1', 'name': 'الحجم', 'min': 1, 'max': 1, 'options': [option('o1', 'وسط', 0), option('o2', 'كبير', 6)]},
      {'id': 'g2', 'name': 'المقبلات', 'min': 0, 'max': 2, 'options': [option('o3', 'بطاطس', 5), option('o4', 'حمص', 7.5), option('o5', 'سلطة', 4), option('o6', 'تبولة', 4, false)]},
    ],
  };
  final item = ListingItem.fromJson({'id': 'd1', 'title': 'شاورما', 'categoryId': 'food', 'priceSar': 20, 'sellerId': 's1', 'section': 'وجبات', 'menu': json})!;
  Widget app(Widget child) => MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: SingleChildScrollView(child: child))));

  test('السلة: الصنف بإضافات مختلفة سطران، والسعر يشمل الإضافات ويبقى بعد إعادة الفتح', () {
    final cart = HarajState().cart;
    final [size, sides] = item.menu!.groups;
    cart
      ..add(item, [size.options[1], sides.options[1]])
      ..add(item, [sides.options[1], size.options[1]])
      ..add(item, [size.options[0]]);
    expect(cart.lines.map((l) => (l.qty, l.price, l.optionsLabel)), [(2, 33.5, 'كبير، حمص'), (1, 20.0, 'وسط')]);
    expect([cart.qtyOf('d1'), cart.total], [3, 87.0]);
    final saved = [for (final l in cart.lines) CartLine.fromJson(l.toJson())!.key];
    expect(saved, [for (final l in cart.lines) l.key]);
    cart.setQty(cart.lines.last.key, 0);
    expect(cart.lines.single.optionsLabel, 'كبير، حمص');
  });

  testWidgets('نافذة الاختيار: الإلزامي قبل الإضافة، والحد الأعلى، وغير المتوفر لا يظهر', (t) async {
    t.view.physicalSize = const Size(800, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    List<MenuOption>? picked;
    await t.pumpWidget(app(Builder(builder: (c) => TextButton(onPressed: () async => picked = await pickMenuOptions(c, item), child: const Text('فتح')))));
    await t.tap(find.text('فتح'));
    await t.pumpAndSettle();
    expect(find.text('تبولة'), findsNothing);
    final done = find.textContaining('أضف إلى السلة');
    await t.tap(done);
    await t.pumpAndSettle();
    expect(find.text('أكمل اختيار «الحجم»'), findsOneWidget);
    for (final x in ['وسط', 'كبير', 'بطاطس', 'حمص', 'سلطة']) {
      await t.tap(find.text(x));
      await t.pump();
    }
    expect(find.text('أكثر عدد في هذه المجموعة 2'), findsOneWidget);
    expect(find.textContaining('38.50'), findsOneWidget);
    await t.tap(done);
    await t.pumpAndSettle();
    expect(picked!.map((o) => o.id), ['o2', 'o3', 'o4']);
  });

  testWidgets('المحرر: لا تغيير بلا تعديل، وتبقى المعرّفات، والموظف بلا صلاحية أسعار لا يعدّلها', (t) async {
    t.view.physicalSize = const Size(900, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final key = GlobalKey<MenuEditorState>();
    await t.pumpWidget(app(MenuEditor(key: key, initial: item.menu)));
    expect(key.currentState!.changed, isFalse);
    expect(key.currentState!.value, json);
    await t.enterText(find.widgetWithText(TextField, 'أضف مكوّناً'), 'ثوم، مخلل');
    expect(key.currentState!.validate(), isNull);
    expect(key.currentState!.value['ingredients'], ['دجاج', 'خبز', 'ثوم', 'مخلل']);
    expect(key.currentState!.changed, isTrue);
    await t.tap(find.text('إضافة مجموعة'));
    await t.pump();
    expect(key.currentState!.validate(), contains('اسم كل مجموعة'));

    final staff = GlobalKey<MenuEditorState>();
    await t.pumpWidget(app(MenuEditor(key: staff, initial: item.menu, prices: false)));
    final prices = t.widgetList<TextField>(find.byType(TextField)).where((f) => f.decoration?.labelText == 'السعر');
    expect(prices.length, 6);
    expect(prices.every((f) => f.enabled == false), isTrue);
    expect(find.text('إضافة مجموعة'), findsNothing);
    expect(find.byTooltip('حذف الخيار'), findsNothing);
  });
}
