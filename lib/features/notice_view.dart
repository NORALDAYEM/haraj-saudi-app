import '../core/ui_text.dart';
import '../main.dart';
import 'custom_content.dart' show openContentLink;
import 'experience/experience.dart' show AmbienceEffects;
import 'shared/uib_widgets.dart';

Color? noticeColor(AppNotification n) {
  final m = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(n.color);
  return m == null ? null : Color(int.parse('FF${m.group(1)}', radix: 16));
}

/// يفتح إشعار الإدارة بتفاصيله: من الجرس أو من شاشة الجوال (والقائمة قد لا تكون محمّلة بعد).
Future<void> openNotice(BuildContext context, HarajState st, String id) async {
  AppNotification? find() => st.notifications.where((n) => n.id == id).firstOrNull;
  if (find() == null) await st.fetchNotifications();
  final n = find();
  if (n == null || !context.mounted) return;
  await showUiaSheet<void>(context, builder: (_) => NoticeBody(st: st, n: n));
}

/// أزرار إشعار الإدارة. ما أُوقف قسمه لا يظهر زره.
class NoticeButtons extends StatelessWidget {
  final HarajState st;
  final AppNotification n;
  final VoidCallback? before;
  const NoticeButtons({super.key, required this.st, required this.n, this.before});

  @override
  Widget build(BuildContext context) {
    final list = n.buttons.where((b) => st.linkOn(b.action, b.value)).toList();
    if (list.isEmpty) return const SizedBox.shrink();
    final accent = noticeColor(n) ?? context.palette.primary;
    final host = Navigator.of(context, rootNavigator: true).context;
    void open(NoticeButton b) {
      before?.call();
      openContentLink(host, st, b.action, b.value);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, b) in list.indexed) ...[
        const SizedBox(height: 8),
        i == 0
            ? FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: ThemeData.estimateBrightnessForColor(accent) == Brightness.dark ? Colors.white : Colors.black,
                ),
                onPressed: () => open(b),
                child: RawText(b.text, textAlign: TextAlign.center),
              )
            : OutlinedButton(onPressed: () => open(b), child: RawText(b.text, textAlign: TextAlign.center)),
      ],
    ]);
  }
}

class NoticeBody extends StatelessWidget {
  final HarajState st;
  final AppNotification n;
  const NoticeBody({super.key, required this.st, required this.n});

  @override
  Widget build(BuildContext context) {
    final body = SheetBody(children: [
      if (n.imageUrl.isNotEmpty) ...[
        ClipRRect(borderRadius: BorderRadius.circular(18), child: NetworkPhoto(url: n.imageUrl, height: 190, width: double.infinity)),
        const SizedBox(height: 12),
      ],
      RawText(n.title, textAlign: TextAlign.center, style: context.txTitle.copyWith(color: noticeColor(n))),
      if (n.body.isNotEmpty) ...[
        const SizedBox(height: 6),
        RawText(n.body, textAlign: TextAlign.center, style: context.txBody),
      ],
      const SizedBox(height: 6),
      Text(formatAgo(n.at), textAlign: TextAlign.center, style: context.txSub),
      NoticeButtons(st: st, n: n, before: () => Navigator.pop(context)),
      const SizedBox(height: 8),
    ]);
    if (n.effect.isEmpty) return body;
    return Stack(children: [
      body,
      Positioned.fill(
        child: IgnorePointer(child: AmbienceEffects(cfg: {'enabled': true, 'type': n.effect, 'density': 40, 'speed': 1, 'size': 1, 'opacity': 0.8})),
      ),
    ]);
  }
}

/// بطاقة إعلان داخل صفحة الإشعارات: صورة كبيرة ونص وأزرار.
class NoticeAdCard extends StatelessWidget {
  final HarajState st;
  final AppNotification n;
  final VoidCallback onTap;
  const NoticeAdCard({super.key, required this.st, required this.n, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final accent = noticeColor(n) ?? p.gold;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Material(
        color: p.card,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: accent.withValues(alpha: 0.6))),
        child: InkWell(
          onTap: onTap,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (n.imageUrl.isNotEmpty) NetworkPhoto(url: n.imageUrl, height: 150, width: double.infinity),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                RawText(n.title, style: context.txStrong),
                if (n.body.isNotEmpty) RawText(n.body, maxLines: 3, overflow: TextOverflow.ellipsis, style: context.txSub.copyWith(color: p.ink)),
                const SizedBox(height: 4),
                Text(formatAgo(n.at), style: context.txSub),
                NoticeButtons(st: st, n: n),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
