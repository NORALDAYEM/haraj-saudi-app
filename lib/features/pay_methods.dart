import 'package:flutter/services.dart';

import '../core/custom_content.dart';
import '../core/ui_text.dart';
import '../main.dart';
import 'requests_pages.dart' show ensureSignedIn;
import 'shared/uia_widgets.dart';
import 'support_page.dart';
import 'ui_kit.dart';

/// طريقة الدفع كما سُجلت مع الطلب. الطلبات القديمة كلها نقداً.
String payLabelOf(Map j) => '${j['paymentLabel'] ?? ''}'.isEmpty ? uiText('نقداً')! : '${j['paymentLabel']}';

IconData _payIcon(String kind) => switch (kind) { 'cash' => Icons.payments_rounded, 'paypal' => Icons.credit_card_rounded, 'support' => Icons.support_agent_rounded, _ => Icons.account_balance_rounded };

Widget _mark(BuildContext context, PaymentMethod m, {double size = 30}) => m.imageUrl.isNotEmpty
    ? NetworkPhoto(url: m.imageUrl, width: size, height: size, fit: BoxFit.contain, borderRadius: BorderRadius.circular(8))
    : Icon(_payIcon(m.kind), size: size * 0.85, color: m.color ?? context.palette.primary);

/// نافذة اختيار طريقة الدفع. تعيد المعرّف، أو null إن أُغلقت.
Future<String?> pickPayMethod(BuildContext context, List<PaymentMethod> methods, String selected) => showUiaSheet<String>(
      context,
      builder: (ctx) => SheetBody(title: 'طريقة الدفع', children: [
        for (final m in methods)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: _mark(ctx, m),
              title: RawText(m.label, style: ctx.txStrong),
              subtitle: m.note.isEmpty ? null : RawText(m.note, style: ctx.txSub),
              trailing: Icon(m.id == selected ? Icons.check_circle_rounded : Icons.circle_outlined, color: m.id == selected ? ctx.palette.primary : ctx.palette.muted),
              onTap: () => Navigator.pop(ctx, m.id),
            ),
          ),
      ]),
    );

/// سطر طريقة الدفع في نموذج الطلب. طريقة واحدة تُعرض بلا اختيار.
class PayMethodTile extends StatelessWidget {
  final List<PaymentMethod> methods;
  final String selected;
  final ValueChanged<String>? onPick;
  const PayMethodTile({super.key, required this.methods, required this.selected, this.onPick});

  @override
  Widget build(BuildContext context) {
    final m = methods.where((x) => x.id == selected).firstOrNull ?? methods.firstOrNull;
    if (m == null) return const InfoNote(Icons.money_off_rounded, 'لا توجد طريقة دفع مفعّلة لهذه الخدمة الآن.');
    final choose = methods.length > 1 && onPick != null;
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: _mark(context, m),
        title: Text('طريقة الدفع'),
        subtitle: RawText(m.note.isEmpty ? m.label : '${m.label} • ${m.note}', maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: choose ? const Icon(Icons.expand_more_rounded) : null,
        onTap: !choose
            ? null
            : () async {
                final id = await pickPayMethod(context, methods, m.id);
                if (id != null) onPick!(id);
              },
      ),
    );
  }
}

/// الشحن عبر الدعم الفني: يختار العدد، ثم تكتمل العملية في محادثته مع المشرف.
class SupportTopUpCard extends StatelessWidget {
  final HarajState st;
  final PaymentMethod method;
  const SupportTopUpCard(this.st, this.method, {super.key});

  Future<void> _open(BuildContext context) async {
    if (!await ensureSignedIn(context, st) || !context.mounted) return;
    final sent = await showUiaSheet<bool>(context, builder: (_) => _SupportTopUpSheet(st: st, method: method));
    if (sent != true || !context.mounted) return;
    await Navigator.push(context, stateRoute(st, () => SupportChatPage(st, refKind: 'coins', refId: 'topup', title: uiText('شحن العملات')!)));
    // أُضيفت العملات أثناء المحادثة، فيظهر الرصيد الجديد عند الرجوع.
    try {
      await st.refreshWallet();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: _mark(context, method),
          title: RawText(method.label, style: context.txStrong),
          subtitle: method.note.isEmpty ? null : RawText(method.note, style: context.txSub),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => _open(context),
        ),
      );
}

class _SupportTopUpSheet extends StatefulWidget {
  final HarajState st;
  final PaymentMethod method;
  const _SupportTopUpSheet({required this.st, required this.method});

  @override
  State<_SupportTopUpSheet> createState() => _SupportTopUpSheetState();
}

class _SupportTopUpSheetState extends State<_SupportTopUpSheet> {
  HarajState get st => widget.st;
  final _own = TextEditingController();
  late int _coins = st.packages.firstOrNull?.coins ?? 0;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  bool get _custom => _own.text.trim().isNotEmpty;
  int get _count => _custom ? int.tryParse(normalizeDigits(_own.text).trim()) ?? 0 : _coins;
  double get _price => _custom ? _count * st.coinPriceSar : st.packages.where((x) => x.coins == _coins).firstOrNull?.priceSar.toDouble() ?? 0;
  bool get _ready => _custom ? _count >= st.customMinCoins && _count <= st.customMaxCoins : _coins > 0;

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await st.requestSupportTopUp(_count, custom: _custom);
      if (mounted) Navigator.pop(context, true);
      return;
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => SheetBody(children: [
        RawText(widget.method.label, style: context.txTitle),
        const SizedBox(height: 6),
        Text('اختر عدد العملات، ثم تفتح لك محادثة مع الدعم. تُضاف العملات بعد تأكيد استلام المبلغ.', style: context.txSub),
        const SizedBox(height: 12),
        PickRow([
          for (final x in st.packages)
            PickChip(
              label: '${x.coins} عملة',
              selected: !_custom && _coins == x.coins,
              onSelected: (_) => setState(() {
                _own.clear();
                _coins = x.coins;
              }),
            ),
        ], padding: EdgeInsets.zero),
        if (st.customCoinsEnabled) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _own,
            keyboardType: TextInputType.number,
            maxLength: 6,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: uiText('أو اكتب العدد'), hintText: 'من ${st.customMinCoins} إلى ${st.customMaxCoins}', counterText: ''),
          ),
        ],
        const SizedBox(height: 10),
        Text('السعر: ${formatSar(_price)}', style: context.txStrong),
        if (_error != null) ...[const SizedBox(height: 10), InfoNote(Icons.error_outline_rounded, _error!, color: context.palette.danger)],
        const SizedBox(height: 14),
        BusyButton(onPressed: _ready ? _send : null, busy: _busy, icon: Icons.support_agent_rounded, label: 'متابعة مع الدعم'),
      ]);
}

/// شحن العملات بتحويل بنكي أو محفظة محلية: تُضاف العملات بعد أن تراجع الإدارة الإيصال.
class TransferTopUpSection extends StatefulWidget {
  final HarajState st;
  const TransferTopUpSection(this.st, {super.key});

  @override
  State<TransferTopUpSection> createState() => _TransferTopUpSectionState();
}

class _TransferTopUpSectionState extends State<TransferTopUpSection> {
  HarajState get st => widget.st;
  List<Map<String, dynamic>> _methods = const [], _topups = const [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  static List<Map<String, dynamic>> _maps(Object? v) => [if (v is List) for (final x in v) if (x is Map) Map<String, dynamic>.from(x)];

  Future<void> _load() async {
    if (!st.canSyncWithServer) {
      setState(() => _loading = false);
      return;
    }
    try {
      final d = await st.api.get('/api/topups');
      if (!mounted) return;
      final before = _topups.where((t) => t['status'] == 'pending').length;
      setState(() {
        _methods = _maps(d['methods']);
        _topups = _maps(d['topups']);
        _error = null;
      });
      // قُبل طلب منذ آخر مرة، فيتحدث الرصيد معه.
      if (_topups.where((t) => t['status'] == 'pending').length < before) await st.refreshWallet();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _open(Map<String, dynamic> m) async {
    final sent = await showUiaSheet<bool>(context, builder: (_) => _TransferSheet(st: st, method: m));
    if (sent != true || !mounted) return;
    showAppSnack(context, 'وصل طلب الشحن للإدارة، وتُضاف العملات بعد مراجعة الإيصال');
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_loading) const LinearProgressIndicator(minHeight: 3),
      if (_error != null) InfoNote(Icons.wifi_off_rounded, _error!, color: p.danger, trailing: TextButton(onPressed: _load, child: const Text('إعادة المحاولة'))),
      if (!st.canSyncWithServer)
        Card(
          child: ListTile(
            leading: const Icon(Icons.login_rounded),
            title: const Text('سجّل الدخول لعرض حسابات التحويل'),
            onTap: () async {
              if (await ensureSignedIn(context, st) && mounted) await _load();
            },
          ),
        ),
      for (final m in _methods)
        if (PaymentMethod.from(m) case final view?)
          Card(
            child: ListTile(
              leading: _mark(context, view),
              title: RawText(view.label, style: context.txStrong),
              subtitle: Text('حوّل ثم أرفق الإيصال', style: context.txSub),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _open(m),
            ),
          ),
      for (final t in _topups.take(5))
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(
              switch (t['status']) { 'approved' => Icons.check_circle_rounded, 'rejected' => Icons.cancel_rounded, _ => Icons.hourglass_top_rounded },
              color: switch (t['status']) { 'approved' => p.success, 'rejected' => p.danger, _ => p.gold },
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${t['coins']} عملة • ${t['amount']} ${t['currency']}', style: context.txBody),
                Text(switch (t['status']) { 'approved' => 'أُضيفت العملات', 'rejected' => 'مرفوض', _ => 'بانتظار المراجعة' }, style: context.txSub),
                if ('${t['note'] ?? ''}'.isNotEmpty) RawText('${t['note']}', style: context.txSub),
              ]),
            ),
          ]),
        ),
    ]);
  }
}

class _TransferSheet extends StatefulWidget {
  final HarajState st;
  final Map<String, dynamic> method;
  const _TransferSheet({required this.st, required this.method});

  @override
  State<_TransferSheet> createState() => _TransferSheetState();
}

class _TransferSheetState extends State<_TransferSheet> {
  final _ref = TextEditingController();
  late final Map _prices = widget.method['prices'] is Map ? widget.method['prices'] as Map : const {};
  late String _coins = '${_prices.keys.firstOrNull ?? ''}';
  String _receipt = '';
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _ref.dispose();
    super.dispose();
  }

  Future<void> _attach() async {
    final bytes = await pickImageBytes(context, document: true);
    if (bytes == null || bytes.isEmpty || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final url = await widget.st.uploadImage(bytes, contentType: imageMimeOf(bytes), private: true);
      if (mounted) setState(() => _receipt = url);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _send() async {
    if (_ref.text.trim().length < 4) return setState(() => _error = 'اكتب رقم عملية التحويل كما يظهر في الإيصال.');
    if (_receipt.isEmpty) return setState(() => _error = 'أرفق صورة إيصال التحويل.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.st.api.post('/api/topups', {'methodId': widget.method['id'], 'coins': int.tryParse(_coins) ?? 0, 'reference': _ref.text.trim(), 'receiptUrl': _receipt});
      if (mounted) Navigator.pop(context, true);
      return;
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _line(String title, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: context.txSub),
              RawText(value, style: context.txStrong),
            ]),
          ),
          IconButton(
            tooltip: 'نسخ',
            icon: const Icon(Icons.copy_rounded, size: 20),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: value));
              if (mounted) showAppSnack(context, 'تم النسخ');
            },
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final m = widget.method;
    final currency = '${m['currency'] ?? ''}';
    return SheetBody(children: [
      RawText('${m['label']}', style: context.txTitle),
      const SizedBox(height: 8),
      PickRow([
        for (final e in _prices.entries) PickChip(label: '${e.key} عملة', selected: _coins == '${e.key}', onSelected: (_) => setState(() => _coins = '${e.key}')),
      ], padding: EdgeInsets.zero),
      const SizedBox(height: 8),
      _line('المبلغ المطلوب', '${_prices[_coins] ?? ''} $currency'),
      _line('حوّل إلى الحساب', '${m['account'] ?? ''}'),
      if ('${m['holder'] ?? ''}'.isNotEmpty) _line('باسم', '${m['holder']}'),
      if ('${m['note'] ?? ''}'.isNotEmpty) RawText('${m['note']}', style: context.txSub),
      const SizedBox(height: 10),
      TextField(controller: _ref, maxLength: 60, decoration: InputDecoration(labelText: uiText('رقم عملية التحويل'), counterText: '')),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: _busy ? null : _attach,
        icon: Icon(_receipt.isEmpty ? Icons.receipt_long_rounded : Icons.check_circle_rounded, color: _receipt.isEmpty ? null : p.success),
        label: Text(_receipt.isEmpty ? 'إرفاق صورة الإيصال' : 'أُرفق الإيصال، اضغط لتغييره'),
      ),
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: p.danger, fontWeight: FontWeight.w700))),
      const SizedBox(height: 12),
      BusyButton(onPressed: _send, busy: _busy, icon: Icons.send_rounded, label: 'إرسال للمراجعة'),
    ]);
  }
}

/// التنقل بين حسابات التجربة: عميل وسائق وتاجر ومطعم. يظهر لمن فعّلته له الإدارة فقط.
class TestAccountsCard extends StatefulWidget {
  final HarajState st;
  const TestAccountsCard(this.st, {super.key});

  @override
  State<TestAccountsCard> createState() => _TestAccountsCardState();
}

class _TestAccountsCardState extends State<TestAccountsCard> {
  bool _busy = false;

  static IconData _icon(String role) => switch (role) {
        'customer' => Icons.person_rounded,
        'driver' => Icons.local_taxi_rounded,
        'merchant' => Icons.storefront_rounded,
        'restaurant' => Icons.restaurant_rounded,
        _ => Icons.home_rounded,
      };

  Future<void> _go(String role) async {
    setState(() => _busy = true);
    try {
      await widget.st.switchTestAccount(role);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.st.testInfo;
    if (t == null) return const SizedBox.shrink();
    final now = '${t['role'] ?? 'me'}';
    final roles = [for (final r in t['roles'] as List? ?? const []) if (r is Map) ('${r['role']}', '${r['label']}')];
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.science_rounded, color: context.palette.gold),
            const SizedBox(width: 8),
            Expanded(child: Text('حسابات التجربة', style: context.txStrong)),
            if (_busy) const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          ]),
          Text('طلباتها وإعلاناتها ورصيدها للتجربة، ولا يراها المستخدمون.', style: context.txSub),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (role, label) in roles) PickChip(label: label, icon: _icon(role), selected: role == now, onSelected: _busy ? null : (_) => role == now ? null : _go(role)),
          ]),
        ]),
      ),
    );
  }
}
