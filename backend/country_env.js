'use strict';
// بيئة كل دولة: طبقة فوق إعدادات «كل الدول». ما لم يُخصّص للدولة يتبع الأساس دائماً.
// الدولة الحالية تُحمل مع الطلب نفسه، فتقرأ كل وحدة قيمة دولتها بلا تمرير معامل، والمهام الدورية تقرأ الأساس.
const { AsyncLocalStorage } = require('async_hooks');
const { own } = require('./safe');

const BOXES = ['values', 'texts', 'styles', 'layouts', 'options', 'content'];
const current = new AsyncLocalStorage();
const isObj = (v) => Boolean(v) && typeof v === 'object' && !Array.isArray(v);

const countryNow = () => current.getStore() || '';
/** ينفّذ [fn] داخل بيئة الدولة، والقيمة الفارغة تعني «كل الدول». */
const inCountry = (cc, fn) => current.run(String(cc || '').toUpperCase(), fn);
/** ما خُصّص للدولة الحالية، أو null. */
const layerOf = (store, cc = countryNow()) => (cc && isObj(store.countryControl) && own(store.countryControl, cc)) || null;

/** إعدادات محفوظة خارج مركز التحكم (appConfig وpricingRules وridePricing) كما تراها الدولة الحالية. */
function settingsOf(store, name) {
  const base = store[name] || {};
  const layer = layerOf(store);
  const mine = layer && isObj(layer.values) ? Object.entries(layer.values).filter(([k]) => k.startsWith(`${name}.`)) : [];
  return mine.length ? { ...base, ...Object.fromEntries(mine.map(([k, v]) => [k.slice(name.length + 1), v])) } : base;
}

module.exports = { BOXES, countryNow, inCountry, layerOf, settingsOf };
