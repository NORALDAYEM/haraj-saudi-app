'use strict';
// قواعد كل دولة: الدولة تُعرف من مفتاح رقم الجوال (user.country)، والقاعدة «*» أساس لكل دولة بلا قاعدة خاصة.
const { own } = require('./safe');
const appearanceSchema = require('./appearance_schema');

const COUNTRIES = require('./countries.json');
const NAMES = new Map(COUNTRIES.map((c) => [c.iso, c.name]));
const ALL = '*';
// أقسام تُوقف لدولة وحدها: الخانات التي تُطفأ في إعدادات التطبيق، والطلبات التي يرفضها الخادم.
const SECTIONS = {
  auctions: { label: 'المزادات', flags: ['enableAuctions'] },
  rentals: { label: 'الإيجار', flags: ['enableRentals'] },
  jobs: { label: 'الوظائف', flags: ['enableJobs', 'enableCandidates'] },
  rides: { label: 'المشاوير والتوصيل', flags: ['enableShipping'] },
  coins: { label: 'شحن العملات', flags: ['enablePayPal'] },
  store: { label: 'المتاجر', flags: ['enableCosmeticStore', 'enableIdStore'] },
  comments: { label: 'التعليقات', flags: ['enableComments'] },
};
const FIELD_PERMS = {
  see: 'countries.visibility', seeList: 'countries.visibility',
  blocked: 'countries.block', blockSignup: 'countries.block', blockMessage: 'countries.block',
  off: 'countries.sections',
  announcement: 'countries.messages', welcomeTitle: 'countries.messages', welcomeBody: 'countries.messages',
  themeId: 'countries.design', themeForce: 'countries.design', tone: 'countries.design', appearance: 'countries.design',
};
const PERMS = [...new Set(Object.values(FIELD_PERMS))];
const TEXTS = { blockMessage: 200, announcement: 300, welcomeTitle: 80, welcomeBody: 400 };

const map = (v) => (v && typeof v === 'object' && !Array.isArray(v) ? v : {});
const clean = (v, max) => String(v ?? '').replace(/[\u0000-\u0009\u000b-\u001f\u007f]/g, ' ').trim().slice(0, max);
const code = (v) => String(v || '').toUpperCase();
const countryOf = (u) => code((u && u.country) || 'SA');

/** القسم الذي يخصه الطلب، أو ''. */
function sectionOf(method, path, body) {
  const write = method !== 'GET';
  if (/^\/api\/(jobs|candidates|job-applications)(\/|$)/.test(path) || (write && /^\/api\/me\/cvs(\/|$)/.test(path))) return 'jobs';
  if (!write) return '';
  if (/^\/api\/(requests\/shipping|rides\/quotes?)\/?$/.test(path)) return 'rides';
  if (/^\/api\/paypal\/create-order\/?$/.test(path)) return 'coins';
  if (/^\/api\/(cosmetics\/[^/]+\/buy|ids\/buy)\/?$/.test(path)) return 'store';
  if (/^\/api\/listings\/[^/]+\/comments\/?$/.test(path)) return 'comments';
  if (/^\/api\/listings\/[^/]+\/(auction|bids)\/?$/.test(path)) return method === 'POST' ? 'auctions' : '';
  if (/^\/api\/listings\/?$/.test(path)) return map(body).isAuction === true ? 'auctions' : map(body).isRental === true ? 'rentals' : '';
  return '';
}

function createCountryRules({ store, events }) {
  const ensure = () => (store.countryRules = map(store.countryRules));
  ensure();
  events.on('store.loaded', ensure);

  /** القاعدة الفعلية: ما ضُبط للدولة، وما لم يُضبط من «*». */
  const rule = (cc) => ({ ...map(own(ensure(), ALL)), ...map(own(ensure(), code(cc))) });
  const blocked = (cc) => rule(cc).blocked === true;
  const off = (cc, section) => (rule(cc).off || []).includes(section);
  /** الدول التي يرى المستخدم إعلاناتها، أو null لكلها. */
  function visible(cc) {
    const r = rule(cc);
    if (r.see === 'all') return null;
    return new Set([code(cc), ...(r.see === 'list' ? r.seeList || [] : [])]);
  }
  /** هل يرى صاحب الدولة cc ما نشره صاحب الدولة from؟ والدولة المحظورة لا يظهر ما نشرته لأحد. */
  const sees = (cc, from) => {
    const v = visible(cc);
    return !blocked(from) && (!v || v.has(code(from)));
  };
  const blockNote = (cc) => rule(cc).blockMessage || 'التطبيق غير متاح في دولتك حالياً.';
  const blockError = (cc) => ({ error: blockNote(cc), code: 'COUNTRY_BLOCKED' });
  const tone = (cc) => rule(cc).tone || '';

  /** مظهر الدولة: مظهر التطبيق وفوقه ما خُصّص لها. */
  function appearance(cc) {
    const r = rule(cc);
    const themed = r.themeId ? { ...store.appearance, defaultPreset: r.themeId, primaryColor: '', accentColor: '', colorOverrides: {} } : store.appearance;
    if (!r.appearance || !Object.keys(r.appearance).length) return themed;
    const out = appearanceSchema.applyPatch(themed, r.appearance);
    return out.error ? themed : out.value;
  }

  /** إعدادات التطبيق كما تصل لدولة المستخدم. */
  function applyTo(config, cc) {
    const r = rule(cc);
    const out = { ...config, country: { iso: code(cc), blocked: r.blocked === true, message: r.blocked === true ? blockNote(cc) : '' } };
    if (r.off && r.off.length) out.appConfig = { ...config.appConfig, ...Object.fromEntries(r.off.flatMap((s) => (SECTIONS[s] ? SECTIONS[s].flags : [])).map((k) => [k, false])) };
    if (r.announcement) out.appConfig = { ...out.appConfig, announcement: r.announcement };
    out.appearance = appearance(cc);
    if (r.themeId && (config.themes.items || []).some((t) => t.id === r.themeId)) {
      out.themes = {
        ...config.themes,
        defaultId: r.themeId,
        // المفروض يظهر حتى لمن اختار ثيماً آخر، ويبقى للموسم المفروض تقدمه.
        season: r.themeForce && !(config.themes.season && config.themes.season.force) ? { id: r.themeId, force: true, to: '2100-01-01T00:00:00.000Z' } : config.themes.season,
      };
    }
    if (r.tone) out.push = { ...config.push, categories: config.push.categories.map((c) => ({ ...c, tone: r.tone })) };
    return out;
  }

  return { ensure, rule, blocked, blockError, off, visible, sees, tone, appearance, applyTo };
}

function registerCountryRoutes(app, { store, saveStore, adminApi, rules, control }) {
  const { requirePerm, audit, hasPerm, forbidden, push, scopeOf } = adminApi;
  const bad = (res, error, status = 400, c = 'INVALID_INPUT') => res.status(status).json({ error, code: c });
  const nameOf = (cc) => (cc === ALL ? 'كل الدول (الأساس)' : (control.content('countries').find((x) => x.id === cc) || {}).label || NAMES.get(cc) || cc);
  const inScope = (admin, cc) => {
    const s = scopeOf(admin);
    return !s || s.has(cc);
  };
  function view(admin) {
    const count = {};
    const ads = {};
    for (const u of Object.values(store.users)) count[countryOf(u)] = (count[countryOf(u)] || 0) + 1;
    for (const l of Object.values(store.listings || {})) {
      if (l.status !== 'active') continue;
      const c = code(l.country || countryOf(own(store.users, l.userId)));
      ads[c] = (ads[c] || 0) + 1;
    }
    const saved = rules.ensure();
    const ids = [...new Set([ALL, ...Object.keys(saved), ...control.content('countries').map((c) => c.id), ...Object.keys(count)])]
      .filter((c) => (c === ALL || NAMES.has(c)) && inScope(admin, c));
    return {
      ok: true,
      countries: ids
        .map((id) => ({ id, name: nameOf(id), users: count[id] || 0, listings: ads[id] || 0, custom: Object.keys(map(own(saved, id))).length > 0, rule: map(own(saved, id)), effective: { ...rules.rule(id), appearance: undefined } }))
        .sort((a, b) => Number(b.id === ALL) - Number(a.id === ALL) || b.users - a.users || a.name.localeCompare(b.name, 'ar')),
      all: COUNTRIES.filter((c) => inScope(admin, c.iso)).map(({ iso, name, dial }) => ({ iso, name, dial })),
      sections: Object.fromEntries(Object.entries(SECTIONS).map(([k, v]) => [k, v.label])),
      themes: Object.fromEntries((store.themes || []).map((t) => [t.id, t.name])),
      tones: push.toneLabels(),
      fieldPerms: FIELD_PERMS,
    };
  }

  app.get('/api/admin/countries', requirePerm(...PERMS), (req, res) => res.json(view(req.admin)));

  // أسماء الدول لاختيار نطاق مشرف أو دول الظهور.
  app.get('/api/admin/countries/list', requirePerm('admins.manage', 'moderators.manage', ...PERMS), (req, res) => {
    res.json({ ok: true, countries: COUNTRIES.filter((c) => inScope(req.admin, c.iso)).map(({ iso, name, dial }) => ({ iso, name, dial })) });
  });

  function target(req, res) {
    const cc = code(req.params.iso);
    if (cc !== ALL && !NAMES.has(cc)) return void bad(res, 'الدولة غير معروفة.', 404, 'NOT_FOUND');
    if (!inScope(req.admin, cc)) return void forbidden(res, 'هذه الدولة خارج نطاق حسابك.');
    return cc;
  }

  // القيمة null تعيد الخانة إلى «كل الدول». يُفحص الطلب كله قبل حفظ أي جزء منه.
  app.put('/api/admin/countries/:iso', requirePerm(...PERMS), (req, res) => {
    const cc = target(req, res);
    if (!cc) return;
    const b = map(req.body);
    const next = { ...map(own(rules.ensure(), cc)) };
    const changed = [];
    for (const [k, v] of Object.entries(b)) {
      const perm = own(FIELD_PERMS, k);
      if (!perm || k === 'appearance') return bad(res, 'خانة غير معروفة.');
      if (JSON.stringify(v) === JSON.stringify(next[k] ?? null)) continue;
      if (!hasPerm(req.admin, perm)) return forbidden(res, 'لا تملك صلاحية تعديل هذه الخانة للدول.');
      changed.push(k);
      if (v === null) {
        delete next[k];
        continue;
      }
      if (['blocked', 'blockSignup', 'themeForce'].includes(k)) {
        if (typeof v !== 'boolean') return bad(res, 'القيمة تشغيل أو إيقاف فقط.');
        next[k] = v;
      } else if (k === 'see') {
        if (!['own', 'all', 'list'].includes(v)) return bad(res, 'اختيار ظهور الإعلانات غير صحيح.');
        next.see = v;
      } else if (k === 'seeList') {
        const list = Array.isArray(v) ? [...new Set(v.map(code))] : null;
        if (!list || !list.every((c) => NAMES.has(c))) return bad(res, 'قائمة الدول غير صحيحة.');
        next.seeList = list;
      } else if (k === 'off') {
        if (!Array.isArray(v) || !v.every((s) => own(SECTIONS, s))) return bad(res, 'قسم غير معروف.');
        next.off = [...new Set(v)];
      } else if (k === 'themeId') {
        if (!(store.themes || []).some((t) => t.id === v)) return bad(res, 'الثيم غير موجود.');
        next.themeId = v;
      } else if (k === 'tone') {
        if (typeof v !== 'string' || !push.toneOk(v)) return bad(res, 'النغمة غير موجودة.');
        next.tone = v;
      } else next[k] = clean(v, TEXTS[k]);
    }
    if (cc === ALL && (next.blocked || next.blockSignup)) return bad(res, 'الحظر لدولة محددة. لإيقاف التطبيق كله استخدم وضع الصيانة.');
    if ({ ...map(own(rules.ensure(), ALL)), ...next }.see === 'list' && !(next.seeList || map(own(rules.ensure(), ALL)).seeList || []).length) return bad(res, 'اختر دولة واحدة على الأقل لتظهر إعلاناتها.');
    if (Object.keys(next).length) rules.ensure()[cc] = next;
    else delete rules.ensure()[cc];
    if (changed.length) audit(req, 'country.update', { country: cc, name: nameOf(cc), fields: changed });
    saveStore(store);
    res.json(view(req.admin));
  });

  // ── استوديو التصميم لدولة واحدة: المخطط نفسه، ولا يُحفظ إلا الفرق عن مظهر التطبيق ──
  const design = requirePerm('countries.design');
  const studio = (cc) => ({ ok: true, appearance: rules.appearance(cc), custom: Object.keys(map(rules.rule(cc).appearance)).length > 0 });
  app.get('/api/admin/countries/:iso/appearance', design, (req, res) => {
    const cc = target(req, res);
    if (cc) res.json({ ...studio(cc), groups: appearanceSchema.schemaWithDefaults(rules.appearance('')) });
  });
  app.put('/api/admin/countries/:iso/appearance', design, (req, res) => {
    const cc = target(req, res);
    if (!cc) return;
    if (cc === ALL) return bad(res, 'مظهر كل الدول يُعدّل من استوديو التصميم.');
    const b = map(req.body);
    const checked = appearanceSchema.applyPatch(rules.appearance(cc), b);
    if (checked.error) return bad(res, checked.error, 400, /ارفع/.test(checked.error) ? 'MEDIA_REQUIRED' : 'INVALID_CONFIG');
    const r = { ...map(own(rules.ensure(), cc)) };
    const patch = JSON.parse(JSON.stringify(map(r.appearance)));
    for (const f of appearanceSchema.FIELDS) {
      const [a, k] = f.key.split('.');
      if (k === undefined ? own(b, a) === undefined : own(map(b[a]), k) === undefined) continue;
      if (k === undefined) patch[a] = b[a];
      else patch[a] = { ...map(patch[a]), [k]: b[a][k] };
    }
    rules.ensure()[cc] = { ...r, appearance: patch };
    audit(req, 'country.design', { country: cc, name: nameOf(cc), fields: Object.keys(b) });
    saveStore(store);
    res.json(studio(cc));
  });
  app.post('/api/admin/countries/:iso/appearance/reset', design, (req, res) => {
    const cc = target(req, res);
    if (!cc) return;
    const r = map(own(rules.ensure(), cc));
    const keys = Array.isArray(map(req.body).keys) ? req.body.keys.map(String) : null;
    if (!keys) delete r.appearance;
    else {
      for (const key of keys) {
        const [a, k] = key.split('.');
        if (!own(r.appearance, a)) continue;
        if (k === undefined) delete r.appearance[a];
        else if (own(r.appearance[a], k) !== undefined) delete r.appearance[a][k];
        if (k !== undefined && !Object.keys(r.appearance[a]).length) delete r.appearance[a];
      }
      if (r.appearance && !Object.keys(r.appearance).length) delete r.appearance;
    }
    if (!Object.keys(r).length) delete rules.ensure()[cc];
    audit(req, 'country.design', { country: cc, name: nameOf(cc), reset: true });
    saveStore(store);
    res.json(studio(cc));
  });
}

module.exports = { createCountryRules, registerCountryRoutes, sectionOf, countryOf, PERMS, SECTIONS };
