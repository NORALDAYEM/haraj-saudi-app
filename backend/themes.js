'use strict';
// مكتبة الثيمات: ثيمات ينشئها فريق الإدارة ويعدّلها ويجدولها، ويختار منها المستخدم.
const crypto = require('crypto');
const { FONTS } = require('./appearance_schema');
const { strictNum } = require('./control_schema');

const HEX = /^#[0-9a-fA-F]{6}$/;
// كل الألوان اختيارية عدا الأساسي في الوضع الفاتح: الفارغ يُشتق في التطبيق من اللون الأساسي.
const COLORS = {
  primary: 'اللون الأساسي', primaryLight: 'الأساسي الفاتح', primaryDark: 'الأساسي الداكن', accent: 'لون التمييز',
  gold: 'الذهبي', surface: 'الخلفية', card: 'البطاقات', inputFill: 'خانات الإدخال', ink: 'النصوص', muted: 'النصوص الثانوية', border: 'الحدود',
};
const BUTTONS = { '': 'من الاستوديو', filled: 'ممتلئ', soft: 'ناعم', outlined: 'بإطار' };
const builtin = (id, name, tagline, primary, primaryLight, primaryDark, accent) => ({
  id, name, tagline, builtin: true, enabled: true, light: { primary, primaryLight, primaryDark, accent }, dark: {}, style: {}, season: null,
});
const BUILTIN = [
  builtin('emerald', 'الزمردي', 'هوية حراج الأصلية', '#065F46', '#059669', '#064E3B', '#10B981'),
  builtin('royal', 'الأزرق الملكي', 'رسمي وهادئ', '#1E3A8A', '#2563EB', '#172554', '#3B82F6'),
  builtin('desert', 'الصحراوي', 'دافئ بلون الرمال', '#9A3412', '#C2410C', '#7C2D12', '#F97316'),
  builtin('burgundy', 'العنابي', 'فاخر وجريء', '#881337', '#BE123C', '#4C0519', '#F43F5E'),
  builtin('slate', 'الرمادي الفاخر', 'بسيط واحترافي', '#334155', '#475569', '#0F172A', '#14B8A6'),
];
const clone = (v) => JSON.parse(JSON.stringify(v));
const map = (v) => (v && typeof v === 'object' && !Array.isArray(v) ? v : {});

function sanitize(body, base) {
  const fail = (error) => ({ error });
  const t = clone(base);
  const text = (v, max) => String(v == null ? '' : v).replace(/[\u0000-\u001f\u007f]/g, ' ').trim().slice(0, max);
  if (body.name !== undefined) t.name = text(body.name, 30);
  if (!t.name || t.name.length < 2) return fail('اكتب اسم الثيم (حرفان على الأقل).');
  if (body.tagline !== undefined) t.tagline = text(body.tagline, 50);
  if (body.enabled !== undefined) {
    if (typeof body.enabled !== 'boolean') return fail('الإظهار: تشغيل أو إيقاف فقط.');
    t.enabled = body.enabled;
  }
  for (const mode of ['light', 'dark']) {
    if (body[mode] === undefined) continue;
    const out = {};
    for (const [k, v] of Object.entries(map(body[mode]))) {
      if (!Object.hasOwn(COLORS, k)) return fail('لون غير معروف.');
      if (v === '' || v == null) continue;
      if (!HEX.test(String(v))) return fail(`${COLORS[k]}: لون غير صالح.`);
      out[k] = String(v).toUpperCase();
    }
    t[mode] = out;
  }
  if (!t.light.primary) return fail('اختر اللون الأساسي.');
  if (body.style !== undefined) {
    const s = map(body.style);
    const out = {};
    if (s.buttonStyle) {
      if (!Object.hasOwn(BUTTONS, s.buttonStyle)) return fail('شكل الأزرار غير صالح.');
      out.buttonStyle = s.buttonStyle;
    }
    if (s.fontFamily) {
      if (!Object.hasOwn(FONTS, s.fontFamily)) return fail('الخط غير متوفر في التطبيق.');
      out.fontFamily = s.fontFamily;
    }
    for (const [k, label] of [['buttonRadius', 'استدارة الأزرار'], ['cardRadius', 'استدارة البطاقات']]) {
      if (s[k] === undefined || s[k] === null) continue;
      const n = strictNum(s[k], 0, 60);
      if (n === null) return fail(`${label}: القيمة من 0 إلى 60.`);
      out[k] = n;
    }
    t.style = out;
  }
  if (body.season !== undefined) {
    if (body.season === null) t.season = null;
    else {
      const s = map(body.season);
      const from = Date.parse(s.from);
      const to = Date.parse(s.to);
      if (!from || !to || to <= from) return fail('موعد الثيم الموسمي: النهاية يجب أن تكون بعد البداية.');
      t.season = { from: new Date(from).toISOString(), to: new Date(to).toISOString(), force: s.force === true };
    }
  }
  return { value: t };
}

function registerThemeRoutes(app, { store, saveStore, adminApi, events }) {
  const { requirePerm, audit } = adminApi;
  function list() {
    if (!Array.isArray(store.themes)) store.themes = clone(BUILTIN);
    // الجاهزة لا تختفي: النسخ القديمة من التطبيق تعرفها بمعرّفاتها.
    for (const b of BUILTIN) if (!store.themes.some((t) => t.id === b.id)) store.themes.push(clone(b));
    return store.themes;
  }
  list();
  events.on('store.loaded', list);

  const defaultId = () => (list().some((t) => t.id === store.appearance.defaultPreset) ? store.appearance.defaultPreset : 'emerald');
  /** الثيم الموسمي الساري الآن؛ عند التداخل يُقدَّم الأحدث بداية. */
  function seasonal(now = Date.now()) {
    return list()
      .filter((t) => t.enabled && t.season && Date.parse(t.season.from) <= now && Date.parse(t.season.to) > now)
      .sort((a, b) => Date.parse(b.season.from) - Date.parse(a.season.from))[0] || null;
  }
  const publicConfig = () => {
    const s = seasonal();
    return {
      items: list().filter((t) => t.enabled || t.id === defaultId()).map(({ id, name, tagline, light, dark, style }) => ({ id, name, tagline, light, dark, style })),
      defaultId: defaultId(),
      season: s ? { id: s.id, force: s.season.force, to: s.season.to } : null,
    };
  };
  const view = () => {
    const s = seasonal();
    return { ok: true, themes: list(), defaultId: defaultId(), seasonalId: s ? s.id : null, allowUserThemeChange: store.appearance.allowUserThemeChange !== false, options: { colors: COLORS, buttons: BUTTONS, fonts: { '': 'خط التطبيق', ...FONTS } } };
  };
  const perm = requirePerm('themes.manage');
  const done = (req, res, action, details, status = 200) => {
    audit(req, action, details);
    saveStore(store);
    res.status(status).json(view());
  };
  const find = (req, res) => {
    const t = list().find((x) => x.id === String(req.params.id));
    if (!t) res.status(404).json({ error: 'الثيم غير موجود.', code: 'NOT_FOUND' });
    return t;
  };

  app.get('/api/admin/themes', requirePerm('themes.manage', 'themes.default', 'themes.delete'), (req, res) => res.json(view()));
  app.post('/api/admin/themes', perm, (req, res) => {
    if (list().length >= 40) return res.status(409).json({ error: 'الحد الأقصى 40 ثيماً. احذف ثيماً لا تحتاجه.', code: 'LIMIT' });
    const r = sanitize(req.body || {}, { id: `t${crypto.randomBytes(5).toString('hex')}`, name: '', tagline: '', builtin: false, enabled: true, light: {}, dark: {}, style: {}, season: null });
    if (r.error) return res.status(400).json({ error: r.error, code: 'INVALID_INPUT' });
    list().push(r.value);
    done(req, res, 'theme.create', { id: r.value.id, name: r.value.name }, 201);
  });
  app.put('/api/admin/themes/order', perm, (req, res) => {
    const ids = (req.body || {}).ids;
    const items = list();
    if (!Array.isArray(ids) || ids.length !== items.length || new Set(ids).size !== ids.length || !ids.every((id) => items.some((t) => t.id === id))) {
      return res.status(409).json({ error: 'تغيّرت القائمة. حدّث الصفحة ثم أعد الترتيب.', code: 'CONFLICT' });
    }
    store.themes = ids.map((id) => items.find((t) => t.id === id));
    done(req, res, 'theme.order', { count: ids.length });
  });
  app.put('/api/admin/themes/:id', perm, (req, res) => {
    const t = find(req, res);
    if (!t) return;
    const r = sanitize(req.body || {}, t);
    if (r.error) return res.status(400).json({ error: r.error, code: 'INVALID_INPUT' });
    if (!r.value.enabled && t.id === defaultId()) return res.status(409).json({ error: 'هذا الثيم الافتراضي. اختر ثيماً افتراضياً آخر قبل إخفائه.', code: 'CONFLICT' });
    Object.assign(t, r.value);
    done(req, res, 'theme.update', { id: t.id, name: t.name, fields: Object.keys(req.body || {}) });
  });
  app.post('/api/admin/themes/:id/default', requirePerm('themes.default'), (req, res) => {
    const t = find(req, res);
    if (!t) return;
    t.enabled = true;
    store.appearance.defaultPreset = t.id;
    done(req, res, 'theme.default', { id: t.id, name: t.name });
  });
  app.post('/api/admin/themes/:id/reset', perm, (req, res) => {
    const t = find(req, res);
    if (!t) return;
    const b = BUILTIN.find((x) => x.id === t.id);
    if (!b) return res.status(409).json({ error: 'الإرجاع للثيمات الجاهزة فقط.', code: 'CONFLICT' });
    Object.assign(t, clone(b));
    done(req, res, 'theme.reset', { id: t.id });
  });
  app.delete('/api/admin/themes/:id', requirePerm('themes.delete'), (req, res) => {
    const t = find(req, res);
    if (!t) return;
    if (t.builtin) return res.status(409).json({ error: 'الثيمات الجاهزة لا تُحذف، ويمكنك إخفاؤها.', code: 'CONFLICT' });
    if (t.id === defaultId()) return res.status(409).json({ error: 'هذا الثيم الافتراضي. اختر ثيماً افتراضياً آخر قبل حذفه.', code: 'CONFLICT' });
    store.themes = list().filter((x) => x !== t);
    done(req, res, 'theme.delete', { id: t.id, name: t.name });
  });

  /** خيارات «هوية الألوان» في الاستوديو تتبع المكتبة. */
  const options = () => Object.fromEntries(list().map((t) => [t.id, t.name]));
  return { publicConfig, options };
}

module.exports = { registerThemeRoutes, BUILTIN };
