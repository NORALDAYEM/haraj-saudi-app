import 'dart:async';

import '../core/notify_access.dart';
import '../core/remote_control.dart' show setting;
import '../core/ui_text.dart';
import '../main.dart';
import 'shared/uib_widgets.dart';

/// يتابع إذن الإشعارات في الشاشة، ويعيد فحصه عند العودة من إعدادات الجوال.
mixin NotifyAccessWatcher<T extends StatefulWidget> on State<T> {
  bool notifyAllowed = true;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_checkNotify()));
    unawaited(_checkNotify());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _checkNotify() async {
    final ok = await NotifyAccess.allowed();
    if (mounted && ok != notifyAllowed) setState(() => notifyAllowed = ok);
  }

  Future<void> enableNotify() async {
    await NotifyAccess.enable();
    await _checkNotify();
  }
}

/// تنبيه ظاهر لمن لم يسمح بالإشعارات، مع زر يفعّلها.
class NotifyBlockedNote extends StatelessWidget {
  final VoidCallback onEnable;
  const NotifyBlockedNote({super.key, required this.onEnable});

  @override
  Widget build(BuildContext context) => InfoNote(
        Icons.notifications_off_rounded,
        'إشعارات الجوال مقفلة، فلن يظهر لك شيء والتطبيق مغلق.',
        color: context.palette.danger,
        trailing: TextButton(onPressed: onEnable, child: const Text('تفعيل الإشعارات')),
      );
}

/// عند فتح التطبيق: تذكير من لم يسمح بالإشعارات، على فترات تضبطها الإدارة.
Future<void> remindNotifyAccess(BuildContext context) async {
  if (!await NotifyAccess.shouldRemind(setting('client.notifyRemindDays', 3)) || !context.mounted) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(Icons.notifications_active_rounded, size: 44, color: ctx.palette.primary),
      title: const Text('فعّل إشعارات الجوال'),
      content: const Text('لتصلك الرسائل والطلبات والمشاوير والمزايدات والتطبيق مغلق.', textAlign: TextAlign.center),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ليس الآن')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تفعيل الإشعارات')),
      ],
    ),
  );
  if (ok == true) await NotifyAccess.enable();
}
