import 'business/debts_page.dart';
import '../core/ui_text.dart';
import '../core/app_icons.dart';

import '../main.dart';
import 'business/store_manager.dart';
import 'business/business_pages.dart' show BusinessModePage;
import 'chats_page.dart';
import 'jobs/cv_pages.dart' show CvLibraryPage;
import 'jobs_page.dart' show JobDetailPage;
import 'kyc_page.dart';
import 'notification_settings_page.dart';
import 'moderation/moderation_pages.dart' show ModeratorHubPage;
import 'notice_panel.dart';
import 'notice_view.dart';
import 'notify_access_widgets.dart';
import 'promote.dart';
import 'requests_pages.dart' show PurchaseRequestsPage;
import 'shared/uib_widgets.dart';
import 'support_page.dart';
import 'update_prompt.dart';

/// جرس الإشعارات مع عدّاد غير المقروء: يفتح نافذة منسدلة شفافة، أو الصفحة إن أوقفتها الإدارة.
class NotificationBell extends StatelessWidget {
  final HarajState st;
  final Color color;
  final double size;

  /// في الشريط العلوي: خلفيته وشارته من خانات «الجرس» في الإدارة.
  final bool top;
  const NotificationBell(this.st, {super.key, this.color = Colors.white, this.size = 24, this.top = false});

  @override
  Widget build(BuildContext context) {
    final unread = st.unreadNotifications;
    return IconButton(
      tooltip: 'الإشعارات',
      onPressed: () => setting('notices.panel', true)
          ? showNoticePanel(context, st)
          : Navigator.push(context, stateRoute(st, () => NotificationsPage(st))),
      icon: Badge(
        isLabelVisible: unread > 0,
        backgroundColor: top ? fineColor('pillBadgeInk') : null,
        textStyle: top ? TextStyle(fontSize: fine('pillBadge'), fontWeight: FontWeight.w700) : null,
        largeSize: top ? fine('pillBadge') + 5 : null,
        smallSize: top ? fine('pillBadge') - 1 : null,
        label: top && !fineOn('pillBadgeCount') ? null : Text(unread > 9 ? '9+' : '$unread'),
        child: _box(context, AppIcon(Icons.notifications_rounded, color: color, size: size)),
      ),
    );
  }

  Widget _box(BuildContext context, Widget bell) {
    final style = top ? fineText('pillBellBox') : 'none';
    if (style == 'none') return bell;
    final face = fineColor('pillBellBoxInk') ?? (style == 'raised' ? context.palette.primary : color.withValues(alpha: 0.16));
    return Container(
      padding: EdgeInsets.all(fine('pillBellPad')),
      decoration: BoxDecoration(
        shape: style == 'circle' ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: style == 'circle' ? null : BorderRadius.circular(size * 0.45),
        color: face,
        gradient: style == 'raised' ? LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(face, Colors.white, 0.3)!, face]) : null,
        boxShadow: style == 'raised' ? [BoxShadow(color: Color.lerp(face, Colors.black, 0.45)!, offset: const Offset(0, 3)), const BoxShadow(color: Color(0x40000000), blurRadius: 6, offset: Offset(0, 5))] : null,
      ),
      child: bell,
    );
  }
}

class NotificationsPage extends StatefulWidget {
  final HarajState st;
  const NotificationsPage(this.st, {super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> with BusyGuard, NotifyAccessWatcher<NotificationsPage> {
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await widget.st.fetchNotifications(silent: false);
      _error = null;
    } catch (e) {
      if (!mounted) return;
      _error = friendlyError(e);
      // القائمة المعروضة تبقى، والخطأ يظهر رسالةً فوقها.
      if (widget.st.notifications.isNotEmpty) showAppSnack(context, _error!, error: true);
    }
    widget.st.markNotificationsSeen();
    if (mounted) setState(() => _loading = false);
  }

  void _retry() {
    setState(() => _loading = true);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final p = context.palette;
    final Widget body;
    if (st.notifications.isEmpty && !_loading && _error != null) {
      body = StateView.error(_error!, _retry, scrollable: true);
    } else if (!st.liveMode || (st.notifications.isEmpty && !_loading)) {
      body = const StateView.empty(Icons.notifications_off_outlined, 'لا توجد إشعارات', scrollable: true);
    } else if (st.notifications.isEmpty) {
      body = const StateView.loading();
    } else {
      body = ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: st.notifications.length,
        separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
        itemBuilder: (_, i) {
          final n = st.notifications[i];
          final open = notificationTarget(context, st, n.kind, n.ref ?? '');
          final target = open == null ? null : () => guarded(open);
          if (n.isAd && target != null) return NoticeAdCard(st: st, n: n, onTap: target);
          return InkWell(
            onTap: target,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    backgroundColor: (noticeColor(n) ?? p.primary).withValues(alpha: 0.12),
                    child: Icon(noticeIcon(n.kind), color: noticeColor(n) ?? p.primary, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        RawText(n.title, style: context.txStrong),
                        if (n.body.isNotEmpty) RawText(n.body, style: context.txSub.copyWith(color: p.ink)),
                        const SizedBox(height: 4),
                        Text(formatAgo(n.at), style: context.txSub),
                      ],
                    ),
                  ),
                  if (target != null) Icon(Icons.chevron_right_rounded, color: p.muted),
                ],
              ),
            ),
          );
        },
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('الإشعارات'),
        actions: [
          if (st.canSyncWithServer)
            IconButton(
              tooltip: 'إعدادات الإشعارات',
              icon: const Icon(Icons.tune_rounded),
              onPressed: () => Navigator.push(context, stateRoute(st, () => NotificationSettingsPage(st))),
            ),
        ],
      ),
      body: Column(children: [
        if (!notifyAllowed) Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 0), child: NotifyBlockedNote(onEnable: enableNotify)),
        Expanded(child: st.liveMode ? AppRefresh(onRefresh: _load, child: body) : body),
      ]),
    );
  }
}

/// رمز نوع الإشعار.
IconData noticeIcon(String kind) => switch (kind) {
      'chat' => Icons.chat_rounded,
      'handover' => Icons.pin_rounded,
      'late' => Icons.timer_off_rounded,
      'monitor' => Icons.monitor_heart_rounded,
      'auction' => Icons.gavel_rounded,
      'kyc' => Icons.verified_user_rounded,
      'listing' => Icons.storefront_rounded,
      'comment' => Icons.mode_comment_rounded,
      'reaction' => Icons.thumb_up_alt_rounded,
      'wallet' => Icons.monetization_on_rounded,
      'cart' => Icons.shopping_bag_rounded,
      'request' || 'purchase' || 'shipping' => Icons.local_shipping_rounded,
      'debt' => Icons.menu_book_rounded,
      'partner' => Icons.business_center_rounded,
      'staff' => Icons.badge_rounded,
      'profile' => Icons.badge_rounded,
      'follow' => Icons.person_add_alt_1_rounded,
      'friend' => Icons.people_alt_rounded,
      'poke' => Icons.waving_hand_rounded,
      'support' => Icons.support_agent_rounded,
      'badge' => Icons.military_tech_rounded,
      'job' || 'jobs' || 'jobInvite' => Icons.work_rounded,
      _ => Icons.campaign_rounded,
    };

/// وجهة الإشعار حسب نوعه في الخادم، أو null لإشعار عام بلا شاشة.
/// يستعملها ضغط الإشعار داخل الصفحة ومن شاشة الجوال معاً.
Future<void> Function()? notificationTarget(BuildContext context, HarajState st, String kind, String id) {
  Future<void> Function() go(Widget Function() page) => () => Navigator.push(context, stateRoute(st, page));
  switch (kind) {
    case 'chat':
      if (id.isEmpty) return go(() => ChatsPage(st));
      final known = st.chats.where((t) => t.id == id);
      return go(() => ChatThreadPage(st, threadId: id, title: known.isEmpty ? 'محادثة' : known.first.otherName));
    // إشعار من الإدارة: تفاصيله وصورته وأزراره.
    case 'admin':
      return id.isEmpty ? null : () => openNotice(context, st, id);
    case 'kyc':
      return go(() => KycPage(st));
    case 'support':
      return go(() => SupportChatPage(st, ticketId: id));
    case 'wallet':
      return () async => openCoinStore(context, st);
    // إشعار إصدار جديد: من حدّث فعلاً لا وجهة له.
    case 'update':
      return st.updateAvailable || st.updateRequired ? () => openUpdateDownload(context, st) : null;
    case 'debt':
      return go(() => DebtsPage(st, openId: id));
    case 'badge' || 'profile':
      return () async => openAppScreen(st, 'profile');
    case 'jobs':
      return go(() => CvLibraryPage(st));
    case 'partner':
      return go(() => BusinessModePage(st));
    // «job» يستعمله الخادم للوظائف (معرّفها يبدأ بـ J) ولطلبات السائق.
    case 'job':
      return id.startsWith('J') ? go(() => JobDetailPage(st, jobId: id)) : go(() => BusinessModePage(st));
    case 'cart':
      return go(() => PurchaseRequestsPage(st, tab: 'cart', orderId: id));
    // دعوة عمل في متجر، أو خبر موظف لصاحب المتجر.
    case 'staff':
      return () async {
        await st.refreshAccountStatus();
        if (!context.mounted) return;
        final invited = st.storeWork['invites'] is List && (st.storeWork['invites'] as List).isNotEmpty;
        if (!invited && st.partnerStatus == 'approved' && st.partnerType != 'driver') {
          await Navigator.push(context, stateRoute(st, () => StoreManagerPage(st, ownerId: st.currentUserId)));
        } else {
          openAppScreen(st, 'profile');
        }
      };
    case 'purchase':
      return go(() => PurchaseRequestsPage(st));
    case 'request' || 'shipping':
      final mine = st.shippingRequests.any((r) => r.id == id);
      if (!mine && st.purchaseRequests.any((r) => r.id == id)) return go(() => PurchaseRequestsPage(st));
      // السائق يصله إلغاء مشوار ليس من طلباته.
      if (!mine && st.partnerStatus == 'approved') return go(() => BusinessModePage(st));
      return go(() => PurchaseRequestsPage(st, tab: 'shipping'));
    // رمز استلام أو تسليم لطلبية لم أطلبها أنا.
    case 'handover':
      return go(() => PurchaseRequestsPage(st, tab: 'shipping'));
    // تنبيه للمشرفين بمندوب متأخر.
    case 'late' || 'monitor':
      return go(() => ModeratorHubPage(st));
    case 'follow' || 'friend' || 'poke' || 'jobInvite':
      return id.isEmpty ? null : () async => openUserProfile(context, st, id);
    case 'auction' || 'listing' || 'comment' || 'reaction':
      final post = kind == 'comment' || kind == 'reaction';
      return id.isEmpty ? null : () => openListingById(context, st, id, post: post);
    default:
      return null;
  }
}
