import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../session.dart';
import '../ui.dart';

// ─────────────────────────── إعدادات التطبيق ───────────────────────────

class SettingsPage extends StatelessWidget {
  final AdminSession session;
  const SettingsPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/overview'),
      builder: (context, d, reload) => _SettingsForm(
        session: session,
        appConfig: asMap(d['appConfig']),
        pricing: asMap(d['pricingRules']),
        packages: asMap(d['packages']),
        onSaved: reload,
      ),
    );
  }
}

class _SettingsForm extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> appConfig;
  final Map<String, dynamic> pricing;
  final Map<String, dynamic> packages;
  final VoidCallback onSaved;
  const _SettingsForm({
    required this.session,
    required this.appConfig,
    required this.pricing,
    required this.packages,
    required this.onSaved,
  });

  @override
  State<_SettingsForm> createState() => _SettingsFormState();
}

class _PkgRow {
  final TextEditingController coins;
  final TextEditingController usd;
  _PkgRow(String c, String u)
      : coins = TextEditingController(text: c),
        usd = TextEditingController(text: u);
  void dispose() {
    coins.dispose();
    usd.dispose();
  }
}

class _SettingsFormState extends State<_SettingsForm> {
  static const _flags = {
    'enableAuctions': 'تفعيل المزادات',
    'enableRentals': 'تفعيل الإيجار والحجز',
    'enablePayPal': 'تفعيل الشحن عبر PayPal',
    'enableShipping': 'تفعيل طلب عربيات الشحن',
    'enableLiveTracking': 'إتاحة خيار «مشاركة موقعي المباشر» للمستخدمين',
    'notificationSound': 'نغمة حراج الخاصة مع إشعارات الجوال',
    'listingsPaid': 'نشر الإعلانات بالعملات الذهبية (إيقافه يجعل النشر مجانياً)',
    'requireKycToBid': 'اشتراط توثيق الهوية للمزايدة',
    'maintenanceMode': 'وضع الصيانة (إيقاف التطبيق مؤقتاً)',
  };
  static const _rules = {
    'auctionEntryFeeCoins': 'رسوم دخول المزاد (عملة)',
    'standardAdCostCoins': 'سعر الإعلان العادي (عملة)',
    'featuredAdCostCoins': 'سعر الإعلان المميز (عملة)',
    'adDurationDays': 'مدة الإعلان (يوم)',
    'featuredDurationDays': 'مدة التمييز (يوم)',
    'bumpCostCoins': 'سعر تحديث الإعلان للأعلى (عملة)',
    'nameChangeCostCoins': 'سعر تغيير الاسم (عملة، 0 = مجاني)',
    'chatMediaCostCoins': 'سعر إرسال صورة/فيديو/صوت في الدردشة (عملة، 0 = مجاني)',
    'coinPriceHalalas': 'سعر العملة الذهبية الواحدة بالهللة (100 هللة = 1 ريال، و0 يوقف الشحن الحر)',
    'customMinCoins': 'أقل عدد عملات في الشحن الحر',
    'customMaxCoins': 'أكبر عدد عملات في الشحن الحر',
  };

  late final Map<String, bool> _flagValues = {
    for (final k in _flags.keys) k: widget.appConfig[k] == true,
  };
  late final maintenanceCtrl =
      TextEditingController(text: widget.appConfig['maintenanceMessage']?.toString() ?? '');
  late final minPhotosCtrl = TextEditingController(text: '${widget.appConfig['minPhotos'] ?? 4}');
  late final maxPhotosCtrl = TextEditingController(text: '${widget.appConfig['maxPhotos'] ?? 10}');
  late final maxVideoMbCtrl = TextEditingController(text: '${widget.appConfig['maxVideoMB'] ?? 25}');
  late final maxVideoSecCtrl = TextEditingController(text: '${widget.appConfig['maxVideoSeconds'] ?? 60}');
  late final driverFeeCtrl = TextEditingController(text: '${widget.appConfig['driverAcceptFeeCoins'] ?? 5}');
  late final driverRadiusCtrl = TextEditingController(text: '${widget.appConfig['driverRadiusKm'] ?? 30}');
  late final partnerListingCtrl = TextEditingController(text: '${widget.appConfig['partnerListingCostCoins'] ?? 10}');
  late String _videoMode = widget.appConfig['videoMode']?.toString() ?? 'required';
  late bool _passwordLogin = widget.appConfig['passwordLogin'] != false;
  late bool _kycEnabled = widget.appConfig['kycEnabled'] != false;
  late String _kycDoc = widget.appConfig['kycDocumentPhoto']?.toString() ?? 'required';
  late String _kycVideo = widget.appConfig['kycSelfieVideo']?.toString() ?? 'optional';
  late final welcomeCtrl =
      TextEditingController(text: '${widget.appConfig['welcomeBonusCoins'] ?? 50}');
  late final announcementCtrl =
      TextEditingController(text: widget.appConfig['announcement']?.toString() ?? '');
  late final Map<String, TextEditingController> _ruleCtrls = {
    for (final k in _rules.keys) k: TextEditingController(text: '${widget.pricing[k] ?? ''}'),
  };
  late final List<_PkgRow> _pkgs = widget.packages.values
      .whereType<Map<String, dynamic>>()
      // الأسعار تُعرض وتُكتب بالريال (تُحوَّل للدولار لـ PayPal بسعر 3.75 الثابت).
      .map((p) => _PkgRow('${p['coins']}', ((double.tryParse('${p['amount']}') ?? 0) * 3.75).toStringAsFixed(2)))
      .toList();
  bool _saving = false;

  @override
  void dispose() {
    maintenanceCtrl.dispose();
    announcementCtrl.dispose();
    welcomeCtrl.dispose();
    for (final c in [minPhotosCtrl, maxPhotosCtrl, maxVideoMbCtrl, maxVideoSecCtrl, driverFeeCtrl, driverRadiusCtrl, partnerListingCtrl]) {
      c.dispose();
    }
    for (final c in _ruleCtrls.values) {
      c.dispose();
    }
    for (final p in _pkgs) {
      p.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final rules = <String, dynamic>{};
    for (final e in _ruleCtrls.entries) {
      final v = int.tryParse(e.value.text.trim());
      if (v == null || v < 0) {
        showMsg(context, 'قيمة غير صحيحة في: ${_rules[e.key]}', error: true);
        return;
      }
      rules[e.key] = v;
    }
    final packages = <String, dynamic>{};
    for (final p in _pkgs) {
      final c = int.tryParse(p.coins.text.trim());
      final sar = double.tryParse(p.usd.text.trim());
      final u = sar == null ? null : sar / 3.75;
      if (c == null || c <= 0 || u == null || u < 0.01) {
        showMsg(context, 'تحقق من الباقات: العملات والسعر يجب أن تكون أكبر من صفر', error: true);
        return;
      }
      if (packages.containsKey('$c')) {
        showMsg(context, 'يوجد باقتان بنفس عدد العملات ($c)', error: true);
        return;
      }
      packages['$c'] = {'coins': c, 'amount': u.toStringAsFixed(2), 'currency': 'USD'};
    }
    final minPhotos = int.tryParse(minPhotosCtrl.text.trim());
    final maxPhotos = int.tryParse(maxPhotosCtrl.text.trim());
    final maxVideoMb = int.tryParse(maxVideoMbCtrl.text.trim());
    final maxVideoSec = int.tryParse(maxVideoSecCtrl.text.trim());
    if (minPhotos == null || minPhotos < 0 || minPhotos > 20 ||
        maxPhotos == null || maxPhotos < 1 || maxPhotos > 20 ||
        minPhotos > maxPhotos) {
      showMsg(context, 'عدد الصور: الأدنى من 0 إلى 20، والأقصى من 1 إلى 20، والأدنى لا يتجاوز الأقصى', error: true);
      return;
    }
    if (maxVideoMb == null || maxVideoMb < 1 || maxVideoMb > 50 ||
        maxVideoSec == null || maxVideoSec < 5 || maxVideoSec > 300) {
      showMsg(context, 'حجم الفيديو من 1 إلى 50 ميجا، ومدته من 5 إلى 300 ثانية', error: true);
      return;
    }
    final welcome = int.tryParse(welcomeCtrl.text.trim());
    if (welcome == null || welcome < 0) {
      showMsg(context, 'هدية الترحيب رقم صحيح من 0 فأكثر', error: true);
      return;
    }
    if (packages.isEmpty) {
      showMsg(context, 'أضف باقة واحدة على الأقل', error: true);
      return;
    }
    setState(() => _saving = true);
    final s = widget.session;
    final ok = await runAction(context, s, () async {
      await s.api.put('/api/admin/app-config', {
        ..._flagValues,
        'maintenanceMessage': maintenanceCtrl.text.trim(),
        'announcement': announcementCtrl.text.trim(),
        'welcomeBonusCoins': welcome,
        'minPhotos': minPhotos,
        'maxPhotos': maxPhotos,
        'videoMode': _videoMode,
        'maxVideoMB': maxVideoMb,
        'maxVideoSeconds': maxVideoSec,
        'driverAcceptFeeCoins': int.tryParse(driverFeeCtrl.text.trim()) ?? 0,
        'driverRadiusKm': int.tryParse(driverRadiusCtrl.text.trim()) ?? 30,
        'partnerListingCostCoins': int.tryParse(partnerListingCtrl.text.trim()) ?? 0,
        'passwordLogin': _passwordLogin,
        'kycEnabled': _kycEnabled,
        'kycDocumentPhoto': _kycDoc,
        'kycSelfieVideo': _kycVideo,
      });
      await s.api.put('/api/admin/config', {'pricingRules': rules, 'packages': packages});
    }, success: 'تم حفظ الإعدادات، وتظهر في تطبيق المستخدمين فوراً');
    if (mounted) setState(() => _saving = false);
    if (ok) widget.onSaved();
  }

  Widget _modes(String value, ValueChanged<String> onChanged, {String offLabel = 'معطّل'}) => SegmentedButton<String>(
        segments: [
          const ButtonSegment(value: 'required', label: Text('إجباري'), icon: Icon(Icons.priority_high_rounded)),
          const ButtonSegment(value: 'optional', label: Text('اختياري'), icon: Icon(Icons.tune_rounded)),
          ButtonSegment(value: 'off', label: Text(offLabel), icon: const Icon(Icons.block_rounded)),
        ],
        selected: {value},
        onSelectionChanged: (v) => onChanged(v.first),
      );

  Widget _tab(List<Widget> children) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: children,
      );

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Column(
        children: [
          Material(
            color: Theme.of(context).colorScheme.surface,
            child: const TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(icon: Icon(Icons.toggle_on_outlined), text: 'الخدمات'),
                Tab(icon: Icon(Icons.perm_media_outlined), text: 'الإعلانات'),
                Tab(icon: Icon(Icons.verified_user_outlined), text: 'الدخول والتوثيق'),
                Tab(icon: Icon(Icons.payments_outlined), text: 'الأسعار والباقات'),
                Tab(icon: Icon(Icons.sms_outlined), text: 'الرسائل'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _tab([
        const SectionHeader('تشغيل وإيقاف الخدمات'),
        Card(
          child: Column(
            children: [
              for (final e in _flags.entries)
                SwitchListTile(
                  title: Text(e.value),
                  value: _flagValues[e.key] ?? false,
                  activeThumbColor: e.key == 'maintenanceMode' ? AdminColors.gold : null,
                  onChanged: (v) => setState(() => _flagValues[e.key] = v),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: maintenanceCtrl,
          maxLines: 2,
          decoration: const InputDecoration(labelText: 'رسالة الصيانة (تظهر للمستخدمين)'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: announcementCtrl,
          maxLines: 2,
          decoration: const InputDecoration(labelText: 'شريط إعلان عام أعلى الصفحة الرئيسية (اختياري)'),
        ),
                ]),
                _tab([
        const SectionHeader('صور وفيديو الإعلان'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: minPhotosCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'أقل عدد صور (إجباري)'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: maxPhotosCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'أقصى عدد صور'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text('فيديو الإعلان', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'required', label: Text('إجباري'), icon: Icon(Icons.videocam_rounded)),
                    ButtonSegment(value: 'optional', label: Text('اختياري'), icon: Icon(Icons.video_call_outlined)),
                    ButtonSegment(value: 'off', label: Text('معطّل'), icon: Icon(Icons.videocam_off_outlined)),
                  ],
                  selected: {_videoMode},
                  onSelectionChanged: (v) => setState(() => _videoMode = v.first),
                ),
                if (_videoMode != 'off') ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: maxVideoSecCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'أقصى مدة (ثانية)'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: maxVideoMbCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'أقصى حجم (ميجا)'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
                ]),
                _tab(_securityTab()),
                _tab([
        const SectionHeader('الأسعار والمدد'),
        TextField(
          controller: welcomeCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'هدية الترحيب للمستخدم الجديد (عملة)'),
        ),
        const SizedBox(height: 10),
        for (final e in _rules.entries) ...[
          TextField(
            controller: _ruleCtrls[e.key],
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: e.value),
          ),
          const SizedBox(height: 10),
        ],
        const SectionHeader('حسابات الأعمال: العمولات'),
        TextField(
          controller: driverFeeCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'عمولة قبول السائق للطلب (عملة)', helperText: 'لا يقبل السائق أي طلب إلا برصيد يكفيها'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: driverRadiusCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'نطاق إرسال الطلبات للسائقين (كم)'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: partnerListingCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'سعر نشر المنتج للمعارض والمكاتب (عملة)'),
        ),
        SectionHeader(
          'باقات العملات (السعر بالريال السعودي)',
          trailing: TextButton.icon(
            onPressed: () => setState(() => _pkgs.add(_PkgRow('', ''))),
            icon: const Icon(Icons.add_rounded),
            label: const Text('باقة'),
          ),
        ),
        for (var i = 0; i < _pkgs.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _pkgs[i].coins,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'العملات'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _pkgs[i].usd,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'السعر ر.س'),
                  ),
                ),
                IconButton(
                  tooltip: 'حذف',
                  onPressed: () => setState(() => _pkgs.removeAt(i).dispose()),
                  icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger),
                ),
              ],
            ),
          ),
                ]),
                _tab([_SmsIntegrationCard(session: widget.session)]),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 12, offset: Offset(0, -2))],
              ),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.save_rounded),
                  label: Text(_saving ? 'جاري الحفظ...' : 'حفظ كل الإعدادات'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _securityTab() => [
        const SectionHeader('تسجيل الدخول'),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.password_rounded),
                title: const Text('الدخول بكلمة مرور ثابتة'),
                subtitle: const Text(
                    'بعد أول تحقق برمز SMS يختار المستخدم كلمة مرور ويدخل بها لاحقاً بدون رسائل. «نسيت كلمة المرور» يرسل رمزاً واحداً فقط.'),
                value: _passwordLogin,
                onChanged: (v) => setState(() => _passwordLogin = v),
              ),
              const ListTile(
                leading: Icon(Icons.shield_moon_outlined),
                title: Text('حماية تلقائية'),
                subtitle: Text('قفل الرقم 15 دقيقة بعد 5 محاولات خاطئة، وكلمات المرور مشفرة ولا تُعرض لأحد.'),
              ),
            ],
          ),
        ),
        const SectionHeader('توثيق الهوية'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.verified_rounded),
                  title: const Text('استقبال طلبات التوثيق'),
                  value: _kycEnabled,
                  onChanged: (v) => setState(() => _kycEnabled = v),
                ),
                if (_kycEnabled) ...[
                  const Divider(),
                  const Text('صورة الهوية أو الجواز', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  _modes(_kycDoc, (v) => setState(() => _kycDoc = v)),
                  const SizedBox(height: 16),
                  const Text('فيديو التحقق الحي (سيلفي)', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  const Text('يسجّل المستخدم مقطعاً بالكاميرا الأمامية يقول فيه رمزاً عشوائياً ويدير رأسه.',
                      style: TextStyle(fontSize: 12, color: AdminColors.muted)),
                  const SizedBox(height: 6),
                  _modes(_kycVideo, (v) => setState(() => _kycVideo = v)),
                  const SizedBox(height: 10),
                  const Text('المرفقات خاصة: لا يراها إلا صاحبها ومن لديه صلاحية «مراجعة التوثيق».',
                      style: TextStyle(fontSize: 12, color: AdminColors.muted)),
                ],
              ],
            ),
          ),
        ),
      ];
}

// ─────────────────────────── المظهر والثيم ───────────────────────────

const _presets = {
  'emerald': ('الزمردي', [Color(0xFF064E3B), Color(0xFF065F46), Color(0xFF059669)]),
  'royal': ('الأزرق الملكي', [Color(0xFF172554), Color(0xFF1E3A8A), Color(0xFF2563EB)]),
  'desert': ('الصحراوي', [Color(0xFF7C2D12), Color(0xFF9A3412), Color(0xFFC2410C)]),
  'burgundy': ('العنابي', [Color(0xFF4C0519), Color(0xFF881337), Color(0xFFBE123C)]),
  'slate': ('الرمادي الفاخر', [Color(0xFF0F172A), Color(0xFF334155), Color(0xFF475569)]),
};

class AppearancePage extends StatelessWidget {
  final AdminSession session;
  const AppearancePage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/overview'),
      builder: (context, d, reload) =>
          _AppearanceForm(session: session, initial: asMap(d['appearance']), onSaved: reload),
    );
  }
}

class _AppearanceForm extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> initial;
  final VoidCallback onSaved;
  const _AppearanceForm({required this.session, required this.initial, required this.onSaved});

  @override
  State<_AppearanceForm> createState() => _AppearanceFormState();
}

class _AppearanceFormState extends State<_AppearanceForm> {
  late String _preset = widget.initial['defaultPreset']?.toString() ?? 'emerald';
  late String _mode = widget.initial['defaultMode']?.toString() ?? 'light';
  late bool _allowUser = widget.initial['allowUserThemeChange'] != false;
  late String _bg = widget.initial['backgroundStyle']?.toString() ?? 'gradient';
  late final bgUrlCtrl = TextEditingController(text: widget.initial['backgroundImageUrl']?.toString() ?? '');
  late double _opacity = ((widget.initial['glassOpacity'] as num?) ?? 0.72).toDouble().clamp(0.2, 1.0);
  late double _blur = ((widget.initial['blurSigma'] as num?) ?? 14).toDouble().clamp(0.0, 30.0);
  late final appNameCtrl = TextEditingController(text: widget.initial['appName']?.toString() ?? 'حراج السعودية');
  late final taglineCtrl = TextEditingController(text: widget.initial['tagline']?.toString() ?? '');
  late final logoCtrl = TextEditingController(text: widget.initial['logoUrl']?.toString() ?? '');
  late final loginImgCtrl = TextEditingController(text: widget.initial['loginImageUrl']?.toString() ?? '');
  late String _primaryHex = widget.initial['primaryColor']?.toString() ?? '';
  late String _accentHex = widget.initial['accentColor']?.toString() ?? '';
  late String _btnStyle = widget.initial['buttonStyle']?.toString() ?? 'filled';
  late double _btnRadius = ((widget.initial['buttonRadius'] as num?) ?? 14).toDouble().clamp(0.0, 32.0);
  late double _cardRadius = ((widget.initial['cardRadius'] as num?) ?? 18).toDouble().clamp(0.0, 36.0);
  late double _fontScale = ((widget.initial['fontScale'] as num?) ?? 1).toDouble().clamp(0.85, 1.3);
  bool _saving = false;

  static const _swatches = [
    '', '#065F46', '#0F766E', '#1E3A8A', '#2563EB', '#6D28D9', '#BE123C',
    '#C2410C', '#B45309', '#0F172A', '#475569', '#15803D',
  ];

  @override
  void dispose() {
    bgUrlCtrl.dispose();
    appNameCtrl.dispose();
    taglineCtrl.dispose();
    logoCtrl.dispose();
    loginImgCtrl.dispose();
    super.dispose();
  }

  Color? _hex(String v) =>
      RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(v) ? Color(int.parse('FF${v.substring(1)}', radix: 16)) : null;

  Widget _colorRow(String title, String value, ValueChanged<String> onPick) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final hex in _swatches)
                InkWell(
                  onTap: () => onPick(hex),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: _hex(hex) ?? AdminColors.card,
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: value.toUpperCase() == hex.toUpperCase() ? Colors.white : AdminColors.border,
                          width: value.toUpperCase() == hex.toUpperCase() ? 3 : 1),
                    ),
                    child: hex.isEmpty
                        ? const Tooltip(message: 'حسب الهوية', child: Icon(Icons.auto_awesome_rounded, size: 16))
                        : null,
                  ),
                ),
            ],
          ),
        ],
      );

  Future<void> _save() async {
    if (appNameCtrl.text.trim().isEmpty) {
      showMsg(context, 'اكتب اسم التطبيق', error: true);
      return;
    }
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put('/api/admin/appearance', {
        'defaultPreset': _preset,
        'defaultMode': _mode,
        'allowUserThemeChange': _allowUser,
        'backgroundStyle': _bg,
        'backgroundImageUrl': bgUrlCtrl.text.trim(),
        'glassOpacity': double.parse(_opacity.toStringAsFixed(2)),
        'blurSigma': _blur.roundToDouble(),
        'appName': appNameCtrl.text.trim(),
        'tagline': taglineCtrl.text.trim(),
        'logoUrl': logoCtrl.text.trim(),
        'loginImageUrl': loginImgCtrl.text.trim(),
        'primaryColor': _primaryHex,
        'accentColor': _accentHex,
        'buttonStyle': _btnStyle,
        'buttonRadius': _btnRadius.roundToDouble(),
        'cardRadius': _cardRadius.roundToDouble(),
        'fontScale': double.parse(_fontScale.toStringAsFixed(2)),
      }),
      success: 'تم حفظ المظهر، ويُطبّق في تطبيق المستخدمين عند فتحه',
    );
    if (mounted) setState(() => _saving = false);
    if (ok) widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final colors = (_presets[_preset] ?? _presets['emerald']!).$2;
    final url = bgUrlCtrl.text.trim();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SectionHeader('معاينة'),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: 170,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_bg == 'image' && url.startsWith('https://'))
                  Image.network(url, fit: BoxFit.cover, errorBuilder: (context, error, stack) => const SizedBox())
                else if (_bg == 'plain')
                  ColoredBox(color: _mode == 'dark' ? const Color(0xFF0B1120) : const Color(0xFFF3F6F5))
                else
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: colors,
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                    ),
                  ),
                Center(
                  child: Container(
                    width: 240,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: (_mode == 'dark' ? const Color(0xFF151C2C) : Colors.white)
                          .withValues(alpha: _opacity),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('بطاقة زجاجية',
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: _mode == 'dark' ? Colors.white : const Color(0xFF0F172A))),
                        const SizedBox(height: 8),
                        Builder(builder: (context) {
                          final c = _hex(_primaryHex) ?? colors[1];
                          return Container(
                            height: 34,
                            decoration: BoxDecoration(
                              color: _btnStyle == 'filled'
                                  ? c
                                  : _btnStyle == 'soft'
                                      ? c.withValues(alpha: 0.18)
                                      : Colors.transparent,
                              border: _btnStyle == 'outlined' ? Border.all(color: c, width: 1.6) : null,
                              borderRadius: BorderRadius.circular(_btnRadius),
                            ),
                            alignment: Alignment.center,
                            child: Text(appNameCtrl.text.isEmpty ? 'زر' : 'زر ${appNameCtrl.text}',
                                style: TextStyle(color: _btnStyle == 'filled' ? Colors.white : c, fontWeight: FontWeight.w700)),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SectionHeader('هوية التطبيق'),
        TextField(
          controller: appNameCtrl,
          maxLength: 30,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'اسم التطبيق (يظهر في الدخول والرئيسية)'),
        ),
        TextField(
          controller: taglineCtrl,
          maxLength: 60,
          decoration: const InputDecoration(labelText: 'الشعار النصي تحت الاسم'),
        ),
        _ImageField(
          session: widget.session,
          controller: logoCtrl,
          label: 'شعار التطبيق داخل التطبيق (مربع، PNG بخلفية شفافة)',
          square: true,
          onChanged: () => setState(() {}),
        ),
        const SizedBox(height: 10),
        _ImageField(
          session: widget.session,
          controller: loginImgCtrl,
          label: 'صورة خلفية شاشة الدخول',
          onChanged: () => setState(() {}),
        ),
        const SizedBox(height: 6),
        const Text(
          'أيقونة التطبيق على شاشة الجوال لا يمكن تغييرها عن بُعد (قيد من أندرويد)، وتتغير مع إصدار جديد. الشعار أعلاه يتغير داخل التطبيق فوراً.',
          style: TextStyle(color: AdminColors.muted, fontSize: 12),
        ),
        const SectionHeader('الألوان والأزرار'),
        _colorRow('اللون الرئيسي (الأزرار والشريط)', _primaryHex, (v) => setState(() => _primaryHex = v)),
        const SizedBox(height: 12),
        _colorRow('اللون الثانوي (العملات والشارات)', _accentHex, (v) => setState(() => _accentHex = v)),
        const SizedBox(height: 14),
        const Text('شكل الأزرار', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'filled', label: Text('ممتلئ')),
            ButtonSegment(value: 'soft', label: Text('ناعم')),
            ButtonSegment(value: 'outlined', label: Text('بإطار')),
          ],
          selected: {_btnStyle},
          onSelectionChanged: (v) => setState(() => _btnStyle = v.first),
        ),
        const SizedBox(height: 10),
        Text('استدارة الأزرار: ${_btnRadius.round()}'),
        Slider(value: _btnRadius, min: 0, max: 32, divisions: 32, onChanged: (v) => setState(() => _btnRadius = v)),
        Text('استدارة البطاقات: ${_cardRadius.round()}'),
        Slider(value: _cardRadius, min: 0, max: 36, divisions: 36, onChanged: (v) => setState(() => _cardRadius = v)),
        Text('حجم الخط: ${(_fontScale * 100).round()}%'),
        Slider(value: _fontScale, min: 0.85, max: 1.3, divisions: 9, onChanged: (v) => setState(() => _fontScale = v)),
        const SectionHeader('الهوية اللونية الافتراضية'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in _presets.entries)
              ChoiceChip(
                avatar: CircleAvatar(backgroundColor: e.value.$2[1]),
                label: Text(e.value.$1),
                selected: _preset == e.key,
                onSelected: (_) => setState(() => _preset = e.key),
              ),
          ],
        ),
        const SectionHeader('وضع العرض الافتراضي'),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'light', label: Text('فاتح'), icon: Icon(Icons.light_mode_rounded)),
            ButtonSegment(value: 'dark', label: Text('داكن'), icon: Icon(Icons.dark_mode_rounded)),
            ButtonSegment(value: 'system', label: Text('تلقائي'), icon: Icon(Icons.brightness_auto_rounded)),
          ],
          selected: {_mode},
          onSelectionChanged: (v) => setState(() => _mode = v.first),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('السماح للمستخدم بتغيير الثيم بنفسه'),
          value: _allowUser,
          onChanged: (v) => setState(() => _allowUser = v),
        ),
        const SectionHeader('الخلفية'),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'gradient', label: Text('متدرجة')),
            ButtonSegment(value: 'image', label: Text('صورة')),
            ButtonSegment(value: 'plain', label: Text('سادة')),
          ],
          selected: {_bg},
          onSelectionChanged: (v) => setState(() => _bg = v.first),
        ),
        if (_bg == 'image') ...[
          const SizedBox(height: 10),
          _ImageField(
            session: widget.session,
            controller: bgUrlCtrl,
            label: 'صورة الخلفية',
            onChanged: () => setState(() {}),
          ),
        ],
        const SectionHeader('الزجاج والشفافية'),
        Text('عتامة البطاقات: ${(_opacity * 100).round()}%'),
        Slider(
          value: _opacity,
          min: 0.2,
          max: 1,
          divisions: 16,
          onChanged: (v) => setState(() => _opacity = v),
        ),
        Text('قوة الضبابية خلف البطاقات: ${_blur.round()}'),
        Slider(
          value: _blur,
          min: 0,
          max: 30,
          divisions: 30,
          onChanged: (v) => setState(() => _blur = v),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.save_rounded),
          label: Text(_saving ? 'جاري الحفظ...' : 'حفظ المظهر'),
        ),
      ],
    );
  }
}

// ─────────────────────────── المحتوى والأقسام ───────────────────────────

const _icons = {
  'chair': Icons.chair_rounded,
  'apartment': Icons.apartment_rounded,
  'car': Icons.directions_car_rounded,
  'phone': Icons.smartphone_rounded,
  'gavel': Icons.gavel_rounded,
  'label': Icons.label_rounded,
  'home': Icons.home_rounded,
  'pets': Icons.pets_rounded,
  'sports': Icons.sports_soccer_rounded,
  'computer': Icons.computer_rounded,
  'tools': Icons.handyman_rounded,
  'fashion': Icons.checkroom_rounded,
  'baby': Icons.child_friendly_rounded,
  'game': Icons.sports_esports_rounded,
  'camera': Icons.photo_camera_rounded,
  'gift': Icons.card_giftcard_rounded,
};

class ContentPage extends StatelessWidget {
  final AdminSession session;
  const ContentPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/overview'),
      builder: (context, d, reload) =>
          _ContentForm(session: session, initial: asMap(d['content']), onSaved: reload),
    );
  }
}

class _Cat {
  String id;
  final TextEditingController name;
  String icon;
  bool active;
  String iconUrl;
  _Cat(this.id, String n, this.icon, this.active, [this.iconUrl = '']) : name = TextEditingController(text: n);
}

/// شريحة إعلان متحرك في الرئيسية.
class _Slide {
  String id;
  final TextEditingController image;
  final TextEditingController badge;
  final TextEditingController title;
  final TextEditingController subtitle;
  final TextEditingController button;
  final TextEditingController link;
  String linkType;
  bool active;
  _Slide(Map<String, dynamic> m)
      : id = m['id']?.toString() ?? '',
        image = TextEditingController(text: m['imageUrl']?.toString() ?? ''),
        badge = TextEditingController(text: m['badge']?.toString() ?? ''),
        title = TextEditingController(text: m['title']?.toString() ?? ''),
        subtitle = TextEditingController(text: m['subtitle']?.toString() ?? ''),
        button = TextEditingController(text: m['buttonText']?.toString() ?? ''),
        link = TextEditingController(text: m['link']?.toString() ?? ''),
        linkType = m['linkType']?.toString() ?? 'none',
        active = m['active'] != false;
  Map<String, dynamic> toJson() => {
        if (id.isNotEmpty) 'id': id,
        'imageUrl': image.text.trim(),
        'badge': badge.text.trim(),
        'title': title.text.trim(),
        'subtitle': subtitle.text.trim(),
        'buttonText': button.text.trim(),
        'linkType': linkType,
        'link': link.text.trim(),
        'active': active,
      };
  void dispose() {
    for (final c in [image, badge, title, subtitle, button, link]) {
      c.dispose();
    }
  }
}

class _ContentForm extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> initial;
  final VoidCallback onSaved;
  const _ContentForm({required this.session, required this.initial, required this.onSaved});

  @override
  State<_ContentForm> createState() => _ContentFormState();
}

class _ContentFormState extends State<_ContentForm> {
  late final List<_Cat> _cats = asMapList(widget.initial['categories'])
      .map((c) => _Cat(
            c['id']?.toString() ?? '',
            c['name']?.toString() ?? '',
            _icons.containsKey(c['icon']) ? c['icon'].toString() : 'label',
            c['active'] != false,
            c['iconUrl']?.toString() ?? '',
          ))
      .toList();
  late final List<_Slide> _slides = asMapList(widget.initial['banners']).map(_Slide.new).toList();
  late String _shape = widget.initial['categoryIconShape']?.toString() ?? 'rounded';
  late double _interval = ((widget.initial['bannerIntervalSec'] as num?) ?? 5).toDouble().clamp(2, 30);
  late final Map<String, dynamic> _banner = asMap(widget.initial['homeBanner']);
  late bool _bannerOn = _banner['active'] != false;
  late final badgeCtrl = TextEditingController(text: _banner['badge']?.toString() ?? '');
  late final bannerTitleCtrl = TextEditingController(text: _banner['title']?.toString() ?? '');
  late final bannerImgCtrl = TextEditingController(text: _banner['imageUrl']?.toString() ?? '');
  late final loginBgCtrl = TextEditingController(text: widget.initial['loginBackgroundUrl']?.toString() ?? '');
  late final phoneCtrl = TextEditingController(text: widget.initial['supportPhone']?.toString() ?? '');
  late final waCtrl = TextEditingController(text: widget.initial['supportWhatsapp']?.toString() ?? '');
  late final termsCtrl = TextEditingController(text: widget.initial['termsUrl']?.toString() ?? '');
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _cats) {
      c.name.dispose();
    }
    for (final sl in _slides) {
      sl.dispose();
    }
    for (final c in [badgeCtrl, bannerTitleCtrl, bannerImgCtrl, loginBgCtrl, phoneCtrl, waCtrl, termsCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _addCategory() async {
    final idCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('قسم جديد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'اسم القسم')),
            const SizedBox(height: 10),
            TextField(
              controller: idCtrl,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'المعرّف بالإنجليزية',
                hintText: 'electronics',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إضافة')),
        ],
      ),
    );
    final id = idCtrl.text.trim().toLowerCase();
    final name = nameCtrl.text.trim();
    idCtrl.dispose();
    nameCtrl.dispose();
    if (ok != true || !mounted) return;
    if (!RegExp(r'^[a-z0-9_]{2,32}$').hasMatch(id) || name.isEmpty) {
      showMsg(context, 'المعرّف أحرف إنجليزية صغيرة وأرقام فقط، والاسم مطلوب', error: true);
      return;
    }
    if (_cats.any((c) => c.id == id)) {
      showMsg(context, 'هذا المعرّف مستخدم', error: true);
      return;
    }
    setState(() => _cats.add(_Cat(id, name, 'label', true)));
  }

  Future<void> _save() async {
    if (_cats.any((c) => c.name.text.trim().isEmpty)) {
      showMsg(context, 'لكل قسم اسم مطلوب', error: true);
      return;
    }
    for (var i = 0; i < _slides.length; i++) {
      if (_slides[i].image.text.trim().isEmpty) {
        showMsg(context, 'الإعلان ${i + 1}: ارفع صورة', error: true);
        return;
      }
      if (_slides[i].linkType != 'none' && _slides[i].link.text.trim().isEmpty) {
        showMsg(context, 'الإعلان ${i + 1}: حدد وجهة الضغط', error: true);
        return;
      }
    }
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put('/api/admin/content', {
        'categories': [
          for (var i = 0; i < _cats.length; i++)
            {
              'id': _cats[i].id,
              'name': _cats[i].name.text.trim(),
              'icon': _cats[i].icon,
              'iconUrl': _cats[i].iconUrl,
              'active': _cats[i].active,
              'order': i + 1,
            },
        ],
        'categoryIconShape': _shape,
        'bannerIntervalSec': _interval.round(),
        'banners': [for (final sl in _slides) sl.toJson()],
        'homeBanner': {
          'active': _bannerOn,
          'badge': badgeCtrl.text.trim(),
          'title': bannerTitleCtrl.text.trim(),
          'imageUrl': bannerImgCtrl.text.trim(),
        },
        'loginBackgroundUrl': loginBgCtrl.text.trim(),
        'supportPhone': phoneCtrl.text.trim(),
        'supportWhatsapp': waCtrl.text.trim(),
        'termsUrl': termsCtrl.text.trim(),
      }),
      success: 'تم حفظ المحتوى',
    );
    if (mounted) setState(() => _saving = false);
    if (ok) widget.onSaved();
  }

  Widget _slideCard(int i) {
    final sl = _slides[i];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text('إعلان ${i + 1}', style: const TextStyle(fontWeight: FontWeight.w800)),
                const Spacer(),
                Switch(value: sl.active, onChanged: (v) => setState(() => sl.active = v)),
                IconButton(
                  onPressed: i == 0 ? null : () => setState(() => _slides.insert(i - 1, _slides.removeAt(i))),
                  icon: const Icon(Icons.keyboard_arrow_up_rounded),
                ),
                IconButton(
                  onPressed: i == _slides.length - 1 ? null : () => setState(() => _slides.insert(i + 1, _slides.removeAt(i))),
                  icon: const Icon(Icons.keyboard_arrow_down_rounded),
                ),
                IconButton(
                  onPressed: () => setState(() => _slides.removeAt(i).dispose()),
                  icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger),
                ),
              ],
            ),
            _ImageField(
              session: widget.session,
              controller: sl.image,
              label: 'صورة الإعلان (عرضية)',
              onChanged: () => setState(() {}),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: TextField(controller: sl.badge, decoration: const InputDecoration(labelText: 'شارة', isDense: true))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: sl.button, decoration: const InputDecoration(labelText: 'نص الزر', isDense: true))),
              ],
            ),
            const SizedBox(height: 8),
            TextField(controller: sl.title, decoration: const InputDecoration(labelText: 'العنوان', isDense: true)),
            const SizedBox(height: 8),
            TextField(controller: sl.subtitle, decoration: const InputDecoration(labelText: 'وصف قصير', isDense: true)),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: sl.linkType,
              decoration: const InputDecoration(labelText: 'عند الضغط', isDense: true),
              items: const [
                DropdownMenuItem(value: 'none', child: Text('لا شيء')),
                DropdownMenuItem(value: 'url', child: Text('فتح رابط موقع')),
                DropdownMenuItem(value: 'listing', child: Text('فتح إعلان (منتج)')),
                DropdownMenuItem(value: 'category', child: Text('فتح قسم')),
              ],
              onChanged: (v) => setState(() {
                sl.linkType = v ?? 'none';
                sl.link.clear();
              }),
            ),
            if (sl.linkType == 'url' || sl.linkType == 'listing') ...[
              const SizedBox(height: 8),
              TextField(
                controller: sl.link,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: sl.linkType == 'url' ? 'رابط الموقع (https://...)' : 'رقم الإعلان (من صفحة الإعلانات)',
                ),
              ),
            ],
            if (sl.linkType == 'category') ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _cats.any((c) => c.id == sl.link.text) ? sl.link.text : null,
                decoration: const InputDecoration(labelText: 'القسم', isDense: true),
                items: [for (final c in _cats) DropdownMenuItem(value: c.id, child: Text(c.name.text))],
                onChanged: (v) => setState(() => sl.link.text = v ?? ''),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionHeader(
          'أقسام الإعلانات',
          trailing: TextButton.icon(
            onPressed: _addCategory,
            icon: const Icon(Icons.add_rounded),
            label: const Text('قسم'),
          ),
        ),
        for (var i = 0; i < _cats.length; i++)
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  PopupMenuButton<String>(
                    tooltip: 'الأيقونة أو الصورة',
                    icon: _cats[i].iconUrl.startsWith('https://')
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(_shape == 'circle' ? 20 : _shape == 'square' ? 3 : 8),
                            child: Image.network(_cats[i].iconUrl, width: 30, height: 30, fit: BoxFit.cover,
                                errorBuilder: (context, error, stack) => const Icon(Icons.broken_image_outlined)),
                          )
                        : Icon(_icons[_cats[i].icon], color: AdminColors.primary),
                    onSelected: (v) async {
                      if (v == '#upload') {
                        final url = await pickAndUploadAdminImage(context, widget.session, square: true);
                        if (url != null && url.isNotEmpty && mounted) setState(() => _cats[i].iconUrl = url);
                      } else if (v == '#remove') {
                        setState(() => _cats[i].iconUrl = '');
                      } else {
                        setState(() {
                          _cats[i].icon = v;
                          _cats[i].iconUrl = '';
                        });
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                          value: '#upload',
                          child: Row(children: [Icon(Icons.upload_rounded), SizedBox(width: 8), Text('رفع صورة للقسم')])),
                      if (_cats[i].iconUrl.isNotEmpty)
                        const PopupMenuItem(
                            value: '#remove',
                            child: Row(children: [Icon(Icons.hide_image_outlined), SizedBox(width: 8), Text('إزالة الصورة')])),
                      const PopupMenuDivider(),
                      for (final e in _icons.entries)
                        PopupMenuItem(value: e.key, child: Row(children: [Icon(e.value), const SizedBox(width: 8), Text(e.key)])),
                    ],
                  ),
                  Expanded(
                    child: TextField(
                      controller: _cats[i].name,
                      decoration: InputDecoration(labelText: _cats[i].id, isDense: true),
                    ),
                  ),
                  Switch(
                    value: _cats[i].active,
                    onChanged: (v) => setState(() => _cats[i].active = v),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: i == 0 ? null : () => setState(() => _cats.insert(i - 1, _cats.removeAt(i))),
                        child: const Icon(Icons.keyboard_arrow_up_rounded),
                      ),
                      InkWell(
                        onTap: i == _cats.length - 1
                            ? null
                            : () => setState(() => _cats.insert(i + 1, _cats.removeAt(i))),
                        child: const Icon(Icons.keyboard_arrow_down_rounded),
                      ),
                    ],
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    onPressed: () async {
                      if (await confirm(context, 'حذف القسم', 'حذف قسم «${_cats[i].name.text}»؟',
                          ok: 'حذف', danger: true)) {
                        setState(() => _cats.removeAt(i).name.dispose());
                      }
                    },
                    icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        const Text('شكل أيقونات الأقسام', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'circle', label: Text('دائري'), icon: Icon(Icons.circle_outlined)),
            ButtonSegment(value: 'rounded', label: Text('مستدير'), icon: Icon(Icons.rounded_corner_rounded)),
            ButtonSegment(value: 'square', label: Text('مربع'), icon: Icon(Icons.crop_square_rounded)),
          ],
          selected: {_shape},
          onSelectionChanged: (v) => setState(() => _shape = v.first),
        ),
        SectionHeader(
          'الإعلانات المتحركة في الرئيسية',
          trailing: _slides.length < 15
              ? TextButton.icon(
                  onPressed: () => setState(() => _slides.add(_Slide(const {}))),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('إعلان'),
                )
              : null,
        ),
        const Text('تتقلب تلقائياً بحركة فاخرة، والضغط عليها يفتح الرابط أو الإعلان أو القسم المحدد. عند وجودها تحل محل البنر الثابت.',
            style: TextStyle(color: AdminColors.muted, fontSize: 12)),
        if (_slides.length > 1) ...[
          const SizedBox(height: 6),
          Text('مدة كل إعلان: ${_interval.round()} ثوانٍ'),
          Slider(value: _interval, min: 2, max: 30, divisions: 28, onChanged: (v) => setState(() => _interval = v)),
        ],
        for (var i = 0; i < _slides.length; i++) _slideCard(i),
        const SectionHeader('بنر الصفحة الرئيسية'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('إظهار البنر'),
          value: _bannerOn,
          onChanged: (v) => setState(() => _bannerOn = v),
        ),
        TextField(controller: badgeCtrl, decoration: const InputDecoration(labelText: 'الشارة (مثل: عروض اليوم)')),
        const SizedBox(height: 10),
        TextField(controller: bannerTitleCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'العنوان')),
        const SizedBox(height: 10),
        _ImageField(
          session: widget.session,
          controller: bannerImgCtrl,
          label: 'صورة البنر (اختياري)',
          onChanged: () => setState(() {}),
        ),
        const SectionHeader('صفحة الدخول'),
        _ImageField(
          session: widget.session,
          controller: loginBgCtrl,
          label: 'صورة خلفية صفحة الدخول (اختياري)',
          onChanged: () => setState(() {}),
        ),
        const SectionHeader('الدعم والشروط'),
        TextField(
          controller: phoneCtrl,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'رقم الدعم'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: waCtrl,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'واتساب الدعم'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: termsCtrl,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'رابط الشروط والأحكام (https)'),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.save_rounded),
          label: Text(_saving ? 'جاري الحفظ...' : 'حفظ المحتوى'),
        ),
      ],
    );
  }
}


// ─────────────────────── رسائل التحقق SMS (textbee) ───────────────────────

class _SmsIntegrationCard extends StatefulWidget {
  final AdminSession session;
  const _SmsIntegrationCard({required this.session});

  @override
  State<_SmsIntegrationCard> createState() => _SmsIntegrationCardState();
}

class _SmsIntegrationCardState extends State<_SmsIntegrationCard> {
  final keyCtrl = TextEditingController();
  final deviceCtrl = TextEditingController();
  Map<String, dynamic> _info = const {};
  bool _loading = true;
  bool _saving = false;
  bool _hide = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    keyCtrl.dispose();
    deviceCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await widget.session.guard(() => widget.session.api.get('/api/admin/integrations'));
      if (!mounted) return;
      setState(() {
        _info = asMap(asMap(d['integrations'])['textbee']);
        if (deviceCtrl.text.isEmpty) deviceCtrl.text = _info['deviceId']?.toString() ?? '';
      });
    } catch (_) {
      // تظهر البطاقة فارغة إن تعذر التحميل.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    final key = keyCtrl.text.trim();
    final device = deviceCtrl.text.trim();
    if (key.isEmpty && _info['configured'] != true) {
      showMsg(context, 'الصق مفتاح API من لوحة textbee', error: true);
      return;
    }
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put('/api/admin/integrations', {
        if (key.isNotEmpty) 'textbeeApiKey': key,
        'textbeeDeviceId': device,
      }),
      success: 'تم حفظ إعدادات الرسائل — رموز التحقق تُرسل الآن من جوالك',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      keyCtrl.clear();
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final configured = _info['configured'] == true;
    final fromEnv = _info['source'] == 'env';
    final owner = widget.session.profile?.isOwner ?? false;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.sms_rounded, color: AdminColors.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('رسائل التحقق SMS (textbee)',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                ),
                if (_loading)
                  const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                else
                  Pill(configured ? 'مفعّل ${_info['keyHint'] ?? ''}' : 'غير مفعّل',
                      color: configured ? AdminColors.primary : AdminColors.danger),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'رموز تسجيل الدخول تُرسل من جوال أندرويد عليه تطبيق textbee. '
              'المفتاح من textbee.dev/dashboard ← API Keys، ورقم الجهاز من التطبيق.',
              style: TextStyle(color: AdminColors.muted, fontSize: 12.5),
            ),
            if (fromEnv)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('المفتاح الحالي مضبوط من إعدادات Render وله الأولوية.',
                    style: TextStyle(color: AdminColors.gold, fontSize: 12)),
              ),
            if (owner) ...[
              const SizedBox(height: 12),
              TextField(
                controller: keyCtrl,
                obscureText: _hide,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: configured ? 'مفتاح API جديد (اتركه فارغاً لعدم التغيير)' : 'مفتاح API',
                  suffixIcon: IconButton(
                    icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _hide = !_hide),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: deviceCtrl,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'رقم الجهاز Device ID'),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save_rounded),
                label: Text(_saving ? 'جاري الحفظ...' : 'حفظ إعدادات الرسائل'),
              ),
            ] else
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('تعديل المفاتيح للمالك فقط.', style: TextStyle(color: AdminColors.muted)),
              ),
          ],
        ),
      ),
    );
  }
}


/// يختار صورة من الجوال ويرفعها للسيرفر ويعيد رابطها الداخلي (صورة فعلية محفوظة).
Future<String?> pickAndUploadAdminImage(BuildContext context, AdminSession session, {bool square = false}) async {
  try {
    final f = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: square ? 512 : 1600,
      maxHeight: square ? 512 : 1600,
      imageQuality: 88,
    );
    if (f == null) return null;
    final bytes = await f.readAsBytes();
    final type = bytes.length > 3 && bytes[0] == 0x89
        ? 'image/png'
        : bytes.length > 11 && bytes[8] == 0x57
            ? 'image/webp'
            : 'image/jpeg';
    final data = await session.guard(() => session.api.postBytes('/api/admin/uploads', bytes, type));
    return data['url']?.toString();
  } catch (e) {
    if (context.mounted) showMsg(context, adminError(e), error: true);
    return null;
  }
}

/// حقل صورة: رفع من الجوال فقط (بدون روابط)، مع معاينة.
class _ImageField extends StatefulWidget {
  final AdminSession session;
  final TextEditingController controller;
  final String label;
  final bool square;
  final VoidCallback onChanged;
  const _ImageField({
    required this.session,
    required this.controller,
    required this.label,
    required this.onChanged,
    this.square = false,
  });

  @override
  State<_ImageField> createState() => _ImageFieldState();
}

class _ImageFieldState extends State<_ImageField> {
  bool _uploading = false;

  Future<void> _upload() async {
    setState(() => _uploading = true);
    final url = await pickAndUploadAdminImage(context, widget.session, square: widget.square);
    if (mounted) setState(() => _uploading = false);
    if (url == null || url.isEmpty) return;
    widget.controller.text = url;
    widget.onChanged();
    if (mounted) showMsg(context, 'تم رفع الصورة. لا تنسَ الحفظ لتطبيقها.');
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.controller.text.trim();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            Container(
              width: widget.square ? 64 : 96,
              height: 64,
              decoration: BoxDecoration(
                color: AdminColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AdminColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: url.startsWith('https://')
                  ? Image.network(url,
                      fit: widget.square ? BoxFit.contain : BoxFit.cover,
                      errorBuilder: (context, error, stack) => const Icon(Icons.broken_image_outlined))
                  : const Icon(Icons.add_photo_alternate_outlined, color: AdminColors.muted),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: _uploading ? null : _upload,
                        icon: _uploading
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.upload_rounded),
                        label: Text(_uploading ? 'جاري الرفع...' : url.isEmpty ? 'رفع صورة' : 'تغيير'),
                      ),
                      if (url.isNotEmpty)
                        TextButton(
                          onPressed: () {
                            widget.controller.clear();
                            widget.onChanged();
                          },
                          child: const Text('إزالة', style: TextStyle(color: AdminColors.danger)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────── التصميم والأبعاد ───────────────────────────

/// أبعاد كل عناصر التصميم في تطبيق المستخدمين: الشريط السفلي، البروفايل، مربعات الخيارات،
/// الأقسام والإعلانات. تُطبّق فوراً عند فتح التطبيق بدون إعادة برمجة.
class DesignPage extends StatelessWidget {
  final AdminSession session;
  const DesignPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/overview'),
      builder: (context, d, reload) => _DesignForm(session: session, initial: asMap(d['appearance']), onSaved: reload),
    );
  }
}

class _Dim {
  final String key;
  final String label;
  final double min;
  final double max;
  final double def;
  final bool percent;
  const _Dim(this.key, this.label, this.min, this.max, this.def, {this.percent = false});
}

class _DesignForm extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> initial;
  final VoidCallback onSaved;
  const _DesignForm({required this.session, required this.initial, required this.onSaved});

  @override
  State<_DesignForm> createState() => _DesignFormState();
}

class _DesignFormState extends State<_DesignForm> {
  static const _groups = <String, List<_Dim>>{
    'الشريط السفلي': [
      _Dim('navBarHeight', 'ارتفاع الشريط', 50, 84, 60),
      _Dim('navIconSize', 'حجم الأيقونات', 16, 32, 22),
      _Dim('addButtonSize', 'حجم دائرة الإضافة', 44, 80, 62),
    ],
    'الملف الشخصي': [
      _Dim('profileCoverHeight', 'ارتفاع صورة الغلاف', 140, 340, 240),
      _Dim('profileAvatarRadius', 'حجم الصورة الشخصية', 34, 72, 52),
      _Dim('profileStatsScale', 'حجم مستطيل المتابعين', 0.75, 1.3, 0.9, percent: true),
      _Dim('profileTileAspect', 'شكل مربعات الخيارات (العرض ÷ الارتفاع)', 1.0, 2.4, 1.6),
      _Dim('profileTileColumns', 'عدد مربعات الخيارات في الصف', 2, 4, 3),
    ],
    'الرئيسية': [
      _Dim('categoryIconSize', 'حجم أيقونات الأقسام', 56, 110, 74),
      _Dim('bannerHeight', 'ارتفاع الإعلانات المتحركة', 120, 280, 180),
    ],
    'شاشة الدخول': [
      _Dim('loginFieldFontSize', 'حجم خط الكتابة في الحقول', 12, 22, 15.5),
      _Dim('loginLabelFontSize', 'حجم عناوين الحقول', 11, 18, 13.5),
      _Dim('loginFieldHeight', 'ارتفاع الحقول (الحشو)', 6, 20, 12),
      _Dim('loginFieldRadius', 'استدارة الحقول', 4, 28, 14),
      _Dim('loginButtonHeight', 'ارتفاع الأزرار', 38, 64, 46),
      _Dim('loginCardOpacity', 'شفافية البطاقة', 0.05, 0.7, 0.2, percent: true),
      _Dim('loginTabsWidth', 'عرض تبويبات الدخول', 220, 420, 300),
    ],
    'عام': [
      _Dim('buttonRadius', 'استدارة الأزرار', 0, 32, 14),
      _Dim('cardRadius', 'استدارة البطاقات', 0, 36, 18),
      _Dim('fontScale', 'حجم الخط', 0.85, 1.3, 1, percent: true),
    ],
  };
  static const _tiles = {
    'listings': 'إعلاناتي',
    'cosmetics': 'متجر الزينة',
    'coins': 'متجر العملات',
    'purchases': 'طلبات الشراء',
    'shipping': 'طلبات الشحن',
  };

  late final Map<String, double> _v = {
    for (final g in _groups.values)
      for (final d in g) d.key: ((widget.initial[d.key] as num?) ?? d.def).toDouble().clamp(d.min, d.max),
  };
  late bool _colorful = widget.initial['navColorful'] != false;
  late String _tileStyle = widget.initial['profileTileStyle']?.toString() == 'photo' ? 'photo' : 'color';
  late final Map<String, TextEditingController> _tileCtrls = {
    for (final k in _tiles.keys)
      k: TextEditingController(text: asMap(widget.initial['profileTileImages'])[k]?.toString() ?? ''),
  };
  static const _loginColors = {
    'loginFieldTextColor': 'لون الكتابة في الحقول',
    'loginLabelColor': 'لون عناوين الحقول',
    'loginButtonColor': 'لون الأزرار',
    'loginCardBorderColor': 'لون إطار البطاقة',
  };
  static const _swatches = [
    '', '#0F172A', '#111827', '#065F46', '#0F766E', '#1E3A8A', '#2563EB', '#6D28D9',
    '#BE123C', '#B45309', '#F5B942', '#FFFFFF',
  ];
  late final Map<String, String> _colors = {
    for (final k in _loginColors.keys) k: widget.initial[k]?.toString() ?? '',
  };
  late String _weight = const ['normal', 'bold', 'black'].contains(widget.initial['loginFontWeight'])
      ? widget.initial['loginFontWeight'].toString()
      : 'bold';
  bool _saving = false;

  Color? _hex(String v) =>
      RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(v) ? Color(int.parse('FF${v.substring(1)}', radix: 16)) : null;

  Widget _loginStyleCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('سماكة الخط', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'normal', label: Text('عادي')),
                ButtonSegment(value: 'bold', label: Text('عريض')),
                ButtonSegment(value: 'black', label: Text('عريض جداً')),
              ],
              selected: {_weight},
              onSelectionChanged: (v) => setState(() => _weight = v.first),
            ),
            for (final e in _loginColors.entries) ...[
              const SizedBox(height: 12),
              Text(e.value, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final c in _swatches)
                    InkWell(
                      onTap: () => setState(() => _colors[e.key] = c),
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _hex(c) ?? AdminColors.surface,
                          border: Border.all(
                            color: _colors[e.key] == c ? AdminColors.gold : AdminColors.border,
                            width: _colors[e.key] == c ? 3 : 1,
                          ),
                        ),
                        child: c.isEmpty ? const Icon(Icons.auto_awesome_rounded, size: 14, color: AdminColors.muted) : null,
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            // معاينة حقل الدخول.
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF065F46),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _hex(_colors['loginCardBorderColor']!) ?? AdminColors.gold, width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: _v['loginFieldHeight']!),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(_v['loginFieldRadius']!),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('رقم الجوال',
                            style: TextStyle(
                                fontSize: _v['loginLabelFontSize']! - 2,
                                fontWeight: FontWeight.w800,
                                color: _hex(_colors['loginLabelColor']!) ?? const Color(0xFF065F46))),
                        Text('0551234567',
                            style: TextStyle(
                              fontSize: _v['loginFieldFontSize'],
                              fontWeight: switch (_weight) {
                                'normal' => FontWeight.w500,
                                'black' => FontWeight.w900,
                                _ => FontWeight.w700,
                              },
                              color: _hex(_colors['loginFieldTextColor']!) ?? const Color(0xFF0F172A),
                            )),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    height: _v['loginButtonHeight'],
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _hex(_colors['loginButtonColor']!) ?? const Color(0xFF10B981),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AdminColors.gold),
                    ),
                    child: const Text('تسجيل الدخول',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    for (final c in _tileCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put('/api/admin/appearance', {
        for (final e in _v.entries) e.key: double.parse(e.value.toStringAsFixed(2)),
        'navColorful': _colorful,
        'profileTileStyle': _tileStyle,
        ..._colors,
        'loginFontWeight': _weight,
        'profileTileImages': {
          for (final e in _tileCtrls.entries)
            if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
        },
      }),
      success: 'تم حفظ التصميم، ويُطبّق في تطبيق المستخدمين عند فتحه',
    );
    if (mounted) setState(() => _saving = false);
    if (ok) widget.onSaved();
  }

  void _reset() => setState(() {
        for (final g in _groups.values) {
          for (final d in g) {
            _v[d.key] = d.def;
          }
        }
        _colorful = true;
        _tileStyle = 'color';
        _weight = 'bold';
        for (final k in _colors.keys) {
          _colors[k] = k == 'loginFieldTextColor' ? '#0F172A' : '';
        }
      });

  Widget _preview() {
    final h = _v['navBarHeight']!;
    final icon = _v['navIconSize']!;
    final add = _v['addButtonSize']!;
    const colors = [Color(0xFF10B981), Color(0xFFF59E0B), Color(0xFF3B82F6), Color(0xFF8B5CF6)];
    const icons = [Icons.home_rounded, Icons.gavel_rounded, Icons.chat_bubble_rounded, Icons.person_rounded];
    return SizedBox(
      height: h + add * 0.4 + 8,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: h,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(h * 0.4),
                border: Border.all(color: AdminColors.gold.withValues(alpha: 0.5)),
              ),
              child: Row(
                children: [
                  for (var i = 0; i < 5; i++)
                    Expanded(
                      child: i == 2
                          ? const SizedBox()
                          : Icon(icons[i > 2 ? i - 1 : i],
                              size: icon, color: _colorful ? colors[i > 2 ? i - 1 : i] : const Color(0xFF64748B)),
                    ),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: h - add * 0.62,
            child: Container(
              width: add,
              height: add,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(colors: [Color(0xFF7DB8FF), Color(0xFF2563EB)]),
                border: Border.all(color: AdminColors.gold, width: 3),
              ),
              child: Icon(Icons.add_rounded, color: Colors.white, size: add * 0.52),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SectionHeader('معاينة الشريط السفلي'),
        _preview(),
        for (final g in _groups.entries) ...[
          SectionHeader(g.key),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Column(
                children: [
                  for (final d in g.value) ...[
                    Row(
                      children: [
                        Expanded(child: Text(d.label, style: const TextStyle(fontSize: 13))),
                        Text(
                          d.percent ? '${(_v[d.key]! * 100).round()}%' : _v[d.key]!.toStringAsFixed(d.max <= 3 ? 1 : 0),
                          style: const TextStyle(fontWeight: FontWeight.w800, color: AdminColors.gold),
                        ),
                      ],
                    ),
                    Slider(
                      value: _v[d.key]!,
                      min: d.min,
                      max: d.max,
                      onChanged: (x) => setState(() => _v[d.key] = x),
                    ),
                  ],
                  if (g.key == 'شاشة الدخول') _loginStyleCard(),
                  if (g.key == 'الشريط السفلي')
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('أيقونات ملونة (لون لكل زر)'),
                      value: _colorful,
                      onChanged: (x) => setState(() => _colorful = x),
                    ),
                ],
              ),
            ),
          ),
        ],
        const SectionHeader('مربعات الخيارات في «حسابي»'),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'color', label: Text('ملونة بأيقونات'), icon: Icon(Icons.palette_rounded)),
            ButtonSegment(value: 'photo', label: Text('صور حقيقية'), icon: Icon(Icons.photo_rounded)),
          ],
          selected: {_tileStyle},
          onSelectionChanged: (x) => setState(() => _tileStyle = x.first),
        ),
        const SizedBox(height: 8),
        const Text('صورة خاصة لأي مربع (اختياري، تتكيف تلقائياً مع حجم المربع):',
            style: TextStyle(color: AdminColors.muted, fontSize: 12.5)),
        for (final e in _tiles.entries)
          _ImageField(
            session: widget.session,
            controller: _tileCtrls[e.key]!,
            label: e.value,
            onChanged: () => setState(() {}),
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save_rounded),
                label: const Text('حفظ التصميم'),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(onPressed: _reset, icon: const Icon(Icons.restart_alt_rounded), label: const Text('الافتراضي')),
          ],
        ),
      ],
    );
  }
}

// ─────────────────────────── المناطق والمدن والأحياء ───────────────────────────

/// تعديل مناطق ومدن وأحياء كل دولة: تظهر في تطبيق المستخدمين حسب مفتاح رقم الجوال.
class GeoPage extends StatefulWidget {
  final AdminSession session;
  const GeoPage({super.key, required this.session});

  @override
  State<GeoPage> createState() => _GeoPageState();
}

class _GeoPageState extends State<GeoPage> {
  static const _names = {
    'SA': '🇸🇦 السعودية', 'SD': '🇸🇩 السودان', 'EG': '🇪🇬 مصر', 'AE': '🇦🇪 الإمارات', 'KW': '🇰🇼 الكويت',
    'QA': '🇶🇦 قطر', 'BH': '🇧🇭 البحرين', 'OM': '🇴🇲 عُمان', 'JO': '🇯🇴 الأردن', 'YE': '🇾🇪 اليمن',
  };
  String _cc = 'SA';
  Map<String, Map<String, List<String>>>? _regions;
  bool _custom = false;
  bool _saving = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _regions = null);
    try {
      final d = await widget.session.guard(() => widget.session.api.get('/api/admin/geo/$_cc'));
      final raw = asMap(d['regions']);
      if (!mounted) return;
      setState(() {
        _custom = d['custom'] == true;
        _dirty = false;
        _regions = {
          for (final r in raw.entries)
            r.key: {
              for (final c in asMap(r.value).entries)
                c.key: (c.value is List ? (c.value as List).map((e) => e.toString()).toList() : <String>[]),
            },
        };
      });
    } catch (e) {
      if (mounted) showMsg(context, adminError(e), error: true);
    }
  }

  Future<String?> _ask(String title, {String initial = '', String hint = ''}) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true, maxLines: hint.isEmpty ? 1 : 4, decoration: InputDecoration(hintText: hint)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('حفظ')),
        ],
      ),
    );
  }

  Future<void> _save({bool reset = false}) async {
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put('/api/admin/geo/$_cc', reset ? {'reset': true} : {'regions': _regions}),
      success: reset ? 'أُعيدت القائمة الافتراضية' : 'تم حفظ المناطق، وتظهر للمستخدمين فوراً',
    );
    if (mounted) setState(() => _saving = false);
    if (ok) _load();
  }

  @override
  Widget build(BuildContext context) {
    final regions = _regions;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _cc,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'الدولة', isDense: true),
                  items: [for (final e in _names.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => _cc = v);
                    _load();
                  },
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'إضافة منطقة',
                onPressed: regions == null
                    ? null
                    : () async {
                        final n = await _ask('اسم المنطقة الجديدة');
                        if (n == null || n.isEmpty) return;
                        setState(() {
                          regions.putIfAbsent(n, () => {});
                          _dirty = true;
                        });
                      },
                icon: const Icon(Icons.add_location_alt_rounded),
              ),
            ],
          ),
        ),
        if (_custom)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Text('هذه القائمة معدّلة من الإدارة.', style: TextStyle(color: AdminColors.gold, fontSize: 12)),
          ),
        Expanded(
          child: regions == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 90),
                  children: [
                    for (final r in regions.entries)
                      Card(
                        child: ExpansionTile(
                          title: Text(r.key, style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text('${r.value.length} مدينة', style: const TextStyle(fontSize: 12, color: AdminColors.muted)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'إضافة مدينة',
                                icon: const Icon(Icons.add_rounded),
                                onPressed: () async {
                                  final n = await _ask('مدينة جديدة في ${r.key}');
                                  if (n == null || n.isEmpty) return;
                                  setState(() {
                                    r.value.putIfAbsent(n, () => []);
                                    _dirty = true;
                                  });
                                },
                              ),
                              IconButton(
                                tooltip: 'حذف المنطقة',
                                icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger),
                                onPressed: () async {
                                  if (!await confirm(context, 'حذف ${r.key}؟', 'تُحذف المنطقة ومدنها وأحياؤها.')) return;
                                  setState(() {
                                    regions.remove(r.key);
                                    _dirty = true;
                                  });
                                },
                              ),
                            ],
                          ),
                          children: [
                            for (final c in r.value.entries)
                              ListTile(
                                dense: true,
                                title: Text(c.key, style: const TextStyle(fontWeight: FontWeight.w700)),
                                subtitle: Text(
                                  c.value.isEmpty ? 'بدون أحياء (يكتبها المستخدم)' : c.value.join('، '),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, color: AdminColors.muted),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'تعديل الأحياء',
                                      icon: const Icon(Icons.edit_note_rounded),
                                      onPressed: () async {
                                        final t = await _ask('أحياء ${c.key}',
                                            initial: c.value.join('، '), hint: 'افصل بين الأحياء بفاصلة');
                                        if (t == null) return;
                                        setState(() {
                                          r.value[c.key] = t
                                              .split(RegExp(r'[،,\n]'))
                                              .map((e) => e.trim())
                                              .where((e) => e.isNotEmpty)
                                              .map((e) => e.startsWith('حي ') ? e : 'حي $e')
                                              .toSet()
                                              .toList();
                                          _dirty = true;
                                        });
                                      },
                                    ),
                                    IconButton(
                                      tooltip: 'حذف المدينة',
                                      icon: const Icon(Icons.close_rounded, color: AdminColors.danger, size: 18),
                                      onPressed: () => setState(() {
                                        r.value.remove(c.key);
                                        _dirty = true;
                                      }),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _saving || !_dirty ? null : () => _save(),
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('حفظ التعديلات'),
                  ),
                ),
                if (_custom) ...[
                  const SizedBox(width: 8),
                  OutlinedButton(onPressed: _saving ? null : () => _save(reset: true), child: const Text('الافتراضي')),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
