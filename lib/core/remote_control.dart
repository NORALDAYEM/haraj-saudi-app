import 'dart:async';
import 'dart:ui' show Color;

import 'control_layouts.dart';
import 'ad_board.dart';
import 'custom_content.dart';

/// خيار في قائمة اختيار تديرها الإدارة: [id] هو المخزَّن، و[label] هو المعروض.
class ControlOption {
  final String id;
  final String label;
  final bool active;
  const ControlOption(this.id, this.label, {this.active = true});
}

/// التحكم الموحّد القادم من `/api/config` (الحقل `control`): إعدادات ونصوص وترتيب وقوائم.
/// الغائب دائماً يعني الافتراضي المكتوب في التطبيق، والقيم الخارجة عن الحدود تُقص.
class RemoteControl {
  final int rev;
  final Map<String, Object?> values;
  /// النص الأصلي ← بديله. مفتاح فيه {اسم} قالب لجملة فيها قيمة متغيرة (انظر [applyTexts]).
  final Map<String, String> texts;
  /// النص الأصلي (أو قالبه) ← شكله الذي اختارته الإدارة.
  final Map<String, TextLook> looks;
  final Map<String, List<ControlSlot>> layouts;
  final Map<String, List<ControlOption>> options;

  /// خانات الإعلان والمربعات التي أضافتها الإدارة.
  final List<ListingField> listingFields;
  final List<CustomTile> tiles;
  final List<MainSection> mainSections;
  final List<PaymentMethod> paymentMethods;

  /// خيارات النشر للقسم الفرعي من قسمه الرئيسي.
  PublishRules publishRules(String category) =>
      mainSections.where((m) => m.kind == 'market' && m.items.contains(category)).firstOrNull?.publish ?? const PublishRules();
  /// قسم طريقته «متجر»: أصنافه من «إدارة المتجر» لا من زر النشر، والخادم يرفض غير ذلك.
  bool isStore(String category) => mainSections.any((m) => m.kind == 'market' && m.cart && m.items.contains(category));
  final List<CountryInfo> countries;

  /// لوحات الإعلانات، ومعالم الدولة المعروضة.
  final List<AdBoard> boards;
  final List<Landmark> landmarks;

  const RemoteControl({
    this.rev = 0,
    this.values = const {},
    this.texts = const {},
    this.looks = const {},
    this.layouts = const {},
    this.options = const {},
    this.listingFields = const [],
    this.tiles = const [],
    this.boards = const [],
    this.landmarks = const [],
    this.mainSections = const [],
    this.paymentMethods = PaymentMethod.start,
    this.countries = const [],
  });

  /// النسخة المطبقة الآن (يقرؤها ما لا يملك سياق واجهة، مثل المؤقتات).
  static RemoteControl current = const RemoteControl();

  /// حدود الأمان نفسها في الخادم، حتى لا تعطّل قيمة خاطئة التطبيق أو تُغرق الخادم.
  static const Map<String, (num, num)> bounds = {
    'client.homePollSec': (30, 300),
    'client.chatPollSec': (3, 30),
    'client.chatListPollSec': (10, 120),
    'client.trackPollSec': (5, 60),
    'client.driverSendSec': (5, 60),
    'client.auctionPollSec': (5, 60),
    'listings.titleMin': (1, 20),
    'listings.titleMax': (20, 100),
    'listings.descMax': (200, 5000),
    'auction.maxHours': (1, 720),
    'payments.sarPerUsd': (3, 5),
    'listings.descMin': (0, 200),
    'chat.textMax': (200, 3000),
    'chat.videoSec': (10, 120),
    'chat.voiceSec': (10, 300),
    'jobs.titleMax': (20, 120),
    'jobs.descMax': (200, 5000),
    'jobs.applyMax': (100, 3000),
    'jobs.cvSummaryMax': (100, 3000),
    'comments.textMax': (100, 2000),
    'social.bioMax': (50, 1000),
    'reports.detailsMax': (100, 2000),
    'kyc.videoSec': (5, 30),
    'client.supportPollSec': (5, 60),
    'client.configMinutes': (1, 60),
    'client.listingsCount': (20, 120),
    'update.remindHours': (1, 720),
  };

  factory RemoteControl.fromJson(Object? raw) {
    if (raw is! Map) return const RemoteControl();
    Map<K, V> mapOf<K, V>(Object? v, V? Function(Object? key, Object? value) read) {
      final out = <K, V>{};
      if (v is Map) {
        for (final e in v.entries) {
          final x = read(e.key, e.value);
          if (x != null) out[e.key.toString() as K] = x;
        }
      }
      return out;
    }

    return RemoteControl(
      rev: raw['rev'] is num ? (raw['rev'] as num).toInt() : 0,
      values: {
        if (raw['values'] is Map)
          for (final e in (raw['values'] as Map).entries) e.key.toString(): e.value,
      },
      texts: {
        for (final box in const ['texts', 'templates'])
          ...mapOf<String, String>(raw[box], (k, v) => v is String && v.isNotEmpty && v != k ? v : null),
      },
      looks: mapOf<String, TextLook>(raw['styles'], (_, v) => TextLook.from(v)),
      listingFields: ListingField.listFrom(raw['listingFields']),
      tiles: CustomTile.listFrom(raw['tiles']),
      boards: AdBoard.listFrom(raw['boards']),
      landmarks: Landmark.listFrom(raw['landmarks']),
      mainSections: MainSection.listFrom(raw['mainSections']),
      paymentMethods: PaymentMethod.listFrom(raw['paymentMethods']),
      countries: CountryInfo.listFrom(raw['countries']),
      layouts: mapOf<String, List<ControlSlot>>(raw['layouts'], (_, v) {
        if (v is! List) return null;
        return [
          for (final x in v)
            if (x is Map && x['id'] != null) ControlSlot(x['id'].toString(), x['visible'] != false),
        ];
      }),
      options: mapOf<String, List<ControlOption>>(raw['options'], (_, v) {
        if (v is! List) return null;
        return [
          for (final x in v)
            if (x is Map && '${x['id'] ?? ''}'.isNotEmpty)
              ControlOption(
                x['id'].toString(),
                '${x['label'] ?? ''}'.trim().isEmpty ? x['id'].toString() : x['label'].toString(),
                active: x['active'] != false,
              ),
        ];
      }),
    );
  }

  /// قيمة إعداد عام، أو [def] إن غاب أو كان نوعه خاطئاً. الأعداد تُقص حسب [bounds].
  T setting<T extends Object>(String key, T def) {
    final v = values[key];
    if (def is num) {
      if (v is! num || !v.isFinite) return def;
      final b = bounds[key];
      final n = b == null ? v : v.clamp(b.$1, b.$2);
      return (def is int ? n.round() : n.toDouble()) as T;
    }
    return v is T ? v : def;
  }

  /// معرّفات عناصر الترتيب الظاهرة بترتيبها النهائي.
  /// كل العناصر بترتيبها ومعها المخفي.
  List<String> allIds(String layoutId) => resolveLayout(layoutId, layouts[layoutId], hidden: true);
  List<String> visibleIds(String layoutId) => resolveLayout(layoutId, layouts[layoutId]);

  /// كل خيارات القائمة (المعطّلة أيضاً): ترتيب الإدارة، ثم ما أضافه التطبيق ولم تعرفه بعد.
  List<ControlOption> allOptions(String listId) {
    final defaults = defaultOptions[listId] ?? const <ControlOption>[];
    final remote = options[listId];
    if (remote == null || remote.isEmpty) return defaults;
    final seen = <String>{};
    return [
      for (final o in remote)
        if (seen.add(o.id)) o,
      for (final o in defaults)
        if (seen.add(o.id)) o,
    ];
  }

  /// الخيارات المتاحة للاختيار. [keep] قيمة محفوظة سابقاً تبقى ظاهرة ولو عُطّلت.
  /// إن عطّلت الإدارة كل الخيارات نعود للافتراضية بدل قائمة فارغة تمنع الإرسال.
  List<ControlOption> activeOptions(String listId, {String? keep}) {
    final all = allOptions(listId);
    var out = all.where((o) => o.active).toList();
    if (out.isEmpty) out = [...?defaultOptions[listId]];
    if (keep != null && keep.isNotEmpty && !out.any((o) => o.id == keep)) {
      out.add(ControlOption(keep, optionLabel(listId, keep), active: false));
    }
    return out;
  }

  /// اسم الخيار المعروض، حتى للمعطّل. المجهول يظهر بقيمته كما خُزّن.
  String optionLabel(String listId, String id) {
    if (id.isEmpty) return id;
    for (final o in allOptions(listId)) {
      if (o.id == id) return o.label;
    }
    return id;
  }

  static const Map<String, List<ControlOption>> defaultOptions = {
    'report.reasons': [
      ControlOption('fake', 'إعلان أو حساب مزيف'),
      ControlOption('scam', 'احتيال أو نصب'),
      ControlOption('offensive', 'محتوى مسيء'),
      ControlOption('prohibited', 'سلعة ممنوعة'),
      ControlOption('spam', 'إزعاج أو تكرار'),
      ControlOption('other', 'سبب آخر'),
    ],
    'support.categories': [
      ControlOption('account', 'مشكلة في الحساب أو الدخول'),
      ControlOption('payment', 'الدفع والعملات'),
      ControlOption('listing', 'الإعلانات'),
      ControlOption('fraud', 'بلاغ احتيال أو مخالفة'),
      ControlOption('shipping', 'الشحن والتوصيل'),
      ControlOption('technical', 'مشكلة تقنية في التطبيق'),
      ControlOption('other', 'أخرى'),
    ],
    'rides.cancelReasons': [
      ControlOption('تأخر الكابتن', 'تأخر الكابتن'),
      ControlOption('غيّرت خطتي', 'غيّرت خطتي'),
      ControlOption('طلبت بالخطأ', 'طلبت بالخطأ'),
      ControlOption('وجدت وسيلة أخرى', 'وجدت وسيلة أخرى'),
      ControlOption('سبب آخر', 'سبب آخر'),
    ],
    'auction.durations': [
      ControlOption('h6', '6 ساعات'),
      ControlOption('h12', '12 ساعة'),
      ControlOption('h24', 'يوم'),
      ControlOption('h72', '3 أيام'),
      ControlOption('h168', 'أسبوع'),
      ControlOption('h336', 'أسبوعان'),
    ],
    'listing.conditions': [
      ControlOption('جديد', 'جديد'),
      ControlOption('مستعمل نظيف', 'مستعمل نظيف'),
      ControlOption('مستعمل', 'مستعمل'),
      ControlOption('يحتاج صيانة', 'يحتاج صيانة'),
    ],
    'listing.rentalPeriods': [
      ControlOption('يومي', 'يومي'),
      ControlOption('شهري', 'شهري'),
      ControlOption('سنوي', 'سنوي'),
    ],
    'kyc.documents': [
      ControlOption('national_id', 'هوية وطنية'),
      ControlOption('iqama', 'إقامة'),
      ControlOption('passport', 'جواز سفر'),
    ],
  };
}

/// اختصار لقراءة إعداد عام من النسخة المطبقة: `setting('client.chatPollSec', 5)`.
T setting<T extends Object>(String key, T def) => RemoteControl.current.setting(key, def);

/// مؤقت دوري فترته من الإدارة بالثواني: تُقرأ قبل كل دورة، فيسري التغيير دون إعادة فتح الشاشة.
class RemotePoller {
  final String key;
  final int defSec;
  final void Function() onTick;
  Timer? _timer;

  RemotePoller(this.key, this.defSec, this.onTick) {
    _schedule();
  }

  void _schedule() {
    _timer = Timer(Duration(seconds: setting(key, defSec)), () {
      _schedule();
      onTick();
    });
  }

  void cancel() => _timer?.cancel();
}

/// شكل نص من الإدارة فوق تصميم التطبيق: ما كان فارغاً يبقى كما هو.
class TextLook {
  final Color? color;
  final double scale;
  final bool? bold;
  final bool hidden;
  const TextLook({this.color, this.scale = 1, this.bold, this.hidden = false});

  static TextLook? from(Object? raw) {
    if (raw is! Map) return null;
    final hex = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch('${raw['color'] ?? ''}');
    final scale = raw['scale'];
    return TextLook(
      color: hex == null ? null : Color(0xFF000000 | int.parse(hex.group(1)!, radix: 16)),
      scale: scale is num && scale.isFinite ? scale.toDouble().clamp(0.7, 1.6) : 1,
      bold: raw['bold'] is bool ? raw['bold'] as bool : null,
      hidden: raw['hidden'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TextLook && other.color == color && other.scale == scale && other.bold == bold && other.hidden == hidden;
  @override
  int get hashCode => Object.hash(color, scale, bold, hidden);
}

/// شكل النص [s] الأصلي قبل استبداله: المطابق حرفياً أولاً، ثم القالب الأدق.
TextLook? lookOf(Map<String, TextLook> looks, String s) {
  if (looks.isEmpty) return null;
  final exact = looks[s];
  if (exact != null) return exact;
  final keys = _lookKeys[looks] ??= {for (final k in looks.keys) k: k};
  for (final t in _templatesOf(keys)) {
    if (s.contains(t.fixed) && t.pattern.hasMatch(s)) return looks[t.value];
  }
  return null;
}

final Expando<Map<String, String>> _lookKeys = Expando();

class _TextTemplate {
  final RegExp pattern;
  final List<String> names;
  final String value;

  /// أطول جزء ثابت: فحص سريع قبل النمط، ومعيار للأدق عند تطابق أكثر من قالب.
  final String fixed;
  _TextTemplate(this.pattern, this.names, this.value, this.fixed);
}

final _varPattern = RegExp(r'\{([^{}]+)\}');
final Expando<List<_TextTemplate>> _templates = Expando();

List<_TextTemplate> _templatesOf(Map<String, String> texts) => _templates[texts] ??= [
      for (final e in texts.entries)
        if (_varPattern.hasMatch(e.key))
          _TextTemplate(
            RegExp('^${e.key.split(_varPattern).map(RegExp.escape).join(r'([\s\S]*?)')}\$'),
            [for (final m in _varPattern.allMatches(e.key)) m.group(1)!],
            e.value,
            e.key.split(_varPattern).reduce((a, b) => b.length > a.length ? b : a),
          ),
    ]..sort((a, b) => b.fixed.length.compareTo(a.fixed.length));

/// بديل النص [s]: المطابق حرفياً أولاً، ثم الجملة التي فيها قيمة متغيرة مع إعادة قيمها لمواضعها الجديدة.
String applyTexts(Map<String, String> texts, String s) {
  if (texts.isEmpty) return s;
  final exact = texts[s];
  if (exact != null) return exact;
  for (final t in _templatesOf(texts)) {
    if (!s.contains(t.fixed)) continue;
    final m = t.pattern.firstMatch(s);
    if (m == null) continue;
    return t.value.replaceAllMapped(_varPattern, (v) {
      final i = t.names.indexOf(v.group(1)!);
      return i < 0 ? v.group(0)! : m.group(i + 1)!;
    });
  }
  return s;
}
