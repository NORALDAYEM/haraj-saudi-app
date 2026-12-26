'use strict';
// طريقة عمل كل قسم رئيسي: عملية واحدة تحدد زره ومساره، والخادم يرفض خلط عمليتين في قسم واحد.
// ومعها نسخ كل قسم: كل طلب يحمل نسخة القسم التي أُنشئ بها، ويمكن الرجوع إلى أي نسخة.
const { layerOf, inCountry } = require('./country_env');

const has = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
const isObj = (v) => Boolean(v) && typeof v === 'object' && !Array.isArray(v);

const SECTION_OPS = {
  listing: { label: 'حراج', hint: 'إعلان ثم محادثة أو مزايدة', kind: 'market', button: 'نشر إعلان', buttonIcon: 'add' },
  store: { label: 'متجر', hint: 'أصناف وسلة ثم قبول المتجر والتوصيل', kind: 'market', button: 'السلة', buttonIcon: 'cart' },
  service: { label: 'خدمة سيارات وتوصيل', hint: 'طلب مشوار أو طرد أو نقل ثم سائق وتتبع', kind: 'services', button: 'اطلب الآن', buttonIcon: 'search' },
  job: { label: 'وظائف', hint: 'إعلان وظيفة ثم تقديم', kind: 'jobs', button: 'أضف وظيفة', buttonIcon: 'jobs' },
};
const opOf = (x) => (has(SECTION_OPS, x.op) ? x.op : x.kind === 'services' ? 'service' : x.kind === 'jobs' ? 'job' : x.cart === true ? 'store' : 'listing');

// بداية جاهزة للقسم الجديد، وكلها تُعدّل قبل الحفظ.
const food = { auction: false, condition: false, who: 'business', minPhotos: 1, video: 'optional' };
const SECTION_TEMPLATES = [
  { id: 'haraj', title: 'حراج', item: { op: 'listing', label: 'حراج', icon: 'gavel', layout: 'list' } },
  { id: 'homes', title: 'عقارات', item: { op: 'listing', label: 'عقارات', icon: 'apartment', button: 'نشر عقار', layout: 'list', publish: { condition: false } } },
  { id: 'food', title: 'مطاعم', item: { op: 'store', label: 'مطاعم', icon: 'food', layout: 'grid', columns: 3, stores: true, allLabel: 'كل المأكولات', publish: { ...food, nameLabel: 'اسم الوجبة' } } },
  { id: 'grocery', title: 'بقالة وخضار', item: { op: 'store', label: 'بقالة وخضار', icon: 'cart', layout: 'grid', columns: 3, stores: true, allLabel: 'كل المنتجات', publish: { ...food, nameLabel: 'اسم المنتج' } } },
  { id: 'shops', title: 'محلات تجارية', item: { op: 'store', label: 'محلات', icon: 'store', layout: 'grid', columns: 2, stores: true, allLabel: 'كل المنتجات', publish: { ...food, nameLabel: 'اسم المنتج' } } },
  { id: 'rides', title: 'مشاوير وتوصيل', item: { op: 'service', label: 'مشاوير وتوصيل', icon: 'rides', items: ['ride', 'parcel'] } },
  { id: 'moving', title: 'نقل عفش وسطحة', item: { op: 'service', label: 'نقل عفش', icon: 'truck', items: ['transport', 'flatbed'] } },
  { id: 'jobs', title: 'وظائف', item: { op: 'job', label: 'وظائف', icon: 'jobs', items: ['offer', 'seeker'] } },
].map((t) => ({ ...t, item: { kind: SECTION_OPS[t.item.op].kind, button: SECTION_OPS[t.item.op].button, buttonIcon: SECTION_OPS[t.item.op].buttonIcon, cart: t.item.op === 'store', ...t.item } }));

/** قسم محفوظ قبل طرق العمل: تُستنتج عمليته، ويأخذ المتجر قواعده. */
function settle(x) {
  const op = opOf(x);
  const out = { ...x, op, kind: SECTION_OPS[op].kind };
  if (op === 'store') Object.assign(out, { cart: true, publish: { ...(isObj(x.publish) ? x.publish : {}), auction: false, who: 'business' } });
  else if (op === 'listing') out.cart = false;
  return out;
}

/**
 * يعيد القسم بعمليته، أو يرفض التركيب المتضارب بسببه.
 * ما لا يذكر العملية (نسخة إدارة أقدم أو سجل قديم) تُستنتج له.
 */
function checkOp(x, label, { rentals = new Set(), fail }) {
  if (x.op === undefined) return settle(x);
  if (typeof x.op !== 'string' || !has(SECTION_OPS, x.op)) throw fail(`اختر طريقة عمل القسم «${label}».`);
  const op = SECTION_OPS[x.op];
  if (x.kind !== undefined && x.kind !== op.kind) throw fail(`محتوى «${label}» لا يناسب طريقة «${op.label}». اختر طريقة العمل من جديد.`);
  const items = Array.isArray(x.items) ? x.items.map(String) : [];
  if (x.op !== 'store') {
    if (x.cart === true) throw fail(`السلة لطريقة «متجر» فقط. غيّر طريقة عمل «${label}» أولاً.`);
    if (x.buttonIcon === 'cart') throw fail(`رمز السلة لأقسام المتاجر فقط. اختر رمزاً آخر لزر «${label}».`);
    return { ...x, kind: op.kind, cart: false };
  }
  const p = isObj(x.publish) ? x.publish : {};
  if (p.auction === true || items.includes('auctions')) throw fail(`لا يجتمع المزاد والسلة في «${label}». أوقف المزاد أو اختر طريقة «حراج».`);
  if (p.who && p.who !== 'business') throw fail(`البيع في «${label}» لحسابات الأعمال فقط، لأن طريقته «متجر».`);
  if (items.some((i) => rentals.has(i))) throw fail(`قسم إيجار داخل «${label}» لا يُطلب بالسلة. انقله إلى قسم طريقته «حراج».`);
  return settle(x);
}

const VERSIONS_KEPT = 30;
// ترتيب المفاتيح لا يعني تغييراً.
const stable = (v) => JSON.stringify(v, (k, x) => (isObj(x) ? Object.fromEntries(Object.entries(x).sort(([a], [b]) => (a < b ? -1 : 1))) : x));
/** خانات النشر التي طُلبت في هذه النسخة: المدمجة ثم ما أضافته الإدارة لأقسامها الفرعية. */
function fieldsOf(m, custom, names) {
  if (m.kind !== 'market') return [];
  const p = m.publish || {};
  const off = (k) => (k === 'description' ? p.description === 'off' : ['condition', 'auction', 'feature'].includes(k) && p[k] === false);
  const order = [...new Set([...(p.fields || []), ...Object.keys(names)])].filter((k) => k !== 'custom' && !off(k));
  const required = (k) => ['title', 'category', 'price', 'geo'].includes(k) || (k === 'description' && p.description === 'required') || (k === 'media' && p.minPhotos > 0);
  return [
    ...order.map((k) => ({ key: k, label: (k === 'title' && p.nameLabel) || (k === 'price' && p.priceLabel) || names[k], type: 'builtin', required: required(k) })),
    ...custom.filter((f) => f.active !== false && (!(f.categories || []).length || f.categories.some((c) => m.items.includes(c)))).map((f) => ({ key: f.id, label: f.label, type: f.type, required: f.required === true })),
  ];
}

/** نسخ الأقسام في store.sectionVersions: نسخة جديدة لكل تغيير فعلي، لكل دولة خصصت أقسامها. */
function createSectionVersions({ store, content, fieldNames }) {
  const all = () => (store.sectionVersions = isObj(store.sectionVersions) ? store.sectionVersions : {});
  const orders = () => [...Object.values(store.cartOrders || {}), ...Object.values(store.shippingRequests || {})];
  const of = (cc, sectionId) => Object.values(all()).filter((v) => v.sectionId === sectionId && v.country === cc).sort((a, b) => b.no - a.no);
  /** بيئة الدولة إن خصصت أقسامها، وإلا فبيئة كل الدول. */
  const envOf = (cc) => (cc && ['mainSections', 'listingFields'].some((k) => has(((layerOf(store, cc) || {}).content) || {}, k)) ? cc : '');
  function sync(by = '') {
    const at = new Date().toISOString();
    let changed = false;
    for (const cc of ['', ...Object.keys(store.countryControl || {}).filter((c) => envOf(c) === c)]) {
      inCountry(cc, () => {
        for (const m of content('mainSections')) {
          const old = of(cc, m.id);
          const next = { data: m, fields: fieldsOf(m, content('listingFields'), fieldNames) };
          if (old.length && stable([old[0].data, old[0].fields]) === stable([next.data, next.fields])) continue;
          const no = old.length ? old[0].no + 1 : 1;
          const id = `${cc || 'all'}:${m.id}:${no}`;
          all()[id] = { id, sectionId: m.id, country: cc, no, at, by, ...JSON.parse(JSON.stringify(next)) };
          changed = true;
          const extra = old.slice(VERSIONS_KEPT - 1);
          if (extra.length) {
            // نسخة يحملها طلب تبقى ما بقي الطلب.
            const used = new Set(orders().map((o) => o.sectionVersion));
            for (const v of extra) if (!used.has(v.id)) delete all()[v.id];
          }
        }
      });
    }
    return changed;
  }
  /** ما يُحفظ في الطلب: قسمه ونسخته الآن في دولة الطلب. */
  function stamp(cc, section) {
    if (!section) return {};
    const v = of(envOf(cc), section.id)[0];
    return { sectionId: section.id, ...(v ? { sectionVersion: v.id } : {}) };
  }
  const list = (cc, sectionId) => of(envOf(cc), sectionId);
  const get = (id) => (typeof id === 'string' && has(all(), id) ? all()[id] : null);
  const hasOrders = (sectionId) => orders().some((o) => o.sectionId === sectionId);
  return { sync, stamp, list, get, hasOrders, envOf };
}

module.exports = { SECTION_OPS, SECTION_TEMPLATES, settle, checkOp, fieldsOf, createSectionVersions };
