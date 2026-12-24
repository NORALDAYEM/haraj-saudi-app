import 'dart:io' show Socket;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/remote_control.dart';
import '../../core/ui_text.dart';
import '../../main.dart';
import '../cart.dart';

/// ورقة الطلب المطبوعة: تُرسم صورة بخط التطبيق، فتظهر العربية صحيحة على كل طابعة.
class ReceiptStyle {
  /// عرض الورق بالمليمتر: ‏58 أو 80، و210 لورق A4.
  final int paper;
  final int copies;
  final bool prices, contact;

  /// عنوان طابعة الشبكة، وفارغ لنافذة الطباعة في الجهاز.
  final String host;
  const ReceiptStyle({this.paper = 80, this.copies = 1, this.prices = true, this.contact = true, this.host = ''});

  /// عرض الطباعة بالنقاط على الطابعات الحرارية (203 نقطة في البوصة).
  int get dots => switch (paper) { 58 => 384, 80 => 576, _ => 1000 };
}

class ReceiptStore {
  final String name, phone;
  const ReceiptStore(this.name, this.phone);
}

Future<ui.Image> drawReceipt(CartOrder o, ReceiptStore store, ReceiptStyle s) async {
  final width = s.dots.toDouble();
  final k = width / 576;
  final pad = 14 * k;
  final parts = <(double, void Function(Canvas c, double y))>[];
  TextPainter lay(String text, double size, {bool bold = false, TextAlign align = TextAlign.start, double? max}) => TextPainter(
        text: TextSpan(text: text, style: TextStyle(fontFamily: 'Tajawal', color: Colors.black, fontSize: size * k, height: 1.35, fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
        textDirection: TextDirection.rtl,
        textAlign: align,
      )..layout(minWidth: max ?? width - pad * 2, maxWidth: max ?? width - pad * 2);
  void text(String t, double size, {bool bold = false, TextAlign align = TextAlign.start}) {
    if (t.trim().isEmpty) return;
    final p = lay(t, size, bold: bold, align: align);
    parts.add((p.height + 4 * k, (c, y) => p.paint(c, Offset(pad, y))));
  }

  // الاسم يميناً والقيمة يساراً.
  void row(String a, String b, double size, {bool bold = false}) {
    final right = TextPainter(
      text: TextSpan(text: b, style: TextStyle(fontFamily: 'Tajawal', color: Colors.black, fontSize: size * k, height: 1.35, fontWeight: FontWeight.w800)),
      textDirection: TextDirection.rtl,
    )..layout();
    final left = lay(a, size, bold: bold, max: width - pad * 2 - (b.isEmpty ? 0 : right.width + 12 * k));
    parts.add((left.height + 4 * k, (c, y) {
      left.paint(c, Offset(width - pad - left.width, y));
      right.paint(c, Offset(pad, y));
    }));
  }

  void line() => parts.add((16 * k, (c, y) => c.drawRect(Rect.fromLTWH(pad, y + 6 * k, width - pad * 2, 2.5 * k), Paint()..color = Colors.black)));

  text(store.name, 34, bold: true, align: TextAlign.center);
  if (store.phone.isNotEmpty) text('\u2066${store.phone}\u2069', 22, align: TextAlign.center);
  if (o.no > 0) text('#${o.no}', 70, bold: true, align: TextAlign.center);
  text(o.mode == 'pickup' ? uiText('استلام من المطعم')! : uiText('توصيل')!, 30, bold: true, align: TextAlign.center);
  text('\u2066${o.createdAt.toString().substring(0, 16)}\u2069', 22, align: TextAlign.center);
  line();
  for (final l in o.items) {
    row('${l.qty} × ${l.title}', s.prices ? formatSar(l.price * l.qty) : '', 28, bold: true);
    for (final x in l.options) {
      text('   + ${x.name}', 25);
    }
  }
  if (o.note.isNotEmpty) {
    line();
    text('${uiText('ملاحظة')!}: ${o.note}', 28, bold: true);
  }
  if (s.prices) {
    line();
    if (o.deliveryFee > 0) {
      row(uiText('الأصناف')!, formatSar(o.total), 25);
      row(uiText('التوصيل')!, formatSar(o.deliveryFee), 25);
    }
    row(uiText('المجموع')!, formatSar(o.total + o.deliveryFee), 34, bold: true);
    text(uiText('الدفع عند الاستلام')!, 22);
  }
  if (s.contact) {
    line();
    text(o.userName, 27, bold: true);
    if (o.phone.isNotEmpty) text('\u2066${o.phone}\u2069', 25);
    text(o.address, 25);
  }
  final foot = setting('store.receiptNote', '');
  if (foot.isNotEmpty) {
    line();
    text(foot, 24, align: TextAlign.center);
  }

  final height = parts.fold(pad * 2, (h, x) => h + x.$1);
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec)..drawRect(Rect.fromLTWH(0, 0, width, height), Paint()..color = Colors.white);
  var y = pad;
  for (final (h, paint) in parts) {
    paint(canvas, y);
    y += h;
  }
  return rec.endRecording().toImage(s.dots, height.ceil());
}

/// صفحة بعرض الورق وطول الطلب.
Future<Uint8List> receiptPdf(ui.Image image, ReceiptStyle s) async {
  final png = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  const mm = PdfPageFormat.mm;
  final a4 = s.paper == 210;
  final w = (a4 ? 120 : s.paper) * mm;
  final doc = pw.Document();
  for (var i = 0; i < s.copies; i++) {
    doc.addPage(pw.Page(
      pageFormat: a4 ? PdfPageFormat.a4 : PdfPageFormat(w, w * image.height / image.width + 4 * mm),
      margin: a4 ? const pw.EdgeInsets.all(30) : pw.EdgeInsets.zero,
      build: (_) => pw.Align(alignment: pw.Alignment.topCenter, child: pw.Image(pw.MemoryImage(png), width: w)),
    ));
  }
  return doc.save();
}

/// أوامر الطابعة الحرارية (ESC/POS): الصورة نقاطاً ثم قص الورق.
Future<Uint8List> receiptBytes(ui.Image image, ReceiptStyle s) async {
  final rgba = (await image.toByteData())!.buffer.asUint8List();
  final w = image.width, h = image.height, row = (w + 7) ~/ 8;
  final out = BytesBuilder()..add([0x1B, 0x40]);
  // دفعات قصيرة: ذاكرة بعض الطابعات صغيرة.
  for (var top = 0; top < h; top += 200) {
    final n = h - top < 200 ? h - top : 200;
    final bits = Uint8List(row * n);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < w; x++) {
        final i = ((top + y) * w + x) * 4;
        if (rgba[i] + rgba[i + 1] + rgba[i + 2] < 420) bits[y * row + (x >> 3)] |= 0x80 >> (x & 7);
      }
    }
    out
      ..add([0x1D, 0x76, 0x30, 0, row & 0xFF, row >> 8, n & 0xFF, n >> 8])
      ..add(bits);
  }
  out.add([0x1B, 0x64, 4, 0x1D, 0x56, 1]);
  final one = out.toBytes();
  return Uint8List.fromList([for (var i = 0; i < s.copies; i++) ...one]);
}

/// العنوان كما كُتب: ‏`192.168.1.50` أو مع المنفذ. null إن كان غير صحيح.
(String, int)? printerAddress(String raw) {
  final m = RegExp(r'^(\d{1,3}(?:\.\d{1,3}){3})(?::(\d{2,5}))?$').firstMatch(raw.trim());
  if (m == null || m[1]!.split('.').any((x) => int.parse(x) > 255)) return null;
  final port = int.parse(m[2] ?? '9100');
  return port > 65535 ? null : (m[1]!, port);
}

/// يطبع الطلب: مباشرة على طابعة الشبكة، أو بنافذة الطباعة في الجهاز. يعيد false إن أُلغيت النافذة.
Future<bool> printOrder(CartOrder o, ReceiptStore store, ReceiptStyle s) async {
  final image = await drawReceipt(o, store, s);
  try {
    final to = printerAddress(s.host);
    if (to == null) {
      final pdf = await receiptPdf(image, s);
      return await Printing.layoutPdf(name: '${o.no > 0 ? o.no : o.id}', onLayout: (_) => pdf);
    }
    final socket = await Socket.connect(to.$1, to.$2, timeout: const Duration(seconds: 6));
    try {
      socket.add(await receiptBytes(image, s));
      await socket.flush();
      await socket.close();
    } finally {
      socket.destroy();
    }
    return true;
  } finally {
    image.dispose();
  }
}
