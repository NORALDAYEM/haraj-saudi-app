import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/custom_content.dart';
import 'package:haraj_saudi_app/core/fine_look.dart';
import 'package:haraj_saudi_app/core/remote_control.dart';
import 'package:haraj_saudi_app/core/ui_text.dart';
import 'package:haraj_saudi_app/features/home_layout.dart';
import 'package:haraj_saudi_app/features/jobs_page.dart';
import 'package:haraj_saudi_app/features/listing_search.dart';
import 'package:haraj_saudi_app/features/main_sections.dart';
import 'package:haraj_saudi_app/features/bar_skins.dart';
import 'package:haraj_saudi_app/features/nav_bar.dart';
import 'package:haraj_saudi_app/features/profile_page.dart';
import 'package:haraj_saudi_app/features/product_grid.dart';
import 'package:haraj_saudi_app/features/publish_sheet.dart';
import 'package:haraj_saudi_app/features/rides/ride_request_page.dart';
import 'package:haraj_saudi_app/features/rides/uber_ride_page.dart';
import 'package:haraj_saudi_app/features/shared/uia_widgets.dart';
import 'package:haraj_saudi_app/main.dart';

void main() {
  tearDown(() {
    RemoteControl.current = const RemoteControl();
    FineLook.current = FineLook.parse(const {});
  });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 3; i++) {
      await t.pump(const Duration(milliseconds: 400));
    }
  }

  Future<HarajState> open(WidgetTester t, {bool guest = false, void Function(HarajState)? set}) async {
    t.view.physicalSize = const Size(411, 890);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final st = HarajState()
      ..isLoggedIn = true
      ..isGuest = guest
      ..previewFocus = 'home';
    set?.call(st);
    await t.pumpWidget(ListenableBuilder(
      listenable: st,
      builder: (_, __) => MaterialApp(
        theme: st.buildTheme(ThemePreset.emerald, Brightness.light),
        home: Directionality(textDirection: TextDirection.rtl, child: MainShell(st)),
      ),
    ));
    await settle(t);
    return st;
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  }

  Finder ball(String label) => find.byWidgetPredicate((w) => w is NavBall && w.item.label == label);

  test('الفجوة: ما حول الكرة خارج الشريط، وما تحتها وبجانبها داخله', () {
    const s = Size(380, 60);
    for (final gap in [2.0, 6.0]) {
      final a = (x: 150.0, y: -1.0, r: 31 + gap), b = (x: 150 + 31 + 27 + gap * 2, y: -1.0, r: 27 + gap);
      final path = navBarPath(s, 24, [a, b], 10);
      expect(path.getBounds().inflate(0.01).contains(path.getBounds().topLeft), isTrue);
      expect(path.getBounds().top, greaterThanOrEqualTo(-0.01));
      for (final h in [a, b]) {
        expect(path.contains(Offset(h.x, h.y + h.r - 1)), isFalse);
        expect(path.contains(Offset(h.x, h.y + h.r + 1)), isTrue);
      }
      expect(path.contains(const Offset(60, 1)), isTrue);
      expect(path.contains(const Offset(320, 1)), isTrue);
      expect(path.contains(const Offset(1, 1)), isFalse);
      // القمة بين الكرتين جزء من الشريط.
      expect(path.contains(Offset(a.x + a.r, 40)), isTrue);
    }
  });

  test('الفجوة الكاملة تقطع الشريط من أعلاه إلى أسفله حول الكرتين', () {
    for (final (h, size) in [(60.0, 62.0), (84.0, 40.0), (50.0, 90.0)]) {
      final r = size / 2 + 6;
      final a = (x: 160.0, y: h / 2, r: r), b = (x: 160 + r * 2, y: h / 2, r: r);
      final path = navSplitPath(Size(380, h), 24, [a, b], 10);
      for (final y in [1.0, h / 2, h - 1]) {
        for (final x in [a.x, a.x + r, b.x]) {
          expect(path.contains(Offset(x, y)), isFalse, reason: '$h $x $y');
        }
        expect(path.contains(Offset(60, y)), isTrue);
        expect(path.contains(Offset(b.x + r + 40, y)), isTrue);
      }
      // الحافة تلامس حدود الفراغ حول الكرة ولا تدخله.
      expect(path.contains(Offset(a.x - r - 1, h / 2)), isTrue);
      expect(path.contains(Offset(a.x - r + 1, h / 2)), isFalse);
      final box = path.getBounds();
      expect([box.left, box.top, box.right, box.bottom], [for (final v in [0.0, 0.0, 380.0, h]) closeTo(v, 0.01)]);
    }
  });

  testWidgets('كل الأنماط والأشكال تُرسم، والزر وسط الشريط', (t) async {
    final by = {for (final i in fineItems) i.key: i.options.split('|').map((x) => x.split(':').first).toList()};
    for (var i = 0; i < by['topSkin']!.length; i++) {
      String at(String k) => by[k]![i % by[k]!.length];
      FineLook.current = FineLook.parse({for (final k in ['topSkin', 'topShape', 'navSkin', 'navShape', 'navCut', 'navTile', 'navBallStyle']) k: at(k)});
      await open(t);
      expect(t.takeException(), isNull, reason: '$i');
      await close(t);
    }
    FineLook.current = FineLook.parse(const {});
    await open(t);
    final bar = t.getRect(find.descendant(of: find.byType(LuxNavBar), matching: find.byType(ClipPath)).first);
    expect(t.getCenter(ball('أضف إعلان')).dy, closeTo(bar.center.dy, 0.5));
    expect(t.getCenter(ball('أضف إعلان')).dx, closeTo(411 / 2, 0.5));
    expect(find.byType(NavBall), findsOneWidget);
    await close(t);
  });

  testWidgets('أيقونات عائمة بلا شريط: لا لوح ولا أسماء، والضغط ينتقل، والصفحات تمتد تحتها', (t) async {
    addTearDown(() => FineLook.current = FineLook.parse(const {}));
    FineLook.current = FineLook.parse(const {'navShape': 'bare'});
    await open(t);
    final nav = find.byType(LuxNavBar);
    expect(find.descendant(of: nav, matching: find.byType(BarFill)), findsNothing);
    expect(find.descendant(of: nav, matching: find.text('حسابي')), findsNothing);
    bool extended() => t.widgetList<Scaffold>(find.byType(Scaffold)).any((s) => s.bottomNavigationBar != null && s.extendBody);
    expect(extended(), isTrue);
    await t.tap(find.descendant(of: nav, matching: find.bySemanticsLabel('حسابي')));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(ProfilePage), findsOneWidget);
    expect(extended(), isTrue);
    expect(t.takeException(), isNull);
    await close(t);
    // حركة الاختيار: لمرة تنتهي، والمستمرة تتوقف حين تنتقل لغيرها أو تُلغى.
    for (final move in ['bounce', 'flip', 'spin', 'shake', 'pulse', 'float']) {
      FineLook.current = FineLook.parse({'navMove': move});
      await open(t);
      await t.pump(const Duration(milliseconds: 300));
      expect(t.takeException(), isNull, reason: move);
      await close(t);
    }
    // كل الأشكال بأكبر حجم وبروز بلا تداخل.
    for (final style in ['solid', 'coin', 'tile', 'flat']) {
      FineLook.current = FineLook.parse({'navShape': 'bare', 'navBareStyle': style, 'navBareSize': 84, 'navBareLift': 14, 'navBareGrow': 1.6});
      await open(t);
      expect(t.takeException(), isNull, reason: style);
      await close(t);
    }
    FineLook.current = FineLook.parse(const {'navShape': 'bare', 'navBareText': true});
    await open(t);
    expect(find.descendant(of: nav, matching: find.text('حسابي')), findsOneWidget);
    await close(t);
  });

  testWidgets('زر الوسط ينبض، ويتوقف إن أوقفته الإدارة', (t) async {
    await open(t);
    double scale() => t.widget<Transform>(find.descendant(of: ball('أضف إعلان'), matching: find.byType(Transform)).last).transform.getMaxScaleOnAxis();
    final seen = <double>{};
    for (var i = 0; i < 16; i++) {
      await t.pump(const Duration(milliseconds: 170));
      seen.add(double.parse(scale().toStringAsFixed(3)));
    }
    expect(seen.length, greaterThan(3));
    FineLook.current = FineLook.parse(const {'navPulse': 0});
    await t.pumpWidget(const SizedBox());
    await open(t);
    expect(scale(), 1);
    await close(t);
  });

  testWidgets('زر الإضافة ينشر في القسم المختار ولا يمسح ما كُتب عند تغييره', (t) async {
    final st = await open(t);
    final cats = [for (final c in st.shownCategories) if (c.id != 'auctions') c];
    Future<void> pick(String label) async {
      await t.tap(ball('أضف إعلان'));
      await settle(t);
      await t.ensureVisible(find.text(label).last);
      await t.tap(find.text(label).last);
      await settle(t);
    }

    await pick(cats[2].name);
    expect(find.byType(AddListingPage), findsOneWidget);
    expect(find.descendant(of: find.byType(AddListingPage), matching: find.text(cats[2].name)), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'عنوان الإعلان'), 'كنب جديد');
    await pick('مزاد');
    expect(find.text('كنب جديد'), findsOneWidget);
    expect(t.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'عرض في المزاد')).value, isTrue);
    await close(t);
  });

  testWidgets('الوظيفة من زر الإضافة نفسه، والسيرة ليست نشراً', (t) async {
    for (final (label, page) in [('أعلن عن وظيفة شاغرة', JobEditorPage), ('أعلن أنك تبحث عن عمل', JobEditorPage)]) {
      await open(t);
      await t.tap(ball('أضف إعلان'));
      await settle(t);
      expect(find.text('سيرة ذاتية'), findsNothing);
      await t.ensureVisible(find.text(label));
      await t.tap(find.text(label));
      await settle(t);
      expect(find.byType(page), findsOneWidget, reason: label);
      await close(t);
    }
  });

  Map<String, dynamic> section(String id, String label, String kind, List<String> items, String button, String icon) =>
      {'id': id, 'label': label, 'kind': kind, 'items': items, 'button': button, 'icon': icon, 'buttonIcon': icon};
  RemoteControl mains([List<Map<String, dynamic>> more = const []]) => RemoteControl.fromJson({
        'mainSections': [
          section('m1', 'حراج', 'market', ['furniture', 'cars', 'phones'], 'نشر إعلان', 'add'),
          section('m2', 'عقارات', 'market', ['rentals'], 'نشر عقار', 'add'),
          section('m3', 'إيجار سيارة', 'services', ['ride', 'parcel', 'transport', 'flatbed'], 'بحث', 'search'),
          section('m4', 'وظائف', 'jobs', ['offer', 'seeker'], 'طلب وظيفة', 'jobs'),
          ...more,
        ],
      });

  testWidgets('زر الوسط والأقسام الفرعية يتبعان القسم الرئيسي', (t) async {
    await open(t, set: (st) => st.control = mains());
    expect(ball('نشر إعلان'), findsOneWidget);
    expect(find.descendant(of: find.byType(CategoryStrip), matching: find.text('أثاث')), findsOneWidget);
    expect(find.text('شقق وغرف'), findsNothing);
    // المزاد ليس في أي قسم رئيسي، فيبقى في الأول.
    expect(find.descendant(of: find.byType(CategoryStrip), matching: find.text('مزاد')), findsOneWidget);
    await t.tap(find.text('عقارات'));
    await settle(t);
    expect(ball('نشر عقار'), findsOneWidget);
    expect(find.descendant(of: find.byType(CategoryStrip), matching: find.text('شقق وغرف')), findsOneWidget);
    await t.tap(ball('نشر عقار'));
    await settle(t);
    expect(find.descendant(of: find.byType(SheetBody), matching: find.text('شقق وغرف')), findsOneWidget);
    expect(find.descendant(of: find.byType(SheetBody), matching: find.text('أثاث')), findsNothing);
    expect(find.text('أعلن عن وظيفة شاغرة'), findsNothing);
    await close(t);
  });

  testWidgets('خيارات النشر وشكل الزر من القسم الرئيسي', (t) async {
    await open(t, set: (st) => st.control = RemoteControl.fromJson({
          'mainSections': [
            section('m1', 'حراج', 'market', ['furniture'], 'نشر إعلان', 'add'),
            {
              ...section('m2', 'مطاعم', 'market', ['cars'], 'نشر وجبة', 'food'),
              'buttonColor': '#C2410C',
              'buttonStyle': 'flat',
              'buttonSize': 60,
              'publish': {'mode': 'direct', 'auction': false, 'condition': false, 'minPhotos': 1, 'video': 'off', 'formTitle': 'إضافة وجبة', 'nameLabel': 'اسم الوجبة'},
            },
          ],
        }));
    await t.tap(find.text('مطاعم'));
    await settle(t);
    final b = t.widget<NavBall>(ball('نشر وجبة'));
    expect([b.item.color, b.item.style, b.size], [const Color(0xFFC2410C), 'flat', 60]);
    await t.tap(ball('نشر وجبة'));
    await settle(t);
    // النموذج مباشرة بلا نافذة، وبخاناته الخاصة.
    expect(find.text('إضافة وجبة'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'اسم الوجبة'), findsOneWidget);
    expect(find.text('الحالة'), findsNothing);
    expect(find.text('عرض في المزاد'), findsNothing);
    expect(find.text('فيديو الإعلان'), findsNothing);
    expect(find.text('0 / 1 إجباري'), findsOneWidget);
    await close(t);
  });

  test('خيارات القسم: ترتيب خاناته وما يُخفى منها، وقيم غير معروفة لا تكسر العرض', () {
    const all = ['title', 'category', 'price', 'condition', 'description', 'media', 'auction', 'feature'];
    final r = PublishRules.from(const {'fields': ['price', 'title', 'x'], 'condition': false, 'feature': false, 'description': 'off', 'who': 'verified', 'allowed': false});
    expect(r.order(all), ['price', 'title', 'category', 'media', 'auction']);
    expect([r.allowed, r.who], [false, 'verified']);
    expect(const PublishRules().order(all), all);
    final m = MainSection.listFrom(const [{'id': 's1', 'label': 'حراج', 'kind': 'market', 'items': ['cars'], 'sort': 'ghost', 'subStyle': 7, 'hideParts': ['banner']}]).single;
    expect([m.sort, m.subStyle, m.hideParts], ['newest', '', ['banner']]);
    expect(m.having(const ['cars']).hideParts, ['banner']);
  });

  testWidgets('قسم محصور النشر: الزر يشرح السبب، وشاشته بلا ما أخفته الإدارة', (t) async {
    RemoteControl make(Map<String, Object> publish, List<String> hide) => RemoteControl(
          mainSections: MainSection.listFrom([
            {'id': 's1', 'label': 'حراج', 'kind': 'market', 'items': ['furniture', 'cars'], 'button': 'نشر إعلان', 'publish': publish, 'hideParts': hide, 'sort': 'priceLow'},
            {'id': 's4', 'label': 'وظائف', 'kind': 'jobs', 'items': ['offer']},
          ]),
        );
    final st = await open(t, set: (st) => st.control = make(const {'who': 'verified', 'allowed': false}, const ['search']));
    expect(find.byType(ListingSearchField), findsNothing);
    expect(st.sectionSort, 'priceLow');
    final prices = [for (final l in st.filtered) l.priceSar];
    expect(prices, [...prices]..sort());
    await t.tap(ball('نشر إعلان'));
    await settle(t);
    expect(find.textContaining('للحسابات الموثقة'), findsOneWidget);
    await close(t);
    await open(t, set: (st) => st.control = make(const {'who': 'verified'}, const []));
    expect(find.byType(ListingSearchField), findsOneWidget);
    await close(t);
  });

  testWidgets('إيجار سيارة: خدماته شريط يُمرَّر، والخريطة والتفاصيل تحته', (t) async {
    await open(t, set: (st) => st.control = mains());
    await t.tap(find.text('إيجار سيارة'));
    await settle(t);
    final strip = find.byType(CategoryStrip);
    Finder chip(String x) => find.descendant(of: strip, matching: find.text(x));
    for (final x in ['مشوار', 'توصيل طرد', 'نقل عفش وبضائع', 'إيجار سطحة', 'طلباتي']) {
      expect(chip(x), findsOneWidget);
    }
    // ما لا يتسع يصل إليه المستخدم بالسحب.
    expect(t.getRect(chip('إيجار سطحة')).left, lessThan(0));
    await t.drag(chip('مشوار'), const Offset(500, 0));
    await settle(t);
    await t.tap(chip('إيجار سطحة'));
    await settle(t);
    expect(t.widget<UberRidePage>(find.byType(UberRidePage)).service, 'flatbed');
    // بلا وجهة: زر البحث يطلب تحديدها على الخريطة أولاً.
    await t.tap(ball('بحث'));
    await settle(t);
    expect(find.byType(MapPointPickerPage), findsOneWidget);
    await close(t);
  });

  testWidgets('أقسام رئيسية كثيرة: الصف يُمرَّر والمختار يظهر كاملاً', (t) async {
    final st = await open(t, set: (st) => st.control = mains([
          section('m5', 'أجهزة ومعدات', 'market', ['phones'], 'نشر جهاز', 'add'),
          section('m6', 'قطع الغيار والإكسسوارات', 'market', ['cars'], 'نشر قطعة', 'add'),
        ]));
    final last = find.text('قطع الغيار والإكسسوارات');
    expect(t.getRect(last).left, lessThan(0));
    st.setMain('m6');
    await settle(t);
    await settle(t);
    expect(t.getRect(last).left, greaterThan(0));
    expect(ball('نشر قطعة'), findsOneWidget);
    await close(t);
  });

  testWidgets('مطاعم: ثلاث بطاقات مربعة في الصف باسم المطعم، واختيار مطعم يحصرها به', (t) async {
    ListingItem dish(String id, String title, String seller, String business) => ListingItem.fromJson({
          'id': id, 'title': title, 'categoryId': 'pizza1', 'priceSar': 25, 'sellerId': seller, 'seller': 'بائع $seller', 'businessName': business, 'city': 'الرياض', 'createdAt': DateTime.now().toIso8601String(),
        })!;
    final st = await open(t, set: (st) => st
      ..categories.add(CategoryItem('pizza1', 'بيتزا', Icons.local_pizza_rounded))
      ..listings.insertAll(0, [dish('d1', 'بيتزا خضار', 's1', 'مطعم البيت'), dish('d2', 'بيتزا جبن', 's1', 'مطعم البيت'), dish('d3', 'بيتزا دجاج', 's2', ''), dish('d4', 'بيتزا لحم', 's2', '')])
      ..control = mains([
        {...section('m8', 'مطاعم', 'market', ['pizza1'], 'نشر وجبة', 'food'), 'layout': 'grid', 'columns': 3, 'stores': true, 'allLabel': 'كل المأكولات'},
      ]));
    st.setMain('m8');
    await settle(t);
    final cards = [for (final x in ['بيتزا خضار', 'بيتزا جبن', 'بيتزا دجاج', 'بيتزا لحم']) t.getRect(find.text(x))];
    // الأحدث أولاً: ثلاث في الصف الأول والرابعة بعده.
    expect([cards[3].top, cards[2].top], [cards[1].top, cards[1].top]);
    expect(cards[0].top, greaterThan(cards[1].top));
    expect(find.descendant(of: find.byType(ProductGrid), matching: find.text('مطعم البيت')), findsNWidgets(2));
    expect(find.descendant(of: find.byType(ProductGrid), matching: find.text('بائع s2')), findsNWidgets(2));
    final strip = find.byType(StoreStrip);
    await t.tap(find.descendant(of: strip, matching: find.text('مطعم البيت')));
    await settle(t);
    expect(st.listingFilters['seller'], 's1');
    expect(find.text('بيتزا لحم'), findsNothing);
    expect(find.text('بيتزا جبن'), findsOneWidget);
    expect(find.text('صفحة البائع'), findsOneWidget);
    await t.tap(find.descendant(of: strip, matching: find.text('كل المأكولات')));
    await settle(t);
    expect(find.text('بيتزا لحم'), findsOneWidget);
    // الانتقال إلى قسم آخر ينسى المطعم.
    st.setStore(st.stores.first);
    st.setMain('m1');
    expect([st.pickedStore, st.stores], [null, isEmpty]);
    await close(t);
  });

  testWidgets('قسم المتاجر: زر الوسط سلة بعددها، وإدارة الأصناف لصاحب المتجر وحده', (t) async {
    final dish = ListingItem.fromJson({'id': 'd1', 'title': 'بيتزا خضار', 'categoryId': 'pizza1', 'priceSar': 25, 'sellerId': 's1', 'seller': 'بائع', 'createdAt': DateTime.now().toIso8601String()})!;
    final st = await open(t, set: (st) => st
      ..paypalBackendUrl = 'https://server.test'
      ..categories.add(CategoryItem('pizza1', 'بيتزا', Icons.local_pizza_rounded))
      ..listings.insert(0, dish)
      ..control = mains([
        {...section('m8', 'مطاعم', 'market', ['pizza1'], 'السلة', 'food'), 'buttonIcon': 'cart', 'layout': 'grid', 'cart': true, 'publish': {'mode': 'direct', 'title': 'نشر وجبة', 'formTitle': 'إضافة وجبة'}},
      ]));
    st.setMain('m8');
    await settle(t);
    await t.tap(find.byTooltip('أضف إلى السلة').first);
    await settle(t);
    expect(find.text('عرض السلة'), findsNothing);
    expect(find.descendant(of: ball('السلة'), matching: find.text('1')), findsOneWidget);
    await t.tap(ball('السلة'));
    await settle(t);
    expect(find.text('إرسال الطلب'), findsOneWidget);
    await t.tapAt(const Offset(5, 5));
    await settle(t);
    // لا زر نشر داخل المتاجر، وقسمها لا يدخل نموذج الإعلان العادي.
    expect(find.text('نشر وجبة'), findsNothing);
    expect(find.text('إدارة المتجر'), findsNothing);
    expect([st.control.isStore('pizza1'), st.control.isStore('phones')], [true, false]);
    await close(t);
  });

  testWidgets('إخفاء زر لا يحرك بقية الأزرار، أو تتقارب إن اختارت الإدارة ذلك', (t) async {
    Map<String, Object?> hide(List<String> ids) => {
          'layouts': {
            'nav.tabs': [for (final id in ['home', 'auctions', 'add', 'chats', 'profile']) {'id': id, 'visible': !ids.contains(id)}],
          },
        };
    final st = await open(t);
    Map<String, double> places() => {for (final x in ['الرئيسية', 'الرسائل', 'حسابي']) x: t.getCenter(find.descendant(of: find.byType(LuxNavBar), matching: find.text(x))).dx};
    final before = places();
    final middle = t.getCenter(find.byType(NavBall)).dx;
    st
      ..control = RemoteControl.fromJson(hide(['auctions']))
      ..openTab('home');
    st.setCategory('all');
    await settle(t);
    expect(find.descendant(of: find.byType(LuxNavBar), matching: find.text('المزاد')), findsNothing);
    expect(places(), before);
    expect(t.getCenter(find.byType(NavBall)).dx, middle);
    await t.tap(find.descendant(of: find.byType(LuxNavBar), matching: find.text('حسابي')));
    await settle(t);
    expect(t.widget<LuxNavBar>(find.byType(LuxNavBar)).index, 4);
    FineLook.current = FineLook.parse(const {'hideKeep': false});
    addTearDown(() => FineLook.current = FineLook.parse(const {}));
    st.setCategory('all');
    await settle(t);
    expect(places(), isNot(before));
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('السلة: شريط أسفل الشاشة عند أول وجبة، وسلة واحدة لكل مطعم', (t) async {
    FineLook.current = FineLook.parse(const {'cartBarWhen': 'always'});
    addTearDown(() => FineLook.current = FineLook.parse(const {}));
    ListingItem dish(String id, String title, String seller, double price) => ListingItem.fromJson({
          'id': id, 'title': title, 'categoryId': 'pizza1', 'priceSar': price, 'sellerId': seller, 'seller': 'بائع $seller', 'createdAt': DateTime.now().toIso8601String(),
        })!;
    final st = await open(t, set: (st) => st
      ..paypalBackendUrl = 'https://server.test'
      ..categories.add(CategoryItem('pizza1', 'بيتزا', Icons.local_pizza_rounded))
      ..listings.insertAll(0, [dish('d1', 'بيتزا خضار', 's1', 25), dish('d2', 'بيتزا جبن', 's1', 30), dish('d3', 'شاورما', 's2', 12)])
      ..control = mains([
        {...section('m8', 'مطاعم', 'market', ['pizza1'], 'نشر وجبة', 'food'), 'layout': 'grid', 'columns': 3, 'stores': true, 'cart': true},
      ]));
    st.setMain('m8');
    await settle(t);
    expect(find.text('عرض السلة'), findsNothing);
    Finder add(String title) => find.descendant(of: find.ancestor(of: find.text(title), matching: find.byType(InkWell)).first, matching: find.byTooltip('أضف إلى السلة'));
    await t.tap(add('بيتزا خضار'));
    await settle(t);
    await t.tap(add('بيتزا خضار'));
    await t.tap(add('بيتزا جبن'));
    await settle(t);
    expect([st.cart.count, st.cart.total], [3, 80.0]);
    // الشريط فوق شريط التبويبات وداخل الشاشة.
    final bar = t.getRect(find.text('عرض السلة'));
    expect(bar.bottom, lessThan(t.getRect(find.byType(LuxNavBar)).bottom - 50));
    expect(bar.top, greaterThan(600));
    // مطعم آخر: سؤال، والرفض يبقي السلة.
    await t.tap(add('شاورما'));
    await settle(t);
    expect(find.text('سلة جديدة؟'), findsOneWidget);
    await t.tapAt(const Offset(5, 5));
    await settle(t);
    expect([st.cart.sellerId, st.cart.count], ['s1', 3]);
    await t.tap(find.text('عرض السلة'));
    await settle(t);
    expect(find.text('إرسال الطلب'), findsOneWidget);
    expect(find.text('استلام من المتجر'), findsOneWidget);
    expect(t.takeException(), isNull);
    // محفوظة: تعود بعد إعادة الفتح.
    final again = HarajState()..cart.restore('{"sellerId":"s1","sellerName":"م","lines":[{"id":"d1","title":"x","price":5,"qty":2},{"id":"","qty":1}]}');
    expect([again.cart.count, again.cart.total], [2, 10.0]);
    st.cart.clear();
    await settle(t);
    expect(find.text('السلة فارغة'), findsOneWidget);
    await close(t);
  });

  testWidgets('وظائف: قائمتها في الرئيسية وزرها يعلن عنها', (t) async {
    await open(t, set: (st) => st.control = mains());
    await t.ensureVisible(find.text('وظائف'));
    await t.pump();
    await t.tap(find.text('وظائف'));
    await settle(t);
    expect(t.widget<JobsFeed>(find.byType(JobsFeed)).kind, 'offer');
    await t.tap(find.text('باحثون عن عمل'));
    await settle(t);
    expect(t.widget<JobsFeed>(find.byType(JobsFeed)).kind, 'seeker');
    expect(find.text('سيرة ذاتية'), findsNothing);
    await t.tap(ball('طلب وظيفة'));
    await settle(t);
    await t.tap(find.text('أعلن أنك تبحث عن عمل'));
    await settle(t);
    expect(find.byType(JobEditorPage), findsOneWidget);
    await close(t);
  });

  test('الأقسام الموقوفة تختفي من الرئيسية، والإعلانات تُطلب حسب القسم', () {
    final st = HarajState()..control = mains();
    List<String> shown() => [for (final m in st.mains) m.label];
    expect(shown(), ['حراج', 'عقارات', 'إيجار سيارة', 'وظائف']);
    expect(st.sectionFilters, {'notCategories': 'rentals'});
    expect(st.hasSearch, isFalse);
    st.setMain('m2');
    expect(st.sectionFilters, {'categories': 'rentals'});
    // قسم فُتح من بنر ينقل إلى قسمه الرئيسي.
    st.setCategory('cars');
    expect([st.main!.id, st.sectionFilters, st.listingFilters], ['m1', isEmpty, {'category': 'cars'}]);
    st.setMain('m3');
    expect(st.sectionFilters, isEmpty);
    st.enableShipping = false;
    st.enableJobs = false;
    expect([shown(), st.main!.id], [['حراج', 'عقارات'], 'm1']);
    st.enableRentals = false;
    expect(shown(), isEmpty);
    st
      ..enableRentals = true
      ..control = RemoteControl.fromJson({'mainSections': const [], 'layouts': {'home.sections': [{'id': 'mains', 'visible': false}]}});
    expect(st.main, isNull);
  });

  testWidgets('بلا أقسام رئيسية تبقى المشاوير والوظائف في شريط الأقسام', (t) async {
    await open(t);
    expect(find.byType(MainTabs), findsNothing);
    expect(find.text('مشاوير'), findsOneWidget);
    await close(t);
  });

  test('ما توقفه الإدارة لا يُعرض للنشر', () {
    final st = HarajState();
    expect(publishKinds(st), ['auction', 'offer', 'seeker']);
    expect(publishKinds(st, jobsOnly: true), ['offer', 'seeker']);
    st.enableJobs = false;
    expect(publishKinds(st), ['auction']);
    st.enableAuctions = false;
    expect(publishKinds(st), isEmpty);
  });
}
