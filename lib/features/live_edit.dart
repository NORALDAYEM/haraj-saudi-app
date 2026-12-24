import 'package:flutter/material.dart';
import 'package:haraj_admin/pages/studio.dart' as admin show StudioFieldEditor;
import 'package:haraj_admin/session.dart' as admin;
import 'package:haraj_admin/ui.dart' as admin show buildAdminTheme;

import '../main.dart';

/// جزء قابل للتحرير المباشر: خانات المظهر والنصوص وقسم الإخفاء المرتبطة به.
class EditSpec {
  final String id;
  final String label;
  /// مفاتيح خانات المظهر من مخطط استوديو التصميم (مثل surfaces.homeHeader).
  final List<String> fields;
  /// مفاتيح النصوص (مثل home.searchHint).
  final List<String> texts;
  /// مفتاح الإخفاء (مثل home.categories).
  final String? section;
  /// تعديل الأقسام نفسها (الاسم، الإظهار، الحذف).
  final bool categories;
  const EditSpec({
    required this.id,
    required this.label,
    this.fields = const [],
    this.texts = const [],
    this.section,
    this.categories = false,
  });
}

/// الأجزاء المعروفة في التطبيق.
class EditSpecs {
  static const homeHeader = EditSpec(
    id: 'homeHeader',
    label: 'رأس الصفحة الرئيسية',
    fields: ['appName', 'logoUrl', 'surfaces.homeHeader', 'surfaces.topBar', 'primaryColor', 'accentColor'],
    texts: ['home.subtitle', 'home.searchHint'],
  );
  static const banner = EditSpec(id: 'banner', label: 'البنر الإعلاني', fields: ['bannerHeight'], section: 'home.banner');
  static const categories = EditSpec(
    id: 'categories',
    label: 'الأقسام',
    fields: ['categoryIconSize'],
    texts: ['home.rideCategory'],
    section: 'home.categories',
    categories: true,
  );
  static const listingsTitle = EditSpec(
    id: 'listings',
    label: 'قائمة الإعلانات والبطاقات',
    fields: ['cardRadius', 'glassOpacity', 'colorOverrides.card', 'colorOverrides.border'],
    texts: ['home.listingsTitle'],
  );
  static const partners = EditSpec(id: 'partners', label: 'شريط الانضمام كشريك', texts: ['home.partnersCta'], section: 'home.partners');
  static const bottomNav = EditSpec(
    id: 'bottomNav',
    label: 'الشريط السفلي',
    fields: ['surfaces.bottomNav', 'navBarHeight', 'navIconSize', 'navColorful', 'addButtonSize'],
    texts: ['nav.home', 'nav.auctions', 'nav.add', 'nav.deliver', 'nav.chats', 'nav.profile'],
  );
  static const profileHeader = EditSpec(
    id: 'profileHeader',
    label: 'رأس الملف الشخصي',
    fields: ['surfaces.profileHeader', 'profileCoverHeight', 'profileAvatarRadius', 'profileStatsScale'],
    section: 'profile.id',
  );
  static const profileTiles = EditSpec(
    id: 'profileTiles',
    label: 'مربعات الملف الشخصي',
    fields: ['profileTileStyle', 'profileTileColumns', 'profileTileAspect', 'profileTileImages'],
  );
  static const app = EditSpec(
    id: 'app',
    label: 'التطبيق كاملاً',
    fields: ['surfaces.appBackground', 'defaultPreset', 'primaryColor', 'accentColor', 'buttonStyle', 'buttonRadius', 'fontScale'],
  );
}

/// حالة وضع التحرير المباشر (للمشرفين الذين لديهم صلاحية المظهر أو المحتوى).
class LiveEdit extends ChangeNotifier {
  LiveEdit._();
  static final LiveEdit instance = LiveEdit._();

  bool enabled = false;
  bool loading = false;
  List<String> perms = const [];
  Map<String, Map<String, dynamic>> fields = {};
  Map<String, dynamic> uiTexts = {};
  Map<String, dynamic> uiSections = {};
  admin.AdminSession? session;

  bool get canAppearance => perms.any(admin.kStudioPermissions.contains);
  bool get canContent => perms.contains('content.edit');

  /// يظهر زر التحرير فقط لمن لديه صلاحية المظهر أو المحتوى (والسيرفر يتحقق في كل حفظ).
  static bool eligible(HarajState st) =>
      st.liveMode && st.canSyncWithServer && (admin.kStudioPermissions.any(st.hasModPermission) || st.hasModPermission('content.edit'));

  void disable() {
    if (!enabled) return;
    enabled = false;
    notifyListeners();
  }

  Future<void> toggle(HarajState st) async {
    if (enabled) {
      disable();
      return;
    }
    loading = true;
    notifyListeners();
    try {
      final me = await st.api.get('/api/admin/me');
      final a = Map<String, dynamic>.from((me['admin'] as Map?) ?? const {});
      perms = [for (final x in (a['permissions'] as List? ?? const [])) x.toString()];
      if (!canAppearance && !canContent) {
        throw const AppValidationException('وضع التحرير يحتاج صلاحية «المظهر والتصميم» أو «النصوص والمحتوى».');
      }
      if (canAppearance) {
        final sch = await st.api.get('/api/admin/appearance/schema');
        fields = {
          for (final g in (sch['groups'] as List? ?? const []).whereType<Map>())
            for (final f in (g['fields'] as List? ?? const []).whereType<Map>()) f['key'].toString(): Map<String, dynamic>.from(f),
        };
      }
      if (canContent) {
        final ui = await st.api.get('/api/admin/ui');
        uiTexts = Map<String, dynamic>.from((ui['texts'] as Map?) ?? const {});
        uiSections = Map<String, dynamic>.from((ui['sections'] as Map?) ?? const {});
      }
      final s = session ??= admin.AdminSession(defaultBaseUrl: st.api.baseUrl, staffPortal: true);
      s.api.token = st.api.userToken;
      s.profile = admin.AdminProfile(
        username: a['username']?.toString() ?? '',
        role: 'moderator',
        roleLabel: a['roleLabel']?.toString() ?? 'مشرف',
        permissions: perms,
      );
      enabled = true;
    } finally {
      loading = false;
      notifyListeners();
    }
  }
}

dynamic _getPath(Object? obj, String key) {
  Object? o = obj;
  for (final k in key.split('.')) {
    if (o is! Map) return null;
    o = o[k];
  }
  return o;
}

Map<String, dynamic> _deepCopy(Object? m) => m is Map
    ? {for (final e in m.entries) e.key.toString(): e.value is Map ? _deepCopy(e.value) : e.value}
    : <String, dynamic>{};

void _setPath(Map<String, dynamic> obj, String key, dynamic value) {
  final parts = key.split('.');
  var o = obj;
  for (final k in parts.sublist(0, parts.length - 1)) {
    final next = o[k] is Map ? _deepCopy(o[k]) : <String, dynamic>{};
    o[k] = next;
    o = next;
  }
  if (value == null) {
    o.remove(parts.last);
  } else {
    o[parts.last] = value;
  }
}

/// يغلّف جزءاً من الواجهة: في وضع التحرير يظهر بإطار منقط وشارة، والضغط عليه يفتح محرره.
class EditableRegion extends StatelessWidget {
  final HarajState st;
  final EditSpec spec;
  final Widget child;
  const EditableRegion({super.key, required this.st, required this.spec, required this.child});

  @override
  Widget build(BuildContext context) {
    final le = LiveEdit.instance;
    return ListenableBuilder(
      listenable: le,
      builder: (context, _) {
        // لا يظهر الإطار إلا إذا كان للمشرف صلاحية على شيء في هذا الجزء.
        final editable = (spec.fields.isNotEmpty && le.canAppearance) ||
            ((spec.texts.isNotEmpty || spec.section != null || spec.categories) && le.canContent);
        if (st.previewFocus != null) return _PreviewFocus(on: spec.id == _previewIds[st.previewFocus], child: child);
        if (!le.enabled || !editable) return child;
        return Stack(
          children: [
            AbsorbPointer(child: child),
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: () => showLiveEditor(context, st, spec),
                  child: CustomPaint(painter: _DashedBorderPainter(color: const Color(0xFFF59E0B))),
                ),
              ),
            ),
            PositionedDirectional(
              top: 4,
              start: 6,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.edit_rounded, size: 13, color: Colors.white),
                      const SizedBox(width: 4),
                      Text(spec.label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// خانة المعاينة في الإدارة ← الجزء الذي يُحاط بإطار.
const _previewIds = {
  'topBar': 'homeHeader',
  'homeHeader': 'homeHeader',
  'banner': 'banner',
  'categories': 'categories',
  'cards': 'listings',
  'bottomNav': 'bottomNav',
  'profileHeader': 'profileHeader',
  'profileTiles': 'profileTiles',
};

class _PreviewFocus extends StatelessWidget {
  final bool on;
  final Widget child;
  const _PreviewFocus({required this.on, required this.child});

  @override
  Widget build(BuildContext context) => Container(
        foregroundDecoration: on
            ? BoxDecoration(border: Border.all(color: const Color(0xFFF59E0B), width: 2.5), borderRadius: BorderRadius.circular(16))
            : null,
        child: child,
      );
}

class _DashedBorderPainter extends CustomPainter {
  final Color color;
  _DashedBorderPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(16)).deflate(1);
    final path = Path()..addRRect(r);
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 8), paint);
        d += 14;
      }
    }
    canvas.drawRRect(r, Paint()..color = color.withValues(alpha: 0.06));
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter old) => old.color != color;
}

/// شريط وضع التحرير أعلى الشاشة وزر تشغيله للمشرفين.
class LiveEditOverlay extends StatelessWidget {
  final HarajState st;
  final Widget child;
  const LiveEditOverlay({super.key, required this.st, required this.child});

  Future<void> _toggle(BuildContext context) async {
    try {
      await LiveEdit.instance.toggle(st);
      if (context.mounted && LiveEdit.instance.enabled) {
        showAppSnack(context, 'وضع التحرير مفعّل: اضغط أي جزء محاط بإطار لتعديله');
      }
    } catch (e) {
      if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _hidden(BuildContext context) async {
    final le = LiveEdit.instance;
    if (!le.canContent) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => _HiddenSectionsSheet(st: st),
    );
  }

  @override
  Widget build(BuildContext context) {
    final le = LiveEdit.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([le, st]),
      builder: (context, _) {
        if (!LiveEdit.eligible(st)) {
          if (le.enabled) WidgetsBinding.instance.addPostFrameCallback((_) => le.disable());
          return child;
        }
        return Stack(
          children: [
            child,
            if (le.enabled)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: Material(
                    color: const Color(0xFFF59E0B),
                    elevation: 6,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                      child: Row(
                        children: [
                          const Icon(Icons.edit_note_rounded, color: Colors.white),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: Text('وضع التحرير: اضغط أي جزء لتعديله مباشرة',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12.5)),
                          ),
                          if (le.canAppearance)
                            TextButton(
                              style: TextButton.styleFrom(foregroundColor: Colors.white, visualDensity: VisualDensity.compact),
                              onPressed: () => showLiveEditor(context, st, EditSpecs.app),
                              child: const Text('الثيم'),
                            ),
                          if (le.canContent)
                            TextButton(
                              style: TextButton.styleFrom(foregroundColor: Colors.white, visualDensity: VisualDensity.compact),
                              onPressed: () => _hidden(context),
                              child: const Text('المخفية'),
                            ),
                          IconButton(
                            tooltip: 'إنهاء التحرير',
                            onPressed: le.disable,
                            icon: const Icon(Icons.close_rounded, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            PositionedDirectional(
              start: 12,
              bottom: 96 + MediaQuery.of(context).padding.bottom,
              child: FloatingActionButton.small(
                heroTag: 'live-edit',
                tooltip: le.enabled ? 'إنهاء التحرير' : 'تحرير الواجهة مباشرة',
                backgroundColor: le.enabled ? const Color(0xFFF59E0B) : Theme.of(context).colorScheme.surface,
                foregroundColor: le.enabled ? Colors.white : const Color(0xFFF59E0B),
                onPressed: le.loading ? null : () => _toggle(context),
                child: le.loading
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(le.enabled ? Icons.check_rounded : Icons.edit_rounded),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// الأجزاء المخفية: إظهارها من جديد (لأنها لا تظهر على الشاشة لتُضغط).
class _HiddenSectionsSheet extends StatefulWidget {
  final HarajState st;
  const _HiddenSectionsSheet({required this.st});

  @override
  State<_HiddenSectionsSheet> createState() => _HiddenSectionsSheetState();
}

class _HiddenSectionsSheetState extends State<_HiddenSectionsSheet> {
  bool _busy = false;

  Future<void> _set(String key, bool hidden) async {
    setState(() => _busy = true);
    try {
      await saveUi(widget.st, hidden: {key: hidden});
      if (mounted) showAppSnack(context, hidden ? 'تم الإخفاء' : 'تم الإظهار');
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sections = LiveEdit.instance.uiSections;
    return ListenableBuilder(
      listenable: widget.st,
      builder: (context, _) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Text('إظهار وإخفاء أجزاء التطبيق', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
          ),
          for (final e in sections.entries)
            SwitchListTile(
              value: widget.st.shows(e.key),
              title: Text('${e.value}'),
              onChanged: _busy ? null : (v) => _set(e.key, !v),
            ),
        ],
      ),
    );
  }
}

/// يحفظ النصوص والأجزاء المخفية (يقرأ الحالي من السيرفر ويدمج التعديل حتى لا يضيع شيء).
Future<void> saveUi(HarajState st, {Map<String, String> texts = const {}, Map<String, bool> hidden = const {}}) async {
  final cur = await st.api.get('/api/admin/ui');
  final current = Map<String, dynamic>.from((cur['current'] as Map?) ?? const {});
  final t = <String, String>{
    for (final e in ((current['texts'] as Map?) ?? const {}).entries) e.key.toString(): e.value.toString(),
    ...texts,
  };
  final h = {for (final x in (current['hidden'] as List? ?? const [])) x.toString()};
  for (final e in hidden.entries) {
    if (e.value) {
      h.add(e.key);
    } else {
      h.remove(e.key);
    }
  }
  await st.api.put('/api/admin/ui', {'texts': t, 'hidden': h.toList()});
  await st.syncConfigFromBackend();
}

Future<void> showLiveEditor(BuildContext context, HarajState st, EditSpec spec) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _LiveEditorSheet(st: st, spec: spec),
  );
  // إغلاق بدون حفظ يعيد الشكل المحفوظ.
  st.revertPreview();
}

class _LiveEditorSheet extends StatefulWidget {
  final HarajState st;
  final EditSpec spec;
  const _LiveEditorSheet({required this.st, required this.spec});

  @override
  State<_LiveEditorSheet> createState() => _LiveEditorSheetState();
}

class _LiveEditorSheetState extends State<_LiveEditorSheet> {
  final Map<String, dynamic> _look = {};
  final Map<String, TextEditingController> _texts = {};
  bool? _hidden;
  List<Map<String, dynamic>>? _cats;
  bool _catsChanged = false;
  bool _saving = false;
  int _stamp = 0;

  HarajState get st => widget.st;
  LiveEdit get le => LiveEdit.instance;

  @override
  void initState() {
    super.initState();
    for (final k in widget.spec.texts) {
      final def = (le.uiTexts[k] as Map?)?['def']?.toString() ?? '';
      _texts[k] = TextEditingController(text: st.uiTexts[k] ?? def);
    }
    if (widget.spec.categories) {
      final raw = (st.lastRemoteConfig['content'] as Map?)?['categories'];
      _cats = [for (final c in (raw as List? ?? const [])) if (c is Map) Map<String, dynamic>.from(c)];
    }
  }

  @override
  void dispose() {
    for (final c in _texts.values) {
      c.dispose();
    }
    super.dispose();
  }

  dynamic _value(String key) =>
      _look.containsKey(key) ? _look[key] : _getPath(st.lastRemoteConfig['appearance'], key);

  /// معاينة فورية للتعديل على التطبيق نفسه قبل الحفظ.
  void _preview() {
    final look = _deepCopy(st.lastRemoteConfig['appearance']);
    for (final e in _look.entries) {
      _setPath(look, e.key, e.value);
    }
    final ui = _deepCopy((st.lastRemoteConfig['content'] as Map?)?['ui']);
    final t = <String, dynamic>{...((ui['texts'] as Map?) ?? const {})};
    for (final e in _texts.entries) {
      t[e.key] = e.value.text;
    }
    ui['texts'] = t;
    if (_hidden != null && widget.spec.section != null) {
      final h = {for (final x in (ui['hidden'] as List? ?? const [])) x.toString()};
      if (_hidden!) {
        h.add(widget.spec.section!);
      } else {
        h.remove(widget.spec.section!);
      }
      ui['hidden'] = h.toList();
    }
    st.previewRemote(appearance: look, ui: ui, categories: _catsChanged ? _cats : null);
  }

  Map<String, dynamic> _lookBody() {
    final body = <String, dynamic>{};
    for (final e in _look.entries) {
      final parts = e.key.split('.');
      if (parts.length == 1) {
        body[e.key] = e.value;
      } else {
        final inner = (body[parts[0]] as Map<String, dynamic>?) ?? <String, dynamic>{};
        inner[parts[1]] = e.value;
        body[parts[0]] = inner;
      }
    }
    return body;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      if (_look.isNotEmpty) await st.api.put('/api/admin/appearance', _lookBody());
      final changedTexts = <String, String>{
        for (final e in _texts.entries)
          if (e.value.text.trim() != (st.uiTexts[e.key] ?? (le.uiTexts[e.key] as Map?)?['def']?.toString() ?? ''))
            e.key: e.value.text.trim(),
      };
      if (changedTexts.isNotEmpty || _hidden != null) {
        await saveUi(
          st,
          texts: changedTexts,
          hidden: {if (_hidden != null && widget.spec.section != null) widget.spec.section!: _hidden!},
        );
      }
      if (_cats != null && _catsChanged) {
        await st.api.put('/api/admin/content', {
          'categories': [
            for (var i = 0; i < _cats!.length; i++)
              {
                'id': _cats![i]['id'],
                'name': _cats![i]['name'],
                'icon': _cats![i]['icon'] ?? 'label',
                'iconUrl': _cats![i]['iconUrl'] ?? '',
                'active': _cats![i]['active'] != false,
                'order': i + 1,
              },
          ],
        });
      }
      await st.syncConfigFromBackend();
      if (!mounted) return;
      showAppSnack(context, 'تم الحفظ وتطبيقه على كل المستخدمين ✅');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _resetField(String key) async {
    try {
      await st.api.post('/api/admin/appearance/reset', {
        'keys': [key],
      });
      await st.syncConfigFromBackend();
      if (!mounted) return;
      setState(() {
        _look.remove(key);
        _stamp++;
      });
      showAppSnack(context, 'أُعيدت للقيمة الأساسية');
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  Widget _section(String title, IconData icon, List<Widget> children) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: p.card,
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(icon, color: p.primary, size: 20),
            const SizedBox(width: 6),
            Text(title, style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
          ]),
          const SizedBox(height: 6),
          ...children,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final spec = widget.spec;
    final session = le.session;
    final fields = [for (final k in spec.fields) if (le.fields[k] != null) le.fields[k]!];
    final dirty = _look.isNotEmpty || _hidden != null || _catsChanged ||
        _texts.entries.any((e) => e.value.text != (st.uiTexts[e.key] ?? (le.uiTexts[e.key] as Map?)?['def']?.toString() ?? ''));
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.95,
      minChildSize: 0.35,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Row(
              children: [
                const Icon(Icons.edit_note_rounded, color: Color(0xFFF59E0B)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('تحرير: ${spec.label}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: p.ink)),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              controller: scroll,
              padding: EdgeInsets.fromLTRB(14, 0, 14, 16 + MediaQuery.of(context).viewInsets.bottom),
              children: [
                if (spec.section != null && le.canContent)
                  _section('الظهور', Icons.visibility_rounded, [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: !(_hidden ?? !st.shows(spec.section!)),
                        title: Text('${le.uiSections[spec.section] ?? spec.label}'),
                        subtitle: const Text('أطفئه لحذف هذا الجزء من التطبيق عند الجميع'),
                        onChanged: (v) {
                          setState(() => _hidden = !v);
                          _preview();
                        },
                      ),
                  ]),
                if (spec.texts.isNotEmpty && le.canContent)
                  _section('النصوص', Icons.text_fields_rounded, [
                      for (final e in _texts.entries)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: TextField(
                            controller: e.value,
                            maxLength: 80,
                            onChanged: (_) {
                              setState(() {});
                              _preview();
                            },
                            decoration: InputDecoration(
                              labelText: '${(le.uiTexts[e.key] as Map?)?['label'] ?? e.key}',
                              counterText: '',
                              suffixIcon: IconButton(
                                tooltip: 'النص الأساسي',
                                icon: const Icon(Icons.restart_alt_rounded),
                                onPressed: () {
                                  e.value.text = (le.uiTexts[e.key] as Map?)?['def']?.toString() ?? '';
                                  _preview();
                                  setState(() {});
                                },
                              ),
                            ),
                          ),
                        ),
                  ]),
                if (spec.fields.isNotEmpty && le.canAppearance && session != null)
                  _section('الشكل والألوان والأحجام', Icons.palette_rounded, [
                      for (final f in fields)
                        Container(
                          margin: const EdgeInsets.only(top: 10),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            color: const Color(0xFF121A2B),
                            border: Border.all(color: _look.containsKey(f['key']) ? const Color(0xFFF59E0B) : const Color(0xFF26324D)),
                          ),
                          child: Theme(
                            // خانات أدوات الإدارة بثيمها الداكن الأصلي داخل التطبيق.
                            data: admin.buildAdminTheme(),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text('${f['label']}',
                                          style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white)),
                                    ),
                                    IconButton(
                                      tooltip: 'إعادة للقيمة الأساسية',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => _resetField(f['key'].toString()),
                                      icon: const Icon(Icons.restart_alt_rounded, size: 20, color: Colors.white70),
                                    ),
                                  ],
                                ),
                                if ((f['help'] ?? '').toString().isNotEmpty)
                                  Text('${f['help']}', style: const TextStyle(color: Colors.white60, fontSize: 12)),
                                const SizedBox(height: 6),
                                admin.StudioFieldEditor(
                                  session: session,
                                  field: f,
                                  value: _value(f['key'].toString()),
                                  stamp: _stamp,
                                  onChanged: (v) {
                                    setState(() => _look[f['key'].toString()] = v);
                                    _preview();
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                  ]),
                if (_cats != null && le.canContent)
                  _section('الأقسام: الاسم والإظهار والحذف', Icons.category_rounded, [
                      ReorderableListView(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        buildDefaultDragHandles: false,
                        onReorder: (a, b) {
                          setState(() {
                            final item = _cats!.removeAt(a);
                            _cats!.insert(b > a ? b - 1 : b, item);
                            _catsChanged = true;
                          });
                          _preview();
                        },
                        children: [
                          for (var i = 0; i < _cats!.length; i++)
                            Padding(
                              key: ValueKey('cat-${_cats![i]['id']}'),
                              padding: const EdgeInsets.only(top: 6),
                              child: Row(
                                children: [
                                  ReorderableDragStartListener(
                                    index: i,
                                    child: Icon(Icons.drag_indicator_rounded, color: p.muted),
                                  ),
                                  Expanded(
                                    child: TextFormField(
                                      initialValue: '${_cats![i]['name'] ?? ''}',
                                      maxLength: 40,
                                      decoration: const InputDecoration(isDense: true, counterText: ''),
                                      onChanged: (v) {
                                        setState(() {
                                          _cats![i]['name'] = v.trim();
                                          _catsChanged = true;
                                        });
                                        _preview();
                                      },
                                    ),
                                  ),
                                  Switch(
                                    value: _cats![i]['active'] != false,
                                    onChanged: (v) {
                                      setState(() {
                                        _cats![i]['active'] = v;
                                        _catsChanged = true;
                                      });
                                      _preview();
                                    },
                                  ),
                                  IconButton(
                                    tooltip: 'حذف القسم',
                                    icon: Icon(Icons.delete_outline_rounded, color: p.danger),
                                    onPressed: () async {
                                      final ok = await showDialog<bool>(
                                        context: context,
                                        builder: (ctx) => AlertDialog(
                                          title: Text('حذف قسم «${_cats![i]['name']}»؟'),
                                          content: const Text('يختفي من التطبيق بعد الحفظ. إعلاناته تبقى في «الكل».'),
                                          actions: [
                                            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
                                            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
                                          ],
                                        ),
                                      );
                                      if (ok != true) return;
                                      setState(() {
                                        _cats!.removeAt(i);
                                        _catsChanged = true;
                                      });
                                      _preview();
                                    },
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                  ]),
                const SizedBox(height: 70),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48), backgroundColor: const Color(0xFFF59E0B)),
                      onPressed: _saving || !dirty ? null : _save,
                      icon: _saving
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.save_rounded),
                      label: const Text('حفظ وتطبيق للجميع'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(90, 48)),
                    onPressed: () => Navigator.pop(context),
                    child: const Text('إلغاء'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
