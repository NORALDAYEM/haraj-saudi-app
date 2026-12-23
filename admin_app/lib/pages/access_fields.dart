import 'package:flutter/material.dart';

import '../control_kit.dart';
import '../ui.dart';

/// قيود حساب إداري: انتهاء مؤقت للصلاحية وحدود منح العملات. مشترك بين المسؤولين والمشرفين.
class AccessLimits {
  DateTime? expiresAt;
  final TextEditingController perDay;
  final TextEditingController perGrant;
  final String _savedExpiry;
  final String _savedDay;
  final String _savedGrant;

  AccessLimits._(this.expiresAt, String day, String grant)
      : _savedExpiry = expiresAt?.toIso8601String() ?? '',
        _savedDay = day,
        _savedGrant = grant,
        perDay = TextEditingController(text: day),
        perGrant = TextEditingController(text: grant);

  factory AccessLimits.from(Map<String, dynamic> account) {
    final l = asMap(account['limits']);
    String n(Object? v) => v is num && v > 0 ? '${v.toInt()}' : '';
    return AccessLimits._(DateTime.tryParse('${account['accessExpiresAt'] ?? ''}')?.toUtc(), n(l['coinsPerDay']), n(l['coinsPerGrant']));
  }

  void dispose() {
    perDay.dispose();
    perGrant.dispose();
  }

  bool get expiryChanged => (expiresAt?.toIso8601String() ?? '') != _savedExpiry;
  bool get limitsChanged => perDay.text.trim() != _savedDay || perGrant.text.trim() != _savedGrant;
  int get changes => (expiryChanged ? 1 : 0) + (limitsChanged ? 1 : 0);

  static int? _coins(TextEditingController c) => c.text.trim().isEmpty ? 0 : int.tryParse(toLatinDigits(c.text.trim()));

  String? get error {
    final d = _coins(perDay);
    final g = _coins(perGrant);
    if (d == null || g == null || d < 0 || g < 0) return 'حد العملات رقم صحيح، أو اتركه فارغاً لبلا حد';
    if (d > 0 && g > d) return 'حد المنحة الواحدة أكبر من الحد اليومي';
    if (expiryChanged && expiresAt != null && !expiresAt!.isAfter(DateTime.now().toUtc())) return 'وقت انتهاء الصلاحية يجب أن يكون في المستقبل';
    return null;
  }

  /// المتغير فقط ما لم تُطلب القيم كلها ([all]).
  Map<String, dynamic> body({bool all = false}) => {
        if (all || expiryChanged) 'accessExpiresAt': expiresAt?.toIso8601String(),
        if (all || limitsChanged) 'limits': {'coinsPerDay': _coins(perDay) ?? 0, 'coinsPerGrant': _coins(perGrant) ?? 0},
      };
}

class AccessLimitsFields extends StatelessWidget {
  final AccessLimits value;
  final VoidCallback onChanged;
  const AccessLimitsFields({super.key, required this.value, required this.onChanged});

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
      if (value.error != null) Text(value.error!, style: const TextStyle(color: AdminColors.danger)),
    ]);
  }
}
