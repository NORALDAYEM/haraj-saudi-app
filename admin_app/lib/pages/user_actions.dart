import 'package:flutter/material.dart';

import '../control_kit.dart' show toLatinDigits;
import '../session.dart';
import '../ui.dart';
import 'control_center.dart';

/// إجراءات المستخدمين (act.* في الخادم): كل مجموعة تظهر لمن يملك صلاحيتها فقط.
const _sections = [
  ControlSection('الإعلانات', Icons.sell_rounded, {
    'act.publish': '', 'act.editListing': '', 'act.deleteListing': '', 'act.bump': '', 'act.feature': '', 'act.toAuction': '', 'act.buy': '', 'act.askSeller': '', //
  }),
  ControlSection('التواصل', Icons.forum_rounded, {'act.follow': '', 'act.chatMedia': '', 'act.editComment': '', 'act.deleteComment': '', 'act.pinComment': ''}),
  ControlSection('الحساب', Icons.manage_accounts_rounded, {'act.changeName': '', 'act.changePhoto': '', 'act.editBio': '', 'act.changePhone': '', 'act.becomePartner': '', 'act.manageStaff': ''}),
  ControlSection('الوظائف', Icons.work_rounded, {'act.postJob': '', 'act.applyJob': '', 'act.addCv': '', 'act.inviteCandidate': ''}),
  ControlSection('الخدمة', Icons.support_agent_rounded, {'act.rateRide': '', 'act.useDebts': '', 'act.askSupport': ''}),
];

class UserActionsPage extends StatelessWidget {
  final AdminSession session;
  const UserActionsPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) => ControlCenterPage(
        session: session,
        sections: _sections,
        intro: 'حدد من يستطيع كل إجراء في تطبيق المستخدمين. «متوقف» يخفي الزر ويرفضه الخادم، و«الموثقون فقط» يطلب توثيق الهوية. لمنع مستخدم واحد افتح صفحته من «المستخدمون».',
      );
}

/// وصف القيد الساري على المستخدم، أو null إن لم يوجد أو انتهت مدته.
String? restrictionOf(Map<String, dynamic> user) {
  final r = asMap(user['restriction']);
  final ids = r['ids'] is List ? r['ids'] as List : const [];
  final until = DateTime.tryParse('${r['until'] ?? ''}');
  if (ids.isEmpty || (until != null && until.isBefore(DateTime.now()))) return null;
  return 'مقيّد: ${ids.length} إجراءات ${until == null ? 'حتى ترفع القيد' : 'حتى ${fmtDate(r['until'])}'}';
}

/// منع مستخدم من إجراءات يختارها المسؤول لمدة محددة. إلغاء كل الاختيارات يرفع القيد.
class RestrictSheet extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> user;
  final Map<String, dynamic> limits;
  const RestrictSheet({super.key, required this.session, required this.user, required this.limits});

  @override
  State<RestrictSheet> createState() => _RestrictSheetState();
}

class _RestrictSheetState extends State<RestrictSheet> {
  late final bool _had = restrictionOf(widget.user) != null;
  late final Set<String> _ids = {if (_had) for (final id in asMap(widget.user['restriction'])['ids'] as List) '$id'};
  late final _reason = TextEditingController(text: _had ? '${asMap(widget.user['restriction'])['reason'] ?? ''}' : '');
  final _days = TextEditingController(text: '7');

  @override
  void dispose() {
    _reason.dispose();
    _days.dispose();
    super.dispose();
  }

  Future<void> _save(Set<String> ids) async {
    final days = int.tryParse(toLatinDigits(_days.text.trim()));
    if (ids.isNotEmpty && (days == null || days < 0 || days > 3650)) {
      showMsg(context, 'المدة من 0 إلى 3650 يوماً', error: true);
      return;
    }
    final done = await runAction(
      context,
      widget.session,
      () => widget.session.api.post('/api/admin/users/${Uri.encodeComponent('${widget.user['userId']}')}/restrict', {
        'ids': ids.toList(),
        if (ids.isNotEmpty) 'days': days,
        'reason': _reason.text.trim(),
      }),
      success: ids.isEmpty ? 'رُفعت القيود' : 'قُيّد المستخدم',
    );
    if (done && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(18, 16, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('تقييد عن إجراءات محددة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const Text('يبقى حسابه مفتوحاً ويصله إشعار بما أُوقف.', style: TextStyle(color: AdminColors.muted, fontSize: 12.5)),
            for (final e in widget.limits.entries)
              CheckboxListTile(
                value: _ids.contains(e.key),
                title: Text('${e.value}'),
                contentPadding: EdgeInsets.zero,
                onChanged: (v) => setState(() => v == true ? _ids.add(e.key) : _ids.remove(e.key)),
              ),
            TextField(controller: _days, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'عدد الأيام من الآن', helperText: '0 = حتى ترفع القيد بنفسك')),
            const SizedBox(height: 8),
            TextField(controller: _reason, maxLength: 200, decoration: const InputDecoration(labelText: 'السبب (يظهر للمستخدم)')),
            ActionButton(label: 'تطبيق القيود', icon: Icons.check_rounded, onPressed: _ids.isEmpty ? null : () => _save(_ids)),
            if (_had) ...[
              const SizedBox(height: 8),
              ActionButton(label: 'رفع كل القيود', icon: Icons.lock_open_rounded, outlined: true, onPressed: () => _save(const {})),
            ],
          ]),
        ),
      );
}
