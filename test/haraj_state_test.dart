import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/main.dart';

void main() {
  test('location filter is optional and matches the selected district', () {
    final state = HarajState();
    expect(state.filtered.length, 5);
    state.setFilters('منطقة الرياض', 'الرياض', 'حي الملقا', 'الكل', false, true);
    expect(state.filtered.map((a) => a.id), unorderedEquals(['1', '4']));
    state.clearFilters();
    expect(state.filtered.length, 5);
  });

  test('disabled rentals and auctions are excluded', () {
    final state = HarajState();
    state.setConfig(auc: false, rent: false);
    expect(state.filtered.map((a) => a.id), unorderedEquals(['4', '5']));
  });

  test('featured listing requires sufficient coins', () {
    final state = HarajState()..goldCoins = 0;
    final count = state.listings.length;
    expect(state.addListing('إعلان', 'furniture', 100, 'جديد', false, true, ''), isFalse);
    expect(state.listings.length, count);
  });

  test('updatePricingRules updates costs and affects addListing', () {
    final state = HarajState()..goldCoins = 50;
    state.updatePricingRules(
      standardAdCost: 10,
      featuredAdCost: 30,
      auctionFee: 5,
      adDays: 45,
      featuredDays: 14,
    );
    expect(state.standardAdCostCoins, 10);
    expect(state.featuredAdCostCoins, 30);
    expect(state.featureCost, 30);
    expect(state.auctionEntryFeeCoins, 5);
    expect(state.adDurationDays, 45);
    expect(state.featuredDurationDays, 14);

    final initialCount = state.listings.length;
    expect(state.addListing('إعلان عادي', 'furniture', 150, 'جديد', false, false, ''), isTrue);
    expect(state.goldCoins, 40);
    expect(state.listings.length, initialCount + 1);

    expect(state.addListing('إعلان مميز', 'furniture', 300, 'جديد', false, true, ''), isTrue);
    expect(state.goldCoins, 10);
    expect(state.listings.length, initialCount + 2);

    expect(state.addListing('إعلان مميز غير كاف', 'furniture', 300, 'جديد', false, true, ''), isFalse);
    expect(state.goldCoins, 10);
    expect(state.listings.length, initialCount + 2);
  });

  test('updateCoinPackage updates package fields by index', () {
    final state = HarajState();
    state.updateCoinPackage(0, 120, 49.5, ' عرض خاص ');
    expect(state.packages[0].coins, 120);
    expect(state.packages[0].priceSar, 49.5);
    expect(state.packages[0].badge, 'عرض خاص');
    expect(state.packages[0].title, 'باقة 120 عملة');
  });

  test('grantCoinsToUser updates goldCoins and records coinGrants', () {
    final state = HarajState();
    final initialCoins = state.goldCoins;
    state.grantCoinsToUser(
      recipient: 'المستخدم الحالي',
      amount: 25,
      reason: 'مكافأة',
    );
    expect(state.goldCoins, initialCoins + 25);
    expect(state.coinGrants.length, 1);
    expect(state.coinGrants.first.recipient, 'المستخدم الحالي');
    expect(state.coinGrants.first.amount, 25);
    expect(state.coinGrants.first.reason, 'مكافأة');

    state.grantCoinsToUser(
      recipient: 'مستخدم آخر',
      amount: 15,
      reason: '',
    );
    expect(state.goldCoins, initialCoins + 25);
    expect(state.coinGrants.length, 2);
    expect(state.coinGrants.first.recipient, 'مستخدم آخر');
    expect(state.coinGrants.first.amount, 15);
    expect(state.coinGrants.first.reason, 'منحة من الإدارة');
  });

  test('registerOrGetUser avoids duplicate uniqueIp entries', () {
    final state = HarajState();
    final user1 = state.registerOrGetUser(name: 'سعد', phone: '+966500000001', initialCoins: 10);
    final user1Again = state.registerOrGetUser(name: 'سعد', phone: '+966500000001');
    final user2 = state.registerOrGetUser(name: 'خالد', phone: '+966500000002', initialCoins: 20);

    expect(user1Again.uniqueIp, user1.uniqueIp);
    expect(user2.uniqueIp, isNot(equals(user1.uniqueIp)));
    expect(state.usersDb.length, 2);
  });

  test('theme preset and mode are bound to state', () {
    final state = HarajState();
    expect(state.themePreset.id, 'emerald');
    state.setThemePreset('royal');
    expect(state.themePreset.id, 'royal');
    state.setThemePreset('unknown-id');
    expect(state.themePreset.id, 'emerald');
    state.setThemeMode(ThemeMode.dark);
    expect(state.themeMode, ThemeMode.dark);
  });

  test('every preset builds light and dark themes with a palette', () {
    for (final preset in ThemePreset.all) {
      for (final b in Brightness.values) {
        final theme = AppTheme.build(preset, b);
        expect(theme.brightness, b);
        expect(theme.extension<HarajPalette>(), isNotNull);
      }
    }
  });

  test('backend url is validated and normalized', () {
    final state = HarajState();
    expect(state.setPaypalBackendUrl('not a url'), isNotNull);
    expect(state.paypalBackendUrl, '');
    expect(state.setPaypalBackendUrl('ftp://x.com'), isNotNull);
    expect(state.setPaypalBackendUrl('https://haraj.onrender.com///'), isNull);
    expect(state.paypalBackendUrl, 'https://haraj.onrender.com');
    expect(state.setPaypalBackendUrl(''), isNull);
    expect(state.backendStatus, BackendStatus.notConfigured);
  });

  test('server packages are parsed, sorted and keep the USD price', () {
    final pkgs = HarajState.parsePackagesFromServer({
      '400': {'coins': 400, 'amount': '32.00', 'currency': 'USD'},
      '50': {'coins': 50, 'amount': '5.00', 'currency': 'USD'},
      'bad': {'coins': 0, 'amount': 'x'},
      'junk': 'oops',
    });
    expect(pkgs.map((p) => p.coins), [50, 400]);
    expect(pkgs.first.usdAmount, 5.0);
    expect(pkgs.first.priceSar, 18.75);
    expect(HarajState.parsePackagesFromServer(null), isEmpty);
  });

  test('default packages match the server defaults', () {
    final state = HarajState();
    expect(state.packages.map((p) => p.coins), [50, 150, 400, 1000]);
    expect(state.packages.map((p) => p.usdAmount.toStringAsFixed(2)),
        ['5.00', '13.00', '32.00', '72.00']);
  });

  test('editing a package price drops the cached USD amount', () {
    final state = HarajState();
    state.updateCoinPackage(0, 50, 37.5, '');
    expect(state.packages[0].usdAmount, 10.0);
    state.updateCoinPackage(0, -1, 10, '');
    expect(state.packages[0].coins, 50);
  });

  test('formatSar shows thousands and decimals', () {
    expect(formatSar(285000), '285,000 ر.س');
    expect(formatSar(18.75), '18.75 ر.س');
    expect(formatSar(1000.5), '1,000.50 ر.س');
  });

  test('network calls without a backend fail with a friendly message', () async {
    final state = HarajState();
    expect(await state.syncConfigFromBackend(), isFalse);
    expect(state.lastBackendError, isNotNull);
    expect(await state.checkBackendHealth(), isFalse);
    expect(state.backendStatus, BackendStatus.notConfigured);
    await expectLater(
      state.createPayPalOrder(50),
      throwsA(isA<ApiException>()
          .having((e) => e.code, 'code', ApiErrorCodes.noBackend)),
    );
    expect(state.paymentInProgress, isFalse);
  });

  test('countries cover the world with unique ISO codes and dial codes', () {
    expect(Countries.all.length, greaterThan(240));
    final isos = Countries.all.map((c) => c.iso).toSet();
    expect(isos.length, Countries.all.length);
    for (final iso in Countries.popularIsos) {
      expect(isos.contains(iso), isTrue, reason: iso);
    }
    final sa = Countries.byIso('sa');
    expect(sa.dialCode, '966');
    expect(sa.flag, '🇸🇦');
    expect(Countries.byIso('ZZ').iso, 'SA');
    expect(Countries.byIso('EG').matches('مصر'), isTrue);
    expect(Countries.byIso('EG').matches('+20'), isTrue);
    expect(Countries.byIso('GB').matches('united'), isTrue);
  });

  test('local phone pre-validation', () {
    expect(HarajState.validateLocalPhone(''), isNotNull);
    expect(HarajState.validateLocalPhone('05abc'), isNotNull);
    expect(HarajState.validateLocalPhone('123'), isNotNull);
    expect(HarajState.validateLocalPhone('055 123 4567'), isNull);
    expect(HarajState.validateLocalPhone('+44 7911 123456'), isNull);
    expect(normalizeDigits('٠٥٥١٢٣٤٥٦٧'), '0551234567');
  });

  test('otp requests fail clearly without a backend', () async {
    final state = HarajState();
    await expectLater(
      state.requestOtp('0551234567'),
      throwsA(isA<ApiException>()
          .having((e) => e.code, 'code', ApiErrorCodes.noBackend)),
    );
    await expectLater(
      state.requestOtp('abc'),
      throwsA(isA<ApiException>()
          .having((e) => e.code, 'code', ApiErrorCodes.invalidPhone)),
    );
    expect(state.phoneVerified, isFalse);
  });

  test('logout clears the verified session', () {
    final state = HarajState()
      ..phoneVerified = true
      ..verifiedUserId = 'u123'
      ..sessionToken = 't';
    expect(state.currentUserId, 'u123');
    state.logout();
    expect(state.phoneVerified, isFalse);
    expect(state.sessionToken, isNull);
    expect(state.currentUserId, isNot('u123'));
  });
}
