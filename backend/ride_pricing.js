'use strict';
// تسعير مشوار السيارة من السيرفر (لا يُقبل سعر من التطبيق):
// أجرة أساسية + سعر الكيلو حسب نوع السيارة، بحد أدنى، والدفع كاش عند الاستلام.
// التطبيق يأخذ عمولة فقط تُسجَّل مستحقات على السائق بعد التوصيل.

const RIDE_VEHICLES = ['sedan', 'pickup', 'dyna', 'lorry', 'carCarrier'];

const DEFAULT_RIDE_PRICING = {
  vehicles: {
    sedan: { label: 'سيارة صغيرة', hint: 'مشاوير وتوصيل أغراض خفيفة', base: 10, perKm: 2, minFare: 15, active: true },
    pickup: { label: 'ونيت', hint: 'أغراض صغيرة وأجهزة وكراتين', base: 80, perKm: 3, minFare: 90, active: true },
    dyna: { label: 'دينا', hint: 'أثاث غرفة أو مجلس، ثلاجة، غسالة', base: 150, perKm: 4, minFare: 170, active: true },
    lorry: { label: 'لوري', hint: 'عفش بيت كامل وحمولات كبيرة', base: 300, perKm: 6, minFare: 330, active: true },
    carCarrier: { label: 'سطحة', hint: 'نقل السيارات والمعدات', base: 200, perKm: 5, minFare: 220, active: true },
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
const VEHICLE_RANGES = { base: [0, 10000], perKm: [0, 500], minFare: [0, 20000] };

const round = (v, step) => Math.round(v / step) * step;
const round2 = (v) => Math.round(v * 100) / 100;

function pricingOf(store) {
  const saved = (store && store.ridePricing) || {};
  const vehicles = {};
  for (const id of RIDE_VEHICLES) {
    vehicles[id] = { ...DEFAULT_RIDE_PRICING.vehicles[id], ...((saved.vehicles || {})[id] || {}) };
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
    const v = Number(body[key]);
    if (!Number.isFinite(v) || v < min || v > max) return { error: `${key} must be ${min}–${max}.` };
    next[key] = v;
  }
  if (body.vehicles && typeof body.vehicles === 'object') {
    for (const id of RIDE_VEHICLES) {
      const b = body.vehicles[id];
      if (!b || typeof b !== 'object') continue;
      const cur = { ...next.vehicles[id] };
      for (const [key, [min, max]] of Object.entries(VEHICLE_RANGES)) {
        if (b[key] === undefined) continue;
        const v = Number(b[key]);
        if (!Number.isFinite(v) || v < min || v > max) return { error: `${id}.${key} must be ${min}–${max}.` };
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

module.exports = { RIDE_VEHICLES, DEFAULT_RIDE_PRICING, pricingOf, quote, sanitizePricing, recordCommission, duesOf, directKm };
