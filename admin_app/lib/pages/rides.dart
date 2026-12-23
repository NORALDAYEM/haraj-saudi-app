import 'dart:convert';

import 'package:flutter/material.dart';

import '../control_kit.dart';
import '../session.dart';
import '../ui.dart';
import 'users.dart' show readNumber;

/// تسعير المشاوير والعمولات: سعر الكيلو لكل نوع مركبة، الحد الأدنى، عمولة التطبيق،
/// مهلة السائق الأقرب، وحد تعديل السعر. من لا يملك «تسعير المشاوير» يراها دون تعديل.
class RidesPage extends StatelessWidget {
  final AdminSession session;
  const RidesPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) => Loader(
        session: session,
        load: () => session.api.get('/api/admin/ride-pricing'),
        builder: (context, d, reload) {
          final pricing = asMap(d['pricing']);
          return _PricingForm(
            key: ValueKey(jsonEncode(pricing)),
            session: session,
            pricing: pricing,
            canEdit: session.can('ridePricing.edit'),
            onSaved: reload,
          );
        },
      );
}

class _PricingForm extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> pricing;
  final bool canEdit;
  final VoidCallback onSaved;
  const _PricingForm({super.key, required this.session, required this.pricing, required this.canEdit, required this.onSaved});

  @override
  State<_PricingForm> createState() => _PricingFormState();
}

class _PricingFormState extends State<_PricingForm> {
  static const _general = {
    'commissionPercent': ('عمولة التطبيق %', 'تُسجَّل على السائق بعد كل مشوار مكتمل (الدفع كاش من العميل)'),
    'counterLimitPercent': ('حد تعديل السعر %', 'أقصى زيادة أو نقص يقترحه السائق على سعر التطبيق'),
    'dispatchTimeoutSec': ('مهلة السائق الأقرب (ثانية)', 'بعدها ينتقل الطلب تلقائياً للسائق الذي يليه'),
    'customerOfferTimeoutSec': ('مهلة رد العميل على السعر المعدّل (ثانية)', ''),
    'maxDriverDuesSar': ('حد مستحقات السائق (ريال)', 'عند بلوغه يتوقف عن استلام طلبات حتى يسدد (0 = بلا حد)'),
    'roadFactor': ('معامل الطريق', 'المسافة على الطريق = المسافة المباشرة × هذا الرقم'),
    'minKm': ('أقل مسافة محسوبة (كم)', ''),
    'helperFee': ('أجرة العامل (ريال)', ''),
    'roundTo': ('التقريب لأقرب (ريال)', ''),
  };
  /// الحدود المقبولة كما في السيرفر.
  static const _ranges = <String, (num, num)>{
    'commissionPercent': (0, 50),
    'counterLimitPercent': (0, 100),
    'dispatchTimeoutSec': (15, 600),
    'customerOfferTimeoutSec': (30, 1800),
    'maxDriverDuesSar': (0, 100000),
    'roadFactor': (1, 2),
    'minKm': (0, 50),
    'helperFee': (0, 2000),
    'roundTo': (1, 100),
    'base': (0, 10000),
    'perKm': (0, 500),
    'minFare': (0, 20000),
  };
  static const _vehicleFields = {'base': 'الأجرة الأساسية', 'perKm': 'سعر الكيلو', 'minFare': 'أقل أجرة'};

  late final Map<String, TextEditingController> _g = {
    for (final k in _general.keys) k: TextEditingController(text: '${widget.pricing[k] ?? ''}'),
  };
  late final Map<String, Map<String, dynamic>> _vehicles = {
    for (final e in asMap(widget.pricing['vehicles']).entries) e.key: Map<String, dynamic>.from(e.value as Map),
  };
  late final Map<String, Map<String, TextEditingController>> _v = {
    for (final e in _vehicles.entries)
      e.key: {
        for (final f in _vehicleFields.keys) f: TextEditingController(text: '${e.value[f] ?? ''}'),
        'label': TextEditingController(text: '${e.value['label'] ?? ''}'),
        'hint': TextEditingController(text: '${e.value['hint'] ?? ''}'),
      },
  };

  @override
  void dispose() {
    for (final c in _g.values) {
      c.dispose();
    }
    for (final m in _v.values) {
      for (final c in m.values) {
        c.dispose();
      }
    }
    super.dispose();
  }

  bool _saving = false;
  late final String _before = _snapshot;
  String get _snapshot => jsonEncode([
        for (final c in _g.values) c.text,
        for (final e in _v.entries) [_vehicles[e.key]!['active'] != false, for (final c in e.value.values) c.text],
      ]);

  @override
  void initState() {
    super.initState();
    _before;
    for (final c in [..._g.values, for (final m in _v.values) ...m.values]) {
      c.addListener(() => setState(() {}));
    }
  }

  num? _read(String key, String label, String text) => readNumber(context, label, text, min: _ranges[key]!.$1, max: _ranges[key]!.$2, decimal: true);

  Future<void> _save() async {
    // يُرسل المتغير فقط، ولا يُستبدل الفارغ أو الخطأ بصفر.
    final body = <String, dynamic>{};
    for (final e in _g.entries) {
      final n = _read(e.key, _general[e.key]!.$1, e.value.text);
      if (n == null) return;
      if (n != widget.pricing[e.key]) body[e.key] = n;
    }
    final original = asMap(widget.pricing['vehicles']);
    final vehicles = <String, Map<String, dynamic>>{};
    for (final e in _v.entries) {
      final old = asMap(original[e.key]);
      final label = e.value['label']!.text.trim();
      if (label.isEmpty) return showMsg(context, 'اكتب اسم المركبة «${old['label'] ?? e.key}»', error: true);
      final next = <String, dynamic>{};
      for (final f in _vehicleFields.entries) {
        final n = _read(f.key, '${f.value} لـ «$label»', e.value[f.key]!.text);
        if (n == null) return;
        if (n != old[f.key]) next[f.key] = n;
      }
      final hint = e.value['hint']!.text.trim();
      final active = _vehicles[e.key]!['active'] != false;
      if (label != old['label']) next['label'] = label;
      if (hint != '${old['hint'] ?? ''}') next['hint'] = hint;
      if (active != (old['active'] != false)) next['active'] = active;
      if (next.isNotEmpty) vehicles[e.key] = next;
    }
    if (_vehicles.values.every((v) => v['active'] == false)) return showMsg(context, 'أبقِ نوع مركبة واحداً مفعّلاً على الأقل', error: true);
    if (vehicles.isNotEmpty) body['vehicles'] = vehicles;
    if (body.isEmpty) return showMsg(context, 'لا توجد تغييرات');
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put('/api/admin/ride-pricing', body),
      success: 'تم حفظ تسعير المشاوير',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final edit = widget.canEdit;
    final dirty = edit && _snapshot != _before;
    return UnsavedScope(
      count: dirty ? 1 : 0,
      onDiscard: () {},
      child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!edit)
          const Card(
            child: ListTile(
              leading: Icon(Icons.lock_outline_rounded, color: AdminColors.gold),
              title: Text('للعرض فقط'),
              subtitle: Text('تعديل الأسعار يحتاج صلاحية «تسعير المشاوير والعمولة».'),
            ),
          ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.info_outline_rounded, color: AdminColors.info),
            title: Text('السعر = الأجرة الأساسية + سعر الكيلو × المسافة (+ العمال)، ولا يقل عن أقل أجرة'),
            subtitle: Text('يحسبه السيرفر تلقائياً من نقطتي الاستلام والتسليم، ويصل الطلب لأقرب سائق ثم الذي يليه.'),
          ),
        ),
        const SectionHeader('أنواع المركبات'),
        for (final e in _v.entries)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(controller: e.value['label'], enabled: edit, maxLength: 30, decoration: InputDecoration(labelText: 'الاسم (${ltr(e.key)})', counterText: '')),
                      ),
                      Switch(
                        value: _vehicles[e.key]!['active'] != false,
                        onChanged: edit ? (x) => setState(() => _vehicles[e.key]!['active'] = x) : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: e.value['hint'],
                    enabled: edit,
                    maxLength: 80,
                    decoration: const InputDecoration(labelText: 'الوصف الظاهر للعميل', counterText: ''),
                  ),
                  const SizedBox(height: 10),
                  LayoutBuilder(builder: (context, box) {
                    // ثلاث خانات في صف واحد على الشاشات الواسعة، وصفان على الجوال حتى لا تُقص العناوين.
                    final w = box.maxWidth >= 480 ? (box.maxWidth - 16) / 3 : (box.maxWidth - 8) / 2;
                    return Wrap(spacing: 8, runSpacing: 10, children: [
                      for (final f in _vehicleFields.entries)
                        SizedBox(
                          width: w,
                          child: TextField(
                            controller: e.value[f.key],
                            enabled: edit,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(labelText: f.value, suffixText: 'ر.س'),
                          ),
                        ),
                    ]);
                  }),
                ],
              ),
            ),
          ),
        const SectionHeader('العمولة والإرسال لأقرب سائق'),
        for (final e in _general.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextField(
              controller: _g[e.key],
              enabled: edit,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: e.value.$1, helperText: e.value.$2.isEmpty ? null : e.value.$2, helperMaxLines: 3),
            ),
          ),
        if (edit)
          FilledButton.icon(
            onPressed: _saving || !dirty ? null : _save,
            icon: const Icon(Icons.save_rounded),
            label: Text(_saving ? 'جاري الحفظ...' : 'حفظ التسعير'),
          ),
      ],
      ),
    );
  }
}

/// مستحقات التطبيق على السائقين وتسجيل سدادها. صفحة مستقلة: يفتحها من يملك
/// dues.settle أو partners.manage أو payments.view، والسداد لصاحب dues.settle فقط.
class DuesPage extends StatelessWidget {
  static const permissions = ['dues.settle', 'partners.manage', 'payments.view'];

  final AdminSession session;
  const DuesPage({super.key, required this.session});

  Future<void> _settle(BuildContext context, Map<String, dynamic> d, VoidCallback reload) async {
    final amount = await showDialog<num>(context: context, builder: (_) => _SettleDialog(driver: d));
    if (amount == null || !context.mounted) return;
    final done = await runAction(
      context,
      session,
      () => session.api.post('/api/admin/driver-dues/${Uri.encodeComponent('${d['driverId']}')}/settle', {'amount': amount}),
      success: 'سُجّل سداد ${fmtNum(amount)} ر.س من «${d['name']}»',
    );
    if (done) reload();
  }

  @override
  Widget build(BuildContext context) {
    final canSettle = session.can('dues.settle');
    return Loader(
      session: session,
      cacheKey: () => '/api/admin/driver-dues',
      load: () => session.api.get('/api/admin/driver-dues'),
      builder: (context, data, reload) {
        final t = asMap(data['totals']);
        final list = asMapList(data['drivers']);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SizedBox(width: 170, child: StatTile(label: 'مستحقات غير مسددة', value: '${fmtNum(t['due'])} ر.س', icon: Icons.account_balance_rounded, color: AdminColors.gold)),
                SizedBox(width: 170, child: StatTile(label: 'إجمالي العمولات', value: '${fmtNum(t['total'])} ر.س', icon: Icons.trending_up_rounded)),
                SizedBox(width: 170, child: StatTile(label: 'المسدد', value: '${fmtNum(t['settled'])} ر.س', icon: Icons.check_circle_rounded, color: AdminColors.info)),
              ],
            ),
            const SizedBox(height: 12),
            if (list.isEmpty) const EmptyView('لا توجد عمولات بعد', icon: Icons.local_taxi_rounded),
            for (final d in list)
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Icon(d['blocked'] == true ? Icons.block_rounded : Icons.local_taxi_rounded,
                          color: d['blocked'] == true ? AdminColors.danger : AdminColors.gold),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${d['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                          PhoneText(d['phone'], style: const TextStyle(color: AdminColors.muted, fontSize: 12.5)),
                        ]),
                      ),
                      if (d['blocked'] == true)
                        const Pill('موقوف حتى السداد', color: AdminColors.danger)
                      else if ((d['due'] as num? ?? 0) <= 0)
                        const Pill('مسدد'),
                    ]),
                    const SizedBox(height: 8),
                    Text('المستحق ${fmtNum(d['due'])} ر.س', style: const TextStyle(fontWeight: FontWeight.w800, color: AdminColors.gold)),
                    Text('الإجمالي ${fmtNum(d['total'])} ر.س، المسدد ${fmtNum(d['settled'])} ر.س', style: const TextStyle(color: AdminColors.muted)),
                    if (canSettle && (d['due'] as num? ?? 0) > 0) ...[
                      const SizedBox(height: 10),
                      ActionButton(label: 'تسجيل سداد', icon: Icons.price_check_rounded, onPressed: () => _settle(context, d, reload)),
                    ],
                  ]),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SettleDialog extends StatefulWidget {
  final Map<String, dynamic> driver;
  const _SettleDialog({required this.driver});

  @override
  State<_SettleDialog> createState() => _SettleDialogState();
}

class _SettleDialogState extends State<_SettleDialog> {
  late final num _due = widget.driver['due'] as num? ?? 0;
  late final _c = TextEditingController(text: '$_due');
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _submit() {
    final (v, error) = ControlField(key: '', label: '', type: 'number', min: 0.01, max: _due).parse(_c.text);
    if (error != null) return setState(() => _error = error);
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('سداد من «${widget.driver['name']}»'),
        scrollable: true,
        content: TextField(
          controller: _c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: 'المبلغ المستلم', suffixText: 'ر.س', errorText: _error, helperText: 'المستحق ${fmtNum(_due)} ر.س'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(onPressed: _submit, child: const Text('تسجيل')),
        ],
      );
}
