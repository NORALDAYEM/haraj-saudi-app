import 'package:flutter/material.dart';

import '../main.dart';
import 'requests_pages.dart';

const _docTypes = {'national_id': 'هوية وطنية', 'iqama': 'إقامة', 'passport': 'جواز سفر'};

/// توثيق الهوية: يُرسل للسيرفر ويراجعه فريق الإدارة.
class KycPage extends StatefulWidget {
  final HarajState st;
  const KycPage(this.st, {super.key});

  @override
  State<KycPage> createState() => _KycPageState();
}

class _KycPageState extends State<KycPage> {
  String _doc = 'national_id';
  final idCtrl = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.st.fetchKyc();
  }

  @override
  void dispose() {
    idCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final st = widget.st;
    if (!await ensureSignedIn(context, st)) return;
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await st.submitKycToServer(_doc, idCtrl.text);
      idCtrl.clear();
      if (mounted) showAppSnack(context, 'تم إرسال طلب التوثيق، ستصلك النتيجة في الإشعارات');
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final p = context.palette;
    final k = st.kyc;
    final (Color color, IconData icon, String title, String body) = switch (st.kycStatus) {
      KycStatus.verified => (p.success, Icons.verified_rounded, 'حسابك موثّق', 'يظهر شعار التوثيق على إعلاناتك ومزايداتك.'),
      KycStatus.pendingReview => (p.gold, Icons.hourglass_top_rounded, 'طلبك قيد المراجعة', 'يراجع فريق الإدارة طلبك وتصلك النتيجة في الإشعارات.'),
      KycStatus.rejected => (p.danger, Icons.error_outline_rounded, 'تعذر التوثيق', k.note.isEmpty ? 'أعد الإرسال ببيانات صحيحة.' : k.note),
      KycStatus.unverified => (p.muted, Icons.shield_outlined, 'حسابك غير موثّق', 'وثّق هويتك لزيادة ثقة المشترين وللمشاركة في المزادات.'),
    };
    final canSubmit = st.kycStatus == KycStatus.unverified || st.kycStatus == KycStatus.rejected;
    return Scaffold(
      appBar: AppBar(title: const Text('توثيق الهوية')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: color.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Icon(icon, color: color, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 16)),
                      const SizedBox(height: 4),
                      Text(body, style: TextStyle(color: p.ink)),
                      if (k.maskedId.isNotEmpty)
                        Text('${_docTypes[k.docType] ?? k.docType} • ${k.maskedId}',
                            textDirection: TextDirection.ltr, style: TextStyle(color: p.muted, fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (canSubmit) ...[
            const SizedBox(height: 20),
            DropdownButtonFormField<String>(
              initialValue: _doc,
              decoration: const InputDecoration(labelText: 'نوع المستند'),
              items: _docTypes.entries
                  .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                  .toList(),
              onChanged: (v) => setState(() => _doc = v ?? _doc),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: idCtrl,
              keyboardType: TextInputType.text,
              textDirection: TextDirection.ltr,
              maxLength: 20,
              decoration: const InputDecoration(labelText: 'رقم المستند'),
            ),
            Text(
              'لحمايتك: لا نحفظ الرقم كاملاً، بل بصمة مشفرة وآخر 4 خانات فقط.',
              style: TextStyle(color: p.muted, fontSize: 12),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy ? null : _submit,
              icon: const Icon(Icons.send_rounded),
              label: Text(_busy ? 'جاري الإرسال...' : 'إرسال للتوثيق'),
            ),
          ],
        ],
      ),
    );
  }
}
