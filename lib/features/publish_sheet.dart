import '../core/app_icons.dart';
import '../core/custom_content.dart';
import '../core/ui_text.dart';
import '../main.dart';
import 'home_banners.dart';
import 'jobs_page.dart';
import 'requests_pages.dart' show ensureSignedIn;
import 'shared/uia_widgets.dart';

/// ما يمكن نشره الآن غير إعلانات الأقسام، حسب ما تشغّله الإدارة.
/// السيرة الذاتية ليست نشراً: مكانها حساب المستخدم، ويقدّمها عند التقديم على وظيفة.
/// إعلان الوظيفة يحتاج نافذة اختيار نوعه في مكانين (زر الإضافة وصفحة الوظائف)، وهذا مصدرهما الواحد.
List<String> publishKinds(HarajState st, {bool jobsOnly = false}) => [
      if (!jobsOnly && st.may('publish') && st.enableAuctions && st.control.visibleIds('add.fields').contains('auction')) 'auction',
      if (st.may('postJob')) ...st.jobKinds,
    ];

/// زر النشر الواحد: يختار المستخدم القسم أو النوع، فيُفتح نموذجه ويُنشر في قسمه.
/// [onListing] يفتح نموذج الإعلان بقسمه (فارغ = بلا تحديد). [section] القسم الرئيسي المفتوح، فيُعرض ما يخصه وحده.
Future<void> openPublish(BuildContext context, HarajState st, {MainSection? section, required void Function(String category, bool auction) onListing}) async {
  if (!await ensureSignedIn(context, st) || !context.mounted) return;
  if (st.viewingAway) return _backHome(context, st);
  final own = section == null || section.kind != 'market' ? null : [for (final id in section.items) if (id != 'auctions') id];
  // الوظائف لها قسمها الرئيسي، فلا تتكرر في زر الإعلانات إلا إن أخفته الإدارة.
  final jobsApart = own != null && st.mains.any((m) => m.kind == 'jobs');
  final rules = section?.publish ?? const PublishRules();
  if (section?.kind == 'market' && !rules.allowed) return showAppSnack(context, publishRefusal(rules), error: true);
  final categories = st.may('publish') ? [for (final c in st.shownCategories) if (c.id != 'auctions' && !st.control.isStore(c.id) && (own == null || own.contains(c.id)) && st.publishRules(c.id).allowed) c] : const <CategoryItem>[];
  // «النموذج مباشرة»: القسم الفرعي المفتوح أو الأول، ويتغير من داخل النموذج.
  if (rules.direct && categories.isNotEmpty) return onListing((categories.where((c) => c.id == st.catId).firstOrNull ?? categories.first).id, false);
  final pick = section?.kind == 'jobs'
      ? await pickJobKind(context, st)
      : await _pick(
          context,
          st,
          title: rules.title.isEmpty ? 'ماذا تريد أن تنشر؟' : rules.title,
          kinds: [for (final k in publishKinds(st)) if (k == 'auction' ? rules.auction : !jobsApart) k],
          categories: categories,
        );
  if (pick == null || !context.mounted) return;
  switch (pick) {
    case 'offer' || 'seeker':
      if (await editJob(context, st, pick) && context.mounted) {
        await Navigator.push(context, stateRoute(st, () => JobsPage(st, tab: pick)));
      }
    case 'auction':
      onListing(own?.firstOrNull ?? '', true);
    default:
      onListing(pick.substring(4), false);
  }
}

/// سبب المنع من النشر في قسم حصرته الإدارة. الخادم يفحصه أيضاً.
String publishRefusal(PublishRules r) => switch (r.who) {
      'business' => uiText('النشر في هذا القسم لحسابات الأعمال المعتمدة.')!,
      'trusted' => uiText('النشر في هذا القسم للحسابات الموثقة أو حسابات الأعمال.')!,
      _ => uiText('النشر في هذا القسم للحسابات الموثقة. وثّق حسابك أولاً.')!,
    };

/// وظيفة شاغرة أو باحث عن عمل.
Future<String?> pickJobKind(BuildContext context, HarajState st) async {
  final kinds = publishKinds(st, jobsOnly: true);
  return kinds.length < 2 ? kinds.firstOrNull : _pick(context, st, title: 'أضف إعلاناً', kinds: kinds);
}

Future<bool> editJob(BuildContext context, HarajState st, String kind) async {
  if (st.viewingAway) {
    await _backHome(context, st);
    return false;
  }
  if (!context.mounted) return false;
  return await Navigator.push<bool>(context, stateRoute(st, () => JobEditorPage(st, kind: kind))) == true;
}

/// النشر يكون في دولة صاحبه بأقسامها وأسعارها، فيعود إليها قبل أن يبدأ.
Future<void> _backHome(BuildContext context, HarajState st) async {
  showAppSnack(context, 'تنشر في دولتك فقط. عدنا بك إليها، اضغط النشر مرة أخرى.');
  await st.showCountry(st.countryIso);
}

Future<String?> _pick(BuildContext context, HarajState st, {required String title, required List<String> kinds, List<CategoryItem> categories = const []}) {
  // تكلفة نشر الوظيفة من الخادم.
  final meta = kinds.contains('offer') ? JobsMeta.load(st) : Future.value(JobsMeta.instance);
  return showUiaSheet<String>(
    context,
    builder: (ctx) {
      final p = ctx.palette;
      final width = 84 * MediaQuery.textScalerOf(ctx).scale(1).clamp(1.0, 1.4);
      String price(int cost) => cost > 0 ? '$cost عملة' : 'مجاناً';
      return FutureBuilder<JobsMeta>(
        future: meta,
        initialData: JobsMeta.instance,
        builder: (ctx, snap) {
          final m = snap.data ?? JobsMeta.instance;
          return SheetBody(title: title, children: [
            if (categories.isNotEmpty) ...[
              Text('إعلان في قسم', style: ctx.txStrong),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 12,
                children: [
                  for (final c in categories)
                    CategoryTile(
                      size: 60,
                      width: width,
                      label: c.name,
                      icon: c.icon,
                      iconUrl: c.iconUrl,
                      shape: st.categoryIconShape,
                      selected: false,
                      onTap: () => Navigator.pop(ctx, 'cat:${c.id}'),
                    ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            for (final k in kinds)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: p.primary.withValues(alpha: 0.12),
                    child: AppIcon(
                      switch (k) {
                        'auction' => Icons.gavel_rounded,
                        'offer' => Icons.work_rounded,
                        _ => Icons.person_search_rounded,
                      },
                      color: p.primary,
                    ),
                  ),
                  title: switch (k) {
                    'auction' => Text('مزاد', style: ctx.txStrong),
                    'offer' => Text('أعلن عن وظيفة شاغرة', style: ctx.txStrong),
                    _ => Text('أعلن أنك تبحث عن عمل', style: ctx.txStrong),
                  },
                  subtitle: switch (k) {
                    'auction' => Text('يتنافس المشترون على أعلى سعر', style: ctx.txSub),
                    'offer' => Text('لأصحاب العمل والشركات • ${price(m.postCost)}', style: ctx.txSub),
                    _ => Text('يراك أصحاب العمل ويتواصلون معك • ${price(m.seekerPostCost)}', style: ctx.txSub),
                  },
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(ctx, k),
                ),
              ),
          ]);
        },
      );
    },
  );
}
