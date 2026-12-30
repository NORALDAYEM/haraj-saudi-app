// قسم قاعدة البيانات وكشف الحساب: ما يُعرض وما يُرسل فعلاً، والصلاحيات، وعدم التداخل على الجوال الصغير.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/pages/database.dart';
import 'package:haraj_admin/pages/wallet_statement.dart';
import 'package:haraj_admin/session.dart';
import 'package:haraj_admin/ui.dart';

final Map<String, dynamic> _fx = jsonDecode(File('test/fixtures/admin_fixtures.json').readAsStringSync()) as Map<String, dynamic>;
final Map<String, Object> _over = {};
final List<(String, String, Map<String, dynamic>)> calls = [];
final List<String> gets = [];

AdminSession _session([List<String>? perms]) => AdminSession(defaultBaseUrl: 'https://fixture.test')
  ..api.token = 'fixture-token'
  ..profile = AdminProfile(username: 'fixture', role: perms == null ? 'owner' : 'custom', roleLabel: '', permissions: perms ?? const []);

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(WidgetTester t, Widget page, {double width = 412, double scale = 1, double height = 5200}) async {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    key: UniqueKey(),
    theme: buildAdminTheme(),
    builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: Directionality(textDirection: TextDirection.rtl, child: child!)),
    home: Scaffold(body: page),
  ));
  await _settle(t);
  // الرد الكبير يُفك في خيط منفصل، فيحتاج وقتاً حقيقياً.
  for (var i = 0; i < 50 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await t.pump();
  }
  await _settle(t);
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.tap(f.last);
  await _settle(t);
}

Map<String, dynamic> _custom() => {
      'id': 'x_1', 'label': 'عقود', 'group': 'custom', 'mode': 'sync', 'custom': true, 'readable': true, 'rows': 1, 'bytes': 0,
      'columns': [
        {'id': 'id', 'label': 'المعرّف', 'type': 'text', 'typeLabel': 'نص', 'link': '', 'required': false},
        {'id': 'c1', 'label': 'المورد', 'type': 'link', 'typeLabel': 'ربط', 'link': 'users', 'required': true},
        {'id': 'c2', 'label': 'القيمة', 'type': 'int', 'typeLabel': 'رقم صحيح', 'link': '', 'required': false},
      ],
    };

void main() {
  setUp(() {
    calls.clear();
    gets.clear();
    _over.clear();
    AdminApi.testTransport = (method, path, body) async {
      final p = path.split('?').first;
      if (method == 'GET') {
        gets.add(path);
        final x = _over[p] ??
            _fx[p] ??
            (p.startsWith('/api/admin/wallets/') ? _fx['/api/admin/wallets/:id'] : null) ??
            (p.startsWith('/api/admin/database/tables/users/rows/') ? _fx['/api/admin/database/tables/users/rows/:id'] : null);
        return x == null ? (404, '{}') : (200, jsonEncode(x));
      }
      calls.add((method, path, body == null ? <String, dynamic>{} : jsonDecode(jsonEncode(body)) as Map<String, dynamic>));
      return (200, jsonEncode(_over['$method $p'] ?? const {'ok': true}));
    };
  });
  tearDown(() => AdminApi.testTransport = null);

  testWidgets('الصفحات بلا تداخل، وتعرض بيانات الخادم', (t) async {
    await t.runAsync(() async {
      final font = File('../assets/fonts/Tajawal-Regular.ttf').readAsBytes().then((b) => ByteData.sublistView(b));
      await (FontLoader('Tajawal')..addFont(font)).load();
    });
    _over['/api/admin/database/structure'] = {
      'ok': true, 'live': true, 'error': '', 'optimizedAt': '2026-12-24T10:00:00Z', 'indexes': 260, 'links': 169, 'unique': 6, 'guards': 2, 'bytes': 9000000, 'fromMemory': 99, 'dead': 120, 'live_rows': 900,
      'migrations': [{'id': 1, 'label': 'حماية حركات العملات من التعديل والحذف', 'at': '2026-12-24T10:00:00Z'}],
    };
    final pages = <String, (Widget Function(), String)>{
      'tables': (() => DatabasePage(session: _session()), 'المحفظة والمشتريات'),
      'design': (() => DatabaseDesignPage(session: _session()), 'ربط جديد'),
      'reports': (() => DatabaseReportsPage(session: _session()), 'تقرير جديد'),
      'structure': (() => DatabaseStructurePage(session: _session()), 'حماية حركات العملات'),
      'check': (() => DatabaseCheckPage(session: _session()), 'فحص قاعدة البيانات الآن'),
      'mirror': (() => DatabaseMirrorPage(session: _session()), 'لا توجد قاعدة ثانية'),
      'tune': (() => DatabaseTunePage(session: _session()), 'المطابقة والحفظ'),
      'rows': (() => DatabaseRowsPage(session: _session(), table: 'users'), 'مستخدم تجريبي 1'),
      'wallet': (() => WalletStatement(session: _session(), userId: 'u-1'), 'كل الأقسام'),
    };
    for (final (width, scale) in const [(320.0, 1.3), (412.0, 1.0)]) {
      for (final e in pages.entries) {
        await _pump(t, e.value.$1(), width: width, scale: scale);
        expect(t.takeException(), isNull, reason: '${e.key} $width');
        expect(find.textContaining(e.value.$2), findsWidgets, reason: '${e.key} $width');
        final shots = Platform.environment['UI_SHOTS'];
        if (shots != null && width == 412) {
          t.view.physicalSize = const Size(412, 900);
          await t.pump();
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('$shots/db_${e.key}.png'));
        }
      }
    }
  });

  testWidgets('تشغيل التطبيق من الجداول: للمالك فقط، وبتأكيد', (t) async {
    final base = Map<String, dynamic>.from(_fx['/api/admin/database'] as Map);
    _over['/api/admin/database'] = {...base, 'kind': 'postgres', 'source': {'mode': 'main', 'sections': 60, 'kept': ['المفاتيح السرية'], 'error': ''}};
    await _pump(t, DatabasePage(session: _session(const ['database.view', 'database.tune'])), width: 320, scale: 1.3);
    expect(find.text('التطبيق يعمل من المخزن الأساسي'), findsOneWidget);
    expect(find.text('تشغيله من الجداول'), findsNothing);
    await _pump(t, DatabasePage(session: _session()), width: 320, scale: 1.3);
    await _tap(t, find.text('تشغيله من الجداول'));
    expect(calls, isEmpty);
    expect(find.textContaining('نسخة دائمة'), findsOneWidget);
    await _tap(t, find.text('تشغيل'));
    expect((calls.single.$1, calls.single.$2, calls.single.$3['mode']), ('PUT', '/api/admin/database/source', 'tables'));
    expect(t.takeException(), isNull);
  });

  testWidgets('من الجدول إلى السجل ثم ما يرتبط به', (t) async {
    await _pump(t, DatabasePage(session: _session()));
    expect(find.text('المستخدمون'), findsNothing);
    await _tap(t, find.text('الحسابات'));
    await _tap(t, find.text('المستخدمون').first);
    expect(find.text('الخانات'), findsOneWidget);
    await _tap(t, find.textContaining('عرض السجلات'));
    await _tap(t, find.text('مستخدم تجريبي 1'));
    expect(find.text('السجلات المرتبطة'), findsOneWidget);
    await _tap(t, find.textContaining('حركات العملات ('));
    expect(gets.last, contains('/tables/wallet_entries?'));
    expect(gets.last, contains('column=user_id'));
    expect(t.takeException(), isNull);
  });

  testWidgets('سجل جديد في جدول خاص: الإلزامي والأرقام العربية', (t) async {
    final table = _custom();
    _over['/api/admin/database/tables/x_1'] = {'ok': true, 'table': table, 'total': 1, 'page': 0, 'pageSize': 50, 'names': {'c1': {'u-1': 'سعد'}}, 'rows': [{'id': 'r1', 'c1': 'u-1', 'c2': 5}]};
    await _pump(t, DatabaseRowsPage(session: _session(const ['database.records']), table: 'x_1'));
    expect(find.text('سعد'), findsOneWidget);
    await _tap(t, find.text('سجل جديد'));
    await _tap(t, find.text('حفظ'));
    expect(find.text('«المورد» مطلوبة.'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'المورد *'), 'u-1');
    await t.enterText(find.widgetWithText(TextField, 'القيمة'), '٧٥');
    await _tap(t, find.text('حفظ'));
    expect(('${calls.single.$1} ${calls.single.$2}', calls.single.$3.toString()), ('POST /api/admin/database/custom/x_1/rows', {'values': {'c1': 'u-1', 'c2': 75}}.toString()));
    expect(t.takeException(), isNull);
  });

  testWidgets('جدول جديد وربط جديد وحذف خانة بتأكيد', (t) async {
    final base = Map<String, dynamic>.from(_fx['/api/admin/database'] as Map);
    _over['/api/admin/database'] = {...base, 'tables': [...base['tables'] as List, _custom()]};
    await _pump(t, DatabaseDesignPage(session: _session()));
    await _tap(t, find.text('جدول جديد'));
    await t.enterText(find.widgetWithText(TextField, 'اسم الجدول'), 'ضمانات');
    await t.enterText(find.widgetWithText(TextField, 'اسم الخانة'), 'المدة');
    await _tap(t, find.text('حفظ'));
    expect(calls.last.$2, '/api/admin/database/custom');
    expect(calls.last.$3['columns'], [{'label': 'المدة', 'type': 'text', 'required': false}]);

    await _tap(t, find.text('تعديل الخانات'));
    await _tap(t, find.byTooltip('حذف الخانة'));
    await _tap(t, find.text('حفظ'));
    expect(find.textContaining('القيمة.'), findsOneWidget);
    await _tap(t, find.text('حذف وحفظ'));
    expect(calls.last.$1, 'PATCH');
    expect(calls.last.$3['confirm'], true);
    expect((calls.last.$3['columns'] as List).single['id'], 'c1');

    await _tap(t, find.text('ربط جديد'));
    await t.enterText(find.widgetWithText(TextField, 'اسم الربط'), 'العقد والإعلان');
    Future<void> choose(String label, String option) async {
      await _tap(t, find.widgetWithText(DropdownButtonFormField<String>, label));
      // قائمة الجداول طويلة، وعناصرها البعيدة تُبنى عند التمرير إليها.
      final item = find.widgetWithText(DropdownMenuItem<String>, option);
      if (item.evaluate().isEmpty) await t.scrollUntilVisible(item, 300, scrollable: find.byType(Scrollable).last);
      // قد يكون العنصر مبنياً خارج الجزء الظاهر من القائمة.
      await t.ensureVisible(item.last);
      await _settle(t);
      await _tap(t, item);
    }

    await choose('من جدول', 'عقود');
    await choose('الخانة', 'القيمة');
    await choose('إلى جدول', 'الإعلانات');
    await _tap(t, find.text('إضافة'));
    expect(('${calls.last.$1} ${calls.last.$2}', calls.last.$3.toString()), ('POST /api/admin/database/links', {'label': 'العقد والإعلان', 'from': 'x_1', 'column': 'c2', 'to': 'listings', 'toColumn': 'id'}.toString()));
    expect(t.takeException(), isNull);
  });

  testWidgets('تقرير: بناؤه وعرضه وحفظه وحذفه', (t) async {
    Future<void> choose(String label, String option) async {
      await _tap(t, find.widgetWithText(DropdownButtonFormField<String>, label));
      await _tap(t, find.text(option));
    }

    final saved = {'id': 'q1', 'label': 'صرف الأقسام', 'table': 'wallet_entries', 'group': 'section', 'bucket': '', 'metric': 'sum', 'column': 'change', 'days': 30, 'filters': <Object>[]};
    _over['/api/admin/database/reports'] = {...Map<String, dynamic>.from(_fx['/api/admin/database/reports'] as Map), 'reports': [saved]};
    _over['POST /api/admin/database/reports/run'] = {
      'ok': true, 'total': -50, 'records': 3, 'groups': 2,
      'rows': [{'key': 'listings', 'label': 'الإعلانات', 'value': 10.5}, {'key': null, 'label': '', 'value': -60.5}],
    };
    for (final (width, scale) in const [(320.0, 1.3), (412.0, 1.0)]) {
      await _pump(t, DatabaseReportsPage(session: _session()), width: width, scale: scale);
      expect(find.textContaining('آخر 30 يوماً'), findsOneWidget);
      await _tap(t, find.text('تقرير جديد'));
      await _tap(t, find.text('عرض النتيجة'));
      expect(find.text('اختر الجدول.'), findsOneWidget);
      await choose('الجدول', 'حركات العملات');
      await choose('الحساب', 'المجموع');
      await choose('الخانة الرقمية', 'التغير');
      await choose('قسّم النتيجة حسب', 'القسم');
      await _tap(t, find.text('شرط جديد'));
      await choose('خانة الشرط', 'التغير');
      await choose('المقارنة', 'حتى');
      await t.enterText(find.widgetWithText(TextField, 'القيمة'), '٥٠');
      expect(t.takeException(), isNull);
      await _tap(t, find.text('عرض النتيجة'));
      expect(calls.last.$2, '/api/admin/database/reports/run');
      expect(calls.last.$3, {'table': 'wallet_entries', 'group': 'section', 'metric': 'sum', 'column': 'change', 'days': 0, 'filters': [{'column': 'change', 'op': 'lte', 'value': '50'}]});
      expect(find.text('الإعلانات'), findsOneWidget);
      expect(find.text('غير محدد'), findsOneWidget);
      expect(find.text(ltr('-60.50')), findsOneWidget);
      expect(t.takeException(), isNull);
      final shots = Platform.environment['UI_SHOTS'];
      if (shots != null && width == 412) {
        t.view.physicalSize = const Size(412, 900);
        await t.pump();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('$shots/db_report_result.png'));
      }
    }
    await t.enterText(find.widgetWithText(TextField, 'اسم التقرير'), 'مصروف');
    await _tap(t, find.text('حفظ'));
    expect((calls.last.$2, calls.last.$3['label'], calls.last.$3['metric']), ('/api/admin/database/reports', 'مصروف', 'sum'));

    await _pump(t, DatabaseReportsPage(session: _session(['database.browse', 'payments.view'])));
    expect(find.byTooltip('حذف التقرير'), findsNothing);
    await _pump(t, DatabaseReportsPage(session: _session()));
    await _tap(t, find.byTooltip('حذف التقرير'));
    await _tap(t, find.text('حذف'));
    expect(('${calls.last.$1} ${calls.last.$2}'), 'DELETE /api/admin/database/reports/q1');
  });

  testWidgets('خانة قائمة اختيار لا تُحفظ بلا خيارات، والقيمة التي لا تتكرر تُرسل', (t) async {
    await _pump(t, DatabaseDesignPage(session: _session()), width: 320, scale: 1.3);
    await _tap(t, find.text('جدول جديد'));
    await t.enterText(find.widgetWithText(TextField, 'اسم الجدول'), 'ضمانات');
    await t.enterText(find.widgetWithText(TextField, 'اسم الخانة'), 'الرقم');
    await _tap(t, find.text('لا تتكرر'));
    await _tap(t, find.text('إضافة خانة'));
    await t.enterText(find.widgetWithText(TextField, 'اسم الخانة').last, 'الحالة');
    await _tap(t, find.widgetWithText(DropdownButtonFormField<String>, 'النوع'));
    await _tap(t, find.text('قائمة اختيار'));
    await _tap(t, find.text('حفظ'));
    expect(find.text('اكتب خيارين على الأقل لكل قائمة.'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'الخيارات'), 'سارٍ\n\n منتهٍ ');
    await _tap(t, find.text('حفظ'));
    expect(calls.last.$3['columns'], [
      {'label': 'الرقم', 'type': 'text', 'required': false, 'unique': true},
      {'label': 'الحالة', 'type': 'choice', 'required': false, 'options': ['سارٍ', 'منتهٍ']},
    ]);
    expect(t.takeException(), isNull);
  });

  testWidgets('الفحص يعرض الخلل، والاسترداد يُرسل الحركة والسبب', (t) async {
    _over['POST /api/admin/database/check'] = {'ok': true, 'check': {'total': 1, 'tables': 50, 'rows': 9, 'relations': 80, 'at': '2026-01-01T00:00:00Z', 'issues': [{'kind': 'balance', 'userId': 'u-1', 'id': 'g1', 'text': 'رصيد غير مطابق'}]}};
    await _pump(t, DatabaseCheckPage(session: _session()));
    await _tap(t, find.text('فحص قاعدة البيانات الآن'));
    expect(find.text('رصيد غير مطابق'), findsOneWidget);

    final entry = {'id': 'g9', 'type': 'SPEND', 'typeLabel': 'شراء', 'section': 'jobs', 'sectionLabel': 'الوظائف', 'coins': 30, 'change': -30, 'balanceBefore': 100, 'balanceAfter': 70, 'reason': 'نشر وظيفة', 'ref': '', 'by': '', 'at': '2026-01-01T00:00:00Z', 'refunded': false, 'refundable': true};
    _over['/api/admin/wallets/u-1'] = {'ok': true, 'balance': 70, 'credited': 100, 'debited': 30, 'total': 1, 'items': [entry], 'spentBySection': {'jobs': 30}, 'sections': {'jobs': 'الوظائف'}};
    await _pump(t, WalletStatement(session: _session(const ['payments.view']), userId: 'u-1'));
    expect(find.byTooltip('إعادة العملات'), findsNothing);
    await _pump(t, WalletStatement(session: _session(const ['coins.refund']), userId: 'u-1'));
    expect(find.textContaining('الرصيد 100 ثم 70'), findsOneWidget);
    await _tap(t, find.byTooltip('إعادة العملات'));
    await t.enterText(find.byType(TextField), 'خصم بالخطأ');
    await _tap(t, find.text('إعادة العملات'));
    expect(('${calls.last.$1} ${calls.last.$2}', calls.last.$3.toString()), ('POST /api/admin/wallets/u-1/refund', {'entryId': 'g9', 'reason': 'خصم بالخطأ'}.toString()));
    expect(t.takeException(), isNull);
  });

  testWidgets('رابط القاعدة الثانية يُرسل للحفظ المشفر ولا يبقى في الخانة', (t) async {
    await _pump(t, DatabaseMirrorPage(session: _session(const ['database.mirror'])));
    expect(find.byType(TextField), findsNothing);
    await _pump(t, DatabaseMirrorPage(session: _session()));
    await t.enterText(find.byType(TextField), 'postgresql://sample');
    await _tap(t, find.text('حفظ الرابط'));
    expect(('${calls.last.$1} ${calls.last.$2}', calls.last.$3.toString()), ('PUT /api/admin/keys', {'values': {'server.mirrorUrl': 'postgresql://sample'}}.toString()));
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    expect(t.takeException(), isNull);
  });
}
