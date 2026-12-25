'use strict';
const { strictNum } = require('./control_schema');
// تسعير مشوار السيارة من السيرفر (لا يُقبل سعر من التطبيق):
// أجرة أساسية + سعر الكيلو حسب نوع السيارة، بحد أدنى، والدفع كاش عند الاستلام.
// التطبيق يأخذ عمولة فقط تُسجَّل مستحقات على السائق بعد التوصيل.

const RIDE_VEHICLES = ['sedan', 'comfort', 'family', 'pickup', 'dyna', 'lorry', 'carCarrier', 'motorcycle'];
// فئات المشاوير مثل أوبر: اقتصادي، مريح، عائلي.
const RIDE_CLASSES = ['sedan', 'comfort', 'family'];

const DEFAULT_RIDE_PRICING = {
  vehicles: {
    sedan: { label: 'اقتصادي', hint: 'سيارة صغيرة حتى 4 ركاب', base: 10, perKm: 2, minFare: 15, active: true },
    comfort: { label: 'مريح', hint: 'سيارة أحدث وأوسع مع كابتن مميز', base: 14, perKm: 2.6, minFare: 20, active: true },
    family: { label: 'عائلي', hint: 'حتى 7 ركاب مع مساحة للأمتعة', base: 18, perKm: 3.2, minFare: 28, active: true },
    pickup: { label: 'ونيت', hint: 'أغراض صغيرة وأجهزة وكراتين', base: 80, perKm: 3, minFare: 90, active: true },
    dyna: { label: 'دينا', hint: 'أثاث غرفة أو مجلس، ثلاجة، غسالة', base: 150, perKm: 4, minFare: 170, active: true },
    lorry: { label: 'لوري', hint: 'عفش بيت كامل وحمولات كبيرة', base: 300, perKm: 6, minFare: 330, active: true },
    carCarrier: { label: 'سطحة', hint: 'نقل السيارات والمعدات', base: 200, perKm: 5, minFare: 220, active: true },
    motorcycle: { label: 'دباب', hint: 'طرود صغيرة وطلبات سريعة', base: 8, perKm: 1.5, minFare: 12, active: true },
  },
  // المسافة على الطريق ≈ المسافة المباشرة × هذا المعامل.
  roadFactor: 1.25,
  minKm: 2,
  helperFee: 100,
  roundTo: 5,
  // أقصى نسبة يعدّل بها السائق السعر صعوداً أو نزولاً.
  counterLimitPercent: 20,
  // عمولة التطبيق من قيمة المشوار.
  commissionPercent: 10,
  // مهلة كل سائق لقبول الطلب قبل انتقاله للأقرب التالي.
  dispatchTimeoutSec: 45,
  // مهلة العميل للرد على سعر معدّل من السائق.
  customerOfferTimeoutSec: 120,
  // يتوقف السائق عن استلام طلبات جديدة إذا تجاوزت مستحقات التطبيق عليه هذا الحد (0 = بلا حد).
  maxDriverDuesSar: 500,
};

const NUM_RANGES = {
  roadFactor: [1, 2],
  minKm: [0, 50],
  helperFee: [0, 2000],
  roundTo: [1, 100],
  counterLimitPercent: [0, 100],
  commissionPercent: [0, 50],
  dispatchTimeoutSec: [15, 600],
  customerOfferTimeoutSec: [30, 1800],
  maxDriverDuesSar: [0, 100000],
};
const { settingsOf, pageOf } = require('./country_env');
const VEHICLE_RANGES = { base: [0, 10000], perKm: [0, 500], minFare: [0, 20000] };

const round = (v, step) => Math.round(v / step) * step;
const round2 = (v) => Math.round(v * 100) / 100;

function pricingOf(store) {
  const saved = store ? settingsOf(store, 'ridePricing') : {};
  const cars = store ? pageOf(store, 'ridePricing').vehicles || {} : {};
  const vehicles = {};
  for (const id of RIDE_VEHICLES) {
    vehicles[id] = { ...DEFAULT_RIDE_PRICING.vehicles[id], ...(cars[id] || {}) };
  }
  return { ...DEFAULT_RIDE_PRICING, ...saved, vehicles };
}

/** المسافة المباشرة بالكيلومتر (بدون تقريب). */
function directKm(a, b) {
  if (!a || !b) return null;
  const R = 6371;
  const dLat = ((b.lat - a.lat) * Math.PI) / 180;
  const dLng = ((b.lng - a.lng) * Math.PI) / 180;
  const x = Math.sin(dLat / 2) ** 2 + Math.cos((a.lat * Math.PI) / 180) * Math.cos((b.lat * Math.PI) / 180) * Math.sin(dLng / 2) ** 2;
  return R * 2 * Math.atan2(Math.sqrt(x), Math.sqrt(1 - x));
}

/** سعر المشوار وحدود تعديل السائق والعمولة. */
function quote(store, { pickup, dropoff, vehicle, helpers = 0 }) {
  const P = pricingOf(store);
  const vid = RIDE_VEHICLES.includes(vehicle) ? vehicle : 'pickup';
  const v = P.vehicles[vid];
  const direct = directKm(pickup, dropoff);
  const km = direct === null ? P.minKm : Math.max(P.minKm, direct * P.roadFactor);
  const h = Math.max(0, Math.min(4, Math.round(Number(helpers) || 0)));
  const raw = v.base + v.perKm * km + P.helperFee * h;
  const step = Math.max(1, P.roundTo);
  const price = Math.max(v.minFare, Math.ceil(raw / step) * step);
  const lim = P.counterLimitPercent / 100;
  return {
    vehicle: vid,
    vehicleLabel: v.label,
    distanceKm: Math.round(km * 10) / 10,
    measured: direct !== null,
    price,
    minPrice: Math.max(1, round(price * (1 - lim), step)),
    maxPrice: Math.max(price, round(price * (1 + lim), step)),
    breakdown: { base: v.base, perKm: v.perKm, km: Math.round(km * 10) / 10, helpers: h, helperFee: P.helperFee, minFare: v.minFare },
    commissionPercent: P.commissionPercent,
    paymentMethod: 'cash',
  };
}

/** يتحقق من إعدادات التسعير المرسلة من الإدارة ويعيد النسخة الجديدة أو خطأ. */
function sanitizePricing(body, current) {
  const next = { ...current, vehicles: { ...current.vehicles } };
  for (const [key, [min, max]] of Object.entries(NUM_RANGES)) {
    if (body[key] === undefined) continue;
    const v = strictNum(body[key], min, max);
    if (v === null) return { error: `${key} must be ${min}–${max}.` };
    next[key] = v;
  }
  if (body.vehicles && typeof body.vehicles === 'object') {
    for (const id of RIDE_VEHICLES) {
      const b = body.vehicles[id];
      if (!b || typeof b !== 'object') continue;
      const cur = { ...next.vehicles[id] };
      for (const [key, [min, max]] of Object.entries(VEHICLE_RANGES)) {
        if (b[key] === undefined) continue;
        const v = strictNum(b[key], min, max);
        if (v === null) return { error: `${id}.${key} must be ${min}–${max}.` };
        cur[key] = v;
      }
      if (b.label !== undefined) cur.label = String(b.label || '').trim().slice(0, 30) || cur.label;
      if (b.hint !== undefined) cur.hint = String(b.hint || '').trim().slice(0, 80);
      if (b.active !== undefined) cur.active = b.active === true;
      next.vehicles[id] = cur;
    }
    if (!RIDE_VEHICLES.some((id) => next.vehicles[id].active)) return { error: 'Keep at least one vehicle type active.' };
  }
  return { value: next };
}

/** يسجّل عمولة التطبيق على السائق بعد توصيل الطلب (مرة واحدة). */
function recordCommission(store, r) {
  if (!r || !r.driverId || r.commissionRecorded) return 0;
  const P = pricingOf(store);
  const cost = Number(r.finalCost ?? r.estimatedCost) || 0;
  const pct = Number(r.commissionPercent ?? P.commissionPercent) || 0;
  const amount = round2((cost * pct) / 100);
  r.commission = amount;
  r.commissionRecorded = true;
  if (amount <= 0) return 0;
  store.driverDues = store.driverDues && typeof store.driverDues === 'object' ? store.driverDues : {};
  const d = (store.driverDues[r.driverId] = store.driverDues[r.driverId] || { due: 0, total: 0, settled: 0, items: [] });
  d.due = round2(d.due + amount);
  d.total = round2(d.total + amount);
  d.items = [...d.items, { type: 'commission', requestId: r.id, amount, cost, percent: pct, at: new Date().toISOString() }].slice(-300);
  return amount;
}

function duesOf(store, driverId) {
  const d = ((store && store.driverDues) || {})[driverId];
  return d ? d.due : 0;
}

// ─────────── الخدمات: مشوار، توصيل طرد، نقل عفش وبضائع ───────────
const RIDE_SERVICES = ['ride', 'parcel', 'transport', 'delivery'];
const SERVICE_VEHICLES = {
  ride: RIDE_CLASSES,
  parcel: ['sedan', 'pickup', 'motorcycle'],
  transport: ['pickup', 'dyna', 'lorry', 'carCarrier'],
  // طلبات المطاعم والمتاجر والأغراض الصغيرة بين بائع ومشترٍ.
  delivery: ['motorcycle', 'sedan', 'pickup'],
};
// سيارات أكبر تؤدي الطلب نفسه. ما ليس هنا يحتاج نوعه بالضبط.
const ALSO_FITS = { motorcycle: ['sedan', 'comfort', 'family'], sedan: ['comfort', 'family'], comfort: ['family'] };
const vehicleFits = (kind, wanted) => !kind || kind === wanted || (ALSO_FITS[wanted] || []).includes(kind);

const MEDIA_URL = /^https:\/\/[^/\s]+\/api\/media\/[a-f0-9]{32}$/;

/** نوع الخدمة لطلب قديم أو جديد. */
function serviceOf(r) {
  if (r && RIDE_SERVICES.includes(r.service)) return r.service;
  return r && RIDE_CLASSES.includes(r.vehicle) ? 'ride' : 'transport';
}

const mediaList = (raw, max) =>
  (Array.isArray(raw) ? raw : [])
    .map((u) => String(u || '').trim())
    .filter((u) => MEDIA_URL.test(u))
    .slice(0, max);

const text = (v, max) => String(v === undefined || v === null ? '' : v).replace(/[\u0000-\u001f]/g, ' ').trim().slice(0, max);

/** بيانات الطرد: صور إجبارية، إفصاح عن المحتوى، وبيانات المستلم. */
function sanitizeParcel(raw, control) {
  const pick = (list, v, fallback) => [v, fallback, Object.keys(control.optionMap(list))[0]].find((x) => control.activeOption(list, x));
  const p = raw && typeof raw === 'object' ? raw : {};
  const contents = text(p.contents, 300);
  if (contents.length < 3) return { error: 'اكتب ما بداخل الطرد بوضوح.', code: 'PARCEL_CONTENTS' };
  const photos = mediaList(p.photos, 6);
  if (!photos.length) return { error: 'أضف صورة واحدة على الأقل للطرد.', code: 'PARCEL_PHOTOS' };
  if (p.declared !== true) return { error: 'أقرّ بأن الطرد لا يحتوي على ممنوعات.', code: 'PARCEL_DECLARATION' };
  const recipientName = text(p.recipientName, 80);
  const recipientPhone = text(p.recipientPhone, 20).replace(/[^\d+]/g, '');
  if (recipientName.length < 2) return { error: 'اكتب اسم المستلم.', code: 'PARCEL_RECIPIENT' };
  if (!/^\+?\d{7,15}$/.test(recipientPhone)) return { error: 'رقم جوال المستلم غير صحيح.', code: 'PARCEL_RECIPIENT' };
  const value = Number(p.declaredValue);
  return {
    value: {
      contents,
      category: pick('parcel.categories', p.category, 'other'),
      size: pick('parcel.sizes', p.size, 'small'),
      fragile: p.fragile === true,
      declaredValue: Number.isFinite(value) && value > 0 ? Math.min(Math.round(value), 1000000) : 0,
      photos,
      recipientName,
      recipientPhone,
      declared: true,
    },
  };
}

/** لوحة المركبة بأرقام موحدة وبلا رموز، أو فارغة إن لم يكن فيها رقم. */
function cleanPlate(raw) {
  const s = text(raw, 40)
    .replace(/[٠-٩]/g, (c) => String(c.charCodeAt(0) - 0x660))
    .replace(/[۰-۹]/g, (c) => String(c.charCodeAt(0) - 0x6f0))
    .replace(/[^0-9A-Za-z\u0621-\u064a -]/g, '')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, 20);
  return /\d/.test(s) ? s : '';
}

/** كود من 4 أرقام للاستلام أو التسليم. */
function newHandoverCode() {
  return String(require('crypto').randomInt(1000, 10000));
}

module.exports = {
  vehicleFits,
  RIDE_VEHICLES,
  RIDE_CLASSES,
  DEFAULT_RIDE_PRICING,
  pricingOf,
  quote,
  sanitizePricing,
  recordCommission,
  duesOf,
  directKm,
  RIDE_SERVICES,
  SERVICE_VEHICLES,
  serviceOf,
  sanitizeParcel,
  newHandoverCode,
  cleanPlate,
  mediaList,
};
