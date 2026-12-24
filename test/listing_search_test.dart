import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/ui_text.dart';
import 'package:haraj_saudi_app/features/listing_search.dart';
import 'package:haraj_saudi_app/features/listings_map_page.dart';
import 'package:haraj_saudi_app/features/maps/app_map.dart';
import 'package:haraj_saudi_app/main.dart';
import 'package:flutter_map/flutter_map.dart';

Map<String, dynamic> ad(int i, {double lat = 24.71, double lng = 46.67, String cat = 'cars', bool auction = false}) => {
      'id': 'a$i',
      'title': 'إعلان $i',
      'categoryId': cat,
      'priceSar': 100 + i,
      'isAuction': auction,
      'status': 'active',
      'location': {'lat': lat, 'lng': lng},
      'bumpedAt': DateTime(2026, 12, 1).subtract(Duration(hours: i)).toIso8601String(),
    };

/// خادم مصغّر: 130 إعلاناً، ويسجل كل استعلام.
class FakeApi extends ApiClient {
  FakeApi() : super(baseUrl: 'https://server.test');
  final calls = <Map<String, String>>[];
  bool down = false;
  List<Map<String, dynamic>> all = [for (var i = 0; i < 130; i++) ad(i)];

  @override
  Future<Map<String, dynamic>> get(String path) async {
    final u = Uri.parse(path);
    if (u.path != '/api/listings') return const {};
    if (down) throw const ApiException('لا يوجد اتصال');
    final q = u.queryParameters;
    calls.add(q);
    final hits = [
      for (final l in all)
        if (!q.containsKey('q') || '${l['title']}'.split(' ').last == q['q'])
          if (!q.containsKey('type') || l['isAuction'] == true) l,
    ];
    final from = int.parse(q['offset'] ?? '0');
    return {'total': hits.length, 'listings': hits.skip(from).take(int.parse(q['limit'] ?? '30')).toList()};
  }
}

class TestState extends HarajState {
  final FakeApi fake = FakeApi();
  TestState() {
    paypalBackendUrl = 'https://server.test';
    listings.clear();
    isLoggedIn = true;
    isGuest = true;
  }
  @override
  ApiClient get api => fake;
}

class BlankTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) => MemoryImage(Uint8List.fromList(const [
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0x0D, 0x49, 0x48, 0x44, 0x52, 0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 0x1F, 0x15, 0xC4, 0x89, //
        0, 0, 0, 0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0, 1, 0, 0, 5, 0, 1, 0x0D, 0x0A, 0x2D, 0xB4, 0, 0, 0, 0, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
      ]));
}

void main() {
  test('الرئيسية تُحمّل دفعات بلا تكرار حتى آخر إعلان', () async {
    final st = TestState();
    await st.fetchListings();
    expect(st.filtered, hasLength(60));
    expect(st.resultCount(60), 130);
    await st.loadMore();
    // إعلان جديد في الأعلى يزيح الترتيب: المكرر لا يظهر مرتين.
    st.fake.all.insert(0, ad(999));
    await st.loadMore();
    expect(st.listings.map((l) => l.id).toSet(), hasLength(st.listings.length));
    expect(st.listings.last.id, 'a129');
    expect(st.hasMore, isFalse);
    final n = st.fake.calls.length;
    await st.loadMore();
    expect(st.fake.calls, hasLength(n));
  });

  test('البحث يجد إعلاناً غير محمّل، والكتابة المتتابعة طلب واحد', () async {
    final st = TestState();
    await st.fetchListings();
    st.fake.calls.clear();
    st.setQuery('1');
    st.setQuery('12');
    st.setQuery('125');
    expect(st.searching, isTrue);
    expect(st.filtered, isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(st.fake.calls.single['q'], '125');
    expect(st.filtered.single.id, 'a125');
    expect(st.searching, isFalse);
    // صفحة الإعلان تعرف نتيجة البحث فلا تعدّه محذوفاً.
    expect(st.knownListing('a125'), isNotNull);
    st.clearFilters();
    expect(st.filtered, hasLength(60));
  });

  test('رد متأخر لبحث قديم لا يحل محل الجديد، وعند الانقطاع تبقى مطابقات المحمّل', () async {
    final st = TestState();
    await st.fetchListings();
    st.setQuery('125');
    final old = st.searchNow();
    st.setQuery('3');
    await old;
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(st.filtered.map((l) => l.id), ['a3']);
    st.fake.down = true;
    st.setQuery('إعلان 5');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(st.searchError, 'لا يوجد اتصال');
    expect(st.filtered.map((l) => l.id), contains('a5'));
  });

  test('القريبة مني ترسل موقعاً مقرّباً، والتصفية كلها تصل للخادم', () async {
    final st = TestState()..userLocation = GeoPoint(latitude: 24.713612, longitude: 46.675298);
    st.setCategory('cars');
    st.setFilters('منطقة الرياض', 'الرياض', HarajState.allDistricts, 'جديد', true, true);
    st.setAdvancedFilters(sort: 'nearest', min: 50, max: 900, km: 25);
    await st.searchNow();
    final q = st.fake.calls.last;
    expect(q['lat'], '24.714');
    expect(q['lng'], '46.675');
    expect(q, containsPair('radiusKm', '25.0'));
    expect(q, containsPair('sort', 'nearest'));
    expect(q, containsPair('category', 'cars'));
    expect(q, containsPair('region', 'منطقة الرياض'));
    expect(q, containsPair('verified', '1'));
    expect(q, containsPair('condition', 'جديد'));
    expect(q.containsKey('district'), isFalse);
    expect(q['minPrice'], '50.0');
  });

  test('المزادات تصل ولو كانت أقدم من دفعة الرئيسية', () async {
    final st = TestState();
    st.fake.all.add(ad(500, auction: true));
    await st.fetchListings();
    expect(st.auctionListings, isEmpty);
    await st.fetchAuctions();
    expect(st.auctionListings.single.id, 'a500');
    st.logout();
    expect(st.auctionListings, isEmpty);
  });

  test('الصور المتراكبة تُجمع وتتفرق بالتقريب', () {
    final items = [for (final l in [ad(1), ad(2, lat: 24.711), ad(3, lat: 21.5, lng: 39.1)]) ListingItem.fromJson(l)!];
    expect(groupPins(items, 11, const Size(50, 70)).map((g) => g.items.length), [2, 1]);
    expect(groupPins(items, 18, const Size(50, 70)), hasLength(3));
    expect(groupPins(items, 1, const Size(5000, 5000)), hasLength(1));
  });

  Future<TestState> openMap(WidgetTester tester, {bool near = false, GeoPoint? me}) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    MapConfig.testTiles = BlankTiles.new;
    addTearDown(() => MapConfig.testTiles = null);
    final st = TestState()..userLocation = me;
    final rnd = math.Random(1);
    st.fake.all = [for (var i = 0; i < 130; i++) ad(i, lat: 24.6 + rnd.nextDouble() * 0.2, lng: 46.6 + rnd.nextDouble() * 0.2)];
    await tester.pumpWidget(MaterialApp(
      theme: st.buildTheme(ThemePreset.emerald, Brightness.light),
      home: Directionality(textDirection: TextDirection.rtl, child: ListingsMapPage(st, near: near)),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    tester.takeException(); // صور الشبكة غير متاحة في الاختبار.
    return st;
  }

  testWidgets('الخريطة تطلب المنطقة الظاهرة، والتحريك يطلب من جديد', (tester) async {
    final st = await openMap(tester);
    final box = st.fake.calls.single['bbox']!.split(',').map(double.parse).toList();
    expect(box[0] < box[2] && box[1] < box[3], isTrue);
    expect(st.fake.calls.single, containsPair('located', '1'));
    expect(find.textContaining('(130)'), findsOneWidget);
    expect(find.textContaining('قرّب الخريطة'), findsOneWidget);
    await tester.timedDragFrom(const Offset(200, 420), const Offset(-120, 0), const Duration(milliseconds: 300));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));
    expect(st.fake.calls.length, greaterThan(1));
    expect(st.fake.calls.last['bbox'], isNot(st.fake.calls.first['bbox']));
    // البحث من الخريطة نفسها.
    await tester.enterText(find.byType(ListingSearchField), '7');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 100));
    expect(st.fake.calls.any((c) => c['q'] == '7' && c.containsKey('bbox')), isTrue);
    expect(find.textContaining('(1)'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('«القريبة مني» تفتح بنطاق الإدارة، وتغيير النطاق يطلب من جديد', (tester) async {
    final st = await openMap(tester, near: true, me: GeoPoint(latitude: 24.71, longitude: 46.67));
    expect(st.fake.calls.single, containsPair('radiusKm', '25.0'));
    expect(st.fake.calls.single.containsKey('bbox'), isFalse);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getCenter(find.text('25 كم')).dx, inInclusiveRange(0, 390));
    await tester.ensureVisible(find.text('5 كم'));
    await tester.pump();
    await tester.tap(find.text('5 كم'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(st.fake.calls.last, containsPair('radiusKm', '5.0'));
    st.fake.down = true;
    await tester.ensureVisible(find.text('10 كم'));
    await tester.pump();
    await tester.tap(find.text('10 كم'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('خانة البحث تفرغ عند مسح التصفية من مكان آخر', (tester) async {
    final st = TestState();
    await tester.pumpWidget(MaterialApp(theme: st.buildTheme(ThemePreset.emerald, Brightness.light), home: Scaffold(body: ListingSearchField(st))));
    await tester.enterText(find.byType(TextField), 'سيارة');
    await tester.pump();
    expect(find.byTooltip('مسح البحث'), findsOneWidget);
    st.clearFilters();
    await tester.pump();
    expect(find.text('سيارة'), findsNothing);
    await tester.pump(const Duration(seconds: 1));
  });
}
