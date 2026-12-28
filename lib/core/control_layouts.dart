/// عناصر الواجهة التي ترتّبها الإدارة وتظهرها وتخفيها.
///
/// تنبيه: مولّد كتالوج الخادم (`backend/scripts/build_control_catalog.js`) يقرأ أسطر
/// [ControlItem] أدناه بتعبير نمطي، فاترك كل عنصر في سطر واحد وبالصيغة نفسها.
library;

class ControlItem {
  final String layout;
  final String id;
  final String label;

  /// لا يمكن إخفاؤه (يجوز تغيير موضعه).
  final bool locked;

  /// هل يظهر قبل أن تعدّل الإدارة الترتيب؟
  final bool visible;
  const ControlItem(this.layout, this.id, this.label, {required this.locked, this.visible = true});
}

/// موضع عنصر كما حفظته الإدارة.
class ControlSlot {
  final String id;
  final bool visible;
  const ControlSlot(this.id, this.visible);
}

const List<ControlItem> controlItems = [
  ControlItem('home.sections', 'mains', 'الأقسام الرئيسية', locked: false),
  ControlItem('home.sections', 'categories', 'الأقسام الفرعية', locked: false),
  ControlItem('home.sections', 'search', 'البحث والخريطة والتصفية', locked: false),
  ControlItem('home.sections', 'announcement', 'شريط إعلان الإدارة', locked: false),
  ControlItem('home.sections', 'banner', 'البنر الرئيسي', locked: false),
  ControlItem('home.sections', 'boards', 'لوحات الإعلانات', locked: false),
  ControlItem('home.sections', 'tiles', 'مربعاتك المضافة', locked: false),
  ControlItem('home.sections', 'partners', 'بطاقة «انضم كشريك»', locked: false, visible: false),
  ControlItem('nav.tabs', 'home', 'الرئيسية', locked: true),
  ControlItem('nav.tabs', 'auctions', 'المزاد', locked: false),
  ControlItem('nav.tabs', 'add', 'زر الوسط (يتبع القسم الرئيسي)', locked: false),
  ControlItem('nav.tabs', 'chats', 'الرسائل', locked: false),
  ControlItem('nav.tabs', 'profile', 'حسابي', locked: true),
  ControlItem('profile.tiles', 'listings', 'إعلاناتي', locked: false),
  ControlItem('profile.tiles', 'purchases', 'طلبات الشراء', locked: false),
  ControlItem('profile.tiles', 'shipping', 'طلبات السيارة', locked: false),
  ControlItem('profile.tiles', 'cosmetics', 'متجر الزينة', locked: false),
  ControlItem('profile.tiles', 'business', 'حساب الأعمال', locked: false),
  ControlItem('profile.tiles', 'moderation', 'لوحة الإشراف (للمشرفين)', locked: false),
  ControlItem('profile.menu', 'location', 'موقعي', locked: false),
  ControlItem('profile.menu', 'info', 'الحساب: بيانات الملف الشخصي', locked: false),
  ControlItem('profile.menu', 'cvs', 'الحساب: سيري الذاتية', locked: false),
  ControlItem('profile.menu', 'kyc', 'الحساب: توثيق الهوية', locked: false),
  ControlItem('profile.menu', 'finance', 'الحساب: التقارير المالية والفواتير', locked: false),
  ControlItem('profile.menu', 'debts', 'الحساب: الديون بيني وبين الآخرين', locked: false),
  ControlItem('profile.menu', 'phone', 'الحساب: رقم الجوال', locked: false),
  ControlItem('profile.menu', 'phoneVisibility', 'الحساب: من يرى رقم جوالي', locked: false),
  ControlItem('profile.menu', 'password', 'الحساب: كلمة المرور', locked: false),
  ControlItem('profile.menu', 'liveTracking', 'الحساب: مشاركة الموقع المباشر', locked: false),
  ControlItem('profile.menu', 'theme', 'التطبيق: المظهر والثيمات', locked: false),
  ControlItem('profile.menu', 'music', 'التطبيق: موسيقى الخلفية', locked: false),
  ControlItem('profile.menu', 'support', 'التطبيق: الدعم الفني', locked: false),
  ControlItem('profile.menu', 'logout', 'التطبيق: تسجيل الخروج', locked: true),
  ControlItem('listing.ownerActions', 'bump', 'رفع الإعلان للأعلى', locked: false),
  ControlItem('listing.ownerActions', 'feature', 'تمييز الإعلان', locked: false),
  ControlItem('listing.ownerActions', 'cover', 'تغيير صورة الغلاف', locked: false),
  ControlItem('listing.ownerActions', 'sold', 'تم البيع', locked: false),
  ControlItem('listing.ownerActions', 'delete', 'حذف الإعلان', locked: false),
  ControlItem('details.sections', 'title', 'العنوان', locked: true),
  ControlItem('details.sections', 'price', 'السعر', locked: true),
  ControlItem('details.sections', 'video', 'الفيديو (ضمن الصور أعلى الصفحة)', locked: false),
  ControlItem('details.sections', 'seller', 'البائع', locked: false),
  ControlItem('details.sections', 'location', 'الموقع', locked: false),
  ControlItem('details.sections', 'description', 'الوصف', locked: false),
  ControlItem('details.sections', 'menu', 'المكونات والمقبلات', locked: false),
  ControlItem('details.sections', 'attributes', 'المواصفات', locked: false),
  ControlItem('details.sections', 'transport', 'عروض النقل', locked: false),
  ControlItem('details.sections', 'boards', 'لوحات الإعلانات', locked: false),
  ControlItem('details.sections', 'post', 'التفاعلات والتعليقات', locked: false),
  ControlItem('details.actions', 'request', 'طلب الشراء أو الحجز أو دخول المزاد', locked: true),
  ControlItem('details.actions', 'chat', 'مراسلة البائع', locked: false),
  ControlItem('details.actions', 'transport', 'طلب سيارة نقل', locked: false),
  ControlItem('add.fields', 'title', 'العنوان', locked: true),
  ControlItem('add.fields', 'category', 'القسم', locked: true),
  ControlItem('add.fields', 'price', 'السعر', locked: true),
  ControlItem('add.fields', 'condition', 'حالة السلعة', locked: true),
  ControlItem('add.fields', 'custom', 'خاناتك المضافة', locked: true),
  ControlItem('add.fields', 'geo', 'المنطقة والمدينة', locked: true),
  ControlItem('add.fields', 'description', 'الوصف', locked: false),
  ControlItem('add.fields', 'media', 'الصور والفيديو', locked: true),
  ControlItem('add.fields', 'rental', 'مدة الإيجار (لقسم الإيجار)', locked: true),
  ControlItem('add.fields', 'auction', 'المزاد وخاناته', locked: false),
  ControlItem('add.fields', 'feature', 'تمييز الإعلان', locked: false),
  ControlItem('jobs.tabs', 'offer', 'وظائف شاغرة', locked: true),
  ControlItem('jobs.tabs', 'seeker', 'باحثون عن عمل', locked: false),
  ControlItem('jobs.tabs', 'cv', 'السير الذاتية', locked: false),
  ControlItem('support.items', 'chat', 'محادثة مباشرة', locked: false),
  ControlItem('support.items', 'tickets', 'تذاكر الدعم', locked: true),
  ControlItem('support.items', 'phone', 'اتصال', locked: false),
  ControlItem('support.items', 'whatsapp', 'واتساب', locked: false),
  ControlItem('support.items', 'terms', 'الشروط والأحكام', locked: false),
  ControlItem('track.sections', 'steps', 'مراحل الطلب', locked: false),
  ControlItem('track.sections', 'driver', 'بطاقة الكابتن والاتصال به', locked: true),
  ControlItem('track.sections', 'codes', 'رموز الاستلام والتسليم', locked: true),
  ControlItem('track.sections', 'summary', 'ملخص الرحلة والسعر', locked: true),
  ControlItem('track.sections', 'photos', 'صور الكابتن', locked: false),
  ControlItem('track.sections', 'parcel', 'تفاصيل الطرد', locked: false),
  ControlItem('track.sections', 'rating', 'التقييم', locked: false),
  ControlItem('ride.sections', 'recent', 'الوجهات السابقة', locked: false),
  ControlItem('ride.sections', 'service', 'اسم الخدمة والمسافة', locked: false),
  ControlItem('ride.sections', 'details', 'تفاصيل الطرد أو النقل أو السطحة', locked: true),
  ControlItem('ride.sections', 'vehicles', 'السيارات وأسعارها', locked: true),
  ControlItem('ride.sections', 'quick', 'الموعد والملاحظة والدفع', locked: false),
  ControlItem('ride.sections', 'total', 'السعر التقديري', locked: false),
  ControlItem('job.parts', 'tags', 'الخدمة والبعد والرمز', locked: false),
  ControlItem('job.parts', 'route', 'الاستلام والتوصيل', locked: true),
  ControlItem('job.parts', 'info', 'المسافة والعمال والموعد', locked: false),
  ControlItem('job.parts', 'note', 'ملاحظة العميل', locked: false),
  ControlItem('job.parts', 'customer', 'العميل والاتصال به', locked: true),
  ControlItem('job.parts', 'store', 'المتجر والمبالغ والفاتورة', locked: true),
  ControlItem('job.parts', 'photos', 'الطرد والصور', locked: true),
  ControlItem('job.parts', 'support', 'مشكلة؟ تواصل مع الدعم', locked: false),
  ControlItem('order.parts', 'items', 'الأصناف', locked: true),
  ControlItem('order.parts', 'total', 'المجموع', locked: true),
  ControlItem('order.parts', 'state', 'وقت الجاهزية وسبب الاعتذار', locked: true),
  ControlItem('order.parts', 'courier', 'المندوب والفاتورة', locked: true),
  ControlItem('order.parts', 'address', 'العنوان', locked: false),
  ControlItem('order.parts', 'note', 'ملاحظة العميل', locked: false),
  ControlItem('order.parts', 'staff', 'الموظف الذي استلمه', locked: false),
  ControlItem('order.parts', 'actions', 'أزرار الطلب', locked: true),
  ControlItem('order.parts', 'support', 'مشكلة؟ تواصل مع الدعم', locked: false),
  ControlItem('trip.parts', 'route', 'من وإلى', locked: true),
  ControlItem('trip.parts', 'distance', 'المسافة وعمال التحميل', locked: false),
  ControlItem('trip.parts', 'driver', 'السائق وجواله', locked: false),
  ControlItem('trip.parts', 'cost', 'التكلفة', locked: true),
  ControlItem('trip.parts', 'actions', 'التتبع والإلغاء', locked: true),
  ControlItem('trip.parts', 'support', 'مشكلة؟ تواصل مع الدعم', locked: false),
  ControlItem('login.sections', 'name', 'الشعار واسم التطبيق', locked: false),
  ControlItem('login.sections', 'tagline', 'الجملة تحت الاسم', locked: false),
  ControlItem('login.sections', 'tabs', 'تسجيل الدخول ومستخدم جديد', locked: true),
  ControlItem('login.sections', 'card', 'بطاقة الدخول', locked: true),
  ControlItem('login.sections', 'quick', 'الأزرار الدائرية', locked: false),
  ControlItem('map.buttons', 'layer', 'الخريطة العادية والقمر الصناعي', locked: true),
  ControlItem('map.buttons', 'zoom', 'التكبير والتصغير', locked: false, visible: false),
  ControlItem('map.buttons', 'me', 'موقعي', locked: false),
  ControlItem('login.quick', 'guest', 'دخول الزائر', locked: true),
  ControlItem('login.quick', 'support', 'الدعم الفني', locked: false),
  ControlItem('login.quick', 'screens', 'شاشة طلبات', locked: true),
  ControlItem('login.quick', 'business', 'حساب أعمال', locked: false),
  ControlItem('auction.sections', 'photo', 'الصورة', locked: false),
  ControlItem('auction.sections', 'title', 'العنوان والبائع', locked: true),
  ControlItem('auction.sections', 'figures', 'السعر والوقت المتبقي', locked: true),
  ControlItem('auction.sections', 'bid', 'المزايدة والشراء الفوري', locked: true),
  ControlItem('auction.sections', 'history', 'سجل المزايدات', locked: false),
];

/// الترتيب النهائي للعناصر الظاهرة في [layoutId]:
/// المجهول يُتجاهل، والناقص يوضع بعد أقرب عنصر يسبقه في الترتيب الافتراضي، والمقفل لا يُخفى.
/// [hidden]: مع المخفي في مكانه، لما تبقى أماكنه فارغة.
List<String> resolveLayout(String layoutId, List<ControlSlot>? saved, {bool hidden = false}) {
  final items = [for (final i in controlItems) if (i.layout == layoutId) i];
  if (saved == null || saved.isEmpty) return [for (final i in items) if (hidden || i.visible || i.locked) i.id];
  final byId = {for (final i in items) i.id: i};
  final seen = <String>{};
  final order = <ControlSlot>[
    for (final s in saved)
      if (byId.containsKey(s.id) && seen.add(s.id)) s,
  ];
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    if (!seen.add(item.id)) continue;
    // العناصر السابقة كلها موجودة الآن في القائمة، فالسابق مباشرةً هو الأقرب.
    final at = i == 0 ? 0 : order.indexWhere((s) => s.id == items[i - 1].id) + 1;
    order.insert(at, ControlSlot(item.id, item.visible));
  }
  return [for (final s in order) if (hidden || s.visible || byId[s.id]!.locked) s.id];
}
