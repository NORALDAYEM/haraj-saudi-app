import 'package:flutter/material.dart';

import '../session.dart';
import '../ui.dart';
import 'storage.dart' show pickMedia;
import 'users.dart' show readNumber, userName;

const _icons = {
  'award': Icons.military_tech_rounded,
  'shopping_bag': Icons.shopping_bag_rounded,
  'storefront': Icons.storefront_rounded,
  'local_shipping': Icons.local_shipping_rounded,
  'bolt': Icons.bolt_rounded,
  'shield': Icons.shield_rounded,
  'support': Icons.support_agent_rounded,
  'star': Icons.star_rounded,
  'crown': Icons.workspace_premium_rounded,
  'heart': Icons.favorite_rounded,
  'gavel': Icons.gavel_rounded,
};
const _kindLabels = {'auto': 'تلقائية حسب النشاط', 'manual': 'تُمنح يدوياً', 'staff': 'خاصة بالإدارة'};

Color _hex(String v, [Color f = AdminColors.gold]) =>
    RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(v) ? Color(int.parse('FF${v.substring(1)}', radix: 16)) : f;

/// الشارات والمستويات: تعريف كل شارة ومستوياتها وصورها، ومنحها وسحبها.
class BadgesPage extends StatefulWidget {
  final AdminSession session;
  const BadgesPage({super.key, required this.session});

  @override
  State<BadgesPage> createState() => _BadgesPageState();
}

class _BadgesPageState extends State<BadgesPage> {
  final _key = GlobalKey<LoaderState>();

  Future<void> _edit(Map<String, dynamic>? badge, Map<String, dynamic> meta) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => _BadgeEditor(session: widget.session, badge: badge, meta: meta)),
    );
    if (saved == true) _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Loader(
      key: _key,
      session: widget.session,
      cacheKey: () => '/api/admin/badges',
      load: () => widget.session.api.get('/api/admin/badges'),
      builder: (context, d, reload) {
        final list = asMapList(d['badges']);
        return Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
              children: [
                const Text(
                  'الشارات التلقائية تُحسب من نشاط المستخدم، واليدوية وشارات الإدارة تمنحها أنت. أعلى مستوى يملكه المستخدم يحدد فخامة إطار بروفايله.',
                  style: TextStyle(color: AdminColors.muted, fontSize: 12, height: 1.5),
                ),
                const SizedBox(height: 8),
                for (final b in list) _tile(b, d),
              ],
            ),
            if (widget.session.can('badges.manage')) PositionedDirectional(
              end: 16,
              bottom: 16,
              child: FloatingActionButton.extended(
                onPressed: () => _edit(null, d),
                icon: const Icon(Icons.add_rounded),
                label: const Text('شارة جديدة'),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _tile(Map<String, dynamic> b, Map<String, dynamic> meta) {
    final levels = asMapList(b['levels']);
    final color = _hex(levels.isEmpty ? '' : levels.last['color']?.toString() ?? '');
    final iconUrl = b['iconUrl']?.toString() ?? '';
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _edit(b, meta),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _Medal(color: color, icon: b['icon']?.toString() ?? 'award', iconUrl: iconUrl, session: widget.session),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${b['name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        Text('${_kindLabels[b['kind']] ?? b['kind']} • يحملها ${fmtNum(b['holders'])}',
                            style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
                      ],
                    ),
                  ),
                  if (b['active'] != true) const Pill('موقوفة', color: AdminColors.danger),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final l in levels)
                    Pill(
                      b['kind'] == 'auto' ? '${l['name']} ≥ ${l['threshold']}' : '${l['name']}',
                      color: _hex(l['color']?.toString() ?? ''),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Medal extends StatelessWidget {
  final Color color;
  final String icon;
  final String iconUrl;
  final AdminSession session;
  final double size;
  const _Medal({required this.color, required this.icon, required this.iconUrl, required this.session, this.size = 48});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [Color.lerp(color, Colors.white, 0.4)!, color, Color.lerp(color, Colors.black, 0.35)!]),
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 12)],
      ),
      child: ClipOval(
        child: iconUrl.startsWith('https://')
            ? Padding(
                padding: EdgeInsets.all(size * 0.16),
                child: NetImage(iconUrl, fit: BoxFit.contain, error: Icon(_icons[icon] ?? Icons.military_tech_rounded, color: Colors.white)),
              )
            : Icon(_icons[icon] ?? Icons.military_tech_rounded, color: Colors.white, size: size * 0.5),
      ),
    );
  }
}

class _LevelRow {
  final TextEditingController name;
  final TextEditingController threshold;
  String color;
  _LevelRow(String n, String t, this.color)
      : name = TextEditingController(text: n),
        threshold = TextEditingController(text: t);
  void dispose() {
    name.dispose();
    threshold.dispose();
  }
}

class _BadgeEditor extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic>? badge;
  final Map<String, dynamic> meta;
  const _BadgeEditor({required this.session, required this.badge, required this.meta});

  @override
  State<_BadgeEditor> createState() => _BadgeEditorState();
}

class _BadgeEditorState extends State<_BadgeEditor> {
  static const _palette = ['#CD7F32', '#C0C8D2', '#F5B942', '#7DD3FC', '#A78BFA', '#34D399', '#F87171', '#F472B6'];
  late final bool _isNew = widget.badge == null;
  late final idCtrl = TextEditingController(text: widget.badge?['id']?.toString() ?? '');
  late final nameCtrl = TextEditingController(text: widget.badge?['name']?.toString() ?? '');
  late final descCtrl = TextEditingController(text: widget.badge?['description']?.toString() ?? '');
  late String _kind = widget.badge?['kind']?.toString() ?? 'manual';
  late String _metric = widget.badge?['metric']?.toString() ?? '';
  late String _icon = widget.badge?['icon']?.toString() ?? 'award';
  late String _iconUrl = widget.badge?['iconUrl']?.toString() ?? '';
  late bool _active = widget.badge?['active'] != false;
  late final List<_LevelRow> _levels = () {
    final l = asMapList(widget.badge?['levels']);
    if (l.isEmpty) {
      const names = ['برونزي', 'فضي', 'ذهبي', 'ماسي'];
      return [for (var i = 0; i < 4; i++) _LevelRow(names[i], '${[1, 5, 20, 50][i]}', _palette[i])];
    }
    return [for (final x in l) _LevelRow('${x['name']}', '${x['threshold']}', '${x['color']}')];
  }();
  bool _busy = false;

  @override
  void dispose() {
    idCtrl.dispose();
    nameCtrl.dispose();
    descCtrl.dispose();
    for (final l in _levels) {
      l.dispose();
    }
    super.dispose();
  }

  bool get _canManage => widget.session.can('badges.manage') && (_kind != 'staff' || widget.session.profile?.isOwner == true);
  bool get _canGrant => widget.session.can('badges.grant') && (_kind != 'staff' || widget.session.profile?.isOwner == true);

  Future<void> _pickIcon() async {
    final url = await pickMedia(context, widget.session, square: true, title: 'صورة الوسام');
    if (url != null && url.isNotEmpty && mounted) setState(() => _iconUrl = url);
  }

  Future<void> _save() async {
    final id = idCtrl.text.trim().toLowerCase();
    if (!RegExp(r'^[a-z][a-z0-9_]{2,39}$').hasMatch(id)) {
      showMsg(context, 'المعرف بالإنجليزية الصغيرة والأرقام و _ (3 أحرف على الأقل)', error: true);
      return;
    }
    if (_kind == 'auto' && _metric.isEmpty) {
      showMsg(context, 'اختر معيار الحساب للشارة التلقائية', error: true);
      return;
    }
    if (nameCtrl.text.trim().isEmpty) {
      showMsg(context, 'اكتب اسم الشارة', error: true);
      return;
    }
    final levels = <Map<String, dynamic>>[];
    num last = -1;
    for (final l in _levels) {
      final name = l.name.text.trim();
      if (name.isEmpty) return showMsg(context, 'اكتب اسم كل مستوى', error: true);
      num at = levels.length;
      if (_kind == 'auto') {
        final v = readNumber(context, 'عدد مستوى «$name»', l.threshold.text);
        if (v == null) return;
        if (v <= last) return showMsg(context, 'عدد «$name» يجب أن يكون أكبر من المستوى الذي قبله', error: true);
        at = last = v;
      }
      levels.add({'name': name, 'threshold': at, 'color': l.color});
    }
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put('/api/admin/badges/$id', {
        'name': nameCtrl.text.trim(),
        'description': descCtrl.text.trim(),
        'kind': _kind,
        'metric': _kind == 'auto' ? _metric : '',
        'icon': _icon,
        'iconUrl': _iconUrl,
        'active': _active,
        'levels': levels,
      }),
      success: 'تم حفظ الشارة',
    );
    if (mounted) setState(() => _busy = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    if (_busy || !await confirm(context, 'حذف شارة «${nameCtrl.text}»؟', 'ستُسحب من كل من يحملها.', ok: 'حذف', danger: true) || !mounted) return;
    setState(() => _busy = true);
    final ok = await runAction(context, widget.session,
        () => widget.session.api.delete('/api/admin/badges/${idCtrl.text.trim()}'),
        success: 'تم حذف الشارة');
    if (mounted) setState(() => _busy = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final metrics = widget.meta['metrics'] is Map ? Map<String, dynamic>.from(widget.meta['metrics'] as Map) : const <String, dynamic>{};
    final canManage = _canManage;
    final canGrant = !_isNew && _canGrant;
    if (!canManage && !canGrant) {
      return Scaffold(appBar: AppBar(title: Text(nameCtrl.text)), body: const EmptyView('شارات فريق العمل يديرها المالك فقط', icon: Icons.lock_outline_rounded));
    }
    return DefaultTabController(
      length: (canManage ? 1 : 0) + (canGrant ? 1 : 0),
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isNew ? 'شارة جديدة' : canManage ? 'تعديل ${nameCtrl.text}' : 'منح «${nameCtrl.text}»'),
          bottom: canManage && canGrant ? const TabBar(tabs: [Tab(text: 'الإعدادات'), Tab(text: 'منح وسحب')]) : null,
          actions: [
            if (!_isNew && canManage && widget.session.can('badges.delete'))
              IconButton(tooltip: 'حذف الشارة', onPressed: _busy ? null : _delete, icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger)),
          ],
        ),
        body: TabBarView(
          children: [
            if (canManage) _settings(metrics),
            if (canGrant) _GrantTab(session: widget.session, badgeId: idCtrl.text, badgeName: nameCtrl.text, levels: [for (final l in _levels) l.name.text]),
          ],
        ),
        bottomNavigationBar: !canManage
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _save,
                    icon: const Icon(Icons.save_rounded),
                    label: Text(_busy ? 'جاري الحفظ...' : 'حفظ الشارة'),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _settings(Map<String, dynamic> metrics) {
    final topColor = _hex(_levels.isEmpty ? '' : _levels.last.color);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Center(child: _Medal(color: topColor, icon: _icon, iconUrl: _iconUrl, session: widget.session, size: 84)),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton.icon(
              onPressed: _busy ? null : _pickIcon,
              icon: const Icon(Icons.inventory_2_rounded),
              label: const Text('صورة الوسام'),
            ),
            if (_iconUrl.isNotEmpty)
              TextButton(onPressed: () => setState(() => _iconUrl = ''), child: const Text('استخدام أيقونة')),
          ],
        ),
        const Text('من المخازن أو رفع جديد (PNG بخلفية شفافة أفضل).',
            textAlign: TextAlign.center, style: TextStyle(color: AdminColors.muted, fontSize: 12)),
        if (_iconUrl.isEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              for (final e in _icons.entries)
                ChoiceChip(
                  label: Icon(e.value, size: 18),
                  selected: _icon == e.key,
                  onSelected: (_) => setState(() => _icon = e.key),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        TextField(
          controller: idCtrl,
          enabled: _isNew,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'المعرف (إنجليزي)', hintText: 'top_seller'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: nameCtrl,
          maxLength: 30,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'اسم الشارة'),
        ),
        TextField(controller: descCtrl, maxLength: 120, decoration: const InputDecoration(labelText: 'الوصف')),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('الشارة مفعّلة'),
          value: _active,
          onChanged: (v) => setState(() => _active = v),
        ),
        const SectionHeader('النوع'),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final e in _kindLabels.entries)
            if (e.key != 'staff' || widget.session.profile?.isOwner == true)
              ChoiceChip(label: Text(e.value), selected: _kind == e.key, onSelected: (_) => setState(() => _kind = e.key)),
        ]),
        if (_kind == 'auto') ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: metrics.containsKey(_metric) ? _metric : null,
            decoration: const InputDecoration(labelText: 'تُحسب حسب'),
            items: [for (final e in metrics.entries) DropdownMenuItem(value: e.key, child: Text('${e.value}'))],
            onChanged: (v) => setState(() => _metric = v ?? ''),
          ),
        ],
        SectionHeader(
          'المستويات',
          trailing: _levels.length < 6
              ? TextButton.icon(
                  onPressed: () => setState(() => _levels.add(_LevelRow('المستوى ${_levels.length + 1}', '', _palette[_levels.length % _palette.length]))),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('مستوى'),
                )
              : null,
        ),
        if (_kind == 'auto')
          const Text('كل مستوى يحتاج عدداً أكبر من الذي قبله.', style: TextStyle(color: AdminColors.muted, fontSize: 12)),
        for (var i = 0; i < _levels.length; i++)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                children: [
                  Row(
                    children: [
                      CircleAvatar(radius: 12, backgroundColor: _hex(_levels[i].color), child: Text('${i + 1}', style: const TextStyle(fontSize: 11, color: Colors.black))),
                      const SizedBox(width: 8),
                      Expanded(child: TextField(controller: _levels[i].name, decoration: const InputDecoration(labelText: 'اسم المستوى', isDense: true))),
                      if (_kind == 'auto') ...[
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 76,
                          child: TextField(
                            controller: _levels[i].threshold,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'العدد', isDense: true),
                          ),
                        ),
                      ],
                      if (_levels.length > 1)
                        IconButton(
                          tooltip: 'حذف المستوى',
                          onPressed: () => setState(() => _levels.removeAt(i).dispose()),
                          icon: const Icon(Icons.close_rounded, color: AdminColors.danger),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    children: [
                      for (final c in _palette)
                        Semantics(
                          button: true,
                          selected: _levels[i].color == c,
                          label: 'لون ${ltr(c)}',
                          child: InkResponse(
                            onTap: () => setState(() => _levels[i].color = c),
                            child: Container(
                              width: 28,
                              height: 28,
                              margin: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: _hex(c),
                                shape: BoxShape.circle,
                                border: Border.all(color: _levels[i].color == c ? Colors.white : Colors.transparent, width: 2.5),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// منح الشارة لمستخدم أو سحبها منه.
class _GrantTab extends StatefulWidget {
  final AdminSession session;
  final String badgeId;
  final String badgeName;
  final List<String> levels;
  const _GrantTab({required this.session, required this.badgeId, required this.badgeName, required this.levels});

  @override
  State<_GrantTab> createState() => _GrantTabState();
}

class _GrantTabState extends State<_GrantTab> {
  Map<String, dynamic>? _user;
  int _level = 0;
  bool _hidden = false;

  Future<void> _grant() async {
    final u = _user!;
    final level = widget.levels[_level];
    if (!await confirm(context, 'منح الشارة؟', 'تُمنح شارة «${widget.badgeName}» بمستوى «$level» إلى «${userName(u)}».', ok: 'منح') || !mounted) return;
    await runAction(context, widget.session,
        () => widget.session.api.post('/api/admin/badges/${widget.badgeId}/grant', {'userId': u['userId'], 'level': _level, 'hidden': _hidden}),
        success: 'مُنحت الشارة إلى ${userName(u)}');
  }

  Future<void> _revoke() async {
    final u = _user!;
    if (!await confirm(context, 'سحب الشارة؟', 'تُسحب شارة «${widget.badgeName}» من «${userName(u)}». الشارات التلقائية تعود حسب النشاط.', ok: 'سحب', danger: true) || !mounted) return;
    await runAction(context, widget.session,
        () => widget.session.api.delete('/api/admin/badges/${widget.badgeId}/grant/${Uri.encodeComponent('${u['userId']}')}'),
        success: 'سُحبت الشارة من ${userName(u)}');
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        UserPickerField(session: widget.session, onSelected: (u) => setState(() => _user = u)),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          isExpanded: true,
          initialValue: _level,
          decoration: const InputDecoration(labelText: 'المستوى'),
          items: [for (var i = 0; i < widget.levels.length; i++) DropdownMenuItem(value: i, child: Text(widget.levels[i], overflow: TextOverflow.ellipsis))],
          onChanged: (v) => setState(() => _level = v ?? 0),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('مخفية عن العامة'),
          value: _hidden,
          onChanged: (v) => setState(() => _hidden = v),
        ),
        const SizedBox(height: 8),
        ActionButton(label: 'منح الشارة', icon: Icons.military_tech_rounded, onPressed: _user == null ? null : _grant),
        const SizedBox(height: 8),
        ActionButton(label: 'سحب الشارة', icon: Icons.remove_circle_outline_rounded, outlined: true, danger: true, onPressed: _user == null ? null : _revoke),
      ],
    );
  }
}
