'use strict';
// سعر التمييز ومدته. الخادم هو من يحسب؛ والتطبيق يعرض النتيجة بالمعادلة نفسها (HarajState.featureCost).
const KINDS = {
  listing: { cost: 'featuredAdCostCoins', days: 'featuredDurationDays', day: 'feature.dayCostCoins' },
  job: { cost: 'jobFeatureCostCoins', days: 'jobFeatureDays', day: 'feature.jobDayCostCoins' },
};
const DEFAULTS = { jobFeatureCostCoins: 30 };

/** بلا days (النسخ القديمة): الباقة الثابتة. مع days: سعر اليوم × الأيام ضمن حدود الإدارة. */
function featurePrice({ control, rules }, kind, body) {
  const k = KINDS[kind];
  const n = (v, d) => (Number.isFinite(Number(v)) && v !== null && v !== '' && v !== undefined ? Math.max(0, Math.round(Number(v))) : d);
  const base = n(rules[k.cost], DEFAULTS[k.cost] || 0);
  const span = Math.max(1, n(rules[k.days], 7));
  const b = body && typeof body === 'object' ? body : {};
  const asked = b.featuredDays;
  if (asked === undefined || asked === null || !control.get('feature.freeDays')) return { cost: base, days: span };
  const min = control.get('feature.minDays');
  const max = control.get('feature.maxDays');
  if (typeof asked !== 'number' || !Number.isInteger(asked) || asked < min || asked > max) {
    return { status: 400, code: 'INVALID_INPUT', error: `مدة التمييز من ${min} إلى ${max} يوماً.` };
  }
  const day = control.get(k.day);
  const cost = day > 0 ? day * asked : Math.ceil((base * asked) / span);
  // السعر الذي وافق عليه المستخدم: إن رفعته الإدارة قبل الضغط لا يُخصم الجديد دون علمه.
  if (typeof b.maxCost === 'number' && cost > b.maxCost) return { status: 409, code: 'PRICE_CHANGED', error: `تغيّر السعر إلى ${cost} عملة. راجعه ثم أعد المحاولة.` };
  return { cost, days: asked };
}

module.exports = { featurePrice };
