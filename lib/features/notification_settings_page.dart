import 'package:permission_handler/permission_handler.dart' show openAppSettings;

import '../core/local_notify.dart';
import '../core/push.dart';
import '../core/ui_text.dart';
import '../main.dart';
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

class _NotificationSettingsPageState extends State<NotificationSettingsPage> with BusyGuard, WidgetsBindingObserver {
  bool _loading = true;
  String? _error;
  bool _allowed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // العودة من إعدادات الجوال بعد السماح.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkPermission();
  }

  Future<void> _checkPermission() async {
    final ok = await LocalNotify.instance.allowed();
    if (mounted) setState(() => _allowed = ok);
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
    await _checkPermission();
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
                    if (!_allowed) ...[
                      InfoNote(
                        Icons.notifications_off_rounded,
                        'إشعارات التطبيق مقفلة من إعدادات الجوال، فلن يصلك أي تنبيه.',
                        color: context.palette.danger,
                        trailing: TextButton(onPressed: openAppSettings, child: const Text('فتح إعدادات الجوال')),
                      ),
                      const SizedBox(height: 16),
                    ],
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
