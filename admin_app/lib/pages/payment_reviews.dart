import 'package:flutter/material.dart';

import '../session.dart';
import '../ui.dart';

const _reasons = {
  'unknown_order': 'وصل المبلغ لكن الطلب غير موجود في السيرفر.',
  'amount_mismatch': 'المبلغ المدفوع لا يطابق سعر الطلب.',
};

/// دفعات وصلت من PayPal ولم يستطع السيرفر مطابقتها بطلب، فلم تُضف عملاتها.
class PaymentReviewsPage extends StatefulWidget {
  final AdminSession session;
  const PaymentReviewsPage({super.key, required this.session});

  @override
  State<PaymentReviewsPage> createState() => _PaymentReviewsPageState();
}

class _PaymentReviewsPageState extends State<PaymentReviewsPage> {
  final _key = GlobalKey<LoaderState>();
  bool _all = false;

  Future<void> _resolve(Map<String, dynamic> x) async {
    final note = await showDialog<String>(context: context, builder: (_) => _ResolveDialog(review: x));
    if (note == null || !mounted) return;
    final s = widget.session;
    final ok = await runAction(context, s, () => s.api.post('/api/admin/payment-reviews/${Uri.encodeComponent('${x['id']}')}/resolve', {'note': note}),
        success: 'أُغلقت المراجعة وحُفظت الملاحظة');
    if (ok) await _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
        child: SegmentedButton<bool>(
          segments: const [ButtonSegment(value: false, label: Text('المفتوحة')), ButtonSegment(value: true, label: Text('الكل'))],
          selected: {_all},
          onSelectionChanged: (v) {
            setState(() => _all = v.first);
            _key.currentState?.reload();
          },
        ),
      ),
      Expanded(
        child: Loader(
          key: _key,
          session: widget.session,
          cacheKey: () => '/api/admin/payment-reviews${_all ? '?status=all' : ''}',
          load: () => widget.session.api.get('/api/admin/payment-reviews${_all ? '?status=all' : ''}'),
          builder: (context, d, reload) {
            final list = asMapList(d['reviews']);
            return ListView(padding: const EdgeInsets.all(14), children: [
              const Card(
                child: ListTile(
                  leading: Icon(Icons.info_outline_rounded, color: AdminColors.gold),
                  title: Text('عالج الدفعة أولاً ثم أغلقها'),
                  subtitle: Text('المعالجة: امنح العملات من «المدفوعات والعملات»، أو أرجع المبلغ من حساب PayPal. '
                      'زر الإغلاق لا يمنح عملات ولا يرجع المبلغ ولا يُشعر المستخدم؛ يحفظ ملاحظتك ويزيل العملية من المفتوحة.'),
                ),
              ),
              if (list.isEmpty) EmptyView(_all ? 'لا توجد عمليات مسجلة' : 'لا توجد مدفوعات تحتاج مراجعة', icon: Icons.price_check_rounded),
              for (final x in list) _card(x),
            ]);
          },
        ),
      ),
    ]);
  }

  Widget _card(Map<String, dynamic> x) {
    final open = x['status'] == 'open';
    final user = '${x['userName'] ?? ''}'.trim();
    final id = '${x['userId'] ?? ''}'.trim();
    final coins = (x['coins'] as num?) ?? 0;
    Widget line(String k, String v) => Padding(padding: const EdgeInsets.only(top: 4), child: SelectableText('$k: $v', style: const TextStyle(fontSize: 13)));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(_amount(x), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
            Pill(open ? 'مفتوحة' : 'مغلقة', color: open ? AdminColors.danger : AdminColors.primary),
          ]),
          Text(_reasons[x['reason']] ?? 'لم يتمكن السيرفر من مطابقتها.', style: const TextStyle(color: AdminColors.muted)),
          line('المستخدم', user.isNotEmpty ? user : 'غير معروف'),
          if (id.isNotEmpty) line('معرّف المستخدم', ltr(id)),
          line('العملات المسجلة مع الدفعة', coins > 0 ? fmtNum(coins) : 'غير معروفة'),
          line('رقم الطلب', ltr(x['orderId'])),
          line('رقم العملية في PayPal', ltr(x['captureId'])),
          line('وصلت', fmtDate(x['at'])),
          if (!open) ...[
            line('أغلقها', '${ltr(x['resolvedBy'])} • ${fmtDate(x['resolvedAt'])}'),
            line('الملاحظة', '${x['note'] ?? ''}'),
          ] else if (widget.session.can('payments.resolve')) ...[
            const SizedBox(height: 8),
            ActionButton(label: 'إغلاق المراجعة', icon: Icons.task_alt_rounded, onPressed: () => _resolve(x)),
          ],
        ]),
      ),
    );
  }
}

String _amount(Map<String, dynamic> x) => '${ltr(x['amount'])} ${x['currency'] == 'USD' ? 'دولار' : ltr(x['currency'])}';

class _ResolveDialog extends StatefulWidget {
  final Map<String, dynamic> review;
  const _ResolveDialog({required this.review});

  @override
  State<_ResolveDialog> createState() => _ResolveDialogState();
}

class _ResolveDialogState extends State<_ResolveDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final note = _note.text.trim();
    return AlertDialog(
      title: Text('إغلاق مراجعة دفعة ${_amount(widget.review)}؟'),
      scrollable: true,
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('لن تُمنح عملات ولن يُرجع المبلغ بهذا الإجراء، ولا يمكن إعادة فتح المراجعة.'),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          maxLength: 300,
          maxLines: 3,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'ماذا فعلت بشأنها؟', helperText: 'مطلوبة، وتبقى في السجل'),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(onPressed: note.length < 3 ? null : () => Navigator.pop(context, note), child: const Text('إغلاق المراجعة')),
      ],
    );
  }
}
