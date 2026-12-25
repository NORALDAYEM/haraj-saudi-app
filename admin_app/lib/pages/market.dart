import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../nav.dart';
import '../session.dart';
import '../ui.dart';
import 'users.dart' show askText, readNumber;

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
  late String _status = NavArgs.of('listings', 'status') ?? 'active';

  /// من التقارير: دولة أو قسم أو نوع محدد.
  late Map<String, String> _report = {for (final k in const ['country', 'category', 'only', 'days']) if (NavArgs.of('listings', k) case final String v) k: v};
  late final String _reportLabel = NavArgs.of('listings', 'label') ?? '';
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
        if (_report.isNotEmpty)
          ReportFilterChip(_reportLabel, onClear: () {
            setState(() => _report = const {});
            _key.currentState?.reload();
          }),
        Expanded(
          child: Loader(
            key: _key,
            session: widget.session,
            cacheKey: () => 'listings|$_status|$_q|$_report',
            load: () => widget.session.api.get(
                '/api/admin/listings?status=$_status&q=${Uri.encodeQueryComponent(_q)}${_report.entries.map((e) => '&${e.key}=${Uri.encodeQueryComponent(e.value)}').join()}'),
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
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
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

  String get _path => '/api/admin/listings/${Uri.encodeComponent(widget.listing['id'].toString())}';
  String get _title => '${widget.listing['title'] ?? ''}';

  /// عملية واحدة في كل مرة، وتُغلق اللوحة بعد نجاحها.
  Future<void> _run(Future<void> Function() call, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await runAction(context, widget.session, call, success: success);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _patch(Map<String, dynamic> body, String success) {
    final note = noteCtrl.text.trim();
    // الملاحظة لصاحب listings.notes، أو مع الإخفاء، ولا تُرسل إن لم تتغير.
    final s = widget.session;
    final hiding = body['status'] == 'hidden' && s.can('listings.manage');
    final changed = (hiding || s.can('listings.notes')) && note != '${widget.listing['adminNote'] ?? ''}'.trim();
    if (body.isEmpty && !changed) {
      showMsg(context, 'لم تتغير الملاحظة');
      return Future.value();
    }
    return _run(() => widget.session.api.patch(_path, {...body, if (changed) 'adminNote': note}), success);
  }

  Future<void> _feature() async {
    final days = await askText(context, 'تمييز الإعلان', label: 'عدد الأيام', body: 'من 1 إلى 365 يوماً، بلا خصم من رصيد البائع.', ok: 'تمييز');
    if (days == null || !mounted) return;
    final n = readNumber(context, 'عدد الأيام', days, min: 1, max: 365);
    if (n != null) await _patch({'featuredDays': n}, 'تم تمييز الإعلان $n يوماً');
  }

  Future<void> _bids() => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.75,
          child: Loader(
            session: widget.session,
            load: () => widget.session.api.get('$_path/bids'),
            builder: (context, d, reload) {
              final bids = asMapList(d['bids']);
              if (bids.isEmpty) return const EmptyView('لا توجد مزايدات بعد', icon: Icons.gavel_rounded);
              return ListView(padding: const EdgeInsets.all(14), children: [
                Text('${{for (final b in bids) b['userId']}.length} مزايد • ${bids.length} مزايدة', style: const TextStyle(fontWeight: FontWeight.w800)),
                for (final b in bids)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: AdminAvatar(url: '${b['avatarUrl'] ?? ''}', name: '${b['name'] ?? ''}', radius: 20),
                    title: Text('${b['name'] ?? ''}'),
                    subtitle: Text(fmtDate(b['at'])),
                    trailing: Text('${fmtNum(b['amount'])} ر.س', style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
              ]);
            },
          ),
        ),
      );

  Future<void> _edit() async {
    final body = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _EditListingDialog(listing: widget.listing, session: widget.session));
    if (body != null && mounted) await _patch(body, 'تم تعديل الإعلان');
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'حذف الإعلان؟', 'سيُحذف «$_title» نهائياً ويصل إشعار لصاحبه «${widget.listing['seller']}».', ok: 'حذف', danger: true) || !mounted) return;
    await _run(() => widget.session.api.delete(_path), 'حُذف الإعلان');
  }

  Future<void> _cancelAuction() async {
    if (!await confirm(context, 'إلغاء المزاد؟', 'سيتحول «$_title» إلى إعلان عادي بسعره الحالي.', ok: 'إلغاء المزاد', danger: true) || !mounted) return;
    await _run(() => widget.session.api.delete('$_path/auction'), 'أُلغي المزاد وبقي الإعلان');
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.listing;
    final s = widget.session;
    final hidden = l['rawStatus'] == 'hidden';
    final featured = l['isFeatured'] == true;
    final auction = asMap(l['auction']);
    final bids = (auction['bidCount'] as num?)?.toInt() ?? 0;
    // السيرفر يرفض إلغاء مزاد جارٍ عليه مزايدات أو حذفه.
    final locked = auction['open'] == true && bids > 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 16, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('البائع: ${l['seller']} ${ltr(l['phone'])}', style: const TextStyle(color: AdminColors.muted)),
            SelectableText('رقم الإعلان: ${ltr(l['id'])}', style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
            if ((l['description']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(l['description'].toString()),
            ],
            if (s.can('listings.notes') || (s.can('listings.manage') && !hidden)) ...[
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'ملاحظة للبائع (تصله عند الإخفاء)'),
              ),
              if (s.can('listings.notes')) ...[
                const SizedBox(height: 8),
                ActionButton(label: 'حفظ الملاحظة فقط', icon: Icons.note_alt_rounded, outlined: true, onPressed: _busy ? null : () => _patch(const {}, 'حُفظت الملاحظة')),
              ],
            ],
            if (s.can(hidden ? 'listings.restore' : 'listings.manage')) ...[
              const SizedBox(height: 12),
              ActionButton(
                label: hidden ? 'إظهار الإعلان' : 'إخفاء الإعلان',
                icon: hidden ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                danger: !hidden,
                onPressed: _busy
                    ? null
                    : () => _patch({'status': hidden ? 'active' : 'hidden'},
                        hidden ? 'تمت إعادة الإعلان للظهور' : 'تم إخفاء الإعلان وإشعار البائع'),
              ),
            ],
            if (s.can('listings.feature')) ...[
              const SizedBox(height: 8),
              ActionButton(
                label: featured ? 'إلغاء التمييز' : 'تمييز بعدد أيام تكتبه',
                icon: featured ? Icons.star_border_rounded : Icons.star_rounded,
                outlined: true,
                onPressed: _busy ? null : featured ? () => _patch({'featuredDays': 0}, 'تم إلغاء التمييز') : _feature,
              ),
            ],
            if (s.can('listings.edit') || s.can('listings.price')) ...[
              const SizedBox(height: 8),
              ActionButton(label: 'تعديل الإعلان', icon: Icons.edit_rounded, outlined: true, onPressed: _busy ? null : _edit),
            ],
            if (l['isAuction'] == true && s.can('auctions.bidders')) ...[
              const SizedBox(height: 8),
              ActionButton(label: 'المزايدون ($bids)', icon: Icons.groups_rounded, outlined: true, onPressed: _bids),
            ],
            if (l['isAuction'] == true && !locked && s.can('auctions.cancel')) ...[
              const SizedBox(height: 8),
              ActionButton(label: 'إلغاء المزاد', icon: Icons.gavel_rounded, outlined: true, danger: true, onPressed: _busy ? null : _cancelAuction),
            ],
            if (s.can('listings.delete') && !locked) ...[
              const SizedBox(height: 8),
              ActionButton(label: 'حذف الإعلان', icon: Icons.delete_outline_rounded, outlined: true, danger: true, onPressed: _busy ? null : _delete),
            ],
          ],
        ),
      ),
    );
  }
}

/// تعديل عنوان الإعلان ووصفه وسعره. يعيد المتغير فقط.
class _EditListingDialog extends StatefulWidget {
  final Map<String, dynamic> listing;
  final AdminSession session;
  const _EditListingDialog({required this.listing, required this.session});

  @override
  State<_EditListingDialog> createState() => _EditListingDialogState();
}

class _EditListingDialogState extends State<_EditListingDialog> {
  late final _title = TextEditingController(text: '${widget.listing['title'] ?? ''}');
  late final _desc = TextEditingController(text: '${widget.listing['description'] ?? ''}');
  late final _price = TextEditingController(text: '${widget.listing['priceSar'] ?? ''}');
  late final bool _hasBids = ((asMap(widget.listing['auction'])['bidCount'] as num?) ?? 0) > 0;
  late final bool _priceLocked = _hasBids || !widget.session.can('listings.price');
  late final bool _textLocked = !widget.session.can('listings.edit');

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _price.dispose();
    super.dispose();
  }

  void _submit() {
    final l = widget.listing;
    final title = _title.text.trim();
    if (title.isEmpty) return showMsg(context, 'اكتب عنوان الإعلان', error: true);
    final body = <String, dynamic>{
      if (title != '${l['title'] ?? ''}') 'title': title,
      if (_desc.text.trim() != '${l['description'] ?? ''}'.trim()) 'description': _desc.text.trim(),
    };
    if (!_priceLocked) {
      final price = readNumber(context, 'السعر', _price.text, min: 1, max: 1000000000, decimal: true);
      if (price == null) return;
      if (price != l['priceSar']) body['priceSar'] = price;
    }
    Navigator.pop(context, body.isEmpty ? null : body);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('تعديل الإعلان'),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(controller: _title, enabled: !_textLocked, decoration: const InputDecoration(labelText: 'العنوان')),
          const SizedBox(height: 10),
          TextField(controller: _desc, enabled: !_textLocked, minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: 'الوصف', alignLabelWithHint: true)),
          const SizedBox(height: 10),
          TextField(
            controller: _price,
            enabled: !_priceLocked,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: 'السعر', suffixText: 'ر.س', helperText: _hasBids ? 'لا يتغير بعد وجود مزايدات' : _priceLocked ? 'لا تملك صلاحية تغيير السعر' : null),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(onPressed: _submit, child: const Text('حفظ')),
        ],
      );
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
  late String _status = NavArgs.of('kyc', 'status') ?? 'pending';
  final _key = GlobalKey<LoaderState>();

  Future<void> _review(Map<String, dynamic> item, bool approve) async {
    String note = '';
    if (!approve) {
      final r = await askText(context, 'رفض توثيق «${item['name']}»', label: 'سبب الرفض (يصل للمستخدم)', ok: 'رفض', danger: true);
      if (r == null) return;
      note = r;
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
            cacheKey: () => '/api/admin/kyc?status=$_status',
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
                                child: Text('${k['name']}  ${ltr(k['phone'])}',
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
                              child: Text('نفس رقم الهوية موثق لحساب آخر',
                                  style: TextStyle(color: AdminColors.danger, fontWeight: FontWeight.w700)),
                            ),
                          if ((k['note']?.toString() ?? '').isNotEmpty)
                            Text('ملاحظة: ${k['note']}', style: const TextStyle(color: AdminColors.muted)),
                          if (widget.session.can('kyc.documents')) _KycAttachments(session: widget.session, item: k),
                          if (pending && widget.session.can('kyc.review')) ...[
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: ActionButton(label: 'توثيق', icon: Icons.check_rounded, onPressed: () => _review(k, true)),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ActionButton(label: 'رفض', icon: Icons.close_rounded, outlined: true, danger: true, onPressed: () => _review(k, false)),
                                ),
                              ],
                            ),
                          ],
                          if (k['status'] == 'verified' && widget.session.can('kyc.revoke')) ...[
                            const SizedBox(height: 10),
                            ActionButton(label: 'سحب التوثيق', icon: Icons.gpp_bad_rounded, outlined: true, danger: true, onPressed: () => _review(k, false)),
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


/// مرفقات التوثيق (خاصة): تُحمّل بتوكن المسؤول لأن السيرفر لا يعرضها للعامة.
class _KycAttachments extends StatelessWidget {
  final AdminSession session;
  final Map<String, dynamic> item;
  const _KycAttachments({required this.session, required this.item});

  String _abs(String url) => url.startsWith('http') ? url : '${session.api.baseUrl}$url';

  @override
  Widget build(BuildContext context) {
    final doc = item['documentUrl']?.toString() ?? '';
    final video = item['selfieVideoUrl']?.toString() ?? '';
    final code = item['livenessCode']?.toString() ?? '';
    if (doc.isEmpty && video.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: 6),
        child: Text('بدون مرفقات', style: TextStyle(color: AdminColors.muted, fontSize: 12)),
      );
    }
    final headers = {if (session.api.token != null) 'Authorization': 'Bearer ${session.api.token}'};
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          if (doc.isNotEmpty)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: const Text('صورة المستند')),
                      backgroundColor: Colors.black,
                      body: InteractiveViewer(
                        maxScale: 5,
                        child: Center(child: Image.network(_abs(doc), headers: headers)),
                      ),
                    ),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: AspectRatio(
                    aspectRatio: 1.6,
                    child: NetImage(
                      _abs(doc),
                      headers: headers,
                      error: const ColoredBox(
                        color: AdminColors.card,
                        child: Center(child: Icon(Icons.broken_image_outlined)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (doc.isNotEmpty && video.isNotEmpty) const SizedBox(width: 10),
          if (video.isNotEmpty)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => _KycVideoPage(url: _abs(video), headers: headers, code: code)),
                ),
                child: AspectRatio(
                  aspectRatio: 1.6,
                  child: Container(
                    decoration: BoxDecoration(
                      color: AdminColors.card,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AdminColors.border),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.play_circle_fill_rounded, size: 42, color: AdminColors.primary),
                        const SizedBox(height: 4),
                        const Text('فيديو التحقق الحي', style: TextStyle(fontWeight: FontWeight.w700)),
                        if (code.isNotEmpty)
                          Text('الرمز المطلوب: $code', style: const TextStyle(color: AdminColors.gold, fontSize: 12)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _KycVideoPage extends StatefulWidget {
  final String url;
  final Map<String, String> headers;
  final String code;
  const _KycVideoPage({required this.url, required this.headers, required this.code});

  @override
  State<_KycVideoPage> createState() => _KycVideoPageState();
}

class _KycVideoPageState extends State<_KycVideoPage> {
  late final VideoPlayerController _c =
      VideoPlayerController.networkUrl(Uri.parse(widget.url), httpHeaders: widget.headers);
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _c.initialize().then((_) {
      if (!mounted) return;
      setState(() {});
      _c.play();
    }).catchError((_) {
      if (mounted) setState(() => _failed = true);
    });
    _c.addListener(_tick);
  }

  void _tick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_tick);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: const Text('فيديو التحقق الحي')),
      body: Column(
        children: [
          if (widget.code.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              color: AdminColors.card,
              child: Text('تأكد أن الشخص يقول الرمز ${widget.code} ويدير رأسه، وأن وجهه يطابق صورة المستند.',
                  textAlign: TextAlign.center),
            ),
          Expanded(
            child: Center(
              child: _failed
                  ? const Text('تعذر تشغيل الفيديو')
                  : !_c.value.isInitialized
                      ? const CircularProgressIndicator()
                      : AspectRatio(aspectRatio: _c.value.aspectRatio, child: VideoPlayer(_c)),
            ),
          ),
          if (_c.value.isInitialized)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  IconButton(
                    tooltip: _c.value.isPlaying ? 'إيقاف مؤقت' : 'تشغيل',
                    icon: Icon(_c.value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: Colors.white, size: 32),
                    onPressed: () => _c.value.isPlaying ? _c.pause() : _c.play(),
                  ),
                  Expanded(child: VideoProgressIndicator(_c, allowScrubbing: true)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
