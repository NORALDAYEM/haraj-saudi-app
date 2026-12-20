import 'package:flutter/material.dart';

import '../session.dart';
import '../ui.dart';

/// تسعير المشاوير والعمولات: سعر الكيلو لكل نوع سيارة، الحد الأدنى، عمولة التطبيق،
/// مهلة السائق الأقرب، وحد تعديل السعر — ومستحقات السائقين وتسجيل السداد.
class RidesPage extends StatelessWidget {
  final AdminSession session;
  const RidesPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(tabs: [Tab(text: 'التسعير والعمولة'), Tab(text: 'مستحقات السائقين')]),
          Expanded(
            child: TabBarView(
              children: [
                if (session.can('settings.edit'))
                  Loader(
                    session: session,
                    load: () => session.api.get('/api/admin/ride-pricing'),
                    builder: (context, d, reload) =>
                        _PricingForm(key: ValueKey(d.hashCode), session: session, pricing: asMap(d['pricing']), onSaved: reload),
                  )
                else
                  const EmptyView('تعديل التسعير يحتاج صلاحية «إعدادات التطبيق»', icon: Icons.lock_rounded),
                _DuesView(session: session),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PricingForm extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> pricing;
  final VoidCallback onSaved;
  const _PricingForm({super.key, required this.session, required this.pricing, required this.onSaved});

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

  Future<void> _save() async {
    final body = <String, dynamic>{};
    for (final e in _g.entries) {
      final n = num.tryParse(e.value.text.trim());
      if (n == null) {
        showMsg(context, 'قيمة غير صحيحة في «${_general[e.key]!.$1}»', error: true);
        return;
      }
      body[e.key] = n;
    }
    body['vehicles'] = {
      for (final e in _v.entries)
        e.key: {
          for (final f in _vehicleFields.keys) f: num.tryParse(e.value[f]!.text.trim()) ?? 0,
          'label': e.value['label']!.text.trim(),
          'active': _vehicles[e.key]!['active'] != false,
        },
    };
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put('/api/admin/ride-pricing', body),
      success: 'تم حفظ تسعير المشاوير',
    );
    if (ok) widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Card(
          child: ListTile(
            leading: Icon(Icons.info_outline_rounded, color: AdminColors.info),
            title: Text('السعر = الأجرة الأساسية + سعر الكيلو × المسافة (+ العمال)، ولا يقل عن أقل أجرة'),
            subtitle: Text('يحسبه السيرفر تلقائياً من نقطتي الاستلام والتسليم، ويصل الطلب لأقرب سائق ثم الذي يليه.'),
          ),
        ),
        const SectionHeader('أنواع السيارات'),
        for (final e in _v.entries)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(controller: e.value['label'], decoration: InputDecoration(isDense: true, labelText: 'الاسم (${e.key})')),
                      ),
                      Switch(
                        value: _vehicles[e.key]!['active'] != false,
                        onChanged: (x) => setState(() => _vehicles[e.key]!['active'] = x),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (final f in _vehicleFields.entries) ...[
                        Expanded(
                          child: TextField(
                            controller: e.value[f.key],
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(isDense: true, labelText: f.value, suffixText: 'ر.س'),
                          ),
                        ),
                        if (f.key != 'minFare') const SizedBox(width: 8),
                      ],
                    ],
                  ),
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
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: e.value.$1, helperText: e.value.$2.isEmpty ? null : e.value.$2),
            ),
          ),
        FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save_rounded), label: const Text('حفظ التسعير')),
      ],
    );
  }
}

class _DuesView extends StatelessWidget {
  final AdminSession session;
  const _DuesView({required this.session});

  Future<void> _settle(BuildContext context, Map<String, dynamic> d, VoidCallback reload) async {
    final ctrl = TextEditingController(text: '${d['due']}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تسجيل سداد من ${d['name']}'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: 'المبلغ المستلم', suffixText: 'ر.س', helperText: 'المستحق ${d['due']} ر.س'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تسجيل')),
        ],
      ),
    );
    final amount = num.tryParse(ctrl.text.trim());
    ctrl.dispose();
    if (ok != true || amount == null || !context.mounted) return;
    final done = await runAction(
      context,
      session,
      () => session.api.post('/api/admin/driver-dues/${Uri.encodeComponent('${d['driverId']}')}/settle', {'amount': amount}),
      success: 'تم تسجيل السداد',
    );
    if (done) reload();
  }

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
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
                child: ListTile(
                  leading: Icon(d['blocked'] == true ? Icons.block_rounded : Icons.local_taxi_rounded,
                      color: d['blocked'] == true ? AdminColors.danger : AdminColors.gold),
                  title: Text('${d['name']}'),
                  subtitle: Text('${d['phone'] ?? ''}\nالمستحق ${d['due']} ر.س • الإجمالي ${d['total']} • المسدد ${d['settled']}'),
                  isThreeLine: true,
                  trailing: (d['due'] as num? ?? 0) > 0
                      ? FilledButton(onPressed: () => _settle(context, d, reload), child: const Text('سداد'))
                      : const Pill('مسدد', color: AdminColors.primary),
                ),
              ),
          ],
        );
      },
    );
  }
}
