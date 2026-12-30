import 'dart:async';
import 'dart:math' as math;

import 'package:haraj_admin/id_emblem.dart';

import '../core/ui_text.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import 'badges_ui.dart';
import 'promote.dart';
import 'shared/uib_widgets.dart';
import 'ui_kit.dart';

// ─────────────────────────── ألوان الأدوار والدرجات ───────────────────────────

/// لون رقم المعرّف حسب نوع الحساب: مستخدم، أعمال، مشرف، إدارة.
List<Color> idRoleColors(String role) => switch (role) {
      'admin' => const [Color(0xFFB91C1C), Color(0xFFF59E0B)],
      'moderator' => const [Color(0xFF047857), Color(0xFF10B981)],
      'business' => const [Color(0xFF0369A1), Color(0xFF0EA5E9)],
      _ => const [Color(0xFF334155), Color(0xFF64748B)],
    };

String idTierName(String tier) => switch (tier) {
      'legend' => 'أسطوري',
      'royal' => 'ملكي',
      'diamond' => 'ماسي',
      'gold' => 'ذهبي',
      'silver' => 'فضي',
      'custom' => 'خاص',
      _ => '',
    };

/// أرقام المعرّف حرة: كل خانة منفصلة بلونها وتأثيرها، بلا خلفية ولا إطار أبداً.
/// حافة الرقم الداكنة جزء من رسمه لتبقى واضحة فوق أي صورة أو ثيم.
class IdNumber extends StatefulWidget {
  final String id;
  final String tier;
  final double size;

  /// لون الرقم العادي حسب نوع الحساب.
  final Color? color;

  /// اللمعان والتموج. يُوقف في القوائم الطويلة ومع «تقليل الحركة».
  final bool motion;
  const IdNumber(this.id, {super.key, this.tier = '', this.size = 14, this.color, this.motion = true});

  @override
  State<IdNumber> createState() => _IdNumberState();
}

class _IdNumberState extends State<IdNumber> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));

  void _sync() {
    final on = widget.motion && widget.tier.isNotEmpty && !MediaQuery.disableAnimationsOf(context);
    if (on == _c.isAnimating) return;
    on ? _c.repeat() : _c.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant IdNumber old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// لون الخانة: طيف كامل للأسطوري، وتدرج معدن الدرجة لغيره.
  List<Color> _ink(int i, int n) => switch (widget.tier) {
        'legend' => [
            HSLColor.fromAHSL(1, (265 + 300 * i / n) % 360, 0.95, 0.80).toColor(),
            HSLColor.fromAHSL(1, (265 + 300 * i / n) % 360, 0.92, 0.55).toColor(),
          ],
        'royal' => const [Color(0xFFFFF3C4), Color(0xFFF5B942), Color(0xFFD97706)],
        'diamond' => const [Color(0xFFF0FBFF), Color(0xFF67D3F5), Color(0xFF6366F1)],
        'gold' => const [Color(0xFFFFE0A3), Color(0xFFF59E0B), Color(0xFFC2570C)],
        'silver' => const [Color(0xFFFFFFFF), Color(0xFFCBD5E1), Color(0xFF94A3B8)],
        _ => const [Color(0xFFB9FBEA), Color(0xFF2DD4BF)],
      };

  Color get _edge => switch (widget.tier) {
        'legend' => const Color(0xFF3B0764),
        'royal' || 'gold' => const Color(0xFF5A2A02),
        'diamond' => const Color(0xFF172554),
        'silver' => const Color(0xFF1E293B),
        _ => const Color(0xFF083F3A),
      };

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    if (widget.tier.isEmpty) {
      return Text(widget.id,
          textDirection: TextDirection.ltr, style: TextStyle(color: widget.color, fontSize: s, fontWeight: FontWeight.w900, letterSpacing: s * 0.08));
    }
    final digits = widget.id.split('');
    final base = TextStyle(fontSize: s, fontWeight: FontWeight.w900, height: 1.25);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.4, s * 0.12)
      ..strokeJoin = StrokeJoin.round
      ..color = _edge;
    final glow = idTierColors(widget.tier)[1];
    final wave = widget.tier == 'legend' || widget.tier == 'royal' ? s * 0.07 : 0.0;
    return Semantics(
      label: widget.id,
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.ltr,
          children: [
            for (final (i, d) in digits.indexed)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: s * 0.05),
                child: Transform.translate(
                  offset: Offset(0, _c.isAnimating ? math.sin((_c.value * 2 - i / digits.length) * math.pi * 2) * wave : 0),
                  child: Stack(
                    children: [
                      // توهج خفيف بلون الدرجة ثم حافة الرقم.
                      RawText(d, style: base.copyWith(foreground: edge, shadows: [Shadow(color: glow.withValues(alpha: 0.55), blurRadius: s * 0.35)])),
                      ShaderMask(
                        blendMode: BlendMode.srcIn,
                        shaderCallback: (r) {
                          final ink = _ink(i, digits.length);
                          // لمعة تمر على الخانات واحدة بعد أخرى.
                          final shine = _c.isAnimating ? math.max(0.0, 1 - ((_c.value * (digits.length + 4) - 2 - i).abs())) : 0.0;
                          return LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [for (final c in ink) Color.lerp(c, Colors.white, shine * 0.75)!],
                          ).createShader(r);
                        },
                        child: RawText(d, style: base.copyWith(color: Colors.white)),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// رقم المعرّف بجانب الاسم مع شعار التميز: أرقام حرة، ولون «ID» يوضح نوع الحساب.
class IdChip extends StatelessWidget {
  final PublicIdInfo pid;
  final double size;
  final VoidCallback? onTap;
  const IdChip({super.key, required this.pid, this.size = 12, this.onTap});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final role = dark ? Color.lerp(idRoleColors(pid.role).last, Colors.white, 0.35)! : idRoleColors(pid.role).first;
    return Semantics(
      label: 'رقم المعرّف ${pid.id}',
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap ??
            () {
              Clipboard.setData(ClipboardData(text: pid.id));
              showAppSnack(context, 'نُسخ الرقم ${pid.id}');
            },
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: size * 0.2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('ID', style: TextStyle(color: role, fontSize: math.max(11, size * 0.85), fontWeight: FontWeight.w900)),
              SizedBox(width: size * 0.35),
              IdNumber(pid.id, tier: pid.premium ? pid.tier : '', size: size * (pid.premium ? 1.35 : 1.05), color: role),
              if (pid.emblem.isNotEmpty) ...[
                SizedBox(width: size * 0.35),
                IdTierEmblem(pid.emblem, size: size * 1.7, stars: false),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────── متجر الأرقام المميزة ───────────────────────────

/// تبويب «الأرقام» داخل متجر الزينة.
class IdStoreView extends StatefulWidget {
  final HarajState st;
  const IdStoreView(this.st, {super.key});

  @override
  State<IdStoreView> createState() => _IdStoreViewState();
}

class _IdStoreViewState extends State<IdStoreView> {
  final _q = TextEditingController();
  Timer? _debounce;
  String _tier = '';
  int _len = 0;
  int _seq = 0;
  int _min = 5;
  Map<String, dynamic>? _pick;
  List<Map<String, dynamic>> _emblems = const [];
  List<Map<String, dynamic>> _sections = const [];
  List<Map<String, dynamic>> _tiers = const [];
  final List<Map<String, dynamic>> _items = [];
  int _page = 0;
  bool _hasMore = false;
  bool _loading = true;
  String? _busy;
  String? _error;

  HarajState get st => widget.st;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
    if (st.liveMode && !st.isGuest) st.fetchMyId().catchError((_) => null);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      _page = 0;
      _items.clear();
    }
    final seq = ++_seq;
    setState(() => _loading = true);
    try {
      final q = normalizeDigits(_q.text).replaceAll(RegExp(r'\D'), '');
      final d = await st.api.get('/api/ids/store?home=1&page=$_page${_tier.isEmpty ? '' : '&tier=$_tier'}${_len == 0 ? '' : '&len=$_len'}${q.isEmpty ? '' : '&q=$q'}');
      if (!mounted || seq != _seq) return;
      setState(() {
        _tiers = [for (final t in (d['tiers'] as List? ?? const [])) if (t is Map) Map<String, dynamic>.from(t)];
        _items.addAll([for (final x in (d['items'] as List? ?? const [])) if (x is Map) Map<String, dynamic>.from(x)]);
        _sections = [for (final x in (d['sections'] as List? ?? const [])) if (x is Map) Map<String, dynamic>.from(x)];
        if (_page == 0) _pick = d['pick'] is Map ? Map<String, dynamic>.from(d['pick'] as Map) : null;
        _emblems = [for (final x in (d['emblems'] as List? ?? const [])) if (x is Map) Map<String, dynamic>.from(x)];
        _min = (d['minLength'] as num?)?.toInt() ?? 5;
        _hasMore = d['hasMore'] == true;
        _error = null;
      });
    } catch (e) {
      if (mounted && seq == _seq) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  Future<void> _buy(Map<String, dynamic> x) async {
    final id = x['id'].toString();
    final price = (x['price'] as num?)?.toInt() ?? 0;
    final days = (x['durationDays'] as num?)?.toInt() ?? 0;
    final yes = await confirmCoinPurchase(
      context,
      st,
      title: 'شراء الرقم $id',
      description: 'الدرجة: ${x['tierLabel'] ?? idTierName(x['tier']?.toString() ?? '')}\n'
          '${days > 0 ? 'المدة: $days يوم ثم يعود للمتجر ما لم تجدده.' : 'ملكية دائمة ومرتبطة برقم جوالك.'}\n'
          'يصبح رقمك الجديد في كل مكان، ورقمك الحالي يُترك نهائياً ليُعطى لمستخدم جديد.',
      cost: price,
      icon: Icons.tag_rounded,
      confirmLabel: 'شراء',
    );
    if (!yes || !mounted) return;
    setState(() => _busy = id);
    try {
      await st.buyPremiumId(id);
      if (!mounted) return;
      showAppSnack(context, 'مبروك! صار رقمك $id');
      _load(reset: true);
    } catch (e) {
      if (mounted) showCoinError(context, st, e);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Widget _header() {
    final pid = st.myPid;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('رقمك الحالي', style: context.txCard),
          const SizedBox(height: 8),
          if (pid == null)
            Text('سجّل الدخول ليظهر رقمك', style: context.txBody)
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FittedBox(fit: BoxFit.scaleDown, child: IdChip(pid: pid, size: 22)),
                if (pid.premium && pid.base.isNotEmpty && pid.base != pid.id)
                  Text('رقمك الأساسي ${pid.base}', style: context.txSub),
              ],
            ),
          const SizedBox(height: 8),
          Text(
            'لكل حساب رقم ثابت لا يتغير إلا بشراء رقم جديد، وعند الشراء يُترك رقمك القديم لمستخدم جديد. '
            'الرقم المميز يظهر بجانب اسمك في كل مكان، '
            'ولون كلمة ID يوضح نوع الحساب: رمادي للمستخدم، أزرق للأعمال، أخضر للمشرف، أحمر ذهبي للإدارة.',
            style: context.txSub,
          ),
          if (pid != null && pid.premium && pid.expiresAt != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('ينتهي بعد ${math.max(0, pid.expiresAt!.difference(DateTime.now()).inDays)} يوم',
                  style: context.txStrong.copyWith(color: StoreTone.gold)),
            ),
        ],
      ),
    );
  }

  /// درجة فخامة الرقم نجوماً بلونها. الشعار نفسه لا يُباع مع الرقم.
  Widget _stars(String tier) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [for (var i = 0; i < idTierRank(tier); i++) Icon(Icons.star_rounded, size: 13, color: idTierColors(tier)[1])],
      );

  /// شعار التميز: ما حصلت عليه، وما يبقى للتالي، وكل الشعارات بحدودها.
  Widget _emblemCard() {
    final mine = st.isGuest ? null : st.myEmblem;
    final have = mine?['id']?.toString() ?? '';
    final spent = (mine?['spent'] as num?)?.toInt() ?? 0;
    final next = mine?['next'] is Map ? mine!['next'] as Map : null;
    final from = (next?['from'] as num?)?.toInt() ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: StoreCard(
        accent: have.isEmpty ? StoreTone.gold : idTierColors(have)[1],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(have.isEmpty ? 'شعار التميز' : 'شعارك: ${idTierName(have)}', style: context.txCard),
            const SizedBox(height: 4),
            Text('يُمنح تلقائياً ولا يُباع: كلما زادت مشترياتك من الزينة والأرقام وتمييز الإعلانات ارتفع شعارك.', style: context.txSub),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final e in _emblems)
                  Expanded(
                    child: Opacity(
                      opacity: mine == null || spent >= ((e['from'] as num?)?.toInt() ?? 0) ? 1 : 0.4,
                      child: Column(
                        children: [
                          IdTierEmblem('${e['id']}', size: 46),
                          const SizedBox(height: 4),
                          FittedBox(fit: BoxFit.scaleDown, child: Text('${e['label']}', style: context.txStrong)),
                          FittedBox(fit: BoxFit.scaleDown, child: Text('${e['from']}', style: context.txSub)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            if (next != null) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: from == 0 ? 0 : (spent / from).clamp(0.0, 1.0), minHeight: 8, color: StoreTone.gold, backgroundColor: Colors.white12),
              ),
              const SizedBox(height: 6),
              Text('يبقى ${next['need']} عملة مشتريات للشعار ${next['label']}', style: context.txStrong.copyWith(color: StoreTone.gold)),
            ],
          ],
        ),
      ),
    );
  }

  /// رقم الدرجة حراً بلا خلفية. الحركة للرقم الواحد لا للقوائم.
  Widget _number(String id, String tier, double size, {bool motion = false}) =>
      FittedBox(fit: BoxFit.scaleDown, child: IdNumber(id, tier: tier, size: size, motion: motion));

  Widget _offer(Map<String, dynamic> x) {
    final tier = x['tier']?.toString() ?? '';
    final colors = idTierColors(tier);
    final id = x['id'].toString();
    final days = (x['durationDays'] as num?)?.toInt() ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(x['tierLabel']?.toString() ?? idTierName(tier), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.txStrong.copyWith(color: colors[1])),
                    Text(days > 0 ? '$days يوم' : 'دائم', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.txSub),
                  ],
                ),
              ),
              _stars(tier),
            ],
          ),
          Expanded(child: Center(child: _number(id, tier, 38))),
          StoreButton(
            label: '',
            coins: (x['price'] as num?)?.toInt() ?? 0,
            busy: _busy == id,
            onPressed: _busy == null ? () => _buy(x) : null,
          ),
        ],
      ),
    );
  }

  /// الرقم الذي كتبه المستخدم كاملاً: متاح بسعره، أو مأخوذ، أو محجوز.
  Widget _pickCard(Map<String, dynamic> x) {
    final tier = x['tier']?.toString() ?? '';
    final free = x['status'] == 'free';
    final (String note, Color color) = switch (x['status']) {
      'free' => ('متاح لك الآن', const Color(0xFF34D399)),
      'taken' => ('مأخوذ من مستخدم آخر', const Color(0xFFF87171)),
      'reserved' => ('محجوز للإدارة', StoreTone.gold),
      _ => ('غير معروض للبيع حالياً', Colors.white70),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _number(x['id'].toString(), tier, 46, motion: true),
                      Text(note, style: context.txStrong.copyWith(color: color)),
                      if (x['score'] != null) _stars(tier),
                      if (x['score'] != null) Text('${x['tierLabel']} • الفخامة ${x['score']} من 100', style: context.txSub),
                    ],
                  ),
                ),
              ],
            ),
            if (free) ...[
              const SizedBox(height: 12),
              StoreButton(
                label: '',
                coins: (x['price'] as num?)?.toInt() ?? 0,
                busy: _busy == x['id'],
                onPressed: _busy == null ? () => _buy(x) : null,
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// قسم درجة في واجهة المتجر: شعارها وسعرها، وأفخم أرقامها، و«عرض الكل».
  Widget _section(Map<String, dynamic> s) {
    final tier = s['tier'].toString();
    final items = [for (final x in (s['items'] as List? ?? const [])) if (x is Map) Map<String, dynamic>.from(x)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 16, 4, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [Text(s['label'].toString(), style: context.txCard.copyWith(color: idTierColors(tier)[1])), _stars(tier)],
                    ),
                    Text('${s['price']} عملة', style: context.txSub),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => _filter(tier: tier),
                child: const Text('عرض الكل', style: TextStyle(color: StoreTone.gold)),
              ),
            ],
          ),
        ),
        SizedBox(
          height: _cardHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) => SizedBox(width: 168, child: _offer(items[i])),
          ),
        ),
      ],
    );
  }

  double get _cardHeight => 118 + MediaQuery.textScalerOf(context).scale(76);

  void _filter({String? tier, int? len}) {
    setState(() {
      _tier = tier ?? _tier;
      _len = len ?? _len;
    });
    _load(reset: true);
  }

  Widget _chip(Widget label, bool on, VoidCallback tap) => PickChip.of(
        label,
        selected: on,
        onColor: StoreTone.gold,
        onInk: StoreTone.onGold,
        onSelected: (_) => tap(),
      );

  @override
  Widget build(BuildContext context) {
    const pad = EdgeInsets.symmetric(horizontal: 12);
    return AnimatedBuilder(
      animation: st,
      builder: (context, _) => AppRefresh(
        onRefresh: () => _load(reset: true),
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _header()),
            if (_emblems.isNotEmpty) SliverToBoxAdapter(child: _emblemCard()),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: CompactSearch(
                  controller: _q,
                  keyboardType: TextInputType.number,
                  hint: 'اكتب رقمك الخاص من $_min إلى 8 خانات',
                  onSearch: () => _load(reset: true),
                  onChanged: (_) {
                    _debounce?.cancel();
                    _debounce = Timer(const Duration(milliseconds: 450), () => _load(reset: true));
                  },
                ),
              ),
            ),
            if (_pick != null) SliverToBoxAdapter(child: _pickCard(_pick!)),
            SliverToBoxAdapter(
              child: PickRow(padding: pad, [
                _chip(const Text('الكل'), _tier.isEmpty, () => _filter(tier: '')),
                for (final t in _tiers)
                  // «خاص» لا قائمة له: يكتبه المستخدم في الخانة أعلاه.
                  if (t['id'] != 'custom')
                    _chip(Text('${t['label']}'), _tier == t['id'], () => _filter(tier: t['id'].toString())),
              ]),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: PickRow(padding: pad, [
                  _chip(const Text('كل الأطوال'), _len == 0, () => _filter(len: 0)),
                  for (var n = _min; n <= 8; n++) _chip(Text('$n خانات'), _len == n, () => _filter(len: n)),
                ]),
              ),
            ),
            if (_error != null)
              SliverToBoxAdapter(child: StateView.error(_error!, () => _load(reset: true)))
            else if (!_loading && _items.isEmpty && _sections.isEmpty && _pick == null)
              const SliverToBoxAdapter(child: StateView.empty(Icons.search_off_rounded, 'لا توجد أرقام متاحة بهذا البحث')),
            if (_error == null) SliverList.builder(itemCount: _sections.length, itemBuilder: (_, i) => _section(_sections[i])),
            SliverPadding(
              padding: const EdgeInsets.all(12),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 220,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  mainAxisExtent: _cardHeight,
                ),
                itemCount: _shown.length,
                itemBuilder: (_, i) => _offer(_shown[i]),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _hasMore && _error == null
                        ? OutlinedButton(
                            onPressed: () {
                              _page += 1;
                              _load();
                            },
                            child: const Text('عرض المزيد من الأرقام'),
                          )
                        : const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// الرقم المكتوب ظاهر في بطاقته، فلا يتكرر في القائمة.
  List<Map<String, dynamic>> get _shown => _pick == null ? _items : [for (final x in _items) if (x['id'] != _pick!['id']) x];
}

// ─────────────────────────── مشترياتي ───────────────────────────

/// تبويب «مشترياتي» داخل متجر الزينة: كل قطعة بشكلها وحركتها الحقيقية، مع عداد تنازلي للمؤقتة.
class MyPurchasesView extends StatefulWidget {
  final HarajState st;
  /// معاينة القطعة كما تظهر في الملف (من متجر الزينة).
  final Widget Function(CosmeticItem item) preview;
  const MyPurchasesView({super.key, required this.st, required this.preview});

  @override
  State<MyPurchasesView> createState() => _MyPurchasesViewState();
}

class _MyPurchasesViewState extends State<MyPurchasesView> {
  Map<String, dynamic>? _data;
  String? _error;
  String? _busy;
  Timer? _tick;

  HarajState get st => widget.st;

  @override
  void initState() {
    super.initState();
    _load();
    // عداد الوقت للمشتريات المؤقتة يتحدث كل ثانية.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _hasTimed) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  bool get _hasTimed =>
      (_data?['items'] as List? ?? const []).any((x) => x is Map && x['expiresAt'] != null && x['active'] == true);

  Future<void> _load() async {
    try {
      final d = await st.fetchPurchases();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _run(String key, Future<void> Function() job, String done) async {
    if (_busy != null) return;
    setState(() => _busy = key);
    try {
      await job();
      if (mounted) showAppSnack(context, done);
      await _load();
    } catch (e) {
      if (mounted) showCoinError(context, st, e);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _renew(Map<String, dynamic> x) async {
    final price = (x['renewPrice'] as num?)?.toInt() ?? 0;
    final days = (x['durationDays'] as num?)?.toInt() ?? 0;
    final again = x['active'] == true ? 'تجديد' : 'إعادة شراء';
    final ok = await confirmCoinPurchase(
      context,
      st,
      title: '$again «${x['name']}»',
      description: days > 0 ? 'لمدة $days يوم تُضاف للمدة المتبقية.' : 'ملكية دائمة.',
      cost: price,
      icon: Icons.autorenew_rounded,
      confirmLabel: again,
    );
    if (!ok || !mounted) return;
    if (x['kind'] == 'premiumId') {
      await _run('${x['id']}', () async => st.buyPremiumId(x['id'].toString()), 'تم تجديد الرقم المميز');
    } else {
      final it = CosmeticItem.fromJson(x['item']);
      if (it == null) return;
      await _run('${x['id']}', () => st.buyCosmetic(it), 'تم التجديد ✅');
    }
  }

  Widget _countdown(DateTime exp, int durationDays) {
    final left = exp.difference(DateTime.now());
    if (left.isNegative) return const SizedBox.shrink();
    final d = left.inDays;
    final h = left.inHours % 24;
    final m = left.inMinutes % 60;
    final sec = left.inSeconds % 60;
    final urgent = left.inHours < 72;
    final color = urgent ? StoreTone.red : StoreTone.gold;
    Widget unit(int v, String label) => Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 2),
            padding: const EdgeInsets.symmetric(vertical: 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: Colors.white.withValues(alpha: 0.06),
              border: Border.all(color: color.withValues(alpha: 0.45)),
            ),
            child: Column(
              children: [
                Text(v.toString().padLeft(2, '0'), style: context.txCard.copyWith(color: color)),
                Text(label, style: context.txTiny),
              ],
            ),
          ),
        );
    final total = durationDays > 0 ? durationDays * 86400 : 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [unit(d, 'يوم'), unit(h, 'ساعة'), unit(m, 'دقيقة'), unit(sec, 'ثانية')]),
        if (total > 0) ...[
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              minHeight: 5,
              value: (left.inSeconds / total).clamp(0.0, 1.0).toDouble(),
              backgroundColor: Colors.white12,
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
        ],
      ],
    );
  }

  Widget _card(Map<String, dynamic> x) {
    final active = x['active'] == true;
    final equipped = x['equipped'] == true;
    final exp = DateTime.tryParse(x['expiresAt']?.toString() ?? '')?.toLocal();
    final isId = x['kind'] == 'premiumId';
    final item = isId ? null : CosmeticItem.fromJson(x['item']);
    final rarity = item == null ? null : rarityOf(item.rarity);
    final accent = isId ? idTierColors(x['tier']?.toString() ?? '')[1] : (rarity?.color ?? StoreTone.gold);
    final key = '${x['id']}';
    final (statusText, statusColor) = !active
        ? ('منتهية', StoreTone.red)
        : equipped
            ? ('مستخدمة الآن', StoreTone.green)
            : exp == null
                ? ('دائمة', StoreTone.gold)
                : ('مؤقتة', const Color(0xFF60A5FA));
    Widget preview;
    if (isId) {
      preview = IdChip(
        pid: PublicIdInfo(id: '${x['id']}', premium: true, tier: x['tier']?.toString() ?? '', role: st.myPid?.role ?? 'user'),
        size: 15,
      );
    } else if (item != null) {
      preview = widget.preview(item);
    } else {
      preview = const Icon(Icons.auto_awesome_rounded, color: StoreTone.gold, size: 40);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: StoreCard(
        accent: active ? accent : Colors.white38,
        selected: equipped,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // المعاينة الحية: الإطار المتحرك، الاسم الملون، العلامة، تأثير الغلاف أو الرقم المميز.
                Container(
                  width: 112,
                  height: 92,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: RadialGradient(colors: [accent.withValues(alpha: 0.28), Colors.transparent]),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Center(child: RepaintBoundary(child: FittedBox(fit: BoxFit.scaleDown, child: preview))),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${x['name']}', style: context.txCard),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          TagChip('${x['typeLabel'] ?? ''}', color: Colors.white70),
                          TagChip(statusText, color: statusColor),
                          if (rarity != null) TagChip(rarity.label, color: rarity.color),
                        ],
                      ),
                      if (!active && exp != null) ...[
                        const SizedBox(height: 4),
                        Text('انتهت في ${_date(x['expiresAt'])}', style: context.txSub),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (active && exp != null) ...[
              const SizedBox(height: 12),
              _countdown(exp, (x['durationDays'] as num?)?.toInt() ?? 0),
            ],
            if (!isId && active) ...[
              const SizedBox(height: 12),
              StoreButton(
                label: equipped ? 'إزالة من ملفي' : 'استخدام',
                icon: equipped ? Icons.visibility_off_rounded : Icons.check_circle_outline_rounded,
                color: equipped ? Colors.white24 : StoreTone.violet,
                onPressed: _busy != null
                    ? null
                    : () => _run(
                          key,
                          () => st.equipCosmetic(x['type'].toString(), equipped ? null : x['id'].toString()),
                          equipped ? 'أُزيلت من ملفك' : 'صارت في ملفك ✨',
                        ),
              ),
            ],
            if (x['renewable'] == true || !active) ...[
              const SizedBox(height: 8),
              StoreButton(
                label: active ? 'تجديد' : 'إعادة شراء',
                icon: Icons.autorenew_rounded,
                coins: ((x['renewPrice'] ?? x['price']) as num?)?.toInt(),
                busy: _busy == key,
                onPressed: _busy != null ? null : () => _renew(x),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _date(Object? raw) {
    final d = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    if (d == null) return '';
    return '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final items = [for (final x in (d?['items'] as List? ?? const [])) if (x is Map) Map<String, dynamic>.from(x)];
    final history = [for (final x in (d?['history'] as List? ?? const [])) if (x is Map) Map<String, dynamic>.from(x)];
    final active = items.where((x) => x['active'] == true).toList();
    final expired = items.where((x) => x['active'] != true).toList();
    if (d == null) return _error == null ? const StateView.loading() : StateView.error(_error!, _load);
    return AppRefresh(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
        children: [
          if (_error != null)
            Padding(padding: const EdgeInsets.only(top: 12), child: InfoNote(Icons.cloud_off_rounded, _error!, color: StoreTone.red)),
          if (items.isEmpty)
            const StateView.empty(Icons.shopping_bag_outlined,
                'لم تشترِ شيئاً بعد. اختر من الإطارات والأسماء والعلامات والغلاف والأرقام.'),
          if (active.isNotEmpty) ...[SectionTitle('النشطة (${active.length})'), for (final x in active) _card(x)],
          if (expired.isNotEmpty) ...[SectionTitle('المنتهية (${expired.length})'), for (final x in expired) _card(x)],
          if (history.isNotEmpty) ...[
            const SectionTitle('سجل المشتريات'),
            for (final h in history)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Icon(h['kind'] == 'premiumId' ? Icons.tag_rounded : Icons.auto_awesome_rounded, color: StoreTone.gold),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          RawText('${h['name'] ?? h['itemId']}', style: context.txBody),
                          Text(_date(h['at']) + (h['expiresAt'] != null ? ' • حتى ${_date(h['expiresAt'])}' : ''),
                              style: context.txSub),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('${h['price'] ?? 0}', style: context.txStrong.copyWith(color: StoreTone.gold)),
                    const SizedBox(width: 4),
                    const GoldCoin3D(size: 16),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
