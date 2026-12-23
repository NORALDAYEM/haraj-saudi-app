import 'package:flutter/material.dart';

import '../control_kit.dart';
import '../session.dart';
import '../ui.dart';
import 'control_center.dart';

/// كل الأسعار والرسوم التي يدفعها المستخدم بالعملات. هذا مكانها الوحيد خارج مركز التحكم.
class PricesPage extends StatelessWidget {
  final AdminSession session;
  const PricesPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) => ControlCenterPage(session: session, sections: _prices, intro: 'السعر 0 يعني مجاناً. حفظ الأسعار يطلب تأكيد كلمة مرورك.');
}

const _prices = [
  ControlSection('الإعلانات والمزادات', Icons.sell_rounded, {
    'appConfig.listingsPaid': '',
    'pricingRules.standardAdCostCoins': '',
    'pricingRules.featuredAdCostCoins': '',
    'pricingRules.bumpCostCoins': '',
    'pricingRules.auctionEntryFeeCoins': 'تُخصم مرة واحدة عند أول مزايدة.',
    'pricingRules.adDurationDays': '',
    'pricingRules.featuredDurationDays': '',
  }),
  ControlSection('الوظائف', Icons.work_rounded, {
    'appConfig.jobPostCostCoins': '',
    'pricingRules.seekerPostCostCoins': '',
    'pricingRules.jobFeatureCostCoins': '',
    'pricingRules.jobFeatureDays': '',
    'pricingRules.jobBumpCostCoins': '',
  }),
  ControlSection('حسابات الأعمال والسائقون', Icons.business_center_rounded, {
    'appConfig.partnerUpgradeCostCoins': 'تُدفع عند طلب الترقية لحساب أعمال.',
    'appConfig.partnerListingCostCoins': 'للمعارض والمكاتب.',
    'appConfig.driverAcceptFeeCoins': 'لا يقبل السائق طلباً إلا برصيد يكفيها.',
  }),
  ControlSection('الحساب والدردشة', Icons.person_rounded, {
    'appConfig.welcomeBonusCoins': 'تُضاف لرصيد كل مستخدم جديد.',
    'pricingRules.nameChangeCostCoins': '',
    'pricingRules.chatMediaCostCoins': '',
  }),
  ControlSection('الشحن الحر للعملات', Icons.toll_rounded, {
    'pricingRules.coinPriceHalalas': 'كل 100 هللة تساوي ريالاً.',
    'pricingRules.customMinCoins': '',
    'pricingRules.customMaxCoins': '',
  }),
];

class _Pack {
  final TextEditingController coins;
  final TextEditingController sar;
  _Pack(String c, String s, VoidCallback onEdit)
      : coins = TextEditingController(text: c),
        sar = TextEditingController(text: s) {
    coins.addListener(onEdit);
    sar.addListener(onEdit);
  }
  void dispose() {
    coins.dispose();
    sar.dispose();
  }
}

/// باقات شحن العملات الجاهزة. الأسعار بالريال وتُحوّل للدولار لأن PayPal لا يقبل الريال.
class PackagesPage extends StatefulWidget {
  final AdminSession session;
  const PackagesPage({super.key, required this.session});

  @override
  State<PackagesPage> createState() => _PackagesPageState();
}

class _PackagesPageState extends State<PackagesPage> {
  double _usd = 3.75; // سعر الصرف من مركز التحكم
  final _loader = GlobalKey<LoaderState>();
  Map<String, dynamic> _saved = const {};
  List<_Pack>? _rows;
  bool _busy = false;

  @override
  void dispose() {
    for (final r in _rows ?? const <_Pack>[]) {
      r.dispose();
    }
    super.dispose();
  }

  void _touch() {
    if (mounted) setState(() {});
  }

  bool get _canEdit => widget.session.can('packages.edit');

  void _fill() {
    final old = _rows ?? const <_Pack>[];
    final list = _saved.values.whereType<Map<String, dynamic>>().toList()..sort((a, b) => ((a['coins'] as num?) ?? 0).compareTo((b['coins'] as num?) ?? 0));
    _rows = [for (final p in list) _Pack('${p['coins']}', ((double.tryParse('${p['amount']}') ?? 0) * _usd).toStringAsFixed(2), _touch)];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final r in old) {
        r.dispose();
      }
    });
  }

  (Map<String, dynamic>, String?) _build() {
    final out = <String, dynamic>{};
    for (final r in _rows!) {
      final c = int.tryParse(toLatinDigits(r.coins.text.trim()));
      final sar = double.tryParse(toLatinDigits(r.sar.text.trim()));
      if (c == null || c <= 0) return (out, 'اكتب عدد العملات في كل باقة');
      if (sar == null || sar / _usd < 0.01) return (out, 'اكتب سعراً صحيحاً لباقة $c عملة');
      if (out.containsKey('$c')) return (out, 'توجد باقتان بعدد العملات نفسه ($c)');
      out['$c'] = {'coins': c, 'amount': (sar / _usd).toStringAsFixed(2), 'currency': 'USD'};
    }
    return (out, out.isEmpty ? 'أبقِ باقة واحدة على الأقل' : null);
  }

  /// أسطر «من ← إلى» للباقات المضافة والمحذوفة والمتغيرة.
  List<ChangeRow> _diff(Map<String, dynamic> now) {
    String sar(Object? p) => p is Map ? '${((double.tryParse('${p['amount']}') ?? 0) * _usd).toStringAsFixed(2)} ريال' : 'غير موجودة';
    double amount(Object? p) => p is Map ? double.tryParse('${p['amount']}') ?? -1 : -1;
    return [
      for (final k in {..._saved.keys, ...now.keys})
        if (amount(_saved[k]) != amount(now[k])) ChangeRow('باقة $k عملة', sar(_saved[k]), now[k] == null ? 'محذوفة' : sar(now[k])),
    ];
  }

  Future<void> _save() async {
    final (packages, error) = _build();
    if (error != null) return showMsg(context, error, error: true);
    if (await showChangeSummary(context, _diff(packages), withNote: false) == null || !mounted) return;
    setState(() => _busy = true);
    final ok = await runAction(context, widget.session, () => widget.session.api.put('/api/admin/config', {'packages': packages}), success: 'تم حفظ الباقات');
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _saved = packages;
    });
    if (ok) await _loader.currentState?.reload();
  }

  void _reset() => setState(_fill);

  @override
  Widget build(BuildContext context) {
    return Loader(
      key: _loader,
      session: widget.session,
      load: () async {
        final d = await widget.session.api.get('/api/admin/overview');
        // تحديث الصفحة لا يمحو تعديلاً لم يُحفظ.
        if (_rows == null || _count == 0) {
          _saved = asMap(d['packages']);
          _usd = (d['sarPerUsd'] as num?)?.toDouble() ?? _usd;
          _fill();
        }
        return d;
      },
      builder: (context, d, reload) => UnsavedScope(
        count: _count,
        onDiscard: _reset,
        child: Column(children: [
          Expanded(
            child: ListView(padding: const EdgeInsets.all(14), children: [
              Text('الأسعار بالريال السعودي، وتُحصَّل بالدولار عبر PayPal بسعر صرف $_usd من مركز التحكم.', style: TextStyle(color: AdminColors.muted, height: 1.6)),
              const SizedBox(height: 10),
              for (final r in _rows!)
                Padding(
                  key: ObjectKey(r),
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(children: [
                    Expanded(child: TextField(controller: r.coins, enabled: _canEdit, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'عدد العملات'))),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                          controller: r.sar, enabled: _canEdit, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'السعر', suffixText: 'ريال')),
                    ),
                    if (_canEdit)
                      IconButton(
                        tooltip: 'حذف الباقة',
                        icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger),
                        onPressed: () {
                          setState(() => _rows!.remove(r));
                          WidgetsBinding.instance.addPostFrameCallback((_) => r.dispose());
                        },
                      ),
                  ]),
                ),
              if (_canEdit) OutlinedButton.icon(onPressed: () => setState(() => _rows!.add(_Pack('', '', _touch))), icon: const Icon(Icons.add_rounded), label: const Text('إضافة باقة')),
            ]),
          ),
          SaveBar(count: _count, busy: _busy, onDiscard: _reset, onSave: _save),
        ]),
      ),
    );
  }

  int get _count {
    if (_rows == null) return 0;
    final (packages, error) = _build();
    final n = _diff(packages).length;
    return n == 0 && error != null ? 1 : n;
  }
}
