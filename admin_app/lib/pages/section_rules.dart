import 'package:flutter/material.dart';

import '../session.dart';
import '../ui.dart';
import 'color_picker.dart';
import 'country_rules.dart' show pickCountries;

/// ما يعرفه الخادم عن قواعد ظهور الأقسام: أسماء الدول وأنواع الحسابات والمستخدمين المختارين.
class AccessNames {
  final Map<String, String> countries, accounts, people;
  const AccessNames({required this.countries, required this.accounts, required this.people});
}

List<String> _strings(Object? v) => [if (v is List) for (final x in v) '$x'];

/// وصف القاعدة في سطر واحد.
String accessSummary(Object? rule, AccessNames names) {
  final r = asMap(rule);
  final countries = _strings(r['countries']), accounts = _strings(r['accounts']), users = _strings(r['users']);
  final parts = [
    if (countries.isNotEmpty) countries.length > 3 ? '${countries.length} دول' : [for (final c in countries) names.countries[c] ?? c].join('، '),
    if (accounts.isNotEmpty) [for (final a in accounts) names.accounts[a] ?? a].join('، '),
    if (r['verified'] == true) 'الموثقون',
  ];
  final base = parts.join(' • ');
  if (users.isEmpty) return base.isEmpty ? 'الجميع' : base;
  final people = users.length == 1 ? 'مستخدم واحد' : '${users.length} مستخدمين';
  return base.isEmpty ? '$people فقط' : '$base، ومعهم $people';
}

/// نافذة «من يرى القسم». تعيد القاعدة، أو خريطة فارغة للجميع، أو null إن أُلغيت.
Future<Map<String, dynamic>?> editAccess(BuildContext context, {required AdminSession session, required String title, required Object? rule, required AccessNames names}) =>
    showDialog<Map<String, dynamic>>(context: context, builder: (_) => _AccessDialog(session: session, title: title, rule: asMap(rule), names: names));

class _AccessDialog extends StatefulWidget {
  final AdminSession session;
  final String title;
  final Map<String, dynamic> rule;
  final AccessNames names;
  const _AccessDialog({required this.session, required this.title, required this.rule, required this.names});

  @override
  State<_AccessDialog> createState() => _AccessDialogState();
}

class _AccessDialogState extends State<_AccessDialog> {
  late List<String> _countries = _strings(widget.rule['countries']);
  late final Set<String> _accounts = _strings(widget.rule['accounts']).toSet();
  late bool _verified = widget.rule['verified'] == true;
  late final List<String> _users = _strings(widget.rule['users']);
  int _pick = 0;

  Map<String, dynamic> get _value => {'countries': _countries, 'accounts': [..._accounts], 'verified': _verified, 'users': _users};
  bool get _open => _countries.isEmpty && _accounts.isEmpty && !_verified && _users.isEmpty;

  /// البحث عن مستخدم يحتاج صلاحية رؤية المستخدمين، ويرفضه الخادم بدونها.
  bool get _canFind => widget.session.can('users.view');

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('يظهر لـ: ${accessSummary(_value, widget.names)}', style: const TextStyle(fontWeight: FontWeight.w800, color: AdminColors.primary)),
              const SizedBox(height: 4),
              const Text('ما تحدده هنا يجتمع: من الدولة ومن نوع الحساب معاً. والقسم المخفي يرفضه الخادم أيضاً.', style: TextStyle(color: AdminColors.muted, fontSize: 12.5)),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.public_rounded),
                title: const Text('دول محددة'),
                subtitle: Text(_countries.isEmpty ? 'كل الدول' : [for (final c in _countries) widget.names.countries[c] ?? c].join('، ')),
                trailing: _countries.isEmpty ? const Icon(Icons.chevron_right_rounded) : IconButton(tooltip: 'كل الدول', icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _countries = [])),
                onTap: () async {
                  final r = await pickCountries(context, widget.session, _countries);
                  if (r != null && mounted) setState(() => _countries = r);
                },
              ),
              const Text('نوع الحساب', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final e in widget.names.accounts.entries)
                  FilterChip(label: Text(e.value), selected: _accounts.contains(e.key), onSelected: (v) => setState(() => v ? _accounts.add(e.key) : _accounts.remove(e.key))),
              ]),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('الموثقون فقط'), value: _verified, onChanged: (v) => setState(() => _verified = v)),
              const Text('مستخدمون محددون', style: TextStyle(fontWeight: FontWeight.w700)),
              const Text('يرون القسم دائماً. وإن لم تحدد شرطاً آخر فهو لهم وحدهم.', style: TextStyle(color: AdminColors.muted, fontSize: 12.5)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final u in _users) InputChip(label: Text(widget.names.people[u] ?? u), onDeleted: () => setState(() => _users.remove(u))),
              ]),
              const SizedBox(height: 6),
              if (_canFind)
                UserPickerField(
                  key: ValueKey(_pick),
                  session: widget.session,
                  label: 'أضف مستخدماً',
                  onSelected: (u) {
                    final id = '${u?['userId'] ?? ''}';
                    if (id.isEmpty) return;
                    setState(() {
                      widget.names.people[id] = '${u!['name'] ?? ''}'.isEmpty ? 'بدون اسم' : '${u['name']}';
                      if (!_users.contains(id)) _users.add(id);
                      _pick++;
                    });
                  },
                )
              else
                const Text('إضافة مستخدم تحتاج صلاحية «عرض المستخدمين».', style: TextStyle(color: AdminColors.muted, fontSize: 12.5)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, _open ? <String, dynamic>{} : _value), child: const Text('تطبيق')),
        ],
      );
}

/// صف في قائمة تُرتب بالأسهم: اسم وشرح وعنصر تحكم.
class OrderRow extends StatelessWidget {
  final String title, subtitle;
  final VoidCallback? up, down;
  final Widget? trailing;
  const OrderRow({super.key, required this.title, this.subtitle = '', this.up, this.down, this.trailing});

  @override
  Widget build(BuildContext context) => Row(children: [
        IconButton(visualDensity: VisualDensity.compact, tooltip: 'أعلى', icon: const Icon(Icons.keyboard_arrow_up_rounded), onPressed: up),
        IconButton(visualDensity: VisualDensity.compact, tooltip: 'أسفل', icon: const Icon(Icons.keyboard_arrow_down_rounded), onPressed: down),
        const SizedBox(width: 4),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (subtitle.isNotEmpty) Text(subtitle, style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
          ]),
        ),
        if (trailing != null) trailing!,
      ]);
}

/// مظهر خاص لقسم رئيسي أو شريط فرعياته أو فرعي واحد. تعيد ما ضُبط، أو خريطة فارغة ليتبع الاستوديو، أو null إن أُلغيت.
Future<Map<String, dynamic>?> editLook(BuildContext context, {required String title, required Object? look}) =>
    showDialog<Map<String, dynamic>>(context: context, builder: (_) => _LookDialog(title: title, look: asMap(look)));

class _LookDialog extends StatefulWidget {
  final String title;
  final Map<String, dynamic> look;
  const _LookDialog({required this.title, required this.look});

  @override
  State<_LookDialog> createState() => _LookDialogState();
}

class _LookDialogState extends State<_LookDialog> {
  late final Map<String, dynamic> _l = {...widget.look};
  static const _colors = {'bg': 'لون القسم', 'ink': 'لون الاسم والرمز', 'pickBg': 'لونه وهو مختار', 'pickInk': 'لون الاسم وهو مختار'};
  static const _sizes = {'text': ('حجم الاسم', 9.0, 26.0, 13.0), 'icon': ('حجم الرمز', 10.0, 60.0, 20.0), 'radius': ('الاستدارة', 0.0, 40.0, 13.0)};

  Color? _color(String k) => _l[k] is String ? Color(0xFF000000 | int.parse('${_l[k]}'.substring(1), radix: 16)) : null;

  /// عينة حية للشكل قبل الحفظ.
  Widget _sample(bool on) {
    final ink = _color(on ? 'pickInk' : 'ink') ?? (on ? Colors.white : Theme.of(context).colorScheme.onSurface);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: _color(on ? 'pickBg' : 'bg') ?? (on ? AdminColors.primary : AdminColors.surface),
        borderRadius: BorderRadius.circular((_l['radius'] as num? ?? 13).toDouble()),
        border: Border.all(color: AdminColors.muted.withValues(alpha: 0.3)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (_l['hideIcon'] != true) Icon(Icons.category_rounded, color: ink, size: (_l['icon'] as num? ?? 20).toDouble()),
        if (_l['hideIcon'] != true && _l['hideName'] != true) const SizedBox(width: 6),
        if (_l['hideName'] != true) Text(on ? 'مختار' : 'القسم', style: TextStyle(color: ink, fontSize: (_l['text'] as num? ?? 13).toDouble(), fontWeight: FontWeight.w800)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 8, children: [_sample(false), _sample(true)]),
              for (final e in _colors.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(e.value),
                  subtitle: Text(_l[e.key] == null ? 'كما في الاستوديو' : ltr(_l[e.key])),
                  leading: CircleAvatar(radius: 15, backgroundColor: _color(e.key) ?? AdminColors.muted.withValues(alpha: 0.2)),
                  trailing: _l[e.key] == null ? null : IconButton(tooltip: 'كما في الاستوديو', icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _l.remove(e.key))),
                  onTap: () async {
                    final c = await showAdminColorPicker(context, initial: '${_l[e.key] ?? ''}', title: e.value);
                    if (c != null && mounted) setState(() => c.isEmpty ? _l.remove(e.key) : _l[e.key] = c.toUpperCase());
                  },
                ),
              for (final MapEntry(key: k, value: (name, min, max, start)) in _sizes.entries) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(name),
                  subtitle: Text(_l[k] == null ? 'كما في الاستوديو' : '${_l[k]}'),
                  value: _l[k] != null,
                  onChanged: (v) => setState(() => v ? _l[k] = start : _l.remove(k)),
                ),
                if (_l[k] != null) Slider(min: min, max: max, divisions: ((max - min) * 2).round(), value: (_l[k] as num).toDouble().clamp(min, max), onChanged: (v) => setState(() => _l[k] = (v * 2).round() / 2)),
              ],
              // لا يُخفى الاثنان معاً، وإلا اختفى القسم.
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('إظهار الاسم'), value: _l['hideName'] != true, onChanged: (v) => setState(() => v ? _l.remove('hideName') : (_l..remove('hideIcon'))['hideName'] = true)),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('إظهار الرمز'), value: _l['hideIcon'] != true, onChanged: (v) => setState(() => v ? _l.remove('hideIcon') : (_l..remove('hideName'))['hideIcon'] = true)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, <String, dynamic>{}), child: const Text('كما في الاستوديو')),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, _l), child: const Text('تم')),
        ],
      );
}
