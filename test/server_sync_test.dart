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
        'minPhotos': 5,
        'maxPhotos': 12,
        'videoMode': 'optional',
        'maxVideoMB': 30,
        'maxVideoSeconds': 45,
        'passwordLogin': false,
        'kycEnabled': true,
        'kycDocumentPhoto': 'optional',
        'kycSelfieVideo': 'required',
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
    expect(st.minPhotos, 5);
    expect(st.maxPhotos, 12);
    expect(st.videoMode, 'optional');
    expect(st.maxVideoMB, 30);
    expect(st.maxVideoSeconds, 45);
  });

  test('admin controls password login and KYC attachments', () {
    final st = HarajState();
    expect(st.passwordLogin, isTrue);
    expect(st.kycDocumentPhoto, 'required');
    st.applyRemoteConfig(remote());
    expect(st.passwordLogin, isFalse);
    expect(st.kycEnabled, isTrue);
    expect(st.kycDocumentPhoto, 'optional');
    expect(st.kycSelfieVideo, 'required');
    // بدون جلسة حقيقية لا تُطلب كلمة مرور.
    expect(st.mustSetPassword, isFalse);
    st.startPasswordReset();
    expect(st.passwordResetPending, isTrue);
    st.cancelPasswordReset();
    expect(st.passwordResetPending, isFalse);
  });

  test('chat threads split into ongoing and previous', () {
    final now = DateTime.now().toUtc();
    final ongoing = ChatThread.fromJson({
      'id': 'C1', 'listingId': 'L1', 'listingTitle': 'كنب', 'otherName': 'سعد',
      'updatedAt': now.toIso8601String(), 'listingActive': true, 'listingStatus': 'active',
    })!;
    final sold = ChatThread.fromJson({
      'id': 'C2', 'listingId': 'L2', 'listingTitle': 'جوال', 'otherName': 'نورة',
      'updatedAt': now.toIso8601String(), 'listingActive': false, 'listingStatus': 'sold',
    })!;
    final stale = ChatThread.fromJson({
      'id': 'C3', 'listingId': 'L3', 'listingTitle': 'سيارة', 'otherName': 'فهد',
      'updatedAt': now.subtract(const Duration(days: 45)).toIso8601String(), 'listingActive': true,
    })!;
    expect(ongoing.isOngoing, isTrue);
    expect(sold.isOngoing, isFalse);
    expect(stale.isOngoing, isFalse);
  });

  test('listing photos and video survive the round trip', () {
    final l = ListingItem.fromJson({
      'id': 'L9', 'title': 'شقة', 'categoryId': 'rentals', 'priceSar': 3000,
      'images': ['https://a/1.jpg', 'https://a/2.jpg', 'http://insecure/3.jpg'],
      'videoUrl': 'https://a/v.mp4',
    })!;
    expect(l.allImages, ['https://a/1.jpg', 'https://a/2.jpg']);
    expect(l.videoUrl, 'https://a/v.mp4');
    expect(ListingItem.fromJson(l.toJson())!.gallery.length, 2);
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

  test('the server wallet is the source of truth for coins', () {
    final st = HarajState();
    st.applyWallet({
      'balance': 120,
      'transactions': [
        {'id': 'w', 'source': 'system', 'type': 'WELCOME', 'coins': 50, 'recordedAt': '2026-12-01T10:00:00Z'},
        {'id': 'g1', 'source': 'admin', 'type': 'ADMIN_GRANT', 'coins': 100, 'reason': 'هدية', 'recordedAt': '2026-12-02T10:00:00Z'},
        {'id': 's1', 'source': 'app', 'type': 'SPEND', 'coins': 30, 'reason': 'نشر إعلان', 'recordedAt': '2026-12-03T10:00:00Z'},
      ],
    });
    expect(st.goldCoins, 120);
    expect(st.coinGrants.length, 3);
    expect(st.coinGrants.first.amount, -30, reason: 'newest first, spending is negative');
    expect(st.coinGrants.last.reason, 'هدية الترحيب');
  });

  test('no server sync without a verified session', () async {
    final st = HarajState();
    expect(st.liveMode, isFalse);
    expect(st.canSyncWithServer, isFalse);
    expect(await st.syncUserData(), isFalse);
    expect(await st.fetchListings(), isFalse);
  });

  test('demo mode keeps working without a server', () async {
    final st = HarajState()..goldCoins = 100;
    final l = await st.publishListing(
      title: 'دراجة هوائية',
      categoryId: 'furniture',
      priceSar: 300,
      condition: 'مستعمل',
      location: GeoPoint(latitude: 24.7, longitude: 46.6),
    );
    expect(l.createdByMe, isTrue);
    expect(st.myListings, contains(l));
    await st.bumpMyListing(l);
    await st.markSold(l);
    expect(st.listings.where((x) => x.id == l.id), isEmpty);
    expect(() => st.placeBidOn(l, 10), throwsA(isA<AppValidationException>()));
  });

  test('server listings parse auctions and ownership', () {
    final l = ListingItem.fromJson({
      'id': 'L1',
      'title': 'ساعة',
      'categoryId': 'auctions',
      'priceSar': 1000,
      'seller': 'خالد',
      'sellerId': 'u1',
      'mine': true,
      'isAuction': true,
      'status': 'active',
      'views': 7,
      'auction': {
        'startPrice': 1000,
        'minIncrement': 50,
        'endsAt': DateTime.now().add(const Duration(hours: 1)).toUtc().toIso8601String(),
        'currentBid': 1200,
        'bidCount': 3,
        'open': true,
      },
    })!;
    expect(l.createdByMe, isTrue);
    expect(l.auction!.minimumNextBid, 1250);
    expect(l.displayPrice, 1200);
    expect(l.auction!.isRunning, isTrue);
    final back = ListingItem.fromJson(l.toJson())!;
    expect(back.auction!.bidCount, 3);
    expect(back.sellerId, 'u1');
  });

  test('remote config and theme choice survive restart', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalStore();
    await store.init();
    final st = HarajState();
    await st.attachStore(store);
    st.setThemePreset('slate');
    await st.saveNow();

    final store2 = LocalStore();
    await store2.init();
    final again = HarajState();
    await again.attachStore(store2);
    expect(again.themeChosenByUser, isTrue);
    expect(again.themePresetId, 'slate');
  });
}
