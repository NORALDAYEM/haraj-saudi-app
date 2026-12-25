import 'dart:async';

import 'package:flutter/foundation.dart';

import '../main.dart' show ListingItem;
import 'api_client.dart';
import 'geo.dart';
import 'remote_control.dart';

/// دفعة إعلانات من الخادم مع العدد الكلي المطابق.
typedef ListingBatch = ({List<ListingItem> items, int total, List<ListingStore>? stores});

/// صاحب إعلانات في القسم المفتوح: مطعم أو متجر.
typedef ListingStore = ({String id, String name, String avatar, List<({String name, String imageUrl})> sections});

/// البحث والتصفية والقرب من الخادم، فتشمل كل الإعلانات لا المحمّلة فقط.
///
/// أثناء انتظار الرد أو عند انقطاعه تُعرض مطابقات الإعلانات المحمّلة، ثم تحل نتائج الخادم محلها.
mixin ListingFinder on ChangeNotifier {
  bool get liveMode;
  String? get previewFocus;
  ApiClient get api;
  String get countryIso;
  String get viewCountry;
  GeoPoint? get userLocation;
  List<ListingItem> get listings;

  /// معايير البحث الحالية كما يفهمها الخادم، بلا الموقع. فارغة = كل الإعلانات.
  Map<String, String> get listingFilters;

  /// أقسام القسم الرئيسي المفتوح. ليست تصفية اختارها المستخدم، فلا تظهر معها «مسح التصفية».
  Map<String, String> get sectionFilters;

  /// القسم المفتوح يعرض شريط أصحاب الإعلانات.
  bool get wantsStores;

  /// نصف القطر بالكيلومتر (0 = بلا حد)، والترتيب.
  double get nearbyKm;
  String get sortMode;

  /// ترتيب القسم الرئيسي المفتوح من الإدارة، ويسري ما لم يختر المستخدم ترتيباً.
  String get sectionSort;
  String get _sort => sortMode != 'newest' ? sortMode : sectionSort;

  static const _wait = Duration(milliseconds: 350);

  /// إعلانات وصلت من البحث أو الخريطة أو المزادات وليست في الرئيسية.
  final Map<String, ListingItem> _known = {};
  List<String> _found = const [];
  String? _foundFor;
  int _foundTotal = 0, _foundLoaded = 0;
  int _feedTotal = 0, _feedLoaded = 0;
  List<String> _auctions = const [];
  Timer? _timer;
  int _run = 0;
  bool _gone = false;

  List<ListingStore> _stores = const [];

  /// أصحاب إعلانات القسم من آخر رد. في المعاينة بلا خادم تُجمع من المحمّل.
  List<ListingStore> get stores {
    if (_online || !wantsStores) return wantsStores ? _stores : const [];
    final seen = <String>{};
    return [for (final l in loadedInSection) if (l.sellerId.isNotEmpty && seen.add(l.sellerId)) (id: l.sellerId, name: l.storeName, avatar: l.sellerAvatar, sections: const [])];
  }

  Iterable<ListingItem> get loadedInSection;

  @protected
  void clearStores() => _stores = const [];

  bool searching = false;
  bool loadingMore = false;
  String? searchError;

  bool get _online => liveMode && previewFocus == null;
  int get _page => setting('client.listingsCount', 60);

  bool get hasSearch => listingFilters.isNotEmpty || nearbyKm > 0 || sortMode != 'newest';
  bool get _asks => hasSearch || _sort != 'newest' || sectionFilters.isNotEmpty || wantsStores;
  String get _key => Uri(queryParameters: {...sectionFilters, ...listingFilters, 'km': '$nearbyKm', 'sort': _sort, 'c': '$countryIso$viewCountry'}).query;

  /// نتائج الخادم للمعايير الحالية، أو null إن لم تصل بعد.
  List<ListingItem>? get serverResults => _online && _asks && _foundFor == _key ? [for (final id in _found) if (knownListing(id) case final l?) l] : null;

  /// عدد كل المطابق في الخادم، لا المحمّل فقط.
  int resultCount(int shown) {
    final total = !_online ? 0 : _asks ? (_foundFor == _key ? _foundTotal : 0) : _feedTotal;
    return total > shown ? total : shown;
  }

  bool get hasMore => _online && (_asks ? _foundFor == _key && _foundLoaded < _foundTotal : _feedLoaded < _feedTotal);

  ListingItem? knownListing(String id) {
    for (final l in listings) {
      if (l.id == id) return l;
    }
    return _known[id];
  }

  /// كل المزادات المعروفة: ما في الرئيسية وما جلبته صفحة المزادات.
  List<ListingItem> get auctionListings => [
        for (final l in listings) if (l.isAuction) l,
        for (final id in _auctions) if (!listings.any((l) => l.id == id)) if (_known[id] case final l?) l,
      ];

  @protected
  void updateKnown(ListingItem l) {
    if (_known.containsKey(l.id)) _known[l.id] = l;
  }

  @protected
  void dropListing(String id) {
    listings.removeWhere((l) => l.id == id);
    _known.remove(id);
  }

  @protected
  void resetFinder() {
    _timer?.cancel();
    _run++;
    _known.clear();
    _found = const [];
    _auctions = const [];
    _stores = const [];
    _foundFor = null;
    _foundTotal = _foundLoaded = _feedTotal = _feedLoaded = 0;
    searching = loadingMore = false;
    searchError = null;
  }

  Future<ListingBatch> _ask(Map<String, String> query) async {
    final data = await api.get('/api/listings?${Uri(queryParameters: {...query, 'country': countryIso}).query}');
    final raw = data['listings'];
    final items = [for (final r in raw is List ? raw : const []) if (ListingItem.fromJson(r) case final ListingItem l) l];
    final stores = data['stores'];
    return (
      items: items,
      total: (data['total'] as num?)?.toInt() ?? items.length,
      stores: stores is! List
          ? null
          : [for (final s in stores) if (s is Map && '${s['id'] ?? ''}'.isNotEmpty) (id: '${s['id']}', name: '${s['name'] ?? ''}', avatar: '${s['avatarUrl'] ?? ''}', sections: [
                if (s['sections'] case final List all) for (final x in all) if (x is Map) (name: '${x['name']}', imageUrl: '${x['imageUrl'] ?? ''}'),
              ])],
    );
  }

  void _remember(Iterable<ListingItem> items) {
    for (final l in items) {
      final i = listings.indexWhere((x) => x.id == l.id);
      if (i >= 0) {
        listings[i] = l;
      } else {
        _known[l.id] = l;
      }
    }
  }

  /// موقعي بدقة 100 متر تقريباً: تكفي للترتيب ولا ترسل الموقع الدقيق.
  Map<String, String> _me() {
    final me = userLocation;
    return me == null ? const {} : {'lat': me.latitude.toStringAsFixed(3), 'lng': me.longitude.toStringAsFixed(3)};
  }

  Map<String, String> _searchQuery() => {
        ...sectionFilters,
        ...listingFilters,
        if (wantsStores) 'stores': '1',
        if (_sort != 'newest') 'sort': _sort,
        if (nearbyKm > 0 || sortMode == 'nearest') ..._me(),
        if (nearbyKm > 0 && userLocation != null) 'radiusKm': '$nearbyKm',
      };

  /// أول دفعة للرئيسية.
  @protected
  Future<void> loadFeed() async {
    final seen = viewCountry;
    final b = await _ask({'limit': '$_page'});
    // بدّل الدولة أثناء الطلب: يُهمل الرد الأقدم.
    if (seen != viewCountry) return;
    _run++;
    searching = loadingMore = false;
    listings
      ..clear()
      ..addAll(b.items);
    _feedLoaded = b.items.length;
    _feedTotal = b.total;
    if (_asks) searchNow();
  }

  /// يُستدعى عند تغير أي معيار؛ الكتابة المتتابعة ترسل طلباً واحداً.
  @protected
  void scheduleSearch() {
    _timer?.cancel();
    _run++;
    searchError = null;
    loadingMore = false;
    searching = _online && _asks && _foundFor != _key;
    if (searching) _timer = Timer(_wait, searchNow);
  }

  Future<void> searchNow() async {
    _timer?.cancel();
    if (!_online || !_asks) return;
    final run = ++_run;
    final key = _key;
    searching = true;
    searchError = null;
    notifyListeners();
    try {
      final b = await _ask({..._searchQuery(), 'limit': '$_page'});
      if (run != _run) return;
      _remember(b.items);
      _found = [for (final l in b.items) l.id];
      if (b.stores != null) _stores = b.stores!;
      _foundFor = key;
      _foundLoaded = b.items.length;
      _foundTotal = b.total;
    } catch (e) {
      if (run == _run) searchError = friendlyError(e);
    } finally {
      if (run == _run) {
        searching = false;
        notifyListeners();
      }
    }
  }

  /// الدفعة التالية عند الوصول لآخر القائمة.
  Future<void> loadMore() async {
    if (loadingMore || searching || !hasMore) return;
    final run = _run;
    final search = _asks;
    loadingMore = true;
    searchError = null;
    notifyListeners();
    try {
      final b = await _ask({if (search) ..._searchQuery(), 'limit': '$_page', 'offset': '${search ? _foundLoaded : _feedLoaded}'});
      if (run != _run) return;
      if (search) {
        _remember(b.items);
        _found = {..._found, for (final l in b.items) l.id}.toList();
        _foundLoaded += b.items.length;
        _foundTotal = b.items.isEmpty ? _foundLoaded : b.total;
      } else {
        final have = {for (final l in listings) l.id};
        listings.addAll(b.items.where((l) => !have.contains(l.id)));
        _feedLoaded += b.items.length;
        _feedTotal = b.items.isEmpty ? _feedLoaded : b.total;
      }
    } catch (e) {
      if (run == _run) searchError = friendlyError(e);
    } finally {
      if (run == _run) {
        loadingMore = false;
        notifyListeners();
      }
    }
  }

  /// كل المزادات الجارية، ولو كانت أقدم من دفعة الرئيسية.
  Future<void> fetchAuctions() async {
    if (!_online) return;
    try {
      final b = await _ask({'type': 'auction', 'limit': '120'});
      _remember(b.items);
      _auctions = [for (final l in b.items) l.id];
      if (!_gone) notifyListeners();
    } catch (_) {
      // تبقى مزادات الرئيسية، ويعيد السحب للتحديث المحاولة.
    }
  }

  /// إعلانات الخريطة بالتصفية الحالية: داخل [box] (جنوب، غرب، شمال، شرق) أو ضمن [km] من موقعي.
  Future<ListingBatch> findOnMap({List<double>? box, double km = 0, bool section = false}) async {
    final near = km > 0 && userLocation != null;
    final b = await _ask({
      if (section) ...sectionFilters,
      ...listingFilters,
      'located': '1',
      'limit': '${setting('client.mapPins', 100)}',
      if (near) ...{..._me(), 'radiusKm': '$km', 'sort': 'nearest'},
      if (!near && box != null) 'bbox': [for (final v in box) v.toStringAsFixed(5)].join(','),
    });
    _remember(b.items);
    return b;
  }

  bool get mapOnline => _online;

  @override
  void dispose() {
    _timer?.cancel();
    _run++;
    _gone = true;
    super.dispose();
  }
}
