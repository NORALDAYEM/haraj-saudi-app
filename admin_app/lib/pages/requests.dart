import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../control_kit.dart' show matchesArabic;
import '../nav.dart';
import '../session.dart';
import '../ui.dart';
import 'users.dart' show readNumber;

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
const _cartStatus = {
  'pending': 'بانتظار القبول',
  'accepted': 'قيد التحضير',
  'ready': 'جاهز',
  'delivered': 'مكتمل',
  'rejected': 'اعتذر البائع',
  'cancelled': 'ملغي',
};
Map<String, String> _statusesOf(String kind) => switch (kind) {'shipping' => _shippingStatus, 'cart' => _cartStatus, _ => _purchaseStatus};

/// أصناف طلب السلة في سطر.
String _cartItems(Map<String, dynamic> r) => asMapList(r['items']).map((i) {
      final extras = asMapList(i['options']).map((o) => o['name']).join(' + ');
      return '${i['qty']} × ${i['title']}${extras.isEmpty ? '' : ' ($extras)'}';
    }).join('، ');

const vehicleNames = {
  'sedan': 'اقتصادي',
  'comfort': 'مريح',
  'family': 'عائلي',
  'pickup': 'ونيت',
  'dyna': 'دينا',
  'lorry': 'لوري',
  'carCarrier': 'سطحة',
  'motorcycle': 'دباب',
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
      'onTheWay' || 'ready' => AdminColors.primary,
      'delivered' => AdminColors.primary,
      _ => AdminColors.danger,
    };

class RequestsPage extends StatelessWidget {
  final AdminSession session;
  const RequestsPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      initialIndex: switch (NavArgs.of('requests', 'kind')) { 'purchase' => 1, 'cart' => 2, _ => 0 },
      child: Column(
        children: [
          const TabBar(tabs: [Tab(text: 'طلبات النقل'), Tab(text: 'طلبات الشراء'), Tab(text: 'طلبات السلة')]),
          Expanded(
            child: TabBarView(
              children: [
                _RequestList(session: session, kind: 'shipping'),
                _RequestList(session: session, kind: 'purchase'),
                _RequestList(session: session, kind: 'cart'),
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
  static String? _arg(String kind, String key) => NavArgs.of('requests', 'kind') == kind ? NavArgs.of('requests', key) : null;
  late String _status = _arg(widget.kind, 'status') ?? '';
  late String _country = _arg(widget.kind, 'country') ?? '';
  late String _service = _arg(widget.kind, 'service') ?? '';
  late final String _countryName = _arg(widget.kind, 'label') ?? '';

  Map<String, String> get _filters => {if (widget.kind == 'shipping') 'late': 'متأخر', ..._labels};
  Map<String, String> get _labels => _statusesOf(widget.kind);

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
        if (_country.isNotEmpty || _service.isNotEmpty)
          ReportFilterChip(_countryName, onClear: () {
            setState(() => _country = _service = '');
            _key.currentState?.reload();
          }),
        Expanded(
          child: Loader(
            key: _key,
            session: s,
            cacheKey: () => '/api/admin/requests?kind=${widget.kind}&status=$_status${_country.isEmpty ? '' : '&country=$_country'}${_service.isEmpty ? '' : '&service=$_service'}',
            load: () => s.api.get('/api/admin/requests?kind=${widget.kind}&status=$_status${_country.isEmpty ? '' : '&country=$_country'}${_service.isEmpty ? '' : '&service=$_service'}'),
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
                          ? '${vehicleNames[r['vehicle']] ?? ''} • ${r['itemTitle'] ?? ''}'
                          : widget.kind == 'cart' ? _cartItems(r) : '${r['listingTitle'] ?? ''}'),
                      subtitle: Text(isShip
                          ? '${r['pickupLabel'] ?? '—'} ← ${_place(r['dropoff'])} • ${fmtNum(r['finalCost'] ?? r['estimatedCost'])} ر.س كاش\n${r['userName'] ?? ''} ${ltr(r['phone'])} • ${fmtDate(r['createdAt'])}'
                          : widget.kind == 'cart'
                          ? '${fmtNum(r['total'])} ر.س • المطعم ${r['sellerName'] ?? ''}\n${r['userName'] ?? ''} ${ltr(r['phone'])} • ${fmtDate(r['createdAt'])}'
                          : 'عرض ${fmtNum(r['offerPrice'])} ر.س من ${fmtNum(r['listedPrice'])} • البائع ${r['sellerName'] ?? ''}\n${r['userName'] ?? ''} ${ltr(r['phone'])} • ${fmtDate(r['createdAt'])}'),
                      isThreeLine: true,
                      trailing: r['late'] is Map
                          ? Pill('متأخر', color: AdminColors.danger)
                          : Pill(_labels[status] ?? status, color: _statusColor(status)),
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
  late String _driverId = '${widget.request['driverId'] ?? ''}';
  late String _driverName = '${widget.request['driverName'] ?? ''}';
  late final costCtrl = TextEditingController(
      text: widget.request['finalCost'] == null ? '' : widget.request['finalCost'].toString());
  late final noteCtrl = TextEditingController(text: widget.request['adminNote']?.toString() ?? '');
  bool _saving = false;

  @override
  void dispose() {
    costCtrl.dispose();
    noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final r = widget.request;
    // يُرسل ما تغيّر فقط، فلا تُمسح قيمة حدّثها السائق أو مسؤول آخر.
    final body = <String, dynamic>{};
    if (_status != (r['status'] ?? 'pending')) body['status'] = _status;
    final note = noteCtrl.text.trim();
    if (note != '${r['adminNote'] ?? ''}'.trim()) body['adminNote'] = note;
    if (widget.kind == 'shipping') {
      if (_driverId != '${r['driverId'] ?? ''}') body['driverId'] = _driverId.isEmpty ? null : _driverId;
      final cost = costCtrl.text.trim();
      if (cost != '${r['finalCost'] ?? ''}') {
        if (cost.isEmpty) {
          body['finalCost'] = null;
        } else {
          final v = readNumber(context, 'التكلفة النهائية', cost, max: 10000000, decimal: true);
          if (v == null) return;
          body['finalCost'] = v;
        }
      }
    }
    if (body.isEmpty) return showMsg(context, 'لا توجد تغييرات');
    if (body['status'] == 'cancelled' &&
        !await confirm(context, 'إلغاء الطلب؟', 'سيصل إشعار الإلغاء إلى «${r['userName'] ?? 'العميل'}».', ok: 'إلغاء الطلب', danger: true)) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.patch('/api/admin/requests/${widget.kind}/${widget.request['id']}', body),
      success: body.containsKey('status') || body['driverId'] != null ? 'تم الحفظ وإشعار العميل' : 'تم الحفظ',
    );
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context);
  }

  Future<void> _pickDriver() async {
    final d = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AdminColors.surface,
      builder: (_) => _DriverPicker(session: widget.session),
    );
    if (d == null || !mounted) return;
    setState(() {
      _driverId = '${d['userId']}';
      _driverName = '${d['businessName'] ?? d['name'] ?? 'سائق'}';
    });
  }

  Widget _driverField() {
    final status = widget.request['status'];
    final ended = const ['delivered', 'cancelled'].contains(status);
    final has = _driverId.isNotEmpty || _driverName.isNotEmpty;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.local_shipping_rounded, color: AdminColors.info),
            const SizedBox(width: 10),
            Expanded(child: Text(has ? 'السائق: $_driverName' : 'لم يُعيَّن سائق', style: const TextStyle(fontWeight: FontWeight.w700))),
            // السيرفر يرفض إزالة السائق والشحنة في الطريق.
            if (_driverId.isNotEmpty && !ended && status != 'onTheWay')
              IconButton(
                tooltip: 'إزالة السائق',
                onPressed: () => setState(() {
                  _driverId = '';
                  _driverName = '';
                }),
                icon: const Icon(Icons.close_rounded, color: AdminColors.danger),
              ),
          ]),
          if (!ended) ...[
            const SizedBox(height: 6),
            OutlinedButton.icon(onPressed: _pickDriver, icon: const Icon(Icons.person_search_rounded), label: Text(has ? 'تغيير السائق' : 'اختيار سائق معتمد')),
          ],
        ]),
      ),
    );
  }

  /// تأخر المندوب: منذ متى، ومن يتابعه، وزر يوقف تذكير المشرفين.
  Widget _lateCard(Map<String, dynamic> late) {
    final by = '${late['ackBy'] ?? ''}';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: AdminColors.danger.withValues(alpha: 0.10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(late['stage'] == 'delivery' ? 'لم يسلّم المندوب الطلبية في وقتها' : 'لم يستلم المندوب الطلبية في وقتها',
              style: const TextStyle(fontWeight: FontWeight.w800)),
          Text('متأخر منذ ${fmtDate(late['since'])}', style: const TextStyle(color: AdminColors.muted)),
          const SizedBox(height: 6),
          if (by.isNotEmpty)
            Text('يتابعه: $by')
          else if (widget.session.can('requests.manage'))
            FilledButton.icon(
              onPressed: _saving
                  ? null
                  : () async {
                      setState(() => _saving = true);
                      final ok = await runAction(
                        context,
                        widget.session,
                        () => widget.session.api.post('/api/admin/requests/shipping/${widget.request['id']}/late-ack', {}),
                        success: 'سُجّلت متابعتك وتوقف التذكير',
                      );
                      if (mounted) setState(() => _saving = false);
                      if (ok && mounted) Navigator.pop(context);
                    },
              icon: const Icon(Icons.support_agent_rounded),
              label: const Text('أتابع هذا الطلب'),
            ),
        ]),
      ),
    );
  }

  /// رموز الطلب: إلغاؤها حين يتعذر إدخالها، أو إصدار رموز جديدة. الرمز نفسه لا يظهر هنا.
  Future<void> _codes(bool on) async {
    var reason = '';
    if (on) {
      if (!await confirm(context, 'إصدار رموز جديدة؟', 'يبطل أي رمز سابق، ويصل الرمز الجديد إلى صاحبه وحده.', ok: 'إصدار')) return;
    } else {
      final typed = await showDialog<String>(context: context, builder: (_) => const _CodesOffDialog());
      if (typed == null) return;
      reason = typed;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    final ok = await runAction(context, widget.session, () => widget.session.api.post('/api/admin/requests/shipping/${widget.request['id']}/codes', {'on': on, 'reason': reason}),
        success: on ? 'صدرت الرموز الجديدة' : 'أُلغيت رموز الطلب وأُشعر أطرافه');
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context);
  }

  Widget _codesCard(Map<String, dynamic> r) {
    final steps = asMap(r['codeSteps']);
    final on = [if (steps['pickup'] == true) r['service'] == 'ride' ? 'الركوب' : 'الاستلام', if (steps['delivery'] == true) r['service'] == 'ride' ? 'الوصول' : 'التسليم'];
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(on.isEmpty ? 'هذا الطلب بلا رموز' : 'رمز ${on.join(' و')} مفعّل', style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(onPressed: _saving ? null : () => _codes(true), icon: const Icon(Icons.pin_rounded), label: Text(on.isEmpty ? 'تفعيل الرموز' : 'رموز جديدة')),
            if (on.isNotEmpty) OutlinedButton.icon(onPressed: _saving ? null : () => _codes(false), icon: const Icon(Icons.lock_open_rounded, color: AdminColors.danger), label: const Text('إلغاء الرموز')),
          ]),
        ]),
      ),
    );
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
                        child: NetImage(u, width: 74, height: 74, error: const SizedBox(width: 74, child: Icon(Icons.broken_image_outlined))),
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
    final isCart = widget.kind == 'cart';
    final labels = _statusesOf(widget.kind);
    final canManage = widget.session.can('requests.manage');
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 96, child: Text(k, style: const TextStyle(color: AdminColors.muted))),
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
                    : isCart ? 'طلب سلة' : 'طلب شراء',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            if (isShip && r['late'] is Map) _lateCard(asMap(r['late'])),
            if (isShip && canManage && const ['pending', 'assigned', 'onTheWay'].contains(r['status'])) _codesCard(r),
            row('العميل', '${r['userName'] ?? ''}  ${ltr(r['phone'])}'),
            if (isShip) ...[
              row('الحمولة', '${r['itemTitle'] ?? ''}'),
              row('الدفع', 'كاش عند الاستلام • العمولة ${r['commissionPercent'] ?? '—'}%'),
              if (r['driverName'] != null && '${r['driverName']}'.isNotEmpty) row('السائق', '${r['driverName']} ${ltr(r['driverPhone'])}'),
              if (r['goodsTotal'] != null) row('قيمة طلب المتجر', '${fmtNum(r['goodsTotal'])} ر.س'),
              if (r['receipt'] case final Map x) ...[
                row('مبلغ الفاتورة', x['amount'] == r['goodsTotal'] ? '${fmtNum(x['amount'])} ر.س، مطابق للطلب' : '${fmtNum(x['amount'])} ر.س ⚠️ مختلف عن قيمة الطلب'),
                _photos('فاتورة المتجر من المندوب', x['photos']),
              ],
              // الطرد: الإفصاح والصور قبل وبعد التوصيل (أكواد التسليم سرية ولا تظهر للإدارة).
              if (r['parcel'] is Map) ...[
                row('محتوى الطرد', '${(r['parcel'] as Map)['contents'] ?? ''}'),
                row('المستلم', '${(r['parcel'] as Map)['recipientName'] ?? ''} ${ltr((r['parcel'] as Map)['recipientPhone'])}'),
                row('قابل للكسر', (r['parcel'] as Map)['fragile'] == true ? 'نعم' : 'لا'),
                if (((r['parcel'] as Map)['declaredValue'] as num? ?? 0) > 0)
                  row('القيمة المعلنة', '${fmtNum((r['parcel'] as Map)['declaredValue'])} ر.س'),
                _photos('صور الطرد من المرسل', (r['parcel'] as Map)['photos']),
                _photos('صور السائق عند الاستلام', r['pickupPhotos']),
                _photos('صور السائق عند التسليم', r['deliveryPhotos']),
              ],
              row('المركبة', vehicleNames[r['vehicle']] ?? '${r['vehicle']}'),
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
            ] else if (isCart) ...[
              for (final i in asMapList(r['items'])) row('${i['qty']} × ${fmtNum(i['price'])}', '${i['title']}'),
              row('المجموع', '${fmtNum(r['total'])} ر.س عند الاستلام'),
              row('المطعم أو المتجر', '${r['sellerName'] ?? ''}'),
              row('الاستلام', r['mode'] == 'pickup' ? 'من المطعم' : 'توصيل إلى ${_place(r['location'])}'),
              if ('${r['address'] ?? ''}'.isNotEmpty) row('العنوان', '${r['address']}'),
              if ((r['deliveryFee'] as num? ?? 0) > 0) row('أجرة المندوب', '${fmtNum(r['deliveryFee'])} ر.س'),
              if ('${r['shippingId'] ?? ''}'.isNotEmpty) row('التوصيل', 'مع مندوب، وتجده في «طلبات النقل» بالرقم ${r['shippingId']}'),
              if ('${r['reason'] ?? ''}'.isNotEmpty) row('سبب الاعتذار', '${r['reason']}'),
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
            if (asMap(isShip ? r['dropoff'] : r['location'])['lat'] != null) OutlinedButton.icon(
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
                if (widget.session.can('requests.assign')) ...[_driverField(), const SizedBox(height: 10)],
                TextField(
                  controller: costCtrl,
                  enabled: widget.session.can('requests.price'),
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'التكلفة النهائية (ر.س)'),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'ملاحظة للعميل (تصله مع تغيير الحالة)'),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save_rounded),
                label: Text(_saving ? 'جاري الحفظ...' : 'حفظ التحديث'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// اختيار سائق معتمد. من يملك «حسابات الأعمال» يرى قائمة المعتمدين،
/// وغيره يبحث بالاسم أو الرقم ويتحقق السيرفر من اعتماد السائق عند الحفظ.
class _DriverPicker extends StatefulWidget {
  final AdminSession session;
  const _DriverPicker({required this.session});

  @override
  State<_DriverPicker> createState() => _DriverPickerState();
}

class _DriverPickerState extends State<_DriverPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 12 + MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.6,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('اختيار سائق معتمد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
          const SizedBox(height: 10),
          if (!s.canAny(const ['partners.manage', 'partners.view']))
            Expanded(
              child: SingleChildScrollView(
                child: UserPickerField(
                  session: s,
                  label: 'ابحث عن السائق',
                  onSelected: (u) {
                    if (u != null) Navigator.pop(context, u);
                  },
                ),
              ),
            )
          else ...[
            TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'الاسم أو المدينة أو الجوال'),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Loader(
                session: s,
                load: () => s.api.get('/api/admin/partners?status=approved&type=driver'),
                builder: (context, d, _) {
                  final list = asMapList(d['partners']).where((p) => matchesArabic('${p['businessName']} ${p['city']} ${p['phone']}', _q)).toList();
                  if (list.isEmpty) return const EmptyView('لا يوجد سائقون معتمدون مطابقون', icon: Icons.local_shipping_outlined);
                  return ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final p = list[i];
                      return ListTile(
                        leading: Icon(Icons.local_shipping_rounded, color: p['online'] == true ? AdminColors.primary : AdminColors.muted),
                        title: Text('${p['businessName'] ?? 'سائق'}'),
                        subtitle: Text(['${p['city'] ?? ''}', ltr(p['phone']), p['online'] == true ? 'متصل الآن' : ''].where((x) => x.isNotEmpty).join(' • ')),
                        onTap: () => Navigator.pop(context, p),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

class _CodesOffDialog extends StatefulWidget {
  const _CodesOffDialog();

  @override
  State<_CodesOffDialog> createState() => _CodesOffDialogState();
}

class _CodesOffDialogState extends State<_CodesOffDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('إلغاء رموز الطلب'),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('يكمل السائق الطلب بتأكيده فقط. تأكد أولاً من الطرفين.'),
          const SizedBox(height: 10),
          TextField(controller: _reason, maxLength: 200, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'السبب', helperText: 'يُحفظ في سجل العمليات')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('رجوع')),
          FilledButton(onPressed: _reason.text.trim().length < 3 ? null : () => Navigator.pop(context, _reason.text.trim()), child: const Text('إلغاء الرموز')),
        ],
      );
}
