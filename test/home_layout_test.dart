import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/fine_look.dart';
import 'package:haraj_saudi_app/core/ui_text.dart';
import 'package:haraj_saudi_app/features/home_layout.dart';
import 'package:haraj_saudi_app/features/listing_search.dart';
import 'package:haraj_saudi_app/features/live_edit.dart';
import 'package:haraj_saudi_app/main.dart';

ListingItem ad(int i) => ListingItem.fromJson({'id': 'a$i', 'title': 'إعلان رقم $i', 'categoryId': 'cars', 'priceSar': 100 + i, 'status': 'active', 'bumpedAt': '2026-12-01T00:00:00Z'})!;

void main() {
  Future<HarajState> open(WidgetTester t, {Map<String, dynamic> look = const {}, int ads = 20}) async {
    t.view.physicalSize = const Size(411, 890);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    FineLook.current = FineLook.parse(look);
    addTearDown(() => FineLook.current = FineLook.parse(const {}));
    final st = HarajState()..isGuest = true;
    st.listings
      ..clear()
      ..addAll([for (var i = 0; i < ads; i++) ad(i)]);
    await t.pumpWidget(MaterialApp(
      theme: st.buildTheme(ThemePreset.emerald, Brightness.light),
      home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: ListenableBuilder(listenable: st, builder: (_, __) => HomePage(st)))),
    ));
    await t.pump(const Duration(milliseconds: 400));
    return st;
  }

  double top(WidgetTester t, Finder f) => t.getTopLeft(f).dy;

  testWidgets('الأقسام ثم البحث ثم الإعلانات في أعلى الشاشة، والبنر بعد إعلانين', (t) async {
    await open(t, look: {'homeBannerSpot': 'list'});
    final cats = top(t, find.byType(CategoryStrip)), search = top(t, find.byType(ListingSearchField)), first = top(t, find.byType(ListingCard).first);
    expect(cats < search && search < first, isTrue);
    // كان أول إعلان يبدأ بعد منتصف الشاشة.
    expect(first, lessThan(230));
    expect(find.byType(ListingCard).evaluate().length, greaterThanOrEqualTo(3));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('النزول يطوي الأقسام ويبقي البحث وما كُتب فيه، والصعود يعيدها', (t) async {
    await open(t);
    await t.enterText(find.byType(ListingSearchField), 'إعلان');
    await t.pump(const Duration(milliseconds: 600));
    await t.drag(find.byType(ListingCard).first, const Offset(0, -300));
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(CategoryStrip), findsNothing);
    expect(find.widgetWithText(TextField, 'إعلان'), findsOneWidget);
    await t.dragFrom(const Offset(200, 500), const Offset(0, 80));
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(CategoryStrip), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('قائمة قصيرة أو طي متوقف: الأقسام تبقى', (t) async {
    for (final (ads, look) in [(3, <String, dynamic>{}), (20, {'homeFold': 'none'})]) {
      await open(t, ads: ads, look: look);
      await t.drag(find.byType(ListingCard).first, const Offset(0, -300));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(CategoryStrip), findsOneWidget, reason: '$ads');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    }
  });

  testWidgets('اختيار قسم من الشريط ومن «كل الأقسام»', (t) async {
    final st = await open(t);
    final cat = st.shownCategories.last;
    await t.tap(find.byTooltip('كل الأقسام'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.text(cat.name).last);
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 500));
    expect(st.catId, cat.id);
    // المختار ظهر داخل الشريط.
    final x = t.getCenter(find.descendant(of: find.byType(CategoryStrip), matching: find.text(cat.name))).dx;
    expect(x, inInclusiveRange(0, 411));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('الإدارة تعيد المستطيلين والبنر أعلى الصفحة', (t) async {
    await open(t, look: {'catStyle': 'panel', 'homeBoxStyle': 'box', 'homeBannerSpot': 'top'});
    expect(find.byType(CategoryStrip), findsNothing);
    expect(find.text(HarajState().appName), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('البنر أعلى الصفحة تحت الشريط العلوي، ويختفي عند النزول', (t) async {
    await open(t);
    final banner = find.byWidgetPredicate((w) => w is EditableRegion && w.spec == EditSpecs.banner);
    final shown = banner.evaluate().isNotEmpty ? banner : find.text(HarajState().homeBannerTitle);
    expect(shown, findsOneWidget);
    expect(t.getRect(shown).top, lessThan(t.getRect(find.byType(CategoryStrip)).top));
    // لا يدفع الإعلانات إلى أسفل الشاشة.
    expect(top(t, find.byType(ListingCard).first), lessThan(350));
    await t.drag(find.byType(ListingCard).first, const Offset(0, -300));
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
    expect(shown, findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });
}
