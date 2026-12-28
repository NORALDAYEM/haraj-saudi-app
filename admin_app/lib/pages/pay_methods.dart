import 'package:flutter/material.dart';

import '../control_kit.dart' show toLatinDigits;
import '../plate_view.dart';
import '../session.dart';
import '../ui.dart';
import 'color_picker.dart';
import 'custom_content.dart' show ContentFormSheet;
import 'requests.dart' show vehicleNames;
import 'storage.dart';

/// طريقة دفع واحدة: نوعها وأين تُستخدم وشكلها، وحساب التحويل لشحن العملات.
class PayMethodForm extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic>? item;
  final Map<String, String> kinds, uses;
  const PayMethodForm({super.key, required this.session, required this.item, required this.kinds, required this.uses});

  @override
  State<PayMethodForm> createState() => _PayMethodFormState();
}

class _PayMethodFormState extends State<PayMethodForm> {
  late final _c = {
    for (final k in const ['label', 'note', 'account', 'holder', 'currency', 'rate']) k: TextEditingController(text: '${widget.item?[k] ?? (k == 'rate' ? 1 : '')}'),
  };
  late String _kind = '${widget.item?['kind'] ?? 'transfer'}';
  late final Set<String> _uses = {for (final u in widget.item?['uses'] as List? ?? const []) '$u'};
  late String _image = '${widget.item?['imageUrl'] ?? ''}', _color = '${widget.item?['color'] ?? ''}';

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _topup => _kind == 'transfer' && _uses.contains('coins');

  /// ما يصلح لكل نوع: PayPal يصل لحساب التطبيق، والنقد يُدفع لصاحب الخدمة.
  bool _fits(String use) => switch (_kind) { 'paypal' || 'support' => use == 'coins', 'cash' => use != 'coins', _ => true };

  void _done() {
    String t(String k) => _c[k]!.text.trim();
    if (t('label').length < 2) return showMsg(context, 'اكتب اسم طريقة الدفع', error: true);
    if (_uses.isEmpty) return showMsg(context, 'حدد أين تُستخدم طريقة الدفع', error: true);
    if (_topup && t('account').length < 4) return showMsg(context, 'اكتب رقم الحساب أو المحفظة', error: true);
    final rate = double.tryParse(toLatinDigits(t('rate')));
    if (_topup && (rate == null || rate <= 0)) return showMsg(context, 'سعر الصرف غير صحيح', error: true);
    Navigator.pop(context, {
      'label': t('label'),
      'kind': _kind,
      'uses': [for (final u in widget.uses.keys) if (_uses.contains(u)) u],
      'imageUrl': _image,
      'color': _color,
      'note': t('note'),
      'account': _topup ? t('account') : '',
      'holder': _topup ? t('holder') : '',
      'currency': _topup ? t('currency') : '',
      'rate': _topup ? rate : 1,
    });
  }

  @override
  Widget build(BuildContext context) => ContentFormSheet(title: widget.item == null ? 'طريقة دفع جديدة' : 'تعديل طريقة الدفع', onDone: _done, children: [
        TextField(controller: _c['label'], maxLength: 30, decoration: const InputDecoration(labelText: 'الاسم الظاهر للمستخدم', hintText: 'مثال: تحويل بنكي')),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _kind,
          decoration: const InputDecoration(labelText: 'النوع'),
          items: [for (final e in widget.kinds.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => setState(() {
            _kind = v ?? _kind;
            _uses.removeWhere((u) => !_fits(u));
          }),
        ),
        const Text('تُستخدم في', style: TextStyle(fontWeight: FontWeight.w700)),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in widget.uses.entries)
            if (_fits(e.key)) FilterChip(label: Text(e.value), selected: _uses.contains(e.key), onSelected: (v) => setState(() => v ? _uses.add(e.key) : _uses.remove(e.key))),
        ]),
        if (_topup) ...[
          TextField(controller: _c['account'], maxLength: 60, decoration: const InputDecoration(labelText: 'رقم الحساب أو المحفظة', helperText: 'يظهر للمستخدم المسجل عند الشحن فقط')),
          TextField(controller: _c['holder'], maxLength: 60, decoration: const InputDecoration(labelText: 'اسم صاحب الحساب (اختياري)')),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: TextField(controller: _c['currency'], maxLength: 12, decoration: const InputDecoration(labelText: 'العملة', hintText: 'ر.س'))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: _c['rate'], keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر الريال بهذه العملة'))),
          ]),
          const Text('يصلك طلب المستخدم مع صورة الإيصال في «طلبات الشحن بالتحويل»، ولا تُضاف العملات إلا بعد قبولك.', style: TextStyle(color: AdminColors.muted, fontSize: 12.5)),
        ],
        if (_kind == 'support') const Text('يختار المستخدم عدد العملات فتُفتح له محادثة دعم، ويضيفها المشرف منها بعد استلام المبلغ.', style: TextStyle(color: AdminColors.muted, fontSize: 12.5)),
        TextField(controller: _c['note'], maxLength: 200, maxLines: 2, decoration: const InputDecoration(labelText: 'توضيح للمستخدم (اختياري)')),
        Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (_image.isNotEmpty) ClipRRect(borderRadius: BorderRadius.circular(10), child: NetImage(_image, width: 48, height: 48)),
          OutlinedButton.icon(
            onPressed: () async {
              final url = await pickMedia(context, widget.session, square: true, title: 'شعار طريقة الدفع');
              if (url != null && mounted) setState(() => _image = url);
            },
            icon: const Icon(Icons.photo_library_rounded),
            label: Text(_image.isEmpty ? 'شعار بدل الرمز' : 'تغيير الشعار'),
          ),
          if (_image.isNotEmpty) TextButton(onPressed: () => setState(() => _image = ''), child: const Text('إزالة')),
          if (_image.isEmpty)
            OutlinedButton.icon(
              onPressed: () async {
                final c = await showAdminColorPicker(context, initial: _color, title: 'لون الرمز');
                if (c != null && mounted) setState(() => _color = c.toUpperCase());
              },
              icon: Icon(Icons.circle, color: _color.isEmpty ? AdminColors.muted : Color(0xFF000000 | int.parse(_color.substring(1), radix: 16))),
              label: const Text('لون الرمز'),
            ),
        ]),
      ]);
}

/// طلبات شحن العملات بالتحويل: الإيصال والمبلغ، ثم القبول أو الرفض بسبب.
class TopupsPage extends StatefulWidget {
  final AdminSession session;
  const TopupsPage({super.key, required this.session});

  @override
  State<TopupsPage> createState() => _TopupsPageState();
}

class _TopupsPageState extends State<TopupsPage> {
  final _key = GlobalKey<LoaderState>();
  bool _all = false;
  String get _path => '/api/admin/topups${_all ? '?status=all' : ''}';

  Future<void> _decide(Map<String, dynamic> t, bool approve) async {
    var note = '';
    if (approve) {
      if (!await confirm(context, 'قبول الشحن؟', 'تأكد أولاً أن ${t['amount']} ${t['currency']} وصلت إلى حسابك برقم العملية ${ltr(t['reference'])}. تُضاف ${t['coins']} عملة لرصيد المستخدم فوراً.')) return;
    } else {
      final typed = await showDialog<String>(context: context, builder: (_) => const _RejectDialog());
      if (typed == null) return;
      note = typed;
    }
    if (!mounted) return;
    final s = widget.session;
    final ok = await runAction(context, s, () => s.api.post('/api/admin/topups/${Uri.encodeComponent('${t['id']}')}/decide', {'approve': approve, 'note': note}), success: approve ? 'أُضيفت العملات وأُشعر المستخدم' : 'رُفض الطلب وأُشعر المستخدم');
    if (ok) await _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: SegmentedButton<bool>(
            segments: const [ButtonSegment(value: false, label: Text('بانتظار المراجعة')), ButtonSegment(value: true, label: Text('الكل'))],
            selected: {_all},
            onSelectionChanged: (v) {
              setState(() => _all = v.first);
              _key.currentState?.reload();
            },
          ),
        ),
        Expanded(
          child: Loader(
            key: _key,
            session: widget.session,
            cacheKey: () => _path,
            load: () => widget.session.api.get(_path),
            builder: (context, d, reload) {
              final list = asMapList(d['topups']);
              return ListView(padding: const EdgeInsets.all(14), children: [
                if (list.isEmpty) EmptyView(_all ? 'لا توجد طلبات شحن بالتحويل' : 'لا توجد طلبات بانتظار المراجعة', icon: Icons.account_balance_rounded),
                for (final t in list) _card(t),
              ]);
            },
          ),
        ),
      ]);

  Widget _card(Map<String, dynamic> t) {
    final open = t['status'] == 'pending';
    final headers = {'Authorization': 'Bearer ${widget.session.api.token}'};
    final url = '${t['receiptUrl'] ?? ''}';
    Widget line(String k, String v) => Padding(padding: const EdgeInsets.only(top: 4), child: SelectableText('$k: $v', style: const TextStyle(fontSize: 13)));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('${t['amount']} ${t['currency']} • ${t['coins']} عملة', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
            Pill(open ? 'بانتظارك' : t['status'] == 'approved' ? 'مقبول' : 'مرفوض', color: open ? AdminColors.gold : t['status'] == 'approved' ? AdminColors.primary : AdminColors.danger),
          ]),
          const SizedBox(height: 6),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (url.isEmpty) const Icon(Icons.support_agent_rounded, size: 44, color: AdminColors.info) else InkWell(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    backgroundColor: Colors.black,
                    appBar: AppBar(title: const Text('إيصال التحويل')),
                    body: InteractiveViewer(maxScale: 6, child: Center(child: Image.network(url, headers: headers))),
                  ),
                ),
              ),
              child: ClipRRect(borderRadius: BorderRadius.circular(10), child: NetImage(url, width: 84, height: 110, headers: headers, error: const Icon(Icons.broken_image_outlined))),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                line('المستخدم', '${t['userName']}'.trim().isEmpty ? 'بلا اسم' : '${t['userName']}'),
                line('الطريقة', '${t['methodLabel']}'),
                line('رقم العملية', ltr(t['reference'])),
                if ('${t['account'] ?? ''}'.isNotEmpty) line('حُوّل إلى', ltr(t['account'])),
                line('أُرسل', fmtDate(t['at'])),
                if (!open) line('راجعه', '${ltr(t['decidedBy'])} • ${fmtDate(t['decidedAt'])}'),
                if ('${t['note'] ?? ''}'.isNotEmpty) line('السبب', '${t['note']}'),
              ]),
            ),
          ]),
          if (open && widget.session.can('payments.resolve')) ...[
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: ActionButton(label: 'قبول', icon: Icons.check_rounded, onPressed: () => _decide(t, true))),
              const SizedBox(width: 8),
              Expanded(child: ActionButton(label: 'رفض', icon: Icons.close_rounded, outlined: true, onPressed: () => _decide(t, false))),
            ]),
          ],
        ]),
      ),
    );
  }
}

class _RejectDialog extends StatefulWidget {
  const _RejectDialog();

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('رفض طلب الشحن'),
        scrollable: true,
        content: TextField(controller: _note, maxLength: 200, maxLines: 2, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'سبب الرفض', helperText: 'يصل للمستخدم')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(onPressed: _note.text.trim().length < 3 ? null : () => Navigator.pop(context, _note.text.trim()), child: const Text('رفض الطلب')),
        ],
      );
}

/// ترقية مستخدم مسجل إلى حساب أعمال أو تغيير نوعه. تعيد true إن تغيّر.
Future<bool?> changeAccountType(BuildContext context, AdminSession session, Map<String, dynamic> user, String name) => Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text('نوع حساب $name')),
          body: Loader(session: session, load: () => session.api.get('/api/admin/accounts/options'), builder: (context, d, reload) => _TypeForm(session: session, user: user, options: d)),
        ),
      ),
    );

class _TypeForm extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> user, options;
  const _TypeForm({required this.session, required this.user, required this.options});

  @override
  State<_TypeForm> createState() => _TypeFormState();
}

class _TypeFormState extends State<_TypeForm> {
  final _c = {for (final k in const ['businessName', 'city', 'description', 'plate', 'model', 'color']) k: TextEditingController()};
  late final _types = asMapList(widget.options['types']);
  late final _kinds = [for (final v in widget.options['vehicles'] as List? ?? const []) '$v'];
  late final String _now = switch ('${asMap(widget.user['account'])['partnerType'] ?? ''}') { '' => 'customer', final t => t };
  late String _type = _now;
  late String _kind = _kinds.contains('pickup') ? 'pickup' : _kinds.firstOrNull ?? '';
  String get _iso => '${widget.user['country'] ?? 'SA'}';

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_type == 'customer' && !await confirm(context, 'إعادته إلى حساب عميل؟', 'يتوقف متجره أو استقباله للطلبات. تبقى بياناته محفوظة لو رقّيته من جديد.')) return;
    if (!mounted) return;
    final ok = await runAction(context, widget.session, () => widget.session.api.post('/api/admin/users/${Uri.encodeComponent('${widget.user['userId']}')}/account-type', {
          'type': _type,
          if (_type != 'customer') for (final k in const ['businessName', 'city', 'description']) k: _c[k]!.text.trim(),
          if (_type == 'driver') 'vehicle': {'kind': _kind, 'plate': plateText(_c['plate']!.text.trim(), _iso), 'model': _c['model']!.text.trim(), 'color': _c['color']!.text.trim()},
        }), success: 'تغيّر نوع الحساب');
    if (ok && mounted) Navigator.pop(context, true);
  }

  Widget _field(String k, String label, {int max = 60}) => Padding(padding: const EdgeInsets.only(top: 12), child: TextField(controller: _c[k], maxLength: max, decoration: InputDecoration(labelText: label)));

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        const Text('يحتفظ المستخدم برقمه وكلمة مروره ورصيده وإعلاناته.', style: TextStyle(color: AdminColors.muted)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in _types) ChoiceChip(label: Text('${t['label']}${t['id'] == _now ? ' (الحالي)' : ''}'), selected: _type == t['id'], onSelected: (_) => setState(() => _type = '${t['id']}')),
        ]),
        if (_type != 'customer') ...[
          _field('businessName', 'اسم النشاط (اختياري)'),
          _field('city', 'المدينة (اختياري)', max: 40),
          _field('description', 'وصف قصير (اختياري)', max: 400),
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
          Center(child: ListenableBuilder(listenable: _c['plate']!, builder: (_, __) => PlateView.known(plate: _c['plate']!.text.trim(), iso: _iso, kind: _kind, sample: true))),
          _field('plate', 'رقم اللوحة (اختياري)', max: 20),
          _field('model', 'الموديل (اختياري)', max: 40),
          _field('color', 'اللون (اختياري)', max: 20),
        ],
        const SizedBox(height: 18),
        ActionButton(label: _type == 'customer' ? 'إعادته عميلاً' : 'اعتماد نوع الحساب', icon: Icons.verified_rounded, onPressed: _type == _now ? null : _save),
      ]);
}
