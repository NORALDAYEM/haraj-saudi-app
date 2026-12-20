import 'dart:async';

import 'package:flutter/material.dart';

import '../auth/phone_auth_pages.dart' show showCountryPicker;
import '../main.dart';

/// تغيير رقم الجوال: رمز تأكيد يصل للرقم الجديد، ثم يتحدث الرقم فوراً مع بقاء الحساب نفسه.
class ChangePhonePage extends StatefulWidget {
  final HarajState st;
  const ChangePhonePage(this.st, {super.key});

  @override
  State<ChangePhonePage> createState() => _ChangePhonePageState();
}

class _ChangePhonePageState extends State<ChangePhonePage> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  late String _iso = widget.st.countryIso;
  OtpRequest? _request;
  bool _busy = false;
  int _wait = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  void _countdown(int sec) {
    _timer?.cancel();
    setState(() => _wait = sec);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _wait = _wait > 0 ? _wait - 1 : 0);
      if (_wait == 0) t.cancel();
    });
  }

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final r = await widget.st.requestPhoneChange(_phone.text, _iso);
      if (!mounted) return;
      setState(() => _request = r);
      _countdown(r.resendAfterSec);
      showAppSnack(context, 'أرسلنا رمز التأكيد إلى الرقم الجديد');
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    final r = _request;
    if (r == null) return;
    if (normalizeDigits(_code.text).trim().length < 4) {
      showAppSnack(context, 'أدخل رمز التأكيد', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.st.confirmPhoneChange(r.phoneE164, _code.text, _iso);
      if (!mounted) return;
      showAppSnack(context, 'تم تحديث رقم جوالك ✅');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final country = Countries.byIso(_iso);
    return Scaffold(
      appBar: AppBar(title: const Text('تغيير رقم الجوال')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: Icon(Icons.phone_iphone_rounded, color: p.primary),
              title: const Text('رقمك الحالي'),
              subtitle: Text(widget.st.userPhone, textDirection: TextDirection.ltr, textAlign: TextAlign.end),
            ),
          ),
          const SizedBox(height: 12),
          Text('سيصلك رمز تأكيد على الرقم الجديد، وبعد إدخاله يتحدث رقمك فوراً مع بقاء حسابك وإعلاناتك ورصيدك كما هي. '
              'تظهر لك بعدها إعلانات ومناطق دولة الرقم الجديد.',
              style: TextStyle(color: p.muted, height: 1.6)),
          const SizedBox(height: 14),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              children: [
                OutlinedButton(
                  onPressed: _request != null
                      ? null
                      : () async {
                          final c = await showCountryPicker(context, selectedIso: _iso);
                          if (c != null) setState(() => _iso = c.iso);
                        },
                  child: Text('${country.flag} ${country.dialCode}'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _phone,
                    enabled: _request == null,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(labelText: 'الرقم الجديد', hintText: country.sample),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_request == null)
            FilledButton.icon(
              onPressed: _busy ? null : _send,
              icon: const Icon(Icons.sms_outlined),
              label: const Text('إرسال رمز التأكيد'),
            )
          else ...[
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              maxLength: 6,
              style: const TextStyle(fontSize: 22, letterSpacing: 8, fontWeight: FontWeight.w900),
              decoration: const InputDecoration(labelText: 'رمز التأكيد', counterText: ''),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _busy ? null : _confirm,
              icon: const Icon(Icons.verified_rounded),
              label: const Text('تأكيد وتحديث الرقم'),
            ),
            TextButton(
              onPressed: _busy || _wait > 0 ? null : _send,
              child: Text(_wait > 0 ? 'إعادة الإرسال بعد $_wait ث' : 'إعادة إرسال الرمز'),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                        _request = null;
                        _code.clear();
                      }),
              child: const Text('تعديل الرقم'),
            ),
          ],
        ],
      ),
    );
  }
}
