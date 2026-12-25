'use strict';
// الثيمات الجاهزة: كل ثيم بألوانه (فاتح وداكن) وخلفيته الحقيقية وحركته وأيقوناته. التعديلات تُحفظ في store.themes.
// صور الخلفيات ومقاييس وضوحها في theme_scenes/scenes.json، وتُختبر قراءة النصوص فوقها في test/themes.test.js.
const SCENES = require('./theme_scenes/scenes.json');
const NAMES = new Map(require('./countries.json').map((c) => [c.iso, c.name]));

const GROUPS = { basic: 'أساسية', luxury: 'فاخرة', country: 'معالم الدول', flag: 'أعلام الدول', nature: 'طبيعة', business: 'تجارية', occasion: 'مناسبات' };
const scenes = new Map(SCENES.map((s) => [s.id, s]));

const rgb = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16));
const hex = (c) => `#${c.map((v) => Math.round(Math.max(0, Math.min(255, v))).toString(16).padStart(2, '0')).join('')}`.toUpperCase();
const mix = (a, b, t) => hex(rgb(a).map((v, i) => v + (rgb(b)[i] - v) * t));

const luminance = (h) => {
  const [r, g, b] = rgb(h).map((v) => (v / 255 <= 0.03928 ? v / 255 / 12.92 : ((v / 255 + 0.055) / 1.055) ** 2.4));
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
};
/** الدرجة بين لونين عند إضاءة محددة: فيبقى النص الأبيض مقروءاً فوقها، وتُرى هي فوق البطاقات. */
function shade(from, to, target) {
  let a = 0, b = 1;
  for (let i = 0; i < 18; i++) {
    const m = (a + b) / 2;
    if (luminance(mix(from, to, m)) < target) a = m;
    else b = m;
  }
  return mix(from, to, a);
}

/**
 * ثيم كامل من ثلاثة ألوان: الأساسي داكن بما يكفي لنص أبيض فوقه، والتمييز فاتح يصلح أساسياً في الوضع الداكن.
 * الأرضيات والبطاقات والحدود مشتقة من درجة الثيم نفسها فلا يتعارض لون مع آخر.
 */
function theme(group, id, name, tagline, primary, accent, gold, o = {}) {
  const s = scenes.get(id);
  const tone = primary;
  const light = {
    primary, primaryLight: shade(primary, accent, 0.17), primaryDark: mix(primary, '#000000', 0.38), accent: shade(primary, accent, 0.26), gold: mix(gold, '#000000', 0.32),
    surface: mix('#FFFFFF', tone, 0.05), card: '#FFFFFF', inputFill: mix('#FFFFFF', tone, 0.03),
    ink: mix('#0B1220', tone, 0.12), muted: mix('#3F4857', tone, 0.18), border: mix('#FFFFFF', tone, 0.16),
  };
  const dark = {
    primary: shade(primary, accent, 0.18), primaryLight: shade(primary, accent, 0.24), primaryDark: mix(primary, '#000000', 0.45), accent, gold: mix(gold, '#FFFFFF', 0.15),
    surface: mix('#070A12', tone, 0.14), card: mix('#111725', tone, 0.2), inputFill: mix('#171E2E', tone, 0.22),
    ink: '#F4F6FA', muted: '#C3CBD8', border: mix('#2A3345', tone, 0.3),
  };
  return {
    id, name, tagline, builtin: true, enabled: true, group, country: o.country || '', light, dark,
    style: { topSkin: 'theme', ...(o.style || {}), ...(o.icons ? { iconStyle: o.icons } : {}) },
    season: null,
    yearly: o.when ? { when: o.when, on: true, force: false } : null,
    scene: {
      image: s ? `scene:${id}` : '', video: s && s.video ? `scene:${id}` : '', motion: o.motion || 'zoom',
      effect: o.effect || '', density: o.density || 26, speed: o.speed || 0.7, color: o.color || '',
      shadeLight: s ? s.shadeLight : 70, shadeDark: s ? s.shadeDark : 65, card: 90, blur: 0,
    },
  };
}
const old = (id, name, tagline, primary, primaryLight, primaryDark, accent) => ({
  id, name, tagline, builtin: true, enabled: true, group: 'basic', country: '', light: { primary, primaryLight, primaryDark, accent }, dark: {}, style: {}, season: null, yearly: null, scene: null,
});

/** يوم الدولة الوطني: شهر-يوم، ويظهر لأهل الدولة وحدهم. */
const NATIONAL = { SA: '09-23', AE: '12-02', KW: '02-25', QA: '12-18', BH: '12-16', OM: '11-20', EG: '07-23', JO: '05-25', YE: '05-22', IQ: '10-03', LB: '11-22', PS: '11-15', SD: '01-01', MA: '11-18', DZ: '11-01', TN: '03-20', LY: '12-24', TR: '10-29', PK: '08-14', IN: '08-15', US: '07-04' };
const land = (cc, id, tagline, primary, accent, gold, o = {}) =>
  theme('country', id, NAMES.get(cc), tagline, primary, accent, gold, { country: cc, when: NATIONAL[cc] ? 'national' : null, ...o });

/** ثيم من ألوان علم الدولة: العلم كاملاً على حرير، وفيديو يرفرف فيه. يومها الوطني لثيم معالمها وحده فلا يتنافسان. */
const flag = (cc, primary, accent) =>
  theme('flag', `flag-${cc.toLowerCase()}`, `علم ${NAMES.get(cc)}`, 'حرير وذهب بألوان العلم', primary, accent, '#E3BE62', { country: cc, motion: 'none' });

const BUILTIN = [
  old('emerald', 'الزمردي', 'هوية حراج الأصلية', '#065F46', '#059669', '#064E3B', '#10B981'),
  old('royal', 'الأزرق الملكي', 'رسمي وهادئ', '#1E3A8A', '#2563EB', '#172554', '#3B82F6'),
  old('desert', 'الصحراوي', 'دافئ بلون الرمال', '#9A3412', '#C2410C', '#7C2D12', '#F97316'),
  old('burgundy', 'العنابي', 'فاخر وجريء', '#881337', '#BE123C', '#4C0519', '#F43F5E'),
  old('slate', 'الرمادي الفاخر', 'بسيط واحترافي', '#334155', '#475569', '#0F172A', '#14B8A6'),
  ...require('./theme_catalog')({ theme, land, flag }),
];

module.exports = { luminance, BUILTIN, GROUPS, SCENES, scenes, NATIONAL };
