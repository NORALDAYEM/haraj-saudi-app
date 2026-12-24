/// محتوى تنشئه الإدارة: خانات إضافية في الإعلان، ومربعات بوجهات تختارها (`control.listingFields` و`control.tiles`).
library;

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

/// قسم رئيسي فوق أقسام السوق، وزر الشريط السفلي يتبعه.
class MainSection {
  final String id, label, icon, imageUrl, button, buttonIcon;

  /// market: أقسام السوق، services: خدمات السيارات، jobs: الوظائف.
  final String kind;

  /// الأقسام الفرعية بمعرّفاتها حسب النوع.
  final List<String> items;
  const MainSection({required this.id, required this.label, required this.kind, required this.items, this.icon = 'label', this.imageUrl = '', this.button = '', this.buttonIcon = 'add'});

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
              ),
      ];

  MainSection having(List<String> items) => MainSection(id: id, label: label, kind: kind, items: items, icon: icon, imageUrl: imageUrl, button: button, buttonIcon: buttonIcon);
}
