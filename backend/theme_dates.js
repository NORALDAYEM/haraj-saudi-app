'use strict';
// مواعيد المناسبات السنوية: الهجرية بتقويم أم القرى، والأيام الوطنية بتاريخها الميلادي، وكلها بتوقيت الرياض.
const { NATIONAL } = require('./theme_library');

const DAY = 86400000;
const OCCASIONS = {
  ramadan: 'شهر رمضان', eid_fitr: 'عيد الفطر (5 أيام)', hajj: 'موسم الحج (1 إلى 8 ذو الحجة)', eid_adha: 'عرفة وعيد الأضحى (9 إلى 13 ذو الحجة)',
  national: 'اليوم الوطني للدولة (3 أيام)', founding: 'يوم التأسيس السعودي (3 أيام)',
};
const hijriFormat = new Intl.DateTimeFormat('en-u-ca-islamic-umalqura-nu-latn', { timeZone: 'Asia/Riyadh', year: 'numeric', month: 'numeric', day: 'numeric' });
/** منتصف ليل اليوم في الرياض. */
const midnight = (ms) => Math.floor((ms + 3 * 3600000) / DAY) * DAY - 3 * 3600000;
function hijri(ms) {
  const p = Object.fromEntries(hijriFormat.formatToParts(ms).map((x) => [x.type, x.value]));
  return { month: Number(p.month), day: Number(p.day) };
}
const HIJRI = {
  ramadan: ({ month }) => month === 9,
  eid_fitr: ({ month, day }) => month === 10 && day <= 5,
  hajj: ({ month, day }) => month === 12 && day <= 8,
  eid_adha: ({ month, day }) => month === 12 && day >= 9 && day <= 13,
};
const cache = new Map();

/** الموعد الجاري أو القادم للمناسبة: `{ from, to }` بالميلي ثانية، أو null لدولة بلا يوم وطني مسجّل. */
function windowOf(when, country, now = Date.now()) {
  const start = midnight(now);
  if (when === 'national' || when === 'founding') {
    const at = when === 'founding' ? '02-22' : NATIONAL[country];
    if (!at) return null;
    for (const y of [-1, 0, 1]) {
      const day = Date.parse(`${new Date(start).getUTCFullYear() + y}-${at}T00:00:00+03:00`);
      if (day + 2 * DAY > now) return { from: day - DAY, to: day + 2 * DAY };
    }
    return null;
  }
  const is = HIJRI[when];
  if (!is) return null;
  const key = `${when}|${start}`;
  if (cache.has(key)) return cache.get(key);
  if (cache.size > 40) cache.clear();
  const at = (i) => is(hijri(start + i * DAY + DAY / 2));
  let a = 0;
  if (at(0)) while (at(a - 1)) a--;
  else while (a < 400 && !at(a)) a++;
  let b = Math.max(a, 0);
  while (at(b)) b++;
  const w = { from: start + a * DAY, to: start + b * DAY };
  cache.set(key, w);
  return w;
}

module.exports = { OCCASIONS, windowOf, isOccasion: (v) => Object.hasOwn(OCCASIONS, v) };
