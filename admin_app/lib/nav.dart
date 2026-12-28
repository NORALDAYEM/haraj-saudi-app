import 'package:flutter/material.dart';

import 'control_kit.dart';
import 'country_env.dart';
import 'session.dart';
import 'ui.dart';

/// عقدة في شجرة تطبيق الإدارة: قسم رئيسي ← فرعي ← تحت الفرعي ← ... بلا حد للعمق.
/// العقدة إما صفحة (page) أو تحتوي أقساماً أدنى (children) تظهر شريطاً أعلى الصفحة.
class AdminNode {
  final String id;
  final String title;
  final IconData icon;
  /// الصلاحية المطلوبة: null للجميع، '#owner' للمالك فقط، '#app' في تطبيق الإدارة فقط (لا في بوابة المشرفين).
  final String? permission;
  /// «أيّ منها»: تظهر العقدة لمن يملك صلاحية واحدة على الأقل من القائمة (بديل عن permission).
  final List<String> anyOf;
  final Color? color;
  /// كلمات إضافية للبحث الشامل (الأسماء القديمة والمرادفات).
  final String? hint;
  final Widget Function(AdminSession s)? page;
  final List<AdminNode> children;

  const AdminNode(this.id, this.title, this.icon, {this.permission, this.anyOf = const [], this.color, this.hint, this.page, this.children = const []});

  bool get isLeaf => children.isEmpty;

  /// كل الصلاحيات التي تفتح العقدة (الأولى هي الأساسية).
  List<String> get permissions => anyOf.isNotEmpty ? anyOf : [if (permission != null) permission!];

  /// صفحات تحفظ لدولة واحدة داخل بيئتها. البقية تعمل على عناصر الدولة (مستخدميها وإعلاناتها)، أو مشتركة بين كل الدول.
  static const _env = {
    'content', 'texts', 'music', 'video', 'effects', 'permissions', 'messages', 'sounds', 'themes', 'trips', //
    'mainSections', 'paymentMethods', 'listingFields', 'priceRules', 'pushTexts', 'controlCenter', 'deliveryOrder', 'deliveryCodes', 'features', 'actions', 'settings', 'appTexts', 'layouts', 'tiles', 'boards', 'landmarks', 'options', //
  };

  /// صفحات التصميم: لكل دولة تصميمها فوق تصميم التطبيق.
  static const _looks = {'studio', 'bars', 'mapLook', 'deliveryLook'};

  /// صفحات قيمتها مشتركة وإن كان فيها ما يخص عناصر الدولة (منح شارة لمستخدم مثلاً).
  static const _mixed = {'badges', 'ids', 'pushSettings'};

  /// مفتاح الصفحة الكاملة في بيئة الدولة، لإرجاعها كما في «كل الدول».
  static const _pages = {
    'content': 'page:content', 'texts': 'page:ui', 'music': 'page:ambience', 'video': 'page:ambience', 'effects': 'page:ambience', //
    'permissions': 'page:appPermissions', 'messages': 'page:messageControl', 'sounds': 'page:soundEvents',
  };
  String? get pageKey => _pages[id];

  /// من يدير كل الدول يرى اللوحة كاملة داخل أي دولة. والمحصور بدول يرى كل ما يملكه فيها.
  bool _allowed(AdminSession s) => !s.scoped || permissions.isEmpty ? _open(s) : _openInCountry(s) || needsCountry(s);

  bool _openInCountry(AdminSession s) {
    if (_looks.contains(id)) return s.can('countries.design');
    if (permission == '#app') return _open(s);
    if (_env.contains(id)) return s.country.isNotEmpty && s.canAny(permissions);
    return permissions.any((p) => PermissionCatalog.scoped.contains(p) && s.can(p));
  }

  /// صفحة تُضبط لكل دولة وحدها، ومديرها لم يختر الدولة بعد.
  bool needsCountry(AdminSession s) => s.scoped && s.country.isEmpty && (_looks.contains(id) ? s.can('countries.design') : _env.contains(id) && permissions.any(s.profile!.envPermissions.contains));

  /// داخل دولة: هل يصل التعديل هنا إلى كل الدول؟
  bool sharedIn(AdminSession s) => s.country.isNotEmpty && !s.scoped && permissions.isNotEmpty && permission != '#app' && (_mixed.contains(id) || !_openInCountry(s));

  bool _open(AdminSession s) => switch (permission) {
        _ when anyOf.isNotEmpty => s.canAny(anyOf),
        null => true,
        '#owner' => s.profile?.isOwner ?? false,
        '#app' => !s.staffPortal,
        final String p => s.can(p),
      };

  /// العقدة ظاهرة إذا كانت صفحة مسموحة، أو فيها فرع واحد مسموح على الأقل.
  bool visibleFor(AdminSession s) => _allowed(s) && (isLeaf || children.any((c) => c.visibleFor(s)));

  List<AdminNode> visibleChildren(AdminSession s) => children.where((c) => c.visibleFor(s)).toList();

  /// كل الصفحات النهائية مع مسارها (للبحث الشامل).
  Iterable<List<AdminNode>> leaves(AdminSession s, [List<AdminNode> path = const []]) sync* {
    if (!visibleFor(s)) return;
    final p = [...path, this];
    if (isLeaf) {
      yield p;
    } else {
      for (final c in children) {
        yield* c.leaves(s, p);
      }
    }
  }
}

/// الاختيار الحالي داخل كل عقدة (يبقى محفوظاً عند التنقل بين الأقسام).
class NavMemory {
  static final Map<String, String> selected = {};
  static final ValueNotifier<int> changes = ValueNotifier(0);

  /// ينتقل إلى المسار. إن كانت هناك تغييرات غير محفوظة يُسأل المستخدم أولاً، ويعيد false إن اختار البقاء.
  static Future<bool> select(List<AdminNode> path) async {
    if (UnsavedGuard.dirty && !await UnsavedGuard.canLeave()) return false;
    for (var i = 0; i < path.length - 1; i++) {
      selected[path[i].id] = path[i + 1].id;
    }
    changes.value++;
    return true;
  }

  /// المسار الحالي من العقدة إلى صفحتها المختارة.
  static List<AdminNode> pathFrom(AdminNode node, AdminSession s) {
    final out = [node];
    var cur = node;
    while (!cur.isLeaf) {
      final kids = cur.visibleChildren(s);
      if (kids.isEmpty) break;
      final want = selected[cur.id];
      cur = kids.firstWhere((k) => k.id == want, orElse: () => kids.first);
      out.add(cur);
    }
    return out;
  }
}

/// تصفية تُفتح بها صفحة من تقارير الرئيسية: «المحظورون» مثلاً. تقرؤها الصفحة مرة عند فتحها.
class NavArgs {
  static String _page = '';
  static Map<String, String> _args = const {};
  static void set(String page, Map<String, String> args) {
    _page = page;
    _args = args;
  }

  static String? of(String page, String key) => page == _page ? _args[key] : null;
}

/// يفتح صفحة القسم فوق الحالية ومعها تصفيتها. null إن لم يملك المشرف صلاحيتها.
VoidCallback? openNodePage(BuildContext context, AdminSession session, List<AdminNode> tree, String id, [Map<String, String> args = const {}]) {
  for (final root in tree) {
    for (final path in root.leaves(session)) {
      if (path.last.id != id) continue;
      final node = path.last;
      return () {
        NavArgs.set(id, args);
        WidgetsBinding.instance.addPostFrameCallback((_) => WidgetsBinding.instance.addPostFrameCallback((_) => NavArgs.set('', const {})));
        Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => Theme(data: Theme.of(context), child: Scaffold(appBar: AppBar(title: Text(node.title)), body: NodeView(node: node, session: session)))),
        );
      };
    }
  }
  return null;
}

/// تصفية جاءت من التقارير وتُزال بضغطة.
class ReportFilterChip extends StatelessWidget {
  final String label;
  final VoidCallback onClear;
  const ReportFilterChip(this.label, {super.key, required this.onClear});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        child: Align(alignment: AlignmentDirectional.centerStart, child: InputChip(label: Text(label), avatar: const Icon(Icons.filter_alt_rounded, size: 16), selected: true, showCheckmark: false, onDeleted: onClear, onPressed: onClear)),
      );
}

/// يعرض العقدة: إن كانت لها أقسام فرعية يظهر شريط خياراتها أعلى الصفحة، ثم القسم المختار (متداخلاً لأي عمق).
class NodeView extends StatelessWidget {
  final AdminNode node;
  final AdminSession session;
  final int depth;
  const NodeView({super.key, required this.node, required this.session, this.depth = 0});

  @override
  Widget build(BuildContext context) {
    if (node.isLeaf) {
      final page = node.page;
      return page == null ? const SizedBox.shrink() : KeyedSubtree(key: ValueKey('page-${node.id}'), child: CountryPage(node: node, session: session, page: page));
    }
    return ValueListenableBuilder<int>(
      valueListenable: NavMemory.changes,
      builder: (context, _, __) {
        final kids = node.visibleChildren(session);
        if (kids.isEmpty) return const EmptyView('لا توجد أقسام متاحة لصلاحياتك', icon: Icons.lock_outline_rounded);
        final want = NavMemory.selected[node.id];
        final current = kids.firstWhere((k) => k.id == want, orElse: () => kids.first);
        return Column(
          children: [
            SubNavBar(
              items: kids,
              selectedId: current.id,
              depth: depth,
              accent: node.color,
              onSelect: (k) {
                if (k.id != current.id) NavMemory.select([node, k]);
              },
            ),
            Expanded(child: NodeView(key: ValueKey('node-${current.id}'), node: current, session: session, depth: depth + 1)),
          ],
        );
      },
    );
  }
}

/// شريط الخيارات الفرعية: طويل وقابل للتمرير، بشكل يختلف قليلاً حسب العمق ليتضح المستوى.
class SubNavBar extends StatelessWidget {
  final List<AdminNode> items;
  final String selectedId;
  final int depth;
  final Color? accent;
  final ValueChanged<AdminNode> onSelect;
  const SubNavBar({super.key, required this.items, required this.selectedId, required this.depth, required this.onSelect, this.accent});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = accent ?? theme.colorScheme.primary;
    final r = AdminTheme.radius;
    final big = depth == 0;
    final mid = depth == 1;
    return Container(
      decoration: BoxDecoration(
        color: big ? theme.canvasColor : Colors.transparent,
        border: Border(bottom: BorderSide(color: theme.dividerTheme.color ?? AdminColors.border)),
        gradient: big && AdminTheme.gradientHeaders
            ? LinearGradient(colors: [c.withValues(alpha: 0.10), Colors.transparent], begin: Alignment.topCenter, end: Alignment.bottomCenter)
            : null,
      ),
      child: SizedBox(
        height: big ? 64 : (mid ? 56 : 48), // أهداف لمس 48 على الأقل
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: big ? 8 : (mid ? 4 : 0)),
          itemCount: items.length,
          separatorBuilder: (_, __) => SizedBox(width: big ? 8 : 6),
          itemBuilder: (context, i) {
            final it = items[i];
            final on = it.id == selectedId;
            final col = it.color ?? c;
            if (big) {
              // المستوى الأول: أزرار عريضة بأيقونة ملونة.
              return AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                decoration: BoxDecoration(
                  gradient: on ? LinearGradient(colors: [col, Color.lerp(col, Colors.black, 0.25)!]) : null,
                  color: on ? null : theme.cardTheme.color,
                  borderRadius: BorderRadius.circular(r * 0.75),
                  border: Border.all(color: on ? Colors.transparent : (theme.dividerTheme.color ?? AdminColors.border)),
                  boxShadow: on ? [BoxShadow(color: col.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4))] : null,
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(r * 0.75),
                  onTap: () => onSelect(it),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(it.icon, size: 18, color: on ? Colors.white : col),
                      const SizedBox(width: 7),
                      Text(it.title,
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: on ? Colors.white : AdminColors.ink)),
                    ]),
                  ),
                ),
              );
            }
            if (mid) {
              // المستوى الثاني: شرائح بإطار وخط سفلي.
              return InkWell(
                borderRadius: BorderRadius.circular(r * 0.6),
                onTap: () => onSelect(it),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: on ? col.withValues(alpha: 0.16) : Colors.transparent,
                    borderRadius: BorderRadius.circular(r * 0.6),
                    border: Border.all(color: on ? col.withValues(alpha: 0.7) : (theme.dividerTheme.color ?? AdminColors.border)),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(it.icon, size: 16, color: on ? col : AdminColors.muted),
                    const SizedBox(width: 6),
                    Text(it.title, style: TextStyle(fontWeight: on ? FontWeight.w900 : FontWeight.w600, fontSize: 12.5, color: on ? col : AdminColors.ink)),
                  ]),
                ),
              );
            }
            // المستوى الثالث وما بعده: نص مع مؤشر سفلي.
            return InkWell(
              onTap: () => onSelect(it),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: on ? col : Colors.transparent, width: 2.4))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(it.icon, size: 14, color: on ? col : AdminColors.muted),
                  const SizedBox(width: 4),
                  Text(it.title, style: TextStyle(fontSize: 12, fontWeight: on ? FontWeight.w900 : FontWeight.w600, color: on ? col : AdminColors.muted)),
                ]),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// مسار التنقل: القسم الرئيسي › الفرعي › ...
class Breadcrumb extends StatelessWidget {
  final List<AdminNode> path;
  const Breadcrumb({super.key, required this.path});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.primary;
    final head = path.isEmpty ? null : path.first;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (head != null) Icon(head.icon, size: 20, color: head.color ?? c),
      const SizedBox(width: 6),
      Flexible(
        child: Text.rich(
          TextSpan(children: [
            for (var i = 0; i < path.length; i++) ...[
              if (i > 0) const TextSpan(text: '  ›  ', style: TextStyle(color: AdminColors.muted, fontWeight: FontWeight.w400)),
              TextSpan(
                text: path[i].title,
                style: TextStyle(
                  fontWeight: i == path.length - 1 ? FontWeight.w900 : FontWeight.w600,
                  color: i == path.length - 1 ? AdminColors.ink : AdminColors.muted,
                  fontSize: i == path.length - 1 ? 15.5 : 13,
                ),
              ),
            ],
          ]),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
      ),
    ]);
  }
}
