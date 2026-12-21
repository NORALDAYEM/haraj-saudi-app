import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../session.dart';
import '../ui.dart';

const _shippingStatus = {
  'pending': 'بانتظار سائق',
  'assigned': 'تم تعيين سائق',
  'onTheWay': 'في الطريق',
  'delivered': 'تم التوصيل',
  'cancelled': 'ملغي',
};
const _purchaseStatus = {
  'pending': 'بانتظار الرد',
  'accepted': 'مقبول',
  'rejected': 'مرفوض',
  'cancelled': 'ملغي',
};
const _vehicles = {
  'sedan': 'اقتصادي',
  'comfort': 'مريح',
  'family': 'عائلي',
  'pickup': 'ونيت',
  'dyna': 'دينا',
  'lorry': 'لوري',
  'carCarrier': 'سطحة',
};

String _place(Object? g) {
  final m = asMap(g);
  if (m.isEmpty) return '—';
  final parts = [m['district'], m['city']]
      .where((e) => (e?.toString() ?? '').isNotEmpty)
      .map((e) => e.toString())
      .toList();
  return parts.isEmpty ? '${m['lat']}, ${m['lng']}' : parts.join('، ');
}

Future<void> _openMap(BuildContext context, Object? g) async {
  final m = asMap(g);
  if (m['lat'] == null) return;
  final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=${m['lat']},${m['lng']}');
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) showMsg(context, 'تعذر فتح الخرائط', error: true);
}

Color _statusColor(String s) => switch (s) {
      'pending' => AdminColors.gold,
      'assigned' || 'accepted' => AdminColors.info,
      'onTheWay' => AdminColors.primary,
      'delivered' => AdminColors.primary,
      _ => AdminColors.danger,
    };

class RequestsPage extends StatelessWidget {
  final AdminSession session;
  const RequestsPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(tabs: [Tab(text: 'عربيات الشحن'), Tab(text: 'طلبات الشراء')]),
          Expanded(
            child: TabBarView(
              children: [
                _RequestList(session: session, kind: 'shipping'),
                _RequestList(session: session, kind: 'purchase'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestList extends StatefulWidget {
  final AdminSession session;
  final String kind;
  const _RequestList({required this.session, required this.kind});

  @override
  State<_RequestList> createState() => _RequestListState();
}

class _RequestListState extends State<_RequestList> {
  final _key = GlobalKey<LoaderState>();
  String _status = '';

  Map<String, String> get _labels => widget.kind == 'shipping' ? _shippingStatus : _purchaseStatus;

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return Column(
      children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  label: const Text('الكل'),
                  selected: _status.isEmpty,
                  onSelected: (_) {
                    setState(() => _status = '');
                    _key.currentState?.reload();
                  },
                ),
              ),
              for (final e in _labels.entries)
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
            session: s,
            load: () => s.api.get('/api/admin/requests?kind=${widget.kind}&status=$_status'),
            builder: (context, d, reload) {
              final list = asMapList(d['requests']);
              if (list.isEmpty) {
                return EmptyView('لا توجد طلبات',
                    icon: widget.kind == 'shipping' ? Icons.local_shipping_outlined : Icons.shopping_bag_outlined);
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final r = list[i];
                  final status = r['status']?.toString() ?? 'pending';
                  final isShip = widget.kind == 'shipping';
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: _statusColor(status).withValues(alpha: 0.18),
                        child: Icon(
                            isShip
                                ? switch (r['service']) {
                                    'parcel' => Icons.inventory_2_rounded,
                                    'ride' => Icons.local_taxi_rounded,
                                    _ => Icons.local_shipping_rounded,
                                  }
                                : Icons.shopping_bag_rounded,
                            color: _statusColor(status)),
                      ),
                      title: Text(isShip
                          ? '${_vehicles[r['vehicle']] ?? ''} • ${r['itemTitle'] ?? ''}'
                          : '${r['listingTitle'] ?? ''}'),
                      subtitle: Text(isShip
                          ? '${r['pickupLabel'] ?? '—'} ← ${_place(r['dropoff'])} • ${fmtNum(r['finalCost'] ?? r['estimatedCost'])} ر.س كاش\n${r['userName'] ?? ''} ${r['phone'] ?? ''} • ${fmtDate(r['createdAt'])}'
                          : 'عرض ${fmtNum(r['offerPrice'])} ر.س من ${fmtNum(r['listedPrice'])} • البائع ${r['sellerName'] ?? ''}\n${r['userName'] ?? ''} ${r['phone'] ?? ''} • ${fmtDate(r['createdAt'])}'),
                      isThreeLine: true,
                      trailing: Pill(_labels[status] ?? status, color: _statusColor(status)),
                      onTap: () async {
                        await showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          useSafeArea: true,
                          backgroundColor: AdminColors.surface,
                          builder: (_) => _RequestSheet(session: s, kind: widget.kind, request: r),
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

class _RequestSheet extends StatefulWidget {
  final AdminSession session;
  final String kind;
  final Map<String, dynamic> request;
  const _RequestSheet({required this.session, required this.kind, required this.request});

  @override
  State<_RequestSheet> createState() => _RequestSheetState();
}

class _RequestSheetState extends State<_RequestSheet> {
  late String _status = widget.request['status']?.toString() ?? 'pending';
  late final driverCtrl = TextEditingController(text: widget.request['driverName']?.toString() ?? '');
  late final driverPhoneCtrl = TextEditingController(text: widget.request['driverPhone']?.toString() ?? '');
  late final costCtrl = TextEditingController(
      text: widget.request['finalCost'] == null ? '' : widget.request['finalCost'].toString());
  late final noteCtrl = TextEditingController(text: widget.request['adminNote']?.toString() ?? '');
  bool _saving = false;

  @override
  void dispose() {
    driverCtrl.dispose();
    driverPhoneCtrl.dispose();
    costCtrl.dispose();
    noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final isShip = widget.kind == 'shipping';
    final body = <String, dynamic>{'status': _status, 'adminNote': noteCtrl.text.trim()};
    if (isShip) {
      body['driverName'] = driverCtrl.text.trim();
      body['driverPhone'] = driverPhoneCtrl.text.trim();
      final cost = costCtrl.text.trim();
      if (cost.isEmpty) {
        body['finalCost'] = null;
      } else {
        final v = double.tryParse(cost);
        if (v == null || v < 0) {
          showMsg(context, 'التكلفة النهائية غير صحيحة', error: true);
          return;
        }
        body['finalCost'] = v;
      }
    }
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.patch('/api/admin/requests/${widget.kind}/${widget.request['id']}', body),
      success: 'تم الحفظ وإشعار المستخدم',
    );
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context);
  }

  Widget _photos(String title, Object? raw) {
    final urls = [for (final x in (raw is List ? raw : const [])) x.toString()];
    if (urls.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: AdminColors.muted)),
          const SizedBox(height: 4),
          SizedBox(
            height: 74,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final u in urls)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: InkWell(
                      onTap: () => showDialog<void>(
                        context: context,
                        builder: (ctx) => Dialog(child: InteractiveViewer(child: Image.network(u, fit: BoxFit.contain))),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.network(u, width: 74, height: 74, fit: BoxFit.cover,
                            errorBuilder: (context, error, stack) => const SizedBox(width: 74, child: Icon(Icons.broken_image_outlined))),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final isShip = widget.kind == 'shipping';
    final labels = isShip ? _shippingStatus : _purchaseStatus;
    final canManage = widget.session.can('requests.manage');
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 110, child: Text(k, style: const TextStyle(color: AdminColors.muted))),
              Expanded(child: SelectableText(v)),
            ],
          ),
        );
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 16, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
                isShip
                    ? switch (r['service']) {
                        'parcel' => 'طلب توصيل طرد',
                        'ride' => 'طلب مشوار',
                        _ => 'طلب نقل عفش وبضائع',
                      }
                    : 'طلب شراء',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            row('العميل', '${r['userName'] ?? ''}  ${r['phone'] ?? ''}'),
            if (isShip) ...[
              row('الحمولة', '${r['itemTitle'] ?? ''}'),
              row('الدفع', 'كاش عند الاستلام • العمولة ${r['commissionPercent'] ?? '—'}%'),
              if (r['driverName'] != null && '${r['driverName']}'.isNotEmpty) row('السائق', '${r['driverName']} ${r['driverPhone'] ?? ''}'),
              // الطرد: الإفصاح والصور قبل وبعد التوصيل (أكواد التسليم سرية ولا تظهر للإدارة).
              if (r['parcel'] is Map) ...[
                row('محتوى الطرد', '${(r['parcel'] as Map)['contents'] ?? ''}'),
                row('المستلم', '${(r['parcel'] as Map)['recipientName'] ?? ''} ${(r['parcel'] as Map)['recipientPhone'] ?? ''}'),
                row('قابل للكسر', (r['parcel'] as Map)['fragile'] == true ? 'نعم' : 'لا'),
                if (((r['parcel'] as Map)['declaredValue'] as num? ?? 0) > 0)
                  row('القيمة المعلنة', '${fmtNum((r['parcel'] as Map)['declaredValue'])} ر.س'),
                _photos('صور الطرد من المرسل', (r['parcel'] as Map)['photos']),
                _photos('صور السائق عند الاستلام', r['pickupPhotos']),
                _photos('صور السائق عند التسليم', r['deliveryPhotos']),
              ],
              row('العربية', _vehicles[r['vehicle']] ?? '${r['vehicle']}'),
              row('الاستلام', '${r['pickupLabel'] ?? '—'}'),
              row('التسليم', _place(r['dropoff'])),
              row('المسافة', r['distanceKm'] == null ? '—' : '${(r['distanceKm'] as num).toStringAsFixed(1)} كم'),
              row('العمال', '${r['helpers'] ?? 0}'),
              row('الموعد', switch (r['schedule']) {
                'today' => 'اليوم',
                'tomorrow' => 'غداً',
                _ => 'في أقرب وقت',
              }),
              row('التقديري', '${fmtNum(r['estimatedCost'])} ر.س'),
            ] else ...[
              row('الإعلان', '${r['listingTitle'] ?? ''}'),
              row('البائع', '${r['sellerName'] ?? ''}'),
              row('سعر الإعلان', '${fmtNum(r['listedPrice'])} ر.س'),
              row('العرض', '${fmtNum(r['offerPrice'])} ر.س'),
              row('موقع المشتري', _place(r['location'])),
            ],
            if ((r['note']?.toString() ?? '').isNotEmpty) row('ملاحظة العميل', r['note'].toString()),
            row('التاريخ', fmtDate(r['createdAt'])),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () => _openMap(context, isShip ? r['dropoff'] : r['location']),
              icon: const Icon(Icons.map_outlined),
              label: Text(isShip ? 'موقع التسليم على الخريطة' : 'موقع المشتري على الخريطة'),
            ),
            if (canManage) ...[
              const SectionHeader('تحديث الطلب'),
              DropdownButtonFormField<String>(
                initialValue: labels.containsKey(_status) ? _status : labels.keys.first,
                decoration: const InputDecoration(labelText: 'الحالة'),
                items: labels.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => setState(() => _status = v ?? _status),
              ),
              if (isShip) ...[
                const SizedBox(height: 10),
                TextField(controller: driverCtrl, decoration: const InputDecoration(labelText: 'اسم السائق')),
                const SizedBox(height: 10),
                TextField(
                  controller: driverPhoneCtrl,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'جوال السائق'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: costCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'التكلفة النهائية (ر.س)'),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'ملاحظة للعميل (تظهر في الإشعار)'),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save_rounded),
                label: Text(_saving ? 'جاري الحفظ...' : 'حفظ وإشعار العميل'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
