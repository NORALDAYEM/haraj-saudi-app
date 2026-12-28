// طرق الدفع لكل دولة، ومراجعة الشحن بالتحويل، وترقية المستخدم، ومظهر القسم: ما يُرسل فعلاً.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/pages/custom_content.dart';
import 'package:haraj_admin/pages/pay_methods.dart';
import 'package:haraj_admin/pages/section_rules.dart';
import 'package:haraj_admin/pages/users.dart';
import 'package:haraj_admin/session.dart';
import 'package:haraj_admin/ui.dart';

final List<(String, String, Map<String, dynamic>)> calls = [];
const _cash = {'id': 'cash', 'label': 'نقداً', 'kind': 'cash', 'uses': ['orders', 'rides'], 'active': true};
const _answers = <String, Map<String, dynamic>>{
  '/api/admin/control/content/paymentMethods': {
    'title': 'طرق الدفع', 'items': [_cash], 'max': 20, 'modified': false,
    'kinds': {'paypal': 'بطاقة أو PayPal', 'cash': 'نقداً عند الاستلام', 'transfer': 'تحويل بنكي أو محفظة'},
    'uses': {'coins': 'شحن العملات', 'orders': 'طلبات المتاجر', 'rides': 'المشاوير'},
  },
  '/api/admin/topups': {
    'topups': [
      {'id': 'tp1', 'userId': 'u1', 'userName': 'سالم', 'methodLabel': 'بنكك', 'account': '1234', 'coins': 50, 'amount': 3000, 'currency': 'ج.س', 'reference': 'TRX-1', 'receiptUrl': 'https://x.test/api/media/a', 'status': 'pending', 'at': '2026-12-01T10:00:00Z'},
    ],
  },
  '/api/admin/accounts/options': {
    'types': [{'id': 'customer', 'label': 'عميل'}, {'id': 'driver', 'label': 'سائق'}, {'id': 'restaurant', 'label': 'مطعم'}],
    'vehicles': ['sedan', 'pickup'], 'countries': [],
  },
};

AdminSession _session([List<String>? perms]) => AdminSession(defaultBaseUrl: 'https://fixture.test')
  ..api.token = 'fixture-token'
  ..profile = AdminProfile(username: 'fixture', role: perms == null ? 'owner' : 'custom', roleLabel: '', permissions: perms ?? const []);

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(WidgetTester t, Widget page, {double width = 400}) async {
  t.view.physicalSize = Size(width, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: buildAdminTheme(), builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!), home: Scaffold(body: page)));
  await _settle(t);
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.last);
  await t.pump();
  await t.tap(f.last);
  await _settle(t);
}

Finder _field(String label) => find.byWidgetPredicate((w) => w is TextField && w.decoration?.labelText == label);

void main() {
  setUp(() {
    calls.clear();
    AdminApi.testTransport = (method, path, body) async {
      if (method == 'GET') return switch (_answers[path.split('?').first]) { final x? => (200, jsonEncode({'ok': true, ...x})), _ => (404, '{}') };
      calls.add((method, path, body == null ? const {} : jsonDecode(jsonEncode(body)) as Map<String, dynamic>));
      return (200, '{"ok":true}');
    };
  });

  testWidgets('إضافة طريقة تحويل: ما ينقصها يُرفض، والمحفوظ كامل', (t) async {
    await _pump(t, CustomContentPage(session: _session(), id: 'paymentMethods'));
    expect(find.text('نقداً'), findsWidgets);
    await _tap(t, find.text('إضافة طريقة دفع'));
    await t.enterText(_field('الاسم الظاهر للمستخدم'), 'بنكك');
    await _tap(t, find.widgetWithText(FilterChip, 'شحن العملات'));
    await _tap(t, find.text('إضافة للمسودة'));
    expect(find.text('اكتب رقم الحساب أو المحفظة'), findsOneWidget);
    await t.enterText(_field('رقم الحساب أو المحفظة'), '99887766');
    await t.enterText(_field('سعر الريال بهذه العملة'), '١٦٠');
    await _tap(t, find.text('إضافة للمسودة'));
    expect(t.takeException(), isNull);
    expect(find.text('بنكك'), findsWidgets);
    await t.pump(const Duration(seconds: 6)); // تختفي رسالة الخطأ التي تغطي شريط الحفظ.
    await _settle(t);
    await _tap(t, find.text('حفظ'));
    await _tap(t, find.text('حفظ'));
    final items = calls.single.$3['items'] as List;
    expect(calls.single.$2, '/api/admin/control/content/paymentMethods');
    expect(items.length, 2);
    expect(items.last, containsPair('account', '99887766'));
    expect(items.last, containsPair('rate', 160));
    expect(items.last, containsPair('uses', ['coins']));
  });

  testWidgets('مراجعة الشحن: القبول بتأكيد، والرفض بسبب، ومن يشاهد فقط بلا أزرار', (t) async {
    await _pump(t, TopupsPage(session: _session(['payments.view'])), width: 330);
    expect(find.text('قبول'), findsNothing);
    await _pump(t, TopupsPage(key: UniqueKey(), session: _session()), width: 330);
    expect(t.takeException(), isNull);
    await _tap(t, find.text('رفض'));
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'رفض الطلب')).onPressed, isNull);
    await t.enterText(_field('سبب الرفض'), 'المبلغ ناقص');
    await _settle(t);
    await _tap(t, find.text('رفض الطلب'));
    expect(calls.single.$3, {'approve': false, 'note': 'المبلغ ناقص'});
  });

  testWidgets('ترقية مستخدم إلى مطعم، وفتح حسابات التجربة له', (t) async {
    final user = {'userId': 'u1', 'name': 'سالم', 'phone': '+966500000000', 'country': 'SA', 'account': {'kind': 'customer', 'label': 'عميل'}};
    await _pump(t, UserSheet(session: _session(['users.view'])..profile, user: user));
    expect(find.text('ترقية الحساب أو تغيير نوعه'), findsNothing);
    await _pump(t, UserSheet(key: UniqueKey(), session: _session(), user: user));
    await _tap(t, find.text('ترقية الحساب أو تغيير نوعه'));
    await _tap(t, find.text('مطعم'));
    await t.enterText(_field('اسم النشاط (اختياري)'), 'مطعم الواحة');
    await _tap(t, find.text('اعتماد نوع الحساب'));
    expect((calls.single.$2, calls.single.$3['type'], calls.single.$3['businessName']), ('/api/admin/users/u1/account-type', 'restaurant', 'مطعم الواحة'));
  });

  testWidgets('مظهر القسم: الاسم والرمز لا يختفيان معاً، والمختار فقط يُحفظ', (t) async {
    Map<String, dynamic>? out;
    await _pump(t, Builder(builder: (c) => TextButton(onPressed: () async => out = await editLook(c, title: 'مظهر', look: const {'text': 15}), child: const Text('فتح'))), width: 330);
    await _tap(t, find.text('فتح'));
    await _tap(t, find.text('إظهار الاسم'));
    await _tap(t, find.text('إظهار الرمز'));
    await _tap(t, find.text('الاستدارة'));
    expect(t.takeException(), isNull);
    await _tap(t, find.widgetWithText(FilledButton, 'تم'));
    expect(out, {'text': 15, 'hideIcon': true, 'radius': 13.0});
  });
}
