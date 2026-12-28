/// محتوى تنشئه الإدارة: خانات إضافية في الإعلان، ومربعات بوجهات تختارها (`control.listingFields` و`control.tiles`).
library;

import 'dart:ui' show Color;

String _s(Object? v) => v?.toString() ?? '';
List<String> _list(Object? v) => v is List ? [for (final x in v) x.toString()] : const [];

/// خانة إضافية في نموذج الإعلان.
class ListingField {
  final String id, label, type, hint, unit;
  final List<String> options;
  final bool required;

  /// الأقسام التي تظهر فيها، والفارغة تعني كل الأقسام.
  final List<String> categories;
  const ListingField({
    required this.id,
    required this.label,
    required this.type,
    this.hint = '',
    this.unit = '',
    this.options = const [],
    this.required = false,
    this.categories = const [],
  });

  static const types = {'text', 'number', 'choice', 'bool'};

  static List<ListingField> listFrom(Object? raw) => [
        if (raw is List)
          for (final x in raw)
            // نوع أحدث من هذه النسخة لا نعرف عرضه.
            if (x is Map && _s(x['id']).isNotEmpty && types.contains(x['type']) && (x['type'] != 'choice' || _list(x['options']).isNotEmpty))
              ListingField(
                id: _s(x['id']),
                label: _s(x['label']),
                type: _s(x['type']),
                hint: _s(x['hint']),
                unit: _s(x['unit']),
                options: _list(x['options']).toSet().toList(),
                required: x['required'] == true,
                categories: _list(x['categories']),
              ),
      ];

  bool showsIn(String categoryId) => categories.isEmpty || categories.contains(categoryId);
}

/// قيمة خانة في إعلان منشور، باسمها الحالي من الخادم.
class ListingAttribute {
  final String id, label, type, unit;
  final Object value;
  const ListingAttribute({required this.id, required this.label, required this.type, required this.value, this.unit = ''});

  static List<ListingAttribute> listFrom(Object? raw) => [
        if (raw is List)
          for (final x in raw)
            if (x is Map && x['value'] is Object)
              ListingAttribute(id: _s(x['id']), label: _s(x['label']), type: _s(x['type']), unit: _s(x['unit']), value: x['value'] as Object),
      ];

  /// الرقم بلا كسر زائد، كما كُتب.
  static String plain(Object v) => v is num && v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}

/// مربع أضافته الإدارة في الرئيسية أو «حسابي».
class CustomTile {
  final String id, label, place, target, value, imageUrl;
  const CustomTile({required this.id, required this.label, required this.place, required this.target, required this.value, this.imageUrl = ''});

  static List<CustomTile> listFrom(Object? raw) => [
        if (raw is List)
          for (final x in raw)
            if (x is Map && _s(x['label']).isNotEmpty && const {'screen', 'category', 'listing', 'url'}.contains(x['target']))
              CustomTile(
                id: _s(x['id']),
                label: _s(x['label']),
                place: _s(x['place']),
                target: _s(x['target']),
                value: _s(x['value']),
                imageUrl: _s(x['imageUrl']).startsWith('https://') ? _s(x['imageUrl']) : '',
              ),
      ];
}

/// دولة أضافتها الإدارة: اسمها وصورة علمها وترتيبها.
class CountryInfo {
  final String iso;
  final String label;
  final String imageUrl;
  final bool active;
  const CountryInfo(this.iso, this.label, this.imageUrl, this.active);

  static List<CountryInfo> listFrom(Object? raw) => [
        if (raw is List)
          for (final x in raw)
            if (x is Map && RegExp(r'^[A-Z]{2}$').hasMatch('${x['id']}') && '${x['label'] ?? ''}'.isNotEmpty)
              CountryInfo('${x['id']}', '${x['label']}', '${x['imageUrl'] ?? ''}', x['active'] != false),
      ];
}

/// خيارات النشر في قسم رئيسي من الإدارة. ما لم تحدده يتبع الإعدادات العامة.
class PublishRules {
  /// يفتح النموذج مباشرة بدل نافذة الاختيار.
  final bool direct;
  final bool auction, condition;
  final int? minPhotos;
  final String video;

  /// نصوص هذا القسم بدل المعتادة: عنوان النافذة والنموذج واسم خانتي العنوان والسعر.
  final String title, formTitle, nameLabel, priceLabel, descLabel, descHint, submit;

  /// من ينشر هنا، وهل المستخدم منهم؟ يفحصه الخادم عند النشر أيضاً.
  final String who;
  final bool allowed, feature;

  /// الوصف: required أو optional أو off، وفارغ يتبع الإعدادات العامة.
  final String description;

  /// ترتيب خانات النموذج، وفارغ يتبع «ترتيب الشاشات».
  final List<String> fields;
  const PublishRules({this.who = 'all', this.allowed = true, this.feature = true, this.description = '', this.fields = const [], this.descLabel = '', this.descHint = '', this.submit = '', this.direct = false, this.auction = true, this.condition = true, this.minPhotos, this.video = '', this.title = '', this.formTitle = '', this.nameLabel = '', this.priceLabel = ''});

  factory PublishRules.from(Object? x) => x is! Map
      ? const PublishRules()
      : PublishRules(
          direct: x['mode'] == 'direct',
          auction: x['auction'] != false,
          condition: x['condition'] != false,
          minPhotos: x['minPhotos'] is int ? x['minPhotos'] as int : null,
          video: _s(x['video']),
          title: _s(x['title']),
          formTitle: _s(x['formTitle']),
          nameLabel: _s(x['nameLabel']),
          priceLabel: _s(x['priceLabel']),
          descLabel: _s(x['descLabel']),
          descHint: _s(x['descHint']),
          submit: _s(x['submit']),
          who: _s(x['who']),
          allowed: x['allowed'] != false,
          feature: x['feature'] != false,
          description: _s(x['description']),
          fields: _list(x['fields']),
        );

  /// خانات النموذج بترتيب هذا القسم. خانة لم تُذكر في ترتيبه تبقى بمكانها العام بعدها.
  List<String> order(List<String> all) => [
        for (final x in [...fields.where(all.contains), ...all.where((x) => !fields.contains(x))])
          if ((x != 'auction' || auction) && (x != 'condition' || condition) && (x != 'feature' || feature) && (x != 'description' || description != 'off')) x,
      ];
}

/// قسم رئيسي فوق أقسام السوق، وزر الشريط السفلي يتبعه.
/// طريقة دفع تضيفها الإدارة لكل دولة. رقم الحساب لا يُنشر هنا، بل للمسجل عند الشحن.
class PaymentMethod {
  final String id, label, kind, imageUrl, note;
  final List<String> uses;
  final Color? color;
  const PaymentMethod({required this.id, required this.label, required this.kind, this.uses = const [], this.imageUrl = '', this.note = '', this.color});

  static PaymentMethod? from(Object? x) => x is! Map || _s(x['id']).isEmpty || _s(x['label']).isEmpty
      ? null
      : PaymentMethod(id: _s(x['id']), label: _s(x['label']), kind: _s(x['kind']), uses: _list(x['uses']), imageUrl: _s(x['imageUrl']).startsWith('https://') ? _s(x['imageUrl']) : '', note: _s(x['note']), color: MainSection._hex(x['color']));

  /// خادم أقدم لا ينشر طرقه.
  static const start = [
    PaymentMethod(id: 'paypal', label: 'بطاقة أو PayPal', kind: 'paypal', uses: ['coins']),
    PaymentMethod(id: 'cash', label: 'نقداً', kind: 'cash', uses: ['orders', 'rides']),
  ];
  static List<PaymentMethod> listFrom(Object? raw) => raw is! List ? start : [for (final x in raw) if (from(x) case final m?) m];
}

/// مظهر خاص لقسم رئيسي أو لشريط فرعياته أو لفرعي واحد. ما لم يُضبط يتبع الاستوديو.
class SectionLook {
  final Color? bg, ink, pickBg, pickInk;
  final double? text, icon, radius;
  final bool hideName, hideIcon;
  const SectionLook({this.bg, this.ink, this.pickBg, this.pickInk, this.text, this.icon, this.radius, this.hideName = false, this.hideIcon = false});

  static SectionLook from(Object? raw) {
    if (raw is! Map || raw.isEmpty) return const SectionLook();
    double? n(String k, double min, double max) => raw[k] is num ? (raw[k] as num).toDouble().clamp(min, max) : null;
    Color? c(String k) => MainSection._hex(raw[k]);
    return SectionLook(bg: c('bg'), ink: c('ink'), pickBg: c('pickBg'), pickInk: c('pickInk'), text: n('text', 9, 26), icon: n('icon', 10, 60), radius: n('radius', 0, 40), hideName: raw['hideName'] == true, hideIcon: raw['hideIcon'] == true);
  }

  /// ما ضُبط هنا، وإلا ما في [base].
  SectionLook over(SectionLook base) => SectionLook(
        bg: bg ?? base.bg,
        ink: ink ?? base.ink,
        pickBg: pickBg ?? base.pickBg,
        pickInk: pickInk ?? base.pickInk,
        text: text ?? base.text,
        icon: icon ?? base.icon,
        radius: radius ?? base.radius,
        hideName: hideName || (base.hideName && !hideIcon),
        hideIcon: hideIcon || (base.hideIcon && !hideName),
      );
}

class MainSection {
  final String id, label, icon, imageUrl, button, buttonIcon;

  /// market: أقسام السوق، services: خدمات السيارات، jobs: الوظائف.
  final String kind;

  /// الأقسام الفرعية بمعرّفاتها حسب النوع.
  final List<String> items;

  /// شكل الزر لهذا القسم. فارغ أو صفر = الشكل العام من الاستوديو.
  final Color? buttonColor, buttonInk;
  final String buttonStyle;
  final double buttonSize;
  final PublishRules publish;

  /// بطاقات مربعة صغيرة بهذا العدد في الصف بدل القائمة، وشريط المطاعم أو المتاجر فوقها.
  final bool grid, stores, cart;
  final int columns;
  final String allLabel;

  /// وضع شاشة القسم: ما يُخفى من أجزاء الرئيسية، وترتيب إعلاناته، وشكل شريط فرعياته (فارغ = من الاستوديو).
  final List<String> hideParts;
  final String sort, subStyle;

  /// مظهر القسم، وشريط فرعياته، وكل فرعي وحده.
  final SectionLook look, subLook;
  final Map<String, SectionLook> subLooks;
  const MainSection({this.look = const SectionLook(), this.subLook = const SectionLook(), this.subLooks = const {}, this.hideParts = const [], this.sort = 'newest', this.subStyle = '', this.grid = false, this.columns = 3, this.stores = false, this.cart = false, this.allLabel = '', this.buttonColor, this.buttonInk, this.buttonStyle = '', this.buttonSize = 0, this.publish = const PublishRules(), required this.id, required this.label, required this.kind, required this.items, this.icon = 'label', this.imageUrl = '', this.button = '', this.buttonIcon = 'add'});

  static List<MainSection> listFrom(Object? raw) => [
        if (raw is List)
          for (final x in raw)
            // نوع أحدث من هذه النسخة لا نعرف عرضه.
            if (x is Map && _s(x['label']).isNotEmpty && const {'market', 'services', 'jobs'}.contains(x['kind']))
              MainSection(
                id: _s(x['id']),
                label: _s(x['label']),
                kind: _s(x['kind']),
                items: _list(x['items']),
                icon: _s(x['icon']),
                imageUrl: _s(x['imageUrl']).startsWith('https://') ? _s(x['imageUrl']) : '',
                button: _s(x['button']),
                buttonIcon: _s(x['buttonIcon']),
                buttonColor: _hex(x['buttonColor']),
                buttonInk: _hex(x['buttonInk']),
                buttonStyle: _s(x['buttonStyle']),
                buttonSize: x['buttonSize'] is num ? (x['buttonSize'] as num).toDouble() : 0,
                publish: PublishRules.from(x['publish']),
                grid: x['layout'] == 'grid',
                columns: x['columns'] is int ? (x['columns'] as int).clamp(2, 4) : 3,
                stores: x['stores'] == true,
                cart: x['cart'] == true,
                allLabel: _s(x['allLabel']),
                hideParts: _list(x['hideParts']),
                sort: const {'priceLow', 'priceHigh'}.contains(x['sort']) ? _s(x['sort']) : 'newest',
                subStyle: const {'strip', 'panel'}.contains(x['subStyle']) ? _s(x['subStyle']) : '',
                look: SectionLook.from(x['look']),
                subLook: SectionLook.from(x['subLook']),
                subLooks: {if (x['subLooks'] is Map) for (final e in (x['subLooks'] as Map).entries) '${e.key}': SectionLook.from(e.value)},
              ),
      ];

  MainSection having(List<String> items) => MainSection(id: id, label: label, kind: kind, items: items, icon: icon, imageUrl: imageUrl, button: button, buttonIcon: buttonIcon, buttonColor: buttonColor, buttonInk: buttonInk, buttonStyle: buttonStyle, buttonSize: buttonSize, publish: publish, grid: grid, columns: columns, stores: stores, cart: cart, allLabel: allLabel, hideParts: hideParts, sort: sort, subStyle: subStyle, look: look, subLook: subLook, subLooks: subLooks);

  SectionLook subLookOf(String id) => (subLooks[id] ?? const SectionLook()).over(subLook);

  static Color? _hex(Object? v) => v is String && RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(v) ? Color(0xFF000000 | int.parse(v.substring(1), radix: 16)) : null;
}
