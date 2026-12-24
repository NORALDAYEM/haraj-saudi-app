// شكل القوائم المنسدلة من الاستوديو: تُفتح القوائم فعلاً ويُقاس عرضها وطولها ولونها وخطها.
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/menu_look.dart' show menuColor;
import 'package:haraj_saudi_app/core/ui_text.dart';
import 'package:haraj_saudi_app/features/shared/uia_widgets.dart';
import 'package:haraj_saudi_app/theme/app_theme.dart';

void main() {
  setUp(() => FineLook.current = const {});
  tearDown(() => FineLook.current = const {});

  String? picked;
  GlobalKey<FormState> form = GlobalKey();
  Future<void> pump(WidgetTester t, {double width = 390, String? value = 'c1', bool enabled = true}) async {
    t.view.physicalSize = Size(width, 820);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.build(ThemePreset.emerald, Brightness.light),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Form(
            key: form,
            child: Column(children: [
              DropdownButtonFormField<String>(
                initialValue: value,
                decoration: const InputDecoration(labelText: 'المدينة'),
                validator: (v) => v == null ? 'اختر المدينة' : null,
                items: [for (var i = 0; i < 40; i++) DropdownMenuItem(value: 'c$i', child: Text('مدينة $i'))],
                onChanged: enabled ? (v) => picked = v : null,
              ),
              Builder(
                builder: (context) => PopupMenuButton<String>(
                  onSelected: (v) => picked = v,
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'share', child: IconLine(Icons.share, 'مشاركة', style: context.txStrong)),
                    PopupMenuItem(value: 'delete', child: IconLine(Icons.delete, 'حذف', color: context.palette.danger, style: context.txStrong.copyWith(color: context.palette.danger))),
                    for (var i = 0; i < 20; i++) PopupMenuItem(value: '$i', child: Text('خيار $i')),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();
  }

  Finder list() => find.byType(Scrollable).last;
  Future<void> openField(WidgetTester t) async {
    await t.tap(find.byType(DropdownButtonFormField<String>));
    await t.pumpAndSettle();
  }

  Future<void> openDots(WidgetTester t) async {
    await t.tap(find.byType(PopupMenuButton<String>));
    await t.pumpAndSettle();
  }

  Size textSize(WidgetTester t, String text) => t.getSize(find.text(text).last);

  testWidgets('قائمة الاختيار: العرض والطول والاختيار بالعرض المعتاد والمخصص', (t) async {
    for (final look in <Map<String, Object>>[{}, {'dropWidth': 0.6, 'dropMax': 300.0, 'menuRow': 64.0}]) {
      FineLook.current = look;
      form = GlobalKey();
      await pump(t);
      final closed = t.getSize(find.byType(DropdownButtonFormField<String>));
      await openField(t);
      final row = find.ancestor(of: find.text('مدينة 2').last, matching: find.byType(MenuLine));
      expect(t.getSize(row).height, look.isEmpty ? 48 : 64);
      expect(t.getSize(list()).width, closeTo(closed.width * (look.isEmpty ? 1 : 0.6), 1));
      if (look.isNotEmpty) {
        expect(t.getSize(list()).height, lessThanOrEqualTo(300));
        expect(closed.height, closeTo(_usualHeight, 2));
      } else {
        _usualHeight = closed.height;
        expect(t.getSize(list()).height, greaterThan(500));
      }
      await t.tap(find.text('مدينة 2').last);
      await t.pumpAndSettle();
      expect(picked, 'c2');
      expect(find.text('مدينة 2'), findsOneWidget);
      expect(form.currentState!.validate(), isTrue);
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('رسالة الخطأ والخانة المقفلة تعملان بالعرض المخصص', (t) async {
    FineLook.current = const {'dropWidth': 0.5};
    await pump(t, value: null);
    expect(form.currentState!.validate(), isFalse);
    await t.pumpAndSettle();
    expect(find.text('اختر المدينة'), findsOneWidget);
    form = GlobalKey();
    await pump(t, enabled: false);
    await openField(t);
    expect(find.text('مدينة 5'), findsNothing);
  });

  testWidgets('حجم الخط يكبر داخل القائمة وحدها', (t) async {
    await pump(t);
    final closed = textSize(t, 'مدينة 1');
    await openField(t);
    final usual = textSize(t, 'مدينة 2');
    form = GlobalKey();
    await t.pumpWidget(const SizedBox());
    FineLook.current = const {'menuText': 1.5};
    await pump(t);
    expect(textSize(t, 'مدينة 1'), closed);
    await openField(t);
    expect(textSize(t, 'مدينة 2').height, closeTo(usual.height * 1.5, 1.5));
  });

  testWidgets('قائمة النقاط الثلاث: العرض والطول والإطار والشفافية، والحذف يبقى بلونه', (t) async {
    FineLook.current = const {
      'popMin': 300.0, 'popWidth': 320.0, 'popMax': 240.0, 'popLine': 2.0, 'popGap': 20.0, 'popRadius': 2.0,
      'menuBg': Color(0xFF102030), 'menuOpacity': 0.5, 'menuInk': Color(0xFFFFEE00), 'menuIconInk': Color(0xFF00FF00),
    };
    await pump(t);
    await openDots(t);
    final size = t.getSize(list());
    expect(size.width, inInclusiveRange(300, 320));
    expect(size.height, lessThanOrEqualTo(240));
    final box = t.widget<Material>(find.ancestor(of: find.text('مشاركة'), matching: find.byType(Material)).first);
    expect(box.color!.a, closeTo(0.5, 0.01));
    expect(box.color!.withValues(alpha: 1), const Color(0xFF102030));
    expect((box.shape! as RoundedRectangleBorder).side.width, 2);
    Color? ink(String text) => t.widget<RichText>(find.descendant(of: find.text(text), matching: find.byType(RichText))).text.style!.color;
    final danger = t.element(find.text('حذف')).palette.danger;
    expect(ink('مشاركة'), const Color(0xFFFFEE00));
    expect(ink('خيار 0'), const Color(0xFFFFEE00));
    expect(ink('حذف'), danger);
    Color? icon(IconData i) => t.widget<Icon>(find.byIcon(i)).color;
    expect(icon(Icons.share), const Color(0xFF00FF00));
    expect(icon(Icons.delete), danger);
    await t.tap(find.text('مشاركة'));
    await t.pumpAndSettle();
    expect(picked, 'share');
  });

  testWidgets('أكبر القيم مع خط الجوال الكبير وشاشة ضيقة بلا خروج عن الحدود', (t) async {
    FineLook.current = const {
      'menuText': 1.8, 'menuIcon': 2.0, 'menuRow': 96.0, 'dropWidth': 0.5, 'dropText': 1.6, 'dropArrow': 48.0, 'popMin': 360.0, 'popWidth': 380.0, 'popPad': 40.0, 'popGap': 40.0,
    };
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(t, width: 320);
    await openField(t);
    expect(t.takeException(), isNull);
    await t.tap(find.text('مدينة 2').last);
    await t.pumpAndSettle();
    await openDots(t);
    expect(t.takeException(), isNull);
    expect(t.getRect(list()).left, greaterThanOrEqualTo(0));
    expect(t.getRect(list()).right, lessThanOrEqualTo(320));
  });

  test('اللون المخصص للوضع الفاتح فقط، والشفافية للوضعين', () {
    FineLook.current = const {'menuBg': Color(0xFFFF0000), 'menuOpacity': 0.6};
    expect(menuColor(Colors.white, dark: false), const Color(0xFFFF0000).withValues(alpha: 0.6));
    expect(menuColor(Colors.black, dark: true), Colors.black.withValues(alpha: 0.6));
  });
}

double _usualHeight = 0;
