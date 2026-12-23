import '../core/ui_text.dart';

import '../main.dart';
import 'business/business_pages.dart' show BusinessModePage;
import 'chats_page.dart';
import 'jobs/cv_pages.dart' show CvLibraryPage;
import 'jobs_page.dart' show JobDetailPage;
import 'kyc_page.dart';
import 'requests_pages.dart' show PurchaseRequestsPage, ShippingRequestsPage;
import 'shared/uib_widgets.dart';
import 'support_page.dart';

/// جرس الإشعارات مع عدّاد غير المقروء.
class NotificationBell extends StatelessWidget {
  final HarajState st;
  final Color color;
  const NotificationBell(this.st, {super.key, this.color = Colors.white});

  @override
  Widget build(BuildContext context) {
    final unread = st.unreadNotifications;
    return IconButton(
      tooltip: 'الإشعارات',
      onPressed: () => Navigator.push(context, stateRoute(st, () => NotificationsPage(st))),
      icon: Badge(
        isLabelVisible: unread > 0,
        label: Text(unread > 9 ? '9+' : '$unread'),
        child: Icon(Icons.notifications_none_rounded, color: color),
      ),
    );
  }
}

class NotificationsPage extends StatefulWidget {
  final HarajState st;
  const NotificationsPage(this.st, {super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> with BusyGuard {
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

  IconData _icon(String kind) => switch (kind) {
        'chat' => Icons.chat_rounded,
        'auction' => Icons.gavel_rounded,
        'kyc' => Icons.verified_user_rounded,
        'listing' => Icons.storefront_rounded,
        'comment' => Icons.mode_comment_rounded,
        'reaction' => Icons.thumb_up_alt_rounded,
        'wallet' => Icons.monetization_on_rounded,
        'request' || 'purchase' || 'shipping' => Icons.local_shipping_rounded,
        'partner' => Icons.business_center_rounded,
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
  VoidCallback? _target(AppNotification n) {
    final st = widget.st;
    final id = n.ref ?? '';
    VoidCallback go(Widget Function() page) => () => Navigator.push(context, stateRoute(st, page));
    switch (n.kind) {
      case 'chat':
        return go(() => ChatsPage(st));
      case 'kyc':
        return go(() => KycPage(st));
      case 'support':
        return go(() => SupportChatPage(st));
      case 'wallet':
        return () => openAppScreen(st, 'coins');
      case 'badge' || 'profile':
        return () => openAppScreen(st, 'profile');
      case 'jobs':
        return go(() => CvLibraryPage(st));
      case 'partner':
        return go(() => BusinessModePage(st));
      // «job» يستعمله الخادم للوظائف (معرّفها يبدأ بـ J) ولطلبات السائق.
      case 'job':
        return id.startsWith('J') ? go(() => JobDetailPage(st, jobId: id)) : go(() => BusinessModePage(st));
      case 'purchase':
        return go(() => PurchaseRequestsPage(st));
      case 'request' || 'shipping':
        final mine = st.shippingRequests.any((r) => r.id == id);
        if (!mine && st.purchaseRequests.any((r) => r.id == id)) return go(() => PurchaseRequestsPage(st));
        // السائق يصله إلغاء مشوار ليس من طلباته.
        if (!mine && st.partnerStatus == 'approved') return go(() => BusinessModePage(st));
        return go(() => ShippingRequestsPage(st));
      case 'follow' || 'friend' || 'poke' || 'jobInvite':
        return id.isEmpty ? null : () => openUserProfile(context, st, id);
      case 'auction' || 'listing' || 'comment' || 'reaction':
        final post = n.kind == 'comment' || n.kind == 'reaction';
        return id.isEmpty ? null : () => guarded(() => openListingById(context, st, id, post: post));
      default:
        return null;
    }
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
          final target = _target(n);
          return InkWell(
            onTap: target,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    backgroundColor: p.primary.withValues(alpha: 0.12),
                    child: Icon(_icon(n.kind), color: p.primary, size: 20),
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
      appBar: AppBar(title: const Text('الإشعارات')),
      body: st.liveMode ? RefreshIndicator(onRefresh: _load, child: body) : body,
    );
  }
}
