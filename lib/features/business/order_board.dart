import 'dart:async';

import '../../core/fine_look.dart';
import '../../core/ui_text.dart';
import '../../main.dart';
import '../cart.dart';
import '../rides/parcel_widgets.dart' show ReceiptView;
import '../shared/uia_widgets.dart';
import 'board_state.dart';
import 'order_parts.dart';
import 'receipt.dart' show printerAddress;

/// شاشة استقبال الطلبات: ثلاثة أعمدة على الأجهزة العريضة، وتبويبات على الجوال.
class OrderBoardPage extends StatefulWidget {
  final HarajState st;
  final String ownerId, token;

  /// من حساب صاحب المتجر أو موظف الطلبات.
  const OrderBoardPage(this.st, {super.key, required this.ownerId}) : token = '';

  /// جهاز مخصص فُعّل برمز.
  const OrderBoardPage.device(this.st, {super.key, required this.token}) : ownerId = '';

  @override
  State<OrderBoardPage> createState() => _OrderBoardPageState();
}

class _OrderBoardPageState extends State<OrderBoardPage> {
  late final b = BoardState(widget.st, ownerId: widget.ownerId, token: widget.token);
  String _tab = 'pending';

  static const _stages = [('pending', 'جديد', Icons.notifications_active_rounded), ('accepted', 'تحضير', Icons.soup_kitchen_rounded), ('ready', 'جاهز', Icons.task_alt_rounded)];

  @override
  void initState() {
    super.initState();
    // عرض الشاشة كاملاً يعيد رسم إطار التطبيق، فيبدأ بعد البناء.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(b.start());
    });
  }

  @override
  void dispose() {
    b.dispose();
    super.dispose();
  }

  Future<void> _say(Future<String?> action) async {
    final fail = await action;
    if (fail != null && mounted) showAppSnack(context, fail, error: true);
  }

  Future<void> _accept(CartOrder o) async {
    final r = await askAccept(context);
    if (r != null && mounted) await _say(b.reply(o, r));
  }

  Future<void> _decline(CartOrder o) async {
    final r = await askDecline(context);
    if (r != null && mounted) await _say(b.reply(o, r));
  }

  Future<void> _leave() async {
    if (!await confirmAction(context, title: 'إغلاق شاشة الطلبات', body: 'يتوقف هذا الجهاز عن استقبال الطلبات، ويحتاج رمز تفعيل جديداً لفتحه.', ok: 'إغلاق', danger: true)) return;
    await b.logout();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: b,
        builder: (context, _) => Scaffold(
          backgroundColor: fineColor('boardBg'),
          appBar: _bar(context),
          body: b.blocked.isNotEmpty
              ? _blocked(context)
              : !b.ready
                  ? (b.error == null ? const StateView.loading() : StateView.error(b.error!, b.load))
                  : SafeArea(top: false, child: _body(context)),
        ),
      );

  PreferredSizeWidget _bar(BuildContext context) => AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          b.name.isEmpty ? const Text('شاشة الطلبات') : RawText(b.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          if (b.screenName.isNotEmpty) RawText(b.screenName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500)),
        ]),
        actions: [
          if (b.ready && b.blocked.isEmpty) ...[
            if (!b.muted && b.prefs.ring && b.of('pending').isNotEmpty) IconButton(tooltip: 'إسكات النغمة', onPressed: b.mute, icon: const Icon(Icons.notifications_off_rounded)),
            IconButton(tooltip: 'ضبط الشاشة', onPressed: () => showUiaSheet<void>(context, builder: (_) => _SettingsSheet(b)), icon: const Icon(Icons.tune_rounded)),
          ],
          PopupMenuButton<String>(
            tooltip: 'المزيد',
            onSelected: (v) => switch (v) {
              'done' => showUiaSheet<void>(context, builder: (_) => _DoneSheet(b)),
              'items' => showUiaSheet<void>(context, builder: (_) => _ItemsSheet(b)),
              'exit' => _leave(),
              _ => b.load(),
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'refresh', child: Text('تحديث الآن')),
              if (b.can('history')) const PopupMenuItem(value: 'done', child: Text('طلبات اليوم')),
              if (b.can('stock')) const PopupMenuItem(value: 'items', child: Text('توفر الأصناف')),
              if (b.device) const PopupMenuItem(value: 'exit', child: Text('إغلاق هذه الشاشة')),
            ],
          ),
        ],
      );

  Widget _blocked(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.link_off_rounded, size: 64, color: context.palette.muted),
            const SizedBox(height: 16),
            Text(b.error ?? 'شاشة الطلبات موقوفة', textAlign: TextAlign.center, style: context.txTitle),
            const SizedBox(height: 20),
            BusyButton(onPressed: b.load, icon: Icons.refresh_rounded, label: 'إعادة المحاولة'),
            if (b.device) TextButton(onPressed: () => widget.st.setOrderScreen(''), child: const Text('إدخال رمز تفعيل جديد')),
          ]),
        ),
      );

  Widget _body(BuildContext context) {
    final p = context.palette;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (b.error != null) _strip(context, Icons.wifi_off_rounded, 'لا يوجد اتصال. قد تصل طلبات لا تظهر هنا.', p.danger, 'إعادة المحاولة', b.load),
      if (b.printError != null) _strip(context, Icons.print_disabled_rounded, 'تعذرت طباعة الطلب ${b.printError}. تأكد من الطابعة.', p.danger, 'طباعة', b.retryPrint),
      _reception(context),
      Expanded(
        child: LayoutBuilder(builder: (context, box) {
          if (box.maxWidth >= 840) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (id, label, icon) in _stages) Expanded(child: _column(context, id, label, icon)),
              ]),
            );
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Row(children: [
                for (final (id, label, icon) in _stages)
                  Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: _head(context, id, label, icon, onTap: () => setState(() => _tab = id)))),
              ]),
            ),
            Expanded(child: _list(context, _tab)),
          ]);
        }),
      ),
    ]);
  }

  Widget _strip(BuildContext context, IconData icon, String text, Color color, String action, VoidCallback onTap) => Material(
        color: color.withValues(alpha: 0.12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(children: [
            Icon(icon, color: color),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: context.txSub.copyWith(color: color))),
            TextButton(onPressed: onTap, child: Text(action)),
          ]),
        ),
      );

  Widget _reception(BuildContext context) {
    final p = context.palette;
    final open = b.state['open'] != false;
    final color = open ? p.success : p.danger;
    final until = '${b.state['until'] ?? ''}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(children: [
        Icon(Icons.circle, size: 12, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(open ? 'المتجر يستقبل الطلبات' : 'المتجر لا يستقبل الطلبات', style: context.txStrong.copyWith(color: color)),
            if (open && until.isNotEmpty) Text('يغلق الساعة $until', style: context.txSub) else if (!open && !b.closed) Text('${b.state['text'] ?? ''}', style: context.txSub),
          ]),
        ),
        if (b.can('pause'))
          Tooltip(
            message: uiText(b.closed ? 'اضغط لاستقبال الطلبات' : 'اضغط لإيقاف الاستقبال مؤقتاً')!,
            child: Switch(value: !b.closed, onChanged: b.busy.contains('closed') ? null : (on) => _say(b.setClosed(!on))),
          ),
      ]),
    );
  }

  Widget _head(BuildContext context, String id, String label, IconData icon, {VoidCallback? onTap}) {
    final color = orderColor(context, id);
    final on = onTap == null || _tab == id;
    final n = b.of(id).length;
    return Material(
      color: on ? color : color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 20, color: on ? _on(color) : color),
              const SizedBox(width: 6),
              Text(label, style: context.txStrong.copyWith(color: on ? _on(color) : color)),
              const SizedBox(width: 6),
              RawText('$n', style: context.txTitle.copyWith(color: on ? _on(color) : color)),
            ]),
          ),
        ),
      ),
    );
  }

  static Color _on(Color c) => ThemeData.estimateBrightnessForColor(c) == Brightness.dark ? Colors.white : Colors.black87;

  Widget _column(BuildContext context, String id, String label, IconData icon) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_head(context, id, label, icon), const SizedBox(height: 8), Expanded(child: _list(context, id))]),
      );

  Widget _list(BuildContext context, String id) {
    final list = b.of(id);
    if (list.isEmpty) {
      return StateView.empty(switch (id) { 'pending' => Icons.hourglass_empty_rounded, 'accepted' => Icons.soup_kitchen_rounded, _ => Icons.task_alt_rounded },
          switch (id) { 'pending' => 'لا توجد طلبات جديدة. ستسمع النغمة عند وصول طلب.', 'accepted' => 'لا يوجد طلب قيد التحضير', _ => 'لا يوجد طلب جاهز' });
    }
    return ListView.builder(
      key: PageStorageKey(id),
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
      itemCount: list.length,
      itemBuilder: (context, i) => _Ticket(
        key: ValueKey(list[i].id),
        b: b,
        order: list[i],
        accept: () => _accept(list[i]),
        decline: () => _decline(list[i]),
        advance: (to) => _say(b.reply(list[i], OrderReply(to))),
      ),
    );
  }
}

/// بطاقة طلب على الشاشة: رقمه ومدته وأصنافه وأزرار مرحلته.
class _Ticket extends StatelessWidget {
  final BoardState b;
  final CartOrder order;
  final VoidCallback accept, decline;
  final void Function(String to) advance;
  const _Ticket({super.key, required this.b, required this.order, required this.accept, required this.decline, required this.advance});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final o = order;
    final k = b.prefs.text;
    final color = orderColor(context, o.status);
    final busy = b.busy.contains(o.id);
    final now = DateTime.now();
    final late = o.status == 'accepted' && o.readyAt != null && now.isAfter(o.readyAt!);
    final age = now.difference(o.createdAt).inMinutes;
    TextStyle size(TextStyle s) => s.copyWith(fontSize: (s.fontSize ?? 14) * k);
    final phone = b.can('contact') ? o.phone : '';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: color, width: o.status == 'pending' ? 2.5 : 1.2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: color.withValues(alpha: 0.13),
          padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
          child: Row(children: [
            if (o.no > 0) ...[RawText('#${o.no}', style: context.txTitle.copyWith(fontSize: fine('boardNo') * k, color: color, height: 1.1)), const SizedBox(width: 10)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(o.mode == 'pickup' ? 'استلام من المتجر' : 'توصيل', style: size(context.txStrong)),
                Text(age < 1 ? 'وصل الآن' : 'منذ $age دقيقة', style: size(context.txSub)),
              ]),
            ),
            if (b.canPrint)
              IconButton(tooltip: 'طباعة الطلب', onPressed: () => b.print(o), icon: Icon(b.prefs.printed.contains(o.id) ? Icons.print_rounded : Icons.print_outlined, color: b.prefs.printed.contains(o.id) ? p.success : null)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (o.readyAt != null && o.status == 'accepted')
              Text(late ? 'تأخر ${now.difference(o.readyAt!).inMinutes + 1} دقيقة' : 'يجهز خلال ${o.readyAt!.difference(now).inMinutes + 1} دقيقة',
                  style: size(context.txStrong).copyWith(color: late ? p.danger : color)),
            OrderItems(o, scale: k, prices: b.prefs.prices),
            if (o.note.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: p.gold.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.sticky_note_2_rounded, size: 20, color: p.gold),
                  const SizedBox(width: 8),
                  Expanded(child: RawText(o.note, style: size(context.txStrong))),
                ]),
              ),
            const Divider(height: 22),
            Row(children: [
              Expanded(child: RawText(o.userName, maxLines: 1, overflow: TextOverflow.ellipsis, style: size(context.txBody))),
              if (b.prefs.prices) RawText(formatSar(o.total), style: size(context.txStrong)),
            ]),
            if (phone.isNotEmpty || (b.can('contact') && o.address.isNotEmpty))
              Row(children: [
                Expanded(child: RawText(o.address, style: size(context.txSub))),
                if (o.location != null && o.mode != 'pickup') IconButton(tooltip: 'موقع التوصيل', onPressed: () => openExternal(context, o.location!.mapsUri), icon: const Icon(Icons.map_rounded)),
                if (phone.isNotEmpty) IconButton(tooltip: 'اتصال بالعميل', onPressed: () => contactPhone(context, phone), icon: const Icon(Icons.call_rounded)),
              ]),
            if (o.byCourier && o.status != 'pending') CourierBox(o, selling: true),
            if (b.prefs.prices) ReceiptView(o.delivery['receipt']),
            if (o.status == 'pending' && b.can('reply')) ...[
              const SizedBox(height: 12),
              Row(children: [
                Expanded(flex: 2, child: BusyButton(busy: busy, onPressed: accept, color: fineColor('boardYes') ?? p.success, icon: Icons.check_rounded, label: 'قبول')),
                const SizedBox(width: 8),
                Expanded(child: BusyButton(onPressed: busy ? null : decline, color: fineColor('boardNo2') ?? p.danger, label: 'اعتذار')),
              ]),
            ],
            if (o.status == 'accepted' && b.can('progress')) ...[
              const SizedBox(height: 12),
              BusyButton(busy: busy, onPressed: () => advance('ready'), color: orderColor(context, 'ready'), icon: Icons.task_alt_rounded, label: 'الطلب جاهز'),
            ],
            if (o.status == 'ready' && b.can('progress') && !o.courierBusy) ...[
              const SizedBox(height: 12),
              BusyButton(busy: busy, onPressed: () => advance('delivered'), icon: Icons.done_all_rounded, label: 'سُلّم الطلب'),
            ],
          ]),
        ),
      ]),
    );
  }
}

/// ضبط الشاشة: يخص هذا الجهاز وحده.
class _SettingsSheet extends StatefulWidget {
  final BoardState b;
  const _SettingsSheet(this.b);

  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<_SettingsSheet> {
  late final _host = TextEditingController(text: widget.b.prefs.host);
  BoardPrefs get p => widget.b.prefs;
  String? _hostError;

  @override
  void dispose() {
    _host.dispose();
    super.dispose();
  }

  void _set(void Function(BoardPrefs p) change) {
    unawaited(widget.b.setPrefs(change));
    setState(() {});
  }

  void _saveHost(String v) {
    final host = v.trim();
    if (host.isNotEmpty && printerAddress(host) == null) {
      setState(() => _hostError = 'اكتب العنوان مثل 192.168.1.50');
      return;
    }
    _hostError = null;
    _set((x) {
      x.host = host;
      if (host.isEmpty) x.auto = 'off';
    });
  }

  Widget _switch(String title, String? help, bool value, void Function(bool v) set) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: help == null ? null : Text(help),
        value: value,
        onChanged: set,
      );

  Widget _chips<T>(String title, List<(T, String)> options, T value, void Function(T v) set) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: context.txStrong),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final (v, label) in options) PickChip(label: label, selected: v == value, onSelected: (_) => set(v))]),
        ]),
      );

  @override
  Widget build(BuildContext context) => SheetBody(
        title: 'ضبط الشاشة',
        subtitle: 'يُحفظ على هذا الجهاز وحده.',
        children: [
          const SectionTitle('العرض والتنبيه', icon: Icons.tv_rounded),
          _switch('نغمة الطلب الجديد', 'تتكرر حتى القبول أو الاعتذار أو الإسكات', p.ring, (v) => _set((x) => x.ring = v)),
          _switch('إبقاء الشاشة مضيئة', 'لا تنطفئ ما دامت شاشة الطلبات مفتوحة', p.awake, (v) => _set((x) => x.awake = v)),
          _switch('ملء الشاشة', 'إخفاء شريط الجوال العلوي والسفلي', p.fullscreen, (v) => _set((x) => x.fullscreen = v)),
          _chips('حجم الكتابة', const [(0.85, 'صغير'), (1.0, 'عادي'), (1.25, 'كبير'), (1.5, 'كبير جداً')], p.text, (v) => _set((x) => x.text = v)),
          _switch('إظهار الأسعار', 'في الشاشة والورقة المطبوعة. أوقفها لشاشة المطبخ', p.prices, (v) => _set((x) => x.prices = v)),
          if (widget.b.canPrint) ...[
            const SectionTitle('الطباعة', icon: Icons.print_rounded),
            _chips('مقاس الورق', const [(58, '58 مم'), (80, '80 مم'), (210, 'A4')], p.paper, (v) => _set((x) => x.paper = v)),
            _chips('عدد النسخ', const [(1, '1'), (2, '2'), (3, '3')], p.copies, (v) => _set((x) => x.copies = v)),
            if (widget.b.can('contact')) _switch('بيانات العميل في الورقة', 'اسمه وجواله وعنوانه', p.contact, (v) => _set((x) => x.contact = v)),
            const SizedBox(height: 8),
            TextField(
              controller: _host,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.url,
              onChanged: _saveHost,
              decoration: InputDecoration(
                labelText: uiText('عنوان طابعة الشبكة (اختياري)'),
                hintText: '192.168.1.50',
                helperText: uiText('لطابعة حرارية على شبكة المتجر نفسها. اتركه فارغاً لاستخدام نافذة الطباعة في الجهاز.'),
                helperMaxLines: 3,
                errorText: uiText(_hostError),
              ),
            ),
            if (printerAddress(p.host) != null)
              _chips('طباعة تلقائية', const [('off', 'متوقفة'), ('new', 'عند وصول الطلب'), ('accepted', 'عند قبول الطلب')], p.auto, (v) => _set((x) => x.auto = v))
            else
              Padding(padding: const EdgeInsets.only(top: 8), child: Text('الطباعة التلقائية تحتاج عنوان طابعة الشبكة.', style: context.txSub)),
          ],
        ],
      );
}

class _DoneSheet extends StatelessWidget {
  final BoardState b;
  const _DoneSheet(this.b);

  @override
  Widget build(BuildContext context) {
    final sold = [for (final o in b.done) if (o.status == 'delivered') o];
    return SheetBody(
      title: 'طلبات اليوم',
      subtitle: 'آخر 24 ساعة',
      children: [
        if (b.done.isEmpty) const StateView.empty(Icons.receipt_long_rounded, 'لا توجد طلبات منتهية بعد'),
        if (sold.isNotEmpty) ...[
          Text('المكتمل: ${sold.length}', style: context.txStrong),
          if (b.prefs.prices) Text('المبيعات: ${formatSar(sold.fold(0, (s, o) => s + o.total))}', style: context.txStrong),
        ],
        for (final o in b.done)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(children: [
              if (o.no > 0) SizedBox(width: 58, child: RawText('#${o.no}', style: context.txTitle)),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  RawText([for (final l in o.items) '${l.qty}× ${l.title}'].join('، '), maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txBody),
                  Text(orderStatusLabel(o), style: context.txSub.copyWith(color: o.status == 'delivered' ? context.palette.success : context.palette.danger)),
                ]),
              ),
              if (b.prefs.prices) RawText(formatSar(o.total), style: context.txSub),
              if (b.canPrint) IconButton(tooltip: 'طباعة الطلب', onPressed: () => b.print(o), icon: const Icon(Icons.print_outlined)),
            ]),
          ),
      ],
    );
  }
}

/// تعليم صنف نفد أو إعادته، للجهاز المسموح له.
class _ItemsSheet extends StatefulWidget {
  final BoardState b;
  const _ItemsSheet(this.b);

  @override
  State<_ItemsSheet> createState() => _ItemsSheetState();
}

class _ItemsSheetState extends State<_ItemsSheet> {
  List<Map<String, dynamic>>? _items;
  String? _error;
  String _busy = '';

  @override
  void initState() {
    super.initState();
    _load(widget.b.items);
  }

  Future<void> _load(Future<List<Map<String, dynamic>>> Function() run) async {
    try {
      final list = await run();
      if (mounted) setState(() => (_items = list, _error = null));
    } catch (e) {
      if (!mounted) return;
      if (_items == null) {
        setState(() => _error = friendlyError(e));
      } else {
        showAppSnack(context, friendlyError(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) => SheetBody(
        title: 'توفر الأصناف',
        subtitle: 'الصنف المتوقف يختفي من المتجر حتى تعيده.',
        children: [
          if (_items == null) _error == null ? const StateView.loading() : StateView.error(_error!, () => _load(widget.b.items)),
          for (final x in _items ?? const <Map<String, dynamic>>[])
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: RawText('${x['title']}'),
              subtitle: x['stock'] is num ? Text('الكمية المتبقية: ${x['stock']}') : null,
              value: x['active'] == true,
              onChanged: _busy.isNotEmpty
                  ? null
                  : (on) async {
                      setState(() => _busy = '${x['id']}');
                      await _load(() => widget.b.setItem('${x['id']}', on));
                      if (mounted) setState(() => _busy = '');
                    },
            ),
        ],
      );
}

/// إدخال رمز التفعيل على جهاز الطلبات.
class ScreenLinkPage extends StatefulWidget {
  final HarajState st;
  const ScreenLinkPage(this.st, {super.key});

  @override
  State<ScreenLinkPage> createState() => _ScreenLinkPageState();
}

class _ScreenLinkPageState extends State<ScreenLinkPage> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  /// أرقام لوحة المفاتيح العربية كما هي بالإنجليزية.
  static String _latin(String v) => v.replaceAllMapped(RegExp('[٠-٩]'), (m) => '${m[0]!.codeUnitAt(0) - 0x660}');

  Future<void> _link() async {
    final code = _latin(_code.text).replaceAll(RegExp(r'\D'), '');
    if (code.length != 8) {
      setState(() => _error = 'رمز التفعيل 8 أرقام');
      return;
    }
    setState(() => (_busy = true, _error = null));
    try {
      final d = await ApiClient(baseUrl: widget.st.paypalBackendUrl, appKey: widget.st.appApiKey).post('/api/screen/activate', {'code': code});
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      await widget.st.setOrderScreen('${d['token']}');
    } catch (e) {
      if (mounted) setState(() => (_busy = false, _error = friendlyError(e)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('شاشة استقبال الطلبات')),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Icon(Icons.point_of_sale_rounded, size: 72, color: context.palette.primary),
                const SizedBox(height: 16),
                Text('اجعل هذا الجهاز شاشة طلبات', textAlign: TextAlign.center, style: context.txTitle),
                const SizedBox(height: 8),
                Text('خذ رمز التفعيل من صاحب المتجر: إدارة المتجر، ثم شاشات الطلبات، ثم رمز التفعيل.', textAlign: TextAlign.center, style: context.txSub),
                const SizedBox(height: 24),
                TextField(
                  controller: _code,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                  maxLength: 8,
                  style: const TextStyle(fontSize: 30, letterSpacing: 8, fontWeight: FontWeight.w800),
                  onSubmitted: (_) => _busy ? null : _link(),
                  decoration: InputDecoration(labelText: uiText('رمز التفعيل'), counterText: '', errorText: uiText(_error), errorMaxLines: 3),
                ),
                const SizedBox(height: 16),
                BusyButton(busy: _busy, onPressed: _link, icon: Icons.link_rounded, label: 'تفعيل الشاشة'),
              ]),
            ),
          ),
        ),
      );
}
