import '../../core/ui_text.dart';
import '../../main.dart';
import '../menu.dart' show tryServer;
import '../shared/uia_widgets.dart';
import 'store_manager.dart';

String _day(DateTime d) => '${d.year}/${d.month}/${d.day}';
DateTime? _time(Object? v) => DateTime.tryParse('${v ?? ''}')?.toLocal();

/// موعد انتهاء العرض: نهاية يوم تختاره، أو بلا موعد.
class UntilField extends StatelessWidget {
  final DateTime? value;
  final ValueChanged<DateTime?>? onChanged;
  const UntilField({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.event_rounded),
        title: Text(value == null ? 'العرض بلا موعد انتهاء' : 'ينتهي العرض بنهاية يوم ${_day(value!)}'),
        subtitle: const Text('اضغط لاختيار اليوم'),
        trailing: value == null || onChanged == null ? null : IconButton(tooltip: 'بلا موعد', onPressed: () => onChanged!(null), icon: const Icon(Icons.close_rounded)),
        onTap: onChanged == null
            ? null
            : () async {
                final now = DateTime.now();
                final d = await showDatePicker(context: context, initialDate: value ?? now, firstDate: now, lastDate: now.add(const Duration(days: 365)));
                if (d != null) onChanged!(DateTime(d.year, d.month, d.day, 23, 59));
              },
      );
}

/// كمية الصنف وسعر عرضه، لنموذج الإضافة والتعديل.
class StockSaleFields extends StatefulWidget {
  final Map<String, dynamic>? raw;
  final int? stock;
  final bool items, prices;
  const StockSaleFields({super.key, this.raw, this.stock, this.items = true, this.prices = true});

  @override
  State<StockSaleFields> createState() => StockSaleFieldsState();
}

class StockSaleFieldsState extends State<StockSaleFields> {
  late final _stock = TextEditingController(text: '${widget.stock ?? ''}');
  late final _sale = TextEditingController(text: _plain(widget.raw?['price']));
  late DateTime? _until = _time(widget.raw?['until']);

  static String _plain(Object? v) => v is num ? (v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v') : '';
  static double? _number(String s) => double.tryParse(normalizeDigits(s).replaceAll(',', '').trim());

  bool get _stockOn => setting('store.stockOn', true) && widget.items;
  bool get _saleOn => setting('store.salesOn', true) && widget.prices;

  @override
  void dispose() {
    _stock.dispose();
    _sale.dispose();
    super.dispose();
  }

  void clear() {
    _stock.clear();
    _sale.clear();
    setState(() => _until = null);
  }

  String? validate(double price) {
    final stock = normalizeDigits(_stock.text).trim(), sale = _sale.text.trim();
    if (_stockOn && stock.isEmpty && setting('store.stockRequired', false)) return 'اكتب الكمية المتوفرة من الصنف';
    if (_stockOn && stock.isNotEmpty && int.tryParse(stock) == null) return 'الكمية المتوفرة رقم صحيح';
    if (_saleOn && sale.isNotEmpty) {
      final v = _number(sale);
      if (v == null || v <= 0 || v >= price) return 'سعر العرض يجب أن يكون أقل من السعر الأصلي';
    }
    return null;
  }

  /// ما تغيّر فقط، بصيغة الخادم.
  Map<String, dynamic> get changes {
    final stock = int.tryParse(normalizeDigits(_stock.text).trim());
    final sale = _number(_sale.text);
    final until = sale == null ? null : _until;
    return {
      if (_stockOn && stock != widget.stock) 'stock': stock,
      if (_saleOn && (sale != (widget.raw?['price'] as num?)?.toDouble() || until != _time(widget.raw?['until'])))
        'sale': sale == null ? null : {'price': sale, if (until != null) 'until': until.toUtc().toIso8601String()},
    };
  }

  @override
  Widget build(BuildContext context) {
    if (!_stockOn && !_saleOn) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_stockOn)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: TextField(
            controller: _stock,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'الكمية المتوفرة',
              helperText: setting('store.stockRequired', false) ? 'تنقص مع كل طلب، ويتوقف البيع عند الصفر' : 'اتركها فارغة إن كانت بلا حد. تنقص مع كل طلب',
              helperMaxLines: 2,
              prefixIcon: const Icon(Icons.inventory_2_rounded),
            ),
          ),
        ),
      if (_saleOn) ...[
        const SizedBox(height: 12),
        TextField(
          controller: _sale,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'سعر العرض (اختياري)', helperText: 'يظهر السعر الأصلي مشطوباً بجانبه', helperMaxLines: 2, prefixIcon: Icon(Icons.percent_rounded)),
        ),
        if (_sale.text.trim().isNotEmpty) UntilField(value: _until, onChanged: (v) => setState(() => _until = v)),
      ],
    ]);
  }
}

typedef _Day = ({TimeOfDay from, TimeOfDay to});

/// استقبال الطلبات وساعات العمل وخصم المتجر، كلٌ حسب صلاحية من يفتحها.
class StoreHoursTab extends StatefulWidget {
  final StoreManager m;
  final StoreData store;
  const StoreHoursTab({super.key, required this.m, required this.store});

  @override
  State<StoreHoursTab> createState() => _StoreHoursTabState();
}

class _StoreHoursTabState extends State<StoreHoursTab> {
  static const _names = ['الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت'];
  late List<_Day?>? _hours = _read(widget.store.raw['hours']);
  late final _percent = TextEditingController(text: '${_sale?['percent'] ?? ''}');
  late DateTime? _until = _time(_sale?['until']);
  String? _busy;

  Map? get _sale => widget.store.raw['sale'] is Map ? widget.store.raw['sale'] as Map : null;
  bool get _closed => widget.store.raw['closed'] == true;

  @override
  void dispose() {
    _percent.dispose();
    super.dispose();
  }

  static TimeOfDay _t(Object? v) {
    final x = '$v'.split(':');
    return TimeOfDay(hour: int.tryParse(x.first) ?? 0, minute: int.tryParse(x.last) ?? 0);
  }

  static List<_Day?>? _read(Object? raw) => raw is List && raw.length == 7 ? [for (final d in raw) d is Map ? (from: _t(d['from']), to: _t(d['to'])) : null] : null;
  static String _hm(TimeOfDay t) => '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}';

  Future<void> _save(String key, Map<String, dynamic> body, String done) async {
    if (_busy != null) return;
    setState(() => _busy = key);
    await tryServer(context, () => widget.m.saveShop(body), done: done);
    if (mounted) setState(() => _busy = null);
  }

  Future<void> _pick(int i, bool from) async {
    final d = _hours![i]!;
    final t = await showTimePicker(context: context, initialTime: from ? d.from : d.to, helpText: uiText(from ? 'وقت الفتح' : 'وقت الإغلاق'));
    if (t != null && mounted) setState(() => _hours![i] = from ? (from: t, to: d.to) : (from: d.from, to: t));
  }

  void _saveSale() {
    final text = normalizeDigits(_percent.text).trim();
    final max = setting('store.maxSale', 90);
    final n = int.tryParse(text);
    if (text.isNotEmpty && (n == null || n < 1 || n > max)) return showAppSnack(context, 'نسبة الخصم من 1 إلى $max', error: true);
    _save('sale', {'sale': n == null ? null : {'percent': n, if (_until != null) 'until': _until!.toUtc().toIso8601String()}}, n == null ? 'أُوقف خصم المتجر' : 'بدأ خصم المتجر على كل الأصناف');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = widget.store;
    final state = d.raw['state'] is Map ? d.raw['state'] as Map : const {};
    final open = state['open'] != false;
    final hours = _hours;
    Widget card(List<Widget> children) => Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
        );
    return AppRefresh(
      onRefresh: widget.m.load,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
        card([
          Row(children: [
            Icon(open ? Icons.storefront_rounded : Icons.block_rounded, color: open ? p.success : p.danger),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                open ? (state['until'] == null ? 'المتجر يستقبل الطلبات الآن' : 'المتجر مفتوح، ويغلق الساعة ${state['until']}') : '${state['text'] ?? uiText('المتجر مغلق الآن')}',
                style: context.txStrong.copyWith(color: open ? p.success : p.danger),
              ),
            ),
          ]),
          if (d.can('orders')) ...[
            const SizedBox(height: 10),
            BusyButton(
              busy: _busy == 'closed',
              color: _closed ? p.success : p.danger,
              icon: Icons.power_settings_new_rounded,
              label: _closed ? 'استئناف استقبال الطلبات' : 'إيقاف استقبال الطلبات مؤقتاً',
              onPressed: () => _save('closed', {'closed': !_closed}, _closed ? 'المتجر يستقبل الطلبات' : 'أُوقف استقبال الطلبات'),
            ),
          ],
        ]),
        if (d.owner && setting('cart.delivery', true))
          card([
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('توصيل الطلبات'),
              subtitle: Text(d.delivery ? 'يختار العميل التوصيل أو الاستلام من المتجر' : 'التوصيل متوقف، والعميل يستلم من المتجر'),
              value: d.delivery,
              onChanged: _busy == null ? (on) => _save('delivery', {'delivery': on}, on ? 'عاد التوصيل في متجرك' : 'أُوقف التوصيل في متجرك') : null,
            ),
          ]),
        if (d.owner && setting('store.hoursOn', true))
          card([
            Text('ساعات العمل', style: context.txCard),
            Text('بتوقيت دولة حسابك. الإغلاق بعد منتصف الليل يُحسب لليوم نفسه.', style: context.txSub),
            if (!setting('store.hoursRequired', false) || hours == null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('تحديد ساعات العمل'),
                subtitle: Text(hours == null ? 'المتجر مفتوح طوال الوقت' : 'خارج هذه الساعات لا تصلك طلبات'),
                value: hours != null,
                onChanged: (on) => setState(() => _hours = on ? List.generate(7, (_) => (from: const TimeOfDay(hour: 9, minute: 0), to: const TimeOfDay(hour: 23, minute: 0))) : null),
              ),
            if (hours != null)
              for (var i = 0; i < 7; i++)
                Row(children: [
                  Checkbox(
                    value: hours[i] != null,
                    onChanged: (on) => setState(() => hours[i] = on == true ? hours.whereType<_Day>().firstOrNull ?? (from: const TimeOfDay(hour: 9, minute: 0), to: const TimeOfDay(hour: 23, minute: 0)) : null),
                  ),
                  Expanded(
                    child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
                      Text(_names[i], style: context.txStrong),
                      if (hours[i] case final day?)
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          OutlinedButton(onPressed: () => _pick(i, true), child: RawText(_hm(day.from))),
                          const SizedBox(width: 6),
                          OutlinedButton(onPressed: () => _pick(i, false), child: RawText(_hm(day.to))),
                        ])
                      else
                        Text('مغلق', style: context.txSub),
                    ]),
                  ),
                ]),
            const SizedBox(height: 10),
            BusyButton(
              busy: _busy == 'hours',
              icon: Icons.check_rounded,
              label: 'حفظ ساعات العمل',
              onPressed: () => _save('hours', {'hours': hours == null ? null : [for (final x in hours) x == null ? null : {'from': _hm(x.from), 'to': _hm(x.to)}]}, 'حُفظت ساعات العمل'),
            ),
          ]),
        if (d.can('prices') && setting('store.salesOn', true))
          card([
            Text('خصم على كل المتجر', style: context.txCard),
            Text('يشمل كل صنف ليس له سعر عرض خاص.', style: context.txSub),
            const SizedBox(height: 10),
            TextField(controller: _percent, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'نسبة الخصم %', helperText: 'اتركها فارغة لإيقاف الخصم', prefixIcon: Icon(Icons.percent_rounded))),
            UntilField(value: _until, onChanged: (v) => setState(() => _until = v)),
            BusyButton(busy: _busy == 'sale', icon: Icons.check_rounded, label: 'حفظ الخصم', onPressed: _saveSale),
          ]),
      ]),
    );
  }
}
