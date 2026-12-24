// نافذة الدخول للزائر، وإخفاء الإجراءات التي توقفها الإدارة.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/features/promote.dart';
import 'package:haraj_saudi_app/features/requests_pages.dart';
import 'package:haraj_saudi_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'user_harness.dart';

Future<HarajState> _open(WidgetTester t, {bool guest = true, bool password = true, Future<void> Function(BuildContext, HarajState)? tap}) async {
  t.view.physicalSize = const Size(320, 640);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final st = HarajState()
    ..passwordLogin = password
    ..isLoggedIn = true
    ..isGuest = guest;
  await t.pumpWidget(MaterialApp(
    builder: (c, w) => MediaQuery(
      data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.3)),
      child: Directionality(textDirection: TextDirection.rtl, child: w!),
    ),
    home: Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => (tap ?? ensureSignedIn)(c, st), child: const Text('افتح')))),
  ));
  await t.tap(find.text('افتح'));
  await t.pumpAndSettle();
  return st;
}

void main() {
  setUpAll(loadUiFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RemoteControl.current = const RemoteControl();
  });

  testWidgets('الزائر تظهر له نافذة فيها الدخول والتسجيل، وكل زر يفتح ما يخصه', (t) async {
    var st = await _open(t);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    await t.tap(find.text('إنشاء حساب جديد'));
    await t.pumpAndSettle();
    expect([st.isLoggedIn, st.isGuest], [false, false]);
    expect([st.takeRegisterRequest(), st.takeRegisterRequest()], [true, false]);

    st = await _open(t);
    await t.tap(find.text('تسجيل الدخول'));
    await t.pumpAndSettle();
    expect([st.isLoggedIn, st.takeRegisterRequest()], [false, false]);

    st = await _open(t);
    await t.tap(find.text('لاحقاً'));
    await t.pumpAndSettle();
    expect([st.isLoggedIn, st.isGuest], [true, true]);
  });

  testWidgets('شحن العملات يطلب الدخول، وبلا كلمة مرور زر واحد، والمسجل لا تظهر له', (t) async {
    await _open(t, tap: openCoinStore, password: false);
    expect(find.text('الدخول أو إنشاء حساب'), findsOneWidget);
    expect(find.text('إنشاء حساب جديد'), findsNothing);
    await t.tap(find.text('لاحقاً'));
    await t.pumpAndSettle();
    await _open(t, guest: false);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('تبويب الإضافة والرسائل يفتح نافذة الدخول للزائر ويبقى في مكانه', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final st = HarajState()
      ..isLoggedIn = true
      ..isGuest = true;
    await t.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: MainShell(st))));
    await t.pump(const Duration(seconds: 1));
    for (final id in ['add', 'chats']) {
      st.openTab(id);
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('سجّل الدخول أولاً'), findsOneWidget, reason: id);
      expect(find.byType(AddListingPage), findsNothing);
      // قد تكون نافذة الأذونات مفتوحة تحتها.
      await t.tap(find.descendant(of: find.widgetWithText(AlertDialog, 'سجّل الدخول أولاً'), matching: find.text('لاحقاً')));
      await t.pump(const Duration(milliseconds: 600));
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });

  test('ما توقفه الإدارة يختفي، وشرط التوثيق يبقى ظاهراً', () {
    final st = HarajState();
    expect([st.may('publish'), st.screenOn('add'), st.screenOn('business')], [true, true, true]);
    RemoteControl.current = RemoteControl.fromJson(const {
      'values': {'act.publish': 'off', 'act.becomePartner': 'off', 'act.follow': 'verified'},
    });
    // زر الإضافة ينشر الوظائف أيضاً، فيبقى حتى تتوقف كلها.
    expect([st.may('publish'), st.screenOn('add'), st.screenOn('business'), st.may('follow')], [false, true, false, true]);
    RemoteControl.current = RemoteControl.fromJson(const {
      'values': {'act.publish': 'off', 'act.postJob': 'off', 'act.addCv': 'off'},
    });
    expect(st.screenOn('add'), isFalse);
  });
}
