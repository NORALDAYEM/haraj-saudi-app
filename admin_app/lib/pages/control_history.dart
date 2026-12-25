import 'package:flutter/material.dart';

import '../api.dart';
import '../control_kit.dart';
import '../session.dart';
import '../ui.dart';

const _sources = {
  'admin': ('تعديل', Icons.tune_rounded),
  'reset': ('استعادة الافتراضي', Icons.settings_backup_restore_rounded),
  'rollback': ('تراجع', Icons.undo_rounded),
  'schedule': ('جدولة', Icons.schedule_rounded),
  'import': ('استيراد نسخة', Icons.upload_file_rounded),
  'texts': ('نصوص التطبيق', Icons.text_fields_rounded),
  'layout': ('ترتيب الشاشات', Icons.reorder_rounded),
  'options': ('قوائم الاختيار', Icons.checklist_rounded),
  'copy': ('نسخ من دولة', Icons.file_copy_rounded),
  'content': ('الخانات والمربعات', Icons.dynamic_form_rounded),
};

/// سجل التغييرات: من غيّر ماذا ومتى، مع التراجع عن أي تعديل.
class ControlHistoryPage extends StatefulWidget {
  final AdminSession session;
  const ControlHistoryPage({super.key, required this.session});

  @override
  State<ControlHistoryPage> createState() => _ControlHistoryPageState();
}

class _ControlHistoryPageState extends State<ControlHistoryPage> {
  static const _limit = 30;
  final List<Map<String, dynamic>> _items = [];
  int _total = 0;
  bool _loading = false;
  String? _error;
  String _key = '';
  String _keyLabel = '';
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    final mine = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ControlCatalog.load(widget.session);
      final qs = {'offset': '${reset ? 0 : _items.length}', 'limit': '$_limit', if (_key.isNotEmpty) 'key': _key};
      final d = await widget.session.guard(() => widget.session.api.get(Uri(path: '/api/admin/control/history', queryParameters: qs).toString()));
      if (!mounted || mine != _seq) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(asMapList(d['items']));
        _total = (d['total'] as num?)?.toInt() ?? _items.length;
      });
    } catch (e) {
      if (mounted && mine == _seq) setState(() => _error = adminError(e));
    } finally {
      if (mounted && mine == _seq) setState(() => _loading = false);
    }
  }

  void _filter(String key, String label) {
    _key = key;
    _keyLabel = label;
    _items.clear();
    _load(reset: true);
  }

  Future<void> _rollback(Map<String, dynamic> it) async {
    final back = [for (final r in ChangeRow.fromJson(it['changes'])) ChangeRow(r.label, r.to, r.from)];
    final yes = await showChangeSummary(context, back, title: 'التراجع عن هذا التعديل؟', ok: 'تراجع', withNote: false);
    if (yes == null || !mounted) return;
    await _send(it, force: false);
  }

  Future<void> _send(Map<String, dynamic> it, {required bool force}) async {
    final s = widget.session;
    try {
      await s.guard(() => s.api.post('/api/admin/control/history/${Uri.encodeComponent('${it['id']}')}/rollback', {'force': force}));
      if (!mounted) return;
      showMsg(context, 'تم التراجع واستعادة القيم السابقة');
      await _load(reset: true);
    } on AdminApiException catch (e) {
      if (!mounted) return;
      if (e.code != 'CONTROL_CONFLICT' || force) return showMsg(context, e.message, error: true);
      final label = ControlCatalog.fields['${e.data['key']}']?.label;
      final go = await confirm(
        context,
        'تغيّرت القيم بعد هذا التعديل',
        '${label == null ? 'بعض الخيارات' : '«$label»'} تغيّر بعد هذا التعديل. هل تريد استعادة القيم القديمة رغم ذلك؟',
        ok: 'استعادة على أي حال',
        danger: true,
      );
      if (go && mounted) await _send(it, force: true);
    } catch (e) {
      if (mounted) showMsg(context, adminError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Row(children: [
            Expanded(child: Text('$_total تعديل', style: const TextStyle(color: AdminColors.muted, fontWeight: FontWeight.w700))),
            if (_key.isNotEmpty)
              Flexible(child: InputChip(label: Text(_keyLabel, overflow: TextOverflow.ellipsis), deleteButtonTooltipMessage: 'عرض كل التعديلات', onDeleted: () => _filter('', ''))),
          ]),
          const Text('اضغط اسم أي خيار لعرض تعديلاته وحده.', style: TextStyle(color: AdminColors.muted, fontSize: 12)),
          const SizedBox(height: 6),
          for (final it in _items) _card(it),
          if (_error != null)
            ErrorView(_error!, onRetry: () => _load(reset: _items.isEmpty))
          else if (_loading)
            const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))
          else if (_items.isEmpty)
            const EmptyView('لا توجد تعديلات مسجلة بعد', icon: Icons.manage_history_rounded)
          else if (_items.length < _total)
            OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.expand_more_rounded), label: const Text('عرض المزيد')),
        ],
      ),
    );
  }

  Widget _card(Map<String, dynamic> it) {
    final (label, icon) = _sources['${it['source']}'] ?? ('تعديل', Icons.tune_rounded);
    final raw = asMapList(it['changes']);
    final rows = ChangeRow.fromJson(raw);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(ltr(it['by']), overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900))),
            Pill(label),
          ]),
          Text(fmtRiyadh(it['at']), style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
          if ('${it['note'] ?? ''}'.isNotEmpty) Text('ملاحظة: ${it['note']}', style: const TextStyle(color: AdminColors.gold, fontSize: 12.5)),
          for (var i = 0; i < rows.length; i++)
            InkWell(onTap: _key.isEmpty ? () => _filter('${raw[i]['key']}', rows[i].label) : null, child: ChangeTile(rows[i])),
          // السيرفر يرفض التراجع عن تعديل يشمل خياراً بلا صلاحية.
          if (widget.session.can('control.rollback') && !rows.any((r) => r.hidden)) Align(
            alignment: AlignmentDirectional.centerEnd,
            child: ActionButton(label: 'تراجع', icon: Icons.undo_rounded, outlined: true, onPressed: () => _rollback(it)),
          ),
        ]),
      ),
    );
  }
}
