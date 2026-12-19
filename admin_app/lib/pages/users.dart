import 'package:flutter/material.dart';

import '../session.dart';
import '../ui.dart';

class UsersPage extends StatefulWidget {
  final AdminSession session;
  const UsersPage({super.key, required this.session});

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  final _loaderKey = GlobalKey<LoaderState>();
  final _search = TextEditingController();
  String _q = '';
  bool _bannedOnly = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _apply() {
    setState(() => _q = _search.text.trim());
    _loaderKey.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _apply(),
                  decoration: InputDecoration(
                    hintText: 'بحث بالجوال أو الاسم أو المعرّف',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: IconButton(
                        icon: const Icon(Icons.arrow_back_rounded), onPressed: _apply),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: const Text('المحظورون'),
                selected: _bannedOnly,
                onSelected: (v) {
                  setState(() => _bannedOnly = v);
                  _loaderKey.currentState?.reload();
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: Loader(
            key: _loaderKey,
            session: s,
            load: () => s.api.get(
                '/api/admin/users?limit=200&q=${Uri.encodeQueryComponent(_q)}${_bannedOnly ? '&filter=banned' : ''}'),
            builder: (context, d, reload) {
              final users = asMapList(d['users']);
              if (users.isEmpty) return const EmptyView('لا يوجد مستخدمون مطابقون', icon: Icons.person_search_rounded);
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                itemCount: users.length + 1,
                itemBuilder: (_, i) {
                  if (i == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text('${fmtNum(d['total'])} مستخدم',
                          style: const TextStyle(color: AdminColors.muted)),
                    );
                  }
                  final u = users[i - 1];
                  final banned = u['banned'] == true;
                  final name = (u['name']?.toString() ?? '').isEmpty ? 'بدون اسم' : u['name'].toString();
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: (banned ? AdminColors.danger : AdminColors.primary)
                            .withValues(alpha: 0.2),
                        child: Icon(banned ? Icons.block_rounded : Icons.person_rounded,
                            color: banned ? AdminColors.danger : AdminColors.primary),
                      ),
                      title: Text(name),
                      subtitle: Text('${u['phone']} • ${u['country'] ?? ''}',
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.right),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('${fmtNum(u['balance'])} عملة',
                              style: const TextStyle(color: AdminColors.gold, fontWeight: FontWeight.w700)),
                          if (banned) const Pill('محظور', color: AdminColors.danger),
                        ],
                      ),
                      onTap: () async {
                        await showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          useSafeArea: true,
                          backgroundColor: AdminColors.surface,
                          builder: (_) => UserSheet(session: s, user: u),
                        );
                        reload();
                      },
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class UserSheet extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> user;
  const UserSheet({super.key, required this.session, required this.user});

  @override
  State<UserSheet> createState() => _UserSheetState();
}

class _UserSheetState extends State<UserSheet> {
  final coinsCtrl = TextEditingController();
  final reasonCtrl = TextEditingController();
  final titleCtrl = TextEditingController();
  final bodyCtrl = TextEditingController();

  @override
  void dispose() {
    coinsCtrl.dispose();
    reasonCtrl.dispose();
    titleCtrl.dispose();
    bodyCtrl.dispose();
    super.dispose();
  }

  String get _id => widget.user['userId'].toString();

  Future<void> _toggleBan() async {
    final banned = widget.user['banned'] == true;
    String reason = '';
    if (!banned) {
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('حظر المستخدم'),
          content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(labelText: 'سبب الحظر'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AdminColors.danger),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حظر'),
            ),
          ],
        ),
      );
      reason = ctrl.text;
      ctrl.dispose();
      if (ok != true) return;
    }
    if (!mounted) return;
    final done = await runAction(
      context,
      widget.session,
      () => widget.session.api.post('/api/admin/users/$_id/ban', {'banned': !banned, 'reason': reason}),
      success: banned ? 'تم فك الحظر' : 'تم حظر المستخدم',
    );
    if (done && mounted) Navigator.pop(context);
  }

  Future<void> _grant(int sign) async {
    final amount = int.tryParse(coinsCtrl.text.trim());
    if (amount == null || amount <= 0) {
      showMsg(context, 'أدخل عدد عملات صحيحاً', error: true);
      return;
    }
    final done = await runAction(
      context,
      widget.session,
      () => widget.session.api.post('/api/admin/grants', {
        'userId': _id,
        'coins': amount * sign,
        'reason': reasonCtrl.text.trim(),
      }),
      success: sign > 0 ? 'تم منح $amount عملة' : 'تم خصم $amount عملة',
    );
    if (done && mounted) Navigator.pop(context);
  }

  Future<void> _notify() async {
    if (titleCtrl.text.trim().isEmpty) {
      showMsg(context, 'اكتب عنوان الإشعار', error: true);
      return;
    }
    final done = await runAction(
      context,
      widget.session,
      () => widget.session.api.post('/api/admin/notifications', {
        'title': titleCtrl.text.trim(),
        'body': bodyCtrl.text.trim(),
        'audience': _id,
      }),
      success: 'تم إرسال الإشعار',
    );
    if (done && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.user;
    final s = widget.session;
    final banned = u['banned'] == true;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 16, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text((u['name']?.toString() ?? '').isEmpty ? 'بدون اسم' : u['name'].toString(),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            SelectableText('${u['phone']}  •  $_id', textDirection: TextDirection.ltr),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Pill('الرصيد: ${fmtNum(u['balance'])}', color: AdminColors.gold),
                Pill('طلبات شراء: ${fmtNum(u['purchaseRequests'])}', color: AdminColors.info),
                Pill('طلبات شحن: ${fmtNum(u['shippingRequests'])}'),
                Pill('انضم: ${fmtDate(u['createdAt'])}', color: AdminColors.muted),
                if (banned) Pill('محظور: ${u['bannedReason'] ?? ''}', color: AdminColors.danger),
              ],
            ),
            if (s.can('users.ban')) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: banned ? AdminColors.primary : AdminColors.danger),
                onPressed: _toggleBan,
                icon: Icon(banned ? Icons.lock_open_rounded : Icons.block_rounded),
                label: Text(banned ? 'فك الحظر' : 'حظر المستخدم'),
              ),
            ],
            if (s.can('coins.grant')) ...[
              const SectionHeader('العملات'),
              TextField(
                controller: coinsCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'عدد العملات'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: reasonCtrl,
                decoration: const InputDecoration(labelText: 'السبب (يظهر للمستخدم)'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _grant(1),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('منح'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _grant(-1),
                      icon: const Icon(Icons.remove_rounded),
                      label: const Text('خصم'),
                    ),
                  ),
                ],
              ),
            ],
            if (s.can('notifications.send')) ...[
              const SectionHeader('إشعار خاص'),
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'العنوان')),
              const SizedBox(height: 8),
              TextField(
                controller: bodyCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'النص'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _notify,
                icon: const Icon(Icons.send_rounded),
                label: const Text('إرسال للمستخدم'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
