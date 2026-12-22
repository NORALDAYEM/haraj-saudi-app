import 'package:flutter/material.dart';

import '../api.dart' show adminError;
import '../control_kit.dart';
import '../session.dart';
import '../ui.dart';

/// يسأل عن وقت التنفيذ ووقت الإرجاع الاختياري ثم يجدول تغييرات المسودة. يعيد true عند النجاح.
Future<bool> scheduleDraft(BuildContext context, AdminSession session, ControlDraft draft) async {
  if (draft.changes.isEmpty) {
    showMsg(context, 'لا توجد تغييرات صالحة لجدولتها', error: true);
    return false;
  }
  final body = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _WhenDialog(rows: draft.rows));
  if (body == null || !context.mounted) return false;
  return runAction(
    context,
    session,
    () => session.api.post('/api/admin/control/schedule', {...body, 'changes': Map.of(draft.changes)}),
    success: 'جُدولت التغييرات',
  );
}

class _WhenDialog extends StatefulWidget {
  final List<ChangeRow> rows;
  const _WhenDialog({required this.rows});

  @override
  State<_WhenDialog> createState() => _WhenDialogState();
}

class _WhenDialogState extends State<_WhenDialog> {
  DateTime? _at;
  DateTime? _revert;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  String? get _problem {
    if (_at == null) return 'اختر وقت التنفيذ';
    if (!_at!.isAfter(DateTime.now().toUtc())) return 'وقت التنفيذ يجب أن يكون في المستقبل';
    if (_revert != null && !_revert!.isAfter(_at!)) return 'وقت الإرجاع يجب أن يكون بعد وقت التنفيذ';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    return AlertDialog(
      title: const Text('جدولة التغييرات'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final r in widget.rows) ChangeTile(r),
            const Divider(height: 20),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_rounded),
              title: const Text('وقت التنفيذ (بتوقيت الرياض)'),
              subtitle: Text(_at == null ? 'اضغط للاختيار' : fmtRiyadh(_at!.toIso8601String())),
              onTap: () async {
                final t = await pickRiyadhTime(context, initial: _at);
                if (t != null && mounted) setState(() => _at = t);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_repeat_rounded),
              title: const Text('وقت الإرجاع (اختياري)'),
              subtitle: Text(_revert == null ? 'تبقى القيم الجديدة دائماً' : 'تعود القيم السابقة في ${fmtRiyadh(_revert!.toIso8601String())}'),
              trailing: _revert == null ? null : IconButton(tooltip: 'إلغاء وقت الإرجاع', icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _revert = null)),
              onTap: () async {
                final t = await pickRiyadhTime(context, initial: _revert ?? _at?.add(const Duration(days: 1)));
                if (t != null && mounted) setState(() => _revert = t);
              },
            ),
            TextField(controller: _note, maxLength: 200, decoration: const InputDecoration(labelText: 'ملاحظة (اختيارية)')),
            if (problem != null) Text(problem, style: const TextStyle(color: AdminColors.gold)),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: problem != null
              ? null
              : () => Navigator.pop(context, <String, dynamic>{
                    'at': _at!.toIso8601String(),
                    if (_revert != null) 'revertAt': _revert!.toIso8601String(),
                    'note': _note.text.trim(),
                  }),
          child: const Text('جدولة'),
        ),
      ],
    );
  }
}

const _statuses = <String, (String, Color, IconData)>{
  'pending': ('بانتظار الموعد', AdminColors.gold, Icons.schedule_rounded),
  'active': ('نُفّذ وبانتظار الإرجاع', AdminColors.info, Icons.event_repeat_rounded),
  'done': ('نُفّذ', AdminColors.primary, Icons.check_circle_rounded),
  'reverted': ('نُفّذ ثم أُرجع', AdminColors.info, Icons.undo_rounded),
  'cancelled': ('ملغى', AdminColors.muted, Icons.cancel_rounded),
  'failed': ('فشل', AdminColors.danger, Icons.error_rounded),
  'missed': ('فات موعده', AdminColors.danger, Icons.event_busy_rounded),
};

/// جدولة التغييرات: مثل تفعيل عرض أو وضع الصيانة في وقت محدد ثم إرجاعه تلقائياً.
class ControlSchedulePage extends StatelessWidget {
  final AdminSession session;
  const ControlSchedulePage({super.key, required this.session});

  Future<void> _create(BuildContext context, VoidCallback reload) async {
    final done = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => _NewSchedulePage(session: session)));
    if (done == true) reload();
  }

  Future<void> _cancel(BuildContext context, Map<String, dynamic> it, VoidCallback reload) async {
    final applied = '${it['status']}' == 'active';
    if (!await confirm(context, 'إلغاء الجدولة', applied ? 'لن تُرجع القيم السابقة تلقائياً وستبقى القيم الحالية. متابعة؟' : 'لن تُنفّذ هذه التغييرات في ${fmtRiyadh(it['at'])}. متابعة؟',
        ok: 'إلغاء الجدولة', danger: true)) {
      return;
    }
    if (!context.mounted) return;
    final ok = await runAction(context, session, () => session.api.post('/api/admin/control/schedule/${Uri.encodeComponent('${it['id']}')}/cancel'), success: 'أُلغيت الجدولة');
    if (ok) reload();
  }

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () async {
        await ControlCatalog.load(session);
        return session.api.get('/api/admin/control/schedule');
      },
      builder: (context, d, reload) {
        final items = asMapList(d['items']);
        return ListView(
          padding: const EdgeInsets.all(14),
          children: [
            const Text('كل الأوقات بتوقيت الرياض. قد يتأخر التنفيذ دقائق إن كان السيرفر نائماً.', style: TextStyle(color: AdminColors.muted, height: 1.6)),
            const SizedBox(height: 10),
            FilledButton.icon(onPressed: () => _create(context, reload), icon: const Icon(Icons.add_alarm_rounded), label: const Text('جدولة تغيير جديد')),
            const SizedBox(height: 10),
            if (items.isEmpty) const EmptyView('لا توجد تغييرات مجدولة', icon: Icons.event_available_rounded),
            for (final it in items) _card(context, it, reload),
          ],
        );
      },
    );
  }

  Widget _card(BuildContext context, Map<String, dynamic> it, VoidCallback reload) {
    final status = '${it['status'] ?? 'pending'}';
    final (label, color, icon) = _statuses[status] ?? ('غير معروف', AdminColors.muted, Icons.help_outline_rounded);
    final cancellable = status == 'pending' || status == 'active';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(icon, color: color),
            const SizedBox(width: 8),
            Expanded(child: Text(fmtRiyadh(it['at']), style: const TextStyle(fontWeight: FontWeight.w900))),
            Pill(label, color: color),
          ]),
          if (it['revertAt'] != null) Text('الإرجاع: ${fmtRiyadh(it['revertAt'])}', style: const TextStyle(color: AdminColors.muted)),
          for (final r in ChangeRow.fromJson(it['changes'])) ChangeTile(r),
          if ('${it['error'] ?? ''}'.isNotEmpty) Text('${it['error']}', style: TextStyle(color: status == 'cancelled' ? AdminColors.muted : AdminColors.danger)),
          Text('بواسطة ${ltr(it['by'])}${'${it['note'] ?? ''}'.isEmpty ? '' : ' • ${it['note']}'}', style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
          if (cancellable)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: ActionButton(label: 'إلغاء الجدولة', icon: Icons.cancel_outlined, outlined: true, danger: true, onPressed: () => _cancel(context, it, reload)),
            ),
        ]),
      ),
    );
  }
}

class _NewSchedulePage extends StatefulWidget {
  final AdminSession session;
  const _NewSchedulePage({required this.session});

  @override
  State<_NewSchedulePage> createState() => _NewSchedulePageState();
}

class _NewSchedulePageState extends State<_NewSchedulePage> {
  final _draft = ControlDraft();
  List<ControlGroup>? _groups;
  String? _error;
  String _q = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _draft.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await widget.session.guard(() => widget.session.api.get('/api/admin/control'));
      if (!mounted) return;
      final g = ControlGroup.listFrom(d);
      _draft.load(g.expand((x) => x.fields));
      setState(() => _groups = g);
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    }
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    final ok = await scheduleDraft(context, widget.session, _draft);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    _draft.discard();
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final g = _groups;
    return UnsavedScope(
      count: _draft.count,
      onDiscard: _draft.discard,
      child: Scaffold(
        appBar: AppBar(title: const Text('جدولة تغيير جديد')),
        body: g == null
            ? Center(child: _error == null ? const CircularProgressIndicator() : ErrorView(_error!, onRetry: _load))
            : Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                  child: TextField(
                    onChanged: (v) => setState(() => _q = v),
                    decoration: const InputDecoration(hintText: 'ابحث عن الخيار الذي تريد جدولته', prefixIcon: Icon(Icons.search_rounded)),
                  ),
                ),
                Expanded(child: ControlGroupsView(draft: _draft, groups: g, query: _q)),
                if (_draft.dirty)
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: FilledButton.icon(
                        onPressed: _busy || !_draft.valid ? null : _submit,
                        icon: const Icon(Icons.schedule_rounded),
                        label: Text('اختيار الوقت (${_draft.count})'),
                      ),
                    ),
                  ),
              ]),
      ),
    );
  }
}
