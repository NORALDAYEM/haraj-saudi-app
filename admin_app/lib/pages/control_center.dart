import 'package:flutter/material.dart';

import '../api.dart';
import '../control_kit.dart';
import '../session.dart';
import '../ui.dart';
import 'control_schedule.dart' show scheduleDraft;

/// قسم من صفحة إعدادات: مفاتيح مختارة من مركز التحكم مع شرح إضافي لكل منها.
class ControlSection {
  final String title;
  final IconData icon;
  final Map<String, String> keys;
  const ControlSection(this.title, this.icon, this.keys);
}

/// يجمع الخيارات المختارة بترتيب الصفحة. ما لا تسمح به الصلاحية لا يعيده السيرفر فيختفي.
List<ControlGroup> pickSections(List<ControlGroup> all, List<ControlSection> sections) {
  final byKey = {for (final g in all) for (final f in g.fields) f.key: f};
  return [
    for (final s in sections)
      if (s.keys.keys.any(byKey.containsKey))
        ControlGroup(id: s.title, title: s.title, icon: s.icon, fields: [
          for (final e in s.keys.entries)
            if (byKey[e.key] != null) byKey[e.key]!.withHelp(e.value),
        ]),
  ];
}

/// مركز التحكم: كل خيارات التطبيق في صفحة واحدة، مولّدة من السيرفر.
class ControlCenterPage extends StatefulWidget {
  final AdminSession session;

  /// صفحة إعدادات متخصصة (الخصائص، الأسعار...): جزء من الخيارات بنفس السلوك. فارغة = كل الخيارات.
  final List<ControlSection> sections;
  final String intro;
  const ControlCenterPage({super.key, required this.session, this.sections = const [], this.intro = ''});

  /// بحث مطلوب من «بحث في كل الأقسام» لفتح الخيار مباشرة.
  static final ValueNotifier<String> openQuery = ValueNotifier('');

  @override
  State<ControlCenterPage> createState() => _ControlCenterPageState();
}

class _ControlCenterPageState extends State<ControlCenterPage> {
  final _draft = ControlDraft();
  final _search = TextEditingController();
  List<ControlGroup>? _groups;
  int _rev = 0;
  bool _loading = true;
  bool _busy = false;
  bool _modifiedOnly = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _draft.addListener(_refresh);
    if (widget.sections.isEmpty) {
      ControlCenterPage.openQuery.addListener(_applyQuery);
      _applyQuery();
    }
    _load();
  }

  @override
  void dispose() {
    ControlCenterPage.openQuery.removeListener(_applyQuery);
    _draft.dispose();
    _search.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  void _applyQuery() {
    final q = ControlCenterPage.openQuery.value;
    if (q.isEmpty) return;
    _search.text = q;
    _modifiedOnly = false;
    // يُستهلك مرة واحدة، بعد انتهاء الإشعار الحالي.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ControlCenterPage.openQuery.value = '';
      if (mounted) setState(() {});
    });
  }

  /// يحدّث القيم من السيرفر ويُبقي المسودة كما هي.
  Future<bool> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await widget.session.guard(() => widget.session.api.get('/api/admin/control'));
      if (!mounted) return false;
      final all = ControlGroup.listFrom(d);
      ControlCatalog.groups = all;
      final groups = widget.sections.isEmpty ? all : pickSections(all, widget.sections);
      _draft.load(groups.expand((g) => g.fields));
      setState(() {
        _groups = groups;
        _rev = (d['rev'] as num?)?.toInt() ?? 0;
      });
      return true;
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
      return false;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    final note = await showChangeSummary(context, _draft.rows);
    if (note == null || !mounted) return;
    if (_draft.changes['appConfig.maintenanceMode'] == true &&
        !await confirm(context, 'تفعيل وضع الصيانة؟', 'سيتوقف التطبيق عن كل المستخدمين حتى تُطفئه.', ok: 'تفعيل الصيانة', danger: true)) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await widget.session.guard(() => widget.session.api.put('/api/admin/control', {'baseRev': _rev, 'changes': Map.of(_draft.changes), 'note': note}));
      if (!mounted) return;
      _draft.discard();
      showMsg(context, 'تم حفظ التغييرات، وتصل للمستخدمين خلال دقائق');
      await _load();
    } on AdminApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'CONTROL_CONFLICT') await _load();
      if (!mounted) return;
      final label = _draft.fields['${e.data['key']}']?.label;
      showMsg(context, label == null ? e.message : '«$label»: ${e.message}', error: true);
    } catch (e) {
      if (mounted) showMsg(context, adminError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _schedule() async {
    if (await scheduleDraft(context, widget.session, _draft) && mounted) _draft.discard();
  }

  void _allDefaults() {
    final keys = [for (final f in _draft.fields.values) if (f.modified && f.hasDefault) f.key];
    if (keys.isEmpty) return showMsg(context, 'كل الخيارات على قيمها الافتراضية');
    for (final k in keys) {
      _draft.toDefault(k);
    }
    showMsg(context, 'أُضيفت القيم الافتراضية إلى المسودة. راجعها ثم احفظ.');
  }

  @override
  Widget build(BuildContext context) {
    final groups = _groups;
    if (groups == null) {
      return Center(child: _loading ? const CircularProgressIndicator() : ErrorView(_error ?? '', onRetry: _load));
    }
    final modified = _draft.fields.values.where((f) => f.modified).length;
    return UnsavedScope(
      count: _draft.count,
      onDiscard: _draft.discard,
      child: Column(children: [
        if (_loading) const LinearProgressIndicator(),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'ابحث عن أي خيار بالاسم أو الشرح',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(tooltip: 'مسح البحث', icon: const Icon(Icons.close_rounded), onPressed: () => setState(_search.clear)),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilterChip(label: Text('المعدّل فقط ($modified)'), selected: _modifiedOnly, onSelected: (v) => setState(() => _modifiedOnly = v)),
              ),
            ),
            IconButton(tooltip: 'تحديث القيم', icon: const Icon(Icons.refresh_rounded), onPressed: _loading ? null : _load),
            IconButton(tooltip: 'إعادة المعدّل إلى الافتراضي', icon: const Icon(Icons.settings_backup_restore_rounded), onPressed: _allDefaults),
          ]),
        ),
        if (_error != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text(_error!, style: const TextStyle(color: AdminColors.danger))),
        Expanded(
          child: ControlGroupsView(
            draft: _draft,
            groups: groups,
            query: _search.text,
            modifiedOnly: _modifiedOnly,
            expanded: widget.sections.isNotEmpty,
            header: [if (widget.intro.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(4, 2, 4, 8), child: Text(widget.intro, style: const TextStyle(color: AdminColors.muted, height: 1.6)))],
          ),
        ),
        SaveBar(
          count: _draft.count,
          errors: _draft.errors.length,
          busy: _busy,
          onDiscard: _draft.discard,
          onSave: _save,
          extra: widget.session.can('control.schedule')
              ? IconButton.outlined(
                  tooltip: 'جدولة هذه التغييرات لوقت لاحق',
                  icon: const Icon(Icons.schedule_send_rounded),
                  onPressed: _busy || !_draft.valid ? null : _schedule,
                )
              : null,
        ),
      ]),
    );
  }
}
