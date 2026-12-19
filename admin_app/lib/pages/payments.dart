import 'package:flutter/material.dart';

import '../session.dart';
import '../ui.dart';

class PaymentsPage extends StatelessWidget {
  final AdminSession session;
  const PaymentsPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(tabs: [Tab(text: 'عمليات PayPal'), Tab(text: 'سجل العملات')]),
          Expanded(
            child: TabBarView(
              children: [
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
