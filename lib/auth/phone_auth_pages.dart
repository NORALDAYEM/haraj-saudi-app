import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/guest_support_page.dart';
import '../features/ui_kit.dart';
import '../main.dart';
import '../features/experience/experience.dart' show AmbienceStage, AmbienceVideo;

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
  final TextEditingController passCtrl = TextEditingController();
  bool _sending = false;
  bool _hidePass = true;
  String? _phoneError;

  /// الدخول بكلمة المرور هو الافتراضي (يقلل رسائل SMS) إن فعّلته الإدارة.
  late bool _usePassword = widget.st.passwordLogin && !widget.st.passwordResetPending;

  @override
  void dispose() {
    nameCtrl.dispose();
    phoneCtrl.dispose();
    passCtrl.dispose();
    super.dispose();
  }

  Future<void> _loginPassword() async {
    FocusScope.of(context).unfocus();
    final localError = HarajState.validateLocalPhone(normalizeDigits(phoneCtrl.text));
    setState(() => _phoneError = localError);
    if (localError != null) return;
    if (passCtrl.text.isEmpty) {
      showAppSnack(context, 'أدخل كلمة المرور', error: true);
      return;
    }
    setState(() => _sending = true);
    try {
      await widget.st.loginWithPassword(phoneCtrl.text, passCtrl.text);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == ApiErrorCodes.invalidPhone) {
        setState(() => _phoneError = e.message);
      } else {
        showAppSnack(context, e.message, error: true);
      }
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _forgotPassword() {
    widget.st.startPasswordReset();
    setState(() => _usePassword = false);
    showAppSnack(context, 'أدخل رقمك وسنرسل رمز تحقق، ثم تختار كلمة مرور جديدة');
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
    if (name.length < 2 && !widget.st.passwordResetPending) {
      showAppSnack(context, 'أدخل اسمك الكامل', error: true);
      return;
    }
    final localError = HarajState.validateLocalPhone(normalizeDigits(phoneCtrl.text));
    setState(() => _phoneError = localError);
    if (localError != null) return;

    setState(() => _sending = true);
    // مع تفعيل كلمة المرور: «مستخدم جديد» للتسجيل فقط، و«نسيت كلمة المرور» للحسابات الموجودة فقط.
    final purpose = !widget.st.passwordLogin
        ? ''
        : widget.st.passwordResetPending
            ? 'reset'
            : 'register';
    try {
      final request = await widget.st.requestOtp(phoneCtrl.text, purpose: purpose);
      if (!mounted) return;
      await Navigator.of(context).push(
        stateRoute(
          widget.st,
          () => OtpVerifyPage(widget.st, request: request, name: name, purpose: purpose),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == ApiErrorCodes.invalidPhone) {
        setState(() => _phoneError = e.message);
      } else if (e.code == ApiErrorCodes.accountExists) {
        // الرقم مسجل: ننقله لتبويب تسجيل الدخول مع إبقاء الرقم مكتوباً.
        setState(() => _usePassword = true);
        showAppSnack(context, e.message, error: true);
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
    return AmbienceStage(st: widget.st, screen: 'login', child: Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          NetworkPhoto(
            url: widget.st.loginBackgroundUrl.isNotEmpty
                ? widget.st.loginBackgroundUrl
                : AppImages.riyadhHero,
            fit: BoxFit.cover,
          ),
          // خلفية مخصصة من استوديو التصميم (لون أو تدرج أو صورة) فوق الصورة الافتراضية.
          if (context.surface('loginBackground') != null) SurfaceFill(context.surface('loginBackground')!),
          // فيديو خلفية شاشة الدخول من الإدارة (الخلفيات الحية).
          AmbienceVideo(st: widget.st, target: 'login'),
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
                      Text(
                        widget.st.displayAppName,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.st.appTagline.isEmpty
                            ? 'حسابات موثّقة برقم الجوال'
                            : '${widget.st.appTagline} — حسابات موثّقة برقم الجوال',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                      const SizedBox(height: 28),
                      if (widget.st.passwordLogin && !widget.st.passwordResetPending) ...[
                        Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: widget.st.loginTabsWidth),
                            child: _AuthTabs(
                              loginSelected: _usePassword,
                              onChanged: _sending
                                  ? null
                                  : (login) {
                                      widget.st.cancelPasswordReset();
                                      setState(() => _usePassword = login);
                                    },
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 360),
                          child: Container(
                            // إطار ذهبي متدرج يبرز البطاقة.
                            padding: const EdgeInsets.all(1.6),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(25.6),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  widget.st.loginCardBorderColor ?? p.goldLight,
                                  (widget.st.loginCardBorderColor ?? p.gold).withValues(alpha: 0.35),
                                  widget.st.loginCardBorderColor ?? p.gold,
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.4),
                                  blurRadius: 30,
                                  offset: const Offset(0, 14),
                                ),
                                BoxShadow(color: p.gold.withValues(alpha: 0.2), blurRadius: 18),
                              ],
                            ),
                            child: GlassBox(
                        radius: 24,
                        blur: 24,
                        opacity: widget.st.loginCardOpacity,
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                        child: Theme(
                          data: Theme.of(context).copyWith(
                            // خطوط وأحجام وألوان شاشة الدخول كلها من تطبيق الإدارة.
                            textTheme: Theme.of(context).textTheme.copyWith(
                                  bodyLarge: TextStyle(
                                    fontSize: widget.st.loginFieldFontSize,
                                    fontWeight: widget.st.loginWeight,
                                    color: widget.st.loginFieldTextColor,
                                    letterSpacing: 0.2,
                                    height: 1.3,
                                  ),
                                  titleMedium: TextStyle(
                                    fontSize: widget.st.loginFieldFontSize,
                                    fontWeight: widget.st.loginWeight,
                                    color: widget.st.loginFieldTextColor,
                                  ),
                                ),
                            inputDecorationTheme: Theme.of(context).inputDecorationTheme.copyWith(
                                  fillColor: Colors.white.withValues(alpha: 0.94),
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: widget.st.loginFieldHeight),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(widget.st.loginFieldRadius)),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(widget.st.loginFieldRadius),
                                    borderSide: BorderSide(color: p.gold.withValues(alpha: 0.45)),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(widget.st.loginFieldRadius),
                                    borderSide: BorderSide(color: p.gold, width: 1.8),
                                  ),
                                  labelStyle: TextStyle(
                                      fontSize: widget.st.loginLabelFontSize,
                                      fontWeight: FontWeight.w800,
                                      color: widget.st.loginLabelColor ?? p.primaryDark),
                                  floatingLabelStyle: TextStyle(
                                      fontSize: widget.st.loginLabelFontSize + 0.5,
                                      fontWeight: FontWeight.w900,
                                      color: widget.st.loginLabelColor ?? p.primaryDark),
                                  hintStyle: TextStyle(fontSize: widget.st.loginLabelFontSize, color: Colors.black38),
                                  prefixIconColor: p.primary,
                                ),
                            filledButtonTheme: FilledButtonThemeData(
                              style: FilledButton.styleFrom(
                                backgroundColor: widget.st.loginButtonColor ?? p.primary,
                                foregroundColor: Colors.white,
                                minimumSize: Size.fromHeight(widget.st.loginButtonHeight),
                                textStyle: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900),
                                elevation: 8,
                                shadowColor: p.primary.withValues(alpha: 0.6),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  side: BorderSide(color: p.gold.withValues(alpha: 0.85), width: 1.4),
                                ),
                              ),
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
                              Text(
                                _usePassword
                                    ? 'تسجيل الدخول'
                                    : widget.st.passwordResetPending
                                        ? 'استعادة كلمة المرور'
                                        : 'إنشاء حساب جديد',
                                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Colors.white),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _usePassword
                                    ? 'أدخل رقم جوالك وكلمة المرور'
                                    : widget.st.passwordResetPending
                                        ? 'أدخل رقمك وسنرسل لك كود تأكيد، ثم تختار كلمة مرور جديدة'
                                        : 'أدخل اسمك ورقم جوالك وسنرسل لك كود التأكيد',
                                style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                              ),
                              const SizedBox(height: 12),
                              if (!_usePassword && !widget.st.passwordResetPending) ...[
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
                              ],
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
                                        onSubmitted: (_) => _usePassword ? null : _sendCode(),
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
                              if (_usePassword) ...[
                                const SizedBox(height: 12),
                                TextField(
                                  controller: passCtrl,
                                  obscureText: _hidePass,
                                  textDirection: TextDirection.ltr,
                                  autofillHints: const [AutofillHints.password],
                                  onSubmitted: (_) => _loginPassword(),
                                  decoration: InputDecoration(
                                    labelText: 'كلمة المرور',
                                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                                    suffixIcon: IconButton(
                                      icon: Icon(_hidePass ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                                      onPressed: () => setState(() => _hidePass = !_hidePass),
                                    ),
                                  ),
                                ),
                                Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: TextButton(
                                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                                    onPressed: _sending ? null : _forgotPassword,
                                    child: const Text('نسيت كلمة المرور؟'),
                                  ),
                                ),
                                FilledButton.icon(
                                  onPressed: _sending ? null : _loginPassword,
                                  icon: _sending
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                        )
                                      : const Icon(Icons.login_rounded),
                                  label: Text(_sending ? 'جاري الدخول...' : 'تسجيل الدخول'),
                                ),
                              ] else ...[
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
                                label: Text(_sending ? 'جاري الإرسال...' : 'إرسال كود التأكيد'),
                              ),
                              if (widget.st.passwordResetPending)
                                TextButton(
                                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                                  onPressed: () {
                                    widget.st.cancelPasswordReset();
                                    setState(() => _usePassword = true);
                                  },
                                  child: const Text('رجوع لتسجيل الدخول بكلمة المرور'),
                                ),
                              ],
                              const SizedBox(height: 10),
                              if (widget.st.staffLogin != null)
                                TextButton.icon(
                                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                                  onPressed: () => widget.st.staffLogin!(context),
                                  icon: const Icon(Icons.admin_panel_settings_rounded),
                                  label: const Text('دخول المشرفين'),
                                ),
                            ],
                          ),
                        ),
                        ),
                      ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      // خيارات سفلية بأيقونات دائرية بارزة وتحت كل أيقونة اسم صغير.
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 360),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              if (widget.st.shows('login.guest') && widget.st.allowGuest)
                                _LoginQuickAction(
                                  icon: Icons.travel_explore_rounded,
                                  label: widget.st.tx('login.guest', 'دخول الزائر'),
                                  onTap: _sending ? null : widget.st.loginAsGuest,
                                ),
                              _LoginQuickAction(
                                icon: Icons.support_agent_rounded,
                                label: 'الدعم الفني',
                                onTap: () => Navigator.push(
                                    context, stateRoute(widget.st, () => GuestSupportPage(widget.st))),
                              ),
                              _LoginQuickAction(
                                icon: Icons.business_center_rounded,
                                label: 'حساب أعمال',
                                onTap: _sending
                                    ? null
                                    : () async {
                                        widget.st.cancelPasswordReset();
                                        final login = await Navigator.push<bool>(
                                            context, stateRoute(widget.st, () => BusinessSignupPage(widget.st)));
                                        if (login == true && mounted) setState(() => _usePassword = widget.st.passwordLogin);
                                      },
                              ),
                            ],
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
    ));
  }
}

/// التقديم على حساب أعمال من شاشة الدخول: الاسم ورقم الجوال ثم رمز التحقق،
/// وبعد إنشاء الحساب تُفتح صفحة تقديم حساب الأعمال لإكمال البيانات والمستندات.
/// الرقم المسجل مسبقاً يُوجَّه لتسجيل الدخول والترقية من الملف الشخصي.
class BusinessSignupPage extends StatefulWidget {
  final HarajState st;
  const BusinessSignupPage(this.st, {super.key});

  @override
  State<BusinessSignupPage> createState() => _BusinessSignupPageState();
}

class _BusinessSignupPageState extends State<BusinessSignupPage> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _sending = false;
  String? _phoneError;

  static const _kinds = [
    (Icons.local_taxi_rounded, 'سائق مشاوير وتوصيل'),
    (Icons.local_shipping_rounded, 'نقل عفش وشحن'),
    (Icons.directions_car_rounded, 'معرض سيارات'),
    (Icons.chair_rounded, 'معرض أثاث'),
    (Icons.apartment_rounded, 'مكتب عقار'),
    (Icons.hotel_rounded, 'فندق وشقق'),
    (Icons.store_mall_directory_rounded, 'تاجر ومتجر'),
  ];

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _registered() async {
    final login = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.verified_user_rounded, color: ctx.palette.primary, size: 40),
        title: const Text('أنت مسجل لدينا'),
        content: const Text('هذا الرقم مسجل مسبقاً. ادخل لحسابك ثم قم بترقية حسابك إلى حساب أعمال من ملفك الشخصي.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إغلاق')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تسجيل الدخول')),
        ],
      ),
    );
    if (login == true && mounted) Navigator.pop(context, true);
  }

  Future<void> _continue() async {
    FocusScope.of(context).unfocus();
    final name = _name.text.trim();
    if (name.length < 2) {
      showAppSnack(context, 'أدخل الاسم التجاري أو اسمك الكامل', error: true);
      return;
    }
    final localError = HarajState.validateLocalPhone(normalizeDigits(_phone.text));
    setState(() => _phoneError = localError);
    if (localError != null) return;
    setState(() => _sending = true);
    try {
      final request = await widget.st.requestOtp(_phone.text, purpose: 'business');
      if (!mounted) return;
      await Navigator.of(context).push(
        stateRoute(widget.st, () => OtpVerifyPage(widget.st, request: request, name: name, purpose: 'business')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == ApiErrorCodes.accountExists) {
        await _registered();
      } else if (e.code == ApiErrorCodes.invalidPhone) {
        setState(() => _phoneError = e.message);
      } else {
        showAppSnack(context, e.message, error: true);
      }
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pickCountry() async {
    final picked = await showCountryPicker(context, selectedIso: widget.st.countryIso);
    if (picked != null) {
      widget.st.setCountry(picked.iso);
      setState(() => _phoneError = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(title: const Text('التقديم على حساب أعمال')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(colors: [p.primaryDark, p.primary]),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(children: [
                  Icon(Icons.business_center_rounded, color: Colors.white, size: 30),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text('حساب أعمال موثّق',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 19)),
                  ),
                ]),
                const SizedBox(height: 6),
                const Text(
                  'سجّل برقم جوالك، ثم أكمل بيانات نشاطك وأرفق المستندات. يراجع فريق الإدارة طلبك ويصلك القرار في الإشعارات.',
                  style: TextStyle(color: Colors.white70, height: 1.5, fontSize: 12.5),
                ),
                const SizedBox(height: 10),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final k in _kinds)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(k.$1, size: 15, color: Colors.white),
                        const SizedBox(width: 4),
                        Text(k.$2, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
                      ]),
                    ),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _StepRow(n: 1, text: 'الاسم ورقم الجوال', active: true),
          _StepRow(n: 2, text: 'رمز التحقق وكلمة المرور', active: false),
          _StepRow(n: 3, text: 'نوع النشاط والمستندات', active: false),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'الاسم التجاري أو اسمك الكامل', prefixIcon: Icon(Icons.badge_outlined)),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CountryButton(country: widget.st.country, onTap: _sending ? null : _pickCountry),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹]'))],
                  decoration: InputDecoration(
                    labelText: 'رقم الجوال',
                    hintText: widget.st.country.sample.isEmpty ? null : widget.st.country.sample,
                    errorText: _phoneError,
                    prefixIcon: const Icon(Icons.phone_iphone_rounded),
                  ),
                  onSubmitted: (_) => _continue(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: _sending ? null : _continue,
            icon: _sending
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.sms_rounded),
            label: Text(_sending ? 'جاري الإرسال...' : 'إرسال رمز التحقق'),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('لديك حساب؟ سجّل الدخول ورقِّ حسابك من ملفك الشخصي'),
          ),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  final int n;
  final String text;
  final bool active;
  const _StepRow({required this.n, required this.text, required this.active});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        CircleAvatar(
          radius: 13,
          backgroundColor: active ? p.primary : p.border,
          child: Text('$n', style: TextStyle(color: active ? Colors.white : p.muted, fontWeight: FontWeight.w900, fontSize: 12.5)),
        ),
        const SizedBox(width: 10),
        Text(text, style: TextStyle(fontWeight: active ? FontWeight.w900 : FontWeight.w600, color: active ? p.ink : p.muted)),
      ]),
    );
  }
}

/// زر دائري صغير بارز وتحته اسم صغير (أسفل شاشة الدخول).
class _LoginQuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  const _LoginQuickAction({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(40),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [p.primaryLight, p.primary, p.primaryDark],
                ),
                border: Border.all(color: p.gold, width: 1.6),
                boxShadow: [
                  BoxShadow(color: p.gold.withValues(alpha: 0.35), blurRadius: 12),
                  BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 4)),
                ],
              ),
              child: Icon(icon, color: Colors.white, size: 26),
            ),
            const SizedBox(height: 5),
            Text(label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                )),
          ],
        ),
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
            height: 46,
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
  final String purpose;
  const OtpVerifyPage(this.st,
      {super.key, required this.request, required this.name, this.purpose = ''});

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
      if (widget.purpose == 'business') widget.st.openBusinessAfterLogin = true;
      // المستخدم الجديد ينتقل مباشرة لإنشاء كلمة المرور (شاشة التطبيق الرئيسية تعرضها تلقائياً).
      showAppSnack(
          context,
          widget.st.mustSetPassword
              ? 'تم تأكيد رقمك ✅ أنشئ الآن كلمة مرور لحسابك'
              : 'تم تأكيد رقم جوالك بنجاح، أهلاً ${widget.st.userName}');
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
      final next = await widget.st.requestOtp(_request.phoneE164, purpose: widget.purpose);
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
                'رمز التجربة: $devCode',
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

/// تعيين كلمة مرور ثابتة بعد أول تحقق برمز SMS (أو بعد «نسيت كلمة المرور»).
/// بعدها يدخل المستخدم برقمه وكلمة المرور بدون رسائل جديدة.
class SetPasswordPage extends StatefulWidget {
  final HarajState st;

  /// تغيير كلمة المرور من الإعدادات (يتطلب الحالية).
  final bool change;
  const SetPasswordPage(this.st, {super.key, this.change = false});

  @override
  State<SetPasswordPage> createState() => _SetPasswordPageState();
}

class _SetPasswordPageState extends State<SetPasswordPage> {
  final currentCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  final confirmCtrl = TextEditingController();
  bool _hide = true;
  bool _saving = false;

  @override
  void dispose() {
    currentCtrl.dispose();
    passCtrl.dispose();
    confirmCtrl.dispose();
    super.dispose();
  }

  int get _strength {
    final v = passCtrl.text;
    var score = 0;
    if (v.length >= 6) score++;
    if (v.length >= 10) score++;
    if (RegExp(r'[0-9]').hasMatch(v) && RegExp(r'[A-Za-z\u0600-\u06FF]').hasMatch(v)) score++;
    if (RegExp(r'[^A-Za-z0-9\u0600-\u06FF]').hasMatch(v)) score++;
    return score;
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (passCtrl.text.length < 6) {
      showAppSnack(context, 'كلمة المرور 6 خانات على الأقل', error: true);
      return;
    }
    if (passCtrl.text != confirmCtrl.text) {
      showAppSnack(context, 'تأكيد كلمة المرور غير مطابق', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.st.setPassword(passCtrl.text, currentPassword: widget.change ? currentCtrl.text : null);
      if (!mounted) return;
      showAppSnack(context, 'تم حفظ كلمة المرور. ادخل بها في المرات القادمة بدون رسائل.');
      if (widget.change && Navigator.canPop(context)) Navigator.pop(context);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final strength = _strength;
    final labels = ['ضعيفة', 'مقبولة', 'جيدة', 'قوية', 'ممتازة'];
    final colors = [p.danger, p.gold, p.gold, p.success, p.success];
    Widget field(TextEditingController c, String label, {TextInputAction action = TextInputAction.next}) =>
        TextField(
          controller: c,
          obscureText: _hide,
          textDirection: TextDirection.ltr,
          textInputAction: action,
          onChanged: (_) => setState(() {}),
          onSubmitted: action == TextInputAction.done ? (_) => _save() : null,
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: const Icon(Icons.lock_outline_rounded),
            suffixIcon: IconButton(
              icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
              onPressed: () => setState(() => _hide = !_hide),
            ),
          ),
        );
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.change ? 'تغيير كلمة المرور' : 'كلمة مرور حسابك'),
        automaticallyImplyLeading: widget.change,
        actions: [
          if (!widget.change)
            TextButton(
              onPressed: widget.st.logout,
              child: const Text('خروج', style: TextStyle(color: Colors.white)),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [p.primaryDark, p.primary]),
              ),
              child: const Icon(Icons.password_rounded, color: Colors.white, size: 42),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            widget.change
                ? 'أدخل كلمة المرور الحالية ثم الجديدة.'
                : widget.st.passwordResetPending
                    ? 'تم التحقق من رقمك ✅ اختر كلمة مرور جديدة.'
                    : 'تم التحقق من رقمك ✅\nاختر كلمة مرور ثابتة لتدخل بها لاحقاً بدون رسائل SMS.',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.ink, fontSize: 15, height: 1.6, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 20),
          if (widget.change) ...[
            field(currentCtrl, 'كلمة المرور الحالية'),
            const SizedBox(height: 12),
          ],
          field(passCtrl, 'كلمة المرور الجديدة'),
          const SizedBox(height: 8),
          if (passCtrl.text.isNotEmpty)
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: (strength + 1) / 5,
                      minHeight: 6,
                      color: colors[strength],
                      backgroundColor: p.border,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(labels[strength], style: TextStyle(color: colors[strength], fontWeight: FontWeight.w800)),
              ],
            ),
          const SizedBox(height: 12),
          field(confirmCtrl, 'تأكيد كلمة المرور', action: TextInputAction.done),
          const SizedBox(height: 8),
          Text('6 خانات على الأقل. يفضّل خلط الحروف والأرقام.', style: TextStyle(color: p.muted, fontSize: 12)),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.check_rounded),
            label: Text(_saving ? 'جاري الحفظ...' : 'حفظ كلمة المرور'),
          ),
        ],
      ),
    );
  }
}


/// خياران فوق لوحة الدخول: «تسجيل الدخول» و«مستخدم جديد».
class _AuthTabs extends StatelessWidget {
  final bool loginSelected;
  final ValueChanged<bool>? onChanged;
  const _AuthTabs({required this.loginSelected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget tab(String label, IconData icon, bool login) {
      final selected = loginSelected == login;
      return Expanded(
        child: GestureDetector(
          onTap: onChanged == null || selected ? null : () => onChanged!(login),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              gradient: selected
                  ? LinearGradient(colors: [Colors.white, Color.lerp(Colors.white, p.goldLight, 0.35)!])
                  : null,
              borderRadius: BorderRadius.circular(12),
              border: selected ? Border.all(color: p.gold, width: 1.2) : null,
              boxShadow: selected
                  ? [BoxShadow(color: p.gold.withValues(alpha: 0.45), blurRadius: 12, offset: const Offset(0, 3))]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: selected ? p.primaryDark : Colors.white),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                    color: selected ? p.primaryDark : Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: p.gold.withValues(alpha: 0.7), width: 1.2),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 12, offset: const Offset(0, 5))],
      ),
      child: Row(
        children: [
          tab('تسجيل الدخول', Icons.login_rounded, true),
          const SizedBox(width: 4),
          tab('مستخدم جديد', Icons.person_add_alt_1_rounded, false),
        ],
      ),
    );
  }
}
