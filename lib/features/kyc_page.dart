import 'dart:math';
import 'dart:typed_data';

import '../core/ui_text.dart';
import 'package:image_picker/image_picker.dart';

import '../main.dart';
import 'requests_pages.dart';
import 'shared/uia_widgets.dart';
import 'ui_kit.dart';

/// توثيق الهوية: رقم المستند + صورة الهوية/الجواز + فيديو تحقق حي.
/// ما هو إجباري أو اختياري أو موقوف تحدده الإدارة.
/// الملفات خاصة: يراها صاحبها وفريق التوثيق فقط.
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
  bool _loading = true;

  Uint8List? _docBytes;
  String? _docUrl;
  bool _docUploading = false;

  String? _videoUrl;
  bool _videoUploading = false;
  int _videoSize = 0;

  /// رمز عشوائي يقوله المستخدم في الفيديو ليثبت أنه حي وليس مقطعاً مسجلاً سابقاً.
  final String _liveCode = (1000 + Random.secure().nextInt(9000)).toString();

  @override
  void initState() {
    super.initState();
    widget.st.fetchKyc().whenComplete(() {
      if (mounted) setState(() => _loading = false);
    });
  }

  @override
  void dispose() {
    idCtrl.dispose();
    super.dispose();
  }

  bool get _docOn => widget.st.kycDocumentPhoto != 'off';
  bool get _docRequired => widget.st.kycDocumentPhoto == 'required';
  bool get _videoOn => widget.st.kycSelfieVideo != 'off';
  bool get _videoRequired => widget.st.kycSelfieVideo == 'required';

  Future<void> _pickDocument() async {
    final st = widget.st;
    if (!await ensureSignedIn(context, st)) return;
    if (!mounted) return;
    final bytes = await pickImageBytes(context, document: true);
    if (bytes == null || bytes.isEmpty || !mounted) return;
    setState(() {
      _docBytes = Uint8List.fromList(bytes);
      _docUrl = null;
      _docUploading = true;
    });
    try {
      final url = await st.uploadImage(bytes, contentType: imageMimeOf(bytes), private: true);
      if (mounted) setState(() => _docUrl = url);
    } catch (e) {
      if (mounted) {
        setState(() => _docBytes = null);
        showAppSnack(context, friendlyError(e), error: true);
      }
    } finally {
      if (mounted) setState(() => _docUploading = false);
    }
  }

  Future<void> _recordVideo() async {
    final st = widget.st;
    if (!await ensureSignedIn(context, st)) return;
    if (!mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('فيديو التحقق الحي', style: ctx.txTitle),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('سجّل مقطعاً قصيراً (5–10 ثوانٍ) بالكاميرا الأمامية:'),
            const SizedBox(height: 12),
            const Text('١. وجهك واضح وفي إضاءة جيدة'),
            const Text('٢. قل الرمز التالي بصوت واضح'),
            const Text('٣. أدر رأسك يميناً ثم يساراً'),
            const SizedBox(height: 16),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                decoration: BoxDecoration(
                  color: ctx.palette.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(_liveCode,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                        fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: 8, color: ctx.palette.primary)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.videocam_rounded),
            label: const Text('ابدأ التصوير'),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;
    try {
      final f = await ImagePicker().pickVideo(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        maxDuration: Duration(seconds: setting('kyc.videoSec', 15)),
      );
      if (f == null || !mounted) return;
      final bytes = await f.readAsBytes();
      setState(() {
        _videoUploading = true;
        _videoUrl = null;
        _videoSize = bytes.length;
      });
      final url = await st.uploadVideo(bytes, private: true);
      if (mounted) setState(() => _videoUrl = url);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _videoUploading = false);
    }
  }

  Future<void> _submit() async {
    final st = widget.st;
    if (!await ensureSignedIn(context, st)) return;
    if (!mounted) return;
    if (_docRequired && _docUrl == null) {
      showAppSnack(context, 'أرفق صورة واضحة للهوية أو الجواز', error: true);
      return;
    }
    if (_videoRequired && _videoUrl == null) {
      showAppSnack(context, 'سجّل فيديو التحقق الحي', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await st.submitKycToServer(
        _doc,
        idCtrl.text,
        documentUrl: _docOn ? (_docUrl ?? '') : '',
        selfieVideoUrl: _videoOn ? (_videoUrl ?? '') : '',
        livenessCode: _videoUrl == null ? '' : _liveCode,
      );
      idCtrl.clear();
      if (mounted) {
        setState(() {
          _docBytes = null;
          _docUrl = null;
          _videoUrl = null;
        });
        showAppSnack(context, 'تم إرسال طلب التوثيق، ستصلك النتيجة في الإشعارات');
      }
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _step(int n, String title, bool required, Widget child) {
    final p = context.palette;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: p.primary,
                  child: Text('$n', style: context.txStrong.copyWith(color: Colors.white)),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: context.txCard)),
                const SizedBox(width: 8),
                TagChip(required ? 'إجباري' : 'اختياري', color: required ? p.danger : p.muted),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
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
    final canSubmit = st.kycEnabled &&
        (st.kycStatus == KycStatus.unverified || st.kycStatus == KycStatus.rejected);
    final uploading = _docUploading || _videoUploading;
    var stepNo = 1;
    final docs = st.control.activeOptions('kyc.documents');
    if (!docs.any((o) => o.id == _doc)) _doc = docs.first.id;
    return Scaffold(
      appBar: AppBar(title: const Text('توثيق الهوية')),
      body: RefreshIndicator(
        onRefresh: st.fetchKyc,
        child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          if (_loading) const Padding(padding: EdgeInsets.only(bottom: 12), child: LinearProgressIndicator()),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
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
                      Text(title, style: context.txCard.copyWith(color: color)),
                      const SizedBox(height: 4),
                      Text(body, style: context.txBody),
                      if (k.maskedId.isNotEmpty)
                        Text('${st.control.optionLabel('kyc.documents', k.docType)} • ${k.maskedId}',
                            style: context.txSub),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!st.kycEnabled && st.kycStatus != KycStatus.verified)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text('التوثيق متوقف مؤقتاً. حاول لاحقاً.',
                  textAlign: TextAlign.center, style: context.txSub),
            ),
          if (canSubmit) ...[
            _step(
              stepNo++,
              'بيانات المستند',
              true,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    key: ValueKey('doc-$_doc'),
                    initialValue: _doc,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'نوع المستند'),
                    items: [for (final o in docs) DropdownMenuItem(value: o.id, child: Text(o.label))],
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
                  Text('لحمايتك: لا نحفظ الرقم كاملاً، بل بصمة مشفرة وآخر 4 خانات فقط.',
                      style: context.txSub),
                ],
              ),
            ),
            if (_docOn)
              _step(
                stepNo++,
                'صورة الهوية أو الجواز',
                _docRequired,
                InkWell(
                  onTap: _docUploading ? null : _pickDocument,
                  borderRadius: BorderRadius.circular(14),
                  child: AspectRatio(
                    aspectRatio: 1.6,
                    child: Container(
                      decoration: BoxDecoration(
                        color: p.primary.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: p.primary.withValues(alpha: 0.3)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (_docBytes != null)
                            Image.memory(_docBytes!, fit: BoxFit.cover)
                          else
                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.badge_outlined, size: 46, color: p.primary),
                                const SizedBox(height: 8),
                                Text('اضغط لتصوير المستند', textAlign: TextAlign.center, style: context.txStrong.copyWith(color: p.primary)),
                                const SizedBox(height: 4),
                                Text('صورة كاملة وواضحة بدون انعكاس', textAlign: TextAlign.center, style: context.txSub),
                              ],
                            ),
                          if (_docUploading)
                            Container(
                              color: Colors.black38,
                              child: const Center(child: CircularProgressIndicator(color: Colors.white)),
                            ),
                          if (_docUrl != null)
                            PositionedDirectional(
                              top: 8,
                              start: 8,
                              child: CircleAvatar(
                                radius: 14,
                                backgroundColor: p.success,
                                child: const Icon(Icons.check_rounded, color: Colors.white, size: 18),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (_videoOn)
              _step(
                stepNo++,
                'فيديو التحقق الحي',
                _videoRequired,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('مقطع قصير بالكاميرا الأمامية تقول فيه رمزاً يظهر لك وتدير رأسك، لنتأكد أن صاحب الهوية هو أنت.',
                        style: context.txSub),
                    const SizedBox(height: 12),
                    if (_videoUrl != null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: p.success,
                          child: const Icon(Icons.check_rounded, color: Colors.white),
                        ),
                        title: const Text('تم رفع الفيديو'),
                        subtitle: Text('${(_videoSize / 1048576).toStringAsFixed(1)} ميجا • الرمز $_liveCode'),
                      ),
                    OutlinedButton.icon(
                      onPressed: _videoUploading ? null : _recordVideo,
                      icon: _videoUploading
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : Icon(_videoUrl == null ? Icons.videocam_rounded : Icons.refresh_rounded),
                      label: Text(_videoUploading
                          ? 'جاري الرفع...'
                          : _videoUrl == null
                              ? 'تسجيل الفيديو'
                              : 'إعادة التسجيل'),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.lock_rounded, size: 16, color: p.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('المرفقات خاصة، لا يراها إلا فريق التوثيق.',
                      style: context.txSub),
                ),
              ],
            ),
            const SizedBox(height: 12),
            BusyButton(
              onPressed: uploading || _loading ? null : _submit,
              busy: _busy,
              icon: Icons.send_rounded,
              label: 'إرسال للتوثيق',
            ),
          ],
        ],
        ),
      ),
    );
  }
}
