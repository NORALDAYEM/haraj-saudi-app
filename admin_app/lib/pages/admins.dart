import 'package:flutter/material.dart';

import '../api.dart';
import '../control_kit.dart';
import '../session.dart';
import '../ui.dart';
import '../flag.dart';
import 'access_fields.dart';
import 'country_rules.dart' show pickCountries;
import 'dashboard.dart';
import 'storage.dart' show uploadMyAvatar;
import 'users.dart' show ModeratorEditPage;

const _roleLabels = {
  'owner': 'المالك',
  'country': 'مدير دولة',
  'manager': 'مدير',
  'support': 'دعم فني',
  'supportOrders': 'دعم الطلبات',
  'supportListings': 'دعم الإعلانات',
  'finance': 'مالية',
  'content': 'محتوى وتسويق',
  'custom': 'مخصص',
};

/// الأدوار المخصصة لاختيارها في محرر الحساب (قائمة فارغة إن تعذر تحميلها).
Future<List<Map<String, dynamic>>> loadRoles(AdminSession s) async {
  try {
    return asMapList((await s.api.get('/api/admin/roles'))['roles']);
  } catch (_) {
    return const [];
  }
}

/// ما يستطيع هذا المسؤول منحه: المالك كل شيء، وغيره ما يملكه فقط عدا إدارة المسؤولين.
Set<String> grantablePermissions(AdminSession s) {
  final p = s.profile;
  if (p == null || p.isOwner) return const {};
  final mine = {...p.permissions};
  // ترقية المشرفين يمنحها من يدير المسؤولين فقط.
  if (!mine.remove('admins.manage')) mine.remove('moderators.manage');
  return mine;
}

// ─────────────────────── المسؤولون والصلاحيات ───────────────────────

class AdminsPage extends StatelessWidget {
  final AdminSession session;
  const AdminsPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () async {
        final d = await session.api.get('/api/admin/admins');
        return {...d, 'roles': await loadRoles(session)};
      },
      builder: (context, d, reload) {
        final admins = asMapList(d['admins']);
        final roles = asMapList(d['roles']);
        final roleNames = {for (final r in roles) '${r['id']}': '${r['name']}'};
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
                  builder: (_) => _AdminEditor(session: session, permissions: perms, roles: roles),
                );
                if (changed == true) reload();
              },
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('إضافة مسؤول'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('add-country-admin'),
              onPressed: () async {
                if (await openCountryAdmin(context, session)) reload();
              },
              icon: const Icon(Icons.flag_rounded),
              label: const Text('إضافة مدير دولة'),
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
                      Pill(roleNames['${a['roleId']}'] ?? _roleLabels[a['role']] ?? 'مخصص',
                          color: a['role'] == 'owner' ? AdminColors.gold : AdminColors.info),
                      if (a['active'] == false) ...[
                        const SizedBox(width: 4),
                        const Pill('معطّل', color: AdminColors.danger),
                      ],
                    ],
                  ),
                  subtitle: Text(
                      '${(a['permissions'] as List? ?? const []).length} صلاحية • آخر دخول: ${fmtDate(a['lastLoginAt'])}${a['accessExpiresAt'] == null ? '' : '\nتنتهي صلاحيته ${fmtRiyadh(a['accessExpiresAt'])}'}'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () async {
                    final changed = await showModalBottomSheet<bool>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      backgroundColor: AdminColors.surface,
                      builder: (_) => _AdminEditor(session: session, permissions: perms, roles: roles, existing: a),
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

/// نافذة إضافة حساب محصور بدولة أو أكثر: بكل صلاحياتها، أو بصلاحيات محددة منها.
Future<bool> openCountryAdmin(BuildContext context, AdminSession session, {List<String> countries = const []}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AdminColors.surface,
      builder: (_) => _AdminEditor(session: session, permissions: PermissionCatalog.labels, roles: const [], countries: countries),
    ) ==
    true;

class _AdminEditor extends StatefulWidget {
  final AdminSession session;
  final Map<String, String> permissions;
  final List<Map<String, dynamic>> roles;
  final Map<String, dynamic>? existing;
  /// غير فارغ المرجع: إضافة مدير دولة، ومعه الدول المختارة مسبقاً.
  final List<String>? countries;
  const _AdminEditor({required this.session, required this.permissions, required this.roles, this.existing, this.countries});

  @override
  State<_AdminEditor> createState() => _AdminEditorState();
}

class _AdminEditorState extends State<_AdminEditor> {
  late final bool _isNew = widget.existing == null;
  late final userCtrl = TextEditingController(text: widget.existing?['username']?.toString() ?? '');
  final passCtrl = TextEditingController();
  late final bool _forCountry = widget.countries != null;
  late String _role = widget.existing?['role']?.toString() ?? (_forCountry ? 'country' : 'support');
  late final Set<String> _perms = {
    ...((widget.existing?['permissions'] as List?) ?? const []).map((e) => e.toString()),
  };
  late bool _active = widget.existing?['active'] != false;
  bool _saving = false;

  /// الدور المخصص المختار (فارغ = دور ثابت أو صلاحيات يدوية).
  late String _roleId = '${widget.existing?['roleId'] ?? ''}';
  late final AccessLimits _limits = AccessLimits.from(widget.existing ?? const {})..countries = widget.countries == null ? [for (final c in asMap(widget.existing?['limits'])['countries'] as List? ?? const []) '$c'] : [...widget.countries!];

  @override
  void dispose() {
    _limits.dispose();
    userCtrl.dispose();
    passCtrl.dispose();
    super.dispose();
  }

  bool get _isSelf =>
      !_isNew &&
      (widget.existing?['username']?.toString().toLowerCase() ?? '') ==
          (widget.session.profile?.username.toLowerCase() ?? '');

  /// ما يُمنح: صلاحيات المسؤول الحالي، ولمن حُصر بدول ما يعمل على دولة واحدة فقط.
  Set<String> get _allowed {
    final mine = grantablePermissions(widget.session);
    final works = {...PermissionCatalog.scoped, ...PermissionCatalog.env};
    if (_limits.countries.isEmpty || works.isEmpty) return mine;
    return mine.isEmpty ? works : works.intersection(mine);
  }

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
    final owner = _role == 'owner' && _roleId.isEmpty;
    if (_limits.countries.isEmpty && (_forCountry || (_role == 'country' && _roleId.isEmpty))) return showMsg(context, 'اختر الدولة التي يديرها هذا الحساب', error: true);
    if (!owner && _limits.error != null) return showMsg(context, _limits.error!, error: true);
    if (_roleId.isEmpty && _role == 'custom' && _perms.isEmpty) return showMsg(context, 'اختر صلاحية واحدة على الأقل', error: true);
    final oldRoleId = '${widget.existing?['roleId'] ?? ''}';
    final oldPerms = {for (final p in (widget.existing?['permissions'] as List? ?? const [])) '$p'};
    final manual = _roleId.isEmpty && _role == 'custom';
    final permsChanged = manual && (oldRoleId.isNotEmpty || _role != widget.existing?['role'] || oldPerms.length != _perms.length || !oldPerms.containsAll(_perms));
    // المتغير فقط: لا نعيد إرسال ما لم يلمسه المستخدم.
    final patch = <String, dynamic>{
      if (_roleId.isNotEmpty && _roleId != oldRoleId) 'roleId': _roleId,
      if (_roleId.isEmpty && oldRoleId.isNotEmpty) 'roleId': null,
      if (_roleId.isEmpty && (_role != widget.existing?['role'] || oldRoleId.isNotEmpty)) 'role': _role,
      if (permsChanged) 'permissions': _perms.toList(),
      if (!owner) ..._limits.body(),
      if (!_isSelf && _active != (widget.existing?['active'] != false)) 'active': _active,
      if (password.isNotEmpty) 'password': password,
    };
    if (!_isNew && patch.isEmpty) return Navigator.pop(context, false);
    setState(() => _saving = true);
    final ok = await runAction(context, s, () async {
      if (_isNew) {
        await s.api.post('/api/admin/admins', {
          'username': username,
          'password': password,
          if (_roleId.isNotEmpty) 'roleId': _roleId else ...{'role': _role, 'permissions': _perms.toList()},
          if (!owner) ..._limits.body(),
        });
      } else {
        await s.api.patch('/api/admin/admins/${Uri.encodeComponent(widget.existing!['username'].toString())}', patch);
      }
    }, success: _isNew ? 'تمت إضافة المسؤول' : 'تم حفظ التعديلات');
    if (mounted) setState(() => _saving = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  List<Widget> _permsEditor() => [if (_roleId.isEmpty && _role == 'custom') PermissionGroupsEditor(
                key: ValueKey('perms-${_limits.countries.isEmpty}'),
                labels: widget.permissions,
                selected: _perms,
                allowed: _allowed,
                onChanged: () => setState(() {}),
              ),];

  Future<void> _revoke() async {
    final name = widget.existing!['username'].toString();
    if (!await confirm(context, 'إنهاء الجلسات', 'سيخرج «$name» من كل أجهزته ويحتاج لتسجيل الدخول من جديد.', ok: 'إنهاء الجلسات', danger: true)) return;
    if (!mounted) return;
    await runAction(context, widget.session, () => widget.session.api.post('/api/admin/admins/${Uri.encodeComponent(name)}/sessions/revoke'), success: 'أُنهيت كل جلسات «$name»');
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
            Text(_forCountry ? 'إضافة مدير دولة' : _isNew ? 'إضافة مسؤول' : 'تعديل ${widget.existing!['username']}',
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
            if (_forCountry) ...[
              const SectionHeader('الدولة'),
              ListTile(
                key: const ValueKey('admin-country'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.public_rounded),
                title: Text(_limits.countries.isEmpty ? 'اختر الدولة أو أكثر من دولة' : 'يدير ${_limits.countries.length == 1 ? 'هذه الدولة وحدها' : 'هذه الدول وحدها'}'),
                subtitle: _limits.countries.isEmpty ? null : Wrap(spacing: 8, runSpacing: 4, children: [for (final c in _limits.countries) FlagImage(c, size: 18)]),
                trailing: const Icon(Icons.edit_location_alt_rounded),
                onTap: () async {
                  final r = await pickCountries(context, widget.session, _limits.countries);
                  if (r != null && mounted) setState(() => _limits.countries = r);
                },
              ),
            ],
            SectionHeader(_forCountry ? 'الصلاحيات' : 'الدور'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in _forCountry ? const ['country', 'custom'] : roles)
                  ChoiceChip(
                    label: Text(_forCountry ? (r == 'country' ? 'كل الصلاحيات' : 'صلاحيات محددة') : _roleLabels[r]!),
                    selected: _roleId.isEmpty && _role == r,
                    onSelected: (_) => setState(() {
                      _role = r;
                      _roleId = '';
                    }),
                  ),
                for (final r in widget.roles)
                  ChoiceChip(
                    avatar: const Icon(Icons.badge_rounded, size: 16),
                    label: Text('${r['name']}'),
                    selected: _roleId == '${r['id']}',
                    onSelected: (_) => setState(() => _roleId = '${r['id']}'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _roleId.isNotEmpty
                  ? 'صلاحياته من الدور المختار، وتتغير تلقائياً عند تعديل الدور من صفحة «الأدوار».'
                  : _role == 'custom'
                  ? 'اختر الصلاحيات بدقة من القائمة:'
                  : _role == 'country'
                  ? 'يفتح لوحة الإدارة بكل صلاحيات دولته: مستخدموها وإعلاناتها وطلباتها ومدفوعاتها، وتصميم تطبيقها وأقسامه ونصوصه وأسعاره. لا يصل إلى دولة أخرى، ولا إلى المفاتيح والنسخ الاحتياطي والإصدارات وحسابات الإدارة.'
                  : 'صلاحيات هذا الدور محددة تلقائياً. اختر «مخصص» لتحديدها بنفسك.',
              style: const TextStyle(color: AdminColors.muted, fontSize: 12.5),
            ),
            if (_forCountry) ..._permsEditor(),
            // الدول أولاً: تُعرض بعدها الصلاحيات التي تعمل لمن حُصر بدول.
            if (_roleId.isNotEmpty || _role != 'owner') AccessLimitsFields(
              pickCountry: !_forCountry,
              session: widget.session, value: _limits, onChanged: () => setState(() {})),
            if (!_forCountry) ..._permsEditor(),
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
              ActionButton(label: 'إنهاء كل جلساته', icon: Icons.phonelink_erase_rounded, outlined: true, onPressed: _revoke),
              const SizedBox(height: 8),
              ActionButton(label: 'حذف الحساب', icon: Icons.delete_outline_rounded, outlined: true, danger: true, onPressed: _delete),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────── سجل العمليات ───────────────────────────

const _auditCats = <String, (String, IconData, Color)>{
  '': ('الكل', Icons.all_inclusive_rounded, AdminColors.ink),
  'users': ('المستخدمون', Icons.people_alt_rounded, Color(0xFF3B82F6)),
  'market': ('السوق', Icons.storefront_rounded, Color(0xFFF59E0B)),
  'money': ('المال', Icons.payments_rounded, Color(0xFF22C55E)),
  'content': ('المحتوى والمخازن', Icons.palette_rounded, Color(0xFFF97316)),
  'app': ('التحكم بالتطبيق', Icons.tune_rounded, Color(0xFFEC4899)),
  'security': ('الأمان', Icons.lock_rounded, Color(0xFFEF4444)),
  'other': ('أخرى', Icons.more_horiz_rounded, AdminColors.muted),
};

/// سجل العمليات: مرتب بالأيام، مع تصفية بالفئة والمسؤول والتاريخ والبحث، وتفاصيل منسقة.
class AuditPage extends StatefulWidget {
  final AdminSession session;
  const AuditPage({super.key, required this.session});

  @override
  State<AuditPage> createState() => _AuditPageState();
}

class _AuditPageState extends State<AuditPage> {
  String _cat = '';
  String _by = '';
  String _q = '';
  DateTimeRange? _range;
  final List<Map<String, dynamic>> _items = [];
  Map<String, dynamic> _actors = const {};
  Map<String, dynamic> _cats = const {};
  int _total = 0;
  bool _hasMore = false;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  String _d(DateTime t) => '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  Future<void> _load({bool reset = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final qs = {
      'limit': '60',
      'offset': '${reset ? 0 : _items.length}',
      if (_cat.isNotEmpty) 'category': _cat,
      if (_by.isNotEmpty) 'by': _by,
      if (_q.isNotEmpty) 'q': _q,
      if (_range != null) 'from': _d(_range!.start),
      if (_range != null) 'to': _d(_range!.end),
    };
    try {
      final d = await widget.session.guard(() => widget.session.api.get(Uri(path: '/api/admin/audit', queryParameters: qs).toString()));
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(asMapList(d['entries']));
        _actors = asMap(d['actors']);
        _cats = asMap(d['categories']);
        _total = (d['total'] as num?)?.toInt() ?? 0;
        _hasMore = d['hasMore'] == true;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          if (reset) _items.clear();
          _error = adminError(e);
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _dayLabel(DateTime t) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(t.year, t.month, t.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'اليوم';
    if (diff == 1) return 'أمس';
    return '${t.day}/${t.month}/${t.year}';
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    String? lastDay;
    for (final e in _items) {
      final t = DateTime.tryParse('${e['at']}')?.toLocal();
      final day = t == null ? '' : _dayLabel(t);
      if (day != lastDay) {
        rows.add(LuxDivider(label: day, icon: Icons.calendar_today_rounded, padding: const EdgeInsets.only(top: 16, bottom: 6)));
        lastDay = day;
      }
      rows.add(_entry(e, t));
    }
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
        children: [
          TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'ابحث في العمليات والتفاصيل'),
            onSubmitted: (v) {
              _q = v.trim();
              _load(reset: true);
            },
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final c in _auditCats.entries)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    avatar: Icon(c.value.$2, size: 16, color: c.value.$3),
                    label: Text('${c.value.$1}${c.key.isEmpty ? '' : ' (${_cats[c.key] ?? 0})'}'),
                    selected: _cat == c.key,
                    onSelected: (_) {
                      _cat = c.key;
                      _load(reset: true);
                    },
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _by,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'المسؤول', isDense: true, prefixIcon: Icon(Icons.person_search_rounded)),
                items: [
                  const DropdownMenuItem(value: '', child: Text('كل المسؤولين')),
                  for (final a in _actors.entries) DropdownMenuItem(value: a.key, child: Text('${a.key} (${a.value})', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) {
                  _by = v ?? '';
                  _load(reset: true);
                },
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final r = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime.now().subtract(const Duration(days: 365)),
                  lastDate: DateTime.now(),
                  initialDateRange: _range,
                );
                if (r == null) return;
                _range = r;
                _load(reset: true);
              },
              icon: const Icon(Icons.date_range_rounded),
              label: Text(_range == null ? 'كل التواريخ' : '${_range!.start.day}/${_range!.start.month} – ${_range!.end.day}/${_range!.end.month}'),
            ),
            if (_range != null)
              IconButton(
                tooltip: 'كل التواريخ',
                onPressed: () {
                  _range = null;
                  _load(reset: true);
                },
                icon: const Icon(Icons.close_rounded),
              ),
          ]),
          const SizedBox(height: 8),
          Text('$_total عملية', style: const TextStyle(color: AdminColors.muted, fontWeight: FontWeight.w700)),
          if (_error != null)
            ErrorView(_error!, onRetry: () => _load(reset: _items.isEmpty))
          else if (_items.isEmpty && !_loading)
            const EmptyView('لا توجد عمليات مطابقة', icon: Icons.history_rounded),
          ...rows,
          if (_loading) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
          if (_hasMore && !_loading && _error == null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.expand_more_rounded), label: const Text('عرض المزيد')),
            ),
        ],
      ),
    );
  }

  Widget _entry(Map<String, dynamic> e, DateTime? t) {
    final cat = _auditCats['${e['category']}'] ?? _auditCats['other']!;
    final details = e['details'];
    final pairs = <(String, String)>[];
    if (details is Map) {
      for (final x in details.entries) {
        final v = x.value is List ? (x.value as List).join('، ') : '${x.value}';
        pairs.add(('${x.key}', v.length > 120 ? '${v.substring(0, 120)}…' : v));
      }
    } else if (details is List) {
      pairs.add(('الحقول', details.join('، ')));
    }
    final time = t == null ? '' : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    return Card(
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 12),
          leading: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: cat.$3.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(11)),
            child: Icon(cat.$2, color: cat.$3, size: 20),
          ),
          title: Text(auditLabel('${e['action']}'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
          subtitle: Row(children: [
            const Icon(Icons.person_rounded, size: 13, color: AdminColors.muted),
            const SizedBox(width: 3),
            Flexible(child: Text('${e['by']}', overflow: TextOverflow.ellipsis, style: const TextStyle(color: AdminColors.muted, fontSize: 12))),
            const SizedBox(width: 10),
            const Icon(Icons.schedule_rounded, size: 13, color: AdminColors.muted),
            const SizedBox(width: 3),
            Text(time, style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
          ]),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (pairs.isEmpty) const Text('لا توجد تفاصيل إضافية', style: TextStyle(color: AdminColors.muted)),
            for (final p in pairs)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 110, child: Text(p.$1, textDirection: TextDirection.ltr, style: const TextStyle(color: AdminColors.muted, fontSize: 12))),
                  Expanded(child: SelectableText(p.$2, style: const TextStyle(fontSize: 12.5))),
                ]),
              ),
            const SizedBox(height: 4),
            Text('${e['action']}${e['ip'] != null ? '  •  IP ${e['ip']}' : ''}', textDirection: TextDirection.ltr, style: const TextStyle(color: AdminColors.muted, fontSize: 10.5)),
          ],
        ),
      ),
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
  late final nameCtrl = TextEditingController(text: widget.session.profile?.displayName ?? '');
  bool _saving = false;

  @override
  void dispose() {
    currentCtrl.dispose();
    nextCtrl.dispose();
    confirmCtrl.dispose();
    nameCtrl.dispose();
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

  Future<void> _avatar() async {
    final url = await uploadMyAvatar(context, widget.session);
    if (url == null || !mounted) return;
    await runAction(context, widget.session, () => widget.session.updateMyProfile(avatarUrl: url), success: 'تم تحديث الصورة');
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final p = s.profile;
    final c = Theme.of(context).colorScheme.primary;
    final mine = [
      for (final g in PermissionCatalog.groups.entries)
        if (g.value.any(s.can)) (g.key, g.value.where(s.can).toList()),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          clipBehavior: Clip.antiAlias,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(gradient: LinearGradient(colors: [c.withValues(alpha: 0.22), Colors.transparent], begin: Alignment.topRight, end: Alignment.bottomLeft)),
            child: Row(children: [
              GestureDetector(
                onTap: _avatar,
                child: Stack(children: [
                  AdminAvatar(url: p?.avatarUrl ?? '', name: p?.displayName ?? '', radius: 38),
                  PositionedDirectional(
                    bottom: 0,
                    end: 0,
                    child: CircleAvatar(radius: 13, backgroundColor: c, child: const Icon(Icons.camera_alt_rounded, size: 14, color: Colors.white)),
                  ),
                ]),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p?.displayName ?? '', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                  Text('@${p?.username ?? ''}', textDirection: TextDirection.ltr, style: const TextStyle(color: AdminColors.muted)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, children: [Pill(p?.roleLabel ?? ''), Pill('${mine.fold<int>(0, (n, g) => n + g.$2.length)} صلاحية', color: AdminColors.info)]),
                ]),
              ),
            ]),
          ),
        ),
        if (p != null && !p.staffUserProfile) ...[
          const LuxDivider(label: 'الاسم الظاهر', icon: Icons.badge_rounded),
          Row(children: [
            Expanded(child: TextField(controller: nameCtrl, maxLength: 40, decoration: const InputDecoration(labelText: 'الاسم'))),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () async {
                await runAction(context, s, () => s.updateMyProfile(name: nameCtrl.text.trim()), success: 'تم حفظ الاسم');
                if (mounted) setState(() {});
              },
              child: const Text('حفظ'),
            ),
          ]),
        ],
        const LuxDivider(label: 'صلاحياتي', icon: Icons.verified_user_rounded),
        for (final g in mine) ...[
          Text(g.$1, style: const TextStyle(fontWeight: FontWeight.w800, color: AdminColors.muted, fontSize: 12.5)),
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final k in g.$2) Pill(PermissionCatalog.labels[k] ?? k, color: PermissionCatalog.sensitive.contains(k) ? AdminColors.danger : AdminColors.primary),
          ]),
          const SizedBox(height: 10),
        ],
        const LuxDivider(label: 'تغيير كلمة المرور', icon: Icons.password_rounded),
        TextField(controller: currentCtrl, obscureText: true, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'كلمة المرور الحالية')),
        const SizedBox(height: 10),
        TextField(controller: nextCtrl, obscureText: true, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة')),
        const SizedBox(height: 10),
        TextField(controller: confirmCtrl, obscureText: true, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور الجديدة')),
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

/// محرر صلاحيات دقيق: بحث، مجموعات بنفس ترتيب أقسام الإدارة، «تحديد الكل» لكل مجموعة وللجميع،
/// وعلامة حمراء للصلاحيات الحساسة. كل صلاحية تظهر مرة واحدة فقط.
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

class PermissionGroupsEditor extends StatefulWidget {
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
  State<PermissionGroupsEditor> createState() => _PermissionGroupsEditorState();
}

class _PermissionGroupsEditorState extends State<PermissionGroupsEditor> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final labels = {...PermissionCatalog.labels, ...widget.labels};
    final selected = widget.selected;
    bool ok(String k) => labels.containsKey(k) && (widget.allowed.isEmpty || widget.allowed.contains(k));
    final groups = <String, List<String>>{};
    final placed = <String>{};
    for (final g in PermissionCatalog.groups.entries) {
      final keys = g.value.where((k) => ok(k) && !placed.contains(k)).toList();
      placed.addAll(g.value);
      if (keys.isNotEmpty) groups[g.key] = keys;
    }
    final rest = labels.keys.where((k) => !placed.contains(k) && ok(k)).toList();
    if (rest.isNotEmpty) groups['أخرى'] = rest;
    final all = groups.values.expand((x) => x).toList();
    bool match(String k) => matchesArabic('${labels[k] ?? k} $k', _q);
    final c = Theme.of(context).colorScheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'ابحث عن صلاحية', isDense: true),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
          ),
          const SizedBox(width: 8),
          Text('${all.where(selected.contains).length}/${all.length}', style: TextStyle(color: c, fontWeight: FontWeight.w900)),
        ]),
        const SizedBox(height: 6),
        Wrap(spacing: 6, children: [
          ActionChip(
            avatar: const Icon(Icons.done_all_rounded, size: 16),
            label: const Text('تحديد الكل'),
            onPressed: () {
              selected.addAll(all);
              widget.onChanged();
              setState(() {});
            },
          ),
          ActionChip(
            avatar: const Icon(Icons.remove_done_rounded, size: 16),
            label: const Text('إلغاء الكل'),
            onPressed: () {
              selected.removeAll(all);
              widget.onChanged();
              setState(() {});
            },
          ),
          ActionChip(
            avatar: const Icon(Icons.shield_outlined, size: 16, color: AdminColors.danger),
            label: const Text('إزالة الحساسة'),
            onPressed: () {
              selected.removeAll(PermissionCatalog.sensitive);
              widget.onChanged();
              setState(() {});
            },
          ),
        ]),
        const SizedBox(height: 6),
        for (final g in groups.entries)
          if (g.value.any(match))
            Card(
              child: ExpansionTile(
                initiallyExpanded: _q.isNotEmpty || g.value.any(selected.contains),
                title: Text(g.key, style: const TextStyle(fontWeight: FontWeight.w900)),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: g.value.isEmpty ? 0 : g.value.where(selected.contains).length / g.value.length,
                          minHeight: 5,
                          backgroundColor: AdminColors.border,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('${g.value.where(selected.contains).length} من ${g.value.length}', style: const TextStyle(fontSize: 12, color: AdminColors.muted)),
                  ]),
                ),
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
                    widget.onChanged();
                    setState(() {});
                  },
                ),
                children: [
                  for (final k in g.value)
                    if (match(k))
                      CheckboxListTile(
                        dense: true,
                        value: selected.contains(k),
                        title: Row(children: [
                          Expanded(child: Text(labels[k] ?? k)),
                          if (PermissionCatalog.sensitive.contains(k))
                            const Padding(padding: EdgeInsetsDirectional.only(start: 6), child: Pill('حساسة', color: AdminColors.danger)),
                        ]),
                        subtitle: Text(k, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 10.5, color: AdminColors.muted)),
                        onChanged: (v) {
                          v == true ? selected.add(k) : selected.remove(k);
                          widget.onChanged();
                          setState(() {});
                        },
                      ),
                ],
              ),
            ),
      ],
    );
  }
}
