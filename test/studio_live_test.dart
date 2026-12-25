import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/auth/phone_auth_pages.dart';
import 'package:haraj_saudi_app/core/app_icons.dart';
import 'package:haraj_saudi_app/core/ui_text.dart';
import 'package:haraj_saudi_app/features/listings_map_page.dart';
import 'package:haraj_saudi_app/features/live_preview.dart';
import 'package:haraj_saudi_app/features/profile_page.dart';
import 'package:haraj_saudi_app/features/shared/app_refresh.dart';
import 'package:haraj_saudi_app/main.dart';

import 'user_harness.dart';

Map<String, dynamic> config({Map<String, dynamic> look = const {}, Map<String, dynamic> control = const {}}) => {
      'ok': true,
      'appearance': look,
      'control': control,
      'content': {
        'categories': [
          {'id': 'cars', 'name': 'سيارات المعاينة', 'icon': 'car', 'active': true, 'order': 1},
        ],
      },
      'listings': [
        {
          'id': 'l1',
          'title': 'تويوتا لاندكروزر ٢٠٢٢ فل كامل نظيف جداً',
          'categoryId': 'cars',
          'priceSar': 285000,
          'gov': 'الرياض',
          'district': 'حي النرجس',
          'seller': 'أحمد',
          'condition': 'used',
          'bumpedAt': DateTime.now().toIso8601String(),
          'views': 1240,
          'commentsCount': 7,
        },
      ],
    };

void main() {
  setUpAll(() async {
    mockPlugins();
    await loadUiFonts();
    HttpOverrides.global = FakeServer();
  });
  tearDown(() {
    AppIcon.custom = const {};
    AppIcon.colorful = false;
  });

  test('every app icon has its picture inside the app', () {
    for (final icon in AppIcon.known) {
      expect(File(AppIcon.classicAsset(icon)).existsSync(), isTrue, reason: '$icon');
    }
    for (final f in [AppImages.riyadhHero, AppImages.homeBanner, AppImages.sofa, AppImages.iphoneSide]) {
      expect(File(AppImages.assetFor(f)!).existsSync(), isTrue);
    }
    expect(AppImages.assetFor('https://images.unsplash.com/photo-1555041469-a586c61ea9bc?auto=format&fit=crop&w=1200&q=80'), AppImages.sofa);
    expect(AppImages.assetFor('https://server.test/api/media/x'), isNull);
  });

  testWidgets('app icon: usual picture tinted, colored set, then the admin picture', (t) async {
    Future<Image> show() async {
      await t.pumpWidget(Directionality(textDirection: TextDirection.rtl, child: AppIcon(Icons.gavel_rounded, key: UniqueKey(), color: const Color(0xFF112233))));
      return t.widget<Image>(find.byType(Image));
    }

    expect((await show()).color, const Color(0xFF112233));
    expect(AppIcon.has(Icons.gavel_rounded), isFalse);
    AppIcon.colorful = true;
    expect((await show()).color, isNull);
    AppIcon.colorful = false;
    AppIcon.custom = {'gavel': 'https://server.test/api/media/a'};
    expect((await show()).image, isA<NetworkImage>());
    expect(AppIcon.has(Icons.gavel_rounded), isTrue);
  });

  Future<void> pump(WidgetTester t, Map<String, dynamic> c, String focus, {HarajState? owner}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(500, 900);
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: Center(child: LiveAppPreview(config: c, focus: focus, owner: owner))));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('live preview shows the real screens with the draft and sends nothing', (t) async {
    FakeServer.calls.clear();
    await pump(t, config(), 'app');
    expect(find.byType(HomePage), findsOneWidget);
    expect(find.text('سيارات المعاينة'), findsWidgets);
    await pump(t, config(look: {'appIcons': {'nav': {'nav_home': 'https://server.test/api/media/${'a' * 32}'}}}), 'bottomNav');
    expect(AppIcon.custom.keys, ['nav_home']);
    await pump(t, config(), 'profileTiles');
    expect(find.byType(ProfilePage), findsOneWidget);
    await pump(t, config(), 'login');
    expect(find.byType(LoginPage), findsOneWidget);
    await pump(t, config(), 'app');
    expect(find.byType(HomePage), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    expect(FakeServer.calls.where((c) => c != 'GET /api/media/${'a' * 32}'), isEmpty);
  });

  testWidgets('شريط سفلي قصير جداً: الرمز والاسم يصغران بلا قص', (t) async {
    for (final h in [40, 48]) {
      await pump(t, config(look: {'navBarHeight': h, 'navIconSize': 26, 'navHideOnScroll': true}), 'bottomNav');
      expect(t.takeException(), isNull, reason: '$h');
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('معاينة السحب للتحديث: العلامة ظاهرة بالشكل المختار، ولا تظهر في غيرها', (t) async {
    final look = {'fine': {'refShape': 'gavel', 'refTone': 'theme', 'refSize': 60, 'refY': 'middle'}};
    double shown() => t.widget<AnimatedOpacity>(find.ancestor(of: find.byType(RefreshMark), matching: find.byType(AnimatedOpacity)).first).opacity;
    await pump(t, config(look: look), 'refresh');
    expect(find.byType(HomePage), findsOneWidget);
    expect(shown(), 1);
    expect(find.descendant(of: find.byType(RefreshMark), matching: find.byIcon(Icons.gavel_rounded)), findsOneWidget);
    await pump(t, config(look: look), 'app');
    expect(shown(), 0);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('خانات الخريطة تعرض الخريطة الحقيقية بصورة المنتج وسعره', (tester) async {
    tester.view.physicalSize = const Size(390, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Widget preview(Map<String, dynamic> look) => MaterialApp(home: LiveAppPreview(config: config(look: look), focus: 'map'));
    await tester.pumpWidget(preview(const {}));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(ListingsMapPage), findsOneWidget);
    expect(find.textContaining('285,000'), findsWidgets);
    await tester.pumpWidget(preview(const {'fine': {'mapPriceShow': false, 'mapCardsShow': false}}));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.textContaining('285,000'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('live preview opens a real menu and reopens it with the new look', (t) async {
    FakeServer.calls.clear();
    Map<String, dynamic> look(double row) => {'fine': {'menuRow': row}};
    for (final (focus, text) in [('menuField', 'سيارات المعاينة'), ('menuDots', 'المحظورون')]) {
      for (final row in [48.0, 80.0]) {
        await pump(t, config(look: look(row)), focus);
        await t.pump(const Duration(milliseconds: 500));
        await t.pump(const Duration(milliseconds: 300));
        await t.pump(const Duration(seconds: 1));
        final line = find.ancestor(of: find.text(text), matching: find.byType(MenuLine));
        expect(line, findsOneWidget, reason: '$focus $row');
        expect(t.widget<Container>(find.descendant(of: line, matching: find.byType(Container)).first).constraints!.minHeight, row);
      }
    }
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    expect(FakeServer.calls, isEmpty);
  });

  testWidgets('live preview opens a real popup inside the phone with the new look', (t) async {
    for (final (focus, key, type) in [('popSheet', 'sheet', BottomSheet), ('popDialog', 'dlg', Dialog)]) {
      for (final v in [1.0, 0.5]) {
        await pump(t, config(look: {'fine': {'${key}Opacity': v, '${key}Height': v}}), focus);
        for (final ms in [500, 300, 1000, 1000]) {
          await t.pump(Duration(milliseconds: ms));
        }
        expect(find.descendant(of: find.byType(LiveAppPreview), matching: find.byType(type)), findsOneWidget, reason: '$focus $v');
        final m = t.widget<Material>(find.descendant(of: find.byType(type), matching: find.byType(Material)).first);
        expect(m.color!.a, closeTo(v, 0.01), reason: focus);
      }
    }
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('closing the preview gives the app its own settings back', (t) async {
    final owner = HarajState();
    addTearDown(owner.dispose);
    owner.applyRemoteConfig(jsonDecode(jsonEncode(config(look: {'iconStyle': 'color'}))) as Map<String, dynamic>);
    expect(AppIcon.colorful, isTrue);
    await pump(t, config(look: {'iconStyle': 'classic'}), 'app', owner: owner);
    expect(AppIcon.colorful, isFalse);
    await t.pumpWidget(const SizedBox());
    await t.pump();
    expect(AppIcon.colorful, isTrue);
  });
}
