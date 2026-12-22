/// العناصر المشتركة لشاشات الدردشة والملف والمتاجر والمزادات والدخول.
/// الحالات والأزرار وعناوين الأقسام والوسوم تأتي من [uia_widgets.dart]، وهنا ما يخص الأشخاص والعملات فقط.
library;

import '../../core/ui_text.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../main.dart';
import '../auctions_page.dart' show AuctionDetailPage;
import '../ui_kit.dart';
import '../user_profile_page.dart' show UserProfilePage;
import 'uia_widgets.dart';

export 'uia_widgets.dart';

/// ينفذ عملية واحدة في كل مرة: يمنع الضغط المزدوج ويعرض خطأ الخادم.
mixin BusyGuard<T extends StatefulWidget> on State<T> {
  bool busy = false;

  Future<void> guarded(Future<void> Function() job, {void Function(Object e)? onError}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await job();
    } catch (e) {
      if (mounted) onError == null ? showAppSnack(context, friendlyError(e), error: true) : onError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

/// مؤشر انتظار صغير داخل زر أو سطر.
class BusyDot extends StatelessWidget {
  final double size;
  final Color? color;
  const BusyDot({super.key, this.size = 20, this.color});

  @override
  Widget build(BuildContext context) =>
      SizedBox.square(dimension: size, child: CircularProgressIndicator(strokeWidth: 2, color: color));
}

/// نقطة خضراء تدل على أن المستخدم متصل الآن.
class OnlineDot extends StatelessWidget {
  final double size;
  const OnlineDot({super.key, this.size = 12});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: context.palette.success,
          shape: BoxShape.circle,
          border: Border.all(color: context.palette.card, width: 2),
        ),
      );
}

/// صورة شخص مع نقطة الاتصال.
class PersonAvatar extends StatelessWidget {
  final String source;
  final String name;
  final double radius;
  final bool online;
  final bool ring;
  const PersonAvatar(
      {super.key, required this.source, required this.name, this.radius = 24, this.online = false, this.ring = false});

  @override
  Widget build(BuildContext context) => Stack(
        clipBehavior: Clip.none,
        children: [
          AppAvatar(source: source, name: name, radius: radius, ring: ring),
          if (online) const PositionedDirectional(bottom: 0, end: 0, child: OnlineDot(size: 14)),
        ],
      );
}

/// صف شخص موحد (صديق، متابع، مزايد، طلب صداقة): الاسم سطر واحد بعلامة التوثيق،
/// والأزرار الجانبية بعرضها الطبيعي، و[below] لأزرار تحتاج سطراً كاملاً.
class PersonRow extends StatelessWidget {
  final Widget avatar;
  final String name;
  final bool verified;
  final String? subtitle;
  final Color? subtitleColor;
  final List<Widget> trailing;
  final Widget? below;
  final VoidCallback? onTap;
  const PersonRow({
    super.key,
    required this.avatar,
    required this.name,
    this.verified = false,
    this.subtitle,
    this.subtitleColor,
    this.trailing = const [],
    this.below,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    avatar,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          NameLine(name, verified: verified),
                          if (subtitle != null) Text(subtitle!, style: context.txSub.copyWith(color: subtitleColor)),
                        ],
                      ),
                    ),
                    if (trailing.isNotEmpty) const SizedBox(width: 8),
                    ...trailing,
                  ],
                ),
              ),
              if (below != null) below!,
            ],
          ),
        ),
      );
}

/// اسم مستخدم في سطر واحد مع علامة التوثيق ملاصقة له.
class NameLine extends StatelessWidget {
  final String name;
  final bool verified;
  final TextStyle? style;
  const NameLine(this.name, {super.key, this.verified = false, this.style});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
              child: RawText(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: style ?? context.txStrong)),
          if (verified) ...[
            const SizedBox(width: 4),
            Icon(Icons.verified_rounded, color: context.palette.verifiedBlue, size: 16, semanticLabel: 'موثّق'),
          ],
        ],
      );
}

/// تأكيد الحظر: نص واحد في كل الشاشات.
Future<bool> confirmBlock(BuildContext context, String name) => confirmAction(
      context,
      title: 'حظر $name؟',
      body: 'تُلغى الصداقة والمتابعة، ولا يرى أي منكما إعلانات الآخر أو تعليقاته أو ملفه، ولا يستطيع مراسلتك.',
      ok: 'حظر',
      cancel: 'تراجع',
      danger: true,
    );

/// يحظر المستخدم ثم يزيل إعلاناته ومحادثاته من القوائم الحالية.
Future<void> blockUser(HarajState st, String userId) async {
  await st.api.post('/api/users/${Uri.encodeComponent(userId)}/block', {});
  st.fetchListings();
  st.fetchChats();
}

/// يفتح ملف مستخدم من أي قائمة.
void openUserProfile(BuildContext context, HarajState st, String userId, {String name = '', String avatar = ''}) {
  if (userId.isEmpty) return;
  Navigator.push(context, stateRoute(st, () => UserProfilePage(st, userId: userId, name: name, avatar: avatar)));
}

/// يفتح رابطاً خارج التطبيق، ويخبر المستخدم إن تعذر فتحه.
Future<void> openExternal(BuildContext context, String url) async {
  var ok = false;
  try {
    ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok && context.mounted) showAppSnack(context, 'تعذر فتح الرابط', error: true);
}

/// يجلب الإعلان من الخادم ثم يفتح صفحته، أو صفحة المزاد إن كان مزاداً ([post] تفتح صفحة الإعلان وتعليقاته دائماً).
Future<void> openListingById(BuildContext context, HarajState st, String id, {bool post = false}) async {
  try {
    final l = await st.fetchListing(id);
    if (l == null || !context.mounted) return;
    await Navigator.push(
      context,
      stateRoute(st, () => l.isAuction && !post ? AuctionDetailPage(st, l) : ListingDetailPage(st, l)),
    );
  } catch (e) {
    if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
  }
}

// ─────────────────────────── متجر الزينة والأرقام (واجهة داكنة) ───────────────────────────

/// ألوان متجر الزينة الثابتة: الواجهة داكنة دائماً لتبرز القطع المتحركة.
abstract final class StoreTone {
  static const bg = Color(0xFF0B0718);
  static const top = Color(0xFF241550);
  static const bottom = Color(0xFF0E0A1F);
  static const gold = CoinsPill.gold;
  static const onGold = Color(0xFF3B2A00);
  static const violet = Color(0xFF7C3AED);
  static const green = Color(0xFF34D399);
  static const red = Color(0xFFF87171);
  static const stage = LinearGradient(colors: [Color(0xFF2E1065), Color(0xFF120B2B), Color(0xFF1E1B4B)]);
}

/// يطبق الثيم الداكن داخل المتجر، فتصبح العناصر المشتركة (الحالات، الحقول، الأزرار) مقروءة على خلفيته.
class StoreTheme extends StatelessWidget {
  final HarajState st;
  final Widget child;
  const StoreTheme({super.key, required this.st, required this.child});

  @override
  Widget build(BuildContext context) {
    final t = applyGlass(st.buildTheme(st.themePreset, Brightness.dark), st);
    final p =
        t.extension<HarajPalette>()!.copyWith(primary: StoreTone.gold, gold: StoreTone.gold, card: StoreTone.bottom);
    return Theme(
      data: t.copyWith(
        extensions: [...t.extensions.values.where((e) => e is! HarajPalette), p],
        progressIndicatorTheme: const ProgressIndicatorThemeData(color: StoreTone.gold),
      ),
      child: child,
    );
  }
}

/// بطاقة قطعة في المتجر: تدرج داكن وإطار بلون الندرة، ذهبي عند الاستخدام.
class StoreCard extends StatelessWidget {
  final Widget child;
  final Color accent;
  final bool selected;
  final VoidCallback? onTap;
  const StoreCard({super.key, required this.child, required this.accent, this.selected = false, this.onTap});

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [StoreTone.top, StoreTone.bottom]),
          border:
              Border.all(color: selected ? StoreTone.gold : accent.withValues(alpha: 0.6), width: selected ? 2 : 1.2),
          boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.2), blurRadius: 12)],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(12), child: child),
          ),
        ),
      );
}

/// زر المتجر: السعر بالعملة الذهبية، أو نص حالة. الارتفاع يتبع حجم الخط.
class StoreButton extends StatelessWidget {
  final String label;
  final int? coins;
  final IconData? icon;
  final bool busy;
  final Color color;
  final VoidCallback? onPressed;
  const StoreButton(
      {super.key,
      required this.label,
      this.coins,
      this.icon,
      this.busy = false,
      this.color = StoreTone.gold,
      this.onPressed});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: color,
            foregroundColor: color == StoreTone.gold || color == StoreTone.green ? StoreTone.onGold : Colors.white,
            minimumSize: const Size.fromHeight(48),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          ),
          onPressed: busy ? null : onPressed,
          child: busy
              ? const BusyDot()
              : Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  children: [
                    if (icon != null) Icon(icon, size: 18),
                    if (label.isNotEmpty) Text(label, textAlign: TextAlign.center),
                    if (coins != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [Text('$coins'), const SizedBox(width: 4), const GoldCoin3D(size: 18)],
                      ),
                  ],
                ),
        ),
      );
}
