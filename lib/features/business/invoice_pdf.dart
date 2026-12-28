import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/ui_text.dart';
import '../../main.dart';

double _d(Object? v) => v is num ? v.toDouble() : 0;
List<Map<String, dynamic>> _maps(Object? v) => [if (v is List) for (final x in v) if (x is Map) Map<String, dynamic>.from(x)];

String paperDate(Object? iso, {bool time = true}) {
  final raw = '${iso ?? ''}';
  final d = DateTime.tryParse(raw);
  if (d == null) return '';
  // موعد السداد يوم بلا ساعة، فلا يُحوَّل بين المناطق الزمنية.
  final l = raw.length <= 10 ? d : d.toLocal();
  String two(int n) => '$n'.padLeft(2, '0');
  return '${l.year}/${two(l.month)}/${two(l.day)}${time && raw.length > 10 ? ' ${two(l.hour)}:${two(l.minute)}' : ''}';
}

/// ورقة A4 تُرسم صورة بخط التطبيق، فتظهر العربية صحيحة في كل قارئ PDF، وتنقسم إلى صفحات وحدها.
class PaperSheet {
  static const w = 1240.0, h = 1754.0, _pad = 80.0, _foot = 70.0;
  final Color ink;
  PaperSheet({this.ink = const Color(0xFF065F46)});

  static const _black = Color(0xFF111827), _muted = Color(0xFF6B7280), _rule = Color(0xFFD1D5DB);
  final _blocks = <(double, void Function(Canvas c, double y), int)>[];
  int _group = 0;

  TextPainter _lay(String t, double size, double max, {bool bold = false, Color color = _black, TextAlign align = TextAlign.start}) => TextPainter(
        text: TextSpan(text: t, style: TextStyle(fontFamily: 'Tajawal', color: color, fontSize: size, height: 1.4, fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
        textDirection: TextDirection.rtl,
        textAlign: align,
      )..layout(minWidth: max, maxWidth: max);

  void _add(double height, void Function(Canvas c, double y) paint, [int group = 0]) => _blocks.add((height, paint, group));

  /// شريط أعلى الورقة: العنوان يميناً، وما تحته، والرقم أو المدة يساراً.
  void head(String title, String sub, String side, String under) => _add(190, (c, y) {
        c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(_pad, y, w - _pad * 2, 160), const Radius.circular(18)), Paint()..color = ink);
        const half = (w - _pad * 2 - 80) / 2;
        final a = _lay(title, 46, half, bold: true, color: Colors.white), b = _lay(sub, 26, half, color: Colors.white);
        a.paint(c, Offset(w - _pad - 30 - half, y + 26));
        b.paint(c, Offset(w - _pad - 30 - half, y + 96));
        _lay(side, 32, half, bold: true, color: Colors.white, align: TextAlign.left).paint(c, Offset(_pad + 30, y + 34));
        _lay(under, 24, half, color: Colors.white, align: TextAlign.left).paint(c, Offset(_pad + 30, y + 98));
      });

  /// مربعات بيانات: اسم وقيمة، كل اثنين في سطر.
  void facts(List<(String, String)> all) {
    final list = [for (final x in all) if (x.$2.trim().isNotEmpty) x];
    const cell = (w - _pad * 2 - 20) / 2;
    for (var i = 0; i < list.length; i += 2) {
      final pair = [for (final x in list.skip(i).take(2)) (_lay(x.$1, 22, cell - 40, color: _muted), _lay(x.$2, 29, cell - 40, bold: true))];
      final tall = pair.map((x) => x.$1.height + x.$2.height).reduce(math.max) + 30;
      _add(tall + 14, (c, y) {
        for (final (n, x) in pair.indexed) {
          final left = w - _pad - cell - n * (cell + 20);
          c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(left, y, cell, tall), const Radius.circular(12)), Paint()..color = const Color(0xFFF3F4F6));
          x.$1.paint(c, Offset(left + 20, y + 14));
          x.$2.paint(c, Offset(left + 20, y + 14 + x.$1.height));
        }
      });
    }
  }

  void title(String t) => _add(74, (c, y) => _lay(t, 32, w - _pad * 2, bold: true, color: ink).paint(c, Offset(_pad, y + 22)));
  void note(String t) {
    final p = _lay(t, 24, w - _pad * 2, color: _muted);
    _add(p.height + 10, (c, y) => p.paint(c, Offset(_pad, y + 6)));
  }

  /// جدول بنسب أعمدة من اليمين. رأسه يتكرر أعلى كل صفحة.
  void table(List<String> titles, List<double> flex, List<List<String>> rows) {
    _group++;
    final all = flex.fold(0.0, (a, b) => a + b);
    final widths = [for (final f in flex) (w - _pad * 2) * f / all];
    (double, void Function(Canvas, double)) line(List<String> cells, {bool header = false, bool tint = false}) {
      final laid = [for (final (i, t) in cells.indexed) _lay(t, header ? 23 : 25, widths[i] - 24, bold: header || i == cells.length - 1, color: header ? Colors.white : _black)];
      final tall = laid.map((x) => x.height).reduce(math.max) + 24;
      return (tall, (c, y) {
        c.drawRect(Rect.fromLTWH(_pad, y, w - _pad * 2, tall), Paint()..color = header ? ink : tint ? const Color(0xFFF9FAFB) : Colors.white);
        if (!header) c.drawRect(Rect.fromLTWH(_pad, y + tall - 1.5, w - _pad * 2, 1.5), Paint()..color = _rule);
        var right = w - _pad;
        for (final (i, x) in laid.indexed) {
          x.paint(c, Offset(right - widths[i] + 12, y + 12));
          right -= widths[i];
        }
      });
    }

    final top = line(titles, header: true);
    _heads[_group] = top;
    _add(top.$1, top.$2, _group);
    for (final (i, r) in rows.indexed) {
      final x = line(r, tint: i.isOdd);
      _add(x.$1, x.$2, _group);
    }
  }

  final _heads = <int, (double, void Function(Canvas, double))>{};

  /// سطور المجموع يساراً، والسطر [strong] بارز. كتلة واحدة لا تنقسم بين صفحتين.
  void totals(List<(String, String)> rows, int strong) {
    const box = 560.0;
    double tall(int i) => i == strong ? 78 : 52;
    _add(20 + [for (var i = 0; i < rows.length; i++) tall(i)].fold(0.0, (a, b) => a + b), (c, top) {
      var y = top + 20;
      for (final (i, r) in rows.indexed) {
        final on = i == strong;
        if (on) c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(_pad, y, box, 66), const Radius.circular(12)), Paint()..color = ink);
        final color = on ? Colors.white : _black, size = on ? 31.0 : 26.0, dy = on ? 11.0 : 6.0;
        _lay(r.$1, size, box / 2 - 20, bold: on, color: color).paint(c, Offset(_pad + box / 2, y + dy));
        _lay(r.$2, size, box / 2 - 20, bold: true, color: color, align: TextAlign.left).paint(c, Offset(_pad + 20, y + dy));
        y += tall(i);
      }
    });
  }

  Future<List<ui.Image>> render(String footer) async {
    final pages = <List<(double, void Function(Canvas, double))>>[[]];
    var y = _pad;
    for (final (tall, paint, group) in _blocks) {
      if (y + tall > h - _pad - _foot && pages.last.isNotEmpty) {
        pages.add([]);
        y = _pad;
        // الرأس نفسه إن وقع أول الصفحة لا يُكرر.
        if (_heads[group] case final top? when top.$2 != paint) {
          pages.last.add((y, top.$2));
          y += top.$1;
        }
      }
      pages.last.add((y, paint));
      y += tall;
    }
    final out = <ui.Image>[];
    for (final (i, page) in pages.indexed) {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec)..drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = Colors.white);
      for (final (top, paint) in page) {
        paint(c, top);
      }
      c.drawRect(const Rect.fromLTWH(_pad, h - _pad - 34, w - _pad * 2, 1.5), Paint()..color = _rule);
      _lay('$footer   •   ${i + 1} / ${pages.length}', 21, w - _pad * 2, color: _muted, align: TextAlign.center).paint(c, const Offset(_pad, h - _pad - 22));
      out.add(await rec.endRecording().toImage(w.toInt(), h.toInt()));
    }
    return out;
  }
}

Future<Uint8List> sheetPdf(List<ui.Image> pages) async {
  final doc = pw.Document();
  for (final p in pages) {
    final png = (await p.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, margin: pw.EdgeInsets.zero, build: (_) => pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.fill)));
  }
  return doc.save();
}

String invoiceStatus(Map<String, dynamic> x) => uiText(x['status'] == 'returned' ? 'مرتجعة' : _d(x['left']) > 0 ? 'غير مسددة' : 'مسددة')!;

Future<List<ui.Image>> drawInvoice(Map<String, dynamic> x) {
  final s = PaperSheet();
  final discount = _d(x['discount']), delivery = _d(x['delivery']), left = _d(x['left']), all = _d(x['total']) + delivery;
  s.head(uiText('فاتورة بيع')!, '${x['sellerName'] ?? ''}', '\u2066${x['id']}\u2069', '\u2066${paperDate(x['at'])}\u2069');
  s.facts([
    (uiText('البائع')!, '${x['sellerName'] ?? ''}'),
    (uiText('المشتري')!, '${x['buyerName'] ?? ''}'.isEmpty ? uiText('عميل نقدي')! : '${x['buyerName']}'),
    (uiText('وقت الشراء')!, paperDate(x['at'])),
    (uiText('حالة السداد')!, invoiceStatus(x)),
    (uiText('طريقة الدفع')!, '${x['paymentLabel'] ?? ''}'),
    (uiText('موعد السداد')!, paperDate(x['dueAt'])),
    (uiText('تاريخ السداد')!, paperDate(x['paidAt'])),
    (uiText('تاريخ الإرجاع')!, paperDate(x['returnedAt'])),
  ]);
  s.title(uiText('الأصناف')!);
  s.table([uiText('الصنف')!, uiText('الكمية')!, uiText('السعر')!, uiText('الإجمالي')!], const [
    5,
    1.3,
    2,
    2.2
  ], [
    for (final i in _maps(x['items']))
      ['${i['title']}${i['options'] is List ? ' (${(i['options'] as List).join('، ')})' : ''}', '${i['qty']}', formatSar(_d(i['price'])), formatSar(_d(i['total']))],
  ]);
  final before = [
    if (discount > 0 || delivery > 0) (uiText('المجموع')!, formatSar(_d(x['subtotal']))),
    if (discount > 0) (uiText('الخصم')!, '- ${formatSar(discount)}'),
    if (delivery > 0) (uiText('التوصيل')!, formatSar(delivery)),
  ];
  s.totals([
    ...before,
    (uiText('مبلغ الفاتورة')!, formatSar(all)),
    if (left > 0) ...[(uiText('المدفوع')!, formatSar(all - left)), (uiText('المتبقي')!, formatSar(left))],
  ], before.length);
  final foot = setting('store.invoiceNote', '');
  if (foot.isNotEmpty) s.note(foot);
  return s.render('${x['id']}');
}

Future<List<ui.Image>> drawReport(Map<String, dynamic> d, String period) {
  final sum = d['summary'] is Map ? Map<String, dynamic>.from(d['summary'] as Map) : const <String, dynamic>{};
  final s = PaperSheet();
  String m(String k) => formatSar(_d(sum[k]));
  s.head(uiText('تقرير مالي')!, '${d['name'] ?? ''}', period, '\u2066${paperDate(DateTime.now().toIso8601String())}\u2069');
  s.facts([
    (uiText('المبيعات')!, m('sales')), (uiText('المشتريات')!, m('purchases')), //
    (uiText('المقبوض')!, m('received')), (uiText('المدفوع')!, m('spent')),
    (uiText('لي على غيري')!, m('owedToMe')), (uiText('عليّ لغيري')!, m('iOwe')),
    (uiText('القطع المباعة')!, '${sum['units'] ?? 0}'), (uiText('المرتجع')!, m('returned')),
  ]);
  void invoices(String title, String who, String key) {
    final rows = _maps(d[key]);
    if (rows.isEmpty) return;
    s.title(title);
    s.table([uiText('رقم الفاتورة')!, uiText('وقت الشراء')!, who, uiText('حالة السداد')!, uiText('المبلغ')!], const [3, 2.6, 3, 1.8, 2.2], [
      for (final x in rows)
        ['\u2066${x['id']}\u2069', paperDate(x['at']), '${x[key == 'sold' ? 'buyerName' : 'sellerName'] ?? ''}', invoiceStatus(x), formatSar(_d(x['total']) + (key == 'sold' ? 0 : _d(x['delivery'])))],
    ]);
  }

  invoices(uiText('فواتير البيع')!, uiText('المشتري')!, 'sold');
  invoices(uiText('فواتير الشراء')!, uiText('البائع')!, 'bought');
  final items = _maps(d['items']), debts = _maps(d['debts']);
  if (items.isNotEmpty) {
    s.title(uiText('الأصناف المباعة')!);
    s.table([uiText('الصنف')!, uiText('الكمية')!, uiText('الإجمالي')!], const [5, 1.5, 2.2], [for (final i in items) ['${i['title']}', '${i['qty']}', formatSar(_d(i['total']))]]);
  }
  if (debts.isNotEmpty) {
    s.title(uiText('حركات الديون')!);
    s.table([uiText('الطرف الآخر')!, uiText('الحركة')!, uiText('التاريخ')!, uiText('موعد السداد')!, uiText('تاريخ السداد')!, uiText('المبلغ')!], const [
      3,
      2.2,
      2.1,
      2,
      2,
      2.2
    ], [
      for (final e in debts) ['${e['name']}', debtMove(e), paperDate(e['at'], time: false), paperDate(e['dueAt']), paperDate(e['paidAt'], time: false), formatSar(_d(e['amount']))],
    ]);
  }
  return s.render('${d['name'] ?? ''}');
}

/// نوع الحركة من جهة صاحب التقرير: له أو عليه.
String debtMove(Map<String, dynamic> e) => uiText(switch ((e['type'], e['side'])) {
      ('debt', 'mine') => 'دين لي',
      ('debt', _) => 'دين عليّ',
      ('payment', 'mine') => 'دفعة استلمتها',
      ('payment', _) => 'دفعة دفعتها',
      _ => 'إرجاع بيع',
    })!;

/// ملف PDF إلى نافذة المشاركة في الجوال، ومنها واتساب.
Future<void> sharePdf(BuildContext context, Future<List<ui.Image>> Function() draw, String name, String text) async {
  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null || !box.hasSize ? null : box.localToGlobal(Offset.zero) & box.size;
  final bytes = await _pdfOf(draw);
  await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, mimeType: 'application/pdf', name: '$name.pdf')], fileNameOverrides: ['$name.pdf'], text: text, subject: name, sharePositionOrigin: origin));
}

Future<void> printPdf(Future<List<ui.Image>> Function() draw, String name) async {
  final bytes = await _pdfOf(draw);
  await Printing.layoutPdf(name: name, onLayout: (_) => bytes);
}

Future<Uint8List> _pdfOf(Future<List<ui.Image>> Function() draw) async {
  final pages = await draw();
  try {
    return await sheetPdf(pages);
  } finally {
    for (final p in pages) {
      p.dispose();
    }
  }
}
