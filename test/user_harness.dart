import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/features/nav_bar.dart' show NavBall;
import 'package:haraj_saudi_app/features/ui_kit.dart';
import 'package:haraj_saudi_app/main.dart';

/// أداة كشف تداخل النصوص لشاشات الرئيسية وحسابي والدعم والإشراف: ترسم الشاشة بالخطوط الحقيقية وبعرض ومقياس خط محددين، ثم تفحص
/// كل نص مرسوم (فيض، قص رأسي، تداخل، اقتطاع داخل زر، حجم أصغر من المسموح).
class UiCase {
  final double width;
  final double scale;
  final String font;
  final bool dark;
  const UiCase(this.width, this.scale, this.font, {this.dark = false});
  @override
  String toString() => '${width.toInt()}_${scale}_$font${dark ? '_dark' : ''}';
}

final uiCases = [
  for (final w in [320.0, 360.0, 412.0])
    for (final s in [1.0, 1.3])
      for (final f in ['Tajawal', 'Almarai']) UiCase(w, s, f),
];

/// ردود الخادم الوهمية: المسار (بلا الاستعلام) ← الجسم. الغائب يعيد {}.
class FakeServer extends HttpOverrides {
  static Map<String, Object> routes = {};
  static final List<String> calls = [];
  static List<int> photo = const [];

  @override
  HttpClient createHttpClient(SecurityContext? context) => _Client();
}

class _Client implements HttpClient {
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async => _Request(method, url);
  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Headers implements HttpHeaders {
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Request implements HttpClientRequest {
  final String method_;
  final Uri url;
  _Request(this.method_, this.url);
  @override
  final HttpHeaders headers = _Headers();
  @override
  Future<HttpClientResponse> close() async {
    if (url.host != 'server.test') return _Response(200, FakeServer.photo);
    FakeServer.calls.add('$method_ ${url.path}');
    final body = FakeServer.routes['$method_ ${url.path}'] ?? FakeServer.routes[url.path] ?? const {};
    final status = body is Map && body['_status'] is int ? body['_status'] as int : 200;
    return _Response(status, utf8.encode(jsonEncode(body)));
  }

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Response extends StreamView<List<int>> implements HttpClientResponse {
  @override
  final int statusCode;
  final List<int> bytes;
  _Response(this.statusCode, this.bytes) : super(Stream.value(bytes));
  @override
  int get contentLength => bytes.length;
  @override
  HttpClientResponseCompressionState get compressionState => HttpClientResponseCompressionState.notCompressed;
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

/// قنوات الصوت لا وجود لها في الاختبار، فتجيب بلا شيء بدل خطأ يغطي على المشكلات الحقيقية.
void mockPlugins() {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final n in ['xyz.luan/audioplayers', 'xyz.luan/audioplayers.global', 'com.llfbandit.record/messages']) {
    m.setMockMethodCallHandler(MethodChannel(n), (call) async {
      final id = (call.arguments as Map?)?['playerId'];
      if (call.method == 'create') m.setMockMethodCallHandler(MethodChannel('$n/events/$id'), (_) async => null);
      return null;
    });
  }
  m.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers.global/events'), (_) async => null);
  // الخريطة تحفظ بلاطاتها في مجلد مؤقت.
  final cache = Directory.systemTemp.createTempSync('haraj_map');
  m.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => cache.path);
}

Future<void> loadUiFonts() async {
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      final file = File(f);
      if (file.existsSync()) loader.addFont(file.readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await loader.load();
  }

  await family('Tajawal', [for (final w in ['Regular', 'Medium', 'Bold', 'ExtraBold', 'Black']) 'assets/fonts/Tajawal-$w.ttf']);
  await family('Almarai', [for (final w in ['Regular', 'Bold', 'ExtraBold']) 'assets/fonts/Almarai-$w.ttf']);
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  await family('MaterialIcons', ['$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
}

/// يرسم [page] ويعيد قائمة المشكلات (فارغة = سليم). [act] خطوات قبل الفحص مثل فتح نافذة.
Future<List<String>> checkScreen(
  WidgetTester tester,
  HarajState st,
  UiCase c,
  String name,
  Widget Function() page, {
  Future<void> Function(WidgetTester t)? act,
  double height = 760,
}) async {
  final issues = <String>{};
  final old = FlutterError.onError;
  FlutterError.onError = (d) => d.exception is MissingPluginException ? null : issues.add('خطأ: ${d.exceptionAsString().split('\n').first} ${_where(d)}');
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(c.width, height);
  st.typography = TypographySpec(family: c.font, headingFamily: c.font);
  final shot = GlobalKey();
  // الظلال الحقيقية في الصور فقط: وضع الاختبار يرسم مكانها إطاراً أسود.
  debugDisableShadows = (Platform.environment['UI_SHOTS'] ?? '').isEmpty;
  await tester.pumpWidget(RepaintBoundary(
    key: shot,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar', 'SA'),
      supportedLocales: const [Locale('ar', 'SA')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: applyGlass(st.buildTheme(ThemePreset.emerald, c.dark ? Brightness.dark : Brightness.light), st),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(c.scale)),
        child: AppBackground(st: st, child: child!),
      ),
      home: ListenableBuilder(listenable: st, builder: (_, __) => page()),
    ),
  ));
  await settle(tester);
  if (act != null) {
    try {
      await act(tester);
    } catch (e) {
      issues.add('تعذرت الخطوة: ${e.toString().split('\n').first}');
    }
    await settle(tester);
  }
  issues.addAll(_inspect(tester));
  final dir = Platform.environment['UI_SHOTS'] ?? '';
  if (dir.isNotEmpty) {
    await tester.runAsync(() async {
      final b = shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: 1.5);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$dir/${name}_$c.png')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });
  }
  debugDisableShadows = true;
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 6));
  FlutterError.onError = old;
  tester.view.reset();
  return [for (final i in issues) '$name [$c] $i'];
}

/// موضع الخطأ في كود التطبيق (من شجرة الودجات) لتسهيل إصلاحه.
String _where(FlutterErrorDetails d) =>
    RegExp(r'lib/[\w/]+\.dart:\d+').firstMatch(d.toDiagnosticsNode(style: DiagnosticsTreeStyle.error).toStringDeep())?.group(0) ?? '';

/// يعطي الطلبات والصور وقتاً حقيقياً، ثم يقدّم الحركات (المؤقتات الدورية تمنع pumpAndSettle).
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 8)));
    await tester.pump(const Duration(milliseconds: 220));
  }
}

final _arabic = RegExp(r'[\u0600-\u06FF]');
final _word = RegExp(r'[\u0600-\u06FFA-Za-z0-9]');

List<String> _inspect(WidgetTester tester) {
  final out = <String>[];
  final seen = <(Rect, String, bool)>[];
  for (final e in find.byType(RichText).hitTestable().evaluate()) {
    final r = e.renderObject;
    if (r is! RenderParagraph || !r.attached || !r.hasSize || r.size.isEmpty) continue;
    final text = r.text.toPlainText();
    if (!_word.hasMatch(text)) continue;
    final label = '«${text.length > 40 ? '${text.substring(0, 40)}…' : text}»'.replaceAll('\n', ' ');
    if (r.textSize.height > r.size.height + 0.6 || (r.textSize.width > r.size.width + 0.6 && !r.didExceedMaxLines)) {
      out.add('مقصوص $label ${r.textSize} في ${r.size}');
    }
    var inButton = false;
    // تسمية الحقل ارتفاع سطرها 1 من Flutter نفسه وتبقى في سطر واحد.
    final inField = e.findAncestorWidgetOfExactType<InputDecorator>() != null;
    e.visitAncestorElements((a) {
      if (a.widget is ButtonStyleButton || a.widget is RawChip) inButton = true;
      return !inButton && a.widget is! Scaffold;
    });
    if (inButton && r.didExceedMaxLines) out.add('نص زر مقتطع $label');
    double? size;
    double? lh;
    r.text.visitChildren((s) {
      if (s is TextSpan && _word.hasMatch(s.text ?? '')) {
        size = s.style?.fontSize;
        lh = s.style?.height;
      }
      return true;
    });
    size ??= r.text.style?.fontSize;
    lh ??= r.text.style?.height;
    // الحرف داخل الصورة الرمزية والشارة رمز لا نص يُقرأ.
    if (size != null && size! < 10.99 && text.trim().length > 2) out.add('حجم ${size!.toStringAsFixed(1)} $label');
    if (!inField && lh != null && lh! < 1.2 && _arabic.hasMatch(text)) out.add('ارتفاع سطر $lh $label');
    final rect = MatrixUtils.transformRect(r.getTransformTo(null), Offset.zero & r.textSize).deflate(1.5);
    // كرة زر الوسط معتمة وتعلو الصفحة الممتدة تحتها: ما خلفها محجوب لا متداخل معها.
    final ball = e.findAncestorWidgetOfExactType<NavBall>() != null;
    for (final o in seen) {
      if (o.$3 != ball) continue;
      final x = rect.intersect(o.$1);
      if (x.width > 1 && x.height > 1) out.add('تداخل $label مع ${o.$2}');
    }
    seen.add((rect, label, ball));
  }
  return out;
}
