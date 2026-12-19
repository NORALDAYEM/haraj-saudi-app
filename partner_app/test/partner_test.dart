import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_partner/partner_state.dart';
import 'package:haraj_saudi_app/main.dart';

void main() {
  test('partner status drives which screen is shown', () {
    final ps = PartnerState(HarajState());
    expect(ps.status, 'none');
    expect(ps.approved, isFalse);
    ps.partner = {'status': 'approved', 'type': 'driver', 'online': true, 'sections': []};
    expect(ps.approved, isTrue);
    expect(ps.isDriver, isTrue);
    expect(ps.online, isTrue);
    ps.partner = {'status': 'approved', 'type': 'furniture_showroom', 'sections': ['كنب', 'غرف نوم']};
    expect(ps.isDriver, isFalse);
    expect(ps.sections, ['كنب', 'غرف نوم']);
  });

  test('the shared app state hides guest login for the business app', () {
    final st = HarajState()
      ..allowGuest = false
      ..appTitleOverride = 'حراج أعمال';
    expect(st.displayAppName, 'حراج أعمال');
    expect(st.allowGuest, isFalse);
  });
}
