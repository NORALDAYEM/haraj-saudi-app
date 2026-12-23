import '../core/push.dart';
import '../core/ui_text.dart';
import '../main.dart';
import 'notify_access_widgets.dart';
import 'shared/uib_widgets.dart';
import 'shared/uic_widgets.dart';
import 'ui_kit.dart' show SettingIcon;

/// ما يصل المستخدم من تنبيهات على شاشة جواله. الاختيارات تُحفظ في حسابه.
class NotificationSettingsPage extends StatefulWidget {
  final HarajState st;
  const NotificationSettingsPage(this.st, {super.key});

  @override
  State<NotificationSettingsPage> createState() => _NotificationSettingsPageState();
}

class _NotificationSettingsPageState extends State<NotificationSettingsPage> with BusyGuard, NotifyAccessWatcher<NotificationSettingsPage> {
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      PushService.instance.apply(await widget.st.api.get('/api/me/push'));
    } catch (e) {
      _error = friendlyError(e);
    }
    await widget.st.syncPush();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save(Map<String, dynamic> body) => guarded(() async {
        try {
          PushService.instance.apply(await widget.st.api.put('/api/me/push', body));
        } catch (e) {
          if (mounted) showAppSnack(context, friendlyError(e), error: true);
        }
        if (mounted) setState(() {});
      });

  /// إشعار حقيقي من الخادم إلى هذا الحساب بعد ثوانٍ تكفي لإغلاق التطبيق.
  Future<void> _test() => guarded(() async {
        try {
          final r = await widget.st.api.post('/api/me/push/test', {});
          if (mounted) showAppSnack(context, 'أغلق التطبيق الآن، سيصلك الإشعار خلال ${r['seconds']} ثوانٍ');
        } catch (e) {
          if (mounted) showAppSnack(context, friendlyError(e), error: true);
        }
      });

  static IconData _icon(String id) => switch (id) {
        'chat' => Icons.chat_rounded,
        'rides' => Icons.local_shipping_rounded,
        'orders' => Icons.shopping_bag_rounded,
        'auction' => Icons.gavel_rounded,
        'friends' => Icons.people_alt_rounded,
        'support' => Icons.support_agent_rounded,
        'jobs' => Icons.work_rounded,
        'listings' => Icons.storefront_rounded,
        'account' => Icons.account_balance_wallet_rounded,
        _ => Icons.campaign_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final push = PushService.instance;
    final prefs = push.prefs;
    final shown = push.categories.where((c) => c.enabled).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('إعدادات الإشعارات')),
      body: _loading
          ? const StateView.loading()
          : _error != null
              ? StateView.error(_error!, _load)
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (!notifyAllowed)
                      NotifyBlockedNote(onEnable: enableNotify)
                    else if (!push.active)
                      InfoNote(
                        Icons.sync_problem_rounded,
                        push.problem.isEmpty ? 'لم يكتمل ربط هذا الجوال بخدمة الإشعارات بعد.' : push.problem,
                        color: context.palette.danger,
                        trailing: TextButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                      )
                    else
                      InfoNote(
                        Icons.notifications_active_rounded,
                        'هذا الجوال جاهز لاستقبال الإشعارات والتطبيق مغلق.',
                        trailing: TextButton(onPressed: busy ? null : _test, child: const Text('إرسال إشعار تجريبي')),
                      ),
                    const SizedBox(height: 16),
                    MenuCard([
                      for (final c in shown)
                        SwitchListTile(
                          secondary: SettingIcon(_icon(c.id), color: c.color),
                          title: Text(c.label),
                          value: !prefs.muted.contains(c.id),
                          onChanged: busy
                              ? null
                              : (on) => _save({
                                    'muted': on ? prefs.muted.where((m) => m != c.id).toList() : [...prefs.muted, c.id],
                                  }),
                        ),
                    ]),
                    const SizedBox(height: 16),
                    MenuCard([
                      SwitchListTile(
                        secondary: const SettingIcon(Icons.visibility_off_rounded),
                        title: const Text('إخفاء محتوى الإشعار'),
                        subtitle: const Text('يظهر نوع التنبيه فقط على شاشة الجوال دون نص الرسالة أو الصورة'),
                        value: prefs.hideText,
                        onChanged: busy ? null : (v) => _save({'hideText': v}),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    Text('إيقاف نوع يمنع ظهوره على شاشة الجوال فقط، ويبقى محفوظاً في صفحة الإشعارات.', style: context.txSub),
                  ],
                ),
    );
  }
}
