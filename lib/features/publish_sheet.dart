import '../core/app_icons.dart';
import '../core/ui_text.dart';
import '../main.dart';
import 'home_banners.dart';
import 'jobs/cv_pages.dart';
import 'jobs_page.dart';
import 'requests_pages.dart' show ensureSignedIn;
import 'shared/uia_widgets.dart';

/// ما يمكن نشره الآن غير إعلانات الأقسام، حسب ما تشغّله الإدارة.
/// إعلان الوظيفة يحتاج نافذة اختيار نوعه في مكانين (زر الإضافة وصفحة الوظائف)، وهذا مصدرهما الواحد.
List<String> publishKinds(HarajState st, {bool jobsOnly = false}) => [
      if (!jobsOnly && st.may('publish') && st.enableAuctions && st.control.visibleIds('add.fields').contains('auction')) 'auction',
      if (st.enableJobs && st.may('postJob')) ...['offer', if (st.shows('jobs.seekers')) 'seeker'],
      if (!jobsOnly && st.enableJobs && st.may('addCv')) 'cv',
    ];

/// زر النشر الواحد: يختار المستخدم القسم أو النوع، فيُفتح نموذجه ويُنشر في قسمه.
/// [onListing] يفتح نموذج الإعلان بقسمه (فارغ = بلا تحديد).
Future<void> openPublish(BuildContext context, HarajState st, {required void Function(String category, bool auction) onListing}) async {
  if (!await ensureSignedIn(context, st) || !context.mounted) return;
  final pick = await _pick(context, st, title: 'ماذا تريد أن تنشر؟', kinds: publishKinds(st), categories: st.may('publish'));
  if (pick == null || !context.mounted) return;
  switch (pick) {
    case 'offer' || 'seeker':
      if (await editJob(context, st, pick) && context.mounted) {
        await Navigator.push(context, stateRoute(st, () => JobsPage(st, tab: pick)));
      }
    case 'cv':
      final saved = await Navigator.push<bool>(context, stateRoute(st, () => CvEditorPage(st)));
      if (saved == true && context.mounted) await Navigator.push(context, stateRoute(st, () => CvLibraryPage(st)));
    case 'auction':
      onListing('', true);
    default:
      onListing(pick.substring(4), false);
  }
}

/// وظيفة شاغرة أو باحث عن عمل.
Future<String?> pickJobKind(BuildContext context, HarajState st) async {
  final kinds = publishKinds(st, jobsOnly: true);
  return kinds.length < 2 ? kinds.firstOrNull : _pick(context, st, title: 'أضف إعلاناً', kinds: kinds);
}

Future<bool> editJob(BuildContext context, HarajState st, String kind) async =>
    await Navigator.push<bool>(context, stateRoute(st, () => JobEditorPage(st, kind: kind))) == true;

Future<String?> _pick(BuildContext context, HarajState st, {required String title, required List<String> kinds, bool categories = false}) {
  // تكلفة نشر الوظيفة من الخادم.
  final meta = kinds.contains('offer') ? JobsMeta.load(st) : Future.value(JobsMeta.instance);
  return showUiaSheet<String>(
    context,
    builder: (ctx) {
      final p = ctx.palette;
      final cats = [for (final c in st.shownCategories) if (c.id != 'auctions') c];
      final width = 84 * MediaQuery.textScalerOf(ctx).scale(1).clamp(1.0, 1.4);
      String price(int cost) => cost > 0 ? '$cost عملة' : 'مجاناً';
      return FutureBuilder<JobsMeta>(
        future: meta,
        initialData: JobsMeta.instance,
        builder: (ctx, snap) {
          final m = snap.data ?? JobsMeta.instance;
          return SheetBody(title: title, children: [
            if (categories) ...[
              Text('إعلان في قسم', style: ctx.txStrong),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 12,
                children: [
                  for (final c in cats)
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
                        'seeker' => Icons.person_search_rounded,
                        _ => Icons.description_rounded,
                      },
                      color: p.primary,
                    ),
                  ),
                  title: switch (k) {
                    'auction' => Text('مزاد', style: ctx.txStrong),
                    'offer' => Text('أعلن عن وظيفة شاغرة', style: ctx.txStrong),
                    'seeker' => Text('أعلن أنك تبحث عن عمل', style: ctx.txStrong),
                    _ => Text('سيرة ذاتية', style: ctx.txStrong),
                  },
                  subtitle: switch (k) {
                    'auction' => Text('يتنافس المشترون على أعلى سعر', style: ctx.txSub),
                    'offer' => Text('لأصحاب العمل والشركات • ${price(m.postCost)}', style: ctx.txSub),
                    'seeker' => Text('يراك أصحاب العمل ويتواصلون معك • ${price(m.seekerPostCost)}', style: ctx.txSub),
                    _ => Text('للتقديم بها على الوظائف', style: ctx.txSub),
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
