import 'dart:async';

import '../../core/ui_text.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/live_tracker.dart';
import '../../core/local_notify.dart';
import '../../main.dart';
import '../address_picker.dart' show AddressField;
import '../chats_page.dart';
import '../coin_store_page.dart';
import '../notifications_page.dart';
import '../rides/parcel_widgets.dart';
import '../support_page.dart';
import '../ui_kit.dart';
import 'partner_state.dart';

/// وضع الأعمال داخل تطبيق المستخدمين: التسجيل كجهة، ثم واجهة السائق أو المتجر.
class BusinessModePage extends StatefulWidget {
  final HarajState st;
  const BusinessModePage(this.st, {super.key});

  @override
  State<BusinessModePage> createState() => _BusinessModePageState();
}

class _BusinessModePageState extends State<BusinessModePage> {
  late final PartnerState ps = PartnerState(widget.st);

  @override
  void dispose() {
    ps.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PartnerGate(st: widget.st, ps: ps);
}

const _typeIcons = {
  'driver': Icons.local_shipping_rounded,
  'car_showroom': Icons.directions_car_rounded,
  'furniture_showroom': Icons.chair_rounded,
  'real_estate': Icons.apartment_rounded,
  'hotel': Icons.hotel_rounded,
  'merchant': Icons.store_mall_directory_rounded,
  'apartment_owner': Icons.house_rounded,
};

/// يحدد الشاشة حسب حالة الجهة: تسجيل، مراجعة، معتمد.
class PartnerGate extends StatefulWidget {
  final HarajState st;
  final PartnerState ps;
  const PartnerGate({super.key, required this.st, required this.ps});

  @override
  State<PartnerGate> createState() => _PartnerGateState();
}

class _PartnerGateState extends State<PartnerGate> {
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    widget.ps.load();
    // مراجعة الإدارة قد تتم في أي لحظة.
    _poll = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!widget.ps.approved) widget.ps.load();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ps = widget.ps;
    return AnimatedBuilder(
      animation: ps,
      builder: (context, _) {
        if (!ps.loaded) {
          return Scaffold(appBar: AppBar(title: const Text('حساب الأعمال')), body: const Center(child: CircularProgressIndicator()));
        }
        if (ps.error != null && ps.partner == null && ps.types.isEmpty) {
          return Scaffold(
            appBar: AppBar(title: const Text('حساب الأعمال')),
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(ps.error!),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: ps.load, child: const Text('إعادة المحاولة')),
                ],
              ),
            ),
          );
        }
        switch (ps.status) {
          case 'approved':
            return ps.isDriver ? DriverHome(st: widget.st, ps: ps) : BusinessHome(st: widget.st, ps: ps);
          case 'pending':
            return _StatusScreen(
              st: widget.st,
              icon: Icons.hourglass_top_rounded,
              title: 'طلبك قيد المراجعة',
              body: 'يراجع فريق الإدارة مستنداتك، وستصلك النتيجة في الإشعارات.',
              onRefresh: ps.load,
            );
          case 'suspended':
            return _StatusScreen(
              st: widget.st,
              icon: Icons.block_rounded,
              title: 'تم إيقاف الحساب',
              body: ps.partner?['note']?.toString().isNotEmpty == true ? ps.partner!['note'].toString() : 'تواصل مع الدعم الفني.',
              onRefresh: ps.load,
            );
          default:
            return ApplyPage(st: widget.st, ps: ps);
        }
      },
    );
  }
}

class _StatusScreen extends StatelessWidget {
  final HarajState st;
  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onRefresh;
  const _StatusScreen({required this.st, required this.icon, required this.title, required this.body, required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(title: const Text('حساب الأعمال')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 72, color: p.gold),
              const SizedBox(height: 14),
              Text(title, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: p.ink)),
              const SizedBox(height: 8),
              Text(body, textAlign: TextAlign.center, style: TextStyle(color: p.muted, height: 1.6)),
              const SizedBox(height: 20),
              OutlinedButton.icon(onPressed: onRefresh, icon: const Icon(Icons.refresh_rounded), label: const Text('تحديث الحالة')),
              TextButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SupportChatPage(st))),
                child: const Text('تواصل مع الدعم الفني'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────── التسجيل كجهة ───────────────────────────

class ApplyPage extends StatefulWidget {
  final HarajState st;
  final PartnerState ps;
  const ApplyPage({super.key, required this.st, required this.ps});

  @override
  State<ApplyPage> createState() => _ApplyPageState();
}

class _ApplyPageState extends State<ApplyPage> {
  String? _type;
  final nameCtrl = TextEditingController();
  final cityCtrl = TextEditingController();
  final descCtrl = TextEditingController();
  final plateCtrl = TextEditingController();
  final modelCtrl = TextEditingController();
  final colorCtrl = TextEditingController();
  String _vehicle = 'pickup';
  final Map<String, String> _docs = {};
  String? _uploading;
  bool _sending = false;

  @override
  void dispose() {
    for (final c in [nameCtrl, cityCtrl, descCtrl, plateCtrl, modelCtrl, colorCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> get _required {
    final t = widget.ps.types[_type];
    return t is Map && t['docs'] is Map ? Map<String, dynamic>.from(t['docs'] as Map) : const {};
  }

  Future<void> _upload(String key) async {
    final bytes = await pickImageBytes(context, document: true);
    if (bytes == null || bytes.isEmpty || !mounted) return;
    setState(() => _uploading = key);
    try {
      final url = await widget.st.uploadImage(bytes, contentType: imageMimeOf(bytes), private: true);
      setState(() => _docs[key] = url);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _uploading = null);
    }
  }

  Future<void> _submit() async {
    final type = _type;
    if (type == null) return;
    if (nameCtrl.text.trim().length < 2) {
      showAppSnack(context, 'اكتب اسم الجهة أو اسمك التجاري', error: true);
      return;
    }
    final missing = _required.keys.where((k) => !_docs.containsKey(k)).toList();
    if (missing.isNotEmpty) {
      showAppSnack(context, 'أرفق: ${_required[missing.first]}', error: true);
      return;
    }
    if (type == 'driver' && plateCtrl.text.trim().isEmpty) {
      showAppSnack(context, 'اكتب رقم لوحة السيارة', error: true);
      return;
    }
    setState(() => _sending = true);
    try {
      await widget.ps.apply(
        type: type,
        businessName: nameCtrl.text.trim(),
        city: cityCtrl.text.trim(),
        description: descCtrl.text.trim(),
        docs: Map.of(_docs)..removeWhere((k, _) => !_required.containsKey(k)),
        vehicle: type == 'driver' ? {'kind': _vehicle, 'plate': plateCtrl.text.trim(), 'model': modelCtrl.text.trim(), 'color': colorCtrl.text.trim()} : null,
      );
      if (mounted) showAppSnack(context, 'تم إرسال طلبك للمراجعة ✅');
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final types = widget.ps.types;
    final rejected = widget.ps.status == 'rejected';
    return Scaffold(
      appBar: AppBar(title: const Text('التسجيل كحساب أعمال')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (rejected)
            Card(
              color: p.danger.withValues(alpha: 0.1),
              child: ListTile(
                leading: Icon(Icons.error_outline_rounded, color: p.danger),
                title: const Text('لم يُعتمد طلبك السابق'),
                subtitle: RawText(widget.ps.partner?['note']?.toString() ?? uiText('أعد إرسال المستندات بوضوح')!),
              ),
            ),
          Text('اختر نوع نشاطك', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: p.ink)),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            children: [
              for (final e in types.entries)
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => setState(() => _type = e.key),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: _type == e.key ? LinearGradient(colors: [p.primaryDark, p.primary]) : null,
                      color: _type == e.key ? null : p.card,
                      border: Border.all(color: _type == e.key ? p.primary : p.border),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(_typeIcons[e.key] ?? Icons.business_rounded, size: 32, color: _type == e.key ? Colors.white : p.primary),
                        const SizedBox(height: 6),
                        Text('${(e.value as Map)['label']}',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _type == e.key ? Colors.white : p.ink)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          if (_type != null) ...[
            const SizedBox(height: 16),
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(labelText: _type == 'driver' ? 'اسمك كما يظهر للعملاء' : 'الاسم التجاري'),
            ),
            const SizedBox(height: 10),
            AddressField(
              st: widget.st,
              label: 'المدينة',
              city: cityCtrl.text,
              onPicked: (a) => setState(() => cityCtrl.text = a.city.isNotEmpty ? a.city : a.region),
            ),
            const SizedBox(height: 10),
            TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'نبذة (اختياري)')),
            if (_type == 'driver') ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _vehicle,
                decoration: const InputDecoration(labelText: 'نوع السيارة'),
                items: const [
                  DropdownMenuItem(value: 'sedan', child: Text('مشاوير: اقتصادي (حتى 4 ركاب)')),
                  DropdownMenuItem(value: 'comfort', child: Text('مشاوير: مريح')),
                  DropdownMenuItem(value: 'family', child: Text('مشاوير: عائلي (حتى 7 ركاب)')),
                  DropdownMenuItem(value: 'pickup', child: Text('ونيت')),
                  DropdownMenuItem(value: 'dyna', child: Text('دينا')),
                  DropdownMenuItem(value: 'lorry', child: Text('لوري')),
                  DropdownMenuItem(value: 'carCarrier', child: Text('سطحة')),
                ],
                onChanged: (v) => setState(() => _vehicle = v ?? 'pickup'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: TextField(controller: plateCtrl, decoration: const InputDecoration(labelText: 'رقم اللوحة'))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: modelCtrl, decoration: const InputDecoration(labelText: 'الموديل'))),
                ],
              ),
              const SizedBox(height: 10),
              TextField(controller: colorCtrl, decoration: const InputDecoration(labelText: 'لون السيارة (يظهر للعميل)')),
            ],
            const SizedBox(height: 16),
            Text('المستندات المطلوبة', style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
            Text('تُحفظ بشكل خاص ولا يراها إلا فريق المراجعة.', style: TextStyle(color: p.muted, fontSize: 12)),
            const SizedBox(height: 8),
            for (final e in _required.entries)
              Card(
                child: ListTile(
                  leading: _docs.containsKey(e.key)
                      ? CircleAvatar(backgroundColor: p.success, child: const Icon(Icons.check_rounded, color: Colors.white))
                      : CircleAvatar(backgroundColor: p.primary.withValues(alpha: 0.12), child: Icon(Icons.upload_file_rounded, color: p.primary)),
                  title: Text('${e.value}'),
                  subtitle: Text(_docs.containsKey(e.key) ? 'تم الرفع' : 'إجباري'),
                  trailing: _uploading == e.key
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                      : TextButton(onPressed: () => _upload(e.key), child: Text(_docs.containsKey(e.key) ? 'تغيير' : 'رفع')),
                ),
              ),
            const SizedBox(height: 16),
            if (((widget.ps.config['partnerUpgradeCostCoins'] as num?) ?? 0) > 0)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: p.gold.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p.gold.withValues(alpha: 0.5)),
                ),
                child: Row(
                  children: [
                    const GoldCoin3D(size: 26),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'رسوم ترقية الحساب ${widget.ps.config['partnerUpgradeCostCoins']} قطعة ذهبية '
                        '(رصيدك ${widget.st.goldCoins})، وتُسترد كاملة إذا رُفض الطلب.',
                        style: TextStyle(color: p.ink, fontWeight: FontWeight.w700, height: 1.5),
                      ),
                    ),
                  ],
                ),
              ),
            FilledButton.icon(
              onPressed: _sending || _uploading != null ? null : _submit,
              icon: const Icon(Icons.workspace_premium_rounded),
              label: Text(_sending ? 'جاري الإرسال...' : 'ترقية الحساب وإرسال للمراجعة'),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────── تطبيق السائق ───────────────────────────

class DriverHome extends StatefulWidget {
  final HarajState st;
  final PartnerState ps;
  const DriverHome({super.key, required this.st, required this.ps});

  @override
  State<DriverHome> createState() => _DriverHomeState();
}

class _DriverHomeState extends State<DriverHome> {
  int _tab = 0;
  Timer? _poll;
  final LiveTracker _tracker = LiveTracker();
  DateTime _lastSent = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _refresh();
    // تحديث سريع ليصل الطلب لأقرب سائق خلال ثوانٍ.
    _poll = Timer.periodic(const Duration(seconds: 8), (_) => _refresh());
    if (widget.ps.online) _startTracking();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _tracker.stop();
    // الخروج من وضع الأعمال يوقف استقبال الطلبات حتى لا تُسند طلبات لسائق لا يراها.
    if (widget.ps.online) unawaited(widget.ps.setOnline(false).catchError((_) {}));
    super.dispose();
  }

  final Set<String> _prompted = {};

  /// نافذة الطلب الجديد: قبول أو رفض أو تعديل السعر ضمن الحد، مع عدّاد المهلة.
  Future<void> _promptIncoming() async {
    final j = widget.ps.offeredToMe;
    if (j == null || !mounted) return;
    final id = j['id'].toString();
    if (_prompted.contains(id)) return;
    _prompted.add(id);
    final action = await showDialog<(String, int?)>(
      context: context,
      barrierDismissible: false,
      builder: (_) => IncomingJobDialog(job: j),
    );
    if (action == null || !mounted) return;
    try {
      switch (action.$1) {
        case 'accept':
          await widget.ps.accept(id);
          if (mounted) showAppSnack(context, 'تم قبول الطلب ✅ تجده في «رحلاتي» • الدفع كاش من العميل');
        case 'offer':
          await widget.ps.offer(id, action.$2!);
          if (mounted) showAppSnack(context, 'أُرسل سعرك للعميل، سنبلغك بقراره');
        case 'reject':
          await widget.ps.reject(id);
      }
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _refresh() async {
    try {
      final fresh = await widget.ps.loadJobs();
      if (widget.ps.offeredToMe != null) {
        unawaited(_promptIncoming());
      }
      if (fresh > 0) {
        await LocalNotify.instance.show(
          id: DateTime.now().millisecondsSinceEpoch & 0x7fffffff,
          title: 'طلب نقل جديد قريب منك 📦',
          body: 'لديك $fresh طلب جديد، افتح التطبيق للقبول أو تقديم عرض.',
        );
      }
      await widget.st.fetchNotifications();
    } catch (_) {}
  }

  Future<void> _startTracking() async {
    // موقع السيارة يُرسل باستمرار ليتابعه العميل مباشرة (يستمر بعد إغلاق التطبيق مع إشعار دائم).
    await _tracker.start((pos) {
      final now = DateTime.now();
      if (now.difference(_lastSent).inSeconds < 8) return;
      _lastSent = now;
      widget.ps.sendLocation(pos.latitude, pos.longitude, speed: pos.speed, heading: pos.heading);
    });
  }

  Future<void> _toggleOnline(bool on) async {
    try {
      await widget.ps.setOnline(on);
      if (on) {
        await _startTracking();
      } else {
        await _tracker.stop();
      }
      if (mounted) showAppSnack(context, on ? 'أنت متصل الآن وتصلك الطلبات القريبة' : 'أنت غير متصل');
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final ps = widget.ps;
    return AnimatedBuilder(
      animation: Listenable.merge([st, ps]),
      builder: (context, _) {
        final pages = [
          _JobsTab(st: st, ps: ps, onToggle: _toggleOnline),
          _MyTripsTab(st: st, ps: ps),
          _WalletTab(st: st, ps: ps),
          _AccountTab(st: st, ps: ps),
        ];
        return Scaffold(
          appBar: AppBar(
            title: RawText(ps.partner?['businessName']?.toString() ?? uiText('حساب الأعمال')!),
            actions: [
              NotificationBell(st, color: const Color(0xFFF5B942)),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 10),
                child: CoinsPill(st: st, onTap: () => setState(() => _tab = 2)),
              ),
            ],
          ),
          body: pages[_tab],
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              NavigationDestination(
                icon: Badge(isLabelVisible: ps.available.isNotEmpty, label: Text('${ps.available.length}'), child: const Icon(Icons.inbox_rounded)),
                label: 'الطلبات',
              ),
              const NavigationDestination(icon: Icon(Icons.route_rounded), label: 'رحلاتي'),
              const NavigationDestination(icon: Icon(Icons.account_balance_wallet_rounded), label: 'المحفظة'),
              const NavigationDestination(icon: Icon(Icons.person_rounded), label: 'حسابي'),
            ],
          ),
        );
      },
    );
  }
}

class _JobsTab extends StatelessWidget {
  final HarajState st;
  final PartnerState ps;
  final ValueChanged<bool> onToggle;
  const _JobsTab({required this.st, required this.ps, required this.onToggle});

  Future<void> _offer(BuildContext context, Map<String, dynamic> j) async {
    final price = await pickCounterPrice(context, j);
    if (price == null || !context.mounted) return;
    try {
      await ps.offer(j['id'].toString(), price);
      if (context.mounted) showAppSnack(context, 'وصل عرضك للعميل، سنبلغك عند قبوله');
    } catch (e) {
      if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _accept(BuildContext context, Map<String, dynamic> j) async {
    if (st.goldCoins < ps.acceptFee) {
      showAppSnack(context, 'اشحن محفظتك أولاً: عمولة القبول ${ps.acceptFee} عملة', error: true);
      Navigator.push(context, MaterialPageRoute(builder: (_) => CoinStorePage(st)));
      return;
    }
    try {
      await ps.accept(j['id'].toString());
      if (context.mounted) showAppSnack(context, 'تم قبول الطلب ✅ تجده في «رحلاتي»');
    } catch (e) {
      if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return RefreshIndicator(
      onRefresh: () => ps.loadJobs(),
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            child: SwitchListTile(
              secondary: Icon(ps.online ? Icons.wifi_tethering_rounded : Icons.portable_wifi_off_rounded,
                  color: ps.online ? p.success : p.muted),
              title: Text(ps.online ? 'متصل — يصلك أقرب طلب أولاً' : 'غير متصل'),
              subtitle: Text(
                'الدفع كاش من العميل • عمولة التطبيق ${ps.commissionPercent.toStringAsFixed(0)}%'
                '${ps.acceptFee > 0 ? ' • رسوم القبول ${ps.acceptFee} عملة' : ''}',
              ),
              value: ps.online,
              onChanged: onToggle,
            ),
          ),
          if (ps.dues > 0)
            Card(
              color: (ps.duesBlocked ? p.danger : p.gold).withValues(alpha: 0.1),
              child: ListTile(
                leading: Icon(ps.duesBlocked ? Icons.block_rounded : Icons.account_balance_rounded,
                    color: ps.duesBlocked ? p.danger : p.gold),
                title: Text('مستحقات التطبيق عليك: ${ps.dues.toStringAsFixed(2)} ر.س'),
                subtitle: Text(ps.duesBlocked
                    ? 'وصلت الحد (${ps.maxDues.toStringAsFixed(0)} ر.س): سدّد للإدارة لتستقبل طلبات جديدة'
                    : 'عمولة المشاوير المكتملة، تُسدَّد للإدارة${ps.maxDues > 0 ? ' (الحد ${ps.maxDues.toStringAsFixed(0)} ر.س)' : ''}'),
              ),
            ),
          if (ps.available.isEmpty)
            Padding(
              padding: const EdgeInsets.all(40),
              child: Column(
                children: [
                  Icon(Icons.inbox_outlined, size: 60, color: p.muted),
                  const SizedBox(height: 8),
                  Text('لا توجد طلبات قريبة الآن', style: TextStyle(color: p.muted)),
                ],
              ),
            ),
          for (final j in ps.available) _JobCard(job: j, actions: [
            Expanded(
              child: FilledButton(
                onPressed: j['awaitingCustomer'] == true ? null : () => _accept(context, j),
                child: Text(j['awaitingCustomer'] == true ? 'بانتظار العميل' : 'قبول ${j['estimatedCost'] ?? ''} ر.س كاش'),
              ),
            ),
            const SizedBox(width: 6),
            OutlinedButton(onPressed: () => _offer(context, j), child: Text(j['myOffer'] == null ? 'سعر آخر' : 'عرضك ${(j['myOffer'] as Map)['price']}')),
            IconButton(
              tooltip: 'رفض',
              onPressed: () => ps.reject(j['id'].toString()),
              icon: Icon(Icons.close_rounded, color: p.danger),
            ),
          ]),
        ],
      ),
    );
  }
}

class _JobCard extends StatelessWidget {
  final Map<String, dynamic> job;
  final List<Widget> actions;
  const _JobCard({required this.job, required this.actions});

  Future<void> _maps(Object? point) async {
    if (point is! Map) return;
    await launchUrl(Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${point['lat']},${point['lng']}'),
        mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final photos = [for (final x in (job['photos'] as List? ?? const [])) x.toString()];
    final pickup = job['pickup'] is Map ? job['pickup'] as Map : const {};
    final dropoff = job['dropoff'] is Map ? job['dropoff'] as Map : const {};
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (job['offeredToMe'] == true)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: p.success.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: Row(children: [
                  Icon(Icons.bolt_rounded, color: p.success, size: 18),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text('معروض عليك الآن لأنك الأقرب', style: TextStyle(color: p.success, fontWeight: FontWeight.w800)),
                  ),
                ]),
              ),
            Row(
              children: [
                Icon(serviceIcon(job['service']?.toString() ?? ''), color: p.primary),
                const SizedBox(width: 8),
                Expanded(child: RawText('${job['itemTitle']}', style: TextStyle(fontWeight: FontWeight.w900, color: p.ink, fontSize: 16))),
                if (job['fromMeKm'] != null) Text('يبعد ${job['fromMeKm']} كم', style: TextStyle(color: p.gold, fontWeight: FontWeight.w800)),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(spacing: 6, runSpacing: 4, children: [
                Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(serviceIcon(job['service']?.toString() ?? ''), size: 16),
                  label: Text(serviceLabel(job['service']?.toString() ?? '')),
                ),
                if (job['needsCode'] == true)
                  const Chip(
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(Icons.pin_rounded, size: 16),
                    label: Text('التسليم بكود وصور'),
                  ),
              ]),
            ),
            if (job['parcel'] is Map) ...[
              const SizedBox(height: 8),
              ParcelSummary(parcel: Map<String, dynamic>.from(job['parcel'] as Map)),
              NetPhotosRow(title: 'صوري عند الاستلام', urls: [for (final x in (job['pickupPhotos'] as List? ?? const [])) x.toString()]),
              NetPhotosRow(title: 'صوري عند التسليم', urls: [for (final x in (job['deliveryPhotos'] as List? ?? const [])) x.toString()]),
            ] else if (photos.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 80,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final u in photos)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(u, width: 100, height: 80, fit: BoxFit.cover,
                              errorBuilder: (context, error, stack) => const SizedBox(width: 100)),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
            InkWell(
              onTap: () => _maps(pickup),
              child: Row(children: [
                Icon(Icons.trip_origin_rounded, color: p.success, size: 18),
                const SizedBox(width: 6),
                Expanded(child: Text('الاستلام: ${job['pickupLabel']?.toString().isNotEmpty == true ? job['pickupLabel'] : '${pickup['city'] ?? pickup['district'] ?? 'على الخريطة'}'}')),
                Icon(Icons.navigation_rounded, color: p.primary, size: 18),
              ]),
            ),
            const SizedBox(height: 4),
            InkWell(
              onTap: () => _maps(dropoff),
              child: Row(children: [
                Icon(Icons.location_on_rounded, color: p.danger, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text((job['dropoffLabel']?.toString().isNotEmpty == true
                          ? 'التوصيل: ${job['dropoffLabel']}'
                          : 'التوصيل: ${dropoff['district'] ?? ''} ${dropoff['city'] ?? ''}')
                      .trim()),
                ),
                Icon(Icons.navigation_rounded, color: p.primary, size: 18),
              ]),
            ),
            const SizedBox(height: 4),
            Text(
              '${job['distanceKm'] != null ? 'مسافة الرحلة ${job['distanceKm']} كم • ' : ''}العمال ${job['helpers'] ?? 0} • ${job['schedule'] ?? ''} • الدفع كاش',
              style: TextStyle(color: p.muted, fontSize: 12),
            ),
            if ((job['note']?.toString() ?? '').isNotEmpty) Text('ملاحظة: ${job['note']}', style: TextStyle(color: p.ink, fontSize: 12.5)),
            if ((job['customerPhone']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(children: [
                Icon(Icons.person_rounded, color: p.primary, size: 18),
                const SizedBox(width: 6),
                Expanded(child: Text('${job['customerName']} • ${job['customerPhone']}')),
                IconButton.filledTonal(
                  onPressed: () => launchUrl(Uri(scheme: 'tel', path: job['customerPhone'].toString())),
                  icon: const Icon(Icons.call_rounded),
                ),
              ]),
            ],
            const SizedBox(height: 8),
            Row(children: actions),
          ],
        ),
      ),
    );
  }
}

class _MyTripsTab extends StatelessWidget {
  final HarajState st;
  final PartnerState ps;
  const _MyTripsTab({required this.st, required this.ps});

  /// تغيير حالة الرحلة. الطرد يتطلب كود الاستلام/التسليم وصور قبل وبعد التوصيل.
  Future<void> _advance(BuildContext context, Map<String, dynamic> j, String next) async {
    final id = j['id'].toString();
    try {
      if (j['needsCode'] == true) {
        final proof = await showHandoverSheet(context, st, pickup: next == 'onTheWay');
        if (proof == null || !context.mounted) return;
        await ps.setJobStatus(id, next, code: proof.code, photos: proof.photos);
      } else {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(next == 'onTheWay' ? 'تأكيد الاستلام' : 'تأكيد التوصيل'),
            content: Text(next == 'onTheWay'
                ? 'هل استلمت العميل أو الحمولة وانطلقت؟'
                : 'هل وصلت وتم استلام الأجرة كاش (${j['finalCost'] ?? j['estimatedCost'] ?? ''} ر.س)؟'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لا')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('نعم')),
            ],
          ),
        );
        if (ok != true) return;
        await ps.setJobStatus(id, next);
      }
      if (context.mounted) showAppSnack(context, next == 'onTheWay' ? 'تم تأكيد الاستلام ✅' : 'تم التوصيل ✅');
    } catch (e) {
      if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (ps.mine.isEmpty) {
      return Center(child: Text('لا توجد رحلات بعد', style: TextStyle(color: p.muted)));
    }
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        for (final j in ps.mine)
          _JobCard(job: j, actions: [
            Expanded(
              child: switch (j['status']) {
                'assigned' => FilledButton.icon(
                    onPressed: () => _advance(context, j, 'onTheWay'),
                    icon: Icon(j['needsCode'] == true ? Icons.pin_rounded : Icons.local_shipping_rounded),
                    label: Text(j['needsCode'] == true ? 'استلام الطلبية بالكود' : 'استلمت العميل — في الطريق'),
                  ),
                'onTheWay' => FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: p.success),
                    onPressed: () => _advance(context, j, 'delivered'),
                    icon: const Icon(Icons.check_circle_rounded),
                    label: Text(j['needsCode'] == true ? 'تسليم الطلبية بالكود' : 'تم التوصيل'),
                  ),
                'delivered' => Text('تم التوصيل ✅ • ${j['finalCost'] ?? ''} ر.س',
                    textAlign: TextAlign.center, style: TextStyle(color: p.success, fontWeight: FontWeight.w800)),
                _ => Text('${j['status']}', textAlign: TextAlign.center),
              },
            ),
          ]),
      ],
    );
  }
}

class _WalletTab extends StatelessWidget {
  final HarajState st;
  final PartnerState ps;
  const _WalletTab({required this.st, required this.ps});

  void _duesLog(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.75,
        child: FutureBuilder<Map<String, dynamic>>(
          future: ps.loadDues(),
          builder: (ctx, snap) {
            final p = ctx.palette;
            if (snap.hasError) return Center(child: Text(friendlyError(snap.error!)));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final d = snap.data!;
            final items = (d['items'] as List? ?? const []).whereType<Map>().toList();
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Text('مستحقات التطبيق: ${((d['due'] as num?) ?? 0).toStringAsFixed(2)} ر.س',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: p.ink)),
                Text(
                    'العمولة ${(d['commissionPercent'] as num?) ?? 0}% من كل مشوار مكتمل • المسدد ${((d['settled'] as num?) ?? 0).toStringAsFixed(2)} ر.س',
                    style: TextStyle(color: p.muted, fontSize: 12)),
                const SizedBox(height: 8),
                if (items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('لا توجد عمولات بعد', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                  ),
                for (final it in items)
                  ListTile(
                    dense: true,
                    leading: Icon(it['type'] == 'settle' ? Icons.check_circle_rounded : Icons.receipt_rounded,
                        color: it['type'] == 'settle' ? p.success : p.gold),
                    title: Text(it['type'] == 'settle'
                        ? 'سداد ${it['amount']} ر.س'
                        : 'عمولة ${it['amount']} ر.س من مشوار ${it['cost']} ر.س'),
                    subtitle: Text(formatAgo(DateTime.tryParse('${it['at']}')?.toLocal() ?? DateTime.now())),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(colors: [Color(0xFF3B2A05), Color(0xFF8A6209), Color(0xFFD4A017)]),
            boxShadow: [BoxShadow(color: p.gold.withValues(alpha: 0.35), blurRadius: 18, offset: const Offset(0, 8))],
          ),
          child: Column(
            children: [
              const GoldCoin3D(size: 56),
              const SizedBox(height: 10),
              Text('${st.goldCoins}', style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w900)),
              const Text('رصيد المحفظة (عملة ذهبية)', style: TextStyle(color: Colors.white70)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CoinStorePage(st))),
          icon: const Icon(Icons.add_card_rounded),
          label: const Text('شحن المحفظة'),
        ),
        const SizedBox(height: 10),
        if (ps.isDriver) ...[
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: Icon(Icons.account_balance_rounded, color: ps.duesBlocked ? p.danger : p.gold),
              title: Text('مستحقات التطبيق: ${ps.dues.toStringAsFixed(2)} ر.س'),
              subtitle: Text(
                  'الدفع كاش من العميل، والتطبيق يأخذ عمولة ${ps.commissionPercent.toStringAsFixed(0)}% من كل مشوار تُسدَّد للإدارة'),
              trailing: const Icon(Icons.chevron_left_rounded),
              onTap: () => _duesLog(context),
            ),
          ),
        ],
        const SizedBox(height: 10),
        Text('رصيد العملات يُستخدم لخدمات التطبيق مثل نشر المنتجات حسب أسعار الإدارة.',
            textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12)),
      ],
    );
  }
}

class _AccountTab extends StatelessWidget {
  final HarajState st;
  final PartnerState ps;
  const _AccountTab({required this.st, required this.ps});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final partner = ps.partner ?? const {};
    final vehicle = partner['vehicle'] is Map ? partner['vehicle'] as Map : null;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Center(
          child: CircleAvatar(
            radius: 42,
            backgroundColor: p.primary.withValues(alpha: 0.12),
            backgroundImage: (partner['logoUrl']?.toString() ?? '').startsWith('https://') ? NetworkImage(partner['logoUrl'].toString()) : null,
            child: (partner['logoUrl']?.toString() ?? '').startsWith('https://')
                ? null
                : Icon(_typeIcons[partner['type']] ?? Icons.business_rounded, size: 40, color: p.primary),
          ),
        ),
        const SizedBox(height: 10),
        RawText('${partner['businessName'] ?? ''}',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: p.ink)),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.verified_rounded, color: p.verifiedBlue, size: 18),
            const SizedBox(width: 4),
            Text('${partner['typeLabel'] ?? ''} معتمد', style: TextStyle(color: p.muted)),
          ],
        ),
        if (vehicle != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.local_shipping_rounded),
              title: RawText('${vehicle['plate']}'),
              subtitle: Text('${vehicle['kind']} ${vehicle['model'] ?? ''}'),
            ),
          ),
        if (partner['completedJobs'] != null && ps.isDriver)
          Card(child: ListTile(leading: const Icon(Icons.check_circle_rounded), title: Text('رحلات مكتملة: ${partner['completedJobs']}'))),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.notifications_rounded),
                title: const Text('الإشعارات'),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NotificationsPage(st))),
              ),
              ListTile(
                leading: const Icon(Icons.support_agent_rounded),
                title: const Text('الدعم الفني'),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SupportChatPage(st))),
              ),
              ListTile(
                leading: const Icon(Icons.shopping_bag_rounded),
                title: const Text('العودة لوضع التسوق'),
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────── تطبيق المعارض والمكاتب والفنادق ───────────────────────────

class BusinessHome extends StatefulWidget {
  final HarajState st;
  final PartnerState ps;
  const BusinessHome({super.key, required this.st, required this.ps});

  @override
  State<BusinessHome> createState() => _BusinessHomeState();
}

class _BusinessHomeState extends State<BusinessHome> {
  int _tab = 0;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    widget.ps.loadStore();
    widget.st.fetchChats();
    _poll = Timer.periodic(const Duration(seconds: 45), (_) {
      widget.st.fetchNotifications();
      widget.st.fetchChats();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final ps = widget.ps;
    return AnimatedBuilder(
      animation: Listenable.merge([st, ps]),
      builder: (context, _) {
        final pages = [
          _StoreTab(st: st, ps: ps),
          AddListingPage(st, sections: ps.sections, onAdded: () {
            ps.loadStore();
            setState(() => _tab = 0);
          }),
          ChatsPage(st),
          _WalletTab(st: st, ps: ps),
          _AccountTab(st: st, ps: ps),
        ];
        return Scaffold(
          appBar: _tab == 1 || _tab == 2
              ? null
              : AppBar(
                  title: RawText(ps.partner?['businessName']?.toString() ?? uiText('حساب الأعمال')!),
                  actions: [
                    NotificationBell(st, color: const Color(0xFFF5B942)),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 10),
                      child: CoinsPill(st: st, onTap: () => setState(() => _tab = 3)),
                    ),
                  ],
                ),
          body: pages[_tab],
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              const NavigationDestination(icon: Icon(Icons.storefront_rounded), label: 'متجري'),
              const NavigationDestination(icon: Icon(Icons.add_circle_rounded), label: 'منتج جديد'),
              NavigationDestination(
                icon: Badge(isLabelVisible: st.unreadChats > 0, label: Text('${st.unreadChats}'), child: const Icon(Icons.chat_rounded)),
                label: 'الرسائل',
              ),
              const NavigationDestination(icon: Icon(Icons.account_balance_wallet_rounded), label: 'المحفظة'),
              const NavigationDestination(icon: Icon(Icons.person_rounded), label: 'حسابي'),
            ],
          ),
        );
      },
    );
  }
}

class _StoreTab extends StatelessWidget {
  final HarajState st;
  final PartnerState ps;
  const _StoreTab({required this.st, required this.ps});

  Future<void> _edit(BuildContext context) async {
    final partner = ps.partner ?? const {};
    final name = TextEditingController(text: partner['businessName']?.toString() ?? '');
    final desc = TextEditingController(text: partner['description']?.toString() ?? '');
    final sections = [...ps.sections];
    final sectionCtrl = TextEditingController();
    String logo = partner['logoUrl']?.toString() ?? '';
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('تعديل المتجر', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    CircleAvatar(radius: 30, backgroundImage: logo.startsWith('https://') ? NetworkImage(logo) : null),
                    TextButton.icon(
                      onPressed: () async {
                        final bytes = await pickImageBytes(ctx);
                        if (bytes == null || bytes.isEmpty) return;
                        try {
                          final url = await st.uploadImage(bytes, contentType: imageMimeOf(bytes));
                          set(() => logo = url);
                        } catch (e) {
                          if (ctx.mounted) showAppSnack(ctx, friendlyError(e), error: true);
                        }
                      },
                      icon: const Icon(Icons.upload_rounded),
                      label: const Text('شعار المتجر'),
                    ),
                  ],
                ),
                TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المتجر')),
                const SizedBox(height: 10),
                TextField(controller: desc, maxLines: 3, decoration: const InputDecoration(labelText: 'وصف المتجر')),
                const SizedBox(height: 12),
                const Text('أقسام المتجر', style: TextStyle(fontWeight: FontWeight.w800)),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final s in sections) InputChip(label: RawText(s), onDeleted: () => set(() => sections.remove(s))),
                  ],
                ),
                Row(
                  children: [
                    Expanded(child: TextField(controller: sectionCtrl, decoration: const InputDecoration(labelText: 'قسم جديد (مثل: كنب، غرف نوم)'))),
                    IconButton(
                      onPressed: () {
                        final v = sectionCtrl.text.trim();
                        if (v.isNotEmpty && !sections.contains(v)) set(() => sections.add(v));
                        sectionCtrl.clear();
                      },
                      icon: const Icon(Icons.add_circle_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
              ],
            ),
          ),
        ),
      ),
    );
    if (saved == true) {
      try {
        await ps.updateProfile({'businessName': name.text.trim(), 'description': desc.text.trim(), 'sections': sections, 'logoUrl': logo});
        if (context.mounted) showAppSnack(context, 'تم حفظ المتجر');
      } catch (e) {
        if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
      }
    }
    name.dispose();
    desc.dispose();
    sectionCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final partner = ps.partner ?? const {};
    final logo = partner['logoUrl']?.toString() ?? '';
    return RefreshIndicator(
      onRefresh: ps.loadStore,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(colors: [p.primaryDark, p.primary]),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: Colors.white,
                  backgroundImage: logo.startsWith('https://') ? NetworkImage(logo) : null,
                  child: logo.startsWith('https://') ? null : Icon(_typeIcons[partner['type']] ?? Icons.storefront_rounded, color: p.primary, size: 30),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RawText('${partner['businessName'] ?? ''}',
                          style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
                      Text('${partner['typeLabel'] ?? ''} • ${partner['city'] ?? ''}', style: const TextStyle(color: Colors.white70)),
                      Text('${ps.storeListings.length} منتج نشط', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                ),
                IconButton(onPressed: () => _edit(context), icon: const Icon(Icons.edit_rounded, color: Colors.white)),
              ],
            ),
          ),
          if (ps.sections.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 6, children: [for (final s in ps.sections) Chip(label: RawText(s))]),
          ],
          const SizedBox(height: 10),
          if (ps.storeListings.isEmpty)
            Padding(
              padding: const EdgeInsets.all(30),
              child: Text('لا توجد منتجات بعد — أضف أول منتج من «منتج جديد»', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
            ),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.8,
            children: [
              for (final l in ps.storeListings)
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: (l['imageUrl']?.toString() ?? '').startsWith('https://')
                            ? Image.network(l['imageUrl'].toString(), fit: BoxFit.cover)
                            : Icon(Icons.image_rounded, color: p.muted),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            RawText('${l['title']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
                            Text('${l['priceSar']} ر.س', style: TextStyle(color: p.primary, fontWeight: FontWeight.w900)),
                            if ((l['section']?.toString() ?? '').isNotEmpty) RawText('${l['section']}', style: TextStyle(color: p.muted, fontSize: 11)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// يختار السائق سعراً معدّلاً ضمن الحد المسموح حول سعر التطبيق.
Future<int?> pickCounterPrice(BuildContext context, Map<String, dynamic> j) {
  final base = (j['estimatedCost'] as num?)?.toDouble() ?? 0;
  final min = ((j['priceMin'] as num?)?.toDouble() ?? base).clamp(1.0, double.infinity).toDouble();
  final max = ((j['priceMax'] as num?)?.toDouble() ?? base).clamp(min, double.infinity).toDouble();
  var value = base.clamp(min, max).toDouble();
  return showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('عدّل السعر'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${value.round()} ر.س', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
            Text('سعر التطبيق ${base.round()} ر.س • المسموح من ${min.round()} إلى ${max.round()}',
                textAlign: TextAlign.center, style: TextStyle(color: ctx.palette.muted, fontSize: 12)),
            if (max > min)
              Slider(
                value: value,
                min: min,
                max: max,
                divisions: ((max - min) / 5).round().clamp(1, 200).toInt(),
                label: '${value.round()}',
                onChanged: (v) => setState(() => value = v),
              ),
            Text('يصل السعر للعميل للموافقة، والدفع كاش عند الاستلام',
                style: TextStyle(color: ctx.palette.muted, fontSize: 11.5)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, value.round()), child: const Text('إرسال السعر')),
        ],
      ),
    ),
  );
}

/// نافذة الطلب الجديد للسائق الأقرب: قبول أو رفض أو تعديل السعر، مع عدّاد المهلة.
class IncomingJobDialog extends StatefulWidget {
  final Map<String, dynamic> job;
  const IncomingJobDialog({super.key, required this.job});

  @override
  State<IncomingJobDialog> createState() => _IncomingJobDialogState();
}

class _IncomingJobDialogState extends State<IncomingJobDialog> {
  Timer? _timer;
  int _left = 0;
  int _total = 0;

  DateTime? get _until => DateTime.tryParse(widget.job['offerExpiresAt']?.toString() ?? '');
  int _remaining() => _until == null ? 0 : _until!.difference(DateTime.now()).inSeconds;

  @override
  void initState() {
    super.initState();
    _left = _remaining();
    _total = _left;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (!mounted) return;
    final left = _remaining();
    if (_until != null && left <= 0) {
      // انتهت المهلة: ينتقل الطلب للسائق التالي تلقائياً.
      _timer?.cancel();
      Navigator.of(context).pop();
      return;
    }
    setState(() => _left = left);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final j = widget.job;
    final pickup = j['pickup'] is Map ? j['pickup'] as Map : const {};
    final dropoff = j['dropoff'] is Map ? j['dropoff'] as Map : const {};
    return AlertDialog(
      icon: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 64,
            height: 64,
            child: CircularProgressIndicator(
              value: _left <= 0 || _total <= 0 ? null : (_left / _total).clamp(0.0, 1.0),
              strokeWidth: 5,
              color: p.success,
            ),
          ),
          Icon(Icons.local_taxi_rounded, color: p.primary, size: 30),
        ],
      ),
      title: Text('طلب جديد لك${_left > 0 ? ' • $_left ث' : ''}', textAlign: TextAlign.center),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RawText('${j['itemTitle'] ?? 'مشوار'}',
              textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
          const SizedBox(height: 8),
          Text('${j['estimatedCost'] ?? ''} ر.س',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: p.success)),
          Text('الدفع كاش من العميل عند الاستلام',
              textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12)),
          const Divider(),
          Row(children: [
            Icon(Icons.trip_origin_rounded, color: p.success, size: 18),
            const SizedBox(width: 6),
            Expanded(
              child: RawText(j['pickupLabel']?.toString().isNotEmpty == true
                  ? '${j['pickupLabel']}'
                  : '${pickup['district'] ?? pickup['city'] ?? 'الاستلام'}'),
            ),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            Icon(Icons.location_on_rounded, color: p.danger, size: 18),
            const SizedBox(width: 6),
            Expanded(
              child: RawText(j['dropoffLabel']?.toString().isNotEmpty == true
                  ? '${j['dropoffLabel']}'
                  : '${dropoff['district'] ?? dropoff['city'] ?? 'التسليم'}'),
            ),
          ]),
          const SizedBox(height: 6),
          Text(
            '${j['fromMeKm'] != null ? 'يبعد عنك ${j['fromMeKm']} كم • ' : ''}${j['distanceKm'] != null ? 'المشوار ${j['distanceKm']} كم' : ''}',
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
        ],
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop<(String, int?)>(context, ('reject', null)),
          child: Text('رفض', style: TextStyle(color: p.danger)),
        ),
        OutlinedButton(
          onPressed: () async {
            final price = await pickCounterPrice(context, j);
            if (price != null && context.mounted) Navigator.pop<(String, int?)>(context, ('offer', price));
          },
          child: const Text('تعديل السعر'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: p.success),
          onPressed: () => Navigator.pop<(String, int?)>(context, ('accept', null)),
          child: const Text('قبول'),
        ),
      ],
    );
  }
}
