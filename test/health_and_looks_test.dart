// صحة التطبيق المرسلة للمراقبة، وقياسات الشاشات الجديدة، والإجراءات التي توقفها الإدارة.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/fine_look.dart';
import 'package:haraj_saudi_app/core/health_log.dart';
import 'package:haraj_saudi_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RemoteControl.current = const RemoteControl();
    FineLook.current = const {};
    HealthLog.reset();
  });
  tearDown(() => FineLook.current = const {});

  test('الأخطاء البرمجية فقط، بلا تكرار، وتُرسل مرة واحدة', () {
    expect(HealthLog.take(), isNull);
    HealthLog.error(const SocketException('offline'), null);
    HealthLog.error(const ApiException('رسالة'), null);
    expect(HealthLog.take(), isNull);
    HealthLog.opened();
    for (final ms in [900, 100, 300]) {
      HealthLog.apiTook(Duration(milliseconds: ms));
    }
    final stack = StackTrace.fromString('#0 main (package:haraj_saudi_app/main.dart:42:7)');
    HealthLog.error(StateError('bad'), stack);
    HealthLog.error(StateError('bad'), stack);
    // النص الذي كتبه المستخدم داخل FormatException لا يخرج من الجوال.
    HealthLog.error(const FormatException('Invalid number', 'نص خاص'), stack);
    final sent = HealthLog.take()!;
    expect(sent['apiMs'], 300);
    final errors = sent['errors'] as List;
    expect(errors.length, 2);
    expect(errors.first, {'message': 'Bad state: bad', 'where': 'haraj_saudi_app/main.dart:42'});
    expect('$errors', isNot(contains('نص خاص')));
    expect(HealthLog.take(), isNull);
  });

  testWidgets('استدارة وارتفاع كل شاشة وحدها، دون ضياع ما كُتب', (t) async {
    Widget page() => MaterialApp(
          theme: ThemeData(
            cardTheme: CardThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(64, 50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)))),
          ),
          home: PageLook(id: 'track', child: Scaffold(body: Column(children: [const TextField(), FilledButton(onPressed: () {}, child: const Text('زر'))]))),
        );
    await t.pumpWidget(page());
    await t.enterText(find.byType(TextField), 'مسودة');
    expect(t.getSize(find.byType(FilledButton)).height, 50);
    FineLook.current = const {'pg_track_button': 1.4, 'pg_track_radius': 2.0, 'pg_jobs_button': 0.7};
    await t.pumpWidget(page());
    await t.pumpAndSettle();
    expect(t.getSize(find.byType(FilledButton)).height, closeTo(70, 0.01));
    final theme = Theme.of(t.element(find.byType(FilledButton)));
    expect((theme.cardTheme.shape! as RoundedRectangleBorder).borderRadius, BorderRadius.circular(20));
    expect(find.text('مسودة'), findsOneWidget);
  });

  testWidgets('خط الشاشة ولون كتابتها والمسافة حول بطاقاتها', (t) async {
    FineLook.current = const {'pg_track_font': 'Amiri', 'pg_track_ink': Color(0xFFC2410C), 'pg_track_gap': 2.0, 'pg_track_photo': 1.5};
    await t.pumpWidget(MaterialApp(
      theme: ThemeData(cardTheme: const CardThemeData(margin: EdgeInsets.all(4))),
      home: const PageLook(id: 'track', child: Scaffold(body: Text('نص'))),
    ));
    final c = t.element(find.text('نص'));
    expect(DefaultTextStyle.of(c).style.fontFamily, 'Amiri');
    expect(DefaultTextStyle.of(c).style.color, const Color(0xFFC2410C));
    expect(Theme.of(c).cardTheme.margin, const EdgeInsets.all(8));
    expect(PageLook.photoScale(c), 1.5);
  });

  test('لا حجم كتابة افتراضي يساوي صفراً: النص يختفي', () {
    // الصفر هنا يعني «حجم أزرار التطبيق»، ولا يُرسم به نص.
    const inherits = {'detBarText'};
    for (final x in fineItems) {
      if (x.type == 'n' && (x.key.endsWith('Text') || x.key.endsWith('Name')) && !inherits.contains(x.key)) {
        expect(x.def, greaterThan(0), reason: x.key);
        expect(x.min, greaterThan(0), reason: x.key);
      }
    }
  });

  test('نوع خط وسماكته لكل عنصر', () {
    const style = TextStyle(fontWeight: FontWeight.w700);
    expect(style.fineFont('main').fontWeight, FontWeight.w700);
    expect(style.fineFont('main').fontFamily, isNull);
    FineLook.current = const {'mainFont': 'Lalezar', 'mainWeight': 'w4'};
    expect(style.fineFont('main').fontFamily, 'Lalezar');
    expect(style.fineFont('main').fontWeight, FontWeight.w400);
    FineLook.current = const {};
  });

  test('الأقسام المخفية عن الدولة أو المستخدم تختفي من الخدمات والوظائف', () {
    final st = HarajState();
    final rides = st.rideServices.length;
    st.applyRemoteConfig({'appConfig': {'hiddenItems': ['s:flatbed', 'j:seeker']}});
    expect(st.rideServices, isNot(contains('flatbed')));
    expect(st.rideServices.length, rides - 1);
    expect(st.jobKinds, ['offer']);
    st.applyRemoteConfig({'appConfig': {'hiddenItems': <String>[]}});
    expect(st.jobKinds, ['offer', 'seeker']);
  });

  test('إيقاف تقييم المشوار ومراسلة الدعم وتثبيت التعليق يصل للتطبيق', () {
    final st = HarajState();
    expect([st.may('rateRide'), st.may('askSupport'), st.may('pinComment')], [true, true, true]);
    st.applyRemoteConfig({'control': {'rev': 1, 'values': {'act.rateRide': 'off', 'act.askSupport': 'off', 'act.pinComment': 'off'}}});
    expect([st.may('rateRide'), st.may('askSupport'), st.may('pinComment')], [false, false, false]);
  });
}
