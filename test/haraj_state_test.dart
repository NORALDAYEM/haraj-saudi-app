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
}
