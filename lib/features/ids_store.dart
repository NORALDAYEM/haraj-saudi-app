import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import 'badges_ui.dart';
import 'coin_store_page.dart';
import 'ui_kit.dart';

// ─────────────────────────── ألوان الأدوار والدرجات ───────────────────────────

/// لون رقم المعرّف حسب نوع الحساب: مستخدم، أعمال، مشرف، إدارة.
List<Color> idRoleColors(String role) => switch (role) {
      'admin' => const [Color(0xFFB91C1C), Color(0xFFF59E0B)],
      'moderator' => const [Color(0xFF047857), Color(0xFF10B981)],
      'business' => const [Color(0xFF0369A1), Color(0xFF0EA5E9)],
      _ => const [Color(0xFF334155), Color(0xFF64748B)],
    };

IconData idRoleIcon(String role) => switch (role) {
      'admin' => Icons.admin_panel_settings_rounded,
      'moderator' => Icons.shield_rounded,
      'business' => Icons.business_center_rounded,
      _ => Icons.tag_rounded,
    };

String idRoleName(String role) => switch (role) {
      'admin' => 'الإدارة',
      'moderator' => 'مشرف',
      'business' => 'حساب أعمال',
      _ => 'مستخدم',
    };

/// ألوان درجة الرقم المميز.
List<Color> idTierColors(String tier) => switch (tier) {
      'legend' => const [Color(0xFF7C3AED), Color(0xFFF5B942), Color(0xFFEC4899), Color(0xFF7C3AED)],
      'royal' => const [Color(0xFF8A6200), Color(0xFFFFE08A), Color(0xFFF5B942), Color(0xFF8A6200)],
      'diamond' => const [Color(0xFF0E7490), Color(0xFFBAE6FD), Color(0xFF818CF8), Color(0xFF0E7490)],
      'gold' => const [Color(0xFFB45309), Color(0xFFFDE68A), Color(0xFFB45309)],
      'silver' => const [Color(0xFF64748B), Color(0xFFF1F5F9), Color(0xFF64748B)],
      _ => const [Color(0xFF334155), Color(0xFF64748B)],
    };

String idTierName(String tier) => switch (tier) {
      'legend' => 'أسطوري',
      'royal' => 'ملكي',
      'diamond' => 'ماسي',
      'gold' => 'ذهبي',
      'silver' => 'فضي',
      _ => '',
    };

/// شارة رقم المعرّف بجانب الاسم. المميز يلمع بلون درجته، والعادي بلون نوع الحساب.
class IdChip extends StatefulWidget {
  final PublicIdInfo pid;
  final double size;
  final VoidCallback? onTap;
  const IdChip({super.key, required this.pid, this.size = 12, this.onTap});

  @override
  State<IdChip> createState() => _IdChipState();
}

class _IdChipState extends State<IdChip> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  @override
  void initState() {
    super.initState();
    if (widget.pid.premium) _c.repeat();
  }

  @override
  void didUpdateWidget(covariant IdChip old) {
    super.didUpdateWidget(old);
    if (widget.pid.premium && !_c.isAnimating) _c.repeat();
    if (!widget.pid.premium && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pid = widget.pid;
    final role = idRoleColors(pid.role);
    final fill = pid.premium ? idTierColors(pid.tier) : role;
    final light = pid.premium && (pid.tier == 'royal' || pid.tier == 'gold' || pid.tier == 'silver' || pid.tier == 'diamond');
    final ink = light ? const Color(0xFF1F1300) : Colors.white;
    final s = widget.size;
    return Semantics(
      label: 'رقم المعرّف ${pid.id}',
      button: true,
      child: GestureDetector(
        onTap: widget.onTap ??
            () {
              Clipboard.setData(ClipboardData(text: pid.id));
              showAppSnack(context, 'نُسخ الرقم ${pid.id}');
            },
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            return Container(
              padding: EdgeInsetsDirectional.fromSTEB(s * 0.35, s * 0.18, s * 0.6, s * 0.18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(s * 2),
                gradient: LinearGradient(
                  colors: fill,
                  begin: Alignment(-1 + 2 * t, -0.4),
                  end: Alignment(1 + 2 * t, 0.4),
                  tileMode: TileMode.mirror,
                ),
                // إطار بلون نوع الحساب يميز المستخدم عن الأعمال عن المشرف عن الإدارة.
                border: Border.all(color: role.last, width: pid.premium ? 1.6 : 1),
                boxShadow: pid.premium
                    ? [BoxShadow(color: fill[1].withValues(alpha: 0.45 + 0.2 * math.sin(t * math.pi * 2).abs()), blurRadius: 8)]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: EdgeInsets.all(s * 0.15),
                    decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: role)),
                    child: Icon(idRoleIcon(pid.role), size: s * 0.95, color: Colors.white),
                  ),
                  SizedBox(width: s * 0.35),
                  Text('ID',
                      style: TextStyle(color: ink.withValues(alpha: 0.75), fontSize: s * 0.78, fontWeight: FontWeight.w900)),
                  SizedBox(width: s * 0.3),
                  Text(
                    pid.id,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      color: ink,
                      fontSize: s * (pid.premium ? 1.1 : 1),
                      fontWeight: FontWeight.w900,
                      letterSpacing: pid.premium ? 1.6 : 0.6,
                    ),
                  ),
                  if (pid.premium) ...[
                    SizedBox(width: s * 0.3),
                    Icon(Icons.diamond_rounded, size: s, color: ink),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

// ─────────────────────────── متجر الأرقام المميزة ───────────────────────────

const _card = Color(0xFF17142E);
const _gold = Color(0xFFF5B942);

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
    setState(() => _loading = true);
    try {
      final q = normalizeDigits(_q.text).replaceAll(RegExp(r'\D'), '');
      final d = await st.api.get('/api/ids/store?page=$_page${_tier.isEmpty ? '' : '&tier=$_tier'}${q.isEmpty ? '' : '&q=$q'}');
      if (!mounted) return;
      setState(() {
        _tiers = [for (final t in (d['tiers'] as List? ?? const [])) if (t is Map) Map<String, dynamic>.from(t)];
        _items.addAll([for (final x in (d['items'] as List? ?? const [])) if (x is Map) Map<String, dynamic>.from(x)]);
        _hasMore = d['hasMore'] == true;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _buy(Map<String, dynamic> x) async {
    final id = x['id'].toString();
    final price = (x['price'] as num?)?.toInt() ?? 0;
    final days = (x['durationDays'] as num?)?.toInt() ?? 0;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('شراء الرقم $id؟'),
        content: Text(
          'الدرجة: ${x['tierLabel'] ?? idTierName(x['tier']?.toString() ?? '')}\n'
          'السعر: $price عملة ذهبية • رصيدك ${st.goldCoins}\n'
          '${days > 0 ? 'المدة: $days يوم ثم يعود للمتجر ما لم تجدده.' : 'ملكية دائمة ومرتبطة برقم جوالك.'}\n'
          'يحل محل رقمك الحالي في ملفك، ويبقى رقمك الأساسي محفوظاً.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('شراء')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = id);
    try {
      await st.buyPremiumId(id);
      if (!mounted) return;
      showAppSnack(context, 'مبروك! صار رقمك $id');
      setState(() => _items.removeWhere((e) => e['id'] == id));
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.code == ApiErrorCodes.insufficientCoins) {
        showAppSnack(context, friendlyError(e), error: true);
        Navigator.push(context, stateRoute(st, () => CoinStorePage(st)));
      } else {
        showAppSnack(context, friendlyError(e), error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Widget _header() {
    final pid = st.myPid;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(colors: [Color(0xFF2E1065), Color(0xFF1E1B4B)]),
        border: Border.all(color: _gold.withValues(alpha: 0.5)),
        boxShadow: [BoxShadow(color: const Color(0xFF7C3AED).withValues(alpha: 0.35), blurRadius: 18)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('رقمك الحالي', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (pid == null)
            const Text('سجّل الدخول ليظهر رقمك', style: TextStyle(color: Colors.white))
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                IdChip(pid: pid, size: 16),
                if (pid.premium && pid.base.isNotEmpty && pid.base != pid.id)
                  Text('رقمك الأساسي ${pid.base}', style: const TextStyle(color: Colors.white60, fontSize: 12)),
              ],
            ),
          const SizedBox(height: 8),
          const Text(
            'لكل حساب رقم مرتبط برقم جواله ولا يتغير. اشترِ رقماً مميزاً ليظهر بجانب اسمك في كل مكان، '
            'ولونه يوضح نوع الحساب: رمادي للمستخدم، أزرق للأعمال، أخضر للمشرف، أحمر ذهبي للإدارة.',
            style: TextStyle(color: Colors.white60, fontSize: 12, height: 1.5),
          ),
          if (pid != null && pid.premium) ...[
            if (pid.expiresAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('ينتهي بعد ${math.max(0, pid.expiresAt!.difference(DateTime.now()).inDays)} يوم',
                    style: const TextStyle(color: _gold, fontWeight: FontWeight.w800)),
              ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('العودة للرقم الأساسي؟'),
                      content: const Text('سيعود الرقم المميز للمتجر ولا يُسترد ثمنه.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
                        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد')),
                      ],
                    ),
                  );
                  if (ok != true) return;
                  try {
                    await st.useBaseId();
                  } catch (e) {
                    if (mounted) showAppSnack(context, friendlyError(e), error: true);
                  }
                },
                child: const Text('العودة لرقمي الأساسي', style: TextStyle(color: Colors.white70)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _offer(Map<String, dynamic> x) {
    final tier = x['tier']?.toString() ?? '';
    final colors = idTierColors(tier);
    final id = x['id'].toString();
    final days = (x['durationDays'] as num?)?.toInt() ?? 0;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: _card,
        border: Border.all(color: colors[1].withValues(alpha: 0.7), width: 1.2),
        boxShadow: [BoxShadow(color: colors[1].withValues(alpha: 0.18), blurRadius: 10)],
      ),
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: LinearGradient(colors: colors)),
                child: Text(x['tierLabel']?.toString() ?? idTierName(tier),
                    style: const TextStyle(color: Color(0xFF1F1300), fontWeight: FontWeight.w900, fontSize: 11)),
              ),
              const Spacer(),
              if (days > 0) Text('$days يوم', style: const TextStyle(color: Colors.white54, fontSize: 11)),
            ],
          ),
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ShaderMask(
                  shaderCallback: (r) => LinearGradient(colors: colors).createShader(r),
                  child: Text(
                    id,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 2),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: double.infinity,
            height: 36,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _gold,
                foregroundColor: const Color(0xFF3B2A00),
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _busy == null ? () => _buy(x) : null,
              child: _busy == id
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const GoldCoin3D(size: 16),
                          const SizedBox(width: 5),
                          Text('${x['price']}', style: const TextStyle(fontWeight: FontWeight.w900)),
                        ],
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final cols = (width / 170).floor().clamp(2, 6).toInt();
    return AnimatedBuilder(
      animation: st,
      builder: (context, _) => RefreshIndicator(
          onRefresh: () => _load(reset: true),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _header()),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                  child: TextField(
                    controller: _q,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 1.5),
                    onChanged: (_) {
                      _debounce?.cancel();
                      _debounce = Timer(const Duration(milliseconds: 450), () => _load(reset: true));
                    },
                    decoration: InputDecoration(
                      hintText: 'ابحث عن رقم يحتوي على... (مثلاً 777)',
                      hintStyle: const TextStyle(color: Colors.white38, letterSpacing: 0),
                      prefixIcon: const Icon(Icons.search_rounded, color: Colors.white54),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.06),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 46,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    children: [
                      for (final t in [<String, dynamic>{'id': '', 'label': 'الكل'}, ..._tiers])
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: ChoiceChip(
                            selected: _tier == t['id'],
                            onSelected: (_) {
                              setState(() => _tier = t['id'].toString());
                              _load(reset: true);
                            },
                            label: Text(t['price'] == null ? '${t['label']}' : '${t['label']} • ${t['price']}'),
                            selectedColor: _gold,
                            backgroundColor: Colors.white.withValues(alpha: 0.06),
                            labelStyle: TextStyle(
                              color: _tier == t['id'] ? const Color(0xFF3B2A00) : Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (_error != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
                  ),
                ),
              if (!_loading && _items.isEmpty && _error == null)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('لا توجد أرقام متاحة بهذا البحث', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60)),
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.05,
                  ),
                  itemCount: _items.length,
                  itemBuilder: (_, i) => _offer(_items[i]),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
                  child: _loading
                      ? const Center(child: CircularProgressIndicator(color: _gold))
                      : _hasMore
                          ? OutlinedButton(
                              style: OutlinedButton.styleFrom(foregroundColor: _gold, side: const BorderSide(color: _gold)),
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
}

// ─────────────────────────── مشترياتي ───────────────────────────

const _cardTopP = Color(0xFF1C1838);
const _cardBottomP = Color(0xFF110E24);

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
    setState(() => _busy = key);
    try {
      await job();
      if (mounted) showAppSnack(context, done);
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _renew(Map<String, dynamic> x) async {
    final price = (x['renewPrice'] as num?)?.toInt() ?? 0;
    final days = (x['durationDays'] as num?)?.toInt() ?? 0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${x['active'] == true ? 'تجديد' : 'إعادة شراء'} «${x['name']}»؟'),
        content: Text('السعر $price عملة${days > 0 ? ' لمدة $days يوم تُضاف للمدة المتبقية' : ''}. رصيدك ${st.goldCoins}.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد')),
        ],
      ),
    );
    if (ok != true) return;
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
    final color = urgent ? const Color(0xFFF87171) : _gold;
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
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(v.toString().padLeft(2, '0'),
                      style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 16, fontFeatures: const [FontFeature.tabularFigures()])),
                ),
                Text(label, style: const TextStyle(color: Colors.white54, fontSize: 10)),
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
    final accent = isId ? idTierColors(x['tier']?.toString() ?? '')[1] : (rarity?.color ?? _gold);
    final key = '${x['id']}';
    final (statusText, statusColor) = !active
        ? ('منتهية', const Color(0xFFF87171))
        : equipped
            ? ('مستخدمة الآن', const Color(0xFF34D399))
            : exp == null
                ? ('دائمة', _gold)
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
      preview = const Icon(Icons.auto_awesome_rounded, color: _gold, size: 40);
    }
    return Opacity(
      opacity: active ? 1 : 0.72,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_cardTopP, _cardBottomP]),
          border: Border.all(color: equipped ? _gold : accent.withValues(alpha: 0.6), width: equipped ? 2 : 1.2),
          boxShadow: [BoxShadow(color: accent.withValues(alpha: active ? 0.22 : 0.05), blurRadius: 14)],
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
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
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: RadialGradient(colors: [accent.withValues(alpha: 0.28), Colors.transparent]),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Center(child: RepaintBoundary(child: FittedBox(fit: BoxFit.scaleDown, child: preview))),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${x['name']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15.5)),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _pill('${x['typeLabel'] ?? ''}', Colors.white70),
                            _pill(statusText, statusColor),
                            if (rarity != null) _pill(rarity.label, rarity.color),
                          ],
                        ),
                        if (exp == null && active) ...[
                          const SizedBox(height: 6),
                          const Text('ملكية دائمة لا تنتهي', style: TextStyle(color: Colors.white54, fontSize: 12)),
                        ],
                        if (!active && exp != null) ...[
                          const SizedBox(height: 6),
                          Text('انتهت في ${exp.year}/${exp.month}/${exp.day}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (active && exp != null) ...[
                const SizedBox(height: 10),
                _countdown(exp, (x['durationDays'] as num?)?.toInt() ?? 0),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  if (!isId && active)
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: equipped ? Colors.white70 : const Color(0xFF34D399),
                          side: BorderSide(color: equipped ? Colors.white24 : const Color(0xFF34D399)),
                        ),
                        onPressed: _busy != null
                            ? null
                            : () => _run(
                                  key,
                                  () => st.equipCosmetic(x['type'].toString(), equipped ? null : x['id'].toString()),
                                  equipped ? 'أُزيلت من ملفك' : 'صارت في ملفك ✨',
                                ),
                        icon: Icon(equipped ? Icons.visibility_off_rounded : Icons.check_circle_outline_rounded, size: 18),
                        label: FittedBox(fit: BoxFit.scaleDown, child: Text(equipped ? 'إزالة من ملفي' : 'استخدام')),
                      ),
                    ),
                  if (!isId && active && (x['renewable'] == true)) const SizedBox(width: 8),
                  if (x['renewable'] == true || !active)
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: const Color(0xFF3B2A00)),
                        onPressed: _busy != null ? null : () => _renew(x),
                        icon: _busy == key
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.autorenew_rounded, size: 18),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(active ? 'تجديد ' : 'إعادة شراء ', style: const TextStyle(fontWeight: FontWeight.w900)),
                              Text('${x['renewPrice'] ?? x['price'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w900)),
                              const SizedBox(width: 4),
                              const GoldCoin3D(size: 15),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: color.withValues(alpha: 0.12),
          border: Border.all(color: color.withValues(alpha: 0.55), width: 0.8),
        ),
        child: Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800)),
      );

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
    Widget title(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
          child: Text(t, style: const TextStyle(color: _gold, fontWeight: FontWeight.w900, fontSize: 15)),
        );
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 30),
        children: [
          if (_error != null)
            Padding(padding: const EdgeInsets.all(20), child: Text(_error!, style: const TextStyle(color: Colors.white70))),
          if (d == null && _error == null)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: _gold))),
          if (d != null && items.isEmpty)
            const Padding(
              padding: EdgeInsets.all(30),
              child: Column(children: [
                Icon(Icons.shopping_bag_outlined, size: 56, color: Colors.white38),
                SizedBox(height: 8),
                Text('لم تشترِ شيئاً بعد. اختر من الإطارات والأسماء والعلامات والغلاف والأرقام.',
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.white60)),
              ]),
            ),
          if (active.isNotEmpty) ...[title('النشطة (${active.length})'), for (final x in active) _card(x)],
          if (expired.isNotEmpty) ...[title('المنتهية (${expired.length})'), for (final x in expired) _card(x)],
          if (history.isNotEmpty) ...[
            title('سجل المشتريات'),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: Colors.white.withValues(alpha: 0.04),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                children: [
                  for (final h in history)
                    ListTile(
                      dense: true,
                      leading: Icon(h['kind'] == 'premiumId' ? Icons.tag_rounded : Icons.auto_awesome_rounded, color: _gold),
                      title: Text('${h['name'] ?? h['itemId']}', style: const TextStyle(color: Colors.white)),
                      subtitle: Text(_date(h['at']) + (h['expiresAt'] != null ? ' • حتى ${_date(h['expiresAt'])}' : ''),
                          style: const TextStyle(color: Colors.white54)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('${h['price'] ?? 0}', style: const TextStyle(color: _gold, fontWeight: FontWeight.w900)),
                          const SizedBox(width: 4),
                          const GoldCoin3D(size: 15),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
