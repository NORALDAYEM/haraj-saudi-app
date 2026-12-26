import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/local_store.dart';
import 'package:haraj_saudi_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeLocationService implements LocationService {
  GeoPoint? next;
  LocationFailure? failure;

  @override
  Future<GeoPoint> currentLocation() async {
    final f = failure;
    if (f != null) throw LocationException(f);
    return next!;
  }

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

GeoPoint riyadhHome() => GeoPoint(
      latitude: 24.7136,
      longitude: 46.6753,
      accuracyMeters: 12,
      district: 'حي العليا',
      city: 'الرياض',
      region: 'منطقة الرياض',
    );

class _PayApi extends ApiClient {
  final List<Map<String, dynamic>> sent;
  const _PayApi(this.sent) : super(baseUrl: '', appKey: '');

  @override
  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body) async {
    sent.add(body);
    return {'orderId': 'O1', 'approveUrl': 'https://www.paypal.com/x', 'coins': 50};
  }
}

class _PayState extends HarajState {
  final sent = <Map<String, dynamic>>[];

  @override
  ApiClient get api => _PayApi(sent);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('GeoPoint label, json and distance', () {
    final a = riyadhHome();
    expect(a.label, 'حي العليا، الرياض');
    expect(GeoPoint(latitude: 1, longitude: 2).label, '1.00000, 2.00000');
    final back = GeoPoint.fromJson(a.toJson())!;
    expect(back.latitude, a.latitude);
    expect(back.district, 'حي العليا');
    expect(GeoPoint.fromJson({'lat': 120, 'lng': 0}), isNull);
    final jeddah = GeoPoint(latitude: 21.5433, longitude: 39.1728);
    final km = a.distanceTo(jeddah) / 1000;
    expect(km, inInclusiveRange(840, 860));
    expect(formatDistance(850), '850 م');
    expect(formatDistance(3400), '3.4 كم');
    expect(formatDistance(120000), '120 كم');
  });

  test('shipping pricing and vehicle suggestion', () {
    expect(ShippingPricing.suggestFor('cars'), VehicleType.carCarrier);
    expect(ShippingPricing.suggestFor('furniture'), VehicleType.dyna);
    expect(ShippingPricing.suggestFor('phones'), VehicleType.pickup);
    // ونيت: 80 + 3 × 5 كم (الحد الأدنى) = 95
    expect(ShippingPricing.estimate(vehicle: VehicleType.pickup), 95);
    // دينا: 150 + 4 × 20 + عاملان 200 = 430
    expect(
        ShippingPricing.estimate(
            vehicle: VehicleType.dyna, distanceKm: 20, helpers: 2),
        430);
  });

  test('captureLocation saves the point and reports failures', () async {
    final fake = FakeLocationService()..next = riyadhHome();
    final st = HarajState()..locationService = fake;
    final p = await st.captureLocation();
    expect(st.userLocation, same(p));
    fake.failure = LocationFailure.deniedForever;
    await expectLater(
      st.captureLocation(),
      throwsA(isA<LocationException>()
          .having((e) => e.failure, 'failure', LocationFailure.deniedForever)),
    );
    expect(st.userLocation, same(p));
  });

  test('طلب الدفع يحمل الموقع، ورفض الإذن لا يوقفه', () async {
    final fake = FakeLocationService()..failure = LocationFailure.denied;
    final st = _PayState()..locationService = fake;
    Future<Map<String, dynamic>> pay({bool locate = true}) async {
      await st.createPayPalOrder(50, locate: locate);
      st.clearPendingOrder();
      return st.sent.last;
    }

    expect((await pay()).containsKey('location'), isFalse);
    fake
      ..failure = null
      ..next = riyadhHome();
    expect((await pay(locate: false)).containsKey('location'), isFalse);
    expect((await pay())['location'], {'lat': 24.7136, 'lng': 46.6753});
    // موقع حديث محفوظ يكفي بلا قراءة جديدة.
    fake.failure = LocationFailure.denied;
    expect((await pay())['location'], isNotNull);
    expect(st.paymentInProgress, isFalse);
  });

  test('new listings keep their GPS location and appear in myListings', () {
    final st = HarajState();
    expect(st.myListings, isEmpty);
    expect(
      st.addListing('مكيف سبليت', 'furniture', 900, 'مستعمل', false, false, '',
          location: riyadhHome()),
      isTrue,
    );
    final mine = st.myListings.single;
    expect(mine.district, 'حي العليا');
    expect(mine.gov, 'الرياض');
    expect(mine.location, isNotNull);
    expect(st.isOwnListing(mine), isTrue);
  });

  test('purchase requests validate and can be cancelled', () {
    final st = HarajState();
    final car = st.listings.firstWhere((l) => l.id == '1');
    final sofa = st.listings.firstWhere((l) => l.id == '4');
    final loc = riyadhHome();

    expect(
      () => st.createPurchaseRequest(listing: car, offerPrice: 0, location: loc),
      throwsA(isA<AppValidationException>()),
    );
    expect(
      () => st.createPurchaseRequest(
          listing: sofa, offerPrice: 2000, location: loc),
      throwsA(isA<AppValidationException>()),
      reason: 'cannot request own listing',
    );
    final r = st.createPurchaseRequest(
        listing: car, offerPrice: 280000, location: loc, note: ' جاد ');
    expect(r.note, 'جاد');
    expect(r.status, PurchaseStatus.pending);
    expect(r.location.label, loc.label);
    expect(
      () => st.createPurchaseRequest(
          listing: car, offerPrice: 270000, location: loc),
      throwsA(isA<AppValidationException>()),
      reason: 'duplicate open request',
    );
    st.cancelPurchaseRequest(r.id);
    expect(r.status, PurchaseStatus.cancelled);

    final guest = HarajState()..isGuest = true;
    expect(
      () => guest.createPurchaseRequest(
          listing: car, offerPrice: 1, location: loc),
      throwsA(isA<AppValidationException>()),
    );
  });

  test('shipping requests compute distance from the listing location', () {
    final st = HarajState();
    final car = st.listings.firstWhere((l) => l.id == '1');
    final req = st.createShippingRequest(
      itemTitle: car.title,
      vehicle: VehicleType.carCarrier,
      dropoff: riyadhHome(),
      listing: car,
      helpers: 1,
    );
    expect(req.pickup, isNotNull);
    expect(req.distanceKm, greaterThan(5));
    expect(
      req.estimatedCost,
      ShippingPricing.estimate(
          vehicle: VehicleType.carCarrier,
          distanceKm: req.distanceKm,
          helpers: 1),
    );
    expect(ShippingRequest.fromJson(req.toJson())!.vehicle,
        VehicleType.carCarrier);
    st.cancelShippingRequest(req.id);
    expect(req.isOpen, isFalse);
  });

  test('profile photo, location and requests survive an app restart', () async {
    SharedPreferences.setMockInitialValues({});
    final store1 = LocalStore();
    await store1.init();
    final st1 = HarajState();
    await st1.attachStore(store1);
    st1.setAvatarPath('/data/avatar.jpg');
    final car = st1.listings.firstWhere((l) => l.id == '1');
    st1.createPurchaseRequest(
        listing: car, offerPrice: 280000, location: riyadhHome());
    st1.createShippingRequest(
        itemTitle: 'كنب', vehicle: VehicleType.dyna, dropoff: riyadhHome());
    st1.addListing('دراجة', 'furniture', 500, 'جديد', false, false, '',
        location: riyadhHome());
    st1.setThemeMode(ThemeMode.dark);
    await st1.saveNow();

    final store2 = LocalStore();
    await store2.init();
    final st2 = HarajState();
    await st2.attachStore(store2);
    expect(st2.avatarPath, '/data/avatar.jpg');
    expect(st2.userLocation?.label, 'حي العليا، الرياض');
    expect(st2.purchaseRequests.single.listingId, '1');
    expect(st2.shippingRequests.single.vehicle, VehicleType.dyna);
    expect(st2.myListings.single.title, 'دراجة');
    expect(st2.themeMode, ThemeMode.dark);
    st1.dispose();
    st2.dispose();
  });
}
