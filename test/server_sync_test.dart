import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/local_store.dart';
import 'package:haraj_saudi_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> remote({
  bool maintenance = false,
  bool shipping = true,
  String preset = 'royal',
  String mode = 'dark',
  bool allowUser = true,
}) =>
    {
      'appConfig': {
        'enableAuctions': false,
        'enableRentals': true,
        'enablePayPal': true,
        'enableShipping': shipping,
        'requireKycToBid': false,
        'maintenanceMode': maintenance,
        'maintenanceMessage': 'نعود قريباً',
        'announcement': 'خصم اليوم',
      },
      'appearance': {
        'defaultPreset': preset,
        'defaultMode': mode,
        'allowUserThemeChange': allowUser,
        'backgroundStyle': 'image',
        'backgroundImageUrl': 'https://img.example.com/bg.jpg',
        'glassOpacity': 0.5,
        'blurSigma': 20,
      },
      'content': {
        'categories': [
          {'id': 'cars', 'name': 'سيارات ومركبات', 'icon': 'car', 'active': true, 'order': 1},
          {'id': 'pets', 'name': 'حيوانات', 'icon': 'pets', 'active': true, 'order': 2},
          {'id': 'phones', 'name': 'هواتف', 'icon': 'phone', 'active': false, 'order': 3},
        ],
        'homeBanner': {
          'active': true,
          'badge': 'جديد',
          'title': 'عنوان من الإدارة',
          'imageUrl': 'http://insecure.example.com/x.jpg',
        },
        'supportPhone': '+966500000000',
        'termsUrl': 'https://example.com/terms',
      },
    };

void main() {
  test('admin config drives flags, content and appearance', () {
    final st = HarajState();
    st.applyRemoteConfig(remote());
    expect(st.enableAuctions, isFalse);
    expect(st.announcement, 'خصم اليوم');
    expect(st.categories.map((c) => c.id), ['cars', 'pets']);
    expect(st.categories.first.name, 'سيارات ومركبات');
    expect(st.categories.first.icon, Icons.directions_car_rounded);
    expect(st.homeBannerTitle, 'عنوان من الإدارة');
    expect(st.homeBannerImageUrl, isEmpty, reason: 'only https images are accepted');
    expect(st.themePresetId, 'royal');
    expect(st.themeMode, ThemeMode.dark);
    expect(st.glassOpacity, 0.5);
    expect(st.termsUrl, 'https://example.com/terms');
  });

  test('user theme choice is kept unless the admin locks theming', () {
    final st = HarajState();
    st.setThemePreset('desert');
    st.applyRemoteConfig(remote(preset: 'royal'));
    expect(st.themePresetId, 'desert');
    st.applyRemoteConfig(remote(preset: 'royal', allowUser: false));
    expect(st.themePresetId, 'royal');
    expect(st.allowUserThemeChange, isFalse);
  });

  test('a removed category resets the active filter', () {
    final st = HarajState();
    st.setCategory('furniture');
    st.applyRemoteConfig(remote());
    expect(st.catId, 'all');
  });

  test('disabling shipping blocks new shipping requests', () {
    final st = HarajState()..loginAsGuest();
    st.isGuest = false;
    st.applyRemoteConfig(remote(shipping: false));
    expect(
      () => st.createShippingRequest(
        itemTitle: 'كنب',
        vehicle: VehicleType.dyna,
        dropoff: GeoPoint(latitude: 24.7, longitude: 46.6),
      ),
      throwsA(isA<AppValidationException>()),
    );
  });

  test('server status updates are merged into local requests', () {
    final st = HarajState()..loginAsGuest();
    st.isGuest = false;
    final req = st.createShippingRequest(
      itemTitle: 'ثلاجة',
      vehicle: VehicleType.pickup,
      dropoff: GeoPoint(latitude: 24.7, longitude: 46.6),
    );
    expect(req.synced, isFalse);
    final changed = st.applyRequestUpdate('shipping', {
      'id': req.id,
      'status': 'assigned',
      'driverName': 'أبو فهد',
      'driverPhone': '0550000000',
      'finalCost': 180,
      'adminNote': 'السائق يتواصل معك',
    });
    expect(changed, isTrue);
    expect(req.status, ShippingStatus.assigned);
    expect(req.cost, 180);
    expect(req.synced, isTrue);
    expect(st.applyRequestUpdate('shipping', {'id': req.id, 'status': 'assigned',
      'driverName': 'أبو فهد', 'driverPhone': '0550000000', 'finalCost': 180,
      'adminNote': 'السائق يتواصل معك'}), isFalse);

    final restored = ShippingRequest.fromJson(req.toJson())!;
    expect(restored.driverName, 'أبو فهد');
    expect(restored.finalCost, 180);
    expect(restored.synced, isTrue);
  });

  test('unknown server requests are added (e.g. after reinstall)', () {
    final st = HarajState();
    st.applyRequestUpdate('purchase', {
      'id': 'pr123',
      'listingId': '1',
      'listingTitle': 'لاندكروزر',
      'offerPrice': 250000,
      'location': {'lat': 24.7, 'lng': 46.6},
      'status': 'accepted',
      'createdAt': '2026-12-01T10:00:00.000Z',
    });
    expect(st.purchaseRequests.single.status, PurchaseStatus.accepted);
  });

  test('admin wallet grants are applied exactly once', () {
    final st = HarajState();
    final start = st.goldCoins;
    final txs = [
      {'id': 'g1', 'source': 'admin', 'type': 'ADMIN_GRANT', 'coins': 100, 'reason': 'هدية'},
      {'id': 'g2', 'source': 'admin', 'type': 'ADMIN_DEDUCT', 'coins': 30},
      {'id': 'p1', 'source': 'paypal', 'type': 'PAYPAL', 'coins': 500},
    ];
    expect(st.applyWalletTransactions(txs), 2);
    expect(st.goldCoins, start + 70);
    expect(st.applyWalletTransactions(txs), 0);
    expect(st.goldCoins, start + 70);
  });

  test('no server sync without a verified session', () async {
    final st = HarajState();
    expect(st.canSyncWithServer, isFalse);
    expect(await st.syncUserData(), isFalse);
  });

  test('remote config, theme choice and applied grants survive restart', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalStore();
    await store.init();
    final st = HarajState();
    await st.attachStore(store);
    st.setThemePreset('slate');
    st.applyWalletTransactions([
      {'id': 'g9', 'source': 'admin', 'type': 'ADMIN_GRANT', 'coins': 5},
    ]);
    await st.saveNow();

    final store2 = LocalStore();
    await store2.init();
    final again = HarajState();
    await again.attachStore(store2);
    expect(again.themeChosenByUser, isTrue);
    expect(again.themePresetId, 'slate');
    expect(again.appliedGrantIds, contains('g9'));
  });
}
