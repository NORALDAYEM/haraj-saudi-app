// النوافذ المنبثقة وشرائح الإعلانات تتبع خانات الاستوديو فعلاً.
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/ui_text.dart';
import 'package:haraj_saudi_app/features/product_grid.dart';
import 'package:haraj_saudi_app/main.dart';
import 'package:haraj_saudi_app/theme/app_theme.dart';

void main() {
  setUp(() => FineLook.current = const {});
  tearDown(() => FineLook.current = const {});

  Future<BuildContext> pump(WidgetTester t, [Widget body = const SizedBox.expand()]) async {
    t.view.physicalSize = const Size(390, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.build(ThemePreset.emerald, Brightness.light),
      home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: body)),
    ));
    await t.pump();
    return t.element(find.byType(Scaffold));
  }

  testWidgets('النافذة السفلية: عرضها وطولها وشفافيتها وتعتيمها', (t) async {
    FineLook.current = {'sheetWidth': 0.8, 'sheetHeight': 0.5, 'sheetOpacity': 0.6, 'sheetDim': 0.2, 'sheetBg': const Color(0xFF112233)};
    final c = await pump(t);
    showModalBottomSheet<void>(context: c, isScrollControlled: true, builder: (_) => ListView(children: [for (var i = 0; i < 60; i++) Text('سطر $i')]));
    await t.pumpAndSettle();
    final box = find.descendant(of: find.byType(BottomSheet), matching: find.byType(Material)).first;
    expect(t.getSize(box), const Size(312, 400));
    expect(t.widget<Material>(box).color, const Color(0xFF112233).withValues(alpha: 0.6));
    expect(t.widgetList<ModalBarrier>(find.byType(ModalBarrier)).last.color!.a, closeTo(0.2, 0.01));
  });

  testWidgets('أقل طول للنافذة السفلية يرفع القصيرة', (t) async {
    FineLook.current = {'sheetMin': 0.5};
    final c = await pump(t);
    showModalBottomSheet<void>(context: c, builder: (_) => const Text('قصير'));
    await t.pumpAndSettle();
    expect(t.getSize(find.descendant(of: find.byType(BottomSheet), matching: find.byType(Material)).first).height, 400);
  });

  testWidgets('نافذة الوسط: عرضها ومكانها، والأقصر من محتواها تُمرَّر بلا قص', (t) async {
    FineLook.current = {'dlgWidth': 0.7, 'dlgHeight': 0.4, 'dlgOpacity': 0.5, 'dlgPlace': 'top', 'dlgBlur': 6.0};
    final c = await pump(t);
    showDialog<void>(context: c, builder: (_) => AlertDialog(title: const Text('عنوان'), content: Column(children: [for (var i = 0; i < 40; i++) Text('سطر $i')]), actions: const [Text('حسناً')]));
    await t.pumpAndSettle();
    final box = find.descendant(of: find.byType(Dialog), matching: find.byType(Material)).first;
    expect(t.getSize(box), const Size(273, 320));
    expect(t.getTopLeft(box).dy, 24);
    expect(t.widget<Material>(box).color!.a, closeTo(0.5, 0.01));
    expect(t.takeException(), isNull);
  });

  final item = ListingItem.fromJson({
    'id': 'x', 'title': 'سيارة', 'price': 500, 'district': 'النرجس', 'gov': 'الرياض', 'views': 7, 'condition': 'new',
    'createdAt': DateTime.now().toIso8601String(),
  })!;

  testWidgets('شريحة الإعلان: كل البيانات بحجم صغير، وكل معلومة تُخفى وحدها', (t) async {
    await pump(t, ListView(children: [ListingCard(item: item, onTap: () {})]));
    expect(t.getSize(find.byType(ListingCard)).height, lessThan(115));
    expect(find.textContaining('النرجس'), findsOneWidget);
    expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
    expect(find.byIcon(Icons.sell_outlined), findsOneWidget);
    final photo = t.getCenter(find.byType(NetworkPhoto)).dx;
    FineLook.current = {'cardPlaceShow': false, 'cardTimeShow': false, 'cardStateShow': false, 'cardSide': 'end', 'cardOpacity': 0.4, 'cardMin': 150.0};
    await pump(t, ListView(key: UniqueKey(), children: [ListingCard(item: item, onTap: () {})]));
    expect(find.textContaining('النرجس'), findsNothing);
    expect(find.byIcon(Icons.schedule_rounded), findsNothing);
    expect(find.byIcon(Icons.sell_outlined), findsNothing);
    expect(t.getCenter(find.byType(NetworkPhoto)).dx, isNot(closeTo(photo, 50)));
    expect(t.getSize(find.byType(ListingCard)).height, greaterThanOrEqualTo(150));
  });

  testWidgets('البطاقات المربعة: عددها في الصف ومعلوماتها', (t) async {
    final st = HarajState();
    addTearDown(st.dispose);
    Widget grid(int n) => CustomScrollView(key: ValueKey(n), slivers: [ProductGrid(st: st, items: [item, item, item, item], columns: n, side: 12)]);
    await pump(t, grid(3));
    expect(find.textContaining('النرجس'), findsNWidgets(4));
    final small = t.getSize(find.byType(NetworkPhoto).first).width;
    FineLook.current = {'gridPlaceShow': false, 'gridFactsShow': false};
    await pump(t, grid(2));
    expect(t.getSize(find.byType(NetworkPhoto).first).width, greaterThan(small));
    expect(find.textContaining('النرجس'), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });
}
