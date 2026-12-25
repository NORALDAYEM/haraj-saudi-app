import 'package:flutter/material.dart';

import '../session.dart';
import '../ui.dart';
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
