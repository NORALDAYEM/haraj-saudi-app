import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../control_kit.dart' show toLatinDigits;
import '../session.dart';
import '../plate_view.dart';
import 'country_rules.dart' show pickCountry;
import 'requests.dart' show vehicleNames;
import 'users.dart' show flagOf;
import '../ui.dart';

/// نوع الحساب كما يحسبه السيرفر: عميل، سائق، أو حساب أعمال.
class AccountPill extends StatelessWidget {
  final Map<String, dynamic> account;
  const AccountPill(this.account, {super.key});

  static IconData icon(Object? kind) => switch (kind) {
        'driver' => Icons.local_shipping_rounded,
        'business' => Icons.storefront_rounded,
        _ => Icons.person_rounded,
      };
  static Color color(Object? kind) => switch (kind) {
        'driver' => AdminColors.info,
        'business' => AdminColors.gold,
        _ => AdminColors.primary,
      };

  @override
  Widget build(BuildContext context) => Pill('${account['label'] ?? 'عميل'}', color: color(account['kind']));
}

/// تعرض كلمة المرور الجديدة مرة واحدة مع زر نسخ. لا تُحفظ في أي مكان.
Future<void> showNewPassword(BuildContext context, {required String title, required String phone, required String password, bool passwordLogin = true, String note = ''}) => showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (phone.isNotEmpty) ...[const Text('الجوال'), PhoneText(phone, selectable: true), const SizedBox(height: 10)],
          const Text('كلمة المرور'),
          SelectableText(password, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          const Text('انسخها الآن وسلّمها لصاحب الحساب، فلن تظهر مرة أخرى.', style: TextStyle(color: AdminColors.gold)),
          if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(note)),
          if (!passwordLogin) const Text('الدخول بكلمة المرور متوقف حالياً من الإعدادات. فعّله حتى تعمل.', style: TextStyle(color: AdminColors.danger)),
        ]),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: password));
              if (ctx.mounted) showMsg(ctx, 'نُسخت كلمة المرور');
            },
            icon: const Icon(Icons.copy_rounded),
            label: const Text('نسخ'),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('تم')),
        ],
      ),
    );

/// نافذة كلمة مرور جديدة: مولّدة أو مكتوبة.
Future<void> resetUserPassword(BuildContext context, AdminSession session, Map<String, dynamic> user, String name) async {
  final typed = await showDialog<String>(context: context, builder: (_) => _PasswordDialog(name: name));
  if (typed == null || !context.mounted) return;
  Map<String, dynamic> r = const {};
  final ok = await runAction(context, session, () async {
    r = await session.api.post('/api/admin/users/${Uri.encodeComponent('${user['userId']}')}/password', {if (typed.isNotEmpty) 'password': typed});
  });
  if (!ok || !context.mounted) return;
  await showNewPassword(context, title: 'كلمة مرور «$name»', phone: '${user['phone'] ?? ''}', password: '${r['password']}', passwordLogin: r['passwordLogin'] != false);
}

class _PasswordDialog extends StatefulWidget {
  final String name;
  const _PasswordDialog({required this.name});

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('كلمة مرور جديدة'),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('ستتوقف كلمة مرور «${widget.name}» الحالية، ويخرج من كل أجهزته، ويصله إشعار بالتغيير.'),
          const SizedBox(height: 8),
          const Text('كلمة المرور القديمة محفوظة مشفّرة ولا يمكن لأحد قراءتها.', style: TextStyle(color: AdminColors.muted, fontSize: 12.5)),
          const SizedBox(height: 12),
          TextField(
            controller: _c,
            textDirection: TextDirection.ltr,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(labelText: 'كلمة المرور (اختياري)', helperText: 'اتركها فارغة لتوليد كلمة قوية', helperMaxLines: 2),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final v = _c.text;
              if (v.isNotEmpty && v.length < 6) return showMsg(context, 'كلمة المرور من 6 أحرف على الأقل', error: true);
              Navigator.pop(context, v);
            },
            child: const Text('تغيير كلمة المرور'),
          ),
        ],
      );
}

/// إنشاء حساب جاهز للدخول: عميل، أو أي فئة من حسابات الأعمال معتمدة مباشرة.
class NewAccountPage extends StatelessWidget {
  final AdminSession session;

  /// يُفتح من صفحة حسابات الأعمال: «عميل» لا يُختار مبدئياً.
  final bool business;
  const NewAccountPage({super.key, required this.session, this.business = false});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('إضافة حساب')),
        body: Loader(
          session: session,
          load: () => session.api.get('/api/admin/accounts/options'),
          builder: (context, d, reload) => _AccountForm(session: session, options: d, business: business),
        ),
      );
}

class _AccountForm extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> options;
  final bool business;
  const _AccountForm({required this.session, required this.options, required this.business});

  @override
  State<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<_AccountForm> {
  final _c = {for (final k in const ['phone', 'businessName', 'name', 'city', 'description', 'password', 'plate', 'model', 'color']) k: TextEditingController()};
  late final List<Map<String, dynamic>> _types = asMapList(widget.options['types']);
  late final List<String> _kinds = [for (final v in widget.options['vehicles'] as List? ?? const []) '$v'];
  late String _type = '${(_types.where((t) => !widget.business || t['id'] != 'customer').firstOrNull ?? _types.firstOrNull)?['id'] ?? ''}';
  bool get _customer => _type == 'customer';
  late String _kind = _kinds.contains('pickup') ? 'pickup' : _kinds.firstOrNull ?? '';
  late final List<Map<String, dynamic>> _countries = asMapList(widget.options['countries']);
  late String _country = '${(_countries.where((c) => c['iso'] == 'SA').firstOrNull ?? _countries.firstOrNull)?['iso'] ?? 'SA'}';

  /// دولة اللوحة: من مفتاح الرقم إن كُتب، وإلا الدولة المختارة.
  String get _plateIso => RegExp(r'^\s*(\+|00)').hasMatch(toLatinDigits(_t('phone'))) ? plateCountryOfPhone(_t('phone')) : _country;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _t(String k) => _c[k]!.text.trim();

  Future<void> _save() async {
    if (_t('phone').isEmpty) return showMsg(context, 'اكتب رقم الجوال', error: true);
    if (_c['password']!.text.isNotEmpty && _c['password']!.text.length < 6) return showMsg(context, 'كلمة المرور من 6 أحرف على الأقل', error: true);
    setState(() => _busy = true);
    Map<String, dynamic> r = const {};
    final ok = await runAction(context, widget.session, () async {
      r = await widget.session.api.post(_customer ? '/api/admin/accounts/user' : '/api/admin/accounts/business', {
        'phone': toLatinDigits(_t('phone')),
        'country': _country,
        'name': _t('name'),
        if (!_customer) ...{
          'type': _type,
          for (final k in const ['businessName', 'city', 'description']) k: _t(k),
        },
        if (_c['password']!.text.isNotEmpty) 'password': _c['password']!.text,
        if (_type == 'driver') 'vehicle': {'kind': _kind, 'plate': plateText(_t('plate'), _plateIso), 'model': _t('model'), 'color': _t('color')},
      });
    }, success: _customer ? 'أُنشئ الحساب' : 'أُنشئ الحساب واعتُمد');
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    final password = '${r['password'] ?? ''}';
    if (password.isEmpty) {
      showMsg(context, 'الرقم مسجل من قبل، فبقيت كلمة مروره كما هي');
    } else {
      await showNewPassword(context, title: 'بيانات دخول الحساب', phone: '${r['phone'] ?? ''}', password: password, passwordLogin: r['passwordLogin'] != false, note: r['newUser'] == false ? '' : 'سيطلب منه التطبيق تغييرها عند أول دخول.');
    }
    if (mounted) Navigator.pop(context, true);
  }

  Widget _field(String key, String label, {String? helper, bool ltr = false, int lines = 1, TextInputType? keyboard, int? max}) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: TextField(
          controller: _c[key],
          maxLines: lines,
          maxLength: max,
          keyboardType: keyboard,
          textDirection: ltr ? TextDirection.ltr : null,
          decoration: InputDecoration(labelText: label, helperText: helper, helperMaxLines: 3),
        ),
      );

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        const Text('نوع الحساب', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in _types) ChoiceChip(label: Text('${t['label']}'), selected: _type == t['id'], onSelected: (_) => setState(() => _type = '${t['id']}')),
        ]),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: Text(flagOf(_country), style: const TextStyle(fontSize: 26)),
            title: const Text('دولة رقم الجوال'),
            subtitle: Text([for (final c in _countries) if (c['iso'] == _country) '${c['name']} ${ltr('+${c['dial']}')}'].firstOrNull ?? _country),
            trailing: const Icon(Icons.expand_more_rounded),
            onTap: _countries.isEmpty
                ? null
                : () async {
                    final iso = await pickCountry(context, _countries, _country);
                    if (iso != null && mounted) setState(() => _country = iso);
                  },
          ),
        ),
        _field('phone', 'رقم الجوال', ltr: true, keyboard: TextInputType.phone, helper: 'اكتبه كما يكتبه صاحبه، مثل 05xxxxxxxx، أو مع مفتاح الدولة'),
        if (!_customer) _field('businessName', 'اسم النشاط (اختياري)', max: 60, helper: 'إن تُرك فارغاً يُستخدم اسم صاحب الحساب أو نوعه'),
        _field('name', 'اسم صاحب الحساب (اختياري)', max: 40),
        if (!_customer) ...[
          _field('city', 'المدينة (اختياري)', max: 40),
          _field('description', 'وصف قصير (اختياري)', lines: 3, max: 400),
        ],
        if (_type == 'driver') ...[
          const SectionHeader('السيارة'),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _kind.isEmpty ? null : _kind,
            decoration: const InputDecoration(labelText: 'نوع السيارة'),
            items: [for (final k in _kinds) DropdownMenuItem(value: k, child: Text(vehicleNames[k] ?? k))],
            onChanged: (v) => setState(() => _kind = v ?? _kind),
          ),
          const SizedBox(height: 12),
          Center(
            child: ListenableBuilder(
              listenable: Listenable.merge([_c['plate'], _c['phone']]),
              builder: (_, __) => PlateView.known(plate: _t('plate'), iso: _plateIso, kind: _kind, sample: true),
            ),
          ),
          _field('plate', 'رقم اللوحة (اختياري)', max: 20),
          _field('model', 'الموديل (اختياري)'),
          _field('color', 'اللون (اختياري)'),
        ],
        const SectionHeader('الدخول'),
        _field('password', 'كلمة المرور المؤقتة (اختياري)', ltr: true, helper: 'اتركها فارغة لتوليد كلمة قوية تظهر لك مرة واحدة. يغيّرها صاحب الحساب عند أول دخول ولا يستخدم حسابه قبل ذلك.'),
        if (!_customer) const Padding(padding: EdgeInsets.only(top: 6), child: Text('إن كان الرقم مسجلاً يُرقّى حسابه وتبقى كلمة مروره كما هي.', style: TextStyle(color: AdminColors.muted))),
        const SizedBox(height: 18),
        ActionButton(label: _busy ? 'جاري الإنشاء...' : _customer ? 'إنشاء الحساب' : 'إنشاء الحساب واعتماده', icon: Icons.verified_rounded, onPressed: _busy ? null : _save),
      ]);
}

