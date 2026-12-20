import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/features/business/partner_state.dart';
import 'package:haraj_saudi_app/main.dart';

void main() {
  test('حالة حساب الأعمال تحدد الشاشة داخل تطبيق المستخدمين', () {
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

  test('المستخدم العادي يصبح مشرفاً عند منحه صلاحيات', () {
    final st = HarajState();
    expect(st.isModerator, isFalse);
    st.moderator = {'title': 'مشرف دعم', 'permissions': ['support.chat']};
    expect(st.isModerator, isTrue);
    st.moderator = null;
    expect(st.isModerator, isFalse);
  });
}
