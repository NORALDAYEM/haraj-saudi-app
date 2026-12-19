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
}
