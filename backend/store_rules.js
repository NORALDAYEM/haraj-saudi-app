'use strict';
// ساعات عمل المتجر، وعروض الأصناف وخصم المتجر، والمخزون. السعر الذي يدفعه المشتري يُحسب هنا فقط.
const { own } = require('./safe');

const ZONES = {
  SA: 'Asia/Riyadh', KW: 'Asia/Kuwait', QA: 'Asia/Qatar', BH: 'Asia/Bahrain', AE: 'Asia/Dubai', OM: 'Asia/Muscat', YE: 'Asia/Aden', IQ: 'Asia/Baghdad', SY: 'Asia/Damascus', JO: 'Asia/Amman', LB: 'Asia/Beirut', PS: 'Asia/Hebron',
  EG: 'Africa/Cairo', SD: 'Africa/Khartoum', LY: 'Africa/Tripoli', TN: 'Africa/Tunis', DZ: 'Africa/Algiers', MA: 'Africa/Casablanca', MR: 'Africa/Nouakchott', SO: 'Africa/Mogadishu', DJ: 'Africa/Djibouti', KM: 'Indian/Comoro',
  TR: 'Europe/Istanbul', GB: 'Europe/London', DE: 'Europe/Berlin', FR: 'Europe/Paris', PK: 'Asia/Karachi', IN: 'Asia/Kolkata', BD: 'Asia/Dhaka', ET: 'Africa/Addis_Ababa', TD: 'Africa/Ndjamena', SS: 'Africa/Juba',
};
const DAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const DAY_NAMES = ['الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت'];
const WEEK = 7 * 1440;
const round2 = (v) => Math.round(v * 100) / 100;
const formats = new Map();

/** دقيقة الأسبوع الآن في دولة المتجر (الأحد 00:00 = صفر). */
function weekMinute(country, now) {
  const zone = own(ZONES, String(country || 'SA').toUpperCase()) || ZONES.SA;
  if (!formats.has(zone)) formats.set(zone, new Intl.DateTimeFormat('en-US', { timeZone: zone, weekday: 'short', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' }));
  const p = Object.fromEntries(formats.get(zone).formatToParts(new Date(now)).map((x) => [x.type, x.value]));
  return DAYS.indexOf(p.weekday) * 1440 + Number(p.hour) * 60 + Number(p.minute);
}
const mins = (t) => Number(t.slice(0, 2)) * 60 + Number(t.slice(3));

/** ساعات الأسبوع: سبعة أيام من الأحد، كل منها null (مغلق) أو من/إلى. { value } أو { error }. */
function readHours(raw) {
  if (raw === null) return { value: null };
  if (!Array.isArray(raw) || raw.length !== 7) return { error: 'حدد ساعات أيام الأسبوع السبعة.' };
  const ok = (t) => /^([01]\d|2[0-3]):[0-5]\d$/.test(t);
  const value = [];
  for (const d of raw) {
    if (d === null) value.push(null);
    else if (d && ok(d.from) && ok(d.to)) value.push({ from: d.from, to: d.to });
    else return { error: 'وقت الفتح أو الإغلاق غير صحيح.' };
  }
  return value.some(Boolean) ? { value } : { error: 'افتح يوماً واحداً على الأقل، أو أوقف استقبال الطلبات.' };
}

/** خصم المتجر كله بالنسبة. */
function readStoreSale(raw, max, now = Date.now()) {
  if (raw === null) return { value: null };
  const percent = raw && raw.percent;
  if (!Number.isInteger(percent) || percent < 1 || percent > max) return { error: `نسبة الخصم من 1 إلى ${max}.` };
  const until = untilOf(raw.until, now);
  return until === undefined ? { error: 'موعد انتهاء العرض يجب أن يكون في المستقبل.' } : { value: { percent, until } };
}
/** سعر عرض لصنف واحد. */
function readItemSale(raw, price, max, now = Date.now()) {
  if (raw === null) return { value: null };
  const p = raw && typeof raw.price === 'number' ? round2(raw.price) : 0;
  if (!(p > 0) || p >= price) return { error: 'سعر العرض يجب أن يكون أقل من السعر الأصلي.' };
  if (p < round2(price * (1 - max / 100))) return { error: `أعلى خصم مسموح ${max}%.` };
  const until = untilOf(raw.until, now);
  return until === undefined ? { error: 'موعد انتهاء العرض يجب أن يكون في المستقبل.' } : { value: { price: p, until } };
}
const untilOf = (v, now) => {
  if (v === undefined || v === null || v === '') return null;
  const t = typeof v === 'string' ? Date.parse(v) : NaN;
  return Number.isFinite(t) && t > now ? new Date(t).toISOString() : undefined;
};

function createStoreRules({ store, control }) {
  const shopOf = (ownerId) => {
    const p = own(store.partners || {}, ownerId);
    return p && p.status === 'approved' && p.type !== 'driver' ? p : null;
  };
  /** هل يوصل المتجر طلباته، أم الاستلام منه فقط. */
  const deliveryOn = (ownerId) => control.get('cart.delivery') && (shopOf(ownerId) || {}).noDelivery !== true;
  const running = (s, now) => Boolean(s) && (!s.until || Date.parse(s.until) > now);

  /** هل يستقبل المتجر الطلبات الآن، ومتى يفتح أو يغلق. */
  function openState(ownerId, now = Date.now()) {
    const p = shopOf(ownerId);
    if (!p) return { open: true };
    if (p.closed) return { open: false, closed: true, text: 'المتجر لا يستقبل الطلبات الآن.' };
    if (!control.get('store.hoursOn')) return { open: true };
    if (!p.hours) return control.get('store.hoursRequired') ? { open: false, missing: true, text: 'لم يحدد المتجر ساعات عمله بعد.' } : { open: true };
    const t = weekMinute((own(store.users, ownerId) || {}).country, now);
    let next = null;
    for (const [i, d] of p.hours.entries()) {
      if (!d) continue;
      const from = i * 1440 + mins(d.from);
      // الإغلاق بعد منتصف الليل يمتد لليوم التالي، والمتساويان يعنيان 24 ساعة.
      const length = (mins(d.to) - mins(d.from) + 1440) % 1440 || 1440;
      const since = (t - from + WEEK) % WEEK;
      if (since < length) return { open: true, until: d.to };
      const wait = WEEK - since;
      if (!next || wait < next.wait) next = { wait, day: i, at: d.from };
    }
    const today = Math.floor(t / 1440);
    const day = next.day === today && next.wait < 1440 ? 'اليوم' : next.day === (today + 1) % 7 ? 'غداً' : DAY_NAMES[next.day];
    return { open: false, opensAt: next.at, opensDay: day, text: `المتجر مغلق الآن، ويفتح ${day} الساعة ${next.at}.` };
  }

  /** العرض الساري على الصنف أو null: عرض الصنف نفسه أولاً ثم خصم المتجر. */
  function saleOf(l, now = Date.now()) {
    if (!control.get('store.salesOn') || l.isAuction || l.isRental) return null;
    const p = shopOf(l.userId);
    const base = Number(l.priceSar) || 0;
    if (!p || !(base > 0)) return null;
    let sale = null;
    if (running(l.sale, now) && l.sale.price < base) sale = { price: l.sale.price, until: l.sale.until, own: true };
    else if (running(p.sale, now)) sale = { price: round2(base * (1 - p.sale.percent / 100)), until: p.sale.until, own: false };
    return sale && sale.price > 0 ? { ...sale, percent: Math.round((1 - sale.price / base) * 100) } : null;
  }
  const priceOf = (l) => {
    const s = saleOf(l);
    return s ? s.price : Number(l.priceSar) || 0;
  };
  /** الكمية المتبقية، أو null لبلا حد. */
  const stockOf = (l) => (control.get('store.stockOn') && Number.isInteger(l.stock) ? l.stock : null);

  /** ما يُضاف لعرض الإعلان عند الجميع. */
  const itemView = (l) => {
    if (!shopOf(l.userId)) return {};
    const s = openState(l.userId);
    return { sale: saleOf(l), stock: stockOf(l), ...(deliveryOn(l.userId) ? {} : { pickupOnly: true }), ...(s.open ? {} : { closedText: s.text }) };
  };

  /** يقرأ المخزون والعرض من تعديل صنف: { value } أو { error }. */
  function readItem(body, price, isNew = false) {
    const value = {};
    if (body.stock !== undefined) {
      if (!control.get('store.stockOn')) return { error: 'المخزون متوقف حالياً.', code: 'FEATURE_DISABLED' };
      if (body.stock !== null && !(Number.isInteger(body.stock) && body.stock >= 0 && body.stock <= 1000000)) return { error: 'الكمية المتوفرة رقم صحيح، أو اتركها فارغة لبلا حد.' };
      value.stock = body.stock;
    }
    if (control.get('store.stockOn') && control.get('store.stockRequired') && (isNew ? !Number.isInteger(body.stock) : body.stock === null)) return { error: 'اكتب الكمية المتوفرة من الصنف.' };
    if (body.sale !== undefined) {
      if (!control.get('store.salesOn')) return { error: 'العروض متوقفة حالياً.', code: 'FEATURE_DISABLED' };
      const s = readItemSale(body.sale, price, control.get('store.maxSale'));
      if (s.error) return s;
      value.sale = s.value;
    }
    return { value };
  }
  const applyItem = (l, value) => {
    for (const k of Object.keys(value)) {
      if (value[k] === null) delete l[k];
      else l[k] = value[k];
    }
  };

  /** ساعات المتجر وإيقافه وخصمه: { value } أو { error }. */
  function readShop(body) {
    const value = {};
    if (body.closed !== undefined) {
      if (typeof body.closed !== 'boolean') return { error: 'استقبال الطلبات: تشغيل أو إيقاف.' };
      value.closed = body.closed;
    }
    if (body.delivery !== undefined) {
      if (typeof body.delivery !== 'boolean') return { error: 'التوصيل: تشغيل أو إيقاف.' };
      value.noDelivery = !body.delivery;
    }
    if (body.hours !== undefined) {
      const h = readHours(body.hours);
      if (h.error) return h;
      if (!h.value && control.get('store.hoursRequired')) return { error: 'ساعات العمل إجبارية.' };
      value.hours = h.value;
    }
    if (body.sale !== undefined) {
      const s = readStoreSale(body.sale, control.get('store.maxSale'));
      if (s.error) return s;
      value.sale = s.value;
    }
    return { value };
  }
  const shopView = (p) => ({ delivery: p.noDelivery !== true, closed: p.closed === true, hours: p.hours || null, sale: p.sale || null, state: openState(p.userId) });

  return { openState, deliveryOn, saleOf, priceOf, stockOf, itemView, readItem, applyItem, readShop, shopView };
}

module.exports = { createStoreRules, readHours, weekMinute };
