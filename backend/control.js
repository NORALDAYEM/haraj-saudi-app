'use strict';
// التحكم الموحد: قيم الإعدادات والنصوص والترتيب وقوائم الاختيارات، مع سجل تغييرات وتراجع وجدولة وتصدير.
// كل شيء يُقرأ من store عند الاستخدام، فلا تبقى قيمة قديمة بعد applyLoadedStore.
const payments = require('./payment_methods');
const { publicMethods } = payments;
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const { BOXES, PAGES, pageOf, countryNow, inCountry, layerOf } = require('./country_env');
const { perCountry, GROUPS, DEFS, DEF_BY_KEY, ORDERED, validate, OPTION_LISTS, LABEL_IS_ID } = require('./control_schema');
const { boardMeta, LANDMARKS, landmarksFor, activeBoards, imageOf } = require('./ad_boards');
const { CONTENT, SECTION_LAYOUTS, BUTTON_STYLES, PUBLISH_MODES, PUBLISH_VIDEO, PUBLISH_WHO, PUBLISH_DESC, PUBLISH_FIELDS, ACCESS_ACCOUNTS, SCREEN_PARTS, SCREEN_SORTS, SUB_STYLES, newSubSections, SECTION_KINDS, SECTION_SERVICES, SECTION_JOBS, startSections, COUNTRIES, FIELD_TYPES, TILE_PLACES, TILE_TARGETS, TILE_SCREENS } = require('./control_content');

const { SECTION_OPS, SECTION_TEMPLATES, settle, createSectionVersions } = require('./section_ops');

const HISTORY_MAX = 500;
const HISTORY_BYTES = 256 * 1024;
const MAX_CHANGES = 100;
const MAX_PENDING = 50;
const MAX_FINISHED = 50;
const TEXT_MAX = 1000;
const OPTIONS_MAX = 40;
const YEAR_MS = 366 * 86400000;

const isObj = (v) => Boolean(v) && typeof v === 'object' && !Array.isArray(v);
const has = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const iso = (t = Date.now()) => new Date(t).toISOString();
const clean = (v, max) => (typeof v === 'string' ? v.replace(/[\u0000-\u001f\u007f]/g, ' ').trim().slice(0, max) : '');

function loadCatalog() {
  try {
    const c = JSON.parse(fs.readFileSync(path.join(__dirname, 'control_catalog.json'), 'utf8'));
    return { layouts: isObj(c.layouts) ? c.layouts : {}, texts: Array.isArray(c.texts) ? c.texts : [] };
  } catch (e) {
    console.warn('control catalog is not available:', e.message);
    return { layouts: {}, texts: [] };
  }
}

/** خطأ تحقق يُرد للعميل كما هو. */
class ControlError extends Error {
  constructor(status, code, message, extra = {}) {
    super(message);
    Object.assign(this, { status, code, extra });
  }
}
/** نص فيه أسماء متغيرات بين قوسين ← نمط يلتقط قيمها. */
function compileTemplate(text, vars, value) {
  const parts = text.split(/\{([^{}]+)\}/).map((p, i) => (i % 2 ? '([\\s\\S]*?)' : p.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')));
  return { re: new RegExp(`^${parts.join('')}$`), names: [...text.matchAll(/\{([^{}]+)\}/g)].map((m) => m[1]), value, weight: text.replace(/\{[^{}]+\}/g, '').length, vars };
}
const fillTemplate = (t, m) => t.value.replace(/\{([^{}]+)\}/g, (all, name) => (t.names.includes(name) ? m[t.names.indexOf(name) + 1] : all));
const invalid = (key, message) => new ControlError(400, 'INVALID_CONTROL', message, { key });

function createControl({ store, saveStore, events, catalog = loadCatalog() }) {
  const textById = new Map(catalog.texts.map((t) => [t.id, t]));
  const textGroups = [...new Set(catalog.texts.map((t) => t.group))];

  function ensure() {
    const c = (store.control = isObj(store.control) ? store.control : {});
    c.v = 1;
    c.rev = Number.isInteger(c.rev) ? c.rev : 0;
    for (const k of ['values', 'texts', 'styles', 'layouts', 'options', 'content']) if (!isObj(c[k])) c[k] = {};
    for (const k of ['history', 'scheduled']) if (!Array.isArray(c[k])) c[k] = [];
    compactHome(c);
    startMains(c);
    moveRefresh(c);
    // أقسام حُفظت قبل طرق العمل: تأخذ عمليتها، والسلة تصبح متجراً لحسابات الأعمال.
    for (const l of [c, ...Object.values(isObj(store.countryControl) ? store.countryControl : {})]) {
      const box = isObj(l) && isObj(l.content) ? l.content : {};
      if (Array.isArray(box.mainSections) && box.mainSections.some((m) => isObj(m) && !m.op)) box.mainSections = box.mainSections.map((m) => (isObj(m) && !m.op ? settle(m) : m));
    }
  }
  /** مرة واحدة: شكل السحب للتحديث وحجمه انتقلا من مركز التحكم إلى الاستوديو، بقيمتهما المحفوظة. */
  function moveRefresh(c) {
    for (const [from, to] of [['refresh.style', 'refShape'], ['refresh.size', 'refSize']]) {
      if (!has(c.values, from)) continue;
      const look = (store.appearance = isObj(store.appearance) ? store.appearance : {});
      look.fine = { [to]: c.values[from], ...(isObj(look.fine) ? look.fine : {}) };
      delete c.values[from];
    }
  }
  /** مرة واحدة: الأقسام الرئيسية الأولى، وزر الوسط الواحد بحجم أكبر من الكرتين السابقتين. */
  function startMains(c) {
    const cats = isObj(store.content) && store.content.categories;
    if (c.mainsReady || !Array.isArray(cats)) return;
    c.mainsReady = true;
    if (!has(c.content, 'mainSections')) {
      const start = startSections(cats);
      store.content.categories = start.categories;
      c.content.mainSections = start.sections;
    }
    if (isObj(store.appearance) && store.appearance.addButtonSize < 74) store.appearance.addButtonSize = 74;
  }
  /** مرة واحدة: البحث تحت الأقسام والمسافات الأضيق لمن حُفظ عنده ترتيب الرئيسية السابق. ما غيّرته الإدارة لاحقاً يبقى. */
  function compactHome(c) {
    if (c.homeCompact) return;
    c.homeCompact = true;
    const saved = c.layouts['home.sections'];
    if (Array.isArray(saved)) {
      const search = saved.find((x) => x && x.id === 'search');
      const rest = saved.filter((x) => x !== search);
      const at = rest.findIndex((x) => x && x.id === 'categories');
      if (search && at >= 0) c.layouts['home.sections'] = [...rest.slice(0, at + 1), search, ...rest.slice(at + 1)];
    }
    const look = store.appearance;
    if (!isObj(look)) return;
    if (look.topBarHeight === 66) look.topBarHeight = 54;
    if (look.listingCardSpacing === 14) look.listingCardSpacing = 10;
  }
  ensure();
  events.on('store.loaded', ensure);

  // ─────────────────────────── القراءة ───────────────────────────
  /** ما خُصّص لدولة الطلب من هذا الإعداد، أو undefined. */
  const mine = (def) => {
    const layer = layerOf(store);
    if (!layer || !perCountry(def) || !isObj(layer.values) || !has(layer.values, def.key)) return undefined;
    const r = validate(def, layer.values[def.key]);
    return r.error ? undefined : r.value;
  };
  /** تعديلات «كل الدول» وفوقها تعديلات دولة الطلب. */
  const boxOf = (box) => {
    const layer = layerOf(store);
    return layer && isObj(layer[box]) ? { ...store.control[box], ...layer[box] } : store.control[box];
  };
  const custom = (box, id) => {
    if (!countryNow()) return has(store.control[box], id);
    const layer = layerOf(store);
    return Boolean(layer && isObj(layer[box]) && has(layer[box], id));
  };
  const revNow = () => store.control.rev + (Number((layerOf(store) || {}).rev) || 0);
  const holderOf = (def) => {
    if (!def.path) return [store.control.values, def.key];
    const [root, field] = def.path.split('.');
    return [store[root], field];
  };
  function read(def) {
    const own = mine(def);
    if (own !== undefined) return own;
    const [holder, field] = holderOf(def);
    if (!isObj(holder) || !has(holder, field)) return def.default;
    const r = validate(def, holder[field]);
    return r.error ? def.default : r.value;
  }
  /** القيمة المخزنة كما هي ولو كانت خارج الحدود، لنكتشف أنها تحتاج تصحيحاً. */
  function readRaw(def) {
    const own = mine(def);
    if (own !== undefined) return own;
    const [holder, field] = holderOf(def);
    return isObj(holder) && has(holder, field) ? holder[field] : def.default;
  }
  /** القيمة الحالية لمفتاح (حيّة في كل استدعاء، ومضمونة النوع والحدود). */
  function get(key) {
    const def = DEF_BY_KEY.get(key);
    if (!def) throw new Error(`unknown control key: ${key}`);
    return read(def);
  }

  // ─────────────────────── الترتيب والقوائم ───────────────────────
  /** يدمج الترتيب المحفوظ مع الكتالوج كما يفعل التطبيق: الناقص يوضع بعد سابقه الافتراضي، والمقفل ظاهر دائماً. */
  function mergeLayout(id, saved) {
    const items = catalog.layouts[id].items;
    const byId = new Map(items.map((x) => [x.id, x]));
    const row = (x, visible) => ({ id: x.id, label: x.label, locked: Boolean(x.locked), visible: Boolean(x.locked) || visible });
    const out = [];
    for (const s of Array.isArray(saved) ? saved : []) {
      const x = isObj(s) && byId.get(s.id);
      if (!x) continue;
      byId.delete(s.id);
      out.push(row(x, s.visible !== false));
    }
    items.forEach((x, i) => {
      if (!byId.has(x.id)) return;
      const at = i === 0 ? 0 : out.findIndex((s) => s.id === items[i - 1].id) + 1;
      out.splice(at, 0, row(x, x.visible !== false));
    });
    return out;
  }
  const defaultsOf = (listId) => OPTION_LISTS[listId].items.map((x) => ({ id: x.id, label: x.label, active: x.active !== false }));
  const slots = (list) => list.map(({ id, visible }) => ({ id, visible }));

  /** قائمة اختيارات كاملة (المعطّل منها أيضاً). */
  function options(listId) {
    const builtin = OPTION_LISTS[listId].items;
    const byId = new Map(builtin.map((x) => [x.id, x]));
    const out = [];
    for (const s of Array.isArray(boxOf('options')[listId]) ? boxOf('options')[listId] : []) {
      out.push({ id: s.id, label: s.label, active: s.active !== false, builtin: byId.has(s.id) });
      byId.delete(s.id);
    }
    for (const x of byId.values()) out.push({ id: x.id, label: x.label, active: x.active !== false, builtin: true });
    return out;
  }
  const activeOption = (listId, id) => options(listId).some((x) => x.id === id && x.active);
  const optionLabel = (listId, id) => (options(listId).find((x) => x.id === id) || {}).label;
  /** خريطة المعرّف إلى التسمية للمفعّل فقط (شكل الردود الحالية). */
  const optionMap = (listId) => Object.fromEntries(options(listId).filter((x) => x.active).map((x) => [x.id, x.label]));

  /** عناصر أنشأتها الإدارة (خانات الإعلان، المربعات)، المعطّل منها أيضاً. */
  const content = (id) => (Array.isArray(boxOf('content')[id]) ? boxOf('content')[id] : CONTENT[id].start || []);

  const versions = createSectionVersions({ store, content, fieldNames: PUBLISH_FIELDS });
  versions.sync();
  events.on('store.loaded', () => versions.sync());
  /** قسم الطلب ونسخته: القسم الذي يحقق [test] في دولة الطلب. */
  const stampSection = (test) => versions.stamp(countryNow(), content('mainSections').find((m) => m.active !== false && test(m)));

  const categoryList = () => (((store.content || {}).categories) || []).map((c) => ({ id: c.id, name: c.name }));

  const servedBy = new Map();
  /** نص يرسله الخادم للمستخدم (إشعار أو خطأ) بعد تعديل الإدارة. غير المعدّل يعود كما هو. */
  function translate(text) {
    const c = store.control;
    if (typeof text !== 'string' || !text) return text;
    const cc = layerOf(store) ? countryNow() : '';
    let served = servedBy.get(cc);
    if (!served || served.texts !== c.texts || served.rev !== revNow()) {
      served = { texts: c.texts, rev: revNow(), exact: new Map(), templates: [] };
      servedBy.set(cc, served);
      for (const [id, v] of Object.entries(boxOf('texts'))) {
        const t = textById.get(id);
        if (!t || !t.server) continue;
        if (t.vars) served.templates.push(compileTemplate(t.text, t.vars, v));
        else served.exact.set(t.text, v);
      }
      // الأكثر كلمات أولاً: هو الأدق إن طابق النص أكثر من قالب.
      served.templates.sort((a, b) => b.weight - a.weight);
    }
    if (served.exact.has(text)) return served.exact.get(text);
    for (const t of served.templates) {
      const m = t.re.exec(text);
      if (m) return fillTemplate(t, m);
    }
    return text;
  }

  /** ما يُنشر للتطبيق ضمن ‎/api/config‎. */
  function publicControl() {
    const [layouts, lists] = [boxOf('layouts'), boxOf('options')];
    const texts = {};
    const templates = {};
    for (const [id, v] of Object.entries(boxOf('texts'))) {
      const t = textById.get(id);
      if (t && t.app !== false) (t.vars ? templates : texts)[t.text] = v;
    }
    return {
      v: 1,
      rev: revNow(),
      values: Object.fromEntries(DEFS.filter((d) => d.public).map((d) => [d.key, read(d)])),
      texts,
      templates,
      styles: Object.fromEntries(Object.entries(boxOf('styles')).filter(([id]) => textById.has(id)).map(([id, v]) => [textById.get(id).text, v])),
      listingFields: content('listingFields').filter((x) => x.active),
      countries: content('countries'),
      paymentMethods: publicMethods(content('paymentMethods')),
      tiles: content('tiles').filter((x) => x.active),
      boards: activeBoards(content('boards')),
      landmarks: landmarksFor(content('landmarks'), countryNow() || 'SA', store.mediaLibrary),
      // من يرى القسم يُفرض في الخادم، وقائمة المستخدمين لا تُنشر.
      mainSections: content('mainSections').filter((x) => x.active).map(({ access, subs, ...x }) => x),
      layouts: Object.fromEntries(Object.keys(layouts).filter((id) => has(catalog.layouts, id)).map((id) => [id, slots(mergeLayout(id, layouts[id]))])),
      options: Object.fromEntries(Object.keys(lists).filter((id) => has(OPTION_LISTS, id)).map((id) => [id, options(id).map(({ id: x, label, active }) => ({ id: x, label, active }))])),
    };
  }

  // ─────────────────────────── الكتابة ───────────────────────────
  // العنوان في السجل: مفتاح إعداد، أو text:ID، أو layout:ID، أو options:ID. القيمة null في الثلاثة الأخيرة تعني «الأصلي».
  /** صندوق دولة الطلب للكتابة، يُنشأ عند أول تخصيص. */
  function own(box) {
    const all = (store.countryControl = isObj(store.countryControl) ? store.countryControl : {});
    const cc = countryNow();
    const layer = (all[cc] = isObj(all[cc]) ? all[cc] : { rev: 0 });
    return (layer[box] = isObj(layer[box]) ? layer[box] : {});
  }
  /** قيم الصفحات تُقبل بعد أن يفحصها مسار صفحتها، أو من سجل حفظه الخادم. */
  let pagesChecked = false;
  /** ما تتبعه الدولة إن لم يُخصّص لها شيء. */
  const base = (box, id) => (has(store.control[box], id) ? store.control[box][id] : null);
  function refOf(key) {
    const page = /^page:(.+)$/.exec(String(key));
    if (page) {
      const [, id] = page;
      if (!has(PAGES, id)) return null;
      const label = PAGES[id].title;
      // قيمتها لكل الدول في مكانها الأصلي، ولا تُكتب من هنا.
      if (!countryNow()) return { key, label, perms: [PAGES[id].perm], sensitive: false, read: () => null, check: () => { throw invalid(key, `«${label}» تُضبط من هنا لدولة محددة فقط.`); }, write: () => {} };
      return {
        key, label, perms: [PAGES[id].perm], sensitive: false,
        read: () => (custom('pages', id) ? layerOf(store).pages[id] : null),
        check: (v) => {
          if (v !== null && !(pagesChecked && isObj(v))) throw invalid(key, `عدّل «${label}» من صفحتها.`);
          return v;
        },
        write: (v) => {
          if (v === null) delete own('pages')[id];
          else own('pages')[id] = v;
        },
      };
    }
    const def = DEF_BY_KEY.get(key);
    const cc = countryNow();
    if (cc && (def ? !perCountry(def) : /^content:countries$/.test(String(key)))) throw invalid(key, `«${def ? def.label : 'الدول'}» إعداد واحد لكل الدول، ويُعدّل من بيئة «كل الدول».`);
    if (def) return { key, label: def.label, perms: def.perms, sensitive: def.sensitive, read: () => read(def), raw: () => readRaw(def), check: (v) => {
      const r = validate(def, v);
      if (r.error) throw invalid(key, r.error);
      return r.value;
    }, write: (v) => {
      if (cc) {
        // قيمة تطابق «كل الدول» لا تُحفظ للدولة، فتبقى تابعة لها.
        const values = own('values');
        delete values[key];
        if (!same(inCountry('', () => read(def)), v)) values[key] = v;
        return;
      }
      let [holder, field] = holderOf(def);
      if (!isObj(holder)) holder = store[def.path.split('.')[0]] = {};
      if (!def.path && v === def.default) delete holder[field];
      else holder[field] = v;
    } };
    const m = /^(text|style|layout|options|content):(.+)$/.exec(String(key));
    if (!m) return null;
    const [, kind, id] = m;
    const stored = (box) => ({
      sensitive: false,
      read: () => (custom(box, id) ? boxOf(box)[id] : null),
      write: (v) => {
        const holder = cc ? own(box) : store.control[box];
        if (v === null) delete holder[id];
        else holder[id] = v;
      },
    });
    if (kind === 'text' && textById.has(id)) {
      const t = textById.get(id);
      return { key, label: t.text.slice(0, 80), perms: ['texts.edit'], ...stored('texts'), check: (v) => checkText(key, t, v) };
    }
    if (kind === 'style' && textById.has(id) && textById.get(id).app !== false) {
      return { key, label: `شكل: ${textById.get(id).text.slice(0, 74)}`, perms: ['texts.edit'], ...stored('styles'), check: (v) => checkStyle(key, v) };
    }
    if (kind === 'layout' && has(catalog.layouts, id)) {
      return { key, label: catalog.layouts[id].title, perms: ['layout.edit'], ...stored('layouts'), check: (v) => checkLayout(key, id, v) };
    }
    if (kind === 'options' && has(OPTION_LISTS, id)) {
      return { key, label: OPTION_LISTS[id].title, perms: ['options.edit'], ...stored('options'), check: (v) => checkOptions(key, id, v) };
    }
    if (kind === 'content' && has(CONTENT, id)) {
      const categories = new Set(categoryList().map((c) => c.id));
      return {
        key,
        label: CONTENT[id].title,
        perms: [CONTENT[id].perm],
        ...stored('content'),
        check: (v) => {
          // قسم عليه طلبات لا يُحذف: يُوقف ويبقى سجله.
          if (id === 'mainSections' && (v === null || Array.isArray(v))) {
            const keep = new Set([...(v || []).filter(isObj).map((m) => m.id), ...(cc ? inCountry('', () => content(id)).map((m) => m.id) : [])]);
            const lost = (cc && v === null ? [] : content(id)).find((m) => !keep.has(m.id) && versions.hasOrders(m.id));
            if (lost) throw invalid(key, `على القسم «${lost.label}» طلبات مسجلة، فلا يُحذف. أوقفه ليختفي من التطبيق ويبقى سجله.`);
          }
          if (v === null) return null;
          const rentals = new Set(((store.content || {}).categories || []).filter((c) => c.rental === true).map((c) => c.id));
          const list = CONTENT[id].check(v, { current: content(id), categories, rentals, sections: new Set(content('mainSections').map((m) => m.id)), userExists: (u) => has(store.users || {}, u), fail: (m) => invalid(key, m) });
          return list.length || cc ? list : null;
        },
      };
    }
    return null;
  }

  function checkText(key, t, v) {
    if (v === null) return null;
    if (typeof v !== 'string') throw invalid(key, 'اكتب نصاً.');
    const s = v.replace(/\r/g, '').replace(/[\u0000-\u0009\u000b-\u001f\u007f]/g, ' ').trim();
    if (!s) throw invalid(key, 'النص فارغ. لاسترجاع الأصلي استخدم «استرجاع».');
    if (s.length > TEXT_MAX) throw invalid(key, `النص أطول من ${TEXT_MAX} حرف.`);
    if (t.vars) {
      const unknown = [...s.matchAll(/\{([^{}]*)\}/g)].find((m) => !t.vars.includes(m[1]));
      if (unknown) throw invalid(key, `«${unknown[0]}» غير معروف. المتاح في هذا النص: ${t.vars.map((x) => `{${x}}`).join(' ')}`);
    }
    return s === (countryNow() ? base('texts', t.id) || t.text : t.text) ? null : s;
  }

  /** شكل نص واحد: لونه ونسبة حجمه وسماكته وإخفاؤه. ما لم يُذكر يبقى كما صممه التطبيق. */
  function checkStyle(key, v) {
    if (v === null) return null;
    if (!isObj(v)) throw invalid(key, 'شكل النص غير صحيح.');
    const out = {};
    if (v.color) {
      if (typeof v.color !== 'string' || !/^#[0-9a-fA-F]{6}$/.test(v.color)) throw invalid(key, 'اللون غير صحيح.');
      out.color = v.color.toUpperCase();
    }
    if (v.scale !== undefined && v.scale !== null && v.scale !== 1) {
      if (typeof v.scale !== 'number' || !(v.scale >= 0.7 && v.scale <= 1.6)) throw invalid(key, 'حجم النص من 70% إلى 160%.');
      out.scale = Math.round(v.scale * 100) / 100;
    }
    for (const k of ['bold', 'hidden']) {
      if (v[k] === undefined || v[k] === null) continue;
      if (typeof v[k] !== 'boolean') throw invalid(key, 'شكل النص غير صحيح.');
      if (k === 'bold' || v[k]) out[k] = v[k];
    }
    return Object.keys(out).length ? out : null;
  }

  function checkLayout(key, id, v) {
    if (v === null) return null;
    if (!Array.isArray(v) || !v.length) throw invalid(key, 'قائمة العناصر غير صحيحة.');
    const known = new Map(catalog.layouts[id].items.map((x) => [x.id, x]));
    const seen = new Set();
    for (const s of v) {
      const x = isObj(s) && known.get(s.id);
      if (!x || seen.has(s.id) || typeof s.visible !== 'boolean') throw invalid(key, 'قائمة العناصر غير صحيحة.');
      if (x.locked && !s.visible) throw invalid(key, `لا يمكن إخفاء «${x.label}».`);
      seen.add(s.id);
    }
    const next = slots(mergeLayout(id, v));
    return same(next, slots(mergeLayout(id, countryNow() ? base('layouts', id) : null))) ? null : next;
  }

  function checkOptions(key, id, v) {
    const cc = countryNow();
    if (v === null) {
      if (cc) return null;
      // العناصر المضافة قد تكون مخزنة في بيانات، فتبقى معطّلة بدل حذفها.
      const custom = options(id).filter((x) => !x.builtin);
      return custom.length ? [...defaultsOf(id), ...custom.map((x) => ({ id: x.id, label: x.label, active: false }))] : null;
    }
    if (!Array.isArray(v) || !v.length || v.length > OPTIONS_MAX) throw invalid(key, `القائمة من 1 إلى ${OPTIONS_MAX} عنصراً.`);
    const current = new Map(options(id).map((x) => [x.id, x]));
    const out = [];
    const seen = new Set();
    for (const s of v) {
      if (!isObj(s)) throw invalid(key, 'عنصر غير صحيح.');
      const label = clean(s.label, 61);
      if (label.length < 2 || label.length > 60) throw invalid(key, 'اسم العنصر من حرفين إلى 60 حرفاً.');
      if (s.active !== undefined && typeof s.active !== 'boolean') throw invalid(key, 'حالة العنصر تشغيل أو إيقاف فقط.');
      if (cc && !current.has(clean(s.id, 61))) throw invalid(key, 'أضف العنصر الجديد من «كل الدول» أولاً، ثم فعّله أو أوقفه في هذه الدولة.');
      const x = clean(s.id, 61) || (LABEL_IS_ID.has(id) ? label : 'x' + crypto.randomBytes(5).toString('hex'));
      if (OPTION_LISTS[id].fixed && !current.has(x)) throw invalid(key, 'فعّل من العناصر الموجودة. لا يمكن إضافة عنصر جديد لهذه القائمة.');
      const okId = current.has(x) || (LABEL_IS_ID.has(id) ? x === label : /^[A-Za-z][A-Za-z0-9_]{1,39}$/.test(x) && !(x in {}));
      if (!okId) throw invalid(key, `معرّف العنصر «${label}» غير صحيح.`);
      if (seen.has(x)) throw invalid(key, `العنصر «${label}» مكرر.`);
      seen.add(x);
      out.push({ id: x, label, active: s.active !== false });
    }
    // ما لم يُرسل يُعطّل ولا يُحذف، لأن بيانات قديمة قد تحمله.
    for (const x of current.values()) if (!seen.has(x.id)) out.push({ id: x.id, label: x.label, active: false });
    if (out.length > OPTIONS_MAX) throw invalid(key, `الحد الأقصى ${OPTIONS_MAX} عنصراً مع المعطّل.`);
    if (!out.some((x) => x.active)) throw invalid(key, 'أبقِ عنصراً واحداً مفعّلاً على الأقل.');
    return same(out, cc ? inCountry('', () => options(id)).map(({ id: x, label, active }) => ({ id: x, label, active })) : defaultsOf(id)) ? null : out;
  }

  /** يفحص كل التغييرات معاً قبل أي كتابة، ويعيد ما سيتغير فعلاً. */
  function plan(changes, { max = MAX_CHANGES, allowed } = {}) {
    if (!isObj(changes) || !Object.keys(changes).length) throw new ControlError(400, 'INVALID_INPUT', 'لا يوجد تغيير.');
    const keys = Object.keys(changes);
    if (keys.length > max) throw new ControlError(400, 'INVALID_INPUT', `الحد الأقصى ${max} تغيير في المرة الواحدة.`);
    const out = [];
    for (const key of keys) {
      const ref = refOf(key);
      if (!ref) throw invalid(key, 'إعداد غير معروف.');
      if (allowed && !allowed(ref)) throw new ControlError(403, 'FORBIDDEN', `لا تملك صلاحية تعديل «${ref.label}».`, { key });
      const to = ref.check(changes[key]);
      // المقارنة بالمخزن الخام: قيمة خارج الحدود تُقرأ كالافتراضي لكنها تبقى خاطئة حتى تُكتب من جديد.
      const from = ref.raw ? ref.raw() : ref.read();
      if (!same(from, to)) out.push({ ref, from, to });
    }
    const next = (k) => {
      const c = out.find((x) => x.ref.key === k);
      return c ? c.to : get(k);
    };
    for (const [low, high, message] of ORDERED) {
      const touched = out.find((x) => x.ref.key === low || x.ref.key === high);
      if (touched && next(low) > next(high)) throw invalid(touched.ref.key, message);
    }
    return out;
  }

  function record(changes, { by, source, note = '' }) {
    const c = store.control;
    const cc = countryNow();
    if (cc) {
      own('values');
      const layer = store.countryControl[cc];
      layer.rev = (Number(layer.rev) || 0) + 1;
      for (const box of BOXES) if (isObj(layer[box]) && !Object.keys(layer[box]).length) delete layer[box];
    } else c.rev += 1;
    c.history.push({ id: 'h' + crypto.randomBytes(8).toString('hex'), at: iso(), by, source, note: clean(note, 200), ...(cc ? { country: cc } : {}), changes });
    if (c.history.length > HISTORY_MAX) c.history.splice(0, c.history.length - HISTORY_MAX);
    let bytes = 0;
    for (let i = c.history.length - 1; i >= 0; i--) {
      bytes += Buffer.byteLength(JSON.stringify(c.history[i]));
      if (bytes > HISTORY_BYTES && i < c.history.length - 1) {
        c.history.splice(0, i + 1);
        break;
      }
    }
  }
  const view = (list) => list.map(({ ref, from, to }) => ({ key: ref.key, label: ref.label, from, to }));
  /** يكتب خطة مفحوصة في الذاكرة ويسجلها. الحفظ على المستدعي. */
  function commit(list, meta) {
    if (!list.length) return false;
    for (const { ref, to } of list) ref.write(to);
    if (list.some((x) => ['content:mainSections', 'content:listingFields'].includes(x.ref.key))) versions.sync(meta.by);
    record(view(list), meta);
    return true;
  }

  // المسارات القديمة تعدّل القيم في مكانها، فنسجل الفرق ليظهر في السجل نفسه ويقبل التراجع.
  const snapshot = () => new Map(DEFS.map((d) => [d.key, read(d)]));
  function recordDiff(req, before, source = 'admin') {
    const changes = DEFS.map((d) => ({ key: d.key, label: d.label, from: before.get(d.key), to: read(d) })).filter((x) => !same(x.from, x.to));
    if (changes.length) record(changes, { by: req.admin.username, source });
    return changes.length > 0;
  }

  // ─────────────────────────── الجدولة ───────────────────────────
  let actorCan = () => false;
  let onFailure = () => {};
  const valuesOf = (list) => Object.fromEntries(list.map((x) => [x.key, x.to]));
  function trimScheduled() {
    const s = store.control.scheduled;
    const finished = s.filter((x) => !['pending', 'active'].includes(x.status));
    const drop = new Set(finished.slice(0, Math.max(0, finished.length - MAX_FINISHED)));
    if (drop.size) store.control.scheduled = s.filter((x) => !drop.has(x));
  }
  function finish(task, status, error = '') {
    Object.assign(task, { status, error, finishedAt: iso() });
  }
  function execute(task, now) {
    // انتهت نافذتها كلها والخادم متوقف: لا أثر لتنفيذها ثم إرجاعها.
    if (task.revertAt && Date.parse(task.revertAt) <= now) return finish(task, 'missed', 'انتهت مدة التغيير قبل تنفيذه.');
    const list = plan(valuesOf(task.changes), { allowed: (ref) => actorCan(task.by, 'control.schedule') && actorCan(task.by, ref.perms) });
    commit(list, { by: task.by, source: 'schedule', note: task.note });
    task.applied = view(list);
    if (task.revertAt) task.status = 'active';
    else finish(task, 'done');
  }
  function revert(task) {
    // نعيد فقط ما بقي كما وضعته المهمة؛ ما عدّله مسؤول بعدها يبقى.
    const back = (task.applied || []).filter((x) => {
      const ref = refOf(x.key);
      return ref && same(ref.read(), x.to);
    });
    if (back.length) commit(plan(Object.fromEntries(back.map((x) => [x.key, x.from]))), { by: task.by, source: 'schedule', note: task.note });
    finish(task, 'reverted');
  }
  /** الحدث المستحق الأقدم: تنفيذ أو إرجاع. عند تساوي الوقت الإرجاع أولاً، ثم الأقدم إنشاءً. */
  function nextDue(now) {
    let best = null;
    for (const task of store.control.scheduled) {
      if (task.status !== 'pending' && task.status !== 'active') continue;
      const undo = task.status === 'active';
      const t = Date.parse(undo ? task.revertAt : task.at);
      if (t <= now && (!best || t < best.t || (t === best.t && undo && !best.undo))) best = { task, t, undo };
    }
    return best;
  }
  /** ينفذ كل ما حان وقته بترتيب مواعيده، ويحفظ مرة واحدة وفقط إذا نُفذ شيء. */
  function runSchedule(now = Date.now()) {
    let worked = false;
    // كل حدث ينقل المهمة إلى حالة تالية، فالحلقة منتهية حتماً.
    for (let e = nextDue(now); e; e = nextDue(now)) {
      worked = true;
      try {
        if (e.undo) revert(e.task);
        else execute(e.task, now);
      } catch (err) {
        finish(e.task, 'failed', e.undo ? `تعذر الإرجاع وبقيت القيم المجدولة: ${err.message}` : err.message);
        onFailure(e.task, e.undo);
      }
    }
    if (worked) {
      trimScheduled();
      saveStore(store);
    }
    return worked;
  }

  /** مهمة قائمة تمس أحد المفاتيح في نافذة متقاطعة [at, revertAt)، أو في اللحظة نفسها. */
  function scheduleClash(keys, at, revertAt) {
    for (const task of store.control.scheduled) {
      if (task.status !== 'pending' && task.status !== 'active') continue;
      const hit = task.changes.find((c) => keys.includes(c.key));
      if (!hit) continue;
      const start = Date.parse(task.at);
      const end = task.revertAt ? Date.parse(task.revertAt) : null;
      // المهمة الدائمة نقطة واحدة، والنافذة تشمل بدايتها دون نهايتها.
      const overlap = start === at || (start < at ? end !== null && at < end : revertAt !== null && start < revertAt);
      if (overlap) return { task, key: hit.key, label: hit.label };
    }
    return null;
  }

  // ─────────────────────────── المسارات ───────────────────────────
  let copyEnvironment;
  let savePage;
  function register(app, adminApi) {
    const { requireReauth } = adminApi;
    const { requirePerm, hasPerm, reauthOk, audit } = adminApi;
    actorCan = adminApi.actorCan;
    // يظهر أيضاً في تنبيهات النظرة العامة، ويصل صاحب المهمة إن كان مشرفاً في تطبيق المستخدمين.
    onFailure = (task, undo) => {
      audit({}, 'control.schedule.failed', { id: task.id, by: task.by, step: undo ? 'revert' : 'apply', error: task.error });
      if (String(task.by).startsWith('u:')) {
        adminApi.notify({ title: 'فشل تغيير مجدول', body: task.error, audience: task.by.slice(2), kind: 'admin', ref: task.id });
      }
    };
    const can = (admin, ref) => ref.perms.some((p) => hasPerm(admin, p));
    const KEY_PERMS = [...new Set(DEFS.flatMap((d) => d.perms))];

    const route = (fn) => (req, res) => {
      try {
        return fn(req, res);
      } catch (e) {
        if (!(e instanceof ControlError)) throw e;
        return res.status(e.status).json({ error: e.message, code: e.code, ...e.extra });
      }
    };
    const needReauth = (req, list) => {
      if (list.some((x) => x.ref.sensitive) && !reauthOk(req)) throw new ControlError(428, 'REAUTH_REQUIRED', 'أكد كلمة المرور للمتابعة.');
    };
    const checkRev = (b) => {
      if (b.baseRev !== undefined && b.baseRev !== revNow()) {
        throw new ControlError(409, 'CONTROL_CONFLICT', 'عدّل مسؤول آخر الإعدادات. حدّث الصفحة ثم أعد المحاولة.', { rev: revNow() });
      }
    };
    const page = (q) => ({
      offset: Math.max(0, parseInt(q.offset, 10) || 0),
      limit: Math.max(1, Math.min(100, parseInt(q.limit, 10) || 50)),
    });
    /** يفحص ويكتب ويسجل ويحفظ مرة واحدة. */
    function apply(req, changes, meta, opts = {}) {
      let list;
      pagesChecked = opts.pages === true;
      try {
        list = plan(changes, { ...opts, allowed: (ref) => can(req.admin, ref) });
      } finally {
        pagesChecked = false;
      }
      needReauth(req, list);
      if (commit(list, { by: req.admin.username, ...meta })) {
        audit(req, `control.${meta.source}`, { note: clean(meta.note, 200) || undefined, changes: view(list).slice(0, 30).map((x) => ({ key: x.key, from: brief(x.from), to: brief(x.to) })) });
        saveStore(store);
      }
      return list;
    }
    /** يحفظ لدولة الطلب ما اختلف في الصفحة عن «كل الدول». القيمة [next] فحصها مسار الصفحة. */
    savePage = (req, name, next, more = {}) => {
      const base = PAGES[name].base(store) || {};
      const diff = Object.fromEntries(Object.entries(next).filter(([k, v]) => !same(v, base[k])));
      apply(req, { [`page:${name}`]: Object.keys(diff).length ? JSON.parse(JSON.stringify(diff)) : null, ...more }, { source: 'page' }, { pages: true });
      return pageOf(store, name);
    };
    const brief = (v) => (typeof v === 'string' ? v.slice(0, 80) : isObj(v) || Array.isArray(v) ? '…' : v);

    app.get('/api/admin/control', requirePerm(...KEY_PERMS), (req, res) => {
      const groups = [];
      for (const g of GROUPS) {
        const cc = countryNow();
        const fields = DEFS.filter((d) => d.group === g.id && can(req.admin, d) && (!cc || perCountry(d))).map((d) => {
          const value = read(d);
          const normal = cc ? inCountry('', () => read(d)) : d.default;
          return {
            key: d.key, label: d.label, help: d.help, type: d.type, default: normal, value,
            ...(d.min !== undefined ? { min: d.min } : {}),
            ...(d.max !== undefined ? { max: d.max } : {}),
            unit: d.unit, ...(d.options ? { options: d.options } : {}), ...(d.multiline ? { multiline: true } : {}),
            sensitive: d.sensitive, modified: !same(readRaw(d), normal),
          };
        });
        if (fields.length) groups.push({ ...g, fields });
      }
      res.json({ ok: true, rev: revNow(), groups });
    });

    const onlyKeys = (changes) => {
      for (const k of Object.keys(isObj(changes) ? changes : {})) if (!DEF_BY_KEY.has(k)) throw invalid(k, 'إعداد غير معروف.');
      return changes;
    };
    app.put('/api/admin/control', requirePerm(...KEY_PERMS), route((req, res) => {
      const b = req.body || {};
      checkRev(b);
      const list = apply(req, onlyKeys(b.changes), { source: 'admin', note: b.note });
      res.json({ ok: true, rev: revNow(), changed: list.length });
    }));

    app.post('/api/admin/control/reset', requirePerm(...KEY_PERMS, ...Object.values(PAGES).map((p) => p.perm)), route((req, res) => {
      const b = req.body || {};
      checkRev(b);
      if (!Array.isArray(b.keys)) throw new ControlError(400, 'INVALID_INPUT', 'حدد الإعدادات المطلوب استرجاعها.');
      const changes = {};
      for (const k of b.keys) {
        const def = DEF_BY_KEY.get(k);
        if (/^page:/.test(String(k)) && refOf(k)) {
          changes[k] = null;
          continue;
        }
        if (!def) throw invalid(String(k).slice(0, 80), 'إعداد غير معروف.');
        changes[k] = countryNow() ? inCountry('', () => read(def)) : def.default;
      }
      // «استرجاع الكل» يرسل كل المفاتيح دفعة واحدة.
      const list = apply(req, changes, { source: 'reset', note: b.note }, { max: 500 });
      res.json({ ok: true, rev: revNow(), changed: list.length });
    }));

    // ينسخ بيئة دولة إلى الدولة الحالية، أو يعيدها كما في «كل الدول» إن كان المصدر فارغاً. التغيير يُسجَّل ويقبل التراجع.
    copyEnvironment = (req, from) => {
      const kinds = { texts: 'text', styles: 'style', layouts: 'layout', options: 'options', content: 'content', pages: 'page' };
      const changes = {};
      const mine = layerOf(store) || {};
      const other = (from && layerOf(store, from)) || {};
      for (const k of Object.keys(mine.values || {})) changes[k] = inCountry('', () => read(DEF_BY_KEY.get(k)));
      for (const [k, v] of Object.entries(other.values || {})) changes[k] = v;
      for (const [box, kind] of Object.entries(kinds)) {
        for (const id of Object.keys(mine[box] || {})) changes[`${kind}:${id}`] = null;
        for (const [id, v] of Object.entries(other[box] || {})) changes[`${kind}:${id}`] = v;
      }
      if (!Object.keys(changes).length) return [];
      return apply(req, changes, { source: from ? 'copy' : 'reset', note: from ? `نسخ من ${from}` : 'كما في كل الدول' }, { max: 5000, pages: true });
    };

    app.get('/api/admin/control/history', requirePerm('control.history', 'control.rollback'), (req, res) => {
      const { offset, limit } = page(req.query);
      const key = clean(req.query.key, 80);
      const all = store.control.history.filter((h) => !key || h.changes.some((c) => c.key === key)).reverse();
      // قيم المفاتيح التي لا يملك القارئ صلاحيتها تُخفى، ويبقى أنها تغيّرت ومن غيّرها.
      const mask = (c) => {
        const ref = inCountry('', () => refOf(c.key));
        return (ref ? can(req.admin, ref) : req.admin.role === 'owner') ? c : { key: c.key, label: c.label, from: null, to: null, hidden: true };
      };
      res.json({ ok: true, total: all.length, items: all.slice(offset, offset + limit).map((h) => ({ ...h, changes: h.changes.map(mask) })) });
    });

    app.post('/api/admin/control/history/:id/rollback', requirePerm('control.rollback'), route((req, res) => {
      const b = req.body || {};
      checkRev(b);
      const entry = store.control.history.find((h) => h.id === req.params.id);
      if (!entry) throw new ControlError(404, 'NOT_FOUND', 'التغيير غير موجود في السجل.');
      const cc = entry.country || '';
      const list = inCountry(cc, () => {
      const changes = {};
      for (const c of entry.changes) {
        const ref = refOf(c.key);
        if (!ref) throw invalid(c.key, 'هذا الإعداد لم يعد موجوداً.');
        const now = ref.read();
        if (b.force !== true && !same(now, c.to) && !same(now, c.from)) {
          throw new ControlError(409, 'CONTROL_CONFLICT', `تغيّر «${ref.label}» بعد هذا التعديل.`, { key: c.key, rev: revNow() });
        }
        changes[c.key] = c.from;
      }
      // سجل قديم من مسار آخر قد يفوق الحد العام لعدد التغييرات.
      return apply(req, changes, { source: 'rollback', note: `تراجع عن تعديل ${entry.at.slice(0, 16).replace('T', ' ')}` }, { max: 1000, pages: true });
      });
      res.json({ ok: true, rev: revNow(), changed: list.length });
    }));

    // ── الجدولة ──
    const taskView = (t) => ({ id: t.id, at: t.at, revertAt: t.revertAt || null, changes: t.changes, note: t.note || '', by: t.by, status: t.status, error: t.error || '', createdAt: t.createdAt, finishedAt: t.finishedAt || null });
    const tasks = () => [...store.control.scheduled].sort((a, b) => String(b.at).localeCompare(String(a.at))).map(taskView);
    app.get('/api/admin/control/schedule', requirePerm('control.schedule'), (req, res) => res.json({ ok: true, items: tasks() }));

    app.post('/api/admin/control/schedule', requirePerm('control.schedule'), route((req, res) => {
      const b = req.body || {};
      const now = Date.now();
      const time = (v) => (typeof v === 'string' ? Date.parse(v) : NaN);
      const at = time(b.at);
      if (!(at > now && at < now + YEAR_MS)) throw new ControlError(400, 'INVALID_INPUT', 'اختر وقتاً في المستقبل خلال سنة.');
      const revertAt = b.revertAt === undefined || b.revertAt === null || b.revertAt === '' ? null : time(b.revertAt);
      if (revertAt !== null && !(revertAt > at && revertAt < now + YEAR_MS)) throw new ControlError(400, 'INVALID_INPUT', 'وقت الإرجاع يجب أن يكون بعد وقت التنفيذ.');
      if (store.control.scheduled.filter((x) => ['pending', 'active'].includes(x.status)).length >= MAX_PENDING) {
        throw new ControlError(429, 'LIMIT', `الحد الأقصى ${MAX_PENDING} تغيير مجدول.`);
      }
      const changes = onlyKeys(b.changes);
      const clash = scheduleClash(Object.keys(isObj(changes) ? changes : {}), at, revertAt);
      if (clash) {
        const t = clash.task;
        throw new ControlError(409, 'SCHEDULE_CONFLICT', `«${clash.label}» له تغيير مجدول آخر في الفترة نفسها. ألغه أو اختر وقتاً آخر.`, { key: clash.key, id: t.id, at: t.at, revertAt: t.revertAt || null });
      }
      const effective = plan(changes, { allowed: (ref) => can(req.admin, ref) });
      // المقارنة بالحالي لا تكفي: القيمة قد تتغير قبل الموعد، فنحفظ كل ما طُلب ونطلب التأكيد لأي حساس.
      const list = Object.keys(changes).map((k) => {
        const ref = refOf(k);
        const hit = effective.find((x) => x.ref.key === k);
        return hit || { ref, from: ref.read(), to: ref.read() };
      });
      needReauth(req, list);
      const task = { id: 's' + crypto.randomBytes(8).toString('hex'), at: iso(at), revertAt: revertAt === null ? null : iso(revertAt), changes: view(list), note: clean(b.note, 200), by: req.admin.username, status: 'pending', error: '', createdAt: iso() };
      store.control.scheduled.push(task);
      audit(req, 'control.schedule', { id: task.id, at: task.at, revertAt: task.revertAt, keys: Object.keys(changes) });
      saveStore(store);
      res.status(201).json({ ok: true, items: tasks() });
    }));

    app.post('/api/admin/control/schedule/:id/cancel', requirePerm('control.schedule'), route((req, res) => {
      const task = store.control.scheduled.find((x) => x.id === req.params.id);
      if (!task) throw new ControlError(404, 'NOT_FOUND', 'التغيير المجدول غير موجود.');
      if (!['pending', 'active'].includes(task.status)) throw new ControlError(409, 'CONFLICT', 'انتهى هذا التغيير ولا يمكن إلغاؤه.');
      const refs = task.changes.map((c) => refOf(c.key)).filter(Boolean);
      const denied = refs.find((ref) => !can(req.admin, ref));
      if (denied) throw new ControlError(403, 'FORBIDDEN', `لا تملك صلاحية تعديل «${denied.label}».`, { key: denied.key });
      // المهمة المنفذة التي تنتظر الإرجاع: يُلغى الإرجاع وتبقى قيمها.
      finish(task, 'cancelled', task.status === 'active' ? 'أُلغي الإرجاع التلقائي وبقيت القيم.' : '');
      trimScheduled();
      audit(req, 'control.schedule.cancel', { id: task.id });
      saveStore(store);
      res.json({ ok: true, items: tasks() });
    }));

    // ── التصدير والاستيراد ── الحساس لا يُصدَّر، والمفاتيح السرية ليست في السجل أصلاً.
    app.get('/api/admin/control/export', requirePerm('control.export'), (req, res) => {
      const values = Object.fromEntries(DEFS.filter((d) => !d.sensitive && can(req.admin, d)).map((d) => [d.key, read(d)]));
      audit(req, 'control.export', { keys: Object.keys(values).length });
      res.json({ ok: true, v: 1, rev: revNow(), exportedAt: iso(), values });
    });

    app.post('/api/admin/control/import', requirePerm('control.transfer'), route((req, res) => {
      const b = req.body || {};
      if (!isObj(b.values) || !Object.keys(b.values).length || Object.keys(b.values).length > 500) {
        throw new ControlError(400, 'INVALID_INPUT', 'ملف الإعدادات غير صحيح.');
      }
      if (b.dryRun !== undefined && typeof b.dryRun !== 'boolean') throw new ControlError(400, 'INVALID_INPUT', 'dryRun قيمة منطقية فقط.');
      checkRev(b);
      const errors = [];
      const good = {};
      for (const [k, v] of Object.entries(b.values)) {
        const def = DEF_BY_KEY.get(k);
        const r = def ? validate(def, v) : { error: 'إعداد غير معروف.' };
        if (r.error) errors.push({ key: k.slice(0, 80), error: r.error });
        else if (!can(req.admin, def) && !same(read(def), r.value)) errors.push({ key: k, error: `لا تملك صلاحية تعديل «${def.label}».` });
        else if (can(req.admin, def)) good[k] = r.value;
      }
      let list = [];
      if (Object.keys(good).length) {
        try {
          list = plan(good, { max: 500 });
        } catch (e) {
          if (!(e instanceof ControlError)) throw e;
          errors.push({ key: e.extra.key || '', error: e.message });
        }
      }
      if (b.dryRun === true) return res.json({ ok: true, rev: revNow(), changes: view(list), errors });
      if (errors.length) throw new ControlError(400, 'INVALID_CONTROL', 'في الملف قيم غير صحيحة، ولم يُطبّق شيء.', { key: errors[0].key, errors });
      const done = apply(req, good, { source: 'import', note: b.note }, { max: 500 });
      res.json({ ok: true, rev: revNow(), changes: view(done), errors });
    }));

    // ── النصوص ──
    app.get('/api/admin/control/texts', requirePerm('texts.edit'), (req, res) => {
      const { offset, limit } = page(req.query);
      const q = clean(req.query.q, 80);
      const group = clean(req.query.group, 60);
      const [T, styles] = [boxOf('texts'), boxOf('styles')];
      const list = catalog.texts.filter((t) => {
        if (group && t.group !== group) return false;
        if (req.query.modified === '1' && !custom('texts', t.id) && !custom('styles', t.id)) return false;
        return !q || t.text.includes(q) || (has(T, t.id) && T[t.id].includes(q));
      });
      res.json({
        ok: true,
        rev: revNow(),
        total: list.length,
        groups: textGroups,
        items: list.slice(offset, offset + limit).map((t) => ({ id: t.id, text: t.text, group: t.group, value: has(T, t.id) ? T[t.id] : t.text, modified: custom('texts', t.id), app: t.app !== false, style: has(styles, t.id) ? styles[t.id] : null, ...(t.vars ? { vars: t.vars } : {}) })),
      });
    });
    app.put('/api/admin/control/texts', requirePerm('texts.edit'), route((req, res) => {
      const b = req.body || {};
      checkRev(b);
      const changes = Object.fromEntries([
        ...Object.entries(isObj(b.changes) ? b.changes : {}).map(([id, v]) => [`text:${id}`, v]),
        ...Object.entries(isObj(b.styles) ? b.styles : {}).map(([id, v]) => [`style:${id}`, v]),
      ]);
      const list = apply(req, changes, { source: 'texts', note: b.note });
      res.json({ ok: true, rev: revNow(), changed: list.length });
    }));

    // ── الترتيب ──
    const layoutView = (id) => ({ id, title: catalog.layouts[id].title, modified: custom('layouts', id), items: mergeLayout(id, boxOf('layouts')[id]) });
    app.get('/api/admin/control/layouts', requirePerm('layout.edit'), (req, res) => {
      res.json({ ok: true, rev: revNow(), layouts: Object.keys(catalog.layouts).map(layoutView) });
    });
    app.put('/api/admin/control/layouts/:id', requirePerm('layout.edit'), route((req, res) => {
      const { id } = req.params;
      if (!has(catalog.layouts, id)) throw new ControlError(404, 'NOT_FOUND', 'القائمة غير موجودة.');
      const b = req.body || {};
      checkRev(b);
      if (b.items === undefined) throw invalid(`layout:${id}`, 'قائمة العناصر غير صحيحة.');
      apply(req, { [`layout:${id}`]: b.items }, { source: 'layout', note: b.note });
      res.json({ ok: true, rev: revNow(), layout: layoutView(id) });
    }));

    // ── قوائم الاختيارات ──
    const listView = (id) => ({ id, title: OPTION_LISTS[id].title, fixed: OPTION_LISTS[id].fixed === true, modified: custom('options', id), items: options(id) });
    app.get('/api/admin/control/options', requirePerm('options.edit'), (req, res) => {
      res.json({ ok: true, rev: revNow(), lists: Object.keys(OPTION_LISTS).map(listView) });
    });
    app.put('/api/admin/control/options/:id', requirePerm('options.edit'), route((req, res) => {
      const { id } = req.params;
      if (!has(OPTION_LISTS, id)) throw new ControlError(404, 'NOT_FOUND', 'القائمة غير موجودة.');
      const b = req.body || {};
      checkRev(b);
      if (b.items === undefined) throw invalid(`options:${id}`, 'قائمة العناصر غير صحيحة.');
      apply(req, { [`options:${id}`]: b.items }, { source: 'options', note: b.note });
      res.json({ ok: true, rev: revNow(), list: listView(id) });
    }));

    // ── خانات الإعلان والمربعات المضافة ──
    const contentPerm = (req, res, next) => {
      if (!has(CONTENT, req.params.id)) return res.status(404).json({ error: 'القسم غير موجود.', code: 'NOT_FOUND' });
      return requirePerm(CONTENT[req.params.id].perm)(req, res, next);
    };
    /** أسماء المستخدمين المختارين في قواعد الظهور، بلا أرقامهم. */
    const accessNames = () => {
      const rules = content('mainSections').flatMap((m) => [m.access, ...Object.values(m.subs || {})]).filter(Boolean);
      return Object.fromEntries(rules.flatMap((r) => r.users).filter((u) => has(store.users || {}, u)).map((u) => [u, store.users[u].name || 'بدون اسم']));
    };
    const contentView = (id) => ({ ok: true, rev: revNow(), id, title: CONTENT[id].title, max: CONTENT[id].max, items: content(id), modified: custom('content', id) });
    app.get('/api/admin/control/content/:id', contentPerm, (req, res) => {
      const meta = req.params.id === 'countries' ? { all: COUNTRIES } : req.params.id === 'boards' ? { ...boardMeta, targets: { none: 'لا شيء', ...TILE_TARGETS }, screens: TILE_SCREENS, mains: Object.fromEntries(content('mainSections').map((m) => [m.id, m.label])) } : req.params.id === 'paymentMethods' ? { kinds: payments.KINDS, uses: payments.USES } : req.params.id === 'landmarks' ? { countries: Object.fromEntries(COUNTRIES.map((c) => [c.id || c.iso, c.name || c.label])), builtin: LANDMARKS.map(({ file, ...x }) => ({ ...x, imageUrl: imageOf({ ...x, file }, store.mediaLibrary) })) } : req.params.id === 'tiles' ? { places: TILE_PLACES, targets: TILE_TARGETS, screens: TILE_SCREENS } : req.params.id === 'mainSections' ? { ops: SECTION_OPS, templates: SECTION_TEMPLATES, layouts: SECTION_LAYOUTS, kinds: SECTION_KINDS, services: SECTION_SERVICES, jobs: SECTION_JOBS, styles: BUTTON_STYLES, modes: PUBLISH_MODES, video: PUBLISH_VIDEO, who: PUBLISH_WHO, descModes: PUBLISH_DESC, fields: PUBLISH_FIELDS, accounts: ACCESS_ACCOUNTS, parts: SCREEN_PARTS, sorts: SCREEN_SORTS, subStyles: SUB_STYLES, people: accessNames(), countries: Object.fromEntries(COUNTRIES.map((c) => [c.iso, c.name])) } : { types: FIELD_TYPES };
      res.json({ ...contentView(req.params.id), ...meta, categories: categoryList() });
    });
    // حساب التحويل يستقبل مال المستخدمين، فتغييره يطلب كلمة المرور.
    const moneyGuard = (req, res, next) => (req.params.id === 'paymentMethods' ? requireReauth(req, res, next) : next());
    app.put('/api/admin/control/content/:id', contentPerm, moneyGuard, route((req, res) => {
      const { id } = req.params;
      const b = req.body || {};
      checkRev(b);
      if (b.items === undefined) throw invalid(`content:${id}`, 'قائمة العناصر غير صحيحة.');
      const before = store.content.categories;
      if (countryNow() && b.items !== null && id === 'mainSections' && Array.isArray(b.items) && b.items.some((m) => isObj(m) && Array.isArray(m.newItems) && m.newItems.length)) {
        throw invalid('content:mainSections', 'القسم الفرعي الجديد يُضاف من «كل الدول» أولاً، ثم تختاره هنا لهذه الدولة.');
      }
      const fresh = b.items === null && countryNow() ? { items: null, added: [] } : id === 'mainSections' ? newSubSections(b.items, before || [], (m) => invalid(`content:${id}`, m)) : { items: b.items, added: [] };
      if (fresh.added.length) store.content.categories = [...(before || []), ...fresh.added];
      try {
        apply(req, { [`content:${id}`]: fresh.items }, { source: 'content', note: b.note });
      } catch (e) {
        // رُفض القسم الرئيسي: لا تبقى أقسامه الفرعية وحدها.
        store.content.categories = before;
        throw e;
      }
      res.json(contentView(id));
    }));

    // ── نسخ القسم الرئيسي والرجوع إليها ──
    const sectionPerm = requirePerm(CONTENT.mainSections.perm);
    app.get('/api/admin/control/content/mainSections/:id/versions', sectionPerm, (req, res) => {
      const now = content('mainSections').find((m) => m.id === req.params.id);
      res.json({ ok: true, rev: revNow(), exists: Boolean(now), versions: versions.list(countryNow(), req.params.id).map((v, i) => ({ id: v.id, no: v.no, at: v.at, by: v.by, current: i === 0 && Boolean(now), label: v.data.label, op: v.data.op, active: v.data.active !== false, items: v.data.items, fields: v.fields.length })) });
    });
    app.post('/api/admin/control/content/mainSections/:id/restore', sectionPerm, route((req, res) => {
      const b = req.body || {};
      checkRev(b);
      const v = versions.get(b.versionId);
      if (!v || v.sectionId !== req.params.id || v.country !== versions.envOf(countryNow())) throw new ControlError(404, 'NOT_FOUND', 'النسخة غير موجودة.');
      const list = content('mainSections');
      const next = list.some((m) => m.id === v.sectionId) ? list.map((m) => (m.id === v.sectionId ? v.data : m)) : [...list, v.data];
      apply(req, { 'content:mainSections': next }, { source: 'content', note: `الرجوع بالقسم «${v.data.label}» إلى النسخة ${v.no}` });
      res.json(contentView('mainSections'));
    }));

    setInterval(() => {
      try {
        runSchedule();
      } catch (e) {
        console.error('control schedule failed:', e.message);
      }
    }, 30000).unref();
  }

  /** كل عناصر الشاشات القابلة للترتيب بوضعها الحالي، صف لكل عنصر (لجداول القاعدة). */
  const screenItems = () => Object.keys(catalog.layouts).flatMap((id) => mergeLayout(id, store.control.layouts[id]).map((x, i) => ({
    id: `${id}:${x.id}`, screen: id, screen_label: catalog.layouts[id].title, label: x.label, visible: x.visible, position: i,
  })));

  /** كل خانات الإعلان: المشتركة ثم الخاصة بدول، لعرض إعلان نُشر من دولة أخرى. */
  const allFields = () => {
    const out = new Map(content('listingFields').map((f) => [f.id, f]));
    for (const l of [store.control, ...Object.values(store.countryControl || {})]) for (const f of (isObj(l) && isObj(l.content) && l.content.listingFields) || []) if (!out.has(f.id)) out.set(f.id, f);
    return [...out.values()];
  };

  /** عدد ما خُصّص لدولة في بيئتها. */
  const countCustom = (cc) => BOXES.reduce((n, b) => n + Object.keys((layerOf(store, cc) || {})[b] || {}).length, 0);

  return { countCustom, copyEnvironment: (req, from) => copyEnvironment(req, from), savePage: (...args) => savePage(...args), allFields, stampSection, inCountry, screenItems, get, content, translate, options, activeOption, optionLabel, optionMap, publicControl, snapshot, recordDiff, runSchedule, register };
}

module.exports = { createControl, ControlError };
