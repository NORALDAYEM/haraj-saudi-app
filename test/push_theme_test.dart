import 'dart:async';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/push.dart';
import 'package:haraj_saudi_app/features/notify_access_widgets.dart';
import 'package:haraj_saudi_app/core/notify_access.dart';
import 'package:haraj_saudi_app/features/chats_page.dart';
import 'package:haraj_saudi_app/features/notification_settings_page.dart';
import 'package:haraj_saudi_app/features/notifications_page.dart';
import 'package:haraj_saudi_app/main.dart';
import 'package:haraj_saudi_app/theme/theme_settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'user_harness.dart';

Map<String, Object?> theme(String id, String name, String primary, {Map<String, Object?> extra = const {}}) =>
    {'id': id, 'name': name, 'tagline': '', 'light': {'primary': primary}, 'dark': {}, 'style': {}, ...extra};

Map<String, dynamic> config({String preset = 'emerald', Map<String, Object?>? season, bool allow = true, String brand = ''}) => {
      'appearance': {'defaultPreset': preset, 'defaultMode': 'light', 'allowUserThemeChange': allow, 'primaryColor': brand},
      'themes': {
        'defaultId': preset,
        'season': season,
        'items': [
          theme('emerald', 'الزمردي', '#065F46'),
          theme('t1', 'اليوم الوطني', '#006C35', extra: {
            'dark': {'surface': '#001A0D'},
            'style': {'buttonStyle': 'soft', 'cardRadius': 0, 'fontFamily': 'Almarai'},
          }),
        ],
      },
    };
Map<String, Object?> season({bool force = false, int hours = 2}) =>
    {'id': 't1', 'force': force, 'to': DateTime.now().add(Duration(hours: hours)).toUtc().toIso8601String()};

final categories = [
  for (final (id, label) in [('chat', 'الرسائل'), ('auction', 'المزادات'), ('listings', 'إعلاناتي والتعليقات')])
    {'id': id, 'label': label, 'enabled': true, 'tone': 'pop', 'color': '#2563EB', 'popup': true},
];

void main() {
  setUpAll(() async {
    HttpOverrides.global = FakeServer();
    SharedPreferences.setMockInitialValues({});
    TestWidgetsFlutterBinding.ensureInitialized();
    mockPlugins();
    await loadUiFonts();
  });
  tearDown(() => ThemeLibrary.apply(null));

  test('ثيم الإدارة يُطبَّق بألوانه وشكله ويُشتق الناقص', () {
    final st = HarajState()..applyRemoteConfig(config());
    st.setThemePreset('t1');
    final light = st.buildTheme(st.themePreset, Brightness.light).extension<HarajPalette>()!;
    final dark = st.buildTheme(st.themePreset, Brightness.dark).extension<HarajPalette>()!;
    expect(light.primary, const Color(0xFF006C35));
    expect(light.primaryLight.computeLuminance(), greaterThan(light.primary.computeLuminance()));
    expect(dark.surface, const Color(0xFF001A0D));
    expect(st.themePreset.cardRadius, 0);
    // ألوان الاستوديو للثيم الافتراضي وحده.
    st.applyRemoteConfig(config(brand: '#FF0000'));
    expect(st.buildTheme(st.themePreset, Brightness.light).extension<HarajPalette>()!.primary, const Color(0xFF006C35));
    st.followAppTheme();
    expect(st.themePreset.id, 'emerald');
    expect(st.buildTheme(st.themePreset, Brightness.light).extension<HarajPalette>()!.primary, const Color(0xFFFF0000));
  });

  test('الثيم الموسمي يظهر في وقته ولا يلغي اختيار المستخدم إلا بإلزام', () {
    final st = HarajState()..applyRemoteConfig(config(season: season()));
    expect(st.themePreset.id, 't1');
    st.setThemePreset('emerald');
    expect(st.themePreset.id, 'emerald');
    st.applyRemoteConfig(config(season: season(force: true)));
    expect(st.themePreset.id, 't1');
    st.applyRemoteConfig(config(season: season(force: true, hours: -1)));
    expect(st.themePreset.id, 'emerald', reason: 'انتهى الموعد دون اتصال جديد');
  });

  test('ثيم محذوف أو خادم قديم يرجع للافتراضي', () {
    final st = HarajState()..applyRemoteConfig(config());
    st.setThemePreset('t1');
    final next = config();
    ((next['themes'] as Map)['items'] as List).removeLast();
    st.applyRemoteConfig(next);
    expect(st.themePreset.id, 'emerald');
    st.applyRemoteConfig({});
    expect(ThemePreset.all.length, ThemePreset.builtIn.length);
  });

  test('تغيير صوت النوع من الإدارة ينشئ قناة جديدة', () {
    final push = PushService.instance;
    expect(push.applyConfig({'active': true, 'categories': categories}), isTrue);
    expect(push.category('chat')!.channelId, 'push_chat_pop_h');
    expect(push.applyConfig({'active': true, 'categories': categories}), isFalse);
    expect(push.applyConfig({'active': true, 'categories': [{...categories.first, 'tone': 'bell', 'popup': false}]}), isTrue);
    expect(push.category('chat')!.channelId, 'push_chat_bell_d');
    // بلا تسجيل ناجح للجوال يبقى التنبيه المحلي عاملاً.
    expect(push.active, isFalse);
  });

  testWidgets('الضغط على إشعار رسالة يفتح محادثتها', (tester) async {
    final st = HarajState();
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    })));
    expect(notificationTarget(ctx, st, 'admin', ''), isNull);
    notificationTarget(ctx, st, 'chat', 'C1')!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<ChatThreadPage>(find.byType(ChatThreadPage)).threadId, 'C1');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
    expect(PushService.instance.openThreadId, isNull);
  });

  testWidgets('إعدادات الإشعارات والثيمات: حفظ حقيقي بلا تداخل', (tester) async {
    HarajState state() => HarajState()
      ..paypalBackendUrl = 'https://server.test'
      ..isLoggedIn = true
      ..phoneVerified = true
      ..verifiedUserId = 'u1'
      ..sessionToken = 'test-session'
      ..applyRemoteConfig(config(season: season(force: true)));
    final reply = {'ok': true, 'active': true, 'categories': categories, 'prefs': {'muted': [], 'hideText': false}};
    FakeServer.routes['/api/me/push'] = reply;
    FakeServer.routes['PUT /api/me/push'] = {...reply, 'prefs': {'muted': ['chat'], 'hideText': false}};
    final issues = <String>[];
    for (final c in [...uiCases, const UiCase(360, 1, 'Tajawal', dark: true)]) {
      final st = state();
      FakeServer.calls.clear();
      issues.addAll(await checkScreen(tester, st, c, 'push_settings', () => NotificationSettingsPage(st), act: (t) async {
        await t.tap(find.byType(Switch).first);
        await settle(t);
        expect(FakeServer.calls, contains('PUT /api/me/push'));
        expect(t.widget<Switch>(find.byType(Switch).first).value, isFalse);
      }));
      issues.addAll(await checkScreen(tester, st, c, 'themes', () => ThemeSettingsPage(st), height: 900));
      st.dispose();
    }
    expect(issues, isEmpty);
  });

  testWidgets('من لم يسمح بإشعارات الجوال: تنبيه ظاهر في الجرس والإعدادات، وتذكير لا يتكرر كل مرة', (tester) async {
    SharedPreferences.setMockInitialValues({});
    var allowed = false;
    NotifyAccess.probe = () async => allowed;
    addTearDown(() => NotifyAccess.probe = null);
    HarajState state() => HarajState()
      ..paypalBackendUrl = 'https://server.test'
      ..isLoggedIn = true
      ..phoneVerified = true
      ..verifiedUserId = 'u1'
      ..sessionToken = 'test-session';
    FakeServer.routes['/api/me/push'] = {'ok': true, 'active': true, 'categories': categories, 'prefs': {'muted': [], 'hideText': false}};
    final issues = <String>[];
    for (final c in uiCases) {
      final st = state();
      issues.addAll(await checkScreen(tester, st, c, 'push_blocked', () => NotificationsPage(st), act: (t) async {
        expect(find.text('تفعيل الإشعارات'), findsOneWidget);
      }));
      issues.addAll(await checkScreen(tester, st, c, 'push_settings_blocked', () => NotificationSettingsPage(st), act: (t) async {
        expect(find.text('تفعيل الإشعارات'), findsOneWidget);
        expect(find.text('إرسال إشعار تجريبي'), findsNothing);
      }));
      st.dispose();
    }
    expect(issues, isEmpty);

    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    })));
    Future<void> remind() async {
      unawaited(remindNotifyAccess(ctx));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    await remind();
    expect(find.text('فعّل إشعارات الجوال'), findsOneWidget);
    await tester.tap(find.text('ليس الآن'));
    await tester.pumpAndSettle();
    await remind();
    expect(find.text('فعّل إشعارات الجوال'), findsNothing, reason: 'لا يتكرر قبل المدة');
    SharedPreferences.setMockInitialValues({});
    allowed = true;
    await remind();
    expect(find.text('فعّل إشعارات الجوال'), findsNothing, reason: 'سمح بالإشعارات');
  });
}
