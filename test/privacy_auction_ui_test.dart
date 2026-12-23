// الخصوصية، وحالة الرسائل، وصاحب أعلى مزايدة، ومطرقة المزاد، وأيام التمييز المكتوبة، وكرة التحديث.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/features/auction_live.dart';
import 'package:haraj_saudi_app/features/auctions_page.dart';
import 'package:haraj_saudi_app/features/chats_page.dart';
import 'package:haraj_saudi_app/features/feature_days.dart';
import 'package:haraj_saudi_app/features/privacy_page.dart';
import 'package:haraj_saudi_app/features/shared/app_refresh.dart';
import 'package:haraj_saudi_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'user_harness.dart';

ListingItem _auction({String id = 'u2', String name = 'عبدالرحمن بن عبدالعزيز الشمري'}) => ListingItem.fromJson({
      'id': 'a1', 'title': 'سيارة عائلية نظيفة جداً بحالة الوكالة وممشى قليل', 'description': 'وصف', 'category': 'cars', 'priceSar': 125000, 'gov': 'الرياض',
      'seller': 'سعد', 'sellerId': 'u9', 'images': ['https://server.test/a.jpg'], 'isAuction': true, 'featured': true, 'createdAt': '2026-12-01T10:00:00Z',
      'auction': {
        'startPrice': 1000, 'currentBid': 125000, 'bidCount': 3, 'minStep': 100, 'status': 'active',
        'endsAt': DateTime.now().add(const Duration(days: 2)).toUtc().toIso8601String(),
        'topBidder': {'userId': id, 'name': name, 'avatarUrl': ''}, //
      },
    })!;

Widget _host(Widget child, {bool still = false}) => MaterialApp(
      builder: (c, x) => MediaQuery(data: MediaQuery.of(c).copyWith(disableAnimations: still), child: x!),
      home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: child)),
    );

void _control(Map<String, Object> values) => RemoteControl.current = RemoteControl.fromJson({'v': 1, 'rev': 1, 'values': values});

void main() {
  setUpAll(loadUiFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RemoteControl.current = const RemoteControl();
  });
  tearDown(() => RemoteControl.current = const RemoteControl());

  testWidgets('الشاشات بلا تداخل', (t) async {
    mockPlugins();
    _control({'feature.freeDays': true, 'feature.dayCostCoins': 12, 'auction.bidderNames': 'seller'});
    final st = HarajState();
    final pages = <String, Widget Function()>{
      'auction': () => AuctionDetailPage(st, _auction()),
      'card': () => Scaffold(body: Center(child: SizedBox(width: 150, child: Align(alignment: AlignmentDirectional.centerStart, child: TopBidderChip(st: st, item: _auction()))))),
      'days': () => Scaffold(body: FeatureDaysSheet(st: st, title: 'تمييز الإعلان', benefit: 'يظهر إعلانك أولاً', initial: 7, cost: (d) => d * 12)),
    };
    final issues = <String>[];
    for (final p in pages.entries) {
      for (final c in uiCases) {
        issues.addAll(await checkScreen(t, st, c, 'pa_${p.key}', p.value));
      }
    }
    expect(issues, isEmpty, reason: issues.take(12).join('\n'));
  });

  testWidgets('المزايد الظاهر يفتح ملفه، والمخفي يفتح سجل المزايدات', (t) async {
    final st = HarajState();
    await t.pumpWidget(_host(TopBidderChip(st: st, item: _auction(id: '', name: 'مزايد 1'))));
    expect(find.text('مزايد 1'), findsOneWidget);
    await t.tap(find.byType(TopBidderChip));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(AuctionDetailPage), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('المطرقة تتحرك مع مزاد يعمل فقط، وتحترم الإيقاف وتقليل الحركة', (t) async {
    double angle() => t.widget<Transform>(find.descendant(of: find.byType(HammerSwing), matching: find.byType(Transform)).first).transform.storage[1].abs();
    Future<double> peak(Widget w) async {
      await t.pumpWidget(w);
      var top = 0.0;
      for (var i = 0; i < 14; i++) {
        await t.pump(const Duration(milliseconds: 100));
        if (angle() > top) top = angle();
      }
      await t.pumpWidget(const SizedBox());
      return top;
    }

    const on = HammerSwing(active: true, child: SizedBox(width: 20, height: 20));
    expect(await peak(_host(on)), greaterThan(0.2));
    expect(await peak(_host(const HammerSwing(active: false, child: SizedBox(width: 20, height: 20)))), 0);
    expect(await peak(_host(on, still: true)), 0);
    _control({'auction.hammer': false});
    expect(await peak(_host(on)), 0);
  });

  testWidgets('أيام التمييز: السعر يتبع المكتوب، وما خارج الحدود لا يُرسل', (t) async {
    _control({'feature.freeDays': true, 'feature.dayCostCoins': 0, 'feature.minDays': 2, 'feature.maxDays': 30});
    expect(featureCost(10, base: 50, span: 7), 72, reason: 'التقريب للأعلى كما في الخادم');
    expect(featureDaysError(1), isNotNull);
    expect(featureDaysError(31), isNotNull);
    expect(featureBody(10, 72), {'featuredDays': 10, 'maxCost': 72});
    int? picked;
    await t.pumpWidget(_host(Builder(
      builder: (c) => TextButton(
        onPressed: () async => picked = await showModalBottomSheet<int>(context: c, isScrollControlled: true, builder: (_) => FeatureDaysSheet(st: HarajState(), title: 'تمييز', benefit: '', initial: 7, cost: (d) => d)),
        child: const Text('افتح'),
      ),
    )));
    await t.tap(find.text('افتح'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.enterText(find.byType(TextField), '99');
    await t.pump();
    await t.tap(find.text('ميّز الإعلان'), warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(FeatureDaysSheet), findsOneWidget);
    await t.enterText(find.byType(TextField), '٢١');
    await t.pump();
    await t.tap(find.text('ميّز الإعلان'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(picked, 21);
  });

  testWidgets('علامات الرسالة: منتظرة وفاشلة ومرسلة ومقروءة', (t) async {
    Future<IconData?> icon(SendState s, {bool read = false}) async {
      await t.pumpWidget(_host(MessageTick(s, read: read, color: Colors.grey)));
      return (t.widget(find.byWidgetPredicate((w) => w is Icon).first) as Icon).icon;
    }

    expect(await icon(SendState.sending), Icons.schedule_rounded);
    expect(await icon(SendState.failed), Icons.error_rounded);
    expect(await icon(SendState.sent), Icons.done_rounded);
    expect(await icon(SendState.sent, read: true), Icons.done_all_rounded);
    _control({'chat.readReceipts': false});
    expect(await icon(SendState.sent, read: true), Icons.done_rounded);
  });

  testWidgets('السحب للتحديث يعرض الكرة الأرضية أثناء التحميل ثم يخفيها', (t) async {
    var done = false;
    await t.pumpWidget(_host(AppRefresh(
      onRefresh: () async {
        await Future<void>.delayed(const Duration(milliseconds: 900));
        done = true;
      },
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: const [SizedBox(height: 200, child: Text('محتوى'))]),
    )));
    double shown() => t.widget<AnimatedOpacity>(find.descendant(of: find.byType(AppRefresh), matching: find.byType(AnimatedOpacity)).first).opacity;
    final globe = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is GlobePainter);
    await t.fling(find.text('محتوى'), const Offset(0, 320), 1000);
    await t.pump(const Duration(milliseconds: 300));
    await t.pump(const Duration(milliseconds: 300));
    expect(globe, findsOneWidget);
    expect(shown(), 1);
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(done, isTrue);
    expect(shown(), 0);
  });

  testWidgets('الخصوصية: القيم من الخادم، والاختيار يُرسل إليه، بلا تداخل', (t) async {
    final old = HttpOverrides.current;
    HttpOverrides.global = FakeServer();
    addTearDown(() => HttpOverrides.global = old);
    mockPlugins();
    Map<String, Object> profile(String follow) => {
          'profile': {
            'id': 'u1', 'name': 'سعد', 'can': {'message': false}, 'privacyLocked': false, //
            'privacy': {'follow': follow, 'friend': 'everyone', 'message': 'followers', 'poke': 'nobody', 'details': 'friends', 'followers': 'everyone', 'following': 'nobody', 'stats': 'everyone', 'readReceipts': true},
          },
        };
    FakeServer.routes['/api/users/u1'] = profile('everyone');
    FakeServer.routes['PATCH /api/me/profile'] = profile('nobody');
    final issues = <String>[];
    for (final c in uiCases) {
      final st = HarajState()
        ..paypalBackendUrl = 'https://server.test'
        ..isLoggedIn = true
        ..phoneVerified = true
        ..verifiedUserId = 'u1'
        ..sessionToken = 'test-session';
      FakeServer.calls.clear();
      issues.addAll(await checkScreen(t, st, c, 'privacy', () => PrivacyPage(st), height: 1300, act: (t) async {
        expect(find.text('مفتوح للجميع'), findsNWidgets(2));
        await t.tap(find.text('متابعتي'));
        await settle(t);
        await t.tap(find.text('مغلق').last);
        await settle(t);
        expect(FakeServer.calls, contains('PATCH /api/me/profile'));
        expect(find.text('مغلق'), findsOneWidget);
      }));
      st.dispose();
    }
    expect(issues, isEmpty, reason: issues.take(12).join('\n'));
  });

  test('ملف من خادم أقدم لا يخفي الأزرار', () {
    final p = PublicProfile.fromJson({'id': 'u1', 'name': 'سعد', 'can': {'message': false}});
    expect(p?.allows('message'), isFalse);
    expect(p?.allows('poke'), isTrue);
  });
}
