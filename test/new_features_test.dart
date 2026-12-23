// الأذونات الإجبارية، ومعرض الإعلان بالفيديو، وبطاقة الإعلان في المحادثة، والإشعارات الغنية، والدول، والتحديث، والمشاركة.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/app_sounds.dart';
import 'package:haraj_saudi_app/core/custom_content.dart';
import 'package:haraj_saudi_app/core/market_countries.dart';
import 'package:haraj_saudi_app/core/push.dart';
import 'package:haraj_saudi_app/features/chats_page.dart';
import 'package:haraj_saudi_app/features/experience/experience.dart';
import 'package:haraj_saudi_app/features/listing_gallery.dart';
import 'package:haraj_saudi_app/features/notice_view.dart';
import 'package:haraj_saudi_app/features/share_qr.dart';
import 'package:haraj_saudi_app/features/update_prompt.dart';
import 'package:haraj_saudi_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'user_harness.dart';

const _long = 'سيارة عائلية نظيفة جداً بحالة الوكالة وممشى قليل للبيع لأعلى سعر';

ListingItem _item({String video = 'https://server.test/v.mp4'}) => ListingItem.fromJson({
      'id': 'l1', 'title': _long, 'description': 'وصف', 'category': 'cars', 'priceSar': 125000, 'gov': 'الرياض', 'district': 'حي الملقا',
      'seller': 'عبدالرحمن بن عبدالعزيز الشمري', 'sellerId': 'u9', 'images': ['https://server.test/a.jpg', 'https://server.test/b.jpg'], 'videoUrl': video,
      'location': {'lat': 24.7, 'lng': 46.6, 'city': 'الرياض', 'district': 'حي الملقا'}, 'createdAt': '2026-09-01T10:00:00Z',
    })!;

Map<String, dynamic> _perms({String mode = 'system', bool required = true}) => {
      'enabled': true, 'mode': mode, 'timing': 'first-launch', 'revision': 1, 'repeatDays': 0,
      'block': {'title': 'الأذونات مطلوبة', 'message': 'فعّل الأذونات التالية', 'buttonText': 'منح الأذونات', 'exitText': 'خروج'},
      'style': {'layout': 'fullscreen'}, 'intro': {},
      'items': [
        {'id': 'location', 'enabled': true, 'when': 'launch', 'required': required, 'title': 'موقعك', 'message': 'لعرض القريب منك', 'order': 0},
        {'id': 'camera', 'enabled': true, 'when': 'before', 'required': true, 'title': 'الكاميرا', 'message': 'للتصوير', 'order': 1},
      ],
    };

Widget _host(Widget child) => MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: child)));

void main() {
  setUpAll(() async {
    await loadUiFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RemoteControl.current = const RemoteControl();
  });
  tearDown(() {
    PermissionsFlow.probe = null;
    PermissionsFlow.asker = null;
    AppSounds.probe = null;
    RemoteControl.current = const RemoteControl();
  });

  testWidgets('الشاشات الجديدة بلا تداخل', (t) async {
    mockPlugins();
    final st = HarajState();
    final n = AppNotification.fromJson({
      'id': 'n1', 'title': 'خصم اليوم الوطني على كل باقات التمييز', 'body': 'العرض ينتهي الليلة، فلا تفوّت الفرصة على إعلاناتك.', 'kind': 'admin', 'createdAt': '2026-09-01T10:00:00Z',
      'layout': 'ad', 'color': '#1A73E8', 'imageUrl': 'https://server.test/a.jpg',
      'buttons': [{'text': 'شحن العملات', 'action': 'screen', 'value': 'coins'}, {'text': 'الموقع', 'action': 'url', 'value': 'https://example.com'}],
    })!;
    const card = ChatListing(id: 'l1', title: _long, price: 125000, place: 'الرياض، حي الملقا');
    final pages = <String, Widget Function()>{
      'gallery': () => Scaffold(body: ListView(children: [
            ListingGallery(item: _item(), showVideo: true, badges: const SizedBox()),
            ListingSummaryCard(st: st, item: _item(), location: true, seller: true),
          ])),
      'block': () => PermissionBlockPage(cfg: _perms(), items: (_perms()['items'] as List).cast(), onRecheck: () async {}),
      'notice_ad': () => Scaffold(body: ListView(children: [NoticeAdCard(st: st, n: n, onTap: () {})])),
      'notice': () => Scaffold(body: NoticeBody(st: st, n: n)),
      'chat_card': () => const Scaffold(body: ChatListingCard(card, lead: 'بخصوص هذا الإعلان')),
      'update': () => Scaffold(body: UpdateBody(st: st)),
    };
    final issues = <String>[];
    for (final p in pages.entries) {
      for (final c in uiCases) {
        issues.addAll(await checkScreen(t, st, c, 'new_${p.key}', p.value));
      }
    }
    expect(issues, isEmpty, reason: issues.take(12).join('\n'));
  });

  testWidgets('الفيديو شريحة ضمن الصور، وشارته تنقل إليه، ويختفي بإخفائه من الإدارة', (t) async {
    await t.pumpWidget(_host(ListingGallery(item: _item(), showVideo: true, badges: const SizedBox())));
    expect(find.text('1 / 3'), findsOneWidget);
    await t.tap(find.text('يوجد فيديو'));
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('شاهد فيديو الإعلان'), findsOneWidget);
    expect(find.text('يوجد فيديو'), findsNothing);
    await t.pumpWidget(_host(ListingGallery(key: UniqueKey(), item: _item(), showVideo: false, badges: const SizedBox())));
    expect(find.text('يوجد فيديو'), findsNothing);
    expect(find.text('1 / 2'), findsOneWidget);
    await t.pumpWidget(_host(ListingGallery(key: UniqueKey(), item: _item(video: ''), showVideo: true, badges: const SizedBox())));
    expect(find.text('يوجد فيديو'), findsNothing);
  });

  testWidgets('إذن إجباري مرفوض يوقف التطبيق، والاختياري لا', (t) async {
    final st = HarajState()..appPermissionsCfg = _perms();
    var ok = false;
    PermissionsFlow.probe = (_) async => ok;
    expect([for (final x in await PermissionsFlow.blocking(st)) x['id']], ['location'], reason: 'ما يُطلب قبل الميزة لا يوقف التطبيق');
    ok = true;
    expect(await PermissionsFlow.blocking(st), isEmpty);
    ok = false;
    st.appPermissionsCfg = _perms(required: false);
    expect(await PermissionsFlow.blocking(st), isEmpty);
    st.appPermissionsCfg = {..._perms(), 'enabled': false};
    expect(await PermissionsFlow.blocking(st), isEmpty);
  });

  testWidgets('شاشة التوقف: لا رجوع، والمنح يعيد الفحص', (t) async {
    final asked = <String>[];
    var checks = 0;
    PermissionsFlow.probe = (_) async => true;
    PermissionsFlow.asker = (id) async => asked.add(id);
    await t.pumpWidget(_host(PermissionBlockPage(cfg: _perms(), items: [(_perms()['items'] as List).first as Map<String, dynamic>], onRecheck: () async => checks++)));
    expect(t.widget<PopScope>(find.byWidgetPredicate((w) => w is PopScope)).canPop, isFalse);
    await t.tap(find.text('منح الأذونات'));
    await t.pump();
    await t.pump();
    expect(asked, ['location']);
    expect(checks, 1);
  });

  testWidgets('الطلب المباشر لا يعرض رسالة من التطبيق، والميزة لا تُفتح دون إذنها الإجباري', (t) async {
    final st = HarajState()..appPermissionsCfg = _perms();
    final asked = <String>[];
    var ok = false;
    PermissionsFlow.probe = (_) async => ok;
    PermissionsFlow.asker = (id) async => asked.add(id);
    late BuildContext ctx;
    await t.pumpWidget(_host(Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    })));
    expect(await PermissionsFlow.rationale(ctx, st, 'camera'), isFalse);
    await t.pump();
    expect(asked, ['camera']);
    expect(find.text('للتصوير'), findsNothing);
    ok = true;
    expect(await PermissionsFlow.rationale(ctx, st, 'camera'), isTrue);
    await t.pump(const Duration(seconds: 6));
  });

  test('الدول: المضافة أولاً بأسمائها، والموقوفة تختفي، والقصر عليها وحدها', () {
    expect(MarketCountries.all.length, Countries.all.length);
    RemoteControl.current = RemoteControl.fromJson({'v': 1, 'rev': 1, 'values': {}, 'countries': [
      {'id': 'TD', 'label': 'تشاد الجديدة', 'imageUrl': '', 'active': true},
      {'id': 'SA', 'label': 'المملكة', 'imageUrl': '', 'active': true},
      {'id': 'EG', 'label': 'مصر', 'imageUrl': '', 'active': false},
      {'id': 'ZZ', 'label': 'مجهولة'},
    ]});
    expect([for (final c in MarketCountries.first) c.iso], ['TD', 'SA']);
    expect(MarketCountries.name(Countries.byIso('SA')), 'المملكة');
    expect(MarketCountries.matches(Countries.byIso('TD'), 'الجديدة'), isTrue);
    expect(MarketCountries.all.any((c) => c.iso == 'EG'), isFalse);
    RemoteControl.current = RemoteControl.fromJson({'v': 1, 'rev': 2, 'values': {'countries.onlyListed': true}, 'countries': [{'id': 'SA', 'label': 'المملكة', 'active': true}]});
    expect([for (final c in MarketCountries.all) c.iso], ['SA']);
    expect(CountryInfo.listFrom('x'), isEmpty);
  });

  test('إشعار الإدارة: الأزرار والتفاصيل، والقديم بلا إضافات يبقى سليماً', () {
    final old = AppNotification.fromJson({'id': 'a', 'title': 'ت', 'kind': 'admin', 'createdAt': '2026-09-01T10:00:00Z'})!;
    expect(old.isAd, isFalse);
    expect(old.buttons, isEmpty);
    final n = AppNotification.fromJson({'id': 'b', 'title': 'ت', 'kind': 'admin', 'scope': 'bell', 'createdAt': '2026-09-01T10:00:00Z', 'buttons': [{'text': 'افتح', 'action': 'url', 'value': 'https://a.b'}, {'text': ''}, 5]})!;
    expect(n.scope, 'bell');
    expect(n.buttons.single.value, 'https://a.b');
  });

  test('الأصوات: المختار من الإدارة فقط يُعزف، ونغمة غير مدمجة تعود لنغمة حراج', () {
    final played = <String>[];
    AppSounds.probe = played.add;
    AppSounds.configure({'events': [{'id': 'chatOut', 'tone': 'missing', 'volume': 1}, {'id': 'bell', 'tone': 'none', 'volume': 1}]});
    AppSounds.play('chatOut');
    AppSounds.play('bell');
    AppSounds.play('unknown');
    expect(played, ['chatOut']);
    expect(PushCategory.playable('c12345678'), 'haraj');
    expect(PushCategory.playable('none'), 'none');
    expect(PushCategory.playable('chime'), 'chime');
  });

  test('قالب المشاركة: يملأ الكلمات ويحذف السطر الناقص ويضيف الرابط دائماً', () {
    final text = fillShareTemplate('{العنوان}\nالسعر: {السعر}\n{الرابط}', {'العنوان': 'سيارة', 'السعر': ''}, 'https://x.test/l/1');
    expect(text, contains('سيارة'));
    expect(text, isNot(contains('السعر')));
    expect(text, contains('https://x.test/l/1'));
    expect(fillShareTemplate('تعال', const {}, 'https://x.test/l/1'), contains('https://x.test/l/1'));
  });

  test('إيقاف القسم يخفي روابطه وقسمه', () {
    final st = HarajState()
      ..enableAuctions = false
      ..enableRentals = false;
    expect(st.linkOn('screen', 'auctions'), isFalse);
    expect(st.linkOn('category', 'rentals'), isFalse);
    expect(st.linkOn('url', 'https://a.b'), isTrue);
    expect(st.shownCategories.any((c) => c.id == 'auctions' || c.id == 'rentals'), isFalse);
  });
}
