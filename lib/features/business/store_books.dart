import '../../core/api_client.dart' show friendlyError;
import '../../core/ui_text.dart';
import '../../main.dart';
import '../cart.dart' show QtyStepper;
import '../menu.dart';
import '../pay_methods.dart';
import '../shared/uia_widgets.dart';
import '../shared/uic_widgets.dart';
import 'store_manager.dart';

double? _num(String s) => double.tryParse(normalizeDigits(s).replaceAll(',', '').trim());
double _money(double v) => (v * 100).round() / 100;
String _plain(num? v) => v == null ? '' : v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';
double _d(Object? v) => v is num ? v.toDouble() : 0;
int _i(Object? v) => v is num ? v.toInt() : 0;
Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : const {};
List<Map<String, dynamic>> _maps(Object? v) => [if (v is List) for (final x in v) if (x is Map) Map<String, dynamic>.from(x)];
String _newId(String prefix) => '$prefix${DateTime.now().microsecondsSinceEpoch}';
String _when(Object? iso) {
  final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  if (d == null) return '';
  String two(int n) => '$n'.padLeft(2, '0');
  return '${d.year}/${two(d.month)}/${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

/// تكلفة الصنف ونسبة ربحه لصاحب المتجر وحده: تكتب سعر البيع في [price]، والسعر المكتوب يدوياً يغير النسبة.
class CostFields extends StatefulWidget {
  final TextEditingController price;
  final Map<String, dynamic>? initial;
  const CostFields({super.key, required this.price, this.initial});

  @override
  State<CostFields> createState() => CostFieldsState();
}

class CostFieldsState extends State<CostFields> {
  late final _cost = TextEditingController(text: _plain(widget.initial?['cost'] as num?));
  late final _margin = TextEditingController(text: _plain(widget.initial?['margin'] as num?));
  // هل النسبة هي التي تحدد السعر، أم كُتب السعر يدوياً.
  late bool _auto = widget.initial == null || widget.initial!['auto'] == true;
  late String _lastPrice = widget.price.text;

  @override
  void initState() {
    super.initState();
    widget.price.addListener(_typedPrice);
  }

  @override
  void dispose() {
    widget.price.removeListener(_typedPrice);
    _cost.dispose();
    _margin.dispose();
    super.dispose();
  }

  void _typedPrice() {
    if (widget.price.text == _lastPrice) return;
    _lastPrice = widget.price.text;
    final cost = _num(_cost.text), price = _num(widget.price.text);
    setState(() {
      _auto = false;
      if (cost != null && cost > 0 && price != null && price > 0) _margin.text = _plain(_money((price / cost - 1) * 100));
    });
  }

  void _typedCost() {
    final cost = _num(_cost.text), margin = _num(_margin.text);
    setState(() {
      if (cost == null || cost <= 0 || margin == null || margin < 0) return;
      _auto = true;
      widget.price.text = _lastPrice = _plain(_money(cost * (1 + margin / 100)));
    });
  }

  void clear() => setState(() {
        _cost.clear();
        _margin.clear();
        _auto = true;
        _lastPrice = widget.price.text;
      });

  String? validate() {
    final cost = _num(_cost.text), margin = _num(_margin.text);
    if (_cost.text.trim().isEmpty) return _auto && _margin.text.trim().isNotEmpty ? 'اكتب التكلفة أولاً ليُحسب سعر البيع' : null;
    if (cost == null || cost <= 0) return 'اكتب تكلفة صحيحة أكبر من صفر';
    if (_auto && _margin.text.trim().isNotEmpty && (margin == null || margin < 0 || margin > 10000)) return 'نسبة الربح من صفر إلى 10000';
    return null;
  }

  /// ما تغيّر فقط، بصيغة الخادم. النسبة تُرسل حين تحدد هي السعر.
  Map<String, dynamic> get changes {
    final cost = _num(_cost.text);
    final margin = cost != null && _auto ? _num(_margin.text) : null;
    final was = widget.initial;
    if (cost == (was?['cost'] as num?)?.toDouble() && margin == (was?['auto'] == true ? (was?['margin'] as num?)?.toDouble() : null)) return const {};
    return {'cost': cost, 'margin': margin};
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final cost = _num(_cost.text), price = _num(widget.price.text);
    final gain = cost != null && cost > 0 && price != null && price > 0 ? _money(price - cost) : null;
    Widget field(TextEditingController c, String label) => TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => _typedCost(),
          decoration: InputDecoration(labelText: label),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: field(_cost, 'التكلفة (ر.س)')),
        const SizedBox(width: 10),
        Expanded(child: field(_margin, 'نسبة الربح %')),
      ]),
      Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 12),
        child: gain == null
            ? Text('التكلفة والربح لا يراهما أحد غيرك. اكتبهما فيظهر سعر البيع تلقائياً.', style: context.txSub)
            : Text(gain >= 0 ? 'ربحك من القطعة: ${formatSar(gain)}' : 'خسارتك من القطعة: ${formatSar(-gain)}',
                style: context.txSub.copyWith(color: gain >= 0 ? p.success : p.danger, fontWeight: FontWeight.w800)),
      ),
    ]);
  }
}

/// أرقام المتجر في مربعات صغيرة متساوية.
class _Stats extends StatelessWidget {
  final List<(String, String, Color?)> items;
  const _Stats(this.items);

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final n = box.maxWidth >= 560 ? 4 : 2;
        final w = (box.maxWidth - 8 * (n - 1)) / n - 0.01;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (label, value, color) in items)
            Container(
              width: w,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: context.palette.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: context.palette.border)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.txSub),
                const SizedBox(height: 2),
                FittedBox(fit: BoxFit.scaleDown, child: RawText(value, style: context.txCard.copyWith(color: color))),
              ]),
            ),
        ]);
      });
}

/// المبيعات والمخزون: المباع والمتبقي والأكثر مبيعاً، والبيع الفوري وآخر عملياته.
class StoreBooksTab extends StatefulWidget {
  final StoreManager m;
  final StoreData store;
  const StoreBooksTab({super.key, required this.m, required this.store});

  @override
  State<StoreBooksTab> createState() => _StoreBooksTabState();
}

class _StoreBooksTabState extends State<StoreBooksTab> {
  static const _periods = [(1, 'اليوم'), (7, '7 أيام'), (30, '30 يوماً'), (0, 'الكل')];
  Map<String, dynamic>? _data;
  String? _error;
  int _days = 30, _seq = 0;
  String _view = 'top';
  final _find = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    try {
      final d = await widget.m.st.api.get('${widget.m.base}/books?days=$_days');
      if (mounted && seq == _seq) setState(() => (_data = d, _error = null));
    } catch (e) {
      if (mounted && seq == _seq) setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _sell() async {
    final done = await Navigator.push<bool>(context, stateRoute(widget.m.st, () => InstantSalePage(m: widget.m)));
    if (!mounted || done != true) return;
    showAppSnack(context, 'سُجل البيع ونقص المخزون');
    await Future.wait([_load(), widget.m.load()]);
  }

  Future<void> _undo(Map<String, dynamic> s) async {
    if (!await confirmAction(context, title: 'إرجاع البيع', body: 'تعود الكمية إلى المخزون، ويُخصم المبلغ من المبيعات ومن دين العميل.', ok: 'إرجاع', danger: true) || !mounted) return;
    final ok = await tryServer(context, () => widget.m.st.api.post('${widget.m.base}/sales/${Uri.encodeComponent('${s['id']}')}/return', {}), done: 'أُرجع البيع');
    if (ok && mounted) await Future.wait([_load(), widget.m.load()]);
  }

  @override
  Widget build(BuildContext context) {
    final d = _data, p = context.palette;
    if (d == null) return _error == null ? const StateView.loading() : StateView.error(_error!, _load);
    final sum = _map(d['summary']);
    final low = setting('store.lowStock', 3);
    final q = _find.text.trim();
    bool isLow(Map<String, dynamic> x) => x['stock'] is num && _i(x['stock']) <= low;
    final rows = [
      for (final x in _maps(d['items']))
        if ((q.isEmpty || '${x['title']}'.contains(q)) && switch (_view) { 'top' => _i(x['sold']) > 0, 'low' => isLow(x), _ => true }) x,
    ];
    final sales = _maps(d['sales']);
    return AppRefresh(
      onRefresh: _load,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
        if (setting('store.instantOn', true)) ...[
          FilledButton.icon(onPressed: _sell, icon: const Icon(Icons.point_of_sale_rounded), label: const Text('بيع فوري')),
          const SizedBox(height: 12),
        ],
        PickRow(padding: EdgeInsets.zero, [
          for (final (days, label) in _periods)
            PickChip.of(Text(label), selected: _days == days, onSelected: (_) {
              setState(() => _days = days);
              _load();
            }),
        ]),
        const SizedBox(height: 12),
        _Stats([
          ('المبيعات', formatSar(_d(sum['revenue'])), p.primary),
          ('القطع المباعة', '${_i(sum['sold'])}', null),
          if (sum.containsKey('profit')) ('الربح', formatSar(_d(sum['profit'])), _d(sum['profit']) < 0 ? p.danger : p.success),
          if (sum.containsKey('stockCost')) ('تكلفة المخزون المتبقي', formatSar(_d(sum['stockCost'])), null),
          ('القطع المتبقية', '${_i(sum['left'])}', null),
          ('أصناف نفدت', '${_i(sum['out'])}', _i(sum['out']) > 0 ? p.danger : null),
          ('أصناف قاربت على النفاد', '${_i(sum['low'])}', _i(sum['low']) > 0 ? p.danger : null),
          if (sum.containsKey('debts')) ('المديونيات', formatSar(_d(sum['debts'])), _d(sum['debts']) > 0 ? p.danger : null),
        ]),
        if (_i(sum['uncosted']) > 0)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: InfoNote(Icons.info_outline_rounded, 'الربح لا يشمل ${_i(sum['uncosted'])} قطعة بيعت من أصناف بلا تكلفة. اكتب تكلفتها من تعديل الصنف.'),
          ),
        const SizedBox(height: 16),
        PickRow(padding: EdgeInsets.zero, [
          for (final (id, label) in const [('top', 'الأكثر مبيعاً'), ('all', 'كل المخزون'), ('low', 'قارب على النفاد')])
            PickChip.of(Text(label), selected: _view == id, onSelected: (_) => setState(() => _view = id)),
        ]),
        const SizedBox(height: 10),
        CompactSearch(controller: _find, hint: uiText('ابحث عن صنف')!, onSearch: () => setState(() {}), onChanged: (_) => setState(() {})),
        const SizedBox(height: 10),
        if (rows.isEmpty) StateView.empty(Icons.inventory_2_rounded, _view == 'top' ? 'لا توجد مبيعات في هذه المدة' : 'لا توجد أصناف هنا'),
        for (final (i, x) in rows.indexed)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(children: [
                if (_view == 'top') SizedBox(width: 26, child: RawText('${i + 1}', style: context.txCard.copyWith(color: p.gold))),
                NetworkPhoto(url: '${x['imageUrl'] ?? ''}', width: 48, height: 48, borderRadius: BorderRadius.circular(12)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    RawText('${x['title']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txStrong),
                    const SizedBox(height: 4),
                    Wrap(spacing: 6, runSpacing: 4, children: [
                      TagChip('المباع: ${_i(x['sold'])}', color: p.primary),
                      if (_i(x['sold']) > 0) TagChip('الإجمالي: ${formatSar(_d(x['soldTotal']))}', color: p.primary),
                      x['stock'] == null ? TagChip('بلا حد للكمية', color: p.muted) : TagChip('المتبقي: ${_i(x['stock'])}', color: isLow(x) ? p.danger : p.muted),
                      if (x['cost'] != null) TagChip('التكلفة: ${formatSar(_d(x['cost']))}', color: p.muted),
                      if (x['profit'] != null) TagChip('الربح: ${formatSar(_d(x['profit']))}', color: _d(x['profit']) < 0 ? p.danger : p.success),
                    ]),
                  ]),
                ),
              ]),
            ),
          ),
        if (sales.isNotEmpty) const SectionTitle('آخر عمليات البيع الفوري'),
        for (final s in sales)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    RawText([for (final i in _maps(s['items'])) '${i['title']} ×${i['qty']}'].join('، '), maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txStrong),
                    RawText([_when(s['at']), _map(s['by'])['name'], s['paymentLabel'], s['customerName']].where((x) => '${x ?? ''}'.isNotEmpty).join(' • '), style: context.txSub),
                    if (s['credit'] == true) ...[const SizedBox(height: 4), TagChip('على الحساب', color: p.gold)],
                  ]),
                ),
                const SizedBox(width: 8),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  RawText(formatSar(_d(s['total'])), style: context.txStrong.copyWith(color: p.primary)),
                  if (s['status'] == 'returned')
                    TagChip('مرتجع', color: p.danger)
                  else
                    TextButton(onPressed: () => _undo(s), style: TextButton.styleFrom(visualDensity: VisualDensity.compact, foregroundColor: p.danger), child: const Text('إرجاع')),
                ]),
              ]),
            ),
          ),
      ]),
    );
  }
}

typedef _Line = ({ListingItem item, List<MenuOption> options, int qty});

/// بيع فوري لعميل داخل المتجر: يختار الأصناف ثم يؤكد الدفع أو يسجله على الحساب.
class InstantSalePage extends StatefulWidget {
  final StoreManager m;
  const InstantSalePage({super.key, required this.m});

  @override
  State<InstantSalePage> createState() => _InstantSalePageState();
}

class _InstantSalePageState extends State<InstantSalePage> {
  final _find = TextEditingController();
  List<_Line> _lines = [];
  // يبقى نفسه عند إعادة الإرسال بعد انقطاع، فلا يُسجل البيع مرتين.
  String _id = _newId('sl');

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

  static double _price(_Line l) => _money(l.options.fold(l.item.displayPrice, (s, o) => s + o.price));
  double get _total => _money(_lines.fold(0.0, (s, l) => s + _price(l) * l.qty));
  int _qty(String id) => _lines.fold(0, (n, l) => l.item.id == id ? n + l.qty : n);
  static String _key(_Line l) => [l.item.id, ...[for (final o in l.options) o.id]..sort()].join('+');

  void _put(List<_Line> next) => setState(() {
        _lines = next;
        _id = _newId('sl');
      });

  Future<void> _add(ListingItem item) async {
    if (item.stock != null && _qty(item.id) >= item.stock!) return showAppSnack(context, item.soldOut ? 'نفدت كمية هذا الصنف' : 'المتبقي ${item.stock} فقط من هذا الصنف', error: true);
    final options = item.menu?.hasChoices == true ? await pickMenuOptions(context, item) : const <MenuOption>[];
    if (options == null || !mounted) return;
    final line = (item: item, options: options, qty: 1);
    final same = _lines.indexWhere((l) => _key(l) == _key(line));
    if (same < 0 && _lines.length >= 30) return showAppSnack(context, 'وصلت لأكبر عدد من الأصناف في عملية واحدة', error: true);
    _put(same < 0 ? [..._lines, line] : [for (final (i, l) in _lines.indexed) i == same ? (item: l.item, options: l.options, qty: l.qty + 1) : l]);
  }

  void _drop(ListingItem item) {
    final i = _lines.lastIndexWhere((l) => l.item.id == item.id);
    if (i < 0) return;
    final l = _lines[i];
    _put([for (final (n, x) in _lines.indexed) if (n != i) x else if (l.qty > 1) (item: l.item, options: l.options, qty: l.qty - 1)]);
  }

  Future<void> _pay() async {
    final ok = await showUiaSheet<bool>(
      context,
      builder: (_) => _PaySheet(
        m: widget.m,
        total: _total,
        send: (body) async => widget.m.st.api.post('${widget.m.base}/sales', {
          'id': _id,
          'items': [for (final l in _lines) {'id': l.item.id, 'qty': l.qty, if (l.options.isNotEmpty) 'options': [for (final o in l.options) o.id]}],
          ...body,
        }),
      ),
    );
    if (ok == true && mounted) return Navigator.pop(context, true);
    if (mounted) await widget.m.load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.m,
        builder: (context, _) {
          final p = context.palette, q = _find.text.trim();
          final items = [
            for (final l in widget.m.data?.items ?? const <ListingItem>[])
              if (!l.isAuction && !l.isRental && (l.status == 'active' || l.status == 'paused') && (q.isEmpty || l.title.contains(q))) l,
          ];
          return Scaffold(
            appBar: AppBar(title: const Text('بيع فوري')),
            body: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: CompactSearch(controller: _find, hint: uiText('ابحث عن صنف')!, onSearch: () => setState(() {}), onChanged: (_) => setState(() {})),
              ),
              Expanded(
                child: items.isEmpty
                    ? const StateView.empty(Icons.inventory_2_rounded, 'لا توجد أصناف هنا')
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        itemCount: items.length,
                        itemBuilder: (context, i) {
                          final l = items[i];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Row(children: [
                                NetworkPhoto(url: l.primaryImage, width: 48, height: 48, borderRadius: BorderRadius.circular(12)),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    RawText(l.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txStrong),
                                    Wrap(spacing: 8, children: [
                                      RawText(formatSar(l.displayPrice), style: context.txSub.copyWith(color: p.primary, fontWeight: FontWeight.w800)),
                                      if (l.stock != null) Text('المتبقي: ${l.stock}', style: context.txSub.copyWith(color: l.soldOut ? p.danger : null)),
                                    ]),
                                  ]),
                                ),
                                const SizedBox(width: 8),
                                QtyStepper(qty: _qty(l.id), onAdd: () => _add(l), onRemove: () => _drop(l), addTip: 'إضافة إلى البيع'),
                              ]),
                            ),
                          );
                        },
                      ),
              ),
            ]),
            bottomNavigationBar: _lines.isEmpty
                ? null
                : SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: BusyButton(onPressed: _pay, icon: Icons.point_of_sale_rounded, label: 'متابعة • ${formatSar(_total)}'),
                    ),
                  ),
          );
        },
      );
}

class _PaySheet extends StatefulWidget {
  final StoreManager m;
  final double total;
  final Future<void> Function(Map<String, dynamic> body) send;
  const _PaySheet({required this.m, required this.total, required this.send});

  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  HarajState get st => widget.m.st;
  final _discount = TextEditingController(), _paid = TextEditingController(), _note = TextEditingController();
  final _who = GlobalKey<_DebtorFieldState>();
  late String _method = st.firstPay('orders');
  bool _credit = false;

  @override
  void dispose() {
    for (final c in [_discount, _paid, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  double get _total => _money(widget.total - (_num(_discount.text) ?? 0));

  @override
  Widget build(BuildContext context) {
    final d = widget.m.data;
    final canCredit = setting('store.debtsOn', true) && (d?.can('debts') ?? false);
    final paid = _credit ? _num(_paid.text) ?? 0 : _total;
    return SheetBody(title: 'إتمام البيع', children: [
      if (d?.can('prices') ?? false)
        TextField(
          controller: _discount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'خصم على الفاتورة (اختياري)'),
        ),
      if (canCredit)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _credit,
          onChanged: (v) => setState(() => _credit = v),
          title: const Text('على الحساب'),
          subtitle: const Text('يُسجل المتبقي ديناً على العميل'),
        ),
      if (_credit) ...[
        _DebtorField(key: _who, m: widget.m),
        const SizedBox(height: 12),
        TextField(
          controller: _paid,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'المدفوع الآن (اختياري)'),
        ),
      ],
      const SizedBox(height: 12),
      if (paid > 0) PayMethodTile(methods: st.payMethods('orders'), selected: _method, onPick: (id) => setState(() => _method = id)),
      const SizedBox(height: 10),
      TextField(controller: _note, maxLength: 200, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)', counterText: '')),
      const SizedBox(height: 12),
      Row(children: [Expanded(child: Text('المجموع', style: context.txStrong)), RawText(formatSar(_total), style: context.txTitle.copyWith(color: context.palette.primary))]),
      if (_credit) Row(children: [Expanded(child: Text('يبقى على العميل', style: context.txSub)), RawText(formatSar(_money(_total - paid)), style: context.txStrong.copyWith(color: context.palette.danger))]),
      const SizedBox(height: 12),
      SheetSubmit(
        label: 'تأكيد البيع',
        icon: Icons.check_rounded,
        onSubmit: () async {
          final discount = _discount.text.trim().isEmpty ? 0.0 : _num(_discount.text);
          if (discount == null || discount < 0 || discount >= widget.total) return uiText('الخصم يجب أن يكون أقل من المجموع');
          final paid = _paid.text.trim().isEmpty ? 0.0 : _num(_paid.text);
          if (_credit && (paid == null || paid < 0 || paid >= _total)) return uiText('المدفوع الآن يجب أن يكون أقل من المجموع');
          final problem = _credit ? _who.currentState?.problem : null;
          if (problem != null) return uiText(problem);
          await widget.send({
            'total': _total,
            if (discount > 0) 'discount': discount,
            if (_credit) ...{'credit': true, 'paid': paid, 'customer': _who.currentState!.value},
            'paymentMethod': _method,
            'note': _note.text.trim(),
          });
          return null;
        },
      ),
    ]);
  }
}

/// اختيار عميل من دفتر المديونيات، أو إضافة عميل جديد باسمه ورقمه.
class _DebtorField extends StatefulWidget {
  final StoreManager m;
  const _DebtorField({super.key, required this.m});

  @override
  State<_DebtorField> createState() => _DebtorFieldState();
}

class _DebtorFieldState extends State<_DebtorField> {
  final _name = TextEditingController(), _phone = TextEditingController();
  List<Map<String, dynamic>> _all = const [];
  String _id = '';

  @override
  void initState() {
    super.initState();
    // تعذر تحميل القائمة لا يمنع كتابة عميل جديد، والخادم يجمع الرقم نفسه في حساب واحد.
    widget.m.st.api.get('${widget.m.base}/debts').then((d) {
      if (mounted) setState(() => _all = _maps(d['customers']));
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  String? get problem => _id.isEmpty && _name.text.trim().length < 2 ? 'اكتب اسم العميل' : null;
  Map<String, dynamic> get value => _id.isNotEmpty ? {'id': _id} : {'name': _name.text.trim(), 'phone': normalizeDigits(_phone.text).trim()};

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_all.isNotEmpty) ...[
          DropdownButtonFormField<String>(
            initialValue: _id,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'العميل'),
            items: [
              const DropdownMenuItem(value: '', child: Text('عميل جديد')),
              for (final c in _all) DropdownMenuItem(value: '${c['id']}', child: RawText('${c['name']}', maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => _id = v ?? ''),
          ),
          const SizedBox(height: 10),
        ],
        if (_id.isEmpty) ...[
          TextField(controller: _name, maxLength: 60, decoration: const InputDecoration(labelText: 'اسم العميل', counterText: '')),
          const SizedBox(height: 10),
          TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الجوال (اختياري)')),
        ],
      ]);
}

/// دفتر المديونيات: ما على كل عميل، وتسجيل دين أو دفعة، وحركات حسابه.
class StoreDebtsTab extends StatefulWidget {
  final StoreManager m;
  final StoreData store;
  const StoreDebtsTab({super.key, required this.m, required this.store});

  @override
  State<StoreDebtsTab> createState() => _StoreDebtsTabState();
}

class _StoreDebtsTabState extends State<StoreDebtsTab> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _open = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await widget.m.st.api.get('${widget.m.base}/debts');
      if (mounted) setState(() => (_data = d, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _entry(String type, [Map<String, dynamic>? customer]) async {
    final ok = await showUiaSheet<bool>(context, builder: (_) => _DebtSheet(m: widget.m, type: type, customer: customer));
    if (ok != true || !mounted) return;
    showAppSnack(context, type == 'debt' ? 'سُجل الدين' : 'سُجلت الدفعة');
    await _load();
  }

  Future<void> _remove(Map<String, dynamic> c) async {
    if (!await confirmAction(context, title: 'حذف العميل', body: 'يُحذف من دفتر المديونيات مع كل حركات حسابه.', ok: 'حذف', danger: true) || !mounted) return;
    if (await tryServer(context, () => widget.m.st.api.delete('${widget.m.base}/debts/${Uri.encodeComponent('${c['id']}')}'), done: 'حُذف العميل')) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = _data, p = context.palette;
    if (d == null) return _error == null ? const StateView.loading() : StateView.error(_error!, _load);
    final all = _maps(d['customers']);
    final shown = [for (final c in all) if (!_open || _d(c['balance']) != 0) c];
    return AppRefresh(
      onRefresh: _load,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
        _Stats([
          ('مجموع المديونيات', formatSar(_d(d['total'])), p.danger),
          ('عملاء عليهم دين', '${all.where((c) => _d(c['balance']) > 0).length}', null),
        ]),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: () => _entry('debt'), icon: const Icon(Icons.add_rounded), label: const Text('تسجيل دين')),
        const SizedBox(height: 12),
        PickRow(padding: EdgeInsets.zero, [
          PickChip.of(const Text('لم يُسدد'), selected: _open, onSelected: (_) => setState(() => _open = true)),
          PickChip.of(const Text('كل العملاء'), selected: !_open, onSelected: (_) => setState(() => _open = false)),
        ]),
        const SizedBox(height: 12),
        if (shown.isEmpty) const StateView.empty(Icons.menu_book_rounded, 'لا توجد مديونيات هنا'),
        for (final c in shown)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              title: RawText('${c['name']}', style: context.txStrong),
              subtitle: '${c['phone'] ?? ''}'.isEmpty ? null : Align(alignment: AlignmentDirectional.centerStart, child: RawText('${c['phone']}', textDirection: TextDirection.ltr, style: context.txSub)),
              trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                RawText(formatSar(_d(c['balance']).abs()), style: context.txStrong.copyWith(color: _d(c['balance']) > 0 ? p.danger : p.success)),
                if (_d(c['balance']) < 0) Text('رصيد له', style: context.txSub) else if (_d(c['balance']) == 0) Text('مسدد', style: context.txSub),
              ]),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              children: [
                Wrap(spacing: 8, runSpacing: 4, children: [
                  if (_d(c['balance']) > 0) FilledButton(onPressed: () => _entry('payment', c), child: const Text('تسجيل دفعة')),
                  OutlinedButton(onPressed: () => _entry('debt', c), child: const Text('دين جديد')),
                  if (widget.store.owner && _d(c['balance']) == 0) TextButton(onPressed: () => _remove(c), style: TextButton.styleFrom(foregroundColor: p.danger), child: const Text('حذف')),
                ]),
                for (final e in _maps(c['entries']))
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(switch (e['type']) { 'payment' => 'دفعة', 'return' => 'إرجاع بيع', _ => '${e['saleId'] ?? ''}'.isEmpty ? 'دين' : 'بيع على الحساب' }, style: context.txBody),
                          RawText([_when(e['at']), _map(e['by'])['name'], e['note']].where((x) => '${x ?? ''}'.isNotEmpty).join(' • '), style: context.txSub),
                        ]),
                      ),
                      RawText('${e['type'] == 'debt' ? '+' : '-'} ${formatSar(_d(e['amount']))}', style: context.txStrong.copyWith(color: e['type'] == 'debt' ? p.danger : p.success)),
                    ]),
                  ),
              ],
            ),
          ),
      ]),
    );
  }
}

class _DebtSheet extends StatefulWidget {
  final StoreManager m;
  final String type;
  final Map<String, dynamic>? customer;
  const _DebtSheet({required this.m, required this.type, this.customer});

  @override
  State<_DebtSheet> createState() => _DebtSheetState();
}

class _DebtSheetState extends State<_DebtSheet> {
  late final _amount = TextEditingController(text: widget.type == 'payment' ? _plain(widget.customer?['balance'] as num?) : '');
  final _note = TextEditingController();
  final _who = GlobalKey<_DebtorFieldState>();
  final _id = _newId('de');

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.customer;
    return SheetBody(title: widget.type == 'payment' ? 'تسجيل دفعة' : 'تسجيل دين', children: [
      if (c != null) RawText('${c['name']}', style: context.txStrong) else _DebtorField(key: _who, m: widget.m),
      const SizedBox(height: 12),
      TextField(controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'المبلغ (ر.س)')),
      const SizedBox(height: 10),
      TextField(controller: _note, maxLength: 120, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)', counterText: '')),
      const SizedBox(height: 12),
      SheetSubmit(
        label: 'حفظ',
        icon: Icons.check_rounded,
        onSubmit: () async {
          final amount = _num(_amount.text);
          if (amount == null || amount <= 0) return uiText('اكتب مبلغاً صحيحاً');
          final problem = c == null ? _who.currentState?.problem : null;
          if (problem != null) return uiText(problem);
          await widget.m.st.api.post('${widget.m.base}/debts', {
            'type': widget.type,
            'amount': amount,
            'entryId': _id,
            'note': _note.text.trim(),
            'customer': c != null ? {'id': c['id']} : _who.currentState!.value,
          });
          return null;
        },
      ),
    ]);
  }
}
