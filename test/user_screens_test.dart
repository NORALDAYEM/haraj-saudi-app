import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/features/chats_page.dart';
import 'package:haraj_saudi_app/features/guest_support_page.dart';
import 'package:haraj_saudi_app/features/kyc_page.dart';
import 'package:haraj_saudi_app/features/moderation/moderation_pages.dart';
import 'package:haraj_saudi_app/features/notifications_page.dart';
import 'package:haraj_saudi_app/features/profile_page.dart';
import 'package:haraj_saudi_app/features/report_sheet.dart';
import 'package:haraj_saudi_app/features/support_hub_page.dart';
import 'package:haraj_saudi_app/features/support_page.dart';
import 'package:haraj_saudi_app/core/fine_look.dart';
import 'package:haraj_saudi_app/features/nav_bar.dart';
import 'package:haraj_saudi_app/features/main_sections.dart';
import 'package:haraj_saudi_app/features/home_layout.dart';
import 'package:haraj_saudi_app/features/rides/uber_ride_page.dart';
import 'package:haraj_saudi_app/features/track_page.dart';
import 'package:haraj_saudi_app/features/product_grid.dart';
import 'package:haraj_saudi_app/main.dart';
import 'package:haraj_saudi_app/theme/theme_settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'user_harness.dart';

const longName = 'عبدالرحمن بن عبدالعزيز الشمري القحطاني';
const longTitle = 'تويوتا لاندكروزر 2023 فل كامل نظيفة جداً بحالة الوكالة مع ضمان';
String ago(int min) => DateTime.now().subtract(Duration(minutes: min)).toUtc().toIso8601String();

Map<String, Object?> listing(String id, {bool mine = false, bool rental = false}) => {
      'id': id,
      'title': longTitle,
      'categoryId': rental ? 'rentals' : 'cars',
      'priceSar': 1285000,
      'condition': 'مستعمل نظيف',
      'region': 'المنطقة الشرقية',
      'gov': 'حفر الباطن',
      'district': 'حي المصيف الشمالي',
      'seller': mine ? longName : 'معرض الشمال الدولي للسيارات والمعدات',
      'sellerId': mine ? 'u1' : 'u2',
      'mine': mine,
      'sellerVerified': true,
      'isFeatured': true,
      'isRental': rental,
      if (rental) 'rentalPeriod': 'شهري',
      'imageUrl': 'https://img.test/1.jpg',
      'gallery': ['https://img.test/1.jpg', 'https://img.test/2.jpg'],
      'description': 'سيارة نظيفة جداً ومصانة لدى الوكالة، والفحص متاح في أي وقت. ' * 3,
      'views': 12850,
      'commentsCount': 12,
      'reactions': {
        'counts': {'like': 12, 'love': 4}
      },
    };

Map<String, Object> ticket() => {
      'id': 't1',
      'number': 'T-100245',
      'status': 'waiting',
      'name': longName,
      'userName': longName,
      'subject': 'مشكلة في الدفع أو شحن العملات',
      'phone': '+966500000000',
      'createdAt': ago(90),
      'lastMessage': 'لم تصل العملات بعد الدفع رغم خصم المبلغ من حسابي',
      'unread': 3,
      'agentName': longName,
      'messages': [
        for (var i = 0; i < 4; i++)
          {
            'id': 'm$i',
            'from': i.isEven ? 'user' : 'agent',
            'sender': i.isEven ? 'user' : 'agent',
            'text': 'لم تصل العملات بعد الدفع رغم خصم المبلغ من حسابي، أرجو المساعدة في أقرب وقت ممكن.',
            'at': ago(60 - i * 9),
            'agentName': longName,
          }
      ],
    };

const perms = [
  'support.chat', 'users.view', 'users.ban', 'comments.moderate', 'users.names', 'reports.manage', 'listings.manage', //
  'kyc.review', 'partners.manage', 'chats.monitor', 'notifications.send', 'stats.view', 'settings.edit', 'texts.edit',
];

Map<String, Object> routes() => {
      '/api/rides/quotes': {
        'quotes': [
          for (final (v, label, price) in const [('sedan', 'سيدان', 28), ('comfort', 'مريح', 39), ('family', 'عائلي', 52), ('pickup', 'ونيت', 85), ('carCarrier', 'سطحة', 240)])
            {'vehicle': v, 'label': label, 'hint': 'سيارة حديثة ومكيفة', 'price': price, 'minPrice': price * 0.8, 'maxPrice': price * 1.2, 'distanceKm': 12.4, 'measured': true, 'breakdown': {'perKm': 2, 'helperFee': 100}}
        ]
      },
      '/api/support/ticket': {'ticket': ticket()},
      'POST /api/requests/cart/quote': {'courier': {'fee': 14, 'km': 5.2, 'vehicle': 'motorcycle', 'vehicleLabel': 'دباب'}},
      '/api/support': {'ticket': ticket()},
      '/api/support/guest/t1': {'ticket': ticket()},
      '/api/admin/me': {
        'admin': {'name': longName, 'roleLabel': 'مشرف عام على المنطقة الشرقية', 'permissions': perms},
        'permissions': perms,
        'permissionCatalog': {for (final p in perms) p: 'صلاحية $p'},
        'permissionGroups': {'المستخدمون والحسابات والتوثيق': perms},
      },
      '/api/admin/support': {'tickets': [ticket(), ticket()]},
      '/api/admin/users': {
        'users': [
          for (var i = 0; i < 3; i++)
            {
              'userId': 'u$i', 'name': longName, 'phone': '+966500000000', 'maskedPhone': '+9665••••000', //
              'goldCoins': 1284500, 'coins': 1284500, 'banned': i == 1, 'kycStatus': 'verified', 'createdAt': ago(9000),
              'banReason': 'إعلانات مخالفة ومكررة', 'lastSeenAt': ago(3),
            }
        ]
      },
      '/api/admin/reports': {
        'reports': [
          for (var i = 0; i < 3; i++)
            {
              'id': 'r$i', 'type': i == 0 ? 'user' : 'listing', 'targetId': 'l1', 'reason': 'scam', //
              'reasonLabel': 'احتيال أو نصب', 'details': 'يطلب تحويل المبلغ قبل المعاينة ويرفض اللقاء', 'status': 'open',
              'targetTitle': longTitle, 'targetName': longTitle, 'reporterName': longName, 'reporter': longName, 'at': ago(50), 'createdAt': ago(50),
            }
        ]
      },
      '/api/admin/listings': {
        'listings': [for (var i = 0; i < 3; i++) listing('l$i')]
      },
      '/api/admin/name-requests': {
        'requests': [
          {'userId': 'u2', 'name': longName, 'from': longName, 'to': longName, 'oldName': longName, 'newName': longName, 'at': ago(20), 'createdAt': ago(20)}
        ]
      },
      '/api/admin/comments': {
        'comments': [
          for (var i = 0; i < 3; i++)
            {
              'id': 'c$i', 'text': 'هل السعر قابل للتفاوض؟ وأين موقع المعاينة بالضبط؟', 'authorName': longName, //
              'author': {'name': longName}, 'listingTitle': longTitle, 'hidden': i == 1, 'reports': 2, 'at': ago(20), 'createdAt': ago(20),
            }
        ]
      },
    };

HarajState state({bool guest = false}) {
  final st = HarajState()..setPaypalBackendUrl('https://server.test');
  st
    ..supportPhone = '+966 50 000 0000'
    ..supportWhatsapp = '+966 50 000 0000'
    ..announcement = 'عرض خاص: تمييز إعلانين بسعر إعلان واحد حتى نهاية الأسبوع'
    ..bumpCostCoins = 1500
    ..featuredAdCostCoins = 2500;
  if (!guest) {
    st
      ..phoneVerified = true
      ..isLoggedIn = true
      ..sessionToken = 'test-session'
      ..userName = longName
      ..userPhone = '+966500000000'
      ..goldCoins = 1284500
      ..verifiedUserId = 'u1'
      ..modPermissions = perms.toSet()
      ..moderator = {'active': true, 'roleLabel': 'مشرف عام'}
      ..myPid = const PublicIdInfo(id: '1234567', premium: true, tier: 'legend', base: '9876543');
  }
  st.listings
    ..clear()
    ..addAll([for (var i = 0; i < 5; i++) ListingItem.fromJson(listing('l$i', mine: i == 1, rental: i == 2))!]);
  RemoteControl.current = RemoteControl.fromJson({
    'layouts': {
      'home.sections': [
        for (final id in ['categories', 'search', 'announcement', 'banner', 'partners']) {'id': id, 'visible': true}
      ]
    }
  });
  st.control = RemoteControl.current;
  return st;
}


typedef Screen = (Widget Function(HarajState st), Future<void> Function(WidgetTester t)?, double height);

Widget opener(void Function(BuildContext c) open) => Scaffold(
      body: Center(child: Builder(builder: (c) => TextButton(onPressed: () => open(c), child: const Text('فتح')))),
    );

Future<void> tapText(WidgetTester t, String s) => t.tap(find.text(s).hitTestable().first);

/// خانات ومربعات كما تنشئها الإدارة، بأطول أسماء مسموحة.
/// ترتيب وشكل من الإدارة: خانات وأقسام بمواضع أخرى ونص ملوّن.
final arranged = RemoteControl.fromJson({
  'styles': {'وصف الإعلان': {'color': '#D93025', 'scale': 1.3}},
  'layouts': {
    'add.fields': [
      for (final id in ['media', 'title', 'price', 'category', 'geo', 'custom', 'condition', 'rental', 'auction']) {'id': id, 'visible': true},
      {'id': 'description', 'visible': false},
      {'id': 'feature', 'visible': false},
    ],
    'details.sections': [
      for (final id in ['price', 'title', 'description', 'location', 'seller']) {'id': id, 'visible': true},
      {'id': 'post', 'visible': false},
    ],
    'details.actions': [
      {'id': 'chat', 'visible': true},
      {'id': 'request', 'visible': true},
    ],
  },
});

final custom = RemoteControl.fromJson({
  'listingFields': [
    {'id': 'f1', 'label': 'الموديل', 'type': 'number', 'required': true, 'unit': 'ميلادي', 'hint': 'سنة الصنع كما في الاستمارة'},
    {'id': 'f2', 'label': 'حالة الهيكل الخارجي والدهان بعد الفحص', 'type': 'choice', 'options': ['بدون رش أو سمكرة على الإطلاق وكالة', 'رش'], 'hint': 'اختر الأقرب'},
    {'id': 'f3', 'label': 'فل كامل', 'type': 'bool', 'hint': 'كل الإضافات'},
    {'id': 'f4', 'label': 'ملاحظة الفحص', 'type': 'text'},
  ],
  'tiles': [
    for (final place in ['home', 'profile'])
      for (final (i, target) in [('screen', 'auctions'), ('category', 'cars'), ('url', 'https://example.com'), ('screen', 'jobs')].indexed)
        {'id': 't$place$i', 'label': i == 1 ? 'سيارات للإيجار الشهري' : 'مربع $i', 'place': place, 'target': target.$1, 'value': target.$2, 'imageUrl': i == 2 ? 'https://server.test/x.png' : ''},
  ],
});
final attributes = [
  {'id': 'f1', 'label': 'الموديل', 'type': 'number', 'value': 2024, 'unit': 'ميلادي'},
  {'id': 'f2', 'label': 'حالة الهيكل الخارجي والدهان بعد الفحص', 'type': 'choice', 'value': 'بدون رش أو سمكرة على الإطلاق وكالة'},
  {'id': 'f3', 'label': 'فل كامل', 'type': 'bool', 'value': true},
];

/// لوحات إعلانات ومعالم مكان البنر، ومستخدم يرى أكثر من دولة.
HarajState boarded(HarajState st) {
  Map<String, dynamic> b(String id, Map<String, dynamic> x) => {
        'id': id, 'label': id, 'place': 'home', 'height': 110, 'seconds': 5, //
        'slides': [
          {'type': 'text', 'title': 'توصيل مجاني لكل الطلبات', 'body': 'حتى نهاية الشهر على كل المطاعم', 'button': 'اطلب الآن', 'target': 'screen', 'value': 'auctions', 'spot': 'center', 'size': 18, 'bg': '#7C2D12', 'bg2': '#EA580C'},
          {'type': 'text', 'title': 'عرض آخر'},
        ],
        ...x,
      };
  st.applyRemoteConfig({
    'viewing': {'choices': ['SA', 'EG', 'SD'], 'view': 'ALL'},
    'control': {
      'boards': [
        b('b1', {'shape': 'ticket', 'close': true}),
        b('b2', {'place': 'list', 'after': 1, 'shape': 'leaf', 'border': 2, 'height': 130, 'slides': [{'type': 'image', 'url': 'https://cdn.test/a.jpg', 'title': 'أثاث بخصم 40%', 'body': 'اضغط لمشاهدة العروض', 'size': 20}]}),
        b('b3', {'place': 'list', 'after': 2, 'shape': 'pill', 'width': 70, 'height': 64, 'slides': [{'type': 'text', 'title': 'انضم كسائق', 'align': 'center', 'spot': 'center', 'bg': '#0F766E', 'bg2': '#14B8A6'}]}),
      ],
      'landmarks': [{'id': 'x', 'label': 'أفق الرياض', 'place': 'الرياض', 'credit': 'B.alotaby, CC BY-SA 4.0', 'imageUrl': 'https://cdn.test/l.jpg'}],
    },
  }, notify: false);
  return st..homeBannerImageUrl = '';
}

Widget barsLook(HarajState st, Map<String, dynamic> look) {
  FineLook.current = FineLook.parse(look);
  addTearDown(() => FineLook.current = FineLook.parse(const {}));
  return MainShell(st..previewFocus = 'home');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    HttpOverrides.global = FakeServer();
    FakeServer.photo = File('assets/design/sofa.jpg').readAsBytesSync();
    await loadUiFonts();
    mockPlugins();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FakeServer.routes = routes();
    FakeServer.calls.clear();
  });
  tearDown(() => RemoteControl.current = const RemoteControl());

  final mine = ListingItem.fromJson(listing('l1', mine: true))!;
  final other = ListingItem.fromJson(listing('l2', rental: true))!;
  final entry = {'id': 't1', 'number': 'T-100245', 'token': 'demo', 'subject': 'مشكلة في الدفع', 'at': ago(90)};

  Map<String, dynamic> main(String id, String label, String kind, List<String> items, String button, String icon, [String buttonIcon = 'add']) =>
      {'id': id, 'label': label, 'kind': kind, 'items': items, 'button': button, 'icon': icon, 'buttonIcon': buttonIcon};
  final four = [
    main('m1', 'حراج', 'market', ['furniture', 'cars', 'phones'], 'نشر إعلان', 'gavel'),
    main('m2', 'عقارات', 'market', ['rentals'], 'نشر عقار', 'apartment'),
    {...main('m7', 'مطاعم', 'market', ['auctions'], 'نشر وجبة', 'food', 'food'), 'buttonColor': '#C2410C', 'publish': {'auction': false, 'condition': false}},
    main('m3', 'إيجار سيارة', 'services', ['ride', 'parcel', 'transport', 'flatbed'], 'بحث', 'car', 'search'),
    main('m4', 'وظائف', 'jobs', ['offer', 'seeker'], 'طلب وظيفة', 'jobs', 'jobs'),
  ];
  Future<void> Function(WidgetTester) pickMain(String label) => (t) async {
        final tab = find.descendant(of: find.byType(MainTabs), matching: find.text(label));
        await t.ensureVisible(tab);
        await t.pump();
        await t.tap(tab);
        await t.pump(const Duration(milliseconds: 600));
        await t.pump(const Duration(milliseconds: 600));
      };
  final mainsControl = RemoteControl.fromJson({'mainSections': four});
  final manyMains = RemoteControl.fromJson({'mainSections': [...four, main('m5', 'أجهزة ومعدات', 'market', ['phones'], 'نشر جهاز', 'tools'), main('m6', 'قطع الغيار والإكسسوارات', 'market', ['cars'], 'نشر قطعة', 'tools')]});

  final rideFrom = GeoPoint(latitude: 24.7136, longitude: 46.6753, city: 'الرياض', district: 'حي العليا');
  final rideTo = GeoPoint(latitude: 24.7743, longitude: 46.7386, city: 'الرياض', district: 'حي الملك عبدالله');

  testWidgets('زر البحث في الشريط السفلي يرسل طلب السطحة بتفاصيله ويفتح البحث عن سائق', (t) async {
    await t.runAsync(() => saveRecentDestination(rideTo));
    t.view.physicalSize = const Size(411, 890);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final st = state()
      ..previewFocus = 'home'
      ..userLocation = rideFrom
      ..control = mainsControl;
    await t.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: ListenableBuilder(listenable: st, builder: (_, __) => MainShell(st)))));
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 300));
      }
    }

    await settle();
    expect(st.rideSearch, isNull);
    await pickMain('إيجار سيارة')(t);
    final page = find.byType(UberRidePage);
    expect(page, findsOneWidget);
    final chip = find.descendant(of: find.byType(CategoryStrip), matching: find.text('إيجار سطحة'));
    await t.ensureVisible(chip);
    await settle();
    await t.tap(chip);
    await settle();
    // تفاصيل السطحة لا الطرد ولا العمال.
    expect(find.text('حالة المركبة'), findsOneWidget);
    expect(find.text('أضف تفاصيل الطرد (إجباري)'), findsNothing);
    expect(find.text('عمال تحميل وتنزيل'), findsNothing);
    await t.tap(find.text(rideTo.label));
    await settle();
    await t.enterText(find.widgetWithText(TextField, 'ما المركبة أو المعدة؟'), 'كامري 2020');
    await t.tap(find.text('لا تتحرك'));
    await settle();
    await t.tap(find.byWidgetPredicate((w) => w is NavBall && w.item.label == 'بحث'));
    await settle();
    final r = st.shippingRequests.first;
    expect([r.itemTitle, r.vehicle.name, r.note], ['كامري 2020', 'carCarrier', 'المركبة لا تتحرك']);
    expect(FakeServer.calls, contains('POST /api/requests/shipping'));
    expect(find.byType(TrackShipmentPage), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
    expect(st.rideSearch, isNull);
  });

  final screens = <String, Screen>{
    'home': ((st) => MainShell(st), (t) async {
        // نافذة الأذونات تظهر مرة واحدة بعد التثبيت.
        if (find.text('لاحقاً').evaluate().isNotEmpty) await tapText(t, 'لاحقاً');
      }, 1500),
    'home_mains': ((st) => MainShell(st..previewFocus = 'home'..control = mainsControl), null, 900),
    'home_mains_bare': ((st) => barsLook(st..control = mainsControl, const {'topSkin': 'navy', 'navShape': 'bare'}), null, 900),
    'home_mains_look': ((st) => barsLook(st..control = RemoteControl.fromJson({'mainSections': [
          {...four.first, 'look': {'pickBg': '#0E7490', 'pickInk': '#FFFFFF', 'radius': 18}, 'subLook': {'radius': 20, 'bg': '#E0F2FE', 'ink': '#0C4A6E', 'pickBg': '#0E7490'}, 'subLooks': {'cars': {'bg': '#FFEDD5', 'ink': '#9A3412'}}},
          ...four.skip(1),
        ]}), const {'mainLay': 'column', 'mainHeight': 62, 'catLay': 'column', 'mainStyle': 'pill', 'catShadow': 6}), null, 900),
    'profile_tester': ((st) => ProfilePage(st..testInfo = {'role': 'driver', 'roles': [for (final (r, l) in const [('me', 'حسابي'), ('customer', 'عميل'), ('driver', 'سائق'), ('merchant', 'تاجر'), ('restaurant', 'مطعم')]) {'role': r, 'label': l}]}), null, 1500),
    'home_mains_services': ((st) => MainShell(st..previewFocus = 'home'..control = mainsControl), pickMain('إيجار سيارة'), 900),
    for (final (id, label) in const [('parcel', 'توصيل طرد'), ('transport', 'نقل عفش وبضائع'), ('flatbed', 'إيجار سطحة')])
      'home_mains_services_$id': (
        (st) => MainShell(st..previewFocus = 'home'..userLocation = rideFrom..control = mainsControl),
        (t) async {
          await pickMain('إيجار سيارة')(t);
          final chip = find.descendant(of: find.byType(CategoryStrip), matching: find.text(label));
          await t.ensureVisible(chip);
          await t.pump(const Duration(milliseconds: 300));
          await t.tap(chip);
          await t.pump(const Duration(milliseconds: 600));
          await t.pump(const Duration(milliseconds: 600));
        },
        900
      ),
    'home_mains_jobs': ((st) => MainShell(st..previewFocus = 'home'..control = mainsControl), pickMain('وظائف'), 900),
    for (final (id, picked) in const [('food', ''), ('food_store', 'store'), ('food_cart', 'cart'), ('food_sheet', 'sheet')])
      'home_mains_$id': (
        (st) {
          for (final (c, n, i) in const [('f1', 'شاورما', Icons.kebab_dining_rounded), ('f2', 'بيتزا', Icons.local_pizza_rounded), ('f3', 'فطائر', Icons.bakery_dining_rounded), ('f4', 'حلويات', Icons.cake_rounded), ('f5', 'عصائر', Icons.local_drink_rounded)]) {
            st.categories.add(CategoryItem(c, n, i));
          }
          for (final (i, n) in const ['شاورما دجاج عربي', 'بيتزا خضار كبيرة', 'فطيرة جبن وزعتر', 'كيك الشوكولاتة', 'عصير برتقال طازج', 'بيتزا مارغريتا', 'صحن شاورما عائلي'].indexed) {
            st.listings.add(ListingItem.fromJson({
              ...listing('d$i'), 'title': n, 'categoryId': 'f${i % 5 + 1}', 'priceSar': 18 + i * 9, 'isFeatured': i == 1, 'sellerId': 's${i % 3}', 'isAuction': false,
              'businessName': const ['مطعم بيت الشاورما', 'بيتزا روما', 'حلويات الشرق'][i % 3],
              if (i == 0) 'sale': {'price': 14, 'percent': 22},
              if (i == 2) 'stock': 0,
              if (i == 4) 'closedText': 'المتجر مغلق الآن',
            })!);
          }
          return MainShell(st
            ..previewFocus = 'home'
            ..control = RemoteControl.fromJson({
              'mainSections': [
                for (final m in four)
                  if (m['id'] == 'm7') {...m, 'items': ['f1', 'f2', 'f3', 'f4', 'f5'], 'layout': 'grid', 'columns': 3, 'stores': true, 'cart': true, 'button': 'السلة', 'buttonIcon': 'cart', 'publish': {'title': 'نشر وجبة'}, 'allLabel': 'كل المأكولات'} else m
              ]
            }));
        },
        (t) async {
          await pickMain('مطاعم')(t);
          if (picked == 'store') await t.tap(find.descendant(of: find.byType(StoreStrip), matching: find.text('مطعم بيت الشاورما')));
          if (picked == 'cart' || picked == 'sheet') await t.tap(find.byTooltip('أضف إلى السلة').first);
          await t.pump(const Duration(milliseconds: 600));
          if (picked != 'sheet') return;
          await t.tap(find.byType(NavBall));
          await t.pump(const Duration(milliseconds: 600));
          await t.pump(const Duration(milliseconds: 600));
        },
        900
      ),
    'home_mains_many': ((st) => MainShell(st..previewFocus = 'home'..control = manyMains), pickMain('قطع الغيار والإكسسوارات'), 700),
    'home_banners': (
      (st) => Scaffold(body: HomePage(st
        ..homeBanners = [
          for (var i = 0; i < 2; i++)
            HomeBanner(
                id: '$i',
                imageUrl: 'https://img.test/1.jpg',
                badge: 'عرض نهاية الأسبوع',
                title: 'خصومات كبيرة على إعلانات السيارات والعقارات في كل المناطق',
                subtitle: 'ميّز إعلانك اليوم ويصل لآلاف المشترين',
                buttonText: 'تصفح العروض الآن',
                linkType: 'category',
                link: 'cars')
        ])),
      null,
      900
    ),
    'home_large_cards': ((st) => Scaffold(body: HomePage(st..listingCardLarge = true)), null, 1800),
    'home_empty': ((st) => Scaffold(body: HomePage(st..listings.clear())), null, 1300),
    'filters': ((st) => Scaffold(body: HomePage(st)), (t) => t.tap(find.byIcon(Icons.tune_rounded).first), 1100),
    'details_owner': ((st) => ListingDetailPage(st, mine), null, 2200),
    'details_other': ((st) => ListingDetailPage(st, other), null, 2200),
    'details_menu': ((st) => ListingDetailPage(st, mine), (t) => t.tap(find.byIcon(Icons.more_vert_rounded).first), 900),
    'card_menu': ((st) => Scaffold(body: HomePage(st)), (t) => t.tap(find.byIcon(Icons.more_vert_rounded).at(1)), 1500),
    'publish_sheet': ((st) => MainShell(st..previewFocus = 'home'), (t) async {
        await t.tap(find.byType(NavBall).first);
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
      }, 1100),
    'nav_large': ((st) => MainShell(st..previewFocus = 'home'..addButtonSize = 110..navBarHeight = 84), null, 800),
    'bars_gold3d': ((st) => barsLook(st, const {'topSkin': 'gold', 'topShape': 'round', 'navSkin': 'gold', 'navTile': 'line', 'navCut': 'dip'}), null, 700),
    'bars_royal': ((st) => barsLook(st, const {'topSkin': 'royal', 'topShape': 'curve', 'navSkin': 'royal', 'navShape': 'dock', 'navTile': 'pill'}), null, 700),
    'bars_pearl': ((st) => barsLook(st, const {'topSkin': 'pearl', 'topShape': 'leaf', 'navSkin': 'pearl', 'navTile': 'dot', 'navBallStyle': 'ring'}), null, 700),
    'bars_neon': ((st) => barsLook(st, const {'topSkin': 'neon', 'topShape': 'cut', 'navSkin': 'neon', 'navTile': 'plain', 'navCut': 'none', 'navBallStyle': 'glass'}), null, 700),
    'bars_bare': ((st) => barsLook(st, const {'topSkin': 'navy', 'navShape': 'bare'}), null, 700),
    'bars_depth': ((st) => barsLook(st, const {'topSkin': 'royal', 'topShape': 'round', 'topDepth': 5, 'topSheen': .25, 'navSkin': 'pearl', 'navDepth': 6, 'navShadow': 18}), null, 700),
    'bars_gold': ((st) => barsLook(st, const {'topSkin': 'gold', 'topShape': 'round', 'topDepth': 5, 'navSkin': 'gold', 'navDepth': 5, 'navTile': 'dot', 'navNames': false}), null, 700),
    'top_big': ((st) => barsLook(st, const {'topSkin': 'navy', 'pillAvatar': 34, 'pillName': 21, 'pillHello': 15, 'pillAvatarRing': 4, 'pillBell': 32, 'pillBadge': 16, 'pillCoins': 20, 'pillCoin': 32}), null, 700),
    'top_square': ((st) => barsLook(st, const {'topSkin': 'royal', 'topShape': 'round', 'pillAvatarRound': .45, 'pillBellBox': 'raised', 'pillBell': 20, 'pillCoinsRound': 12, 'pillCoinsDepth': 3, 'pillHelloPlace': 'bottom', 'pillNameFit': 'shrink'}), null, 700),
    'top_center': ((st) => barsLook(st, const {'topSkin': 'emerald', 'pillLayout': 'center', 'pillHelloMode': 'time', 'pillBellBox': 'circle', 'pillBell': 20, 'pillNameFit': 'wrap'}), null, 700),
    'top_mirror': ((st) => barsLook(st, const {'topSkin': 'gold', 'pillLayout': 'mirror', 'pillNameMode': 'first', 'pillBellBox': 'square', 'pillCoinsBg': '#0F172A', 'pillCoinsInk': '#FFFFFF', 'pillBadgeCount': false}), null, 700),
    'top_fit': ((st) => barsLook(st..topBarHeight = 96, const {'topSkin': 'navy', 'pillFit': 'fit', 'pillLayout': 'swap', 'pillCoinsShort': true, 'pillCoinSpin': false}), null, 700),
    'bars_clear': ((st) => barsLook(st, const {'topSkin': 'navy', 'navBg1': '#0EA5E9', 'navBg2': '#1E3A8A', 'navOpacity': .35, 'navBlur': 14, 'navInk': '#FFFFFF', 'navPickInk': '#FDE047', 'navTile': 'pill'}), null, 700),
    'bars_bare_coin': ((st) => barsLook(st, const {'topSkin': 'navy', 'navShape': 'bare', 'navBareStyle': 'coin'}), null, 700),
    'bars_bare_tile': ((st) => barsLook(st, const {'topSkin': 'navy', 'navShape': 'bare', 'navBareStyle': 'tile', 'navBareText': true}), null, 700),
    'home_boards': ((st) => barsLook(boarded(st), const {'topSkin': 'navy'}), null, 1500),
    'bars_bare_names': ((st) => barsLook(st, const {'topSkin': 'navy', 'navShape': 'bare', 'navBareText': true, 'navBareStyle': 'flat'}), null, 700),
    'bars_glass': ((st) => barsLook(st, const {'topSkin': 'steel', 'topShape': 'full', 'navSkin': 'glass', 'navTile': 'box', 'navBallStyle': 'flat', 'navBallText': false}), null, 700),
    'add_reordered': ((st) => AddListingPage(st..control = arranged, onAdded: () {}), null, 2600),
    'details_arranged': ((st) => ListingDetailPage(st..control = arranged, other), null, 2200),
    'add': ((st) => AddListingPage(st, onAdded: () {}), null, 2600),
    'add_fields': ((st) => AddListingPage(st..control = custom, onAdded: () {}), null, 3200),
    'home_tiles': ((st) => Scaffold(body: HomePage(st..control = custom)), null, 1800),
    'profile_tiles': ((st) => ProfilePage(st..control = custom), null, 2800),
    'details_fields': ((st) => ListingDetailPage(st, ListingItem.fromJson(listing('l9')..['attributes'] = attributes)!), null, 2200),
    'profile': ((st) => ProfilePage(st), null, 2600),
    'profile_guest': ((_) => ProfilePage(state(guest: true)), null, 1500),
    'theme': ((st) => ThemeSettingsPage(st), null, 1800),
    'kyc': ((st) => KycPage(st), null, 1500),
    'support_hub': ((st) => SupportHubPage(st), null, 900),
    'support_chat': ((st) => SupportChatPage(st), null, 900),
    'guest_support': ((st) => GuestSupportPage(st), null, 1200),
    'guest_ticket': ((st) => GuestTicketPage(st, entry: entry), null, 900),
    'report': ((st) => opener((c) => showReportSheet(c, st, type: 'listing', id: 'l2')), (t) => tapText(t, 'فتح'), 900),
    'topup': ((st) => Scaffold(body: ListView(children: [PayPalTopUpSection(st)])), null, 1300),
    'update': ((st) => ForcedUpdatePage(st: st), null, 760),
    'maintenance': (
      (st) => MainShell(st
        ..maintenanceMode = true
        ..maintenanceMessage = 'نجري تحسينات على الخدمة، ونعود خلال ساعة بإذن الله.'),
      null,
      760
    ),
    'mod_hub': ((st) => ModeratorHubPage(st), null, 2600),
    'mod_support': ((st) => SupportQueuePage(st), null, 900),
    'mod_users': ((st) => UsersModPage(st, canBan: true), null, 1000),
    'mod_reports': ((st) => ReportsModPage(st), null, 1200),
    'mod_listings': ((st) => ListingsModPage(st), null, 1000),
    'mod_comments': ((st) => CommentsModPage(st), null, 1000),
    'mod_names': ((st) => NameRequestsModPage(st), null, 900),
    'mod_notify': ((st) => NotifyModPage(st), null, 900),
  };

  testWidgets('فشل تحميل المحادثات والإشعارات يظهر خطأ مع إعادة المحاولة', (tester) async {
    for (final (path, page) in [
      ('/api/chats', (HarajState st) => ChatsPage(st) as Widget),
      ('/api/notifications', (HarajState st) => NotificationsPage(st) as Widget),
    ]) {
      FakeServer.routes[path] = {'_status': 500, 'error': 'تعذر التحميل'};
      final st = state();
      await expectLater(
          tester.runAsync(() async {
            await st.fetchChats();
            await st.fetchNotifications();
          }),
          completes);
      await checkScreen(tester, st, uiCases.first, 'error', () => page(st), act: (t) async {
        expect(find.text('إعادة المحاولة'), findsOneWidget);
      }).then((issues) => expect(issues, isEmpty));
      st.dispose();
    }
  });

  final only = Platform.environment['UI_ONLY'] ?? '';
  for (final s in screens.entries) {
    if (only.isNotEmpty && !only.split(',').contains(s.key)) continue;
    testWidgets('لا تداخل ولا قص: ${s.key}', (tester) async {
      final issues = <String>[];
      final (page, act, height) = s.value;
      for (final c in [...uiCases, const UiCase(360, 1, 'Tajawal', dark: true)]) {
        final st = state();
        issues.addAll(await checkScreen(tester, st, c, s.key, () => page(st), act: act, height: height));
        st.dispose();
      }
      expect(issues, isEmpty, reason: issues.toSet().join('\n'));
    });
  }
}
