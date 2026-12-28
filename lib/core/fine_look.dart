/// الخانات الدقيقة للمظهر: حجم ولون وإظهار كل جزء، تُعدّل من «استوديو التصميم» في الإدارة.
///
/// تنبيه: مولّد الخادم (`backend/scripts/build_control_catalog.js`) يقرأ أسطر [FineItem] و[FinePage]
/// بتعبير نمطي إلى `backend/fine_look.json`، فاترك كل واحدة في سطر وبالصيغة نفسها. القيمة الأساسية
/// هنا هي شكل التطبيق المعتاد، ولا يُرسل من الخادم إلا ما خالفها.
library;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// [type]: ‏n رقم، p نسبة، c لون (فارغ = لون الثيم)، b إظهار، s اختيار من [options] (`معرّف:اسم|...`، وأولها الأساسي).
class FineItem {
  final String key;
  final String type;
  final String label;
  final String group;
  final String section;
  final String preview;
  final double def;
  final double min;
  final double max;
  final double step;
  final bool on;
  final String options;
  const FineItem(this.key, this.type, this.label, this.group, this.section, this.preview,
      {this.def = 0, this.min = 0, this.max = 0, this.step = 1, this.on = true, this.options = ''});
}

/// شاشة يضبط لها حجم الكتابة والرموز ولون الخلفية والبطاقات وخطها وصورها (المفاتيح: `pg_المعرّف_text` وأخواتها).
class FinePage {
  final String id;
  final String label;
  final String preview;
  const FinePage(this.id, this.label, this.preview);
}

const List<FineItem> fineItems = [
  FineItem('btnFx', 's', 'شكل بروز الأزرار', 'buttons', 'الشكل والبروز', 'buttons', options: 'flat:مسطح|raised:بارز ثلاثي الأبعاد يدخل للداخل|glossy:زجاجي لامع|soft:منتفخ ناعم|sunken:محفور للداخل|gradient:متدرج|glow:متوهج'),
  FineItem('btnDepth', 'n', 'سماكة البروز', 'buttons', 'الشكل والبروز', 'buttons', def: 5, min: 1, max: 16, step: 0.5),
  FineItem('btnSink', 'p', 'مقدار الدخول عند الضغط', 'buttons', 'الشكل والبروز', 'buttons', def: 1, min: 0, max: 1, step: 0.01),
  FineItem('btnSpeed', 'n', 'مدة حركة الضغط (جزء من ألف من الثانية)', 'buttons', 'الشكل والبروز', 'buttons', def: 90, min: 0, max: 500, step: 10),
  FineItem('btnShine', 'p', 'قوة اللمعة', 'buttons', 'الشكل والبروز', 'buttons', def: 0.22, min: 0, max: 0.8, step: 0.01),
  FineItem('btnEdge', 'p', 'غمق الحافة والظل الداخلي', 'buttons', 'الشكل والبروز', 'buttons', def: 0.35, min: 0, max: 0.9, step: 0.01),
  FineItem('btnGlow', 'n', 'قوة الظل أو التوهج خلف الزر', 'buttons', 'الشكل والبروز', 'buttons', def: 10, min: 0, max: 40, step: 1),
  FineItem('btnGlowColor', 'c', 'لون التوهج', 'buttons', 'الشكل والبروز', 'buttons'),
  FineItem('btnOutline', 'b', 'تطبيق البروز على الأزرار المحددة بإطار', 'buttons', 'الشكل والبروز', 'buttons'),
  FineItem('btnHeader', 'b', 'تطبيق البروز على زري الخريطة والتصفية', 'buttons', 'الشكل والبروز', 'buttons'),
  FineItem('btnHaptic', 'b', 'اهتزاز خفيف عند الضغط', 'buttons', 'الشكل والبروز', 'buttons', on: false),
  FineItem('btnFace', 'c', 'لون الزر', 'buttons', 'اللون والإطار', 'buttons'),
  FineItem('btnInk', 'c', 'لون نص الزر', 'buttons', 'اللون والإطار', 'buttons'),
  FineItem('btnPadX', 'n', 'المسافة يمين النص ويساره', 'buttons', 'اللون والإطار', 'buttons', def: 20, min: 4, max: 48, step: 1),
  FineItem('btnBorderWidth', 'n', 'سماكة الإطار', 'buttons', 'اللون والإطار', 'buttons', def: 0, min: 0, max: 5, step: 0.1),
  FineItem('btnBorder', 'c', 'لون الإطار', 'buttons', 'اللون والإطار', 'buttons'),
  FineItem('menuBg', 'c', 'لون القائمة', 'menus', 'كل القوائم المنسدلة', 'menuField'),
  FineItem('menuOpacity', 'p', 'شفافية القائمة', 'menus', 'كل القوائم المنسدلة', 'menuField', def: 1, min: 0.3, max: 1, step: 0.01),
  FineItem('menuText', 'p', 'حجم الخط', 'menus', 'كل القوائم المنسدلة', 'menuField', def: 1, min: 0.7, max: 1.8, step: 0.01),
  FineItem('menuBold', 'b', 'خط عريض', 'menus', 'كل القوائم المنسدلة', 'menuField', on: false),
  FineItem('menuInk', 'c', 'لون الخط', 'menus', 'كل القوائم المنسدلة', 'menuField'),
  FineItem('menuIcon', 'p', 'حجم الرموز', 'menus', 'كل القوائم المنسدلة', 'menuField', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('menuIconInk', 'c', 'لون الرموز', 'menus', 'كل القوائم المنسدلة', 'menuField'),
  FineItem('menuRow', 'n', 'ارتفاع السطر', 'menus', 'كل القوائم المنسدلة', 'menuField', def: 48, min: 48, max: 96, step: 1),
  FineItem('dropWidth', 'p', 'عرض القائمة من عرض الخانة', 'menus', 'قوائم الاختيار في النماذج', 'menuField', def: 1, min: 0.5, max: 1, step: 0.01),
  FineItem('dropMax', 'n', 'أقصى طول للقائمة', 'menus', 'قوائم الاختيار في النماذج', 'menuField', def: 1000, min: 120, max: 1000, step: 10),
  FineItem('dropRadius', 'n', 'استدارة الزوايا', 'menus', 'قوائم الاختيار في النماذج', 'menuField', def: 2, min: 0, max: 32, step: 1),
  FineItem('dropShadow', 'n', 'قوة الظل', 'menus', 'قوائم الاختيار في النماذج', 'menuField', def: 8, min: 0, max: 24, step: 1),
  FineItem('dropPicked', 'c', 'لون السطر المختار', 'menus', 'قوائم الاختيار في النماذج', 'menuField'),
  FineItem('dropText', 'p', 'حجم الخط داخل الخانة قبل فتحها', 'menus', 'قوائم الاختيار في النماذج', 'menuField', def: 1, min: 0.7, max: 1.6, step: 0.01),
  FineItem('dropArrow', 'n', 'حجم السهم', 'menus', 'قوائم الاختيار في النماذج', 'menuField', def: 24, min: 12, max: 48, step: 1),
  FineItem('dropArrowInk', 'c', 'لون السهم', 'menus', 'قوائم الاختيار في النماذج', 'menuField'),
  FineItem('popMin', 'n', 'أقل عرض للقائمة', 'menus', 'قوائم النقاط الثلاث', 'menuDots', def: 112, min: 80, max: 360, step: 1),
  FineItem('popWidth', 'n', 'أقصى عرض للقائمة', 'menus', 'قوائم النقاط الثلاث', 'menuDots', def: 280, min: 140, max: 380, step: 1),
  FineItem('popMax', 'n', 'أقصى طول للقائمة', 'menus', 'قوائم النقاط الثلاث', 'menuDots', def: 1000, min: 120, max: 1000, step: 10),
  FineItem('popPad', 'n', 'المسافة يمين السطر ويساره', 'menus', 'قوائم النقاط الثلاث', 'menuDots', def: 12, min: 0, max: 40, step: 1),
  FineItem('popGap', 'n', 'بعد القائمة عن الزر', 'menus', 'قوائم النقاط الثلاث', 'menuDots', def: 0, min: 0, max: 40, step: 1),
  FineItem('popRadius', 'p', 'استدارة الزوايا', 'menus', 'قوائم النقاط الثلاث', 'menuDots', def: 1, min: 0, max: 3, step: 0.01),
  FineItem('popShadow', 'n', 'قوة الظل', 'menus', 'قوائم النقاط الثلاث', 'menuDots', def: 3, min: 0, max: 24, step: 1),
  FineItem('popLine', 'n', 'سماكة الإطار', 'menus', 'قوائم النقاط الثلاث', 'menuDots', def: 0, min: 0, max: 5, step: 0.1),
  FineItem('popLineInk', 'c', 'لون الإطار', 'menus', 'قوائم النقاط الثلاث', 'menuDots'),
  FineItem('sheetOpacity', 'p', 'كثافة الخلفية (الأقل أشف)', 'menus', 'النوافذ السفلية', 'popSheet', def: 1, min: 0.3, max: 1, step: 0.01),
  FineItem('sheetBg', 'c', 'لون النافذة', 'menus', 'النوافذ السفلية', 'popSheet'),
  FineItem('sheetDim', 'p', 'تعتيم الشاشة خلفها', 'menus', 'النوافذ السفلية', 'popSheet', def: 0.54, min: 0, max: 0.9, step: 0.01),
  FineItem('sheetWidth', 'p', 'العرض من الشاشة', 'menus', 'النوافذ السفلية', 'popSheet', def: 1, min: 0.6, max: 1, step: 0.01),
  FineItem('sheetHeight', 'p', 'أقصى طول من الشاشة', 'menus', 'النوافذ السفلية', 'popSheet', def: 1, min: 0.4, max: 1, step: 0.01),
  FineItem('sheetMin', 'p', 'أقل طول من الشاشة', 'menus', 'النوافذ السفلية', 'popSheet', def: 0, min: 0, max: 0.9, step: 0.01),
  FineItem('sheetText', 'p', 'حجم الخط والرموز', 'menus', 'النوافذ السفلية', 'popSheet', def: 1, min: 0.7, max: 1.6, step: 0.01),
  FineItem('sheetLine', 'n', 'سماكة الإطار', 'menus', 'النوافذ السفلية', 'popSheet', def: 0, min: 0, max: 5, step: 0.1),
  FineItem('sheetLineInk', 'c', 'لون الإطار', 'menus', 'النوافذ السفلية', 'popSheet'),
  FineItem('dlgOpacity', 'p', 'كثافة الخلفية (الأقل أشف)', 'menus', 'النوافذ في وسط الشاشة', 'popDialog', def: 1, min: 0.3, max: 1, step: 0.01),
  FineItem('dlgBg', 'c', 'لون النافذة', 'menus', 'النوافذ في وسط الشاشة', 'popDialog'),
  FineItem('dlgDim', 'p', 'تعتيم الشاشة خلفها', 'menus', 'النوافذ في وسط الشاشة', 'popDialog', def: 0.54, min: 0, max: 0.9, step: 0.01),
  FineItem('dlgBlur', 'n', 'ضبابية ما خلفها', 'menus', 'النوافذ في وسط الشاشة', 'popDialog', def: 0, min: 0, max: 30, step: 1),
  FineItem('dlgWidth', 'p', 'العرض من الشاشة', 'menus', 'النوافذ في وسط الشاشة', 'popDialog', def: 0.86, min: 0.6, max: 1, step: 0.01),
  FineItem('dlgHeight', 'p', 'أقصى طول من الشاشة', 'menus', 'النوافذ في وسط الشاشة', 'popDialog', def: 1, min: 0.4, max: 1, step: 0.01),
  FineItem('dlgPlace', 's', 'مكان النافذة', 'menus', 'النوافذ في وسط الشاشة', 'popDialog', options: 'center:وسط الشاشة|top:أعلى الشاشة|bottom:أسفل الشاشة'),
  FineItem('dlgText', 'p', 'حجم الخط والرموز', 'menus', 'النوافذ في وسط الشاشة', 'popDialog', def: 1, min: 0.7, max: 1.6, step: 0.01),
  FineItem('dlgLine', 'n', 'سماكة الإطار', 'menus', 'النوافذ في وسط الشاشة', 'popDialog', def: 0, min: 0, max: 5, step: 0.1),
  FineItem('dlgLineInk', 'c', 'لون الإطار', 'menus', 'النوافذ في وسط الشاشة', 'popDialog'),
  FineItem('topSkin', 's', 'نمط الشريط العلوي', 'home', 'الشريط العلوي: النمط والشكل', 'topBar', options: 'navy:كحلي داكن|theme:لون الثيم|glass:زجاجي شفاف|pearl:لؤلؤي|night:ليلي أسود|royal:كحلي ملكي|emerald:زمردي|ruby:ياقوتي|amethyst:بنفسجي ملكي|ocean:أزرق بحري|coffee:قهوة عربية|gold:ذهب مصقول|rose:ذهب وردي|steel:فضي معدني|carbon:كربوني|neon:نيون مضيء'),
  FineItem('topShape', 's', 'شكل الشريط العلوي', 'home', 'الشريط العلوي: النمط والشكل', 'topBar', options: 'full:بعرض الشاشة|pill:كبسولة عائمة|round:مستطيل مستدير|leaf:ورقة|cut:زوايا مقصوصة|curve:بعرض الشاشة وأسفله مقوس'),
  FineItem('topCorner', 'n', 'استدارة الزوايا', 'home', 'الشريط العلوي: النمط والشكل', 'topBar', def: 18, min: 0, max: 40, step: 1),
  FineItem('topSide', 'n', 'الهامش يمين الشريط ويساره', 'home', 'الشريط العلوي: النمط والشكل', 'topBar', def: 12, min: 0, max: 40, step: 1),
  FineItem('topBg1', 'c', 'لون الشريط الأول', 'home', 'الشريط العلوي: النمط والشكل', 'topBar'),
  FineItem('topBg2', 'c', 'لون الشريط الثاني (للتدرج)', 'home', 'الشريط العلوي: النمط والشكل', 'topBar'),
  FineItem('topLine', 'n', 'سماكة الإطار', 'home', 'الشريط العلوي: النمط والشكل', 'topBar', def: 1.3, min: 0, max: 5, step: 0.1),
  FineItem('topLineInk', 'c', 'لون الإطار', 'home', 'الشريط العلوي: النمط والشكل', 'topBar'),
  FineItem('topShadow', 'n', 'قوة الظل أو الوهج', 'home', 'الشريط العلوي: النمط والشكل', 'topBar', def: 14, min: 0, max: 40, step: 1),
  FineItem('topOpacity', 'p', 'كثافة خلفية الشريط (الأقل أشف)', 'home', 'الشريط العلوي: الشفافية والبروز', 'topBar', def: 1, min: 0, max: 1, step: 0.01),
  FineItem('topBlur', 'n', 'ضبابية ما خلف الشريط', 'home', 'الشريط العلوي: الشفافية والبروز', 'topBar', def: 0, min: 0, max: 40, step: 1),
  FineItem('topSheen', 'p', 'لمعة سطح الشريط', 'home', 'الشريط العلوي: الشفافية والبروز', 'topBar', def: 0, min: 0, max: 1, step: 0.01),
  FineItem('topDepth', 'n', 'سماكة حافة الشريط (بروز ثلاثي الأبعاد)', 'home', 'الشريط العلوي: الشفافية والبروز', 'topBar', def: 0, min: 0, max: 14, step: 0.5),
  FineItem('topGlowInk', 'c', 'لون الظل أو الوهج', 'home', 'الشريط العلوي: الشفافية والبروز', 'topBar'),
  FineItem('navSkin', 's', 'نمط الشريط السفلي', 'nav', 'الألوان والنمط', 'bottomNav', options: 'theme:لون الثيم|navy:كحلي داكن|glass:زجاجي شفاف|pearl:لؤلؤي|night:ليلي أسود|royal:كحلي ملكي|emerald:زمردي|ruby:ياقوتي|amethyst:بنفسجي ملكي|ocean:أزرق بحري|coffee:قهوة عربية|gold:ذهب مصقول|rose:ذهب وردي|steel:فضي معدني|carbon:كربوني|neon:نيون مضيء'),
  FineItem('navShape', 's', 'مكان الشريط', 'nav', 'الشكل والأبعاد', 'bottomNav', options: 'float:عائم|dock:ملتصق بأسفل الشاشة بعرضها|bare:أيقونات عائمة بلا شريط'),
  FineItem('navBg1', 'c', 'لون الشريط الأول', 'nav', 'الألوان والنمط', 'bottomNav'),
  FineItem('navBg2', 'c', 'لون الشريط الثاني (للتدرج)', 'nav', 'الألوان والنمط', 'bottomNav'),
  FineItem('navOpacity', 'p', 'كثافة خلفية الشريط (الأقل أشف)', 'nav', 'الشفافية والبروز', 'bottomNav', def: 1, min: 0, max: 1, step: 0.01),
  FineItem('navBlur', 'n', 'ضبابية ما خلف الشريط', 'nav', 'الشفافية والبروز', 'bottomNav', def: 0, min: 0, max: 40, step: 1),
  FineItem('navSheen', 'p', 'لمعة سطح الشريط', 'nav', 'الشفافية والبروز', 'bottomNav', def: 0, min: 0, max: 1, step: 0.01),
  FineItem('navDepth', 'n', 'سماكة حافة الشريط (بروز ثلاثي الأبعاد)', 'nav', 'الشفافية والبروز', 'bottomNav', def: 0, min: 0, max: 14, step: 0.5),
  FineItem('navShadow', 'n', 'قوة الظل أو الوهج', 'nav', 'الشفافية والبروز', 'bottomNav', def: 12, min: 0, max: 40, step: 1),
  FineItem('navGlowInk', 'c', 'لون الظل أو الوهج', 'nav', 'الشفافية والبروز', 'bottomNav'),
  FineItem('navPickInk', 'c', 'لون الأيقونة المختارة واسمها', 'nav', 'أيقونات الشريط', 'bottomNav'),
  FineItem('navNames', 'b', 'أسماء التبويبات داخل الشريط', 'nav', 'أيقونات الشريط', 'bottomNav'),
  FineItem('navTintHome', 'c', 'لون أيقونة الرئيسية', 'nav', 'أيقونات الشريط', 'bottomNav'),
  FineItem('navTintAuctions', 'c', 'لون أيقونة المزاد', 'nav', 'أيقونات الشريط', 'bottomNav'),
  FineItem('navTintChats', 'c', 'لون أيقونة الرسائل', 'nav', 'أيقونات الشريط', 'bottomNav'),
  FineItem('navTintProfile', 'c', 'لون أيقونة حسابي', 'nav', 'أيقونات الشريط', 'bottomNav'),
  FineItem('navMove', 's', 'حركة الأيقونة عند اختيارها', 'nav', 'أيقونات الشريط', 'bottomNav', options: 'none:بلا حركة|bounce:قفزة|flip:دوران مجسّم|spin:لفّة كاملة|shake:اهتزاز|pulse:نبض مستمر|float:طفو مستمر'),
  FineItem('navMoveSec', 'n', 'مدة الحركة (ثانية)', 'nav', 'أيقونات الشريط', 'bottomNav', def: 0.6, min: 0.2, max: 4, step: 0.1),
  FineItem('navBareStyle', 's', 'شكل الأيقونات', 'nav', 'الأيقونات العائمة بلا شريط', 'bottomNav', options: 'solid:مجسّمة ثلاثية الأبعاد|coin:زر بارز مستدير|tile:زر بارز مربع|flat:رمز بسيط'),
  FineItem('navBareSize', 'n', 'حجم الأيقونة', 'nav', 'الأيقونات العائمة بلا شريط', 'bottomNav', def: 44, min: 22, max: 84, step: 1),
  FineItem('navBareGrow', 'n', 'تكبير الأيقونة المختارة', 'nav', 'الأيقونات العائمة بلا شريط', 'bottomNav', def: 1.18, min: 1, max: 1.6, step: 0.02),
  FineItem('navBareLift', 'n', 'مقدار البروز', 'nav', 'الأيقونات العائمة بلا شريط', 'bottomNav', def: 4, min: 0, max: 14, step: 0.5),
  FineItem('navBareShade', 'p', 'قوة الظل', 'nav', 'الأيقونات العائمة بلا شريط', 'bottomNav', def: 0.45, min: 0, max: 1, step: 0.01),
  FineItem('navBareFace', 'c', 'لون الزر البارز', 'nav', 'الأيقونات العائمة بلا شريط', 'bottomNav'),
  FineItem('navBareText', 'b', 'الأسماء تحت الأيقونات', 'nav', 'الأيقونات العائمة بلا شريط', 'bottomNav', on: false),
  FineItem('navCut', 's', 'فجوة زر الوسط', 'nav', 'فجوة زر الوسط', 'bottomNav', options: 'full:فجوة كاملة والزر وسط الشريط|dip:فجوة من أعلى والاسم تحت الزر|none:بلا فجوة'),
  FineItem('navTile', 's', 'شكل التبويبات', 'nav', 'أيقونات الشريط', 'bottomNav', options: 'box:مربع بارز|plain:رمز بسيط|dot:نقطة تحت المختار|line:خط تحت المختار|pill:كبسولة حول المختار'),
  FineItem('navInk', 'c', 'لون الرموز والأسماء غير المختارة', 'nav', 'الألوان والنمط', 'bottomNav'),
  FineItem('navDrop', 'n', 'بُعد الشريط العائم عن أسفل الشاشة', 'nav', 'الشكل والأبعاد', 'bottomNav', def: 8, min: 0, max: 40, step: 1),
  FineItem('navBallStyle', 's', 'شكل زر الوسط', 'nav', 'زر الوسط', 'bottomNav', options: 'sphere:كرة مجسّمة|glass:زجاجي لامع|flat:دائرة بسيطة|ring:حلقة ملونة'),
  FineItem('navBallText', 'b', 'الاسم داخل الكرة (للفجوة الكاملة)', 'nav', 'زر الوسط', 'bottomNav'),
  FineItem('navBallInk', 'c', 'لون الرمز والاسم داخل الكرة', 'nav', 'زر الوسط', 'bottomNav'),
  FineItem('navGap', 'n', 'الفراغ بين الكرة والشريط', 'nav', 'فجوة زر الوسط', 'bottomNav', def: 6, min: 0, max: 20, step: 0.5),
  FineItem('navShoulder', 'n', 'نعومة حافة الفجوة', 'nav', 'فجوة زر الوسط', 'bottomNav', def: 10, min: 2, max: 24, step: 0.5),
  FineItem('navCorner', 'n', 'استدارة زوايا الشريط', 'nav', 'الشكل والأبعاد', 'bottomNav', def: 24, min: 0, max: 50, step: 1),
  FineItem('navSide', 'n', 'الهامش يمين الشريط ويساره', 'nav', 'الشكل والأبعاد', 'bottomNav', def: 12, min: 0, max: 40, step: 1),
  FineItem('navLine', 'n', 'سماكة إطار الشريط', 'nav', 'الشكل والأبعاد', 'bottomNav', def: 1.2, min: 0, max: 5, step: 0.1),
  FineItem('navLineInk', 'c', 'لون إطار الشريط', 'nav', 'الشكل والأبعاد', 'bottomNav'),
  FineItem('navAddColor', 'c', 'لون زر الوسط', 'nav', 'زر الوسط', 'bottomNav'),
  FineItem('hideKeep', 'b', 'الزر المخفي يبقى مكانه فارغاً (هنا ومربعات حسابي وأزرار البحث)', 'nav', 'الشكل والأبعاد', 'bottomNav'),
  FineItem('navRing', 'b', 'الحلقة الذهبية حول الكرة', 'nav', 'زر الوسط', 'bottomNav'),
  FineItem('navRise', 'n', 'رفع الزر فوق الشريط', 'nav', 'زر الوسط', 'bottomNav', def: 0, min: 0, max: 30, step: 1),
  FineItem('navPulse', 'n', 'قوة التكبير والتصغير', 'nav', 'زر الوسط', 'bottomNav', def: 5, min: 0, max: 20, step: 0.5),
  FineItem('navPulseSec', 'n', 'مدة النبضة الواحدة (ثانية)', 'nav', 'زر الوسط', 'bottomNav', def: 2.4, min: 0.6, max: 10, step: 0.1),
  FineItem('navHideWhen', 's', 'متى يختفي', 'nav', 'اختفاء الشريط عند التمرير', 'bottomNav', options: 'down:عند النزول فقط|move:عند أي حركة للشاشة'),
  FineItem('navHideWhere', 's', 'أين يختفي', 'nav', 'اختفاء الشريط عند التمرير', 'bottomNav', options: 'all:كل التبويبات|home:الرئيسية فقط'),
  FineItem('navHideWay', 's', 'طريقة الاختفاء', 'nav', 'اختفاء الشريط عند التمرير', 'bottomNav', options: 'slide:ينزلق للأسفل|fade:يتلاشى|shrink:يصغر ثم يختفي|dim:يبقى مكانه شفافاً'),
  FineItem('navHideAfter', 'n', 'مسافة السحب قبل أن يختفي (بكسل)', 'nav', 'اختفاء الشريط عند التمرير', 'bottomNav', def: 0, min: 0, max: 400, step: 5),
  FineItem('navHideTime', 'n', 'سرعة الاختفاء (ثانية)', 'nav', 'اختفاء الشريط عند التمرير', 'bottomNav', def: 0.22, min: 0, max: 3, step: 0.02),
  FineItem('navShowTime', 'n', 'سرعة العودة (ثانية)', 'nav', 'اختفاء الشريط عند التمرير', 'bottomNav', def: 0.22, min: 0, max: 3, step: 0.02),
  FineItem('navReturn', 'n', 'مدة الاختفاء بعد رفع الإصبع (ثانية)', 'nav', 'اختفاء الشريط عند التمرير', 'bottomNav', def: 1.5, min: 0, max: 30, step: 0.5),
  FineItem('navStay', 'n', 'مدة بقائه ظاهراً قبل أن يختفي ثانية (ثانية)', 'nav', 'اختفاء الشريط عند التمرير', 'bottomNav', def: 0, min: 0, max: 60, step: 0.5),
  FineItem('navDim', 'p', 'كثافة الشريط وهو شفاف', 'nav', 'اختفاء الشريط عند التمرير', 'bottomNav', def: 0.25, min: 0, max: 0.9, step: 0.01),
  FineItem('homeFold', 's', 'ما يختفي عند النزول في الإعلانات', 'home', 'مساحة الإعلانات', 'home', options: 'cats:الأقسام فقط|all:الأقسام والبحث|none:لا شيء'),
  FineItem('homeUnderNav', 'b', 'امتداد الإعلانات حول زر الإضافة حتى الشريط السفلي', 'home', 'مساحة الإعلانات', 'home'),
  FineItem('homeStack', 'n', 'المسافة فوق الأقسام والبحث', 'home', 'مساحة الإعلانات', 'home', def: 6, min: 0, max: 30, step: 1),
  FineItem('homeListSide', 'n', 'الهامش الجانبي للإعلانات', 'home', 'مساحة الإعلانات', 'home', def: 12, min: 0, max: 32, step: 1),
  FineItem('homeListShow', 'b', 'إظهار سطر «الإعلانات المتاحة»', 'home', 'مساحة الإعلانات', 'home'),
  FineItem('homeListText', 'n', 'حجم سطر «الإعلانات المتاحة»', 'home', 'مساحة الإعلانات', 'home', def: 16, min: 10, max: 26, step: 0.5),
  FineItem('homeListInk', 'c', 'لون سطر «الإعلانات المتاحة»', 'home', 'مساحة الإعلانات', 'home'),
  FineItem('landShow', 'b', 'إظهار معالم الدولة إن لم يوجد بنر مرفوع', 'home', 'معالم الدولة مكان البنر الفارغ', 'banner'),
  FineItem('landMotion', 's', 'حركة التقليب', 'home', 'معالم الدولة مكان البنر الفارغ', 'banner', options: 'slide:انزلاق|fade:تلاشٍ|zoom:تكبير بطيء|flip:قلب الصفحة|up:صعود من أسفل|none:بلا حركة'),
  FineItem('landSeconds', 'n', 'مدة كل معلم بالثواني', 'home', 'معالم الدولة مكان البنر الفارغ', 'banner', def: 5, min: 2, max: 60, step: 1),
  FineItem('landName', 'b', 'إظهار اسم المعلم ومدينته', 'home', 'معالم الدولة مكان البنر الفارغ', 'banner'),
  FineItem('landText', 'n', 'حجم اسم المعلم', 'home', 'معالم الدولة مكان البنر الفارغ', 'banner', def: 17, min: 10, max: 36, step: 0.5),
  FineItem('landShade', 'p', 'تظليل الصورة خلف الاسم', 'home', 'معالم الدولة مكان البنر الفارغ', 'banner', def: 0.55, min: 0, max: 0.9, step: 0.01),
  FineItem('landDots', 'b', 'إظهار نقاط التقليب', 'home', 'معالم الدولة مكان البنر الفارغ', 'banner'),
  FineItem('homeBannerSpot', 's', 'مكان البنر', 'home', 'مساحة الإعلانات', 'home', options: 'top:أعلى الصفحة تحت الشريط العلوي|list:بين الإعلانات'),
  FineItem('homeBannerTopHeight', 'n', 'ارتفاع البنر وهو أعلى الصفحة', 'home', 'مساحة الإعلانات', 'home', def: 110, min: 60, max: 260, step: 2),
  FineItem('homeBannerAfter', 'n', 'البنر بعد كم إعلان', 'home', 'مساحة الإعلانات', 'home', def: 2, min: 0, max: 20, step: 1),
  FineItem('mainStyle', 's', 'شكل القسم المختار', 'home', 'الأقسام الرئيسية', 'categories', options: 'line:خلفية وخط سفلي|pill:كبسولة|plain:بلا خلفية'),
  FineItem('ridePanel', 'n', 'ارتفاع لوح التفاصيل', 'rides', 'شاشة طلب السيارة', 'ride', def: 292, min: 140, max: 460, step: 4),
  FineItem('rideCardW', 'n', 'أقل عرض لبطاقة السيارة', 'rides', 'شاشة طلب السيارة', 'ride', def: 118, min: 90, max: 240, step: 2),
  FineItem('rideCardIcon', 'n', 'حجم رمز السيارة', 'rides', 'شاشة طلب السيارة', 'ride', def: 30, min: 18, max: 56, step: 1),
  FineItem('rideCardPick', 'c', 'لون السيارة المختارة', 'rides', 'شاشة طلب السيارة', 'ride'),
  FineItem('mainHeight', 'n', 'ارتفاع الصف', 'home', 'الأقسام الرئيسية', 'categories', def: 48, min: 36, max: 84, step: 1),
  FineItem('mainText', 'n', 'حجم الاسم', 'home', 'الأقسام الرئيسية', 'categories', def: 14.5, min: 10, max: 24, step: 0.5),
  FineItem('mainFont', 's', 'نوع خط الاسم', 'home', 'الأقسام الرئيسية', 'categories', options: 'app:خط التطبيق|Tajawal:تجوال|Almarai:المراعي|IBMPlexSansArabic:آي بي إم بلكس العربي|Amiri:أميري|Lalezar:لاله‌زار'),
  FineItem('mainWeight', 's', 'سماكة خط الاسم', 'home', 'الأقسام الرئيسية', 'categories', options: 'auto:تلقائي|w4:عادي|w5:متوسط|w7:عريض|w8:عريض جداً|w9:أسود'),
  FineItem('mainIconShow', 'b', 'إظهار الأيقونة', 'home', 'الأقسام الرئيسية', 'categories'),
  FineItem('mainLay', 's', 'موضع الأيقونة', 'home', 'الأقسام الرئيسية', 'categories', options: 'row:بجانب الاسم|column:فوق الاسم'),
  FineItem('mainIcon', 'n', 'حجم الأيقونة', 'home', 'الأقسام الرئيسية', 'categories', def: 20, min: 12, max: 48, step: 1),
  FineItem('mainIconGap', 'n', 'المسافة بين الأيقونة والاسم', 'home', 'الأقسام الرئيسية', 'categories', def: 6, min: 0, max: 24, step: 1),
  FineItem('mainPad', 'n', 'المسافة يمين القسم ويساره', 'home', 'الأقسام الرئيسية', 'categories', def: 6, min: 0, max: 30, step: 1),
  FineItem('mainRadius', 'n', 'استدارة خلفية المختار (لشكل الكبسولة)', 'home', 'الأقسام الرئيسية', 'categories', def: 40, min: 0, max: 40, step: 1),
  FineItem('mainBg', 'c', 'لون الصف', 'home', 'الأقسام الرئيسية', 'categories'),
  FineItem('mainInk', 'c', 'لون الاسم والأيقونة', 'home', 'الأقسام الرئيسية', 'categories'),
  FineItem('mainPickBg', 'c', 'خلفية القسم المختار', 'home', 'الأقسام الرئيسية', 'categories'),
  FineItem('mainPickInk', 'c', 'لون القسم المختار', 'home', 'الأقسام الرئيسية', 'categories'),
  FineItem('mainLine', 'n', 'سماكة الخط السفلي', 'home', 'الأقسام الرئيسية', 'categories', def: 4, min: 0, max: 10, step: 0.5),
  FineItem('mainLineInk', 'c', 'لون الخط السفلي', 'home', 'الأقسام الرئيسية', 'categories'),
  FineItem('mainShadow', 'n', 'قوة الظل', 'home', 'الأقسام الرئيسية', 'categories', def: 8, min: 0, max: 30, step: 1),
  FineItem('catStyle', 's', 'شكل قائمة الأقسام', 'home', 'شريط الأقسام', 'categories', options: 'strip:شريط من سطر واحد|panel:مستطيل بأيقونات كبيرة'),
  FineItem('catHeight', 'n', 'ارتفاع الشريط', 'home', 'شريط الأقسام', 'categories', def: 42, min: 32, max: 72, step: 1),
  FineItem('catText', 'n', 'حجم اسم القسم', 'home', 'شريط الأقسام', 'categories', def: 13, min: 10, max: 22, step: 0.5),
  FineItem('catFont', 's', 'نوع خط اسم القسم', 'home', 'شريط الأقسام', 'categories', options: 'app:خط التطبيق|Tajawal:تجوال|Almarai:المراعي|IBMPlexSansArabic:آي بي إم بلكس العربي|Amiri:أميري|Lalezar:لاله‌زار'),
  FineItem('catWeight', 's', 'سماكة خط اسم القسم', 'home', 'شريط الأقسام', 'categories', options: 'auto:تلقائي|w4:عادي|w5:متوسط|w7:عريض|w8:عريض جداً|w9:أسود'),
  FineItem('catIconShow', 'b', 'إظهار أيقونة القسم', 'home', 'شريط الأقسام', 'categories'),
  FineItem('catLay', 's', 'موضع أيقونة القسم', 'home', 'شريط الأقسام', 'categories', options: 'row:بجانب الاسم|column:فوق الاسم'),
  FineItem('catIcon', 'n', 'حجم أيقونة القسم', 'home', 'شريط الأقسام', 'categories', def: 20, min: 12, max: 48, step: 1),
  FineItem('catRadius', 'n', 'استدارة القسم', 'home', 'شريط الأقسام', 'categories', def: 13, min: 0, max: 36, step: 1),
  FineItem('catPad', 'n', 'المسافة يمين الاسم ويساره', 'home', 'شريط الأقسام', 'categories', def: 14, min: 4, max: 32, step: 1),
  FineItem('catGap', 'n', 'المسافة بين الأقسام', 'home', 'شريط الأقسام', 'categories', def: 8, min: 0, max: 24, step: 1),
  FineItem('catIconGap', 'n', 'المسافة بين الأيقونة والاسم', 'home', 'شريط الأقسام', 'categories', def: 6, min: 0, max: 24, step: 1),
  FineItem('catBg', 'c', 'لون القسم', 'home', 'شريط الأقسام', 'categories'),
  FineItem('catInk', 'c', 'لون اسم القسم وأيقونته', 'home', 'شريط الأقسام', 'categories'),
  FineItem('catPickBg', 'c', 'لون القسم المختار', 'home', 'شريط الأقسام', 'categories'),
  FineItem('catPickInk', 'c', 'لون اسم القسم المختار', 'home', 'شريط الأقسام', 'categories'),
  FineItem('catLine', 'n', 'سماكة إطار القسم', 'home', 'شريط الأقسام', 'categories', def: 1, min: 0, max: 4, step: 0.5),
  FineItem('catLineInk', 'c', 'لون إطار القسم', 'home', 'شريط الأقسام', 'categories'),
  FineItem('catShadow', 'n', 'قوة ظل القسم', 'home', 'شريط الأقسام', 'categories', def: 0, min: 0, max: 16, step: 1),
  FineItem('catAllShow', 'b', 'إظهار زر «كل الأقسام»', 'home', 'شريط الأقسام', 'categories'),
  FineItem('findHeight', 'n', 'ارتفاع خانة البحث وزر التصفية', 'home', 'البحث وأزرار التصفية في كل الصفحات', 'jobs', def: 40, min: 30, max: 64, step: 1),
  FineItem('findText', 'n', 'حجم الكتابة في البحث', 'home', 'البحث وأزرار التصفية في كل الصفحات', 'jobs', def: 13.5, min: 10, max: 22, step: 0.5),
  FineItem('findRadius', 'n', 'استدارة خانة البحث وزر التصفية', 'home', 'البحث وأزرار التصفية في كل الصفحات', 'jobs', def: 12, min: 0, max: 32, step: 1),
  FineItem('pickHeight', 'n', 'ارتفاع أزرار التصفية', 'home', 'البحث وأزرار التصفية في كل الصفحات', 'jobs', def: 30, min: 24, max: 56, step: 1),
  FineItem('pickText', 'n', 'حجم كتابة أزرار التصفية', 'home', 'البحث وأزرار التصفية في كل الصفحات', 'jobs', def: 12, min: 9, max: 20, step: 0.5),
  FineItem('pickRadius', 'n', 'استدارة أزرار التصفية', 'home', 'البحث وأزرار التصفية في كل الصفحات', 'jobs', def: 28, min: 0, max: 28, step: 1),
  FineItem('pickPad', 'n', 'المسافة يمين الكتابة ويسارها', 'home', 'البحث وأزرار التصفية في كل الصفحات', 'jobs', def: 11, min: 4, max: 30, step: 1),
  FineItem('pickGap', 'n', 'المسافة بين الأزرار', 'home', 'البحث وأزرار التصفية في كل الصفحات', 'jobs', def: 6, min: 0, max: 20, step: 1),
  FineItem('pickLine', 'n', 'سماكة إطار الزر', 'home', 'البحث وأزرار التصفية في كل الصفحات', 'jobs', def: 1, min: 0, max: 4, step: 0.1),
  FineItem('pickBg', 'c', 'لون الزر', 'home', 'البحث وأزرار التصفية في كل الصفحات', 'jobs'),
  FineItem('pickInk', 'c', 'لون كتابة الزر', 'home', 'البحث وأزرار التصفية في كل الصفحات', 'jobs'),
  FineItem('pickOnBg', 'c', 'لون الزر المختار', 'home', 'البحث وأزرار التصفية في كل الصفحات', 'jobs'),
  FineItem('pickOnInk', 'c', 'لون كتابة المختار', 'home', 'البحث وأزرار التصفية في كل الصفحات', 'jobs'),
  FineItem('jobPicks', 's', 'طريقة عرض المجالات', 'market', 'الوظائف', 'jobs', options: 'button:داخل زر التصفية|strip:شريط صغير تحت البحث'),
  FineItem('jobGap', 'n', 'المسافة بين إعلانات الوظائف', 'market', 'الوظائف', 'jobs', def: 10, min: 0, max: 30, step: 1),
  FineItem('plateWidth', 'n', 'عرض لوحة المركبة', 'rides', 'لوحة المركبة', 'track', def: 260, min: 180, max: 320, step: 2),
  FineItem('plateBg', 'c', 'لون خلفية اللوحة', 'rides', 'لوحة المركبة', 'track'),
  FineItem('plateInk', 'c', 'لون حروف اللوحة وإطارها', 'rides', 'لوحة المركبة', 'track'),
  FineItem('plateBand', 'c', 'لون شريط الدولة للسيارات والدباب', 'rides', 'لوحة المركبة', 'track'),
  FineItem('saleShow', 'b', 'إظهار شارة الخصم', 'listingCards', 'العروض والخصومات', 'cards'),
  FineItem('saleBg', 'c', 'لون شارة الخصم', 'listingCards', 'العروض والخصومات', 'cards'),
  FineItem('driverMap', 'n', 'ارتفاع خريطة الطلبات القريبة', 'rides', 'شاشة طلبات السائق والمندوب', 'driverJob', def: 210, min: 0, max: 420, step: 5),
  FineItem('jobMap', 'n', 'مساحة الخريطة في الطلب الوارد (من الشاشة ٪)', 'rides', 'شاشة طلبات السائق والمندوب', 'driverJob', def: 42, min: 15, max: 65, step: 1),
  FineItem('jobPrice', 'n', 'حجم مبلغ الطلب', 'rides', 'شاشة طلبات السائق والمندوب', 'driverJob', def: 26, min: 16, max: 48, step: 1),
  FineItem('jobYes', 'c', 'لون زر القبول وبدء الاستقبال', 'rides', 'شاشة طلبات السائق والمندوب', 'driverJob'),
  FineItem('jobNo', 'c', 'لون زر الرفض وإيقاف الاستقبال', 'rides', 'شاشة طلبات السائق والمندوب', 'driverJob'),
  FineItem('boardBg', 'c', 'لون خلفية الشاشة', 'orders', 'شاشة طلبات المتجر', 'orders'),
  FineItem('boardNo', 'n', 'حجم رقم الطلب', 'orders', 'شاشة طلبات المتجر', 'orders', def: 34, min: 18, max: 72, step: 1),
  FineItem('boardNew', 'c', 'لون الطلب الجديد', 'orders', 'شاشة طلبات المتجر', 'orders'),
  FineItem('boardPrep', 'c', 'لون قيد التحضير', 'orders', 'شاشة طلبات المتجر', 'orders'),
  FineItem('boardReady', 'c', 'لون الطلب الجاهز', 'orders', 'شاشة طلبات المتجر', 'orders'),
  FineItem('boardYes', 'c', 'لون زر القبول', 'orders', 'شاشة طلبات المتجر', 'orders'),
  FineItem('boardNo2', 'c', 'لون زر الاعتذار', 'orders', 'شاشة طلبات المتجر', 'orders'),
  FineItem('plateTruckBand', 'c', 'لون شريط الدولة للنقل (ونيت، دينا، لوري، سطحة)', 'rides', 'لوحة المركبة', 'track'),
  FineItem('gridPhoto', 'n', 'ارتفاع الصورة من عرضها (%)', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards', def: 100, min: 60, max: 150, step: 1),
  FineItem('gridGap', 'n', 'المسافة بين البطاقات', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards', def: 8, min: 0, max: 24, step: 1),
  FineItem('gridRadius', 'n', 'استدارة البطاقة', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards', def: 14, min: 0, max: 32, step: 1),
  FineItem('gridShadow', 'n', 'ظل البطاقة', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards', def: 1, min: 0, max: 12, step: 0.5),
  FineItem('gridTitle', 'n', 'حجم اسم المنتج', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards', def: 12.5, min: 9, max: 20, step: 0.5),
  FineItem('gridStore', 'n', 'حجم اسم المطعم أو المتجر', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards', def: 11, min: 8, max: 18, step: 0.5),
  FineItem('gridPrice', 'n', 'حجم السعر', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards', def: 13.5, min: 9, max: 22, step: 0.5),
  FineItem('storeSize', 'n', 'حجم صورة المطعم في الشريط', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards', def: 46, min: 30, max: 80, step: 1),
  FineItem('storeText', 'n', 'حجم اسم المطعم في الشريط', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards', def: 11.5, min: 8, max: 18, step: 0.5),
  FineItem('gridStoreShow', 'b', 'إظهار اسم المطعم على البطاقة', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards'),
  FineItem('gridStoreInk', 'c', 'لون اسم المطعم', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards'),
  FineItem('gridPriceInk', 'c', 'لون السعر في البطاقة', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards'),
  FineItem('gridOpacity', 'p', 'كثافة خلفية البطاقة (الأقل أشف)', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards', def: 1, min: 0.2, max: 1, step: 0.01),
  FineItem('gridLine', 'n', 'سماكة الإطار', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards', def: 1, min: 0, max: 4, step: 0.1),
  FineItem('gridLineInk', 'c', 'لون الإطار', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards'),
  FineItem('gridTitleLines', 'n', 'أسطر اسم المنتج', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards', def: 1, min: 1, max: 3, step: 1),
  FineItem('gridInfo', 'n', 'حجم الموقع والوقت والمشاهدات', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards', def: 11, min: 9, max: 16, step: 0.5),
  FineItem('gridPlaceShow', 'b', 'إظهار الموقع', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards'),
  FineItem('gridFactsShow', 'b', 'إظهار الوقت والمشاهدات', 'listingCards', 'البطاقات المربعة والمطاعم', 'cards'),
  FineItem('cartAddSize', 'n', 'حجم زر الإضافة على البطاقة', 'listingCards', 'السلة', 'cards', def: 28, min: 22, max: 48, step: 1),
  FineItem('cartAddBg', 'c', 'لون زر الإضافة', 'listingCards', 'السلة', 'cards'),
  FineItem('cartBarWhen', 's', 'متى يظهر شريط السلة', 'listingCards', 'السلة', 'cards', options: 'auto:إن لم يكن زر الوسط سلة|always:دائماً مع أصناف السلة'),
  FineItem('cartBarHeight', 'n', 'ارتفاع شريط السلة', 'listingCards', 'السلة', 'cards', def: 54, min: 40, max: 90, step: 1),
  FineItem('cartBarRadius', 'n', 'استدارة شريط السلة', 'listingCards', 'السلة', 'cards', def: 18, min: 0, max: 45, step: 1),
  FineItem('cartBarSide', 'n', 'بُعد شريط السلة عن الجانبين', 'listingCards', 'السلة', 'cards', def: 12, min: 0, max: 40, step: 1),
  FineItem('cartBarText', 'n', 'حجم نص شريط السلة', 'listingCards', 'السلة', 'cards', def: 13.5, min: 10, max: 22, step: 0.5),
  FineItem('cartBarBg', 'c', 'لون شريط السلة', 'listingCards', 'السلة', 'cards'),
  FineItem('cartBarInk', 'c', 'لون نص شريط السلة', 'listingCards', 'السلة', 'cards'),
  FineItem('cardPhoto', 'n', 'عرض صورة الإعلان (للشريحة المختصرة)', 'listingCards', 'الشريحة المختصرة', 'cards', def: 108, min: 64, max: 180, step: 1),
  FineItem('cardMin', 'n', 'أقل ارتفاع للشريحة', 'listingCards', 'الشريحة المختصرة', 'cards', def: 96, min: 70, max: 240, step: 1),
  FineItem('cardPad', 'n', 'المسافة الداخلية', 'listingCards', 'الشريحة المختصرة', 'cards', def: 8, min: 2, max: 20, step: 1),
  FineItem('cardGap', 'n', 'المسافة بين الأسطر', 'listingCards', 'الشريحة المختصرة', 'cards', def: 4, min: 0, max: 14, step: 0.5),
  FineItem('cardPrice', 'n', 'حجم السعر', 'listingCards', 'الشريحة المختصرة', 'cards', def: 16, min: 11, max: 30, step: 0.5),
  FineItem('cardPriceInk', 'c', 'لون السعر', 'listingCards', 'الشريحة المختصرة', 'cards'),
  FineItem('cardPlace', 'n', 'حجم الموقع', 'listingCards', 'الشريحة المختصرة', 'cards', def: 12, min: 9, max: 20, step: 0.5),
  FineItem('cardFacts', 'n', 'حجم الوقت والحالة والمشاهدات والبائع', 'listingCards', 'الشريحة المختصرة', 'cards', def: 11.5, min: 9, max: 18, step: 0.5),
  FineItem('cardLine', 'n', 'سماكة الإطار', 'listingCards', 'الشريحة المختصرة', 'cards', def: 1, min: 0, max: 4, step: 0.1),
  FineItem('cardLineInk', 'c', 'لون الإطار', 'listingCards', 'الشريحة المختصرة', 'cards'),
  FineItem('cardShadow', 'n', 'قوة الظل', 'listingCards', 'الشريحة المختصرة', 'cards', def: 1, min: 0, max: 14, step: 0.5),
  FineItem('cardPlan', 's', 'تخطيط المعلومات', 'listingCards', 'الشريحة المختصرة', 'cards', options: 'dense:أسطر مختصرة|rows:كل معلومة في سطرها'),
  FineItem('cardSide', 's', 'مكان الصورة', 'listingCards', 'الشريحة المختصرة', 'cards', options: 'start:يمين الشريحة|end:يسار الشريحة'),
  FineItem('cardOpacity', 'p', 'كثافة خلفية الشريحة (الأقل أشف)', 'listingCards', 'الشريحة المختصرة', 'cards', def: 1, min: 0.2, max: 1, step: 0.01),
  FineItem('cardTitleLines', 'n', 'أقصى أسطر العنوان', 'listingCards', 'الشريحة المختصرة', 'cards', def: 1, min: 1, max: 3, step: 1),
  FineItem('cardPlaceShow', 'b', 'إظهار الموقع', 'listingCards', 'الشريحة المختصرة', 'cards'),
  FineItem('cardTimeShow', 'b', 'إظهار وقت النشر أو باقي المزاد', 'listingCards', 'الشريحة المختصرة', 'cards'),
  FineItem('cardStateShow', 'b', 'إظهار الحالة (جديد، مستعمل)', 'listingCards', 'الشريحة المختصرة', 'cards'),
  FineItem('homeBoxStyle', 's', 'شكل مربع البحث', 'home', 'مستطيل البحث: الشعار والاسم', 'home', options: 'slim:شريط بحث نحيف|box:مستطيل ملون بالشعار والاسم'),
  FineItem('homeLogoShow', 'b', 'إظهار الشعار', 'home', 'مستطيل البحث: الشعار والاسم', 'home'),
  FineItem('homeLogo', 'n', 'حجم الشعار', 'home', 'مستطيل البحث: الشعار والاسم', 'home', def: 30, min: 16, max: 72, step: 1),
  FineItem('homeTitleShow', 'b', 'إظهار اسم التطبيق', 'home', 'مستطيل البحث: الشعار والاسم', 'home'),
  FineItem('homeTitle', 'n', 'حجم اسم التطبيق', 'home', 'مستطيل البحث: الشعار والاسم', 'home', def: 21, min: 12, max: 40, step: 0.5),
  FineItem('homeTitleColor', 'c', 'لون اسم التطبيق', 'home', 'مستطيل البحث: الشعار والاسم', 'home'),
  FineItem('homeSubShow', 'b', 'إظهار السطر تحت الاسم', 'home', 'مستطيل البحث: الشعار والاسم', 'home'),
  FineItem('homeSub', 'n', 'حجم السطر تحت الاسم', 'home', 'مستطيل البحث: الشعار والاسم', 'home', def: 12, min: 8, max: 22, step: 0.5),
  FineItem('homeSubColor', 'c', 'لون السطر تحت الاسم', 'home', 'مستطيل البحث: الشعار والاسم', 'home'),
  FineItem('homeBoxSide', 'n', 'المسافة الداخلية يميناً ويساراً', 'home', 'مستطيل البحث: الشعار والاسم', 'home', def: 16, min: 0, max: 32, step: 1),
  FineItem('homeBoxGap', 'n', 'المسافة فوق خانة البحث', 'home', 'مستطيل البحث: الشعار والاسم', 'home', def: 14, min: 0, max: 32, step: 1),
  FineItem('homeBoxShadow', 'n', 'قوة ظل المستطيل', 'home', 'مستطيل البحث: الشعار والاسم', 'home', def: 18, min: 0, max: 40, step: 1),
  FineItem('homeFieldShow', 'b', 'إظهار خانة البحث', 'home', 'مستطيل البحث: خانة البحث', 'home'),
  FineItem('homeFieldHeight', 'n', 'ارتفاع خانة البحث (المسافة الداخلية)', 'home', 'مستطيل البحث: خانة البحث', 'home', def: 6, min: 2, max: 26, step: 1),
  FineItem('homeFieldRadius', 'n', 'استدارة خانة البحث', 'home', 'مستطيل البحث: خانة البحث', 'home', def: 12, min: 0, max: 40, step: 1),
  FineItem('homeFieldText', 'p', 'حجم الكتابة داخل البحث', 'home', 'مستطيل البحث: خانة البحث', 'home', def: 0.92, min: 0.6, max: 1.8, step: 0.01),
  FineItem('homeFieldFont', 's', 'نوع خط خانة البحث', 'home', 'مستطيل البحث: خانة البحث', 'home', options: 'app:خط التطبيق|Tajawal:تجوال|Almarai:المراعي|IBMPlexSansArabic:آي بي إم بلكس العربي|Amiri:أميري|Lalezar:لاله‌زار'),
  FineItem('homeFieldWeight', 's', 'سماكة خط خانة البحث', 'home', 'مستطيل البحث: خانة البحث', 'home', options: 'auto:تلقائي|w4:عادي|w5:متوسط|w7:عريض|w8:عريض جداً|w9:أسود'),
  FineItem('homeFieldIcon', 'n', 'حجم رمز البحث', 'home', 'مستطيل البحث: خانة البحث', 'home', def: 20, min: 12, max: 40, step: 1),
  FineItem('homeFieldColor', 'c', 'لون خانة البحث', 'home', 'مستطيل البحث: خانة البحث', 'home'),
  FineItem('homeFieldInk', 'c', 'لون الكتابة داخل البحث', 'home', 'مستطيل البحث: خانة البحث', 'home'),
  FineItem('homeFieldIconColor', 'c', 'لون رمز البحث', 'home', 'مستطيل البحث: خانة البحث', 'home'),
  FineItem('homeMapShow', 'b', 'إظهار زر الخريطة', 'home', 'مستطيل البحث: زرا الخريطة والتصفية', 'home'),
  FineItem('homeFilterShow', 'b', 'إظهار زر التصفية', 'home', 'مستطيل البحث: زرا الخريطة والتصفية', 'home'),
  FineItem('homeBtnIcon', 'n', 'حجم رمز الزر', 'home', 'مستطيل البحث: زرا الخريطة والتصفية', 'home', def: 20, min: 12, max: 40, step: 1),
  FineItem('homeBtnPad', 'n', 'حجم الزر (المسافة الداخلية)', 'home', 'مستطيل البحث: زرا الخريطة والتصفية', 'home', def: 8, min: 2, max: 24, step: 1),
  FineItem('homeBtnRadius', 'n', 'استدارة الزر', 'home', 'مستطيل البحث: زرا الخريطة والتصفية', 'home', def: 12, min: 0, max: 40, step: 1),
  FineItem('homeBtnGap', 'n', 'المسافة بين الأزرار', 'home', 'مستطيل البحث: زرا الخريطة والتصفية', 'home', def: 6, min: 0, max: 24, step: 1),
  FineItem('homeBtnColor', 'c', 'لون الزر', 'home', 'مستطيل البحث: زرا الخريطة والتصفية', 'home'),
  FineItem('homeBtnIconColor', 'c', 'لون رمز الزر', 'home', 'مستطيل البحث: زرا الخريطة والتصفية', 'home'),
  FineItem('pillLayout', 's', 'ترتيب المحتوى', 'home', 'ترتيب المحتوى وتكيفه', 'topBar', options: 'normal:الصورة والاسم ثم الجرس فالمحفظة|swap:الصورة والاسم ثم المحفظة فالجرس|mirror:الجرس والمحفظة ثم الاسم فالصورة|center:الاسم في الوسط'),
  FineItem('pillFit', 's', 'تكيف المحتوى مع المساحة', 'home', 'ترتيب المحتوى وتكيفه', 'topBar', options: 'grow:الشريط يكبر ليسع محتواه|fit:المحتوى يتكيف مع ارتفاع الشريط'),
  FineItem('pillGap', 'n', 'المسافة بين الصورة والاسم', 'home', 'ترتيب المحتوى وتكيفه', 'topBar', def: 8, min: 0, max: 30, step: 1),
  FineItem('pillGapEnd', 'n', 'المسافة بين الجرس والمحفظة', 'home', 'ترتيب المحتوى وتكيفه', 'topBar', def: 0, min: 0, max: 24, step: 1),
  FineItem('pillAvatarShow', 'b', 'إظهار الصورة الشخصية', 'home', 'الصورة الشخصية', 'topBar'),
  FineItem('pillAvatar', 'n', 'حجم الصورة الشخصية (نصف القطر)', 'home', 'الصورة الشخصية', 'topBar', def: 21, min: 14, max: 40, step: 1),
  FineItem('pillAvatarRound', 'p', 'استدارة الصورة (0 مربعة، 1 دائرة)', 'home', 'الصورة الشخصية', 'topBar', def: 1, min: 0, max: 1, step: 0.01),
  FineItem('pillAvatarFill', 's', 'ملء الصورة للمساحة', 'home', 'الصورة الشخصية', 'topBar', options: 'cover:تملأ المساحة كاملة|contain:تظهر كاملة دون قص'),
  FineItem('pillAvatarRing', 'n', 'سماكة إطار الصورة', 'home', 'الصورة الشخصية', 'topBar', def: 2, min: 0, max: 8, step: 0.5),
  FineItem('pillAvatarRingInk', 'c', 'لون إطار الصورة', 'home', 'الصورة الشخصية', 'topBar'),
  FineItem('pillAvatarGlow', 'n', 'وهج الصورة', 'home', 'الصورة الشخصية', 'topBar', def: 8, min: 0, max: 30, step: 1),
  FineItem('pillAvatarBadge', 'b', 'إظهار علامة التوثيق على الصورة', 'home', 'الصورة الشخصية', 'topBar'),
  FineItem('pillHelloShow', 'b', 'إظهار نص الترحيب', 'home', 'نص الترحيب', 'topBar'),
  FineItem('pillHelloMode', 's', 'صيغة الترحيب', 'home', 'نص الترحيب', 'topBar', options: 'fixed:نص ثابت|time:حسب الوقت (صباحاً ومساءً)'),
  FineItem('pillHelloPlace', 's', 'مكان الترحيب', 'home', 'نص الترحيب', 'topBar', options: 'top:فوق الاسم|bottom:تحت الاسم'),
  FineItem('pillHello', 'n', 'حجم نص الترحيب', 'home', 'نص الترحيب', 'topBar', def: 12, min: 8, max: 18, step: 0.5),
  FineItem('pillHelloColor', 'c', 'لون نص الترحيب', 'home', 'نص الترحيب', 'topBar'),
  FineItem('pillHelloFont', 's', 'نوع خط الترحيب', 'home', 'نص الترحيب', 'topBar', options: 'app:خط التطبيق|Tajawal:تجوال|Almarai:المراعي|IBMPlexSansArabic:آي بي إم بلكس العربي|Amiri:أميري|Lalezar:لاله‌زار'),
  FineItem('pillHelloWeight', 's', 'سماكة خط الترحيب', 'home', 'نص الترحيب', 'topBar', options: 'auto:تلقائي|w4:عادي|w5:متوسط|w7:عريض|w8:عريض جداً|w9:أسود'),
  FineItem('pillNameShow', 'b', 'إظهار اسم المستخدم', 'home', 'الاسم وعلم الدولة', 'topBar'),
  FineItem('pillNameMode', 's', 'صيغة الاسم', 'home', 'الاسم وعلم الدولة', 'topBar', options: 'full:الاسم كاملاً|first:الاسم الأول فقط'),
  FineItem('pillNameFit', 's', 'إذا ضاقت المساحة عن الاسم', 'home', 'الاسم وعلم الدولة', 'topBar', options: 'dots:يُختصر بنقاط|shrink:يصغر الخط ليظهر كاملاً|wrap:ينزل إلى سطر ثانٍ'),
  FineItem('pillName', 'n', 'حجم اسم المستخدم', 'home', 'الاسم وعلم الدولة', 'topBar', def: 15, min: 10, max: 26, step: 0.5),
  FineItem('pillNameColor', 'c', 'لون اسم المستخدم', 'home', 'الاسم وعلم الدولة', 'topBar'),
  FineItem('pillNameFont', 's', 'نوع خط الاسم', 'home', 'الاسم وعلم الدولة', 'topBar', options: 'app:خط التطبيق|Tajawal:تجوال|Almarai:المراعي|IBMPlexSansArabic:آي بي إم بلكس العربي|Amiri:أميري|Lalezar:لاله‌زار'),
  FineItem('pillNameWeight', 's', 'سماكة خط الاسم', 'home', 'الاسم وعلم الدولة', 'topBar', options: 'auto:تلقائي|w4:عادي|w5:متوسط|w7:عريض|w8:عريض جداً|w9:أسود'),
  FineItem('pillFlagShow', 'b', 'إظهار علم الدولة', 'home', 'الاسم وعلم الدولة', 'topBar'),
  FineItem('pillFlag', 'n', 'حجم علم الدولة', 'home', 'الاسم وعلم الدولة', 'topBar', def: 12, min: 8, max: 24, step: 1),
  FineItem('pillSwitchShow', 'b', 'إظهار تبديل الدول لمن يرى أكثر من دولة', 'home', 'تبديل الدول', 'topBar'),
  FineItem('pillSwitch', 'n', 'حجم العلم في زر التبديل', 'home', 'تبديل الدول', 'topBar', def: 16, min: 10, max: 28, step: 1),
  FineItem('pillSwitchName', 'b', 'إظهار اسم الدولة بجوار العلم', 'home', 'تبديل الدول', 'topBar', on: false),
  FineItem('pillBellShow', 'b', 'إظهار الجرس', 'home', 'الجرس', 'topBar'),
  FineItem('pillBell', 'n', 'حجم الجرس', 'home', 'الجرس', 'topBar', def: 24, min: 14, max: 40, step: 1),
  FineItem('pillBellColor', 'c', 'لون الجرس', 'home', 'الجرس', 'topBar'),
  FineItem('pillBellBox', 's', 'خلفية الجرس', 'home', 'الجرس', 'topBar', options: 'none:بلا خلفية|circle:دائرة|square:مربع مستدير|raised:زر بارز ثلاثي الأبعاد'),
  FineItem('pillBellBoxInk', 'c', 'لون خلفية الجرس', 'home', 'الجرس', 'topBar'),
  FineItem('pillBellPad', 'n', 'المسافة حول الجرس داخل خلفيته', 'home', 'الجرس', 'topBar', def: 7, min: 2, max: 16, step: 1),
  FineItem('pillBadgeCount', 'b', 'إظهار عدد الإشعارات (وبدونه نقطة فقط)', 'home', 'الجرس', 'topBar'),
  FineItem('pillBadge', 'n', 'حجم شارة العدد', 'home', 'الجرس', 'topBar', def: 11, min: 11, max: 20, step: 0.5),
  FineItem('pillBadgeInk', 'c', 'لون شارة العدد', 'home', 'الجرس', 'topBar'),
  FineItem('pillCoinsShow', 'b', 'إظهار رصيد العملات', 'home', 'المحفظة', 'topBar'),
  FineItem('pillCoins', 'n', 'حجم رقم الرصيد', 'home', 'المحفظة', 'topBar', def: 13.5, min: 9, max: 24, step: 0.5),
  FineItem('pillCoinsInk', 'c', 'لون رقم الرصيد', 'home', 'المحفظة', 'topBar'),
  FineItem('pillCoinsFont', 's', 'نوع خط الرصيد', 'home', 'المحفظة', 'topBar', options: 'app:خط التطبيق|Tajawal:تجوال|Almarai:المراعي|IBMPlexSansArabic:آي بي إم بلكس العربي|Amiri:أميري|Lalezar:لاله‌زار'),
  FineItem('pillCoinsWeight', 's', 'سماكة خط الرصيد', 'home', 'المحفظة', 'topBar', options: 'auto:تلقائي|w4:عادي|w5:متوسط|w7:عريض|w8:عريض جداً|w9:أسود'),
  FineItem('pillCoinsShort', 'b', 'اختصار الأرقام الكبيرة (12.5 ألف)', 'home', 'المحفظة', 'topBar', on: false),
  FineItem('pillCoinShow', 'b', 'إظهار صورة العملة', 'home', 'المحفظة', 'topBar'),
  FineItem('pillCoin', 'n', 'حجم العملة', 'home', 'المحفظة', 'topBar', def: 24, min: 12, max: 40, step: 1),
  FineItem('pillCoinSpin', 'b', 'حركة العملة', 'home', 'المحفظة', 'topBar'),
  FineItem('pillCoinsBg', 'c', 'لون خلفية المحفظة', 'home', 'المحفظة', 'topBar'),
  FineItem('pillCoinsFull', 'p', 'كثافة خلفية المحفظة', 'home', 'المحفظة', 'topBar', def: 1, min: 0, max: 1, step: 0.01),
  FineItem('pillCoinsRound', 'n', 'استدارة المحفظة', 'home', 'المحفظة', 'topBar', def: 20, min: 0, max: 30, step: 1),
  FineItem('pillCoinsPadX', 'n', 'المسافة يمين الرصيد ويساره', 'home', 'المحفظة', 'topBar', def: 10, min: 2, max: 24, step: 1),
  FineItem('pillCoinsPadY', 'n', 'المسافة أعلى الرصيد وأسفله', 'home', 'المحفظة', 'topBar', def: 4, min: 0, max: 14, step: 1),
  FineItem('pillCoinsLine', 'n', 'سماكة إطار المحفظة', 'home', 'المحفظة', 'topBar', def: 1.2, min: 0, max: 5, step: 0.1),
  FineItem('pillCoinsLineInk', 'c', 'لون إطار المحفظة', 'home', 'المحفظة', 'topBar'),
  FineItem('pillCoinsGlow', 'n', 'وهج المحفظة', 'home', 'المحفظة', 'topBar', def: 10, min: 0, max: 30, step: 1),
  FineItem('pillCoinsDepth', 'n', 'بروز المحفظة (ثلاثي الأبعاد)', 'home', 'المحفظة', 'topBar', def: 0, min: 0, max: 8, step: 0.5),
  FineItem('profName', 'n', 'حجم الاسم في «حسابي»', 'profile', 'الاسم والمعرّف', 'profileHeader', def: 16.5, min: 10, max: 34, step: 0.5),
  FineItem('visName', 'n', 'حجم الاسم في ملف الآخرين', 'profile', 'الاسم والمعرّف', 'profileHeader', def: 19, min: 10, max: 34, step: 0.5),
  FineItem('profNameColor', 'c', 'لون الاسم', 'profile', 'الاسم والمعرّف', 'profileHeader'),
  FineItem('profId', 'n', 'حجم المعرّف (ID) في «حسابي»', 'profile', 'الاسم والمعرّف', 'profileHeader', def: 14.2, min: 8, max: 28, step: 0.1),
  FineItem('visId', 'n', 'حجم المعرّف (ID) في ملف الآخرين', 'profile', 'الاسم والمعرّف', 'profileHeader', def: 11.5, min: 8, max: 28, step: 0.1),
  FineItem('profTierShow', 'b', 'إظهار شارة المستوى والإشراف', 'profile', 'الاسم والمعرّف', 'profileHeader'),
  FineItem('profTier', 'p', 'حجم شارة المستوى', 'profile', 'الاسم والمعرّف', 'profileHeader', def: 1, min: 0.6, max: 1.8, step: 0.01),
  FineItem('profWallet', 'p', 'حجم المحفظة', 'profile', 'الاسم والمعرّف', 'profileHeader', def: 1, min: 0.6, max: 1.8, step: 0.01),
  FineItem('profBio', 'p', 'حجم النبذة', 'profile', 'الاسم والمعرّف', 'profileHeader', def: 1, min: 0.6, max: 1.8, step: 0.01),
  FineItem('profBioColor', 'c', 'لون النبذة', 'profile', 'الاسم والمعرّف', 'profileHeader'),
  FineItem('profGender', 'n', 'حجم رمز الجنس', 'profile', 'الرموز الصغيرة', 'profileHeader', def: 16, min: 8, max: 32, step: 1),
  FineItem('profFlagShow', 'b', 'إظهار علم الدولة بجانب الاسم', 'profile', 'الرموز الصغيرة', 'profileHeader'),
  FineItem('profFlag', 'n', 'حجم علم الدولة', 'profile', 'الرموز الصغيرة', 'profileHeader', def: 14, min: 8, max: 32, step: 1),
  FineItem('profPen', 'n', 'حجم قلم تعديل الاسم', 'profile', 'الرموز الصغيرة', 'profileHeader', def: 15, min: 8, max: 32, step: 1),
  FineItem('profEdit', 'n', 'حجم قلم الصورة والغلاف', 'profile', 'الرموز الصغيرة', 'profileHeader', def: 12, min: 8, max: 28, step: 1),
  FineItem('profEditPad', 'n', 'حجم دائرة القلم (المسافة الداخلية)', 'profile', 'الرموز الصغيرة', 'profileHeader', def: 5, min: 2, max: 16, step: 1),
  FineItem('profMenu', 'n', 'حجم النقاط الثلاث', 'profile', 'الرموز الصغيرة', 'profileHeader', def: 19, min: 12, max: 34, step: 1),
  FineItem('profStatsWidth', 'p', 'عرض المستطيل', 'profile', 'مستطيل المتابعين', 'profileHeader', def: 0.94, min: 0.4, max: 1, step: 0.01),
  FineItem('profStatsHeight', 'n', 'ارتفاع الخانات (المسافة الداخلية)', 'profile', 'مستطيل المتابعين', 'profileHeader', def: 8, min: 0, max: 34, step: 1),
  FineItem('profStatsPad', 'n', 'المسافة بين الإطار والخانات', 'profile', 'مستطيل المتابعين', 'profileHeader', def: 6, min: 0, max: 20, step: 1),
  FineItem('profStatsRadius', 'n', 'استدارة المستطيل', 'profile', 'مستطيل المتابعين', 'profileHeader', def: 16, min: 0, max: 40, step: 1),
  FineItem('profStatsBorder', 'n', 'سماكة الإطار', 'profile', 'مستطيل المتابعين', 'profileHeader', def: 1.6, min: 0, max: 6, step: 0.1),
  FineItem('profStatsBorderColor', 'c', 'لون الإطار', 'profile', 'مستطيل المتابعين', 'profileHeader'),
  FineItem('profStatsColor', 'c', 'لون المستطيل', 'profile', 'مستطيل المتابعين', 'profileHeader'),
  FineItem('profCellRadius', 'n', 'استدارة الخانات', 'profile', 'مستطيل المتابعين', 'profileHeader', def: 12, min: 0, max: 30, step: 1),
  FineItem('profCellGap', 'n', 'المسافة بين الخانات', 'profile', 'مستطيل المتابعين', 'profileHeader', def: 2, min: 0, max: 12, step: 1),
  FineItem('profCellColor', 'c', 'لون الخانات', 'profile', 'مستطيل المتابعين', 'profileHeader'),
  FineItem('profCount', 'p', 'حجم الأرقام', 'profile', 'مستطيل المتابعين', 'profileHeader', def: 1, min: 0.6, max: 1.8, step: 0.01),
  FineItem('profCountColor', 'c', 'لون الأرقام', 'profile', 'مستطيل المتابعين', 'profileHeader'),
  FineItem('profLabel', 'p', 'حجم الأسماء تحت الأرقام', 'profile', 'مستطيل المتابعين', 'profileHeader', def: 1, min: 0.6, max: 1.8, step: 0.01),
  FineItem('profLabelColor', 'c', 'لون الأسماء تحت الأرقام', 'profile', 'مستطيل المتابعين', 'profileHeader'),
  FineItem('profCountIconShow', 'b', 'إظهار الرموز بجانب الأسماء', 'profile', 'مستطيل المتابعين', 'profileHeader'),
  FineItem('profCountIcon', 'n', 'حجم الرموز', 'profile', 'مستطيل المتابعين', 'profileHeader', def: 14, min: 8, max: 30, step: 1),
  FineItem('profCoverRound', 'n', 'استدارة أسفل الغلاف', 'profile', 'الغلاف', 'profileHeader', def: 28, min: 0, max: 60, step: 1),
  FineItem('profCoverLine', 'b', 'الخط الذهبي أسفل الغلاف', 'profile', 'الغلاف', 'profileHeader'),
  FineItem('profRing', 'n', 'سماكة الحلقة حول الصورة', 'profile', 'الغلاف', 'profileHeader', def: 2.6, min: 0, max: 8, step: 0.1),
  FineItem('tileRadius', 'n', 'استدارة المربع', 'profile', 'مربعات الخيارات بالتفصيل', 'profileTiles', def: 20, min: 0, max: 50, step: 1),
  FineItem('tilePad', 'n', 'المسافة داخل المربع', 'profile', 'مربعات الخيارات بالتفصيل', 'profileTiles', def: 8, min: 2, max: 24, step: 1),
  FineItem('tileGap', 'n', 'المسافة بين المربعات', 'profile', 'مربعات الخيارات بالتفصيل', 'profileTiles', def: 8, min: 0, max: 24, step: 1),
  FineItem('tileIcon', 'n', 'حجم الرمز', 'profile', 'مربعات الخيارات بالتفصيل', 'profileTiles', def: 20, min: 12, max: 48, step: 1),
  FineItem('tileIconPad', 'n', 'المسافة حول الرمز', 'profile', 'مربعات الخيارات بالتفصيل', 'profileTiles', def: 8, min: 0, max: 20, step: 1),
  FineItem('tileTitle', 'p', 'حجم الاسم', 'profile', 'مربعات الخيارات بالتفصيل', 'profileTiles', def: 1, min: 0.6, max: 1.8, step: 0.01),
  FineItem('tileCount', 'p', 'حجم العدد', 'profile', 'مربعات الخيارات بالتفصيل', 'profileTiles', def: 1, min: 0.6, max: 1.8, step: 0.01),
  FineItem('tileColor', 'c', 'لون المربع', 'profile', 'مربعات الخيارات بالتفصيل', 'profileTiles'),
  FineItem('tileInk', 'c', 'لون الاسم والعدد', 'profile', 'مربعات الخيارات بالتفصيل', 'profileTiles'),
  FineItem('tileIconColor', 'c', 'لون الرمز', 'profile', 'مربعات الخيارات بالتفصيل', 'profileTiles'),
  FineItem('rowBox', 'n', 'حجم مربع الرمز', 'profile', 'قوائم الخيارات (صفوف)', 'profileTiles', def: 36, min: 20, max: 64, step: 1),
  FineItem('rowIcon', 'n', 'حجم الرمز', 'profile', 'قوائم الخيارات (صفوف)', 'profileTiles', def: 20, min: 12, max: 48, step: 1),
  FineItem('rowRadius', 'n', 'استدارة مربع الرمز', 'profile', 'قوائم الخيارات (صفوف)', 'profileTiles', def: 10, min: 0, max: 32, step: 1),
  FineItem('rowPad', 'n', 'ارتفاع الصف (المسافة الداخلية)', 'profile', 'قوائم الخيارات (صفوف)', 'profileTiles', def: 12, min: 2, max: 30, step: 1),
  FineItem('rowTitle', 'p', 'حجم العنوان', 'profile', 'قوائم الخيارات (صفوف)', 'profileTiles', def: 1, min: 0.6, max: 1.8, step: 0.01),
  FineItem('rowSub', 'p', 'حجم الشرح تحته', 'profile', 'قوائم الخيارات (صفوف)', 'profileTiles', def: 1, min: 0.6, max: 1.8, step: 0.01),
  FineItem('rowTitleColor', 'c', 'لون العنوان', 'profile', 'قوائم الخيارات (صفوف)', 'profileTiles'),
  FineItem('rowSubColor', 'c', 'لون الشرح', 'profile', 'قوائم الخيارات (صفوف)', 'profileTiles'),
  FineItem('rowIconColor', 'c', 'لون الرمز', 'profile', 'قوائم الخيارات (صفوف)', 'profileTiles'),
  FineItem('rowArrow', 'b', 'إظهار السهم', 'profile', 'قوائم الخيارات (صفوف)', 'profileTiles'),
  FineItem('chatPhoto', 'n', 'حجم الصورة', 'chats', 'قائمة المحادثات', 'chats', def: 56, min: 32, max: 96, step: 1),
  FineItem('chatPhotoRadius', 'n', 'استدارة صورة الإعلان', 'chats', 'قائمة المحادثات', 'chats', def: 12, min: 0, max: 22, step: 1),
  FineItem('chatRowPad', 'n', 'ارتفاع الصف (المسافة الداخلية)', 'chats', 'قائمة المحادثات', 'chats', def: 12, min: 2, max: 28, step: 1),
  FineItem('chatName', 'p', 'حجم الاسم', 'chats', 'قائمة المحادثات', 'chats', def: 1, min: 0.6, max: 1.8, step: 0.01),
  FineItem('chatNameColor', 'c', 'لون الاسم', 'chats', 'قائمة المحادثات', 'chats'),
  FineItem('chatLast', 'p', 'حجم آخر رسالة', 'chats', 'قائمة المحادثات', 'chats', def: 1, min: 0.6, max: 1.8, step: 0.01),
  FineItem('chatTime', 'p', 'حجم الوقت', 'chats', 'قائمة المحادثات', 'chats', def: 1, min: 0.6, max: 1.8, step: 0.01),
  FineItem('chatSubShow', 'b', 'إظهار اسم الإعلان وصورته', 'chats', 'قائمة المحادثات', 'chats'),
  FineItem('chatRoleShow', 'b', 'إظهار الرمز على الصورة', 'chats', 'قائمة المحادثات', 'chats'),
  FineItem('chatUnread', 'c', 'لون عدد غير المقروء', 'chats', 'قائمة المحادثات', 'chats'),
  FineItem('chatDivider', 'b', 'خط فاصل بين المحادثات', 'chats', 'قائمة المحادثات', 'chats'),
  FineItem('bubbleMine', 'c', 'لون رسائلي', 'chats', 'فقاعات الرسائل', 'thread'),
  FineItem('bubbleMineInk', 'c', 'لون الكتابة في رسائلي', 'chats', 'فقاعات الرسائل', 'thread'),
  FineItem('bubbleOther', 'c', 'لون رسائل الطرف الآخر', 'chats', 'فقاعات الرسائل', 'thread'),
  FineItem('bubbleOtherInk', 'c', 'لون الكتابة في رسائله', 'chats', 'فقاعات الرسائل', 'thread'),
  FineItem('bubbleText', 'p', 'حجم الكتابة', 'chats', 'فقاعات الرسائل', 'thread', def: 1, min: 0.6, max: 1.8, step: 0.01),
  FineItem('bubbleEmoji', 'n', 'حجم الوجه التعبيري المرسل وحده', 'chats', 'فقاعات الرسائل', 'thread', def: 38, min: 16, max: 72, step: 1),
  FineItem('bubbleRadius', 'n', 'استدارة الفقاعة', 'chats', 'فقاعات الرسائل', 'thread', def: 16, min: 0, max: 34, step: 1),
  FineItem('bubbleWidth', 'p', 'أقصى عرض للفقاعة', 'chats', 'فقاعات الرسائل', 'thread', def: 0.78, min: 0.5, max: 0.96, step: 0.01),
  FineItem('bubblePad', 'n', 'المسافة داخل الفقاعة', 'chats', 'فقاعات الرسائل', 'thread', def: 12, min: 4, max: 26, step: 1),
  FineItem('bubbleGap', 'n', 'المسافة بين الرسائل', 'chats', 'فقاعات الرسائل', 'thread', def: 4, min: 0, max: 16, step: 1),
  FineItem('bubbleTime', 'p', 'حجم الوقت', 'chats', 'فقاعات الرسائل', 'thread', def: 1, min: 0.6, max: 1.8, step: 0.01),
  FineItem('bubbleTick', 'n', 'حجم علامة القراءة', 'chats', 'فقاعات الرسائل', 'thread', def: 15, min: 8, max: 28, step: 1),
  FineItem('bubbleSeen', 'c', 'لون علامة «قُرئت»', 'chats', 'فقاعات الرسائل', 'thread'),
  FineItem('chatIcon', 'n', 'حجم رموز الأزرار', 'chats', 'خانة الكتابة والوجوه', 'thread', def: 24, min: 14, max: 40, step: 1),
  FineItem('emojiSize', 'n', 'حجم الوجوه في اللوحة', 'chats', 'خانة الكتابة والوجوه', 'thread', def: 28, min: 18, max: 48, step: 1),
  FineItem('emojiHeight', 'n', 'ارتفاع لوحة الوجوه', 'chats', 'خانة الكتابة والوجوه', 'thread', def: 230, min: 120, max: 400, step: 5),
  FineItem('bellOpacity', 'p', 'كثافة الخلفية (الأقل أشف)', 'bell', 'النافذة', 'bell', def: 0.82, min: 0.3, max: 1, step: 0.01),
  FineItem('bellBlur', 'n', 'ضبابية ما خلفها', 'bell', 'النافذة', 'bell', def: 18, min: 0, max: 40, step: 1),
  FineItem('bellDim', 'p', 'تعتيم الشاشة خلفها', 'bell', 'النافذة', 'bell', def: 0.22, min: 0, max: 0.8, step: 0.01),
  FineItem('bellWidth', 'p', 'عرض النافذة', 'bell', 'النافذة', 'bell', def: 0.94, min: 0.6, max: 1, step: 0.01),
  FineItem('bellHeight', 'p', 'أقصى ارتفاع من الشاشة', 'bell', 'النافذة', 'bell', def: 0.62, min: 0.25, max: 0.9, step: 0.01),
  FineItem('bellRadius', 'n', 'استدارة الحواف', 'bell', 'النافذة', 'bell', def: 24, min: 0, max: 44, step: 1),
  FineItem('bellColor', 'c', 'لون النافذة', 'bell', 'النافذة', 'bell'),
  FineItem('bellBorder', 'c', 'لون الإطار', 'bell', 'النافذة', 'bell'),
  FineItem('bellBorderWidth', 'n', 'سماكة الإطار', 'bell', 'النافذة', 'bell', def: 1.2, min: 0, max: 5, step: 0.1),
  FineItem('bellRows', 'n', 'عدد الإشعارات المعروضة', 'bell', 'الإشعارات داخلها', 'bell', def: 12, min: 3, max: 50, step: 1),
  FineItem('bellRowPad', 'n', 'ارتفاع الإشعار (المسافة الداخلية)', 'bell', 'الإشعارات داخلها', 'bell', def: 10, min: 2, max: 26, step: 1),
  FineItem('bellIcon', 'n', 'حجم الرمز', 'bell', 'الإشعارات داخلها', 'bell', def: 20, min: 12, max: 40, step: 1),
  FineItem('bellTitle', 'p', 'حجم العنوان', 'bell', 'الإشعارات داخلها', 'bell', def: 1, min: 0.6, max: 1.8, step: 0.01),
  FineItem('bellBody', 'p', 'حجم النص', 'bell', 'الإشعارات داخلها', 'bell', def: 1, min: 0.6, max: 1.8, step: 0.01),
  FineItem('bellLines', 'n', 'أقصى أسطر النص', 'bell', 'الإشعارات داخلها', 'bell', def: 2, min: 1, max: 6, step: 1),
  FineItem('bellTimeShow', 'b', 'إظهار الوقت', 'bell', 'الإشعارات داخلها', 'bell'),
  FineItem('bellDotShow', 'b', 'نقطة على الجديد', 'bell', 'الإشعارات داخلها', 'bell'),
  FineItem('bellDivider', 'b', 'خط فاصل بين الإشعارات', 'bell', 'الإشعارات داخلها', 'bell'),
  FineItem('detTitle', 'n', 'حجم عنوان الإعلان', 'details', 'العنوان والسعر', 'details', def: 21, min: 12, max: 36, step: 0.5),
  FineItem('detTitleColor', 'c', 'لون عنوان الإعلان', 'details', 'العنوان والسعر', 'details'),
  FineItem('detFont', 's', 'نوع خط عنوان الإعلان', 'details', 'العنوان والسعر', 'details', options: 'app:خط التطبيق|Tajawal:تجوال|Almarai:المراعي|IBMPlexSansArabic:آي بي إم بلكس العربي|Amiri:أميري|Lalezar:لاله‌زار'),
  FineItem('detWeight', 's', 'سماكة خط عنوان الإعلان', 'details', 'العنوان والسعر', 'details', options: 'auto:تلقائي|w4:عادي|w5:متوسط|w7:عريض|w8:عريض جداً|w9:أسود'),
  FineItem('detPad', 'n', 'الهامش الجانبي للصفحة', 'details', 'العنوان والسعر', 'details', def: 16, min: 4, max: 32, step: 1),
  FineItem('refShape', 's', 'شكل علامة التحديث', 'refresh', 'الشكل والحركة', 'refresh', options: 'globe:كرة أرضية تدور|ring:دائرة تدور|dots:نقاط قافزة|bars:أعمدة متموجة|orbit:كواكب تدور|ripple:موجات تتسع|petals:بتلات مضيئة|hourglass:ساعة رملية تنقلب|infinity:مسار لا نهائي|squares:مربعات متبادلة|gavel:مطرقة المزاد|car:سيارة|moto:دباب توصيل|cart:سلة تسوق|coin:عملة تنقلب|star:نجمة|heart:قلب ينبض|bell:جرس|rocket:صاروخ|store:متجر|coffee:دلة وفنجان|moon:هلال ونجوم|balloon:منطاد|gift:هدية تنفتح|palm:نخلة|rainbow:قوس قزح'),
  FineItem('refTone', 's', 'نمط الرسم', 'refresh', 'الشكل والحركة', 'refresh', options: 'color:رسومات ملونة|theme:رمز بلون واحد'),
  FineItem('refMotion', 's', 'الحركة', 'refresh', 'الشكل والحركة', 'refresh', options: 'auto:الحركة المناسبة للشكل|spin:دوران|swing:تأرجح|bounce:قفز|pulse:نبض|flip:انقلاب|slide:ذهاب وعودة|none:بلا حركة إضافية'),
  FineItem('refSpeed', 'p', 'سرعة الحركة', 'refresh', 'الشكل والحركة', 'refresh', def: 1, min: 0.25, max: 4, step: 0.05),
  FineItem('refSize', 'n', 'الحجم', 'refresh', 'الشكل والحركة', 'refresh', def: 46, min: 16, max: 240, step: 1),
  FineItem('refEnter', 's', 'طريقة الظهور', 'refresh', 'الشكل والحركة', 'refresh', options: 'slide:تنزلق من الحافة|zoom:تكبر من الوسط|fade:تظهر بهدوء'),
  FineItem('refMin', 'n', 'أقل مدة ظهور (ثانية)', 'refresh', 'الشكل والحركة', 'refresh', def: 0.6, min: 0, max: 5, step: 0.1),
  FineItem('refY', 's', 'المكان عمودياً', 'refresh', 'المكان في الشاشة', 'refresh', options: 'top:أعلى الشاشة|middle:وسط الشاشة|bottom:أسفل الشاشة'),
  FineItem('refX', 's', 'المكان أفقياً', 'refresh', 'المكان في الشاشة', 'refresh', options: 'center:الوسط|right:اليمين|left:اليسار'),
  FineItem('refGap', 'n', 'البعد عن الحافة', 'refresh', 'المكان في الشاشة', 'refresh', def: 14, min: 0, max: 300, step: 1),
  FineItem('refInk', 'c', 'لون بديل للجزء الرئيسي', 'refresh', 'الألوان والخلفية', 'refresh'),
  FineItem('refInk2', 'c', 'اللون الثاني لنمط اللون الواحد', 'refresh', 'الألوان والخلفية', 'refresh'),
  FineItem('refBack', 's', 'الخلفية', 'refresh', 'الألوان والخلفية', 'refresh', options: 'circle:دائرة|box:مربع مستدير|none:بلا خلفية'),
  FineItem('refBackColor', 'c', 'لون الخلفية', 'refresh', 'الألوان والخلفية', 'refresh'),
  FineItem('refBackOpacity', 'p', 'شفافية الخلفية', 'refresh', 'الألوان والخلفية', 'refresh', def: 1, min: 0, max: 1, step: 0.01),
  FineItem('refPad', 'n', 'المسافة حول الشكل', 'refresh', 'الألوان والخلفية', 'refresh', def: 5, min: 0, max: 40, step: 1),
  FineItem('refShadow', 'n', 'قوة الظل', 'refresh', 'الألوان والخلفية', 'refresh', def: 8, min: 0, max: 30, step: 1),
  FineItem('refLabel', 'b', 'كتابة «جارٍ التحديث» تحت الشكل', 'refresh', 'الألوان والخلفية', 'refresh', on: false),
  FineItem('mapSearchShow', 'b', 'إظهار خانة البحث', 'map', 'أعلى الخريطة', 'map'),
  FineItem('mapNearShow', 'b', 'إظهار شريط «القريبة مني»', 'map', 'أعلى الخريطة', 'map'),
  FineItem('mapCircleShow', 'b', 'دائرة نطاق القرب', 'map', 'أعلى الخريطة', 'map'),
  FineItem('mapTopSide', 'n', 'بُعد الشريطين عن الجانبين', 'map', 'أعلى الخريطة: شريط البحث', 'map', def: 12, min: 0, max: 60, step: 1),
  FineItem('mapTopGap', 'n', 'المسافة بين الشريطين', 'map', 'أعلى الخريطة: شريط البحث', 'map', def: 8, min: 0, max: 30, step: 1),
  FineItem('mapFieldHeight', 'n', 'ارتفاع خانة البحث (المسافة الداخلية)', 'map', 'أعلى الخريطة: شريط البحث', 'map', def: 6, min: 0, max: 26, step: 1),
  FineItem('mapFieldRadius', 'n', 'استدارة خانة البحث', 'map', 'أعلى الخريطة: شريط البحث', 'map', def: 12, min: 0, max: 40, step: 1),
  FineItem('mapFieldText', 'p', 'حجم الكتابة', 'map', 'أعلى الخريطة: شريط البحث', 'map', def: 0.92, min: 0.6, max: 1.8, step: 0.01),
  FineItem('mapFieldFont', 's', 'نوع خط خانة البحث', 'map', 'أعلى الخريطة: شريط البحث', 'map', options: 'app:خط التطبيق|Tajawal:تجوال|Almarai:المراعي|IBMPlexSansArabic:آي بي إم بلكس العربي|Amiri:أميري|Lalezar:لاله‌زار'),
  FineItem('mapFieldWeight', 's', 'سماكة خط خانة البحث', 'map', 'أعلى الخريطة: شريط البحث', 'map', options: 'auto:تلقائي|w4:عادي|w5:متوسط|w7:عريض|w8:عريض جداً|w9:أسود'),
  FineItem('mapFieldIcon', 'n', 'حجم رمز البحث', 'map', 'أعلى الخريطة: شريط البحث', 'map', def: 20, min: 12, max: 40, step: 1),
  FineItem('mapFieldShadow', 'n', 'قوة ظل الخانة', 'map', 'أعلى الخريطة: شريط البحث', 'map', def: 3, min: 0, max: 16, step: 1),
  FineItem('mapFieldColor', 'c', 'لون الخانة', 'map', 'أعلى الخريطة: شريط البحث', 'map'),
  FineItem('mapFieldInk', 'c', 'لون الكتابة', 'map', 'أعلى الخريطة: شريط البحث', 'map'),
  FineItem('mapFieldIconColor', 'c', 'لون رمز البحث', 'map', 'أعلى الخريطة: شريط البحث', 'map'),
  FineItem('mapNearHeight', 'n', 'ارتفاع الزر', 'map', 'أعلى الخريطة: شريط القريبة مني', 'map', def: 38, min: 26, max: 70, step: 1),
  FineItem('mapNearText', 'n', 'حجم الكتابة', 'map', 'أعلى الخريطة: شريط القريبة مني', 'map', def: 13.5, min: 9, max: 24, step: 0.5),
  FineItem('mapNearFont', 's', 'نوع خط الشريط', 'map', 'أعلى الخريطة: شريط القريبة مني', 'map', options: 'app:خط التطبيق|Tajawal:تجوال|Almarai:المراعي|IBMPlexSansArabic:آي بي إم بلكس العربي|Amiri:أميري|Lalezar:لاله‌زار'),
  FineItem('mapNearWeight', 's', 'سماكة خط الشريط', 'map', 'أعلى الخريطة: شريط القريبة مني', 'map', options: 'auto:تلقائي|w4:عادي|w5:متوسط|w7:عريض|w8:عريض جداً|w9:أسود'),
  FineItem('mapNearIconShow', 'b', 'إظهار رمز الموقع', 'map', 'أعلى الخريطة: شريط القريبة مني', 'map'),
  FineItem('mapNearIcon', 'n', 'حجم الرمز', 'map', 'أعلى الخريطة: شريط القريبة مني', 'map', def: 16, min: 10, max: 32, step: 1),
  FineItem('mapNearPad', 'n', 'المسافة يمين الكتابة ويسارها', 'map', 'أعلى الخريطة: شريط القريبة مني', 'map', def: 12, min: 2, max: 36, step: 1),
  FineItem('mapNearRadius', 'n', 'استدارة الزر', 'map', 'أعلى الخريطة: شريط القريبة مني', 'map', def: 10, min: 0, max: 35, step: 1),
  FineItem('mapNearGap', 'n', 'المسافة بين الأزرار', 'map', 'أعلى الخريطة: شريط القريبة مني', 'map', def: 6, min: 0, max: 24, step: 1),
  FineItem('mapNearLine', 'n', 'سماكة إطار الزر', 'map', 'أعلى الخريطة: شريط القريبة مني', 'map', def: 1, min: 0, max: 5, step: 0.1),
  FineItem('mapNearBg', 'c', 'لون الزر', 'map', 'أعلى الخريطة: شريط القريبة مني', 'map'),
  FineItem('mapNearInk', 'c', 'لون الكتابة', 'map', 'أعلى الخريطة: شريط القريبة مني', 'map'),
  FineItem('mapNearPickBg', 'c', 'لون الزر المختار', 'map', 'أعلى الخريطة: شريط القريبة مني', 'map'),
  FineItem('mapNearPickInk', 'c', 'لون كتابة المختار', 'map', 'أعلى الخريطة: شريط القريبة مني', 'map'),
  FineItem('mapPin', 'n', 'حجم صورة المنتج', 'map', 'صور المنتجات على الخريطة', 'map', def: 52, min: 36, max: 88, step: 1),
  FineItem('mapPinRadius', 'n', 'استدارة الصورة', 'map', 'صور المنتجات على الخريطة', 'map', def: 14, min: 0, max: 44, step: 1),
  FineItem('mapPinBorder', 'n', 'سماكة إطار الصورة', 'map', 'صور المنتجات على الخريطة', 'map', def: 3, min: 0, max: 6, step: 0.5),
  FineItem('mapPinInk', 'c', 'لون إطار الصورة', 'map', 'صور المنتجات على الخريطة', 'map'),
  FineItem('mapPriceShow', 'b', 'إظهار السعر تحت الصورة', 'map', 'صور المنتجات على الخريطة', 'map'),
  FineItem('mapPriceText', 'n', 'حجم خط السعر', 'map', 'صور المنتجات على الخريطة', 'map', def: 11, min: 9, max: 18, step: 0.5),
  FineItem('mapPriceBg', 'c', 'لون خلفية السعر', 'map', 'صور المنتجات على الخريطة', 'map'),
  FineItem('mapPriceInk', 'c', 'لون كتابة السعر', 'map', 'صور المنتجات على الخريطة', 'map'),
  FineItem('mapGroup', 'b', 'تجميع الصور المتراكبة', 'map', 'صور المنتجات على الخريطة', 'map'),
  FineItem('mapGroupBg', 'c', 'لون عدد المجموعة', 'map', 'صور المنتجات على الخريطة', 'map'),
  FineItem('mapCardsShow', 'b', 'إظهار بطاقات الإعلانات أسفل الخريطة', 'map', 'البطاقات أسفل الخريطة', 'map'),
  FineItem('mapCardPhoto', 'n', 'حجم صورة البطاقة', 'map', 'البطاقات أسفل الخريطة', 'map', def: 92, min: 72, max: 140, step: 1),
  FineItem('mapCardWidth', 'p', 'عرض البطاقة من الشاشة', 'map', 'البطاقات أسفل الخريطة', 'map', def: 0.9, min: 0.5, max: 1, step: 0.01),
  FineItem('mapCardText', 'p', 'حجم كتابة البطاقة', 'map', 'البطاقات أسفل الخريطة', 'map', def: 1, min: 0.7, max: 1.6, step: 0.01),
  FineItem('mapCardRadius', 'n', 'استدارة البطاقة', 'map', 'البطاقات أسفل الخريطة', 'map', def: 16, min: 0, max: 40, step: 1),
  FineItem('mapCardLift', 'n', 'بُعد البطاقات عن أسفل الشاشة', 'map', 'البطاقات أسفل الخريطة', 'map', def: 30, min: 30, max: 160, step: 1),
  FineItem('mapBtn', 'n', 'حجم الزر', 'map', 'أزرار فوق الخرائط (كل خرائط التطبيق)', 'map', def: 48, min: 34, max: 80, step: 1),
  FineItem('mapBtnIcon', 'n', 'حجم رمز الزر', 'map', 'أزرار فوق الخرائط (كل خرائط التطبيق)', 'map', def: 24, min: 14, max: 44, step: 1),
  FineItem('mapBtnBg', 'c', 'لون الزر', 'map', 'أزرار فوق الخرائط (كل خرائط التطبيق)', 'map'),
  FineItem('mapBtnInk', 'c', 'لون رمز الزر', 'map', 'أزرار فوق الخرائط (كل خرائط التطبيق)', 'map'),
  FineItem('mapBtnRadius', 'n', 'استدارة الزر (40 = دائري)', 'map', 'أزرار فوق الخرائط (كل خرائط التطبيق)', 'map', def: 40, min: 0, max: 40, step: 1),
  FineItem('mapBtnGap', 'n', 'المسافة بين الأزرار', 'map', 'أزرار فوق الخرائط (كل خرائط التطبيق)', 'map', def: 8, min: 0, max: 32, step: 1),
  FineItem('mapBtnShadow', 'n', 'قوة ظل الزر', 'map', 'أزرار فوق الخرائط (كل خرائط التطبيق)', 'map', def: 4, min: 0, max: 16, step: 1),
  FineItem('mapBtnClear', 'p', 'وضوح خلفية الزر', 'map', 'أزرار فوق الخرائط (كل خرائط التطبيق)', 'map', def: 1, min: 0.1, max: 1, step: 0.01),
  FineItem('mapBtnLine', 'n', 'سماكة إطار الزر', 'map', 'أزرار فوق الخرائط (كل خرائط التطبيق)', 'map', def: 0, min: 0, max: 5, step: 0.5),
  FineItem('mapBtnLineInk', 'c', 'لون إطار الزر', 'map', 'أزرار فوق الخرائط (كل خرائط التطبيق)', 'map'),
  FineItem('mapBtnSide', 's', 'جهة الأزرار', 'map', 'أزرار فوق الخرائط (كل خرائط التطبيق)', 'map', options: 'end:يسار الشاشة|start:يمين الشاشة'),
  FineItem('mapBtnLay', 's', 'صف الأزرار', 'map', 'أزرار فوق الخرائط (كل خرائط التطبيق)', 'map', options: 'column:فوق بعضها|row:بجانب بعضها'),
  FineItem('mapTint', 's', 'لون الخريطة', 'map', 'ألوان الخريطة نفسها', 'map', options: 'none:كما هي|soft:هادئة|gray:رمادية|dark:داكنة|warm:دافئة'),
  FineItem('mapPlaceHeight', 'n', 'ارتفاع الخانة (المسافة الداخلية)', 'map', 'بحث الأماكن في خرائط المشاوير', 'ride', def: 14, min: 2, max: 28, step: 1),
  FineItem('mapPlaceText', 'n', 'حجم الكتابة', 'map', 'بحث الأماكن في خرائط المشاوير', 'ride', def: 16, min: 10, max: 24, step: 0.5),
  FineItem('mapPlaceIcon', 'n', 'حجم الرمز', 'map', 'بحث الأماكن في خرائط المشاوير', 'ride', def: 24, min: 14, max: 40, step: 1),
  FineItem('mapPlaceRadius', 'n', 'استدارة الخانة والنتائج', 'map', 'بحث الأماكن في خرائط المشاوير', 'ride', def: 16, min: 0, max: 36, step: 1),
  FineItem('mapPlaceShadow', 'n', 'قوة ظل الخانة', 'map', 'بحث الأماكن في خرائط المشاوير', 'ride', def: 6, min: 0, max: 16, step: 1),
  FineItem('mapPlaceBg', 'c', 'لون الخانة والنتائج', 'map', 'بحث الأماكن في خرائط المشاوير', 'ride'),
  FineItem('mapPlaceInk', 'c', 'لون الكتابة والرمز', 'map', 'بحث الأماكن في خرائط المشاوير', 'ride'),
  FineItem('detGap', 'n', 'المسافة بين الأقسام', 'details', 'العنوان والسعر', 'details', def: 14, min: 4, max: 36, step: 1),
  FineItem('detPrice', 'n', 'حجم السعر', 'details', 'العنوان والسعر', 'details', def: 20, min: 12, max: 44, step: 0.5),
  FineItem('detPriceInk', 'c', 'لون السعر', 'details', 'العنوان والسعر', 'details'),
  FineItem('detPriceBg', 'c', 'خلفية السعر', 'details', 'العنوان والسعر', 'details'),
  FineItem('detPhoto', 'n', 'ارتفاع الصورة', 'details', 'الصور', 'details', def: 280, min: 140, max: 560, step: 5),
  FineItem('detThumbShow', 'b', 'إظهار شريط الصور المصغرة', 'details', 'الصور', 'details'),
  FineItem('detThumb', 'n', 'حجم الصورة المصغرة', 'details', 'الصور', 'details', def: 56, min: 34, max: 130, step: 1),
  FineItem('detThumbRadius', 'n', 'استدارة الصورة المصغرة', 'details', 'الصور', 'details', def: 12, min: 0, max: 40, step: 1),
  FineItem('detCardRadius', 'n', 'استدارة المستطيلات', 'details', 'صاحب الإعلان والموقع', 'details', def: 20, min: 0, max: 40, step: 1),
  FineItem('detRowPad', 'n', 'ارتفاع السطر (المسافة الداخلية)', 'details', 'صاحب الإعلان والموقع', 'details', def: 10, min: 2, max: 30, step: 1),
  FineItem('detAvatar', 'n', 'حجم صورة صاحب الإعلان (نصف القطر)', 'details', 'صاحب الإعلان والموقع', 'details', def: 22, min: 12, max: 48, step: 1),
  FineItem('detRowText', 'p', 'حجم الكتابة', 'details', 'صاحب الإعلان والموقع', 'details', def: 1, min: 0.7, max: 1.8, step: 0.01),
  FineItem('detRowIcon', 'n', 'حجم الرموز', 'details', 'صاحب الإعلان والموقع', 'details', def: 26, min: 14, max: 48, step: 1),
  FineItem('detHead', 'n', 'حجم عناوين الأقسام', 'details', 'الوصف والمواصفات', 'details', def: 17, min: 11, max: 32, step: 0.5),
  FineItem('detHeadInk', 'c', 'لون عناوين الأقسام', 'details', 'الوصف والمواصفات', 'details'),
  FineItem('detDesc', 'n', 'حجم نص الوصف', 'details', 'الوصف والمواصفات', 'details', def: 15, min: 10, max: 28, step: 0.5),
  FineItem('detDescLine', 'p', 'المسافة بين أسطر الوصف', 'details', 'الوصف والمواصفات', 'details', def: 1.6, min: 1, max: 2.6, step: 0.05),
  FineItem('detDescInk', 'c', 'لون نص الوصف', 'details', 'الوصف والمواصفات', 'details'),
  FineItem('detDescFont', 's', 'نوع خط الوصف', 'details', 'الوصف والمواصفات', 'details', options: 'app:خط التطبيق|Tajawal:تجوال|Almarai:المراعي|IBMPlexSansArabic:آي بي إم بلكس العربي|Amiri:أميري|Lalezar:لاله‌زار'),
  FineItem('detDescWeight', 's', 'سماكة خط الوصف', 'details', 'الوصف والمواصفات', 'details', options: 'auto:تلقائي|w4:عادي|w5:متوسط|w7:عريض|w8:عريض جداً|w9:أسود'),
  FineItem('detFact', 'n', 'حجم كتابة المواصفات', 'details', 'الوصف والمواصفات', 'details', def: 14, min: 9, max: 24, step: 0.5),
  FineItem('detBarHeight', 'n', 'ارتفاع الأزرار', 'details', 'الأزرار أسفل الصفحة', 'details', def: 0, min: 0, max: 84, step: 1),
  FineItem('detBarText', 'n', 'حجم كتابة الزر', 'details', 'الأزرار أسفل الصفحة', 'details', def: 0, min: 0, max: 26, step: 0.5),
  FineItem('detBarPad', 'n', 'الهامش حول الأزرار', 'details', 'الأزرار أسفل الصفحة', 'details', def: 16, min: 2, max: 40, step: 1),
  FineItem('detBarBg', 'c', 'لون الشريط خلف الأزرار', 'details', 'الأزرار أسفل الصفحة', 'details'),
  FineItem('rideWhereH', 'n', 'ارتفاع سطر «من» و«إلى»', 'rides', 'شاشة طلب السيارة', 'ride', def: 48, min: 40, max: 80, step: 1),
  FineItem('rideWhereRadius', 'n', 'استدارة بطاقة «من» و«إلى»', 'rides', 'شاشة طلب السيارة', 'ride', def: 18, min: 0, max: 40, step: 1),
  FineItem('rideWhereBg', 'c', 'لون بطاقة «من» و«إلى»', 'rides', 'شاشة طلب السيارة', 'ride'),
  FineItem('rideHeadIcon', 'n', 'حجم مربع رمز الخدمة', 'rides', 'شاشة طلب السيارة', 'ride', def: 42, min: 28, max: 72, step: 1),
  FineItem('rideCardRadius', 'n', 'استدارة بطاقة السيارة', 'rides', 'شاشة طلب السيارة', 'ride', def: 18, min: 0, max: 36, step: 1),
  FineItem('rideCardPad', 'n', 'المسافة داخل بطاقة السيارة', 'rides', 'شاشة طلب السيارة', 'ride', def: 10, min: 4, max: 24, step: 1),
  FineItem('rideCardGap', 'n', 'المسافة بين بطاقات السيارات', 'rides', 'شاشة طلب السيارة', 'ride', def: 10, min: 2, max: 28, step: 1),
  FineItem('rideCardPrice', 'p', 'حجم السعر في بطاقة السيارة', 'rides', 'شاشة طلب السيارة', 'ride', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('rideCardOnline', 'b', 'إظهار عدد السائقين المتاحين', 'rides', 'شاشة طلب السيارة', 'ride'),
  FineItem('rideQuickPad', 'n', 'ارتفاع مربعات الموعد والملاحظة والدفع', 'rides', 'شاشة طلب السيارة', 'ride', def: 8, min: 2, max: 24, step: 1),
  FineItem('rideQuickBg', 'c', 'لون مربعات الموعد والملاحظة والدفع', 'rides', 'شاشة طلب السيارة', 'ride'),
  FineItem('rideTotalText', 'p', 'حجم مبلغ السعر التقديري', 'rides', 'شاشة طلب السيارة', 'ride', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('rideTotalInk', 'c', 'لون مبلغ السعر التقديري', 'rides', 'شاشة طلب السيارة', 'ride'),
  FineItem('routeWidth', 'n', 'سماكة خط المسار', 'rides', 'الخريطة ولوحها السفلي', 'track', def: 5, min: 2, max: 14, step: 0.5),
  FineItem('routeColor', 'c', 'لون خط المسار', 'rides', 'الخريطة ولوحها السفلي', 'track'),
  FineItem('routeLine', 'n', 'سماكة حد المسار', 'rides', 'الخريطة ولوحها السفلي', 'track', def: 2, min: 0, max: 6, step: 0.5),
  FineItem('routeLineInk', 'c', 'لون حد المسار', 'rides', 'الخريطة ولوحها السفلي', 'track'),
  FineItem('routePoint', 'n', 'حجم نقطتي الانطلاق والوصول', 'rides', 'الخريطة ولوحها السفلي', 'track', def: 28, min: 16, max: 52, step: 1),
  FineItem('panelRadius', 'n', 'استدارة أعلى اللوح السفلي', 'rides', 'الخريطة ولوحها السفلي', 'track', def: 24, min: 0, max: 44, step: 1),
  FineItem('panelPad', 'n', 'المسافة يمين اللوح ويساره', 'rides', 'الخريطة ولوحها السفلي', 'track', def: 16, min: 6, max: 32, step: 1),
  FineItem('panelGrip', 'b', 'إظهار مقبض السحب أعلى اللوح', 'rides', 'الخريطة ولوحها السفلي', 'track'),
  FineItem('trackOpen', 'n', 'ارتفاع اللوح عند الفتح (من الشاشة ٪)', 'rides', 'شاشة التتبع', 'track', def: 44, min: 24, max: 70, step: 1),
  FineItem('trackGap', 'n', 'المسافة بين أجزاء اللوح', 'rides', 'شاشة التتبع', 'track', def: 12, min: 2, max: 32, step: 1),
  FineItem('trackCar', 'n', 'حجم علامة السيارة على الخريطة', 'rides', 'شاشة التتبع', 'track', def: 50, min: 30, max: 90, step: 1),
  FineItem('trackCarBg', 'c', 'لون علامة السيارة', 'rides', 'شاشة التتبع', 'track'),
  FineItem('trackCarInk', 'c', 'لون رمز السيارة وإطارها', 'rides', 'شاشة التتبع', 'track'),
  FineItem('trackHeadBg', 'c', 'لون شريط الحالة أعلى الخريطة', 'rides', 'شاشة التتبع', 'track'),
  FineItem('trackHeadText', 'p', 'حجم كتابة شريط الحالة', 'rides', 'شاشة التتبع', 'track', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('trackStep', 'n', 'سماكة خط مراحل الطلب', 'rides', 'شاشة التتبع', 'track', def: 4, min: 2, max: 16, step: 1),
  FineItem('trackStepOn', 'c', 'لون المراحل المكتملة', 'rides', 'شاشة التتبع', 'track'),
  FineItem('trackFace', 'n', 'حجم صورة الكابتن', 'rides', 'شاشة التتبع', 'track', def: 28, min: 16, max: 56, step: 1),
  FineItem('trackName', 'p', 'حجم اسم الكابتن', 'rides', 'شاشة التتبع', 'track', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('trackRate', 'b', 'إظهار تقييم الكابتن', 'rides', 'شاشة التتبع', 'track'),
  FineItem('trackSms', 'b', 'إظهار زر «رسالة» بجانب «اتصال»', 'rides', 'شاشة التتبع', 'track'),
  FineItem('trackPlate', 'p', 'حجم لوحة المركبة في التتبع', 'rides', 'شاشة التتبع', 'track', def: 0.6, min: 0.4, max: 1, step: 0.01),
  FineItem('trackCode', 'n', 'حجم أرقام رمز التسليم', 'rides', 'شاشة التتبع', 'track', def: 28, min: 18, max: 48, step: 1),
  FineItem('trackCodePick', 'c', 'لون رمز الاستلام أو الركوب', 'rides', 'شاشة التتبع', 'track'),
  FineItem('trackCodeDrop', 'c', 'لون رمز التسليم أو الوصول', 'rides', 'شاشة التتبع', 'track'),
  FineItem('trackPrice', 'p', 'حجم السعر في ملخص الرحلة', 'rides', 'شاشة التتبع', 'track', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('jobRing', 'n', 'حجم عداد مهلة القبول', 'rides', 'شاشة طلبات السائق والمندوب', 'driverJob', def: 64, min: 48, max: 120, step: 1),
  FineItem('jobFace', 'n', 'حجم رمز الخدمة في الطلب الوارد', 'rides', 'شاشة طلبات السائق والمندوب', 'driverJob', def: 24, min: 16, max: 48, step: 1),
  FineItem('jobTitle', 'p', 'حجم عنوان بطاقة الرحلة', 'rides', 'شاشة طلبات السائق والمندوب', 'driverJob', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('jobPad', 'n', 'المسافة داخل بطاقة الرحلة', 'rides', 'شاشة طلبات السائق والمندوب', 'driverJob', def: 12, min: 4, max: 28, step: 1),
  FineItem('jobCall', 'n', 'حجم رمز الاتصال في بطاقة الرحلة', 'rides', 'شاشة طلبات السائق والمندوب', 'driverJob', def: 20, min: 14, max: 36, step: 1),
  FineItem('ordPhoto', 'n', 'حجم صورة الطلب', 'orders', 'بطاقة الطلب', 'orders', def: 56, min: 32, max: 120, step: 1),
  FineItem('ordPhotoRadius', 'n', 'استدارة صورة الطلب', 'orders', 'بطاقة الطلب', 'orders', def: 12, min: 0, max: 60, step: 1),
  FineItem('ordPad', 'n', 'المسافة داخل البطاقة', 'orders', 'بطاقة الطلب', 'orders', def: 12, min: 4, max: 28, step: 1),
  FineItem('ordGap', 'n', 'المسافة بين البطاقات', 'orders', 'بطاقة الطلب', 'orders', def: 12, min: 0, max: 32, step: 1),
  FineItem('ordTitle', 'p', 'حجم عنوان الطلب', 'orders', 'بطاقة الطلب', 'orders', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('ordOpen', 'c', 'لون حالة الطلب المفتوح', 'orders', 'بطاقة الطلب', 'orders'),
  FineItem('ordDone', 'c', 'لون حالة الطلب المنتهي', 'orders', 'بطاقة الطلب', 'orders'),
  FineItem('ordPrice', 'p', 'حجم المبلغ', 'orders', 'بطاقة الطلب', 'orders', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('ordPriceInk', 'c', 'لون المبلغ', 'orders', 'بطاقة الطلب', 'orders'),
  FineItem('stPhoto', 'n', 'حجم صورة الصنف', 'orders', 'أصناف المتجر في الإدارة', 'storeItems', def: 64, min: 36, max: 130, step: 1),
  FineItem('stPhotoRadius', 'n', 'استدارة صورة الصنف', 'orders', 'أصناف المتجر في الإدارة', 'storeItems', def: 12, min: 0, max: 65, step: 1),
  FineItem('stPad', 'n', 'المسافة داخل بطاقة الصنف', 'orders', 'أصناف المتجر في الإدارة', 'storeItems', def: 10, min: 4, max: 28, step: 1),
  FineItem('stGap', 'n', 'المسافة بين الأصناف', 'orders', 'أصناف المتجر في الإدارة', 'storeItems', def: 10, min: 0, max: 32, step: 1),
  FineItem('stTitle', 'p', 'حجم اسم الصنف', 'orders', 'أصناف المتجر في الإدارة', 'storeItems', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('stPrice', 'p', 'حجم سعر الصنف', 'orders', 'أصناف المتجر في الإدارة', 'storeItems', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('stPriceInk', 'c', 'لون سعر الصنف', 'orders', 'أصناف المتجر في الإدارة', 'storeItems'),
  FineItem('stSection', 'b', 'إظهار قسم الصنف', 'orders', 'أصناف المتجر في الإدارة', 'storeItems'),
  FineItem('stSale', 'b', 'إظهار الخصم', 'orders', 'أصناف المتجر في الإدارة', 'storeItems'),
  FineItem('stStock', 'b', 'إظهار الكمية المتبقية', 'orders', 'أصناف المتجر في الإدارة', 'storeItems'),
  FineItem('stExtras', 'b', 'إظهار عدد الإضافات', 'orders', 'أصناف المتجر في الإدارة', 'storeItems'),
  FineItem('cmFace', 'n', 'حجم صورة صاحب التعليق', 'market', 'التعليقات', 'comments', def: 17, min: 12, max: 36, step: 1),
  FineItem('cmReplyFace', 'n', 'حجم صورة صاحب الرد', 'market', 'التعليقات', 'comments', def: 14, min: 10, max: 32, step: 1),
  FineItem('cmIndent', 'n', 'بعد الرد عن الحافة', 'market', 'التعليقات', 'comments', def: 44, min: 0, max: 80, step: 2),
  FineItem('cmGap', 'n', 'المسافة بين التعليقات', 'market', 'التعليقات', 'comments', def: 10, min: 2, max: 32, step: 1),
  FineItem('cmRadius', 'n', 'استدارة فقاعة التعليق', 'market', 'التعليقات', 'comments', def: 16, min: 0, max: 32, step: 1),
  FineItem('cmPad', 'n', 'المسافة داخل الفقاعة', 'market', 'التعليقات', 'comments', def: 12, min: 4, max: 28, step: 1),
  FineItem('cmText', 'p', 'حجم نص التعليق', 'market', 'التعليقات', 'comments', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('cmName', 'p', 'حجم اسم صاحب التعليق', 'market', 'التعليقات', 'comments', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('cmBg', 'c', 'لون فقاعة التعليق', 'market', 'التعليقات', 'comments'),
  FineItem('cmSellerBg', 'c', 'لون فقاعة البائع', 'market', 'التعليقات', 'comments'),
  FineItem('cmTime', 'b', 'إظهار وقت التعليق', 'market', 'التعليقات', 'comments'),
  FineItem('cmFieldRadius', 'n', 'استدارة خانة كتابة التعليق', 'market', 'التعليقات', 'comments', def: 22, min: 0, max: 32, step: 1),
  FineItem('aucPhoto', 'n', 'حجم صورة المزاد في القائمة', 'market', 'المزادات', 'auctions', def: 96, min: 56, max: 180, step: 2),
  FineItem('aucPhotoRadius', 'n', 'استدارة الصورة', 'market', 'المزادات', 'auctions', def: 12, min: 0, max: 60, step: 1),
  FineItem('aucPad', 'n', 'المسافة داخل بطاقة المزاد', 'market', 'المزادات', 'auctions', def: 12, min: 4, max: 28, step: 1),
  FineItem('aucGap', 'n', 'المسافة بين المزادات', 'market', 'المزادات', 'auctions', def: 12, min: 0, max: 32, step: 1),
  FineItem('aucPrice', 'p', 'حجم السعر', 'market', 'المزادات', 'auctions', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('aucPriceInk', 'c', 'لون السعر', 'market', 'المزادات', 'auctions'),
  FineItem('aucTimer', 'b', 'إظهار الوقت المتبقي في القائمة', 'market', 'المزادات', 'auctions'),
  FineItem('aucCount', 'b', 'إظهار عدد المزايدات', 'market', 'المزادات', 'auctions'),
  FineItem('aucTop', 'b', 'إظهار أعلى مزايد في القائمة', 'market', 'المزادات', 'auctions'),
  FineItem('aucCover', 'n', 'ارتفاع الصورة في صفحة المزاد', 'market', 'المزادات', 'auctions', def: 200, min: 120, max: 420, step: 4),
  FineItem('aucFigure', 'p', 'حجم السعر والوقت في صفحة المزاد', 'market', 'المزادات', 'auctions', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('aucBtn', 'c', 'لون زر «زايد الآن»', 'market', 'المزادات', 'auctions'),
  FineItem('aucFace', 'n', 'حجم صورة المزايد في السجل', 'market', 'المزادات', 'auctions', def: 20, min: 12, max: 40, step: 1),
  FineItem('wkLogo', 'n', 'حجم شعار الجهة', 'market', 'الوظائف', 'jobs', def: 48, min: 28, max: 96, step: 1),
  FineItem('wkLogoRadius', 'n', 'استدارة الشعار', 'market', 'الوظائف', 'jobs', def: 12, min: 0, max: 48, step: 1),
  FineItem('wkPad', 'n', 'المسافة داخل بطاقة الوظيفة', 'market', 'الوظائف', 'jobs', def: 12, min: 4, max: 28, step: 1),
  FineItem('wkTitle', 'p', 'حجم المسمى الوظيفي', 'market', 'الوظائف', 'jobs', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('wkPay', 'p', 'حجم الراتب', 'market', 'الوظائف', 'jobs', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('wkPayInk', 'c', 'لون الراتب', 'market', 'الوظائف', 'jobs'),
  FineItem('wkType', 'b', 'إظهار نوع الدوام', 'market', 'الوظائف', 'jobs'),
  FineItem('wkCity', 'b', 'إظهار المدينة', 'market', 'الوظائف', 'jobs'),
  FineItem('wkExp', 'b', 'إظهار الخبرة', 'market', 'الوظائف', 'jobs'),
  FineItem('wkAgo', 'b', 'إظهار وقت النشر', 'market', 'الوظائف', 'jobs'),
  FineItem('lgLogo', 'n', 'حجم شعار التطبيق أعلى الشاشة', 'login', 'أحجام شاشة الدخول', 'login', def: 0, min: 0, max: 160, step: 2),
  FineItem('lgLogoRadius', 'n', 'استدارة الشعار', 'login', 'أحجام شاشة الدخول', 'login', def: 20, min: 0, max: 80, step: 1),
  FineItem('lgName', 'n', 'حجم اسم التطبيق', 'login', 'أحجام شاشة الدخول', 'login', def: 32, min: 16, max: 60, step: 1),
  FineItem('lgNameInk', 'c', 'لون اسم التطبيق', 'login', 'أحجام شاشة الدخول', 'login'),
  FineItem('lgTag', 'p', 'حجم الجملة تحت الاسم', 'login', 'أحجام شاشة الدخول', 'login', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('lgCard', 'n', 'عرض بطاقة الدخول', 'login', 'أحجام شاشة الدخول', 'login', def: 360, min: 280, max: 440, step: 4),
  FineItem('lgCardRadius', 'n', 'استدارة بطاقة الدخول', 'login', 'أحجام شاشة الدخول', 'login', def: 24, min: 0, max: 48, step: 1),
  FineItem('lgCardPad', 'n', 'المسافة داخل البطاقة', 'login', 'أحجام شاشة الدخول', 'login', def: 16, min: 8, max: 32, step: 1),
  FineItem('lgCardLine', 'n', 'سماكة إطار البطاقة', 'login', 'أحجام شاشة الدخول', 'login', def: 1.6, min: 0, max: 6, step: 0.1),
  FineItem('lgHead', 'p', 'حجم عنوان البطاقة', 'login', 'أحجام شاشة الدخول', 'login', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('lgTabH', 'n', 'ارتفاع زري «تسجيل الدخول» و«مستخدم جديد»', 'login', 'أحجام شاشة الدخول', 'login', def: 44, min: 36, max: 72, step: 1),
  FineItem('lgQuick', 'n', 'حجم الأزرار الدائرية أسفل الشاشة', 'login', 'أحجام شاشة الدخول', 'login', def: 52, min: 36, max: 88, step: 1),
  FineItem('lgQuickIcon', 'n', 'حجم رمز الأزرار الدائرية', 'login', 'أحجام شاشة الدخول', 'login', def: 26, min: 14, max: 52, step: 1),
  FineItem('lgQuickText', 'p', 'حجم كتابة الأزرار الدائرية', 'login', 'أحجام شاشة الدخول', 'login', def: 1, min: 0.6, max: 2, step: 0.01),
  FineItem('lgQuickBg', 'c', 'لون الأزرار الدائرية', 'login', 'أحجام شاشة الدخول', 'login'),
  FineItem('lgOtpFace', 'n', 'حجم الرمز أعلى شاشة كود التأكيد', 'login', 'أحجام شاشة الدخول', 'login', def: 36, min: 0, max: 72, step: 1),
  FineItem('lgOtp', 'n', 'حجم أرقام كود التأكيد', 'login', 'أحجام شاشة الدخول', 'login', def: 28, min: 18, max: 48, step: 1),
];

const List<FinePage> finePages = [
  FinePage('home', 'الرئيسية', 'home'),
  FinePage('auctions', 'المزادات', 'auctions'),
  FinePage('add', 'إضافة إعلان', 'add'),
  FinePage('details', 'صفحة الإعلان', 'details'),
  FinePage('map', 'خريطة الإعلانات', 'map'),
  FinePage('chats', 'الرسائل', 'chats'),
  FinePage('thread', 'داخل المحادثة', 'thread'),
  FinePage('notices', 'الإشعارات', 'notices'),
  FinePage('profile', 'حسابي', 'profile'),
  FinePage('person', 'ملف مستخدم آخر', 'app'),
  FinePage('jobs', 'الوظائف', 'jobs'),
  FinePage('cv', 'السيرة الذاتية والمرشحون', 'app'),
  FinePage('rides', 'طلب المشاوير', 'app'),
  FinePage('track', 'تتبع الطلب', 'app'),
  FinePage('parcel', 'بيانات الطرد', 'app'),
  FinePage('requests', 'الطلبات', 'requests'),
  FinePage('business', 'حساب الأعمال', 'app'),
  FinePage('board', 'شاشة طلبات المتجر', 'app'),
  FinePage('store', 'متجر الزينة والعملات', 'app'),
  FinePage('support', 'الدعم الفني', 'support'),
  FinePage('comments', 'التعليقات والتفاعل', 'details'),
  FinePage('auth', 'رمز التحقق وكلمة المرور', 'app'),
  FinePage('kyc', 'توثيق الهوية', 'app'),
  FinePage('staff', 'لوحة الإشراف', 'app'),
  FinePage('settings', 'بقية الصفحات', 'app'),
];

final Map<String, FineItem> _byKey = {for (final i in fineItems) i.key: i};

/// ما غيّرته الإدارة فقط: المفتاح ← رقم أو لون أو إظهار.
class FineLook {
  static Map<String, Object> current = const {};

  /// ما يختاره الثيم الحالي لنفسه (نمط الشريطين)، ويسبق اختيار الاستوديو.
  static Map<String, String> theme = const {};

  /// الثيم المختار يلبس الشريطين وزر الوسط ألوانه، فلا تختلط بألوان الأقسام.
  static bool get themed => theme.isNotEmpty;

  static Map<String, Object> parse(Object? raw) => {
        if (raw is Map)
          for (final e in raw.entries)
            if (e.value is num)
              '${e.key}': (e.value as num).toDouble()
            else if (e.value is bool)
              '${e.key}': e.value as bool
            else if (_color(e.value) case final Color c)
              '${e.key}': c
            else if (e.value is String)
              '${e.key}': e.value as String,
      };

  static Color? _color(Object? v) {
    if (v is! String || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(v)) return null;
    return Color(0xFF000000 | int.parse(v.substring(1), radix: 16));
  }
}

/// رقم أو نسبة، داخل حدود الخانة دائماً.
double fine(String key) {
  final item = _byKey[key]!;
  final v = FineLook.current[key];
  return v is double ? v.clamp(item.min, item.max) : item.def;
}

/// اللون المختار، أو null ليبقى لون الثيم.
Color? fineColor(String key) {
  assert(_byKey[key]?.type == 'c', key);
  final v = FineLook.current[key];
  return v is Color ? v : null;
}

/// الاختيار الحالي؛ والأول هو الأساسي.
String fineText(String key) {
  final item = _byKey[key]!;
  final v = FineLook.theme[key] ?? FineLook.current[key];
  return v is String && '|${item.options}'.contains('|$v:') ? v : item.options.split(':').first;
}

extension FineTint on BuildContext {
  /// لون فوق أرضية الثيم: في الوضع الفاتح فقط، حتى لا تفسد القراءة في الداكن.
  Color? tint(String key) => Theme.of(this).brightness == Brightness.dark ? null : fineColor(key);
}

bool fineOn(String key) {
  final item = _byKey[key]!;
  final v = FineLook.current[key];
  return v is bool ? v : item.on;
}

const _weights = {'w4': FontWeight.w400, 'w5': FontWeight.w500, 'w7': FontWeight.w700, 'w8': FontWeight.w800, 'w9': FontWeight.w900};

extension FineStyle on TextStyle {
  /// نوع الخط وسماكته من خانتي `[key]Font` و`[key]Weight`؛ «خط التطبيق» و«تلقائي» يبقيان الأسلوب كما هو.
  TextStyle fineFont(String key) {
    final family = fineText('${key}Font');
    return copyWith(fontFamily: family == 'app' ? null : family, fontWeight: _weights[fineText('${key}Weight')]);
  }

  /// الأسلوب نفسه مكبّراً بنسبة الخانة [size]، وباللون [color] إن وُجد.
  TextStyle fine(String size, [Color? color]) => copyWith(fontSize: (fontSize ?? 14) * fineValue(size), color: color);
}

double fineValue(String key) => fine(key);

/// يكبّر كتابة جزء صغير ورموزه معاً بنسبة الخانة [size].
class FineZoom extends StatelessWidget {
  final String size;
  /// نسبة مستقلة للرموز إن وُجدت.
  final String? icons;
  final Widget child;
  const FineZoom(this.size, {super.key, this.icons, required this.child});

  @override
  Widget build(BuildContext context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(MediaQuery.textScalerOf(context).scale(1) * fine(size))),
        child: _PageIcons(photo: PageLook.photoScale(context), scale: PageLook.iconScale(context) * fine(icons ?? size), child: child),
      );
}

/// يضبط شاشة كاملة: حجم كتابتها ورموزها، ولون خلفيتها وبطاقاتها (الألوان في الوضع الفاتح).
class PageLook extends StatelessWidget {
  final String id;
  final Widget child;
  const PageLook({super.key, required this.id, required this.child});

  /// نسبة الصور والصور الشخصية في هذه الشاشة.
  static double photoScale(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_PageIcons>()?.photo ?? 1;

  static double iconScale(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_PageIcons>()?.scale ?? 1;

  @override
  Widget build(BuildContext context) {
    final v = FineLook.current;
    double scale(String k, [double min = 0.7, double max = 1.6]) => switch (v['pg_${id}_$k']) { final double d => d.clamp(min, max), _ => 1 };
    Color? tint(String k) => switch (v['pg_${id}_$k']) { final Color c => c, _ => null };
    final text = scale('text');
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final bg = light ? tint('bg') : null;
    final card = light ? tint('card') : null;
    final radius = scale('radius', 0, 2.5);
    final button = scale('button');
    final field = scale('field', 0.5, 2);
    final gap = scale('gap', 0, 3);
    final photo = scale('photo', 0.6, 1.6);
    final ink = light ? tint('ink') : null;
    final font = switch (v['pg_${id}_font']) { final String f when f != 'app' => f, _ => null };
    final shaped = gap != 1 || ink != null || font != null || radius != 1 || button != 1 || field != 1;
    final shape = shaped ? _text(_shape(theme, radius, button, field, gap), font, ink) : theme;
    // الشجرة ثابتة مهما تغيرت القيم، فلا يضيع ما كُتب في الشاشة عند وصول تعديل من الإدارة.
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: text == 1 ? null : TextScaler.linear(MediaQuery.textScalerOf(context).scale(1) * text)),
      child: Theme(
        data: bg == null && card == null && !shaped
            ? theme
            : shape.copyWith(
                scaffoldBackgroundColor: bg,
                cardTheme: card == null ? null : shape.cardTheme.copyWith(color: card),
                extensions: [...theme.extensions.values.where((e) => e is! HarajPalette), context.palette.copyWith(surface: bg, card: card, ink: ink)],
              ),
        child: _PageIcons(scale: scale('icons'), photo: photo, child: child),
      ),
    );
  }
}

/// استدارة البطاقات والخانات والأزرار، وارتفاع الأزرار والخانات، بنسبة من شكل الثيم.
ThemeData _shape(ThemeData t, double radius, double button, double field, double gap) {
  if (radius == 1 && button == 1 && field == 1 && gap == 1) return t;
  T? round<T extends ShapeBorder>(T? s) => s is RoundedRectangleBorder ? s.copyWith(borderRadius: s.borderRadius * radius) as T : s;
  ButtonStyle? fit(ButtonStyle? b) {
    if (b == null) return null;
    final min = b.minimumSize?.resolve(const {});
    final shape = b.shape;
    return b.copyWith(
      minimumSize: min == null || button == 1 ? null : WidgetStatePropertyAll(Size(min.width, min.height * button)),
      shape: shape == null || radius == 1 ? null : WidgetStateProperty.resolveWith((s) => round(shape.resolve(s))),
    );
  }

  InputBorder? line(InputBorder? b) => b is OutlineInputBorder ? b.copyWith(borderRadius: b.borderRadius * radius) : b;
  final i = t.inputDecorationTheme;
  final pad = i.contentPadding?.resolve(TextDirection.rtl);
  return t.copyWith(
    cardTheme: t.cardTheme.copyWith(shape: round(t.cardTheme.shape), margin: t.cardTheme.margin == null ? null : t.cardTheme.margin! * gap),
    filledButtonTheme: FilledButtonThemeData(style: fit(t.filledButtonTheme.style)),
    elevatedButtonTheme: ElevatedButtonThemeData(style: fit(t.elevatedButtonTheme.style)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: fit(t.outlinedButtonTheme.style)),
    inputDecorationTheme: i.copyWith(
      border: line(i.border),
      enabledBorder: line(i.enabledBorder),
      focusedBorder: line(i.focusedBorder),
      errorBorder: line(i.errorBorder),
      contentPadding: pad == null ? null : EdgeInsets.fromLTRB(pad.left, pad.top * field, pad.right, pad.bottom * field),
    ),
  );
}

/// خط الشاشة ولون كتابتها فوق ثيم التطبيق.
ThemeData _text(ThemeData t, String? font, Color? ink) => font == null && ink == null
    ? t
    : t.copyWith(
        textTheme: t.textTheme.apply(fontFamily: font, bodyColor: ink, displayColor: ink),
        colorScheme: ink == null ? null : t.colorScheme.copyWith(onSurface: ink),
      );

class _PageIcons extends InheritedWidget {
  final double scale;
  final double photo;
  const _PageIcons({required this.scale, this.photo = 1, required super.child});

  @override
  bool updateShouldNotify(_PageIcons old) => old.scale != scale || old.photo != photo;
}
