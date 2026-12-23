import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/ui_text.dart';
import '../main.dart';
import 'shared/uia_widgets.dart';
import 'ui_kit.dart';

/// يبدأ تنزيل آخر إصدار من رابطه المباشر.
Future<void> openUpdateDownload(BuildContext context, HarajState st) async {
  var ok = false;
  try {
    ok = await launchUrl(Uri.parse(st.updateLink), mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok && context.mounted) showAppSnack(context, 'تعذر فتح رابط التحديث على هذا الجهاز', error: true);
}

String _laterKey(int build) => 'update_later_$build';

/// هل حان عرض رسالة التحديث؟ من ضغط «لاحقاً» يُذكَّر بعد المدة التي تحددها الإدارة.
Future<bool> updatePromptDue(int build, {DateTime? now}) async {
  final prefs = await SharedPreferences.getInstance();
  final at = prefs.getInt(_laterKey(build));
  if (at == null) return true;
  final passed = (now ?? DateTime.now()).difference(DateTime.fromMillisecondsSinceEpoch(at));
  return passed.isNegative || passed >= Duration(hours: setting('update.remindHours', 24));
}

/// رسالة «تحديث جديد» بالشكل الذي اختارته الإدارة: نافذة أو بطاقة من الأسفل أو شاشة كاملة.
Future<void> showUpdatePrompt(BuildContext context, HarajState st) async {
  final build = st.latestBuild;
  await (await SharedPreferences.getInstance()).setInt(_laterKey(build), DateTime.now().millisecondsSinceEpoch);
  if (!context.mounted) return;
  switch (setting('update.style', 'sheet')) {
    case 'dialog':
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: UpdateBody(st: st))),
      );
    case 'full':
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => Scaffold(
            body: AppBackground(
              st: st,
              child: SafeArea(
                child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: UpdateBody(st: st))),
              ),
            ),
          ),
        ),
      );
    default:
      await showUiaSheet<void>(context, builder: (_) => SheetBody(children: [UpdateBody(st: st)]));
  }
}

class UpdateBody extends StatelessWidget {
  final HarajState st;
  const UpdateBody({super.key, required this.st});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final notes = [
      for (final line in st.releaseNotes.split('\n'))
        if (line.trim().isNotEmpty) line.trim().replaceFirst(RegExp(r'^[•\-\*]\s*'), ''),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: AppLogo(st: st, size: 68, framed: true)),
        const SizedBox(height: 14),
        Text(st.updateTitle.isNotEmpty ? st.updateTitle : 'تحديث جديد متاح', textAlign: TextAlign.center, style: context.txTitle),
        const SizedBox(height: 6),
        Center(
          child: TagChip(st.latestVersionName.isNotEmpty ? 'الإصدار ${st.latestVersionName}' : 'الإصدار ${st.latestBuild}'),
        ),
        const SizedBox(height: 12),
        Text(
          st.updateMessage.isNotEmpty ? st.updateMessage : 'نسخة أحدث بتحسينات وإصلاحات. ثبّتها فوق الحالية دون حذفها، وتبقى بياناتك كما هي.',
          textAlign: TextAlign.center,
          style: context.txBody.copyWith(color: p.muted),
        ),
        if (notes.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('الجديد في هذا الإصدار', style: context.txStrong),
          const SizedBox(height: 4),
          for (final n in notes)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.check_circle_rounded, size: 18, color: p.success),
                const SizedBox(width: 8),
                Expanded(child: Text(n, style: context.txBody)),
              ]),
            ),
        ],
        const SizedBox(height: 18),
        BusyButton(
          onPressed: () async {
            Navigator.pop(context);
            await openUpdateDownload(context, st);
          },
          icon: Icons.download_rounded,
          label: 'تحديث الآن',
        ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('لاحقاً')),
      ],
    );
  }
}
