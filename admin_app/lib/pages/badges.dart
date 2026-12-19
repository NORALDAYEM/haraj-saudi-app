import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../session.dart';
import '../ui.dart';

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
            PositionedDirectional(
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
                child: Image.network(iconUrl, fit: BoxFit.contain,
                    errorBuilder: (context, error, stack) => Icon(_icons[icon] ?? Icons.military_tech_rounded, color: Colors.white)),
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

  Future<void> _uploadIcon() async {
    try {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 512, maxHeight: 512, imageQuality: 90);
      if (f == null) return;
      final bytes = await f.readAsBytes();
      final type = bytes.length > 3 && bytes[0] == 0x89
          ? 'image/png'
          : bytes.length > 11 && bytes[8] == 0x57
              ? 'image/webp'
              : 'image/jpeg';
      setState(() => _busy = true);
      final data = await widget.session.guard(() => widget.session.api.postBytes('/api/admin/uploads', bytes, type));
      setState(() => _iconUrl = data['url']?.toString() ?? '');
    } catch (e) {
      if (mounted) showMsg(context, adminError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
        'levels': [
          for (final l in _levels)
            {'name': l.name.text.trim(), 'threshold': int.tryParse(l.threshold.text.trim()) ?? 0, 'color': l.color},
        ],
      }),
      success: 'تم حفظ الشارة',
    );
    if (mounted) setState(() => _busy = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('حذف شارة «${nameCtrl.text}»؟'),
        content: const Text('ستُسحب من كل من يحملها.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AdminColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final ok = await runAction(context, widget.session,
        () => widget.session.api.delete('/api/admin/badges/${idCtrl.text.trim()}'),
        success: 'تم حذف الشارة');
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final metrics = widget.meta['metrics'] is Map ? Map<String, dynamic>.from(widget.meta['metrics'] as Map) : const <String, dynamic>{};
    return DefaultTabController(
      length: _isNew ? 1 : 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isNew ? 'شارة جديدة' : 'تعديل ${nameCtrl.text}'),
          bottom: _isNew ? null : const TabBar(tabs: [Tab(text: 'الإعدادات'), Tab(text: 'منح وسحب')]),
          actions: [
            if (!_isNew)
              IconButton(onPressed: _busy ? null : _delete, icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger)),
          ],
        ),
        body: TabBarView(
          children: [
            _settings(metrics),
            if (!_isNew) _GrantTab(session: widget.session, badgeId: idCtrl.text, levels: [for (final l in _levels) l.name.text]),
          ],
        ),
        bottomNavigationBar: SafeArea(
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
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton.icon(
              onPressed: _busy ? null : _uploadIcon,
              icon: const Icon(Icons.upload_rounded),
              label: const Text('رفع صورة الوسام'),
            ),
            if (_iconUrl.isNotEmpty)
              TextButton(onPressed: () => setState(() => _iconUrl = ''), child: const Text('استخدام أيقونة')),
          ],
        ),
        const Text('الصورة تُحفظ على السيرفر نفسه (PNG بخلفية شفافة أفضل).',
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
        SegmentedButton<String>(
          segments: [for (final e in _kindLabels.entries) ButtonSegment(value: e.key, label: Text(e.value, style: const TextStyle(fontSize: 12)))],
          selected: {_kind},
          onSelectionChanged: (v) => setState(() => _kind = v.first),
        ),
        if (_kind == 'auto') ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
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
                          width: 90,
                          child: TextField(
                            controller: _levels[i].threshold,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'العدد', isDense: true),
                          ),
                        ),
                      ],
                      if (_levels.length > 1)
                        IconButton(
                          onPressed: () => setState(() => _levels.removeAt(i).dispose()),
                          icon: const Icon(Icons.close_rounded, color: AdminColors.danger),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final c in _palette)
                        GestureDetector(
                          onTap: () => setState(() => _levels[i].color = c),
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: _hex(c),
                              shape: BoxShape.circle,
                              border: Border.all(color: _levels[i].color == c ? Colors.white : Colors.transparent, width: 2.5),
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

/// منح الشارة لمستخدم (بالبحث برقم الجوال أو الاسم) أو سحبها.
class _GrantTab extends StatefulWidget {
  final AdminSession session;
  final String badgeId;
  final List<String> levels;
  const _GrantTab({required this.session, required this.badgeId, required this.levels});

  @override
  State<_GrantTab> createState() => _GrantTabState();
}

class _GrantTabState extends State<_GrantTab> {
  final _q = TextEditingController();
  List<Map<String, dynamic>> _users = const [];
  bool _searching = false;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _q.text.trim();
    if (q.isEmpty) return;
    setState(() => _searching = true);
    try {
      final d = await widget.session.guard(() => widget.session.api.get('/api/admin/users?limit=30&q=${Uri.encodeQueryComponent(q)}'));
      setState(() => _users = asMapList(d['users']));
    } catch (e) {
      if (mounted) showMsg(context, adminError(e), error: true);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _grant(Map<String, dynamic> u) async {
    var level = 0;
    var hidden = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('منح الشارة لـ ${u['name'] ?? u['phone']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                initialValue: level,
                decoration: const InputDecoration(labelText: 'المستوى'),
                items: [for (var i = 0; i < widget.levels.length; i++) DropdownMenuItem(value: i, child: Text(widget.levels[i]))],
                onChanged: (v) => set(() => level = v ?? 0),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('مخفية عن العامة'),
                value: hidden,
                onChanged: (v) => set(() => hidden = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('منح')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await runAction(context, widget.session,
        () => widget.session.api.post('/api/admin/badges/${widget.badgeId}/grant', {'userId': u['userId'], 'level': level, 'hidden': hidden}),
        success: 'تم منح الشارة');
  }

  Future<void> _revoke(Map<String, dynamic> u) async {
    await runAction(context, widget.session,
        () => widget.session.api.delete('/api/admin/badges/${widget.badgeId}/grant/${u['userId']}'),
        success: 'تم سحب الشارة (الشارات التلقائية تعود حسب النشاط)');
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _q,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(),
          decoration: InputDecoration(
            labelText: 'ابحث برقم الجوال أو الاسم',
            suffixIcon: IconButton(onPressed: _searching ? null : _search, icon: const Icon(Icons.search_rounded)),
          ),
        ),
        const SizedBox(height: 10),
        for (final u in _users)
          Card(
            child: ListTile(
              title: Text('${u['name'] ?? ''}'),
              subtitle: Text('${u['phone']}', textDirection: TextDirection.ltr, textAlign: TextAlign.right),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(tooltip: 'منح', onPressed: () => _grant(u), icon: const Icon(Icons.military_tech_rounded, color: AdminColors.gold)),
                  IconButton(tooltip: 'سحب', onPressed: () => _revoke(u), icon: const Icon(Icons.remove_circle_outline_rounded, color: AdminColors.danger)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
