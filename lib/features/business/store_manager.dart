import '../../core/api_client.dart' show friendlyError;
import '../../core/ui_text.dart';
import '../../main.dart';
import '../media.dart';
import '../menu.dart';
import 'order_board.dart';
import 'order_screens_page.dart';
import 'stock_sale.dart';
import 'store_books.dart';
import '../rides/ride_request_page.dart' show MapPointPickerPage;
import '../shared/sale_tag.dart';
import '../shared/uia_widgets.dart';
import '../shared/uic_widgets.dart';
import '../ui_kit.dart';

typedef StoreSection = ({String name, String imageUrl});

Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : const {};
List<Map<String, dynamic>> _maps(Object? v) => [if (v is List) for (final x in v) if (x is Map) Map<String, dynamic>.from(x)];

/// متجر حساب أعمال كما يراه صاحبه أو موظفه: الأصناف والأقسام والموظفون، وما يحق له فقط.
class StoreData {
  final Map<String, dynamic> raw;
  final List<ListingItem> items;
  final Set<String> expired;
  StoreData(this.raw)
      : items = [for (final x in _maps(raw['items'])) if (ListingItem.fromJson(x) case final l?) l],
        expired = {for (final x in _maps(raw['items'])) if (x['expired'] == true) '${x['id']}'};

  Map<String, dynamic> get _store => _map(raw['store']);
  /// عرض الصنف كما كتبه المتجر، ولو انتهى موعده.
  Map<String, dynamic>? itemSale(String id) => _maps(raw['items']).where((x) => '${x['id']}' == id && x['itemSale'] is Map).map((x) => _map(x['itemSale'])).firstOrNull;
  String get ownerId => '${_store['ownerId'] ?? ''}';
  String get name => '${_store['name'] ?? ''}';
  String get logo => '${_store['logoUrl'] ?? ''}';
  String get type => '${_store['type'] ?? ''}';
  String get typeLabel => '${_store['typeLabel'] ?? ''}';
  bool get owner => raw['owner'] == true;
  bool get staffOn => raw['staffOn'] == true;
  late final perms = {if (raw['perms'] case final List l) for (final x in l) '$x'};
  bool can(String perm) => perms.contains(perm);
  /// تكلفة الصنف ونسبة ربحه، لصاحب المتجر فقط.
  Map<String, dynamic>? costOf(String id) => _map(raw['costs'])[id] is Map ? _map(_map(raw['costs'])[id]) : null;
  bool get costsOn => owner && setting('store.costsOn', true);
  bool get delivery => raw['delivery'] != false;
  bool get canAdd => can('items') && can('prices');
  late final sections = <StoreSection>[for (final s in _maps(raw['sections'])) (name: '${s['name']}', imageUrl: '${s['imageUrl'] ?? ''}')];
  List<Map<String, dynamic>> get staff => _maps(raw['staff']);
  Map<String, dynamic> get permLabels => _map(raw['permLabels']);
  int get pending => (raw['pending'] as num?)?.toInt() ?? 0;
  int get itemCost => (raw['itemCost'] as num?)?.toInt() ?? 0;
  int limit(String k, int fallback) => (_map(raw['limits'])[k] as num?)?.toInt() ?? fallback;
  GeoPoint? get location => GeoPoint.fromJson(raw['location']);
}

class StoreManager extends ChangeNotifier {
  final HarajState st;
  final String ownerId;
  StoreManager(this.st, this.ownerId);

  StoreData? data;
  String? error;
  bool _disposed = false;
  String get base => '/api/business/${Uri.encodeComponent(ownerId)}';

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> load() async {
    try {
      data = StoreData(await st.api.get(base));
      error = null;
    } catch (e) {
      error = friendlyError(e);
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> edit(String id, Map<String, dynamic> changes) async {
    await st.api.patch('/api/listings/${Uri.encodeComponent(id)}', changes);
    await load();
  }

  Future<void> remove(ListingItem item) async {
    await st.deleteMyListing(item);
    await load();
  }

  Future<void> saveSections(List<Map<String, dynamic>> list) async {
    await st.api.put('$base/sections', {'sections': list});
    await load();
  }

  Future<void> saveLocation(GeoPoint at) async {
    await st.api.put('$base/location', {'location': at.toJson()});
    await load();
  }

  /// استقبال الطلبات وساعات العمل وخصم المتجر.
  Future<void> saveShop(Map<String, dynamic> body) async {
    await st.api.patch(base, body);
    await load();
  }

  Future<void> invite(Map<String, dynamic> body) async {
    await st.api.post('$base/staff', body);
    await load();
  }

  Future<void> editStaff(String id, Map<String, dynamic> body) async {
    await st.api.patch('$base/staff/${Uri.encodeComponent(id)}', body);
    await load();
  }

  Future<void> removeStaff(String id) async {
    await st.api.delete('$base/staff/${Uri.encodeComponent(id)}');
    await load();
  }
}

/// إدارة المتجر: لصاحبه، ولموظفيه بما مُنح لكل منهم.
class StoreManagerPage extends StatefulWidget {
  final HarajState st;
  final String ownerId;
  const StoreManagerPage(this.st, {super.key, required this.ownerId});

  @override
  State<StoreManagerPage> createState() => _StoreManagerPageState();
}

class _StoreManagerPageState extends State<StoreManagerPage> {
  late final m = StoreManager(widget.st, widget.ownerId);
  String? _section;
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    m.load();
  }

  @override
  void dispose() {
    m.dispose();
    super.dispose();
  }

  Future<void> _run(String key, Future<void> Function() action, {String? done}) async {
    if (_busy.contains(key)) return;
    setState(() => _busy.add(key));
    await tryServer(context, action, done: done);
    if (mounted) setState(() => _busy.remove(key));
  }

  Future<void> _add(StoreData d) async {
    await Navigator.push(context, stateRoute(widget.st, () => AddListingPage(widget.st, store: d, onAdded: () => Navigator.maybePop(context))));
    await m.load();
  }

  Future<void> _leave(StoreData d) async {
    if (!await confirmAction(context, title: 'مغادرة المتجر', body: 'لن تستطيع إدارة هذا المتجر بعدها إلا بدعوة جديدة.', ok: 'مغادرة', danger: true) || !mounted) return;
    final ok = await tryServer(context, () => widget.st.api.post('/api/business/${Uri.encodeComponent(d.ownerId)}/leave', {}), done: 'غادرت المتجر');
    if (!ok || !mounted) return;
    Navigator.pop(context);
    await widget.st.refreshAccountStatus();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: m,
        builder: (context, _) {
          final d = m.data;
          if (d == null) {
            return Scaffold(
              appBar: AppBar(title: const Text('إدارة المتجر')),
              body: m.error == null ? const StateView.loading() : StateView.error(m.error!, m.load),
            );
          }
          final tabs = <(String, Widget)>[
            ('الأصناف', _items(context, d)),
            if (d.can('orders') || d.can('prices')) ('العمل والعروض', StoreHoursTab(m: m, store: d)),
            if (d.can('sales')) ('المبيعات والمخزون', StoreBooksTab(m: m, store: d)),
            if (d.can('debts') && setting('store.debtsOn', true)) ('المديونيات', StoreDebtsTab(st: m.st, base: m.base, owner: d.owner)),
            if (d.can('sections')) ('الأقسام', _sections(context, d)),
            if (d.owner && d.staffOn) ('الموظفون', _staff(context, d)),
          ];
          return DefaultTabController(
            length: tabs.length,
            child: Scaffold(
              appBar: AppBar(
                title: RawText(d.name),
                actions: [
                  if (d.can('orders'))
                    IconButton(
                      tooltip: 'الطلبات الواردة',
                      onPressed: () async {
                        await Navigator.push(context, stateRoute(widget.st, () => OrderBoardPage(widget.st, ownerId: d.ownerId)));
                        await m.load();
                      },
                      icon: Badge(isLabelVisible: d.pending > 0, label: RawText('${d.pending}'), child: const Icon(Icons.receipt_long_rounded)),
                    ),
                  if (!d.owner) IconButton(tooltip: 'مغادرة المتجر', onPressed: () => _leave(d), icon: const Icon(Icons.logout_rounded)),
                ],
                bottom: tabs.length < 2 ? null : TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [for (final t in tabs) Tab(text: t.$1)]),
              ),
              body: TabBarView(children: [for (final t in tabs) t.$2]),
            ),
          );
        },
      );

  Widget _list(List<Widget> children) => AppRefresh(
        onRefresh: m.load,
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: children),
      );

  // ── الأصناف ──
  Widget _items(BuildContext context, StoreData d) {
    final names = [for (final s in d.sections) s.name];
    if (_section != null && _section != '' && !names.contains(_section)) _section = null;
    final shown = [for (final l in d.items) if (_section == null || l.section == _section) l];
    final loose = names.isNotEmpty && d.items.any((l) => l.section.isEmpty);
    Widget chip(String label, String? value, {bool raw = false}) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: PickChip.of(raw ? RawText(label) : Text(label), selected: _section == value, onSelected: (_) => setState(() => _section = value)),
        );
    return _list([
      if (d.canAdd) FilledButton.icon(onPressed: () => _add(d), icon: const Icon(Icons.add_rounded), label: const Text('إضافة صنف')),
      if (d.owner) ...[
        const SizedBox(height: 8),
        MenuCard([
          MenuRow(Icons.place_rounded, 'موقع المتجر', () async {
            final at = await Navigator.push<GeoPoint>(
                context, MaterialPageRoute(builder: (_) => MapPointPickerPage(st: widget.st, initial: d.location ?? widget.st.userLocation, title: uiText('موقع المتجر')!)));
            if (at != null && mounted) await _run('location', () => m.saveLocation(at), done: 'حُفظ موقع المتجر');
          }, subtitle: d.location?.label ?? 'حدده مرة واحدة، فيُستخدم لكل صنف جديد'),
          if (setting('store.screensOn', true))
            MenuRow(Icons.tv_rounded, 'شاشات الطلبات', () => Navigator.push(context, stateRoute(widget.st, () => OrderScreensPage(widget.st, ownerId: d.ownerId))),
                subtitle: 'افتح طلبات المتجر على تابلت الكاشير أو المطبخ'),
        ]),
      ],
      if (names.isNotEmpty) ...[
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [chip('الكل', null), for (final n in names) chip(n, n, raw: true), if (loose) chip('بلا قسم', '')]),
        ),
      ],
      const SizedBox(height: 12),
      if (shown.isEmpty) const StateView.empty(Icons.restaurant_menu_rounded, 'لا توجد أصناف هنا بعد'),
      for (final l in shown) Padding(padding: EdgeInsets.only(bottom: fine('stGap')), child: _item(context, d, l)),
    ]);
  }

  Widget _item(BuildContext context, StoreData d, ListingItem l) {
    final p = context.palette;
    final active = l.status == 'active';
    final expired = d.expired.contains(l.id);
    final extras = l.menu?.groups.length ?? 0;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: d.can('items') || d.can('prices') || d.can('remove')
            ? () async {
                await Navigator.push(context, stateRoute(widget.st, () => ItemEditPage(m: m, store: d, item: l)));
              }
            : null,
        child: Padding(
          padding: EdgeInsets.all(fine('stPad')),
          child: Row(children: [
            Opacity(opacity: active ? 1 : 0.5, child: NetworkPhoto(url: l.primaryImage, width: fine('stPhoto'), height: fine('stPhoto'), borderRadius: BorderRadius.circular(fine('stPhotoRadius')))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                RawText(l.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txStrong.fine('stTitle')),
                Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [RawText(formatSar(l.displayPrice), style: context.txStrong.fine('stPrice', context.tint('stPriceInk') ?? p.primary)), OldPrice(l, size: 12)]),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  if (fineOn('stSection') && l.section.isNotEmpty) TagChip(l.section, raw: true),
                  if (fineOn('stSale') && l.sale != null) TagChip('خصم ${l.sale!.percent}%', color: p.danger),
                  if (fineOn('stStock') && l.stock != null) TagChip('المتبقي: ${l.stock}', color: l.stock! <= setting('store.lowStock', 5) ? p.danger : p.muted),
                  if (fineOn('stExtras') && extras > 0) TagChip('إضافات: $extras', color: p.gold),
                  if (expired) TagChip('انتهت مدته', color: p.danger) else if (!active) TagChip(l.status == 'sold' ? 'مباع' : 'غير متوفر', color: p.muted),
                ]),
              ]),
            ),
            if (d.can('items') && !l.isAuction && !expired && l.status != 'sold')
              Tooltip(
                message: uiText(active ? 'متوفر، اضغط لإيقافه' : 'غير متوفر، اضغط لإتاحته')!,
                child: Switch(
                  value: active,
                  onChanged: _busy.contains(l.id) ? null : (on) => _run(l.id, () => m.edit(l.id, {'status': on ? 'active' : 'paused'})),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  // ── الأقسام ──
  List<Map<String, dynamic>> _sectionJson(StoreData d) => [for (final s in d.sections) {'name': s.name, 'imageUrl': s.imageUrl}];

  Future<void> _editSection(StoreData d, [int? index]) async {
    final old = index == null ? null : d.sections[index];
    final ok = await showUiaSheet<bool>(
      context,
      builder: (_) => _SectionSheet(
        st: widget.st,
        section: old,
        save: (name, image) {
          final next = _sectionJson(d);
          final row = {'name': name, 'imageUrl': image, if (old != null) 'from': old.name};
          index == null ? next.add(row) : next[index] = row;
          return m.saveSections(next);
        },
      ),
    );
    if (ok == true && mounted) showAppSnack(context, 'حُفظ القسم');
  }

  Widget _sections(BuildContext context, StoreData d) {
    final p = context.palette;
    final busy = _busy.contains('sections');
    Future<void> put(List<Map<String, dynamic>> next) => _run('sections', () => m.saveSections(next));
    void move(int i, int by) {
      final next = _sectionJson(d);
      next.insert(i + by, next.removeAt(i));
      put(next);
    }

    return _list([
      if (d.sections.length < d.limit('sections', 20))
        FilledButton.icon(onPressed: busy ? null : () => _editSection(d), icon: const Icon(Icons.add_rounded), label: const Text('إضافة قسم')),
      const SizedBox(height: 12),
      if (d.sections.isEmpty) const StateView.empty(Icons.category_rounded, 'أضف أقسام متجرك، مثل: وجبات، مشروبات، عروض'),
      for (final (i, s) in d.sections.indexed)
        Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              AppAvatar(source: s.imageUrl, name: s.name, radius: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  RawText(s.name, style: context.txStrong),
                  Text('الأصناف: ${d.items.where((l) => l.section == s.name).length}', style: context.txSub),
                ]),
              ),
              Column(children: [
                InkResponse(
                    onTap: busy || i == 0 ? null : () => move(i, -1),
                    child: Tooltip(message: uiText('رفع القسم')!, child: Padding(padding: const EdgeInsets.all(4), child: Icon(Icons.keyboard_arrow_up_rounded, color: i == 0 ? p.border : p.ink)))),
                InkResponse(
                    onTap: busy || i == d.sections.length - 1 ? null : () => move(i, 1),
                    child: Tooltip(
                        message: uiText('إنزال القسم')!,
                        child: Padding(padding: const EdgeInsets.all(4), child: Icon(Icons.keyboard_arrow_down_rounded, color: i == d.sections.length - 1 ? p.border : p.ink)))),
              ]),
              IconButton(tooltip: 'تعديل القسم', onPressed: busy ? null : () => _editSection(d, i), icon: const Icon(Icons.edit_rounded)),
              IconButton(
                tooltip: 'حذف القسم',
                onPressed: busy
                    ? null
                    : () async {
                        if (await confirmAction(context, title: 'حذف القسم', body: 'تبقى أصنافه في المتجر بلا قسم.', ok: 'حذف', danger: true)) {
                          await put(_sectionJson(d)..removeAt(i));
                        }
                      },
                icon: Icon(Icons.delete_outline_rounded, color: p.danger),
              ),
            ]),
          ),
        ),
    ]);
  }

  // ── الموظفون ──
  Future<void> _editStaff(StoreData d, [Map<String, dynamic>? member]) async {
    final ok = await showUiaSheet<bool>(context, builder: (_) => _StaffSheet(m: m, store: d, member: member));
    if (ok == true && mounted) showAppSnack(context, member == null ? 'أُرسلت الدعوة، ويبدأ الموظف بعد قبولها' : 'تم الحفظ');
  }

  Widget _staff(BuildContext context, StoreData d) {
    final p = context.palette;
    final team = d.staff;
    return _list([
      const InfoNote(Icons.badge_rounded, 'لكل موظف حسابه الخاص برقمه وكلمة مروره، ويرى ما تمنحه له فقط. لا تعطِ أحداً كلمة مرورك.'),
      const SizedBox(height: 12),
      if (widget.st.may('manageStaff') && team.length < d.limit('staff', 10))
        FilledButton.icon(onPressed: () => _editStaff(d), icon: const Icon(Icons.person_add_alt_1_rounded), label: const Text('إضافة موظف')),
      const SizedBox(height: 12),
      if (team.isEmpty) const StateView.empty(Icons.groups_rounded, 'لم تضف موظفين بعد'),
      for (final e in team)
        Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                AppAvatar(source: '${e['avatarUrl'] ?? ''}', name: '${e['name']}', radius: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    RawText([e['name'], e['job']].where((x) => '${x ?? ''}'.isNotEmpty).join(' • '), style: context.txStrong),
                    RawText('${e['phone']}', textDirection: TextDirection.ltr, style: context.txSub),
                  ]),
                ),
                switch (e['status']) {
                  'active' => TagChip('يعمل', color: p.success),
                  'paused' => TagChip('موقوف', color: p.danger),
                  'declined' => TagChip('رفض الدعوة', color: p.danger),
                  _ => TagChip('بانتظار قبوله', color: p.gold),
                },
              ]),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if (e['perms'] case final List perms)
                  for (final x in perms) TagChip('${_map(d.permLabels['$x'])['label'] ?? x}'),
              ]),
              const SizedBox(height: 4),
              Wrap(spacing: 4, children: [
                TextButton(onPressed: () => _editStaff(d, e), child: const Text('تعديل')),
                if (e['status'] == 'active' || e['status'] == 'paused')
                  TextButton(
                    onPressed: () => _run('${e['id']}', () => m.editStaff('${e['id']}', {'active': e['status'] == 'paused'})),
                    child: Text(e['status'] == 'paused' ? 'تفعيل' : 'إيقاف'),
                  ),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: p.danger),
                  onPressed: () async {
                    if (await confirmAction(context, title: 'إزالة الموظف', body: 'ينقطع وصوله إلى المتجر فوراً.', ok: 'إزالة', danger: true)) {
                      await _run('${e['id']}', () => m.removeStaff('${e['id']}'), done: 'أُزيل الموظف');
                    }
                  },
                  child: const Text('إزالة'),
                ),
              ]),
            ]),
          ),
        ),
    ]);
  }
}

class _SectionSheet extends StatefulWidget {
  final HarajState st;
  final StoreSection? section;
  final Future<void> Function(String name, String imageUrl) save;
  const _SectionSheet({required this.st, required this.section, required this.save});

  @override
  State<_SectionSheet> createState() => _SectionSheetState();
}

class _SectionSheetState extends State<_SectionSheet> {
  late final _name = TextEditingController(text: widget.section?.name ?? '');
  late String _image = widget.section?.imageUrl ?? '';
  bool _uploading = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final bytes = await pickImageBytes(context);
    if (bytes == null || bytes.isEmpty || !mounted) return;
    setState(() => _uploading = true);
    await tryServer(context, () async => _image = await widget.st.uploadImage(bytes, contentType: imageMimeOf(bytes)));
    if (mounted) setState(() => _uploading = false);
  }

  @override
  Widget build(BuildContext context) => SheetBody(title: widget.section == null ? 'قسم جديد' : 'تعديل القسم', children: [
        Row(children: [
          AppAvatar(source: _image, name: _name.text, radius: 32),
          const SizedBox(width: 8),
          Flexible(
            child: TextButton.icon(onPressed: _uploading ? null : _pick, icon: const Icon(Icons.upload_rounded), label: Text(_uploading ? 'جاري الرفع...' : 'صورة القسم')),
          ),
          if (_image.isNotEmpty && !_uploading) TextButton(onPressed: () => setState(() => _image = ''), child: const Text('إزالة')),
        ]),
        const SizedBox(height: 12),
        TextField(controller: _name, maxLength: 30, decoration: const InputDecoration(labelText: 'اسم القسم', hintText: 'مثل: وجبات، مشروبات')),
        const SizedBox(height: 12),
        SheetSubmit(
          label: 'حفظ',
          icon: Icons.check_rounded,
          enabled: !_uploading,
          onSubmit: () async {
            final name = _name.text.trim();
            if (name.isEmpty) return 'اكتب اسم القسم';
            await widget.save(name, _image);
            return null;
          },
        ),
      ]);
}

class _StaffSheet extends StatefulWidget {
  final StoreManager m;
  final StoreData store;
  final Map<String, dynamic>? member;
  const _StaffSheet({required this.m, required this.store, this.member});

  @override
  State<_StaffSheet> createState() => _StaffSheetState();
}

class _StaffSheetState extends State<_StaffSheet> {
  late final _name = TextEditingController(text: '${widget.member?['name'] ?? ''}');
  late final _job = TextEditingController(text: '${widget.member?['job'] ?? ''}');
  final _phone = TextEditingController();
  late final _perms = {if (widget.member?['perms'] case final List l) for (final x in l) '$x' else ...const ['items', 'orders']};

  @override
  void dispose() {
    for (final c in [_name, _job, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final member = widget.member;
    return SheetBody(title: member == null ? 'إضافة موظف' : 'تعديل الموظف', children: [
      TextField(controller: _name, maxLength: 40, decoration: const InputDecoration(labelText: 'اسم الموظف', counterText: '')),
      const SizedBox(height: 12),
      if (member == null) ...[
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'رقم جوال الموظف', helperText: 'يدخل بهذا الرقم من حسابه، ثم يقبل دعوتك', helperMaxLines: 2),
        ),
        const SizedBox(height: 12),
      ],
      TextField(controller: _job, maxLength: 30, decoration: const InputDecoration(labelText: 'الوظيفة (اختياري)', hintText: 'كاشير، مشرف فرع', counterText: '')),
      const SectionTitle('ما الذي يستطيع فعله؟'),
      for (final e in widget.store.permLabels.entries)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${_map(e.value)['label']}'),
          subtitle: Text('${_map(e.value)['help']}'),
          value: _perms.contains(e.key),
          onChanged: (v) => setState(() => v == true ? _perms.add(e.key) : _perms.remove(e.key)),
        ),
      Text('إضافة صنف جديد تحتاج «الأصناف» و«الأسعار» معاً، ويُخصم سعر النشر من رصيدك.', style: context.txSub),
      const SizedBox(height: 12),
      SheetSubmit(
        label: member == null ? 'إرسال الدعوة' : 'حفظ',
        icon: member == null ? Icons.send_rounded : Icons.check_rounded,
        onSubmit: () async {
          if (_name.text.trim().length < 2) return 'اكتب اسم الموظف';
          if (_perms.isEmpty) return 'اختر صلاحية واحدة على الأقل';
          final body = {'name': _name.text.trim(), 'job': _job.text.trim(), 'perms': [..._perms]};
          if (member != null) {
            await widget.m.editStaff('${member['id']}', body);
            return null;
          }
          final phone = normalizeDigits(_phone.text).trim();
          if (phone.length < 7) return 'اكتب رقم الجوال صحيحاً';
          await widget.m.invite({...body, 'phone': phone, 'country': widget.m.st.countryIso});
          return null;
        },
      ),
    ]);
  }
}

/// تعديل صنف كاملاً: الاسم والسعر والقسم والصور والمكونات والمقبلات.
class ItemEditPage extends StatefulWidget {
  final StoreManager m;
  final StoreData store;
  final ListingItem item;
  const ItemEditPage({super.key, required this.m, required this.store, required this.item});

  @override
  State<ItemEditPage> createState() => _ItemEditPageState();
}

class _ItemEditPageState extends State<ItemEditPage> {
  late final _title = TextEditingController(text: widget.item.title);
  late final _price = TextEditingController(text: widget.item.priceSar == widget.item.priceSar.roundToDouble() ? widget.item.priceSar.toStringAsFixed(0) : '${widget.item.priceSar}');
  late final _desc = TextEditingController(text: widget.item.description);
  late String _section = widget.item.section;
  final _media = GlobalKey<ListingMediaPickerState>();
  final _menu = GlobalKey<MenuEditorState>();
  final _offer = GlobalKey<StockSaleFieldsState>();
  final _cost = GlobalKey<CostFieldsState>();
  bool _busy = false;
  late final _photos = widget.item.gallery.isEmpty && widget.item.imageUrl.isNotEmpty ? [widget.item.imageUrl] : widget.item.gallery;

  @override
  void dispose() {
    for (final c in [_title, _price, _desc]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final item = widget.item;
    final out = <String, dynamic>{};
    final price = double.tryParse(normalizeDigits(_price.text).replaceAll(',', '').trim());
    final problem = (price == null || price <= 0 ? 'أدخل سعراً صحيحاً بالريال' : null) ?? _cost.currentState?.validate() ?? _offer.currentState?.validate(price!) ?? _media.currentState?.validate() ?? _menu.currentState?.validate();
    if (problem != null) return showAppSnack(context, problem, error: true);
    if (_title.text.trim() != item.title) out['title'] = _title.text.trim();
    if (price != item.priceSar) out['priceSar'] = price;
    if (_desc.text.trim() != item.description) out['description'] = _desc.text.trim();
    if (_section != item.section) out['section'] = _section;
    final photos = _media.currentState?.photoUrls;
    if (photos != null && photos.join(' ') != _photos.join(' ')) out['images'] = photos;
    out.addAll(_offer.currentState?.changes ?? const {});
    out.addAll(_cost.currentState?.changes ?? const {});
    if (_menu.currentState?.changed == true) out['menu'] = _menu.currentState!.value;
    if (out.isEmpty) return Navigator.pop(context);
    setState(() => _busy = true);
    final ok = await tryServer(context, () => widget.m.edit(item.id, out), done: 'تم حفظ التعديلات');
    if (!mounted) return;
    ok ? Navigator.pop(context) : setState(() => _busy = false);
  }

  Future<void> _remove() async {
    if (!await confirmAction(context, title: 'حذف الصنف', body: 'يُحذف نهائياً من متجرك. لإخفائه مؤقتاً أوقف «متوفر».', ok: 'حذف', danger: true) || !mounted) return;
    setState(() => _busy = true);
    final ok = await tryServer(context, () => widget.m.remove(widget.item), done: 'حُذف الصنف');
    if (!mounted) return;
    ok ? Navigator.pop(context) : setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.store;
    final items = d.can('items'), prices = d.can('prices');
    final names = [for (final s in d.sections) s.name];
    const gap = SizedBox(height: 12);
    return Scaffold(
      appBar: AppBar(
        title: const Text('تعديل الصنف'),
        actions: [
          if (d.can('remove')) IconButton(tooltip: 'حذف الصنف', onPressed: _busy ? null : _remove, icon: Icon(Icons.delete_outline_rounded, color: context.palette.danger)),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(controller: _title, enabled: items, maxLength: setting('listings.titleMax', 100), decoration: const InputDecoration(labelText: 'اسم الصنف')),
          if (d.costsOn && !widget.item.isAuction) CostFields(key: _cost, price: _price, initial: d.costOf(widget.item.id)),
          TextField(
            controller: _price,
            enabled: prices,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: d.costsOn ? 'سعر البيع (ر.س)' : 'السعر (ر.س)'),
          ),
          if (!widget.item.isAuction) StockSaleFields(key: _offer, raw: d.itemSale(widget.item.id), stock: widget.item.stock, items: items, prices: prices),
          if (names.isNotEmpty) ...[
            gap,
            DropdownButtonFormField<String>(
              initialValue: names.contains(_section) ? _section : '',
              decoration: const InputDecoration(labelText: 'قسم المتجر', prefixIcon: Icon(Icons.category_rounded)),
              items: [const DropdownMenuItem(value: '', child: Text('بلا قسم')), for (final n in names) DropdownMenuItem(value: n, child: RawText(n))],
              onChanged: items ? (v) => setState(() => _section = v ?? '') : null,
            ),
          ],
          gap,
          TextField(
            controller: _desc,
            enabled: items,
            minLines: 2,
            maxLines: 5,
            maxLength: setting('listings.descMax', 2000),
            decoration: const InputDecoration(labelText: 'الوصف', alignLabelWithHint: true),
          ),
          if (items) ListingMediaPicker(key: _media, st: widget.m.st, minPhotos: d.limit('photos', 1), videoMode: 'off', initial: _photos),
          MenuEditor(key: _menu, initial: widget.item.menu, items: items, prices: prices, maxGroups: d.limit('groups', 8), maxOptions: d.limit('options', 20)),
          const SizedBox(height: 16),
          if (items || prices) BusyButton(onPressed: _save, busy: _busy, icon: Icons.check_rounded, label: 'حفظ التعديلات'),
        ]),
      ),
    );
  }
}

/// متاجر أعمل فيها ودعوات العمل، في «حسابي». لا تظهر لمن ليس موظفاً.
class StoreWorkCard extends StatelessWidget {
  final HarajState st;
  const StoreWorkCard(this.st, {super.key});

  Future<void> _answer(BuildContext context, Map<String, dynamic> invite, bool accept) async {
    final ok = await tryServer(context, () => st.api.post('/api/business/invites/${Uri.encodeComponent('${invite['id']}')}', {'accept': accept}),
        done: accept ? 'انضممت إلى فريق المتجر' : 'رفضت الدعوة');
    await st.refreshAccountStatus();
    if (ok && accept && context.mounted) await Navigator.push(context, stateRoute(st, () => StoreManagerPage(st, ownerId: '${invite['ownerId']}')));
  }

  @override
  Widget build(BuildContext context) {
    final jobs = _maps(st.storeWork['jobs']), invites = _maps(st.storeWork['invites']);
    if (jobs.isEmpty && invites.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionTitle('عملي في المتاجر'),
      for (final i in invites)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                AppAvatar(source: '${i['logoUrl'] ?? ''}', name: '${i['name']}', radius: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    RawText('${i['name']}', style: context.txStrong),
                    Text('يدعوك للعمل في متجره', style: context.txSub),
                  ]),
                ),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: FilledButton(onPressed: () => _answer(context, i, true), child: const Text('قبول'))),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton(onPressed: () => _answer(context, i, false), child: const Text('رفض'))),
              ]),
            ]),
          ),
        ),
      if (jobs.isNotEmpty)
        MenuCard([
          for (final j in jobs)
            ListTile(
              leading: AppAvatar(source: '${j['logoUrl'] ?? ''}', name: '${j['name']}', radius: 20),
              title: RawText('${j['name']}'),
              subtitle: '${j['job'] ?? ''}'.isEmpty ? const Text('إدارة المتجر') : RawText('${j['job']}'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.push(context, stateRoute(st, () => StoreManagerPage(st, ownerId: '${j['ownerId']}'))),
            ),
        ]),
    ]);
  }
}
