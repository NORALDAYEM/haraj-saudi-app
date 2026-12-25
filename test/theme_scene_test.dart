import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/app_icons.dart';
import 'package:haraj_saudi_app/core/fine_look.dart';
import 'package:haraj_saudi_app/features/experience/experience.dart' show AmbienceEffects;
import 'package:haraj_saudi_app/features/theme_scene.dart';
import 'package:haraj_saudi_app/features/ui_kit.dart';
import 'package:haraj_saudi_app/main.dart';
import 'package:haraj_saudi_app/theme/theme_settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'user_harness.dart';

Map<String, Object?> item(String id, String name, String group, {Map<String, Object?>? scene, String country = '', Map<String, Object?> style = const {}}) => {
      'id': id, 'name': name, 'tagline': 'وصف $name', 'group': group, 'country': country, 'light': {'primary': '#0B5D34'}, 'dark': {}, 'style': style, if (scene != null) 'scene': scene, //
    };
const scene = {'image': '/theme-scenes/images/dunes.webp', 'video': '', 'thumb': '/theme-scenes/thumbs/dunes.webp', 'credit': 'Photographer, CC BY 4.0', 'motion': 'pan', 'effect': 'sand', 'density': 20, 'speed': 1, 'shadeLight': 71, 'shadeDark': 60, 'card': 80};

HarajState state() => HarajState()
  ..paypalBackendUrl = 'https://server.test'
  ..applyRemoteConfig({
    'appearance': {'defaultPreset': 'emerald', 'defaultMode': 'light'},
    'themes': {
      'defaultId': 'emerald',
      'season': null,
      'groups': {'basic': 'أساسية', 'country': 'الدول', 'nature': 'طبيعة'},
      'items': [
        item('emerald', 'الزمردي', 'basic'),
        item('dunes', 'كثبان الرمال', 'nature', scene: scene, style: {'topSkin': 'gold', 'iconStyle': 'color'}),
        item('egypt', 'مصر', 'country', country: 'EG', scene: scene),
        item('saudi', 'السعودية', 'country', country: 'SA', scene: scene),
      ],
    },
  });

void main() {
  setUpAll(() async {
    HttpOverrides.global = FakeServer();
    SharedPreferences.setMockInitialValues({});
    TestWidgetsFlutterBinding.ensureInitialized();
    mockPlugins();
    await loadUiFonts();
  });
  tearDown(() {
    ThemeLibrary.apply(null);
    FineLook.theme = const {};
    AppIcon.themed = null;
  });

  test('خلفية الثيم تصل بروابط كاملة، والروابط الغريبة لا تُقبل', () {
    final st = state()..setThemePreset('dunes');
    final s = st.themePreset.scene!;
    expect(s.image, 'https://server.test/theme-scenes/images/dunes.webp');
    expect([s.effect, s.motion, s.shadeLight, s.card], ['sand', 'pan', 71, 80]);
    expect(ThemeScene.fromJson({'image': '//evil.test/a.webp'}, 'https://server.test'), isNull);
    expect(ThemeScene.fromJson({'image': 'http://x.test/a.webp'}, 'https://server.test'), isNull);
    expect(ThemeScene.fromJson({'image': '/a.webp'}, ''), isNull);
    expect(ThemeScene.fromJson({'effect': 'snow', 'density': 9999}, '')!.density, 120);
  });

  test('الشريط والأيقونات تتبع الثيم المختار، وتعود للاستوديو مع غيره', () {
    final st = state()..setThemePreset('dunes');
    st.wearPreset(st.themePreset);
    expect(fineText('topSkin'), 'gold');
    expect(AppIcon.colorful, isTrue);
    st.setThemePreset('emerald');
    st.wearPreset(st.themePreset);
    expect(fineText('topSkin'), 'navy');
    expect(AppIcon.colorful, isFalse);
  });

  testWidgets('الخلفية خلف الشاشات، وإيقاف الحركة يوقف التأثير ويبقي الصورة', (tester) async {
    final st = state()..setThemePreset('dunes');
    Widget app() => MaterialApp(
          theme: applyGlass(st.buildTheme(st.themePreset, Brightness.light), st),
          home: ListenableBuilder(listenable: st, builder: (_, __) => AppBackground(st: st, child: const Text('محتوى'))),
        );
    await tester.pumpWidget(app());
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ThemeSceneView), findsOneWidget);
    expect(find.byType(AmbienceEffects), findsOneWidget);
    expect(find.descendant(of: find.byType(ThemeSceneView), matching: find.byType(Image)), findsOneWidget);
    st.setThemeMotion(false);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(AmbienceEffects), findsNothing);
    expect(find.descendant(of: find.byType(ThemeSceneView), matching: find.byType(Image)), findsOneWidget);
    await tester.pumpAndSettle();
    st.setThemePreset('emerald');
    await tester.pumpWidget(app());
    await tester.pump();
    expect(find.byType(ThemeSceneView), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('كل تأثير يُرسم بلا خطأ', (tester) async {
    for (final type in ['snow', 'stars', 'sparkles', 'crescents', 'fanous', 'petals', 'leaves', 'bubbles', 'fireflies', 'sand', 'rain', 'confetti', 'hearts', 'balloons']) {
      await tester.pumpWidget(MaterialApp(key: ValueKey(type), home: AmbienceEffects(cfg: {'type': type, 'density': 12})));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(tester.takeException(), isNull, reason: type);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('المكتبة بأقسامها، وثيم دولة المستخدم أولها، والمعاينة تطبّق الثيم', (tester) async {
    final issues = <String>[];
    for (final c in [...uiCases, const UiCase(360, 1, 'Tajawal', dark: true)]) {
      final st = state();
      issues.addAll(await checkScreen(tester, st, c, 'theme_library', () => ThemeSettingsPage(st), height: 900, act: (t) async {
        expect(find.text('كثبان الرمال'), findsOneWidget);
        await t.tap(find.text('الدول'));
        await t.pump(const Duration(milliseconds: 400));
        expect(find.text('كثبان الرمال'), findsNothing);
        expect(t.getTopLeft(find.text('السعودية')).dx, greaterThan(t.getTopLeft(find.text('مصر')).dx), reason: 'دولة المستخدم أولاً من اليمين');
      }));
      st.dispose();
    }
    expect(issues, isEmpty);
  });

  testWidgets('معاينة الثيم بصورته واسم المصور، ولا يُطبّق إلا بزر الاستخدام', (tester) async {
    final st = state()..setThemePreset('emerald');
    await tester.pumpWidget(MaterialApp(theme: st.buildTheme(st.themePreset, Brightness.light), home: Directionality(textDirection: TextDirection.rtl, child: ThemeSettingsPage(st))));
    await tester.tap(find.text('السعودية'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Photographer, CC BY 4.0'), findsOneWidget);
    expect(st.themePreset.id, 'emerald');
    await tester.tap(find.text('استخدام هذا الثيم'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(st.themePreset.id, 'saudi');
    await tester.pumpWidget(const SizedBox());
  });
}
