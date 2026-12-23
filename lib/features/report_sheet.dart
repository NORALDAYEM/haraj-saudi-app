import '../core/ui_text.dart';

import '../main.dart';
import 'requests_pages.dart';
import 'shared/uia_widgets.dart';
import 'shared/uic_widgets.dart';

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
  final sent = await showUiaSheet<bool>(context, builder: (_) => _ReportSheet(st: st, type: type, id: id));
  if (sent == true && context.mounted) showAppSnack(context, 'شكراً لك، وصل البلاغ وسيراجعه فريق الإدارة');
}

/// تبقى النافذة مفتوحة بما كتبه المستخدم حتى يقبل السيرفر البلاغ.
class _ReportSheet extends StatefulWidget {
  final HarajState st;
  final String type;
  final String id;
  const _ReportSheet({required this.st, required this.type, required this.id});

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  final _details = TextEditingController();
  String? _reason;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetBody(
        title: widget.type == 'listing' ? 'الإبلاغ عن الإعلان' : 'الإبلاغ عن المستخدم',
        subtitle: 'بلاغك سري ولا يعرف صاحبه من أبلغ.',
        children: [
          for (final o in widget.st.control.activeOptions('report.reasons'))
            ListTile(
              contentPadding: EdgeInsets.zero,
              selected: _reason == o.id,
              leading: Icon(_reasonIcons[o.id] ?? Icons.flag_outlined),
              title: Text(o.label),
              trailing: Icon(_reason == o.id ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded),
              onTap: () => setState(() => _reason = o.id),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _details,
            minLines: 2,
            maxLines: 4,
            maxLength: setting('reports.detailsMax', 500),
            decoration: const InputDecoration(labelText: 'تفاصيل إضافية (اختياري)', alignLabelWithHint: true),
          ),
          SheetSubmit(
            label: 'إرسال البلاغ',
            icon: Icons.send_rounded,
            color: context.palette.danger,
            enabled: _reason != null,
            onSubmit: () async {
              await widget.st.submitReport(type: widget.type, id: widget.id, reason: _reason!, details: _details.text.trim());
              return null;
            },
          ),
        ],
      );
}
