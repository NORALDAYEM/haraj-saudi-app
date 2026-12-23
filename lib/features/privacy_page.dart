import '../core/ui_text.dart';
import '../main.dart';
import 'chats_page.dart' show chatAutoLabel, chooseChatAutoDelete;
import 'profile_page.dart' show choosePhoneVisibility, phoneVisibilityLabel;
import 'shared/uia_widgets.dart';
import 'shared/uic_widgets.dart';
import 'ui_kit.dart';

const _audience = {
  'everyone': 'الجميع',
  'followers': 'المتابعون والأصدقاء',
  'friends': 'الأصدقاء فقط',
  'nobody': 'لا أحد',
};
const _open = {'everyone': 'مفتوح للجميع', 'nobody': 'مغلق'};

/// خصوصية ملفي: من يتابعني ومن يرى بياناتي ومن يراسلني. تُحفظ فوراً ويطبقها الخادم.
class PrivacyPage extends StatefulWidget {
  final HarajState st;
  const PrivacyPage(this.st, {super.key});

  @override
  State<PrivacyPage> createState() => _PrivacyPageState();
}

class _PrivacyPageState extends State<PrivacyPage> {
  HarajState get st => widget.st;
  Map<String, dynamic>? _values;
  bool _locked = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final me = await st.fetchUserProfile(st.verifiedUserId ?? '');
      if (!mounted) return;
      setState(() {
        _values = me?.privacy;
        _locked = me?.privacyLocked ?? false;
        if (me == null || me.privacy.isEmpty) _error = 'تعذر تحميل إعدادات الخصوصية. حاول مرة أخرى.';
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _save(Future<Map<String, dynamic>?> Function() send) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final next = await send();
      if (!mounted) return;
      setState(() => _values = next ?? _values);
      showAppSnack(context, 'تم الحفظ');
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _row(String key, IconData icon, String title, Map<String, String> options) {
    final value = '${_values?[key]}';
    return MenuRow(icon, title, () async {
      if (_locked || _busy) return;
      final picked = await pickOption<String>(context, title: title, options: [for (final e in options.entries) (e.key, e.value)], selected: value);
      if (picked == null || picked == value || !mounted) return;
      await _save(() => st.setPrivacy({key: picked}));
    }, subtitle: options[value] ?? '');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('الخصوصية')),
        body: _error != null
            ? StateView.error(_error!, _load)
            : _values == null
                ? const StateView.loading()
                : AppRefresh(
                    onRefresh: _load,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (_locked) ...[
                          InfoNote(Icons.lock_rounded, 'هذه الإعدادات تديرها الإدارة حالياً.', color: context.palette.gold),
                          const SizedBox(height: 12),
                        ],
                        const SectionTitle('من يتواصل معي'),
                        MenuCard([
                          _row('follow', Icons.person_add_rounded, 'متابعتي', _open),
                          if (st.enableFriendRequests) _row('friend', Icons.group_add_rounded, 'طلبات الصداقة', _open),
                          if (st.enableDirectChats) _row('message', Icons.forum_rounded, 'من يراسلني مباشرة', _audience),
                          if (st.enablePokes) _row('poke', Icons.waving_hand_rounded, 'من ينكزني', _audience),
                        ]),
                        const SectionTitle('من يرى ملفي'),
                        MenuCard([
                          _row('details', Icons.badge_rounded, 'بيانات ملفي', _audience),
                          _row('followers', Icons.people_alt_rounded, 'قائمة متابعيني', _audience),
                          _row('following', Icons.person_search_rounded, 'قائمة من أتابعهم', _audience),
                          _row('stats', Icons.sell_rounded, 'عدد مبيعاتي', _audience),
                          MenuRow(Icons.phone_locked_rounded, 'من يرى رقم جوالي', () async {
                            await choosePhoneVisibility(context, st);
                            if (mounted) setState(() {});
                          }, subtitle: phoneVisibilityLabel(st.phoneVisibility)),
                        ]),
                        if (setting('chat.autoDeleteUser', true)) ...[
                          const SectionTitle('الرسائل'),
                          MenuCard([
                            MenuRow(Icons.auto_delete_rounded, 'حذف رسائلي القديمة تلقائياً', () async {
                              await chooseChatAutoDelete(context, st);
                              if (mounted) setState(() {});
                            }, subtitle: chatAutoLabel(st.chatAutoDays)),
                          ]),
                        ],
                        const SectionTitle('ظهوري'),
                        MenuCard([
                          SwitchListTile(
                            secondary: const SettingIcon(Icons.circle_rounded),
                            title: const Text('إظهار أنني متصل'),
                            value: !st.hideOnline,
                            onChanged: _busy
                                ? null
                                : (v) => _save(() async {
                                      await st.setHideOnline(!v);
                                      return null;
                                    }),
                          ),
                          if (setting('chat.readReceipts', true))
                            SwitchListTile(
                              secondary: const SettingIcon(Icons.done_all_rounded),
                              title: const Text('علامات قراءة الرسائل'),
                              subtitle: const Text('إذا أوقفتها فلن ترى علامة القراءة عند غيرك أيضاً'),
                              value: _values?['readReceipts'] != false,
                              onChanged: _locked || _busy ? null : (v) => _save(() => st.setPrivacy({'readReceipts': v})),
                            ),
                        ]),
                      ],
                    ),
                  ),
      );
}
