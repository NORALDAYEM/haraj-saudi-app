import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const HarajSaudiApp());
}

class AppColors {
  static const Color primary = Color(0xFF065F46);
  static const Color primaryDark = Color(0xFF064E3B);
  static const Color gold = Color(0xFFB45309);
  static const Color goldLight = Color(0xFFFFFBEB);
  static const Color paypalBlue = Color(0xFF0070BA);
  static const Color verifiedBlue = Color(0xFF1D9BF0);
  static const Color danger = Color(0xFFDC2626);
  static const Color surface = Color(0xFFF4F7F6);
  static const Color ink = Color(0xFF0F172A);
  static const Color muted = Color(0xFF475569);
}

enum KycStatus { unverified, pendingReview, verified, rejected }

class CategoryItem {
  final String id, name;
  final IconData icon;
  final List<String> fields;
  const CategoryItem(this.id, this.name, this.icon, this.fields);
}

class ListingItem {
  final String id, title, categoryId, condition, region, gov, district, seller, rentalPeriod;
  final double priceSar;
  final bool sellerVerified, isAuction, isRental;
  bool isFeatured;
  DateTime bumpedAt;
  ListingItem({
    required this.id,
    required this.title,
    required this.categoryId,
    required this.priceSar,
    required this.condition,
    required this.region,
    required this.gov,
    required this.district,
    required this.seller,
    required this.sellerVerified,
    this.isFeatured = false,
    this.isAuction = false,
    this.isRental = false,
    this.rentalPeriod = '',
    DateTime? bumpedAt,
  }) : bumpedAt = bumpedAt ?? DateTime.now();
}

class BidItem {
  final String name, time;
  final double amount;
  final bool verified;
  const BidItem(this.name, this.amount, this.time, {this.verified = true});
}

class ChatItem {
  final String text, time;
  final bool isMe, isLiveLocation;
  final String? locationLabel;
  const ChatItem(this.text, this.isMe, this.time, {this.isLiveLocation = false, this.locationLabel});
}

class KycItem {
  final String id, userName, docType, maskedId, submittedAt;
  KycStatus status;
  KycItem(this.id, this.userName, this.docType, this.maskedId, this.submittedAt, {this.status = KycStatus.pendingReview});
}

class TelemetryItem {
  final String name, device, os, city;
  final int logins, recharges, purchases;
  final double totalSar;
  final bool verified;
  const TelemetryItem(this.name, this.device, this.os, this.city, this.logins, this.recharges, this.totalSar, this.purchases, this.verified);
}

class CoinPkg {
  final String title;
  final int coins, bonus;
  final double priceSar;
  const CoinPkg(this.title, this.coins, this.bonus, this.priceSar);
}

class HarajState extends ChangeNotifier {
  Color primaryColor = AppColors.primary;
  bool enableAuctions = true, enableRentals = true, enablePayPal = true, requireKycToBid = false, maintenanceMode = false;
  int bumpCost = 15, featureCost = 50, goldCoins = 1250;
  int totalDownloads = 48200, dailyLogins = 12450, totalPaypalOps = 3180;

  bool isLoggedIn = false, isGuest = false, verifiedOnly = false;
  bool useGeoFilter = false;
  String userName = 'أحمد الشمري', userPhone = '+966 55 123 4567';
  KycStatus kycStatus = KycStatus.unverified;

  final Map<String, Map<String, List<String>>> geo = {
    'منطقة الرياض': {'الرياض': ['حي الملقا', 'حي الياسمين', 'حي النرجس'], 'الخرج': ['حي الخزامى', 'حي الهدا']},
    'منطقة القصيم': {'بريدة': ['حي الصفراء', 'حي الريان', 'حي النهضة'], 'عنيزة': ['حي الفاخرية', 'حي الأشرفية']},
    'منطقة مكة المكرمة': {'جدة': ['حي الشاطئ', 'حي السلامة'], 'مكة': ['حي العوالي', 'حي الشوقية']},
    'المنطقة الشرقية': {'الدمام': ['حي الفيصلية', 'حي الشاطئ'], 'الخبر': ['حي الحزام الذهبي', 'حي العقربية']},
  };

  String region = 'منطقة الرياض', gov = 'الرياض', district = 'حي الملقا', catId = 'all', query = '', conditionFilter = 'الكل';

  final List<CategoryItem> categories = [
    const CategoryItem('furniture', 'أثاث', Icons.chair_rounded, ['جديد/مستعمل', 'الأبعاد', 'التوصيل']),
    const CategoryItem('rentals', 'شقق وغرف', Icons.apartment_rounded, ['سنوي/شهري/يومي', 'عدد الغرف', 'مؤثثة']),
    const CategoryItem('cars', 'سيارات', Icons.directions_car_rounded, ['الموديل', 'الممشى', 'الفحص']),
    const CategoryItem('phones', 'هواتف', Icons.smartphone_rounded, ['السعة', 'البطارية', 'الضمان']),
    const CategoryItem('auctions', 'مزاد', Icons.gavel_rounded, ['سعر البداية', 'الزيادة', 'المدة']),
  ];

  final List<ListingItem> listings = [
    ListingItem(id: '1', title: 'تويوتا لاندكروزر VXR 2023 فل كامل', categoryId: 'cars', priceSar: 285000, condition: 'مستعمل', region: 'منطقة الرياض', gov: 'الرياض', district: 'حي الملقا', seller: 'معرض النخبة', sellerVerified: true, isFeatured: true, isAuction: true),
    ListingItem(id: '2', title: 'شقة مفروشة فاخرة — إيجار شهري وسنوي', categoryId: 'rentals', priceSar: 3200, condition: 'جديد', region: 'منطقة الرياض', gov: 'الرياض', district: 'حي الياسمين', seller: 'عقارات المملكة', sellerVerified: true, isFeatured: true, isRental: true, rentalPeriod: 'شهري'),
    ListingItem(id: '3', title: 'غرفة مفروشة وسرير خاص — يومي وشهري', categoryId: 'rentals', priceSar: 120, condition: 'جديد', region: 'منطقة القصيم', gov: 'بريدة', district: 'حي الصفراء', seller: 'سكن الواحة', sellerVerified: true, isRental: true, rentalPeriod: 'يومي'),
    ListingItem(id: '4', title: 'طقم كنب مودرن تركي 7 مقاعد', categoryId: 'furniture', priceSar: 2400, condition: 'مستعمل', region: 'منطقة الرياض', gov: 'الرياض', district: 'حي الملقا', seller: 'أحمد الشمري', sellerVerified: true),
    ListingItem(id: '5', title: 'آيفون 16 برو ماكس 256 جيجا ضمان', categoryId: 'phones', priceSar: 4350, condition: 'جديد', region: 'منطقة مكة المكرمة', gov: 'جدة', district: 'حي الشاطئ', seller: 'متجر التقنية', sellerVerified: true, isFeatured: true),
  ];

  double auctionBid = 85500;
  int auctionSeconds = 8075;
  final List<BidItem> bids = [
    const BidItem('س*** الحربي', 85500, 'منذ دقيقة'),
    const BidItem('أ*** الشمري', 85000, 'منذ 3 دقائق'),
  ];

  final List<ChatItem> messages = [
    const ChatItem('مرحباً! تم تجهيز طلبك وجاهز للاستلام.', false, '10:28 ص'),
    const ChatItem('موقع مباشر • 1.5 كم (5 دقائق)', false, '10:28 ص', isLiveLocation: true, locationLabel: 'حي الياسمين، الرياض'),
    const ChatItem('تمام، أنا في الطريق إليك الآن.', true, '10:30 ص'),
  ];

  final List<CoinPkg> packages = const [
    CoinPkg('باقة 200 عملة', 200, 0, 19),
    CoinPkg('باقة 500 عملة', 500, 50, 49),
    CoinPkg('باقة 1,200 عملة', 1200, 150, 99),
  ];

  final List<KycItem> kycQueue = [
    KycItem('k1', 'خالد العتيبي', 'هوية وطنية', '1042****91', 'اليوم 10:30 ص'),
    KycItem('k2', 'سارة الحربي', 'هوية وطنية', '1028****43', 'اليوم 09:15 ص'),
    KycItem('k3', 'يوسف السديري', 'إقامة', '2341****82', 'أمس 04:45 م'),
  ];

  final List<TelemetryItem> telemetry = const [
    TelemetryItem('عبدالرحمن الشمري', 'iPhone 15 Pro', 'iOS 18', 'الرياض', 24, 4, 450, 3, true),
    TelemetryItem('سارة العتيبي', 'Samsung S24', 'Android 15', 'جدة', 18, 3, 320, 2, true),
    TelemetryItem('خالد الحربي', 'iPhone 15 Pro', 'iOS 18', 'بريدة', 31, 6, 780, 5, true),
    TelemetryItem('محمد القحطاني', 'Xiaomi 14', 'Android 14', 'الدمام', 14, 2, 190, 1, false),
  ];

  List<ListingItem> get filtered {
    final list = listings.where((a) {
      if (catId == 'auctions' && !a.isAuction) return false;
      if (catId != 'all' && catId != 'auctions' && a.categoryId != catId) return false;
      if (verifiedOnly && !a.sellerVerified) return false;
      if (!enableRentals && a.isRental) return false;
      if (!enableAuctions && a.isAuction) return false;
      if (useGeoFilter && (a.region != region || a.gov != gov || a.district != district)) return false;
      if (conditionFilter != 'الكل' && a.condition != conditionFilter) return false;
      if (query.trim().isNotEmpty && !a.title.contains(query.trim()) && !a.district.contains(query.trim())) return false;
      return true;
    }).toList();
    list.sort((a, b) => a.isFeatured != b.isFeatured ? (a.isFeatured ? -1 : 1) : b.bumpedAt.compareTo(a.bumpedAt));
    return list;
  }

  void login(String phone) { userPhone = phone; isLoggedIn = true; isGuest = false; dailyLogins++; notifyListeners(); }
  void guest() { isGuest = true; isLoggedIn = false; notifyListeners(); }
  void setGeo(String r, String g, String d) { region = r; gov = g; district = d; notifyListeners(); }
  void setCat(String id) { catId = id; notifyListeners(); }
  void setQuery(String q) { query = q; notifyListeners(); }
  void setFilters(String r, String g, String d, String cond, bool ver, bool geoEnabled) { region = r; gov = g; district = d; conditionFilter = cond; verifiedOnly = ver; useGeoFilter = geoEnabled; notifyListeners(); }
  void clearFilters() { useGeoFilter = false; verifiedOnly = false; conditionFilter = 'الكل'; catId = 'all'; query = ''; notifyListeners(); }

  bool addListing(String title, String cId, double price, String cond, bool auc, bool feat, String rentPeriod) {
    if (feat) {
      if (goldCoins < featureCost) return false;
      goldCoins -= featureCost;
    }
    listings.insert(0, ListingItem(id: '${DateTime.now().millisecondsSinceEpoch}', title: title, categoryId: cId, priceSar: price, condition: cond, region: region, gov: gov, district: district, seller: userName, sellerVerified: kycStatus == KycStatus.verified, isFeatured: feat, isAuction: auc, isRental: cId == 'rentals', rentalPeriod: rentPeriod));
    notifyListeners();
    return true;
  }

  String? placeBid(double inc) {
    if (requireKycToBid && kycStatus != KycStatus.verified) return 'يجب توثيق الهوية للمزايدة';
    auctionBid += inc;
    if (auctionSeconds < 60) auctionSeconds += 180;
    bids.insert(0, BidItem(userName, auctionBid, 'الآن', verified: kycStatus == KycStatus.verified));
    notifyListeners();
    return null;
  }

  void sendMsg(String text, {bool loc = false}) {
    messages.add(ChatItem(text, true, 'الآن', isLiveLocation: loc, locationLabel: loc ? '$district، $gov' : null));
    notifyListeners();
  }

  void payPalRecharge(CoinPkg p) { goldCoins += p.coins + p.bonus; totalPaypalOps++; notifyListeners(); }
  bool bump(ListingItem a) { if (goldCoins < bumpCost) return false; goldCoins -= bumpCost; a.bumpedAt = DateTime.now(); notifyListeners(); return true; }
  bool feature(ListingItem a) { if (goldCoins < featureCost) return false; goldCoins -= featureCost; a.isFeatured = true; notifyListeners(); return true; }
  void submitKyc(String doc, String id) { kycStatus = KycStatus.pendingReview; kycQueue.insert(0, KycItem('k_${DateTime.now().millisecondsSinceEpoch}', userName, doc, id, 'الآن')); notifyListeners(); }
  void reviewKyc(KycItem k, bool ok) { k.status = ok ? KycStatus.verified : KycStatus.rejected; if (k.userName == userName) kycStatus = k.status; notifyListeners(); }
  void addCategory(String name) { categories.add(CategoryItem('c_${DateTime.now().millisecondsSinceEpoch}', name, Icons.category_rounded, ['الحالة', 'السعر'])); notifyListeners(); }
  void setConfig({Color? color, bool? auc, bool? rent, bool? pp, bool? kycBid, bool? maint}) {
    if (color != null) primaryColor = color;
    if (auc != null) enableAuctions = auc;
    if (rent != null) enableRentals = rent;
    if (pp != null) enablePayPal = pp;
    if (kycBid != null) requireKycToBid = kycBid;
    if (maint != null) maintenanceMode = maint;
    notifyListeners();
  }
}

class HarajSaudiApp extends StatefulWidget {
  const HarajSaudiApp({super.key});
  @override
  State<HarajSaudiApp> createState() => _HarajSaudiAppState();
}

class _HarajSaudiAppState extends State<HarajSaudiApp> {
  final HarajState st = HarajState();
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: st,
      builder: (_, __) => MaterialApp(
        title: 'حراج السعودية',
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar', 'SA'),
        supportedLocales: const [Locale('ar', 'SA')],
        localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
        theme: ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: st.primaryColor, primary: st.primaryColor), scaffoldBackgroundColor: AppColors.surface),
        home: st.maintenanceMode
            ? Scaffold(body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.build_circle, size: 64, color: AppColors.gold), const SizedBox(height: 12), const Text('وضع الصيانة مفعل من لوحة الإدارة'), const SizedBox(height: 12), FilledButton(onPressed: () => st.setConfig(maint: false), child: const Text('إيقاف الصيانة'))])))
            : (!st.isLoggedIn && !st.isGuest) ? LoginPage(st) : ShellPage(st),
      ),
    );
  }
}

class LoginPage extends StatelessWidget {
  final HarajState st;
  const LoginPage(this.st, {super.key});
  @override
  Widget build(BuildContext context) {
    final ctrl = TextEditingController(text: '551234567');
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Icon(Icons.storefront_rounded, size: 68, color: st.primaryColor),
            const SizedBox(height: 10),
            const Text('حراج السعودية', textAlign: TextAlign.center, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
            const SizedBox(height: 28),
            TextField(controller: ctrl, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'رقم الجوال السعودي', prefixText: '+966 ', border: OutlineInputBorder())),
            const SizedBox(height: 14),
            FilledButton(onPressed: () => st.login('+966 ${ctrl.text.trim()}'), child: const Text('دخول تجريبي')),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: st.guest, child: const Text('تصفح كزائر')),
          ]),
        ),
      ),
    );
  }
}

class ShellPage extends StatefulWidget {
  final HarajState st;
  const ShellPage(this.st, {super.key});
  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> {
  int idx = 0;
  @override
  Widget build(BuildContext context) {
    final pages = [HomePage(widget.st), widget.st.enableAuctions ? AuctionPage(widget.st) : const Scaffold(body: Center(child: Text('المزادات غير متاحة حالياً'))), AddAdPage(widget.st, () => setState(() => idx = 0)), ChatPage(widget.st), ProfilePage(widget.st)];
    return Scaffold(
      body: IndexedStack(index: idx, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: idx,
        onDestinationSelected: (i) => setState(() => idx = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'الرئيسية'),
          NavigationDestination(icon: Icon(Icons.gavel_outlined), selectedIcon: Icon(Icons.gavel), label: 'مزادات'),
          NavigationDestination(icon: Icon(Icons.add_circle_outline), selectedIcon: Icon(Icons.add_circle), label: 'أضف'),
          NavigationDestination(icon: Icon(Icons.chat_outlined), selectedIcon: Icon(Icons.chat), label: 'الدردشة'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'حسابي'),
        ],
      ),
    );
  }
}

class HomePage extends StatelessWidget {
  final HarajState st;
  const HomePage(this.st, {super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('حراج السعودية'),
        leading: IconButton(icon: const Icon(Icons.admin_panel_settings_rounded), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AdminPage(st)))),
        actions: [
          TextButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalletPage(st))), icon: const Icon(Icons.monetization_on, color: AppColors.gold), label: Text('${st.goldCoins}')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          ListTile(
            tileColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            leading: const Icon(Icons.location_on, color: AppColors.primary),
            title: Text('${st.region} • ${st.gov} • ${st.district}'),
            trailing: const Icon(Icons.arrow_drop_down),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LocationPage(st))),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: TextField(onChanged: st.setQuery, decoration: const InputDecoration(hintText: 'ابحث عن سيارات، شقق، أثاث...', prefixIcon: Icon(Icons.search), filled: true, fillColor: Colors.white, border: OutlineInputBorder()))),
            const SizedBox(width: 8),
            IconButton.filledTonal(icon: const Icon(Icons.tune), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FilterPage(st)))),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            height: 42,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              Padding(padding: const EdgeInsets.only(left: 6), child: FilterChip(label: const Text('الكل'), selected: st.catId == 'all', onSelected: (_) => st.setCat('all'))),
              ...st.categories.where((c) => (c.id != 'auctions' || st.enableAuctions) && (c.id != 'rentals' || st.enableRentals)).map((c) => Padding(padding: const EdgeInsets.only(left: 6), child: FilterChip(label: Text(c.name), selected: st.catId == c.id, onSelected: (_) => st.setCat(c.id)))),
            ]),
          ),
          const SizedBox(height: 12),
          ...st.filtered.map((a) => Card(
            color: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: a.isFeatured ? AppColors.gold : Colors.grey.shade200, width: a.isFeatured ? 1.5 : 1)),
            child: ListTile(
              title: Text(a.title, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('${a.priceSar.toInt()} ر.س${a.rentalPeriod.isNotEmpty ? ' / ${a.rentalPeriod}' : ''} • ${a.gov} - ${a.district}'),
              trailing: a.isFeatured ? const Chip(label: Text('مميز', style: TextStyle(color: Colors.white, fontSize: 11)), backgroundColor: AppColors.gold) : (a.sellerVerified ? const Icon(Icons.verified, color: AppColors.verifiedBlue) : null),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => a.isRental ? RentalPage(a, st) : (a.isAuction ? AuctionPage(st) : ChatPage(st)))),
            ),
          )),
        ],
      ),
    );
  }
}

class FilterPage extends StatefulWidget {
  final HarajState st;
  const FilterPage(this.st, {super.key});
  @override
  State<FilterPage> createState() => _FilterPageState();
}

class _FilterPageState extends State<FilterPage> {
  late String r, g, d, cond;
  late bool ver, geoEnabled;
  @override
  void initState() { super.initState(); r = widget.st.region; g = widget.st.gov; d = widget.st.district; cond = widget.st.conditionFilter; ver = widget.st.verifiedOnly; geoEnabled = widget.st.useGeoFilter; }
  @override
  Widget build(BuildContext context) {
    final gMap = widget.st.geo[r]!;
    final dists = gMap[g] ?? gMap.values.first;
    return Scaffold(
      appBar: AppBar(title: const Text('الفلترة المتقدمة')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        DropdownButtonFormField<String>(value: r, decoration: const InputDecoration(labelText: 'المنطقة', border: OutlineInputBorder()), items: widget.st.geo.keys.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) { if (v == null) return; final fg = widget.st.geo[v]!.keys.first; setState(() { r = v; g = fg; d = widget.st.geo[v]![fg]!.first; }); }),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(value: gMap.containsKey(g) ? g : gMap.keys.first, decoration: const InputDecoration(labelText: 'المحافظة', border: OutlineInputBorder()), items: gMap.keys.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) { if (v == null) return; setState(() { g = v; d = gMap[v]!.first; }); }),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(value: dists.contains(d) ? d : dists.first, decoration: const InputDecoration(labelText: 'الحي', border: OutlineInputBorder()), items: dists.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) => setState(() => d = v ?? d)),
        const SizedBox(height: 12),
        SwitchListTile(title: const Text('عرض إعلانات الحي المحدد فقط'), value: geoEnabled, onChanged: (v) => setState(() => geoEnabled = v)),
        DropdownButtonFormField<String>(value: cond, decoration: const InputDecoration(labelText: 'الحالة'), items: ['الكل', 'جديد', 'مستعمل'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) => setState(() => cond = v ?? cond)),
        SwitchListTile(title: const Text('البائعون الموثقون فقط'), value: ver, onChanged: (v) => setState(() => ver = v)),
        const SizedBox(height: 16),
        FilledButton(onPressed: () { widget.st.setFilters(r, g, d, cond, ver, geoEnabled); Navigator.pop(context); }, child: const Text('تطبيق الفلتر')),
      ]),
    );
  }
}

class AddAdPage extends StatefulWidget {
  final HarajState st;
  final VoidCallback onDone;
  const AddAdPage(this.st, this.onDone, {super.key});
  @override
  State<AddAdPage> createState() => _AddAdPageState();
}

class _AddAdPageState extends State<AddAdPage> {
  final title = TextEditingController(), price = TextEditingController();
  String cId = 'furniture', period = 'شهري';
  bool auc = false, feat = false;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إضافة إعلان جديد')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        DropdownButtonFormField<String>(value: cId, decoration: const InputDecoration(labelText: 'القسم', border: OutlineInputBorder()), items: widget.st.categories.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))).toList(), onChanged: (v) => setState(() => cId = v ?? cId)),
        const SizedBox(height: 10),
        TextField(controller: title, decoration: const InputDecoration(labelText: 'عنوان الإعلان', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: price, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'السعر (ر.س)', border: OutlineInputBorder())),
        if (cId == 'rentals') ...[const SizedBox(height: 10), DropdownButtonFormField<String>(value: period, decoration: const InputDecoration(labelText: 'نوع الإيجار', border: OutlineInputBorder()), items: const [DropdownMenuItem(value: 'سنوي', child: Text('سنوي')), DropdownMenuItem(value: 'شهري', child: Text('شهري')), DropdownMenuItem(value: 'يومي', child: Text('غرف وأسرة يومي'))], onChanged: (v) => setState(() => period = v ?? period))],
        if (widget.st.enableAuctions) SwitchListTile(title: const Text('تفعيل المزاد'), value: auc, onChanged: (v) => setState(() => auc = v)),
        SwitchListTile(title: Text('تمييز بالعملة الذهبية (${widget.st.featureCost})'), value: feat, onChanged: (v) => setState(() => feat = v)),
        OutlinedButton.icon(icon: const Icon(Icons.pin_drop), label: Text('${widget.st.gov} - ${widget.st.district}'), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LocationPage(widget.st)))),
        const SizedBox(height: 12),
        FilledButton(onPressed: () {
          final p = double.tryParse(price.text.trim()) ?? 0;
          if (title.text.trim().isEmpty || p <= 0) return;
          if (!widget.st.addListing(title.text.trim(), cId, p, 'جديد', auc, feat, period)) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('رصيد العملات غير كافٍ'))); return; }
          title.clear(); price.clear(); setState(() { auc = false; feat = false; cId = 'furniture'; period = 'شهري'; }); widget.onDone();
        }, child: const Text('نشر الإعلان')),
      ]),
    );
  }
}

class RentalPage extends StatefulWidget {
  final ListingItem ad;
  final HarajState st;
  const RentalPage(this.ad, this.st, {super.key});
  @override
  State<RentalPage> createState() => _RentalPageState();
}

class _RentalPageState extends State<RentalPage> {
  String tab = 'شهري';
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تفاصيل العقار والحجز')),
      body: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SegmentedButton<String>(segments: const [ButtonSegment(value: 'سنوي', label: Text('سنوي')), ButtonSegment(value: 'شهري', label: Text('شهري')), ButtonSegment(value: 'غرف وأسرة', label: Text('غرف وأسرة'))], selected: {tab}, onSelectionChanged: (s) => setState(() => tab = s.first)),
        const SizedBox(height: 16),
        Card(color: Colors.white, child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(widget.ad.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)), const SizedBox(height: 8), Text('${widget.ad.priceSar.toInt()} ر.س / $tab', style: const TextStyle(fontSize: 22, color: AppColors.primary, fontWeight: FontWeight.bold))]))),
        const SizedBox(height: 16),
        FilledButton(onPressed: () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('عرض تجريبي لطلب الحجز ($tab)'))), child: const Text('تجربة الحجز')),
      ])),
    );
  }
}

class LocationPage extends StatefulWidget {
  final HarajState st;
  const LocationPage(this.st, {super.key});
  @override
  State<LocationPage> createState() => _LocationPageState();
}

class _LocationPageState extends State<LocationPage> {
  late String r, g, d;
  @override
  void initState() { super.initState(); r = widget.st.region; g = widget.st.gov; d = widget.st.district; }
  @override
  Widget build(BuildContext context) {
    final gMap = widget.st.geo[r]!;
    final dists = gMap[g] ?? gMap.values.first;
    return Scaffold(
      appBar: AppBar(title: const Text('تحديد موقع البيع')),
      body: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DropdownButtonFormField<String>(value: r, decoration: const InputDecoration(labelText: 'المنطقة', border: OutlineInputBorder()), items: widget.st.geo.keys.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) { if (v == null) return; final fg = widget.st.geo[v]!.keys.first; setState(() { r = v; g = fg; d = widget.st.geo[v]![fg]!.first; }); }),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(value: gMap.containsKey(g) ? g : gMap.keys.first, decoration: const InputDecoration(labelText: 'المحافظة', border: OutlineInputBorder()), items: gMap.keys.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) { if (v == null) return; setState(() { g = v; d = gMap[v]!.first; }); }),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(value: dists.contains(d) ? d : dists.first, decoration: const InputDecoration(labelText: 'الحي', border: OutlineInputBorder()), items: dists.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) => setState(() => d = v ?? d)),
        const SizedBox(height: 16),
        Expanded(child: Container(decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(14)), child: Center(child: Text('دبوس الموقع: $d، $g', style: const TextStyle(fontWeight: FontWeight.bold))))),
        const SizedBox(height: 12),
        FilledButton(onPressed: () { widget.st.setGeo(r, g, d); Navigator.pop(context); }, child: const Text('تأكيد موقع البيع')),
      ])),
    );
  }
}

class AuctionPage extends StatefulWidget {
  final HarajState st;
  const AuctionPage(this.st, {super.key});
  @override
  State<AuctionPage> createState() => _AuctionPageState();
}

class _AuctionPageState extends State<AuctionPage> {
  Timer? t;
  @override
  void initState() { super.initState(); t = Timer.periodic(const Duration(seconds: 1), (_) { if (mounted && widget.st.auctionSeconds > 0) setState(() => widget.st.auctionSeconds--); }); }
  @override
  void dispose() { t?.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final s = widget.st.auctionSeconds;
    final clock = '${(s ~/ 3600).toString().padLeft(2, '0')}:${((s % 3600) ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
    return Scaffold(
      appBar: AppBar(title: const Text('المزاد المباشر')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: AppColors.primaryDark, borderRadius: BorderRadius.circular(14)), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('الوقت المتبقي', style: TextStyle(color: Colors.white)), Text(clock, style: const TextStyle(color: Colors.amberAccent, fontSize: 22, fontWeight: FontWeight.bold))])),
        const SizedBox(height: 12),
        Card(color: Colors.white, child: ListTile(title: const Text('أعلى سومة حالياً'), subtitle: Text('${widget.st.auctionBid.toInt()} ر.س', style: const TextStyle(fontSize: 26, color: AppColors.primary, fontWeight: FontWeight.bold)))),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: FilledButton(onPressed: () { final e = widget.st.placeBid(500); if (e != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e))); }, child: const Text('زايد +500'))),
          const SizedBox(width: 8),
          Expanded(child: FilledButton(onPressed: () { final e = widget.st.placeBid(1000); if (e != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e))); }, child: const Text('زايد +1000'))),
        ]),
        const SizedBox(height: 14),
        ...widget.st.bids.map((b) => Card(color: Colors.white, child: ListTile(title: Text(b.name), subtitle: Text(b.time), trailing: Text('${b.amount.toInt()} ر.س', style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary))))),
      ]),
    );
  }
}

class ChatPage extends StatefulWidget {
  final HarajState st;
  const ChatPage(this.st, {super.key});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final ctrl = TextEditingController();
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الدردشة والموقع المباشر')),
      body: Column(children: [
        Expanded(child: ListView.builder(padding: const EdgeInsets.all(14), itemCount: widget.st.messages.length, itemBuilder: (_, i) {
          final m = widget.st.messages[i];
          return Align(alignment: m.isMe ? Alignment.centerRight : Alignment.centerLeft, child: Container(margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: m.isMe ? AppColors.primary : Colors.white, borderRadius: BorderRadius.circular(12)), child: Text(m.isLiveLocation ? '📍 ${m.text} (${m.locationLabel ?? ''})' : m.text, style: TextStyle(color: m.isMe ? Colors.white : AppColors.ink))));
        })),
        Container(color: Colors.white, padding: const EdgeInsets.all(8), child: Row(children: [
          IconButton(icon: const Icon(Icons.my_location, color: AppColors.primary), onPressed: () => widget.st.sendMsg('موقع مباشر لمدة 30 دقيقة', loc: true)),
          Expanded(child: TextField(controller: ctrl, decoration: const InputDecoration(hintText: 'اكتب رسالة...', border: InputBorder.none))),
          IconButton.filled(icon: const Icon(Icons.send), onPressed: () { if (ctrl.text.trim().isEmpty) return; widget.st.sendMsg(ctrl.text.trim()); ctrl.clear(); }),
        ])),
      ]),
    );
  }
}

class WalletPage extends StatefulWidget {
  final HarajState st;
  const WalletPage(this.st, {super.key});
  @override
  State<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends State<WalletPage> {
  int sel = 1;
  @override
  Widget build(BuildContext context) {
    final pkg = widget.st.packages[sel];
    return Scaffold(
      appBar: AppBar(title: const Text('محفظة العملات الذهبية')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: AppColors.gold, borderRadius: BorderRadius.circular(16)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('الرصيد الحالي', style: TextStyle(color: Colors.white70)), Text('${widget.st.goldCoins} عملة ذهبية', style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold))])),
        const SizedBox(height: 14),
        ...List.generate(widget.st.packages.length, (i) {
          final p = widget.st.packages[i];
          return Card(color: sel == i ? AppColors.goldLight : Colors.white, child: ListTile(onTap: () => setState(() => sel = i), title: Text(p.title), subtitle: Text(p.bonus > 0 ? '+${p.bonus} هدية' : 'شحن فوري'), trailing: Text('${p.priceSar.toInt()} ر.س', style: const TextStyle(fontWeight: FontWeight.bold))));
        }),
        const SizedBox(height: 14),
        if (widget.st.enablePayPal) FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: AppColors.paypalBlue), icon: const Icon(Icons.account_balance_wallet), label: Text('شحن تجريبي (${pkg.priceSar.toInt()} ر.س)'), onPressed: () { widget.st.payPalRecharge(pkg); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم الشحن التجريبي محلياً'))); }),
      ]),
    );
  }
}

class ProfilePage extends StatelessWidget {
  final HarajState st;
  const ProfilePage(this.st, {super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('حسابي وإعلاناتي')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(color: Colors.white, child: ListTile(leading: const CircleAvatar(child: Icon(Icons.person)), title: Row(children: [Text(st.userName), if (st.kycStatus == KycStatus.verified) const Padding(padding: EdgeInsets.only(right: 6), child: Icon(Icons.verified, color: AppColors.verifiedBlue, size: 18))]), subtitle: Text(st.userPhone))),
        Card(color: Colors.white, child: ListTile(leading: const Icon(Icons.badge, color: AppColors.primary), title: const Text('توثيق الحساب بإثبات الهوية'), trailing: const Icon(Icons.chevron_left), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => KycPage(st))))),
        Card(color: AppColors.goldLight, child: ListTile(leading: const Icon(Icons.monetization_on, color: AppColors.gold), title: Text('${st.goldCoins} عملة ذهبية'), trailing: const Text('شحن عبر PayPal'), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WalletPage(st))))),
        const SizedBox(height: 12),
        ...st.listings.where((a) => st.isLoggedIn && a.seller == st.userName).map((a) => Card(color: Colors.white, child: ListTile(title: Text(a.title), trailing: Wrap(spacing: 4, children: [TextButton(onPressed: () => st.bump(a), child: const Text('رفع')), TextButton(onPressed: () => st.feature(a), child: const Text('تمييز'))])))),
      ]),
    );
  }
}

class KycPage extends StatefulWidget {
  final HarajState st;
  const KycPage(this.st, {super.key});
  @override
  State<KycPage> createState() => _KycPageState();
}

class _KycPageState extends State<KycPage> {
  String doc = 'هوية وطنية';
  final idCtrl = TextEditingController(text: '1088123456');
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('توثيق الحساب')),
      body: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DropdownButtonFormField<String>(value: doc, decoration: const InputDecoration(labelText: 'نوع الوثيقة', border: OutlineInputBorder()), items: const [DropdownMenuItem(value: 'هوية وطنية', child: Text('هوية وطنية')), DropdownMenuItem(value: 'إقامة', child: Text('إقامة'))], onChanged: (v) => setState(() => doc = v ?? doc)),
        const SizedBox(height: 10),
        TextField(controller: idCtrl, decoration: const InputDecoration(labelText: 'رقم الهوية / الإقامة', border: OutlineInputBorder())),
        const SizedBox(height: 14),
        FilledButton(onPressed: () { widget.st.submitKyc(doc, idCtrl.text.trim()); Navigator.pop(context); }, child: const Text('إرسال للتوثيق')),
      ])),
    );
  }
}

class AdminPage extends StatefulWidget {
  final HarajState st;
  const AdminPage(this.st, {super.key});
  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  final newCat = TextEditingController();
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(title: const Text('لوحة التحكم الشاملة'), bottom: const TabBar(tabs: [Tab(text: 'التحليل والأجهزة'), Tab(text: 'تحكم بدون كود'), Tab(text: 'توثيق الهويات')])),
        body: TabBarView(children: [
          ListView(padding: const EdgeInsets.all(14), children: [
            Card(color: Colors.white, child: ListTile(title: const Text('إجمالي التحميلات'), trailing: Text('${widget.st.totalDownloads}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)))),
            Card(color: Colors.white, child: ListTile(title: const Text('مرات الدخول اليوم'), trailing: Text('${widget.st.dailyLogins}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)))),
            Card(color: Colors.white, child: ListTile(title: const Text('عمليات شحن PayPal'), trailing: Text('${widget.st.totalPaypalOps}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)))),
            const SizedBox(height: 10),
            ...widget.st.telemetry.map((u) => Card(color: Colors.white, child: ListTile(title: Text('${u.name} (${u.city})'), subtitle: Text('الهاتف: ${u.device} • دخول: ${u.logins} • شحن: ${u.recharges} (${u.totalSar.toInt()} ر.س) • شراء: ${u.purchases}')))),
          ]),
          ListView(padding: const EdgeInsets.all(14), children: [
            SwitchListTile(title: const Text('تفعيل المزادات'), value: widget.st.enableAuctions, onChanged: (v) => widget.st.setConfig(auc: v)),
            SwitchListTile(title: const Text('تفعيل الإيجار والحجز'), value: widget.st.enableRentals, onChanged: (v) => widget.st.setConfig(rent: v)),
            SwitchListTile(title: const Text('تفعيل PayPal'), value: widget.st.enablePayPal, onChanged: (v) => widget.st.setConfig(pp: v)),
            SwitchListTile(title: const Text('اشتراط التوثيق للمزايدة'), value: widget.st.requireKycToBid, onChanged: (v) => widget.st.setConfig(kycBid: v)),
            SwitchListTile(title: const Text('وضع الصيانة الشامل'), value: widget.st.maintenanceMode, onChanged: (v) => widget.st.setConfig(maint: v)),
            const Divider(),
            Row(children: [
              Expanded(child: TextField(controller: newCat, decoration: const InputDecoration(hintText: 'اسم قسم جديد...', border: OutlineInputBorder()))),
              const SizedBox(width: 8),
              FilledButton(onPressed: () { if (newCat.text.trim().isEmpty) return; widget.st.addCategory(newCat.text.trim()); newCat.clear(); }, child: const Text('إضافة قسم')),
            ]),
          ]),
          ListView(padding: const EdgeInsets.all(14), children: widget.st.kycQueue.map((k) => Card(color: Colors.white, child: ListTile(
            title: Text(k.userName),
            subtitle: Text('${k.docType} • ${k.maskedId} • ${k.submittedAt}'),
            trailing: k.status == KycStatus.pendingReview ? Row(mainAxisSize: MainAxisSize.min, children: [IconButton(icon: const Icon(Icons.check_circle, color: AppColors.primary), onPressed: () => widget.st.reviewKyc(k, true)), IconButton(icon: const Icon(Icons.cancel, color: AppColors.danger), onPressed: () => widget.st.reviewKyc(k, false))]) : Text(k.status == KycStatus.verified ? 'موثق' : 'مرفوض'),
          ))).toList()),
        ]),
      ),
    );
  }
}
