# حراج السعودية: دليل العمل على المشروع

منصة إعلانات مبوبة ومزادات ومشاوير ووظائف. المستودع يضم تطبيقي Flutter وخادم Node واحدًا.

## القواعد الأساسية (إلزامية)

1. **كل زر يرتبط بوظيفة حقيقية في الخادم، بلا بيانات وهمية.** لا `onPressed: () {}`، ولا رسالة نجاح قبل رد الخادم، ولا قوائم ثابتة تُعرض كأنها بيانات. إن لم توجد الواجهة في الخادم فأنشئها أولًا أو لا تضف الزر.
2. **الصلاحيات تُفحص في الخادم وليس في الواجهة فقط.** إخفاء الزر تحسين للعرض وليس حماية. كل مسار `/api/admin/*` جديد يحتاج `requirePerm('...')`، وكل مسار مستخدم يعدّل بيانات يحتاج `requireAppKey, requireUser` مع فحص ملكية العنصر.
3. **لا تُكتب المفاتيح أو كلمات المرور في الكود أبدًا**، ولا في الاختبارات أو السجلات أو الوثائق أو رسائل الـ commit. مكانها متغيرات البيئة في Render، أو صفحة «المفاتيح والربط» في تطبيق الإدارة (تُحفظ مشفرة عبر `backend/keys.js`)، أو GitHub Secrets. قيم الاختبارات تكون مصطنعة بوضوح. إن وجدت سرًا مكشوفًا فاذكر الملف والسطر فقط دون قيمته.
4. **الردود والواجهة بالعربية مع دعم الاتجاه من اليمين لليسار.** يشمل ذلك الرد على صاحب المشروع، ونصوص الواجهة، ورسائل الخطأ التي تصل للمستخدم.

## بنية المشروع

| الجزء | المجلد | الوصف |
|---|---|---|
| تطبيق المستخدم | `lib/` | Flutter، الحزمة `haraj_saudi_app` |
| تطبيق الإدارة | `admin_app/` | Flutter منفصل، الحزمة `haraj_admin` |
| الخادم | `backend/` | Node.js و Express، يعمل على Render |

تطبيق المستخدم **يعتمد على `admin_app` كحزمة محلية** (`path: admin_app`) ويعرض صفحاتها للمشرفين داخل «لوحة الإشراف». لذلك أي تعديل في `admin_app/lib` قد يؤثر في التطبيقين.

### تطبيق المستخدم `lib/`
- `main.dart`: الحالة المركزية `HarajState` والرئيسية وتفاصيل الإعلان وإضافة إعلان وشحن العملات. ملف كبير، فضع الصفحات الجديدة في `lib/features/`.
- `auth/phone_auth_pages.dart`: الدخول برمز SMS وكلمة المرور.
- `core/ui_text.dart`: **استورده بدل `material.dart`**؛ نصوصه الثابتة تُعدّل من الإدارة. محتوى المستخدمين يُعرض بـ`RawText`.
- `core/remote_control.dart` و`core/control_layouts.dart`: قراءة القيم والقوائم والترتيب والنصوص من الإدارة، ومعها قوالب الجمل المتغيرة (`applyTexts`) وشكل كل نص (`TextLook`: لون وحجم وإخفاء، بمفتاح `style:ID`). كل `ControlItem` في سطر واحد لأن المولّد يقرؤه نصيًا.
- `features/shared/`: العناصر المشتركة، ابحث فيها قبل إنشاء عنصر جديد.
- `core/custom_content.dart` و`features/custom_content.dart`: خانات الإعلان والمربعات التي تنشئها الإدارة. فتح وجهة بنر أو مربع يمر بـ`openContentLink`، وشاشة جديدة تُضاف إلى `openAppScreen` وإلى `TILE_SCREENS` في الخادم.
- `core/app_icons.dart`: ‏`AppIcon` بدل `Icon` للأيقونات الظاهرة (الأقسام والشريط السفلي والمربعات)، فتُستبدل صورتها من الاستوديو. بقية الرموز `Icon` من `ui_text.dart` تُستبدل أيضاً، وأسماؤها في `backend/app_icons/glyphs.json` مع صورها في `glyphs/`؛ أضف إليهما أي رمز جديد. أيقونة جديدة: أضفها إلى `_keys` وإلى `backend/app_icons/icons.json` مع ملفيها.
- `admin_main.dart` و`features/live_preview.dart`: مدخل تطبيق الإدارة، ومعاينته التي تعرض شاشات هذا التطبيق نفسها. ما يحدث عند فتح الشاشات (أذونات، طلبات) يجب أن يتوقف إن كان `previewFocus` غير فارغ.
- `features/shared/app_refresh.dart`: السحب للتحديث `AppRefresh` بدل `RefreshIndicator` (يأتي من `ui_text.dart`)، وأشكاله وحركته ومكانه خانات `ref*` في الاستوديو: رسمة ملونة جديدة في `refresh_art.dart` ومقابلها بلون واحد في `_icons` أو `RefreshPainter`، واسمها في خيارات `refShape`. `features/auction_live.dart`: المطرقة وشريحة المزايد وإخفاء الأسماء. `features/feature_days.dart`: أيام التمييز المكتوبة. `features/privacy_page.dart`: الخصوصية، والأزرار تتبع `PublicProfile.allows()`.
- `core/push.dart`: تسجيل الجوال وقنوات الصوت (قناة لكل نوع). ضغط الإشعار يمر بـ`notificationTarget` في `features/notifications_page.dart`، فأضف وجهة أي `kind` جديد هناك. إذن الإشعارات في `core/notify_access.dart`: من لم يسمح يظهر له تنبيه في الجرس وتذكير دوري، ويعرف الخادم ذلك عبر `allowed`.
- `core/app_sounds.dart`: أصوات الأحداث داخل التطبيق (`AppSounds.play('chatIn')`)، وحدث جديد يُضاف إلى `EVENTS` في `backend/sounds.js`. النغمات المرفوعة تُدمج وقت البناء عبر `.github/scripts/push_tones.py` و`PUSH_TONES`.
- `core/fine_look.dart`: القياسات والألوان الدقيقة لكل شاشة (`fine('key')`). خانة جديدة = `FineItem` في سطر واحد ثم تشغيل المولّد، فتظهر في الاستوديو تلقائيًا. القوائم المنسدلة في `core/menu_look.dart` (‏`DropdownButtonFormField` و`PopupMenuItem` من `ui_text.dart` لا من `material.dart`)، وكذلك النوافذ في `core/popup_look.dart` (‏`showDialog` و`showModalBottomSheet` و`AlertDialog`)، وبروز الأزرار في `core/button_fx.dart`، ونافذة الجرس في `features/notice_panel.dart`، والوجوه في `features/emoji_panel.dart`. إدارة الإعلان في `features/listing_actions.dart` (النقاط الثلاث) فقط. نوع خط عنصر وسماكته: خانتا `[key]Font` و`[key]Weight` مع `TextStyle.fineFont('key')`. خيارات اختفاء الشريط السفلي كلها `navHide*` في مجموعته وتطبيقها `NavHider`. أي بحث وتصفية في صفحة قائمة: سطر واحد (`CompactSearch` وزر تصفية يفتح نافذة) لا صفوف أزرار كبيرة. أزرار الاختيار `PickChip` في صف `PickRow`، والثلاثة في `features/shared/uia_widgets.dart` بمقاسات `find*` و`pick*`؛ لا تستخدم `ChoiceChip` مباشرة.
- خانات المشاوير والتتبع والسائق في مجموعة `rides`، والطلبات والمتجر في `orders`، والتعليقات والمزادات والوظائف (`cm*` و`auc*` و`wk*`) في `market`، والدخول (`lg*`) في `login`. ترتيب أجزاء شاشة أو بطاقة وإخفاؤها: قائمة `ControlItem` جديدة وعنوانها في `LAYOUT_TITLES` بالمولّد، وتُعرض بـ`laidOut(ids, parts)` من `uia_widgets.dart`، والرموز والمبالغ وأزرار الطلب `locked: true`. كل شاشة منها لها معاينة وعيّنة في `live_preview.dart` ويفحص `test/screens_control_test.dart` أصغر مقاساتها وأكبرها.
- مظهر قسم رئيسي أو شريط فرعياته أو فرعي واحد: `SectionLook` (`look` و`subLook` و`subLooks` في `checkLook` وجدول `section_looks`) فوق خانات الاستوديو. أزرار أي خريطة `MapButtons` (قائمة `map.buttons` وخانات `mapBtn*`)، وخط الطريق `routeLine()`، وكلاهما في `features/maps/app_map.dart`؛ لا تضع زراً عائماً على خريطة بغيرهما.
- `features/pay_methods.dart`: اختيار طريقة الدفع (`pickPayMethod` و`payLabelOf`) والشحن بالتحويل وبطاقة حسابات التجربة. لا تكتب «كاش» نصاً ثابتاً.
- `features/theme_scene.dart`: خلفية الثيم (صورة أو فيديو مع حركة وتأثير) خلف كل الشاشات عبر `AppBackground`، وتتوقف مع «تقليل الحركة» وإيقاف المستخدم `st.themeMotion`. شريطا الثيم وأيقوناته تُلبس عبر `st.wearPreset` وتسبق الاستوديو (`FineLook.theme` و`AppIcon.themed`). صفحة الاختيار `theme/theme_settings_page.dart`.
- `core/launcher_look.dart`: أيقونة التطبيق واسمه على شاشة الجوال دون تحديث: ستة مداخل ثابتة (`Look1..6`) يضيفها `.github/scripts/app_identity.py` وقت البناء من «هوية التطبيق»، ويبدّل بينها `branding/user/kotlin/MainActivity.kt` والتطبيق في الخلفية. الشكل الجديد يحتاج بناءً واحداً، ومن لا يحمل بصمته تبقى أيقونته الأساسية. لا تحذف مدخلاً ولا تغيّر اسمه.
- `core/health_log.dart`: زمن الفتح والرد والأخطاء البرمجية، تُرسل لصفحة المراقبة بلا نص كتبه المستخدم. شاشة جديدة في «كل شاشة على حدة»: `FinePage` في سطر واحد ومعرّفها في `_pageLookId`.
- `core/listing_finder.dart`: البحث والتصفية والقرب والدفعات من الخادم (`backend/listing_search.js` عبر `/api/listings`). معيار جديد يُضاف إلى `listingFilters` وإلى `parse()`. إعلان قد لا يكون في الرئيسية: اقرأه بـ`knownListing(id)` والمزادات بـ`auctionListings`، لا من `listings`. الخريطة في `features/listings_map_page.dart`.
- `features/home_layout.dart`: أعلى الرئيسية (شريط الأقسام `CategoryStrip`، وطيّه عند النزول `HomeStage`). الثابت الأقسام والبحث فقط، وما عداهما يتحرك مع الإعلانات. لا تُضف شيئاً ثابتاً يأخذ من مساحة الإعلانات.
- `features/bar_skins.dart`: أنماط الشريطين العلوي والسفلي (نمط جديد = سطر في `BarSkin.of` وفي خياري `topSkin` و`navSkin`). `features/nav_bar.dart`: الشريط السفلي وفجوته وزر الوسط الواحد، واسمه ورمزه ووظيفته من القسم الرئيسي المفتوح (`st.main`). `features/main_sections.dart`: الأقسام الرئيسية فوق الفرعية (`MainTabs`) ومحتوى غير الإعلانات منها؛ تعريفها `mainSections` في `control_content.js`، ونوع جديد يُضاف إلى `SECTION_KINDS` وإلى `MainSection.listFrom` و`mains` و`MainSectionBody`. قسم الإيجار يُعرف بـ`isRentalCategory` لا بالمعرّف. الخدمات تعرض `UberRidePage(embedded: true)` بتفاصيل كل خدمة، وزر الوسط ينفّذ `st.rideSearch`. طريقة العرض لكل قسم رئيسي (قائمة أو شبكة `ProductGrid`، وشريط المطاعم `StoreStrip`) في `checkView` و`features/product_grid.dart`، وأصحاب الإعلانات من `/api/listings?stores=1`. خيارات النشر وشكل الزر لكل قسم رئيسي في `checkPublish` و`PublishRules` ويفرضها `POST /api/listings` عبر `publishRules`؛ وقسم فرعي جديد من النموذج نفسه يمر بـ`newSubSections`. من يرى كل قسم وفرعه (`access` و`subs`) يفحصه `allows` داخل `hiddenFor`، ولا تُنشر قوائمه للتطبيق؛ ومن ينشر (`publish.who`) يفحصه `mayPublish`، وترتيب خانات النشر `PublishRules.order`، ووضع الشاشة في `checkScreen`. محررها `_MainForm` و`admin_app/lib/pages/section_rules.dart`. `features/publish_sheet.dart`: كل نشر يبدأ من زر الإضافة عبر `openPublish`؛ نوع نشر جديد يُضاف إلى `publishKinds` ولا يُعطى زراً في صفحته. السيرة الذاتية ليست نشراً: مكانها الحساب والتقديم على وظيفة.
- قسم «الشريطان العلوي والسفلي وأيقوناتهما» في الإدارة (`admin_app/lib/pages/studio_bars.dart`) يجمع خانات الشريطين من مخطط الاستوديو بدل عرضها فيه، ومعه أشكال جاهزة `barPresets`. خانة جديدة لهما: `FineItem` بمفتاح `nav*` أو `top*` فتظهر فيه وحدها. محتوى الشريط العلوي (الصورة والترحيب والاسم والجرس والمحفظة) خاناته `pill*` ورسمه `_HomeTopPill`، وارتفاعه يُحسب من `_tall`. كسوتهما `BarSkin.finish`، وحركة الأيقونة `_NavMotion`.
- الشريط السفلي بلا خلفية: `navShape=bare` في `nav_bar.dart` (`_BareIcon`) وخاناته `navBare*`، وصور أيقوناته من «أيقونات التطبيق». المحتوى يمتد خلفها، فأي قائمة في تبويب تضيف `MediaQuery.paddingOf(context).bottom` أسفلها.
- `features/cart.dart`: سلة الوجبات (`st.cart`) وشريطها، لكل قسم رئيسي فُعّل له `cart`، ومن بائع واحد. زر الوسط في هذا القسم هو السلة، وأصنافه من «إدارة المتجر» فقط (`control.isStore`). زر أو مربع تخفيه الإدارة يبقى مكانه فارغاً (`hideKeep` و`control.allIds`). السعر والمجموع من `backend/cart_orders.js` (`/api/requests/cart`)، وكل طلبات المستخدم (متاجر ومشاوير وعروض وواردة) في صفحة «طلباتي» الواحدة `PurchaseRequestsPage` بتصفية `tab`، وفي الإدارة ضمن «الطلبات». البنر أعلى الرئيسية بارتفاع `homeBannerHeight`، ويختفي عند النزول.
- `features/business/store_manager.dart`: إدارة متجر حساب الأعمال لصاحبه وموظفيه (الأصناف والأقسام والموظفون). `features/menu.dart`: مكونات الصنف ومقبلاته: محررها ونافذة اختيارها قبل السلة. سطر السلة مفتاحه الصنف مع إضافاته (`CartLine.key`)، لا معرّف الإعلان.
- `features/business/order_board.dart` (لوحة طلبات المتجر، ومنها `board_state` و`order_parts`) و`receipt.dart` (الطباعة) و`order_screens_page.dart` (شاشة بحساب خاص للجهاز) و`order_alerts.dart` (الطلب الوارد للمتجر والسائق فوق أي صفحة مع ضبط النغمة، عبر `st.alerts`). النغمة المستمرة `AppSounds.loop` و`stop`. `stock_sale.dart`: الكمية وسعر العرض وساعات العمل، و`features/shared/sale_tag.dart` لعرضها. السعر المعروض دائماً `item.displayPrice`.
- `core/ad_board.dart` و`features/ad_board_view.dart`: لوحات الإعلانات (`boards`) بمكانها وحجمها وشكلها وحركتها وشرائحها (صورة أو فيديو أو كتابة)، ومعالم الدولة (`landmarks`) مكان البنر الفارغ، وزر تبديل الدولة `CountrySwitch` (`st.showCountry`؛ «الكل» يبقي شكل دولته، ودولة محددة تعطي شكلها). مكان أو شكل أو حركة جديدة: في `backend/ad_boards.js` ثم في `AdBoardView`. محررهما `admin_app/lib/pages/ad_boards.dart` بصلاحية `ads.boards`. صور المعالم ملفات في `backend/landmarks/` بمصدرها ورخصتها، وتُنسخ إلى المخزن السحابي وحدها (`storeLandmarks`). الدول المسموحة لمستخدم `choicesOf` في `country_rules.js`، ولا تثق بترويسة `x-view-country` وحدها.
- `features/support_link.dart`: الدعم عن طلب أو إعلان محدد: ضع `SupportButton` أو `openSupportFor(kind, id)` ولا تفتح محادثة عامة من صفحة عنصر.
- `admin_app/lib/plate_view.dart` و`features/shared/vehicle_plate.dart`: لوحة المركبة بشكل دولتها ونوعها، للتطبيقين معاً. ما يُحفظ يمر بـ`cleanPlate` في `ride_pricing.js`.
- الزائر: `ensureSignedIn(context, st)` تعرض نافذة «تسجيل الدخول» و«إنشاء حساب جديد»؛ استدعها قبل أي إجراء يحتاج حسابًا.
- الأقسام الموقوفة تُخفى بـ`screenOn` و`linkOn` و`categoryOn` في `HarajState`، فاستخدمها لكل مدخل جديد. الدول من `core/market_countries.dart` لا من `Countries` مباشرة.
- الأذونات: `PermissionsFlow` في `features/experience/experience.dart`؛ الإجباري المرفوض يعرض `PermissionBlockPage`، ولا تضف رسالة قبل إذن دون فحص وضع `system`.
- `features/business/driver_tracking.dart`: موقع السائق المباشر (`st.driver`) إجباري للاتصال وقبول الطلبات، ويفرضه الخادم بـ`liveOk` في `partners.js` (الخطأ `DRIVER_LOCATION`، والإعدادات `rides.live*`). من يرى التتبع يحدده `viewerOf`.
- `core/`: عميل الخادم `api_client.dart` (يحوّل أكواد الخطأ إلى رسائل عربية)، والنماذج والموقع والحفظ المحلي.
- `features/`: صفحات الميزات، ومنها `rides/` و`jobs/` و`business/` و`moderation/`.
- `theme/`: الثيمات والألوان.
- بدون `BACKEND_URL` يعمل التطبيق في **وضع تجريبي محلي** (`liveMode` غير مفعّل). هذا سلوك قديم للعرض، فلا توسّعه ولا تجعل أي ميزة جديدة تعتمد عليه.

### تطبيق الإدارة `admin_app/lib/`
- `sections.dart`: شجرة الأقسام `adminTree`، وكل صفحة مربوطة بصلاحية (`permission` أو `anyOf`).
- `control_kit.dart`: المسودة وشريط الحفظ وحارس الخروج لكل صفحة إعدادات.
- `nav.dart`: التنقل، و`session.dart`: الجلسة و`can()` و`guard()` وتأكيد كلمة المرور.
- `api.dart`: عميل الخادم، و`ui.dart`: العناصر المشتركة مثل `runAction` و`confirm` و`Loader` و`showMsg`.
- `brand.dart`: هوية تطبيق الإدارة ومهلة الخروج من `/api/public/admin-app`، وصفحات أجهزته وقيوده وشكله في `pages/admin_app.dart`.
- `live_preview.dart`: ‏`LivePreview` للمعاينة قبل الحفظ؛ لا ترسم نسخة من واجهات التطبيق هنا.
- `pages/partner_store.dart`: متجر حساب الأعمال من الإدارة (الاستقبال والساعات والخصم والمخزون والموظفون والشاشات).
- `transport_io.dart` و`transport_web.dart`: الاتصال بالخادم على الجوال وفي المتصفح. لا تستورد `dart:io` في غير الأول.
- `pages/monitor.dart`: قسم المراقبة. `pages/admin_updates.dart`: تثبيت تطبيق الإدارة وتحديثه، ورقم النسخة من `ADMIN_BUILD` الذي يمرره CI (صفر محليًا وفي المتصفح فلا يظهر تنبيه).
- `pages/dashboard.dart`: الرئيسية من `backend/dashboard.js` (`/api/admin/dashboard`). كل رقم يُضغط ويفتح صفحته بتصفيته عبر `openNodePage(..., args)` و`NavArgs`؛ رقم جديد يحتاج تصفية بالشرط نفسه في مسار صفحته (`AD_CHECKS` و`limited` و`idle`)، وقسم جديد يُضاف إلى `_parts`، واسم عملية جديدة في `audit` إلى `auditLabel`. `pages/country_desk.dart`: لوحة الدولة ومديروها ونسخ إعداداتها (`/api/admin/control/copy`). `flag.dart`: الأعلام صوراً. `AdminUpdatePrompt` في `admin_updates.dart`: رسالة التحديث المنبثقة.
- `pages/`: صفحات الأقسام.

### الخادم `backend/`
- `server.js`: نقطة البداية، والدخول وOTP وكلمة المرور، وPayPal، وتسجيل بقية الوحدات.
- `admin.js`: قائمة الصلاحيات `PERMISSIONS` والأدوار، و`requirePerm` و`requireReauth` و`requireUser`، والمحفظة (`ledgerFor` و`spend`)، وسجل العمليات `audit`.
- `control.js` و`control_schema.js`: التحكم الموحد (قيم ونصوص وترتيب شاشات وقوائم اختيار) مع سجل وتراجع وجدولة ونقل. `control_catalog.json` **ملف مولّد**.
- `control_content.js`: خانات الإعلان الإضافية والمربعات، والتحقق منها ومن قيمها في الإعلان.
- نصوص الإشعارات والأخطاء تُعدّل من الإدارة: `notify()` والوسيط في `server.js` يمرّران النص بـ`control.translate`. اكتبها نصًا واحدًا بقيم `${...}` ولا تصل نصًا عربيًا بـ`+` (يفشل المولّد)، ومرّر `raw` لـ`notify()` إن كان النص مما كتبه شخص.
- `push.js`: إشعارات الجوال عبر Firebase. كل `notify()` يمر بها تلقائيًا، ومرّر `category` عند الحاجة لنوع غير الافتراضي. `themes.js`: مكتبة الثيمات والثيم الموسمي. الثيمات الجاهزة في `theme_catalog.js` (سطر لكل ثيم، ومعه صورة بمعرّفه في `theme_scenes/` ومصدرها ورخصتها في `NOTICE.md` و`scenes.json`)، وألوانها تُشتق في `theme_library.js`، ومواعيد المناسبات بتقويم أم القرى في `theme_dates.js`. اختبار `themes.test.js` يفرض تباين النصوص فوق كل صورة.
- `app_icons.js`: أيقونات التطبيق (`app_icons/`) والمكتبة الجاهزة (`design_library/`، والمصادر والرخص في `NOTICE.md`)؛ اختيار صورة منها ينسخها إلى المخزن.
- `admin_web.js`: لوحة الإدارة في المتصفح على `/admin`، ينزّل نسختها من إصدار `admin-app` ويتحقق من بصمتها.
- `signing.js`: يرسل مفتاح توقيع التطبيقين من الإدارة إلى GitHub Secrets مشفرًا، ولا يُحفظ في الخادم.
- `privacy.js`: خصوصية الملف وعلامات القراءة. `feature_price.js`: سعر أيام التمييز (المعادلة مكررة للعرض في `feature_days.dart`، والخصم هنا). `admin_guard.js`: قيود دخول تطبيق الإدارة (الأجهزة والشبكات والساعات)، ومخرج الطوارئ `ADMIN_SECURITY_OFF=true` في متغيرات Render. بيانات المالك: تغيير `ADMIN_USERNAME` أو `ADMIN_PASSWORD` في Render يحل محل دخوله مرة واحدة (`bootstrapOwner`).
- `business_store.js`: متاجر حسابات الأعمال. الصنف إعلان له `menu`، وصلاحية الموظف تُفحص بـ`business.can(ownerId, uid, perm)` في كل مسار (`ownListing` يقبل صلاحيات الموظف صراحة، والمزاد والتمييز والرفع للمالك فقط). الموظف يُدعى برقمه ويقبل من حسابه. الحدود `store.*` في مركز التحكم.
- `store_books.js`: دفتر المتجر: تكلفة الأصناف وربحها (`store.storeCosts` منفصلة عن الإعلان ولا تصل لغير صاحب المتجر، فلا تضعها في `listings` ولا في رد لموظف أو إدارة)، والبيع الفوري (`storeSales`)، والمديونيات (`storeDebts`). واجهته `features/business/store_books.dart`. الدين سجل واحد بين دائن (`ownerId`، متجر أو مستخدم) ومدين يربطه برقمه الموثق بموافقته (`link` و`userId`)، ومساراته `/api/me/debts` و`/api/debts/:id/*`، والرصيد من `balanceOf` فقط، وما يراه المدين `owingView`. شاشته `features/business/debts_page.dart`. وإيقاف التوصيل `noDelivery` و`cart.delivery` عبر `rules.deliveryOn`.
- `invoices.js`: فاتورة واحدة لكل بيع مكتمل برقم متسلسل فريد (`store.invoices`)، لا تُحذف ولا يُعاد رقمها، والمرتجع يتغير `status` فقط. ومنه تقرير `/api/me/finance` ومثله للمتجر. بقية الدين وتاريخ سداده من `allocate`، وموعده `dueAt`. الشاشات `finance_page.dart`، وملفات PDF ترسمها `PaperSheet` في `invoice_pdf.dart`.
- `ids.js`: أرقام المعرّف ومتجرها: الفخامة `scoreOf` (قلة الخانات مع تكرار الأرقام) ومنها الدرجة `classify`، والدرجة `custom` لرقم يكتبه المستخدم. ما لا يُباع ويُمنح من الإدارة فقط `reservedWhy` (`ids.minLength` و`ids.reserveSame`). شعار التميز لا يُباع: يُمنح وحده من `wallet.premiumSpent` (الأقسام `PREMIUM` في `wallet.js`) بحدود `emblems` من صفحة الأرقام، ورسمه وألوان الدرجات `admin_app/lib/id_emblem.dart` للتطبيقين معاً. الرقم يُعرض بـ`IdNumber` أو `IdChip` أرقاماً حرة ملونة: لا تضع خلفه خلفية ولا إطاراً أبداً (طلب المالك).
- `store_rules.js`: ساعات المتجر وإغلاقه ومخزون الصنف وعرضه وخصم المتجر. السعر الفعلي `rules.priceOf(l)` لا `l.priceSar`. `order_screens.js`: شاشات الطلبات، رمزها `role: 'screen'` ويصل لمسارات لوحته فقط.
- المندوب: خدمة `delivery` في `ride_pricing.js`، وطلب السلة ينشئ طلب نقل (`cart_orders.js`: ‏`shippingId` و`deliveryFee`، والأجرة تُحسب في `/api/requests/cart/quote`). ما تصلح له السيارة `vehicleFits`، وما اختار السائق استقباله `services`.
- فاتورة المتجر من المندوب: ‏`r.receipt` (المبلغ والصور) عبر `setReceipt` في `partners.js`، و`cart.receipt` يجعلها إجبارية أو اختيارية أو متوقفة، وفرق المبلغ ينبّه عبر `alertReceipt`. لا تغيّر ما يدفعه العميل.
- الدعم المتخصص في `ops.js`: ‏`ref` يحدد القسم (`support.refs`)، و`limits.support` يحصر المشرف في أقسامه ويُفحص بـ`supportCats`.
- `payment_methods.js`: طرق الدفع لكل دولة (محتوى `paymentMethods` باستخداماتها `coins` و`orders` و`rides`)، وشحن العملات بالتحويل (`store.topups`) بإيصال لا يراه إلا صاحبه ومن يراجع المدفوعات، والقبول يضيف العملات مرة واحدة. خدمة جديدة تُدفع تضيف استخداماً ولا تكتب طريقة ثابتة.
- الشحن عبر الدعم: طريقة دفع نوعها `support` (للعملات فقط) تفتح محادثة `ref.kind = coins` عبر `/api/support/topup`، ويضيف المشرف العملات منها بصلاحية `support.topup` (سجل في `topups` بمحادثته، ورقم إيصال لا يتكرر). أي إضافة عملات لمستخدم تفحص حدود المشرف بـ`adminApi.grantBlocked`.
- `test_accounts.js`: حسابات التجربة (عميل وسائق وتاجر ومطعم) لمن فتحها له المشرف، علامتها `user.test`. معزولة: كل قائمة أو توزيع أو تقرير عام يستبعدها. ترقية مستخدم أو تغيير نوعه في `accounts.js` (`/account-type`).
- `section_ops.js`: طريقة عمل كل قسم رئيسي (`op`: ‏`listing` و`store` و`service` و`job`) وهي المصدر الواحد لزره ونوعه، و`cart` و`kind` مشتقان منها. `checkOp` يرفض الخلط (سلة مع مزاد، إيجار في متجر)، وقسم المتاجر لا يقبل إعلاناً بلا `storeId` (`STORE_ONLY`). القوالب `SECTION_TEMPLATES`. كل تغيير ينشئ نسخة في `store.sectionVersions`، والطلب الجديد يحمل `sectionId` و`sectionVersion` عبر `control.stampSection`، وقسم عليه طلبات يُوقف ولا يُحذف. جداولها `operations` و`section_operations` و`section_versions` و`section_fields`.
- `country_rules.js`: قواعد كل دولة (`store.countryRules`، و`'*'` أساس الجميع): رؤية الإعلانات والحظر والأقسام والرسائل والثيم والنغمة والتصميم. قوائم المحتوى تستخدم `countries.visible()`، ومسار قسم جديد يُضاف إلى `sectionOf`. إخفاء قسم رئيسي أو فرعي عن دولة (`hide`) أو عن مستخدم (`user.sections`) بمعرّفات `m:` و`c:` و`s:` و`j:`، ويصل للتطبيق في `hiddenItems` ويفرضه `denied()`؛ مسار جديد يحمل قسماً يُضاف إلى `itemsOf`.
- `country_env.js`: بيئة مستقلة لكل دولة فوق «كل الدول» (`store.countryControl`): القيم والنصوص والترتيب والقوائم والأقسام. دولة الطلب تُحمل معه تلقائيًا (`control.inCountry`)، فاقرأ بـ`control.get()` و`control.content()`، واقرأ `appConfig` و`pricingRules` بـ`settingsOf(store, '...')` لا من `store` مباشرة، وفي المهام الدورية اقرأ داخل `control.inCountry(دولة صاحب العنصر)`. ما لا يُضبط لدولة وحدها في `COMMON_KEYS`. تطبيق الإدارة يرسل `x-admin-country` (قائمة الدول أعلاه في `country_env.dart`)، ويفرضها `requirePerm`: صلاحيات `ENV` في `admin_scope.js` تعمل لمن حُصر بدول على مسارات `isEnvPath` فقط. صفحة إعدادات جديدة تعمل لكل دولة تُضاف إلى `_env` في `nav.dart`. رؤية دول أخرى لمستخدم محدد: `user.view`.
- عمود دولة في الجداول يُعرَّف بـ`country()` فيكون رابطاً ملزماً لجدول الدول.
- `chat_threads.js`: محادثة واحدة لكل شخصين، والإعلان موضوع يتغير داخلها (`setTopic`) وتحمله الرسالة. افتح المحادثة بـ`open(a, b)` ولا تنشئ معرّفاً آخر، واقرأ رسائل الطرف بـ`visible(t, uid)` لا `t.messages`. فيه حذف المحادثة والرسالة والحذف التلقائي.
- `handover.js`: رموز الاستلام والتسليم (والركوب والوصول). تُنشأ بـ`newCodes(control, service)` فقط حسب `rides.codes*` و`rides.codeSteps`، وقد يكون للطلب رمز واحد أو لا رمز، فافحص رمز الخطوة نفسها لا الاثنين. إلغاء رموز طلب محدد أو تجديدها `/codes`. كل رمز لصاحبه عبر `codesFor`/`ownerView`، فلا ترسل طلب نقل خامًا لأحد. ومعه كشف تأخر المندوب وتنبيه المشرفين (`checkLate`).
- `user_actions.js`: «من يستطيع ماذا» (`act.*`: الجميع أو الموثقون أو متوقف) وتقييد مستخدم محدد عن إجراءات لمدة، يفرضهما وسيط واحد في `admin.js`. إجراء مستخدم جديد يُضاف إلى `ACTIONS` ويُخفى زره بـ`st.may('id')`، ويُضاف مفتاحه إلى `admin_app/lib/pages/user_actions.dart`.
- `admin_scope.js`: حدود كل حساب إداري (دول، قراءة فقط، حد يومي، ساعات) وتُفرض في `requirePerm`. كل قائمة إدارية جديدة تُصفّى بـ`inScope()`، وصلاحية يمكن حصرها بدولة تُضاف إلى `SCOPED`، ونوع عنصر جديد إلى `targetCountry`. دور `country` («مدير دولة») = `COUNTRY_PERMS` كاملة ولا يُحفظ بلا دولة، وإضافته `openCountryAdmin`. من يدير كل الدول لا يُخفى عنه أي قسم داخل دولة؛ الصفحة المشتركة تُعلَّم بـ`sharedIn` في `nav.dart` ولا تُخفى. صفحة تُحفظ كاملة لكل دولة: `PAGES` في `country_env.js`، تُقرأ بـ`pageOf` وتُحفظ بـ`control.savePage`، ومفتاحها في `_pages` في `nav.dart`.
- قسم «الخرائط وشاشات التوصيل» في الإدارة (`delivery` في `sections.dart`): مجموعتا `map` و`rides` من الاستوديو (`studioPart` في `studio_bars.dart`، ومعها أشكال `barPresets`)، وقوائم ترتيبها (`_deliveryLists` في `control_content.dart`)، وإعدادات الرموز `_codeKeys`. كل خانة أو قائمة تظهر في قسم واحد فقط.
- مجموعات الاستوديو لكل منها صلاحية `appearance.*` (`STUDIO_PERMS` و`GROUP_PERMS` في `appearance_schema.js`).
- `safe.js`: ‏`own(map, id)` لكل بحث بمعرّف قادم من الطلب، بدل `map[id]` المباشر.
- `monitor.js`: المراقبة (محاولات الاختراق وحظر الشبكات والأداء والتخزين المؤقت والأخطاء). `word_filter.js`: الكلمات المحظورة، ويفحصها `monitor.speech` في وسيط إجراءات المستخدم؛ مسار نص عام جديد يُضاف إليه. حظر شبكة المالك بالخطأ يُرفع بـ`ADMIN_SECURITY_OFF=true`.
- `admin_release.js`: آخر نسخة من تطبيق الإدارة، ورابط `/download/admin`، والتحديث الإلزامي.
- `github_files.js`: روابط ملفات الإصدارات والمستودع خاص: الخادم يطلبها بـ`github.token` (صلاحية Contents: Read-only) ويحوّل إلى رابط مؤقت. لا تكتب رابط `github.com` لملف في غيره، و`releaseFiles` في `/health` تعطي `token` متى عمل المفتاح.
- `releases.js`: الإصدارات والتحديث التلقائي و`/download`. `accounts.js`: نوع الحساب وإنشاء حسابات العملاء والأعمال بكلمة مرور مؤقتة (`mustChangePassword` يمنع `requireUser` حتى تُغيَّر) وكلمات المرور المولّدة (تظهر في الرد مرة واحدة ولا تُحفظ ولا تُسجَّل). `sounds.js` و`notice_extras.js`: الصوتيات وإضافات إشعار الإدارة. `share_page_html.js`: صفحة رابط المشاركة.
- `admin_v3.js`: المكتبة والنوافذ المنبثقة والهوية والإصدارات. `ops.js`: الإحصاءات والدعم ومراقبة الدردشات.
- `marketplace.js`: الإعلانات والمزادات والمحادثات وتوثيق الهوية. `partners.js` و`ride_pricing.js`: السائقون والمشاوير والأسعار.
- `social.js`: الملفات الشخصية والمتابعة ورفع الملفات وعرضها. ثم `comments.js` و`jobs.js` و`badges.js` و`extras.js` و`ids.js` و`blocks.js` و`maps.js` و`share_pages.js`.
- `wallet.js`: دفتر العملات. كل خصم `spend(uid, coins, reason, ref, section)` بقسمه ومعرّف عنصره، وكل إعادة `wallet.refund(entry)` مرة واحدة. لا تكتب في `store.grants` مباشرة. وفيه `moneyGate`: يؤخر الرد حتى تُحفظ الحركة، ويعيد الرد الأول للطلب المكرر.
- `db_schema.js` و`db_engine.js` و`database.js`: الجداول المترابطة في مخطط `haraj` داخل PostgreSQL، تُطابَق من `store`. `db_records.js` يشغّل التطبيق منها حين يختار المالك ذلك من «الجداول والعلاقات»: سجل كل قسم كاملاً في `_record` بصف جدوله (`HOME`) أو في `_records`، والحفظ يكتب المتغير فقط، ويقرؤه `load` عند الإقلاع. عندها يحمل صف `app_store` عدد السجلات تحت `_tables` وما في `KEPT` فقط، فلا يصلح الرجوع إلى إصدار أقدم قبل إعادة المصدر. حذف صفوف من الجداول مباشرة يشترط `_record IS NULL`. قسم جديد في `store` = `table(...)` في `db_schema.js` بصلاحية قسمه وروابطه، بلا أسرار أو رموز (أو سبب استثنائه في `NOT_TABLED`، ويفشل `database_full.test.js` إن نُسي). وعمود قيمة إعداد يحمل `secretOf`. كل خانة استوديو (`FineItem`) سجل في جدول `settings`، وكل عنصر شاشة (`ControlItem`) سجل في `screen_items`، تلقائيًا. قيمة لا تتكرر (جوال، رقم تذكرة) تحمل `unique: true`، والتصنيف من قوائم الإدارة يُربط بـ`option()` و`oid()` لا بنصه. اختبار `database_pg.test.js` يحتاج PostgreSQL مثبتًا ويُتخطى بدونه.
- `db_tools.js`: الترقيات المرقّمة (`MIGRATIONS`: الجديدة في الآخر برقم جديد ولا يُعدَّل ما نُشر، ولا حاجة لها عند إضافة جدول أو عمود أو ربط)، وفهارس العرض، وحماية `wallet_entries` و`audit_log` من التعديل بمشغّل داخل القاعدة، والتقارير (`reportSql` و`reportMemory` بالنتيجة نفسها)، والصيانة. الخانة الخاصة تقبل `unique` و`choice`.
- `paypal_payer.js`: ما يُرسل من بيانات المشتري لتعبئة صفحة PayPal (`appConfig.paypalPrefill`)، لصاحب الجلسة وحده لا لـ`userId` المكتوب في الطلب.  والعنوان والرمز البريدي من الموقع (`locatePayer` عبر `maps.reverse`) تُحفظ في `user.payAddress`، وتُستخدم داخل دولة الحساب فقط.
- `paypal_card_page.js`: صفحة `/paypal/card` بزر البطاقة الرسمي من PayPal دون تسجيل دخول (`paypalCardFirst`). بيانات البطاقة تُكتب في إطار PayPal ولا تصل إلى الخادم.
- `messages.js` و`messages_catalog.json`: كتالوج رسائل التطبيق القصيرة، والكتالوج **ملف مولّد**.
- `backups.js`: النسخ الدائمة (`keep-`) والدورية (`auto-` ترفع الأقسام المتغيرة فقط) وجدولها من الإدارة. قسم جديد في `store` يدخل مجموعة «الإعدادات» تلقائيًا، فأضفه إلى مجموعته في `GROUPS` إن كان بيانات.
- `storage.js` و`cloud.js` و`cloud_ops.js`: التخزين والنسخ الاحتياطي. استرداد نسخة (`restore`) للمالك فقط، ونسخة بلا مستخدمين لا تحل محل `latest`، فلا تُلغِ هذا الشرط. `keys.js`: المفاتيح.

### كيف تُحفظ البيانات
- كل البيانات في كائن واحد `store` في الذاكرة. بعد أي تعديل استدعِ `saveStore(store)`.
- **اكتب `public.app_store` و`public.app_images` باسم المخطط دائمًا:** مستخدم القاعدة على Render اسمه `haraj` مثل مخطط الجداول، فالاسم المجرد يقرأ جدولًا فارغًا وتبدو البيانات محذوفة.
- مع `DATABASE_URL` يُحفظ الكائن كاملًا في صف JSONB واحد (`app_store`) بعد تجميع 300ms (يتباعد حتى 3 ثوانٍ مع البيانات الضخمة، وحركة العملات فورًا)، وبدونه في ملف `DATA_FILE_PATH`.
- عند الإقلاع تُستبدل أقسام `store` بما في القاعدة، فلا تحتفظ بمرجع قديم لقسم منه. أي قسم جديد يهيَّأ عند التسجيل وعند حدث `store.loaded` إن احتاج.
- الملفات المرفوعة في جدول `app_images`، أو في تخزين متوافق مع S3 (iDrive e2) متى ضُبطت مفاتيحه.
- لأن الحالة في الذاكرة، يعمل الخادم **بنسخة واحدة فقط**. لا تشغّل نسختين على القاعدة نفسها.

## التشغيل والبناء والاختبار

### الخادم
```bash
cd backend
npm ci
cp .env.example .env                  # ثم عبّئ القيم محليًا، والملف مستثنى من git
node --env-file=.env server.js        # يتطلب Node 20.6 أو أحدث
npm run check                         # فحص صياغة server.js فقط
npm test                              # كل الاختبارات
node --test test/otp.test.js          # ملف واحد
```
- `npm start` يشغّل `node server.js` و**لا يقرأ `.env`** لأن المشروع بلا `dotenv`. استخدمه حين تكون المتغيرات مضبوطة في البيئة كما في Render.
- المنفذ من `PORT`: قيمته في `.env.example` هي 10000، والافتراضي في الكود 3000.
- `.env.example` يضبط `PAYPAL_MODE=live`. غيّره إلى `sandbox` محليًا.
- لتجربة الدخول محليًا بلا SMS اضبط `OTP_DEV_MODE=true`. **ممنوع في الإنتاج.**

### تطبيق المستخدم (من جذر المستودع)
```bash
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter run --dart-define=BACKEND_URL=https://your-service.onrender.com --dart-define=APP_API_KEY="$APP_API_KEY"
flutter build apk --release --dart-define=BACKEND_URL="$BACKEND_URL" --dart-define=APP_API_KEY="$APP_API_KEY"
flutter build appbundle --release --dart-define=BACKEND_URL="$BACKEND_URL" --dart-define=APP_API_KEY="$APP_API_KEY"
```

### تطبيق الإدارة
```bash
cd admin_app
flutter pub get
flutter analyze --no-fatal-infos
flutter test
```
البناء من جذر المستودع بالمدخل `lib/admin_main.dart` (وبدونه لا تظهر المعاينة الحقيقية)، وإعداد المشروع ومعرّفه `sa.haraj.haraj_admin` في وظيفة `build-admin-app`:
```bash
flutter build apk --release -t lib/admin_main.dart --dart-define=BACKEND_URL="$BACKEND_URL"
flutter build web --release -t lib/admin_main.dart --base-href /admin/ --pwa-strategy=none --no-web-resources-cdn
```

مجلدا `android/` و`ios/` غير محفوظين في المستودع، ويولّدهما CI. قبل أول تشغيل أو بناء محلي:
```bash
# من الجذر
flutter create --org sa.haraj --project-name haraj_saudi_app --platforms=android,ios . && rm -f test/widget_test.dart
# من admin_app
flutter create --org sa.haraj --project-name haraj_admin --platforms=android . && rm -f test/widget_test.dart
```
لا تضف المجلدات المولّدة إلى الـ commit. أذونات Android والأيقونات والرابط العميق تُضاف داخل `.github/workflows/build_release.yml`، فالبناء المحلي لا يطابق نسخة CI تمامًا.

### ملفات مولّدة، حدّثها بعد التعديل (من الجذر)
```bash
# بعد تغيير نصوص showAppSnack أو رسائل api_client.dart (يفشل اختبار الخادم إن لم تُحدّث)
node backend/scripts/build_messages.js
# بعد تغيير أي نص ثابت في lib/ أو control_layouts.dart أو نص إشعار أو خطأ في الخادم (يفشل اختبار الخادم إن لم تُحدّث)
node backend/scripts/build_control_catalog.js
# بعد تغيير ردود مسارات الإدارة المستخدمة في الصفحات
node backend/scripts/admin_fixtures.js admin_app/test/fixtures/admin_fixtures.json
```

### CI والنشر
- `build_release.yml` يعمل عند الدفع إلى `main` وعلى كل Pull Request إليه: اختبارات الخادم، ثم التحليل والاختبار والبناء للتطبيقين. الدفع إلى `main` ينشر الإصدارات أيضًا.
- توقيع التطبيقين بمفتاح ثابت عبر `.github/scripts/android_signing.py` من Secrets: ‏`ANDROID_KEYSTORE_BASE64` و`ANDROID_KEYSTORE_PASSWORD`. لا تغيّر المفتاح: تغييره يمنع تثبيت التحديث فوق النسخ الموجودة.
- إشعارات الجوال تحتاج ملفي Firebase في «المفاتيح والربط» ثم بناء نسخة جديدة: CI يقرأ `/api/public/push-config` ويكتب `firebase.xml`. وأي صوت أو مورد يُطلب بالاسم يُضاف إلى `branding/user/res/raw/keep.xml`.
- مكتبات أندرويد تُحفظ بين مرات البناء في GitHub (`android-libs-v1`)، و`.github/scripts/build_retry.sh` يعيد البناء عند رفض مؤقت من مواقعها فقط (مثل 429). إن تلف المحفوظ فارفع رقمه إلى `v2` في موضعي `build_release.yml`.
- خوادم البناء للمستودع الخاص مساحتها صغيرة، و`.github/scripts/free_disk.sh` يفرغها أول كل وظيفة. فشل بعبارة `No space left on device` يعني إضافة ما يُحذف إليه. وذاكرتها صغيرة أيضاً: توقف الوظيفة بـ`shutdown signal` يعني نفادها، فلا تشغّل ترجمتين معاً.
- `render.yaml`: خادم مجاني في فرانكفورت مع `autoDeploy: true`، أي أن **الدمج في `main` يصل للإنتاج**.
- المستودع الخاص له 2000 دقيقة بناء مجانية شهرياً: الطلب يشغّل كل الاختبارات ولا يبني ملفات أندرويد إلا إن مسّ `.github/` أو `branding/` أو `pubspec` (خطوة `scope`)، والدمج في `main` يبني دائماً. لا تضف `upload-artifact` (مساحته 500MB)، فالملفات في الإصدارات.
- المنشّط الداخلي يطلب `/health` كل 10 دقائق و`keep_alive.yml` كل 6 ساعات حتى لا ينام الخادم.

## طريقة العمل على ميزة جديدة

1. ابدأ من الخادم: المسار، ثم الصلاحية أو الملكية، ثم التحقق من المدخلات، ثم `saveStore`، ثم `audit` لعمليات الإدارة.
2. صلاحية جديدة: أضفها إلى `PERMISSIONS` و`PERMISSION_GROUPS` في `backend/admin.js` (وإلى `SENSITIVE_PERMISSIONS` إن كانت حساسة)، ثم اربط صفحتها في `sections.dart`.
   أي حد أو رقم أو مفتاح قابل للضبط: عرّفه في `control_schema.js` واقرأه بـ`control.get()` عند كل استخدام، فيظهر في «مركز التحكم» تلقائيًا.
3. العمليات الحساسة (المفاتيح، المشرفون، العملات، أرقام الجوال) تحتاج `requireReauth` أيضًا، وتُستدعى في الواجهة عبر `runAction` أو `session.guard`.
4. الأسعار والأرصدة تُحسب في الخادم فقط. الخصم عبر `spend()` والرصيد عبر `ledgerFor()`.
5. الخطأ يرجع بصيغة `{ error, code }`. الرسالة العربية تظهر كما هي، وإن كانت إنجليزية فأضف ترجمة `code` في `lib/core/api_client.dart` أو `admin_app/lib/api.dart`.
6. أضف اختبارًا في `backend/test/` يغطي النجاح والرفض (بلا دخول، وبلا صلاحية، ومستخدم غير المالك).
7. شغّل اختبارات الجزء المتأثر قبل الـ commit، واذكر بصراحة ما لم تستطع تشغيله.

## الوكلاء المتخصصون `.claude/agents/`

| الوكيل | متى يُستخدم | يعدّل الملفات؟ |
|---|---|---|
| `security-reviewer` | الدخول وOTP والصلاحيات والمفاتيح والرفع والدفع | لا |
| `code-reviewer` | بعد أي تعديل وقبل الدمج | لا |
| `arabic-ui-reviewer` | بعد تعديل شاشة أو نص | لا |
| `qa-tester` | ربط الأزرار بالخادم وكتابة الاختبارات وتشغيلها | نعم |
| `backend-expert` | بطء الخادم والتخزين وحدود Render | نعم |

الوكلاء الثلاثة الأوائل للقراءة فقط ولا يستطيعون تشغيل `git diff`. مرّر لهم قائمة الملفات المتغيرة وملخص التعديل أو نص الـ diff.
