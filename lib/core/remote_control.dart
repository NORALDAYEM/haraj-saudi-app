import 'dart:async';

import 'control_layouts.dart';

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
  final Map<String, String> texts;
  final Map<String, List<ControlSlot>> layouts;
  final Map<String, List<ControlOption>> options;

  const RemoteControl({
    this.rev = 0,
    this.values = const {},
    this.texts = const {},
    this.layouts = const {},
    this.options = const {},
  });

  /// النسخة المطبقة الآن (يقرؤها ما لا يملك سياق واجهة، مثل المؤقتات).
  static RemoteControl current = const RemoteControl();

  /// حدود الأمان نفسها في الخادم، حتى لا تعطّل قيمة خاطئة التطبيق أو تُغرق الخادم.
  static const Map<String, (num, num)> bounds = {
    'client.homePollSec': (30, 300),
    'client.chatPollSec': (3, 30),
    'client.chatListPollSec': (10, 120),
    'client.trackPollSec': (5, 60),
    'client.auctionPollSec': (5, 60),
    'listings.titleMin': (1, 20),
    'listings.titleMax': (20, 100),
    'listings.descMax': (200, 5000),
    'auction.maxHours': (1, 8760),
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
      texts: mapOf<String, String>(raw['texts'], (k, v) => v is String && v.isNotEmpty && v != k ? v : null),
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
