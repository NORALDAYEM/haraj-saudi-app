import 'dart:async';
import '../pay_methods.dart';
import '../../core/app_icons.dart';

import '../../core/ui_text.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/location_service.dart' show LocationFailure;
import '../../core/local_notify.dart';
import '../../core/push.dart';
import '../../main.dart';
import '../../core/fine_look.dart';
import 'order_alerts.dart';
import 'order_board.dart';
import '../address_picker.dart' show AddressField;
import '../chats_page.dart';
import '../coin_store_page.dart';
import '../notifications_page.dart';
import '../rides/parcel_widgets.dart';
import '../shared/uia_widgets.dart';
import '../support_link.dart';
import '../support_page.dart';
import '../ui_kit.dart';
import '../shared/vehicle_plate.dart';
import 'partner_state.dart';
import 'store_manager.dart';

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
  'restaurant': Icons.restaurant_rounded,
  'apartment_owner': Icons.house_rounded,
};

/// أنواع سيارات السائقين بمعرّفات السيرفر.
const _driverVehicles = {
  'sedan': 'مشاوير: اقتصادي (حتى 4 ركاب)',
  'comfort': 'مشاوير: مريح',
  'family': 'مشاوير: عائلي (حتى 7 ركاب)',
  'pickup': 'ونيت',
  'dyna': 'دينا',
  'lorry': 'لوري',
  'carCarrier': 'سطحة',
  'motorcycle': 'دباب: توصيل الطرود الصغيرة',
};

/// ينفذ عملية مرة واحدة حتى يرد السيرفر، ويعرض خطأها إن فشلت.
Future<void> _guarded(BuildContext context, PartnerState ps, String key, Future<void> Function() action) async {
  if (!ps.begin(key)) return;
  try {
    await action();
  } catch (e) {
    if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
  } finally {
    ps.end(key);
  }
}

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
          return Scaffold(appBar: AppBar(title: const Text('حساب الأعمال')), body: const StateView.loading());
        }
        if (ps.error != null && ps.partner == null && ps.types.isEmpty) {
          return Scaffold(
            appBar: AppBar(title: const Text('حساب الأعمال')),
            body: StateView.error(ps.error!, ps.load),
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
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 64, color: p.gold),
              const SizedBox(height: 12),
              Text(title, textAlign: TextAlign.center, style: context.txTitle),
              const SizedBox(height: 8),
              Text(body, textAlign: TextAlign.center, style: context.txBody.copyWith(color: p.muted)),
              const SizedBox(height: 20),
              OutlinedButton.icon(onPressed: onRefresh, icon: const Icon(Icons.refresh_rounded), label: const Text('تحديث الحالة')),
              if (st.may('askSupport')) TextButton(
                onPressed: () => Navigator.push(context, stateRoute(st, () => SupportChatPage(st))),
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
      if (mounted) setState(() => _docs[key] = url);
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
    final iso = widget.st.countryIso;
    if (type == 'driver' && !plateComplete(plateCtrl.text, iso)) {
      showAppSnack(context, iso == 'SA' ? 'اكتب حروف اللوحة وأرقامها' : 'اكتب رقم اللوحة كما هو على المركبة', error: true);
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
        vehicle: type == 'driver' ? {'kind': _vehicle, 'plate': plateText(plateCtrl.text, iso), 'model': modelCtrl.text.trim(), 'color': colorCtrl.text.trim()} : null,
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
            InfoNote(
              Icons.error_outline_rounded,
              'لم يُعتمد طلبك السابق: ${(widget.ps.partner?['note']?.toString() ?? '').isNotEmpty ? widget.ps.partner!['note'] : 'أعد إرسال المستندات بوضوح'}',
              color: p.danger,
            ),
          const SectionTitle('اختر نوع نشاطك'),
          EvenGrid(
            columns: 3,
            children: [
              for (final e in types.entries)
                IconTile(
                  icon: _typeIcons[e.key] ?? Icons.business_rounded,
                  label: '${(e.value as Map)['label']}',
                  selected: _type == e.key,
                  onTap: () => setState(() => _type = e.key),
                ),
            ],
          ),
          if (_type != null) ...[
            const SizedBox(height: 16),
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(labelText: _type == 'driver' ? 'اسمك كما يظهر للعملاء' : 'الاسم التجاري'),
            ),
            const SizedBox(height: 12),
            AddressField(
              st: widget.st,
              label: 'المدينة',
              city: cityCtrl.text,
              onPicked: (a) => setState(() => cityCtrl.text = a.city.isNotEmpty ? a.city : a.region),
            ),
            const SizedBox(height: 12),
            TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'نبذة (اختياري)')),
            if (_type == 'driver') ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _vehicle,
                decoration: const InputDecoration(labelText: 'نوع السيارة'),
                isExpanded: true,
                items: [
                  for (final e in _driverVehicles.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _vehicle = v ?? 'pickup'),
              ),
              const SizedBox(height: 12),
              // لوحة دولة المستخدم تمتلئ أثناء الكتابة، وشكلها حسب نوع المركبة.
              Center(
                child: ValueListenableBuilder(
                  valueListenable: plateCtrl,
                  builder: (_, v, __) => VehiclePlate(plate: v.text, iso: widget.st.countryIso, kind: _vehicle, sample: true),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: plateCtrl,
                inputFormatters: [PlateFormatter(widget.st.countryIso)],
                decoration: InputDecoration(labelText: 'رقم اللوحة', helperText: widget.st.countryIso == 'SA' ? 'ثلاثة حروف وحتى أربعة أرقام' : 'اكتبه كما هو على المركبة'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: TextField(controller: modelCtrl, decoration: const InputDecoration(labelText: 'الموديل'))),
                  const SizedBox(width: 12),
                  Expanded(child: TextField(controller: colorCtrl, decoration: const InputDecoration(labelText: 'اللون'))),
                ],
              ),
            ],
            const SectionTitle('المستندات المطلوبة'),
            Text('تُحفظ بشكل خاص ولا يراها إلا فريق المراجعة.', style: context.txSub),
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
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: InfoNote(
                  Icons.monetization_on_rounded,
                  'رسوم ترقية الحساب ${widget.ps.config['partnerUpgradeCostCoins']} قطعة ذهبية '
                  '(رصيدك ${widget.st.goldCoins})، وتُسترد كاملة إذا رُفض الطلب.',
                  color: p.gold,
                  leading: const GoldCoin3D(size: 24),
                ),
              ),
            BusyButton(
              onPressed: _uploading != null ? null : _submit,
              busy: _sending,
              icon: Icons.workspace_premium_rounded,
              label: _sending ? 'جاري الإرسال...' : 'ترقية الحساب وإرسال للمراجعة',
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

  @override
  void initState() {
    super.initState();
    _refresh();
    // تحديث سريع ليصل الطلب لأقرب سائق خلال ثوانٍ.
    _poll = Timer.periodic(const Duration(seconds: 8), (_) => _refresh());
    if (widget.ps.online) unawaited(widget.st.driver.resume());
  }

  @override
  void dispose() {
    _poll?.cancel();
    // يبقى متصلاً خارج هذه الصفحة لأن الطلب يظهر فوق أي صفحة، إلا إن أوقفت الإدارة ذلك التنبيه.
    if (widget.ps.online && !setting('rides.jobAlert', true)) unawaited(widget.ps.setOnline(false).catchError((_) {}));
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final fresh = await widget.ps.loadJobs();
      if (mounted && widget.ps.needsLocation) unawaited(widget.st.driver.resume());
      final offer = widget.ps.offeredToMe;
      if (offer != null) unawaited(widget.st.alerts.showJob(widget.ps, offer));
      // مع إشعارات الجوال يصل تنبيه كل طلب بتفاصيله من الخادم.
      if (fresh > 0 && !PushService.instance.active) {
        await LocalNotify.instance.show(
          id: DateTime.now().millisecondsSinceEpoch & 0x7fffffff,
          title: 'طلب نقل جديد قريب منك 📦',
          body: 'لديك $fresh طلب جديد، افتح التطبيق للقبول أو تقديم عرض.',
        );
      }
      await widget.st.fetchNotifications();
    } catch (_) {}
  }

  Future<void> _toggleOnline(bool on) => _guarded(context, widget.ps, 'online', () async {
        await widget.ps.setOnline(on);
        if (!mounted) return;
        showAppSnack(
          context,
          on
              ? 'أنت متصل الآن وتصلك الطلبات القريبة'
              : widget.ps.hasActiveTrip
                  ? 'لن تصلك طلبات جديدة، ويستمر موقعك حتى تنهي الطلب الجاري'
                  : 'أنت غير متصل',
        );
      });

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final ps = widget.ps;
    return AnimatedBuilder(
      animation: Listenable.merge([st, ps, st.driver]),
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
            actions: [NotificationBell(st)],
          ),
          body: Column(children: [
            if (_tab < 2 && ps.locationRequired && ps.needsLocation && !st.driver.live) _LocationStopped(st: st, ps: ps),
            Expanded(child: pages[_tab]),
          ]),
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

/// الموقع المباشر إجباري ومتوقف الآن: السبب وزر تشغيله.
class _LocationStopped extends StatelessWidget {
  final HarajState st;
  final PartnerState ps;
  const _LocationStopped({required this.st, required this.ps});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final problem = st.driver.problem;
    final gps = problem?.failure == LocationFailure.serviceDisabled;
    final app = problem?.failure == LocationFailure.deniedForever;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: p.danger.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.danger.withValues(alpha: 0.4)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.location_off_rounded, color: p.danger),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('الموقع المباشر متوقف', style: context.txStrong),
                Text(ps.hasActiveTrip ? 'العميل لا يرى موقعك الآن. شغّله لتكمل الطلب.' : 'الموقع إجباري لاستقبال الطلبات وتوصيلها.', style: context.txSub),
                if (problem != null) Text(problem.message, style: context.txSub.copyWith(color: p.danger)),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          BusyButton(
            busy: ps.busy('location'),
            icon: Icons.my_location_rounded,
            label: 'تشغيل الموقع المباشر',
            onPressed: () => _guarded(context, ps, 'location', st.driver.ensure),
          ),
          if (gps || app)
            TextButton(
              onPressed: () => gps ? st.locationService.openLocationSettings() : st.locationService.openAppSettings(),
              child: Text(gps ? 'فتح إعدادات الموقع' : 'فتح إعدادات التطبيق'),
            ),
        ]),
      ),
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
    await _guarded(context, ps, '${j['id']}', () async {
      await ps.offer('${j['id']}', price);
      if (context.mounted) showAppSnack(context, 'وصل عرضك للعميل، سنبلغك عند قبوله');
    });
  }

  Future<void> _accept(BuildContext context, Map<String, dynamic> j) async {
    if (st.goldCoins < ps.acceptFee) {
      showAppSnack(context, 'اشحن محفظتك أولاً: عمولة القبول ${ps.acceptFee} عملة', error: true);
      Navigator.push(context, stateRoute(st, () => CoinStorePage(st)));
      return;
    }
    await _guarded(context, ps, '${j['id']}', () async {
      await ps.accept('${j['id']}');
      if (context.mounted) showAppSnack(context, 'تم قبول الطلب ✅ تجده في «رحلاتي»');
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppRefresh(
      onRefresh: () => _reload(context, ps.loadJobs),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _Reception(st: st, ps: ps, onToggle: onToggle),
          if (st.driver.live)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: IconLine(Icons.my_location_rounded, 'موقعك المباشر يعمل • آخر إرسال ${TimeOfDay.fromDateTime(st.driver.lastSent!).format(context)}', color: p.success),
            ),
          if (ps.dues > 0) _DuesCard(ps),
          if (ps.available.isEmpty) const StateView.empty(Icons.inbox_outlined, 'لا توجد طلبات قريبة الآن'),
          for (final j in ps.available) DriverJobCard(st: st, job: j, footer: _actions(context, j)),
        ],
      ),
    );
  }

  Widget _actions(BuildContext context, Map<String, dynamic> j) {
    final waiting = j['awaitingCustomer'] == true;
    final busy = ps.busy('${j['id']}');
    return Column(
      children: [
        BusyButton(
          busy: busy,
          onPressed: waiting ? null : () => _accept(context, j),
          label: waiting ? 'بانتظار العميل' : 'قبول ${sarText(j['estimatedCost'])} • ${payLabelOf(j)}',
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: context.palette.danger),
                onPressed: busy ? null : () => _guarded(context, ps, '${j['id']}', () => ps.reject('${j['id']}')),
                child: const Text('رفض'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: busy ? null : () => _offer(context, j),
                child: Text(j['myOffer'] == null ? 'سعر آخر' : 'عرضك ${(j['myOffer'] as Map)['price']}'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// استقبال الطلبات: خريطة الطلبات القريبة، وزر التشغيل، وأنواع ما يستقبله.
class _Reception extends StatelessWidget {
  final HarajState st;
  final PartnerState ps;
  final ValueChanged<bool> onToggle;
  const _Reception({required this.st, required this.ps, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final on = ps.online;
    final fits = [if (ps.partner?['ableServices'] case final List l) for (final x in l) '$x'];
    final picked = [if (ps.partner?['services'] case final List l) for (final x in l) '$x'];
    bool takes(String id) => picked.isEmpty || picked.contains(id);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: fineValue('driverMap'),
          child: Stack(children: [
            Positioned.fill(child: JobMap(st, jobs: ps.available)),
            if (!on) Positioned.fill(child: ColoredBox(color: Colors.black.withValues(alpha: 0.35))),
            PositionedDirectional(
              top: 8,
              end: 8,
              child: Material(
                color: p.card,
                shape: const CircleBorder(),
                elevation: 3,
                child: IconButton(tooltip: 'ضبط استقبال الطلبات', onPressed: () => showAlertSettings(context, event: 'jobIn'), icon: const Icon(Icons.tune_rounded)),
              ),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(Icons.circle, size: 12, color: on ? p.success : p.muted),
              const SizedBox(width: 8),
              Expanded(child: Text(on ? 'أنت متصل، ويصلك أقرب طلب أولاً' : 'أنت غير متصل', style: context.txStrong.copyWith(color: on ? p.success : p.muted))),
            ]),
            const SizedBox(height: 10),
            BusyButton(
              busy: ps.busy('online'),
              color: on ? (fineColor('jobNo') ?? p.danger) : (fineColor('jobYes') ?? p.success),
              icon: Icons.power_settings_new_rounded,
              label: on ? 'إيقاف الاستقبال' : 'ابدأ استقبال الطلبات',
              onPressed: () => onToggle(!on),
            ),
            const SizedBox(height: 8),
            Text(
              'يدفع لك العميل مباشرة • عمولة التطبيق ${ps.commissionPercent.toStringAsFixed(0)}%'
              '${ps.acceptFee > 0 ? ' • رسوم القبول ${ps.acceptFee} عملة' : ''}',
              style: context.txSub,
            ),
            if (setting('rides.pickServices', true) && fits.length > 1) ...[
              const SizedBox(height: 12),
              Text('الطلبات التي أستقبلها', style: context.txStrong),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final id in fits)
                  PickChip(
                    label: serviceLabel(id),
                    icon: serviceIcon(id),
                    selected: takes(id),
                    onSelected: (_) {
                      final next = [for (final x in fits) if (x == id ? !takes(x) : takes(x)) x];
                      if (next.isEmpty) return showAppSnack(context, 'اختر نوعاً واحداً على الأقل، أو أوقف الاستقبال', error: true);
                      _guarded(context, ps, 'services', () => ps.updateProfile({'services': next}));
                    },
                  ),
              ]),
            ],
          ]),
        ),
      ]),
    );
  }
}

/// مستحقات التطبيق على السائق، والضغط يفتح سجل العمولات والسداد.
class _DuesCard extends StatelessWidget {
  final PartnerState ps;
  const _DuesCard(this.ps);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tone = ps.duesBlocked ? p.danger : p.gold;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: Icon(ps.duesBlocked ? Icons.block_rounded : Icons.account_balance_rounded, color: tone),
        title: Text('مستحقات التطبيق: ${ps.dues.toStringAsFixed(2)} ر.س', style: context.txStrong),
        subtitle: Text(
          ps.duesBlocked
              ? 'وصلت الحد (${ps.maxDues.toStringAsFixed(0)} ر.س): سدّد للإدارة لتستقبل طلبات جديدة'
              : 'عمولة ${ps.commissionPercent.toStringAsFixed(0)}% من كل مشوار مكتمل تُسدَّد للإدارة'
                  '${ps.maxDues > 0 ? ' (الحد ${ps.maxDues.toStringAsFixed(0)} ر.س)' : ''}',
          style: context.txSub,
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => showUiaSheet<void>(context, builder: (_) => _DuesSheet(ps)),
      ),
    );
  }
}

class _DuesSheet extends StatefulWidget {
  final PartnerState ps;
  const _DuesSheet(this.ps);

  @override
  State<_DuesSheet> createState() => _DuesSheetState();
}

class _DuesSheetState extends State<_DuesSheet> {
  late Future<Map<String, dynamic>> _future = widget.ps.loadDues();

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snap) {
          final p = context.palette;
          if (snap.connectionState != ConnectionState.done) return const SheetBody(children: [StateView.loading()]);
          if (snap.hasError) {
            return SheetBody(children: [
              StateView.error(friendlyError(snap.error!), () => setState(() => _future = widget.ps.loadDues())),
            ]);
          }
          final d = snap.data!;
          final items = (d['items'] as List? ?? const []).whereType<Map>().toList();
          return SheetBody(
            title: 'مستحقات التطبيق: ${((d['due'] as num?) ?? 0).toStringAsFixed(2)} ر.س',
            subtitle:
                'العمولة ${(d['commissionPercent'] as num?) ?? 0}% من كل مشوار مكتمل • المسدد ${((d['settled'] as num?) ?? 0).toStringAsFixed(2)} ر.س',
            children: [
              if (items.isEmpty) const StateView.empty(Icons.receipt_long_outlined, 'لا توجد عمولات بعد'),
              for (final it in items)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(it['type'] == 'settle' ? Icons.check_circle_rounded : Icons.receipt_rounded,
                      color: it['type'] == 'settle' ? p.success : p.gold),
                  title: Text(
                    it['type'] == 'settle' ? 'سداد ${it['amount']} ر.س' : 'عمولة ${it['amount']} ر.س من مشوار ${sarText(it['cost'])}',
                    style: context.txStrong,
                  ),
                  subtitle: Text(formatAgo(DateTime.tryParse('${it['at']}')?.toLocal() ?? DateTime.now()), style: context.txSub),
                ),
            ],
          );
        },
      );
}

/// عنوان نقطة الاستلام أو التوصيل كما يراه السائق.
String _placeOf(Map<String, dynamic> job, String side) {
  final label = '${job['${side}Label'] ?? ''}'.trim();
  if (label.isNotEmpty) return label;
  final point = job[side] is Map ? job[side] as Map : const {};
  final text = [point['district'], point['city']].where((x) => '${x ?? ''}'.trim().isNotEmpty).join('، ');
  return text.isEmpty ? 'على الخريطة' : text;
}

/// نقطتا الرحلة. مع [navigate] يفتح الضغط الملاحة إليها.
class JobRoute extends StatelessWidget {
  final Map<String, dynamic> job;
  final bool navigate;
  const JobRoute(this.job, {this.navigate = false});

  Future<void> _maps(BuildContext context, Object? point) async {
    if (point is! Map) return;
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${point['lat']},${point['lng']}'),
          mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && context.mounted) showAppSnack(context, 'تعذر فتح تطبيق الخرائط', error: true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget row(String side, String title, IconData icon, Color color) {
      final tappable = navigate && job[side] is Map;
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: tappable ? () => _maps(context, job[side]) : null,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: tappable ? 48 : 0),
          child: Center(
            heightFactor: 1,
            child: IconLine(
              icon,
              '$title: ${_placeOf(job, side)}',
              color: color,
              trailing: tappable ? Icon(Icons.navigation_rounded, color: p.primary, size: 20) : null,
            ),
          ),
        ),
      );
    }

    return Column(children: [
      row('pickup', 'الاستلام', Icons.trip_origin_rounded, p.success),
      row('dropoff', 'التوصيل', Icons.location_on_rounded, p.danger),
    ]);
  }
}

class DriverJobCard extends StatelessWidget {
  final Map<String, dynamic> job;
  final Widget footer;
  final HarajState st;

  /// رحلة هو طرف فيها: زر الدعم الخاص بها.
  final bool support;
  const DriverJobCard({super.key, required this.st, required this.job, required this.footer, this.support = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    List<String> urls(String key) => [for (final x in (job[key] as List? ?? const [])) x.toString()];
    final service = '${job['service'] ?? ''}';
    final schedule = ShippingSchedule.values.where((s) => s.name == job['schedule']).firstOrNull?.label;
    final helpers = (job['helpers'] as num?)?.toInt() ?? 0;
    final phone = '${job['customerPhone'] ?? ''}';
    // من يسأله السائق عن رمز الخطوة القادمة.
    final holders = job['codeWith'];
    final codeHint = holders is! Map
        ? null
        : switch (job['status']) {
            'assigned' => holders['pickup'] == 'seller' ? 'رمز الاستلام عند البائع' : null,
            'onTheWay' => holders['delivery'] == 'recipient' ? 'رمز التسليم عند المستلم' : null,
            _ => null,
          };
    return Card(
      child: Padding(
        padding: EdgeInsets.all(fine('jobPad')),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RawText('${job['itemTitle'] ?? serviceLabel(service)}', style: context.txCard.fine('jobTitle')),
            const SizedBox(height: 8),
            ...laidOut(st.control.visibleIds('job.parts'), {
            'tags': [Wrap(spacing: 8, runSpacing: 8, children: [
              if (job['offeredToMe'] == true) TagChip('معروض عليك الآن لأنك الأقرب', icon: Icons.bolt_rounded, color: p.success),
              TagChip(serviceLabel(service), icon: serviceIcon(service)),
              if (job['fromMeKm'] != null) TagChip('يبعد ${job['fromMeKm']} كم', icon: Icons.near_me_rounded, color: p.gold),
              if (job['needsCode'] != true && job['needsPhotos'] == true) const TagChip('التسليم بصور', icon: Icons.photo_camera_rounded),
              if (job['needsCode'] == true) TagChip(job['needsPhotos'] != false ? 'التسليم برمز وصور' : service == 'ride' ? 'برمز من الراكب' : 'الاستلام والتسليم برمز', icon: Icons.pin_rounded),
            ]),
            const SizedBox(height: 8)],
            'route': [JobRoute(job, navigate: true)],
            'info': [Text(
              [
                if (job['distanceKm'] != null) 'مسافة الرحلة ${job['distanceKm']} كم',
                if (helpers > 0) 'عمال التحميل: $helpers',
                if (schedule != null) schedule,
                '${uiText('الدفع')}: ${payLabelOf(job)}',
              ].join(' • '),
              style: context.txSub,
            )],
            'note': [if ('${job['note'] ?? ''}'.isNotEmpty) IconLine(Icons.notes_rounded, '${job['note']}', raw: true)],
            'customer': [if (phone.isNotEmpty)
              IconLine(
                Icons.person_rounded,
                '${job['customerName'] ?? 'العميل'} • $phone',
                raw: true,
                trailing: IconButton.filledTonal(
                  tooltip: 'اتصال بالعميل',
                  onPressed: () => contactPhone(context, phone),
                  icon: Icon(Icons.call_rounded, size: fine('jobCall')),
                ),
              ),
            ],
            'store': [if (job['cart'] case final Map cart)
              InfoNote(
                Icons.payments_rounded,
                'ادفع للمتجر ${sarText(cart['goods'])} عند الاستلام، واستلم من العميل ${sarText(cart['collect'])}',
                color: p.gold,
              ),
            if (job['cart'] case final Map cart when '${cart['sellerPhone'] ?? ''}'.isNotEmpty)
              IconLine(
                Icons.storefront_rounded,
                '${cart['sellerName']}',
                raw: true,
                trailing: IconButton.filledTonal(tooltip: 'اتصال بالمتجر', onPressed: () => contactPhone(context, '${cart['sellerPhone']}'), icon: Icon(Icons.call_rounded, size: fine('jobCall'))),
              ),
            if (job['cart'] case final Map cart) ReceiptView(cart['receipt'])],
            'photos': [
            if (job['parcel'] is Map) ...[
              const SizedBox(height: 8),
              ParcelSummary(parcel: Map<String, dynamic>.from(job['parcel'] as Map)),
              const SizedBox(height: 8),
              NetPhotosRow(title: 'صوري عند الاستلام', urls: urls('pickupPhotos')),
              NetPhotosRow(title: 'صوري عند التسليم', urls: urls('deliveryPhotos')),
            ] else ...[
              const SizedBox(height: 8),
              NetPhotosRow(title: 'صور الحمولة', urls: urls('photos')),
            ],
            ],
            if (support) 'support': [SupportButton(st, kind: 'shipping', id: '${job['id']}', title: '${job['itemTitle'] ?? ''}')],
            }),
            if (codeHint != null) IconLine(Icons.pin_rounded, codeHint, style: context.txSub),
            const SizedBox(height: 12),
            footer,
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

  /// تغيير حالة الرحلة. لا تتقدم إلا برمز صاحب الخطوة، ومعه صور قبل وبعد التوصيل لغير المشاوير.
  Future<void> _advance(BuildContext context, Map<String, dynamic> j, String next) async {
    final id = j['id'].toString();
    final pickedUp = next == 'onTheWay';
    final code = j['needsCode'] == true;
    if (code || j['needsPhotos'] == true) {
      final ok = await showHandoverSheet(
        context,
        st,
        pickup: pickedUp,
        ride: j['service'] == 'ride',
        code: code,
        photos: j['needsPhotos'] != false,
        cart: j['cart'] is Map ? j['cart'] as Map : null,
        onSubmit: (proof) => ps.setJobStatus(id, next, code: proof.code, photos: proof.photos, receipt: proof.receipt),
      );
      if (ok && context.mounted) showAppSnack(context, pickedUp ? 'تم تأكيد الاستلام ✅' : 'تم التوصيل ✅');
      return;
    }
    final ok = await confirmAction(
      context,
      title: pickedUp ? 'تأكيد الاستلام' : 'تأكيد التوصيل',
      body: pickedUp
          ? 'هل استلمت العميل أو الحمولة وانطلقت؟'
          : 'هل وصلت وتم استلام الأجرة (${sarText(j['finalCost'] ?? j['estimatedCost'])})؟',
      ok: 'نعم',
      cancel: 'لا',
    );
    if (!ok || !context.mounted) return;
    await _guarded(context, ps, id, () async {
      await ps.setJobStatus(id, next);
      if (context.mounted) showAppSnack(context, pickedUp ? 'تم تأكيد الاستلام ✅' : 'تم التوصيل ✅');
    });
  }

  @override
  Widget build(BuildContext context) => AppRefresh(
        onRefresh: () => _reload(context, ps.loadJobs),
        child: ps.mine.isEmpty
            ? const StateView.empty(Icons.route_rounded, 'لا توجد رحلات بعد', scrollable: true)
            : ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [for (final j in ps.mine) DriverJobCard(st: st, job: j, footer: _footer(context, j), support: true)],
              ),
      );

  Widget _footer(BuildContext context, Map<String, dynamic> j) {
    final p = context.palette;
    final code = j['needsCode'] == true;
    final ride = j['service'] == 'ride';
    final busy = ps.busy('${j['id']}');
    return switch (j['status']) {
      'assigned' => BusyButton(
          busy: busy,
          onPressed: () => _advance(context, j, 'onTheWay'),
          icon: code ? Icons.pin_rounded : Icons.local_shipping_rounded,
          label: code ? (ride ? 'ابدأ المشوار برمز الراكب' : 'استلام الطلبية بالرمز') : ride ? 'استلمت العميل — في الطريق' : 'استلمت الطلبية — في الطريق',
        ),
      'onTheWay' => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          BusyButton(
            busy: busy,
            color: p.success,
            onPressed: () => _advance(context, j, 'delivered'),
            icon: Icons.check_circle_rounded,
            label: code ? (ride ? 'أنهِ المشوار برمز الراكب' : 'تسليم الطلبية بالرمز') : 'تم التوصيل',
          ),
          if (j['cart'] case final Map cart when const ['required', 'optional'].contains(cart['receiptMode'])) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await showReceiptSheet(context, st, goods: cart['goods'] as num? ?? 0, onSubmit: (r) => ps.setReceipt('${j['id']}', r));
                if (ok && context.mounted) showAppSnack(context, 'تم حفظ الفاتورة ✅');
              },
              icon: const Icon(Icons.receipt_long_rounded),
              label: Text(cart['receipt'] == null ? 'إضافة فاتورة المتجر' : 'تصحيح الفاتورة'),
            ),
          ],
        ]),
      'delivered' => InfoNote(Icons.check_circle_rounded, 'تم التوصيل • ${sarText(j['finalCost'] ?? j['estimatedCost'])}', color: p.success),
      _ => InfoNote(
          Icons.info_outline_rounded,
          ShippingStatus.values.where((s) => s.name == j['status']).firstOrNull?.label ?? 'انتهى الطلب',
          color: p.muted,
        ),
    };
  }
}

/// سحب للتحديث مع إظهار خطأ الاتصال بدل ابتلاعه.
Future<void> _reload(BuildContext context, Future<Object?> Function() load) async {
  try {
    await load();
  } catch (e) {
    if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
  }
}

class _WalletTab extends StatelessWidget {
  final HarajState st;
  final PartnerState ps;
  const _WalletTab({required this.st, required this.ps});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(colors: [p.primaryDark, p.primary]),
          ),
          child: Column(
            children: [
              const GoldCoin3D(size: 48),
              const SizedBox(height: 8),
              Text('${st.goldCoins}', style: context.txTitle.copyWith(color: Colors.white, fontSize: 36)),
              Text('رصيد المحفظة (عملة ذهبية)', textAlign: TextAlign.center, style: context.txSub.copyWith(color: Colors.white)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        BusyButton(
          onPressed: () => Navigator.push(context, stateRoute(st, () => CoinStorePage(st))),
          icon: Icons.add_card_rounded,
          label: 'شحن المحفظة',
        ),
        const SizedBox(height: 8),
        Text('رصيد العملات يُستخدم لخدمات التطبيق مثل نشر المنتجات حسب أسعار الإدارة.',
            textAlign: TextAlign.center, style: context.txSub),
        if (ps.isDriver) ...[const SizedBox(height: 16), _DuesCard(ps)],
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
        Center(child: AppAvatar(source: '${partner['logoUrl'] ?? ''}', name: '${partner['businessName'] ?? ''}', radius: 40)),
        const SizedBox(height: 12),
        RawText('${partner['businessName'] ?? ''}', textAlign: TextAlign.center, style: context.txTitle),
        const SizedBox(height: 4),
        Center(child: TagChip('${partner['typeLabel'] ?? ''} معتمد', icon: Icons.verified_rounded, color: p.verifiedBlue)),
        const SizedBox(height: 16),
        if (vehicle != null)
          Card(
            child: ListTile(
              leading: AppIcon(Icons.local_shipping_rounded),
              title: Align(
                alignment: AlignmentDirectional.centerStart,
                child: VehiclePlate(plate: '${vehicle['plate'] ?? ''}', iso: '${vehicle['country'] ?? st.countryIso}', kind: '${vehicle['kind'] ?? ''}', scale: 0.6),
              ),
              subtitle: Text([_driverVehicles[vehicle['kind']], vehicle['model'], vehicle['color']].where((x) => '${x ?? ''}'.isNotEmpty).join(' • ')),
            ),
          ),
        if (partner['completedJobs'] != null && ps.isDriver)
          Card(child: ListTile(leading: const Icon(Icons.check_circle_rounded), title: Text('رحلات مكتملة: ${partner['completedJobs']}'))),
        Card(
          child: Column(
            children: [
              if (st.may('askSupport')) ListTile(
                leading: AppIcon(Icons.support_agent_rounded),
                title: const Text('الدعم الفني'),
                onTap: () => Navigator.push(context, stateRoute(st, () => SupportChatPage(st))),
              ),
              ListTile(
                leading: AppIcon(Icons.shopping_bag_rounded),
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
          AddListingPage(st, sections: ps.sections, store: ps.store, onAdded: () {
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
                  actions: [NotificationBell(st)],
                ),
          body: pages[_tab],
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              const NavigationDestination(icon: Icon(Icons.storefront_rounded), label: 'متجري'),
              const NavigationDestination(icon: Icon(Icons.add_circle_rounded), label: 'إضافة'),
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

  Future<void> _open(BuildContext context, Map<String, dynamic> l) => _guarded(context, ps, 'open-${l['id']}', () async {
        var item = st.listings.where((x) => x.id == l['id']).firstOrNull;
        if (item == null) {
          final d = await st.api.get('/api/listings/${Uri.encodeComponent('${l['id']}')}');
          item = ListingItem.fromJson(d['listing']);
        }
        if (item == null || !context.mounted) return;
        await Navigator.push(context, stateRoute(st, () => ListingDetailPage(st, item!)));
        await ps.loadStore();
      });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final partner = ps.partner ?? const {};
    final white = context.txSub.copyWith(color: Colors.white);
    return AppRefresh(
      onRefresh: ps.loadStore,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(colors: [p.primaryDark, p.primary]),
            ),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: AppAvatar(source: '${partner['logoUrl'] ?? ''}', name: '${partner['businessName'] ?? ''}', radius: 32),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RawText('${partner['businessName'] ?? ''}', style: context.txTitle.copyWith(color: Colors.white)),
                      Text([partner['typeLabel'], partner['city']].where((x) => '${x ?? ''}'.isNotEmpty).join(' • '), style: white),
                      if (ps.storeLoaded && ps.storeError == null) Text('${ps.storeListings.length} منتج نشط', style: white),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'تعديل المتجر',
                  onPressed: () => showUiaSheet<void>(context, builder: (_) => _StoreEditSheet(st: st, ps: ps)),
                  icon: const Icon(Icons.edit_rounded, color: Colors.white),
                ),
              ],
            ),
          ),
          if (st.cart.available) ...[
            const SizedBox(height: 12),
            Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: Icon(Icons.shopping_bag_rounded, color: p.primary),
                title: const Text('الطلبات الواردة'),
                subtitle: const Text('اقبل الطلب وحدّث حالته حتى يصل لصاحبه'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.push(context, stateRoute(st, () => OrderBoardPage(st, ownerId: st.verifiedUserId ?? ''))),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: Icon(Icons.restaurant_menu_rounded, color: p.primary),
              title: const Text('إدارة المتجر'),
              subtitle: const Text('الأصناف والأسعار والمقبلات والأقسام والموظفون'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                await Navigator.push(context, stateRoute(st, () => StoreManagerPage(st, ownerId: st.currentUserId)));
                await Future.wait([ps.load(), ps.loadStore()]);
              },
            ),
          ),
          if (ps.sections.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [for (final s in ps.sections) TagChip(s, raw: true)]),
          ],
          const SizedBox(height: 12),
          if (!ps.storeLoaded)
            const StateView.loading()
          else if (ps.storeError != null)
            StateView.error(ps.storeError!, ps.loadStore)
          else if (ps.storeListings.isEmpty)
            const StateView.empty(Icons.storefront_outlined, 'لا توجد منتجات بعد — أضف أول منتج من «إضافة»')
          else
            EvenGrid(columns: 2, children: [for (final l in ps.storeListings) _product(context, l)]),
        ],
      ),
    );
  }

  Widget _product(BuildContext context, Map<String, dynamic> l) => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context, l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: 120, child: NetworkPhoto(url: '${l['imageUrl'] ?? ''}', height: 120, borderRadius: BorderRadius.zero)),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RawText('${l['title']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txStrong),
                    Text(formatSar((l['priceSar'] as num? ?? 0).toDouble()), style: context.txStrong.copyWith(color: context.palette.primary)),
                    if ('${l['section'] ?? ''}'.isNotEmpty) RawText('${l['section']}', style: context.txTiny),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

/// تعديل المتجر: تبقى النافذة مفتوحة حتى يؤكد السيرفر الحفظ.
class _StoreEditSheet extends StatefulWidget {
  final HarajState st;
  final PartnerState ps;
  const _StoreEditSheet({required this.st, required this.ps});

  @override
  State<_StoreEditSheet> createState() => _StoreEditSheetState();
}

class _StoreEditSheetState extends State<_StoreEditSheet> {
  late final _name = TextEditingController(text: '${widget.ps.partner?['businessName'] ?? ''}');
  late final _desc = TextEditingController(text: '${widget.ps.partner?['description'] ?? ''}');
  late String _logo = '${widget.ps.partner?['logoUrl'] ?? ''}';
  bool _uploading = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    final bytes = await pickImageBytes(context);
    if (bytes == null || bytes.isEmpty || !mounted) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final url = await widget.st.uploadImage(bytes, contentType: imageMimeOf(bytes));
      if (mounted) setState(() => _logo = url);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.ps.updateProfile(
          {'businessName': _name.text.trim(), 'description': _desc.text.trim(), 'logoUrl': _logo});
      if (!mounted) return;
      showAppSnack(context, 'تم حفظ المتجر');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => SheetBody(
        title: 'تعديل المتجر',
        children: [
          Row(
            children: [
              AppAvatar(source: _logo, name: _name.text, radius: 32),
              const SizedBox(width: 8),
              Flexible(
                child: TextButton.icon(
                  onPressed: _uploading ? null : _pickLogo,
                  icon: const Icon(Icons.upload_rounded),
                  label: Text(_uploading ? 'جاري الرفع...' : 'شعار المتجر'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'اسم المتجر')),
          const SizedBox(height: 12),
          TextField(controller: _desc, maxLines: 3, decoration: const InputDecoration(labelText: 'وصف المتجر')),
          if (_error != null) ...[
            const SizedBox(height: 12),
            InfoNote(Icons.error_outline_rounded, _error!, color: context.palette.danger),
          ],
          const SizedBox(height: 16),
          BusyButton(onPressed: _uploading ? null : _save, busy: _saving, label: 'حفظ'),
        ],
      );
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
        title: Text('عدّل السعر', style: ctx.txTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(sarText(value.round()), style: ctx.txTitle.copyWith(fontSize: 28, color: ctx.palette.primary)),
            Text('سعر التطبيق ${sarText(base.round())} • المسموح من ${sarText(min.round())} إلى ${sarText(max.round())}',
                textAlign: TextAlign.center, style: ctx.txSub),
            if (max > min)
              Slider(
                value: value,
                min: min,
                max: max,
                divisions: ((max - min) / 5).round().clamp(1, 200).toInt(),
                label: '${value.round()}',
                onChanged: (v) => setState(() => value = v),
              ),
            Text('يصل السعر للعميل للموافقة', textAlign: TextAlign.center, style: ctx.txSub),
          ],
        ),
        actions: [
          _StackedActions([
            FilledButton(onPressed: () => Navigator.pop(ctx, value.round()), child: const Text('إرسال السعر')),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ]),
        ],
      ),
    ),
  );
}

/// أزرار نافذة بعرضها كاملًا، الأهم أولًا، فلا تتراص بشكل غير منتظم في الشاشات الضيقة.
class _StackedActions extends StatelessWidget {
  final List<Widget> children;
  const _StackedActions(this.children);

  @override
  Widget build(BuildContext context) => Container(
        width: double.maxFinite,
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: children,
        ),
      );
}
