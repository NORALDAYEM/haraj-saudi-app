import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../ui.dart';
import 'dashboard.dart';
import 'users.dart' show ModeratorEditPage;

const _roleLabels = {
  'owner': 'المالك',
  'manager': 'مدير',
  'support': 'دعم فني',
  'finance': 'مالية',
  'content': 'محتوى وتسويق',
  'custom': 'مخصص',
};

// ─────────────────────── المسؤولون والصلاحيات ───────────────────────

class AdminsPage extends StatelessWidget {
  final AdminSession session;
  const AdminsPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/admins'),
      builder: (context, d, reload) {
        final admins = asMapList(d['admins']);
        final catalog = asMap(d['permissionCatalog']).map((k, v) => MapEntry(k, v.toString()));
        final perms = catalog.isEmpty ? kPermissionLabels : catalog;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FilledButton.icon(
              onPressed: () async {
                final changed = await showModalBottomSheet<bool>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  backgroundColor: AdminColors.surface,
                  builder: (_) => _AdminEditor(session: session, permissions: perms),
                );
                if (changed == true) reload();
              },
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('إضافة مسؤول'),
            ),
            const SizedBox(height: 8),
            // مشرف من المستخدمين: يدخل بنفس حسابه في تطبيق المستخدمين.
            OutlinedButton.icon(
              onPressed: () async {
                final changed = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => _PickModeratorPage(session: session)),
                );
                if (changed == true) reload();
              },
              icon: const Icon(Icons.shield_rounded, color: AdminColors.gold),
              label: const Text('ترقية مستخدم لمشرف (بحث بالرقم أو الاسم)'),
            ),
            const SizedBox(height: 8),
            for (final a in admins)
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: (a['active'] == false ? AdminColors.muted : AdminColors.primary)
                        .withValues(alpha: 0.2),
                    child: Icon(a['role'] == 'owner' ? Icons.workspace_premium_rounded : Icons.shield_outlined,
                        color: a['role'] == 'owner' ? AdminColors.gold : AdminColors.primary),
                  ),
                  title: Row(
                    children: [
                      Flexible(child: Text(a['username']?.toString() ?? '')),
                      const SizedBox(width: 6),
                      Pill(_roleLabels[a['role']] ?? '${a['role']}',
                          color: a['role'] == 'owner' ? AdminColors.gold : AdminColors.info),
                      if (a['active'] == false) ...[
                        const SizedBox(width: 4),
                        const Pill('معطّل', color: AdminColors.danger),
                      ],
                    ],
                  ),
                  subtitle: Text(
                      '${(a['permissions'] as List? ?? const []).length} صلاحية • آخر دخول: ${fmtDate(a['lastLoginAt'])}'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () async {
                    final changed = await showModalBottomSheet<bool>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      backgroundColor: AdminColors.surface,
                      builder: (_) => _AdminEditor(session: session, permissions: perms, existing: a),
                    );
                    if (changed == true) reload();
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

class _AdminEditor extends StatefulWidget {
  final AdminSession session;
  final Map<String, String> permissions;
  final Map<String, dynamic>? existing;
  const _AdminEditor({required this.session, required this.permissions, this.existing});

  @override
  State<_AdminEditor> createState() => _AdminEditorState();
}

class _AdminEditorState extends State<_AdminEditor> {
  late final bool _isNew = widget.existing == null;
  late final userCtrl = TextEditingController(text: widget.existing?['username']?.toString() ?? '');
  final passCtrl = TextEditingController();
  late String _role = widget.existing?['role']?.toString() ?? 'support';
  late final Set<String> _perms = {
    ...((widget.existing?['permissions'] as List?) ?? const []).map((e) => e.toString()),
  };
  late bool _active = widget.existing?['active'] != false;
  bool _saving = false;

  @override
  void dispose() {
    userCtrl.dispose();
    passCtrl.dispose();
    super.dispose();
  }

  bool get _isSelf =>
      !_isNew &&
      (widget.existing?['username']?.toString().toLowerCase() ?? '') ==
          (widget.session.profile?.username.toLowerCase() ?? '');

  Future<void> _save() async {
    final s = widget.session;
    final username = userCtrl.text.trim();
    final password = passCtrl.text;
    if (_isNew && (username.length < 3 || password.length < 6)) {
      showMsg(context, 'اسم المستخدم 3 أحرف على الأقل، وكلمة المرور 6 خانات على الأقل', error: true);
      return;
    }
    if (!_isNew && password.isNotEmpty && password.length < 6) {
      showMsg(context, 'كلمة المرور 6 خانات على الأقل', error: true);
      return;
    }
    setState(() => _saving = true);
    final ok = await runAction(context, s, () async {
      if (_isNew) {
        await s.api.post('/api/admin/admins', {
          'username': username,
          'password': password,
          'role': _role,
          'permissions': _perms.toList(),
        });
      } else {
        await s.api.patch('/api/admin/admins/${Uri.encodeComponent(widget.existing!['username'].toString())}', {
          'role': _role,
          if (_role == 'custom') 'permissions': _perms.toList(),
          if (!_isSelf) 'active': _active,
          if (password.isNotEmpty) 'password': password,
        });
      }
    }, success: _isNew ? 'تمت إضافة المسؤول' : 'تم حفظ التعديلات');
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final name = widget.existing!['username'].toString();
    if (!await confirm(context, 'حذف المسؤول', 'حذف حساب «$name» نهائياً؟', ok: 'حذف', danger: true)) return;
    if (!mounted) return;
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.delete('/api/admin/admins/${Uri.encodeComponent(name)}'),
      success: 'تم حذف المسؤول',
    );
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final canOwner = widget.session.profile?.isOwner ?? false;
    final roles = _roleLabels.keys.where((r) => r != 'owner' || canOwner).toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 16, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_isNew ? 'إضافة مسؤول' : 'تعديل ${widget.existing!['username']}',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            if (_isNew) ...[
              TextField(
                controller: userCtrl,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'اسم المستخدم'),
              ),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: passCtrl,
              obscureText: true,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: _isNew ? 'كلمة المرور' : 'كلمة مرور جديدة (اتركها فارغة لعدم التغيير)',
              ),
            ),
            const SectionHeader('الدور'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in roles)
                  ChoiceChip(
                    label: Text(_roleLabels[r]!),
                    selected: _role == r,
                    onSelected: (_) => setState(() => _role = r),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _role == 'custom'
                  ? 'اختر الصلاحيات بدقة من القائمة:'
                  : 'صلاحيات هذا الدور محددة تلقائياً. اختر «مخصص» لتحديدها بنفسك.',
              style: const TextStyle(color: AdminColors.muted, fontSize: 12.5),
            ),
            if (_role == 'custom')
              PermissionGroupsEditor(
                labels: widget.permissions,
                selected: _perms,
                onChanged: () => setState(() {}),
              ),
            if (!_isNew && !_isSelf)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('الحساب مفعّل'),
                subtitle: const Text('التعطيل يُخرجه من التطبيق فوراً'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.save_rounded),
              label: Text(_saving ? 'جاري الحفظ...' : 'حفظ'),
            ),
            if (!_isNew && !_isSelf) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _delete,
                icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger),
                label: const Text('حذف الحساب', style: TextStyle(color: AdminColors.danger)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────── سجل العمليات ───────────────────────────

class AuditPage extends StatelessWidget {
  final AdminSession session;
  const AuditPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/audit'),
      builder: (context, d, reload) {
        final list = asMapList(d['entries']);
        if (list.isEmpty) return const EmptyView('لا توجد عمليات مسجلة', icon: Icons.history_rounded);
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          itemBuilder: (_, i) {
            final e = list[i];
            final details = e['details'];
            return Card(
              child: ListTile(
                leading: const Icon(Icons.history_rounded),
                title: Text(auditLabel(e['action']?.toString() ?? '')),
                subtitle: Text(
                  '${e['by']} • ${fmtDate(e['at'])}${details is Map && details.isNotEmpty ? '\n${details.entries.map((x) => '${x.key}: ${x.value}').join('، ')}' : ''}',
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            );
          },
        );
      },
    );
  }
}

// ─────────────────────────────── حسابي ───────────────────────────────

class AccountPage extends StatefulWidget {
  final AdminSession session;
  const AccountPage({super.key, required this.session});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final currentCtrl = TextEditingController();
  final nextCtrl = TextEditingController();
  final confirmCtrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    currentCtrl.dispose();
    nextCtrl.dispose();
    confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _change() async {
    if (nextCtrl.text.length < 6) {
      showMsg(context, 'كلمة المرور الجديدة 6 خانات على الأقل', error: true);
      return;
    }
    if (nextCtrl.text != confirmCtrl.text) {
      showMsg(context, 'تأكيد كلمة المرور غير مطابق', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.session.changePassword(currentCtrl.text, nextCtrl.text);
      currentCtrl.clear();
      nextCtrl.clear();
      confirmCtrl.clear();
      if (mounted) showMsg(context, 'تم تغيير كلمة المرور. أُخرجت الجلسات القديمة من الأجهزة الأخرى.');
    } catch (e) {
      if (mounted) showMsg(context, adminError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final p = s.profile;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: AdminColors.primary,
              child: Icon(Icons.person_rounded, color: Colors.white),
            ),
            title: Text(p?.username ?? ''),
            subtitle: Text('${p?.roleLabel ?? ''} • ${s.api.baseUrl}'),
          ),
        ),
        const SectionHeader('صلاحياتي'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final e in kPermissionLabels.entries)
              if (s.can(e.key)) Pill(e.value),
          ],
        ),
        const SectionHeader('تغيير كلمة المرور'),
        TextField(
          controller: currentCtrl,
          obscureText: true,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'كلمة المرور الحالية'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: nextCtrl,
          obscureText: true,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: confirmCtrl,
          obscureText: true,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور الجديدة'),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _saving ? null : _change,
          icon: const Icon(Icons.key_rounded),
          label: Text(_saving ? 'جاري الحفظ...' : 'تغيير كلمة المرور'),
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: () async {
            if (await confirm(context, 'تسجيل الخروج', 'الخروج من تطبيق الإدارة؟', ok: 'خروج')) {
              await s.logout();
            }
          },
          icon: const Icon(Icons.logout_rounded, color: AdminColors.danger),
          label: const Text('تسجيل الخروج', style: TextStyle(color: AdminColors.danger)),
        ),
      ],
    );
  }
}


/// اختيار المستخدم بالبحث التلقائي ثم ضبط صلاحيات الإشراف له.
class _PickModeratorPage extends StatelessWidget {
  final AdminSession session;
  const _PickModeratorPage({required this.session});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ترقية مستخدم لمشرف')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('اكتب بداية رقم الجوال (مثل 055) أو جزءاً من الاسم، ثم اختر المستخدم.',
              style: TextStyle(color: AdminColors.muted)),
          const SizedBox(height: 10),
          UserPickerField(
            session: session,
            label: 'المستخدم',
            onSelected: (u) async {
              if (u == null) return;
              final changed = await Navigator.push<bool>(
                context,
                MaterialPageRoute(builder: (_) => ModeratorEditPage(session: session, user: u)),
              );
              if (changed == true && context.mounted) Navigator.pop(context, true);
            },
          ),
        ],
      ),
    );
  }
}


/// محرر صلاحيات مجمّع: كل مجموعة قابلة للطي مع «تحديد الكل»، وعدد المحدد منها.
class PermissionGroupsEditor extends StatelessWidget {
  final Map<String, String> labels;
  final Set<String> selected;
  final VoidCallback onChanged;
  final Set<String> allowed;
  const PermissionGroupsEditor({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.allowed = const {},
  });

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<String>>{};
    final placed = <String>{};
    for (final g in kPermissionGroups.entries) {
      final keys = g.value.where((k) => labels.containsKey(k) && (allowed.isEmpty || allowed.contains(k))).toList();
      if (keys.isNotEmpty) groups[g.key] = keys;
      placed.addAll(g.value);
    }
    final rest = labels.keys.where((k) => !placed.contains(k) && (allowed.isEmpty || allowed.contains(k))).toList();
    if (rest.isNotEmpty) groups['أخرى'] = rest;
    return Column(
      children: [
        for (final g in groups.entries)
          Card(
            child: ExpansionTile(
              initiallyExpanded: g.value.any(selected.contains),
              title: Text(g.key, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('${g.value.where(selected.contains).length} من ${g.value.length}',
                  style: const TextStyle(fontSize: 12, color: AdminColors.muted)),
              leading: Checkbox(
                tristate: true,
                value: g.value.every(selected.contains)
                    ? true
                    : g.value.any(selected.contains)
                        ? null
                        : false,
                onChanged: (_) {
                  if (g.value.every(selected.contains)) {
                    selected.removeAll(g.value);
                  } else {
                    selected.addAll(g.value);
                  }
                  onChanged();
                },
              ),
              children: [
                for (final k in g.value)
                  CheckboxListTile(
                    dense: true,
                    value: selected.contains(k),
                    title: Text(labels[k] ?? k),
                    subtitle: Text(k, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 10.5, color: AdminColors.muted)),
                    onChanged: (v) {
                      v == true ? selected.add(k) : selected.remove(k);
                      onChanged();
                    },
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
