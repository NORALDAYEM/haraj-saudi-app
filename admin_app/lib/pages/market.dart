import 'package:flutter/material.dart';

import '../session.dart';
import '../ui.dart';

// ─────────────────────────── الإعلانات والمزادات ───────────────────────────

class ListingsPage extends StatefulWidget {
  final AdminSession session;
  const ListingsPage({super.key, required this.session});

  @override
  State<ListingsPage> createState() => _ListingsPageState();
}

class _ListingsPageState extends State<ListingsPage> {
  static const _filters = {
    'active': 'النشطة',
    'hidden': 'المخفية',
    'sold': 'المباعة',
    'all': 'الكل',
  };
  String _status = 'active';
  String _q = '';
  final _key = GlobalKey<LoaderState>();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'بحث بالعنوان أو البائع أو رقم الإعلان',
            ),
            onSubmitted: (v) {
              setState(() => _q = v.trim());
              _key.currentState?.reload();
            },
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final e in _filters.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(e.value),
                    selected: _status == e.key,
                    onSelected: (_) {
                      setState(() => _status = e.key);
                      _key.currentState?.reload();
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: Loader(
            key: _key,
            session: widget.session,
            load: () => widget.session.api.get(
                '/api/admin/listings?status=$_status&q=${Uri.encodeQueryComponent(_q)}'),
            builder: (context, d, reload) {
              final list = asMapList(d['listings']);
              if (list.isEmpty) {
                return const EmptyView('لا توجد إعلانات هنا', icon: Icons.storefront_outlined);
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final l = list[i];
                  final auction = asMap(l['auction']);
                  final hidden = l['rawStatus'] == 'hidden';
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: (hidden ? AdminColors.danger : AdminColors.primary)
                            .withValues(alpha: 0.18),
                        child: Icon(
                          l['isAuction'] == true ? Icons.gavel_rounded : Icons.sell_rounded,
                          color: hidden ? AdminColors.danger : AdminColors.primary,
                        ),
                      ),
                      title: Text(l['title']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        '${l['seller']} • ${fmtNum(l['priceSar'])} ر.س'
                        '${auction.isNotEmpty ? ' • أعلى مزايدة: ${fmtNum(auction['currentBid'])} (${auction['bidCount']})' : ''}'
                        '\n${l['district'] ?? ''} • ${fmtDate(l['createdAt'])} • ${l['views']} مشاهدة',
                      ),
                      isThreeLine: true,
                      trailing: Wrap(
                        spacing: 4,
                        children: [
                          if (l['isFeatured'] == true) const Pill('مميز', color: AdminColors.gold),
                          if (hidden) const Pill('مخفي', color: AdminColors.danger),
                        ],
                      ),
                      onTap: () async {
                        final changed = await showModalBottomSheet<bool>(
                          context: context,
                          isScrollControlled: true,
                          useSafeArea: true,
                          backgroundColor: AdminColors.surface,
                          builder: (_) => _ListingSheet(session: widget.session, listing: l),
                        );
                        if (changed == true) reload();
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

class _ListingSheet extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> listing;
  const _ListingSheet({required this.session, required this.listing});

  @override
  State<_ListingSheet> createState() => _ListingSheetState();
}

class _ListingSheetState extends State<_ListingSheet> {
  late final noteCtrl = TextEditingController(text: widget.listing['adminNote']?.toString() ?? '');
  bool _busy = false;

  @override
  void dispose() {
    noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _patch(Map<String, dynamic> body, String success) async {
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.patch(
          '/api/admin/listings/${Uri.encodeComponent(widget.listing['id'].toString())}',
          {...body, 'adminNote': noteCtrl.text.trim()}),
      success: success,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.listing;
    final hidden = l['rawStatus'] == 'hidden';
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 16, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l['title']?.toString() ?? '', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('البائع: ${l['seller']} ${l['phone'] ?? ''}', style: const TextStyle(color: AdminColors.muted)),
            Text('رقم الإعلان: ${l['id']}', style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
            if ((l['description']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(l['description'].toString()),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'ملاحظة للبائع (تصله في الإشعار)'),
            ),
            const SizedBox(height: 12),
            if (widget.session.can('listings.manage')) ...[
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: hidden ? AdminColors.primary : AdminColors.danger),
                onPressed: _busy
                    ? null
                    : () => _patch({'status': hidden ? 'active' : 'hidden'},
                        hidden ? 'تمت إعادة الإعلان للظهور' : 'تم إخفاء الإعلان وإشعار البائع'),
                icon: Icon(hidden ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                label: Text(hidden ? 'إظهار الإعلان' : 'إخفاء الإعلان'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : () => _patch({'featuredDays': 7}, 'تم تمييز الإعلان 7 أيام'),
                      icon: const Icon(Icons.star_rounded, color: AdminColors.gold),
                      label: const Text('تمييز 7 أيام'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: l['isFeatured'] == true && !_busy
                          ? () => _patch({'featuredDays': 0}, 'تم إلغاء التمييز')
                          : null,
                      icon: const Icon(Icons.star_border_rounded),
                      label: const Text('إلغاء التمييز'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────── توثيق الهوية ───────────────────────────────

const _docLabels = {'national_id': 'هوية وطنية', 'iqama': 'إقامة', 'passport': 'جواز سفر'};

class KycReviewPage extends StatefulWidget {
  final AdminSession session;
  const KycReviewPage({super.key, required this.session});

  @override
  State<KycReviewPage> createState() => _KycReviewPageState();
}

class _KycReviewPageState extends State<KycReviewPage> {
  static const _filters = {'pending': 'بانتظار المراجعة', 'verified': 'موثق', 'rejected': 'مرفوض', 'all': 'الكل'};
  String _status = 'pending';
  final _key = GlobalKey<LoaderState>();

  Future<void> _review(Map<String, dynamic> item, bool approve) async {
    String note = '';
    if (!approve) {
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('سبب الرفض'),
          content: TextField(controller: ctrl, decoration: const InputDecoration(hintText: 'مثال: الرقم غير مطابق')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('رفض')),
          ],
        ),
      );
      note = ctrl.text.trim();
      ctrl.dispose();
      if (ok != true) return;
    }
    if (!mounted) return;
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.patch('/api/admin/kyc/${Uri.encodeComponent(item['userId'].toString())}', {
        'status': approve ? 'verified' : 'rejected',
        'note': note,
      }),
      success: approve ? 'تم توثيق المستخدم' : 'تم رفض الطلب وإشعار المستخدم',
    );
    if (ok) _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            children: [
              for (final e in _filters.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(e.value),
                    selected: _status == e.key,
                    onSelected: (_) {
                      setState(() => _status = e.key);
                      _key.currentState?.reload();
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: Loader(
            key: _key,
            session: widget.session,
            load: () => widget.session.api.get('/api/admin/kyc?status=$_status'),
            builder: (context, d, reload) {
              final list = asMapList(d['items']);
              if (list.isEmpty) return const EmptyView('لا توجد طلبات', icon: Icons.verified_user_outlined);
              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final k = list[i];
                  final pending = k['status'] == 'pending';
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text('${k['name']}  ${k['phone']}',
                                    style: const TextStyle(fontWeight: FontWeight.w800)),
                              ),
                              Pill(_filters[k['status']] ?? '${k['status']}',
                                  color: k['status'] == 'verified'
                                      ? AdminColors.primary
                                      : k['status'] == 'rejected'
                                          ? AdminColors.danger
                                          : AdminColors.gold),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text('${_docLabels[k['docType']] ?? k['docType']} • ${k['maskedId']} • ${fmtDate(k['submittedAt'])}'),
                          if (k['duplicate'] == true)
                            const Padding(
                              padding: EdgeInsets.only(top: 6),
                              child: Text('⚠️ نفس رقم الهوية موثق لحساب آخر',
                                  style: TextStyle(color: AdminColors.danger, fontWeight: FontWeight.w700)),
                            ),
                          if ((k['note']?.toString() ?? '').isNotEmpty)
                            Text('ملاحظة: ${k['note']}', style: const TextStyle(color: AdminColors.muted)),
                          if (pending) ...[
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: () => _review(k, true),
                                    icon: const Icon(Icons.check_rounded),
                                    label: const Text('توثيق'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => _review(k, false),
                                    icon: const Icon(Icons.close_rounded, color: AdminColors.danger),
                                    label: const Text('رفض', style: TextStyle(color: AdminColors.danger)),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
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
