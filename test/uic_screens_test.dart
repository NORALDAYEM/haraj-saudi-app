import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/app_icons.dart';
import 'package:haraj_saudi_app/features/experience/experience.dart';
import 'package:haraj_saudi_app/features/home_banners.dart';
import 'package:haraj_saudi_app/features/guest_support_page.dart';
import 'package:haraj_saudi_app/features/listing_actions.dart';
import 'package:haraj_saudi_app/features/profile_page.dart';
import 'package:haraj_saudi_app/features/report_sheet.dart';
import 'package:haraj_saudi_app/features/support_hub_page.dart';
import 'package:haraj_saudi_app/features/support_page.dart';
import 'package:haraj_saudi_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'user_harness.dart';
import 'user_screens_test.dart' show listing, opener, routes, state, tapText;

const _long = 'خصومات كبيرة على إعلانات السيارات والعقارات في كل مناطق المملكة حتى نهاية الشهر';

Map<String, Object> popup(String layout, int buttons, [int lines = 2]) => {
      'popups': [
        {
          'id': 'p$layout',
          'title': _long,
          'body': '$_long. ' * lines,
          'style': {'layout': layout, 'animation': 'fade', 'dismissible': true},
          'sound': {'type': 'none'},
          'schedule': {'delaySec': 0, 'frequency': 'every_open'},
          'buttons': [
            for (var i = 0; i < buttons; i++) {'text': 'تصفح العروض المميزة', 'action': 'close'}
          ],
        }
      ]
    };

/// يعرض الإشعار المنبثق أو شاشة الأذونات عبر مفتاح التنقل الحقيقي للتطبيق.
Widget nav(void Function(BuildContext c) open) =>
    Navigator(key: appNavigatorKey, onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => opener(open)));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    HttpOverrides.global = FakeServer();
    FakeServer.photo = File('assets/design/sofa.jpg').readAsBytesSync();
    await loadUiFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FakeServer.routes = routes();
    FakeServer.calls.clear();
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final c in ['xyz.luan/audioplayers', 'xyz.luan/audioplayers.global', 'xyz.luan/audioplayers.global/events']) {
      m.setMockMethodCallHandler(MethodChannel(c), (call) async {
        // قناة أحداث خاصة بكل مشغّل صوت تُنشأ عند الطلب.
        final id = call.arguments is Map ? (call.arguments as Map)['playerId'] : null;
        if (id != null) m.setMockMethodCallHandler(MethodChannel('xyz.luan/audioplayers/events/$id'), (_) async => null);
        return null;
      });
    }
    m.setMockMethodCallHandler(const MethodChannel('flutter.baseflow.com/permissions/methods'), (c) async {
      if (c.method == 'requestPermissions') return {for (final p in c.arguments as List) p: 0};
      return 0;
    });
  });
  tearDown(() => RemoteControl.current = const RemoteControl());

  final mine = ListingItem.fromJson(listing('l1', mine: true))!;
  void pop(HarajState st) => PopupCenter.instance.check(st, force: true);
  final permissions = {
    'enabled': true,
    'revision': 1,
    'intro': {'title': 'مرحباً بك في حراج السعودية', 'message': _long},
    'items': [
      for (final id in ['location', 'camera', 'photos', 'microphone', 'notifications'])
        {'id': id, 'enabled': true, 'when': 'launch', 'title': 'السماح بالوصول إلى الموقع', 'message': _long, 'required': true}
    ],
    'style': {'layout': 'fullscreen'},
    'deniedMessage': _long,
  };

  final screens = <String, (Widget Function(HarajState), Future<void> Function(WidgetTester)?, double, Map<String, Object>)>{
    'banner_categories': (
      (st) => Scaffold(
            body: ListView(children: [
              HomeBannerCarousel(
                  st: st
                    ..homeBanners = [
                      for (var i = 0; i < 2; i++)
                        HomeBanner(
                            id: '$i',
                            imageUrl: 'https://img.test/1.jpg',
                            badge: 'عرض نهاية الأسبوع',
                            title: _long,
                            subtitle: 'ميّز إعلانك اليوم ويصل لآلاف المشترين',
                            buttonText: 'تصفح العروض الآن',
                            linkType: 'category',
                            link: 'cars')
                    ]),
              CategoriesPanel(selectedId: 'cars', onSelect: (_) {}, entries: [
                for (final c in st.categories) CategoryEntry(id: c.id, label: c.name, icon: c.icon),
              ]),
            ]),
          ),
      null,
      500,
      const {}
    ),
    'edit_listing': (
      (st) => opener((c) => runListingAction(c, st, mine, 'edit')),
      (t) => tapText(t, 'فتح'),
      900,
      const {}
    ),
    'start_auction': (
      (st) => opener((c) => runListingAction(c, st, mine, 'auction')),
      (t) => tapText(t, 'فتح'),
      900,
      const {}
    ),
    'blocked': (
      (st) => BlockedUsersPage(st),
      null,
      600,
      {
        '/api/me/blocks': {
          'users': [
            for (var i = 0; i < 3; i++) {'id': 'u$i', 'name': 'عبدالرحمن بن عبدالعزيز الشمري القحطاني'}
          ]
        }
      }
    ),
    'blocked_empty': ((st) => BlockedUsersPage(st), null, 600, const {}),
    'support_error': (
      (st) => SupportChatPage(st),
      null,
      700,
      {
        '/api/support/ticket': {'_status': 500, 'error': 'تعذر التحميل'}
      }
    ),
    'ticket_follow': ((st) => GuestSupportPage(st), (t) => tapText(t, 'متابعة تذكرة'), 700, const {}),
    'profile_menu': (
      (st) => ProfilePage(st),
      (t) => t.tap(find.byIcon(Icons.more_vert_rounded)),
      900,
      const {}
    ),
    'phone_visibility': ((st) => opener((c) => choosePhoneVisibility(c, st)), (t) => tapText(t, 'فتح'), 700, const {}),
    'popup_dialog': ((st) => nav((_) => pop(st)), (t) => tapText(t, 'فتح'), 760, {'/api/popups': popup('dialog', 2)}),
    'popup_long': ((st) => nav((_) => pop(st)), (t) => tapText(t, 'فتح'), 760, {'/api/popups': popup('dialog', 3, 14)}),
    'popup_banner': ((st) => nav((_) => pop(st)), (t) => tapText(t, 'فتح'), 760, {'/api/popups': popup('toast', 1)}),
    'permissions': (
      (st) => nav((c) => PermissionsFlow.run(c, st..appPermissionsCfg = permissions, fallback: () {})),
      (t) => tapText(t, 'فتح'),
      760,
      const {}
    ),
    'permission_denied': (
      (st) => nav((c) => PermissionsFlow.run(c, st..appPermissionsCfg = permissions, fallback: () {})),
      (t) async {
        await tapText(t, 'فتح');
        await settle(t);
        await t.ensureVisible(find.text('متابعة'));
        await tapText(t, 'متابعة');
        await settle(t);
        await tapText(t, 'السماح');
      },
      760,
      const {}
    ),
  };

  final only = Platform.environment['UI_ONLY'] ?? '';
  for (final s in screens.entries) {
    if (only.isNotEmpty && !only.split(',').contains(s.key)) continue;
    testWidgets('لا تداخل ولا قص: ${s.key}', (tester) async {
      final issues = <String>[];
      final (page, act, height, extra) = s.value;
      for (final c in [...uiCases, const UiCase(360, 1, 'Tajawal', dark: true)]) {
        FakeServer.routes = {...routes(), ...extra};
        SharedPreferences.setMockInitialValues({});
        PopupCenter.instance.reset();
        final st = state();
        issues.addAll(await checkScreen(tester, st, c, s.key, () => page(st), act: act == null
                ? null
                : (t) async {
                    await act(t);
                    await settle(t);
                    expect(find.text('فتح').hitTestable(), findsNothing, reason: 'لم تُفتح النافذة $c');
                  },
            height: height));
        st.dispose();
      }
      expect(issues, isEmpty, reason: issues.toSet().join('\n'));
    });
  }
  if (only.isNotEmpty) return;

  Future<void> show(WidgetTester t, Widget page) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(400, 2600);
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: state().buildTheme(ThemePreset.emerald, Brightness.light),
      home: Directionality(textDirection: TextDirection.rtl, child: page),
    ));
    await settle(t);
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  }

  testWidgets('البلاغ: لا نجاح قبل رد الخادم، والخطأ يظهر داخل النافذة ثم تنجح إعادة المحاولة', (t) async {
    FakeServer.routes['POST /api/reports'] = {'_status': 500, 'error': 'الخادم مشغول الآن'};
    final st = state();
    await show(t, opener((c) => showReportSheet(c, st, type: 'listing', id: 'l2')));
    await tapText(t, 'فتح');
    await settle(t);
    await tapText(t, 'إرسال البلاغ');
    await settle(t);
    expect(FakeServer.calls, isNot(contains('POST /api/reports')), reason: 'لا إرسال قبل اختيار السبب');
    await tapText(t, 'احتيال أو نصب');
    await t.pump();
    await tapText(t, 'إرسال البلاغ');
    await settle(t);
    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    expect(find.text('إرسال البلاغ'), findsOneWidget, reason: 'تبقى النافذة مفتوحة');
    FakeServer.routes['POST /api/reports'] = {'ok': true};
    await tapText(t, 'إرسال البلاغ');
    await settle(t);
    expect(find.text('إرسال البلاغ'), findsNothing);
    expect(FakeServer.calls.where((c) => c == 'POST /api/reports').length, 2);
    await close(t);
  });

  testWidgets('حسابي: كل وجهة لها زر واحد', (t) async {
    await show(t, ProfilePage(state()));
    expect(find.byTooltip('تعديل الاسم والنبذة'), findsNothing);
    expect(find.textContaining('سيري الذاتية'), findsOneWidget);
    await t.tap(find.byIcon(Icons.more_vert_rounded));
    await settle(t);
    expect(find.textContaining('سيري الذاتية'), findsOneWidget, reason: 'لا تتكرر في قائمة النقاط الثلاث');
    await close(t);
  });

  testWidgets('حسابي: يعود زر التعديل للترويسة إن أخفته الإدارة من القائمة', (t) async {
    final st = state();
    RemoteControl.current = RemoteControl.fromJson({
      'layouts': {
        'profile.menu': [
          {'id': 'info', 'visible': false}
        ]
      }
    });
    st.control = RemoteControl.current;
    await show(t, ProfilePage(st));
    expect(find.byTooltip('تعديل الاسم والنبذة'), findsOneWidget);
    await close(t);
  });

  testWidgets('الدعم: التذاكر في زر واحد يفتح البلاغ والمتابعة', (t) async {
    await show(t, SupportHubPage(state()));
    expect(find.byWidgetPredicate((w) => w is AppIcon && w.icon == Icons.confirmation_number_rounded), findsOneWidget);
    await tapText(t, 'تذاكر الدعم');
    await settle(t);
    expect(find.text('بلاغ جديد'), findsOneWidget);
    await tapText(t, 'متابعة تذكرة');
    await settle(t);
    expect(find.text('بحث عن التذكرة'), findsOneWidget);
    await close(t);
  });
}
