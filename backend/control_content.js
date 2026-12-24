'use strict';
// محتوى تنشئه الإدارة من الصفر: خانات إضافية في نموذج الإعلان، ومربعات بوجهات تختارها.
// يُحفظ في store.control.content ويمر بسجل التغييرات والتراجع مثل بقية التحكم.
const crypto = require('crypto');

const isObj = (v) => Boolean(v) && typeof v === 'object' && !Array.isArray(v);
const clean = (v, max) => (typeof v === 'string' ? v.replace(/[\u0000-\u001f\u007f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max) : '');

const FIELD_TYPES = { text: 'نص', number: 'رقم', choice: 'اختيار من قائمة', bool: 'نعم أو لا' };
const FIELDS_MAX = 40;
const TILES_MAX = 24;
const TILE_PLACES = { home: 'الصفحة الرئيسية', profile: 'صفحة حسابي' };
const TILE_TARGETS = { screen: 'شاشة في التطبيق', category: 'قسم من السوق', listing: 'إعلان محدد', url: 'رابط موقع' };
// المعرّفات نفسها في openAppScreen بتطبيق المستخدمين.
const TILE_SCREENS = {
  home: 'الرئيسية',
  auctions: 'المزادات',
  chats: 'الرسائل',
  add_listing: 'إضافة إعلان',
  jobs: 'الوظائف',
  rides: 'المشاوير',
  coins: 'شحن العملات',
  store: 'متجر الزينة',
  notifications: 'الإشعارات',
  support: 'الدعم الفني',
  profile: 'حسابي',
  my_listings: 'إعلاناتي',
  purchases: 'طلبات الشراء',
  shipping: 'طلبات السيارة',
  business: 'حساب الأعمال',
  kyc: 'توثيق الهوية',
};

/** المعرّف: الموجود يبقى كما هو، والجديد يولّده الخادم. مجهول يعني عنصراً حُذف أثناء التعديل. */
function idOf(raw, known, prefix, fail) {
  const id = clean(raw, 40);
  if (!id) return prefix + crypto.randomBytes(5).toString('hex');
  // النسخ المحفوظة في السجل والجدولة قد تعيد عنصراً محذوفاً، فيُقبل شكل معرّفاتنا.
  if (!known.has(id) && !new RegExp(`^${prefix}[a-f0-9]{10}$`).test(id)) throw fail('معرّف العنصر غير صحيح.');
  return id;
}

function checkFields(v, { current, categories, fail }) {
  if (!Array.isArray(v) || v.length > FIELDS_MAX) throw fail(`الحد الأقصى ${FIELDS_MAX} خانة.`);
  const known = new Map(current.map((x) => [x.id, x]));
  const seen = new Set();
  const labels = new Set();
  return v.map((x) => {
    if (!isObj(x)) throw fail('خانة غير صحيحة.');
    const label = clean(x.label, 41);
    if (label.length < 2 || label.length > 40) throw fail('اسم الخانة من حرفين إلى 40 حرفاً.');
    if (labels.has(label)) throw fail(`الخانة «${label}» مكررة.`);
    labels.add(label);
    if (!Object.prototype.hasOwnProperty.call(FIELD_TYPES, x.type)) throw fail(`اختر نوع الخانة «${label}».`);
    const id = idOf(x.id, known, 'f', fail);
    if (seen.has(id)) throw fail(`الخانة «${label}» مكررة.`);
    seen.add(id);
    // قيم الإعلانات المحفوظة من النوع القديم.
    if (known.has(id) && known.get(id).type !== x.type) throw fail(`لا يمكن تغيير نوع «${label}». أضف خانة جديدة بدلها.`);
    const options = [...new Set((Array.isArray(x.options) ? x.options : []).map((o) => clean(o, 41)).filter(Boolean))];
    if (x.type === 'choice' && (options.length < 2 || options.length > 60)) throw fail(`اكتب من خيارين إلى 60 خياراً للخانة «${label}».`);
    if (options.some((o) => o.length > 40)) throw fail(`خيارات «${label}» حتى 40 حرفاً لكل خيار.`);
    const cats = [...new Set((Array.isArray(x.categories) ? x.categories : []).map(String))];
    const was = known.get(id);
    // قسم حُذف بعد إنشاء الخانة لا يمنع حفظ غيرها.
    const bad = cats.find((c) => !categories.has(c) && !(was && was.categories.includes(c)));
    if (bad) throw fail(`قسم غير موجود في الخانة «${label}».`);
    return {
      id,
      label,
      type: x.type,
      hint: clean(x.hint, 80),
      unit: x.type === 'number' ? clean(x.unit, 12) : '',
      options: x.type === 'choice' ? options : [],
      required: x.required === true && x.type !== 'bool',
      active: x.active !== false,
      categories: cats,
    };
  });
}

function checkTiles(v, { current, categories, fail }) {
  if (!Array.isArray(v) || v.length > TILES_MAX) throw fail(`الحد الأقصى ${TILES_MAX} مربعاً.`);
  const known = new Map(current.map((x) => [x.id, x]));
  const seen = new Set();
  return v.map((x) => {
    if (!isObj(x)) throw fail('مربع غير صحيح.');
    const label = clean(x.label, 25);
    if (label.length < 2 || label.length > 24) throw fail('اسم المربع من حرفين إلى 24 حرفاً.');
    const id = idOf(x.id, known, 't', fail);
    if (seen.has(id)) throw fail(`المربع «${label}» مكرر.`);
    seen.add(id);
    if (!Object.prototype.hasOwnProperty.call(TILE_PLACES, x.place)) throw fail(`اختر مكان المربع «${label}».`);
    const target = String(x.target || '');
    const value = clean(x.value, 300);
    const was = known.get(id);
    const ok = {
      screen: () => Object.prototype.hasOwnProperty.call(TILE_SCREENS, value),
      category: () => categories.has(value) || Boolean(was && was.target === 'category' && was.value === value),
      listing: () => /^[A-Za-z0-9_-]{3,64}$/.test(value),
      url: () => /^https:\/\/[^\s]+$/.test(value),
    };
    if (!Object.prototype.hasOwnProperty.call(ok, target) || !ok[target]()) throw fail(`اختر وجهة صحيحة للمربع «${label}».`);
    const imageUrl = clean(x.imageUrl, 300);
    if (imageUrl && !/^https:\/\/[^\s]+$/.test(imageUrl)) throw fail(`صورة المربع «${label}» غير صحيحة.`);
    return { id, label, place: x.place, target, value, imageUrl, active: x.active !== false };
  });
}

// رموز الأقسام: المعرّفات نفسها في categoryIcons بتطبيق المستخدمين و_icons بتطبيق الإدارة.
const ICONS = ['chair', 'apartment', 'car', 'phone', 'gavel', 'label', 'home', 'pets', 'sports', 'computer', 'tools', 'fashion', 'baby', 'game', 'camera', 'gift', 'food', 'shawarma', 'pizza', 'pastry', 'dessert', 'juice', 'cart', 'store', 'business', 'jobs', 'rides', 'parcel', 'truck'];
const CATEGORIES_MAX = 40;
const SECTIONS_MAX = 12;
const SECTION_KINDS = { market: 'إعلانات (أقسام السوق)', services: 'خدمات السيارات والتوصيل', jobs: 'وظائف' };
const SECTION_SERVICES = { ride: 'مشوار', parcel: 'توصيل طرد', transport: 'نقل عفش وبضائع', flatbed: 'إيجار سطحة' };
const SECTION_JOBS = { offer: 'وظائف شاغرة', seeker: 'باحثون عن عمل' };

// أشكال زر الوسط نفسها في خانة navBallStyle. فارغ = الشكل العام من الاستوديو.
const BUTTON_STYLES = { sphere: 'كرة مجسّمة', glass: 'زجاجي لامع', flat: 'دائرة بسيطة', ring: 'حلقة ملونة' };
const PUBLISH_MODES = { choose: 'نافذة يختار منها القسم', direct: 'نموذج الإعلان مباشرة' };
const PUBLISH_VIDEO = { required: 'إجباري', optional: 'اختياري', off: 'بلا فيديو' };
const PUBLISH_PHOTOS = 10;
const PUBLISH_TEXTS = { title: 40, formTitle: 40, nameLabel: 30, priceLabel: 30 };
/** خيارات النشر في قسم إعلانات. ما لم يُذكر يتبع الإعدادات العامة. */
function checkPublish(x, label, fail) {
  const p = isObj(x) ? x : {};
  const out = { mode: p.mode === 'direct' ? 'direct' : 'choose', auction: p.auction !== false, condition: p.condition !== false, minPhotos: null, video: '' };
  for (const [k, max] of Object.entries(PUBLISH_TEXTS)) {
    out[k] = clean(p[k], max + 1);
    if (out[k].length > max) throw fail(`نصوص النشر في «${label}» حتى ${max} حرفاً.`);
  }
  if (p.minPhotos !== undefined && p.minPhotos !== null && p.minPhotos !== '') {
    if (!Number.isInteger(p.minPhotos) || p.minPhotos < 0 || p.minPhotos > PUBLISH_PHOTOS) throw fail(`أقل عدد صور في «${label}» من 0 إلى ${PUBLISH_PHOTOS}.`);
    out.minPhotos = p.minPhotos;
  }
  if (p.video) {
    if (!Object.prototype.hasOwnProperty.call(PUBLISH_VIDEO, p.video)) throw fail(`خيار الفيديو في «${label}» غير صحيح.`);
    out.video = p.video;
  }
  return out;
}

const NEW_SUBS_MAX = 20;
/**
 * أقسام سوق جديدة تُنشأ من نموذج القسم الرئيسي نفسه: [newItems] بمعرّف مؤقت `new:`، ويعود كل عنصر بمعرّفه الدائم.
 * لا تُحفظ هنا، بل مع حفظ القسم الرئيسي أو لا شيء.
 */
function newSubSections(items, categories, fail) {
  const added = [];
  const names = new Set(categories.map((c) => c.name));
  const list = !Array.isArray(items) ? items : items.map((x) => {
    if (!isObj(x) || !Array.isArray(x.newItems) || !x.newItems.length) return x;
    if (x.kind !== 'market' || x.newItems.length > NEW_SUBS_MAX) throw fail(`الأقسام الفرعية الجديدة لأقسام الإعلانات فقط، وحتى ${NEW_SUBS_MAX} في المرة.`);
    const wanted = Array.isArray(x.items) ? x.items : [];
    const ids = new Map();
    for (const n of x.newItems) {
      if (!isObj(n) || !/^new:[a-z0-9]{1,20}$/.test(String(n.id)) || ids.has(n.id)) throw fail('قسم فرعي جديد غير صحيح.');
      if (!wanted.includes(n.id)) continue;
      const name = clean(n.name, 41);
      if (name.length < 2 || name.length > 40) throw fail('اسم القسم الفرعي من حرفين إلى 40 حرفاً.');
      if (names.has(name)) throw fail(`القسم الفرعي «${name}» موجود.`);
      names.add(name);
      const id = 'c' + crypto.randomBytes(5).toString('hex');
      ids.set(n.id, id);
      added.push({ id, name, icon: ICONS.includes(n.icon) ? n.icon : 'label', iconUrl: '', active: true, rental: n.rental === true, order: categories.length + added.length + 1 });
    }
    return { ...x, items: wanted.map((i) => ids.get(i) || i) };
  });
  if (added.length && categories.length + added.length > CATEGORIES_MAX) throw fail(`الحد الأقصى ${CATEGORIES_MAX} قسماً في السوق.`);
  return { items: list, added };
}

// طريقة عرض إعلانات القسم: قائمة، أو بطاقات مربعة صغيرة عدة منها في الصف.
const SECTION_LAYOUTS = { list: 'قائمة', grid: 'بطاقات مربعة صغيرة' };
function checkView(x, label, fail) {
  const layout = x.layout || 'list';
  if (!Object.prototype.hasOwnProperty.call(SECTION_LAYOUTS, layout)) throw fail(`طريقة عرض «${label}» غير صحيحة.`);
  const columns = x.columns === undefined ? 3 : x.columns;
  if (!Number.isInteger(columns) || columns < 2 || columns > 4) throw fail(`عدد البطاقات في صف «${label}» من 2 إلى 4.`);
  const allLabel = clean(x.allLabel, 21);
  if (allLabel.length > 20) throw fail(`اسم زر الكل في «${label}» حتى 20 حرفاً.`);
  return { layout, columns, stores: x.stores === true, cart: x.cart === true, allLabel };
}

/** الأقسام الرئيسية: كل واحد يجمع أقساماً فرعية من نوع واحد، وزر الشريط السفلي يتبعه. */
function checkSections(v, { current, categories, fail }) {
  if (!Array.isArray(v) || v.length > SECTIONS_MAX) throw fail(`الحد الأقصى ${SECTIONS_MAX} قسماً رئيسياً.`);
  const known = new Map(current.map((x) => [x.id, x]));
  const ids = new Set();
  const labels = new Set();
  const used = new Set();
  return v.map((x) => {
    if (!isObj(x)) throw fail('قسم رئيسي غير صحيح.');
    const label = clean(x.label, 21);
    if (label.length < 2 || label.length > 20) throw fail('اسم القسم الرئيسي من حرفين إلى 20 حرفاً.');
    if (labels.has(label)) throw fail(`القسم الرئيسي «${label}» مكرر.`);
    labels.add(label);
    const id = idOf(x.id, known, 's', fail);
    if (ids.has(id)) throw fail(`القسم الرئيسي «${label}» مكرر.`);
    ids.add(id);
    if (!Object.prototype.hasOwnProperty.call(SECTION_KINDS, x.kind)) throw fail(`اختر نوع القسم «${label}».`);
    const was = known.get(id);
    const items = [...new Set((Array.isArray(x.items) ? x.items : []).map(String))];
    const box = { services: SECTION_SERVICES, jobs: SECTION_JOBS }[x.kind];
    for (const i of items) {
      const real = box ? Object.prototype.hasOwnProperty.call(box, i) : categories.has(i) || Boolean(was && was.kind === 'market' && was.items.includes(i));
      if (!real) throw fail(`قسم فرعي غير موجود في «${label}».`);
      if (used.has(`${x.kind}:${i}`)) throw fail(`قسم فرعي في «${label}» موجود في قسم رئيسي آخر. اختره في واحد فقط.`);
      used.add(`${x.kind}:${i}`);
    }
    if (!items.length) throw fail(`اختر قسماً فرعياً واحداً على الأقل في «${label}».`);
    const button = clean(x.button, 17);
    if (button.length > 16) throw fail(`اسم الزر في «${label}» حتى 16 حرفاً.`);
    const imageUrl = clean(x.imageUrl, 300);
    if (imageUrl && !/^https:\/\/[^\s]+$/.test(imageUrl)) throw fail(`صورة القسم «${label}» غير صحيحة.`);
    const buttonColors = {};
    for (const k of ['buttonColor', 'buttonInk']) {
      const c = clean(x[k], 10).toUpperCase();
      if (c && !/^#[0-9A-F]{6}$/.test(c)) throw fail(`لون الزر في «${label}» غير صحيح.`);
      buttonColors[k] = c;
    }
    const buttonStyle = clean(x.buttonStyle, 20);
    if (buttonStyle && !Object.prototype.hasOwnProperty.call(BUTTON_STYLES, buttonStyle)) throw fail(`شكل الزر في «${label}» غير صحيح.`);
    const buttonSize = x.buttonSize || 0;
    if (buttonSize && !(Number.isInteger(buttonSize) && buttonSize >= 36 && buttonSize <= 110)) throw fail(`حجم الزر في «${label}» من 36 إلى 110.`);
    return {
      id,
      label,
      kind: x.kind,
      icon: ICONS.includes(x.icon) ? x.icon : 'label',
      imageUrl,
      items,
      button,
      buttonIcon: ['add', 'search'].includes(x.buttonIcon) || ICONS.includes(x.buttonIcon) ? x.buttonIcon : 'add',
      ...buttonColors,
      buttonStyle,
      buttonSize,
      ...(x.kind === 'market' ? { publish: checkPublish(x.publish, label, fail), ...checkView(x, label, fail) } : {}),
      active: x.active !== false,
    };
  });
}

// ما يبدأ به التطبيق، وكله يُعدّل بعدها من الإدارة. rental: إعلاناته إيجار بمدة.
const START_CATEGORIES = [
  { id: 'bedrooms', name: 'غرف نوم', icon: 'home' },
  { id: 'shared_housing', name: 'سكن مشترك', icon: 'apartment', rental: true },
  { id: 'shops_sale', name: 'بيع محلات', icon: 'store' },
  { id: 'food_shawarma', name: 'شاورما', icon: 'shawarma' },
  { id: 'food_pizza', name: 'بيتزا', icon: 'pizza' },
  { id: 'food_pies', name: 'فطائر', icon: 'pastry' },
  { id: 'food_sweets', name: 'حلويات', icon: 'dessert' },
  { id: 'food_juice', name: 'عصائر', icon: 'juice' },
  { id: 'food_grocery', name: 'مواد غذائية', icon: 'cart' },
  { id: 'food_meals', name: 'وجبات أخرى', icon: 'food' },
  { id: 'food_home', name: 'أسر منتجة', icon: 'home' },
];
/** مرة واحدة: الأقسام الرئيسية الأولى فوق أقسام السوق الموجودة، مع الفرعية الناقصة. */
function startSections(categories) {
  const added = START_CATEGORIES.filter((c) => !categories.some((x) => x.id === c.id || x.name === c.name)).slice(0, Math.max(0, CATEGORIES_MAX - categories.length));
  const all = [...categories, ...added.map((c, i) => ({ iconUrl: '', active: true, rental: false, ...c, order: categories.length + i + 1 }))];
  const idFor = (id) => { const c = START_CATEGORIES.find((x) => x.id === id); return (all.find((x) => x.id === id || (c && x.name === c.name)) || {}).id; };
  const homes = ['rentals', 'shared_housing', 'shops_sale'].map(idFor).filter(Boolean);
  const food = START_CATEGORIES.filter((c) => c.id.startsWith('food_')).map((c) => c.id).map(idFor).filter(Boolean);
  const rest = all.map((c) => c.id).filter((id) => !homes.includes(id) && !food.includes(id));
  const one = (n, label, kind, icon, items, button, buttonIcon) => ({ id: `s000000000${n}`, label, kind, icon, imageUrl: '', items, button, buttonIcon, active: true });
  const sections = [
    one(1, 'حراج', 'market', 'gavel', rest, 'نشر إعلان', 'add'),
    one(2, 'عقارات', 'market', 'apartment', homes, 'نشر عقار', 'add'),
    // الوجبة بلا مزاد ولا «جديد أو مستعمل»، وتكفيها صورة.
    { ...one(5, 'مطاعم', 'market', 'food', food, 'السلة', 'cart'), publish: { ...checkPublish({}), auction: false, condition: false, minPhotos: 1, video: 'optional', title: 'نشر وجبة', formTitle: 'إضافة وجبة', nameLabel: 'اسم الوجبة' }, layout: 'grid', columns: 3, stores: true, cart: true, allLabel: 'كل المأكولات' },
    one(3, 'إيجار سيارة', 'services', 'car', Object.keys(SECTION_SERVICES), 'بحث', 'search'),
    one(4, 'وظائف', 'jobs', 'jobs', Object.keys(SECTION_JOBS), 'طلب وظيفة', 'jobs'),
  ].filter((s) => s.items.length);
  return { categories: all, sections };
}

/** خيارات النشر للقسم الفرعي [categoryId] من قسمه الرئيسي، أو null إن كان بلا قسم. */
/** قسم السوق الذي فُعّلت له السلة ويضم هذا القسم الفرعي. */
const cartSection = (sections, categoryId) => sections.find((s) => s.kind === 'market' && s.active !== false && s.cart === true && s.items.includes(categoryId)) || null;

const publishRules = (sections, categoryId) => (sections.find((s) => s.kind === 'market' && s.active !== false && s.items.includes(categoryId)) || {}).publish || null;

const COUNTRIES = require('./countries.json');
const COUNTRY = new Map(COUNTRIES.map((c) => [c.iso, c]));
/** الدول التي أضافتها الإدارة بترتيب ظهورها: اسم وعلم من اختيارها، والبقية من القائمة العالمية. */
function checkCountries(v, { fail }) {
  if (!Array.isArray(v) || v.length > COUNTRIES.length) throw fail('قائمة الدول غير صحيحة.');
  const seen = new Set();
  return v.map((x) => {
    const id = String((isObj(x) && x.id) || '').toUpperCase();
    if (!COUNTRY.has(id)) throw fail('اختر الدولة من القائمة.');
    if (seen.has(id)) throw fail(`الدولة «${COUNTRY.get(id).name}» مكررة.`);
    seen.add(id);
    const label = clean(x.label, 41) || COUNTRY.get(id).name;
    if (label.length > 40) throw fail('اسم الدولة حتى 40 حرفاً.');
    const imageUrl = clean(x.imageUrl, 300);
    if (imageUrl && !/^https:\/\/[^\s]+$/.test(imageUrl)) throw fail(`صورة علم «${label}» غير صحيحة.`);
    return { id, label, imageUrl, active: x.active !== false };
  });
}

const CONTENT = {
  mainSections: { title: 'الأقسام الرئيسية', perm: 'categories.edit', max: SECTIONS_MAX, check: checkSections },
  countries: { title: 'الدول', perm: 'geo.edit', max: COUNTRIES.length, check: checkCountries },
  listingFields: { title: 'خانات إضافة الإعلان', perm: 'fields.edit', max: FIELDS_MAX, check: checkFields },
  tiles: { title: 'المربعات المضافة', perm: 'tiles.edit', max: TILES_MAX, check: checkTiles },
};

const digits = (s) => s.replace(/[٠-٩]/g, (d) => '٠١٢٣٤٥٦٧٨٩'.indexOf(d)).replace(/[۰-۹]/g, (d) => '۰۱۲۳۴۵۶۷۸۹'.indexOf(d));

/** خانات القسم كما يراها من يضيف إعلاناً فيه. */
const fieldsFor = (fields, categoryId) => fields.filter((f) => f.active && (!f.categories.length || f.categories.includes(categoryId)));

/**
 * قيم الخانات المرسلة مع الإعلان. [raw] غائب يعني نسخة قديمة من التطبيق لا تعرفها، فلا تُطلب منها.
 * القيمة الحالية [current] تبقى مقبولة ولو حذفت الإدارة خيارها.
 */
function readAttributes(fields, categoryId, raw, current = {}) {
  if (raw === undefined) return { value: current };
  if (!isObj(raw)) return { error: 'بيانات خانات الإعلان غير صحيحة.' };
  const shown = fieldsFor(fields, categoryId);
  // قيم خانات أُوقفت الآن تبقى محفوظة، فتعود مع إعادة تشغيلها.
  const out = Object.fromEntries(Object.entries(current).filter(([id]) => !shown.some((f) => f.id === id)));
  for (const f of shown) {
    const given = Object.prototype.hasOwnProperty.call(raw, f.id) ? raw[f.id] : undefined;
    if (f.type === 'bool') {
      if (given === true || given === false) out[f.id] = given;
      continue;
    }
    const text = clean(typeof given === 'number' ? String(given) : given, 121);
    if (!text) {
      if (f.required) return { error: `أكمل خانة «${f.label}».` };
      continue;
    }
    if (f.type === 'number') {
      const n = Number(digits(text).replace(/[,٬]/g, '').replace('٫', '.'));
      if (!Number.isFinite(n) || n < 0 || n > 1e12) return { error: `اكتب رقماً صحيحاً في خانة «${f.label}».` };
      out[f.id] = n;
    } else if (f.type === 'choice') {
      if (!f.options.includes(text) && text !== current[f.id]) return { error: `اختر قيمة من القائمة في خانة «${f.label}».` };
      out[f.id] = text;
    } else {
      if (text.length > 120) return { error: `خانة «${f.label}» حتى 120 حرفاً.` };
      out[f.id] = text;
    }
  }
  return { value: out };
}

/** ما يظهر في صفحة الإعلان، بأسماء الخانات الحالية وترتيبها. */
function attributesView(fields, listing) {
  const values = isObj(listing.attributes) ? listing.attributes : {};
  return fieldsFor(fields, listing.categoryId)
    .filter((f) => Object.prototype.hasOwnProperty.call(values, f.id))
    .map((f) => ({ id: f.id, label: f.label, type: f.type, unit: f.unit, value: values[f.id] }));
}

module.exports = { cartSection, SECTION_LAYOUTS, ICONS, CATEGORIES_MAX, BUTTON_STYLES, PUBLISH_MODES, PUBLISH_VIDEO, newSubSections, publishRules, SECTION_KINDS, SECTION_SERVICES, SECTION_JOBS, startSections, CONTENT, COUNTRIES, FIELD_TYPES, TILE_PLACES, TILE_TARGETS, TILE_SCREENS, readAttributes, attributesView };
