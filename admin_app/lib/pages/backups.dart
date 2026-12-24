import 'package:flutter/material.dart';

import '../control_kit.dart' show toLatinDigits;
import '../session.dart';
import '../ui.dart';
import 'storage.dart' show fmtBytes;

const _days = ['الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت'];

/// النسخ الاحتياطي في التخزين السحابي: دائم لا يتغير، ودوري يرفع الأقسام المتغيرة فقط، والاسترداد.
class BackupsPage extends StatefulWidget {
  final AdminSession session;
  const BackupsPage({super.key, required this.session});

  @override
  State<BackupsPage> createState() => _BackupsPageState();
}

class _BackupsPageState extends State<BackupsPage> {
  final _loader = GlobalKey<LoaderState>();
  bool _busy = false;
  bool _older = false;

  AdminSession get _s => widget.session;
  bool get _owner => _s.profile?.isOwner ?? false;

  Future<bool> _do(Future<void> Function() job, {String? ok}) async {
    if (_busy) return false;
    setState(() => _busy = true);
    final done = await runAction(context, _s, job, success: ok);
    if (!mounted) return false;
    setState(() => _busy = false);
    if (done) _loader.currentState?.reload();
    return done;
  }

  Future<void> _permanent(List<Map<String, dynamic>> groups) async {
    final r = await showDialog<(String, Set<String>)>(context: context, builder: (_) => _PermanentDialog(groups: groups));
    if (r == null || !mounted) return;
    await _do(() => _s.api.post('/api/admin/backups/permanent', {'name': r.$1, 'groups': r.$2.toList()}), ok: 'حُفظت النسخة الدائمة');
  }

  Future<void> _delete(Map<String, dynamic> b) async {
    final ok = await confirm(context, 'حذف «${b['name']}»؟', 'تُحذف هذه النسخة الدائمة من التخزين السحابي نهائياً، ولا يمكن استرداد بياناتها.', ok: 'حذف', danger: true);
    if (!ok || !mounted) return;
    await _do(() => _s.api.delete('/api/admin/backups/permanent?key=${Uri.encodeQueryComponent('${b['key']}')}'), ok: 'حُذفت النسخة');
  }

  /// عرض محتوى النسخة، ثم اختيار الأقسام، ثم التأكيد. الخادم يحفظ الوضع الحالي قبل الاستبدال.
  Future<void> _restore(Map<String, dynamic> b, List<Map<String, dynamic>> groups) async {
    if (_busy) return;
    setState(() => _busy = true);
    var info = const <String, dynamic>{};
    final read = await runAction(context, _s, () async {
      info = asMap((await _s.api.get('/api/admin/storage/backup-info?key=${Uri.encodeQueryComponent('${b['key']}')}'))['info']);
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (!read) return;
    final has = [for (final g in groups) if ((info['groups'] as List? ?? const []).contains(g['id'])) g];
    final chosen = await showDialog<Set<String>>(context: context, builder: (_) => _RestoreDialog(title: _title(b), info: info, groups: has));
    if (chosen == null || !mounted) return;
    await _do(() => _s.api.post('/api/admin/storage/restore', {'key': b['key'], 'groups': chosen.toList()}), ok: 'تم استرداد النسخة');
  }

  static String _title(Map<String, dynamic> b) => '${b['name'] ?? ''}'.isEmpty ? fmtDate(b['at']) : '${b['name']}';

  Widget _row(Map<String, dynamic> b, List<Map<String, dynamic>> groups, {bool permanent = false}) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(permanent ? Icons.lock_clock_rounded : Icons.history_rounded, color: permanent ? AdminColors.gold : AdminColors.primary),
        title: Text(_title(b), maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(permanent ? '${fmtDate(b['at'])} • ${fmtBytes(b['size'])}' : 'نسخة من الأقسام المجدولة'),
        trailing: !_owner
            ? null
            : Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(tooltip: 'استرداد', onPressed: _busy ? null : () => _restore(b, groups), icon: const Icon(Icons.settings_backup_restore_rounded)),
                if (permanent)
                  IconButton(tooltip: 'حذف', onPressed: _busy ? null : () => _delete(b), icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger)),
              ]),
      );

  @override
  Widget build(BuildContext context) {
    return Loader(
      key: _loader,
      session: _s,
      load: () => _s.api.get('/api/admin/backups'),
      builder: (context, d, reload) {
        if (d['configured'] != true) {
          return const EmptyView('النسخ الاحتياطي يحتاج التخزين السحابي. أدخل مفاتيح iDrive e2 من «المفاتيح والربط» أولاً.', icon: Icons.cloud_off_rounded);
        }
        final groups = asMapList(d['groups']);
        final last = asMap(d['last']);
        final permanent = asMapList(d['permanent']);
        final points = asMapList(d['points']);
        final safety = asMapList(d['safety']);
        final error = '${last['error'] ?? ''}';
        return ListView(padding: const EdgeInsets.all(14), children: [
          if ('${d['error'] ?? ''}'.isNotEmpty) Text('تعذرت قراءة النسخ من السحابة: ${d['error']}', style: const TextStyle(color: AdminColors.danger)),
          SectionCard(
            title: 'النسخ الدوري',
            icon: Icons.autorenew_rounded,
            children: [
              const Text('يرفع الأقسام التي تغيّرت فقط، وإن لم يتغير شيء فلا يضيف أي ملف.', style: TextStyle(color: AdminColors.muted)),
              const SizedBox(height: 8),
              Text(last['at'] == null
                  ? 'لم تُؤخذ نسخة دورية بعد.'
                  : 'آخر نسخة: ${fmtDate(last['at'])} • ${last['same'] == true ? 'لا تغيير' : 'تغيّر ${fmtNum((last['changed'] as List? ?? const []).length)} من أجزاء البيانات (${fmtBytes(last['bytes'])})'}'),
              Text(d['nextAt'] == null ? 'النسخ الدوري متوقف.' : 'القادمة: ${fmtDate(d['nextAt'])}'),
              if (error.isNotEmpty) Text('فشلت آخر محاولة: $error', style: const TextStyle(color: AdminColors.danger)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  onPressed: _busy ? null : () => _do(() => _s.api.post('/api/admin/backups/run'), ok: 'اكتمل النسخ الدوري'),
                  icon: const Icon(Icons.backup_rounded),
                  label: const Text('نسخ المتغيرات الآن'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () async {
                          final plan = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => _PlanPage(plan: asMap(d['plan']), groups: groups)));
                          if (plan != null && mounted) await _do(() => _s.api.put('/api/admin/backups/plan', plan), ok: 'حُفظ جدول النسخ');
                        },
                  icon: const Icon(Icons.schedule_rounded),
                  label: const Text('ضبط الجدول والأقسام'),
                ),
              ]),
              for (final b in _older ? points : points.take(5)) _row(b, groups),
              if (points.length > 5)
                TextButton(onPressed: () => setState(() => _older = !_older), child: Text(_older ? 'عرض الأحدث فقط' : 'عرض كل النسخ (${fmtNum(points.length)})')),
            ],
          ),
          SectionCard(
            title: 'النسخ الدائمة',
            icon: Icons.lock_clock_rounded,
            children: [
              const Text('تبقى كما هي ولا تُحذف تلقائياً. خذ واحدة قبل أي تغيير كبير.', style: TextStyle(color: AdminColors.muted)),
              const SizedBox(height: 10),
              FilledButton.icon(onPressed: _busy ? null : () => _permanent(groups), icon: const Icon(Icons.add_rounded), label: const Text('حفظ نسخة دائمة')),
              for (final b in permanent) _row(b, groups, permanent: true),
            ],
          ),
          if (safety.isNotEmpty)
            SectionCard(
              title: 'نسخ كاملة سابقة',
              icon: Icons.shield_rounded,
              children: [
                const Text('النسخ القديمة، والنسخ التي تُحفظ تلقائياً قبل كل استرداد.', style: TextStyle(color: AdminColors.muted)),
                for (final b in safety.take(20)) _row({...b, 'name': ''}, groups),
              ],
            ),
          const Text('الصور والفيديو محفوظة أصلاً في التخزين السحابي، فتحفظ النسخة روابطها ولا تكرر ملفاتها.', style: TextStyle(color: AdminColors.muted, fontSize: 12)),
        ]);
      },
    );
  }
}

/// اختيار الأقسام، مشترك بين الجدول والنسخة الدائمة والاسترداد.
class _GroupPicker extends StatelessWidget {
  final List<Map<String, dynamic>> groups;
  final Set<String> value;
  final VoidCallback onChanged;
  const _GroupPicker({required this.groups, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        for (final g in groups)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: value.contains(g['id']),
            title: Text('${g['label']}'),
            subtitle: Text('${g['hint']}'),
            onChanged: (on) {
              on == true ? value.add('${g['id']}') : value.remove(g['id']);
              onChanged();
            },
          ),
      ]);
}

class _PermanentDialog extends StatefulWidget {
  final List<Map<String, dynamic>> groups;
  const _PermanentDialog({required this.groups});

  @override
  State<_PermanentDialog> createState() => _PermanentDialogState();
}

class _PermanentDialogState extends State<_PermanentDialog> {
  final _name = TextEditingController();
  late final Set<String> _groups = {for (final g in widget.groups) '${g['id']}'};

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('نسخة دائمة'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: _name, maxLength: 40, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'اسم النسخة', hintText: 'مثال: قبل تحديث رمضان')),
            _GroupPicker(groups: widget.groups, value: _groups, onChanged: () => setState(() {})),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(
            onPressed: _name.text.trim().isEmpty || _groups.isEmpty ? null : () => Navigator.pop(context, (_name.text.trim(), _groups)),
            child: const Text('حفظ النسخة'),
          ),
        ],
      );
}

class _RestoreDialog extends StatefulWidget {
  final String title;
  final Map<String, dynamic> info;
  final List<Map<String, dynamic>> groups;
  const _RestoreDialog({required this.title, required this.info, required this.groups});

  @override
  State<_RestoreDialog> createState() => _RestoreDialogState();
}

class _RestoreDialogState extends State<_RestoreDialog> {
  late final Set<String> _groups = {for (final g in widget.groups) '${g['id']}'};

  @override
  Widget build(BuildContext context) {
    final i = widget.info;
    final now = asMap(i['current']);
    final locked = (i['keys'] as num? ?? 0) - (i['readableKeys'] as num? ?? 0);
    return AlertDialog(
      title: Text('استرداد «${widget.title}»؟'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('في النسخة: ${fmtNum(i['users'])} مستخدم، ${fmtNum(i['listings'])} إعلان، ${fmtNum(i['chats'])} محادثة، ${fmtNum(i['coins'])} حركة عملات.'),
          Text('الموجود الآن: ${fmtNum(now['users'])} مستخدم، ${fmtNum(now['listings'])} إعلان.'),
          const SizedBox(height: 8),
          const Text('تحل الأقسام المختارة محل الموجود، ويُحفظ الوضع الحالي نسخةً قبلها.', style: TextStyle(fontWeight: FontWeight.w700)),
          if (locked > 0 && _groups.contains('admins'))
            Text('تنبيه: ${fmtNum(locked)} من مفاتيح الربط في هذه النسخة لا يمكن فتحها، وستُدخلها من جديد.', style: const TextStyle(color: AdminColors.danger)),
          _GroupPicker(groups: widget.groups, value: _groups, onChanged: () => setState(() {})),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AdminColors.danger),
          onPressed: _groups.isEmpty ? null : () => Navigator.pop(context, _groups),
          child: const Text('استرداد'),
        ),
      ],
    );
  }
}

class _PlanPage extends StatefulWidget {
  final Map<String, dynamic> plan;
  final List<Map<String, dynamic>> groups;
  const _PlanPage({required this.plan, required this.groups});

  @override
  State<_PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<_PlanPage> {
  late bool _on = widget.plan['enabled'] != false;
  late String _mode = '${widget.plan['mode'] ?? 'hours'}';
  late String _time = '${widget.plan['time'] ?? '03:00'}';
  late final Set<int> _picked = {for (final d in widget.plan['days'] as List? ?? const []) (d as num).toInt()};
  late final Set<String> _groups = {for (final g in widget.plan['groups'] as List? ?? const []) '$g'};
  late final _hours = TextEditingController(text: '${widget.plan['hours'] ?? 6}');
  late final _keep = TextEditingController(text: '${widget.plan['keep'] ?? 30}');

  @override
  void dispose() {
    _hours.dispose();
    _keep.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final p = _time.split(':');
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])));
    if (t != null && mounted) setState(() => _time = '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}');
  }

  void _save() {
    final hours = int.tryParse(toLatinDigits(_hours.text.trim()));
    final keep = int.tryParse(toLatinDigits(_keep.text.trim()));
    if (_mode == 'hours' && (hours == null || hours < 1 || hours > 168)) return showMsg(context, 'عدد الساعات من 1 إلى 168.', error: true);
    if (keep == null || keep < 2 || keep > 200) return showMsg(context, 'عدد النسخ من 2 إلى 200.', error: true);
    if (_mode == 'time' && _picked.isEmpty) return showMsg(context, 'اختر يوماً واحداً على الأقل.', error: true);
    if (_groups.isEmpty) return showMsg(context, 'اختر قسماً واحداً على الأقل.', error: true);
    Navigator.pop(context, {
      'enabled': _on, 'mode': _mode, 'hours': _mode == 'hours' ? hours : 6, 'time': _time, //
      'days': _picked.toList()..sort(), 'groups': _groups.toList(), 'keep': keep,
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('جدول النسخ الدوري')),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(14), children: [
            SwitchListTile(contentPadding: EdgeInsets.zero, value: _on, onChanged: (v) => setState(() => _on = v), title: const Text('النسخ الدوري التلقائي')),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [ButtonSegment(value: 'hours', label: Text('كل عدة ساعات')), ButtonSegment(value: 'time', label: Text('وقت محدد'))],
              selected: {_mode},
              onSelectionChanged: (v) => setState(() => _mode = v.first),
            ),
            const SizedBox(height: 12),
            if (_mode == 'hours')
              TextField(controller: _hours, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'كل كم ساعة', helperText: 'من 1 إلى 168'))
            else ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.access_time_rounded),
                title: const Text('الوقت بتوقيت السعودية'),
                trailing: Text(_time, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                onTap: _pickTime,
              ),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (var i = 0; i < 7; i++)
                  FilterChip(label: Text(_days[i]), selected: _picked.contains(i), onSelected: (on) => setState(() => on ? _picked.add(i) : _picked.remove(i))),
              ]),
            ],
            const SizedBox(height: 12),
            TextField(controller: _keep, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'كم نسخة دورية تبقى', helperText: 'يُحذف الأقدم تلقائياً، ولا يمس النسخ الدائمة')),
            const SizedBox(height: 16),
            const Text('الأقسام المشمولة', style: TextStyle(fontWeight: FontWeight.w800)),
            _GroupPicker(groups: widget.groups, value: _groups, onChanged: () => setState(() {})),
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save_rounded), label: const Text('حفظ الجدول')),
          ]),
        ),
      );
}
