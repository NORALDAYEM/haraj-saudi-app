import '../../core/api_client.dart' show friendlyError;
import '../../core/ui_text.dart';
import '../../main.dart';
import '../menu.dart' show tryServer;
import '../shared/uia_widgets.dart';
import '../shared/uic_widgets.dart';
import 'store_books.dart';

double _d(Object? v) => v is num ? v.toDouble() : 0;
List<Map<String, dynamic>> _maps(Object? v) => [if (v is List) for (final x in v) if (x is Map) Map<String, dynamic>.from(x)];

/// الديون بين المستخدمين: ما لي على غيري، وما عليّ لغيري بموافقتي.
class DebtsPage extends StatelessWidget {
  final HarajState st;

  /// السجل القادم من إشعار: يحدد التبويب الذي يُفتح.
  final String openId;
  const DebtsPage(this.st, {super.key, this.openId = ''});

  @override
  Widget build(BuildContext context) => _DebtsTabs(st: st, openId: openId);
}

class _DebtsTabs extends StatefulWidget {
  final HarajState st;
  final String openId;
  const _DebtsTabs({required this.st, required this.openId});

  @override
  State<_DebtsTabs> createState() => _DebtsTabsState();
}

class _DebtsTabsState extends State<_DebtsTabs> with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this);
  List<Map<String, dynamic>>? _owing;
  double _total = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(first: true);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load({bool first = false}) async {
    try {
      final d = await widget.st.api.get('/api/me/debts');
      if (!mounted) return;
      final owing = _maps(d['owing']);
      setState(() => (_owing = owing, _total = _d(d['owingTotal']), _error = null));
      // من وصله طلب ربط أو إشعار بما عليه يفتح التبويب الذي يخصه.
      final mine = widget.openId.isNotEmpty ? owing.any((c) => c['id'] == widget.openId) : owing.any((c) => c['link'] == 'pending');
      if (first && mine) _tabs.index = 1;
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  String _path(Map<String, dynamic> c) => '/api/debts/${Uri.encodeComponent('${c['id']}')}';

  Future<void> _link(Map<String, dynamic> c, bool accept) async {
    if (!accept && !await confirmAction(context, title: 'رفض الربط', body: 'لن يظهر هذا السجل عندك، ولن تصلك منه إشعارات.', ok: 'رفض', danger: true)) return;
    if (!mounted) return;
    if (await tryServer(context, () => widget.st.api.post('${_path(c)}/link', {'accept': accept}), done: accept ? 'رُبط السجل بحسابك' : 'رُفض الربط')) await _load();
  }

  Future<void> _sheet(Widget sheet, String done) async {
    final ok = await showUiaSheet<bool>(context, builder: (_) => sheet);
    if (ok != true || !mounted) return;
    showAppSnack(context, done);
    await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('الديون'), bottom: TabBar(controller: _tabs, tabs: const [Tab(text: 'لي على غيري'), Tab(text: 'عليّ لغيري')])),
        body: TabBarView(controller: _tabs, children: [StoreDebtsTab(st: widget.st, base: '/api/me', owner: true), _mine(context)]),
      );

  Widget _mine(BuildContext context) {
    final all = _owing, p = context.palette;
    if (all == null) return _error == null ? const StateView.loading() : StateView.error(_error!, _load);
    return AppRefresh(
      onRefresh: _load,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Expanded(child: Text('مجموع ما عليك', style: context.txBody)),
              RawText(formatSar(_total), style: context.txStrong.copyWith(color: _total > 0 ? p.danger : p.success)),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        if (all.isEmpty) const StateView.empty(Icons.menu_book_rounded, 'لا أحد سجّل عليك ديناً'),
        for (final c in all) _card(context, c),
      ]),
    );
  }

  Widget _card(BuildContext context, Map<String, dynamic> c) {
    final p = context.palette, balance = _d(c['balance']), linked = c['link'] == 'accepted';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: !linked || c['id'] == widget.openId,
        title: RawText('${c['name']}', style: context.txStrong),
        subtitle: Text(linked ? 'مرتبط بحسابك' : 'يطلب ربط هذا السجل بحسابك', style: context.txSub.copyWith(color: linked ? null : p.accent)),
        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          RawText(formatSar(balance.abs()), style: context.txStrong.copyWith(color: balance > 0 ? p.danger : p.success)),
          if (balance < 0) Text('رصيد لك', style: context.txSub) else if (balance == 0) Text('مسدد', style: context.txSub),
        ]),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          Wrap(spacing: 8, runSpacing: 4, children: [
            if (!linked) ...[
              FilledButton(onPressed: () => _link(c, true), child: const Text('قبول الربط')),
              OutlinedButton(onPressed: () => _link(c, false), child: const Text('رفض')),
            ] else if (balance > 0)
              FilledButton(onPressed: () => _sheet(_PaySheet(st: widget.st, path: '${_path(c)}/pay', name: '${c['name']}'), 'أُرسلت الدفعة، وتُخصم بعد تأكيده'), child: const Text('أبلغ عن دفعة')),
          ]),
          for (final e in _maps(c['entries']))
            DebtEntryRow(widget.st, e, actions: [
              if (linked && e['status'] == 'done' && e['dispute'] == null && e['mine'] != true)
                TextButton(onPressed: () => _sheet(_DisputeSheet(st: widget.st, path: '${_path(c)}/entries/${e['id']}/dispute'), 'وصل اعتراضك'), child: const Text('اعتراض')),
            ]),
        ],
      ),
    );
  }
}

class _PaySheet extends StatefulWidget {
  final HarajState st;
  final String path, name;
  const _PaySheet({required this.st, required this.path, required this.name});

  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  final _amount = TextEditingController(), _note = TextEditingController();
  final _id = 'de${DateTime.now().microsecondsSinceEpoch}';

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetBody(title: 'أبلغ عن دفعة', children: [
        RawText(widget.name, style: context.txStrong),
        Text('هذا إبلاغ بما دفعته له خارج التطبيق، ولا يحوّل مالاً. يُخصم المبلغ بعد أن يؤكد استلامه.', style: context.txSub),
        const SizedBox(height: 12),
        TextField(controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'المبلغ (ر.س)')),
        const SizedBox(height: 10),
        TextField(controller: _note, maxLength: 120, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)', counterText: '')),
        const SizedBox(height: 12),
        SheetSubmit(
          label: 'إرسال',
          icon: Icons.check_rounded,
          onSubmit: () async {
            final amount = double.tryParse(normalizeDigits(_amount.text).replaceAll(',', '').trim());
            if (amount == null || amount <= 0) return uiText('اكتب مبلغاً صحيحاً');
            await widget.st.api.post(widget.path, {'amount': amount, 'entryId': _id, 'note': _note.text.trim()});
            return null;
          },
        ),
      ]);
}

class _DisputeSheet extends StatefulWidget {
  final HarajState st;
  final String path;
  const _DisputeSheet({required this.st, required this.path});

  @override
  State<_DisputeSheet> createState() => _DisputeSheetState();
}

class _DisputeSheetState extends State<_DisputeSheet> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetBody(title: 'اعتراض على الحركة', children: [
        TextField(controller: _note, maxLength: 120, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'سبب الاعتراض')),
        const SizedBox(height: 12),
        SheetSubmit(
          label: 'إرسال',
          icon: Icons.check_rounded,
          onSubmit: () async {
            if (_note.text.trim().length < 3) return uiText('اكتب سبب الاعتراض');
            await widget.st.api.post(widget.path, {'note': _note.text.trim()});
            return null;
          },
        ),
      ]);
}
