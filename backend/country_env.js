'use strict';
// بيئة كل دولة: طبقة فوق إعدادات «كل الدول». ما لم يُخصّص للدولة يتبع الأساس دائماً.
// الدولة الحالية تُحمل مع الطلب نفسه، فتقرأ كل وحدة قيمة دولتها بلا تمرير معامل، والمهام الدورية تقرأ الأساس.
const { AsyncLocalStorage } = require('async_hooks');
const { own } = require('./safe');

const BOXES = ['values', 'texts', 'styles', 'layouts', 'options', 'content', 'pages'];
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

/** صفحة تُحفظ كاملة (المحتوى، الخلفيات الحية، الأذونات...) كما تراها الدولة الحالية: ما خصصته فوق «كل الدول». */
function pageOf(store, name) {
  const layer = layerOf(store);
  const mine = layer && isObj(layer.pages) && own(layer.pages, name);
  const base = PAGES[name].base(store) || {};
  return isObj(mine) ? { ...base, ...mine } : base;
}
/** الصفحات التي تُحفظ لدولة وحدها، وصلاحية كل منها، ومكان قيمتها لكل الدول. */
const PAGES = {
  content: { title: 'البنرات وبيانات التواصل', perm: 'content.edit', base: (s) => s.content },
  ui: { title: 'النصوص وإظهار العناصر', perm: 'texts.edit', base: (s) => (s.content || {}).ui },
  ambience: { title: 'الخلفيات الحية', perm: 'ambience.manage', base: (s) => s.ambience },
  appPermissions: { title: 'أذونات الجهاز', perm: 'appPermissions.manage', base: (s) => s.appPermissions },
  messageControl: { title: 'رسائل التطبيق القصيرة', perm: 'messages.edit', base: (s) => s.messageControl },
  ridePricing: { title: 'أسعار المركبات', perm: 'ridePricing.edit', base: (s) => s.ridePricing },
  soundEvents: { title: 'أصوات الأحداث', perm: 'sounds.manage', base: (s) => (s.sounds || {}).events },
};

module.exports = { PAGES, pageOf, BOXES, countryNow, inCountry, layerOf, settingsOf };
