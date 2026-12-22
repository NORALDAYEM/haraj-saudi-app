import 'package:flutter/material.dart';

import '../main.dart';
import 'auctions_page.dart';
import 'chats_page.dart';
import 'jobs_page.dart' show JobDetailPage;
import 'kyc_page.dart';
import 'support_page.dart';
import 'user_profile_page.dart';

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

class _NotificationsPageState extends State<NotificationsPage> {
  @override
  void initState() {
    super.initState();
    widget.st.fetchNotifications().whenComplete(widget.st.markNotificationsSeen);
  }

  IconData _icon(String kind) => switch (kind) {
        'chat' => Icons.chat_rounded,
        'auction' => Icons.gavel_rounded,
        'kyc' => Icons.verified_user_rounded,
        'listing' => Icons.storefront_rounded,
        'wallet' => Icons.monetization_on_rounded,
        'request' => Icons.local_shipping_rounded,
        'follow' => Icons.person_add_alt_1_rounded,
        'friend' => Icons.people_alt_rounded,
        'poke' => Icons.waving_hand_rounded,
        'support' => Icons.support_agent_rounded,
        'badge' => Icons.military_tech_rounded,
        'job' || 'jobInvite' => Icons.work_rounded,
        _ => Icons.campaign_rounded,
      };

  Future<void> _open(AppNotification n) async {
    final st = widget.st;
    switch (n.kind) {
      case 'chat':
        Navigator.push(context, stateRoute(st, () => ChatsPage(st)));
      case 'kyc':
        Navigator.push(context, stateRoute(st, () => KycPage(st)));
      case 'support':
        Navigator.push(context, stateRoute(st, () => SupportChatPage(st)));
      case 'job':
        final jobId = n.ref;
        if (jobId != null) {
          Navigator.push(context, stateRoute(st, () => JobDetailPage(st, jobId: jobId)));
        }
      case 'follow':
      case 'friend':
      case 'poke':
      case 'jobInvite':
        final id = n.ref;
        if (id != null) {
          Navigator.push(context, stateRoute(st, () => UserProfilePage(st, userId: id)));
        }
      case 'auction':
      case 'listing':
        final id = n.ref;
        if (id == null) return;
        try {
          final l = await st.fetchListing(id);
          if (l == null || !mounted) return;
          Navigator.push(
            context,
            stateRoute(st, () => l.isAuction ? AuctionDetailPage(st, l) : ListingDetailPage(st, l)),
          );
        } catch (e) {
          if (mounted) showAppSnack(context, friendlyError(e), error: true);
        }
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(title: const Text('الإشعارات')),
      body: !st.liveMode
          ? Center(child: Text('لا توجد إشعارات', style: TextStyle(color: p.muted)))
          : RefreshIndicator(
              onRefresh: st.fetchNotifications,
              child: st.notifications.isEmpty
                  ? ListView(children: [
                      const SizedBox(height: 140),
                      Icon(Icons.notifications_off_outlined, size: 56, color: p.muted),
                      const SizedBox(height: 8),
                      Text('لا توجد إشعارات', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                    ])
                  : ListView.separated(
                      itemCount: st.notifications.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final n = st.notifications[i];
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: p.primary.withValues(alpha: 0.12),
                            child: Icon(_icon(n.kind), color: p.primary),
                          ),
                          title: Text(n.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(n.body.isEmpty ? formatAgo(n.at) : '${n.body}\n${formatAgo(n.at)}'),
                          isThreeLine: n.body.isNotEmpty,
                          onTap: () => _open(n),
                        );
                      },
                    ),
            ),
    );
  }
}
