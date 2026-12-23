import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../ui.dart';

/// خانتا مفتاح توقيع التطبيقين. القيمتان تُرسلان إلى GitHub ولا تُعرضان بعد الحفظ.
class SigningCard extends StatefulWidget {
  final AdminSession session;
  const SigningCard({super.key, required this.session});

  @override
  State<SigningCard> createState() => _SigningCardState();
}

class _SigningCardState extends State<SigningCard> {
  final _keystore = TextEditingController();
  final _password = TextEditingController();
  Map<String, dynamic>? _state;
  String? _error;
  bool _busy = false;
  bool _show = false;

  bool _isSet(String field) => asMap(_state?[field])['set'] == true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _keystore.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await widget.session.api.get('/api/admin/signing');
      if (mounted) setState(() => (_state = d, _error = d['error']?.toString()));
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    }
  }

  Future<void> _pick() async {
    try {
      final r = await FilePicker.platform.pickFiles(withData: true);
      final bytes = r == null || r.files.isEmpty ? null : r.files.first.bytes;
      if (bytes == null || !mounted) return;
      // ملف jks يُحوّل إلى نص، والملف النصي يُقرأ كما هو.
      final text = bytes.isNotEmpty && bytes.first == 0x30 ? base64Encode(bytes) : utf8.decode(bytes).trim();
      setState(() => _keystore.text = text);
    } catch (_) {
      if (mounted) showMsg(context, 'تعذرت قراءة الملف', error: true);
    }
  }

  Future<void> _save() async {
    if (_keystore.text.trim().isEmpty || _password.text.trim().isEmpty) {
      showMsg(context, 'أدخل ملف المفتاح وكلمة مروره معاً', error: true);
      return;
    }
    final replace = _isSet('keystore');
    if (replace &&
        !await confirm(context, 'استبدال مفتاح التوقيع؟',
            'إن كان المفتاح مختلفاً عن الحالي فلن تُثبَّت التحديثات فوق النسخ الموجودة، وسيضطر كل مستخدم إلى حذف التطبيق وتثبيته. تابع فقط إن كنت تعيد إدخال المفتاح نفسه أو تقصد تغييره.',
            ok: 'استبدال', danger: true)) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    final ok = await runAction(
        context,
        widget.session,
        () => widget.session.api
            .put('/api/admin/signing', {'keystore': _keystore.text.trim(), 'password': _password.text.trim(), 'replace': replace}),
        success: 'حُفظ مفتاح التوقيع في GitHub، ويُستخدم في الإصدار القادم');
    if (!mounted) return;
    if (ok) {
      _keystore.clear();
      _password.clear();
    }
    setState(() => _busy = false);
    await _load();
  }

  Widget _title(String label, String field) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
          if (_state?['configured'] == true && _error == null)
            Pill(_isSet(field) ? 'مضبوط في GitHub' : 'غير مضبوط', color: _isSet(field) ? AdminColors.primary : AdminColors.gold),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final enabled = widget.session.can('keys.manage') && _state?['configured'] == true && !_busy;
    final note = _error ??
        (_state == null
            ? 'جاري قراءة الحالة من GitHub...'
            : _state!['configured'] != true
                ? 'أضف مفتاح GitHub في الخانة أعلاه واحفظه أولاً، لأن هاتين القيمتين تُحفظان في GitHub.'
                : 'تُحفظ القيمتان في GitHub مباشرة ولا يمكن عرضهما بعد الحفظ. احتفظ بنسخة منهما في مكان آمن.');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('مفتاح توقيع التطبيقين', style: TextStyle(fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text(note, style: TextStyle(color: _error == null ? AdminColors.muted : AdminColors.danger, fontSize: 12)),
      _title('ملف المفتاح', 'keystore'),
      TextField(
        controller: _keystore,
        enabled: enabled,
        textDirection: TextDirection.ltr,
        autocorrect: false,
        enableSuggestions: false,
        maxLines: 2,
        decoration: const InputDecoration(hintText: 'الصق النص الطويل أو اختر الملف'),
      ),
      const SizedBox(height: 8),
      ActionButton(label: 'اختيار الملف من الجهاز', icon: Icons.upload_file_rounded, outlined: true, onPressed: enabled ? _pick : null),
      _title('كلمة مرور المفتاح', 'password'),
      TextField(
        controller: _password,
        enabled: enabled,
        obscureText: !_show,
        textDirection: TextDirection.ltr,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          suffixIcon: IconButton(
            tooltip: _show ? 'إخفاء' : 'إظهار',
            icon: Icon(_show ? Icons.visibility_off_rounded : Icons.visibility_rounded),
            onPressed: () => setState(() => _show = !_show),
          ),
        ),
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: enabled ? _save : null,
        icon: const Icon(Icons.verified_user_rounded),
        label: Text(_busy ? 'جاري الحفظ...' : 'فحص المفتاح وحفظه'),
      ),
    ]);
  }
}
