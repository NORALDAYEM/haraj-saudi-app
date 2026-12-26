import 'dart:async';

import 'package:flutter/material.dart' hide DropdownButtonFormField, Icon;
import 'package:haraj_admin/live_preview.dart' show LivePreview;

import '../auth/phone_auth_pages.dart' show LoginPage, showCountryPicker;
import '../core/ui_text.dart' show DropdownButtonFormField, FineLook, Icon, UiTextScope;
import '../main.dart';
import 'auctions_page.dart' show AuctionDetailPage;
import 'business/business_pages.dart' show DriverJobCard;
import 'business/store_manager.dart' show StoreManagerPage;
import 'comments_page.dart' show CommentComposer, CommentsController, CommentsList;
import 'rides/uber_ride_page.dart' show UberRidePage;
import 'track_page.dart' show TrackShipmentPage;
import 'chats_page.dart' show ChatThreadPage;
import 'jobs_page.dart' show JobsPage;
import 'listings_map_page.dart' show ListingsMapPage;
import 'notice_panel.dart';
import 'notifications_page.dart' show NotificationsPage;
import 'profile_page.dart' show MyProfileMenuButton;
import 'requests_pages.dart' show MyListingsPage, PurchaseRequestsPage;
import 'shared/uia_widgets.dart' show confirmAction;
import 'shared/app_refresh.dart' show RefreshPreview;
import 'support_hub_page.dart' show SupportHubPage;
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
    sessionToken = 'preview';
    goldCoins = 0;
    if (paypalBackendUrl.isEmpty) paypalBackendUrl = 'https://preview.invalid';
  }

  @override
  ApiClient get api => const _PreviewApi();

  // عيّنات للشكل فقط: المعاينة بلا اتصال، ولا تظهر في التطبيق نفسه.
  static final _now = DateTime.now();
  @override
  Future<void> fetchNotifications({bool silent = true}) async {}
  @override
  Future<void> fetchChats({bool silent = true}) async {}
  @override
  Future<bool> fetchListings() async => true;
  @override
  Future<void> fetchAuctions() async {}
  @override
  Future<ListingItem?> fetchListing(String id) async => null;
  @override
  Future<List<BidView>> fetchBids(ListingItem item) async => [for (var i = 0; i < 3; i++) BidView('مزايد ${i + 1}', 1250.0 - i * 50, _now.subtract(Duration(minutes: 6 + i * 20)))];
  @override
  Future<List<ChatMessage>> fetchMessages(String threadId) async => [
        ChatMessage(id: '1', text: 'السلام عليكم، هل السلعة متوفرة؟', at: _now.subtract(const Duration(minutes: 9)), mine: false),
        ChatMessage(id: '2', text: 'وعليكم السلام، نعم متوفرة', at: _now.subtract(const Duration(minutes: 7)), mine: true, read: true),
        ChatMessage(id: '3', text: '👍', at: _now.subtract(const Duration(minutes: 5)), mine: false),
        ChatMessage(id: '4', text: 'متى يناسبك المعاينة؟', at: _now.subtract(const Duration(minutes: 2)), mine: true),
      ];

  void _samples() {
    notifications
      ..clear()
      ..addAll([
        for (final (i, (kind, title, body)) in const [
          ('chat', 'رسالة جديدة', 'هل السعر قابل للتفاوض؟'),
          ('auction', 'مزايدة جديدة على إعلانك', 'أعلى مزايدة الآن 1,250 ر.س'),
          ('friend', 'سالم يريد صداقتك', ''),
          ('wallet', 'أُضيفت عملات إلى رصيدك', 'تجدها في محفظتك'),
        ].indexed)
          AppNotification(id: 'p$i', title: title, body: body, kind: kind, ref: '', at: _now.subtract(Duration(minutes: 4 + i * 37))),
      ]);
    chats
      ..clear()
      ..addAll([
        for (final (i, (name, title, text)) in const [
          ('بائع تجريبي', 'إعلان تجريبي', 'متى يناسبك المعاينة؟'),
          ('مشترٍ تجريبي', 'إعلان آخر', 'تمام، شكراً لك'),
          ('صديق تجريبي', '', '👍'),
        ].indexed)
          ChatThread(
              id: 't$i', listingId: 'x$i', listingTitle: title, imageUrl: '', otherName: name, iAmSeller: i == 1, lastText: text,
              lastMine: i == 0, lastRead: true, updatedAt: _now.subtract(Duration(minutes: 3 + i * 50)), unread: i == 1 ? 2 : 0, otherOnline: i == 0, direct: i == 2),
      ]);
  }

  /// للمعاينة فقط: مزاد يُبنى من أول إعلان، أو من عيّنة.
  ListingItem? auctionSample() => ListingItem.fromJson({
        'id': 'pa',
        'title': 'سلعة تجريبية',
        'priceSar': 1200,
        'seller': 'بائع تجريبي',
        'categoryId': 'cars',
        'images': [if (listings.isNotEmpty) listings.first.primaryImage],
        'isAuction': true,
        'auction': {'endsAt': _now.add(const Duration(hours: 5)).toUtc().toIso8601String(), 'currentBid': 1250, 'bidCount': 3, 'minIncrement': 50},
      });

  void show(Map<String, dynamic> config, String focus) {
    previewFocus = focus;
    applyRemoteConfig(config, notify: false);
    if (chats.isEmpty) _samples();
    if (shippingRequests.isEmpty) {
      shippingRequests.addAll([
        for (final (i, status) in const ['assigned', 'pending', 'delivered'].indexed)
          if (ShippingRequest.fromJson({
            'id': 'r$i', 'itemTitle': 'طلب تجريبي', 'vehicle': 'sedan', 'service': 'ride', 'status': status, 'estimatedCost': 45, 'pickupLabel': 'حي العليا', 'driverName': 'كابتن تجريبي',
            'distanceKm': 8.4, 'dropoff': {'lat': 24.76, 'lng': 46.7, 'district': 'حي الياسمين', 'city': 'الرياض'}, 'createdAt': _now.subtract(Duration(hours: i)).toUtc().toIso8601String(),
          }) case final r?) r,
      ]);
    }
    listings
      ..clear()
      ..addAll([
        for (final (i, l) in (config['listings'] as List? ?? const []).indexed)
          // للمعاينة فقط: إعلان بلا موقع يوضع قرب وسط الخريطة ليظهر شكل صورته.
          if (ListingItem.fromJson(l is Map && l['location'] == null ? {...l, 'location': {'lat': 24.7136 + i * 0.02, 'lng': 46.6753 + (i.isEven ? 0.012 : -0.02)}} : l) case final ListingItem item) item,
      ]);
    if (focus == 'auctions' && auctionListings.isEmpty) {
      if (auctionSample() case final item?) listings.add(item);
    }
    notifyListeners();
  }
}

class _PreviewApi extends ApiClient {
  const _PreviewApi() : super(baseUrl: '');

  static Future<Map<String, dynamic>> _stop() async => throw const ApiException('هذه معاينة للشكل فقط.');

  static String _at(int minutes) => DateTime.now().toUtc().subtract(Duration(minutes: minutes)).toIso8601String();

  // عيّنات شكل للشاشات التي تقرأ بياناتها عند فتحها.
  static Map<String, dynamic>? _sample(String path) {
    Map<String, dynamic> person(String name) => {'id': name, 'name': name, 'avatarUrl': ''};
    if (path.endsWith('/track')) {
      return {
        'status': 'assigned', 'service': 'ride', 'driverId': 'd', 'driverName': 'كابتن تجريبي', 'driverPhone': '0500000000', 'driverRating': {'avg': 4.8, 'count': 120}, 'cancelable': true,
        'vehicleLabel': 'سيدان', 'vehicle': {'plate': 'أ ب ج 1234', 'color': 'أبيض', 'model': 'سيارة تجريبية', 'country': 'SA'},
        'pickup': {'lat': 24.7136, 'lng': 46.6753}, 'dropoff': {'lat': 24.76, 'lng': 46.7}, 'driver': {'lat': 24.704, 'lng': 46.669, 'heading': 40},
        'remainingKm': 1.8, 'etaMinutes': 5, 'price': 45, 'pickupCode': '1234', 'deliveryCode': '5678',
      };
    }
    if (path.contains('/comments')) {
      return {
        'commentsCount': 2, 'canComment': true,
        'comments': [
          {
            'id': 'c1', 'text': 'هل السعر قابل للتفاوض؟', 'author': person('مستخدم تجريبي'), 'createdAt': _at(40), 'reactions': {'like': 3},
            'replies': [
              {'id': 'c2', 'text': 'نعم، تفضل بالتواصل', 'author': person('بائع تجريبي'), 'bySeller': true, 'createdAt': _at(25)},
            ],
          },
          {'id': 'c3', 'text': 'بالتوفيق', 'author': person('مستخدم آخر'), 'createdAt': _at(90)},
        ],
      };
    }
    if (path.startsWith('/api/jobs') && !path.endsWith('/meta')) {
      return {
        'total': 2, 'hasMore': false,
        'jobs': [
          for (final (i, title) in const ['مندوب مبيعات', 'محاسب'].indexed)
            {
              'id': 'j$i', 'kind': 'offer', 'title': title, 'company': 'شركة تجريبية', 'category': 'sales', 'typeLabel': 'دوام كامل', 'experienceLabel': '3 إلى 5 سنوات', 'city': 'الرياض',
              'salaryMin': 4000, 'salaryMax': 6000, 'featured': i == 0, 'status': 'active', 'createdAt': _at(200 * (i + 1)), 'employer': person('شركة تجريبية'),
            },
        ],
      };
    }
    if (path == '/api/business/preview') {
      return {
        'store': {'ownerId': 'preview', 'name': 'متجر تجريبي'}, 'owner': true, 'perms': ['items', 'prices', 'remove'], 'sections': [{'name': 'وجبات'}],
        'items': [
          for (final (i, title) in const ['وجبة تجريبية', 'صنف آخر'].indexed)
            {'id': 'i$i', 'title': title, 'priceSar': 18 + i * 7, 'section': 'وجبات', 'status': 'active', 'stock': 3 + i * 20, 'images': const [], 'categoryId': 'cars'},
        ],
      };
    }
    return null;
  }

  @override
  Future<Map<String, dynamic>> get(String path) async => _sample(path) ?? await _stop();
  @override
  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body) async => path == '/api/rides/quotes'
      ? {
          'quotes': [
            for (final (i, v) in [if (body['vehicles'] case final List l) ...l].indexed)
              {'vehicle': '$v', 'label': switch ('$v') { 'sedan' => 'سيدان', 'family' => 'عائلي', _ => 'سيارة' }, 'price': 25 + i * 15, 'minPrice': 20 + i * 15, 'maxPrice': 35 + i * 15, 'measured': true, 'driversOnline': 3 - i},
          ],
        }
      : await _stop();
  @override
  Future<Map<String, dynamic>> patch(String path, Map<String, dynamic> body) => _stop();
  @override
  Future<Map<String, dynamic>> put(String path, Map<String, dynamic> body) => _stop();
  @override
  Future<Map<String, dynamic>> delete(String path) => _stop();
  @override
  Future<Map<String, dynamic>> postBytes(String path, List<int> bytes, String contentType) => _stop();
}

class _CommentsPreview extends StatefulWidget {
  final HarajState st;
  const _CommentsPreview(this.st);

  @override
  State<_CommentsPreview> createState() => _CommentsPreviewState();
}

class _CommentsPreviewState extends State<_CommentsPreview> {
  late final _ctrl = CommentsController(widget.st, 'preview')..load();
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('التعليقات')),
        body: ListenableBuilder(
          listenable: _ctrl,
          builder: (_, __) => ListView(padding: const EdgeInsets.all(16), children: [if (_ctrl.data != null) CommentsList(ctrl: _ctrl, onReply: (_) {}), CommentComposer(ctrl: _ctrl, focus: _focus, onCancelReply: () => setState(() {}))]),
        ),
      );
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
  static String _screen(String focus) => switch (focus) {
        'login' || 'auctions' || 'add' || 'chats' || 'thread' || 'details' || 'bell' || 'notices' || 'jobs' || 'support' || 'requests' || 'map' || 'menuField' || 'menuDots' || 'popSheet' || 'popDialog' => focus,
        'ride' || 'track' || 'driverJob' || 'orders' || 'storeItems' || 'comments' || 'auctionPage' => focus,
        'chat' => 'thread',
        _ => focus.startsWith('profile') ? 'profile' : 'home',
      };
  static const _tabs = {'auctions', 'add', 'chats', 'profile'};
  static String _tab(String screen) => switch (screen) {
        'menuField' => 'add',
        'menuDots' => 'profile',
        _ => _tabs.contains(screen) ? screen : 'home',
      };
  static bool _isMenu(String screen) => screen == 'menuField' || screen == 'menuDots' || screen == 'popSheet' || screen == 'popDialog';
  Timer? _reopen;

  /// يفتح قائمة حقيقية من التطبيق ليظهر أثر الخانة عليها.
  void _openMenu(String screen) {
    final root = _nav.currentContext;
    if (!mounted || root == null) return;
    if (screen == 'popSheet') {
      showCountryPicker(_nav.currentState!.overlay!.context);
      return;
    }
    if (screen == 'popDialog') {
      confirmAction(_nav.currentState!.overlay!.context, title: 'حذف الإعلان؟', body: 'لا يمكن التراجع بعد الحذف.', ok: 'حذف', danger: true);
      return;
    }
    Element? found;
    void look(Element e, bool Function(Widget w) test) {
      if (found != null) return;
      if (test(e.widget)) {
        found = e;
      } else {
        e.visitChildren((c) => look(c, test));
      }
    }

    void within(bool Function(Widget w) test) {
      final from = found ?? root as Element;
      found = null;
      from.visitChildren((c) => look(c, test));
    }

    if (screen == 'menuDots') {
      within((w) => w is MyProfileMenuButton);
      if (found != null) within((w) => w is PopupMenuButton<String>);
      if (found case StatefulElement(state: final PopupMenuButtonState<String> menu)) menu.showButtonMenu();
      return;
    }
    within((w) => w is AddListingPage);
    if (found != null) within((w) => w is DropdownButtonFormField<String>);
    if (found == null) return;
    // أعمق من مستمع الفتح داخل الزر.
    within((w) => w is DropdownButton<String>);
    if (found != null) within((w) => w is GestureDetector);
    if (found case final button?) Actions.maybeInvoke(button, const ActivateIntent());
  }

  /// صفحة فوق الشريط السفلي، أو null لما هو تبويب.
  Widget Function()? _page(String screen) => switch (screen) {
        'thread' => () => ChatThreadPage(_st, threadId: 't0', title: 'بائع تجريبي'),
        'details' when _st.listings.isNotEmpty => () => ListingDetailPage(_st, _st.listings.first),
        'map' => () => ListingsMapPage(_st),
        'notices' => () => NotificationsPage(_st),
        'jobs' => () => JobsPage(_st),
        'support' => () => SupportHubPage(_st),
        'requests' => () => MyListingsPage(_st),
        'ride' => () => Scaffold(body: SafeArea(child: UberRidePage(_st, embedded: true))),
        'track' => () => TrackShipmentPage(_st, requestId: 'preview', title: 'مشوار تجريبي'),
        'orders' => () => PurchaseRequestsPage(_st, tab: 'shipping'),
        'storeItems' => () => StoreManagerPage(_st, ownerId: 'preview'),
        'auctionPage' when _st.auctionSample() != null => () => AuctionDetailPage(_st, _st.auctionSample()!),
        'driverJob' => () => Scaffold(
              appBar: AppBar(title: const Text('رحلاتي')),
              body: ListView(padding: const EdgeInsets.all(16), children: [
                DriverJobCard(
                  st: _st,
                  support: true,
                  job: const {
                    'id': 'p', 'itemTitle': 'توصيل طلبية', 'service': 'delivery', 'status': 'assigned', 'needsCode': true, 'fromMeKm': 1.2, 'distanceKm': 6.5, 'pickupLabel': 'حي العليا',
                    'dropoffLabel': 'حي الياسمين', 'customerName': 'عميل تجريبي', 'customerPhone': '0500000000', 'note': 'الاتصال عند الوصول',
                    'cart': {'goods': 60, 'collect': 75, 'sellerName': 'متجر تجريبي', 'sellerPhone': '0500000001'},
                  },
                  footer: const FilledButton(onPressed: null, child: Text('استلام الطلبية بالرمز')),
                ),
              ]),
            ),
        'comments' => () => _CommentsPreview(_st),
        _ => null,
      };

  /// القائمة المفتوحة لا يتغير شكلها، فتُفتح من جديد بعد أن يهدأ تحريك الخانة.
  void _reopenMenu(String screen) {
    _reopen?.cancel();
    _reopen = Timer(const Duration(milliseconds: 400), () {
      _nav.currentState?.popUntil((r) => r.isFirst);
      // القائمة السابقة تُغلق أولاً.
      _reopen = Timer(const Duration(milliseconds: 200), () => _openMenu(screen));
    });
  }

  void _show(String screen) {
    final nav = _nav.currentState;
    if (nav == null) return;
    nav.popUntil((r) => r.isFirst);
    if (screen == 'login') return;
    _st.openTab(_tab(screen));
    if (_page(screen) case final page?) nav.push(stateRoute(_st, page));
    if (screen == 'bell') showNoticePanel(nav.overlay!.context, _st);
    if (_isMenu(screen)) _reopenMenu(screen);
  }

  @override
  void initState() {
    super.initState();
    final first = _screen(widget.focus);
    if (first == 'login' || first == 'home' || _tabs.contains(first)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _show(first);
    });
  }

  @override
  void didUpdateWidget(LiveAppPreview old) {
    super.didUpdateWidget(old);
    final from = _screen(old.focus);
    final to = _screen(widget.focus);
    // بعد انتهاء البناء: الحالة تُبلغ شاشاتها المفتوحة.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _st.show(widget.config, widget.focus);
      if (from != to) {
        _reopen?.cancel();
        _show(to);
      } else if (_isMenu(to)) {
        _reopenMenu(to);
      }
    });
  }

  @override
  void dispose() {
    final owner = widget.owner;
    _reopen?.cancel();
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
            _st.wearPreset(preset);
            final dark = _st.themeMode == ThemeMode.dark ||
                (_st.themeMode == ThemeMode.system && MediaQuery.platformBrightnessOf(context) == Brightness.dark);
            return MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear(_st.fontScale)),
              child: RefreshPreview(on: widget.focus == 'refresh', child: UiTextScope(
                texts: _st.control.texts,
                looks: _st.control.looks,
                icons: Icon.custom,
                fine: FineLook.current,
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
                                    : MainShell(_st, initialTab: _tab(_screen(widget.focus))),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              )),
            );
          },
        ),
      ),
    );
  }
}
