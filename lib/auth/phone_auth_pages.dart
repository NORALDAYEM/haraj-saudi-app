import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/ui_kit.dart';
import '../main.dart';

/// شاشة الدخول: اختيار الدولة، رقم الجوال، ثم إرسال رمز تحقق SMS.
class LoginPage extends StatefulWidget {
  final HarajState st;
  const LoginPage(this.st, {super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  late final TextEditingController nameCtrl = TextEditingController(
      text: widget.st.userName == 'أحمد الشمري' ? '' : widget.st.userName);
  final TextEditingController phoneCtrl = TextEditingController();
  bool _sending = false;
  String? _phoneError;

  @override
  void dispose() {
    nameCtrl.dispose();
    phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCountry() async {
    final picked = await showCountryPicker(context, selectedIso: widget.st.countryIso);
    if (picked != null) {
      widget.st.setCountry(picked.iso);
      setState(() => _phoneError = null);
    }
  }

  Future<void> _sendCode() async {
    FocusScope.of(context).unfocus();
    final name = nameCtrl.text.trim();
    if (name.length < 2) {
      showAppSnack(context, 'أدخل اسمك الكامل', error: true);
      return;
    }
    final localError = HarajState.validateLocalPhone(normalizeDigits(phoneCtrl.text));
    setState(() => _phoneError = localError);
    if (localError != null) return;

    setState(() => _sending = true);
    try {
      final request = await widget.st.requestOtp(phoneCtrl.text);
      if (!mounted) return;
      await Navigator.of(context).push(
        stateRoute(
          widget.st,
          () => OtpVerifyPage(widget.st, request: request, name: name),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == ApiErrorCodes.invalidPhone) {
        setState(() => _phoneError = e.message);
      } else {
        showAppSnack(context, e.message, error: true);
      }
    } catch (e) {
      if (!mounted) return;
      showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final country = widget.st.country;
    final backendMissing = widget.st.paypalBackendUrl.isEmpty;
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          NetworkPhoto(
            url: widget.st.loginBackgroundUrl.isNotEmpty
                ? widget.st.loginBackgroundUrl
                : AppImages.riyadhHero,
            fit: BoxFit.cover,
          ),
          // طبقة خفيفة: الخلفية تبقى ظاهرة خلف البطاقة الزجاجية.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.10),
                  p.primaryDark.withValues(alpha: 0.35),
                  Colors.black.withValues(alpha: 0.55),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 78,
                          height: 78,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                                color: Colors.white.withValues(alpha: 0.35),
                                width: 1.4),
                          ),
                          child: const Icon(Icons.storefront_rounded,
                              color: Colors.white, size: 42),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'حراج السعودية',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'بيع واشترِ بثقة — حسابات موثّقة برقم الجوال',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                      const SizedBox(height: 28),
                      GlassBox(
                        radius: 28,
                        blur: 22,
                        opacity: 0.14,
                        padding: const EdgeInsets.all(20),
                        child: Theme(
                          data: Theme.of(context).copyWith(
                            inputDecorationTheme: Theme.of(context).inputDecorationTheme.copyWith(
                                  fillColor: Colors.white.withValues(alpha: 0.9),
                                ),
                            outlinedButtonTheme: OutlinedButtonThemeData(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: BorderSide(color: Colors.white.withValues(alpha: 0.6)),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                          ),
                          child: AutofillGroup(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'تسجيل الدخول',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'سنرسل رمز تحقق برسالة SMS لتأكيد رقمك',
                                style: TextStyle(color: Colors.white70, fontSize: 13),
                              ),
                              const SizedBox(height: 14),
                              TextField(
                                controller: nameCtrl,
                                textInputAction: TextInputAction.next,
                                autofillHints: const [AutofillHints.name],
                                decoration: const InputDecoration(
                                  labelText: 'الاسم الكامل',
                                  prefixIcon: Icon(Icons.person_outline_rounded),
                                ),
                              ),
                              const SizedBox(height: 12),
                              // الرقم يُكتب من اليسار لليمين دائماً
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _CountryButton(
                                      country: country,
                                      onTap: _sending ? null : _pickCountry,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextField(
                                        controller: phoneCtrl,
                                        keyboardType: TextInputType.phone,
                                        textInputAction: TextInputAction.done,
                                        autofillHints: const [
                                          AutofillHints.telephoneNumberNational
                                        ],
                                        inputFormatters: [
                                          FilteringTextInputFormatter.allow(
                                              RegExp(r'[0-9٠-٩۰-۹+\s\-()]')),
                                          LengthLimitingTextInputFormatter(20),
                                        ],
                                        onSubmitted: (_) => _sendCode(),
                                        onChanged: (_) {
                                          if (_phoneError != null) {
                                            setState(() => _phoneError = null);
                                          }
                                        },
                                        decoration: InputDecoration(
                                          labelText: 'رقم الجوال',
                                          hintText: country.sample.isEmpty
                                              ? null
                                              : country.sample,
                                          errorText: _phoneError,
                                          errorMaxLines: 2,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 18),
                              FilledButton.icon(
                                onPressed: _sending ? null : _sendCode,
                                icon: _sending
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white),
                                      )
                                    : const Icon(Icons.sms_outlined),
                                label: Text(_sending
                                    ? 'جاري الإرسال...'
                                    : 'إرسال رمز التحقق'),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton(
                                onPressed:
                                    _sending ? null : widget.st.loginAsGuest,
                                child: const Text('تصفح كزائر بدون تسجيل'),
                              ),
                              if (backendMissing) ...[
                                const SizedBox(height: 12),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(Icons.info_outline_rounded,
                                        size: 18, color: p.goldLight),
                                    const SizedBox(width: 6),
                                    const Expanded(
                                      child: Text(
                                        'هذه نسخة تجريبية غير مربوطة بالسيرفر. تصفح كزائر لتجربة التطبيق.',
                                        style: TextStyle(
                                            color: Colors.white70,
                                            fontSize: 12,
                                            height: 1.5),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CountryButton extends StatelessWidget {
  final Country country;
  final VoidCallback? onTap;
  const _CountryButton({required this.country, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: 'الدولة: ${country.nameAr} ${country.dialWithPlus}',
      child: Material(
        color: p.inputFill,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          child: Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              border: Border.all(color: p.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(country.flag, style: const TextStyle(fontSize: 22)),
                const SizedBox(width: 6),
                Text(
                  country.dialWithPlus,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                Icon(Icons.arrow_drop_down_rounded, color: p.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// قائمة كل دول العالم مع بحث بالاسم العربي أو الإنجليزي أو مفتاح الاتصال.
Future<Country?> showCountryPicker(BuildContext context, {String? selectedIso}) {
  return showModalBottomSheet<Country>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _CountryPickerSheet(selectedIso: selectedIso),
  );
}

class _CountryPickerSheet extends StatefulWidget {
  final String? selectedIso;
  const _CountryPickerSheet({this.selectedIso});

  @override
  State<_CountryPickerSheet> createState() => _CountryPickerSheetState();
}

class _CountryPickerSheetState extends State<_CountryPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final query = normalizeDigits(_query);
    final popular = Countries.popularIsos.map(Countries.byIso).toList();
    final results = Countries.all.where((c) => c.matches(query)).toList();
    final showPopular = query.trim().isEmpty;

    final rows = <Widget>[
      if (showPopular) _header('الأكثر استخداماً', p),
      if (showPopular) ...popular.map(_tile),
      if (showPopular) _header('كل الدول (${Countries.all.length})', p),
      ...results.map(_tile),
      if (results.isEmpty)
        Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'لا توجد دولة مطابقة',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted),
          ),
        ),
    ];

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scrollCtrl) => Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: p.border,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: TextField(
              autofocus: false,
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'ابحث باسم الدولة أو المفتاح (مثل 966)',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: scrollCtrl,
              itemCount: rows.length,
              itemBuilder: (_, i) => rows[i],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(String text, HarajPalette p) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text(
          text,
          style: TextStyle(
            color: p.muted,
            fontWeight: FontWeight.w800,
            fontSize: 12.5,
          ),
        ),
      );

  Widget _tile(Country c) {
    final selected = c.iso == widget.selectedIso;
    return ListTile(
      leading: Text(c.flag, style: const TextStyle(fontSize: 24)),
      title: Text(c.nameAr),
      subtitle: Text(c.nameEn, style: const TextStyle(fontSize: 12)),
      selected: selected,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            c.dialWithPlus,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (selected) ...[
            const SizedBox(width: 6),
            const Icon(Icons.check_rounded),
          ],
        ],
      ),
      onTap: () => Navigator.pop(context, c),
    );
  }
}

/// شاشة إدخال رمز التحقق المرسل برسالة SMS.
class OtpVerifyPage extends StatefulWidget {
  final HarajState st;
  final OtpRequest request;
  final String name;
  const OtpVerifyPage(this.st,
      {super.key, required this.request, required this.name});

  @override
  State<OtpVerifyPage> createState() => _OtpVerifyPageState();
}

class _OtpVerifyPageState extends State<OtpVerifyPage> {
  final codeCtrl = TextEditingController();
  late OtpRequest _request = widget.request;
  Timer? _timer;
  int _secondsLeft = 0;
  bool _verifying = false;
  bool _resending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _startCountdown(_request.resendAfterSec);
  }

  @override
  void dispose() {
    _timer?.cancel();
    codeCtrl.dispose();
    super.dispose();
  }

  void _startCountdown(int seconds) {
    _timer?.cancel();
    setState(() => _secondsLeft = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        t.cancel();
        setState(() => _secondsLeft = 0);
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  Future<void> _verify() async {
    if (_verifying) return;
    final code = normalizeDigits(codeCtrl.text).trim();
    if (code.length < 4) {
      setState(() => _error = 'أدخل الرمز المكوّن من 6 أرقام');
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      await widget.st.verifyOtp(
        phoneE164: _request.phoneE164,
        code: code,
        name: widget.name,
      );
      if (!mounted) return;
      showAppSnack(context, 'تم تأكيد رقم جوالك بنجاح، أهلاً ${widget.st.userName}');
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = friendlyError(e));
      codeCtrl.clear();
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _resending = true;
      _error = null;
    });
    try {
      final next = await widget.st.requestOtp(_request.phoneE164);
      if (!mounted) return;
      _request = next;
      _startCountdown(next.resendAfterSec);
      showAppSnack(context, 'تم إرسال رمز جديد');
    } catch (e) {
      if (!mounted) return;
      showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final devCode = _request.devCode;
    return Scaffold(
      appBar: AppBar(title: const Text('تأكيد رقم الجوال')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 8),
          Center(
            child: CircleAvatar(
              radius: 36,
              backgroundColor: p.primary.withValues(alpha: 0.12),
              child: Icon(Icons.mark_email_read_rounded,
                  color: p.primary, size: 36),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'أدخل رمز التحقق',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.w800, color: p.ink),
          ),
          const SizedBox(height: 6),
          Text(
            'أرسلنا رسالة SMS تحتوي رمزاً من 6 أرقام إلى',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted),
          ),
          const SizedBox(height: 4),
          Text(
            _request.phoneE164,
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: TextStyle(
                fontWeight: FontWeight.w800, fontSize: 16, color: p.ink),
          ),
          if (devCode != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.goldLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.gold.withValues(alpha: 0.4)),
              ),
              child: Text(
                'وضع تجريبي (السيرفر بدون مزود SMS): الرمز هو $devCode',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.ink, fontWeight: FontWeight.w700),
              ),
            ),
          ],
          const SizedBox(height: 22),
          Directionality(
            textDirection: TextDirection.ltr,
            child: TextField(
              controller: codeCtrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              autofillHints: const [AutofillHints.oneTimeCode],
              maxLength: 6,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹]')),
              ],
              style: TextStyle(
                fontSize: 28,
                letterSpacing: 14,
                fontWeight: FontWeight.w800,
                color: p.ink,
              ),
              onChanged: (v) {
                if (_error != null) setState(() => _error = null);
                if (v.length == 6) _verify();
              },
              decoration: InputDecoration(
                counterText: '',
                hintText: '••••••',
                errorText: _error,
                errorMaxLines: 2,
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _verifying ? null : _verify,
            icon: _verifying
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.verified_user_rounded),
            label: Text(_verifying ? 'جاري التحقق...' : 'تأكيد'),
          ),
          const SizedBox(height: 12),
          Center(
            child: _secondsLeft > 0
                ? Text(
                    'يمكنك طلب رمز جديد بعد $_secondsLeft ثانية',
                    style: TextStyle(color: p.muted),
                  )
                : TextButton.icon(
                    onPressed: _resending ? null : _resend,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(_resending ? 'جاري الإرسال...' : 'إعادة إرسال الرمز'),
                  ),
          ),
          Center(
            child: TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('تغيير رقم الجوال'),
            ),
          ),
        ],
      ),
    );
  }
}
