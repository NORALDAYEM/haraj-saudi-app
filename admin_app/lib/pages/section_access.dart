import 'package:flutter/material.dart';

import '../session.dart';
import '../ui.dart';
import 'country_rules.dart' show pickCountries;

/// الأقسام الرئيسية وفروعها بمفاتيح إظهار. [hidden] معرّفات المخفي (`m:` رئيسي، `c:` سوق، `s:` خدمة، `j:` وظائف).
class SectionHidePicker extends StatelessWidget {
  final List<Map<String, dynamic>> groups;
  final Set<String> hidden;

  /// مخفي من مكان أعلى (قاعدة الدولة): يظهر ولا يُغيَّر من هنا.
  final Set<String> locked;
  final ValueChanged<List<String>> onChanged;
  const SectionHidePicker({super.key, required this.groups, required this.hidden, required this.onChanged, this.locked = const {}});

  void _flip(String id, bool show) => onChanged([
        for (final x in hidden)
          if (x != id) x,
        if (!show) id,
      ]);

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final g in groups)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Builder(builder: (context) {
              final id = '${g['id']}';
              final off = id.isNotEmpty && (hidden.contains(id) || locked.contains(id));
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (id.isEmpty)
                  Text('${g['label']}', style: const TextStyle(fontWeight: FontWeight.w800))
                else
                  SwitchListTile(
                    key: ValueKey('hide-$id'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: !off,
                    onChanged: locked.contains(id) ? null : (v) => _flip(id, v),
                    title: Text('${g['label']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: off ? Text(locked.contains(id) ? 'مخفي في دولته' : 'مخفي مع كل أقسامه الفرعية') : null,
                  ),
                if (!off)
                  Wrap(spacing: 8, runSpacing: 4, children: [
                    for (final x in asMapList(g['items']))
                      FilterChip(
                        key: ValueKey('hide-${x['id']}'),
                        label: Text('${x['label']}'),
                        selected: !hidden.contains(x['id']) && !locked.contains(x['id']),
                        onSelected: locked.contains(x['id']) ? null : (v) => _flip('${x['id']}', v),
                      ),
                  ]),
              ]);
            }),
          ),
      ]);
}

/// ما يظهر لمستخدم واحد من أقسام التطبيق، فوق ما تخفيه قاعدة دولته.
class UserSectionsPage extends StatelessWidget {
  final AdminSession session;
  final String userId;
  final String name;
  const UserSectionsPage({super.key, required this.session, required this.userId, required this.name});

  String get _path => '/api/admin/users/${Uri.encodeComponent(userId)}/sections';

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('أقسام $name')),
        body: Loader(
          session: session,
          load: () => session.api.get(_path),
          builder: (context, d, reload) => _UserSections(session: session, path: _path, data: d),
        ),
      );
}

class _UserSections extends StatefulWidget {
  final AdminSession session;
  final String path;
  final Map<String, dynamic> data;
  const _UserSections({required this.session, required this.path, required this.data});

  @override
  State<_UserSections> createState() => _UserSectionsState();
}

class _UserSectionsState extends State<_UserSections> {
  static Set<String> _set(Object? v) => {for (final x in v as List? ?? const []) '$x'};
  late Set<String> _off = _set(widget.data['off']);
  late Set<String> _hide = _set(widget.data['hide']);
  late String _see = '${widget.data['see'] ?? ''}';
  late List<String> _seeList = _set(widget.data['seeList']).toList();

  bool get _seeChanged => _see != '${widget.data['see'] ?? ''}' || (_see == 'list' && _seeList.join() != _set(widget.data['seeList']).join());

  static const _seeLabels = {'': 'كما في دولته', 'own': 'دولته فقط', 'list': 'دول محددة', 'all': 'كل الدول'};

  Future<void> _pickSee(String v) async {
    if (v == 'list') {
      final r = await pickCountries(context, widget.session, _seeList);
      if (r == null || r.isEmpty || !mounted) return;
      _seeList = r;
    }
    setState(() => _see = v);
  }

  Future<void> _save() async {
    final done = await runAction(context, widget.session, () => widget.session.api.put(widget.path, {'off': _off.toList(), 'hide': _hide.toList(), if (_seeChanged) ...{'see': _see, 'seeList': _see == 'list' ? _seeList : const <String>[]}}), success: 'حُفظت أقسام المستخدم، وتصل إليه خلال دقائق');
    if (done && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final country = asMap(widget.data['country']);
    final lockedOff = _set(country['off']);
    return ListView(padding: const EdgeInsets.all(14), children: [
      const Text('القسم المخفي يختفي من تطبيق هذا المستخدم ويرفضه الخادم. لا يصله إشعار بذلك، وإعلاناته السابقة تبقى له.', style: TextStyle(color: AdminColors.muted, height: 1.5)),
      if (widget.data['canSee'] == true) ...[
        const SectionHeader('إعلانات الدول التي يراها'),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final e in _seeLabels.entries)
            ChoiceChip(key: ValueKey('see-${e.key}'), label: Text(e.key == 'list' && _see == 'list' ? '${e.value} (${_seeList.length})' : e.value), selected: _see == e.key, onSelected: (_) => _pickSee(e.key)),
        ]),
      ],
      const SectionHeader('خصائص التطبيق'),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final s in asMap(widget.data['sections']).entries)
          FilterChip(
            key: ValueKey('off-${s.key}'),
            label: Text('${s.value}'),
            selected: !_off.contains(s.key) && !lockedOff.contains(s.key),
            onSelected: lockedOff.contains(s.key) ? null : (v) => setState(() => _off = v ? ({..._off}..remove(s.key)) : {..._off, s.key}),
          ),
      ]),
      const SectionHeader('الأقسام الرئيسية والفرعية'),
      SectionHidePicker(groups: asMapList(widget.data['hideGroups']), hidden: _hide, locked: _set(country['hide']), onChanged: (v) => setState(() => _hide = v.toSet())),
      const SizedBox(height: 16),
      ActionButton(label: 'حفظ', icon: Icons.check_rounded, onPressed: _save),
      if (_off.isNotEmpty || _hide.isNotEmpty) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => setState(() {
            _off = {};
            _hide = {};
          }),
          icon: const Icon(Icons.visibility_rounded),
          label: const Text('إظهار الكل'),
        ),
      ],
    ]);
  }
}
