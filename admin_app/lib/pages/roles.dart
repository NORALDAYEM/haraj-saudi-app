import 'package:flutter/material.dart';

import '../control_kit.dart';
import '../session.dart';
import '../ui.dart';
import 'admins.dart' show PermissionGroupsEditor;

/// الأدوار المخصصة: مجموعة صلاحيات باسم واحد تُعطى لأكثر من مسؤول أو مشرف، وتعديلها يصلهم جميعاً.
class RolesPage extends StatelessWidget {
  final AdminSession session;
  const RolesPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    final owner = session.profile?.isOwner ?? false;
    return Loader(
      session: session,
      cacheKey: () => '/api/admin/roles',
      load: () => session.api.get('/api/admin/roles'),
      builder: (context, d, reload) {
        final roles = asMapList(d['roles']);
        Future<void> open([Map<String, dynamic>? role]) async {
          final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => RoleEditPage(session: session, role: role)));
          if (changed == true) reload();
        }

        return ListView(padding: const EdgeInsets.all(14), children: [
          Text(owner ? 'تعديل الدور يغيّر صلاحيات كل من يحمله فوراً.' : 'الأدوار يعدّلها المالك فقط، ويمكنك الاطلاع عليها.', style: const TextStyle(color: AdminColors.muted, height: 1.6)),
          const SizedBox(height: 10),
          if (owner) FilledButton.icon(onPressed: open, icon: const Icon(Icons.add_moderator_rounded), label: const Text('دور جديد')),
          const SizedBox(height: 8),
          if (roles.isEmpty) const EmptyView('لا توجد أدوار مخصصة بعد', icon: Icons.groups_2_rounded),
          for (final r in roles)
            Card(
              child: ListTile(
                leading: const Icon(Icons.badge_rounded),
                title: Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text('${(r['permissions'] as List? ?? const []).length} صلاحية • يحمله ${fmtNum(r['members'] ?? 0)}'),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => open(r),
              ),
            ),
        ]);
      },
    );
  }
}

class RoleEditPage extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic>? role;
  const RoleEditPage({super.key, required this.session, this.role});

  @override
  State<RoleEditPage> createState() => _RoleEditPageState();
}

class _RoleEditPageState extends State<RoleEditPage> {
  late final _name = TextEditingController(text: '${widget.role?['name'] ?? ''}');
  late final Set<String> _saved = {for (final p in (widget.role?['permissions'] as List? ?? const [])) '$p'};
  late final Set<String> _perms = {..._saved};
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _nameChanged => _name.text.trim() != '${widget.role?['name'] ?? ''}';
  int get _permChanges => _perms.difference(_saved).length + _saved.difference(_perms).length;
  int get _count => (_nameChanged ? 1 : 0) + _permChanges;

  void _discard() => setState(() {
        _name.text = '${widget.role?['name'] ?? ''}';
        _perms
          ..clear()
          ..addAll(_saved);
      });

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.length < 2) return showMsg(context, 'اكتب اسم الدور (حرفان على الأقل)', error: true);
    if (_perms.isEmpty) return showMsg(context, 'اختر صلاحية واحدة على الأقل', error: true);
    final r = widget.role;
    final members = (r?['members'] as num?)?.toInt() ?? 0;
    if (members > 0 && _permChanges > 0 && !await confirm(context, 'تعديل صلاحيات الدور', 'يحمل هذا الدور $members، وستتغير صلاحياتهم فوراً. متابعة؟', ok: 'حفظ')) return;
    if (!mounted) return;
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      widget.session,
      () => r == null
          ? widget.session.api.post('/api/admin/roles', {'name': name, 'permissions': _perms.toList()})
          : widget.session.api.patch('/api/admin/roles/${Uri.encodeComponent('${r['id']}')}', {if (_nameChanged) 'name': name, if (_permChanges > 0) 'permissions': _perms.toList()}),
      success: 'تم حفظ الدور',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final r = widget.role!;
    if (!await confirm(context, 'حذف الدور', 'حذف دور «${r['name']}» نهائياً؟', ok: 'حذف', danger: true) || !mounted) return;
    final ok = await runAction(context, widget.session, () => widget.session.api.delete('/api/admin/roles/${Uri.encodeComponent('${r['id']}')}'), success: 'تم حذف الدور');
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.role;
    final owner = widget.session.profile?.isOwner ?? false;
    final members = (r?['members'] as num?)?.toInt() ?? 0;
    return UnsavedScope(
      count: _count,
      onDiscard: _discard,
      child: Scaffold(
        appBar: AppBar(title: Text(r == null ? 'دور جديد' : 'دور: ${r['name']}')),
        bottomNavigationBar: owner ? SaveBar(count: _count, busy: _busy, onDiscard: _discard, onSave: _save) : null,
        body: AbsorbPointer(
          absorbing: _busy,
          child: ListView(padding: const EdgeInsets.all(14), children: [
            TextField(controller: _name, enabled: owner, maxLength: 40, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'اسم الدور', hintText: 'مثال: مشرف الإعلانات')),
            if (r != null) Text('يحمله $members من المسؤولين والمشرفين', style: const TextStyle(color: AdminColors.muted)),
            const SectionHeader('الصلاحيات'),
            if (owner)
              PermissionGroupsEditor(labels: PermissionCatalog.labels, selected: _perms, onChanged: () => setState(() {}))
            else
              Wrap(spacing: 6, runSpacing: 6, children: [for (final p in _saved) Pill(PermissionCatalog.labels[p] ?? p)]),
            if (owner && r != null) ...[
              const SizedBox(height: 16),
              ActionButton(label: 'حذف الدور', icon: Icons.delete_outline_rounded, outlined: true, danger: true, onPressed: members > 0 ? null : _delete),
              if (members > 0) const Text('انقل حامليه لدور آخر قبل الحذف.', style: TextStyle(color: AdminColors.muted, fontSize: 12)),
            ],
          ]),
        ),
      ),
    );
  }
}
