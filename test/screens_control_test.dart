import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/control_layouts.dart';
import 'package:haraj_saudi_app/core/fine_look.dart';
import 'package:haraj_saudi_app/core/ui_text.dart';
import 'package:haraj_saudi_app/features/live_preview.dart';
import 'package:haraj_saudi_app/features/shared/uia_widgets.dart';

import 'user_harness.dart';

/// التحكم في شاشات المشاوير والدخول والطلبات والتعليقات والمزادات والوظائف: المقاسات والترتيب والإخفاء.
void main() {
  setUpAll(() async {
    mockPlugins();
    await loadUiFonts();
    HttpOverrides.global = FakeServer();
  });
  tearDown(() => FineLook.current = FineLook.parse(const {}));

  const screens = ['ride', 'track', 'driverJob', 'orders', 'storeItems', 'comments', 'auctions', 'auctionPage', 'jobs', 'login'];
  // 'login' القديمة لها خاناتها الأخرى، فالمقصود هنا خانات الشاشات نفسها.
  final items = [for (final f in fineItems) if (const {'rides', 'orders', 'market', 'login'}.contains(f.group)) f];

  Future<void> pump(WidgetTester t, String focus, {Map<String, Object> fine = const {}, Map<String, Object> layouts = const {}, double text = 1}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(400, 830);
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: Center(
        child: LiveAppPreview(key: ValueKey(focus), config: {
          'ok': true,
          'appearance': {'fine': fine, 'fontScale': text},
          'control': {'layouts': layouts},
          'content': const {},
          'listings': const [],
        }, focus: focus),
      ),
    ));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 150));
    }
  }

  testWidgets('كل شاشة تُعرض بأصغر المقاسات وأكبرها بلا قص ولا طلب للخادم', (t) async {
    FakeServer.calls.clear();
    final dir = Platform.environment['UI_SHOTS'] ?? '';
    // التقاط الصورة يحمّل بلاطات الخريطة الوهمية، وفشلها لا يخص الشاشة.
    final old = FlutterError.onError;
    if (dir.isNotEmpty) FlutterError.onError = (d) => d.library == 'image resource service' ? null : old?.call(d);
    addTearDown(() => FlutterError.onError = old);
    for (final screen in screens) {
      for (final size in ['normal', 'min', 'max']) {
        await pump(t, screen, text: size == 'max' ? 1.2 : 1, fine: {
          if (size != 'normal')
            for (final f in items)
              if (f.type == 'n' || f.type == 'p')
                f.key: size == 'min' ? f.min : f.max
              else if (f.type == 'b')
                f.key: size == 'max'
              else if (f.type == 'c' && size == 'max')
                f.key: '#B3261E',
        });
        expect(t.takeException(), isNull, reason: '$screen $size');
        expect(find.byType(StateView), findsNothing, reason: '$screen بلا عينة');
        if (dir.isEmpty) continue;
        final box = t.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
        await t.runAsync(() async {
          final image = await box.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$dir/ctl_${screen}_$size.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(png!.buffer.asUint8List());
        });
      }
    }
    FlutterError.onError = old;
    await t.pumpWidget(const SizedBox());
    expect(FakeServer.calls.where((c) => c.contains('/api/') && !c.contains('/api/media/')), isEmpty);
  });

  test('الترتيب والإخفاء: المقفل يبقى، والجزء الفارغ بلا مسافة', () {
    for (final layout in ['track.sections', 'ride.sections', 'job.parts', 'order.parts', 'trip.parts', 'login.sections', 'login.quick', 'auction.sections', 'map.buttons']) {
      final all = [for (final i in controlItems) if (i.layout == layout) i];
      expect(all, isNotEmpty);
      final hidden = resolveLayout(layout, [for (final i in all.reversed) ControlSlot(i.id, false)]);
      expect(hidden, [for (final i in all.reversed) if (i.locked) i.id], reason: layout);
    }
    const a = Text('a'), b = Text('b');
    final out = laidOut(['y', 'none', 'x', 'empty'], {'x': [a], 'y': [b], 'empty': []}, gap: 8);
    expect(out.length, 3);
    expect(identical(out.first, b) && identical(out.last, a), isTrue);
  });

  testWidgets('ترتيب التتبع والدخول وإخفاء أجزائهما يظهر في الشاشة نفسها', (t) async {
    Map<String, Object> order(List<(String, bool)> ids) => {'x': [for (final (id, on) in ids) {'id': id, 'visible': on}]};
    double y(String text) => t.getCenter(find.textContaining(text).first).dy;
    await pump(t, 'track');
    expect(find.text('تم القبول'), findsOneWidget);
    expect(y('كابتن تجريبي') < y('رمز الركوب'), isTrue);
    await pump(t, 'track', layouts: {'track.sections': order([('codes', true), ('driver', true), ('steps', false)])['x']!});
    expect(find.text('تم القبول'), findsNothing);
    expect(y('رمز الركوب') < y('كابتن تجريبي'), isTrue);
    await pump(t, 'track', fine: {'trackSms': false});
    expect(find.text('رسالة'), findsNothing);
    expect(find.text('اتصال'), findsOneWidget);

    await pump(t, 'login', layouts: {'login.sections': order([('tagline', false), ('quick', true), ('card', true)])['x']!});
    expect(find.textContaining('حسابات موثّقة'), findsNothing);
    expect(y('الدعم الفني') < y('رقم الجوال'), isTrue);
    await pump(t, 'login', layouts: {'login.quick': order([('support', false)])['x']!});
    expect(find.text('الدعم الفني'), findsNothing);
    expect(find.text('حساب أعمال'), findsOneWidget);
  });
}
