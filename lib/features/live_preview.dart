import 'package:flutter/material.dart' hide Icon;
import 'package:haraj_admin/live_preview.dart' show LivePreview;

import '../auth/phone_auth_pages.dart' show LoginPage;
import '../core/ui_text.dart' show Icon, UiTextScope;
import '../main.dart';
import 'ui_kit.dart' show AppBackground, applyGlass;

/// يجعل «المعاينة» في صفحات الإدارة تعرض واجهات هذا التطبيق نفسها.
/// [owner] حالة تطبيق المستخدمين إن كانت الإدارة مفتوحة داخله: تعود إعداداته كما كانت عند إغلاق المعاينة.
void installLivePreview({HarajState? owner}) {
  LivePreview.builder = (config, focus) => LiveAppPreview(config: config, focus: focus, owner: owner);
}

/// حالة مستقلة للمعاينة: لا تحفظ شيئاً ولا ترسل شيئاً للخادم.
class _PreviewState extends HarajState {
  _PreviewState(String focus) {
    previewFocus = focus;
    isLoggedIn = true;
    isGuest = false;
    userName = 'اسم المستخدم';
    goldCoins = 0;
    if (paypalBackendUrl.isEmpty) paypalBackendUrl = 'https://preview.invalid';
  }

  @override
  ApiClient get api => const _PreviewApi();

  void show(Map<String, dynamic> config, String focus) {
    previewFocus = focus;
    applyRemoteConfig(config, notify: false);
    listings
      ..clear()
      ..addAll([
        for (final l in (config['listings'] as List? ?? const []))
          if (ListingItem.fromJson(l) case final ListingItem item) item,
      ]);
    notifyListeners();
  }
}

class _PreviewApi extends ApiClient {
  const _PreviewApi() : super(baseUrl: '');

  static Future<Map<String, dynamic>> _stop() async => throw const ApiException('هذه معاينة للشكل فقط.');

  @override
  Future<Map<String, dynamic>> get(String path) => _stop();
  @override
  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body) => _stop();
  @override
  Future<Map<String, dynamic>> patch(String path, Map<String, dynamic> body) => _stop();
  @override
  Future<Map<String, dynamic>> put(String path, Map<String, dynamic> body) => _stop();
  @override
  Future<Map<String, dynamic>> delete(String path) => _stop();
  @override
  Future<Map<String, dynamic>> postBytes(String path, List<int> bytes, String contentType) => _stop();
}

/// واجهات تطبيق المستخدمين الحقيقية بالإعدادات [config]، داخل مقاس جوال ثابت.
class LiveAppPreview extends StatefulWidget {
  final Map<String, dynamic> config;
  final String focus;
  final HarajState? owner;
  const LiveAppPreview({super.key, required this.config, required this.focus, this.owner});

  static const phone = Size(390, 820);

  @override
  State<LiveAppPreview> createState() => _LiveAppPreviewState();
}

class _LiveAppPreviewState extends State<LiveAppPreview> {
  late final _PreviewState _st = _PreviewState(widget.focus)..show(widget.config, widget.focus);
  final _nav = GlobalKey<NavigatorState>();

  /// الشاشة التي يظهر فيها أثر الخانة.
  static String _screen(String focus) => focus == 'login' ? 'login' : (focus.startsWith('profile') ? 'profile' : 'home');

  @override
  void didUpdateWidget(LiveAppPreview old) {
    super.didUpdateWidget(old);
    final from = _screen(old.focus);
    final to = _screen(widget.focus);
    // بعد انتهاء البناء: الحالة تُبلغ شاشاتها المفتوحة.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _st.show(widget.config, widget.focus);
      if (from == to) return;
      _nav.currentState?.popUntil((r) => r.isFirst);
      if (to != 'login') _st.openTab(to);
    });
  }

  @override
  void dispose() {
    final owner = widget.owner;
    _st.dispose();
    // الخطوط والثيمات والأيقونات مشتركة بين الحالتين.
    if (owner != null && owner.lastRemoteConfig.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => owner.applyRemoteConfig(owner.lastRemoteConfig));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQueryData(
      size: LiveAppPreview.phone,
      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
      padding: const EdgeInsets.only(top: 28),
      viewPadding: const EdgeInsets.only(top: 28),
    );
    return FittedBox(
      child: SizedBox.fromSize(
        size: LiveAppPreview.phone,
        child: ListenableBuilder(
          listenable: _st,
          builder: (context, _) {
            final preset = _st.themePreset;
            final dark = _st.themeMode == ThemeMode.dark ||
                (_st.themeMode == ThemeMode.system && MediaQuery.platformBrightnessOf(context) == Brightness.dark);
            return MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear(_st.fontScale)),
              child: UiTextScope(
                texts: _st.control.texts,
                looks: _st.control.looks,
                icons: Icon.custom,
                child: Theme(
                  data: applyGlass(_st.buildTheme(preset, dark ? Brightness.dark : Brightness.light), _st),
                  child: Directionality(
                    textDirection: TextDirection.rtl,
                    child: ScaffoldMessenger(
                      child: AppBackground(
                        st: _st,
                        child: HeroControllerScope.none(
                          child: Navigator(
                            key: _nav,
                            onGenerateRoute: (_) => MaterialPageRoute<void>(
                              builder: (_) => ListenableBuilder(
                                listenable: _st,
                                builder: (_, __) => _screen(widget.focus) == 'login'
                                    ? LoginPage(_st)
                                    : MainShell(_st, initialTab: _screen(widget.focus)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
