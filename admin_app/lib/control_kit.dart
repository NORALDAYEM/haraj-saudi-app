import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'session.dart';
import 'ui.dart';

// عناصر التحكم المشتركة: الحقول والمسودة وشريط الحفظ وملخص التغييرات وحارس الخروج.
// تستخدمها كل صفحة إعدادات حتى يكون السلوك واحداً في التطبيق كله.

// ─────────────────────────── البحث والوقت ───────────────────────────

/// توحيد النص العربي للبحث: يتجاهل الهمزات والتاء المربوطة والألف المقصورة والتشكيل.
String normalizeArabic(String input) => input
    .toLowerCase()
    .replaceAll(RegExp('[\u064B-\u065F\u0670\u0640]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي')
    .replaceAll('ؤ', 'و')
    .replaceAll('ئ', 'ي')
    .replaceAll('ء', '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// هل يحتوي النص كل كلمات البحث (بأي ترتيب)؟
bool matchesArabic(String text, String query) {
  final q = normalizeArabic(query);
  if (q.isEmpty) return true;
  final t = normalizeArabic(text);
  return q.split(' ').every(t.contains);
}

/// توقيت الرياض ثابت (+3) بلا توقيت صيفي.
const _riyadh = Duration(hours: 3);
String _two(int v) => v.toString().padLeft(2, '0');

DateTime riyadhToUtc(int y, int m, int d, int h, int min) => DateTime.utc(y, m, d, h, min).subtract(_riyadh);

String fmtRiyadh(Object? iso) {
  final t = DateTime.tryParse('${iso ?? ''}')?.toUtc().add(_riyadh);
  if (t == null) return '—';
  return '${t.year}/${_two(t.month)}/${_two(t.day)} ${_two(t.hour)}:${_two(t.minute)}';
}

/// يختار تاريخاً ووقتاً بتوقيت الرياض ويعيده بتوقيت عالمي UTC.
Future<DateTime?> pickRiyadhTime(BuildContext context, {DateTime? initial}) async {
  final now = DateTime.now().toUtc().add(_riyadh);
  final start = (initial?.toUtc().add(_riyadh)) ?? now.add(const Duration(hours: 1));
  final first = DateTime(now.year, now.month, now.day);
  final startDay = DateTime(start.year, start.month, start.day);
  final day = await showDatePicker(
    context: context,
    initialDate: startDay.isBefore(first) ? first : startDay,
    firstDate: first,
    lastDate: DateTime(now.year + 1, now.month, now.day),
    helpText: 'اختر اليوم (بتوقيت الرياض)',
  );
  if (day == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: start.hour, minute: start.minute),
    helpText: 'اختر الوقت (بتوقيت الرياض)',
  );
  if (time == null) return null;
  return riyadhToUtc(day.year, day.month, day.day, time.hour, time.minute);
}

// ─────────────────────────── نموذج الخيارات ───────────────────────────

/// خيار واحد قابل للتحكم (من السيرفر، أو معرّف محلياً في صفحات الإعدادات).
class ControlField {
  final String key;
  final String label;
  final String help;

  /// bool | int | number | enum | text | url
  final String type;
  final Object? defaultValue;
  final Object? value;
  final num? min;
  final num? max;
  final String unit;
  final List<(String, String)> options;
  final bool sensitive;
  final bool modified;
  final bool hasDefault;

  const ControlField({
    required this.key,
    required this.label,
    this.help = '',
    this.type = 'text',
    this.defaultValue,
    this.value,
    this.min,
    this.max,
    this.unit = '',
    this.options = const [],
    this.sensitive = false,
    this.modified = false,
    this.hasDefault = false,
  });

  factory ControlField.fromJson(Map<String, dynamic> j) => ControlField(
        key: '${j['key']}',
        label: '${j['label'] ?? j['key']}',
        help: '${j['help'] ?? ''}',
        type: '${j['type'] ?? 'text'}',
        defaultValue: j['default'],
        value: j['value'],
        min: j['min'] as num?,
        max: j['max'] as num?,
        unit: '${j['unit'] ?? ''}',
        options: [for (final o in asMapList(j['options'])) ('${o['id']}', '${o['label'] ?? o['id']}')],
        sensitive: j['sensitive'] == true,
        modified: j['modified'] == true,
        hasDefault: j.containsKey('default'),
      );

  /// نفس الخيار بشرح أوضح إن لم يرسل السيرفر شرحاً.
  ControlField withHelp(String text) => help.isNotEmpty || text.isEmpty ? this : copy(help: text);

  ControlField copy({String? help, Object? value, bool setValue = false}) => ControlField(
        key: key, label: label, help: help ?? this.help, type: type, defaultValue: defaultValue, value: setValue ? value : this.value,
        min: min, max: max, unit: unit, options: options, sensitive: sensitive, hasDefault: hasDefault, //
        modified: setValue ? hasDefault && !sameValue(value, defaultValue) : modified,
      );

  bool get isNumber => type == 'int' || type == 'number';

  /// القيمة كما يفهمها المستخدم.
  String display(Object? v) {
    if (type == 'bool') return v == true ? 'مفعّل' : 'متوقف';
    if (type == 'enum') {
      for (final o in options) {
        if (o.$1 == '$v') return o.$2;
      }
    }
    if (isNumber && v is num) return '${fmtNum(v)}${unit.isEmpty ? '' : ' $unit'}';
    final s = '${v ?? ''}';
    return s.isEmpty ? 'فارغ' : s;
  }

  String get range {
    if (!isNumber || (min == null && max == null)) return '';
    if (min == null) return 'حتى ${fmtNum(max)}';
    if (max == null) return 'من ${fmtNum(min)}';
    return 'من ${fmtNum(min)} إلى ${fmtNum(max)}';
  }

  /// يحوّل ما كتبه المستخدم إلى قيمة صحيحة، أو رسالة خطأ عربية (لا تُرسل قيمة فارغة كصفر).
  (Object?, String?) parse(String raw) {
    final s = toLatinDigits(raw.trim());
    if (isNumber) {
      if (s.isEmpty) return (null, 'اكتب رقماً');
      final n = type == 'int' ? int.tryParse(s) : num.tryParse(s);
      if (n == null || !n.isFinite) return (null, type == 'int' ? 'رقم صحيح بلا كسور' : 'رقم غير صحيح');
      if ((min != null && n < min!) || (max != null && n > max!)) return (null, 'المسموح $range');
      return (n, null);
    }
    if (type == 'url' && s.isNotEmpty) {
      final u = Uri.tryParse(s);
      if (u == null || u.scheme != 'https' || u.host.isEmpty) return (null, 'رابط يبدأ بـ https');
      return (s, null);
    }
    final t = raw.trim();
    if (max != null && t.length > max!) return (null, 'النص أطول من ${fmtNum(max)} حرف');
    if (min != null && t.length < min!) return (null, 'النص أقصر من ${fmtNum(min)} حرف');
    return (t, null);
  }
}

/// الأرقام العربية (٠١٢) من لوحة المفاتيح تُحوّل لأرقام يفهمها السيرفر.
String toLatinDigits(String s) => s.replaceAllMapped(RegExp('[٠-٩۰-۹]'), (m) {
      final c = m[0]!.codeUnitAt(0);
      return '${c >= 0x06F0 ? c - 0x06F0 : c - 0x0660}';
    }).replaceAll('٫', '.');

bool sameValue(Object? a, Object? b) => a is num && b is num ? a == b : a == b;

class ControlGroup {
  final String id;
  final String title;
  final IconData icon;
  final List<ControlField> fields;
  const ControlGroup({required this.id, required this.title, required this.fields, this.icon = Icons.tune_rounded});

  factory ControlGroup.fromJson(Map<String, dynamic> j) => ControlGroup(
        id: '${j['id']}',
        title: '${j['title'] ?? j['id']}',
        icon: controlIcon('${j['icon'] ?? j['id']}'),
        fields: [for (final f in asMapList(j['fields'])) ControlField.fromJson(f)],
      );

  static List<ControlGroup> listFrom(Map<String, dynamic> data) => [for (final g in asMapList(data['groups'])) ControlGroup.fromJson(g)];
}

/// كل خيارات التحكم المسموحة للمسؤول، محفوظة مؤقتاً لأسماء السجل والجدولة والبحث الشامل.
class ControlCatalog {
  static List<ControlGroup> groups = const [];
  static String _owner = '';
  static Map<String, ControlField> get fields => {for (final g in groups) for (final f in g.fields) f.key: f};

  /// لا يرمي خطأً: من لا يملك الصلاحية يبقى الفهرس فارغاً له.
  static Future<void> load(AdminSession s, {bool force = false}) async {
    if (!s.canAny(kControlPermissions)) {
      groups = const [];
      return;
    }
    final me = '${s.profile?.username ?? ''}|${s.country}';
    if (groups.isNotEmpty && !force && me == _owner) return;
    if (me != _owner) groups = const [];
    _owner = me;
    try {
      groups = ControlGroup.listFrom(await s.api.get('/api/admin/control'));
    } catch (_) {
      // تبقى آخر نسخة معروفة.
    }
  }
}

/// الصلاحيات التي تفتح خياراً واحداً على الأقل في مركز التحكم (السيرفر يعيد المسموح فقط).
const kControlPermissions = [
  'settings.edit', 'limits.manage', 'features.toggle', 'app.critical', 'pricing.edit', 'ridePricing.edit', 'maps.manage', 'versions.manage', 'security.tune', //
  'updates.auto', 'privacy.tune', 'auctions.tune', 'adminApp.security', 'adminApp.identity', 'adminApp.updates', 'words.manage', 'monitor.tune', 'database.tune', 'geo.edit', ...kActionPermissions, //
];

IconData controlIcon(String name) => switch (name) {
      'admin_panel_settings' => Icons.admin_panel_settings_rounded,
      'features' || 'toggle' || 'toggle_on' || 'services' => Icons.toggle_on_rounded,
      'critical' || 'warning' || 'app' || 'power' => Icons.power_settings_new_rounded,
      'pricing' || 'money' || 'coins' || 'prices' || 'payments' => Icons.payments_rounded,
      'listings' || 'listing' || 'market' || 'sell' => Icons.sell_rounded,
      'auction' || 'auctions' || 'gavel' => Icons.gavel_rounded,
      'client' || 'refresh' || 'performance' || 'speed' || 'sync' => Icons.sync_rounded,
      'media' || 'image' || 'photos' => Icons.photo_library_rounded,
      'rides' || 'drivers' || 'car' || 'taxi' || 'local_taxi' => Icons.local_taxi_rounded,
      'jobs' || 'work' => Icons.work_rounded,
      'security' || 'lock' || 'login' || 'auth' => Icons.lock_rounded,
      'versions' || 'update' || 'version' || 'system_update' => Icons.system_update_rounded,
      'chat' || 'social' || 'forum' => Icons.forum_rounded,
      'support' || 'support_agent' => Icons.support_agent_rounded,
      'uploads' || 'upload' => Icons.upload_rounded,
      'messages' || 'campaign' => Icons.campaign_rounded,
      'limits' => Icons.straighten_rounded,
      'storage' => Icons.storage_rounded,
      'users' || 'people' => Icons.people_alt_rounded,
      _ => Icons.tune_rounded,
    };

// ─────────────────────────────── المسودة ───────────────────────────────

/// تغييرات لم تُحفظ بعد. تبقى خارج بيانات السيرفر، فلا يمحوها تحديث الصفحة ولا تعارض الحفظ.
class ControlDraft extends ChangeNotifier {
  final Map<String, ControlField> fields = {};
  final Map<String, Object?> changes = {};
  final Map<String, String> errors = {};

  /// نصوص غير صالحة كما كتبها المستخدم (تُعرض ولا تُرسل).
  final Map<String, String> rawInvalid = {};

  /// يزيد عند تغيير القيم من خارج الحقل نفسه، ليُعاد بناء حقول الكتابة.
  int epoch = 0;

  int get count => {...changes.keys, ...errors.keys}.length;
  bool get dirty => count > 0;
  bool get valid => errors.isEmpty;

  /// يستقبل القيم المحفوظة من السيرفر مع إبقاء المسودة، ويُسقط ما أصبح مطابقاً للمحفوظ.
  void load(Iterable<ControlField> list) {
    fields
      ..clear()
      ..addEntries(list.map((f) => MapEntry(f.key, f)));
    changes.removeWhere((k, v) => !fields.containsKey(k) || sameValue(fields[k]!.value, v));
    errors.removeWhere((k, _) => !fields.containsKey(k));
    rawInvalid.removeWhere((k, _) => !fields.containsKey(k));
    epoch++;
  }

  Object? valueOf(String key) => changes.containsKey(key) ? changes[key] : fields[key]?.value;
  bool isChanged(String key) => changes.containsKey(key) || errors.containsKey(key);

  void set(String key, Object? value, {bool external = false}) {
    errors.remove(key);
    rawInvalid.remove(key);
    if (sameValue(fields[key]?.value, value)) {
      changes.remove(key);
    } else {
      changes[key] = value;
    }
    if (external) epoch++;
    notifyListeners();
  }

  void setText(String key, String raw) {
    final (v, err) = fields[key]!.parse(raw);
    if (err == null) {
      set(key, v);
      return;
    }
    changes.remove(key);
    errors[key] = err;
    rawInvalid[key] = raw;
    notifyListeners();
  }

  void revert(String key) => set(key, fields[key]?.value, external: true);
  void toDefault(String key) => set(key, fields[key]?.defaultValue, external: true);

  void discard() {
    changes.clear();
    errors.clear();
    rawInvalid.clear();
    epoch++;
    notifyListeners();
  }

  List<ChangeRow> get rows => [
        for (final e in changes.entries)
          ChangeRow(fields[e.key]?.label ?? e.key, fields[e.key]?.display(fields[e.key]?.value) ?? '', fields[e.key]?.display(e.value) ?? '${e.value}',
              sensitive: fields[e.key]?.sensitive ?? false),
      ];
}

/// محرر خيار واحد: مفتاح أو رقم أو قائمة أو نص، مع الشرح والافتراضي وعلامة «معدّل» والاستعادة.
class ControlFieldEditor extends StatelessWidget {
  final ControlDraft draft;
  final String fieldKey;
  final bool enabled;
  const ControlFieldEditor({super.key, required this.draft, required this.fieldKey, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) {
        final f = draft.fields[fieldKey];
        if (f == null) return const SizedBox.shrink();
        final v = draft.valueOf(fieldKey);
        final changed = draft.isChanged(fieldKey);
        final accent = Theme.of(context).colorScheme.primary;
        final atDefault = !f.hasDefault || (sameValue(v, f.defaultValue) && !draft.errors.containsKey(fieldKey));
        final title = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(f.label, style: const TextStyle(fontWeight: FontWeight.w800)),
            if (changed) const Pill('لم يُحفظ', color: AdminColors.gold) else if (f.modified) Pill('معدّل', color: accent),
            if (f.sensitive) const Pill('حساس', color: AdminColors.danger),
          ]),
          if (f.help.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(f.help, style: const TextStyle(color: AdminColors.muted, fontSize: 12.5, height: 1.5)),
            ),
        ]);
        final footer = [
          if (f.hasDefault) 'الافتراضي: ${f.display(f.defaultValue)}',
          if (f.range.isNotEmpty) f.range,
        ].join(' • ');
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AdminTheme.radius * 0.7),
            border: Border.all(color: changed ? AdminColors.gold : (Theme.of(context).dividerTheme.color ?? AdminColors.border)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (f.type == 'bool')
              MergeSemantics(
                child: InkWell(
                  onTap: enabled ? () => draft.set(fieldKey, v != true) : null,
                  child: Row(children: [
                    Expanded(child: title),
                    const SizedBox(width: 8),
                    Switch(value: v == true, onChanged: enabled ? (x) => draft.set(fieldKey, x) : null),
                  ]),
                ),
              )
            else ...[
              title,
              const SizedBox(height: 8),
              if (f.type == 'enum')
                DropdownButtonFormField<String>(
                  key: ValueKey('$fieldKey-${draft.epoch}'),
                  initialValue: f.options.any((o) => o.$1 == '$v') ? '$v' : null,
                  isExpanded: true,
                  items: [for (final o in f.options) DropdownMenuItem(value: o.$1, child: Text(o.$2))],
                  onChanged: enabled ? (x) => draft.set(fieldKey, x) : null,
                )
              else
                TextFormField(
                  key: ValueKey('$fieldKey-${draft.epoch}'),
                  initialValue: draft.rawInvalid[fieldKey] ?? '${v ?? ''}',
                  enabled: enabled,
                  keyboardType: switch (f.type) {
                    'int' => TextInputType.numberWithOptions(signed: (f.min ?? 0) < 0),
                    'number' => const TextInputType.numberWithOptions(decimal: true),
                    'url' => TextInputType.url,
                    _ => TextInputType.multiline,
                  },
                  minLines: 1,
                  maxLines: f.type == 'text' ? 4 : 1,
                  textDirection: f.isNumber || f.type == 'url' ? TextDirection.ltr : null,
                  decoration: InputDecoration(suffixText: f.unit.isEmpty ? null : f.unit, errorText: draft.errors[fieldKey]),
                  onChanged: (x) => draft.setText(fieldKey, x),
                ),
            ],
            if (footer.isNotEmpty || changed || !atDefault)
              Row(children: [
                Expanded(child: Text(footer, style: const TextStyle(color: AdminColors.muted, fontSize: 11.5))),
                if (changed && enabled)
                  IconButton(tooltip: 'التراجع عن هذا التغيير', icon: const Icon(Icons.undo_rounded, size: 20), onPressed: () => draft.revert(fieldKey))
                else
                  const SizedBox(height: 32),
                if (!atDefault && enabled)
                  IconButton(tooltip: 'استعادة الافتراضي', icon: const Icon(Icons.settings_backup_restore_rounded, size: 20), onPressed: () => draft.toDefault(fieldKey)),
              ]),
          ]),
        );
      },
    );
  }
}

/// قائمة خيارات مجمعة قابلة للطي، مع بحث ومرشح «المعدّل فقط» يعملان على كل المجموعات.
class ControlGroupsView extends StatelessWidget {
  final ControlDraft draft;
  final List<ControlGroup> groups;
  final String query;
  final bool modifiedOnly;
  final List<Widget> header;
  final List<Widget> footer;

  /// مجموعة واحدة أو صفحة قصيرة: تُفتح المجموعات كلها.
  final bool expanded;
  const ControlGroupsView({
    super.key,
    required this.draft,
    required this.groups,
    this.query = '',
    this.modifiedOnly = false,
    this.header = const [],
    this.footer = const [],
    this.expanded = false,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) {
        final filtering = query.trim().isNotEmpty || modifiedOnly;
        final cards = <Widget>[];
        for (final g in groups) {
          final fields = [
            for (final f in g.fields)
              if ((!modifiedOnly || f.modified || draft.isChanged(f.key)) && matchesArabic('${g.title} ${f.label} ${f.help} ${f.key}', query)) f,
          ];
          if (fields.isEmpty) continue;
          final modified = g.fields.where((f) => f.modified || draft.isChanged(f.key)).length;
          final pending = g.fields.where((f) => draft.isChanged(f.key)).length;
          cards.add(Card(
            clipBehavior: Clip.antiAlias,
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                key: PageStorageKey('cg-${g.id}-$filtering'),
                initiallyExpanded: filtering || expanded,
                leading: Icon(g.icon),
                title: Text(g.title, style: const TextStyle(fontWeight: FontWeight.w900)),
                subtitle: Text(
                  ['${g.fields.length} خيار', if (modified > 0) '$modified معدّل', if (pending > 0) '$pending لم يُحفظ'].join(' • '),
                  style: TextStyle(color: pending > 0 ? AdminColors.gold : AdminColors.muted, fontSize: 12),
                ),
                childrenPadding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                children: [
                  // مخزن مستقل: خانات الكتابة تحفظ موضعها بالمفتاح نفسه الذي تحفظ به المجموعة حالة فتحها، فتتعطل.
                  PageStorage(
                    bucket: PageStorageBucket(),
                    child: Column(children: [for (final f in fields) ControlFieldEditor(key: ValueKey('cf-${f.key}'), draft: draft, fieldKey: f.key)]),
                  ),
                ],
              ),
            ),
          ));
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            ...header,
            if (cards.isEmpty)
              EmptyView(
                query.trim().isNotEmpty ? 'لا يوجد خيار بهذا الاسم' : (modifiedOnly ? 'كل الخيارات على قيمها الافتراضية' : 'لا توجد خيارات متاحة لصلاحياتك'),
                icon: Icons.search_off_rounded,
              ),
            ...cards,
            ...footer,
          ],
        );
      },
    );
  }
}

/// يقسم التغييرات الكبيرة إلى طلبات أصغر من حد السيرفر (24KB و100 عنصر لكل طلب).
List<Map<String, Object?>> splitChanges(Map<String, Object?> all, {int maxBytes = 24000, int maxItems = 100}) {
  final out = <Map<String, Object?>>[];
  var part = <String, Object?>{};
  var size = 0;
  for (final e in all.entries) {
    final n = utf8.encode(jsonEncode({e.key: e.value})).length;
    if (part.isNotEmpty && (size + n > maxBytes || part.length >= maxItems)) {
      out.add(part);
      part = {};
      size = 0;
    }
    part[e.key] = e.value;
    size += n;
  }
  if (part.isNotEmpty) out.add(part);
  return out;
}

// ─────────────────────── شريط الحفظ وملخص التغييرات ───────────────────────

String changesLabel(int n) => switch (n) {
      1 => 'تغيير واحد غير محفوظ',
      2 => 'تغييران غير محفوظين',
      >= 3 && <= 10 => '$n تغييرات غير محفوظة',
      _ => '$n تغييراً غير محفوظ',
    };

/// الشريط السفلي: عدد التغييرات مع تجاهل وحفظ. يختفي عند عدم وجود تغييرات.
class SaveBar extends StatelessWidget {
  final int count;
  final int errors;
  final bool busy;
  final VoidCallback onDiscard;
  final VoidCallback onSave;
  final Widget? extra;
  const SaveBar({super.key, required this.count, required this.onDiscard, required this.onSave, this.errors = 0, this.busy = false, this.extra});

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox.shrink();
    return Material(
      color: Theme.of(context).canvasColor,
      elevation: 12,
      child: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: AdminColors.gold, width: 1.5))),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Icon(Icons.edit_note_rounded, color: AdminColors.gold),
              const SizedBox(width: 8),
              Expanded(child: Text(changesLabel(count), style: const TextStyle(fontWeight: FontWeight.w800))),
              if (errors > 0) Text('صحّح $errors أولاً', style: const TextStyle(color: AdminColors.danger, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: busy ? null : onDiscard, child: const Text('تجاهل'))),
              if (extra != null) ...[const SizedBox(width: 8), extra!],
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: busy || errors > 0 ? null : onSave,
                  icon: const Icon(Icons.save_rounded),
                  label: Text(busy ? 'جاري الحفظ...' : 'حفظ'),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

class ChangeRow {
  final String label;
  final String from;
  final String to;
  final bool sensitive;

  /// قيمة أخفاها السيرفر لأن القارئ لا يملك صلاحيتها.
  final bool hidden;
  const ChangeRow(this.label, this.from, this.to, {this.sensitive = false, this.hidden = false});

  /// صفوف من السيرفر؛ تُعرض القيم بوحداتها وأسماء اختياراتها إن كان الخيار معروفاً.
  static List<ChangeRow> fromJson(Object? list) {
    final known = ControlCatalog.fields;
    return [
      for (final c in asMapList(list))
        ChangeRow(
          '${c['label'] ?? c['key']}',
          known['${c['key']}']?.display(c['from']) ?? readableValue(c['from']),
          known['${c['key']}']?.display(c['to']) ?? readableValue(c['to']),
          hidden: c['hidden'] == true,
        ),
    ];
  }
}

/// قيمة عامة من السيرفر بصيغة مفهومة.
String readableValue(Object? v) {
  if (v is Map && v.isNotEmpty && v.keys.every(const {'color', 'scale', 'bold', 'hidden'}.contains)) return lookText(v);
  if (v == null) return 'الافتراضي';
  if (v is bool) return v ? 'مفعّل' : 'متوقف';
  if (v is num) return fmtNum(v);
  if (v is List) {
    final parts = [
      for (final x in v)
        x is Map ? '${x['label'] ?? x['title'] ?? x['id'] ?? ''}${x['visible'] == false ? ' (مخفي)' : ''}${x['active'] == false ? ' (معطّل)' : ''}' : '$x',
    ];
    return parts.isEmpty ? 'فارغ' : parts.join('، ');
  }
  if (v is Map) return '${v.length} قيمة';
  final s = '$v';
  return s.isEmpty ? 'فارغ' : s;
}

/// سطر «من ← إلى».
class ChangeTile extends StatelessWidget {
  final ChangeRow row;
  const ChangeTile(this.row, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 6, children: [
          Text(row.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
          if (row.sensitive) const Pill('حساس', color: AdminColors.danger),
        ]),
        const SizedBox(height: 2),
        if (row.hidden)
          const Text('قيمة مخفية: لا تملك صلاحيتها', style: TextStyle(color: AdminColors.muted, fontSize: 12.5))
        else
          Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'من ', style: TextStyle(color: AdminColors.muted)),
            TextSpan(text: row.from, style: const TextStyle(color: AdminColors.muted, decoration: TextDecoration.lineThrough)),
            const TextSpan(text: '  ←  إلى ', style: TextStyle(color: AdminColors.muted)),
            TextSpan(text: row.to, style: const TextStyle(color: AdminColors.primary, fontWeight: FontWeight.w800)),
          ]),
          style: const TextStyle(fontSize: 12.5),
        ),
      ]),
    );
  }
}

/// ملخص قبل الحفظ مع ملاحظة اختيارية. يعيد الملاحظة (قد تكون فارغة)، أو null عند الإلغاء.
Future<String?> showChangeSummary(BuildContext context, List<ChangeRow> rows, {String title = 'مراجعة قبل الحفظ', String ok = 'حفظ', bool withNote = true}) {
  return showDialog<String>(context: context, builder: (_) => _SummaryDialog(rows: rows, title: title, ok: ok, withNote: withNote));
}

class _SummaryDialog extends StatefulWidget {
  final List<ChangeRow> rows;
  final String title;
  final String ok;
  final bool withNote;
  const _SummaryDialog({required this.rows, required this.title, required this.ok, required this.withNote});

  @override
  State<_SummaryDialog> createState() => _SummaryDialogState();
}

class _SummaryDialogState extends State<_SummaryDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final r in widget.rows) ChangeTile(r),
            if (widget.withNote) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _note,
                maxLength: 200,
                decoration: const InputDecoration(labelText: 'ملاحظة (اختيارية)', helperText: 'تظهر في سجل التغييرات'),
              ),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(context, _note.text.trim()), child: Text(widget.ok)),
      ],
    );
  }
}

// ─────────────────────────── حارس الخروج ───────────────────────────

/// يعرف الصفحات المفتوحة التي فيها تغييرات غير محفوظة. كل تنقل داخل التطبيق
/// (الشريط الفرعي، القائمة الجانبية، البحث، زر الرجوع) يسأله قبل المغادرة.
class UnsavedGuard {
  static final List<_UnsavedScopeState> _open = [];

  static Iterable<_UnsavedScopeState> get _dirty => _open.where((s) => s.mounted && s.widget.count > 0);
  static bool get dirty => _dirty.isNotEmpty;

  /// صحيح إن لم توجد تغييرات، أو وافق المستخدم على التخلي عنها.
  static Future<bool> canLeave() => _ask(_dirty.toList());

  static Future<bool> _ask(List<_UnsavedScopeState> scopes) async {
    if (scopes.isEmpty) return true;
    final n = scopes.fold<int>(0, (a, s) => a + s.widget.count);
    final leave = await showDialog<bool>(
      context: scopes.last.context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded, color: AdminColors.gold),
        title: const Text('الخروج دون حفظ؟'),
        content: Text('لديك ${changesLabel(n)}. إذا خرجت الآن فستضيع.', textAlign: TextAlign.center),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('خروج دون حفظ', style: TextStyle(color: AdminColors.danger)),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('البقاء')),
        ],
      ),
    );
    if (leave != true) return false;
    for (final s in scopes) {
      if (s.mounted) s.widget.onDiscard();
    }
    return true;
  }
}

/// يلف صفحة فيها مسودة: يسجلها في [UnsavedGuard] ويمنع زر الرجوع ما دامت فيها تغييرات.
class UnsavedScope extends StatefulWidget {
  final int count;
  final VoidCallback onDiscard;
  final Widget child;
  const UnsavedScope({super.key, required this.count, required this.onDiscard, required this.child});

  @override
  State<UnsavedScope> createState() => _UnsavedScopeState();
}

class _UnsavedScopeState extends State<UnsavedScope> {
  @override
  void initState() {
    super.initState();
    UnsavedGuard._open.add(this);
  }

  @override
  void dispose() {
    UnsavedGuard._open.remove(this);
    super.dispose();
  }

  Future<void> _onPop(bool didPop, Object? _) async {
    if (didPop) return;
    // القائمة الجانبية مفتوحة: زر الرجوع يغلقها فقط.
    final scaffold = Scaffold.maybeOf(context);
    if (scaffold?.isDrawerOpen ?? false) return scaffold!.closeDrawer();
    if (!await UnsavedGuard._ask([this]) || !mounted) return;
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(canPop: widget.count == 0, onPopInvokedWithResult: _onPop, child: widget.child);
}

// ─────────────────────────── نماذج بمسودة ───────────────────────────

/// نموذج يعود لقيمه المحفوظة عند «تجاهل»: يُعاد بناؤه بمفتاح جديد.
class Resettable extends StatefulWidget {
  final Widget Function(Key key, VoidCallback reset) builder;
  const Resettable({super.key, required this.builder});

  @override
  State<Resettable> createState() => _ResettableState();
}

class _ResettableState extends State<Resettable> {
  int _epoch = 0;

  @override
  Widget build(BuildContext context) => widget.builder(ValueKey(_epoch), () => setState(() => _epoch++));
}

/// سلوك مشترك للنماذج: مقارنة القيم الحالية بالمحفوظة وإرسال الأجزاء المتغيرة فقط.
mixin DraftState<T extends StatefulWidget> on State<T> {
  /// القيم الحالية كما تُرسل للسيرفر.
  Map<String, dynamic> body();
  Map<String, String> _saved = const {};
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _saved = _encoded();
  }

  Map<String, String> _encoded() => {for (final e in body().entries) e.key: jsonEncode(e.value)};

  Map<String, dynamic> get changed => {
        for (final e in body().entries)
          if (_saved[e.key] != jsonEncode(e.value)) e.key: e.value,
      };

  void touch() {
    if (mounted) setState(() {});
  }

  Future<bool> sendDraft(AdminSession session, Future<void> Function(Map<String, dynamic> changed) send, {String success = 'تم الحفظ'}) async {
    if (busy) return false;
    setState(() => busy = true);
    final now = _encoded();
    final ok = await runAction(context, session, () => send(changed), success: success);
    if (!mounted) return ok;
    setState(() {
      busy = false;
      if (ok) _saved = now;
    });
    return ok;
  }
}

/// مفاتيح مركبة «أ.ب» ← كائنات متداخلة، لإرسال الحقول المتغيرة فقط داخل كل عنصر.
Map<String, dynamic> nestKeys(Map<String, dynamic> flat) {
  final out = <String, dynamic>{};
  for (final e in flat.entries) {
    final i = e.key.indexOf('.');
    (out.putIfAbsent(e.key.substring(0, i), () => <String, dynamic>{}) as Map)[e.key.substring(i + 1)] = e.value;
  }
  return out;
}

/// رقم من حقل نصي: يعيد null إن كان فارغاً أو غير صالح أو خارج المدى (لا يتحول إلى صفر أبداً).
num? readNum(String text, {num min = 0, num max = double.infinity, bool whole = false}) {
  final v = num.tryParse(toLatinDigits(text.trim()));
  if (v == null || !v.isFinite || v < min || v > max || (whole && v != v.roundToDouble())) return null;
  return whole ? v.toInt() : v;
}

/// وصف مقروء لشكل نص.
String lookText(Object? raw) {
  if (raw is! Map || raw.isEmpty) return 'شكل التطبيق الأصلي';
  return [
    if (raw['hidden'] == true) 'مخفي',
    if (raw['color'] != null) 'لون ${ltr('${raw['color']}')}',
    if (raw['scale'] is num) 'حجم ${((raw['scale'] as num) * 100).round()}%',
    if (raw['bold'] is bool) raw['bold'] == true ? 'عريض' : 'عادي',
  ].join('، ');
}
