import 'package:flutter/material.dart';

import '../main.dart';
import 'requests_pages.dart';

const _reasons = {
  'fake': ('إعلان أو حساب مزيف', Icons.person_off_rounded),
  'scam': ('احتيال أو نصب', Icons.gpp_bad_rounded),
  'offensive': ('محتوى مسيء', Icons.report_rounded),
  'prohibited': ('سلعة ممنوعة', Icons.block_rounded),
  'spam': ('إزعاج أو تكرار', Icons.repeat_rounded),
  'other': ('سبب آخر', Icons.more_horiz_rounded),
};

/// إبلاغ عن إعلان أو مستخدم، يصل لفريق الإدارة للمراجعة.
Future<void> showReportSheet(BuildContext context, HarajState st, {required String type, required String id}) async {
  if (!await ensureSignedIn(context, st)) return;
  if (!context.mounted) return;
  final details = TextEditingController();
  String? reason;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.flag_rounded, color: ctx.palette.danger),
                  const SizedBox(width: 8),
                  Text(type == 'listing' ? 'الإبلاغ عن الإعلان' : 'الإبلاغ عن المستخدم',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                ],
              ),
              const SizedBox(height: 6),
              Text('بلاغك سري ولا يعرف صاحبه من أبلغ.', style: TextStyle(color: ctx.palette.muted, fontSize: 12)),
              const SizedBox(height: 8),
              for (final e in _reasons.entries)
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: e.key,
                  groupValue: reason,
                  onChanged: (v) => set(() => reason = v),
                  title: Text(e.value.$1),
                  secondary: Icon(e.value.$2),
                ),
              TextField(
                controller: details,
                maxLines: 3,
                maxLength: 500,
                decoration: const InputDecoration(labelText: 'تفاصيل إضافية (اختياري)'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: ctx.palette.danger),
                onPressed: reason == null ? null : () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.send_rounded),
                label: const Text('إرسال البلاغ'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  final text = details.text.trim();
  details.dispose();
  if (ok != true || reason == null || !context.mounted) return;
  try {
    await st.submitReport(type: type, id: id, reason: reason!, details: text);
    if (context.mounted) showAppSnack(context, 'شكراً لك، وصل البلاغ وسيراجعه فريق الإدارة');
  } catch (e) {
    if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
  }
}
