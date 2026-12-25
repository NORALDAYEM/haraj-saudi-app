import '../core/ui_text.dart';
import '../core/app_icons.dart';

import '../main.dart';
import 'address_picker.dart' show AddressField;
import 'chats_page.dart' show ChatThreadPage;
import 'feature_days.dart';
import 'jobs/cv_pages.dart';
import 'promote.dart';
import 'publish_sheet.dart';
import 'requests_pages.dart' show ensureSignedIn;
import 'shared/uia_widgets.dart';
import 'ui_kit.dart';
import 'user_profile_page.dart';

/// بيانات قسم الوظائف الثابتة (الأنواع والتصنيفات والخبرة) من السيرفر مع قيم احتياطية.
class JobsMeta {
  Map<String, String> categories = const {
    'sales': 'مبيعات وتسويق',
    'drivers': 'سائقون وتوصيل',
    'tech': 'تقنية وبرمجة',
    'admin': 'إدارة وسكرتارية',
    'accounting': 'محاسبة ومالية',
    'engineering': 'هندسة',
    'medical': 'صحة وتمريض',
    'education': 'تعليم وتدريب',
    'hospitality': 'مطاعم وضيافة',
    'crafts': 'حرف وصيانة',
    'security': 'حراسة وأمن',
    'design': 'تصميم وإعلام',
    'other': 'أخرى',
  };
  Map<String, String> types = const {
    'full': 'دوام كامل',
    'part': 'دوام جزئي',
    'remote': 'عن بُعد',
    'contract': 'عقد مؤقت',
    'freelance': 'عمل حر',
    'training': 'تدريب',
  };
  Map<String, String> experience = const {
    'none': 'بدون خبرة',
    'junior': 'سنة إلى سنتين',
    'mid': '3 إلى 5 سنوات',
    'senior': 'أكثر من 5 سنوات',
  };
  int postCost = 0;
  int seekerPostCost = 5;
  int featureCost = 30;
  int featureDays = 7;
  int bumpCost = 5;

  /// القيمة الظاهرة في القائمة: المعطّلة من الإدارة تُترك فارغة ليختار غيرها، والافتراضية المعطّلة تصبح الأولى.
  static String? shown(Map<String, String> list, String v, String fallback) =>
      list.containsKey(v) ? v : (v == fallback ? list.keys.firstOrNull : null);

  static final JobsMeta instance = JobsMeta();
  static bool _loaded = false;

  static Future<JobsMeta> load(HarajState st, {bool refresh = false}) async {
    if (_loaded && !refresh) return instance;
    try {
      final d = await st.api.get('/api/jobs/meta');
      Map<String, String> m(Object? raw) => raw is Map ? {for (final e in raw.entries) e.key.toString(): e.value.toString()} : const {};
      final c = m(d['categories']);
      final t = m(d['types']);
      final e = m(d['experience']);
      if (c.isNotEmpty) instance.categories = c;
      if (t.isNotEmpty) instance.types = t;
      if (e.isNotEmpty) instance.experience = e;
      int n(String k, int def) => (d[k] as num?)?.toInt() ?? def;
      instance.postCost = n('postCostCoins', 0);
      instance.seekerPostCost = n('seekerPostCostCoins', instance.seekerPostCost);
      instance.featureCost = n('featureCostCoins', instance.featureCost);
      instance.featureDays = n('featureDays', instance.featureDays);
      instance.bumpCost = n('bumpCostCoins', instance.bumpCost);
      _loaded = true;
    } catch (_) {}
    return instance;
  }
}

IconData jobCategoryIcon(String id) => switch (id) {
      'sales' => Icons.trending_up_rounded,
      'drivers' => Icons.local_shipping_rounded,
      'tech' => Icons.computer_rounded,
      'admin' => Icons.badge_rounded,
      'accounting' => Icons.calculate_rounded,
      'engineering' => Icons.engineering_rounded,
      'medical' => Icons.medical_services_rounded,
      'education' => Icons.school_rounded,
      'hospitality' => Icons.restaurant_rounded,
      'crafts' => Icons.handyman_rounded,
      'security' => Icons.security_rounded,
      'design' => Icons.palette_rounded,
      _ => Icons.work_rounded,
    };

String salaryText(Map j) {
  if (j['kind'] == 'seeker') {
    final want = (j['salaryMin'] as num?)?.toInt() ?? 0;
    return want > 0 ? 'الراتب المتوقع: ${sarText(want)}' : 'الراتب قابل للتفاوض';
  }
  if (j['salaryHidden'] == true) return 'الراتب حسب الخبرة';
  final min = (j['salaryMin'] as num?)?.toInt() ?? 0;
  final max = (j['salaryMax'] as num?)?.toInt() ?? 0;
  if (min == 0 && max == 0) return 'الراتب يحدد بالمقابلة';
  if (max == 0) return 'من ${sarText(min)}';
  if (min == 0) return 'حتى ${sarText(max)}';
  return '${sarText(min).replaceAll(' ر.س', '')} – ${sarText(max)}';
}

String _ago(Object? iso) {
  final t = DateTime.tryParse(iso?.toString() ?? '');
  return t == null ? '' : formatAgo(t.toLocal());
}

/// قسم الوظائف: إعلانات وظائف شاغرة، وإعلانات باحثين عن عمل، والبحث في السير الذاتية.
class JobsPage extends StatefulWidget {
  final HarajState st;

  /// القائمة التي تُفتح أولاً: offer أو seeker أو cv.
  final String tab;
  const JobsPage(this.st, {super.key, this.tab = ''});

  @override
  State<JobsPage> createState() => _JobsPageState();
}

class _JobsPageState extends State<JobsPage> {
  final _offers = GlobalKey<_JobsFeedState>();
  final _seekers = GlobalKey<_JobsFeedState>();

  HarajState get st => widget.st;

  @override
  void initState() {
    super.initState();
    JobsMeta.load(st, refresh: true).then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _add() async {
    if (!await ensureSignedIn(context, st)) return;
    if (!mounted) return;
    final kind = await pickJobKind(context, st);
    if (kind == null || !mounted) return;
    if (await editJob(context, st, kind)) {
      (kind == 'seeker' ? _seekers : _offers).currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final kinds = st.jobKinds;
    final withCandidates = st.enableCandidates && st.shows('jobs.candidates');
    final all = <String, (Tab, Widget)>{
      'offer': (
        const Tab(text: 'وظائف شاغرة'),
        JobsFeed(key: _offers, st: st, kind: 'offer'),
      ),
      if (kinds.contains('seeker'))
        'seeker': (
          const Tab(text: 'باحثون عن عمل'),
          JobsFeed(key: _seekers, st: st, kind: 'seeker'),
        ),
      if (withCandidates)
        'cv': (
          const Tab(text: 'السير الذاتية'),
          CandidatesView(st),
        ),
    };
    final ids = [for (final id in st.control.visibleIds('jobs.tabs')) if (all.containsKey(id) && (id != 'offer' || kinds.contains(id))) id];
    if (ids.isEmpty) ids.add('offer');
    final tabs = [for (final id in ids) all[id]!];
    final scaffold = Scaffold(
      appBar: AppBar(
        title: const Text('الوظائف'),
        actions: [
          if (!st.isGuest) CoinBalanceChip(st),
          if (!st.isGuest)
            IconButton(
              tooltip: 'إعلاناتي وطلباتي وسيري الذاتية',
              onPressed: () => Navigator.push(context, stateRoute(st, () => MyJobsPage(st))),
              icon: const Icon(Icons.folder_shared_rounded),
            ),
        ],
        bottom: tabs.length > 1 ? TabBar(isScrollable: true, tabAlignment: TabAlignment.center, tabs: [for (final t in tabs) t.$1]) : null,
      ),
      // النشر من زر الإضافة في الشريط السفلي، وهذا الزر بديله إن أخفته الإدارة.
      floatingActionButton: !st.may('postJob') || st.layoutIds('nav.tabs').contains('add') ? null : FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add_rounded),
        label: const Text('أضف إعلاناً'),
      ),
      body: tabs.length > 1 ? TabBarView(children: [for (final t in tabs) t.$2]) : tabs.first.$2,
    );
    return tabs.length > 1 ? DefaultTabController(length: tabs.length, initialIndex: ids.contains(widget.tab) ? ids.indexOf(widget.tab) : 0, child: scaffold) : scaffold;
  }
}

/// قائمة إعلانات نوع واحد (وظائف شاغرة أو باحثون عن عمل) مع البحث والتصفية.
class JobsFeed extends StatefulWidget {
  final HarajState st;
  final String kind;
  const JobsFeed({super.key, required this.st, required this.kind});

  @override
  State<JobsFeed> createState() => _JobsFeedState();
}

class _JobsFeedState extends State<JobsFeed> with AutomaticKeepAliveClientMixin {
  final _q = TextEditingController();
  JobsMeta _meta = JobsMeta.instance;
  List<Map<String, dynamic>> _jobs = const [];
  bool _loading = true;
  bool _more = false;
  int _page = 0; // تبدأ صفحات السيرفر من الصفر
  int _total = 0;
  String? _error;
  String _cat = '';
  String _type = '';
  bool _myCity = false;
  int _seq = 0;

  HarajState get st => widget.st;
  bool get _seekers => widget.kind == 'seeker';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    JobsMeta.load(st).then((m) {
      if (mounted) setState(() => _meta = m);
    });
    _load();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> reload() => _load();

  /// [next] يضيف الصفحة التالية، وإلا تبدأ القائمة من جديد.
  Future<void> _load({bool next = false}) async {
    if (next && _loading) return;
    final seq = ++_seq;
    final page = next ? _page + 1 : 0;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final city = st.userLocation?.city ?? '';
      final qs = <String, String>{
        if (_seekers) 'kind': 'seeker',
        if (_q.text.trim().isNotEmpty) 'q': _q.text.trim(),
        if (_cat.isNotEmpty) 'category': _cat,
        if (_type.isNotEmpty) 'type': _type,
        if (_myCity && city.isNotEmpty) 'city': city,
        if (page > 0) 'page': '$page',
      };
      final d = await st.api.get(Uri(path: '/api/jobs', queryParameters: qs.isEmpty ? null : qs).toString());
      if (!mounted || seq != _seq) return;
      final list = _maps(d['jobs']);
      setState(() {
        final seen = {for (final j in _jobs) j['id']};
        _jobs = next ? [..._jobs, ...list.where((j) => !seen.contains(j['id']))] : list;
        _page = page;
        _more = d['hasMore'] == true;
        _total = (d['total'] as num?)?.toInt() ?? _jobs.length;
      });
    } catch (e) {
      if (mounted && seq == _seq) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final p = context.palette;
    final strip = fineText('jobPicks') == 'strip';
    final picked = <(Widget, VoidCallback)>[
      if (_cat.isNotEmpty) (Text(_meta.categories[_cat] ?? _cat), () => _cat = ''),
      if (_type.isNotEmpty) (Text(_meta.types[_type] ?? _type), () => _type = ''),
      if (_myCity && _place.isNotEmpty) (Text('في $_place'), () => _myCity = false),
    ];
    return AppRefresh(
        onRefresh: _load,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(st.homeSideMargin, 8, st.homeSideMargin, 0),
                child: Row(children: [
                  Expanded(
                    child: CompactSearch(controller: _q, hint: _seekers ? 'ابحث عن مسمى أو مهارة أو مدينة' : 'ابحث بالمسمى أو الشركة أو المدينة', onSearch: _load),
                  ),
                  const SizedBox(width: 8),
                  _filterButton(p),
                ]),
              ),
            ),
            if (strip || picked.isNotEmpty)
              SliverToBoxAdapter(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.fromLTRB(st.homeSideMargin, 8, st.homeSideMargin, 0),
                  child: Row(children: [
                    for (final (label, clear) in picked) ...[
                      _SmallChip(label: label, on: true, icon: Icons.close_rounded, onTap: () => _pick(clear)),
                      const SizedBox(width: 6),
                    ],
                    if (strip)
                      for (final e in _meta.categories.entries)
                        if (e.key != _cat) ...[
                          _SmallChip(label: Text(e.value), icon: jobCategoryIcon(e.key), onTap: () => _pick(() => _cat = e.key)),
                          const SizedBox(width: 6),
                        ],
                  ]),
                ),
              ),
            if (_loading && _jobs.isEmpty)
              const SliverFillRemaining(hasScrollBody: false, child: StateView.loading())
            else if (_error != null && _jobs.isEmpty)
              SliverFillRemaining(hasScrollBody: false, child: StateView.error(_error!, _load))
            else if (_jobs.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: StateView.empty(
                  _seekers ? Icons.person_off_rounded : Icons.work_off_rounded,
                  _seekers
                      ? st.tx('jobs.seekersEmpty', 'لا توجد إعلانات باحثين عن عمل حالياً')
                      : st.tx('jobs.empty', 'لا توجد وظائف مطابقة حالياً'),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(st.homeSideMargin, 10, st.homeSideMargin, 96),
                sliver: SliverList.separated(
                  itemCount: _jobs.length + 1,
                  separatorBuilder: (_, __) => SizedBox(height: fine('jobGap')),
                  itemBuilder: (_, i) => i == _jobs.length
                      ? _footer()
                      : JobCard(
                    job: _jobs[i],
                    onTap: () async {
                      final changed = await Navigator.push<bool>(
                          context, stateRoute(st, () => JobDetailPage(st, jobId: _jobs[i]['id'].toString())));
                      // نعيد التحميل عند التغيير فقط، حتى لا يفقد المستخدم موضعه في القائمة.
                      if (changed == true) _load();
                    },
                  ),
                ),
              ),
          ],
        ),
    );
  }

  Widget _footer() {
    if (_error != null) {
      return InfoNote(Icons.cloud_off_rounded, _error!,
          color: context.palette.danger, trailing: TextButton(onPressed: () => _load(next: _more), child: const Text('إعادة المحاولة')));
    }
    if (!_more) return const SizedBox.shrink();
    return OutlinedButton(
      onPressed: _loading ? null : () => _load(next: true),
      child: Text(_loading ? 'جاري التحميل...' : 'عرض المزيد (${_jobs.length} من $_total)'),
    );
  }

  String get _place => st.userLocation?.city ?? '';

  void _pick(VoidCallback change) {
    setState(change);
    _load();
  }

  Widget _filterButton(HarajPalette p) {
    final count = [_cat.isNotEmpty, _type.isNotEmpty, _myCity && _place.isNotEmpty].where((x) => x).length;
    final h = compactHeight(context);
    return Badge(
      isLabelVisible: count > 0,
      backgroundColor: p.danger,
      label: Text('$count'),
      child: Tooltip(
        message: 'تصفية الوظائف',
        child: Material(
          color: count > 0 ? p.primary : p.card,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(fine('jobFieldRadius')), side: BorderSide(color: count > 0 ? p.primary : p.border)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: _openFilters, child: SizedBox(width: h, height: h, child: Icon(Icons.tune_rounded, size: 20, color: count > 0 ? Colors.white : p.primary))),
        ),
      ),
    );
  }

  Future<void> _openFilters() => showUiaSheet<void>(
        context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) {
          void pick(VoidCallback change) {
            _pick(change);
            refresh(() {});
          }

          Widget group(String title, List<Widget> chips) => Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: context.txStrong),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: chips),
                ]),
              );
          return SheetBody(title: 'تصفية الوظائف', children: [
            group('المجال', [
              _SmallChip(label: const Text('الكل'), on: _cat.isEmpty, onTap: () => pick(() => _cat = '')),
              for (final e in _meta.categories.entries)
                _SmallChip(label: Text(e.value), icon: jobCategoryIcon(e.key), on: _cat == e.key, onTap: () => pick(() => _cat = _cat == e.key ? '' : e.key)),
            ]),
            group('نوع الدوام', [
              _SmallChip(label: const Text('الكل'), on: _type.isEmpty, onTap: () => pick(() => _type = '')),
              for (final e in _meta.types.entries) _SmallChip(label: Text(e.value), on: _type == e.key, onTap: () => pick(() => _type = _type == e.key ? '' : e.key)),
            ]),
            if (_place.isNotEmpty)
              group('المكان', [
                _SmallChip(label: const Text('كل المدن'), on: !_myCity, onTap: () => pick(() => _myCity = false)),
                _SmallChip(label: Text('في $_place'), icon: Icons.place_rounded, on: _myCity, onTap: () => pick(() => _myCity = true)),
              ]),
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('عرض النتائج')),
          ]);
        }),
      );
}

/// ارتفاع خانة البحث المختصرة وزر التصفية بجوارها، ويزيد مع حجم خط الجهاز.
double compactHeight(BuildContext context) => fine('jobFieldHeight') * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);

/// خانة بحث من سطر واحد قليل الارتفاع، حتى تبقى المساحة للنتائج.
class CompactSearch extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final VoidCallback onSearch;
  const CompactSearch({super.key, required this.controller, required this.hint, required this.onSearch});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = context.txBody.copyWith(fontSize: fine('jobFieldText'), height: 1.2);
    final line = OutlineInputBorder(borderRadius: BorderRadius.circular(fine('jobFieldRadius')), borderSide: BorderSide(color: p.border));
    return SizedBox(
      height: compactHeight(context),
      child: ValueListenableBuilder(
        valueListenable: controller,
        builder: (context, v, _) => TextField(
          controller: controller,
          textInputAction: TextInputAction.search,
          textAlignVertical: TextAlignVertical.center,
          onSubmitted: (_) => onSearch(),
          style: style,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: style.copyWith(color: p.muted),
            hintMaxLines: 1,
            isDense: true,
            filled: true,
            fillColor: p.card,
            contentPadding: EdgeInsets.zero,
            border: line,
            enabledBorder: line,
            prefixIcon: Icon(Icons.search_rounded, size: 20, color: p.muted),
            suffixIcon: v.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'مسح البحث',
                    padding: EdgeInsets.zero,
                    onPressed: () {
                      controller.clear();
                      onSearch();
                    },
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
          ),
        ),
      ),
    );
  }
}

class _SmallChip extends StatelessWidget {
  final Widget label;
  final IconData? icon;
  final bool on;
  final VoidCallback onTap;
  const _SmallChip({required this.label, this.icon, this.on = false, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final size = fine('jobChipText');
    final ink = on ? Colors.white : p.ink;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? p.primary : p.card,
        shape: StadiumBorder(side: BorderSide(color: on ? p.primary : p.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: fine('jobChipHeight') * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[Icon(icon, size: size + 3, color: on ? ink : p.primary), const SizedBox(width: 5)],
                DefaultTextStyle.merge(style: TextStyle(fontSize: size, height: 1.2, color: ink, fontWeight: FontWeight.w700), child: label),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

List<Map<String, dynamic>> _maps(Object? raw) =>
    (raw as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

/// بطاقة وظيفة: الشعار، المسمى، الجهة، الراتب، النوع والمدينة والخبرة، والوقت.
class JobCard extends StatelessWidget {
  final Map<String, dynamic> job;
  final VoidCallback? onTap;
  final Widget? trailing;
  const JobCard({super.key, required this.job, this.onTap, this.trailing});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final emp = job['employer'] is Map ? job['employer'] as Map : const {};
    final featured = job['featured'] == true;
    final seeker = job['kind'] == 'seeker';
    final applied = job['applied'] is Map ? job['applied'] as Map : null;
    final status = job['status']?.toString() ?? 'active';
    final statusText = switch (status) {
      'active' => null,
      'expired' => 'منتهية',
      'closed' => 'مغلقة',
      _ => 'مخفية',
    };
    return MotionBox(
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: featured ? p.gold : p.border, width: featured ? 1.5 : 1),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (seeker)
                      AppAvatar(source: '${emp['avatarUrl'] ?? ''}', name: '${emp['name'] ?? ''}', radius: 24)
                    else
                      _Logo(url: '${job['logoUrl'] ?? ''}', category: '${job['category'] ?? ''}'),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          RawText('${job['title']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txCard),
                          _EmployerLine(job, emp),
                        ],
                      ),
                    ),
                    if (trailing != null) trailing!,
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (featured) TagChip('مميز', icon: Icons.star_rounded, color: p.gold, solid: true),
                  if ('${job['typeLabel'] ?? ''}'.isNotEmpty) TagChip('${job['typeLabel']}', icon: Icons.schedule_rounded, ink: p.ink),
                  if ('${job['city'] ?? ''}'.isNotEmpty) TagChip('${job['city']}', icon: Icons.place_rounded, ink: p.ink, raw: true),
                  if ('${job['experienceLabel'] ?? ''}'.isNotEmpty)
                    TagChip('${job['experienceLabel']}', icon: Icons.timeline_rounded, ink: p.ink),
                  if (applied != null)
                    TagChip('تقدمت • ${applied['statusLabel'] ?? ''}', icon: Icons.check_rounded)
                  else if (statusText != null)
                    TagChip(statusText, color: p.danger),
                ]),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.payments_rounded, size: 20, color: p.success),
                    const SizedBox(width: 8),
                    Expanded(child: Text(salaryText(job), style: context.txStrong.copyWith(color: p.success))),
                    const SizedBox(width: 8),
                    Text(_ago(job['createdAt']), style: context.txSub),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// اسم الجهة، أو اسم الباحث عن عمل، مع علامة التوثيق.
class _EmployerLine extends StatelessWidget {
  final Map job;
  final Map emp;
  const _EmployerLine(this.job, this.emp);

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Flexible(
            child: RawText(
              job['kind'] == 'seeker' ? '${emp['name'] ?? ''} • ${uiText('باحث عن عمل')}' : '${job['company'] ?? ''}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.txSub,
            ),
          ),
          if (emp['verified'] == true) ...[
            const SizedBox(width: 4),
            Icon(Icons.verified_rounded, size: 16, color: context.palette.verifiedBlue),
          ],
        ],
      );
}

class _Logo extends StatelessWidget {
  final String url;
  final String category;
  const _Logo({required this.url, required this.category});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 48,
        height: 48,
        color: p.primary.withValues(alpha: 0.12),
        child: url.startsWith('https://')
            ? Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Icon(jobCategoryIcon(category), color: p.primary))
            : Icon(jobCategoryIcon(category), color: p.primary, size: 26),
      ),
    );
  }
}

/// تفاصيل الوظيفة والتقديم عليها، أو إدارتها لصاحبها.
class JobDetailPage extends StatefulWidget {
  final HarajState st;
  final String jobId;
  const JobDetailPage(this.st, {super.key, required this.jobId});

  @override
  State<JobDetailPage> createState() => _JobDetailPageState();
}

class _JobDetailPageState extends State<JobDetailPage> {
  Map<String, dynamic>? _job;
  String? _error;
  bool _busy = false;
  // تعيد القائمة تحميل نفسها عند الرجوع إن تغيّر الإعلان هنا.
  bool _changed = false;

  HarajState get st => widget.st;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final d = await st.api.get('/api/jobs/${Uri.encodeComponent(widget.jobId)}');
      if (mounted) setState(() => _job = Map<String, dynamic>.from(d['job'] as Map));
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _apply() async {
    if (!await ensureSignedIn(context, st)) return;
    if (!mounted) return;
    // السيرة الذاتية المحفوظة (الافتراضية مختارة مسبقاً).
    final cvId = await pickCvForApply(context, st);
    if (cvId == null || !mounted) return;
    final meta = JobsMeta.instance;
    final msg = TextEditingController();
    var exp = 'none';
    final ok = await showUiaSheet<bool>(
      context,
      builder: (ctx) => SheetBody(
        title: 'التقديم على الوظيفة',
        subtitle: 'يصل طلبك لصاحب العمل مع رقم جوالك ليتواصل معك.',
        children: [
          RawText('${_job?['title']}', style: ctx.txStrong),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: JobsMeta.shown(meta.experience, exp, 'none'),
            decoration: const InputDecoration(labelText: 'سنوات الخبرة'),
            items: _items(meta.experience),
            onChanged: (v) => exp = v ?? 'none',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: msg,
            maxLines: 4,
            maxLength: setting('jobs.applyMax', 1500),
            decoration: const InputDecoration(
              labelText: 'نبذة عنك ولماذا تناسب الوظيفة',
              hintText: 'مثال: خبرة سنتين في المبيعات الميدانية، ولدي رخصة قيادة',
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.send_rounded),
            label: const Text('إرسال الطلب'),
          ),
        ],
      ),
    );
    final text = msg.text.trim();
    msg.dispose();
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await st.api.post('/api/jobs/${Uri.encodeComponent(widget.jobId)}/apply', {'message': text, 'experience': exp, 'cvId': cvId});
      if (!mounted) return;
      _changed = true;
      showAppSnack(context, 'تم إرسال طلبك لصاحب العمل ✅');
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// باحث عن عمل: مراسلته مباشرة من إعلانه.
  Future<void> _contact() async {
    final j = _job;
    if (j == null) return;
    if (!await ensureSignedIn(context, st)) return;
    final emp = j['employer'] is Map ? j['employer'] as Map : const {};
    final uid = (emp['id'] ?? '').toString();
    if (uid.isEmpty || !mounted) return;
    setState(() => _busy = true);
    try {
      final id = await st.openDirectChat(uid, jobId: widget.jobId);
      if (!mounted) return;
      await Navigator.push(context, stateRoute(st, () => ChatThreadPage(st, threadId: id, title: (emp['name'] ?? '').toString())));
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// تمييز الإعلان أو رفعه لأعلى القائمة بالعملات الذهبية.
  Future<void> _promote(String what) async {
    final meta = await JobsMeta.load(st, refresh: true);
    if (!mounted) return;
    final feature = what == 'feature';
    final seeker = _job?['kind'] == 'seeker';
    Map<String, dynamic>? body = const {};
    if (feature) {
      body = await confirmFeature(context, st,
          extend: _job?['featured'] == true,
          base: meta.featureCost,
          span: meta.featureDays,
          job: true,
          benefit: uiText(seeker ? 'يظهر إعلانك أول القائمة بإطار ذهبي، فيراه أصحاب العمل قبل غيره.' : 'يظهر إعلانك أول القائمة بإطار ذهبي، فيصلك متقدمون أكثر.')!);
    } else if (!await confirmCoinPurchase(
      context,
      st,
      title: 'رفع الإعلان لأعلى',
      description: 'يعود إعلانك لأول القائمة كأنه نُشر الآن.',
      cost: meta.bumpCost,
      icon: Icons.keyboard_double_arrow_up_rounded,
      confirmLabel: 'ارفع إعلاني',
    )) {
      return;
    }
    if (body == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final d = await st.api.post('/api/jobs/${Uri.encodeComponent(widget.jobId)}/$what', body);
      st.applyCoinBalance(d);
      if (!mounted) return;
      _changed = true;
      showAppSnack(context, feature ? 'تم تمييز إعلانك ⭐' : 'رُفع إعلانك لأعلى القائمة ⬆️');
      await _load();
    } catch (e) {
      if (mounted) showCoinError(context, st, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setStatus(String status) async {
    if (status == 'deleted' &&
        !await confirmAction(context,
            title: 'حذف الإعلان', body: 'يُحذف الإعلان نهائياً ولا يمكن استعادته.', ok: 'حذف', danger: true)) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      if (status == 'deleted') {
        await st.api.delete('/api/jobs/${Uri.encodeComponent(widget.jobId)}');
        if (mounted) {
          showAppSnack(context, 'حُذفت الوظيفة');
          Navigator.pop(context, true);
        }
        return;
      }
      await st.api.patch('/api/jobs/${Uri.encodeComponent(widget.jobId)}', {'status': status});
      _changed = true;
      if (mounted) showAppSnack(context, status == 'closed' ? 'أُغلقت الوظيفة' : 'أُعيد نشر الوظيفة');
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final j = _job;
    if (j == null) {
      return Scaffold(
        appBar: AppBar(),
        body: _error == null ? const StateView.loading() : StateView.error(_error!, _load),
      );
    }
    final emp = j['employer'] is Map ? j['employer'] as Map : const {};
    final mine = j['mine'] == true;
    final seeker = j['kind'] == 'seeker';
    final cv = j['cv'] is Map ? Map<String, dynamic>.from(j['cv'] as Map) : null;
    final applied = j['applied'] is Map ? j['applied'] as Map : null;
    final status = j['status']?.toString() ?? 'active';
    final reqs = [for (final x in (j['requirements'] as List? ?? const [])) x.toString()];
    final bens = [for (final x in (j['benefits'] as List? ?? const [])) x.toString()];
    final phone = (j['contactPhone'] ?? '').toString();
    Widget section(String title, List<Widget> children) =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [SectionTitle(title), ...children]);
    final page = Scaffold(
      appBar: AppBar(
        title: Text(seeker ? 'إعلان باحث عن عمل' : 'تفاصيل الوظيفة'),
        actions: [
          if (mine)
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'edit') {
                  final ok = await Navigator.push<bool>(context, stateRoute(st, () => JobEditorPage(st, job: j, kind: seeker ? 'seeker' : 'offer')));
                  if (ok == true) {
                    _changed = true;
                    _load();
                  }
                } else {
                  _setStatus(v);
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: Text('تعديل')),
                if (status == 'active') PopupMenuItem(value: 'closed', child: Text(seeker ? 'إيقاف الإعلان' : 'إغلاق التقديم')),
                if (status == 'closed' || status == 'expired') const PopupMenuItem(value: 'active', child: Text('إعادة النشر')),
                PopupMenuItem(value: 'deleted', child: Text(seeker ? 'حذف الإعلان' : 'حذف الوظيفة')),
              ],
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (seeker)
                AppAvatar(source: '${emp['avatarUrl'] ?? ''}', name: '${emp['name'] ?? ''}', radius: 24)
              else
                _Logo(url: '${j['logoUrl'] ?? ''}', category: '${j['category'] ?? ''}'),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  RawText('${j['title']}', style: context.txTitle),
                  _EmployerLine(j, emp),
                  const SizedBox(height: 4),
                  Text(seeker ? '${_ago(j['createdAt'])} • ${j['views'] ?? 0} مشاهدة' : '${_ago(j['createdAt'])} • ${j['views'] ?? 0} مشاهدة • ${j['applicants'] ?? 0} متقدم',
                      style: context.txSub),
                ]),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(colors: [p.primaryDark, p.primary]),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(seeker ? 'الراتب المتوقع' : 'الراتب', style: context.txSub.copyWith(color: Colors.white)),
              Text(salaryText(j).replaceFirst('الراتب المتوقع: ', ''), style: context.txTitle.copyWith(color: Colors.white)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final t in [j['typeLabel'], j['categoryLabel'], j['experienceLabel'], j['city']])
                  if ('${t ?? ''}'.isNotEmpty) TagChip('$t', color: Colors.white, ink: Colors.white, raw: true),
              ]),
            ]),
          ),
          // صاحب الإعلان: أدوات الترويج بالعملات ظاهرة مباشرة.
          if (mine && status == 'active' && st.shows('jobs.promote'))
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: EvenGrid(columns: 2, children: [
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _promote('feature'),
                  icon: Icon(Icons.workspace_premium_rounded, size: 20, color: p.gold),
                  label: Text('${j['featured'] == true ? 'تمديد التمييز' : 'تمييز الإعلان'} • ${JobsMeta.instance.featureCost} عملة'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _promote('bump'),
                  icon: Icon(Icons.keyboard_double_arrow_up_rounded, size: 20, color: p.gold),
                  label: Text('رفع لأعلى • ${JobsMeta.instance.bumpCost} عملة'),
                ),
              ]),
            ),
          section(seeker ? 'نبذة عني وخبراتي' : 'وصف الوظيفة', [RawText('${j['description']}', style: context.txBody)]),
          if (seeker && cv != null)
            section(
              'السيرة الذاتية',
              [Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: AppIcon(Icons.description_rounded, color: p.primary),
                  title: RawText('${cv['headline'] ?? cv['title'] ?? ''}'.trim().isEmpty ? 'السيرة الذاتية' : '${cv['headline'] ?? cv['title']}',
                      style: context.txStrong),
                  subtitle: Text([
                    if ((cv['years'] ?? 0) != 0) '${cv['years']} سنوات خبرة',
                    ...[for (final x in (cv['skills'] as List? ?? const [])) x.toString()].take(4),
                  ].join(' • ')),
                  trailing: st.enableCandidates && !mine ? const Icon(Icons.chevron_right_rounded) : null,
                  onTap: st.enableCandidates && !mine
                      ? () => Navigator.push(context, stateRoute(st, () => CandidateDetailPage(st, id: cv['id'].toString())))
                      : null,
                ),
              )],
            ),
          if (reqs.isNotEmpty) section('المتطلبات', [for (final r in reqs) IconLine(Icons.check_circle_outline_rounded, r, raw: true)]),
          if (bens.isNotEmpty) section('المزايا', [for (final b in bens) IconLine(Icons.card_giftcard_rounded, b, raw: true)]),
          section(
            seeker ? 'صاحب الإعلان' : 'صاحب العمل',
            [ListTile(
              contentPadding: EdgeInsets.zero,
              leading: AppAvatar(source: (emp['avatarUrl'] ?? '').toString(), name: (emp['name'] ?? '').toString()),
              title: Row(children: [
                Flexible(child: RawText('${emp['name'] ?? ''}', style: context.txStrong)),
                if (emp['verified'] == true) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.verified_rounded, size: 16, color: p.verifiedBlue),
                ],
              ]),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: emp['id'] == null
                  ? null
                  : () => Navigator.push(
                        context,
                        stateRoute(st, () => UserProfilePage(st,
                            userId: emp['id'].toString(), name: (emp['name'] ?? '').toString(), avatar: (emp['avatarUrl'] ?? '').toString())),
                      ),
            )],
          ),
        ],
      ),
      bottomNavigationBar: seeker && mine ? null : SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: mine
              ? BusyButton(
                  onPressed: () => Navigator.push(
                      context, stateRoute(st, () => ApplicantsPage(st, jobId: widget.jobId, title: '${j['title']}'))),
                  icon: Icons.groups_rounded,
                  label: 'المتقدمون (${j['applicants'] ?? 0})',
                )
              : seeker
                  ? BusyButton(
                      onPressed: status != 'active' ? null : _contact,
                      busy: _busy,
                      icon: Icons.chat_rounded,
                      label: status != 'active' ? 'الإعلان متوقف' : 'راسله الآن',
                    )
                  : Row(children: [
                      if (phone.isNotEmpty) ...[
                        IconButton.filledTonal(
                          tooltip: 'اتصال بصاحب العمل',
                          onPressed: () => contactPhone(context, phone),
                          icon: const Icon(Icons.call_rounded),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: BusyButton(
                          onPressed: applied != null || status != 'active' || !st.may('applyJob') ? null : _apply,
                          busy: _busy,
                          icon: applied != null ? Icons.check_circle_rounded : Icons.send_rounded,
                          label: applied != null
                              ? 'تقدمت • ${applied['statusLabel'] ?? ''}'
                              : status != 'active' || !st.may('applyJob')
                                  ? 'التقديم مغلق'
                                  : 'تقدّم الآن',
                        ),
                      ),
                    ]),
        ),
      ),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (done, _) {
        if (!done) Navigator.pop(context, _changed);
      },
      child: page,
    );
  }
}

/// عناصر قائمة منسدلة من خريطة معرّف ← اسم.
List<DropdownMenuItem<String>> _items(Map<String, String> m) =>
    [for (final e in m.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))];

/// نشر إعلان وظيفة شاغرة أو إعلان باحث عن عمل، أو تعديله.
class JobEditorPage extends StatefulWidget {
  final HarajState st;
  final Map<String, dynamic>? job;
  /// offer: وظيفة شاغرة، seeker: باحث عن عمل.
  final String kind;
  const JobEditorPage(this.st, {super.key, this.job, this.kind = 'offer'});

  @override
  State<JobEditorPage> createState() => _JobEditorPageState();
}

class _JobEditorPageState extends State<JobEditorPage> {
  late final Map<String, dynamic> _j = widget.job ?? const {};
  late final _title = TextEditingController(text: (_j['title'] ?? '').toString());
  late final _company = TextEditingController(text: (_j['company'] ?? widget.st.userName).toString());
  late final _desc = TextEditingController(text: (_j['description'] ?? '').toString());
  late final _city = TextEditingController(text: (_j['city'] ?? widget.st.userLocation?.city ?? '').toString());
  late final _min = TextEditingController(text: ((_j['salaryMin'] ?? 0) == 0) ? '' : '${_j['salaryMin']}');
  late final _max = TextEditingController(text: ((_j['salaryMax'] ?? 0) == 0) ? '' : '${_j['salaryMax']}');
  late final _reqs = TextEditingController(text: [for (final x in (_j['requirements'] as List? ?? const [])) x].join('\n'));
  late final _bens = TextEditingController(text: [for (final x in (_j['benefits'] as List? ?? const [])) x].join('\n'));
  late String _cat = (_j['category'] ?? 'other').toString();
  late String _type = (_j['type'] ?? 'full').toString();
  late String _exp = (_j['experience'] ?? 'none').toString();
  late bool _hidden = _j['salaryHidden'] == true;
  // السيرفر يعيد رقم التواصل لصاحب الوظيفة فقط إن كان الاتصال مسموحاً.
  late bool _byPhone = _j['applyByPhone'] == true || '${_j['contactPhone'] ?? ''}'.isNotEmpty;
  bool _busy = false;
  late final bool _seeker = (widget.job?['kind'] ?? widget.kind) == 'seeker';
  late String _cvId = ((_j['cv'] is Map ? (_j['cv'] as Map)['id'] : null) ?? '').toString();
  List<Map<String, dynamic>> _cvs = const [];

  @override
  void initState() {
    super.initState();
    if (_seeker) _loadCvs();
  }

  Future<void> _loadCvs() async {
    try {
      final d = await widget.st.api.get('/api/me/cvs');
      final list = _maps(d['cvs']);
      if (!mounted) return;
      setState(() {
        _cvs = list;
        if (_cvId.isEmpty && widget.job == null) {
          final def = list.where((c) => c['isDefault'] == true).firstOrNull ?? list.firstOrNull;
          _cvId = (def?['id'] ?? '').toString();
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    for (final c in [_title, _company, _desc, _city, _min, _max, _reqs, _bens]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final body = {
      'kind': _seeker ? 'seeker' : 'offer',
      if (_seeker) 'cvId': _cvId,
      'title': _title.text.trim(),
      'company': _seeker ? '' : _company.text.trim(),
      'description': _desc.text.trim(),
      'category': _cat,
      'type': _type,
      'experience': _exp,
      'city': _city.text.trim(),
      'region': widget.st.userLocation?.region ?? '',
      'country': widget.st.countryIso,
      'salaryMin': int.tryParse(normalizeDigits(_min.text).trim()) ?? 0,
      'salaryMax': int.tryParse(normalizeDigits(_max.text).trim()) ?? 0,
      'salaryHidden': _hidden,
      'requirements': _reqs.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
      'benefits': _bens.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
      'applyByPhone': _byPhone,
    };
    setState(() => _busy = true);
    try {
      if (widget.job == null) {
        final d = await widget.st.api.post('/api/jobs', body);
        widget.st.applyCoinBalance(d);
      } else {
        await widget.st.api.patch('/api/jobs/${Uri.encodeComponent(widget.job!['id'].toString())}', body);
      }
      if (!mounted) return;
      showAppSnack(context, widget.job == null ? (_seeker ? 'نُشر إعلانك، سيراه أصحاب العمل ✅' : 'نُشرت الوظيفة ✅') : 'تم حفظ التعديلات');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showCoinError(context, widget.st, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final meta = JobsMeta.instance;
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.job == null ? (_seeker ? 'إعلان: أبحث عن عمل' : 'إعلان وظيفة شاغرة') : (_seeker ? 'تعديل إعلاني' : 'تعديل الوظيفة'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        children: [
          TextField(
              controller: _title,
              maxLength: setting('jobs.titleMax', 90),
              decoration: InputDecoration(
                labelText: _seeker ? 'المسمى أو المجال الذي تبحث عنه' : 'مسمى الوظيفة',
                hintText: _seeker ? 'مثال: محاسب، سائق خاص، مصمم جرافيك' : null,
                prefixIcon: const Icon(Icons.work_rounded),
              )),
          const SizedBox(height: 12),
          if (!_seeker) ...[
            TextField(controller: _company, maxLength: 80, decoration: const InputDecoration(labelText: 'اسم الجهة أو الشركة', prefixIcon: Icon(Icons.apartment_rounded))),
            const SizedBox(height: 12),
          ],
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: JobsMeta.shown(meta.categories, _cat, 'other'),
            decoration: const InputDecoration(labelText: 'التصنيف'),
            items: _items(meta.categories),
            onChanged: (v) => setState(() => _cat = v ?? 'other'),
          ),
          const SizedBox(height: 12),
          ChoiceWrap(
            label: _seeker ? 'نوع الدوام الذي تفضله' : 'نوع الدوام',
            options: meta.types,
            value: _type,
            onChanged: (v) => setState(() => _type = v),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: JobsMeta.shown(meta.experience, _exp, 'none'),
            decoration: InputDecoration(labelText: _seeker ? 'سنوات خبرتك' : 'الخبرة المطلوبة'),
            items: _items(meta.experience),
            onChanged: (v) => setState(() => _exp = v ?? 'none'),
          ),
          const SizedBox(height: 12),
          AddressField(
            st: widget.st,
            label: _seeker ? 'المدينة التي تريد العمل فيها' : 'مدينة الوظيفة',
            city: _city.text,
            onPicked: (a) => setState(() => _city.text = a.city.isNotEmpty ? a.city : a.region),
          ),
          const SizedBox(height: 12),
          if (_seeker)
            TextField(controller: _min, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الراتب المتوقع (ر.س)', helperText: 'اتركه فارغاً للتفاوض'))
          else ...[
            Row(children: [
              Expanded(child: TextField(controller: _min, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الراتب من (ر.س)'))),
              const SizedBox(width: 12),
              Expanded(child: TextField(controller: _max, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'إلى (ر.س)'))),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _hidden,
              onChanged: (v) => setState(() => _hidden = v),
              title: const Text('إخفاء الراتب'),
              subtitle: const Text('يظهر «حسب الخبرة» بدل الرقم'),
            ),
          ],
          const SizedBox(height: 8),
          TextField(
            controller: _desc,
            maxLines: 6,
            maxLength: setting('jobs.descMax', 3000),
            decoration: InputDecoration(
              labelText: _seeker ? 'نبذة عنك وخبراتك ومهاراتك' : 'وصف الوظيفة والمهام',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          if (_seeker) ...[
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _cvs.any((c) => c['id'] == _cvId) ? _cvId : '',
              decoration: const InputDecoration(labelText: 'إرفاق سيرة ذاتية (اختياري)', prefixIcon: Icon(Icons.description_rounded)),
              items: [
                const DropdownMenuItem(value: '', child: Text('بدون سيرة')),
                for (final c in _cvs) DropdownMenuItem(value: c['id'].toString(), child: RawText('${c['title'] ?? 'سيرتي'}', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _cvId = v ?? ''),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              child: Text('تظهر السيرة لأصحاب العمل إذا كانت «علنية» في سيرك الذاتية.', style: context.txSub),
            ),
          ],
          if (!_seeker) ...[
          TextField(
            controller: _reqs,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'المتطلبات (كل متطلب في سطر)', alignLabelWithHint: true),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _bens,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'المزايا (كل ميزة في سطر)', alignLabelWithHint: true),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _byPhone,
            onChanged: (v) => setState(() => _byPhone = v),
            title: const Text('السماح للمتقدمين بالاتصال بي'),
            subtitle: const Text('يظهر رقم جوالك في صفحة الوظيفة للمسجلين'),
          ),
          ],
          if (widget.job == null && (_seeker ? meta.seekerPostCost : meta.postCost) > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InfoNote(
                Icons.monetization_on_rounded,
                'تكلفة النشر: ${_seeker ? meta.seekerPostCost : meta.postCost} عملة ذهبية • رصيدك ${widget.st.goldCoins}',
                color: p.gold,
              ),
            ),
          const SizedBox(height: 8),
          BusyButton(
            onPressed: _save,
            busy: _busy,
            icon: Icons.check_rounded,
            label: widget.job == null ? (_seeker ? 'نشر إعلاني' : 'نشر الوظيفة') : 'حفظ',
          ),
        ],
      ),
    );
  }
}

/// وظائفي (التي نشرتها) وطلباتي (التي تقدمت عليها).
class MyJobsPage extends StatefulWidget {
  final HarajState st;
  const MyJobsPage(this.st, {super.key});

  @override
  State<MyJobsPage> createState() => _MyJobsPageState();
}

class _MyJobsPageState extends State<MyJobsPage> {
  List<Map<String, dynamic>> _jobs = const [];
  List<Map<String, dynamic>> _apps = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await Future.wait([widget.st.api.get('/api/me/jobs'), widget.st.api.get('/api/me/applications')]);
      if (mounted) {
        setState(() {
          _jobs = _maps(r[0]['jobs']);
          _apps = _maps(r[1]['applications']);
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final withCvs = st.shows('jobs.cvs');
    Widget list(int count, IconData icon, String empty, Widget Function(int) item) => AppRefresh(
          onRefresh: _load,
          child: _loading
              ? const StateView.loading(scrollable: true)
              : _error != null
                  ? StateView.error(_error!, _load, scrollable: true)
                  : count == 0
                      ? StateView.empty(icon, empty, scrollable: true)
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(16),
                          itemCount: count,
                          separatorBuilder: (_, __) => const SizedBox(height: 12),
                          itemBuilder: (_, i) => item(i),
                        ),
        );
    Future<void> open(Object? id) async {
      final changed = await Navigator.push<bool>(context, stateRoute(st, () => JobDetailPage(st, jobId: '$id')));
      if (changed == true) _load();
    }

    return DefaultTabController(
      length: withCvs ? 3 : 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('وظائفي وطلباتي'),
          bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
            Tab(text: 'إعلاناتي (${_jobs.length})'),
            Tab(text: 'طلبات تقديمي (${_apps.length})'),
            if (withCvs) const Tab(text: 'سيري الذاتية'),
          ]),
        ),
        body: TabBarView(children: [
          list(_jobs.length, Icons.campaign_rounded, 'لم تنشر إعلانات بعد', (i) {
            final j = _jobs[i];
            return JobCard(
              job: j,
              onTap: () => open(j['id']),
              trailing: j['kind'] == 'seeker'
                  ? null
                  : Badge(
                      isLabelVisible: (j['applicants'] ?? 0) != 0,
                      label: Text('${j['applicants']}'),
                      child: IconButton(
                        tooltip: 'المتقدمون',
                        onPressed: () => Navigator.push(
                            context, stateRoute(st, () => ApplicantsPage(st, jobId: '${j['id']}', title: '${j['title']}'))),
                        icon: const Icon(Icons.groups_rounded),
                      ),
                    ),
            );
          }),
          list(_apps.length, Icons.send_rounded, 'لم تتقدم على وظائف بعد', (i) {
            final a = _apps[i];
            final job = a['job'];
            if (job is! Map) return InfoNote(Icons.work_off_rounded, 'وظيفة محذوفة • ${a['statusLabel']}');
            return JobCard(
              job: {...Map<String, dynamic>.from(job), 'applied': {'statusLabel': a['statusLabel'], 'status': a['status']}},
              onTap: () => open(job['id']),
            );
          }),
          if (withCvs) CvLibraryPage(st, embedded: true),
        ]),
      ),
    );
  }
}

/// المتقدمون على وظيفة: النبذة والخبرة والاتصال وتغيير الحالة.
class ApplicantsPage extends StatefulWidget {
  final HarajState st;
  final String jobId;
  final String title;
  const ApplicantsPage(this.st, {super.key, required this.jobId, required this.title});

  @override
  State<ApplicantsPage> createState() => _ApplicantsPageState();
}

class _ApplicantsPageState extends State<ApplicantsPage> {
  List<Map<String, dynamic>> _list = const [];
  bool _loading = true;
  String? _error;
  // رقم الطلب الذي ننتظر رد السيرفر عليه.
  String? _saving;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await widget.st.api.get('/api/jobs/${Uri.encodeComponent(widget.jobId)}/applications');
      if (mounted) {
        setState(() {
          _list = _maps(d['applications']);
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _set(Map a, String status) async {
    if (_saving != null) return;
    setState(() => _saving = '${a['id']}');
    try {
      await widget.st.api.patch('/api/job-applications/${Uri.encodeComponent(a['id'].toString())}', {'status': status});
      if (mounted) showAppSnack(context, 'تم تحديث حالة المتقدم وإشعاره');
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  void _showCv(Map<String, dynamic> cv) => showUiaSheet<void>(
        context,
        builder: (ctx) => SheetBody(
          children: [
            Row(children: [
              AppAvatar(source: '${cv['photoUrl'] ?? ''}', name: '${cv['fullName'] ?? ''}', radius: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  RawText('${cv['fullName'] ?? ''}', style: ctx.txTitle),
                  if ('${cv['headline'] ?? ''}'.isNotEmpty) RawText('${cv['headline']}', style: ctx.txSub),
                ]),
              ),
            ]),
            const SizedBox(height: 8),
            CvDetailsView(cv: cv),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('المتقدمون')),
        body: AppRefresh(
          onRefresh: _load,
          child: _loading
              ? const StateView.loading(scrollable: true)
              : _error != null && _list.isEmpty
                  ? StateView.error(_error!, _load, scrollable: true)
                  : _list.isEmpty
                      ? const StateView.empty(Icons.groups_rounded, 'لا يوجد متقدمون بعد', scrollable: true)
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(16),
                          itemCount: _list.length + 1,
                          separatorBuilder: (_, __) => const SizedBox(height: 12),
                          itemBuilder: (_, i) => i == 0 ? RawText(widget.title, style: context.txCard) : _card(_list[i - 1]),
                        ),
        ),
      );

  Widget _card(Map<String, dynamic> a) {
    final p = context.palette;
    final u = a['applicant'] is Map ? a['applicant'] as Map : const {};
    final s = a['status']?.toString() ?? 'new';
    final phone = (u['phone'] ?? '').toString();
    final cv = a['cv'] is Map ? Map<String, dynamic>.from(a['cv'] as Map) : null;
    final cvUrl = (a['cvUrl'] ?? '').toString();
    final saving = _saving == '${a['id']}';
    final tone = switch (s) {
      'accepted' => p.success,
      'rejected' => p.danger,
      'shortlisted' => p.gold,
      _ => p.primary,
    };
    Widget contact(IconData icon, String label, VoidCallback onPressed) =>
        ActionChip(avatar: Icon(icon, size: 16, color: p.primary), label: Text(label), onPressed: onPressed);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: u['id'] == null
                  ? null
                  : () => Navigator.push(
                        context,
                        stateRoute(
                            widget.st,
                            () => UserProfilePage(widget.st,
                                userId: '${u['id']}', name: '${u['name'] ?? ''}', avatar: '${u['avatarUrl'] ?? ''}')),
                      ),
              child: Row(children: [
                AppAvatar(source: '${u['avatarUrl'] ?? ''}', name: '${u['name'] ?? ''}'),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    RawText('${u['name'] ?? ''}', style: context.txStrong),
                    Text('${a['experienceLabel'] ?? ''} • ${_ago(a['createdAt'])}', style: context.txSub),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 8),
            Align(alignment: AlignmentDirectional.centerStart, child: TagChip('${a['statusLabel']}', color: tone)),
            if ('${a['message'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 8),
              RawText('${a['message']}', style: context.txBody),
            ],
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 4, children: [
              if (cv != null) contact(Icons.description_rounded, 'السيرة الذاتية', () => _showCv(cv)),
              if (cvUrl.isNotEmpty) contact(Icons.picture_as_pdf_rounded, 'ملف PDF', () => openCvFile(context, cvUrl)),
              if (phone.isNotEmpty) contact(Icons.call_rounded, 'اتصال', () => contactPhone(context, phone)),
            ]),
            const Divider(height: 24),
            if (saving)
              const LinearProgressIndicator()
            else
              ChoiceWrap(
                label: 'قرارك',
                options: const {'shortlisted': 'قائمة مختصرة', 'accepted': 'قبول', 'rejected': 'رفض'},
                value: s,
                onChanged: (v) {
                  if (v != s) _set(a, v);
                },
              ),
          ],
        ),
      ),
    );
  }
}
