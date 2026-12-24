import 'package:flutter/material.dart';

import '../session.dart';
import '../ui.dart';

const kWalletPermissions = ['payments.view', 'coins.grant', 'coins.refund'];

void openWalletStatement(BuildContext context, AdminSession session, String userId, String name) => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(appBar: AppBar(title: Text('كشف حساب $name')), body: SafeArea(child: WalletStatement(session: session, userId: userId)))),
    ));

/// كشف محفظة مستخدم: كل حركة ورصيده بعدها، مع إعادة عملات عملية محددة.
class WalletStatement extends StatefulWidget {
  final AdminSession session;
  final String userId;
  const WalletStatement({super.key, required this.session, required this.userId});

  @override
  State<WalletStatement> createState() => _WalletStatementState();
}

class _WalletStatementState extends State<WalletStatement> {
  final _key = GlobalKey<LoaderState>();
  String _section = '';
  int _offset = 0;

  AdminSession get _s => widget.session;
  String get _path => '/api/admin/wallets/${Uri.encodeComponent(widget.userId)}';

  void _go({String? section, int offset = 0}) {
    setState(() {
      _section = section ?? _section;
      _offset = offset;
    });
    _key.currentState?.reload();
  }

  Future<void> _refund(Map<String, dynamic> e) async {
    final ctrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('إعادة ${fmtNum(e['coins'])} عملة؟'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('تعود إلى رصيد المستخدم مرة واحدة، ولا تُلغى الخدمة التي دفع مقابلها.\n${e['reason']}'),
          const SizedBox(height: 10),
          TextField(controller: ctrl, maxLength: 200, decoration: const InputDecoration(labelText: 'السبب (يصل للمستخدم)')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('إعادة العملات'))],
      ),
    );
    if (reason == null || !mounted) return;
    if (reason.length < 3) return showMsg(context, 'اكتب سبب الإعادة', error: true);
    final ok = await runAction(context, _s, () => _s.api.post('$_path/refund', {'entryId': e['id'], 'reason': reason}), success: 'أُعيدت العملات وأُشعر المستخدم');
    if (ok && mounted) await _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Loader(
        key: _key,
        session: _s,
        load: () => _s.api.get('$_path?section=$_section&offset=$_offset'),
        builder: (context, d, reload) {
          final items = asMapList(d['items']);
          final total = d['total'] as num? ?? 0;
          final spent = asMap(d['spentBySection']);
          final sections = asMap(d['sections']);
          return ListView(padding: const EdgeInsets.all(14), children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.account_balance_wallet_rounded, color: AdminColors.gold),
                title: Text('الرصيد ${fmtNum(d['balance'])} عملة', style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text('دخل المحفظة ${fmtNum(d['credited'])} • خرج منها ${fmtNum(d['debited'])}'),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              FilterChip(label: const Text('كل الأقسام'), selected: _section.isEmpty, onSelected: (_) => _go(section: '')),
              for (final e in sections.entries)
                FilterChip(label: Text(spent[e.key] == null ? '${e.value}' : '${e.value} (${fmtNum(spent[e.key])})'), selected: _section == e.key, onSelected: (_) => _go(section: e.key)),
            ]),
            const SizedBox(height: 8),
            if (items.isEmpty) const EmptyView('لا توجد حركات', icon: Icons.toll_outlined),
            for (final e in items)
              Card(
                child: ListTile(
                  isThreeLine: true,
                  leading: Icon((e['change'] as num? ?? 0) < 0 ? Icons.remove_circle_rounded : Icons.add_circle_rounded, color: (e['change'] as num? ?? 0) < 0 ? AdminColors.danger : AdminColors.primary),
                  title: Text('${(e['change'] as num? ?? 0) < 0 ? '−' : '+'}${fmtNum(e['coins'])} عملة • ${e['typeLabel']}'),
                  subtitle: Text([
                    [e['sectionLabel'], if ('${e['reason']}'.isNotEmpty) e['reason']].join(' • '),
                    'الرصيد ${fmtNum(e['balanceBefore'])} ثم ${fmtNum(e['balanceAfter'])}',
                    [fmtDate(e['at']), if ('${e['by']}'.isNotEmpty) 'بواسطة ${e['by']}'].join(' • '),
                  ].join('\n')),
                  trailing: e['refunded'] == true
                      ? const Pill('أُعيدت', color: AdminColors.info)
                      : e['refundable'] == true && _s.can('coins.refund')
                          ? IconButton(tooltip: 'إعادة العملات', onPressed: () => _refund(e), icon: const Icon(Icons.undo_rounded))
                          : null,
                ),
              ),
            if (total > 100)
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                TextButton(onPressed: _offset > 0 ? () => _go(offset: _offset - 100) : null, child: const Text('الأحدث')),
                TextButton(onPressed: _offset + 100 < total ? () => _go(offset: _offset + 100) : null, child: const Text('الأقدم')),
              ]),
          ]);
        },
      );
}

/// اختيار مستخدم ثم عرض كشف حسابه.
class WalletLookup extends StatefulWidget {
  final AdminSession session;
  const WalletLookup({super.key, required this.session});

  @override
  State<WalletLookup> createState() => _WalletLookupState();
}

class _WalletLookupState extends State<WalletLookup> {
  String _id = '';

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
          child: UserPickerField(session: widget.session, label: 'ابحث عن المستخدم برقمه أو اسمه', onSelected: (u) => setState(() => _id = '${u?['userId'] ?? ''}')),
        ),
        Expanded(
          child: _id.isEmpty
              ? const EmptyView('اختر مستخدماً لعرض كل حركات محفظته', icon: Icons.account_balance_wallet_outlined)
              : WalletStatement(key: ValueKey(_id), session: widget.session, userId: _id),
        ),
      ]);
}
