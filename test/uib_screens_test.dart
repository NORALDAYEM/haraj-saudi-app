import 'dart:io';

import 'package:flutter/material.dart' hide DropdownButtonFormField;
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/auth/phone_auth_pages.dart';
import 'package:haraj_saudi_app/core/market_models.dart';
import 'package:haraj_saudi_app/features/nav_bar.dart';
import 'package:haraj_saudi_app/features/auctions_page.dart';
import 'package:haraj_saudi_app/features/badges_ui.dart';
import 'package:haraj_saudi_app/features/change_phone_page.dart';
import 'package:haraj_saudi_app/features/chats_page.dart';
import 'package:haraj_saudi_app/features/coin_store_page.dart';
import 'package:haraj_saudi_app/features/comments_page.dart';
import 'package:haraj_saudi_app/features/media.dart';
import 'package:haraj_saudi_app/features/notifications_page.dart';
import 'package:haraj_saudi_app/features/profile_details.dart';
import 'package:haraj_saudi_app/features/promote.dart';
import 'package:haraj_saudi_app/features/share_qr.dart';
import 'package:haraj_saudi_app/features/ui_kit.dart';
import 'package:haraj_saudi_app/features/user_profile_page.dart';
import 'package:haraj_saudi_app/core/menu_look.dart' show DropdownButtonFormField;
import 'package:haraj_saudi_app/core/fine_look.dart';
import 'package:haraj_saudi_app/core/remote_control.dart';
import 'package:haraj_saudi_app/features/privacy_page.dart';
import 'package:haraj_saudi_app/main.dart';

import 'uib_harness.dart';

const longName = 'عبدالرحمن بن عبدالعزيز الشمري القحطاني';
const longTitle = 'تويوتا لاندكروزر 2023 فل كامل نظيفة جداً بحالة الوكالة مع ضمان';
String ago(int min) => DateTime.now().subtract(Duration(minutes: min)).toUtc().toIso8601String();
String inMin(int min) => DateTime.now().add(Duration(minutes: min)).toUtc().toIso8601String();

Map<String, Object?> listing(String id, {bool auction = false, bool ended = false}) => {
      'id': id,
      'title': longTitle,
      'categoryId': 'cars',
      'priceSar': 1285000,
      'condition': 'مستعمل نظيف',
      'region': 'الرياض',
      'gov': 'الرياض',
      'district': 'حي الملقا',
      'seller': longName,
      'sellerId': 'u2',
      'isFeatured': true,
      'isAuction': auction,
      if (auction)
        'auction': {
          'startPrice': 950000,
          'minIncrement': 5000,
          'endsAt': ended ? ago(5) : inMin(60 * 53),
          'currentBid': 1285000,
          'bidCount': 27,
          'open': !ended,
          'leading': true,
          'buyNowPrice': 1500000,
          'winnerName': ended ? longName : '',
        },
      'commentsCount': 12,
      'reactions': {
        'counts': {'like': 12, 'love': 4, 'wow': 2}
      },
    };

final cosmetics = [
  for (final t in ['frame', 'nameStyle', 'nameBadge', 'coverEffect'])
    for (var i = 1; i < 6; i++)
      {
        'id': '$t$i',
        'type': t,
        'name': 'قطعة ملكية فاخرة رقم $i',
        'price': 2500 * i,
        'rarity': i,
        'colors': ['#F5B942', '#7C3AED'],
        'effect': i.isEven ? 'glow' : 'none',
        'emoji': '👑',
        'durationDays': i.isOdd ? 30 : 0,
      }
];

Map<String, Object?> friend(int i) => {
      'id': 'f$i',
      'name': i == 0 ? longName : 'سعد العتيبي',
      'online': i < 2,
      'verified': i.isEven,
      'iFollow': true,
      'mutual': true,
      'isFriend': true,
    };

Map<String, Object?> comment(String id, {List<Object>? replies}) => {
      'id': id,
      'text': 'السلام عليكم، هل السعر قابل للتفاوض؟ أرغب بالمعاينة اليوم مساءً إن أمكن.',
      'createdAt': ago(90),
      'editedAt': ago(20),
      'author': {'id': 'u2', 'name': longName, 'verified': true, 'tier': 3, 'anonymous': true},
      'isMine': true,
      'bySeller': true,
      'pinned': true,
      'canEdit': true,
      'canDelete': true,
      'canPin': true,
      'reactions': {
        'counts': {'like': 122, 'love': 14, 'haha': 3}
      },
      'myReaction': 'love',
      if (replies != null) 'replies': replies,
    };

final badges = [
  for (var i = 0; i < 4; i++)
    {
      'id': 'b$i',
      'name': ['تاجر موثوق', 'مشتري نشط', 'سائق مميز للتوصيل', 'مشرف'][i],
      'description': 'يُمنح لمن أتم عشرين صفقة ناجحة بتقييم مرتفع.',
      'level': i,
      'levelName': ['برونزي', 'فضي', 'ذهبي', 'ماسي'][i],
      'value': 12,
      'next': 20,
    }
];

Map<String, Object?> profile({bool blocked = false}) => {
      'id': 'u2',
      'name': longName,
      'bio': 'معرض سيارات في الرياض، نبيع ونشتري السيارات النظيفة ونوصل لجميع المناطق.',
      'verified': true,
      'followers': 128450,
      'following': 1204,
      'listings': 37,
      'sold': 1520,
      'tier': 3,
      'staff': true,
      'staffTitle': 'مشرف الدعم الفني',
      'country': 'SA',
      'gender': 'male',
      'friendStatus': 'incoming',
      'friendRequestId': 'r1',
      'phone': '+966500000000',
      'blockedByMe': blocked,
      'badges': badges,
      'publicId': {'id': '7777777', 'premium': true, 'tier': 'royal', 'role': 'business'},
      'pid': {'id': '7777777', 'premium': true, 'tier': 'royal', 'role': 'business'},
      'details': {
        'occupation': 'مدير مبيعات أول في قطاع السيارات',
        'workplace': 'معرض الشمال للسيارات الفاخرة',
        'education': 'bachelor',
        'specialty': 'إدارة أعمال',
        'region': 'منطقة الرياض',
        'city': 'الرياض',
        'district': 'الملقا',
        'languages': ['العربية', 'الإنجليزية', 'الفرنسية'],
        'interests': ['السيارات الكلاسيكية', 'السفر', 'التصوير الفوتوغرافي'],
        'social': {'instagram': 'x', 'snapchat': 'y', 'youtube': 'z'},
        'website': 'https://example.com',
      },
      'cvId': 'cv1',
    };

HarajState state() {
  final st = HarajState()
    ..setPaypalBackendUrl('https://server.test')
    ..phoneVerified = true
    ..isLoggedIn = true
    ..sessionToken = 'test-session'
    ..userName = longName
    ..goldCoins = 1284500
    ..enableAuctions = true
    ..verifiedUserId = 'u1'
    ..myPid = const PublicIdInfo(id: '1234567', premium: true, tier: 'legend', base: '9876543');
  st.listings
    ..clear()
    ..addAll([for (var i = 0; i < 5; i++) ListingItem.fromJson(listing('a$i', auction: true))!]);
  for (var i = 0; i < 4; i++) {
    st.coinGrants.add(CoinGrantItem(
        recipient: '', amount: i.isEven ? -1500 : 25000, reason: 'تمييز إعلان: $longTitle', grantedAt: DateTime.now()));
  }
  return st;
}

final chats = [
  for (var i = 0; i < 5; i++)
    {
      'id': 'c$i',
      'listingId': 'a$i',
      'listingTitle': i == 1 ? '' : longTitle,
      'otherName': i == 0 ? longName : 'سعد',
      'otherId': 'u2',
      'iAmSeller': i.isEven,
      'direct': i == 1,
      'listingStatus': i == 2 ? 'sold' : 'active',
      'updatedAt': ago(60 * 24 * i + 3),
      'unread': i * 45,
      'otherOnline': i < 2,
      'lastMessage': {'text': 'أرسل لي موقع المعرض لو سمحت وسأمر عليكم الليلة بإذن الله', 'mine': i.isOdd},
    }
];

final messages = [
  {'id': 'm1', 'text': 'السلام عليكم، هل السيارة ما زالت متوفرة وما آخر سعر لها؟', 'mine': false, 'at': ago(2000)},
  {'id': 'm2', 'text': 'وعليكم السلام', 'mine': true, 'at': ago(1999)},
  {
    'id': 'm3',
    'text': '',
    'mine': false,
    'at': ago(30),
    'attachment': {'type': 'audio', 'url': 'https://img.test/a.m4a', 'durationSec': 34}
  },
  {
    'id': 'm4',
    'text': '',
    'mine': true,
    'at': ago(28),
    'attachment': {'type': 'image', 'url': 'https://img.test/a.jpg'}
  },
  {
    'id': 'm5',
    'text': 'موقعي: حي الملقا، الرياض',
    'mine': true,
    'at': ago(8),
    'location': {'latitude': 24.7, 'longitude': 46.7, 'accuracyMeters': 5, 'updatedAt': ago(8)}
  },
];

final payControl = RemoteControl.fromJson({'paymentMethods': [
  {'id': 'bk', 'label': 'بنكك', 'kind': 'transfer', 'uses': ['coins']},
  {'id': 'paypal', 'label': 'بطاقة أو PayPal', 'kind': 'paypal', 'uses': ['coins']},
]});

Map<String, Object> routes() => {
      '/api/topups': {
        'methods': [
          {'id': 'bk', 'label': 'بنكك', 'kind': 'transfer', 'uses': ['coins'], 'account': '1234567', 'holder': 'حراج السعودية', 'currency': 'ج.س', 'note': 'أرسل صورة الإيصال كاملة', 'prices': {'50': 3000, '150': 7800, '400': 19200}},
        ],
        'topups': [
          {'id': 't1', 'coins': 50, 'amount': 3000, 'currency': 'ج.س', 'status': 'pending', 'note': ''},
          {'id': 't2', 'coins': 150, 'amount': 7800, 'currency': 'ج.س', 'status': 'rejected', 'note': 'المبلغ ناقص'},
        ],
      },
      '/api/chats': {'chats': chats},
      '/api/chats/c0/messages': {'chat': chats[0], 'messages': messages},
      '/api/me/friends': {
        'friends': [for (var i = 0; i < 5; i++) friend(i)]
      },
      '/api/me/friend-requests': {
        'incoming': [
          {'id': 'r1', 'user': friend(0)}
        ],
        'outgoing': [
          {'id': 'r2', 'user': friend(0)}
        ],
      },
      '/api/users/u2': {'profile': profile()},
      '/api/users/u3': {'profile': profile(blocked: true)},
      '/api/users/u4': {'_status': 500, 'error': 'تعذر التحميل'},
      '/api/users/u2/followers': {
        'users': [for (var i = 0; i < 4; i++) friend(i)]
      },
      '/api/listings': {
        'listings': [for (var i = 0; i < 4; i++) listing('l$i', auction: i == 1)]
      },
      '/api/listings/a0': {'listing': listing('a0', auction: true)},
      '/api/listings/e0': {'listing': listing('e0', auction: true, ended: true)},
      for (final id in ['a0', 'e0'])
        '/api/listings/$id/bids': {
          'bids': [
            for (var i = 0; i < 4; i++)
              {'name': longName, 'amount': 1285000 - i * 5000, 'at': ago(i * 9), 'verified': true}
          ]
        },
      '/api/listings/a0/comments': {
        'commentsCount': 12,
        'mode': 'followers',
        'canComment': true,
        'isOwner': true,
        'comments': [
          comment('c1', replies: [
            for (var i = 0; i < 4; i++)
              {
                ...comment('r$i'),
                'replyTo': {'name': longName},
                'bySeller': false,
                'pinned': false
              }
          ]),
          {
            ...comment('c2'),
            'hidden': true,
            'text': 'أخفت الإدارة هذا التعليق',
            'author': {'name': 'مستخدم مخفي'}
          },
        ],
      },
      '/api/notifications': {
        'notifications': [
          for (final k in ['chat', 'auction', 'kyc', 'wallet', 'friend', 'admin'])
            {
              'id': k,
              'kind': k,
              'title': 'عرض جديد على إعلانك $longTitle',
              'body': 'اطلع على التفاصيل الآن قبل انتهاء المدة المحددة للعرض.',
              'createdAt': ago(50),
              'ref': 'a0'
            }
        ]
      },
      '/api/cosmetics': {
        'items': cosmetics,
        'owned': ['frame1', 'nameStyle2'],
        'expiry': {'frame1': inMin(60 * 24 * 9)},
        'equipped': {'nameStyle': 'nameStyle2'},
        'balance': 1284500,
      },
      '/api/ids/store': {
        'tiers': [
          {'id': 'legend', 'label': 'أسطوري', 'price': 50000},
          {'id': 'royal', 'label': 'ملكي', 'price': 25000},
          {'id': 'gold', 'label': 'ذهبي', 'price': 9000},
        ],
        'minLength': 5,
        'emblems': [for (final (id, l, n) in const [('silver', 'فضي', 500), ('gold', 'ذهبي', 2500), ('diamond', 'ماسي', 8000), ('royal', 'ملكي', 20000), ('legend', 'أسطوري', 50000)]) {'id': id, 'label': l, 'from': n}],
        'sections': [
          for (final (t, l, n) in const [('legend', 'أسطوري', '90000'), ('royal', 'ملكي', '12321'), ('diamond', 'ماسي', '55517'), ('gold', 'ذهبي', '58391'), ('silver', 'فضي', '77712345')])
            {'tier': t, 'label': l, 'price': 50000, 'items': [for (var i = 0; i < 4; i++) {'id': n, 'tier': t, 'price': 50000, 'durationDays': 365, 'tierLabel': l}]}
        ],
        'pick': {'id': '88812345', 'tier': 'custom', 'tierLabel': 'خاص', 'score': 21, 'price': 300, 'durationDays': 0, 'status': 'free'},
        'items': [
          for (final (t, l, n) in const [('legend', 'أسطوري', '90000'), ('royal', 'ملكي', '12321'), ('custom', 'خاص', '88812345')])
            {'id': n, 'tier': t, 'price': 50000, 'durationDays': 365, 'tierLabel': l}
        ],
        'hasMore': true,
      },
      '/api/ids/me': {
        'id': {'id': '7777777', 'base': '1234567', 'premium': true, 'tier': 'royal', 'emblem': 'diamond', 'expiresAt': inMin(60 * 24 * 20)},
        'emblem': {'id': 'diamond', 'spent': 12400, 'next': {'id': 'royal', 'label': 'ملكي', 'from': 20000, 'need': 7600}},
      },
      '/api/me/purchases': {
        'items': [
          {
            'id': 'frame1',
            'kind': 'cosmetic',
            'type': 'frame',
            'typeLabel': 'إطار الصورة',
            'name': 'قطعة ملكية فاخرة رقم 1',
            'item': cosmetics[0],
            'active': true,
            'equipped': true,
            'renewable': true,
            'renewPrice': 12500,
            'durationDays': 30,
            'expiresAt': inMin(60 * 24 * 9)
          },
          {
            'id': 'nameStyle2',
            'kind': 'cosmetic',
            'type': 'nameStyle',
            'typeLabel': 'لون الاسم',
            'name': 'اسم ذهبي',
            'item': cosmetics[6],
            'active': true,
            'equipped': false
          },
          {
            'id': '7777777',
            'kind': 'premiumId',
            'tier': 'royal',
            'typeLabel': 'رقم مميز',
            'name': '7777777',
            'active': false,
            'price': 25000,
            'expiresAt': ago(9000)
          },
        ],
        'history': [
          {
            'name': 'قطعة ملكية فاخرة رقم 1',
            'kind': 'cosmetic',
            'at': ago(900),
            'expiresAt': inMin(9000),
            'price': 12500
          }
        ],
      },
    };

Future<void> tapText(WidgetTester t, String s) => t.tap(find.text(s).hitTestable().first);

/// قوائم منسدلة بشكل مخصص من الاستوديو.
Widget menuLook(Widget page) {
  FineLook.current = const {
    'menuBg': Color(0xFF0F2A43), 'menuOpacity': 0.85, 'menuText': 1.2, 'menuInk': Color(0xFFFFFFFF), 'menuIconInk': Color(0xFFF5B942), 'menuBold': true, 'menuRow': 58.0,
    'dropWidth': 0.7, 'dropMax': 320.0, 'dropRadius': 18.0, 'dropPicked': Color(0xFF1F6FEB), 'popMin': 240.0, 'popGap': 10.0, 'popLine': 1.5, 'popLineInk': Color(0xFFF5B942),
  };
  addTearDown(() => FineLook.current = const {});
  return page;
}

/// صفحة بزر واحد يفتح النافذة المطلوبة.
Widget opener(void Function(BuildContext c) open) => Scaffold(
      body: Builder(builder: (c) => TextButton(onPressed: () => open(c), child: const Text('فتح'))),
    );

typedef Screen = (Widget Function(HarajState), Future<void> Function(WidgetTester)?, double);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    HttpOverrides.global = FakeServer();
    FakeServer.photo = File('assets/design/sofa.jpg').readAsBytesSync();
    await loadUiFonts();
  });
  setUp(() {
    mockPlugins();
    FakeServer.routes = routes();
    FakeServer.calls.clear();
    FakeServer.bodies.clear();
  });

  final item = ListingItem.fromJson(listing('a0', auction: true))!;
  final ended = ListingItem.fromJson(listing('e0', auction: true, ended: true))!;
  Widget post(HarajState st) =>
      Scaffold(body: ListView(children: [ListingPostSection(st: st, item: item)]));

  final screens = <String, Screen>{
    'login': ((st) => LoginPage(st..passwordLogin = true), null, 760),
    'login_new': ((st) => LoginPage(st..passwordLogin = true), (t) => tapText(t, 'مستخدم جديد'), 760),
    'login_country': ((st) => LoginPage(st), (t) => t.tap(find.byIcon(Icons.arrow_drop_down_rounded).first), 760),
    'business_signup': ((st) => BusinessSignupPage(st), null, 900),
    'otp': (
      (st) => OtpVerifyPage(st,
          request: const OtpRequest(phoneE164: '+966500000000', resendAfterSec: 55, devCode: '000000'), name: longName),
      null,
      760
    ),
    'set_password': ((st) => SetPasswordPage(st), (t) => t.enterText(find.byType(TextField).first, 'abc12345'), 760),
    'change_password': ((st) => SetPasswordPage(st, change: true), null, 760),
    'temp_password': ((st) => SetPasswordPage(st..mustChangePassword = true), null, 760),
    'change_phone': ((st) => ChangePhonePage(st), null, 760),
    'chats': ((st) => ChatsPage(st), null, 760),
    'friends': ((st) => ChatsPage(st), (t) => tapText(t, 'الأصدقاء'), 1100),
    'chats_guest': ((_) => ChatsPage(HarajState()), null, 760),
    'thread_emoji': ((st) => ChatThreadPage(st, threadId: 'c0', listing: item, title: longName), (t) => t.tap(find.byTooltip('وجوه تعبيرية')), 1000),
    'bell_panel': ((st) => MainShell(st), (t) => t.tap(find.byTooltip('الإشعارات').first), 900),
    'buttons_3d': (
      (st) {
        FineLook.current = const {'btnFx': 'raised'};
        addTearDown(() => FineLook.current = const {});
        return Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(spacing: 20, children: [
              FilledButton(onPressed: () {}, child: const Text('شحن العملات')),
              ElevatedButton(onPressed: () {}, child: const Text('متابعة')),
              OutlinedButton(onPressed: () {}, child: const Text('إلغاء')),
              const FilledButton(onPressed: null, child: Text('غير متاح')),
            ]),
          ),
        );
      },
      null,
      500
    ),
    'menu_dots': ((st) => menuLook(UserProfilePage(st, userId: 'u2')), (t) => t.tap(find.byIcon(Icons.more_vert_rounded)), 760),
    'menu_field': ((st) => menuLook(AddListingPage(st, onAdded: () {})), (t) => t.tap(find.byType(DropdownButtonFormField<String>).first), 900),
    'menu_field_usual': ((st) => AddListingPage(st, onAdded: () {}), (t) => t.tap(find.byType(DropdownButtonFormField<String>).first), 900),
    'country_blocked': ((st) => MainShell(st..countryBlocked = true..countryMessage = 'نعود إليكم قريباً بإذن الله'), null, 760),
    'thread': ((st) => ChatThreadPage(st, threadId: 'c0', listing: item, title: longName), null, 1000),
    'comments_post': (post, null, 1500),
    'reaction_details': (post, (t) => t.tap(find.byType(ReactionSummary).first), 900),
    'user_profile': ((st) => UserProfilePage(st, userId: 'u2'), null, 1500),
    'user_menu': ((st) => UserProfilePage(st, userId: 'u2'), (t) => t.tap(find.byIcon(Icons.more_vert_rounded)), 760),
    'user_blocked': ((st) => UserProfilePage(st, userId: 'u3'), null, 760),
    'user_error': ((st) => UserProfilePage(st, userId: 'u4', name: longName), null, 760),
    'followers': ((st) => FollowListPage(st, userId: 'u2', followers: true), null, 760),
    'auctions': ((st) => AuctionsPage(st), null, 760),
    'auction': ((st) => AuctionDetailPage(st, item), null, 1500),
    'auction_ended': ((st) => AuctionDetailPage(st, ended), null, 1100),
    'coins': ((st) => CoinStorePage(st), null, 1800),
    'coins_support': ((st) => CoinStorePage(st..control = RemoteControl.fromJson({'paymentMethods': [{'id': 'support', 'label': 'الشحن عبر الدعم الفني', 'kind': 'support', 'uses': ['coins'], 'note': 'راسلنا وندلك على أنسب طريقة دفع في مدينتك.'}]})), (t) async {
      await t.ensureVisible(find.text('الشحن عبر الدعم الفني'));
      await t.pump();
      await t.tap(find.text('الشحن عبر الدعم الفني'));
    }, 1000),
    'coins_transfer': ((st) => CoinStorePage(st..control = payControl), null, 1800),
    'coins_transfer_sheet': ((st) => CoinStorePage(st..control = payControl), (t) async {
      await t.ensureVisible(find.text('حوّل ثم أرفق الإيصال'));
      await t.pump();
      await t.tap(find.text('حوّل ثم أرفق الإيصال'));
    }, 1100),
    'notifications': ((st) => NotificationsPage(st), null, 900),
    'store_frames': ((st) => CosmeticStorePage(st), null, 1100),
    'store_names': ((st) => CosmeticStorePage(st, initialTab: 'nameStyle'), null, 1100),
    'store_badges': ((st) => CosmeticStorePage(st, initialTab: 'nameBadge'), null, 1100),
    'store_covers': ((st) => CosmeticStorePage(st, initialTab: 'coverEffect'), null, 1100),
    'store_sheet': ((st) => CosmeticStorePage(st), (t) => t.tap(find.textContaining('رقم 2').first), 760),
    'store_ids': ((st) => CosmeticStorePage(st, initialTab: 'ids'), null, 2400),
    'store_mine': ((st) => CosmeticStorePage(st, initialTab: 'mine'), null, 1500),
    'edit_profile': ((st) => EditProfilePage(st), null, 2400),
    'media': (
      (st) => Scaffold(
            body: ListView(padding: const EdgeInsets.all(16), children: [
              ListingMediaPicker(st: st..minPhotos = 3),
              const ListingVideoCard(url: '', cover: AppImages.sofa),
            ]),
          ),
      null,
      760
    ),
    'qr': (
      (st) => opener((c) => showProfileQr(c, st, userId: 'u1', name: longName, pid: st.myPid)),
      (t) => tapText(t, 'فتح'),
      760
    ),
    'purchase': (
      (st) => opener((c) => confirmCoinPurchase(c, st,
          title: 'تمييز الإعلان في الرئيسية',
          description: 'يظهر إعلانك أعلى النتائج بإطار ذهبي لمدة سبعة أيام.',
          cost: 9999999)),
      (t) => tapText(t, 'فتح'),
      760
    ),
    'badge': (
      (st) => opener((c) => showBadgeDetails(c, BadgeInfo.fromJson(badges[2])!, onToggleHidden: (_) {})),
      (t) => tapText(t, 'فتح'),
      760
    ),
  };

  // ─────────────── سلوك ───────────────

  Future<void> open(WidgetTester t, HarajState st, Widget page) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(412, 2600);
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: applyGlass(st.buildTheme(ThemePreset.emerald, Brightness.light), st),
      home: Directionality(textDirection: TextDirection.rtl, child: page),
    ));
    await settle(t);
  }

  Future<void> close(WidgetTester t, HarajState st) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 90));
    st.dispose();
  }

  testWidgets('تغيير الرقم: الخادم يطلب كلمة المرور فتظهر وتُرسل وتُحفظ الجلسة الجديدة', (t) async {
    final st = state();
    FakeServer.routes['/api/auth/otp/send'] = {'phone': '+966500000001', 'resendAfterSec': 5};
    FakeServer.routes['/api/me/phone'] = {'_status': 403, 'code': 'PASSWORD_REQUIRED', 'error': 'Password required.'};
    await open(t, st, ChangePhonePage(st));
    await t.enterText(find.byType(TextField), '500000001');
    await tapText(t, 'إرسال رمز التأكيد');
    await settle(t);
    expect(find.text('كلمة المرور الحالية'), findsNothing);
    await t.enterText(find.byType(TextField).last, '000000');
    // الحالة من الخادم: كلمة المرور موجودة وإن لم يعرفها التطبيق.
    FakeServer.routes['/api/auth/me'] = {'user': {'hasPassword': true}};
    await tapText(t, 'تأكيد وتحديث الرقم');
    await settle(t);
    expect(find.text('كلمة المرور الحالية'), findsOneWidget);
    expect(find.text('أدخل كلمة المرور الحالية لتأكيد تغيير الرقم'), findsOneWidget);
    expect(st.sessionToken, 'test-session');

    FakeServer.routes['/api/me/phone'] = {'ok': true, 'phone': '+966500000001', 'country': 'SA', 'token': 'new-test-session'};
    await t.enterText(find.byType(TextField).last, 'test-only-value');
    await tapText(t, 'تأكيد وتحديث الرقم');
    await settle(t);
    final body = FakeServer.bodies[FakeServer.calls.lastIndexOf('POST /api/me/phone')];
    expect(body, contains('"currentPassword":"test-only-value"'));
    expect(st.sessionToken, 'new-test-session');
    expect(st.userPhone, '+966500000001');
    await close(t, st);
  });

  testWidgets('تغيير الرقم: مشرف بلا كلمة مرور يؤكد برمز يصل لرقمه القديم', (t) async {
    final st = state()..userPhone = '+966500000009';
    FakeServer.routes['/api/auth/otp/send'] = {'phone': '+966500000001', 'resendAfterSec': 5};
    FakeServer.routes['/api/me/phone'] = {'_status': 403, 'code': 'PASSWORD_REQUIRED', 'error': 'Proof required.'};
    FakeServer.routes['/api/auth/me'] = {'user': {'hasPassword': false}};
    await open(t, st, ChangePhonePage(st));
    await t.enterText(find.byType(TextField), '500000001');
    await tapText(t, 'إرسال رمز التأكيد');
    await settle(t);
    await t.enterText(find.byType(TextField).last, '000000');
    await tapText(t, 'تأكيد وتحديث الرقم');
    await settle(t);
    expect(find.text('كلمة المرور الحالية'), findsNothing);
    await tapText(t, 'إرسال رمز إلى رقمك الحالي');
    await settle(t);
    expect(FakeServer.bodies[FakeServer.calls.lastIndexOf('POST /api/auth/otp/send')], contains('+966500000009'));

    FakeServer.routes['/api/me/phone'] = {'ok': true, 'phone': '+966500000001', 'country': 'SA', 'token': 'new-test-session'};
    await t.enterText(find.byType(TextField).last, '111111');
    await tapText(t, 'تأكيد وتحديث الرقم');
    await settle(t);
    final body = FakeServer.bodies[FakeServer.calls.lastIndexOf('POST /api/me/phone')];
    expect(body, contains('"oldPhoneCode":"111111"'));
    expect(body, contains('"code":"000000"'));
    expect(body, isNot(contains('currentPassword')));
    expect(st.sessionToken, 'new-test-session');
    await close(t, st);
  });

  testWidgets('تغيير الاسم: تظهر التكلفة أولاً، والإلغاء لا يرسل شيئاً', (t) async {
    final st = state()..nameChangeCostCoins = 50;
    await open(t, st, EditProfilePage(st));
    await t.enterText(find.byType(TextField).first, 'اسم جديد');
    FakeServer.calls.clear();
    await tapText(t, 'حفظ');
    await settle(t);
    expect(find.text('تغيير الاسم إلى «اسم جديد»'), findsOneWidget);
    await tapText(t, 'ليس الآن');
    await settle(t);
    expect(FakeServer.calls.where((c) => !c.startsWith('GET')), isEmpty);
    await close(t, st);
  });

  testWidgets('المحادثة: الوجه يُدرج في الرسالة، والترس يفتح الخصوصية', (t) async {
    final st = state();
    await open(t, st, ChatThreadPage(st, threadId: 'c0', listing: item, title: longName));
    await t.tap(find.byTooltip('وجوه تعبيرية'));
    await settle(t);
    await t.tap(find.text('😀').first);
    await settle(t);
    expect(t.widget<TextField>(find.byType(TextField).last).controller!.text, contains('😀'));
    await t.tap(find.byTooltip('مسح'));
    await settle(t);
    expect(t.widget<TextField>(find.byType(TextField).last).controller!.text, isEmpty);
    await close(t, st);

    final other = state();
    await open(t, other, ChatsPage(other));
    final gear = find.byTooltip('خصوصية الرسائل والملف');
    // أعلى اليمين في واجهة من اليمين لليسار.
    expect(t.getCenter(gear).dx, greaterThan(206));
    await t.tap(gear);
    await settle(t);
    expect(find.byType(PrivacyPage), findsOneWidget);
    await close(t, other);
  });

  testWidgets('المحادثة: السؤال عن إعلان جديد يُرسل داخل محادثة الشخص نفسه', (t) async {
    final st = state();
    await open(t, st, ChatThreadPage(st, threadId: 'c0', listing: item, title: longName));
    expect(find.text('تسأل عن هذا الإعلان'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'متوفر؟');
    FakeServer.calls.clear();
    await t.tap(find.byTooltip('إرسال'));
    await settle(t);
    expect(FakeServer.calls.where((c) => c.startsWith('POST')), ['POST /api/chats']);
    await close(t, st);
  });

  testWidgets('المحادثة: حذف رسالة غير مقروءة، وحذف المحادثة بعد التأكيد', (t) async {
    final st = state();
    await open(t, st, ChatThreadPage(st, threadId: 'c0', title: longName));
    final own = messages.lastWhere((m) => m['mine'] == true && m['read'] != true && '${m['text']}'.isNotEmpty);
    await t.longPress(find.text('${own['text']}').last);
    await settle(t);
    FakeServer.calls.clear();
    await tapText(t, 'حذف من الطرفين');
    await settle(t);
    expect(FakeServer.calls, contains('DELETE /api/chats/c0/messages/${own['id']}'));
    await t.tap(find.byTooltip('خيارات المحادثة'));
    await settle(t);
    await tapText(t, 'حذف المحادثة');
    await settle(t);
    expect(FakeServer.calls, isNot(contains('DELETE /api/chats/c0')));
    await t.tap(find.widgetWithText(FilledButton, 'حذف'));
    await settle(t);
    expect(FakeServer.calls, contains('DELETE /api/chats/c0'));
    expect(st.chats.where((c) => c.id == 'c0'), isEmpty);
    await close(t, st);
  });

  testWidgets('الشريط السفلي: يختفي عند النزول، ويعود بعد رفع الإصبع بالمدة المحددة ثم يختفي', (t) async {
    FineLook.current = const {'navReturn': 2.0, 'navStay': 3.0};
    addTearDown(() => FineLook.current = const {});
    final st = state()..typography = const TypographySpec(navHideOnScroll: true);
    await open(t, st, MainShell(st));
    t.view.physicalSize = const Size(412, 700);
    await settle(t);
    final nav = find.text('الرسائل');
    expect(nav, findsWidgets);
    final shown = nav.evaluate().length;
    final g = await t.startGesture(const Offset(200, 500));
    for (var i = 0; i < 6; i++) {
      await g.moveBy(const Offset(0, -40));
      await t.pump(const Duration(milliseconds: 40));
    }
    await t.pump(const Duration(milliseconds: 150));
    await t.pump(const Duration(milliseconds: 250));
    expect(nav.evaluate().length, lessThan(shown));
    await t.pump(const Duration(seconds: 5));
    expect(nav.evaluate().length, lessThan(shown), reason: 'الإصبع ما زال على الشاشة');
    await g.up();
    await t.pump(const Duration(milliseconds: 1500));
    expect(nav.evaluate().length, lessThan(shown));
    await t.pump(const Duration(milliseconds: 700));
    await t.pump(const Duration(milliseconds: 150));
    await t.pump(const Duration(milliseconds: 250));
    expect(nav.evaluate().length, shown);
    await t.pump(const Duration(seconds: 3));
    await t.pump(const Duration(milliseconds: 150));
    await t.pump(const Duration(milliseconds: 250));
    expect(nav.evaluate().length, lessThan(shown));
    await close(t, st);
  });

  testWidgets('الشريط السفلي لا يضيع: قائمة قصيرة لا تخفيه، ويعود وحده بلا إعداد، ومع تغيير التبويب', (t) async {
    final st = state()..typography = const TypographySpec(navHideOnScroll: true);
    await open(t, st, MainShell(st));
    t.view.physicalSize = const Size(412, 700);
    await settle(t);
    final bar = find.byType(LuxNavBar);
    Future<void> up() async {
      await t.dragFrom(const Offset(200, 500), const Offset(0, -240));
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 300));
    }

    await up();
    expect(bar, findsNothing);
    await t.pump(const Duration(milliseconds: 1600));
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 300));
    expect(bar, findsOneWidget);
    // العودة التلقائية متوقفة من الإدارة: تبويب آخر يظهره.
    FineLook.current = const {'navReturn': 0.0};
    addTearDown(() => FineLook.current = const {});
    await up();
    await t.pump(const Duration(seconds: 5));
    expect(bar, findsNothing);
    st.tabRequest.value = 'profile';
    await settle(t);
    expect(bar, findsOneWidget);
    st.tabRequest.value = 'home';
    await settle(t);
    // لا إعلانات: لا شيء يُمرَّر، فيبقى الشريط.
    t.view.physicalSize = const Size(412, 2600);
    await settle(t);
    await up();
    expect(bar, findsOneWidget);
    await close(t, st);
  });

  testWidgets('خيارات اختفاء الشريط: أي حركة، ومسافة السحب، والمكان، والطريقة والسرعة', (t) async {
    addTearDown(() => FineLook.current = const {});
    final st = state()..typography = const TypographySpec(navHideOnScroll: true);
    await open(t, st, MainShell(st));
    t.view.physicalSize = const Size(412, 700);
    await settle(t);
    final bar = find.byType(LuxNavBar);
    Future<void> pull(double dy) async {
      await t.dragFrom(const Offset(200, 450), Offset(0, dy));
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> back() async {
      await t.pump(const Duration(seconds: 2));
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
      expect(bar, findsOneWidget);
    }

    FineLook.current = const {'navHideAfter': 60.0};
    await pull(-50);
    expect(bar, findsOneWidget, reason: 'أقل من المسافة المحددة');
    await pull(-240);
    expect(bar, findsNothing);
    await back();
    FineLook.current = const {};
    await pull(120);
    expect(bar, findsOneWidget, reason: 'الصعود لا يخفيه');
    FineLook.current = const {'navHideWhen': 'move'};
    await pull(60);
    expect(bar, findsNothing);
    await back();
    // بلا مدة عودة: توقف الحركة يعيده.
    FineLook.current = const {'navHideWhen': 'move', 'navReturn': 0.0};
    await pull(-100);
    await back();
    // الاختفاء البطيء: ما زال ينزلق بعد نصف ثانية.
    FineLook.current = const {'navHideTime': 2.0, 'navReturn': 0.0};
    await pull(-100);
    expect(bar, findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    await t.pump(const Duration(milliseconds: 100));
    expect(bar, findsNothing);
    await pull(200);
    expect(bar, findsOneWidget);
    // الشفاف يبقى مكانه ولا تتحرك الشاشة.
    for (final way in ['fade', 'shrink', 'dim']) {
      FineLook.current = {'navHideWay': way};
      await pull(-60);
      expect(bar, way == 'dim' ? findsOneWidget : findsNothing, reason: way);
      if (way == 'dim') {
        final o = t.widget<Opacity>(find.ancestor(of: bar, matching: find.byType(Opacity)).first);
        expect(o.opacity, closeTo(0.25, 0.01));
      }
      await back();
    }
    // «الرئيسية فقط»: لا يختفي في غيرها.
    FineLook.current = const {'navHideWhere': 'home'};
    st.tabRequest.value = 'profile';
    await settle(t);
    await pull(-240);
    expect(bar, findsOneWidget);
    await close(t, st);
  });

  testWidgets('إعدادات الدولة من الخادم توقف التطبيق المحظور وتعيده', (t) async {
    final st = state();
    st.applyRemoteConfig({'country': {'iso': 'SA', 'blocked': true, 'message': 'نعود قريباً'}});
    await open(t, st, MainShell(st));
    expect(find.text('نعود قريباً'), findsOneWidget);
    expect(find.text('تسجيل الخروج'), findsOneWidget);
    st.applyRemoteConfig({'country': {'iso': 'SA', 'blocked': false, 'message': ''}});
    await open(t, st, MainShell(st));
    expect(find.text('التطبيق غير متاح في دولتك'), findsNothing);
    await close(t, st);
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
      // شارتا باقات PayPal في lib/main.dart، وليستا من هذه الشاشات.
      issues.removeWhere((i) => i.contains('«الأوفر»') || i.contains('«الأكثر طلباً»'));
      expect(issues, isEmpty, reason: issues.toSet().join('\n'));
    });
  }
}
