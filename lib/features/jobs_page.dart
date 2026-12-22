import '../core/ui_text.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import 'address_picker.dart' show AddressField;
import 'chats_page.dart' show ChatThreadPage;
import 'jobs/cv_pages.dart';
import 'promote.dart';
import 'requests_pages.dart' show ensureSignedIn;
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
    return want > 0 ? 'الراتب المتوقع: $want ر.س' : 'الراتب قابل للتفاوض';
  }
  if (j['salaryHidden'] == true) return 'الراتب حسب الخبرة';
  final min = (j['salaryMin'] as num?)?.toInt() ?? 0;
  final max = (j['salaryMax'] as num?)?.toInt() ?? 0;
  if (min == 0 && max == 0) return 'الراتب يحدد بالمقابلة';
  if (max == 0) return 'من $min ر.س';
  if (min == 0) return 'حتى $max ر.س';
  return '$min – $max ر.س';
}

String _ago(Object? iso) {
  final t = DateTime.tryParse(iso?.toString() ?? '');
  return t == null ? '' : formatAgo(t.toLocal());
}

/// قسم الوظائف: إعلانات وظائف شاغرة، وإعلانات باحثين عن عمل، والبحث في السير الذاتية.
class JobsPage extends StatefulWidget {
  final HarajState st;
  const JobsPage(this.st, {super.key});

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
    final meta = JobsMeta.instance;
    final kind = !st.shows('jobs.seekers')
        ? 'offer'
        : await showModalBottomSheet<String>(
            context: context,
            showDragHandle: true,
            builder: (ctx) {
              final p = ctx.palette;
              Widget tile(String k, IconData icon, String title, String sub, int cost) => ListTile(
                    leading: CircleAvatar(backgroundColor: p.primary.withValues(alpha: 0.12), child: Icon(icon, color: p.primary)),
                    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
                    subtitle: Text(sub),
                    trailing: cost > 0
                        ? Text('$cost عملة', style: TextStyle(color: p.gold, fontWeight: FontWeight.w900))
                        : Text('مجاناً', style: TextStyle(color: p.success, fontWeight: FontWeight.w800)),
                    onTap: () => Navigator.pop(ctx, k),
                  );
              return SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  tile('offer', Icons.campaign_rounded, 'أعلن عن وظيفة شاغرة', 'لأصحاب العمل والشركات', meta.postCost),
                  tile('seeker', Icons.person_search_rounded, 'أعلن أنك تبحث عن عمل', 'يراك أصحاب العمل ويتواصلون معك', meta.seekerPostCost),
                  const SizedBox(height: 8),
                ]),
              );
            },
          );
    if (kind == null || !mounted) return;
    final created = await Navigator.push<bool>(context, stateRoute(st, () => JobEditorPage(st, kind: kind)));
    if (created == true) {
      (kind == 'seeker' ? _seekers : _offers).currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final withSeekers = st.shows('jobs.seekers');
    final withCandidates = st.enableCandidates && st.shows('jobs.candidates');
    final tabs = <(Tab, Widget)>[
      (
        const Tab(icon: Icon(Icons.work_outline_rounded, size: 20), text: 'وظائف شاغرة', iconMargin: EdgeInsets.only(bottom: 2)),
        _JobsFeed(key: _offers, st: st, kind: 'offer'),
      ),
      if (withSeekers)
        (
          const Tab(icon: Icon(Icons.person_search_rounded, size: 20), text: 'باحثون عن عمل', iconMargin: EdgeInsets.only(bottom: 2)),
          _JobsFeed(key: _seekers, st: st, kind: 'seeker'),
        ),
      if (withCandidates)
        (
          const Tab(icon: Icon(Icons.description_rounded, size: 20), text: 'السير الذاتية', iconMargin: EdgeInsets.only(bottom: 2)),
          CandidatesView(st),
        ),
    ];
    final scaffold = Scaffold(
      appBar: AppBar(
        title: const Text('الوظائف'),
        actions: [
          if (!st.isGuest) CoinBalanceChip(st),
          if (!st.isGuest && st.shows('jobs.cvs'))
            IconButton(
              tooltip: 'سيري الذاتية',
              onPressed: () => Navigator.push(context, stateRoute(st, () => CvLibraryPage(st))),
              icon: const Icon(Icons.description_rounded),
            ),
          if (!st.isGuest)
            IconButton(
              tooltip: 'إعلاناتي وطلباتي',
              onPressed: () => Navigator.push(context, stateRoute(st, () => MyJobsPage(st))),
              icon: const Icon(Icons.folder_shared_rounded),
            ),
        ],
        bottom: tabs.length > 1 ? TabBar(tabs: [for (final t in tabs) t.$1]) : null,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add_rounded),
        label: const Text('أضف إعلاناً'),
      ),
      body: tabs.length > 1 ? TabBarView(children: [for (final t in tabs) t.$2]) : tabs.first.$2,
    );
    return tabs.length > 1 ? DefaultTabController(length: tabs.length, child: scaffold) : scaffold;
  }
}

/// قائمة إعلانات نوع واحد (وظائف شاغرة أو باحثون عن عمل) مع البحث والتصفية.
class _JobsFeed extends StatefulWidget {
  final HarajState st;
  final String kind;
  const _JobsFeed({super.key, required this.st, required this.kind});

  @override
  State<_JobsFeed> createState() => _JobsFeedState();
}

class _JobsFeedState extends State<_JobsFeed> with AutomaticKeepAliveClientMixin {
  final _q = TextEditingController();
  JobsMeta _meta = JobsMeta.instance;
  List<Map<String, dynamic>> _jobs = const [];
  bool _loading = true;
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

  Future<void> _load() async {
    final seq = ++_seq;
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
      };
      final d = await st.api.get(Uri(path: '/api/jobs', queryParameters: qs.isEmpty ? null : qs).toString());
      if (!mounted || seq != _seq) return;
      setState(() => _jobs = (d['jobs'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList());
    } catch (e) {
      if (mounted && seq == _seq) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return _jobsBody(context);
  }

  Widget _jobsBody(BuildContext context) {
    final p = context.palette;
    final city = st.userLocation?.city ?? '';
    return RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                child: TextField(
                  controller: _q,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _load(),
                  decoration: InputDecoration(
                    hintText: _seekers ? 'ابحث عن مسمى أو مهارة أو مدينة' : 'ابحث بالمسمى أو الشركة أو المدينة',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _q.text.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _q.clear();
                              _load();
                            },
                            icon: const Icon(Icons.close_rounded),
                          ),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 92,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  children: [
                    _catTile(p, '', 'الكل', Icons.apps_rounded),
                    for (final e in _meta.categories.entries) _catTile(p, e.key, e.value, jobCategoryIcon(e.key)),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    if (city.isNotEmpty)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: FilterChip(
                          avatar: const Icon(Icons.place_rounded, size: 16),
                          label: Text('في $city'),
                          selected: _myCity,
                          onSelected: (v) {
                            setState(() => _myCity = v);
                            _load();
                          },
                        ),
                      ),
                    for (final e in _meta.types.entries)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: ChoiceChip(
                          label: Text(e.value),
                          selected: _type == e.key,
                          onSelected: (v) {
                            setState(() => _type = v ? e.key : '');
                            _load();
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (_loading && _jobs.isEmpty)
              const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator()))
            else if (_error != null && _jobs.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                    TextButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                  ]),
                ),
              )
            else if (_jobs.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(_seekers ? Icons.person_off_rounded : Icons.work_off_rounded, size: 56, color: p.muted),
                    const SizedBox(height: 8),
                    Text(_seekers ? st.tx('jobs.seekersEmpty', 'لا توجد إعلانات باحثين عن عمل حالياً') : st.tx('jobs.empty', 'لا توجد وظائف مطابقة حالياً'),
                        style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
                  ]),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
                sliver: SliverList.separated(
                  itemCount: _jobs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => JobCard(
                    job: _jobs[i],
                    onTap: () async {
                      await Navigator.push(context, stateRoute(st, () => JobDetailPage(st, jobId: _jobs[i]['id'].toString())));
                      _load();
                    },
                  ),
                ),
              ),
          ],
        ),
    );
  }

  Widget _catTile(HarajPalette p, String id, String label, IconData icon) {
    final on = _cat == id;
    return GestureDetector(
      onTap: () {
        setState(() => _cat = id);
        _load();
      },
      child: Container(
        width: 78,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: on ? LinearGradient(colors: [p.primaryLight, p.primary]) : null,
                color: on ? null : p.card,
                border: Border.all(color: on ? Colors.transparent : p.border),
              ),
              child: Icon(icon, color: on ? Colors.white : p.primary),
            ),
            const SizedBox(height: 4),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, fontWeight: on ? FontWeight.w900 : FontWeight.w600, color: on ? p.primary : p.ink)),
          ],
        ),
      ),
    );
  }
}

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
    Widget chip(IconData icon, String text) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(color: p.primary.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(10)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 13, color: p.primary),
            const SizedBox(width: 3),
            Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: p.ink)),
          ]),
        );
    return MotionBox(
      child: Material(
      color: p.card,
      borderRadius: BorderRadius.circular(18),
      elevation: featured ? 3 : 0.5,
      shadowColor: featured ? p.gold.withValues(alpha: 0.4) : Colors.black26,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: featured ? p.gold : p.border, width: featured ? 1.6 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (seeker)
                    AppAvatar(source: (emp['avatarUrl'] ?? '').toString(), name: (emp['name'] ?? '').toString(), radius: 26)
                  else
                    _Logo(url: (job['logoUrl'] ?? '').toString(), name: (job['company'] ?? '').toString(), category: (job['category'] ?? '').toString()),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(
                            child: RawText('${job['title']}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: p.ink, height: 1.25)),
                          ),
                          if (featured)
                            Container(
                              margin: const EdgeInsetsDirectional.only(start: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(color: p.gold, borderRadius: BorderRadius.circular(8)),
                              child: const Text('مميز', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w900)),
                            ),
                        ]),
                        const SizedBox(height: 2),
                        Row(children: [
                          if (seeker) ...[
                            Icon(Icons.person_search_rounded, size: 14, color: p.primary),
                            const SizedBox(width: 3),
                          ],
                          Flexible(
                            child: RawText(seeker ? '${emp['name'] ?? ''} • باحث عن عمل' : '${job['company']}',
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5)),
                          ),
                          if (emp['verified'] == true) ...[
                            const SizedBox(width: 3),
                            Icon(Icons.verified_rounded, size: 14, color: p.verifiedBlue),
                          ],
                        ]),
                      ],
                    ),
                  ),
                  if (trailing != null) trailing!,
                ],
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if ((job['typeLabel'] ?? '').toString().isNotEmpty) chip(Icons.schedule_rounded, job['typeLabel'].toString()),
                if ((job['city'] ?? '').toString().isNotEmpty) chip(Icons.place_rounded, job['city'].toString()),
                if ((job['experienceLabel'] ?? '').toString().isNotEmpty) chip(Icons.timeline_rounded, job['experienceLabel'].toString()),
              ]),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.payments_rounded, size: 17, color: p.success),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(salaryText(job), style: TextStyle(fontWeight: FontWeight.w900, color: p.success, fontSize: 13.5)),
                  ),
                  if (applied != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: p.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                      child: Text('تقدمت • ${applied['statusLabel'] ?? ''}',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: p.primary)),
                    )
                  else if (status != 'active')
                    Text(status == 'expired' ? 'منتهية' : status == 'closed' ? 'مغلقة' : 'مخفية',
                        style: TextStyle(color: p.danger, fontSize: 11.5, fontWeight: FontWeight.w800))
                  else
                    Text(_ago(job['createdAt']), style: TextStyle(color: p.muted, fontSize: 11.5)),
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

class _Logo extends StatelessWidget {
  final String url;
  final String name;
  final String category;
  const _Logo({required this.url, required this.name, required this.category});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(gradient: LinearGradient(colors: [p.primaryLight.withValues(alpha: 0.3), p.primary.withValues(alpha: 0.15)])),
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

  HarajState get st => widget.st;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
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
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('التقديم على «${_job?['title']}»', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5)),
              const SizedBox(height: 4),
              Text('يصل طلبك لصاحب العمل مع رقم جوالك ليتواصل معك.', style: TextStyle(color: ctx.palette.muted, fontSize: 12.5)),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: exp,
                decoration: const InputDecoration(labelText: 'سنوات الخبرة'),
                items: [for (final e in meta.experience.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) => set(() => exp = v ?? 'none'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: msg,
                maxLines: 4,
                maxLength: 1500,
                decoration: const InputDecoration(
                  labelText: 'نبذة عنك ولماذا تناسب الوظيفة',
                  hintText: 'مثال: خبرة سنتين في المبيعات الميدانية، ولدي رخصة قيادة',
                ),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.send_rounded),
                label: const Text('إرسال الطلب'),
              ),
            ],
          ),
        ),
      ),
    );
    final text = msg.text.trim();
    msg.dispose();
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await st.api.post('/api/jobs/${Uri.encodeComponent(widget.jobId)}/apply', {'message': text, 'experience': exp, 'cvId': cvId});
      if (!mounted) return;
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
    final ok = await confirmCoinPurchase(
      context,
      st,
      title: feature ? (_job?['featured'] == true ? 'تمديد التمييز' : 'تمييز الإعلان') : 'رفع الإعلان لأعلى',
      description: feature
          ? 'يظهر إعلانك أول القائمة بإطار ذهبي لمدة ${meta.featureDays} أيام${seeker ? '، فيراه أصحاب العمل قبل غيره' : '، فيصلك متقدمون أكثر'}.'
          : 'يعود إعلانك لأول القائمة كأنه نُشر الآن.',
      cost: feature ? meta.featureCost : meta.bumpCost,
      icon: feature ? Icons.workspace_premium_rounded : Icons.keyboard_double_arrow_up_rounded,
      confirmLabel: feature ? 'ميّز إعلاني' : 'ارفع إعلاني',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final d = await st.api.post('/api/jobs/${Uri.encodeComponent(widget.jobId)}/$what', {});
      st.applyCoinBalance(d);
      if (!mounted) return;
      showAppSnack(context, feature ? 'تم تمييز إعلانك ⭐' : 'رُفع إعلانك لأعلى القائمة ⬆️');
      await _load();
    } catch (e) {
      if (mounted) showCoinError(context, st, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setStatus(String status) async {
    setState(() => _busy = true);
    try {
      if (status == 'deleted') {
        await st.api.delete('/api/jobs/${Uri.encodeComponent(widget.jobId)}');
        if (mounted) {
          showAppSnack(context, 'حُذفت الوظيفة');
          Navigator.pop(context);
        }
        return;
      }
      await st.api.patch('/api/jobs/${Uri.encodeComponent(widget.jobId)}', {'status': status});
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
        body: Center(
          child: _error == null
              ? const CircularProgressIndicator()
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_error!, style: TextStyle(color: p.muted)),
                  TextButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                ]),
        ),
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
    Widget section(String title, Widget child) => Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: p.ink)),
            const SizedBox(height: 6),
            child,
          ]),
        );
    Widget bullet(String t, IconData icon) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 18, color: p.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(t, style: TextStyle(color: p.ink, height: 1.4))),
          ]),
        );
    return Scaffold(
      appBar: AppBar(
        title: Text(seeker ? 'إعلان باحث عن عمل' : 'تفاصيل الوظيفة'),
        actions: [
          if (mine)
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'edit') {
                  final ok = await Navigator.push<bool>(context, stateRoute(st, () => JobEditorPage(st, job: j, kind: seeker ? 'seeker' : 'offer')));
                  if (ok == true) _load();
                } else if (v == 'feature' || v == 'bump') {
                  _promote(v);
                } else {
                  _setStatus(v);
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: Text('تعديل')),
                if (status == 'active' && st.shows('jobs.promote')) ...[
                  PopupMenuItem(value: 'feature', child: Text('${j['featured'] == true ? 'تمديد التمييز' : 'تمييز الإعلان'} (${JobsMeta.instance.featureCost} عملة)')),
                  PopupMenuItem(value: 'bump', child: Text('رفع لأعلى القائمة (${JobsMeta.instance.bumpCost} عملة)')),
                ],
                if (status == 'active') PopupMenuItem(value: 'closed', child: Text(seeker ? 'إيقاف الإعلان' : 'إغلاق التقديم')),
                if (status == 'closed' || status == 'expired') const PopupMenuItem(value: 'active', child: Text('إعادة النشر')),
                PopupMenuItem(value: 'deleted', child: Text(seeker ? 'حذف الإعلان' : 'حذف الوظيفة')),
              ],
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (seeker)
                AppAvatar(source: (emp['avatarUrl'] ?? '').toString(), name: (emp['name'] ?? '').toString(), radius: 26)
              else
                _Logo(url: (j['logoUrl'] ?? '').toString(), name: (j['company'] ?? '').toString(), category: (j['category'] ?? '').toString()),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  RawText('${j['title']}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: p.ink, height: 1.25)),
                  RawText(seeker ? '${emp['name'] ?? ''} • باحث عن عمل' : '${j['company']}', style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(seeker ? '${_ago(j['createdAt'])} • ${j['views'] ?? 0} مشاهدة' : '${_ago(j['createdAt'])} • ${j['views'] ?? 0} مشاهدة • ${j['applicants'] ?? 0} متقدم',
                      style: TextStyle(color: p.muted, fontSize: 12)),
                ]),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(colors: [p.primaryDark, p.primary]),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(seeker ? 'الراتب المتوقع' : 'الراتب', style: const TextStyle(color: Colors.white70, fontSize: 12)),
              Text(salaryText(j), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 20)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, children: [
                for (final t in [j['typeLabel'], j['categoryLabel'], j['experienceLabel'], j['city']])
                  if ((t ?? '').toString().isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(10)),
                      child: RawText(t.toString(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
                    ),
              ]),
            ]),
          ),
          // صاحب الإعلان: أدوات الترويج بالعملات ظاهرة مباشرة.
          if (mine && status == 'active' && st.shows('jobs.promote'))
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: p.gold, side: BorderSide(color: p.gold)),
                    onPressed: _busy ? null : () => _promote('feature'),
                    icon: const Icon(Icons.workspace_premium_rounded, size: 18),
                    label: Text('${j['featured'] == true ? 'تمديد' : 'تمييز'} • ${JobsMeta.instance.featureCost}'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: p.gold, side: BorderSide(color: p.gold)),
                    onPressed: _busy ? null : () => _promote('bump'),
                    icon: const Icon(Icons.keyboard_double_arrow_up_rounded, size: 18),
                    label: Text('رفع لأعلى • ${JobsMeta.instance.bumpCost}'),
                  ),
                ),
              ]),
            ),
          section(seeker ? 'نبذة عني وخبراتي' : 'وصف الوظيفة', RawText('${j['description']}', style: TextStyle(color: p.ink, height: 1.55))),
          if (seeker && cv != null)
            section(
              'السيرة الذاتية',
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: Icon(Icons.description_rounded, color: p.primary),
                  title: Text('${cv['headline'] ?? cv['title'] ?? ''}'.trim().isEmpty ? 'السيرة الذاتية' : '${cv['headline'] ?? cv['title']}',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text([
                    if ((cv['years'] ?? 0) != 0) '${cv['years']} سنوات خبرة',
                    ...[for (final x in (cv['skills'] as List? ?? const [])) x.toString()].take(4),
                  ].join(' • ')),
                  trailing: st.enableCandidates ? const Icon(Icons.chevron_left_rounded) : null,
                  onTap: st.enableCandidates && !mine
                      ? () => Navigator.push(context, stateRoute(st, () => CandidateDetailPage(st, id: cv['id'].toString())))
                      : null,
                ),
              ),
            ),
          if (reqs.isNotEmpty) section('المتطلبات', Column(children: [for (final r in reqs) bullet(r, Icons.check_circle_outline_rounded)])),
          if (bens.isNotEmpty) section('المزايا', Column(children: [for (final b in bens) bullet(b, Icons.card_giftcard_rounded)])),
          section(
            seeker ? 'صاحب الإعلان' : 'صاحب العمل',
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: AppAvatar(source: (emp['avatarUrl'] ?? '').toString(), name: (emp['name'] ?? '').toString()),
              title: Row(children: [
                Flexible(child: RawText('${emp['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800))),
                if (emp['verified'] == true) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.verified_rounded, size: 16, color: p.verifiedBlue),
                ],
              ]),
              trailing: const Icon(Icons.chevron_left_rounded),
              onTap: emp['id'] == null
                  ? null
                  : () => Navigator.push(
                        context,
                        stateRoute(st, () => UserProfilePage(st,
                            userId: emp['id'].toString(), name: (emp['name'] ?? '').toString(), avatar: (emp['avatarUrl'] ?? '').toString())),
                      ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: seeker
              ? (mine
                  ? const SizedBox.shrink()
                  : FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                      onPressed: _busy || status != 'active' ? null : _contact,
                      icon: const Icon(Icons.chat_rounded),
                      label: Text(status != 'active' ? 'الإعلان متوقف' : 'راسله الآن'),
                    ))
              : mine
              ? FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: () => Navigator.push(
                      context, stateRoute(st, () => ApplicantsPage(st, jobId: widget.jobId, title: '${j['title']}'))),
                  icon: const Icon(Icons.groups_rounded),
                  label: Text('المتقدمون (${j['applicants'] ?? 0})'),
                )
              : Row(children: [
                  if (phone.isNotEmpty) ...[
                    IconButton.filledTonal(
                      onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone)),
                      icon: const Icon(Icons.call_rounded),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                      onPressed: _busy || applied != null || status != 'active' ? null : _apply,
                      icon: Icon(applied != null ? Icons.check_circle_rounded : Icons.send_rounded),
                      label: Text(applied != null
                          ? 'تقدمت • ${applied['statusLabel'] ?? ''}'
                          : status != 'active'
                              ? 'التقديم مغلق'
                              : 'تقدّم الآن'),
                    ),
                  ),
                ]),
        ),
      ),
    );
  }
}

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
  bool _byPhone = false;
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
      final list = (d['cvs'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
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
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          TextField(
              controller: _title,
              maxLength: 90,
              decoration: InputDecoration(
                labelText: _seeker ? 'المسمى أو المجال الذي تبحث عنه' : 'مسمى الوظيفة',
                hintText: _seeker ? 'مثال: محاسب، سائق خاص، مصمم جرافيك' : null,
                prefixIcon: const Icon(Icons.work_rounded),
              )),
          if (!_seeker)
            TextField(controller: _company, maxLength: 80, decoration: const InputDecoration(labelText: 'اسم الجهة أو الشركة', prefixIcon: Icon(Icons.apartment_rounded))),
          DropdownButtonFormField<String>(
            initialValue: meta.categories.containsKey(_cat) ? _cat : 'other',
            decoration: const InputDecoration(labelText: 'التصنيف'),
            items: [for (final e in meta.categories.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => setState(() => _cat = v ?? 'other'),
          ),
          const SizedBox(height: 10),
          Text(_seeker ? 'نوع الدوام الذي تفضله' : 'نوع الدوام', style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final e in meta.types.entries)
              ChoiceChip(label: Text(e.value), selected: _type == e.key, onSelected: (_) => setState(() => _type = e.key)),
          ]),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: meta.experience.containsKey(_exp) ? _exp : 'none',
            decoration: InputDecoration(labelText: _seeker ? 'سنوات خبرتك' : 'الخبرة المطلوبة'),
            items: [for (final e in meta.experience.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => setState(() => _exp = v ?? 'none'),
          ),
          const SizedBox(height: 10),
          AddressField(
            st: widget.st,
            label: _seeker ? 'المدينة التي تريد العمل فيها' : 'مدينة الوظيفة',
            city: _city.text,
            onPicked: (a) => setState(() => _city.text = a.city.isNotEmpty ? a.city : a.region),
          ),
          const SizedBox(height: 10),
          if (_seeker)
            TextField(controller: _min, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الراتب المتوقع (ر.س) — اتركه فارغاً للتفاوض'))
          else ...[
            Row(children: [
              Expanded(child: TextField(controller: _min, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الراتب من (ر.س)'))),
              const SizedBox(width: 10),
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
            maxLength: 3000,
            decoration: InputDecoration(
              labelText: _seeker ? 'نبذة عنك وخبراتك ومهاراتك' : 'وصف الوظيفة والمهام',
              alignLabelWithHint: true,
            ),
          ),
          if (_seeker) ...[
            DropdownButtonFormField<String>(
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
              child: Text('تظهر السيرة لأصحاب العمل إذا كانت «علنية» في سيرك الذاتية.', style: TextStyle(color: p.muted, fontSize: 12)),
            ),
          ],
          if (!_seeker) ...[
          TextField(
            controller: _reqs,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'المتطلبات (كل متطلب في سطر)', alignLabelWithHint: true),
          ),
          const SizedBox(height: 10),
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
              child: Row(children: [
                Icon(Icons.monetization_on_rounded, color: p.gold, size: 20),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('تكلفة النشر: ${_seeker ? meta.seekerPostCost : meta.postCost} عملة ذهبية • رصيدك ${widget.st.goldCoins}',
                      style: TextStyle(color: p.gold, fontWeight: FontWeight.w800)),
                ),
              ]),
            ),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: _busy ? null : _save,
            icon: const Icon(Icons.check_rounded),
            label: Text(widget.job == null ? (_seeker ? 'نشر إعلاني' : 'نشر الوظيفة') : 'حفظ'),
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await Future.wait([widget.st.api.get('/api/me/jobs'), widget.st.api.get('/api/me/applications')]);
      List<Map<String, dynamic>> list(Object? raw) =>
          (raw as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      if (mounted) {
        setState(() {
          _jobs = list(r[0]['jobs']);
          _apps = list(r[1]['applications']);
        });
      }
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final st = widget.st;
    Widget empty(String t) => ListView(children: [
          const SizedBox(height: 120),
          Center(child: Text(t, style: TextStyle(color: p.muted))),
        ]);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('وظائفي وطلباتي'),
          bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
            Tab(text: 'إعلاناتي (${_jobs.length})'),
            Tab(text: 'طلبات تقديمي (${_apps.length})'),
            const Tab(text: 'سيري الذاتية'),
          ]),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(children: [
                RefreshIndicator(
                  onRefresh: _load,
                  child: _jobs.isEmpty
                      ? empty('لم تنشر إعلانات بعد')
                      : ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: _jobs.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final j = _jobs[i];
                            return JobCard(
                              job: j,
                              trailing: j['kind'] == 'seeker' ? null : Badge(
                                isLabelVisible: (j['applicants'] ?? 0) != 0,
                                label: Text('${j['applicants']}'),
                                child: IconButton(
                                  tooltip: 'المتقدمون',
                                  onPressed: () => Navigator.push(
                                      context, stateRoute(st, () => ApplicantsPage(st, jobId: j['id'].toString(), title: '${j['title']}'))),
                                  icon: const Icon(Icons.groups_rounded),
                                ),
                              ),
                              onTap: () async {
                                await Navigator.push(context, stateRoute(st, () => JobDetailPage(st, jobId: j['id'].toString())));
                                _load();
                              },
                            );
                          },
                        ),
                ),
                RefreshIndicator(
                  onRefresh: _load,
                  child: _apps.isEmpty
                      ? empty('لم تتقدم على وظائف بعد')
                      : ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: _apps.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final a = _apps[i];
                            final job = a['job'] is Map ? Map<String, dynamic>.from(a['job'] as Map) : null;
                            if (job == null) {
                              return ListTile(title: const Text('وظيفة محذوفة'), subtitle: Text('${a['statusLabel']}'));
                            }
                            return JobCard(
                              job: {...job, 'applied': {'statusLabel': a['statusLabel'], 'status': a['status']}},
                              onTap: () => Navigator.push(context, stateRoute(st, () => JobDetailPage(st, jobId: job['id'].toString()))),
                            );
                          },
                        ),
                ),
                CvLibraryPage(st, embedded: true),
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
          _list = (d['applications'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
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
    try {
      await widget.st.api.patch('/api/job-applications/${Uri.encodeComponent(a['id'].toString())}', {'status': status});
      if (mounted) showAppSnack(context, 'تم تحديث حالة المتقدم وإشعاره');
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  void _showCv(Map<String, dynamic> cv) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        maxChildSize: 0.95,
        builder: (ctx, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Row(children: [
              AppAvatar(source: '${cv['photoUrl'] ?? ''}', name: '${cv['fullName'] ?? ''}', radius: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  RawText('${cv['fullName'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                  if ('${cv['headline'] ?? ''}'.isNotEmpty) RawText('${cv['headline']}', style: TextStyle(color: ctx.palette.muted)),
                ]),
              ),
            ]),
            const SizedBox(height: 6),
            CvDetailsView(cv: cv),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final st = widget.st;
    Color statusColor(String s) => switch (s) {
          'accepted' => p.success,
          'rejected' => p.danger,
          'shortlisted' => p.gold,
          _ => p.primary,
        };
    return Scaffold(
      appBar: AppBar(title: Text('المتقدمون: ${widget.title}', overflow: TextOverflow.ellipsis)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!, style: TextStyle(color: p.muted)))
              : _list.isEmpty
                  ? Center(child: Text('لا يوجد متقدمون بعد', style: TextStyle(color: p.muted)))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: _list.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final a = _list[i];
                          final u = a['applicant'] is Map ? a['applicant'] as Map : const {};
                          final s = a['status']?.toString() ?? 'new';
                          final phone = (u['phone'] ?? '').toString();
                          final cv = a['cv'] is Map ? Map<String, dynamic>.from(a['cv'] as Map) : null;
                          final cvUrl = (a['cvUrl'] ?? '').toString();
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    GestureDetector(
                                      onTap: () => Navigator.push(
                                        context,
                                        stateRoute(st, () => UserProfilePage(st,
                                            userId: u['id'].toString(), name: (u['name'] ?? '').toString(), avatar: (u['avatarUrl'] ?? '').toString())),
                                      ),
                                      child: AppAvatar(source: (u['avatarUrl'] ?? '').toString(), name: (u['name'] ?? '').toString()),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        RawText('${u['name'] ?? ''}', style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
                                        Text('${a['experienceLabel'] ?? ''} • ${_ago(a['createdAt'])}',
                                            style: TextStyle(color: p.muted, fontSize: 12)),
                                      ]),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(color: statusColor(s).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                                      child: Text('${a['statusLabel']}',
                                          style: TextStyle(color: statusColor(s), fontWeight: FontWeight.w800, fontSize: 11.5)),
                                    ),
                                  ]),
                                  const SizedBox(height: 8),
                                  RawText('${a['message']}', style: TextStyle(color: p.ink, height: 1.45)),
                                  const SizedBox(height: 8),
                                  Wrap(spacing: 6, runSpacing: 6, children: [
                                    if (cv != null)
                                      ActionChip(
                                        avatar: Icon(Icons.description_rounded, size: 16, color: p.primary),
                                        label: const Text('السيرة الذاتية'),
                                        onPressed: () => _showCv(cv),
                                      ),
                                    if (cvUrl.isNotEmpty)
                                      ActionChip(
                                        avatar: Icon(Icons.picture_as_pdf_rounded, size: 16, color: p.danger),
                                        label: const Text('ملف PDF'),
                                        onPressed: () => openCvFile(context, cvUrl),
                                      ),
                                    if (phone.isNotEmpty)
                                      ActionChip(
                                        avatar: const Icon(Icons.call_rounded, size: 16),
                                        label: const Text('اتصال'),
                                        onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone)),
                                      ),
                                    if (s != 'shortlisted')
                                      ActionChip(
                                        avatar: const Icon(Icons.star_rounded, size: 16),
                                        label: const Text('قائمة مختصرة'),
                                        onPressed: () => _set(a, 'shortlisted'),
                                      ),
                                    if (s != 'accepted')
                                      ActionChip(
                                        avatar: Icon(Icons.check_circle_rounded, size: 16, color: p.success),
                                        label: const Text('قبول'),
                                        onPressed: () => _set(a, 'accepted'),
                                      ),
                                    if (s != 'rejected')
                                      ActionChip(
                                        avatar: Icon(Icons.cancel_rounded, size: 16, color: p.danger),
                                        label: const Text('رفض'),
                                        onPressed: () => _set(a, 'rejected'),
                                      ),
                                  ]),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
