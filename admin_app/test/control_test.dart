// سلوك صفحات التحكم: إرسال المتغير فقط، التعارض، حارس الخروج، والعناصر المقفلة.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/control_kit.dart';
import 'package:haraj_admin/main.dart';
import 'package:haraj_admin/nav.dart';
import 'package:haraj_admin/pages/control_center.dart';
import 'package:haraj_admin/pages/control_content.dart';
import 'package:haraj_admin/pages/admins.dart';
import 'package:haraj_admin/pages/ad_boards.dart';
import 'package:haraj_admin/pages/custom_content.dart';
import 'package:haraj_admin/pages/control_history.dart';
import 'package:haraj_admin/pages/payment_reviews.dart';
import 'package:haraj_admin/pages/prices.dart';
import 'package:haraj_admin/pages/settings.dart';
import 'package:haraj_admin/sections.dart';
import 'package:haraj_admin/session.dart';
import 'package:haraj_admin/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _read(String name) => jsonDecode(File('test/fixtures/$name').readAsStringSync()) as Map<String, dynamic>;
final Map<String, dynamic> _fx = {..._read('admin_fixtures.json'), ..._read('manual_fixtures.json')};

class Call {
  final String method;
  final String path;
  final Map<String, dynamic>? body;
  Call(this.method, this.path, this.body);
}

final List<Call> calls = [];

/// رد مخصص للكتابة، والقراءة من البيانات الجاهزة.
void _server({(int, Object) Function(Call c)? onWrite, Object? Function(String path)? onRead}) {
  calls.clear();
  AdminApi.testTransport = (method, path, body) async {
    final c = Call(method, path, body == null ? null : jsonDecode(jsonEncode(body)) as Map<String, dynamic>);
    if (method == 'GET') {
      final d = onRead?.call(path) ?? _fx[path.split('?').first];
      return d == null ? (404, '{"error":"غير موجود","code":"NOT_FOUND"}') : (200, jsonEncode(d));
    }
    calls.add(c);
    final (status, data) = onWrite?.call(c) ?? (200, {'ok': true, 'rev': 8});
    return (status, jsonEncode(data));
  };
}

AdminSession _session([List<String>? perms]) => AdminSession(defaultBaseUrl: 'https://fixture.test')
  ..api.token = 'fixture-token'
  ..profile = AdminProfile(username: 'fixture', role: perms == null ? 'owner' : 'custom', roleLabel: '', permissions: perms ?? const []);

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(WidgetTester t, Widget page, {bool scaffold = true}) async {
  t.view.physicalSize = const Size(1170, 2532);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: buildAdminTheme(),
    builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
    home: scaffold ? Scaffold(body: page) : page,
  ));
  await _settle(t);
}

Future<void> _tapText(WidgetTester t, String text) async {
  await t.tap(find.text(text).last);
  await _settle(t);
}

/// يبحث عن خيار تحديث الرئيسية ويكتب له قيمة.
Future<void> _editPoll(WidgetTester t, String value) async {
  await t.enterText(find.byType(TextField).first, 'تحديث الإشعارات والرئيسيه');
  await _settle(t);
  await t.enterText(find.byType(TextFormField), value);
  await _settle(t);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    NavMemory.selected.clear();
    ControlCatalog.groups = const [];
  });

  test('arabic search ignores hamza, taa marbuta and tashkeel', () {
    expect(matchesArabic('أسعار الإعلانات المُميَّزة', 'اسعار مميزه'), isTrue);
    expect(matchesArabic('إعدادات', 'اعدادات'), isTrue);
    expect(matchesArabic('المزادات', 'وظائف'), isFalse);
  });

  test('numbers: empty and invalid are errors, never zero', () {
    const f = ControlField(key: 'k', label: 'l', type: 'int', min: 1, max: 50);
    expect(f.parse('').$2, isNotNull);
    expect(f.parse('abc').$2, isNotNull);
    expect(f.parse('51').$2, contains('50'));
    expect(f.parse('١٢').$1, 12);
  });

  test('big imports are split under the server body limit', () {
    final parts = splitChanges({for (var i = 0; i < 60; i++) 'k$i': 'ن' * 500});
    expect(parts.length, greaterThan(2));
    expect(parts.every((p) => utf8.encode(jsonEncode(p)).length < 30000), isTrue);
    expect(parts.expand((p) => p.keys).toSet().length, 60);
    expect(splitChanges({for (var i = 0; i < 250; i++) 'k$i': 1}).map((p) => p.length), [100, 100, 50]);
  });

  test('riyadh time is UTC+3', () {
    expect(riyadhToUtc(2030, 1, 1, 2, 30).toIso8601String(), '2029-12-31T23:30:00.000Z');
    expect(fmtRiyadh('2029-12-31T23:30:00.000Z'), '2030/01/01 02:30');
  });

  testWidgets('control center: save sends only the changed key with rev and note', (t) async {
    _server();
    await _pump(t, ControlCenterPage(session: _session()));
    await _editPoll(t, '90');
    expect(find.text('تغيير واحد غير محفوظ'), findsOneWidget);
    await _tapText(t, 'حفظ');
    expect(find.text('مراجعة قبل الحفظ'), findsOneWidget);
    await t.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'سبب');
    await _tapText(t, 'حفظ');
    expect(calls.single.method, 'PUT');
    expect(calls.single.path, '/api/admin/control');
    expect(calls.single.body, {'baseRev': (_fx['/api/admin/control'] as Map)['rev'], 'changes': {'client.homePollSec': 90}, 'note': 'سبب'});
    expect(find.text('تغيير واحد غير محفوظ'), findsNothing);
  });

  testWidgets('control center: every group shows its options when opened by hand', (t) async {
    _server();
    await _pump(t, ControlCenterPage(session: _session()));
    final groups = ControlGroup.listFrom(_fx['/api/admin/control'] as Map<String, dynamic>);
    for (final g in groups) {
      final title = find.widgetWithText(ExpansionTile, g.title);
      await t.scrollUntilVisible(title, 200, scrollable: find.byType(Scrollable).last);
      await t.tap(find.descendant(of: title, matching: find.text(g.title)));
      await _settle(t);
      expect(t.takeException(), isNull, reason: g.title);
      expect(find.byKey(ValueKey('cf-${g.fields.first.key}')), findsOneWidget, reason: g.title);
      await t.tap(find.descendant(of: title, matching: find.text(g.title)));
      await _settle(t);
    }
  });

  testWidgets('control center: out of range value blocks saving', (t) async {
    _server();
    await _pump(t, ControlCenterPage(session: _session()));
    await _editPoll(t, '5');
    expect(find.textContaining('المسموح'), findsOneWidget);
    await _tapText(t, 'حفظ');
    expect(find.text('مراجعة قبل الحفظ'), findsNothing);
    expect(calls, isEmpty);
  });

  testWidgets('control center: a 409 reloads and keeps the draft, then saves on the new rev', (t) async {
    var rev = 7;
    _server(
      onRead: (p) => p == '/api/admin/control' ? {..._fx[p] as Map<String, dynamic>, 'rev': rev} : null,
      onWrite: (c) {
        if (c.body!['baseRev'] == 9) return (200, {'ok': true, 'rev': 10});
        rev = 9;
        return (409, {'error': 'عدّل مسؤول آخر الإعدادات.', 'code': 'CONTROL_CONFLICT', 'rev': 9});
      },
    );
    await _pump(t, ControlCenterPage(session: _session()));
    await _editPoll(t, '90');
    await _tapText(t, 'حفظ');
    await _tapText(t, 'حفظ');
    expect(find.text('تغيير واحد غير محفوظ'), findsOneWidget);
    expect(find.text('90'), findsOneWidget);
    await _tapText(t, 'حفظ');
    await _tapText(t, 'حفظ');
    expect(calls.map((c) => c.body!['baseRev']), [7, 9]);
    expect(calls.last.body!['changes'], {'client.homePollSec': 90});
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('control center: a sensitive change asks for the password then retries', (t) async {
    var asked = 0;
    AdminSession.reauthPrompt = (_) async {
      asked++;
      return 'fixture-password';
    };
    addTearDown(() => AdminSession.reauthPrompt = null);
    var puts = 0;
    _server(onWrite: (c) {
      if (c.path == '/api/admin/reauth') return (200, {'ok': true, 'reauthToken': 'fixture', 'expiresIn': 300});
      return ++puts == 1 ? (428, {'error': 'أكد كلمة المرور.', 'code': 'REAUTH_REQUIRED'}) : (200, {'ok': true, 'rev': 8});
    });
    await _pump(t, ControlCenterPage(session: _session()));
    await _editPoll(t, '90');
    await _tapText(t, 'حفظ');
    await _tapText(t, 'حفظ');
    expect(asked, 1);
    expect(puts, 2);
  });

  testWidgets('leaving with unsaved changes asks first: sub navigation, side menu and back button', (t) async {
    _server();
    await _pump(t, AdminShell(session: _session()), scaffold: false);
    final group = adminTree.firstWhere((g) => g.children.any((c) => c.id == 'controlCenter'));
    final page = group.children.firstWhere((c) => c.id == 'controlCenter');
    final other = group.children.firstWhere((c) => c.id == 'schedule');
    // فتح مركز التحكم من البحث الشامل كما يفعل المستخدم.
    await t.tap(find.byTooltip('بحث في كل الأقسام').first);
    await _settle(t);
    await t.enterText(find.byType(TextField).last, page.title);
    await _settle(t);
    await _tapText(t, page.title);
    expect(find.byType(ControlCenterPage), findsOneWidget);
    await _editPoll(t, '90');

    // البقاء: لا تنتقل الصفحة وتبقى المسودة.
    var moved = NavMemory.select([group, other]);
    await _settle(t);
    expect(find.text('الخروج دون حفظ؟'), findsOneWidget);
    await _tapText(t, 'البقاء');
    expect(await moved, isFalse);
    expect(find.text('تغيير واحد غير محفوظ'), findsOneWidget);

    // زر الرجوع في الجوال.
    await t.binding.handlePopRoute();
    await _settle(t);
    expect(find.text('الخروج دون حفظ؟'), findsOneWidget);
    await _tapText(t, 'البقاء');

    // القائمة الجانبية: فتح قسم رئيسي آخر يسأل أيضاً.
    await t.tap(find.byTooltip('Open navigation menu'));
    await _settle(t);
    await _tapText(t, adminTree.first.title);
    expect(find.text('الخروج دون حفظ؟'), findsOneWidget);
    await _tapText(t, 'البقاء');

    // الخروج دون حفظ ينتقل فعلاً ولا يرسل شيئاً.
    moved = NavMemory.select([group, other]);
    await _settle(t);
    await _tapText(t, 'خروج دون حفظ');
    expect(await moved, isTrue);
    await _settle(t);
    expect(find.byType(ControlCenterPage), findsNothing);
    expect(calls, isEmpty);
    expect(UnsavedGuard.dirty, isFalse);
  });

  testWidgets('layouts: locked items have no switch, hiding another sends the whole order', (t) async {
    _server();
    await _pump(t, LayoutsPage(session: _session()));
    final items = ((_fx['/api/admin/control/layouts'] as Map)['layouts'] as List).first['items'] as List;
    final locked = items.where((i) => i['locked'] == true).length;
    expect(find.byIcon(Icons.lock_rounded), findsNWidgets(locked));
    expect(find.byType(Switch), findsNWidgets(items.length - locked));
    await t.tap(find.byType(Switch).first);
    await _settle(t);
    await _tapText(t, 'حفظ');
    await _tapText(t, 'حفظ');
    expect(calls.single.path, '/api/admin/control/layouts/nav.tabs');
    final sent = calls.single.body!['items'] as List;
    expect(sent.length, items.length);
    expect(sent.where((i) => i['visible'] == false).map((i) => i['id']), ['chats']);
  });

  testWidgets('options: a new choice is sent without an id', (t) async {
    _server();
    await _pump(t, OptionsPage(session: _session()));
    await t.scrollUntilVisible(find.text('إضافة اختيار'), 200, scrollable: find.byType(Scrollable).last);
    await _tapText(t, 'إضافة اختيار');
    await t.enterText(find.byType(TextField), 'سبب جديد');
    await _tapText(t, 'إضافة');
    await _tapText(t, 'حفظ');
    await _tapText(t, 'حفظ');
    final sent = (calls.single.body!['items'] as List).last as Map;
    expect(sent, {'label': 'سبب جديد', 'active': true});
  });

  testWidgets('listing fields: a new field is sent with an empty id, saved ones keep theirs', (t) async {
    _server();
    await _pump(t, CustomContentPage(session: _session(), id: 'listingFields'));
    final saved = (_fx['/api/admin/control/content/listingFields'] as Map)['items'] as List;
    await _tapText(t, 'إضافة خانة');
    await t.enterText(find.widgetWithText(TextField, 'اسم الخانة'), 'عدد الغرف');
    await t.ensureVisible(find.text('إضافة للمسودة'));
    await _tapText(t, 'إضافة للمسودة');
    await _tapText(t, 'حفظ');
    await _tapText(t, 'حفظ');
    expect(calls.single.path, '/api/admin/control/content/listingFields');
    final sent = calls.single.body!['items'] as List;
    expect(sent.take(saved.length).toList(), saved);
    expect(sent.last, containsPair('label', 'عدد الغرف'));
    expect(sent.last, containsPair('id', ''));
  });

  testWidgets('tiles: a tile without a destination is not accepted', (t) async {
    _server();
    await _pump(t, CustomContentPage(session: _session(), id: 'tiles'));
    expect(find.text('سيارات اليوم'), findsOneWidget);
    await _tapText(t, 'إضافة مربع');
    await t.enterText(find.widgetWithText(TextField, 'اسم المربع'), 'مربع');
    await t.ensureVisible(find.text('إضافة للمسودة'));
    await _tapText(t, 'إضافة للمسودة');
    expect(find.text('اختر الوجهة التي يفتحها المربع'), findsOneWidget);
    expect(calls, isEmpty);
  });

  testWidgets('main sections: a store template sets the operation, and an older version comes back', (t) async {
    final fx = _fx['/api/admin/control/content/mainSections'] as Map;
    _server(onWrite: (_) => (200, {'items': fx['items']}));
    await _pump(t, CustomContentPage(session: _session(), id: 'mainSections'));
    await t.dragUntilVisible(find.text('إضافة قسم رئيسي'), find.byType(ReorderableListView), const Offset(0, -200));
    await _settle(t);
    await _tapText(t, 'إضافة قسم رئيسي');
    await _tapText(t, 'بقالة وخضار');
    expect(find.text('متجر'), findsOneWidget);
    // المتجر بلا اختيار ناشر: لحسابات الأعمال دائماً.
    await t.ensureVisible(find.text('خيارات نشر الإعلان'));
    await _tapText(t, 'خيارات نشر الإعلان');
    expect(find.text('من ينشر في هذا القسم؟'), findsNothing);
    await t.ensureVisible(find.text('قسم فرعي جديد'));
    await _tapText(t, 'قسم فرعي جديد');
    await t.enterText(find.widgetWithText(TextField, 'اسم القسم الفرعي'), 'خضار');
    await _tapText(t, 'إضافة القسم');
    await t.ensureVisible(find.text('إضافة للمسودة'));
    await _tapText(t, 'إضافة للمسودة');
    // المسودة تمنع الرجوع لنسخة سابقة.
    await t.dragUntilVisible(find.byTooltip('النسخ السابقة').first, find.byType(ReorderableListView), const Offset(0, 200));
    await t.ensureVisible(find.byTooltip('النسخ السابقة').first);
    await _settle(t);
    await t.tap(find.byTooltip('النسخ السابقة').first);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('احفظ التعديلات أو ألغها أولاً'), findsOneWidget);
    await _tapText(t, 'حفظ');
    await _tapText(t, 'حفظ');
    final sent = (calls.last.body!['items'] as List).last as Map;
    expect([sent['op'], sent['kind'], sent['cart'], (sent['publish'] as Map)['who'], (sent['publish'] as Map)['auction']], ['store', 'market', true, 'business', false]);
  });

  testWidgets('boards: a new one with a text ad is sent with its size and shape', (t) async {
    final saved = (_fx['/api/admin/control/content/boards'] as Map)['items'] as List;
    _server(onWrite: (_) => (200, {'items': saved}));
    await _pump(t, CustomContentPage(session: _session(), id: 'boards'));
    expect(find.text('عروض الصيف'), findsWidgets);
    await _tapText(t, 'إضافة لوحة');
    await t.enterText(find.widgetWithText(TextField, 'اسم اللوحة (للإدارة فقط)'), 'لوحة رمضان');
    await t.ensureVisible(find.text('إضافة للمسودة'));
    await _tapText(t, 'إضافة للمسودة');
    expect(find.text('أضف إعلاناً واحداً على الأقل'), findsOneWidget);
    await t.ensureVisible(find.text('إضافة صورة أو فيديو أو كتابة'));
    await _tapText(t, 'إضافة صورة أو فيديو أو كتابة');
    await _tapText(t, 'كتابة');
    await t.enterText(find.widgetWithText(TextField, 'العنوان'), 'مبارك عليكم الشهر');
    await t.ensureVisible(find.text('تم'));
    await _tapText(t, 'تم');
    await t.ensureVisible(find.text('الحجم والشكل'));
    await _tapText(t, 'الحجم والشكل');
    await t.ensureVisible(find.byTooltip('زيادة الطول (الارتفاع)'));
    await t.tap(find.byTooltip('زيادة الطول (الارتفاع)'));
    await _settle(t);
    await t.ensureVisible(find.text('إضافة للمسودة'));
    await _tapText(t, 'إضافة للمسودة');
    await _tapText(t, 'حفظ');
    await _tapText(t, 'حفظ');
    final sent = (calls.single.body!['items'] as List).last as Map;
    expect([sent['label'], sent['height'], sent['shape'], (sent['slides'] as List).single['title']], ['لوحة رمضان', 141, 'card', 'مبارك عليكم الشهر']);
  });

  testWidgets('landmarks: switching a ready one off sends only its id', (t) async {
    final data = Map<String, dynamic>.from(_fx['/api/admin/control/content/landmarks'] as Map)
      ..['items'] = []
      ..['builtin'] = [
        {'id': 'sa-x', 'label': 'معلم جاهز', 'country': 'SA', 'place': 'الرياض', 'credit': '', 'imageUrl': '/landmarks/x.webp'},
      ];
    final old = _fx['/api/admin/control/content/landmarks'];
    _fx['/api/admin/control/content/landmarks'] = data;
    addTearDown(() => _fx['/api/admin/control/content/landmarks'] = old);
    _server(onWrite: (_) => (200, data));
    await _pump(t, LandmarksPage(session: _session()));
    expect(find.text('معلم جاهز'), findsOneWidget);
    await t.ensureVisible(find.byType(Switch).first);
    await t.tap(find.byType(Switch).first);
    await _settle(t);
    await _tapText(t, 'حفظ');
    expect(calls.single.body!['items'], [{'id': 'sa-x', 'active': false}]);
  });

  testWidgets('main sections: a new one takes free sub sections and names the middle button', (t) async {
    final saved = (_fx['/api/admin/control/content/mainSections'] as Map)['items'] as List;
    _server(onWrite: (_) => (200, {'items': saved}));
    await _pump(t, CustomContentPage(session: _session(), id: 'mainSections'));
    expect(find.text('حراج'), findsWidgets);
    expect(find.text('إيجار سيارة'), findsWidgets);
    await t.dragUntilVisible(find.text('إضافة قسم رئيسي'), find.byType(ReorderableListView), const Offset(0, -200));
    await _settle(t);
    await _tapText(t, 'إضافة قسم رئيسي');
    await t.scrollUntilVisible(find.text('قسم فارغ'), 200, scrollable: find.byType(Scrollable).last);
    await _tapText(t, 'قسم فارغ');
    await t.enterText(find.widgetWithText(TextField, 'اسم القسم الرئيسي'), 'طلبات العمل');
    // ما أخذه قسم رئيسي آخر لا يُختار مرة ثانية.
    final taken = find.widgetWithText(FilterChip, 'أثاث (في حراج)');
    expect(t.widget<FilterChip>(taken).onSelected, isNull);
    await t.ensureVisible(find.text('إضافة للمسودة'));
    await _tapText(t, 'إضافة للمسودة');
    expect(find.text('اختر قسماً فرعياً واحداً على الأقل'), findsOneWidget);
    expect(calls, isEmpty);
    // قسم فرعي يُنشأ من المكان نفسه، مع خيارات النشر وشكل الزر.
    await t.ensureVisible(find.text('قسم فرعي جديد'));
    await _tapText(t, 'قسم فرعي جديد');
    await t.enterText(find.widgetWithText(TextField, 'اسم القسم الفرعي'), 'مشويات');
    await _tapText(t, 'إضافة القسم');
    await t.ensureVisible(find.text('زر الوسط: الاسم والشكل'));
    await _tapText(t, 'زر الوسط: الاسم والشكل');
    await t.enterText(find.widgetWithText(TextField, 'اسم زر الوسط'), 'أضف طبق');
    await t.ensureVisible(find.text('مدخلات الإعلان: الخانات وأسماؤها'));
    await _tapText(t, 'مدخلات الإعلان: الخانات وأسماؤها');
    final auction = find.byKey(const ValueKey('field-auction'));
    await t.ensureVisible(auction);
    await _settle(t);
    await t.tap(auction);
    await _settle(t);
    await t.ensureVisible(find.text('ترتيب خاص بهذا القسم'));
    await _settle(t);
    await _tapText(t, 'ترتيب خاص بهذا القسم');
    await t.tap(find.byTooltip('أسفل').at(1));
    await _settle(t);
    await t.ensureVisible(find.text('وضع شاشة القسم'));
    await _tapText(t, 'وضع شاشة القسم');
    await t.ensureVisible(find.text('البنر'));
    await _settle(t);
    await _tapText(t, 'البنر');
    // القسم للموثقين من التجار، وفرعه يبقى للجميع.
    await t.ensureVisible(find.text('من يرى هذا القسم؟'));
    await _settle(t);
    await _tapText(t, 'من يرى هذا القسم؟');
    await _tapText(t, 'حساب أعمال');
    await _tapText(t, 'الموثقون فقط');
    await _tapText(t, 'تطبيق');
    expect(find.text('حساب أعمال • الموثقون'), findsOneWidget);
    await t.ensureVisible(find.text('إضافة للمسودة'));
    await _tapText(t, 'إضافة للمسودة');
    await t.dragUntilVisible(find.textContaining('مشويات'), find.byType(ReorderableListView), const Offset(0, -200));
    await _settle(t);
    await _tapText(t, 'حفظ');
    await _tapText(t, 'حفظ');
    final sent = (calls.single.body!['items'] as List).last as Map;
    final fresh = (sent['newItems'] as List).single as Map;
    expect([sent['id'], sent['label'], sent['button'], fresh['name']], ['', 'طلبات العمل', 'أضف طبق', 'مشويات']);
    expect(sent['items'], [fresh['id']]);
    expect(sent['publish'], containsPair('auction', false));
    expect(((sent['publish'] as Map)['fields'] as List).take(2), ['category', 'title']);
    expect([sent['hideParts'], sent['subs']], [['banner'], {}]);
    expect(sent['access'], {'countries': [], 'accounts': ['business'], 'verified': true, 'users': []});
  });

  testWidgets('texts: restoring the original sends null', (t) async {
    _server();
    await _pump(t, AppTextsPage(session: _session()));
    await t.tap(find.byTooltip('استعادة النص الأصلي').first);
    await _settle(t);
    await _tapText(t, 'حفظ');
    await _tapText(t, 'حفظ');
    expect(calls.single.body, {'changes': {((_fx['/api/admin/control/texts'] as Map)['items'] as List).firstWhere((x) => x['modified'] == true)['id']: null}});
  });

  testWidgets('texts: a text style is edited, previewed and saved', (t) async {
    _server();
    await _pump(t, AppTextsPage(session: _session()));
    final it = ((_fx['/api/admin/control/texts'] as Map)['items'] as List).firstWhere((x) => x['app'] == true && x['style'] == null) as Map;
    await t.tap(find.text('${it['value']}').first);
    await _settle(t);
    await t.ensureVisible(find.text('عريض'));
    await _tapText(t, 'عريض');
    await t.ensureVisible(find.text('إخفاء هذا النص'));
    await _tapText(t, 'إخفاء هذا النص');
    expect(find.text('لن يظهر هذا النص في التطبيق'), findsOneWidget);
    await _tapText(t, 'إضافة للمسودة');
    await _settle(t);
    await _tapText(t, 'حفظ');
    await _tapText(t, 'حفظ');
    expect(calls.single.body, {'styles': {it['id']: {'bold': true, 'hidden': true}}});
  });

  testWidgets('history: rollback confirms, and a conflict offers forcing it', (t) async {
    _server(onWrite: (c) => c.body!['force'] == true ? (200, {'ok': true, 'rev': 8}) : (409, {'error': 'تغيّر بعد هذا التعديل.', 'code': 'CONTROL_CONFLICT', 'key': 'client.homePollSec'}));
    await _pump(t, ControlHistoryPage(session: _session()));
    await t.tap(find.text('تراجع').first);
    await _settle(t);
    await _tapText(t, 'تراجع');
    expect(find.text('تغيّرت القيم بعد هذا التعديل'), findsOneWidget);
    await _tapText(t, 'استعادة على أي حال');
    expect(calls.map((c) => c.body!['force']), [false, true]);
    expect(calls.last.path, '/api/admin/control/history/${((_fx['/api/admin/control/history'] as Map)['items'] as List).first['id']}/rollback');
  });

  test('every permission used by the tree is a known permission', () {
    final all = <String>{};
    void walk(AdminNode n) {
      all.addAll(n.permissions);
      n.children.forEach(walk);
    }

    adminTree.forEach(walk);
    final me = _fx['/api/admin/me'] as Map<String, dynamic>;
    final known = (me['permissionCatalog'] as Map).keys.toSet();
    expect(all.where((p) => !p.startsWith('#')).toSet().difference(known), isEmpty);
    final titles = adminSections.map((s) => s.title).toList();
    expect(titles.toSet().length, titles.length, reason: 'لوحة الإشراف تقارن بالعنوان');
  });

  testWidgets('prices: only price options appear and only the changed one is sent', (t) async {
    _server();
    await _pump(t, PricesPage(session: _session()));
    expect(find.text('الإعلانات والمزادات'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'هدية الترحيب');
    await _settle(t);
    await t.enterText(find.byType(TextFormField), '75');
    await _settle(t);
    await _tapText(t, 'حفظ');
    await _tapText(t, 'حفظ');
    expect(calls.single.body!['changes'], {'appConfig.welcomeBonusCoins': 75});
  });

  testWidgets('packages: an empty price is an error and is never sent as zero', (t) async {
    _server();
    await _pump(t, PackagesPage(session: _session()));
    await t.enterText(find.widgetWithText(TextField, 'السعر').first, '');
    await _settle(t);
    await _tapText(t, 'حفظ');
    expect(calls, isEmpty);
    expect(find.textContaining('اكتب سعراً صحيحاً'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('categories: a rename sends categories only', (t) async {
    _server();
    await _pump(t, CategoriesPage(session: _session()));
    await t.enterText(find.widgetWithText(TextField, 'اسم القسم').first, 'أثاث منزلي');
    await _settle(t);
    await _tapText(t, 'حفظ');
    expect(calls.single.path, '/api/admin/content');
    expect(calls.single.body!.keys, ['categories']);
    expect(((calls.single.body!['categories'] as List).first as Map)['name'], 'أثاث منزلي');
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('geo: a failed load shows an error with retry, not an endless spinner', (t) async {
    var fail = true;
    _server();
    final inner = AdminApi.testTransport!;
    AdminApi.testTransport = (m, p, b) async => fail && p.startsWith('/api/admin/geo') ? (500, '{}') : inner(m, p, b);
    await _pump(t, GeoPage(session: _session(), country: 'SA', name: 'السعودية'));
    expect(find.byType(ErrorView), findsOneWidget);
    fail = false;
    await _tapText(t, 'إعادة المحاولة');
    expect(find.byType(ErrorView), findsNothing);
    expect(find.byType(ExpansionTile), findsWidgets);
  });

  testWidgets('action button: a double tap runs the operation once', (t) async {
    var runs = 0;
    await _pump(t, ActionButton(label: 'منح', onPressed: () async {
      runs++;
      await Future<void>.delayed(const Duration(seconds: 1));
    }));
    await t.tap(find.text('منح'));
    await t.tap(find.text('منح'));
    await t.pump();
    await t.tap(find.text('منح'), warnIfMissed: false);
    await t.pump(const Duration(seconds: 2));
    expect(runs, 1);
  });

  testWidgets('admins: editing sends only what changed', (t) async {
    final admin = {
      'username': 'fixture2', 'role': 'custom', 'active': true,
      'permissions': ['listings.manage', 'reports.manage'], 'accessExpiresAt': null, 'limits': null, 'roleId': null,
    };
    _server(onRead: (p) => p == '/api/admin/admins' ? {..._fx[p] as Map<String, dynamic>, 'admins': [admin]} : null);
    await _pump(t, AdminsPage(session: _session()));
    await _tapText(t, 'fixture2');
    await t.ensureVisible(find.text('الحساب مفعّل'));
    await _tapText(t, 'الحساب مفعّل');
    await t.ensureVisible(find.text('حفظ'));
    await t.tap(find.text('حفظ'));
    await _settle(t);
    expect(calls.single.method, 'PATCH');
    expect(calls.single.body, {'active': false});
    await t.pump(const Duration(seconds: 6));
  });

  const review = {'id': 'pr1', 'status': 'open', 'orderId': 'ORDER-T', 'captureId': 'CAP-T', 'userId': 'u1', 'userName': 'مستخدم تجريبي', 'coins': 777, 'amount': '7.77', 'currency': 'USD', 'reason': 'unknown_order', 'at': '2030-01-01T10:00:00.000Z'};

  testWidgets('payment reviews: closing needs a note, sends it once and reloads', (t) async {
    var open = true;
    _server(
      onRead: (p) => p.startsWith('/api/admin/payment-reviews') ? {'ok': true, 'reviews': open ? [review] : []} : null,
      onWrite: (_) {
        open = false;
        return (200, {'ok': true});
      },
    );
    await _pump(t, PaymentReviewsPage(session: _session(['payments.view', 'payments.resolve'])));
    await _tapText(t, 'إغلاق المراجعة');
    await _tapText(t, 'إغلاق المراجعة');
    expect(calls, isEmpty, reason: 'بلا ملاحظة لا يُرسل شيء');
    await t.enterText(find.byType(TextField), 'منحت العملات');
    await _settle(t);
    await _tapText(t, 'إغلاق المراجعة');
    expect(calls.single.path, '/api/admin/payment-reviews/pr1/resolve');
    expect(calls.single.body, {'note': 'منحت العملات'});
    expect(find.text('لا توجد مدفوعات تحتاج مراجعة'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('payment reviews: a viewer without coins.grant cannot close', (t) async {
    _server(onRead: (p) => p.startsWith('/api/admin/payment-reviews') ? {'ok': true, 'reviews': [review]} : null);
    await _pump(t, PaymentReviewsPage(session: _session(['payments.view'])));
    expect(find.text('مفتوحة'), findsOneWidget);
    expect(find.text('إغلاق المراجعة'), findsNothing);
  });

  testWidgets('history: a hidden value is labelled and cannot be rolled back', (t) async {
    _server(onRead: (p) => p.startsWith('/api/admin/control/history') ? {
          'ok': true, 'total': 1,
          'items': [{'id': 'h1', 'at': '2030-01-01T10:00:00.000Z', 'by': 'x', 'source': 'admin', 'note': '', 'changes': [{'key': 'a.b', 'label': 'خيار', 'from': null, 'to': null, 'hidden': true}]}],
        } : null);
    await _pump(t, ControlHistoryPage(session: _session(['control.history'])));
    expect(find.text('قيمة مخفية: لا تملك صلاحيتها'), findsOneWidget);
    expect(find.text('تراجع'), findsNothing);
  });

  testWidgets('schedule conflict: shows the server message, keeps the draft and does not reload', (t) async {
    var reads = 0;
    const msg = '«الخيار» له تغيير مجدول آخر في الفترة نفسها.';
    _server(
      onRead: (p) {
        if (p == '/api/admin/control') reads++;
        return null;
      },
      onWrite: (_) => (409, {'error': msg, 'code': 'SCHEDULE_CONFLICT'}),
    );
    await _pump(t, ControlCenterPage(session: _session()));
    await _editPoll(t, '90');
    final before = reads;
    await t.tap(find.byTooltip('جدولة هذه التغييرات لوقت لاحق'));
    await _settle(t);
    await _tapText(t, 'وقت التنفيذ (بتوقيت الرياض)');
    await _tapText(t, 'OK');
    await _tapText(t, 'OK');
    await _tapText(t, 'جدولة');
    expect(calls.single.path, '/api/admin/control/schedule');
    expect(find.text(msg), findsOneWidget);
    expect(find.text('تغيير واحد غير محفوظ'), findsOneWidget);
    expect(reads, before);
    await t.pump(const Duration(seconds: 6));
  });

  test('error codes are shown in arabic', () async {
    for (final (code, status) in [('SCHEDULE_CONFLICT', 409), ('PASSWORD_REQUIRED', 403)]) {
      AdminApi.testTransport = (m, p, b) async => (status, jsonEncode({'error': 'english', 'code': code}));
      final e = await AdminApi(baseUrl: 'https://fixture.test').get('/x').then<Object?>((_) => null, onError: (Object e) => e);
      expect(adminError(e!), matches(RegExp('^[^a-zA-Z]+\$')));
    }
  });
}
