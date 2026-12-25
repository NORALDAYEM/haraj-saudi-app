import 'package:flutter/material.dart';

import 'api.dart' show adminError;
import 'control_kit.dart';
import 'flag.dart';
import 'nav.dart';
import 'pages/country_rules.dart' show CountryPicker;
import 'session.dart';
import 'ui.dart';

/// ينقل اللوحة كلها إلى بيئة دولة، أو إلى «كل الدول» بالرمز الفارغ.
Future<void> openEnvironment(AdminSession s, String iso, String name) async {
  ControlCatalog.groups = const [];
  await s.setCountry(iso, name);
  NavMemory.changes.value++;
}

/// اختيار بيئة العمل: «كل الدول» أو دولة واحدة تُعدَّل وحدها.
Future<void> pickEnvironment(BuildContext context, AdminSession s) async {
  if (!await UnsavedGuard.canLeave() || !context.mounted) return;
  try {
    final list = asMapList((await s.guard(() => s.api.get('/api/admin/countries/list')))['countries']);
    if (!context.mounted) return;
    // قائمة تنسدل من أعلى الشاشة، بالبحث لأن الدول كثيرة.
    final picked = await showGeneralDialog<List<String>>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'إغلاق',
      barrierColor: Colors.black45,
      transitionDuration: const Duration(milliseconds: 180),
      transitionBuilder: (_, a, __, child) => SlideTransition(position: Tween(begin: const Offset(0, -0.08), end: Offset.zero).animate(a), child: FadeTransition(opacity: a, child: child)),
      pageBuilder: (ctx, _, __) => SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 480, maxHeight: MediaQuery.sizeOf(ctx).height * .62),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Material(
                color: Theme.of(ctx).canvasColor,
                elevation: 8,
                borderRadius: BorderRadius.circular(AdminTheme.radius),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: CountryPicker(
                    all: [
                      {'iso': '', 'name': s.scoped ? 'كل دولي' : 'كل الدول', 'dial': ''},
                      ...list,
                    ],
                    selected: [s.country],
                    single: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (picked == null || picked.first == s.country) return;
    final iso = picked.first;
    await openEnvironment(s, iso, '${list.where((c) => c['iso'] == iso).firstOrNull?['name'] ?? ''}');
  } catch (e) {
    if (context.mounted) showMsg(context, adminError(e), error: true);
  }
}

/// قائمة الدول أعلى التطبيق: علم الدولة التي تتحكم بها اللوحة الآن.
class EnvironmentBar extends StatelessWidget {
  final AdminSession session;
  const EnvironmentBar({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    final s = session;
    // حساب بلا دولة وبلا إعدادات دول لا يحتاجها.
    if (s.country.isEmpty && !s.scoped && !s.hasEnvironment) return const SizedBox.shrink();
    final all = s.country.isEmpty;
    final c = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Material(
        color: c.withValues(alpha: all ? 0.06 : 0.16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AdminTheme.radius * 0.75),
          side: BorderSide(color: c.withValues(alpha: all ? 0.3 : 0.7)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('env-bar'),
          onTap: s.canSwitchCountry ? () => pickEnvironment(context, s) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(children: [
              FlagImage(s.country, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(all ? (s.scoped ? 'كل دولي' : 'كل الدول') : s.countryName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                  Text(
                    all ? (s.scoped ? 'اختر دولة لتعديل تطبيقها' : 'التعديل يصل لكل دولة لم تُخصَّص لها قيمة') : 'لوحة تطبيق هذه الدولة',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AdminColors.muted, fontSize: 11.5),
                  ),
                ]),
              ),
              if (s.canSwitchCountry) Icon(Icons.expand_more_rounded, color: c),
            ]),
          ),
        ),
      ),
    );
  }
}

/// صفحة داخل بيئة دولة، وفوقها سطر يوضح أين يصل التعديل: للدولة وحدها أو لكل الدول.
class CountryPage extends StatefulWidget {
  final AdminNode node;
  final AdminSession session;
  final Widget Function(AdminSession s) page;
  const CountryPage({super.key, required this.node, required this.session, required this.page});

  @override
  State<CountryPage> createState() => _CountryPageState();
}

class _CountryPageState extends State<CountryPage> {
  int _round = 0;

  Future<void> _reset(String key) async {
    final s = widget.session;
    if (!await confirm(context, 'كما في كل الدول؟', 'يُحذف ما خصصته لدولة ${s.countryName} في «${widget.node.title}»، وتتبع «كل الدول».', ok: 'إرجاع', danger: true) || !mounted) return;
    if (await runAction(context, s, () => s.api.post('/api/admin/control/reset', {'keys': [key]}), success: 'عادت كما في كل الدول') && mounted) {
      setState(() => _round++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final node = widget.node;
    if (node.needsCountry(s)) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.public_rounded, size: 48, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            const Text('هذه الصفحة تُضبط لكل دولة وحدها. اختر الدولة التي تريد تعديل تطبيقها.', textAlign: TextAlign.center),
            const SizedBox(height: 14),
            FilledButton.icon(onPressed: () => pickEnvironment(context, s), icon: const Icon(Icons.flag_rounded), label: const Text('اختيار الدولة')),
          ]),
        ),
      );
    }
    final body = KeyedSubtree(key: ValueKey('round-$_round'), child: widget.page(s));
    if (s.country.isEmpty) return body;
    final shared = node.sharedIn(s);
    final key = node.pageKey;
    final note = shared
        ? 'مشتركة: التعديل هنا يصل لكل الدول'
        : switch (node.id) {
            'themes' => s.can('themes.manage') ? 'الثيم الافتراضي لدولة ${s.countryName} وحدها، وتعديل الثيم نفسه يصل لكل الدول' : 'الثيم الافتراضي لدولة ${s.countryName} وحدها',
            'popups' => 'يصل لمستخدمي دولة ${s.countryName} وحدهم',
            'sounds' => s.can('sounds.tones') ? 'أصوات الأحداث لدولة ${s.countryName} وحدها، والنغمات المرفوعة مشتركة' : 'أصوات الأحداث لدولة ${s.countryName} وحدها',
            _ => key == null ? '' : 'التعديل هنا لدولة ${s.countryName} وحدها',
          };
    if (note.isEmpty) return body;
    final c = shared ? AdminColors.gold : Theme.of(context).colorScheme.primary;
    return Column(children: [
      Container(
        key: ValueKey(shared ? 'page-shared' : 'page-country'),
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
        padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 6, 6),
        decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(AdminTheme.radius * .6), border: Border.all(color: c.withValues(alpha: .45))),
        child: Row(children: [
          Icon(shared ? Icons.public_rounded : Icons.flag_rounded, size: 18, color: c),
          const SizedBox(width: 8),
          Expanded(child: Text(note, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
          if (key != null && !shared)
            TextButton(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 8)),
              onPressed: () => _reset(key),
              child: const Text('كما في كل الدول', style: TextStyle(fontSize: 12)),
            ),
        ]),
      ),
      Expanded(child: body),
    ]);
  }
}
