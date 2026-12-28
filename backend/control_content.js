'use strict';
// محتوى تنشئه الإدارة من الصفر: خانات إضافية في نموذج الإعلان، ومربعات بوجهات تختارها.
// يُحفظ في store.control.content ويمر بسجل التغييرات والتراجع مثل بقية التحكم.
const crypto = require('crypto');
const boards = require('./ad_boards');
const payments = require('./payment_methods');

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
  debts: 'الديون',
  finance: 'التقارير المالية والفواتير',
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

/** وجهة الضغط لمربع أو لوحة إعلان. */
function targetOk(target, value, categories) {
  const ok = {
    screen: () => Object.prototype.hasOwnProperty.call(TILE_SCREENS, value),
    category: () => categories.has(value),
    listing: () => /^[A-Za-z0-9_-]{3,64}$/.test(value),
    url: () => /^https:\/\/[^\s]+$/.test(value),
  };
  return Object.prototype.hasOwnProperty.call(ok, target) && ok[target]();
}

/** قسم سوق حُذف بعد حفظ اللوحة لا يمنع حفظ غيرها. */
function checkBoards(v, ctx) {
  const saved = new Set(ctx.current.flatMap((b) => b.slides).filter((s) => s.target === 'category').map((s) => s.value));
  return boards.checkBoards(v, { ...ctx, targetOk: (t, value) => targetOk(t, value, ctx.categories) || (t === 'category' && saved.has(value)) });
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
    if (!targetOk(target, value, categories) && !(was && was.target === 'category' && target === 'category' && was.value === value)) throw fail(`اختر وجهة صحيحة للمربع «${label}».`);
    const imageUrl = clean(x.imageUrl, 300);
    if (imageUrl && !/^https:\/\/[^\s]+$/.test(imageUrl)) throw fail(`صورة المربع «${label}» غير صحيحة.`);
    return { id, label, place: x.place, target, value, imageUrl, active: x.active !== false };
  });
}

// رموز الأقسام: المعرّفات نفسها في categoryIcons بتطبيق المستخدمين و_icons بتطبيق الإدارة.
const ICONS = ['chair', 'apartment', 'car', 'phone', 'gavel', 'label', 'home', 'pets', 'sports', 'computer', 'tools', 'fashion', 'baby', 'game', 'camera', 'gift', 'food', 'shawarma', 'pizza', 'pastry', 'dessert', 'juice', 'cart', 'store', 'business', 'jobs', 'rides', 'parcel', 'truck'];
const CATEGORIES_MAX = 40;
const { checkOp, settle } = require('./section_ops');
const SECTIONS_MAX = 12;
const SECTION_KINDS = { market: 'إعلانات (أقسام السوق)', services: 'خدمات السيارات والتوصيل', jobs: 'وظائف' };
const SECTION_SERVICES = { ride: 'مشوار', parcel: 'توصيل طرد', transport: 'نقل عفش وبضائع', flatbed: 'إيجار سطحة' };
const SECTION_JOBS = { offer: 'وظائف شاغرة', seeker: 'باحثون عن عمل' };

// أشكال زر الوسط نفسها في خانة navBallStyle. فارغ = الشكل العام من الاستوديو.
const BUTTON_STYLES = { sphere: 'كرة مجسّمة', glass: 'زجاجي لامع', flat: 'دائرة بسيطة', ring: 'حلقة ملونة' };
const PUBLISH_MODES = { choose: 'نافذة يختار منها القسم', direct: 'نموذج الإعلان مباشرة' };
const PUBLISH_VIDEO = { required: 'إجباري', optional: 'اختياري', off: 'بلا فيديو' };
const PUBLISH_PHOTOS = 10;
const PUBLISH_TEXTS = { title: 40, formTitle: 40, nameLabel: 30, priceLabel: 30, descLabel: 30, descHint: 80, submit: 24 };
// من ينشر في القسم، ويفرضه الخادم عند النشر.
const PUBLISH_WHO = { all: 'كل المسجلين', verified: 'الموثقون فقط', business: 'حسابات الأعمال المعتمدة', trusted: 'الموثقون أو حسابات الأعمال' };
const PUBLISH_DESC = { required: 'إجباري', optional: 'اختياري', off: 'مخفي' };
// خانات نموذج النشر بمعرّفات add.fields نفسها. العنوان والقسم والسعر والموقع لا تُخفى.
const PUBLISH_FIELDS = { title: 'العنوان', category: 'القسم', price: 'السعر', condition: 'الحالة', custom: 'خاناتك المضافة', geo: 'المنطقة والمدينة', description: 'الوصف', media: 'الصور والفيديو', rental: 'مدة الإيجار', auction: 'المزاد', feature: 'تمييز الإعلان' };
const has = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
/** خيارات النشر في قسم إعلانات. ما لم يُذكر يتبع الإعدادات العامة. */
function checkPublish(x, label, fail) {
  const p = isObj(x) ? x : {};
  const out = { mode: p.mode === 'direct' ? 'direct' : 'choose', auction: p.auction !== false, condition: p.condition !== false, minPhotos: null, video: '', who: p.who || 'all', description: p.description || '', feature: p.feature !== false, fields: p.fields === undefined ? [] : p.fields };
  if (!has(PUBLISH_WHO, out.who)) throw fail(`اختر من ينشر في «${label}».`);
  if (out.description && !has(PUBLISH_DESC, out.description)) throw fail(`خيار الوصف في «${label}» غير صحيح.`);
  if (!Array.isArray(out.fields) || new Set(out.fields).size !== out.fields.length || !out.fields.every((f) => typeof f === 'string' && has(PUBLISH_FIELDS, f))) throw fail(`ترتيب خانات النشر في «${label}» غير صحيح.`);
  out.fields = [...out.fields];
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
    const subs = isObj(x.subs) ? { subs: Object.fromEntries(Object.entries(x.subs).map(([k, r]) => [ids.get(k) || k, r])) } : {};
    return { ...x, ...subs, items: wanted.map((i) => ids.get(i) || i) };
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

// ── من يرى القسم ──
const ACCESS_ACCOUNTS = { client: 'عميل', driver: 'سائق أو مندوب', business: 'حساب أعمال' };
const ACCESS_USERS = 200;
/**
 * قاعدة ظهور قسم رئيسي أو فرعي، أو null للجميع. تجتمع الدول ونوع الحساب والتوثيق،
 * والمستخدمون المحددون يرونه دائماً. وإن حُدد مستخدمون وحدهم فهو لهم فقط.
 */
function checkAccess(x, label, { userExists, fail }) {
  if (x === undefined || x === null) return null;
  if (!isObj(x)) throw fail(`من يرى «${label}» غير صحيح.`);
  const list = (v) => (v === undefined || v === null ? [] : v);
  const [countries, accounts, users] = [list(x.countries), list(x.accounts), list(x.users)];
  if (![countries, accounts, users].every((l) => Array.isArray(l) && l.every((i) => typeof i === 'string'))) throw fail(`من يرى «${label}» غير صحيح.`);
  if (!countries.every((c) => COUNTRY.has(c))) throw fail(`دولة غير معروفة في «${label}».`);
  if (!accounts.every((a) => has(ACCESS_ACCOUNTS, a))) throw fail(`نوع حساب غير معروف في «${label}».`);
  if (users.length > ACCESS_USERS) throw fail(`حتى ${ACCESS_USERS} مستخدم في «${label}».`);
  // حساب حُذف بعد اختياره يسقط بلا خطأ، لكن لا يصبح القسم للجميع إن كان الأخير.
  const real = [...new Set(users)].filter(userExists);
  const out = { countries: [...new Set(countries)], accounts: [...new Set(accounts)], verified: x.verified === true, users: real.length || !users.length ? real : [users[0]] };
  return out.countries.length || out.accounts.length || out.verified || out.users.length ? out : null;
}
/** هل تسمح القاعدة لصاحب الطلب؟ who: { userId, country, account, verified }، والزائر بلا userId. */
function allows(rule, who) {
  if (!rule) return true;
  if (who.userId && rule.users.includes(who.userId)) return true;
  const { countries, accounts, verified } = rule;
  if (!countries.length && !accounts.length && !verified) return false;
  return (!countries.length || countries.includes(who.country)) && (!accounts.length || accounts.includes(who.account)) && (!verified || who.verified === true);
}
const mayPublish = (publish, who) => {
  const need = (publish && publish.who) || 'all';
  const business = who.account === 'business';
  return need === 'all' || (need === 'verified' ? who.verified : need === 'business' ? business : who.verified || business) === true;
};

// ── وضع شاشة القسم ──
const SCREEN_PARTS = { banner: 'البنر', search: 'البحث والخريطة والتصفية', categories: 'شريط الأقسام الفرعية', announcement: 'شريط إعلان الإدارة', tiles: 'المربعات المضافة' };
const SCREEN_SORTS = { newest: 'الأحدث', priceLow: 'الأقل سعراً', priceHigh: 'الأعلى سعراً' };
const SUB_STYLES = { strip: 'شريط من سطر واحد', panel: 'مستطيل بأيقونات كبيرة' };
function checkScreen(x, label, fail) {
  const hideParts = x.hideParts === undefined ? [] : x.hideParts;
  if (!Array.isArray(hideParts) || !hideParts.every((p) => typeof p === 'string' && has(SCREEN_PARTS, p))) throw fail(`أجزاء شاشة «${label}» غير صحيحة.`);
  const [sort, subStyle] = [x.sort || 'newest', x.subStyle || ''];
  if (!has(SCREEN_SORTS, sort)) throw fail(`ترتيب إعلانات «${label}» غير صحيح.`);
  if (subStyle && !has(SUB_STYLES, subStyle)) throw fail(`شكل شريط الفرعية في «${label}» غير صحيح.`);
  return { hideParts: [...new Set(hideParts)], sort, subStyle };
}

// مظهر خاص يسبق الاستوديو: للقسم الرئيسي نفسه، أو لشريط فرعياته، أو لفرعي واحد. ما لم يُضبط يتبع الاستوديو.
const LOOK_COLORS = { bg: 'اللون', ink: 'لون الاسم والرمز', pickBg: 'لون المختار', pickInk: 'لون اسم المختار' };
const LOOK_SIZES = { text: ['حجم الاسم', 9, 26], icon: ['حجم الرمز', 10, 60], radius: ['الاستدارة', 0, 40] };
const LOOK_HIDES = { hideName: 'بلا اسم', hideIcon: 'بلا رمز' };
function checkLook(raw, label, fail) {
  if (raw === undefined || raw === null) return {};
  if (!isObj(raw)) throw fail(`مظهر «${label}» غير صحيح.`);
  const out = {};
  for (const k of Object.keys(LOOK_COLORS)) {
    if (!raw[k]) continue;
    if (!/^#[0-9A-Fa-f]{6}$/.test(raw[k])) throw fail(`${LOOK_COLORS[k]} في «${label}» غير صحيح.`);
    out[k] = raw[k].toUpperCase();
  }
  for (const [k, [name, min, max]] of Object.entries(LOOK_SIZES)) {
    if (raw[k] === undefined || raw[k] === null || raw[k] === '') continue;
    if (typeof raw[k] !== 'number' || !(raw[k] >= min && raw[k] <= max)) throw fail(`${name} في «${label}» من ${min} إلى ${max}.`);
    out[k] = Math.round(raw[k] * 2) / 2;
  }
  for (const k of Object.keys(LOOK_HIDES)) if (raw[k] === true) out[k] = true;
  if (out.hideName && out.hideIcon) throw fail(`«${label}» بلا اسم ولا رمز لن يظهر منه شيء. أبقِ واحداً منهما.`);
  return out;
}

/** الأقسام الرئيسية: كل واحد يجمع أقساماً فرعية من نوع واحد، وزر الشريط السفلي يتبعه. */
function checkSections(v, { current, categories, rentals, userExists = () => true, fail }) {
  if (!Array.isArray(v) || v.length > SECTIONS_MAX) throw fail(`الحد الأقصى ${SECTIONS_MAX} قسماً رئيسياً.`);
  const known = new Map(current.map((x) => [x.id, x]));
  const ids = new Set();
  const labels = new Set();
  const used = new Set();
  return v.map((raw) => {
    if (!isObj(raw)) throw fail('قسم رئيسي غير صحيح.');
    const label = clean(raw.label, 21);
    if (label.length < 2 || label.length > 20) throw fail('اسم القسم الرئيسي من حرفين إلى 20 حرفاً.');
    if (labels.has(label)) throw fail(`القسم الرئيسي «${label}» مكرر.`);
    labels.add(label);
    if (!has(SECTION_KINDS, raw.kind) && raw.op === undefined) throw fail(`اختر نوع القسم «${label}».`);
    const x = checkOp(raw, label, { rentals, fail });
    const id = idOf(x.id, known, 's', fail);
    if (ids.has(id)) throw fail(`القسم الرئيسي «${label}» مكرر.`);
    ids.add(id);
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
    const access = (rule, name) => checkAccess(rule, name, { userExists, fail });
    if (x.subs !== undefined && !isObj(x.subs)) throw fail(`من يرى فروع «${label}» غير صحيح.`);
    const subs = Object.fromEntries(items.map((i) => [i, access(isObj(x.subs) && has(x.subs, i) ? x.subs[i] : null, label)]).filter(([, r]) => r));
    if (x.subLooks !== undefined && !isObj(x.subLooks)) throw fail(`مظهر فروع «${label}» غير صحيح.`);
    const subLooks = Object.fromEntries(items.map((i) => [i, checkLook(isObj(x.subLooks) && has(x.subLooks, i) ? x.subLooks[i] : null, label, fail)]).filter(([, l]) => Object.keys(l).length));
    return {
      id,
      label,
      op: x.op,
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
      ...checkScreen(x, label, fail),
      look: checkLook(x.look, label, fail),
      subLook: checkLook(x.subLook, label, fail),
      subLooks,
      access: access(x.access, label),
      subs,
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
  ].filter((s) => s.items.length).map(settle);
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
  boards: { title: 'لوحات الإعلانات', perm: 'ads.boards', max: boards.BOARDS_MAX, check: checkBoards },
  paymentMethods: { title: 'طرق الدفع', perm: 'payments.methods', max: payments.METHODS_MAX, check: payments.checkMethods, start: payments.DEFAULT_METHODS },
  landmarks: { title: 'معالم الدول', perm: 'ads.boards', max: boards.LANDMARKS_MAX, check: boards.checkLandmarks },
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

module.exports = { cartSection, SECTION_LAYOUTS, ICONS, CATEGORIES_MAX, BUTTON_STYLES, PUBLISH_MODES, PUBLISH_VIDEO, newSubSections, publishRules, SECTION_KINDS, SECTION_SERVICES, SECTION_JOBS, startSections, CONTENT, COUNTRIES, FIELD_TYPES, TILE_PLACES, TILE_TARGETS, TILE_SCREENS, readAttributes, attributesView, PUBLISH_WHO, PUBLISH_DESC, PUBLISH_FIELDS, ACCESS_ACCOUNTS, SCREEN_PARTS, SCREEN_SORTS, SUB_STYLES, allows, mayPublish };
