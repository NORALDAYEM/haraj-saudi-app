import 'dart:async';

import '../core/ui_text.dart';

import '../auth/phone_auth_pages.dart' show showCountryPicker;
import '../main.dart';
import 'shared/uib_widgets.dart';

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
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 16,
                children: [
                  Text('رقمك الحالي', style: context.txBody),
                  RawText(widget.st.userPhone, textDirection: TextDirection.ltr, style: context.txStrong),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text('سيصلك رمز تأكيد على الرقم الجديد، وبعد إدخاله يتحدث رقمك فوراً مع بقاء حسابك وإعلاناتك ورصيدك كما هي. '
              'تظهر لك بعدها إعلانات ومناطق دولة الرقم الجديد.',
              style: context.txBody.copyWith(color: p.muted)),
          const SizedBox(height: 16),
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
            BusyButton(busy: _busy, onPressed: _send, icon: Icons.sms_outlined, label: 'إرسال رمز التأكيد')
          else ...[
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              maxLength: 6,
              style: context.txTitle.copyWith(letterSpacing: 8),
              decoration: const InputDecoration(labelText: 'رمز التأكيد', counterText: ''),
            ),
            const SizedBox(height: 12),
            BusyButton(busy: _busy, onPressed: _confirm, icon: Icons.verified_rounded, label: 'تأكيد وتحديث الرقم'),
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
