import '../core/ui_text.dart';

import '../main.dart';
import 'requests_pages.dart';

const _reasonIcons = {
  'fake': Icons.person_off_rounded,
  'scam': Icons.gpp_bad_rounded,
  'offensive': Icons.report_rounded,
  'prohibited': Icons.block_rounded,
  'spam': Icons.repeat_rounded,
  'other': Icons.more_horiz_rounded,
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
              for (final o in st.control.activeOptions('report.reasons'))
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: o.id,
                  groupValue: reason,
                  onChanged: (v) => set(() => reason = v),
                  title: Text(o.label),
                  secondary: Icon(_reasonIcons[o.id] ?? Icons.flag_outlined),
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
