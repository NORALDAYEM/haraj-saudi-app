'use strict';
// البحث في الإعلانات: تطبيع النص العربي، والتصفية، والقرب من نقطة، وحدود الخريطة، والترتيب.
// دوال بلا حالة: المسار في marketplace.js يقرر من يرى ماذا، وهذه تختار من المسموح فقط.

const { distanceKm } = require('./partners');

const SORTS = ['newest', 'nearest', 'priceLow', 'priceHigh'];
const MAX_TERMS = 8;

/** نص موحّد للمقارنة: بلا تشكيل ولا فروق همزات وتاء مربوطة، والأرقام العربية كالإنجليزية. */
function fold(s) {
  return String(s === undefined || s === null ? '' : s)
    .toLowerCase()
    .replace(/[\u064B-\u0652\u0670\u0640]/g, '')
    .replace(/[أإآٱ]/g, 'ا')
    .replace(/ة/g, 'ه')
    .replace(/[ىئ]/g, 'ي')
    .replace(/ؤ/g, 'و')
    .replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x660))
    .replace(/[۰-۹]/g, (d) => String(d.charCodeAt(0) - 0x6f0));
}

/** كلمات البحث: كلها مطلوبة بأي ترتيب، و«ال» التعريف لا تمنع المطابقة. */
function terms(q) {
  const words = fold(q).split(/[^\p{L}\p{N}]+/u).filter(Boolean).map((w) => (w.length > 4 && w.startsWith('ال') ? w.slice(2) : w));
  return [...new Set(words)].slice(0, MAX_TERMS);
}

const place = (v) => fold(v).replace(/^(منطقه|ولايه|محافظه|اماره|بلديه|حي)\s+/, '').trim();
/** تطابق مرن لأسماء الأماكن، كما في التطبيق: «منطقة الرياض» و«الرياض» واحد. */
function samePlace(a, b) {
  const x = place(a);
  const y = place(b);
  return Boolean(x && y) && (x === y || x.includes(y) || y.includes(x));
}

const number = (v, min, max) => {
  if (v === undefined || v === '' || typeof v === 'object') return null;
  const n = Number(v);
  return Number.isFinite(n) && n >= min && n <= max ? n : null;
};
const text = (v, max) => (typeof v === 'string' ? v.trim().slice(0, max) : '');

/** حدود الخريطة: جنوب،غرب،شمال،شرق. الغرب أكبر من الشرق يعني عبور خط التاريخ. */
function parseBox(v) {
  const p = text(v, 120).split(',').map((x) => (x.trim() === '' ? NaN : Number(x)));
  if (p.length !== 4 || !p.every(Number.isFinite)) return null;
  const [south, west, north, east] = p;
  if (south > north || south < -90 || north > 90 || Math.abs(west) > 180 || Math.abs(east) > 180) return null;
  return { south, west, north, east };
}

/** معايير الطلب بعد التحقق. ما لا يصح يُهمل، إلا حدود الخريطة فترجع خطأ. */
function parse(query) {
  const lat = number(query.lat, -90, 90);
  const lng = number(query.lng, -180, 180);
  const near = lat !== null && lng !== null ? { lat, lng } : null;
  const f = {
    terms: terms(text(query.q, 80)),
    condition: text(query.condition, 40),
    verified: query.verified === '1',
    minPrice: number(query.minPrice, 0, 1e9),
    maxPrice: number(query.maxPrice, 0, 1e9),
    region: text(query.region, 60),
    gov: text(query.gov, 60),
    district: text(query.district, 60),
    near,
    radiusKm: near ? number(query.radiusKm, 0.1, 5000) : null,
    located: query.located === '1',
    box: null,
    sort: SORTS.includes(query.sort) ? query.sort : 'newest',
  };
  if (query.bbox !== undefined) {
    f.box = parseBox(query.bbox);
    if (!f.box) return { error: 'حدود الخريطة غير صحيحة.' };
  }
  if (f.sort === 'nearest' && !near) f.sort = 'newest';
  return { value: f };
}

const spot = (l) => (l.location && Number.isFinite(l.location.lat) && Number.isFinite(l.location.lng) ? l.location : null);
const inBox = (p, b) => p.lat >= b.south && p.lat <= b.north && (b.west <= b.east ? p.lng >= b.west && p.lng <= b.east : p.lng >= b.west || p.lng <= b.east);

/**
 * يصفّي ويرتّب. ctx: ‏featured(l)، isVerified(userId)، sellerName(l)، categoryName(id).
 * فحص النص آخراً لأنه الأثقل.
 */
function search(list, f, ctx) {
  // السعر بعد العرض الساري، كما يظهر للمشتري.
  const cost = ctx.priceOf || ((l) => l.priceSar);
  const km = new Map();
  const titled = new Set();
  const out = list.filter((l) => {
    if (f.condition && l.condition !== f.condition) return false;
    if (f.verified && !ctx.isVerified(l.userId)) return false;
    if (f.minPrice !== null && cost(l) < f.minPrice) return false;
    if (f.maxPrice !== null && cost(l) > f.maxPrice) return false;
    const p = f.located || f.box || f.near ? spot(l) : null;
    if ((f.located || f.box || f.radiusKm !== null) && !p) return false;
    if (f.box && !inBox(p, f.box)) return false;
    if (f.near && p) {
      const d = distanceKm(f.near, p);
      if (f.radiusKm !== null && d > f.radiusKm) return false;
      km.set(l, d);
    }
    if (f.region && !samePlace(l.region, f.region)) return false;
    if (f.gov && !samePlace(l.gov, f.gov)) return false;
    if (f.district && !samePlace(l.district, f.district)) return false;
    if (f.terms.length) {
      const title = fold(l.title);
      if (f.terms.every((t) => title.includes(t))) titled.add(l);
      else {
        const extra = Object.values(l.attributes || {}).filter((v) => typeof v !== 'boolean').join(' ');
        const hay = `${title} ${fold(`${l.description || ''} ${extra} ${l.district || ''} ${l.gov || ''} ${l.region || ''} ${ctx.sellerName(l)} ${ctx.categoryName(l.categoryId)}`)}`;
        if (!f.terms.every((t) => hay.includes(t))) return false;
      }
    }
    return true;
  });
  const recent = (a, b) => Date.parse(b.bumpedAt) - Date.parse(a.bumpedAt);
  const flag = (x) => (x ? 1 : 0);
  const order = {
    nearest: (a, b) => (km.has(a) ? km.get(a) : Infinity) - (km.has(b) ? km.get(b) : Infinity) || recent(a, b),
    priceLow: (a, b) => cost(a) - cost(b) || recent(a, b),
    priceHigh: (a, b) => cost(b) - cost(a) || recent(a, b),
    // المميز أولاً، ثم ما طابق البحث عنوانه، ثم الأحدث.
    newest: (a, b) => flag(ctx.featured(b)) - flag(ctx.featured(a)) || flag(titled.has(b)) - flag(titled.has(a)) || recent(a, b),
  }[f.sort];
  // Infinity - Infinity = NaN، فيُقرأ «متساويان» ثم الأحدث.
  return out.sort((a, b) => order(a, b) || 0);
}

module.exports = { fold, terms, samePlace, parse, search };
