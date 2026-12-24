import 'package:flutter/material.dart';

import '../api.dart' show adminError;
import '../control_kit.dart';
import '../live_preview.dart';
import '../session.dart';
import '../ui.dart';
import 'control_center.dart';
import 'users.dart' show flagOf;
import 'storage.dart' show pickMedia;

// ─────────────────────────── إعدادات التطبيق ───────────────────────────

/// الإعدادات العامة. مفاتيح الخدمات في «تشغيل وإيقاف الخصائص»، والأسعار في «الأسعار والباقات»،
/// وربط الرسائل في «المفاتيح والربط»، حتى يبقى لكل خيار مكان واحد.
class SettingsPage extends StatelessWidget {
  final AdminSession session;
  const SettingsPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) => ControlCenterPage(session: session, sections: _settings);
}

const _settings = [
  ControlSection('الرسائل العامة للمستخدمين', Icons.campaign_rounded, {
    'appConfig.announcement': 'شريط أعلى الصفحة الرئيسية. اتركه فارغاً لإخفائه.',
    'appConfig.maintenanceMessage': 'تظهر للمستخدمين أثناء وضع الصيانة.',
  }),
  ControlSection('صور وفيديو الإعلان', Icons.perm_media_rounded, {
    'appConfig.minPhotos': '',
    'appConfig.maxPhotos': '',
    'appConfig.videoMode': '',
    'appConfig.maxVideoSeconds': '',
    'appConfig.maxVideoMB': '',
  }),
  ControlSection('حدود الإعلانات والمزادات', Icons.straighten_rounded, {
    'listings.titleMin': '',
    'listings.titleMax': '',
    'listings.descMax': '',
    'listings.maxActive': '',
    'auction.maxHours': '',
    'auction.antiSnipeSec': '',
  }),
  ControlSection('الوظائف والمشاوير', Icons.work_rounded, {
    'appConfig.jobExpiryDays': '',
    'appConfig.maxJobsPerUser': '',
    'appConfig.maxCvsPerUser': '',
    'appConfig.driverRadiusKm': 'أبعد مسافة بين السائق ونقطة الاستلام ليصله الطلب.',
    'appConfig.rideSearchTimeoutSec': 'بعدها ينبّه التطبيق العميل بعدم وجود سائق.',
  }),
  ControlSection('مرفقات توثيق الهوية', Icons.verified_user_rounded, {
    'appConfig.kycDocumentPhoto': 'المرفقات خاصة: لا يراها إلا صاحبها ومن لديه صلاحية مراجعة التوثيق.',
    'appConfig.kycSelfieVideo': 'مقطع بالكاميرا الأمامية يقول فيه المستخدم رمزاً عشوائياً ويدير رأسه.',
  }),
];

// ─────────────────────────── أقسام السوق ───────────────────────────

const categoryIconNames = <String, (IconData, String)>{
  'chair': (Icons.chair_rounded, 'أثاث'),
  'apartment': (Icons.apartment_rounded, 'عقار'),
  'car': (Icons.directions_car_rounded, 'سيارة'),
  'phone': (Icons.smartphone_rounded, 'جوال'),
  'gavel': (Icons.gavel_rounded, 'مزاد'),
  'label': (Icons.label_rounded, 'ملصق'),
  'home': (Icons.home_rounded, 'منزل'),
  'pets': (Icons.pets_rounded, 'حيوانات'),
  'sports': (Icons.sports_soccer_rounded, 'رياضة'),
  'computer': (Icons.computer_rounded, 'حاسب'),
  'tools': (Icons.handyman_rounded, 'أدوات'),
  'fashion': (Icons.checkroom_rounded, 'ملابس'),
  'baby': (Icons.child_friendly_rounded, 'أطفال'),
  'game': (Icons.sports_esports_rounded, 'ألعاب'),
  'camera': (Icons.photo_camera_rounded, 'كاميرا'),
  'gift': (Icons.card_giftcard_rounded, 'هدايا'),
  'food': (Icons.restaurant_rounded, 'مطاعم'),
  'shawarma': (Icons.kebab_dining_rounded, 'شاورما'),
  'pizza': (Icons.local_pizza_rounded, 'بيتزا'),
  'pastry': (Icons.bakery_dining_rounded, 'فطائر'),
  'dessert': (Icons.cake_rounded, 'حلويات'),
  'juice': (Icons.local_drink_rounded, 'عصائر'),
  'cart': (Icons.shopping_cart_rounded, 'سلة'),
  'store': (Icons.store_rounded, 'متجر'),
  'business': (Icons.business_center_rounded, 'أعمال'),
  'jobs': (Icons.work_rounded, 'وظائف'),
  'rides': (Icons.local_taxi_rounded, 'مشاوير'),
  'parcel': (Icons.inventory_2_rounded, 'طرد'),
  'truck': (Icons.local_shipping_rounded, 'نقل'),
};

class CategoriesPage extends StatelessWidget {
  final AdminSession session;
  const CategoriesPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/overview'),
      builder: (context, d, reload) => Resettable(
        builder: (key, reset) => _CategoriesForm(key: key, session: session, initial: asMap(d['content']), onSaved: reload, onReset: reset),
      ),
    );
  }
}

class _Cat {
  final String id;
  final TextEditingController name;
  String icon;
  bool active;
  String iconUrl;
  bool rental;
  _Cat(this.id, String n, this.icon, this.active, this.iconUrl, this.rental, VoidCallback onEdit) : name = TextEditingController(text: n) {
    name.addListener(onEdit);
  }
}

class _CategoriesForm extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> initial;
  final VoidCallback onSaved;
  final VoidCallback onReset;
  const _CategoriesForm({super.key, required this.session, required this.initial, required this.onSaved, required this.onReset});

  @override
  State<_CategoriesForm> createState() => _CategoriesFormState();
}

class _CategoriesFormState extends State<_CategoriesForm> with DraftState {
  late final List<_Cat> _cats = [
    for (final c in asMapList(widget.initial['categories']))
      _Cat('${c['id'] ?? ''}', '${c['name'] ?? ''}', categoryIconNames.containsKey(c['icon']) ? '${c['icon']}' : 'label', c['active'] != false, '${c['iconUrl'] ?? ''}', c['rental'] == true || c['id'] == 'rentals', touch),
  ];
  late String _shape = widget.initial['categoryIconShape']?.toString() ?? 'rounded';

  @override
  Map<String, dynamic> body() => {
        'categories': [
          for (var i = 0; i < _cats.length; i++)
            {'id': _cats[i].id, 'name': _cats[i].name.text.trim(), 'icon': _cats[i].icon, 'iconUrl': _cats[i].iconUrl, 'active': _cats[i].active, 'rental': _cats[i].rental, 'order': i + 1},
        ],
        'categoryIconShape': _shape,
      };

  @override
  void dispose() {
    for (final c in _cats) {
      c.name.dispose();
    }
    super.dispose();
  }

  void _add() {
    // المعرّف يُولَّد تلقائياً (أحرف إنجليزية كما يشترط السيرفر)، فلا يحتاج صاحب التطبيق لكتابته.
    final id = 'cat_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
    setState(() => _cats.add(_Cat(id, '', 'label', true, '', false, touch)));
  }

  Future<void> _save() async {
    if (_cats.any((c) => c.name.text.trim().isEmpty)) return showMsg(context, 'اكتب اسماً لكل قسم', error: true);
    if (await sendDraft(widget.session, (c) => widget.session.api.put('/api/admin/content', c), success: 'تم حفظ المحتوى') && mounted) widget.onSaved();
  }

  Future<void> _icon(_Cat c, String v) async {
    if (v == '#upload') {
      final url = await pickAndUploadAdminImage(context, widget.session, square: true);
      if (url != null && url.isNotEmpty && mounted) setState(() => c.iconUrl = url);
      return;
    }
    setState(() {
      c.iconUrl = '';
      if (v != '#remove') c.icon = v;
    });
  }

  @override
  Widget build(BuildContext context) {
    return UnsavedScope(
      count: changed.length,
      onDiscard: widget.onReset,
      child: Column(children: [
        Expanded(
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.all(14),
            header: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              PreviewCard(preview: _preview(), open: false),
              const SizedBox(height: 8),
              const Text('اسحب لترتيب الأقسام، وأوقف القسم لإخفائه من التطبيق. رمز المفتاح يجعل إعلانات القسم إيجاراً بمدة.', style: TextStyle(color: AdminColors.muted)),
              const SizedBox(height: 10),
              const Text('شكل أيقونات الأقسام', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'circle', label: Text('دائري'), icon: Icon(Icons.circle_outlined)),
                  ButtonSegment(value: 'rounded', label: Text('مستدير'), icon: Icon(Icons.rounded_corner_rounded)),
                  ButtonSegment(value: 'square', label: Text('مربع'), icon: Icon(Icons.crop_square_rounded)),
                ],
                selected: {_shape},
                onSelectionChanged: (v) => setState(() => _shape = v.first),
              ),
              const SizedBox(height: 10),
            ]),
            footer: OutlinedButton.icon(onPressed: _cats.length >= 40 ? null : _add, icon: const Icon(Icons.add_rounded), label: const Text('إضافة قسم')),
            itemCount: _cats.length,
            onReorder: (a, b) => setState(() => _cats.insert(b > a ? b - 1 : b, _cats.removeAt(a))),
            itemBuilder: (_, i) => _row(_cats[i], i),
          ),
        ),
        SaveBar(count: changed.length, busy: busy, onDiscard: widget.onReset, onSave: _save),
      ]),
    );
  }

  /// صورة الأيقونة كما تظهر في التطبيق.
  Widget _iconImage(String icon, double size) => NetImage(
        '${widget.session.api.baseUrl}/app-icons/$icon.webp',
        width: size,
        height: size,
        fit: BoxFit.contain,
        error: Icon(categoryIconNames[icon]!.$1, color: AdminColors.primary),
      );

  Widget _preview() => LivePreview(
        session: widget.session,
        focus: 'categories',
        patch: (config) => config['content'] = {...asMap(config['content']), ...body()},
      );

  Widget _row(_Cat c, int i) {
    return Card(
      key: ValueKey('cat-${c.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          ReorderableDragStartListener(
            index: i,
            child: const Tooltip(message: 'اسحب لتغيير الترتيب', child: SizedBox(width: 40, height: 48, child: Icon(Icons.drag_indicator_rounded, color: AdminColors.muted))),
          ),
          PopupMenuButton<String>(
            tooltip: 'الأيقونة أو الصورة',
            icon: c.iconUrl.startsWith('https://')
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(_shape == 'circle' ? 20 : _shape == 'square' ? 3 : 8),
                    child: NetImage(c.iconUrl, width: 30, height: 30, error: const Icon(Icons.broken_image_outlined)),
                  )
                : _iconImage(c.icon, 32),
            onSelected: (v) => _icon(c, v),
            itemBuilder: (_) => [
              const PopupMenuItem(value: '#upload', child: Row(children: [Icon(Icons.upload_rounded), SizedBox(width: 8), Text('صورة من المخزن أو الجوال')])),
              if (c.iconUrl.isNotEmpty) const PopupMenuItem(value: '#remove', child: Row(children: [Icon(Icons.hide_image_outlined), SizedBox(width: 8), Text('إزالة الصورة')])),
              const PopupMenuDivider(),
              for (final e in categoryIconNames.entries) PopupMenuItem(value: e.key, child: Row(children: [_iconImage(e.key, 28), const SizedBox(width: 8), Text(e.value.$2)])),
            ],
          ),
          Expanded(child: TextField(controller: c.name, maxLength: 40, decoration: const InputDecoration(labelText: 'اسم القسم', isDense: true, counterText: ''))),
          IconButton(
            tooltip: c.id == 'rentals' ? 'قسم إيجار دائماً' : c.rental ? 'قسم إيجار: يختار المعلن مدة الإيجار. اضغط للإلغاء' : 'اجعله قسم إيجار بمدة',
            onPressed: c.id == 'rentals' ? null : () => setState(() => c.rental = !c.rental),
            icon: Icon(c.rental ? Icons.key_rounded : Icons.key_off_rounded, color: c.rental ? AdminColors.primary : AdminColors.muted),
          ),
          Switch(value: c.active, onChanged: (v) => setState(() => c.active = v)),
          IconButton(
            tooltip: 'حذف القسم',
            onPressed: () async {
              if (!await confirm(context, 'حذف القسم', 'حذف قسم «${c.name.text}»؟ إعلاناته تبقى بلا قسم ظاهر. إيقافه أسلم إن كانت فيه إعلانات.', ok: 'حذف', danger: true) || !mounted) return;
              setState(() => _cats.remove(c));
              WidgetsBinding.instance.addPostFrameCallback((_) => c.name.dispose());
            },
            icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger),
          ),
        ]),
      ),
    );
  }
}

// ─────────────────────────── المحتوى ───────────────────────────

class ContentPage extends StatelessWidget {
  final AdminSession session;
  const ContentPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/overview'),
      builder: (context, d, reload) => Resettable(
        builder: (key, reset) => _ContentForm(key: key, session: session, initial: asMap(d['content']), onSaved: reload, onReset: reset),
      ),
    );
  }
}

/// شريحة إعلان متحرك في الرئيسية.
class _Slide {
  String id;
  final TextEditingController image;
  final TextEditingController badge;
  final TextEditingController title;
  final TextEditingController subtitle;
  final TextEditingController button;
  final TextEditingController link;
  String linkType;
  bool active;
  _Slide(Map<String, dynamic> m, VoidCallback onEdit)
      : id = m['id']?.toString() ?? '',
        image = TextEditingController(text: m['imageUrl']?.toString() ?? ''),
        badge = TextEditingController(text: m['badge']?.toString() ?? ''),
        title = TextEditingController(text: m['title']?.toString() ?? ''),
        subtitle = TextEditingController(text: m['subtitle']?.toString() ?? ''),
        button = TextEditingController(text: m['buttonText']?.toString() ?? ''),
        link = TextEditingController(text: m['link']?.toString() ?? ''),
        linkType = m['linkType']?.toString() ?? 'none',
        active = m['active'] != false {
    for (final c in [image, badge, title, subtitle, button, link]) {
      c.addListener(onEdit);
    }
  }
  Map<String, dynamic> toJson() => {
        if (id.isNotEmpty) 'id': id,
        'imageUrl': image.text.trim(),
        'badge': badge.text.trim(),
        'title': title.text.trim(),
        'subtitle': subtitle.text.trim(),
        'buttonText': button.text.trim(),
        'linkType': linkType,
        'link': link.text.trim(),
        'active': active,
      };
  void dispose() {
    for (final c in [image, badge, title, subtitle, button, link]) {
      c.dispose();
    }
  }
}

class _ContentForm extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> initial;
  final VoidCallback onSaved;
  final VoidCallback onReset;
  const _ContentForm({super.key, required this.session, required this.initial, required this.onSaved, required this.onReset});

  @override
  State<_ContentForm> createState() => _ContentFormState();
}

class _ContentFormState extends State<_ContentForm> with DraftState {
  List<Map<String, dynamic>> get _cats => asMapList(widget.initial['categories']);
  late final List<_Slide> _slides = [for (final b in asMapList(widget.initial['banners'])) _Slide(b, _touch)];
  late double _interval = ((widget.initial['bannerIntervalSec'] as num?) ?? 5).toDouble().clamp(2, 30);
  late final Map<String, dynamic> _banner = asMap(widget.initial['homeBanner']);
  late bool _bannerOn = _banner['active'] != false;
  TextEditingController _ctrl(Object? v) => TextEditingController(text: '${v ?? ''}')..addListener(_touch);
  late final badgeCtrl = _ctrl(_banner['badge']);
  late final bannerTitleCtrl = _ctrl(_banner['title']);
  late final bannerImgCtrl = _ctrl(_banner['imageUrl']);
  late final phoneCtrl = _ctrl(widget.initial['supportPhone']);
  late final waCtrl = _ctrl(widget.initial['supportWhatsapp']);
  late final termsCtrl = _ctrl(widget.initial['termsUrl']);

  void _touch() => touch();

  @override
  void dispose() {
    for (final sl in _slides) {
      sl.dispose();
    }
    for (final c in [badgeCtrl, bannerTitleCtrl, bannerImgCtrl, phoneCtrl, waCtrl, termsCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Map<String, dynamic> body() => {
        'bannerIntervalSec': _interval.round(),
        'banners': [for (final sl in _slides) sl.toJson()],
        'homeBanner': {'active': _bannerOn, 'badge': badgeCtrl.text.trim(), 'title': bannerTitleCtrl.text.trim(), 'imageUrl': bannerImgCtrl.text.trim()},
        'supportPhone': phoneCtrl.text.trim(),
        'supportWhatsapp': waCtrl.text.trim(),
        'termsUrl': termsCtrl.text.trim(),
      };

  Future<void> _save() async {
    for (var i = 0; i < _slides.length; i++) {
      if (_slides[i].image.text.trim().isEmpty) return showMsg(context, 'الإعلان ${i + 1}: ارفع صورة', error: true);
      if (_slides[i].linkType != 'none' && _slides[i].link.text.trim().isEmpty) return showMsg(context, 'الإعلان ${i + 1}: حدد وجهة الضغط', error: true);
    }
    if (await sendDraft(widget.session, (c) => widget.session.api.put('/api/admin/content', c), success: 'تم حفظ المحتوى') && mounted) widget.onSaved();
  }

  Widget _slideCard(int i) {
    final sl = _slides[i];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text('إعلان ${i + 1}', style: const TextStyle(fontWeight: FontWeight.w800)),
                const Spacer(),
                Switch(value: sl.active, onChanged: (v) => setState(() => sl.active = v)),
                IconButton(
                  tooltip: 'تقديم',
                  onPressed: i == 0 ? null : () => setState(() => _slides.insert(i - 1, _slides.removeAt(i))),
                  icon: const Icon(Icons.keyboard_arrow_up_rounded),
                ),
                IconButton(
                  tooltip: 'تأخير',
                  onPressed: i == _slides.length - 1 ? null : () => setState(() => _slides.insert(i + 1, _slides.removeAt(i))),
                  icon: const Icon(Icons.keyboard_arrow_down_rounded),
                ),
                IconButton(
                  tooltip: 'حذف الإعلان',
                  onPressed: () => setState(() => _slides.removeAt(i).dispose()),
                  icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger),
                ),
              ],
            ),
            _ImageField(
              session: widget.session,
              controller: sl.image,
              label: 'صورة الإعلان (عرضية)',
              onChanged: () => setState(() {}),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: TextField(controller: sl.badge, decoration: const InputDecoration(labelText: 'شارة', isDense: true))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: sl.button, decoration: const InputDecoration(labelText: 'نص الزر', isDense: true))),
              ],
            ),
            const SizedBox(height: 8),
            TextField(controller: sl.title, decoration: const InputDecoration(labelText: 'العنوان', isDense: true)),
            const SizedBox(height: 8),
            TextField(controller: sl.subtitle, decoration: const InputDecoration(labelText: 'وصف قصير', isDense: true)),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: sl.linkType,
              decoration: const InputDecoration(labelText: 'عند الضغط', isDense: true),
              items: const [
                DropdownMenuItem(value: 'none', child: Text('لا شيء')),
                DropdownMenuItem(value: 'url', child: Text('فتح رابط موقع')),
                DropdownMenuItem(value: 'listing', child: Text('فتح إعلان (منتج)')),
                DropdownMenuItem(value: 'category', child: Text('فتح قسم')),
                DropdownMenuItem(value: 'screen', child: Text('فتح شاشة في التطبيق')),
              ],
              onChanged: (v) => setState(() {
                sl.linkType = v ?? 'none';
                sl.link.clear();
              }),
            ),
            if (sl.linkType == 'url' || sl.linkType == 'listing') ...[
              const SizedBox(height: 8),
              TextField(
                controller: sl.link,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: sl.linkType == 'url' ? 'رابط الموقع (https://...)' : 'رقم الإعلان (من صفحة الإعلانات)',
                ),
              ),
            ],
            if (sl.linkType == 'screen') ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: appScreens.containsKey(sl.link.text) ? sl.link.text : null,
                decoration: const InputDecoration(labelText: 'الشاشة', isDense: true),
                items: [for (final e in appScreens.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) => setState(() => sl.link.text = v ?? ''),
              ),
            ],
            if (sl.linkType == 'category') ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _cats.any((c) => c['id'] == sl.link.text) ? sl.link.text : null,
                decoration: const InputDecoration(labelText: 'القسم', isDense: true),
                items: [for (final c in _cats) DropdownMenuItem(value: '${c['id']}', child: Text('${c['name']}'))],
                onChanged: (v) => setState(() => sl.link.text = v ?? ''),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return UnsavedScope(
      count: changed.length,
      onDiscard: widget.onReset,
      child: Column(children: [
        Expanded(child: _list()),
        SaveBar(count: changed.length, busy: busy, onDiscard: widget.onReset, onSave: _save),
      ]),
    );
  }

  Widget _list() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionHeader(
          'الإعلانات المتحركة في الرئيسية',
          trailing: _slides.length < 15
              ? TextButton.icon(
                  onPressed: () => setState(() => _slides.add(_Slide(const {}, _touch))),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('إعلان'),
                )
              : null,
        ),
        const Text('تتقلب تلقائياً بحركة فاخرة، والضغط عليها يفتح الرابط أو الإعلان أو القسم المحدد. عند وجودها تحل محل البنر الثابت.',
            style: TextStyle(color: AdminColors.muted, fontSize: 12)),
        if (_slides.length > 1) ...[
          const SizedBox(height: 6),
          Text('مدة كل إعلان: ${_interval.round()} ثوانٍ'),
          Slider(value: _interval, min: 2, max: 30, divisions: 28, onChanged: (v) => setState(() => _interval = v)),
        ],
        for (var i = 0; i < _slides.length; i++) _slideCard(i),
        const SectionHeader('بنر الصفحة الرئيسية'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('إظهار البنر'),
          value: _bannerOn,
          onChanged: (v) => setState(() => _bannerOn = v),
        ),
        TextField(controller: badgeCtrl, decoration: const InputDecoration(labelText: 'الشارة (مثل: عروض اليوم)')),
        const SizedBox(height: 10),
        TextField(controller: bannerTitleCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'العنوان')),
        const SizedBox(height: 10),
        _ImageField(
          session: widget.session,
          controller: bannerImgCtrl,
          label: 'صورة البنر (اختياري)',
          onChanged: () => setState(() {}),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.wallpaper_rounded),
            title: Text('خلفية صفحة الدخول'),
            subtitle: Text('تُعدَّل من «استوديو التصميم».'),
          ),
        ),
        const SectionHeader('الدعم والشروط'),
        TextField(
          controller: phoneCtrl,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'رقم الدعم'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: waCtrl,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'واتساب الدعم'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: termsCtrl,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'رابط الشروط والأحكام (https)'),
        ),
      ],
    );
  }
}

/// يفتح المخازن: اختيار صورة محفوظة أو رفع جديدة من الجوال، ويعيد رابطها الداخلي.
/// (كل مكان في تطبيق الإدارة يحتاج صورة يمر من هنا، فتظهر المخازن دائماً.)
Future<String?> pickAndUploadAdminImage(BuildContext context, AdminSession session, {bool square = false}) {
  return pickMedia(context, session, kind: 'image', square: square);
}

/// حقل صورة: رفع من الجوال فقط (بدون روابط)، مع معاينة.
class _ImageField extends StatefulWidget {
  final AdminSession session;
  final TextEditingController controller;
  final String label;
  final VoidCallback onChanged;
  const _ImageField({
    required this.session,
    required this.controller,
    required this.label,
    required this.onChanged,
  });

  @override
  State<_ImageField> createState() => _ImageFieldState();
}

class _ImageFieldState extends State<_ImageField> {
  bool _uploading = false;

  Future<void> _upload() async {
    setState(() => _uploading = true);
    final url = await pickAndUploadAdminImage(context, widget.session);
    if (mounted) setState(() => _uploading = false);
    if (url == null || url.isEmpty) return;
    widget.controller.text = url;
    widget.onChanged();
    if (mounted) showMsg(context, 'تم رفع الصورة. لا تنسَ الحفظ لتطبيقها.');
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.controller.text.trim();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            Container(
              width: 96,
              height: 64,
              decoration: BoxDecoration(
                color: AdminColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AdminColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: url.startsWith('https://')
                  ? NetImage(url, fit: BoxFit.cover, error: const Icon(Icons.broken_image_outlined))
                  : const Icon(Icons.add_photo_alternate_outlined, color: AdminColors.muted),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: _uploading ? null : _upload,
                        icon: _uploading
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.upload_rounded),
                        label: Text(_uploading ? 'جاري الرفع...' : url.isEmpty ? 'رفع صورة' : 'تغيير'),
                      ),
                      if (url.isNotEmpty)
                        TextButton(
                          onPressed: () {
                            widget.controller.clear();
                            widget.onChanged();
                          },
                          child: const Text('إزالة', style: TextStyle(color: AdminColors.danger)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────── المناطق والمدن والأحياء ───────────────────────────

/// تعديل مناطق ومدن وأحياء كل دولة: تظهر في تطبيق المستخدمين حسب مفتاح رقم الجوال.
class GeoPage extends StatefulWidget {
  final AdminSession session;
  final String country;
  final String name;
  const GeoPage({super.key, required this.session, required this.country, required this.name});

  @override
  State<GeoPage> createState() => _GeoPageState();
}

class _GeoPageState extends State<GeoPage> {
  late final String _cc = widget.country;
  Map<String, Map<String, List<String>>>? _regions;
  bool _custom = false;
  bool _saving = false;
  int _edits = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _regions = null;
      _error = null;
      _edits = 0;
    });
    try {
      final d = await widget.session.guard(() => widget.session.api.get('/api/admin/geo/$_cc'));
      final raw = asMap(d['regions']);
      if (!mounted) return;
      setState(() {
        _custom = d['custom'] == true;
        _regions = {
          for (final r in raw.entries)
            r.key: {
              for (final c in asMap(r.value).entries)
                c.key: (c.value is List ? (c.value as List).map((e) => e.toString()).toList() : <String>[]),
            },
        };
      });
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    }
  }

  Future<String?> _ask(String title, {String initial = '', String hint = ''}) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true, maxLines: hint.isEmpty ? 1 : 4, decoration: InputDecoration(hintText: hint)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('حفظ')),
        ],
      ),
    );
  }

  Future<void> _save({bool reset = false}) async {
    if (reset && !await confirm(context, 'استعادة القائمة الأصلية', 'تُحذف كل تعديلات مناطق ${widget.name} وتعود القائمة الأصلية. متابعة؟', ok: 'استعادة', danger: true)) return;
    if (!mounted) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      widget.session,
      () => widget.session.api.put('/api/admin/geo/$_cc', reset ? {'reset': true} : {'regions': _regions}),
      success: reset ? 'أُعيدت القائمة الافتراضية' : 'تم حفظ المناطق، وتظهر للمستخدمين فوراً',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) await _load();
  }

  @override
  Widget build(BuildContext context) => UnsavedScope(count: _edits, onDiscard: _load, child: _body());

  Widget _body() {
    final regions = _regions;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Row(
            children: [
              Expanded(child: Text('${flagOf(_cc)} ${widget.name}', style: const TextStyle(fontWeight: FontWeight.w800))),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'إضافة منطقة',
                onPressed: regions == null
                    ? null
                    : () async {
                        final n = await _ask('اسم المنطقة الجديدة');
                        if (n == null || n.isEmpty) return;
                        setState(() {
                          regions.putIfAbsent(n, () => {});
                          _edits++;
                        });
                      },
                icon: const Icon(Icons.add_location_alt_rounded),
              ),
            ],
          ),
        ),
        if (_custom)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              const Expanded(child: Text('هذه القائمة معدّلة من الإدارة.', style: TextStyle(color: AdminColors.gold, fontSize: 12))),
              TextButton(onPressed: _saving ? null : () => _save(reset: true), child: const Text('استعادة الأصلية')),
            ]),
          ),
        Expanded(
          child: regions == null
              ? Center(child: _error == null ? const CircularProgressIndicator() : ErrorView(_error!, onRetry: _load))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 90),
                  children: [
                    for (final r in regions.entries)
                      Card(
                        child: ExpansionTile(
                          title: Text(r.key, style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text('${r.value.length} مدينة', style: const TextStyle(fontSize: 12, color: AdminColors.muted)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'إضافة مدينة',
                                icon: const Icon(Icons.add_rounded),
                                onPressed: () async {
                                  final n = await _ask('مدينة جديدة في ${r.key}');
                                  if (n == null || n.isEmpty) return;
                                  setState(() {
                                    r.value.putIfAbsent(n, () => []);
                                    _edits++;
                                  });
                                },
                              ),
                              IconButton(
                                tooltip: 'حذف المنطقة',
                                icon: const Icon(Icons.delete_outline_rounded, color: AdminColors.danger),
                                onPressed: () async {
                                  if (!await confirm(context, 'حذف ${r.key}؟', 'تُحذف المنطقة ومدنها وأحياؤها.')) return;
                                  setState(() {
                                    regions.remove(r.key);
                                    _edits++;
                                  });
                                },
                              ),
                            ],
                          ),
                          children: [
                            for (final c in r.value.entries)
                              ListTile(
                                dense: true,
                                title: Text(c.key, style: const TextStyle(fontWeight: FontWeight.w700)),
                                subtitle: Text(
                                  c.value.isEmpty ? 'بدون أحياء (يكتبها المستخدم)' : c.value.join('، '),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, color: AdminColors.muted),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'تعديل الأحياء',
                                      icon: const Icon(Icons.edit_note_rounded),
                                      onPressed: () async {
                                        final t = await _ask('أحياء ${c.key}',
                                            initial: c.value.join('، '), hint: 'افصل بين الأحياء بفاصلة');
                                        if (t == null) return;
                                        setState(() {
                                          r.value[c.key] = t
                                              .split(RegExp(r'[،,\n]'))
                                              .map((e) => e.trim())
                                              .where((e) => e.isNotEmpty)
                                              .map((e) => e.startsWith('حي ') ? e : 'حي $e')
                                              .toSet()
                                              .toList();
                                          _edits++;
                                        });
                                      },
                                    ),
                                    IconButton(
                                      tooltip: 'حذف المدينة',
                                      icon: const Icon(Icons.close_rounded, color: AdminColors.danger, size: 18),
                                      onPressed: () => setState(() {
                                        r.value.remove(c.key);
                                        _edits++;
                                      }),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        SaveBar(count: _edits, busy: _saving, onDiscard: _load, onSave: _save),
      ],
    );
  }
}
