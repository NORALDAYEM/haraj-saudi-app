import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// لوحة المركبة بشكل لوحة دولتها. مشتركة بين تطبيق المستخدمين وتطبيق الإدارة.

/// فئة اللوحة حسب نوع المركبة: دباب بلوحة صغيرة، ونقل بشريط ملوّن، والبقية سيارات.
enum PlateClass { bike, car, truck }

PlateClass plateClassOf(String kind) => switch (kind) {
      'motorcycle' => PlateClass.bike,
      'pickup' || 'dyna' || 'lorry' || 'carCarrier' => PlateClass.truck,
      _ => PlateClass.car,
    };

/// دول معروفة للإدارة التي تكتب الرقم بمفتاحه: الاسم بالعربي والإنجليزي والمفتاح.
const plateCountries = {
  'SA': ('السعودية', 'KSA', '966'),
  'AE': ('الإمارات', 'UAE', '971'),
  'KW': ('الكويت', 'KUWAIT', '965'),
  'QA': ('قطر', 'QATAR', '974'),
  'BH': ('البحرين', 'BAHRAIN', '973'),
  'OM': ('عمان', 'OMAN', '968'),
  'EG': ('مصر', 'EGYPT', '20'),
  'JO': ('الأردن', 'JORDAN', '962'),
  'YE': ('اليمن', 'YEMEN', '967'),
  'SD': ('السودان', 'SUDAN', '249'),
  'IQ': ('العراق', 'IRAQ', '964'),
  'SY': ('سوريا', 'SYRIA', '963'),
  'LB': ('لبنان', 'LEBANON', '961'),
};

/// دولة رقم جوال كُتب بمفتاحه، والسعودية لما كُتب محلياً.
String plateCountryOfPhone(String phone) {
  final d = plateDigits(phone).replaceAll(RegExp(r'[^\d+]'), '');
  if (!d.startsWith('+') && !d.startsWith('00')) return 'SA';
  final n = d.replaceFirst(RegExp(r'^(\+|00)'), '');
  return plateCountries.entries.where((e) => n.startsWith(e.value.$3)).firstOrNull?.key ?? 'SA';
}

/// حروف اللوحات السعودية وما يقابلها بالإنجليزي على السطر الثاني.
const _saudi = {'أ': 'A', 'ب': 'B', 'ح': 'J', 'د': 'D', 'ر': 'R', 'س': 'S', 'ص': 'X', 'ط': 'T', 'ع': 'E', 'ق': 'G', 'ك': 'K', 'ل': 'L', 'م': 'Z', 'ن': 'N', 'ه': 'H', 'و': 'U', 'ى': 'V'};
const _arabicDigits = '٠١٢٣٤٥٦٧٨٩';
const _persianDigits = '۰۱۲۳۴۵۶۷۸۹';

String plateDigits(String s) => s.split('').map((c) {
      final i = max(_arabicDigits.indexOf(c), _persianDigits.indexOf(c));
      return i < 0 ? c : '$i';
    }).join();
String _toArabic(String s) => s.split('').map((c) => _arabicDigits[int.parse(c)]).join();

/// رموز ولايات السودان المؤكدة وما يقابلها بالإنجليزي. ولاية غيرها تُعرض بسطر عربي واحد.
const _sudan = {'خ': 'KH'};

/// اللوحة السودانية «7 خ 10346»: رقم الفئة ثم رمز الولاية ثم الرقم، بالعربي أو الإنجليزي.
({String series, String state, String number})? _sudanPlate(String raw) {
  final s = plateDigits(raw).toUpperCase().replaceAll(RegExp(r'[^0-9A-Z\u0621-\u064A]'), '');
  final m = RegExp(r'^(\d{0,2})(\D{1,3})(\d{1,6})$').firstMatch(s);
  if (m == null) return null;
  final state = m[2]!;
  return (series: m[1]!, state: {for (final e in _sudan.entries) e.value: e.key}[state] ?? state, number: m[3]!);
}

/// حروف اللوحة وأرقامها مما كُتب، بأي ترتيب.
({String letters, String digits}) splitPlate(String raw, String iso) {
  final s = plateDigits(raw).toUpperCase().replaceAll('ـ', '');
  var letters = s.replaceAll(RegExp(r'[^A-Z\u0621-\u064A]'), '');
  if (iso == 'SA') {
    final arabic = {for (final e in _saudi.entries) e.value: e.key};
    letters = letters.split('').map((c) => switch (c) { 'ا' || 'إ' || 'آ' => 'أ', 'ة' => 'ه', 'ي' => 'ى', _ => arabic[c] ?? c }).join();
  }
  return (letters: letters, digits: s.replaceAll(RegExp(r'\D'), ''));
}

/// ما يُحفظ: السعودية «أ ب ح 1234»، وغيرها كما كُتبت بأرقام موحدة.
String plateText(String raw, String iso) {
  if (iso == 'SD') {
    if (_sudanPlate(raw) case final p?) return [p.series, p.state, p.number].where((x) => x.isNotEmpty).join(' ');
  }
  if (iso != 'SA') return plateDigits(raw).trim().replaceAll(RegExp(r'\s+'), ' ');
  final v = splitPlate(raw, iso);
  return [v.letters.split('').join(' '), v.digits].where((x) => x.isNotEmpty).join(' ');
}

/// اللوحة مكتملة: السعودية بحروف وأرقام، وغيرها فيها رقم على الأقل.
bool plateComplete(String raw, String iso) {
  final v = splitPlate(raw, iso);
  return v.digits.isNotEmpty && (iso != 'SA' || v.letters.isNotEmpty);
}

/// يمنع ما يزيد على سعة اللوحة: ثلاثة حروف وأربعة أرقام في السعودية.
class PlateFormatter extends TextInputFormatter {
  final String iso;
  const PlateFormatter(this.iso);

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.length > 20) return oldValue;
    final v = splitPlate(newValue.text, iso);
    final full = iso == 'SA' ? v.letters.length > 3 || v.digits.length > 4 : v.letters.length > 6 || v.digits.length > 8;
    return full && newValue.text.length > oldValue.text.length ? oldValue : newValue;
  }
}

class PlateView extends StatelessWidget {
  final String plate, iso, nameAr, nameEn, kind;
  final Widget? flag;
  final double width;
  final Color? background, ink, band, truckBand;

  /// قبل الكتابة تظهر حروف وأرقام باهتة مثالاً.
  final bool sample;
  const PlateView({super.key, required this.plate, required this.iso, required this.nameAr, required this.nameEn, this.kind = '', this.flag, this.width = 260, this.background, this.ink, this.band, this.truckBand, this.sample = false});

  /// لوحة بدولة من القائمة المعروفة هنا.
  factory PlateView.known({Key? key, required String plate, required String iso, String kind = '', double width = 260, bool sample = false}) {
    final c = plateCountries[iso];
    return PlateView(key: key, plate: plate, iso: iso, nameAr: c?.$1 ?? iso, nameEn: c?.$2 ?? iso, kind: kind, width: width, sample: sample);
  }

  @override
  Widget build(BuildContext context) {
    final cls = plateClassOf(kind);
    final bike = cls == PlateClass.bike;
    final height = bike ? width * 0.62 : width * 0.46;
    final w = bike ? width * 0.7 : width;
    final bg = background ?? (iso == 'OM' ? const Color(0xFFF7C948) : Colors.white);
    final dark = ink ?? const Color(0xFF111111);
    final strip = cls == PlateClass.truck
        ? truckBand ?? const Color(0xFF2B6CB0)
        : band ?? (switch (iso) { 'EG' => const Color(0xFF2E7BC4), 'QA' => const Color(0xFF7A1737), _ => bg });
    final onStrip = strip.computeLuminance() > 0.45 ? dark : Colors.white;
    final top = bike || iso == 'EG' || iso == 'SD';
    final v = splitPlate(plate, iso);
    final empty = v.letters.isEmpty && v.digits.isEmpty;
    final line = BorderSide(color: dark, width: 1.6);

    Widget cell(String text, {bool faint = false}) => Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: w * 0.02, vertical: height * 0.03),
            child: FittedBox(
              child: Text(text.isEmpty ? ' ' : text,
                  textScaler: TextScaler.noScaling,
                  textDirection: RegExp(r'[\u0621-\u064A]').hasMatch(text) ? TextDirection.rtl : TextDirection.ltr,
                  style: TextStyle(color: dark.withValues(alpha: faint ? 0.22 : 1), fontSize: 40, height: 1.4, fontWeight: FontWeight.w900, letterSpacing: 1)),
            ),
          ),
        );
    Widget split(Widget a, Widget b, {bool row = true}) => Expanded(
          child: Flex(direction: row ? Axis.horizontal : Axis.vertical, textDirection: TextDirection.ltr, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            a,
            Container(width: row ? 1.6 : null, height: row ? null : 1.6, color: dark),
            b,
          ]),
        );

    final Widget body;
    if (iso == 'SA') {
      final noL = v.letters.isEmpty, noD = v.digits.isEmpty;
      final letters = noL ? (sample ? 'أبح' : '') : v.letters, digits = noD ? (sample ? '1234' : '') : v.digits;
      final spaced = letters.split('').join(' ');
      // السطر الإنجليزي بترتيب من اليسار، فيقابل كل حرف ما فوقه.
      final latin = letters.split('').reversed.map((c) => _saudi[c] ?? '').join(' ');
      body = Column(children: [
        split(cell(digits.isEmpty ? '' : _toArabic(digits), faint: noD), cell(spaced, faint: noL)),
        Container(height: 1.6, color: dark),
        split(cell(digits, faint: noD), cell(latin, faint: noL)),
      ]);
    } else if (iso == 'SD' && (empty ? sample : _sudanPlate(plate) != null)) {
      final p = _sudanPlate(empty ? '1 خ 12345' : plate)!;
      final latin = _sudan[p.state];
      String row(String state, [String Function(String)? digits]) =>
          [p.series, state, p.number].where((x) => x.isNotEmpty).map((x) => digits != null && x != state ? digits(x) : x).join(' ');
      body = Column(children: [
        cell(row(p.state, _toArabic), faint: empty),
        if (latin != null) ...[Container(height: 1.6, color: dark), cell(row(latin), faint: empty)],
      ]);
    } else {
      final text = empty ? (sample ? '12345' : '') : plateText(plate, iso);
      // الدباب: الحروف فوق الأرقام على لوحته الصغيرة.
      body = bike && v.letters.isNotEmpty && v.digits.isNotEmpty
          ? Column(children: [split(cell(v.letters.split('').join(' ')), cell(v.digits), row: false)])
          : Column(children: [cell(text, faint: empty)]);
    }

    Widget name(String s) => Flexible(child: FittedBox(child: Text(s, textScaler: TextScaler.noScaling, style: TextStyle(color: onStrip, fontSize: 13, height: 1.4, fontWeight: FontWeight.w900))));
    final names = [name(nameAr), if (flag != null) Flexible(child: Padding(padding: const EdgeInsets.all(2), child: FittedBox(child: flag))), name(nameEn)];
    final label = Container(
      width: top ? null : w * 0.17,
      height: top ? height * 0.25 : null,
      padding: EdgeInsets.all(top ? 3 : 4),
      decoration: BoxDecoration(color: strip, border: top ? Border(bottom: line) : Border(left: line)),
      child: Flex(direction: top ? Axis.horizontal : Axis.vertical, mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: names),
    );
    return Semantics(
      label: '$nameAr ${plateText(plate, iso)}'.trim(),
      excludeSemantics: true,
      child: Container(
        width: w,
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(height * 0.09),
          boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 8, offset: Offset(0, 3))],
        ),
        foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(height * 0.09), border: Border.all(color: dark, width: 2)),
        child: Flex(
          direction: top ? Axis.vertical : Axis.horizontal,
          textDirection: TextDirection.ltr,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [if (top) label, Expanded(child: body), if (!top) label],
        ),
      ),
    );
  }
}
