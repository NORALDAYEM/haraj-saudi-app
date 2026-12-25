// شكل السحب للتحديث من الاستوديو: كل شكل يُرسم ويتحرك، والمكان والسرعة ومدة الظهور تتبع الخانات.
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/fine_look.dart' show fineItems;
import 'package:haraj_saudi_app/core/ui_text.dart';
import 'package:haraj_saudi_app/features/shared/app_refresh.dart';
import 'package:haraj_saudi_app/theme/app_theme.dart';

import 'user_harness.dart' show loadUiFonts;

void main() {
  setUpAll(loadUiFonts);
  tearDown(() => FineLook.current = const {});

  Map<String, String> options(String key) => {
        for (final o in fineItems.firstWhere((x) => x.key == key).options.split('|')) o.split(':').first: o.split(':').last,
      };
  Widget app(Widget body) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.build(ThemePreset.emerald, Brightness.light),
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: body)),
      );
  Widget list({Future<void> Function()? load}) => AppRefresh(
        onRefresh: load ?? () async {},
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: const [SizedBox(height: 200, child: Text('محتوى'))]),
      );
  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(400, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  testWidgets('كل شكل مع كل حركة يُرسم بلا خطأ', (t) async {
    phone(t);
    for (final (s, tone) in [for (final s in options('refShape').keys) for (final x in options('refTone').keys) (s, x)]) {
      for (final m in options('refMotion').keys) {
        FineLook.current = {'refShape': s, 'refTone': tone, 'refMotion': m, 'refSize': 60.0};
        await t.pumpWidget(app(Center(key: UniqueKey(), child: const RefreshMark(running: true))));
        for (var i = 0; i < 5; i++) {
          await t.pump(const Duration(milliseconds: 370));
        }
        expect(t.takeException(), isNull, reason: '$s $tone $m');
      }
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('الأشكال تتحرك فعلاً، والسرعة تغيّر مدتها', (t) async {
    phone(t);
    final key = GlobalKey();
    Future<List<int>> shot() async {
      late List<int> bytes;
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
        bytes = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
      });
      return bytes;
    }

    for (final s in options('refShape').keys) {
      FineLook.current = {'refShape': s, 'refSize': 60.0};
      await t.pumpWidget(app(Center(key: UniqueKey(), child: RepaintBoundary(key: key, child: const RefreshMark(running: true)))));
      await t.pump();
      final first = await shot();
      await t.pump(const Duration(milliseconds: 300));
      expect(await shot(), isNot(first), reason: s);
      // دورة كاملة بالسرعة المضاعفة تنتهي في 800 جزء من الثانية فتعود الصورة نفسها.
      if (s != 'dots') continue;
      FineLook.current = {'refShape': s, 'refSize': 60.0, 'refSpeed': 2.0};
      await t.pumpWidget(app(Center(key: UniqueKey(), child: RepaintBoundary(key: key, child: const RefreshMark(running: true)))));
      await t.pump();
      final start = await shot();
      await t.pump(const Duration(milliseconds: 400));
      expect(await shot(), isNot(start));
      await t.pump(const Duration(milliseconds: 400));
      expect(await shot(), start);
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('كل شكل له رسمة ملونة ورمز بلون واحد مختلفان، والحجم يتبع الخانة', (t) async {
    phone(t);
    final key = GlobalKey();
    for (final s in options('refShape').keys.where((x) => x != 'globe')) {
      final shots = <List<int>>[];
      for (final tone in options('refTone').keys) {
        FineLook.current = {'refShape': s, 'refTone': tone, 'refSize': 150.0, 'refPad': 10.0};
        await t.pumpWidget(app(Center(key: UniqueKey(), child: RepaintBoundary(key: key, child: const RefreshMark(running: true)))));
        await t.pump(const Duration(milliseconds: 200));
        expect(t.getSize(find.byType(RefreshMark)), const Size.square(170));
        await t.runAsync(() async {
          final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
          shots.add((await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List());
        });
      }
      expect(shots.first, isNot(shots.last), reason: s);
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('المكان يتبع الاختيار، والمعاينة تبقيه ظاهراً', (t) async {
    phone(t);
    Future<Offset> at(String y, String x) async {
      FineLook.current = {'refY': y, 'refX': x, 'refGap': 50.0, 'refSize': 26.0};
      await t.pumpWidget(app(RefreshPreview(on: true, child: KeyedSubtree(key: UniqueKey(), child: list()))));
      await t.pump(const Duration(milliseconds: 400));
      return t.getCenter(find.byType(RefreshMark));
    }

    expect(await at('top', 'center'), const Offset(200, 50 + 18));
    expect(await at('middle', 'center'), const Offset(200, 400));
    expect(await at('bottom', 'right'), const Offset(400 - 16 - 18, 800 - 50 - 18));
    expect((await at('top', 'left')).dx, 16 + 18);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('التحديث السريع يبقي العلامة أقل مدة ثم تختفي', (t) async {
    phone(t);
    FineLook.current = {'refMin': 2.0};
    await t.pumpWidget(app(list()));
    double shown() => t.widget<AnimatedOpacity>(find.descendant(of: find.byType(AppRefresh), matching: find.byType(AnimatedOpacity)).first).opacity;
    expect(shown(), 0);
    await t.fling(find.text('محتوى'), const Offset(0, 320), 1000);
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(shown(), 1);
    for (var i = 0; i < 25; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(shown(), 0);
    await t.pumpWidget(const SizedBox());
  });
}
