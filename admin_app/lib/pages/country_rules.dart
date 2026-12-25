import 'dart:convert';

import 'package:flutter/material.dart';

import '../api.dart';
import '../control_kit.dart';
import '../nav.dart';
import '../session.dart';
import '../flag.dart';
import '../ui.dart';
import 'country_desk.dart';
import 'sound_player.dart' show SoundPlayButton;
import 'section_access.dart';
import 'studio.dart';

/// اختيار دولة واحدة من [all].
Future<String?> pickCountry(BuildContext context, List<Map<String, dynamic>> all, String selected) async => (await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => CountryPicker(all: all, selected: [selected], single: true),
    ))
        ?.firstOrNull;

/// اختيار دولة أو أكثر بالبحث. يعيد null عند الإغلاق دون اعتماد.
Future<List<String>?> pickCountries(BuildContext context, AdminSession session, List<String> selected) async {
  try {
    final d = await session.guard(() => session.api.get('/api/admin/countries/list'));
    if (!context.mounted) return null;
    return await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => CountryPicker(all: asMapList(d['countries']), selected: selected),
    );
  } catch (e) {
    if (context.mounted) showMsg(context, adminError(e), error: true);
    return null;
  }
}

/// قائمة دول بالبحث، لاختيار واحدة أو أكثر.
class CountryPicker extends StatefulWidget {
  final List<Map<String, dynamic>> all;
  final List<String> selected;
  final bool single;
  const CountryPicker({super.key, required this.all, required this.selected, this.single = false});

  @override
  State<CountryPicker> createState() => _CountryPickerState();
}

class _CountryPickerState extends State<CountryPicker> {
  late final Set<String> _on = widget.selected.toSet();
  String _q = '';

  @override
  Widget build(BuildContext context) {
    // «كل الدول» أولاً ثم المختارة، والبقية بترتيبها من الخادم.
    final found = widget.all.where((c) => c['iso'] != '' && matchesArabic('${c['name']} ${c['iso']} ${c['dial']}', _q));
    final list = [
      ...widget.all.where((c) => c['iso'] == ''),
      ...found.where((c) => _on.contains(c['iso'])),
      ...found.where((c) => !_on.contains(c['iso'])),
    ];
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .8,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'ابحث باسم الدولة أو مفتاحها'), onChanged: (v) => setState(() => _q = v)),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: list.length,
            itemBuilder: (_, i) {
              final iso = '${list[i]['iso']}';
              if (widget.single) {
                return ListTile(
                  key: ValueKey(iso),
                  selected: _on.contains(iso),
                  leading: FlagImage(iso, size: 24),
                  title: Text('${list[i]['name']}'),
                  trailing: iso.isEmpty ? null : Text(ltr('+${list[i]['dial']}')),
                  onTap: () => Navigator.pop(context, [iso]),
                );
              }
              return CheckboxListTile(
                key: ValueKey(iso),
                value: _on.contains(iso),
                onChanged: (v) => setState(() => v == true ? _on.add(iso) : _on.remove(iso)),
                title: FlagName(iso, '${list[i]['name']}'),
                subtitle: Text(ltr('+${list[i]['dial']}')),
              );
            },
          ),
        ),
        if (!widget.single) Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.pop(context, _on.toList()), child: Text(_on.isEmpty ? 'اعتماد بلا دول' : 'اعتماد ${_on.length} دولة'))),
        ),
      ]),
    );
  }
}

/// التحكم حسب الدولة: من يرى إعلانات من، والحظر، والأقسام، والرسائل، والثيم والنغمة والتصميم.
class CountryRulesPage extends StatefulWidget {
  final AdminSession session;
  const CountryRulesPage({super.key, required this.session});

  @override
  State<CountryRulesPage> createState() => _CountryRulesPageState();
}

class _CountryRulesPageState extends State<CountryRulesPage> {
  String _q = '';

  /// دولة ضُغطت في تقارير الرئيسية: تُفتح لوحتها مباشرة.
  late String? _first = NavArgs.of('countryRules', 'country');

  Future<void> _open(Map<String, dynamic> d, Map<String, dynamic> c, VoidCallback reload) async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CountryRulePage(session: widget.session, data: d, id: '${c['id']}')));
    if (mounted) reload();
  }

  String _summary(Map<String, dynamic> d, Map<String, dynamic> c) {
    final r = asMap(c['effective']);
    final own = asMap(c['rule']);
    final sections = asMap(d['sections']);
    return [
      if (c['id'] != '*') '${c['users']} مستخدم، ${c['listings']} إعلان',
      switch (r['see']) { 'all' => 'يرى إعلانات كل الدول', 'list' => 'يرى دولته و${(r['seeList'] as List? ?? const []).length} دول', _ => 'يرى إعلانات دولته فقط' },
      if ((r['hide'] as List? ?? const []).isNotEmpty) 'أقسام مخفية: ${(r['hide'] as List).length}',
      if (r['blockSignup'] == true) 'التسجيل متوقف',
      if ((r['off'] as List? ?? const []).isNotEmpty) 'موقوف: ${(r['off'] as List).map((s) => sections['$s'] ?? s).join('، ')}',
      if (own['themeId'] != null) 'ثيم خاص',
      if (own['tone'] != null) 'نغمة خاصة',
      if (own['appearance'] != null) 'تصميم خاص',
      if ((c['env'] as num? ?? 0) > 0) 'تخصيصات بيئتها: ${c['env']}',
    ].join(' • ');
  }

  @override
  Widget build(BuildContext context) => Loader(
        session: widget.session,
        load: () => widget.session.api.get('/api/admin/countries'),
        builder: (context, d, reload) {
          if (_first case final id?) {
            _first = null;
            WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _open(d, {'id': id}, reload) : null);
          }
          final list = [
            for (final c in asMapList(d['countries']))
              if (matchesArabic('${c['name']} ${c['id']}', _q)) c,
          ];
          final shown = {for (final c in asMapList(d['countries'])) '${c['id']}'};
          final more = [
            for (final c in asMapList(d['all']))
              if (_q.trim().isNotEmpty && !shown.contains(c['iso']) && matchesArabic('${c['name']} ${c['iso']} ${c['dial']}', _q)) {'id': c['iso'], 'name': c['name'], 'users': 0, 'listings': 0},
          ];
          return ListView(padding: const EdgeInsets.fromLTRB(14, 10, 14, 24), children: [
            const Text(
              'تُعرف دولة المستخدم من مفتاح رقم جواله. ابدأ بـ«كل الدول» لتحديد الأساس، ثم افتح أي دولة لتخصيصها.',
              style: TextStyle(color: AdminColors.muted, fontSize: 12.5, height: 1.5),
            ),
            const SizedBox(height: 8),
            TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'ابحث عن دولة لتخصيصها'), onChanged: (v) => setState(() => _q = v)),
            const SizedBox(height: 8),
            for (final c in [...list, ...more])
              Card(
                child: ListTile(
                  key: ValueKey('country-${c['id']}'),
                  onTap: () => _open(d, c, reload),
                  leading: FlagImage('${c['id']}', size: 26),
                  title: Text('${c['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(c['effective'] == null ? 'لا يوجد مستخدمون بعد' : _summary(d, c)),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (asMap(c['effective'])['blocked'] == true) const Pill('محظورة', color: AdminColors.danger) else if (c['custom'] == true && c['id'] != '*') const Pill('مخصصة', color: AdminColors.gold),
                    const Icon(Icons.chevron_right_rounded),
                  ]),
                ),
              ),
            if (list.isEmpty && more.isEmpty) const EmptyView('لا توجد دولة بهذا الاسم', icon: Icons.public_off_rounded),
          ]);
        },
      );
}

/// إعدادات دولة واحدة. الخانة غير المضبوطة تتبع «كل الدول».
class CountryRulePage extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> data;
  final String id;
  const CountryRulePage({super.key, required this.session, required this.data, required this.id});

  @override
  State<CountryRulePage> createState() => _CountryRulePageState();
}

class _CountryRulePageState extends State<CountryRulePage> {
  late Map<String, dynamic> _data = widget.data;
  final Map<String, dynamic> _draft = {};
  bool _busy = false;
  int _stamp = 0;

  bool get _base => widget.id == '*';
  Map<String, dynamic> _ruleOf(String id) => asMap(asMapList(_data['countries']).where((c) => c['id'] == id).firstOrNull?['rule']);
  Map<String, dynamic> get _saved => _ruleOf(widget.id);
  String _nameOf(String iso) => '${asMapList(_data['all']).where((c) => c['iso'] == iso).firstOrNull?['name'] ?? iso}';
  String get _name => _base ? 'كل الدول (الأساس)' : _nameOf(widget.id);
  Object? _own(String k) => _draft.containsKey(k) ? _draft[k] : _saved[k];
  Object? _value(String k) => _own(k) ?? (_base ? null : _ruleOf('*')[k]);
  bool _can(String k) => widget.session.can('${asMap(_data['fieldPerms'])[k]}');

  void _set(String k, Object? v) => setState(() => jsonEncode(v) == jsonEncode(_saved[k]) ? _draft.remove(k) : _draft[k] = v);
  void _discard() => setState(() {
        _draft.clear();
        _stamp++;
      });

  Future<void> _save() async {
    if (_draft['blocked'] == true && !await confirm(context, 'حظر $_name؟', 'لن يستطيع أصحاب أرقام هذه الدولة استخدام التطبيق، وتختفي إعلاناتهم حتى تلغي الحظر. المشرفون مستثنون.', ok: 'حظر الدولة', danger: true)) return;
    if (!mounted) return;
    setState(() => _busy = true);
    Map<String, dynamic>? fresh;
    final ok = await runAction(context, widget.session, () async => fresh = await widget.session.api.put('/api/admin/countries/${Uri.encodeComponent(widget.id)}', Map.of(_draft)), success: 'حُفظت إعدادات $_name، وتصل للمستخدمين خلال دقائق');
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        if (fresh?['countries'] is List) _data = fresh!;
        _draft.clear();
        _stamp++;
      }
    });
  }

  /// «كما في كل الدول» لخانة خُصّصت.
  Widget _follow(List<String> keys) => _base || !keys.any((k) => _own(k) != null)
      ? const SizedBox.shrink()
      : TextButton.icon(
          onPressed: () => setState(() {
            for (final k in keys) {
              _saved[k] == null ? _draft.remove(k) : _draft[k] = null;
            }
            _stamp++;
          }),
          icon: const Icon(Icons.undo_rounded, size: 18),
          label: const Text('كما في كل الدول'),
        );

  Widget _section(String title, IconData icon, List<String> keys, List<Widget> children) {
    if (!keys.any(_can)) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(icon, color: AdminColors.gold),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
            _follow(keys),
          ]),
          const SizedBox(height: 6),
          ...children,
        ]),
      ),
    );
  }

  Widget _text(String k, String label, int max, {int lines = 1}) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: TextFormField(
          key: ValueKey('$k-$_stamp'),
          initialValue: '${_own(k) ?? ''}',
          maxLength: max,
          minLines: lines,
          maxLines: lines + 2,
          onChanged: (v) => _set(k, v.trim().isEmpty ? null : v.trim()),
          decoration: InputDecoration(labelText: label, hintText: _base ? null : '${_ruleOf('*')[k] ?? ''}'),
        ),
      );

  Widget _switch(String k, String label, String help) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _value(k) == true,
        onChanged: (v) => _set(k, v),
        title: Text(label),
        subtitle: Text(help),
      );

  @override
  Widget build(BuildContext context) {
    final see = '${_value('see') ?? 'own'}';
    final seeList = [for (final c in _value('seeList') as List? ?? const []) '$c'];
    final off = {for (final s in _value('off') as List? ?? const []) '$s'};
    final themes = asMap(_data['themes']);
    final tones = asMap(_data['tones']);
    final theme = themes.containsKey(_value('themeId')) ? '${_value('themeId')}' : '';
    final tone = tones.containsKey(_value('tone')) ? '${_value('tone')}' : '';
    return UnsavedScope(
      count: _draft.length,
      onDiscard: _discard,
      child: Scaffold(
        appBar: AppBar(title: FlagName(widget.id, _name)),
        body: Column(children: [
          Expanded(
            child: ListView(padding: const EdgeInsets.all(14), children: [
              if (!_base) CountryDesk(session: widget.session, data: _data, iso: widget.id, name: _name, dirty: _draft.isNotEmpty, onData: (d) => setState(() {
                    _data = d;
                    _stamp++;
                  })),
              _section('ظهور الإعلانات والوظائف', Icons.visibility_rounded, ['see', 'seeList'], [
                RadioGroup<String>(
                  groupValue: see,
                  onChanged: (v) => _set('see', v),
                  child: const Column(children: [
                    RadioListTile(contentPadding: EdgeInsets.zero, value: 'own', title: Text('إعلانات دولته فقط')),
                    RadioListTile(contentPadding: EdgeInsets.zero, value: 'list', title: Text('دولته ودول أختارها')),
                    RadioListTile(contentPadding: EdgeInsets.zero, value: 'all', title: Text('إعلانات كل الدول')),
                  ]),
                ),
                if (see == 'list')
                  OutlinedButton.icon(
                    onPressed: () async {
                      final r = await pickCountries(context, widget.session, seeList);
                      if (r != null && mounted) _set('seeList', r);
                    },
                    icon: const Icon(Icons.add_location_alt_rounded),
                    label: Text(seeList.isEmpty ? 'اختر الدول' : seeList.map(_nameOf).join('، '), maxLines: 2, overflow: TextOverflow.ellipsis),
                  ),
              ]),
              if (!_base)
                _section('الحظر والتسجيل', Icons.block_rounded, ['blocked', 'blockSignup', 'blockMessage'], [
                  _switch('blockSignup', 'إيقاف التسجيل الجديد', 'من لديه حساب يستمر في استخدام التطبيق'),
                  _switch('blocked', 'حظر الدولة بالكامل', 'يتوقف التطبيق لأصحاب أرقامها وتختفي إعلاناتهم'),
                  if (_value('blocked') == true) _text('blockMessage', 'الرسالة التي تظهر لهم', 200, lines: 2),
                ]),
              _section('الأقسام المتاحة', Icons.toggle_on_rounded, ['off', 'hide'], [
                Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final s in asMap(_data['sections']).entries)
                    FilterChip(
                      label: Text('${s.value}'),
                      selected: !off.contains(s.key),
                      onSelected: (v) => _set('off', [
                        for (final k in asMap(_data['sections']).keys)
                          if (k == s.key ? !v : off.contains(k)) k,
                      ]),
                    ),
                ]),
                SectionHidePicker(groups: asMapList(_data['hideGroups']), hidden: {for (final x in _value('hide') as List? ?? const []) '$x'}, onChanged: (v) => _set('hide', v)),
                const Padding(padding: EdgeInsets.only(top: 6), child: Text('القسم غير المحدد يختفي من التطبيق ويرفضه الخادم. ما أوقفته من مركز التحكم يبقى متوقفاً لكل الدول.', style: TextStyle(color: AdminColors.muted, fontSize: 12))),
              ]),
              _section('الرسائل', Icons.campaign_rounded, ['announcement', 'welcomeTitle', 'welcomeBody'], [
                _text('announcement', 'شريط الإعلان أعلى الرئيسية', 300, lines: 2),
                _text('welcomeTitle', 'عنوان رسالة الترحيب عند التسجيل', 80),
                _text('welcomeBody', 'نص رسالة الترحيب', 400, lines: 3),
                const Text('لإرسال إشعار الآن لهذه الدولة: التواصل ← إرسال إشعار، ثم اختر الدولة.', style: TextStyle(color: AdminColors.muted, fontSize: 12)),
              ]),
              _section('الشكل والنغمة', Icons.palette_rounded, ['themeId', 'themeForce', 'tone'], [
                DropdownButtonFormField<String>(
                  key: ValueKey('theme-$_stamp'),
                  initialValue: theme,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'الثيم الافتراضي'),
                  items: [
                    DropdownMenuItem(value: '', child: Text(_base ? 'حسب مكتبة الثيمات' : 'كما في كل الدول')),
                    for (final t in themes.entries) DropdownMenuItem(value: t.key, child: Text('${t.value}')),
                  ],
                  onChanged: (v) => _set('themeId', v == '' ? null : v),
                ),
                if (theme.isNotEmpty) _switch('themeForce', 'إلزام الجميع به', 'يظهر حتى لمن اختار ثيماً آخر'),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('tone-$_stamp'),
                      initialValue: tone,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'نغمة إشعارات الجوال'),
                      items: [
                        DropdownMenuItem(value: '', child: Text(_base ? 'نغمة كل نوع' : 'كما في كل الدول')),
                        for (final t in tones.entries) DropdownMenuItem(value: t.key, child: Text('${t.value}')),
                      ],
                      onChanged: (v) => _set('tone', v == '' ? null : v),
                    ),
                  ),
                  if (tone.isNotEmpty) SoundPlayButton(tone),
                ]),
                if (!_base) ...[
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: _draft.isNotEmpty
                        ? null
                        : () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => Scaffold(appBar: AppBar(title: Text('تصميم $_name')), body: DesignStudioPage(session: widget.session, country: widget.id, countryName: _name)),
                              ),
                            ),
                    icon: const Icon(Icons.brush_rounded),
                    label: const Text('استوديو التصميم لهذه الدولة'),
                  ),
                  if (_draft.isNotEmpty) const Text('احفظ التعديلات أولاً لفتح الاستوديو.', style: TextStyle(color: AdminColors.muted, fontSize: 12)),
                ],
              ]),
            ]),
          ),
          SaveBar(count: _draft.length, busy: _busy, onDiscard: _discard, onSave: _save),
        ]),
      ),
    );
  }
}
