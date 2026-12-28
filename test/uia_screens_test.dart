import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/fine_look.dart';
import 'package:haraj_saudi_app/core/remote_control.dart';
import 'package:haraj_saudi_app/features/shared/uia_widgets.dart';
import 'package:haraj_saudi_app/features/address_picker.dart';
import 'package:haraj_saudi_app/features/business/debts_page.dart';
import 'package:haraj_saudi_app/features/business/finance_page.dart';
import 'package:haraj_saudi_app/features/business/order_alerts.dart';
import 'package:haraj_saudi_app/features/cart.dart';
import 'package:haraj_saudi_app/features/support_page.dart';
import 'package:haraj_saudi_app/features/business/order_board.dart';
import 'package:haraj_saudi_app/features/business/order_screens_page.dart';
import 'package:haraj_saudi_app/features/business/store_books.dart';
import 'package:haraj_saudi_app/features/business/store_manager.dart';
import 'package:haraj_saudi_app/features/menu.dart';
import 'package:haraj_saudi_app/features/business/business_pages.dart';
import 'package:haraj_saudi_app/features/business/partner_state.dart';
import 'package:haraj_saudi_app/features/jobs/cv_pages.dart';
import 'package:haraj_saudi_app/features/jobs_page.dart';
import 'package:haraj_saudi_app/features/listings_map_page.dart';
import 'package:haraj_saudi_app/features/location_gate.dart';
import 'package:haraj_saudi_app/features/maps/app_map.dart';
import 'package:haraj_saudi_app/features/requests_pages.dart';
import 'package:haraj_saudi_app/features/shared/vehicle_plate.dart';
import 'package:haraj_saudi_app/features/rides/parcel_widgets.dart';
import 'package:haraj_saudi_app/features/rides/ride_request_page.dart';
import 'package:haraj_saudi_app/features/rides/uber_ride_page.dart';
import 'package:haraj_saudi_app/features/track_page.dart';
import 'package:haraj_saudi_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'uia_harness.dart';

const longName = 'عبدالرحمن بن عبدالعزيز الشمري القحطاني';
const longTitle = 'طقم كنب تركي فاخر سبعة قطع مع طاولات خدمة بحالة ممتازة جداً';
const longText = 'خبرة سنتين في المبيعات الميدانية ولدي رخصة قيادة سارية، ومستعد للعمل في الفترتين وعطلة نهاية الأسبوع. ';
const photo = 'https://img.test/1.jpg';
String ago(int min) => DateTime.now().subtract(Duration(minutes: min)).toUtc().toIso8601String();

final here = GeoPoint(latitude: 24.7136, longitude: 46.6753, accuracyMeters: 12, district: 'حي الملك عبدالله', city: 'الرياض', region: 'منطقة الرياض');
final there = GeoPoint(latitude: 24.8, longitude: 46.72, district: 'حي المصيف الشمالي', city: 'الرياض', region: 'منطقة الرياض');

Map<String, Object?> listing(String id) => {
      'id': id,
      'title': longTitle,
      'categoryId': 'furniture',
      'priceSar': 1285000,
      'condition': 'مستعمل نظيف',
      'region': 'المنطقة الشرقية',
      'gov': 'حفر الباطن',
      'district': 'حي المصيف الشمالي',
      'seller': longName,
      'sellerId': 'u2',
      'imageUrl': photo,
      'section': 'غرف نوم',
      'description': longText,
      'location': there.toJson(),
    };

Map<String, Object?> quote(String v, String label, num price) => {
      'vehicle': v,
      'label': label,
      'hint': 'حتى 7 ركاب مع حقائب، سيارة حديثة ومكيفة',
      'price': price,
      'minPrice': price * 0.8,
      'maxPrice': price * 1.2,
      'distanceKm': 128.4,
      'measured': true,
      'driversOnline': v == 'pickup' ? 0 : 14,
      'breakdown': {'perKm': 2.5, 'helperFee': 50},
    };

const parcel = {
  'contents': 'مستندات أصلية وساعة يد ثمينة داخل علبة مغلفة بعناية، تُسلَّم باليد فقط',
  'category': 'documents',
  'categoryLabel': 'مستندات وأوراق رسمية',
  'size': 'medium',
  'sizeLabel': 'متوسط (صندوق أحذية)',
  'fragile': true,
  'value': 12500,
  'recipientName': longName,
  'recipientPhone': '+966500000000',
  'photos': [photo, photo],
};

Map<String, Object?> track(String status, {String service = 'parcel'}) => {
      'status': status,
      'service': service,
      'driverId': status == 'pending' ? null : 'd1',
      'driverName': longName,
      'driverPhone': '+966500000000',
      'driverRating': {'avg': 4.9, 'count': 1280},
      'rated': true,
      'myRating': {'stars': 4},
      'cancelable': status != 'delivered',
      'vehicleLabel': 'مشاوير: عائلي',
      'vehicle': {'plate': 'أ ب ج 1234', 'color': 'أبيض لؤلؤي', 'model': 'هيونداي ستاريا 2024'},
      'pickup': {'lat': 24.7136, 'lng': 46.6753},
      'dropoff': {'lat': 24.8, 'lng': 46.72},
      'driver': status == 'pending' ? null : {'lat': 24.72, 'lng': 46.68, 'heading': 40},
      'stale': true,
      'remainingKm': 12.4,
      'etaMinutes': 18,
      'offers': status == 'pending'
          ? [
              {'driverId': 'd1', 'driverName': longName, 'price': 1285}
            ]
          : [],
      'price': 1285,
      'parcel': service == 'parcel' ? parcel : null,
      'pickupCode': '4821',
      'deliveryCode': '9037',
      'pickupPhotos': [photo],
      'dispatch': {'mode': 'sequential', 'position': 2, 'total': 9},
    };

Map<String, Object?> job(String id, {String kind = 'offer', bool mine = false, String status = 'active', bool applied = false}) => {
      'id': id,
      'kind': kind,
      'title': 'مندوب مبيعات ميداني للمنطقة الشرقية مع سيارة وعمولات شهرية',
      'company': 'شركة الأفق الجديد للتجارة والمقاولات المحدودة',
      'description': longText * 4,
      'category': 'sales',
      'categoryLabel': 'مبيعات وتسويق',
      'type': 'full',
      'typeLabel': 'دوام كامل',
      'experience': 'mid',
      'experienceLabel': '3 إلى 5 سنوات',
      'city': 'الهفوف والمبرز',
      'salaryMin': 12000,
      'salaryMax': 185000,
      'featured': id == 'j1',
      'status': status,
      'mine': mine,
      'contactPhone': '+966500000000',
      'createdAt': ago(4000),
      'views': 12850,
      'applicants': 128,
      'requirements': [longText, 'إجادة الحاسب'],
      'benefits': ['تأمين طبي شامل للعائلة', longText],
      'employer': {'id': 'u2', 'name': longName, 'verified': true},
      if (applied) 'applied': {'status': 'shortlisted', 'statusLabel': 'في القائمة المختصرة'},
      if (kind == 'seeker') 'cv': cv('c1'),
    };

Map<String, Object?> cv(String id) => {
      'id': id,
      'userId': 'u2',
      'title': 'سيرة المبيعات والتسويق الميداني',
      'fullName': longName,
      'headline': 'مدير مبيعات إقليمي وخبير تطوير أعمال',
      'summary': longText * 3,
      'category': 'sales',
      'categoryLabel': 'مبيعات وتسويق',
      'experience': 'senior',
      'experienceLabel': 'أكثر من 5 سنوات',
      'years': 12,
      'city': 'الهفوف والمبرز',
      'nationality': 'سعودي',
      'expectedSalary': 18500,
      'skills': ['التفاوض وإدارة العملاء الرئيسيين', 'إكسل متقدم', 'قيادة الفرق', 'خدمة العملاء'],
      'languages': ['العربية', 'الإنجليزية'],
      'education': [
        {'degree': 'بكالوريوس إدارة أعمال تخصص تسويق', 'school': 'جامعة الملك فهد للبترول والمعادن', 'year': '2014'}
      ],
      'jobsHistory': [
        {'title': 'مشرف مبيعات', 'company': 'شركة الأفق الجديد للتجارة', 'from': '2018', 'to': 'حالياً', 'description': longText}
      ],
      'fileUrl': 'https://files.test/cv.pdf',
      'isDefault': id == 'c1',
      'public': id == 'c1',
      'verified': true,
      'phone': '+966500000000',
    };

Map<String, Object?> driverJob(String id, String status, {bool withParcel = false, bool offered = false}) => {
      'id': id,
      'status': status,
      'service': withParcel ? 'parcel' : 'transport',
      'itemTitle': longTitle,
      'estimatedCost': 1285,
      'priceMin': 1000,
      'priceMax': 1500,
      'pickup': {'lat': 24.7, 'lng': 46.6, 'district': 'حي الملك عبدالله', 'city': 'الرياض'},
      'dropoff': {'lat': 24.8, 'lng': 46.7},
      'dropoffLabel': 'حي المصيف الشمالي، شارع الأمير تركي بن عبدالعزيز الأول، الرياض',
      'distanceKm': 128.4,
      'fromMeKm': 12.7,
      'schedule': 'now',
      'helpers': 2,
      'note': longText,
      'customerName': longName,
      'customerPhone': status == 'pending' ? '' : '+966500000000',
      'needsCode': withParcel,
      'parcel': withParcel ? parcel : null,
      'photos': [photo, photo],
      if (offered) 'offeredToMe': true,
      if (offered) 'offerExpiresAt': DateTime.now().add(const Duration(minutes: 5)).toUtc().toIso8601String(),
      if (id == 'b') 'myOffer': {'price': 1400},
    };

Map<String, Object?> partner(String status, String type) => {
      'userId': 'u1',
      'status': status,
      'type': type,
      'typeLabel': type == 'driver' ? 'سائق توصيل ومشاوير' : 'معرض أثاث ومفروشات',
      'businessName': 'مؤسسة الأفق الجديد للتجارة والنقل',
      'city': 'الهفوف والمبرز',
      'description': longText,
      'note': 'صورة الرخصة غير واضحة، يرجى إعادة رفعها',
      'online': type == 'driver',
      'completedJobs': 128,
      'sections': ['كنب', 'غرف نوم كلاسيكية', 'طاولات طعام'],
      'vehicle': {'kind': 'carCarrier', 'plate': 'أ ب ج 1234', 'model': 'إيسوزو 2022', 'color': 'أبيض'},
    };

Map<String, Object> routes() => {
      // إعلانات متفرقة ومتراكبة، والعدد الكلي أكبر من المعروض.
      '/api/listings': {
        'total': 340,
        'listings': [
          for (final (i, (lat, lng)) in const [(24.75, 46.62), (24.752, 46.622), (24.69, 46.76), (24.80, 46.70), (24.66, 46.60), (24.72, 46.68)].indexed)
            {...listing('m$i'), 'priceSar': [1285000, 950, 73000, 240, 18500, 4200][i], 'location': {'lat': lat, 'lng': lng}},
        ],
      },
      '/api/rides/quotes': {
        'quotes': [quote('comfort', 'مشاوير: مريح', 1285), quote('pickup', 'ونيت', 185), quote('dyna', 'دينا مغلقة كبيرة', 2450)]
      },
      '/api/geo': {
        'regions': {
          'منطقة الرياض': {
            'الرياض': ['حي الملك عبدالله', 'حي المصيف الشمالي'],
          },
        }
      },
      '/api/requests/shipping/p/track': track('pending', service: 'ride'),
      '/api/requests/shipping/a/track': track('assigned'),
      '/api/requests/shipping/h/track': {...track('assigned'), 'deliveryCode': '', 'pickupWith': 'me', 'deliveryWith': 'other'},
      '/api/requests/shipping/r/track': {...track('onTheWay', service: 'ride'), 'pickupWith': 'me', 'deliveryWith': 'me'},
      '/api/requests/cart': {
        'mine': [cartOrder('o1', 'pending'), boardOrder(12, 'accepted', extra: {'mode': 'delivery', 'shippingId': 'a', 'readyAt': DateTime(2027, 1, 1, 13, 40).toIso8601String(), 'delivery': {'status': 'onTheWay', 'code': '9037', 'driverName': 'خالد السبيعي', 'driverPhone': '+966500000009', 'vehicleLabel': 'دباب', 'km': 4}}), boardOrder(11, 'rejected', extra: {'reason': 'نفدت كمية صنف في الطلب'})],
        'incoming': [cartOrder('o3', 'pending'), cartOrder('o4', 'accepted', phone: '+966500000000')],
      },
      '/api/requests/incoming': {
        'requests': [
          for (final r in const [('pickup', 'assigned', '4821'), ('delivery', 'onTheWay', '9037')])
            {'id': 'i${r.$1}', 'trackable': true, 'role': r.$1, 'status': r.$2, 'code': r.$3, 'service': 'transport', 'itemTitle': longTitle, 'senderName': longName, 'driverName': longName, 'driverPhone': '+966500000000', 'plate': 'أ ب ج 1234'}
        ]
      },
      '/api/requests/shipping/d/track': track('delivered'),
      '/api/requests/shipping/c/track': track('cancelled', service: 'ride'),
      '/api/requests/shipping/e/track': {'_status': 500, 'error': 'تعذر تحميل حالة الطلب.', 'code': 'X'},
      '/api/jobs': {
        'jobs': [job('j1'), job('j2', applied: true), job('j3', status: 'closed')],
        'total': 128,
        'hasMore': true,
      },
      '/api/jobs/j1': {'job': job('j1')},
      '/api/jobs/m1': {'job': job('m1', mine: true)},
      '/api/jobs/s1': {'job': job('s1', kind: 'seeker')},
      '/api/me/jobs': {
        'jobs': [job('j1', mine: true), job('j3', mine: true, status: 'expired')]
      },
      '/api/me/applications': {
        'applications': [
          {'id': 'a1', 'status': 'new', 'statusLabel': 'قيد المراجعة', 'job': job('j2')},
          {'id': 'a2', 'status': 'rejected', 'statusLabel': 'مرفوض'},
        ]
      },
      '/api/jobs/m1/applications': {
        'applications': [
          for (final s in const [('new', 'جديد'), ('shortlisted', 'في القائمة المختصرة')])
            {
              'id': 'a${s.$1}',
              'status': s.$1,
              'statusLabel': s.$2,
              'experienceLabel': 'أكثر من 5 سنوات',
              'createdAt': ago(300),
              'message': longText * 2,
              'applicant': {'id': 'u3', 'name': longName, 'phone': '+966500000000'},
              'cv': cv('c1'),
              'cvUrl': 'https://files.test/cv.pdf',
            }
        ]
      },
      '/api/me/cvs': {
        'cvs': [cv('c1'), cv('c2')],
        'max': 5
      },
      '/api/candidates': {
        'candidates': [cv('c1'), cv('c2')],
        'total': 64,
        'hasMore': true
      },
      '/api/candidates/c1': {'candidate': cv('c1')},
      '/api/partner/types': {
        'types': {
          for (final t in const [
            ('driver', 'سائق توصيل ومشاوير'),
            ('car_showroom', 'معرض سيارات'),
            ('furniture_showroom', 'معرض أثاث ومفروشات'),
            ('real_estate', 'مكتب عقاري'),
            ('hotel', 'فندق أو شقق فندقية'),
          ])
            t.$1: {
              'label': t.$2,
              'docs': {'license': 'صورة رخصة القيادة سارية المفعول', 'id': 'الهوية الوطنية أو الإقامة'}
            }
        }
      },
      '/api/partner/me': {
        'partner': partner('rejected', 'driver'),
        'balance': 12850,
        'config': {'partnerUpgradeCostCoins': 150}
      },
      '/api/partner/jobs': {
        'available': [driverJob('a', 'pending', offered: false), driverJob('b', 'pending', withParcel: true)],
        'mine': [driverJob('m', 'assigned', withParcel: true), driverJob('n', 'onTheWay'), driverJob('o', 'delivered'), driverJob('x', 'cancelled')],
        'dues': 128.5,
        'maxDues': 200,
        'duesBlocked': true,
        'commissionPercent': 15,
        'balance': 12850,
      },
      '/api/partner/dues': {
        'due': 128.5,
        'settled': 40,
        'commissionPercent': 15,
        'items': [
          {'type': 'fee', 'amount': 19.5, 'cost': 130, 'at': ago(500)},
          {'type': 'settle', 'amount': 40, 'at': ago(900)},
        ]
      },
      '/api/business/u1': storeView(owner: true),
      '/api/support/tickets': {'tickets': [
        {'id': 'T1', 'number': 1204, 'subject': 'مطعم البيت الشامي', 'categoryLabel': 'الطلبات', 'status': 'open', 'ref': {'kind': 'cart', 'id': 'o1', 'title': 'مطعم البيت الشامي'}},
        {'id': 'T2', 'number': 1190, 'subject': longTitle, 'categoryLabel': 'الإعلانات', 'status': 'closed', 'ref': {'kind': 'listing', 'id': 'l1', 'title': longTitle}},
        {'id': 'T3', 'number': 1188, 'subject': 'لم يصل رصيد الشحن', 'status': 'waiting'},
      ]},
      '/api/support/ticket': {'ticket': {'id': 'T1', 'status': 'open', 'agentName': 'سارة', 'categoryLabel': 'الطلبات', 'ref': {'kind': 'cart', 'id': 'o1', 'title': 'مطعم البيت الشامي'}, 'messages': [{'id': 'm1', 'from': 'user', 'text': 'الطلب ناقص علبة عصير', 'at': ago(4)}, {'id': 'm2', 'from': 'agent', 'text': 'راجعنا الطلب مع المطعم، وسيعيد لك قيمتها.', 'at': ago(2)}]}},
      '/api/screen': boardView(),
      '/api/screen/items': {'items': [{'id': 'l1', 'title': 'شاورما عربي دجاج', 'active': true, 'stock': 12}, {'id': 'l2', 'title': 'عصير برتقال طازج', 'active': false, 'stock': null}]},
      '/api/business/u1/books': booksView,
      '/api/business/u1/debts': debtsView,
      '/api/me/debts': debtsView,
      '/api/me/finance': financeView,
      '/api/invoices/INV-2026-000001': {'invoice': invoiceOf(1, left: 500)},
      '/api/business/u1/board': boardView(device: false),
      '/api/business/u1/screens': {
        'max': 5,
        'screens': [
          {'id': 's1', 'name': 'المطبخ', 'perms': ['reply', 'progress'], 'active': true, 'linked': true, 'lastSeenAt': ago(2)},
          {'id': 's2', 'name': 'الكاشير', 'perms': ['reply', 'progress', 'pause', 'history', 'contact'], 'active': true},
          {'id': 's3', 'name': 'شاشة قديمة', 'perms': ['progress'], 'active': true, 'stopped': true},
        ],
        'permLabels': {
          'reply': {'label': 'قبول الطلبات', 'help': 'قبول الطلب الجديد أو الاعتذار عنه'},
          'progress': {'label': 'تحديث الحالة', 'help': 'الطلب جاهز، وسُلّم الطلب'},
          'pause': {'label': 'إيقاف الاستقبال', 'help': 'إيقاف استقبال الطلبات مؤقتاً وإعادته'},
          'history': {'label': 'طلبات اليوم', 'help': 'الطلبات المكتملة خلال آخر 24 ساعة'},
          'contact': {'label': 'بيانات العميل', 'help': 'رقم جوال العميل وعنوانه بعد قبول الطلب'},
        },
      },
      'POST /api/business/u1/screens/s2/code': {'code': '40718253', 'minutes': 15},
      '/api/business/shop9': storeView(owner: false),
      '/api/stores/u1': {
        'listings': [listing('l1'), listing('l2'), listing('l3')]
      },
    };

Map<String, Object?> boardOrder(int no, String status, {Map<String, Object?> extra = const {}}) => {
      'id': 'b$no', 'no': no, 'userId': 'u7', 'userName': longName, 'sellerId': 'u1', 'mode': no.isEven ? 'pickup' : 'delivery', 'status': status, 'total': 61.5, 'deliveryFee': 12,
      'phone': status == 'pending' ? '' : '+966500000007', 'address': status == 'pending' ? '' : 'حي العليا، عمارة 12 شقة 4', 'location': {'lat': 24.7, 'lng': 46.6, 'city': 'الرياض'},
      'note': no.isOdd ? 'بدون بصل، والثومية على جنب' : '', 'createdAt': ago(no),
      'items': [
        {'listingId': 'a', 'title': 'شاورما عربي دجاج', 'price': 28.0, 'qty': 2, 'options': [{'id': 'o', 'name': 'كبير', 'price': 6}, {'id': 'o4', 'name': 'حمص', 'price': 7.5}]},
        {'listingId': 'b', 'title': 'عصير برتقال طازج', 'price': 5.5, 'qty': 1},
      ],
      ...extra,
    };

Widget sellPage(HarajState st) {
  final m = StoreManager(st, 'u1');
  m.load();
  return InstantSalePage(m: m);
}

Map<String, Object> boardView({bool device = true}) => {
      'store': {'name': 'مطعم البيت الشامي', 'phone': '+966500000000'},
      'perms': ['reply', 'progress', 'pause', 'history', 'contact', if (device) 'stock'],
      if (device) 'screen': {'id': 'os1', 'name': 'المطبخ'},
      'closed': false,
      'state': {'open': true, 'until': '23:30'},
      'orders': [
        boardOrder(41, 'pending'),
        boardOrder(42, 'pending'),
        boardOrder(38, 'accepted', extra: {'readyAt': DateTime.now().add(const Duration(minutes: 11)).toUtc().toIso8601String()}),
        boardOrder(37, 'ready', extra: {'delivery': {'status': 'assigned', 'code': '4821', 'driverName': 'خالد السبيعي', 'driverPhone': '+966500000009', 'vehicleLabel': 'دباب'}}),
        boardOrder(36, 'ready'),
      ],
      'done': [boardOrder(35, 'delivered'), boardOrder(34, 'rejected')],
    };

final booksView = {
  'items': [
    {'id': 'l1', 'title': 'شاورما عربي دجاج', 'imageUrl': '', 'price': 17.5, 'stock': 2, 'sold': 148, 'soldTotal': 128450.75, 'cost': 14, 'margin': 57.14, 'profit': 12850.5},
    {'id': 'l2', 'title': longTitle, 'imageUrl': '', 'price': 9.5, 'stock': null, 'sold': 61, 'soldTotal': 579.5, 'cost': 12, 'margin': -20.8, 'profit': -152.5},
    {'id': 'l3', 'title': 'ماء', 'imageUrl': '', 'price': 1, 'stock': 0, 'sold': 0, 'soldTotal': 0},
  ],
  'summary': {'revenue': 129030.25, 'sold': 209, 'left': 2, 'out': 1, 'low': 1, 'debts': 1840.5, 'profit': 12698, 'uncosted': 12, 'stockCost': 28},
  'sales': [
    {'id': 's1', 'at': '2026-12-28T10:00:00.000Z', 'by': {'name': longName}, 'items': [{'title': 'شاورما عربي دجاج', 'qty': 2}, {'title': 'عصير برتقال طازج', 'qty': 1}], 'total': 44.5, 'paid': 10, 'credit': true, 'paymentLabel': 'نقداً عند الاستلام', 'customerName': 'سالم المطيري', 'status': 'done'},
    {'id': 's2', 'at': '2026-12-28T09:00:00.000Z', 'by': {'name': 'هند'}, 'items': [{'title': 'ماء', 'qty': 3}], 'total': 3, 'paid': 3, 'credit': false, 'paymentLabel': 'نقداً عند الاستلام', 'status': 'returned'},
  ],
};
Map<String, Object?> invoiceOf(int n, {double left = 0, String status = 'issued'}) => {
      'id': 'INV-2026-${'$n'.padLeft(6, '0')}', 'kind': 'sale', 'at': '2026-12-28T10:00:00.000Z', 'status': status, 'sellerId': 'u1', 'sellerName': 'مطعم البيت الشامي', 'buyerName': n.isOdd ? longName : '',
      'items': [
        {'listingId': 'l1', 'title': 'شاورما عربي دجاج', 'qty': 12, 'price': 17.5, 'total': 210, 'options': ['حجم كبير', 'زيادة ثوم']},
        {'listingId': 'l2', 'title': 'طقم كنب تركي فاخر سبعة قطع مع طاولات خدمة بحالة ممتازة جداً', 'qty': 1, 'price': 1890.5, 'total': 1890.5},
      ],
      'subtotal': 2100.5, 'discount': 100.5, 'delivery': 0, 'total': 2000, 'paid': 2000 - left, 'left': left, 'paymentLabel': 'نقداً عند الاستلام', 'dueAt': left > 0 ? '2027-01-15' : '', 'paidAt': left > 0 ? '' : '2026-12-28T10:00:00.000Z',
    };
final financeView = {
  'name': 'مطعم البيت الشامي',
  'summary': {'sales': 128450.75, 'purchases': 940, 'received': 126610.25, 'spent': 940, 'owedToMe': 1840.5, 'iOwe': 730.5, 'units': 209, 'returned': 45},
  'sold': [for (var i = 1; i < 40; i++) invoiceOf(i, left: i == 1 ? 500 : 0, status: i == 2 ? 'returned' : 'issued')],
  'bought': [invoiceOf(90)],
  'items': [{'id': 'l1', 'title': 'شاورما عربي دجاج', 'qty': 148, 'total': 2590}],
  'debts': [
    {'id': 'a', 'side': 'mine', 'name': 'سالم المطيري', 'type': 'debt', 'amount': 500, 'at': '2026-12-20T10:00:00.000Z', 'dueAt': '2027-01-15', 'left': 500, 'paidAt': '', 'invoiceNo': 'INV-2026-000001'},
    {'id': 'b', 'side': 'owed', 'name': 'بقالة الحي', 'type': 'payment', 'amount': 90, 'at': '2026-12-22T10:00:00.000Z'},
  ],
};
final debtsView = {
  'owingTotal': 730.5,
  'owing': [
    {'id': 'w1', 'name': longName, 'link': 'pending', 'balance': 120, 'entries': [
      {'id': 'x1', 'at': '2026-12-28T10:00:00.000Z', 'type': 'debt', 'amount': 120, 'status': 'done', 'saleId': 's', 'items': 'أرز بسمتي ×2، زيت ×1'},
    ]},
    {'id': 'w2', 'name': 'بقالة الحي', 'link': 'accepted', 'balance': 730.5, 'entries': [
      {'id': 'x2', 'at': '2026-12-28T10:00:00.000Z', 'type': 'payment', 'amount': 50, 'status': 'pending', 'mine': true},
      {'id': 'x3', 'at': '2026-12-20T10:00:00.000Z', 'type': 'debt', 'amount': 730.5, 'status': 'done', 'note': 'بضاعة'},
    ]},
  ],
  'total': 1840.5,
  'customers': [
    {'id': 'd1', 'name': 'سالم المطيري', 'phone': '+966500000008', 'link': 'accepted', 'waiting': 2, 'balance': 1840.5, 'entries': [
      {'id': 'e3', 'at': '2026-12-28T11:00:00.000Z', 'type': 'payment', 'amount': 300, 'status': 'pending', 'fromDebtor': true, 'by': {'name': 'سالم'}},
      {'id': 'e4', 'at': '2026-12-28T10:30:00.000Z', 'type': 'debt', 'amount': 90, 'dispute': {'note': 'لم آخذ هذا الصنف'}, 'by': {'name': 'هند'}},
      {'id': 'e2', 'at': '2026-12-28T10:00:00.000Z', 'type': 'payment', 'amount': 200, 'note': 'دفع عند الاستلام', 'by': {'name': 'هند'}},
      {'id': 'e1', 'at': '2026-12-20T10:00:00.000Z', 'type': 'debt', 'amount': 2040.5, 'saleId': 's1', 'by': {'name': longName}},
    ]},
    {'id': 'd2', 'name': longName, 'phone': '+966500000009', 'link': 'pending', 'balance': -15, 'entries': []},
    {'id': 'd3', 'name': 'هند', 'phone': '', 'balance': 0, 'entries': []},
  ],
};

Map<String, dynamic> storeView({required bool owner}) => {
      'store': {'ownerId': owner ? 'u1' : 'shop9', 'name': 'مطعم البيت الشامي', 'typeLabel': 'مطعم'},
      'owner': owner,
      'staffOn': true,
      'perms': owner ? ['items', 'prices', 'sections', 'orders', 'remove', 'sales', 'debts'] : ['items', 'orders'],
      'sections': [
        {'name': 'شاورما', 'imageUrl': ''},
        {'name': 'مشروبات', 'imageUrl': ''},
      ],
      'items': [
        {...listing('l1'), 'title': 'شاورما عربي دجاج', 'priceSar': 22, 'section': 'شاورما', 'menu': menuJson, 'stock': 4, 'sale': {'price': 17.5, 'percent': 20}, 'itemSale': {'price': 17.5, 'until': '2027-02-01T20:59:00.000Z'}},
        {...listing('l2'), 'title': 'عصير برتقال طازج', 'priceSar': 9.5, 'section': 'مشروبات', 'status': 'paused'},
      ],
      if (owner) 'costs': {'l1': {'cost': 14, 'margin': 57.14, 'auto': false}, 'l2': {'cost': 7.6, 'margin': 25, 'auto': true}},
      'delivery': !owner,
      'closed': false,
      'hours': [for (var i = 0; i < 7; i++) i == 5 ? null : {'from': '12:00', 'to': '01:30'}],
      'sale': {'percent': 10},
      'state': {'open': false, 'text': 'المتجر مغلق الآن، ويفتح غداً الساعة 12:00.'},
      'pending': 3,
      'itemCost': 10,
      'location': {'lat': 24.7, 'lng': 46.7, 'city': 'الرياض', 'district': 'العليا'},
      'staff': [
        if (owner) ...[
          {'id': 'sf1', 'name': 'سالم المطيري', 'job': 'كاشير', 'phone': '+966500000008', 'perms': ['items', 'orders'], 'status': 'active'},
          {'id': 'sf2', 'name': 'هند', 'job': 'مشرفة فرع', 'phone': '+966500000009', 'perms': ['items', 'prices', 'sections', 'orders'], 'status': 'invited'},
        ],
      ],
      'permLabels': {
        'items': {'label': 'الأصناف', 'help': 'إضافة صنف وتعديل اسمه وصوره ومكوناته وتوفره'},
        'prices': {'label': 'الأسعار', 'help': 'أسعار الأصناف والإضافات'},
        'sections': {'label': 'الأقسام', 'help': 'إضافة أقسام المتجر وترتيبها وصورها'},
        'orders': {'label': 'الطلبات', 'help': 'قبول الطلبات وتحديث حالتها'},
        'remove': {'label': 'الحذف', 'help': 'حذف صنف نهائياً'},
      },
      'limits': {'groups': 8, 'options': 20, 'sections': 20, 'staff': 10, 'photos': 1},
    };

const menuJson = {
  'ingredients': ['دجاج', 'خبز صاج', 'ثومية', 'مخلل'],
  'groups': [
    {'id': 'g1', 'name': 'الحجم', 'min': 1, 'max': 1, 'options': [
      {'id': 'o1', 'name': 'وسط', 'price': 0, 'active': true},
      {'id': 'o2', 'name': 'كبير', 'price': 6, 'active': true},
    ]},
    {'id': 'g2', 'name': 'المقبلات', 'min': 0, 'max': 2, 'options': [
      {'id': 'o3', 'name': 'بطاطس', 'price': 5, 'active': true},
      {'id': 'o4', 'name': 'حمص', 'price': 7.5, 'active': true},
      {'id': 'o5', 'name': 'سلطة', 'price': 4, 'active': false},
    ]},
  ],
};

final menuItem = ListingItem.fromJson({...listing('l1'), 'title': 'شاورما عربي دجاج', 'priceSar': 22, 'menu': menuJson})!;

HarajState liveState() {
  final st = HarajState()
    ..paypalBackendUrl = 'https://server.test'
    ..isGuest = false
    ..phoneVerified = true
    ..verifiedUserId = 'u1'
    ..sessionToken = 'fake-test-session'
    ..userName = 'سارة العتيبي'
    ..userPhone = '+966500000000'
    ..goldCoins = 12850
    ..userLocation = here;
  st.listings
    ..clear()
    ..addAll([ListingItem.fromJson(listing('l1'))!, ListingItem.fromJson(listing('l2'))!]);
  st.purchaseRequests.add(PurchaseRequest.fromJson({
    'id': 'p1',
    'listingId': 'l1',
    'listingTitle': longTitle,
    'sellerName': longName,
    'imageUrl': photo,
    'listedPrice': 1285000,
    'offerPrice': 1250000,
    'note': longText,
    'adminNote': 'تم التواصل مع البائع',
    'location': here.toJson(),
    'shippingRequestId': 's1',
    'status': 'sent',
    'synced': true,
    'createdAt': ago(3000),
  })!);
  for (final s in const ['pending', 'delivered', 'cancelled']) {
    st.shippingRequests.add(ShippingRequest(
      id: 's-$s',
      listingId: null,
      itemTitle: longTitle,
      vehicle: VehicleType.dyna,
      pickup: here,
      pickupLabel: here.fullLabel,
      dropoff: there,
      distanceKm: 128.4,
      estimatedCost: 12850,
      schedule: ShippingSchedule.now,
      helpers: 2,
      note: longText,
      contactPhone: '+966500000000',
      status: ShippingStatus.values.byName(s),
      driverName: longName,
      driverPhone: '+966500000000',
      adminNote: 'سيتواصل معك السائق خلال ساعة',
      synced: true,
    ));
  }
  return st;
}

/// يعرض نافذة سفلية بمجرد الضغط على الزر الوحيد في الصفحة.
Widget opener(void Function(BuildContext c) open) =>
    Scaffold(body: Builder(builder: (c) => Center(child: FilledButton(onPressed: () => open(c), child: const Text('فتح')))));

Future<void> tapText(WidgetTester t, String text) async {
  final f = find.text(text, skipOffstage: false).first;
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 400));
  await t.tap(f);
}

/// بلاطات خريطة فارغة بلا شبكة.
class _NoTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) => MemoryImage(TileProvider.transparentImage);
}

Map<String, Object?> cartOrder(String id, String status, {String phone = '', String mode = 'delivery'}) => {
      'id': id, 'userId': 'u1', 'userName': longName, 'sellerId': 's', 'sellerName': longTitle, 'phone': phone, 'mode': mode, 'address': 'عمارة 12 شقة 4 الدور الثالث', 'note': longText, 'status': status, 'total': 86.5,
      'location': {'lat': 24.7, 'lng': 46.6, 'city': 'الرياض'}, 'createdAt': DateTime.now().toIso8601String(),
      'items': [{'listingId': 'a', 'title': longTitle, 'imageUrl': 'https://img.test/1.jpg', 'price': 37.0, 'qty': 2}, {'listingId': 'b', 'title': 'عصير', 'price': 12.5, 'qty': 1}],
    };

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    HttpOverrides.global = FakeServer();
    FakeServer.photo = File('assets/design/sofa.jpg').readAsBytesSync();
    await loadUiFonts();
    MapConfig.testTiles = _NoTiles.new;
    // إضافات الجهاز (الصوت) غير موجودة في الاختبار.
    for (final c in const ['xyz.luan/audioplayers.global', 'xyz.luan/audioplayers.global/events', 'xyz.luan/audioplayers']) {
      binding.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(c), (_) async => null);
    }
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FakeServer.routes = routes();
    FakeServer.calls.clear();
  });

  PartnerState ps(HarajState st, String type) => PartnerState(st)
    ..partner = partner('approved', type)
    ..types = (routes()['/api/partner/types'] as Map)['types'] as Map<String, dynamic>
    ..loaded = true;

  Future<void> Function(WidgetTester) tab(String label) => (t) => tapText(t, label);
  Future<void> open(WidgetTester t) => t.tap(find.text('فتح'));


  final screens = <String, (Widget Function(HarajState), Future<void> Function(WidgetTester)?, double)>{
    'ride_empty': ((st) => UberRidePage(st), null, 760),
    'ride_quote': ((st) => UberRidePage(st), null, 760),
    'parcel_details': ((st) => ParcelDetailsPage(st: st, initial: parcel), null, 1700),
    'transport': ((st) => RideRequestPage(st, listing: st.listings.first), null, 1900),
    'ride_chooser': ((st) => opener((c) => showRideChooser(c, st)), open, 760),
    'map_picker': ((st) => MapPointPickerPage(st: st, initial: here, title: 'موقع الاستلام'), null, 760),
    'handover': ((st) => opener((c) => showHandoverSheet(c, st, pickup: false, onSubmit: (_) async {})), open, 760),
    'handover_receipt': (
      (st) => opener((c) => showHandoverSheet(c, st, pickup: true, photos: false, cart: const {'goods': 61.5, 'receiptMode': 'required'}, onSubmit: (_) async {})),
      (t) async {
        await open(t);
        await settle(t);
        await t.enterText(find.byType(TextField).last, '75');
        await t.pump();
      },
      760
    ),
    'handover_photos': ((st) => opener((c) => showHandoverSheet(c, st, pickup: true, code: false, onSubmit: (_) async {})), open, 760),
    'codes_one': (
      (st) => Scaffold(body: ListView(padding: const EdgeInsets.all(16), children: const [
            HandoverCodesCard(pickupCode: '', deliveryCode: '7981', recipientName: '', recipientPhone: '', status: 'assigned'),
            SizedBox(height: 16),
            HandoverCodesCard(pickupCode: '4821', deliveryCode: '7981', recipientName: '', recipientPhone: '', status: 'assigned'),
          ])),
      null,
      760
    ),
    'handover_ride': ((st) => opener((c) => showHandoverSheet(c, st, pickup: true, ride: true, onSubmit: (_) async {})), open, 760),
    'track_shared': ((st) => TrackShipmentPage(st, requestId: 'h', title: longTitle), null, 2600),
    'track_ride': ((st) => TrackShipmentPage(st, requestId: 'r', title: longTitle), null, 2200),
    'track_pending': ((st) => TrackShipmentPage(st, requestId: 'p', title: longTitle), null, 1500),
    'track_assigned': ((st) => TrackShipmentPage(st, requestId: 'a', title: longTitle), null, 2600),
    'track_delivered': ((st) => TrackShipmentPage(st, requestId: 'd', title: longTitle), null, 2200),
    'track_cancelled': ((st) => TrackShipmentPage(st, requestId: 'c', title: longTitle), null, 1000),
    'track_error': ((st) => TrackShipmentPage(st, requestId: 'e', title: longTitle), null, 760),
    'purchases': (PurchaseRequestsPage.new, null, 760),
    for (final tab in ['cart', 'incoming'])
      'orders_$tab': (
        (st) {
          return PurchaseRequestsPage(st, tab: tab);
        },
        null,
        900
      ),
    for (final (kind, iso) in const [('sedan', 'SA'), ('motorcycle', 'SA'), ('dyna', 'SA'), ('sedan', 'AE'), ('sedan', 'EG'), ('sedan', 'SD'), ('motorcycle', 'SD')])
      'plate_${kind}_$iso': (
        (st) => Scaffold(body: Center(child: VehiclePlate(plate: iso == 'SD' ? '7 خ 10346' : 'أ ب ح 1234', iso: iso, kind: kind))),
        null,
        500
      ),
    'orders_all': ((st) => PurchaseRequestsPage(st, tab: 'all'), null, 3300),
    'shipping': ((st) => PurchaseRequestsPage(st, tab: 'shipping'), null, 3300),
    'purchase_sheet': ((st) => opener((c) => showPurchaseRequestSheet(c, st, st.listings.first)), open, 1300),
    'my_listings_empty': (MyListingsPage.new, null, 760),
    'location_gate': ((st) => opener((c) => requireLocation(c, st, reason: longText)), open, 760),
    'address': ((st) => opener((c) => showAddressPicker(c, st)), open, 760),
    'listings_map': (ListingsMapPage.new, null, 760),
    'map_buttons': ((st) {
      FineLook.current = FineLook.parse(const {'mapBtnRadius': 14, 'mapBtnSide': 'start', 'mapBtnBg': '#0E7490', 'mapBtnInk': '#FFFFFF', 'mapTint': 'soft', 'mapBtnGap': 6});
      addTearDown(() => FineLook.current = const {});
      return ListingsMapPage(st..control = RemoteControl.fromJson({'layouts': {'map.buttons': [{'id': 'zoom', 'visible': true}, {'id': 'me', 'visible': true}]}}));
    }, null, 760),
    'jobs_filter': (JobsPage.new, (t) async {
      await t.tap(find.byTooltip('تصفية الوظائف'));
      await t.pump(const Duration(milliseconds: 600));
      await t.pump(const Duration(milliseconds: 600));
    }, 1100),
    'jobs_strip': ((st) {
      FineLook.current = const {'jobPicks': 'strip'};
      addTearDown(() => FineLook.current = const {});
      return JobsPage(st);
    }, null, 900),
    'listings_map_near': ((st) => ListingsMapPage(st, near: true), null, 760),
    'jobs': (JobsPage.new, null, 1500),
    'jobs_candidates': (JobsPage.new, tab('السير الذاتية'), 1100),
    'job_detail': ((st) => JobDetailPage(st, jobId: 'j1'), null, 1700),
    'job_mine': ((st) => JobDetailPage(st, jobId: 'm1'), null, 1700),
    'job_seeker': ((st) => JobDetailPage(st, jobId: 's1'), null, 1800),
    'job_editor': ((st) => JobEditorPage(st, job: job('m1', mine: true)), null, 2100),
    'seeker_editor': ((st) => JobEditorPage(st, kind: 'seeker'), null, 1600),
    'my_jobs': (MyJobsPage.new, null, 900),
    'my_apps': (MyJobsPage.new, tab('طلبات تقديمي (2)'), 760),
    'my_cvs': ((st) => CvLibraryPage(st), null, 1000),
    'applicants': ((st) => ApplicantsPage(st, jobId: 'm1', title: longTitle), null, 1400),
    'cv_editor': ((st) => CvEditorPage(st, cv: cv('c1')), null, 3300),
    'cv_pick': ((st) => opener((c) => pickCvForApply(c, st)), open, 760),
    'candidate': ((st) => CandidateDetailPage(st, id: 'c1'), null, 1500),
    'partner_apply': ((st) => BusinessModePage(st), (t) => tapText(t, 'سائق توصيل ومشاوير'), 1700),
    'driver_jobs': ((st) => DriverHome(st: st, ps: ps(st, 'driver')), null, 2300),
    'driver_trips': ((st) => DriverHome(st: st, ps: ps(st, 'driver')), tab('رحلاتي'), 3400),
    'driver_receipt': (
      (st) {
        final job = {
          ...driverJob('n', 'onTheWay'),
          'service': 'delivery', 'itemTitle': 'مطعم البيت الشامي: شاورما عربي ×2', 'needsCode': true, 'needsPhotos': false, 'photos': [], 'helpers': 0, 'note': '',
          'cart': {'sellerName': 'مطعم البيت الشامي', 'goods': 61.5, 'collect': 79.5, 'receiptMode': 'optional', 'receipt': {'amount': 61.5, 'photos': [photo]}},
        };
        FakeServer.routes['/api/partner/jobs'] = {'ok': true, 'available': [], 'mine': [job]};
        return DriverHome(st: st, ps: ps(st, 'driver'));
      },
      tab('رحلاتي'),
      1100
    ),
    'driver_wallet': ((st) => DriverHome(st: st, ps: ps(st, 'driver')), tab('المحفظة'), 760),
    'driver_account': ((st) => DriverHome(st: st, ps: ps(st, 'driver')), tab('حسابي'), 900),
    'incoming_job': (
      (st) => IncomingJobPage(st, ps: ps(st, 'driver'), job: driverJob('a', 'pending', offered: true)),
      null,
      900
    ),
    'incoming_delivery': (
      (st) => IncomingJobPage(st, ps: ps(st, 'driver'), job: {
            ...driverJob('a', 'pending', offered: true),
            'service': 'delivery', 'estimatedCost': 18, 'priceMin': 18, 'priceMax': 18, 'helpers': 0, 'note': '',
            'cart': {'sellerName': 'مطعم البيت الشامي', 'goods': 61.5, 'collect': 79.5},
          }),
      null,
      900
    ),
    'incoming_order': ((st) => IncomingOrderPage(st, orders: [CartOrder.fromJson({...boardOrder(41, 'pending'), 'sellerName': 'مطعم البيت الشامي'})!]), null, 900),
    'alert_settings': ((st) => opener((c) => showAlertSettings(c, event: 'jobIn')), open, 760),
    'counter_price': ((st) => opener((c) => pickCounterPrice(c, driverJob('a', 'pending'))), open, 760),
    'manage_items': ((st) => StoreManagerPage(st, ownerId: 'u1'), null, 900),
    'manage_hours': ((st) => StoreManagerPage(st, ownerId: 'u1'), (t) => tapText(t, 'العمل والعروض'), 1700),
    'store_sales': ((st) => StoreManagerPage(st, ownerId: 'u1'), (t) => tapText(t, 'المبيعات والمخزون'), 1900),
    'finance': ((st) => FinancePage(st), null, 1500),
    'finance_debts': (
      (st) => FinancePage(st),
      (t) async {
        await t.pumpAndSettle();
        await t.ensureVisible(find.text('حركات الديون'));
        await tapText(t, 'حركات الديون');
      },
      900
    ),
    'debts_owing': (
      (st) => DebtsPage(st),
      (t) async {
        await t.pumpAndSettle();
        await t.tap(find.text('بقالة الحي'));
      },
      1200
    ),
    'store_debts': (
      (st) => StoreManagerPage(st, ownerId: 'u1'),
      (t) async {
        await tapText(t, 'المديونيات');
        await t.pumpAndSettle();
        await t.tap(find.text('سالم المطيري'));
      },
      1200
    ),
    'store_debt_add': (
      (st) => StoreManagerPage(st, ownerId: 'u1'),
      (t) async {
        await tapText(t, 'المديونيات');
        await t.pumpAndSettle();
        await tapText(t, 'تسجيل دين');
      },
      900
    ),
    'store_sell': (sellPage, (t) => t.tap(find.byTooltip('إضافة إلى البيع').last), 900),
    'store_pay': (
      sellPage,
      (t) async {
        await t.tap(find.byTooltip('إضافة إلى البيع').last);
        await t.pumpAndSettle();
        await t.tap(find.textContaining('متابعة'));
        await t.pumpAndSettle();
        await t.tap(find.text('على الحساب'));
      },
      1300
    ),
    'support_tickets': (SupportTicketsPage.new, null, 760),
    'support_order': ((st) => SupportChatPage(st, refKind: 'cart', refId: 'o1', title: 'مطعم البيت الشامي'), null, 760),
    'manage_sections': ((st) => StoreManagerPage(st, ownerId: 'u1'), (t) => tapText(t, 'الأقسام'), 900),
    'manage_staff': ((st) => StoreManagerPage(st, ownerId: 'u1'), (t) => tapText(t, 'الموظفون'), 1000),
    'manage_as_staff': ((st) => StoreManagerPage(st, ownerId: 'shop9'), null, 900),
    'staff_add': (
      (st) => StoreManagerPage(st, ownerId: 'u1'),
      (t) async {
        await tapText(t, 'الموظفون');
        await t.pumpAndSettle();
        await tapText(t, 'إضافة موظف');
      },
      1000
    ),
    'item_edit': ((st) => StoreManagerPage(st, ownerId: 'u1'), (t) => tapText(t, 'شاورما عربي دجاج'), 1900),
    'item_add': ((st) => StoreManagerPage(st, ownerId: 'u1'), (t) => tapText(t, 'إضافة صنف'), 1500),
    'board': ((st) => OrderBoardPage(st, ownerId: 'u1'), null, 1100),
    'board_ready': ((st) => OrderBoardPage.device(st, token: 't'), (t) => tapText(t, 'جاهز'), 1300),
    'board_settings': ((st) => OrderBoardPage.device(st, token: 't'), (t) => t.tap(find.byTooltip('ضبط الشاشة')), 1500),
    'board_accept': ((st) => OrderBoardPage.device(st, token: 't'), (t) => tapText(t, 'قبول'), 900),
    'board_decline': ((st) => OrderBoardPage.device(st, token: 't'), (t) => tapText(t, 'اعتذار'), 900),
    'board_link': (ScreenLinkPage.new, null, 800),
    'screens': ((st) => OrderScreensPage(st, ownerId: 'u1'), null, 1000),
    'screens_code': ((st) => OrderScreensPage(st, ownerId: 'u1'), (t) async => t.tap(find.text('رمز التفعيل').at(1)), 900),
    'screens_add': ((st) => OrderScreensPage(st, ownerId: 'u1'), (t) => tapText(t, 'إضافة شاشة'), 1100),
    'menu_pick': ((st) => opener((c) => pickMenuOptions(c, menuItem)), open, 900),
    'menu_view': ((st) => Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: MenuCardView(menuItem.menu!))), null, 760),
    'store_work': (
      (st) {
        st.storeWork = {
          'jobs': [{'id': 'sf1', 'ownerId': 'shop9', 'name': 'مطعم البيت الشامي', 'job': 'كاشير'}],
          'invites': [{'id': 'sf2', 'ownerId': 'shop8', 'name': 'معرض الأناقة للأثاث'}],
        };
        return Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: StoreWorkCard(st)));
      },
      null,
      760
    ),
    'store': ((st) => BusinessHome(st: st, ps: ps(st, 'furniture_showroom')), null, 1200),
    'store_edit': ((st) => BusinessHome(st: st, ps: ps(st, 'furniture_showroom')), (t) => t.tap(find.byTooltip('تعديل المتجر')), 1000),
  };

  final only = Platform.environment['UI_ONLY'] ?? '';
  final all = Platform.environment['UI_CASES'] != 'one';
  for (final e in screens.entries) {
    if (only.isNotEmpty && !RegExp(only).hasMatch(e.key)) continue;
    testWidgets('بلا تداخل: ${e.key}', (tester) async {
      final issues = <String>[];
      for (final c in [if (e.key.startsWith('board')) const UiCase(1280, 1, 'Tajawal'), ...(all ? uiCases : [uiCases[2]]), if (all) const UiCase(360, 1, 'Tajawal', dark: true)]) {
        if (e.key == 'ride_quote') {
          SharedPreferences.setMockInitialValues({});
          await tester.runAsync(() => saveRecentDestination(there));
        }
        final st = liveState();
        // تُنشأ مرة واحدة: بعض الصفحات تستقبل حالة خارجية لا يصح تبديلها عند إعادة البناء.
        final page = e.value.$1(st);
        issues.addAll(await checkScreen(
          tester,
          st,
          c,
          e.key,
          () => page,
          act: (t) async {
            try {
              await (e.key == 'ride_quote' ? tapText(t, there.label) : e.value.$2?.call(t));
            } catch (x) {
              issues.add('$c تعذرت الخطوة: ${x.toString().split('\n').first}');
            }
          },
          height: e.value.$3,
        ));
      }
      expect(issues, isEmpty, reason: issues.join('\n'));
    }, timeout: const Timeout(Duration(minutes: 4)));
  }

  testWidgets('طلبيات أنا طرف فيها: يظهر رمزي في صفحة الطلبات، والمشوار يكتمل بالرمز بلا صور', (tester) async {
    tester.view.physicalSize = const Size(412, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final st = liveState();
    HandoverProof? sent;
    await tester.pumpWidget(MaterialApp(theme: st.buildTheme(ThemePreset.emerald, Brightness.light), home: PurchaseRequestsPage(st, tab: 'shipping')));
    await settle(tester);
    expect(find.text('4821'), findsOneWidget);
    await tester.pumpWidget(MaterialApp(
        theme: st.buildTheme(ThemePreset.emerald, Brightness.light),
        home: opener((c) => showHandoverSheet(c, st, pickup: true, ride: true, onSubmit: (p) async => sent = p))));
    await tester.tap(find.text('فتح'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), '٤٨٢١');
    await settle(tester);
    await tester.tap(find.text('بدء المشوار').last);
    await settle(tester);
    expect(sent?.code, '4821');
    // خطوة بلا رمز: مربع الرمز الآخر وحده.
    await tester.pumpWidget(MaterialApp(theme: st.buildTheme(ThemePreset.emerald, Brightness.light), home: const Scaffold(body: HandoverCodesCard(pickupCode: '', deliveryCode: '7981', recipientName: '', recipientPhone: '', status: 'assigned'))));
    expect(find.text('رمز الاستلام'), findsNothing);
    expect(find.text('7981'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('فاتورة المتجر: المبلغ يصل مع رمز الاستلام', (tester) async {
    tester.view.physicalSize = const Size(412, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final st = liveState();
    HandoverProof? sent;
    await tester.pumpWidget(MaterialApp(
        theme: st.buildTheme(ThemePreset.emerald, Brightness.light),
        home: opener((c) => showHandoverSheet(c, st, pickup: true, photos: false, cart: const {'goods': 60, 'receiptMode': 'optional'}, onSubmit: (p) async => sent = p))));
    await tester.tap(find.text('فتح'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, '4821');
    await tester.enterText(find.byType(TextField).last, '٦٠٫٥');
    await settle(tester);
    expect(find.textContaining('مختلف عن قيمة الطلب'), findsOneWidget);
    await tester.tap(find.text('تأكيد الاستلام والانطلاق'));
    await settle(tester);
    expect(sent?.receipt?['amount'], 60.5);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('تعديل الوظيفة: ضغطتان ترسلان طلباً واحداً، والفشل لا يغلق الصفحة', (tester) async {
    tester.view.physicalSize = const Size(412, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FakeServer.routes['PATCH /api/jobs/m1'] = {'_status': 500, 'error': 'تعذر الحفظ الآن.', 'code': 'X'};
    final st = liveState();
    await tester.pumpWidget(MaterialApp(
      theme: st.buildTheme(ThemePreset.emerald, Brightness.light),
      home: JobEditorPage(st, job: job('m1', mine: true)),
    ));
    await settle(tester);
    await tester.tap(find.text('حفظ'));
    await tester.tap(find.text('حفظ'));
    await settle(tester);
    expect(FakeServer.calls.where((c) => c == 'PATCH /api/jobs/m1'), hasLength(1));
    expect(find.byType(JobEditorPage), findsOneWidget);
    expect(find.text('تم حفظ التعديلات'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('طلب النقل: إعادة تأكيد النقطة نفسها تُبقي السعر والزر', (tester) async {
    tester.view.physicalSize = const Size(412, 1900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final st = liveState();
    await tester.pumpWidget(MaterialApp(
      theme: st.buildTheme(ThemePreset.emerald, Brightness.light),
      home: RideRequestPage(st, listing: st.listings.first),
    ));
    await settle(tester);
    Future<void> choose(Finder row, GeoPoint point) async {
      await tester.tap(row);
      await settle(tester);
      Navigator.pop(tester.element(find.byType(MapPointPickerPage)), point);
      await settle(tester);
    }

    bool enabled() => tester.widget<BusyButton>(find.byType(BusyButton).last).onPressed != null;
    final rows = find.ancestor(of: find.byType(RouteDot), matching: find.byType(InkWell));
    await choose(rows.first, here);
    await choose(rows.last, there);
    expect(enabled(), isTrue);
    await choose(rows.first, here);
    expect(enabled(), isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
