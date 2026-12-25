import 'package:flutter/material.dart';

import '../api.dart';
import '../control_kit.dart';
import '../session.dart';
import '../flag.dart';
import '../ui.dart';
import 'country_rules.dart';

/// قيود حساب إداري: انتهاء مؤقت للصلاحية وحدود منح العملات. مشترك بين المسؤولين والمشرفين.
class AccessLimits {
  DateTime? expiresAt;
  final TextEditingController perDay;
  final TextEditingController perGrant;
  final String _savedExpiry;
  final String _savedDay;
  final String _savedGrant;

  /// نطاق الدول (فارغ = كل الدول)، والقراءة فقط، وحد العمليات اليومي، وساعات العمل بتوقيت الرياض.
  List<String> countries;

  /// أقسام الدعم التي يعالجها (فارغ = كل ما يسمح به دوره).
  List<String> support;
  bool readOnly;
  final TextEditingController actions;
  int? from;
  int? to;
  late final String _savedScope = _scope;

  AccessLimits._(this.expiresAt, String day, String grant, this.countries, this.support, this.readOnly, String acts, this.from, this.to)
      : _savedExpiry = expiresAt?.toIso8601String() ?? '',
        _savedDay = day,
        _savedGrant = grant,
        perDay = TextEditingController(text: day),
        perGrant = TextEditingController(text: grant),
        actions = TextEditingController(text: acts) {
    _savedScope;
  }

  factory AccessLimits.from(Map<String, dynamic> account) {
    final l = asMap(account['limits']);
    String n(Object? v) => v is num && v > 0 ? '${v.toInt()}' : '';
    return AccessLimits._(DateTime.tryParse('${account['accessExpiresAt'] ?? ''}')?.toUtc(), n(l['coinsPerDay']), n(l['coinsPerGrant']),
        [for (final c in l['countries'] as List? ?? const []) '$c'], [for (final c in l['support'] as List? ?? const []) '$c'], l['readOnly'] == true, n(l['actionsPerDay']), (asMap(l['hours'])['from'] as num?)?.toInt(), (asMap(l['hours'])['to'] as num?)?.toInt());
  }

  void dispose() {
    perDay.dispose();
    perGrant.dispose();
    actions.dispose();
  }

  bool get expiryChanged => (expiresAt?.toIso8601String() ?? '') != _savedExpiry;
  bool get limitsChanged => perDay.text.trim() != _savedDay || perGrant.text.trim() != _savedGrant;
  String get _scope => '${([...countries]..sort()).join(',')}|${([...support]..sort()).join(',')}|$readOnly|${actions.text.trim()}|$from|$to';
  bool get scopeChanged => _scope != _savedScope;
  int get changes => (expiryChanged ? 1 : 0) + (limitsChanged ? 1 : 0) + (scopeChanged ? 1 : 0);

  static int? _coins(TextEditingController c) => c.text.trim().isEmpty ? 0 : int.tryParse(toLatinDigits(c.text.trim()));

  String? get error {
    final d = _coins(perDay);
    final g = _coins(perGrant);
    if (d == null || g == null || d < 0 || g < 0) return 'حد العملات رقم صحيح، أو اتركه فارغاً لبلا حد';
    if (_coins(actions) == null || _coins(actions)! < 0) return 'حد العمليات رقم صحيح، أو اتركه فارغاً لبلا حد';
    if ((from == null) != (to == null)) return 'حدد بداية ساعات العمل ونهايتها';
    if (from != null && from == to) return 'بداية ساعات العمل غير نهايتها';
    if (d > 0 && g > d) return 'حد المنحة الواحدة أكبر من الحد اليومي';
    if (expiryChanged && expiresAt != null && !expiresAt!.isAfter(DateTime.now().toUtc())) return 'وقت انتهاء الصلاحية يجب أن يكون في المستقبل';
    return null;
  }

  /// المتغير فقط ما لم تُطلب القيم كلها ([all]).
  Map<String, dynamic> body({bool all = false}) => {
        if (all || expiryChanged) 'accessExpiresAt': expiresAt?.toIso8601String(),
        if (all || limitsChanged || scopeChanged)
          'limits': {
            'coinsPerDay': _coins(perDay) ?? 0,
            'coinsPerGrant': _coins(perGrant) ?? 0,
            if (all || scopeChanged) ...{
              'countries': countries,
              'support': support,
              'readOnly': readOnly,
              'actionsPerDay': _coins(actions) ?? 0,
              'hours': from == null ? null : {'from': from, 'to': to},
            },
          },
      };
}

/// اختيار أقسام الدعم من القائمة نفسها التي يديرها مركز التحكم.
Future<List<String>?> pickSupport(BuildContext context, AdminSession session, List<String> selected) async {
  final Map<String, dynamic> all;
  try {
    all = asMap((await session.guard(() => session.api.get('/api/admin/roles')))['supportCategories']);
  } catch (e) {
    if (context.mounted) showMsg(context, adminError(e), error: true);
    return null;
  }
  if (!context.mounted) return null;
  final on = selected.toSet();
  return showDialog<List<String>>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('أقسام الدعم'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('بلا اختيار: كل ما يسمح به دوره.', style: TextStyle(color: AdminColors.muted, fontSize: 12)),
            for (final e in all.entries)
              CheckboxListTile(contentPadding: EdgeInsets.zero, value: on.contains(e.key), title: Text('${e.value}'), onChanged: (v) => set(() => v == true ? on.add(e.key) : on.remove(e.key))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, on.toList()), child: const Text('اختيار')),
        ],
      ),
    ),
  );
}

class AccessLimitsFields extends StatelessWidget {
  final AccessLimits value;
  final VoidCallback onChanged;
  final AdminSession session;
  /// الدولة تُختار أعلى النافذة عند إضافة مدير دولة، فلا تتكرر هنا.
  final bool pickCountry;
  const AccessLimitsFields({super.key, required this.session, required this.value, required this.onChanged, this.pickCountry = true});

  @override
  Widget build(BuildContext context) {
    Widget coins(TextEditingController c, String label) => Expanded(
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            onChanged: (_) => onChanged(),
            decoration: InputDecoration(labelText: label, hintText: 'بلا حد', suffixText: 'عملة'),
          ),
        );
    Widget hour(String label, int? v, void Function(int?) set) => Expanded(
          child: DropdownButtonFormField<int?>(
            initialValue: v,
            isExpanded: true,
            decoration: InputDecoration(labelText: label),
            items: [const DropdownMenuItem(value: null, child: Text('كل الوقت')), for (var h = 0; h < 24; h++) DropdownMenuItem(value: h, child: Text('$h:00'))],
            onChanged: (x) {
              set(x);
              onChanged();
            },
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('المدة والحدود'),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.timer_rounded),
        title: const Text('انتهاء الصلاحية المؤقت'),
        subtitle: Text(value.expiresAt == null ? 'دائمة، اضغط لتحديد موعد انتهاء' : 'تنتهي ${fmtRiyadh(value.expiresAt!.toIso8601String())} بتوقيت الرياض'),
        trailing: value.expiresAt == null
            ? const Icon(Icons.edit_calendar_rounded)
            : IconButton(
                tooltip: 'جعلها دائمة',
                icon: const Icon(Icons.close_rounded),
                onPressed: () {
                  value.expiresAt = null;
                  onChanged();
                },
              ),
        onTap: () async {
          final t = await pickRiyadhTime(context, initial: value.expiresAt);
          if (t == null) return;
          value.expiresAt = t;
          onChanged();
        },
      ),
      const SizedBox(height: 6),
      Row(children: [coins(value.perDay, 'حد المنح اليومي'), const SizedBox(width: 8), coins(value.perGrant, 'حد المنحة الواحدة')]),
      const Padding(
        padding: EdgeInsets.only(top: 4),
        child: Text('يسري الحد على منح العملات فقط لمن يملك صلاحيتها. الفارغ يعني بلا حد.', style: TextStyle(color: AdminColors.muted, fontSize: 12)),
      ),
      const SizedBox(height: 12),
      if (pickCountry) ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.public_rounded),
        title: const Text('الدول التي يعمل عليها'),
        subtitle: value.countries.isEmpty ? const Text('كل الدول') : Wrap(spacing: 8, runSpacing: 4, children: [for (final c in value.countries) FlagImage(c, size: 18)]),
        trailing: const Icon(Icons.edit_location_alt_rounded),
        onTap: () async {
          final r = await pickCountries(context, session, value.countries);
          if (r == null) return;
          value.countries = r;
          onChanged();
        },
      ),
      if (pickCountry && value.countries.isNotEmpty)
        const Text('يعمل كمدير لهذه الدول وحدها: مستخدموها وإعلاناتها وطلباتها، ويعدّل واجهة تطبيقها وأسعارها ونصوصها وأقسامها حسب صلاحياته بعد اختيار الدولة من أعلى التطبيق. ما يخص كل الدول (المفاتيح، المدفوعات، المسؤولون...) لا يصله.', style: TextStyle(color: AdminColors.muted, fontSize: 12)),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.support_agent_rounded),
        title: const Text('أقسام الدعم التي يعالجها'),
        subtitle: Text(value.support.isEmpty ? 'كل ما يسمح به دوره' : 'محصور في ${value.support.length} من الأقسام'),
        trailing: const Icon(Icons.edit_rounded),
        onTap: () async {
          final r = await pickSupport(context, session, value.support);
          if (r == null) return;
          value.support = r;
          onChanged();
        },
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: value.readOnly,
        onChanged: (v) {
          value.readOnly = v;
          onChanged();
        },
        title: const Text('قراءة فقط'),
        subtitle: const Text('يعرض ما تسمح به صلاحياته ولا يعدّل شيئاً'),
      ),
      TextField(
        controller: value.actions,
        keyboardType: TextInputType.number,
        onChanged: (_) => onChanged(),
        decoration: const InputDecoration(labelText: 'أقصى عدد تعديلات في اليوم', hintText: 'بلا حد', suffixText: 'عملية'),
      ),
      const SizedBox(height: 12),
      Row(children: [
        hour('يعمل من الساعة', value.from, (v) => value.from = v),
        const SizedBox(width: 8),
        hour('إلى الساعة', value.to, (v) => value.to = v),
      ]),
      const Padding(padding: EdgeInsets.only(top: 4, bottom: 8), child: Text('بتوقيت الرياض. خارج هذه الساعات يُرفض أي طلب منه.', style: TextStyle(color: AdminColors.muted, fontSize: 12))),
      if (value.error != null) Text(value.error!, style: const TextStyle(color: AdminColors.danger)),
    ]);
  }
}
