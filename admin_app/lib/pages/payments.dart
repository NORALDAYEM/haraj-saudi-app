import 'package:flutter/material.dart';

import '../session.dart';
import '../ui.dart';

class PaymentsPage extends StatelessWidget {
  final AdminSession session;
  const PaymentsPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    final canGrant = session.can('coins.grant') || session.can('coins.deduct');
    return DefaultTabController(
      length: canGrant ? 3 : 2,
      child: Column(
        children: [
          TabBar(tabs: [
            if (canGrant) const Tab(text: 'منح عملات'),
            const Tab(text: 'عمليات PayPal'),
            const Tab(text: 'سجل العملات'),
          ]),
          Expanded(
            child: TabBarView(
              children: [
                if (canGrant) _GrantCoinsForm(session: session),
                Loader(
                  session: session,
                  load: () => session.api.get('/api/admin/orders'),
                  builder: (context, d, reload) {
                    final list = asMapList(d['orders']);
                    if (list.isEmpty) return const EmptyView('لا توجد عمليات دفع بعد', icon: Icons.receipt_long_outlined);
                    return ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final o = list[i];
                        final status = o['status']?.toString() ?? '';
                        final color = switch (status) {
                          'COMPLETED' => AdminColors.primary,
                          'CREATED' => AdminColors.gold,
                          _ => AdminColors.danger,
                        };
                        final label = switch (status) {
                          'COMPLETED' => 'مكتمل',
                          'CREATED' => 'لم يُدفع',
                          'REFUNDED' => 'مسترد',
                          'REVERSED' => 'معكوس',
                          _ => status,
                        };
                        return Card(
                          child: ListTile(
                            leading: Icon(Icons.payments_rounded, color: color),
                            title: Text('${fmtNum(o['coins'])} عملة • \$${o['amount'] ?? ''}'),
                            subtitle: Text('${o['userId'] ?? ''}\n${o['orderId'] ?? ''} • ${fmtDate(o['capturedAt'] ?? o['createdAt'])}'),
                            isThreeLine: true,
                            trailing: Pill(label, color: color),
                          ),
                        );
                      },
                    );
                  },
                ),
                Loader(
                  session: session,
                  load: () => session.api.get('/api/admin/grants'),
                  builder: (context, d, reload) {
                    final list = asMapList(d['grants']);
                    if (list.isEmpty) return const EmptyView('لا توجد حركات عملات', icon: Icons.toll_outlined);
                    return ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final g = list[i];
                        final type = g['type']?.toString() ?? '';
                        final minus = type == 'REVOKE' || type == 'ADMIN_DEDUCT';
                        final label = switch (type) {
                          'CREDIT' => 'شحن PayPal',
                          'REVOKE' => 'استرداد PayPal',
                          'ADMIN_GRANT' => 'منحة إدارية',
                          'ADMIN_DEDUCT' => 'خصم إداري',
                          _ => type,
                        };
                        return Card(
                          child: ListTile(
                            leading: Icon(minus ? Icons.remove_circle_rounded : Icons.add_circle_rounded,
                                color: minus ? AdminColors.danger : AdminColors.primary),
                            title: Text('${minus ? '-' : '+'}${fmtNum(g['coins'])} عملة • $label'),
                            subtitle: Text('${g['userId'] ?? ''}${(g['reason'] ?? '').toString().isEmpty ? '' : ' • ${g['reason']}'}\n${g['by'] ?? g['source'] ?? ''} • ${fmtDate(g['recordedAt'])}'),
                            isThreeLine: true,
                          ),
                        );
                      },
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


/// منح أو خصم عملات لمستخدم يُختار بالبحث التلقائي (الرقم أو الاسم).
class _GrantCoinsForm extends StatefulWidget {
  final AdminSession session;
  const _GrantCoinsForm({required this.session});

  @override
  State<_GrantCoinsForm> createState() => _GrantCoinsFormState();
}

class _GrantCoinsFormState extends State<_GrantCoinsForm> {
  Map<String, dynamic>? _user;
  final _coins = TextEditingController();
  final _reason = TextEditingController();
  bool _busy = false;
  int _pickerKey = 0;

  @override
  void dispose() {
    _coins.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _grant(int sign) async {
    final amount = int.tryParse(_coins.text.trim());
    if (_user == null) return showMsg(context, 'اختر المستخدم أولاً', error: true);
    if (amount == null || amount <= 0) return showMsg(context, 'أدخل عدد عملات صحيحاً', error: true);
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.post('/api/admin/grants', {
        'userId': _user!['userId'],
        'coins': amount * sign,
        'reason': _reason.text.trim(),
      }),
      success: sign > 0 ? 'تم منح $amount عملة لـ ${_user!['name'] ?? ''}' : 'تم خصم $amount عملة',
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        _coins.clear();
        _reason.clear();
        _user = null;
        _pickerKey++;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        UserPickerField(
          key: ValueKey(_pickerKey),
          session: widget.session,
          label: 'ابحث عن المستخدم برقمه أو اسمه',
          onSelected: (u) => setState(() => _user = u),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _coins,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'عدد العملات', prefixIcon: Icon(Icons.monetization_on_rounded)),
        ),
        const SizedBox(height: 10),
        TextField(controller: _reason, decoration: const InputDecoration(labelText: 'السبب (يظهر في سجل المستخدم)')),
        const SizedBox(height: 14),
        Row(
          children: [
            if (widget.session.can('coins.grant'))
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy ? null : () => _grant(1),
                icon: const Icon(Icons.add_circle_rounded),
                label: const Text('منح'),
              ),
            ),
            if (widget.session.can('coins.grant') && widget.session.can('coins.deduct')) const SizedBox(width: 8),
            if (widget.session.can('coins.deduct'))
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: AdminColors.danger),
                onPressed: _busy ? null : () => _grant(-1),
                icon: const Icon(Icons.remove_circle_rounded),
                label: const Text('خصم'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
