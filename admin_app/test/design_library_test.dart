// المكتبة الجاهزة والمعاينة الحقيقية: ما يُطلب من الخادم، وما تتلقاه المعاينة من المسودة قبل الحفظ.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/live_preview.dart';
import 'package:haraj_admin/pages/storage.dart';
import 'package:haraj_admin/session.dart';
import 'package:haraj_admin/ui.dart';

AdminSession _session(List<String> permissions) => AdminSession(defaultBaseUrl: 'https://fixture.test')
  ..api.token = 'fixture-token'
  ..profile = AdminProfile(username: 'fixture', role: 'custom', roleLabel: '', permissions: permissions);

void main() {
  final calls = <String>[];
  setUp(() {
    calls.clear();
    AdminApi.testTransport = (method, path, body) async {
      calls.add('$method $path');
      final uri = Uri.parse(path);
      if (uri.path == '/api/admin/library') return (200, '{"items":[]}');
      if (uri.path == '/api/admin/preview') return (200, jsonEncode({'appearance': {'appName': 'المحفوظ', 'slogan': 'ثابت'}, 'listings': []}));
      if (uri.path.endsWith('/use')) return (200, jsonEncode({'item': {'url': 'https://fixture.test/api/media/picked', 'name': 'نجمة'}}));
      return (200, jsonEncode({
        'groups': [{'id': 'shapes', 'label': 'أشكال', 'count': 1}],
        'total': 1,
        'items': [{'id': 'shape-star5-gold', 'name': 'نجمة ذهبي', 'group': 'shapes', 'path': '/design-library/shape-star5-gold.webp'}],
      }));
    };
  });
  tearDown(() => LivePreview.builder = null);

  Future<void> pump(WidgetTester t, Widget child) async {
    await t.pumpWidget(MaterialApp(theme: buildAdminTheme(), home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: child))));
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
  }

  Widget picker(AdminSession s, void Function(String?) done) =>
      Builder(builder: (c) => TextButton(onPressed: () async => done(await pickMedia(c, s)), child: const Text('فتح')));

  testWidgets('اختيار صورة من المكتبة الجاهزة ينسخها إلى المخزن ويعيد ملفها', (t) async {
    String? picked;
    await pump(t, picker(_session(['appearance.edit']), (v) => picked = v));
    await t.tap(find.text('فتح'));
    await t.pumpAndSettle();
    expect(find.text('أشكال (1)'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'نجمة');
    await t.pump(const Duration(milliseconds: 500));
    await t.pumpAndSettle();
    expect(Uri.decodeFull(calls.last), 'GET /api/admin/design-library?q=نجمة&offset=0');
    await t.tap(find.byTooltip('نجمة ذهبي'));
    await t.pumpAndSettle();
    expect(calls.last, 'POST /api/admin/design-library/shape-star5-gold/use');
    expect(picked, 'https://fixture.test/api/media/picked');
  });

  testWidgets('من يعرض المخزن فقط لا تظهر له المكتبة الجاهزة ولا الرفع', (t) async {
    await pump(t, picker(_session(['storage.view']), (_) {}));
    await t.tap(find.text('فتح'));
    await t.pumpAndSettle();
    expect(find.text('المكتبة الجاهزة'), findsNothing);
    expect(find.text('رفع جديد'), findsNothing);
  });

  testWidgets('المعاينة تعرض المحفوظ وفوقه المسودة، ولا تحفظ شيئاً', (t) async {
    Map<String, dynamic>? shown;
    LivePreview.builder = (config, focus) {
      shown = config;
      return Text(focus);
    };
    var name = 'مسودة';
    var saves = 0;
    late StateSetter edit;
    final s = _session(['appearance.edit']);
    await pump(t, StatefulBuilder(builder: (_, set) {
      edit = set;
      return LivePreview(session: s, focus: 'topBar', revision: saves, patch: (c) { if (name.isNotEmpty) asMap(c['appearance'])['appName'] = name; });
    }));
    expect(find.text('topBar'), findsOneWidget);
    expect(shown!['appearance'], {'appName': 'مسودة', 'slogan': 'ثابت'});
    edit(() => name = 'أحدث');
    await t.pump();
    expect((shown!['appearance'] as Map)['appName'], 'أحدث');
    expect(calls, ['GET /api/admin/preview']);

    // بعد الحفظ تفرغ المسودة: يبقى آخر ما عُرض، ثم يحل محله المحفوظ من الخادم.
    final seen = <Object?>[];
    LivePreview.builder = (config, focus) {
      seen.add((config['appearance'] as Map)['appName']);
      return Text(focus);
    };
    edit(() {
      name = '';
      saves++;
    });
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    expect(seen, ['أحدث', 'المحفوظ']);
    expect(calls.where((c) => c == 'GET /api/admin/preview').length, 2);
  });
}
