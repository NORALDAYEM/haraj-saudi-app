import 'dart:async';

import '../core/ui_text.dart';

import '../auth/phone_auth_pages.dart' show PasswordField, showCountryPicker;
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
  final _password = TextEditingController();
  final _oldCode = TextEditingController();
  late String _iso = widget.st.countryIso;
  OtpRequest? _request;
  bool _busy = false;

  /// الخادم طلب إثباتاً إضافياً (حسابات الإشراف): كلمة المرور، أو رمزاً يصل للرقم القديم لمن لا كلمة مرور له.
  bool _proofRequired = false;
  late bool _hasPassword = widget.st.hasPassword;
  bool _oldCodeSent = false;
  int _wait = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _code.dispose();
    _password.dispose();
    _oldCode.dispose();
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
    if (_proofRequired && !_hasPassword && normalizeDigits(_oldCode.text).trim().length < 4) {
      showAppSnack(context, 'أدخل الرمز المرسل إلى رقمك الحالي', error: true);
      return;
    }
    if (_proofRequired && _hasPassword && _password.text.isEmpty) {
      showAppSnack(context, 'أدخل كلمة المرور الحالية', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await _changePhone(r.phoneE164);
      if (!mounted) return;
      showAppSnack(context, 'تم تحديث رقم جوالك ✅');
      Navigator.pop(context);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'PASSWORD_REQUIRED') {
        await _askProof();
      } else {
        showAppSnack(context, friendlyError(e), error: true);
      }
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// الكود واحد للحالتين، فحالة كلمة المرور تؤخذ من الخادم الآن لا من آخر قيمة محفوظة.
  Future<void> _askProof() async {
    try {
      final me = await widget.st.api.get('/api/auth/me');
      final user = me['user'];
      if (user is Map && user['hasPassword'] is bool) _hasPassword = user['hasPassword'] as bool;
    } catch (_) {
      // تبقى القيمة المعروفة.
    }
    if (!mounted) return;
    setState(() => _proofRequired = true);
    showAppSnack(
      context,
      _hasPassword ? 'أدخل كلمة المرور الحالية لتأكيد تغيير الرقم' : 'أكّد التغيير برمز يصل إلى رقمك الحالي',
      error: true,
    );
  }

  Future<void> _sendOldCode() async {
    setState(() => _busy = true);
    try {
      await widget.st.requestOtp(widget.st.userPhone);
      if (!mounted) return;
      setState(() => _oldCodeSent = true);
      showAppSnack(context, 'أرسلنا رمزاً إلى رقمك الحالي');
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// يؤكد الرقم في الخادم ويحفظ الجلسة الجديدة، فالجلسة القديمة قد تُلغى بعد التغيير.
  Future<void> _changePhone(String phone) async {
    final st = widget.st;
    final data = await st.api.post('/api/me/phone', {
      'phone': phone,
      'country': _iso,
      'code': normalizeDigits(_code.text).trim(),
      if (_hasPassword && _password.text.isNotEmpty) 'currentPassword': _password.text,
      if (!_hasPassword && _oldCode.text.trim().isNotEmpty) 'oldPhoneCode': normalizeDigits(_oldCode.text).trim(),
    });
    final token = data['token']?.toString() ?? '';
    if (token.isNotEmpty) st.sessionToken = token;
    st.userPhone = data['phone']?.toString() ?? phone;
    final country = data['country']?.toString() ?? '';
    st.setCountry(country.isEmpty ? _iso : country);
    unawaited(st.fetchListings());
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
            if (_hasPassword) ...[
              const SizedBox(height: 12),
              PasswordField(
                controller: _password,
                label: 'كلمة المرور الحالية',
                autofillHints: const [AutofillHints.password],
                onSubmitted: _confirm,
              ),
              const SizedBox(height: 4),
              Text(
                _proofRequired ? 'مطلوبة لإتمام تغيير رقم هذا الحساب' : 'مطلوبة لحسابات الإشراف، واختيارية لغيرها',
                style: context.txSub.copyWith(color: _proofRequired ? p.danger : null),
              ),
            ],
            if (_proofRequired && !_hasPassword) ...[
              const SizedBox(height: 12),
              InfoNote(Icons.shield_rounded, 'هذا الحساب بلا كلمة مرور، فأكّد التغيير برمز يصل إلى رقمك الحالي.',
                  color: p.gold),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _busy ? null : _sendOldCode,
                icon: const Icon(Icons.sms_outlined),
                label: Text(_oldCodeSent ? 'إعادة إرسال الرمز إلى رقمك الحالي' : 'إرسال رمز إلى رقمك الحالي',
                    textAlign: TextAlign.center),
              ),
              if (_oldCodeSent) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _oldCode,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  maxLength: 6,
                  style: context.txTitle.copyWith(letterSpacing: 8),
                  decoration: const InputDecoration(labelText: 'رمز رقمك الحالي', counterText: ''),
                ),
              ],
            ],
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
