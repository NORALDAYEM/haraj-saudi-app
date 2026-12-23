import 'dart:ui' show ImageFilter;

import '../core/ui_text.dart';
import '../main.dart';
import 'notification_settings_page.dart';
import 'notifications_page.dart';
import 'notice_view.dart' show noticeColor;
import 'notify_access_widgets.dart';
import 'shared/uib_widgets.dart';

/// نافذة الجرس: تنزل من أعلى الشاشة شبه شفافة وخلفها التطبيق مضبب. شكلها كله من الاستوديو («نافذة الجرس»).
Future<void> showNoticePanel(BuildContext host, HarajState st) => showGeneralDialog<void>(
      context: host,
      useRootNavigator: false,
      barrierDismissible: true,
      barrierLabel: 'إغلاق',
      barrierColor: Colors.black.withValues(alpha: fine('bellDim')),
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => ListenableBuilder(listenable: st, builder: (_, __) => _NoticePanel(st: st, host: host)),
      transitionBuilder: (_, a, __, child) {
        final t = CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
        return FadeTransition(
          opacity: t,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, -0.08), end: Offset.zero).animate(t),
            child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(t), alignment: Alignment.topCenter, child: child),
          ),
        );
      },
    );

class _NoticePanel extends StatefulWidget {
  final HarajState st;
  /// الشاشة التي فُتحت منها النافذة: وجهات الإشعارات تُفتح فوقها.
  final BuildContext host;
  const _NoticePanel({required this.st, required this.host});

  @override
  State<_NoticePanel> createState() => _NoticePanelState();
}

class _NoticePanelState extends State<_NoticePanel> with NotifyAccessWatcher<_NoticePanel> {
  HarajState get st => widget.st;
  bool _loading = true;
  String? _error;
  /// الجديد وقت الفتح يبقى مميزاً بعد تعليمه مقروءاً.
  late final DateTime? _seen = st.notificationsSeenAt;

  @override
  void initState() {
    super.initState();
    _seen;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (st.liveMode) await st.fetchNotifications(silent: false);
    } catch (e) {
      _error = friendlyError(e);
    }
    if (!mounted) return;
    st.markNotificationsSeen();
    setState(() => _loading = false);
  }

  void _go(Future<void> Function()? open) {
    Navigator.pop(context);
    if (open != null && widget.host.mounted) open();
  }

  void _page(Widget Function() page) => _go(() => Navigator.push(widget.host, stateRoute(st, page)));

  Widget _row(AppNotification n) {
    final p = context.palette;
    final tint = noticeColor(n) ?? p.primary;
    final fresh = _seen == null || n.at.isAfter(_seen);
    final open = notificationTarget(widget.host, st, n.kind, n.ref ?? '');
    final side = fine('bellIcon') * 2;
    return InkWell(
      onTap: open == null ? null : () => _go(open),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: fine('bellRowPad')),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: side,
            height: side,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(shape: BoxShape.circle, color: tint.withValues(alpha: 0.16)),
            child: n.iconUrl.isNotEmpty
                ? NetworkPhoto(url: n.iconUrl, width: side, height: side)
                : Icon(noticeIcon(n.kind), size: fine('bellIcon'), color: tint),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              RawText(n.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txStrong.fine('bellTitle')),
              if (n.body.isNotEmpty)
                RawText(n.body,
                    maxLines: fine('bellLines').round(), overflow: TextOverflow.ellipsis, style: context.txSub.fine('bellBody', p.ink)),
              if (fineOn('bellTimeShow')) Text(formatAgo(n.at), style: context.txTiny.copyWith(color: p.muted, fontWeight: FontWeight.w500)),
            ]),
          ),
          if (fresh && fineOn('bellDotShow'))
            Padding(padding: const EdgeInsets.only(top: 6), child: Icon(Icons.circle, size: 10, color: p.danger)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final size = MediaQuery.sizeOf(context);
    final radius = BorderRadius.circular(fine('bellRadius'));
    final items = st.notifications.take(fine('bellRows').round()).toList();
    final Widget list = items.isNotEmpty
        ? ListView.separated(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: 4),
            itemCount: items.length,
            separatorBuilder: (_, __) => fineOn('bellDivider') ? Divider(height: 1, indent: 64, color: p.border) : const SizedBox.shrink(),
            itemBuilder: (_, i) => _row(items[i]),
          )
        : Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: _loading
                ? const StateView.loading()
                : _error != null
                    ? StateView.error(_error!, _load)
                    : const StateView.empty(Icons.notifications_off_outlined, 'لا توجد إشعارات'),
          );
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: (size.width * fine('bellWidth')).clamp(0, 560), maxHeight: size.height * fine('bellHeight')),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.28), blurRadius: 30, offset: const Offset(0, 14))],
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: fine('bellBlur'), sigmaY: fine('bellBlur')),
                  child: Material(
                    color: (context.tint('bellColor') ?? p.card).withValues(alpha: fine('bellOpacity')),
                    shape: RoundedRectangleBorder(
                      borderRadius: radius,
                      side: fine('bellBorderWidth') == 0
                          ? BorderSide.none
                          : BorderSide(color: fineColor('bellBorder') ?? p.gold.withValues(alpha: 0.55), width: fine('bellBorderWidth')),
                    ),
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 4, 2),
                        child: Row(children: [
                          Icon(Icons.notifications_active_rounded, color: p.gold),
                          const SizedBox(width: 8),
                          Expanded(child: Text('الإشعارات', style: context.txCard)),
                          if (_loading && items.isNotEmpty) const BusyDot(),
                          if (st.canSyncWithServer)
                            IconButton(
                              tooltip: 'ضبط الإشعارات',
                              icon: Icon(Icons.tune_rounded, color: p.primary),
                              onPressed: () => _page(() => NotificationSettingsPage(st)),
                            ),
                        ]),
                      ),
                      Divider(height: 1, color: p.border),
                      if (!notifyAllowed) Padding(padding: const EdgeInsets.fromLTRB(10, 10, 10, 0), child: NotifyBlockedNote(onEnable: enableNotify)),
                      Flexible(child: list),
                      Divider(height: 1, color: p.border),
                      TextButton(onPressed: () => _page(() => NotificationsPage(st)), child: const Text('عرض كل الإشعارات')),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
