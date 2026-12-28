import 'dart:ui' as ui;

import '../../core/api_client.dart' show friendlyError;
import '../../core/ui_text.dart';
import '../../main.dart';
import '../shared/uia_widgets.dart';
import 'invoice_pdf.dart';
import 'store_books.dart' show StatBoxes;

double _d(Object? v) => v is num ? v.toDouble() : 0;
List<Map<String, dynamic>> _maps(Object? v) => [if (v is List) for (final x in v) if (x is Map) Map<String, dynamic>.from(x)];

/// التقارير المالية: بيع وشراء وأصناف وديون لمدة يختارها صاحب الحساب، مع فواتيرها.
class FinancePage extends StatefulWidget {
  final HarajState st;

  /// `/api/me` لحساب المستخدم كله، أو مسار متجر لموظفيه.
  final String base;
  const FinancePage(this.st, {super.key, this.base = '/api/me'});

  @override
  State<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends State<FinancePage> {
  Map<String, dynamic>? _data;
  String? _error;
  int _days = 30;
  DateTimeRange? _range;
  String _part = 'sold';
  bool _busy = false;
  int _turn = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  (DateTime?, DateTime?) get _span {
    final now = DateTime.now(), today = DateTime(now.year, now.month, now.day);
    if (_range case final r?) return (r.start, DateTime(r.end.year, r.end.month, r.end.day + 1));
    return (_days == 0 ? null : DateTime(today.year, today.month, today.day - _days + 1), null);
  }

  String get _period {
    if (_range case final r?) return '${paperDate(r.start.toIso8601String(), time: false)} - ${paperDate(r.end.toIso8601String(), time: false)}';
    return uiText(switch (_days) { 1 => 'اليوم', 7 => '7 أيام', 30 => '30 يوماً', 365 => 'سنة', _ => 'كل المدة' })!;
  }

  Future<void> _load() async {
    final turn = ++_turn;
    final (from, to) = _span;
    final q = [if (from != null) 'from=${Uri.encodeComponent(from.toUtc().toIso8601String())}', if (to != null) 'to=${Uri.encodeComponent(to.toUtc().toIso8601String())}'].join('&');
    try {
      final d = await widget.st.api.get('${widget.base}/finance${q.isEmpty ? '' : '?$q'}');
      if (mounted && turn == _turn) setState(() => (_data = d, _error = null));
    } catch (e) {
      if (mounted && turn == _turn) setState(() => (_data = null, _error = friendlyError(e)));
    }
  }

  void _pick(int days) {
    setState(() => (_days = days, _range = null, _data = null));
    _load();
  }

  Future<void> _dates() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(context: context, firstDate: DateTime(2024), lastDate: now, initialDateRange: _range);
    if (r == null || !mounted) return;
    setState(() => (_range = r, _data = null));
    await _load();
  }

  Future<void> _share() async {
    final d = _data;
    if (d == null || _busy) return;
    setState(() => _busy = true);
    try {
      await sharePdf(context, () => drawReport(d, _period), 'report-${paperDate(DateTime.now().toIso8601String(), time: false).replaceAll('/', '-')}', '${uiText('تقرير مالي')}: ${d['name'] ?? ''} • $_period');
    } catch (_) {
      if (mounted) showAppSnack(context, 'تعذر تجهيز ملف PDF', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      appBar: AppBar(title: const Text('التقارير المالية'), actions: [
        IconButton(tooltip: 'مشاركة التقرير PDF', onPressed: d == null || _busy ? null : _share, icon: _busy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.picture_as_pdf_rounded)),
      ]),
      body: AppRefresh(
        onRefresh: _load,
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
          PickRow(padding: EdgeInsets.zero, [
            for (final (n, t) in const [(1, 'اليوم'), (7, '7 أيام'), (30, '30 يوماً'), (365, 'سنة'), (0, 'الكل')]) PickChip.of(Text(t), selected: _range == null && _days == n, onSelected: (_) => _pick(n)),
            PickChip.of(const Text('تحديد التاريخ'), selected: _range != null, onSelected: (_) => _dates()),
          ]),
          if (_range != null) Padding(padding: const EdgeInsets.only(top: 6), child: RawText(_period, style: context.txSub)),
          const SizedBox(height: 12),
          if (d == null) _error == null ? const Padding(padding: EdgeInsets.all(40), child: StateView.loading()) : StateView.error(_error!, _load) else ..._body(context, d),
        ]),
      ),
    );
  }

  List<Widget> _body(BuildContext context, Map<String, dynamic> d) {
    final p = context.palette;
    final s = d['summary'] is Map ? Map<String, dynamic>.from(d['summary'] as Map) : const <String, dynamic>{};
    final shop = widget.base != '/api/me';
    final rows = _maps(d[_part]);
    return [
      StatBoxes([
        ('المبيعات', formatSar(_d(s['sales'])), p.primary),
        if (!shop) ('المشتريات', formatSar(_d(s['purchases'])), null),
        ('المقبوض', formatSar(_d(s['received'])), p.success),
        if (!shop) ('المدفوع', formatSar(_d(s['spent'])), null),
        ('لي على غيري', formatSar(_d(s['owedToMe'])), null),
        if (!shop) ('عليّ لغيري', formatSar(_d(s['iOwe'])), _d(s['iOwe']) > 0 ? p.danger : null),
      ]),
      const SizedBox(height: 12),
      PickRow(padding: EdgeInsets.zero, [
        for (final (id, t) in [('sold', 'فواتير البيع'), if (!shop) ('bought', 'فواتير الشراء'), ('items', 'الأصناف المباعة'), ('debts', 'حركات الديون')])
          PickChip.of(Text(t), selected: _part == id, onSelected: (_) => setState(() => _part = id)),
      ]),
      const SizedBox(height: 12),
      if (rows.isEmpty) const StateView.empty(Icons.receipt_long_rounded, 'لا شيء في هذه المدة'),
      for (final x in rows)
        switch (_part) {
          'items' => _row(context, '${x['title']}', [TagChip('المباع: ${x['qty']}', color: p.primary)], formatSar(_d(x['total']))),
          'debts' => _row(
              context,
              '${x['name']}',
              [
                TagChip(debtMove(x), color: x['side'] == 'mine' ? p.primary : p.danger),
                RawText(paperDate(x['at']), style: context.txSub),
                if ('${x['dueAt'] ?? ''}'.isNotEmpty) RawText('${uiText('موعد السداد')}: ${paperDate(x['dueAt'])}', style: context.txSub),
                if ('${x['paidAt'] ?? ''}'.isNotEmpty) RawText('${uiText('تاريخ السداد')}: ${paperDate(x['paidAt'])}', style: context.txSub),
              ],
              formatSar(_d(x['amount'])),
              no: '${x['invoiceNo'] ?? ''}'),
          _ => _row(
              context,
              '${x[_part == 'sold' ? 'buyerName' : 'sellerName'] ?? ''}'.isEmpty ? uiText('عميل نقدي')! : '${x[_part == 'sold' ? 'buyerName' : 'sellerName']}',
              [
                RawText('${x['id']}', textDirection: TextDirection.ltr, style: context.txSub),
                RawText(paperDate(x['at']), style: context.txSub),
                RawText([for (final i in _maps(x['items'])) '${i['title']} ×${i['qty']}'].join('، '), maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txSub),
                InvoiceChip(x),
              ],
              formatSar(_d(x['total']) + (_part == 'sold' ? 0 : _d(x['delivery']))),
              no: '${x['id']}'),
        },
    ];
  }

  Widget _row(BuildContext context, String title, List<Widget> under, String amount, {String no = ''}) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: no.isEmpty ? null : () => openInvoice(context, widget.st, no),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [RawText(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txStrong), const SizedBox(height: 4), Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: under)])),
              const SizedBox(width: 8),
              RawText(amount, style: context.txStrong.copyWith(color: context.palette.primary)),
            ]),
          ),
        ),
      );
}

/// حالة سداد الفاتورة.
class InvoiceChip extends StatelessWidget {
  final Map<String, dynamic> x;
  const InvoiceChip(this.x, {super.key});

  @override
  Widget build(BuildContext context) => TagChip(invoiceStatus(x), raw: true, color: x['status'] == 'returned' || _d(x['left']) > 0 ? context.palette.danger : context.palette.success);
}

Future<void> openInvoice(BuildContext context, HarajState st, String no) => Navigator.push(context, stateRoute(st, () => InvoicePage(st, no: no)));

/// الفاتورة كما تخرج في ملف PDF، مع مشاركتها وطباعتها. [no] رقم الفاتورة أو رقم طلب سلة مكتمل.
class InvoicePage extends StatefulWidget {
  final HarajState st;
  final String no;
  const InvoicePage(this.st, {super.key, required this.no});

  @override
  State<InvoicePage> createState() => _InvoicePageState();
}

class _InvoicePageState extends State<InvoicePage> {
  Map<String, dynamic>? _x;
  List<ui.Image> _pages = const [];
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final p in _pages) {
      p.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await widget.st.api.get('/api/invoices/${Uri.encodeComponent(widget.no)}');
      final x = Map<String, dynamic>.from(d['invoice'] as Map);
      final pages = await drawInvoice(x);
      if (!mounted) {
        for (final p in pages) {
          p.dispose();
        }
        return;
      }
      setState(() => (_x = x, _pages = pages));
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _run(Future<void> Function(Map<String, dynamic> x) action) async {
    final x = _x;
    if (x == null || _busy) return;
    setState(() => _busy = true);
    try {
      await action(x);
    } catch (_) {
      if (mounted) showAppSnack(context, 'تعذر تجهيز ملف PDF', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = _x;
    return Scaffold(
      appBar: AppBar(title: const Text('الفاتورة')),
      body: x == null
          ? _error == null
              ? const StateView.loading()
              : StateView.error(_error!, _load)
          : ListView(padding: const EdgeInsets.all(16), children: [
              for (final p in _pages)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: DecoratedBox(
                    decoration: BoxDecoration(boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 12)]),
                    child: AspectRatio(aspectRatio: PaperSheet.w / PaperSheet.h, child: RawImage(image: p, fit: BoxFit.fill, filterQuality: FilterQuality.medium)),
                  ),
                ),
            ]),
      bottomNavigationBar: x == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _busy ? null : () => _run((x) => sharePdf(context, () => drawInvoice(x), '${x['id']}', '${uiText('فاتورة بيع')} ${x['id']}\n${x['sellerName']} • ${formatSar(_d(x['total']) + _d(x['delivery']))}')),
                      icon: const Icon(Icons.share_rounded),
                      label: const Text('مشاركة PDF عبر واتساب'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(tooltip: 'طباعة', onPressed: _busy ? null : () => _run((x) => printPdf(() => drawInvoice(x), '${x['id']}')), icon: const Icon(Icons.print_rounded)),
                ]),
              ),
            ),
    );
  }
}
