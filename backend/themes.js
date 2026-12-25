'use strict';
// مكتبة الثيمات: ثيمات ينشئها فريق الإدارة ويعدّلها ويجدولها، ويختار منها المستخدم.
const { own } = require('./safe');
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const express = require('express');
const { FONTS } = require('./appearance_schema');
const { strictNum } = require('./control_schema');
const { BUILTIN, GROUPS, scenes } = require('./theme_library');
const { OCCASIONS, windowOf, isOccasion } = require('./theme_dates');
const COUNTRY = new Map(require('./countries.json').map((c) => [c.iso, c.name]));

const HEX = /^#[0-9a-fA-F]{6}$/;
// كل الألوان اختيارية عدا الأساسي في الوضع الفاتح: الفارغ يُشتق في التطبيق من اللون الأساسي.
const COLORS = {
  primary: 'اللون الأساسي', primaryLight: 'الأساسي الفاتح', primaryDark: 'الأساسي الداكن', accent: 'لون التمييز',
  gold: 'الذهبي', surface: 'الخلفية', card: 'البطاقات', inputFill: 'خانات الإدخال', ink: 'النصوص', muted: 'النصوص الثانوية', border: 'الحدود',
};
const BUTTONS = { '': 'من الاستوديو', filled: 'ممتلئ', soft: 'ناعم', outlined: 'بإطار' };
const clone = (v) => JSON.parse(JSON.stringify(v));
// أنماط الشريطين نفسها في قسم «الشريطان العلوي والسفلي»؛ الفارغ يتبعه.
const SKINS = {
  theme: 'لون الثيم', navy: 'كحلي داكن', glass: 'زجاجي شفاف', pearl: 'لؤلؤي', night: 'ليلي أسود', royal: 'كحلي ملكي', emerald: 'زمردي', ruby: 'ياقوتي', amethyst: 'بنفسجي ملكي',
  ocean: 'أزرق بحري', coffee: 'قهوة عربية', gold: 'ذهب مصقول', rose: 'ذهب وردي', steel: 'فضي معدني', carbon: 'كربوني', neon: 'نيون مضيء',
};
const ICONS = { classic: 'بلون الثيم', color: 'مجسّمة ملوّنة' };
const MOTIONS = { none: 'ثابتة', zoom: 'تكبير بطيء', pan: 'انزلاق جانبي', float: 'طفو هادئ' };
const EFFECTS = {
  snow: 'ثلج', stars: 'نجوم', sparkles: 'لمعان', crescents: 'أهلّة', fanous: 'فوانيس رمضان', petals: 'بتلات ورد', leaves: 'أوراق', bubbles: 'فقاعات', fireflies: 'يراعات مضيئة',
  sand: 'رمال', rain: 'مطر', confetti: 'قصاصات احتفال', hearts: 'قلوب', balloons: 'بالونات',
};
const LIMIT = 200;
const HTTPS = /^https:\/\/[^\s"'<>]{4,290}$/;
/** حدود خانات الخلفية: [من، إلى، الاسم]. */
const SCENE_NUMS = {
  density: [5, 120, 'كثافة التأثير'], speed: [0.2, 3, 'سرعة الحركة'], shadeLight: [0, 95, 'تغطية الصورة في الوضع الفاتح'], shadeDark: [0, 95, 'تغطية الصورة في الوضع الداكن'],
  card: [55, 100, 'وضوح البطاقات'], blur: [0, 20, 'تمويه الصورة'],
};
const SCENE_BASE = { image: '', video: '', motion: 'none', effect: '', density: 26, speed: 0.7, color: '', shadeLight: 70, shadeDark: 65, card: 90, blur: 0 };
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
    for (const [k, list, label] of [['topSkin', SKINS, 'نمط الشريط العلوي'], ['navSkin', SKINS, 'نمط الشريط السفلي'], ['iconStyle', ICONS, 'الأيقونات']]) {
      if (!s[k]) continue;
      if (!Object.hasOwn(list, s[k])) return fail(`${label}: اختر من القائمة.`);
      out[k] = s[k];
    }
    for (const [k, label] of [['buttonRadius', 'استدارة الأزرار'], ['cardRadius', 'استدارة البطاقات']]) {
      if (s[k] === undefined || s[k] === null) continue;
      const n = strictNum(s[k], 0, 60);
      if (n === null) return fail(`${label}: القيمة من 0 إلى 60.`);
      out[k] = n;
    }
    t.style = out;
  }
  if (body.group !== undefined) {
    if (!Object.hasOwn(GROUPS, body.group)) return fail('اختر قسم الثيم من القائمة.');
    t.group = body.group;
  }
  if (body.country !== undefined) {
    if (body.country && !COUNTRY.has(body.country)) return fail('الدولة غير صحيحة.');
    t.country = body.country || '';
  }
  if (body.scene !== undefined) {
    if (body.scene === null) t.scene = null;
    else {
      const s = map(body.scene);
      const out = { ...SCENE_BASE };
      for (const [k, label] of [['image', 'صورة الخلفية'], ['video', 'فيديو الخلفية']]) {
        const v = String(s[k] || '');
        const known = v.startsWith('scene:') && scenes.has(v.slice(6)) && (k === 'image' || scenes.get(v.slice(6)).video);
        if (v && !known && !HTTPS.test(v)) return fail(`${label}: اختر الملف من المخزن.`);
        out[k] = v;
      }
      if (s.motion) {
        if (!Object.hasOwn(MOTIONS, s.motion)) return fail('حركة الخلفية: اختر من القائمة.');
        out.motion = s.motion;
      }
      if (s.effect) {
        if (!Object.hasOwn(EFFECTS, s.effect)) return fail('التأثير المتحرك: اختر من القائمة.');
        out.effect = s.effect;
      }
      if (s.color) {
        if (!HEX.test(String(s.color))) return fail('لون التأثير غير صالح.');
        out.color = String(s.color).toUpperCase();
      }
      for (const [k, [min, max, label]] of Object.entries(SCENE_NUMS)) {
        if (s[k] === undefined || s[k] === null) continue;
        const n = strictNum(s[k], min, max);
        if (n === null) return fail(`${label}: القيمة من ${min} إلى ${max}.`);
        out[k] = n;
      }
      t.scene = out;
    }
  }
  if (body.yearly !== undefined) {
    if (body.yearly === null) t.yearly = null;
    else {
      const y = map(body.yearly);
      if (!isOccasion(y.when)) return fail('اختر المناسبة من القائمة.');
      t.yearly = { when: y.when, on: y.on !== false, force: y.force === true };
    }
  }
  if (t.yearly && t.yearly.when === 'national' && !windowOf('national', t.country)) return fail('اختر دولة لها يوم وطني مسجّل حتى يظهر الثيم في موعده.');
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

const DIR = path.join(__dirname, 'theme_scenes');
const mediaId = (kind, id) => crypto.createHash('md5').update(`theme-${kind}:${id}`).digest('hex');
/** رابط الخلفية: من المخزن السحابي، وإلى أن تُنسخ إليه فمن ملفها المرفق مع الخادم. */
function sceneUrl(ref, kind, library) {
  if (!ref || !ref.startsWith('scene:')) return ref || '';
  const id = mediaId(kind, ref.slice(6));
  return library && library[id] ? `/api/media/${id}` : `/theme-scenes/${kind === 'video' ? 'videos' : 'images'}/${ref.slice(6)}.${kind === 'video' ? 'mp4' : 'webp'}`;
}

/** ينسخ خلفيات الثيمات إلى المخزن السحابي مرة واحدة في الخلفية، فتظهر أيضاً في المكتبة لاستعمالها في ثيم آخر. */
async function storeThemeScenes({ store, storage, saveStore, items = [...scenes.values()], dir = DIR }) {
  const names = new Map(BUILTIN.map((t) => [t.id, t.name]));
  let count = 0;
  for (const s of items) {
    for (const [kind, folder, ext, mime] of [['image', 'images', 'webp', 'image/webp'], ...(s.video ? [['video', 'videos', 'mp4', 'video/mp4']] : [])]) {
      if (!storage.objectStore()) return count;
      const id = mediaId(kind, s.id);
      if (store.mediaLibrary[id]) continue;
      const buf = await fs.promises.readFile(path.join(dir, folder, `${s.id}.${ext}`));
      await storage.deleteMedia(id).catch(() => false);
      await storage.putImage(id, 'lib:themes', mime, buf);
      const at = new Date().toISOString();
      store.mediaLibrary[id] = { id, url: `/api/media/${id}`, mime, kind, bytes: buf.length, name: names.get(s.id) || s.id, folder: 'خلفيات الثيمات', tags: [], by: 'التطبيق', createdAt: at, updatedAt: at };
      count++;
    }
  }
  if (count) saveStore(store);
  return count;
}

function registerThemeRoutes(app, { store, saveStore, adminApi, events, countryNow = () => '' }) {
  app.use('/theme-scenes', express.static(DIR, { index: false, extensions: false, maxAge: '30d', setHeaders: (res) => res.set('Cross-Origin-Resource-Policy', 'cross-origin') }));
  const { requirePerm, audit } = adminApi;
  function list() {
    if (!Array.isArray(store.themes)) store.themes = clone(BUILTIN);
    // الجاهزة لا تختفي: النسخ القديمة من التطبيق تعرفها بمعرّفاتها.
    const have = new Map(store.themes.map((t) => [t.id, t]));
    for (const b of BUILTIN) {
      const t = have.get(b.id);
      if (!t) store.themes.push(clone(b));
      else if (t.group === undefined) Object.assign(t, { group: b.group, country: b.country, scene: b.scene, yearly: b.yearly });
    }
    for (const t of store.themes) if (t.group === undefined) Object.assign(t, { group: 'basic', country: '', scene: null, yearly: null });
    return store.themes;
  }
  list();
  events.on('store.loaded', list);

  const defaultId = () => (list().some((t) => t.id === store.appearance.defaultPreset) ? store.appearance.defaultPreset : 'emerald');
  /** موعد ظهور الثيم وحده: المكتوب بتاريخه، أو السنوي في موعده من كل عام. */
  const seasonOf = (t, now) => {
    if (t.season) return { from: Date.parse(t.season.from), to: Date.parse(t.season.to), force: t.season.force, dated: true };
    if (!t.yearly || !t.yearly.on) return null;
    const w = windowOf(t.yearly.when, t.country, now);
    return w && { ...w, force: t.yearly.force, dated: false };
  };
  /** الثيم الموسمي الساري الآن لدولة: المؤرَّخ من الإدارة يسبق السنوي، ثم الأحدث بداية. ثيم دولة لا يظهر وحده لغير أهلها. */
  function seasonal(cc, now = Date.now()) {
    return list()
      .filter((t) => t.enabled)
      .map((t) => ({ t, w: seasonOf(t, now) }))
      .filter(({ t, w }) => w && w.from <= now && w.to > now && (!cc || !t.country || t.country === cc || w.dated))
      .sort((a, b) => Number(b.w.dated) - Number(a.w.dated) || b.w.from - a.w.from)[0] || null;
  }
  const thumb = (ref) => (ref && ref.startsWith('scene:') ? `/theme-scenes/thumbs/${ref.slice(6)}.webp` : ref || '');
  /** الثيم كما يصل للتطبيق: بلا الخانات الفارغة، وبروابط خلفيته وحقوق صورتها. */
  const shown = (t) => {
    const s = t.scene;
    const known = s && s.image.startsWith('scene:') ? scenes.get(s.image.slice(6)) : null;
    return {
      id: t.id, name: t.name, tagline: t.tagline, light: t.light, dark: t.dark, style: t.style, group: t.group,
      ...(t.country ? { country: t.country } : {}),
      ...(s ? { scene: { ...s, image: sceneUrl(s.image, 'image', store.mediaLibrary), video: sceneUrl(s.video, 'video', store.mediaLibrary), thumb: thumb(s.image), credit: known ? [known.credit, s.video.startsWith('scene:') && known.videoCredit].filter(Boolean).join(' · ') : '' } } : {}),
    };
  };
  const publicConfig = () => {
    const cc = countryNow() || '';
    const s = seasonal(cc);
    return {
      items: list().filter((t) => t.enabled || t.id === defaultId()).map(shown),
      groups: GROUPS,
      defaultId: defaultId(),
      season: s ? { id: s.t.id, force: s.w.force, to: new Date(s.w.to).toISOString() } : null,
    };
  };
  const view = () => {
    const now = Date.now();
    const cc = countryNow();
    const s = seasonal(cc, now);
    const mine = cc ? (own(store.countryRules || {}, cc) || {}).themeId || '' : '';
    const items = list().map((t) => {
      const w = t.yearly && windowOf(t.yearly.when, t.country, now);
      const { image, video, thumb: small, credit } = shown(t).scene || {};
      return { ...t, urls: { image, video, thumb: small, credit }, next: w ? { from: new Date(w.from).toISOString(), to: new Date(w.to).toISOString() } : null };
    });
    return { ok: true, themes: items, defaultId: mine || defaultId(), baseId: defaultId(), seasonalId: s ? s.t.id : null, limit: LIMIT, allowUserThemeChange: store.appearance.allowUserThemeChange !== false, options: {
      colors: COLORS, buttons: BUTTONS, fonts: { '': 'خط التطبيق', ...FONTS }, groups: GROUPS, occasions: OCCASIONS, motions: MOTIONS, effects: EFFECTS,
      skins: { '': 'من قسم الشريطين', ...SKINS }, icons: { '': 'من أيقونات التطبيق', ...ICONS }, countries: Object.fromEntries(COUNTRY),
    } };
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
    if (list().length >= LIMIT) return res.status(409).json({ error: `الحد الأقصى ${LIMIT} ثيم. احذف ثيماً لا تحتاجه.`, code: 'LIMIT' });
    const r = sanitize(req.body || {}, { id: `t${crypto.randomBytes(5).toString('hex')}`, name: '', tagline: '', builtin: false, enabled: true, light: {}, dark: {}, style: {}, group: 'basic', country: '', scene: null, yearly: null, season: null });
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
  // إظهار قسم كامل للمستخدمين أو إخفاؤه؛ الافتراضي يبقى ظاهراً.
  app.put('/api/admin/themes/groups/:group', perm, (req, res) => {
    const { group } = req.params;
    const { enabled } = req.body || {};
    if (!Object.hasOwn(GROUPS, group)) return res.status(404).json({ error: 'القسم غير موجود.', code: 'NOT_FOUND' });
    if (typeof enabled !== 'boolean') return res.status(400).json({ error: 'الإظهار: تشغيل أو إيقاف فقط.', code: 'INVALID_INPUT' });
    const items = list().filter((t) => t.group === group && t.id !== defaultId());
    for (const t of items) t.enabled = enabled;
    done(req, res, 'theme.group', { group: GROUPS[group], enabled, count: items.length });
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
    const cc = countryNow();
    if (cc) {
      // ثيم الدولة وحدها، وهو نفسه المختار في «التحكم حسب الدولة». ثيم «كل الدول» يعني اتباعها.
      if (!t.enabled) return res.status(409).json({ error: 'هذا الثيم مخفي في كل الدول. أظهره من «كل الدول» أولاً.', code: 'CONFLICT' });
      const all = (store.countryRules = store.countryRules || {});
      const { themeId, themeForce, ...rest } = own(all, cc) || {};
      const next = t.id === defaultId() ? rest : { ...rest, themeId: t.id, ...(themeForce === undefined ? {} : { themeForce }) };
      if (Object.keys(next).length) all[cc] = next;
      else delete all[cc];
      return done(req, res, 'theme.default', { id: t.id, name: t.name, country: cc });
    }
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

module.exports = { registerThemeRoutes, storeThemeScenes, BUILTIN, GROUPS, OCCASIONS, sanitizeTheme: sanitize };
