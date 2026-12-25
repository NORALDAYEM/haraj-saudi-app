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
                    all ? (s.scoped ? 'اختر دولة لتعديل تطبيقها' : 'التعديل يصل لكل دولة لم تُخصَّص لها قيمة') : 'التعديل لهذه الدولة وحدها',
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
