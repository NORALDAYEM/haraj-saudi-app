'use strict';
// إضافات إشعار الإدارة: أين يظهر، ونغمته ولونه وتأثيره وأزراره وشكل البطاقة.
const { TILE_SCREENS } = require('./control_content');

const EFFECT_LABELS = { snow: 'ثلج', stars: 'نجوم', confetti: 'قصاصات احتفال', bubbles: 'فقاعات', hearts: 'قلوب', rain: 'مطر', leaves: 'أوراق شجر', sparkles: 'بريق', balloons: 'بالونات', lanterns: 'فوانيس' };
const has = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
const clean = (v, max) => (typeof v === 'string' ? v.replace(/[\u0000-\u001f\u007f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max) : '');

/** يعيد {value} أو {error}. */
function readExtras(b, { toneOk, categoryIds }) {
  const scope = b.scope === undefined ? 'all' : b.scope;
  if (scope !== 'all' && scope !== 'bell') return { error: 'اختر مكان ظهور الإشعار.' };
  const tone = clean(b.tone, 20);
  if (tone && !toneOk(tone)) return { error: 'النغمة غير موجودة.' };
  const color = clean(b.color, 7);
  if (color && !/^#[0-9a-fA-F]{6}$/.test(color)) return { error: 'اللون غير صالح.' };
  const effect = clean(b.effect, 20);
  if (effect && !has(EFFECT_LABELS, effect)) return { error: 'التأثير غير معروف.' };
  const buttons = [];
  for (const raw of (Array.isArray(b.buttons) ? b.buttons : []).slice(0, 3)) {
    const x = raw && typeof raw === 'object' ? raw : {};
    const text = clean(x.text, 30);
    const value = clean(x.value, 300);
    if (!text) return { error: 'اكتب نص كل زر.' };
    const ok = x.action === 'screen' ? has(TILE_SCREENS, value)
      : x.action === 'listing' ? /^[A-Za-z0-9_-]{3,64}$/.test(value)
        : x.action === 'category' ? categoryIds.has(value)
          : x.action === 'url' ? /^https:\/\/\S+$/.test(value) : false;
    if (!ok) return { error: `اختر وجهة صحيحة للزر «${text}».` };
    buttons.push({ text, action: x.action, value });
  }
  return { value: { scope, layout: b.layout === 'ad' ? 'ad' : 'normal', ...(tone ? { tone } : {}), ...(color ? { color } : {}), ...(effect ? { effect } : {}), ...(buttons.length ? { buttons } : {}) } };
}

module.exports = { readExtras, EFFECT_LABELS };
