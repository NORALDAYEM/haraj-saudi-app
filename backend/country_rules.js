'use strict';
// قواعد كل دولة: الدولة تُعرف من مفتاح رقم الجوال (user.country)، والقاعدة «*» أساس لكل دولة بلا قاعدة خاصة.
const { own } = require('./safe');
const appearanceSchema = require('./appearance_schema');
const { SECTION_SERVICES, SECTION_JOBS, allows, mayPublish } = require('./control_content');
const { SERVICE_VEHICLES } = require('./ride_pricing');

const COUNTRIES = require('./countries.json');
const NAMES = new Map(COUNTRIES.map((c) => [c.iso, c.name]));
const ALL = '*';
/** «الكل» في تبديل الدول أعلى التطبيق. */
const ALL_COUNTRIES = 'ALL';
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
  off: 'countries.sections', hide: 'countries.sections',
  announcement: 'countries.messages', welcomeTitle: 'countries.messages', welcomeBody: 'countries.messages',
  themeId: 'countries.design', themeForce: 'countries.design', tone: 'countries.design', appearance: 'countries.design',
};
const PERMS = [...new Set(Object.values(FIELD_PERMS))];
const TEXTS = { blockMessage: 200, announcement: 300, welcomeTitle: 80, welcomeBody: 400 };

const KIND_PREFIX = { market: 'c', services: 's', jobs: 'j' };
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

/** ما يوصل إليه الطلب من أقسام: `c:` قسم سوق، و`s:` خدمة سيارات، و`j:` نوع وظائف. */
function itemsOf(store, uid, method, rawPath, body, query) {
  // معرّف الإعلان بحروفه كما هي، والمسار يُطابق بلا فرق بين الكبير والصغير.
  const url = String(rawPath).replace(/(.)\/$/, '$1');
  const path = url.toLowerCase();
  const b = map(body);
  const listing = (id) => {
    const l = own(store.listings || {}, String(id || ''));
    return l && l.userId !== uid ? [`c:${l.categoryId}`] : [];
  };
  if (/^\/api\/jobs$/.test(path)) return [`j:${(method === 'GET' ? map(query) : b).kind === 'seeker' ? 'seeker' : 'offer'}`];
  if (method === 'GET') return [];
  if (method === 'POST' && path === '/api/requests/shipping') {
    const service = own(SERVICE_VEHICLES, String(b.service)) ? b.service : SERVICE_VEHICLES.ride.includes(b.vehicle) ? 'ride' : 'transport';
    return [`s:${service}`];
  }
  if (method === 'POST' && path === '/api/listings') return [`c:${b.categoryId}`];
  if (path === '/api/requests/purchase') return listing(b.listingId);
  if (/^\/api\/requests\/cart(\/quote)?$/.test(path)) return (Array.isArray(b.items) ? b.items : []).slice(0, 100).flatMap((x) => listing(map(x).id));
  const m = /^\/api\/listings\/([^/]+)(\/.+)?$/i.exec(url);
  if (!m) return [];
  // نقل إعلان قائم إلى قسم مخفي ممنوع، وتعديله في قسمه مسموح لصاحبه.
  if (!m[2]) return method === 'PATCH' && b.categoryId !== undefined && b.categoryId !== map(own(store.listings || {}, m[1])).categoryId ? [`c:${b.categoryId}`] : [];
  return listing(m[1]);
}

function createCountryRules({ store, events, control, moderatorOf, scopeOf }) {
  const ensure = () => (store.countryRules = map(store.countryRules));
  ensure();
  events.on('store.loaded', ensure);

  /** القاعدة الفعلية: ما ضُبط للدولة، وما لم يُضبط من «*». */
  const rule = (cc) => ({ ...map(own(ensure(), ALL)), ...map(own(ensure(), code(cc))) });
  const blocked = (cc) => rule(cc).blocked === true;
  const off = (cc, section) => (rule(cc).off || []).includes(section);
  const mainSections = () => control.content('mainSections');
  const categories = () => map(store.content).categories || [];

  /** كل ما يمكن إخفاؤه: الأقسام الرئيسية وفروعها، ثم أقسام السوق التي بلا قسم رئيسي. */
  // الأقسام بحسب بيئة الدولة نفسها، فقد يكون لها أقسام رئيسية خاصة.
  const hideGroups = (cc = '') => (cc && cc !== ALL ? control.inCountry(cc, listGroups) : listGroups());
  function listGroups() {
    const cats = new Map(categories().map((c) => [c.id, c.name]));
    const placed = new Set();
    const groups = mainSections().map((m) => ({
      id: `m:${m.id}`,
      label: m.label,
      items: m.items.flatMap((x) => {
        const name = m.kind === 'market' ? cats.get(x) : (m.kind === 'services' ? SECTION_SERVICES : SECTION_JOBS)[x];
        if (!name) return [];
        const id = `${KIND_PREFIX[m.kind]}:${x}`;
        placed.add(id);
        return [{ id, label: name }];
      }),
    }));
    const rest = [
      ...[...cats].filter(([id]) => id !== 'auctions').map(([id, label]) => ({ id: `c:${id}`, label })),
      ...Object.entries(SECTION_SERVICES).map(([id, label]) => ({ id: `s:${id}`, label })),
      ...Object.entries(SECTION_JOBS).map(([id, label]) => ({ id: `j:${id}`, label })),
    ].filter((x) => !placed.has(x.id));
    return rest.length ? [...groups, { id: '', label: 'أقسام بلا قسم رئيسي', items: rest }] : groups;
  }
  /** يفحص قائمة إخفاء من الإدارة. ما حُذف من الأقسام بعد حفظه يسقط بلا خطأ. */
  function readHide(v, saved = [], cc = '') {
    if (!Array.isArray(v)) return null;
    const known = new Set(hideGroups(cc).flatMap((g) => [g.id, ...g.items.map((x) => x.id)]).filter(Boolean));
    if (!v.every((x) => known.has(x) || (saved || []).includes(x))) return null;
    return [...new Set(v)].filter((x) => known.has(x));
  }

  /** صفة صاحب الطلب كما تفهمها قواعد الأقسام. */
  function whoIs(user, cc) {
    if (!user) return { country: code(cc || 'SA') };
    const p = own(store.partners || {}, user.userId);
    const k = own(store.kyc || {}, user.userId);
    return {
      userId: user.userId,
      country: countryOf(user),
      account: p && p.status === 'approved' ? (p.type === 'driver' ? 'driver' : 'business') : 'client',
      verified: Boolean(k && k.status === 'verified'),
    };
  }

  /** ما يُخفى عن صاحب الطلب: قاعدة دولته ومعها ما خُصّص لحسابه. القسم الرئيسي يشمل فروعه. */
  const hiddenFor = (user, cc) => control.inCountry(user ? countryOf(user) : code(cc || 'SA'), () => hiddenNow(user, cc));
  function hiddenNow(user, cc) {
    const ids = new Set([...(rule(user ? countryOf(user) : cc).hide || []), ...(map(user && user.sections).hide || [])]);
    // «من يرى القسم» المحفوظ مع القسم نفسه، رئيسياً كان أو فرعياً.
    const who = whoIs(user, cc);
    for (const m of mainSections()) {
      if (!allows(m.access, who)) ids.add(`m:${m.id}`);
      for (const [x, r] of Object.entries(map(m.subs))) if (!allows(r, who)) ids.add(`${KIND_PREFIX[m.kind]}:${x}`);
    }
    if (ids.size) for (const g of hideGroups()) if (ids.has(g.id)) for (const x of g.items) ids.add(x.id);
    return ids;
  }
  const offFor = (user, section) => off(countryOf(user), section) || (map(user.sections).off || []).includes(section);
  /** هل يوصل الطلب إلى قسم مخفي عن هذا المستخدم؟ */
  function denied(user, method, path, body, query) {
    const items = itemsOf(store, user.userId, method, path, body, query);
    if (!items.length) return false;
    const hidden = hiddenFor(user);
    return items.some((x) => hidden.has(x));
  }

  /** الدول التي يرى المستخدم إعلاناتها، أو null لكلها. ما مُنح للحساب نفسه يسبق قاعدة دولته. */
  function visible(cc, user = null) {
    const r = user && map(user.view).see ? user.view : rule(cc);
    if (r.see === 'all') return null;
    return new Set([code(cc), ...(r.see === 'list' ? r.seeList || [] : [])]);
  }
  /** هل يرى صاحب الدولة cc ما نشره صاحب الدولة from؟ والدولة المحظورة لا يظهر ما نشرته لأحد. */
  const sees = (cc, from, user = null) => {
    const v = visible(cc, user);
    return !blocked(from) && (!v || v.has(code(from)));
  };
  /** الدول التي يتنقل بينها المستخدم أعلى التطبيق. فارغة لمن يرى دولة واحدة. */
  function choicesOf(user) {
    if (!user) return [];
    const mine = countryOf(user);
    const mod = moderatorOf(user);
    let set = mod ? scopeOf(mod) : visible(mine, user);
    if (!set) {
      // يرى كل الدول: ما أضافته الإدارة، وإلا الدول التي فيها إعلانات منشورة.
      const listed = control.content('countries').filter((c) => c.active !== false).map((c) => c.id);
      set = new Set(listed.length ? listed : Object.values(store.listings || {}).filter((l) => l.status === 'active').map((l) => code(l.country || countryOf(own(store.users || {}, l.userId)))));
    }
    const out = [mine, ...[...set].filter((c) => c !== mine && NAMES.has(c) && !blocked(c)).sort((a, b) => NAMES.get(a).localeCompare(NAMES.get(b), 'ar'))];
    return out.length > 1 ? out : [];
  }
  /** الدولة التي يتصفحها صاحب الطلب الآن (`x-view-country`) إن كانت مما يراه، أو «الكل»، أو '' إن لم يختر. */
  function viewOf(req, user, choices = null) {
    const v = code(req.headers['x-view-country']);
    if (!user || !v) return '';
    const all = choices || choicesOf(user);
    return all.length && (v === ALL_COUNTRIES || all.includes(v)) ? v : '';
  }
  /** ثيم الدولة المتصفَّحة يظهر حتى لمن اختار ثيماً لنفسه، ويعود ثيمه حين يرجع. */
  // المناسبة السارية (رمضان والأعياد) تتقدم على ثيم الدولة، ثم يعود.
  const wearTheme = (themes, cc) => (rule(cc).themeId && themes.defaultId === rule(cc).themeId ? { ...themes, season: themes.season ? { ...themes.season, force: true } : { id: themes.defaultId, force: true, to: '2100-01-01T00:00:00.000Z' } } : themes);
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
  function applyTo(config, cc, user = null) {
    const r = rule(cc);
    const out = { ...config, country: { iso: code(cc), blocked: r.blocked === true, message: r.blocked === true ? blockNote(cc) : '' } };
    const offs = [...(r.off || []), ...(map(user && user.sections).off || [])];
    if (offs.length) out.appConfig = { ...config.appConfig, ...Object.fromEntries(offs.flatMap((s) => (SECTIONS[s] ? SECTIONS[s].flags : [])).map((k) => [k, false])) };
    if (user) {
      // هل ينشر في القسم؟ للعرض فقط، والخادم يفحصها عند النشر.
      const who = whoIs(user);
      out.control = { ...config.control, mainSections: config.control.mainSections.map((m) => (m.publish ? { ...m, publish: { ...m.publish, allowed: mayPublish(m.publish, who) } } : m)) };
    }
    const hidden = hiddenFor(user, cc);
    if (hidden.size) {
      const gone = (kind, all) => Object.keys(all).every((k) => hidden.has(`${kind}:${k}`));
      out.content = { ...config.content, categories: categories().filter((c) => !hidden.has(`c:${c.id}`)) };
      const shown = out.control || config.control;
      out.control = { ...shown, mainSections: shown.mainSections.filter((m) => !hidden.has(`m:${m.id}`)) };
      out.appConfig = {
        ...out.appConfig,
        hiddenItems: [...hidden].filter((x) => /^[sj]:/.test(x)),
        ...(hidden.has('s:ride') ? { enableRides: false } : {}),
        ...(hidden.has('s:parcel') ? { enableParcels: false } : {}),
        ...(gone('s', SECTION_SERVICES) ? { enableShipping: false } : {}),
        ...(gone('j', SECTION_JOBS) ? { enableJobs: false } : {}),
      };
    }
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

  return { choicesOf, viewOf, wearTheme, whoIs, ensure, rule, blocked, blockError, off, offFor, hideGroups, readHide, hiddenFor, denied, visible, sees, tone, appearance, applyTo };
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
        .map((id) => ({ id, name: nameOf(id), users: count[id] || 0, listings: ads[id] || 0, env: id === ALL ? 0 : control.countCustom(id), custom: Object.keys(map(own(saved, id))).length > 0, rule: map(own(saved, id)), ...(map(map(own(map(store.countryControl), id)).content).mainSections ? { hideGroups: rules.hideGroups(id) } : {}), effective: { ...rules.rule(id), appearance: undefined } }))
        .sort((a, b) => Number(b.id === ALL) - Number(a.id === ALL) || b.users - a.users || a.name.localeCompare(b.name, 'ar')),
      all: COUNTRIES.filter((c) => inScope(admin, c.iso)).map(({ iso, name, dial }) => ({ iso, name, dial })),
      sections: Object.fromEntries(Object.entries(SECTIONS).map(([k, v]) => [k, v.label])),
      hideGroups: rules.hideGroups(),
      themes: Object.fromEntries((store.themes || []).map((t) => [t.id, t.name])),
      tones: push.toneLabels(),
      fieldPerms: FIELD_PERMS,
    };
  }

  app.get('/api/admin/countries', requirePerm(...PERMS), (req, res) => res.json(view(req.admin)));

  // أسماء الدول لاختيار بيئة العمل أو نطاق مشرف. أسماء عامة، فتكفي جلسة إدارة.
  app.get('/api/admin/countries/list', requirePerm(), (req, res) => {
    // دول التطبيق وما فيه مستخدمون قبل البقية.
    const used = new Set([...control.content('countries').map((c) => c.id), ...Object.values(store.users || {}).map((u) => u.country || 'SA')]);
    const list = COUNTRIES.filter((c) => inScope(req.admin, c.iso)).map(({ iso, name, dial }) => ({ iso, name, dial }));
    res.json({ ok: true, countries: [...list.filter((c) => used.has(c.iso)), ...list.filter((c) => !used.has(c.iso))] });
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
      } else if (k === 'hide') {
        const list = rules.readHide(v, next.hide, cc);
        if (!list) return bad(res, 'قسم غير معروف.');
        next.hide = list;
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

  // نسخ بيئة دولة كاملة إلى دولة أخرى، أو إعادتها كما في «كل الدول». الحظر لا يُنسخ ولا يُلغى هنا.
  const COPY_FIELDS = Object.keys(FIELD_PERMS).filter((k) => !/^block/.test(k));
  app.post('/api/admin/control/copy', requirePerm(...PERMS), (req, res) => {
    const cc = req.admin.env;
    const from = code(map(req.body).from || '');
    if (!cc) return bad(res, 'اختر الدولة أولاً من أعلى التطبيق.');
    if (from && (!NAMES.has(from) || from === cc)) return bad(res, 'اختر دولة أخرى لنسخ إعداداتها.');
    if (from && !inScope({ ...req.admin, env: '' }, from)) return forbidden(res, 'هذه الدولة خارج نطاق حسابك.');
    const mine = map(own(rules.ensure(), cc));
    const other = from ? map(own(rules.ensure(), from)) : {};
    const next = { ...mine };
    const changed = COPY_FIELDS.filter((k) => JSON.stringify(mine[k]) !== JSON.stringify(other[k]));
    for (const k of changed) {
      if (!hasPerm(req.admin, FIELD_PERMS[k])) return forbidden(res, 'لا تملك كل صلاحيات الدول اللازمة لهذه العملية.');
      if (other[k] === undefined) delete next[k];
      else next[k] = JSON.parse(JSON.stringify(other[k]));
    }
    let moved;
    try {
      // تُفحص الإعدادات كلها وصلاحياتها قبل حفظ أي جزء.
      moved = control.copyEnvironment(req, from).length;
    } catch (e) {
      if (!e.status) throw e;
      return res.status(e.status).json({ error: e.message, code: e.code, ...e.extra });
    }
    if (Object.keys(next).length) rules.ensure()[cc] = next;
    else delete rules.ensure()[cc];
    audit(req, 'country.copy', { country: cc, name: nameOf(cc), from: from || 'all', settings: moved, fields: changed });
    saveStore(store);
    return res.json({ ...view({ ...req.admin, env: '' }), changed: moved + changed.length });
  });

  // ── أقسام تُخفى عن مستخدم واحد، فوق ما تُخفيه قاعدة دولته ──
  function targetUser(req, res) {
    const user = own(store.users, String(req.params.userId));
    if (!user) return void bad(res, 'User not found.', 404, 'NOT_FOUND');
    const deny = adminApi.canManage(req.admin, user);
    if (deny) return void forbidden(res, deny);
    return user;
  }
  const userSections = (u, canSee) => ({
    ok: true,
    sections: Object.fromEntries(Object.entries(SECTIONS).map(([k, v]) => [k, v.label])),
    hideGroups: rules.hideGroups(countryOf(u)),
    see: map(u.view).see || '',
    seeList: map(u.view).seeList || [],
    countrySee: rules.rule(countryOf(u)).see || 'own',
    canSee,
    off: map(u.sections).off || [],
    hide: map(u.sections).hide || [],
    country: { off: rules.rule(countryOf(u)).off || [], hide: rules.rule(countryOf(u)).hide || [] },
  });
  app.get('/api/admin/users/:userId/sections', requirePerm('users.restrict'), (req, res) => {
    const user = targetUser(req, res);
    if (user) res.json(userSections(user, hasPerm(req.admin, 'countries.visibility')));
  });
  app.put('/api/admin/users/:userId/sections', requirePerm('users.restrict'), (req, res) => {
    const user = targetUser(req, res);
    if (!user) return;
    const b = map(req.body);
    const saved = map(user.sections);
    const hide = rules.readHide(b.hide, saved.hide, countryOf(user));
    if (!hide || !Array.isArray(b.off) || !b.off.every((s) => own(SECTIONS, String(s)))) return bad(res, 'قسم غير معروف.');
    // رؤية دول أخرى إذن مستقل يُمنح لهذا الحساب، والفارغ يتبع دولته.
    const canSee = hasPerm(req.admin, 'countries.visibility');
    if (b.see !== undefined) {
      const list = Array.isArray(b.seeList) ? [...new Set(b.seeList.map(code))] : [];
      const before = map(user.view);
      if (b.see !== (before.see || '') || JSON.stringify(list) !== JSON.stringify(before.seeList || [])) {
        if (!canSee) return forbidden(res, 'لا تملك صلاحية تحديد الدول التي يراها المستخدم.');
        if (!['', 'own', 'list', 'all'].includes(b.see) || !list.every((c) => NAMES.has(c)) || (b.see === 'list' && !list.length)) return bad(res, 'اختر الدول التي يرى المستخدم إعلاناتها.');
        if (b.see) user.view = { see: b.see, ...(b.see === 'list' ? { seeList: list } : {}) };
        else delete user.view;
        audit(req, 'user.countries', { userId: user.userId, see: b.see || 'country', countries: b.see === 'list' ? list : [] });
      }
    }
    const next = { off: [...new Set(b.off)], hide };
    if (next.off.length || next.hide.length) user.sections = next;
    else delete user.sections;
    audit(req, 'user.sections', { userId: user.userId, ...next });
    saveStore(store);
    res.json(userSections(user, canSee));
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

module.exports = { ALL_COUNTRIES, createCountryRules, registerCountryRoutes, sectionOf, countryOf, PERMS, SECTIONS };
