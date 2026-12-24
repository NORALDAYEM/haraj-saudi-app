import '../../core/ui_text.dart';
import '../../main.dart';
import '../menu.dart' show tryServer;
import '../shared/uia_widgets.dart';

/// شاشات الطلبات: حساب خاص لكل جهاز في المتجر، بصلاحياته ورمز تفعيله. لصاحب المتجر.
class OrderScreensPage extends StatefulWidget {
  final HarajState st;
  final String ownerId;
  const OrderScreensPage(this.st, {super.key, required this.ownerId});

  @override
  State<OrderScreensPage> createState() => _OrderScreensPageState();
}

class _OrderScreensPageState extends State<OrderScreensPage> {
  Map<String, dynamic>? _data;
  String? _error;
  final _busy = <String>{};
  String get _base => '/api/business/${Uri.encodeComponent(widget.ownerId)}/screens';
  String _at(Object? id) => '$_base/${Uri.encodeComponent('$id')}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await widget.st.api.get(_base);
      if (mounted) setState(() => (_data = d, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  List<Map<String, dynamic>> get _screens => [if (_data?['screens'] case final List l) for (final x in l) if (x is Map) Map<String, dynamic>.from(x)];
  Map<String, Map<String, dynamic>> get _perms => {if (_data?['permLabels'] case final Map m) for (final e in m.entries) if (e.value is Map) '${e.key}': Map<String, dynamic>.from(e.value as Map)};

  Future<bool> _run(String id, Future<void> Function() action, {String? done}) async {
    if (!_busy.add(id)) return false;
    setState(() {});
    final ok = await tryServer(context, action, done: done);
    await _load();
    if (mounted) setState(() => _busy.remove(id));
    return ok;
  }

  Future<void> _edit([Map<String, dynamic>? screen]) async {
    final saved = await showUiaSheet<bool>(
      context,
      builder: (_) => _ScreenSheet(
        screen: screen,
        labels: _perms,
        save: (body) => screen == null ? widget.st.api.post(_base, body) : widget.st.api.patch(_at(screen['id']), body),
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _code(Map<String, dynamic> s) async {
    if (s['linked'] == true &&
        !await confirmAction(context, title: 'رمز تفعيل جديد', body: 'هذه الشاشة مفتوحة على جهاز. عند استخدام الرمز الجديد تُغلق في الجهاز السابق.', ok: 'إصدار رمز')) {
      return;
    }
    Map<String, dynamic> r = const {};
    final ok = await _run('${s['id']}', () async => r = await widget.st.api.post('${_at(s['id'])}/code', {}));
    if (!ok || !mounted) return;
    await showUiaSheet<void>(
      context,
      builder: (c) => SheetBody(title: 'رمز التفعيل', subtitle: 'يصلح مرة واحدة، وينتهي بعد ${r['minutes']} دقيقة.', children: [
        const SizedBox(height: 8),
        FittedBox(fit: BoxFit.scaleDown, child: RawText('${r['code']}', textDirection: TextDirection.ltr, style: c.txTitle.copyWith(fontSize: 44, letterSpacing: 8, color: c.palette.primary))),
        const SizedBox(height: 16),
        const IconLine(Icons.looks_one_rounded, 'ثبّت التطبيق على جهاز الطلبات وافتحه.'),
        const IconLine(Icons.looks_two_rounded, 'في صفحة الدخول اضغط «شاشة طلبات».'),
        const IconLine(Icons.looks_3_rounded, 'اكتب هذا الرمز، فتُفتح طلبات متجرك مباشرة.'),
        const SizedBox(height: 16),
        BusyButton(onPressed: () => Navigator.pop(c), label: 'تم'),
      ]),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final max = (_data?['max'] as num?)?.toInt() ?? 0;
    final screens = _screens;
    return Scaffold(
      appBar: AppBar(title: const Text('شاشات الطلبات')),
      body: _data == null
          ? (_error == null ? const StateView.loading() : StateView.error(_error!, _load))
          : AppRefresh(
              onRefresh: _load,
              child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
                Text('افتح طلبات متجرك على تابلت الكاشير أو المطبخ بحساب خاص بالجهاز، بلا رقم جوالك ولا كلمة مرورك.', style: context.txSub),
                const SizedBox(height: 12),
                if (screens.length < max) BusyButton(onPressed: _edit, icon: Icons.add_to_queue_rounded, label: 'إضافة شاشة'),
                const SizedBox(height: 12),
                if (screens.isEmpty) const StateView.empty(Icons.tv_rounded, 'لم تضف شاشة بعد'),
                for (final s in screens) _card(context, s),
              ]),
            ),
    );
  }

  Widget _card(BuildContext context, Map<String, dynamic> s) {
    final p = context.palette;
    final id = '${s['id']}';
    final busy = _busy.contains(id);
    final stopped = s['stopped'] == true, active = s['active'] == true, linked = s['linked'] == true;
    final seen = DateTime.tryParse('${s['lastSeenAt'] ?? ''}')?.toLocal();
    final perms = [if (s['perms'] case final List l) for (final x in l) '${_perms['$x']?['label'] ?? x}'];
    final (label, color) = stopped
        ? ('أوقفتها الإدارة', p.danger)
        : !active
            ? ('متوقفة', p.muted)
            : linked
                ? ('مفتوحة على جهاز', p.success)
                : ('بانتظار التفعيل', p.gold);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.tv_rounded, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                RawText('${s['name']}', style: context.txStrong),
                Text(label, style: context.txSub.copyWith(color: color)),
                if (linked && seen != null) Text('آخر اتصال: ${formatAgo(seen)}', style: context.txSub),
              ]),
            ),
            Tooltip(
              message: uiText(active ? 'اضغط لإيقاف الشاشة' : 'اضغط لتشغيل الشاشة')!,
              child: Switch(value: active, onChanged: busy || stopped ? null : (on) => _run(id, () => widget.st.api.patch(_at(id), {'active': on}))),
            ),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final x in perms) TagChip(x)]),
          const SizedBox(height: 8),
          if (!stopped)
            Row(children: [
              Expanded(child: BusyButton(busy: busy, onPressed: active ? () => _code(s) : null, icon: Icons.pin_rounded, label: 'رمز التفعيل')),
              IconButton(tooltip: 'تعديل الشاشة', onPressed: busy ? null : () => _edit(s), icon: const Icon(Icons.edit_rounded)),
              IconButton(
                tooltip: 'حذف الشاشة',
                onPressed: busy
                    ? null
                    : () async {
                        if (await confirmAction(context, title: 'حذف الشاشة', body: 'تُغلق فوراً على جهازها.', ok: 'حذف', danger: true)) {
                          await _run(id, () => widget.st.api.delete(_at(id)), done: 'حُذفت الشاشة');
                        }
                      },
                icon: Icon(Icons.delete_outline_rounded, color: p.danger),
              ),
            ]),
        ]),
      ),
    );
  }
}

class _ScreenSheet extends StatefulWidget {
  final Map<String, dynamic>? screen;
  final Map<String, Map<String, dynamic>> labels;
  final Future<void> Function(Map<String, dynamic> body) save;
  const _ScreenSheet({required this.screen, required this.labels, required this.save});

  @override
  State<_ScreenSheet> createState() => _ScreenSheetState();
}

class _ScreenSheetState extends State<_ScreenSheet> {
  late final _name = TextEditingController(text: '${widget.screen?['name'] ?? ''}');
  late final Set<String> _perms = {
    if (widget.screen?['perms'] case final List l) for (final x in l) '$x',
    if (widget.screen == null) ...['reply', 'progress', 'history'],
  };
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final ok = await tryServer(context, () => widget.save({'name': _name.text.trim(), 'perms': _perms.toList()}), done: 'حُفظت الشاشة');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => SheetBody(
        title: widget.screen == null ? 'إضافة شاشة' : 'تعديل الشاشة',
        children: [
          TextField(controller: _name, maxLength: 30, decoration: InputDecoration(labelText: uiText('اسم الشاشة، مثل: المطبخ أو الكاشير'), counterText: '')),
          const SectionTitle('ما تستطيع الشاشة فعله'),
          for (final e in widget.labels.entries)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${e.value['label']}'),
              subtitle: Text('${e.value['help']}'),
              value: _perms.contains(e.key),
              onChanged: (on) => setState(() => on ? _perms.add(e.key) : _perms.remove(e.key)),
            ),
          const SizedBox(height: 12),
          BusyButton(busy: _busy, onPressed: _save, icon: Icons.check_rounded, label: 'حفظ'),
        ],
      );
}
