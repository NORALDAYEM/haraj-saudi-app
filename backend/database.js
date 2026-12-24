'use strict';
// قاعدة البيانات في تطبيق الإدارة: الجداول وروابطها وتصفحها وفحصها، والجداول والروابط التي تضيفها الإدارة، والنسخ إلى قاعدة ثانية.
const crypto = require('crypto');
const net = require('net');
const { GROUPS, TYPE_LABELS, cast } = require('./db_schema');
const { SCHEMA, allTables, snapshot, snapshotSlowly, createEngine, tab, q } = require('./db_engine');
const { createRecords, KEPT, sectionsOf } = require('./db_records');
const tools = require('./db_tools');
const { DEFS, DEF_BY_KEY, GROUPS: SETTING_GROUPS } = require('./control_schema');
const { PERM_BY_KEY } = require('./appearance_schema');
const { own } = require('./safe');

const MAX = { tables: 30, columns: 30, rows: 5000, links: 60, reports: 60, choices: 40 };
const PAGE = 50;
const FILLED = '(_hash IS NOT NULL OR _removed)';
// كتابة أبطأ من هذا تنتظر المطابقة المجمّعة، فلا يتأخر رد المستخدم مع كبر البيانات.
const SLOW_MS = 400;
const COLUMN_TYPES = ['text', 'int', 'num', 'bool', 'time', 'choice', 'link'];
const typeName = (id) => ({ link: 'ربط بجدول', choice: 'قائمة اختيار' }[id] || TYPE_LABELS[id]);
const labelCol = (t) => (['name', 'title', 'label', 'business_name', 'username', 'subject', 'number'].find((n) => t.cols.some((c) => c.name === n)) || (t.custom && (t.cols[1] || {}).name) || '');
const { timeCol } = tools;

/** سبب فشل الاتصال بلغة المالك، دون اسم الخادم أو المستخدم. */
function connectError(e) {
  const c = String((e && e.code) || '');
  if (c === 'ENOTFOUND' || c === 'EAI_AGAIN') return 'عنوان القاعدة غير صحيح أو غير موجود.';
  if (c === '28P01' || c === '28000') return 'اسم المستخدم أو كلمة المرور غير صحيحة.';
  if (c === '3D000') return 'اسم قاعدة البيانات غير موجود.';
  if (c === '42501') return 'هذا المستخدم لا يملك صلاحية إنشاء الجداول.';
  if (c === '53100' || c === '54000') return 'امتلأت مساحة القاعدة.';
  if (/timeout|ETIMEDOUT/i.test(c + String((e && e.message) || ''))) return 'لم ترد القاعدة في الوقت المحدد.';
  if (c === 'ECONNREFUSED' || c === 'ECONNRESET') return 'رفضت القاعدة الاتصال.';
  return `تعذر إكمال العملية${c ? ` (${c})` : ''}.`;
}

/** رابط قاعدة خارجية: PostgreSQL على عنوان عام فقط، فلا يُستخدم للوصول إلى شبكة الخادم الداخلية. */
function checkUrl(v) {
  let u;
  try {
    u = new URL(String(v));
  } catch (_) {
    return 'الرابط غير صحيح.';
  }
  if (!/^postgres(ql)?:$/.test(u.protocol)) return 'يجب أن يبدأ الرابط بـ postgresql://';
  if (!u.username || !u.password || u.pathname.length < 2) return 'الرابط ناقص: يحتاج المستخدم وكلمة المرور واسم القاعدة.';
  if (process.env.DB_MIRROR_PRIVATE === 'true') return null;
  const h = u.hostname.toLowerCase().replace(/^\[|\]$/g, '');
  if (!h.includes('.') || net.isIP(h) || /(^|\.)(localhost|local|internal)$/.test(h)) return 'استخدم الرابط الخارجي للقاعدة (External)، لا الداخلي.';
  return null;
}

const BY_PATH = new Map(DEFS.filter((d) => d.path).map((d) => [d.path, d]));
const GROUP_TITLES = new Map(SETTING_GROUPS.map((g) => [g.id, g.title]));
/** إعدادات مركز التحكم بأسمائها وقيمها الحالية. */
const settingRows = (control) => DEFS.map((d) => ({ id: d.path || d.key, label: d.label, section: GROUP_TITLES.get(d.group) || d.group, value: control.get(d.key) }));

function createDatabase({ store, saveStore, storage, control, wallet, access, keys, events }) {
  const main = createEngine();
  const records = createRecords();
  const state = { ready: false, dirty: true, at: null, ms: 0, changed: 0, error: '', moneyMs: 0, moneySeq: -1, sourceError: '', toolsError: '' };
  const mirror = { running: false, step: '', done: 0, total: 0, at: null, error: '', tables: 0, media: 0 };
  let timer = null;

  function init() {
    const d = (store.database = store.database && typeof store.database === 'object' ? store.database : {});
    d.id = d.id || crypto.randomBytes(8).toString('hex');
    for (const k of ['tables', 'rows', 'links', 'reports']) d[k] = d[k] && typeof d[k] === 'object' ? d[k] : {};
    return d;
  }
  init();
  events.on('store.loaded', init);

  const ctx = { settings: () => settingRows(control), screenItems: () => control.screenItems(), settingId: (key) => ((DEF_BY_KEY.get(key) || {}).path || key), wallet, permissions: access.PERMISSIONS, sensitive: access.SENSITIVE_PERMISSIONS, permissionsOf: access.effectivePermissions, permissionGroup: (p) => Object.keys(access.PERMISSION_GROUPS).find((g) => access.PERMISSION_GROUPS[g].includes(p)) || '' };
  const snap = (roots) => snapshot(store, ctx, roots);
  // ما تكتبه حركة العملات مع الحفظ نفسه. بقية الجداول تنتظر المطابقة المجمّعة.
  const MONEY = ['wallets', 'wallet_entries', 'payments', 'payment_reviews'];

  // ───── المطابقة ─────
  /** مطابقة ضمن عملية جارية: كل الجداول، أو جداول محددة وما ترتبط به. */
  function job(engine, st, roots) {
    const at = Date.now();
    const seq = wallet.seq();
    // المالية لحظة الحفظ نفسها. والمجمّعة على دفعات، فلا توقف الطلبات.
    const s = roots ? snap(roots) : null;
    let commit = null;
    return {
      run: async (db) => { commit = await engine.sync(db, s || await snapshotSlowly(store, ctx)); },
      done: () => {
        if (!commit) return;
        const changed = commit();
        st.moneySeq = seq;
        if (roots) st.moneyMs = Date.now() - at;
        else Object.assign(st, { changed, at: new Date().toISOString(), ms: Date.now() - at, error: '', dirty: false });
      },
      failed: (e) => {
        commit = null;
        engine.reset();
        Object.assign(st, { error: connectError(e), dirty: true });
        console.error('Relational tables sync failed:', e && e.message);
      },
    };
  }
  // ───── التشغيل من الجداول ─────
  const sourceOn = () => store.database.source === 'tables';
  const fail = (say) => Object.assign(new Error(say), { say });
  /** خطة حفظ السجلات الأصلية، أو null ليُحفظ الصف كاملاً (الجداول لم تُبنَ بعد). */
  function planRecords() {
    if (!sourceOn() || !(state.ready || records.primed())) return null;
    const p = records.plan(store);
    return {
      marks: p.marks, run: p.run, done: () => { p.done(); state.sourceError = ''; },
      failed: (e) => {
        records.reset();
        state.sourceError = (e && e.say) || connectError(e);
        console.error('Records not saved to tables, full row used:', e && e.message);
      },
    };
  }
  async function setSource(on) {
    if (!storage.usingDatabase() || !state.ready) throw fail('يحتاج قاعدة PostgreSQL مربوطة.');
    if (on === sourceOn()) return;
    if (on) await syncNow();
    const set = async (v) => {
      store.database.source = v ? 'tables' : 'main';
      records.reset();
      storage.scheduleSave(store);
      await storage.flush();
      return Boolean((await storage.pool().query("SELECT data ? '_tables' AS t FROM public.app_store WHERE id = 1")).rows[0].t) === v;
    };
    if (!(await set(on))) {
      const why = state.sourceError;
      if (on) await set(false);
      throw fail(on ? `لم يتغير شيء، وبقي التطبيق على المخزن الأساسي. ${why}` : 'تعذر الحفظ الآن. أعد المحاولة بعد قليل.');
    }
    state.sourceError = '';
    // بيانات لم تعد مرجعاً: تُفرَّغ مساحتها، وبقاؤها لا يضر.
    if (!on) await storage.exclusive(() => storage.transaction((db) => records.clear(db))).catch(() => {});
  }
  /** أقسام يختلف ما في الجداول عنها. داخل عملية تُلغى، فلا يتداخل معها حفظ ولا يتغير شيء. */
  async function sourceDiff() {
    // ما ينتظر الحفظ يُكتب أولاً، فلا يغطي الفحص نفسه على نقص في القاعدة.
    storage.scheduleSave(store);
    await storage.flush();
    let bad = [];
    const undo = new Error('undo');
    await storage.exclusive(() => storage.transaction(async (db) => {
      bad = await records.verify(db, store);
      throw undo;
    })).catch((e) => { if (e !== undo) throw e; });
    return bad;
  }

  // الترقيات والفهارس بعد بناء الجداول، ومن جديد إن تغيرت الجداول الخاصة. فشلها لا يمس الجداول ولا الحفظ.
  let upgraded = '';
  async function upgrade() {
    const defs = allTables(store);
    const want = Object.keys(defs).join();
    if (upgraded === want) return;
    try {
      await storage.transaction(async (db) => {
        await db.query('SELECT pg_advisory_xact_lock(727401)');
        await tools.migrate(db);
        await tools.indexes(db, defs);
      });
      upgraded = want;
      state.toolsError = '';
    } catch (e) {
      state.toolsError = connectError(e);
      console.error('Database upgrade failed:', e && e.message);
    }
  }

  async function syncNow() {
    if (!storage.usingDatabase()) return false;
    await storage.exclusive(async () => {
      const j = job(main, state);
      try {
        await storage.transaction((db) => j.run(db));
        j.done();
        await upgrade();
      } catch (e) {
        j.failed(e);
        throw e;
      }
    });
    return true;
  }
  const later = () => {
    if (timer || !state.ready) return;
    timer = setTimeout(() => {
      timer = null;
      if (state.dirty) syncNow().catch(() => later());
    }, Math.max(control.get('database.syncSeconds') * 1000, state.ms * 30));
    timer.unref();
  };
  storage.setCompanion({
    // حركة عملات: تُكتب جداولها في عملية الحفظ نفسها. غيرها يُطابق مجمّعاً بعد ثوانٍ.
    begin: () => {
      state.dirty = true;
      const money = state.ready && !state.error && state.moneyMs < SLOW_MS && wallet.seq() !== state.moneySeq ? job(main, state, MONEY) : null;
      const own = planRecords();
      return own ? { done: () => {}, ...money, records: own, lost: records.reset } : money;
    },
    saved: () => { if (state.dirty) later(); },
    load: records.load,
  });

  /** عند التشغيل: يبني الجداول ويطابقها. تعطلها لا يوقف الخادم. */
  async function start() {
    if (!storage.usingDatabase()) return;
    state.ready = true;
    await syncNow().catch(() => later());
    const tick = async () => {
      const keep = control.get('database.keepDays');
      if (keep > 0) await storage.pool().query(`DELETE FROM ${tab('audit_log')} WHERE at < now() - make_interval(days => $1) AND _record IS NULL`, [keep]).catch(() => {});
      const every = control.get('database.mirrorHours');
      const last = Date.parse(store.database.mirrorAt || 0) || 0;
      if (every > 0 && keys.get('server.mirrorUrl') && Date.now() - last >= every * 3600000) copyMirror().catch(() => {});
    };
    setInterval(tick, 15 * 60 * 1000).unref();
  }

  // ───── القراءة: من القاعدة إن وُجدت، وإلا من الذاكرة بالشكل نفسه ─────
  function memory() {
    const s = snap();
    const rowsOf = (t) => [...s.tables.get(t.name).values()].map(({ _ghost, ...r }) => ({ ...r, ...(_ghost ? { _removed: true } : {}) }));
    const match = (t, { where = [], text = '', searchable = [] }) => rowsOf(t).filter((r) =>
      where.every(([c, v]) => String(r[c] ?? '') === String(v)) && (!text || searchable.some((c) => String(r[c] ?? '').toLowerCase().includes(text.toLowerCase()))));
    return {
      list: async (t, o) => {
        const hit = match(t, o);
        const by = timeCol(t);
        if (by) hit.sort((a, b) => String(b[by] || '').localeCompare(String(a[by] || '')));
        return { total: hit.length, rows: hit.slice(o.offset || 0, (o.offset || 0) + (o.limit || PAGE)) };
      },
      labels: async (t, ids, col) => new Map(ids.map((id) => [id, (s.tables.get(t.name).get(id) || {})[col]])),
      counts: async () => Object.fromEntries([...s.tables].map(([n, m]) => [n, m.size])),
      sizes: async () => ({}),
      report: async (t, r, limit) => tools.reportMemory([...s.tables.get(t.name).values()].filter((x) => !x._ghost), t, r, limit, Date.now()),
    };
  }
  function postgres(db) {
    const cols = (t) => [...t.cols.map((c) => q(c.name)), '_removed'].join(', ');
    return {
      report: (t, r, limit) => tools.reportSql(db, t, r, limit, Date.now()),
      list: async (t, { where = [], text = '', searchable = [], limit = PAGE, offset = 0 }) => {
        const args = [];
        const cond = where.map(([c, v]) => `${q(c)}::text = $${args.push(String(v))}`);
        if (text) {
          const p = `$${args.push(`%${text.replace(/[\\%_]/g, '\\$&')}%`)}`;
          cond.push(`(${searchable.map((c) => `${q(c)}::text ILIKE ${p}`).join(' OR ')})`);
        }
        // صف كُتب سجله الآن ولم تُملأ أعمدته بعد يظهر بعد المطابقة.
        cond.push(FILLED);
        const w = `WHERE ${cond.join(' AND ')}`;
        const by = timeCol(t);
        const total = (await db.query(`SELECT count(*)::int AS n FROM ${tab(t.name)} ${w}`, args)).rows[0].n;
        const r = await db.query(`SELECT ${cols(t)} FROM ${tab(t.name)} ${w} ORDER BY ${by ? `${q(by)} DESC NULLS LAST, ` : ''}id LIMIT ${Number(limit)} OFFSET ${Number(offset)}`, args);
        const numeric = t.cols.filter((c) => c.type === 'int').map((c) => c.name);
        for (const row of r.rows) {
          for (const c of numeric) if (row[c] !== null) row[c] = Number(row[c]);
          if (!row._removed) delete row._removed;
        }
        return { total, rows: r.rows };
      },
      labels: async (t, ids, col) => new Map((await db.query(`SELECT id, ${q(col)} AS label FROM ${tab(t.name)} WHERE id = ANY($1)`, [ids])).rows.map((r) => [r.id, r.label])),
      counts: async (defs) => {
        const names = Object.keys(defs);
        const r = await db.query(names.map((n) => `SELECT '${n}' AS t, count(*)::int AS n FROM ${tab(n)} WHERE ${FILLED}`).join(' UNION ALL '));
        return Object.fromEntries(r.rows.map((x) => [x.t, x.n]));
      },
      sizes: async () => Object.fromEntries((await db.query(
        'SELECT c.relname AS t, pg_total_relation_size(c.oid)::bigint AS b FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = $1 AND c.relkind = $2', [SCHEMA, 'r'])).rows.map((x) => [x.t, Number(x.b)])),
    };
  }
  const live = () => Boolean(state.ready && state.at);
  /** ما عُدّل قبل لحظات يُطابق أولاً، فلا تعرض الصفحة سجلاً قديماً. */
  async function reader() {
    if (!live()) return memory();
    if (state.dirty) await syncNow().catch(() => {});
    return live() && !state.error ? postgres(storage.pool()) : memory();
  }

  // ───── الروابط ─────
  const links = () => Object.values(store.database.links);
  /** كل الروابط: المبنية في الجداول ثم ما أضافته الإدارة. */
  function relations(defs) {
    const out = [];
    for (const t of Object.values(defs)) for (const c of t.cols) if (c.fk) out.push({ id: `${t.name}.${c.name}`, from: t.name, column: c.name, to: c.fk, toColumn: 'id', label: c.label, builtin: true });
    for (const l of links()) if (defs[l.from] && defs[l.to]) out.push({ ...l, builtin: false });
    return out;
  }

  /** فحص كامل بلا تعديل: الروابط والمحافظ والمدفوعات ومطابقة الجداول للتطبيق. */
  async function check() {
    const at = Date.now();
    const s = snap();
    const issues = [...s.issues, ...wallet.verify().map((x) => ({ ...x, table: x.kind === 'payment' ? 'payments' : 'wallets' }))];
    for (const l of links()) {
      if (!s.defs[l.from] || !s.defs[l.to]) continue;
      const known = new Set([...s.tables.get(l.to).values()].map((r) => String(r[l.toColumn])));
      for (const r of s.tables.get(l.from).values()) {
        const v = r[l.column];
        if (v !== null && v !== undefined && !known.has(String(v))) issues.push({ kind: 'link', table: l.from, id: r.id, column: l.column, value: String(v), text: `${l.label}: القيمة ليس لها سجل مقابل في ${s.defs[l.to].label}.` });
      }
    }
    let compared = 0;
    if (live()) {
      const counts = await postgres(storage.pool()).counts(s.defs).catch(() => null);
      if (counts && !state.dirty) {
        for (const t of Object.values(s.defs)) {
          compared += 1;
          if (t.mode === 'sync' && counts[t.name] !== s.tables.get(t.name).size) issues.push({ kind: 'count', table: t.name, id: '', text: `${t.label}: في القاعدة ${counts[t.name]} سجل، وفي التطبيق ${s.tables.get(t.name).size}.` });
        }
      }
    }
    if (live() && sourceOn()) for (const n of await sourceDiff()) issues.push({ kind: 'count', table: '', id: '', text: `القسم ${n}: سجلاته في الجداول تختلف عن التطبيق.` });
    let rows = 0;
    for (const m of s.tables.values()) rows += m.size;
    const kinds = {};
    for (const i of issues) kinds[i.kind] = (kinds[i.kind] || 0) + 1;
    return { at: new Date().toISOString(), ms: Date.now() - at, tables: s.tables.size, rows, relations: relations(s.defs).length, compared, total: issues.length, kinds, issues: issues.slice(0, 200) };
  }

  // ───── القاعدة الثانية ─────
  function target() {
    const url = keys.get('server.mirrorUrl');
    if (!url) throw Object.assign(new Error('missing'), { say: 'أضف رابط القاعدة الثانية أولاً.' });
    const bad = checkUrl(url);
    if (bad) throw Object.assign(new Error('bad url'), { say: bad });
    const id = (x) => { try { const u = new URL(x); return `${u.hostname}:${u.port || 5432}${u.pathname}`; } catch (_) { return ''; } };
    if (process.env.DATABASE_URL && id(process.env.DATABASE_URL) === id(url)) throw Object.assign(new Error('same'), { say: 'هذا رابط القاعدة الأساسية نفسها. استخدم قاعدة أخرى.' });
    const { Pool } = require('pg');
    const p = new Pool({ connectionString: url, ssl: storage.connectionSsl(url), max: 2, connectionTimeoutMillis: 15000, statement_timeout: 120000 });
    p.on('error', () => {});
    return p;
  }
  /** ما في القاعدة الثانية الآن: فارغة، أو نسخة سابقة من هذا التطبيق، أو بيانات أخرى. */
  async function inspect(p) {
    const has = async (n) => Boolean((await p.query('SELECT to_regclass($1) AS t', [n])).rows[0].t);
    const bytes = Number((await p.query('SELECT pg_database_size(current_database())::bigint AS b')).rows[0].b);
    if (!(await has('public.app_store'))) return { bytes, content: 'empty', users: 0 };
    const row = (await p.query("SELECT data->'database'->>'id' AS id, (SELECT count(*)::int FROM jsonb_object_keys(COALESCE(data->'users', '{}'::jsonb))) AS users FROM public.app_store WHERE id = 1")).rows[0];
    if (!row) return { bytes, content: 'empty', users: 0 };
    return { bytes, content: row.id === store.database.id ? 'copy' : 'other', users: row.users };
  }
  const sayOf = (e) => (e && e.say) || connectError(e);
  async function testMirror() {
    const at = Date.now();
    const p = target();
    try {
      const x = await inspect(p);
      return { ...x, ms: Date.now() - at };
    } finally {
      p.end().catch(() => {});
    }
  }

  async function copyMirror() {
    if (mirror.running) throw Object.assign(new Error('busy'), { say: 'النسخ جارٍ الآن.' });
    Object.assign(mirror, { running: true, step: 'الاتصال', done: 0, total: 0, error: '', tables: 0, media: 0 });
    let p = null;
    try {
      p = target();
      if ((await inspect(p)).content === 'other') throw Object.assign(new Error('other data'), { say: 'القاعدة الثانية فيها بيانات تطبيق آخر، فلم يُكتب فوقها شيء. استخدم قاعدة فارغة.' });
      await p.query('CREATE TABLE IF NOT EXISTS public.app_store (id INT PRIMARY KEY, data JSONB NOT NULL, updated_at TIMESTAMPTZ NOT NULL DEFAULT now())');
      await p.query('CREATE TABLE IF NOT EXISTS public.app_images (id TEXT PRIMARY KEY, owner TEXT NOT NULL, mime TEXT NOT NULL, data BYTEA NOT NULL, created_at TIMESTAMPTZ NOT NULL DEFAULT now(), remote TEXT)');
      const src = storage.pool();
      if (src) {
        mirror.step = 'الصور والملفات';
        const ids = async (db) => (await db.query('SELECT id FROM public.app_images')).rows.map((r) => r.id);
        const have = new Set(await ids(p));
        const missing = (await ids(src)).filter((id) => !have.has(id));
        mirror.total = missing.length;
        // ملف في كل مرة: ذاكرة الخادم محدودة.
        for (const id of missing) {
          const r = (await src.query('SELECT id, owner, mime, data, created_at, remote FROM public.app_images WHERE id = $1', [id])).rows[0];
          if (r) await p.query('INSERT INTO public.app_images (id, owner, mime, data, created_at, remote) VALUES ($1,$2,$3,$4,$5,$6) ON CONFLICT (id) DO NOTHING', [r.id, r.owner, r.mime, r.data, r.created_at, r.remote]);
          mirror.done += 1;
        }
        mirror.media = have.size + missing.length;
      }
      mirror.step = 'البيانات والجداول';
      const s = snap();
      const engine = createEngine();
      const json = JSON.stringify(store);
      await storage.transaction(async (db) => {
        await db.query('INSERT INTO public.app_store (id, data, updated_at) VALUES (1, $1, now()) ON CONFLICT (id) DO UPDATE SET data = EXCLUDED.data, updated_at = now()', [json]);
        await engine.sync(db, s);
        await tools.migrate(db);
        await tools.indexes(db, s.defs);
      }, p);
      mirror.step = 'المطابقة';
      const counts = await postgres(p).counts(s.defs);
      const short = Object.values(s.defs).filter((t) => counts[t.name] < s.tables.get(t.name).size);
      if (short.length) throw Object.assign(new Error('mismatch'), { say: `النسخة ناقصة في: ${short.map((t) => t.label).join('، ')}.` });
      mirror.tables = s.tables.size;
      mirror.at = store.database.mirrorAt = new Date().toISOString();
      saveStore(store);
    } catch (e) {
      mirror.error = sayOf(e);
      throw e;
    } finally {
      mirror.running = false;
      mirror.step = '';
      if (p) p.end().catch(() => {});
    }
  }

  return { init, start, syncNow, setSource, sourceOn, resync: () => { main.reset(); upgraded = ''; return syncNow(); }, snap, reader, check, relations, defs: () => allTables(store), state, mirror, testMirror, copyMirror, sayOf, live, markDirty: () => { state.dirty = true; } };
}

function registerDatabaseRoutes(app, { store, saveStore, storage, adminApi, database, keys, maskPhone }) {
  const { requirePerm, requireReauth, audit, hasPerm, wallet, inScope, forbidden } = adminApi;
  const db = () => store.database;
  const text = (v, max) => String(v === undefined || v === null ? '' : v).replace(/[\u0000-\u001f\u007f]/g, ' ').trim().slice(0, max);
  const bad = (res, error, code = 'INVALID_INPUT', status = 400) => res.status(status).json({ error, code });
  const canRead = (admin, t) => (!t.perm && !t.custom && hasPerm(admin, 'database.browse')) || hasPerm(admin, t.perm) || (t.custom && hasPerm(admin, 'database.browse'));
  const wrap = (fn) => (req, res) => fn(req, res).catch((e) => {
    console.error('database page failed:', e && e.message);
    if (!res.headersSent) bad(res, database.sayOf(e), 'DATABASE_ERROR', 502);
  });
  const shape = (t) => ({ id: t.name, label: t.label, group: t.group, mode: t.mode, custom: Boolean(t.custom), columns: t.cols.map((c) => ({ id: c.name, label: c.label, type: c.fk ? 'link' : c.options ? 'choice' : c.type, typeLabel: c.fk ? 'ربط' : c.options ? 'اختيار' : TYPE_LABELS[c.type], link: c.fk || '', required: Boolean(c.required), unique: Boolean(c.unique), ...(c.options ? { options: c.options } : {}), report: tools.usable(c) })) });
  const mirrorView = () => ({ ...database.mirror, at: database.mirror.at || db().mirrorAt || null, configured: Boolean(keys.get('server.mirrorUrl')) });

  app.get('/api/admin/database', requirePerm('database.view', 'database.browse', 'database.check', 'database.design', 'database.records', 'database.mirror'), wrap(async (req, res) => {
    const defs = database.defs();
    const r = await database.reader();
    const [counts, sizes, health] = [await r.counts(defs), await r.sizes(), await storage.health().catch(() => ({ ok: false, kind: 'postgres' }))];
    const { ready, dirty, at, ms, changed, error } = database.state;
    res.json({
      ok: true, kind: storage.usingDatabase() ? 'postgres' : 'file', health, sync: { ready, dirty, at, ms, changed, error }, groups: GROUPS,
      source: { mode: database.sourceOn() ? 'tables' : 'main', sections: sectionsOf(store).length, kept: Object.values(KEPT), error: database.state.sourceError },
      tables: Object.values(defs).map((t) => ({ ...shape(t), rows: counts[t.name] || 0, bytes: sizes[t.name] || 0, readable: (t.custom || hasPerm(req.admin, 'database.browse')) && canRead(req.admin, t) })),
      relations: database.relations(defs), check: db().lastCheck || null, mirror: hasPerm(req.admin, 'database.mirror') ? mirrorView() : null,
      limits: MAX, columnTypes: COLUMN_TYPES.map((id) => ({ id, label: typeName(id) })),
    });
  }));

  // ───── التصفح ─────
  const phoneOk = (admin) => hasPerm(admin, 'users.phone');
  /** قيمة إعداد: لمن يملك صلاحية ذلك الإعداد في مركز التحكم. وما ليس له تعريف هناك لمن ينقل الإعدادات. */
  function seesSetting(admin, key) {
    const def = DEF_BY_KEY.get(key) || BY_PATH.get(key);
    const studio = !def && key.startsWith('appearance.') && PERM_BY_KEY[key.slice(11)];
    if (studio && hasPerm(admin, studio)) return true;
    return admin.role === 'owner' || (def ? def.perms.some((p) => hasPerm(admin, p)) : hasPerm(admin, 'control.transfer'));
  }
  function clean(admin, t, rows) {
    const masked = phoneOk(admin) ? [] : t.cols.filter((c) => c.mask).map((c) => c.name);
    const secret = t.cols.filter((c) => c.secretOf);
    if (!masked.length && !secret.length) return rows;
    return rows.map((r) => ({
      ...r,
      ...Object.fromEntries(masked.map((c) => [c, r[c] ? maskPhone(r[c]) : null])),
      ...Object.fromEntries(secret.filter((c) => !seesSetting(admin, String(r[c.secretOf]))).map((c) => [c.name, null])),
    }));
  }
  /** أسماء السجلات المربوطة بدل معرّفاتها، لمن يملك صلاحية جدولها. */
  async function names(r, admin, defs, t, rows) {
    const out = {};
    for (const c of t.cols) {
      const to = c.fk && defs[c.fk];
      const col = to && labelCol(to);
      if (!col || !canRead(admin, to)) continue;
      const ids = [...new Set(rows.map((x) => x[c.name]).filter(Boolean))];
      if (ids.length) for (const [id, l] of await r.labels(to, ids, col)) if (l !== null && l !== undefined) (out[c.name] = out[c.name] || {})[id] = String(l);
    }
    return out;
  }
  function tableFor(req, res) {
    const t = own(database.defs(), String(req.params.table));
    if (!t) return void bad(res, 'الجدول غير موجود.', 'NOT_FOUND', 404);
    if (!canRead(req.admin, t)) return void forbidden(res, `لا تملك صلاحية عرض «${t.label}».`);
    return t;
  }
  app.get('/api/admin/database/tables/:table', requirePerm('database.browse', 'database.records'), wrap(async (req, res) => {
    const t = tableFor(req, res);
    if (!t) return;
    if (!hasPerm(req.admin, 'database.browse') && !t.custom) return void forbidden(res, 'لا تملك صلاحية تصفح الجداول.');
    const page = Math.max(0, Math.min(100000, Math.trunc(Number(req.query.page)) || 0));
    const column = String(req.query.column || '');
    const where = column ? [[column, text(req.query.value, 200)]] : [];
    // التصفية بالمعرّف والروابط فقط: لا يُعرف رقم مخفي بتجربته.
    if (column && !t.cols.some((c) => c.name === column && (c.fk || c.name === 'id'))) return void bad(res, 'لا يمكن التصفية بهذا العمود.');
    const searchable = t.cols.filter((c) => (c.type === 'text' || c.type === 'int') && (!c.mask || phoneOk(req.admin))).map((c) => c.name);
    const r = await database.reader();
    const { total, rows } = await r.list(t, { where, text: text(req.query.q, 80), searchable, limit: PAGE, offset: page * PAGE });
    res.json({ ok: true, table: shape(t), total, page, pageSize: PAGE, rows: clean(req.admin, t, rows), names: await names(r, req.admin, database.defs(), t, rows) });
  }));

  app.get('/api/admin/database/tables/:table/rows/:row', requirePerm('database.browse'), wrap(async (req, res) => {
    const t = tableFor(req, res);
    if (!t) return;
    const defs = database.defs();
    const r = await database.reader();
    const id = String(req.params.row).slice(0, 200);
    const { rows } = await r.list(t, { where: [['id', id]], limit: 1 });
    if (!rows.length) return void bad(res, 'السجل غير موجود.', 'NOT_FOUND', 404);
    const related = [];
    for (const l of database.relations(defs)) {
      const child = defs[l.from];
      if (l.to !== t.name || !canRead(req.admin, child)) continue;
      const v = rows[0][l.toColumn];
      if (v === null || v === undefined) continue;
      const hit = await r.list(child, { where: [[l.column, v]], limit: 5 });
      if (hit.total) related.push({ table: child.name, label: child.label, column: l.column, columnLabel: l.label, value: String(v), builtin: l.builtin, total: hit.total, rows: clean(req.admin, child, hit.rows), titleColumn: labelCol(child) });
    }
    res.json({ ok: true, table: shape(t), row: clean(req.admin, t, rows)[0], names: await names(r, req.admin, defs, t, rows), related });
  }));

  // ───── الفحص والمطابقة ─────
  app.post('/api/admin/database/check', requirePerm('database.check'), wrap(async (req, res) => {
    const r = await database.check();
    const { issues, ...summary } = r;
    db().lastCheck = { ...summary, by: req.admin.username };
    saveStore(store);
    res.json({ ok: true, check: r });
  }));
  app.post('/api/admin/database/sync', requirePerm('database.check'), wrap(async (req, res) => {
    if (!storage.usingDatabase()) return void bad(res, 'الخادم يحفظ في ملف الآن، ولا توجد قاعدة PostgreSQL مربوطة.', 'NO_DATABASE', 409);
    await database.resync();
    audit(req, 'database.sync', { changed: database.state.changed });
    saveStore(store);
    res.json({ ok: true, changed: database.state.changed, ms: database.state.ms });
  }));

  // ───── الروابط المضافة ─────
  // من أين يعمل التطبيق: قرار يمس كل البيانات، فهو للمالك مع كلمة المرور.
  app.put('/api/admin/database/source', requirePerm('database.tune'), (req, res, next) => (req.admin.role === 'owner' ? next() : forbidden(res, 'تغيير مصدر البيانات للمالك فقط.')), requireReauth, wrap(async (req, res) => {
    const mode = (req.body || {}).mode;
    if (!['tables', 'main'].includes(mode)) return void bad(res, 'اختر مصدر البيانات.');
    await database.setSource(mode === 'tables');
    audit(req, 'database.source', { mode });
    res.json({ ok: true, mode });
  }));

  app.post('/api/admin/database/links', requirePerm('database.design'), (req, res) => {
    const b = req.body || {};
    const defs = database.defs();
    const [from, to] = [own(defs, String(b.from)), own(defs, String(b.to))];
    const col = from && from.cols.find((c) => c.name === b.column);
    const toCol = to && to.cols.find((c) => c.name === (b.toColumn || 'id'));
    const label = text(b.label, 60);
    if (!from || !to || !col || !toCol) return bad(res, 'اختر الجدولين والعمودين.');
    if (label.length < 2) return bad(res, 'اكتب اسماً للربط.');
    if ([col, toCol].some((c) => c.mask || ['json', 'bool'].includes(c.type))) return bad(res, 'هذا العمود لا يصلح للربط.');
    if (from.name === to.name && col.name === toCol.name) return bad(res, 'لا يُربط العمود بنفسه.');
    if (database.relations(defs).some((l) => l.from === from.name && l.column === col.name && l.to === to.name && l.toColumn === toCol.name)) return bad(res, 'هذا الربط موجود.', 'EXISTS', 409);
    if (Object.keys(db().links).length >= MAX.links) return bad(res, `الحد الأقصى ${MAX.links} ربطاً.`, 'LIMIT', 409);
    const l = { id: 'k' + crypto.randomBytes(5).toString('hex'), from: from.name, column: col.name, to: to.name, toColumn: toCol.name, label };
    db().links[l.id] = l;
    audit(req, 'database.link.add', { link: label });
    saveStore(store);
    return res.status(201).json({ ok: true, link: l });
  });
  app.delete('/api/admin/database/links/:link', requirePerm('database.design'), (req, res) => {
    const l = own(db().links, String(req.params.link));
    if (!l) return bad(res, 'الربط غير موجود.', 'NOT_FOUND', 404);
    delete db().links[l.id];
    audit(req, 'database.link.remove', { link: l.label });
    saveStore(store);
    return res.json({ ok: true });
  });

  // ───── الجداول الخاصة ─────
  /** يتحقق من الأعمدة. الموجود يُعدَّل اسمه فقط: تغيير نوعه يُفسد ما حُفظ فيه. */
  function readColumns(input, old, self) {
    if (!Array.isArray(input) || !input.length) return { error: 'أضف خانة واحدة على الأقل.' };
    if (input.length > MAX.columns) return { error: `الحد الأقصى ${MAX.columns} خانة.` };
    const defs = database.defs();
    const out = [];
    const labels = new Set();
    for (const c of input) {
      const label = text(c && c.label, 40);
      if (!label) return { error: 'لكل خانة اسم.' };
      if (labels.has(label)) return { error: `الخانة «${label}» مكررة.` };
      labels.add(label);
      const was = c.id ? old.find((x) => x.id === c.id) : null;
      if (c.id && !was) return { error: 'خانة غير معروفة.' };
      const type = was ? was.type : c.type;
      const link = was ? was.link : c.link;
      if (!COLUMN_TYPES.includes(type)) return { error: `اختر نوع «${label}».` };
      if (type === 'link' && !(own(defs, String(link)) || (self && link === self))) return { error: `اختر الجدول الذي ترتبط به «${label}».` };
      const unique = c.unique === true;
      if (unique && ['bool', 'choice'].includes(type)) return { error: `«${label}»: هذا النوع لا يصلح لقيمة لا تتكرر.` };
      let options;
      if (type === 'choice') {
        options = [...new Set((Array.isArray(c.options) ? c.options : []).map((x) => text(x, 60)).filter(Boolean))];
        if (options.length < 2 || options.length > MAX.choices) return { error: `«${label}»: اكتب من خيارين إلى ${MAX.choices} خياراً.` };
      }
      out.push({ id: was ? was.id : 'c' + crypto.randomBytes(4).toString('hex'), label, type, required: c.required === true, ...(type === 'link' ? { link } : {}), ...(unique ? { unique } : {}), ...(options ? { options } : {}) });
    }
    return { value: out };
  }
  app.post('/api/admin/database/custom', requirePerm('database.design'), (req, res) => {
    const label = text(req.body && req.body.label, 60);
    if (label.length < 2) return bad(res, 'اكتب اسم الجدول.');
    if (Object.values(database.defs()).some((t) => t.label === label)) return bad(res, 'يوجد جدول بهذا الاسم.', 'EXISTS', 409);
    if (Object.keys(db().tables).length >= MAX.tables) return bad(res, `الحد الأقصى ${MAX.tables} جدولاً.`, 'LIMIT', 409);
    const c = readColumns(req.body.columns, [], '');
    if (c.error) return bad(res, c.error);
    const t = { id: 'x_' + crypto.randomBytes(5).toString('hex'), label, columns: c.value, createdAt: new Date().toISOString(), by: req.admin.username };
    db().tables[t.id] = t;
    db().rows[t.id] = {};
    audit(req, 'database.table.add', { table: label });
    saveStore(store);
    return res.status(201).json({ ok: true, table: t });
  });
  app.patch('/api/admin/database/custom/:table', requirePerm('database.design'), (req, res) => {
    const t = own(db().tables, String(req.params.table));
    if (!t) return bad(res, 'الجدول غير موجود.', 'NOT_FOUND', 404);
    const label = req.body && req.body.label !== undefined ? text(req.body.label, 60) : t.label;
    if (label.length < 2) return bad(res, 'اكتب اسم الجدول.');
    if (Object.values(database.defs()).some((x) => x.label === label && x.name !== t.id)) return bad(res, 'يوجد جدول بهذا الاسم.', 'EXISTS', 409);
    if (req.body && req.body.columns !== undefined) {
      const c = readColumns(req.body.columns, t.columns, t.id);
      if (c.error) return bad(res, c.error);
      for (const x of c.value.filter((y) => y.unique)) {
        const filled = Object.values(db().rows[t.id] || {}).map((r) => r[x.id]).filter((v) => v !== null && v !== undefined);
        if (new Set(filled).size !== filled.length) return bad(res, `«${x.label}»: فيها قيم مكررة الآن. عدّلها أولاً.`, 'DUPLICATE', 409);
        if (filled.some((v) => String(v).length > LONG)) return bad(res, `«${x.label}»: فيها نص أطول من ${LONG} حرفاً.`);
      }
      const gone = t.columns.filter((x) => !c.value.some((y) => y.id === x.id));
      const filled = gone.filter((x) => Object.values(db().rows[t.id] || {}).some((r) => r[x.id] !== null && r[x.id] !== undefined));
      if (filled.length && req.body.confirm !== true) return res.status(409).json({ error: `ستُحذف بيانات: ${filled.map((x) => x.label).join('، ')}.`, code: 'CONFIRM_REQUIRED' });
      for (const r of Object.values(db().rows[t.id] || {})) for (const x of gone) delete r[x.id];
      for (const l of Object.values(db().links)) if (gone.some((x) => (l.from === t.id && l.column === x.id) || (l.to === t.id && l.toColumn === x.id))) delete db().links[l.id];
      t.columns = c.value;
    }
    t.label = label;
    audit(req, 'database.table.edit', { table: label });
    saveStore(store);
    return res.json({ ok: true, table: t });
  });
  app.delete('/api/admin/database/custom/:table', requirePerm('database.design'), requireReauth, (req, res) => {
    const t = own(db().tables, String(req.params.table));
    if (!t) return bad(res, 'الجدول غير موجود.', 'NOT_FOUND', 404);
    const user = Object.values(db().tables).find((x) => x.id !== t.id && x.columns.some((c) => c.link === t.id));
    if (user) return bad(res, `الجدول «${user.label}» مرتبط به. احذف خانة الربط أولاً.`, 'IN_USE', 409);
    const rows = Object.keys(db().rows[t.id] || {}).length;
    delete db().tables[t.id];
    delete db().rows[t.id];
    for (const r of Object.values(db().reports)) if (r.table === t.id) delete db().reports[r.id];
    for (const l of Object.values(db().links)) if (l.from === t.id || l.to === t.id) delete db().links[l.id];
    audit(req, 'database.table.delete', { table: t.label, rows });
    saveStore(store);
    return res.json({ ok: true });
  });

  /** قيم سجل في جدول خاص بعد التحقق من النوع والإلزام ووجود ما يرتبط به. */
  const LONG = 200;
  function readRow(t, input, snap, self = '') {
    const out = {};
    for (const c of t.columns) {
      const raw = input && input[c.id];
      const type = ['link', 'choice'].includes(c.type) ? 'text' : c.type;
      if (type === 'bool' && raw !== undefined && raw !== null && typeof raw !== 'boolean') return { error: `«${c.label}»: نعم أو لا.` };
      const v = cast(type, typeof raw === 'string' ? raw.trim().slice(0, 2000) : typeof raw === 'object' ? null : raw);
      if (v === null && raw !== undefined && raw !== null && String(raw).trim() !== '') return { error: `«${c.label}»: القيمة غير صحيحة.` };
      if (v === null && c.required) return { error: `«${c.label}» مطلوبة.` };
      if (type === 'int' && v !== null && !Number.isSafeInteger(v)) return { error: `«${c.label}»: الرقم كبير جداً.` };
      if (c.type === 'link' && v !== null && !(snap.tables.get(c.link) || new Map()).has(v)) return { error: `«${c.label}»: السجل المرتبط غير موجود.` };
      const old = self ? (db().rows[t.id][self] || {})[c.id] : null;
      // خيار أُزيل من القائمة يبقى في السجل الذي يحمله.
      if (c.type === 'choice' && v !== null && v !== old && !c.options.includes(v)) return { error: `«${c.label}»: اختر من القائمة.` };
      if (c.unique && v !== null) {
        if (String(v).length > LONG) return { error: `«${c.label}»: الحد الأقصى ${LONG} حرف.` };
        if (Object.entries(db().rows[t.id] || {}).some(([id, r]) => id !== self && r[c.id] === v)) return { error: `«${c.label}»: القيمة مسجلة من قبل.`, code: 'DUPLICATE' };
      }
      out[c.id] = v;
    }
    return { value: out };
  }
  const customFor = (req, res) => own(db().tables, String(req.params.table)) || void bad(res, 'الجدول غير موجود.', 'NOT_FOUND', 404);
  app.post('/api/admin/database/custom/:table/rows', requirePerm('database.records'), (req, res) => {
    const t = customFor(req, res);
    if (!t) return undefined;
    const rows = (db().rows[t.id] = db().rows[t.id] || {});
    if (Object.keys(rows).length >= MAX.rows) return bad(res, `الحد الأقصى ${MAX.rows} سجل في الجدول.`, 'LIMIT', 409);
    const v = readRow(t, (req.body || {}).values, database.snap());
    if (v.error) return bad(res, v.error, v.code, v.code ? 409 : 400);
    const id = 'r' + crypto.randomBytes(8).toString('hex');
    rows[id] = v.value;
    audit(req, 'database.row.add', { table: t.label, id });
    saveStore(store);
    return res.status(201).json({ ok: true, row: { id, ...v.value } });
  });
  app.put('/api/admin/database/custom/:table/rows/:row', requirePerm('database.records'), (req, res) => {
    const t = customFor(req, res);
    if (!t) return undefined;
    const id = String(req.params.row);
    if (!own(db().rows[t.id], id)) return bad(res, 'السجل غير موجود.', 'NOT_FOUND', 404);
    const v = readRow(t, (req.body || {}).values, database.snap(), id);
    if (v.error) return bad(res, v.error, v.code, v.code ? 409 : 400);
    db().rows[t.id][id] = v.value;
    audit(req, 'database.row.edit', { table: t.label, id });
    saveStore(store);
    return res.json({ ok: true, row: { id, ...v.value } });
  });
  app.delete('/api/admin/database/custom/:table/rows/:row', requirePerm('database.records'), (req, res) => {
    const t = customFor(req, res);
    if (!t) return undefined;
    const id = String(req.params.row);
    if (!own(db().rows[t.id], id)) return bad(res, 'السجل غير موجود.', 'NOT_FOUND', 404);
    delete db().rows[t.id][id];
    audit(req, 'database.row.delete', { table: t.label, id });
    saveStore(store);
    return res.json({ ok: true });
  });

  // ───── التقارير ─────
  const LIMIT = 100;
  const reportView = (r, defs) => ({ ...r, tableLabel: (own(defs, r.table) || {}).label || '' });
  /** تعريف التقرير بعد التحقق، أو null بعد إرسال سبب الرفض. */
  function reportFor(req, res, b) {
    const t = own(database.defs(), String(b.table || ''));
    if (!t) return void bad(res, 'اختر الجدول.');
    if (!canRead(req.admin, t)) return void forbidden(res, `لا تملك صلاحية عرض «${t.label}».`);
    const r = tools.readReport(t, b);
    if (r.error) return void bad(res, r.error);
    return { t, r: r.value };
  }
  app.get('/api/admin/database/reports', requirePerm('database.browse'), (req, res) => {
    const defs = database.defs();
    res.json({
      ok: true, reports: Object.values(db().reports).filter((r) => own(defs, r.table) && canRead(req.admin, defs[r.table])).map((r) => reportView(r, defs)),
      tables: Object.values(defs).filter((t) => canRead(req.admin, t)).map((t) => ({ ...shape(t), columns: shape(t).columns.filter((c) => c.report).map((c) => ({ ...c, ops: tools.OPS[tools.kindOf(t.cols.find((x) => x.name === c.id))] })), hasTime: Boolean(tools.timeCol(t)) })),
      metrics: tools.METRICS, ops: tools.OP_LABELS,
    });
  });
  app.post('/api/admin/database/reports/run', requirePerm('database.browse'), wrap(async (req, res) => {
    const x = reportFor(req, res, req.body || {});
    if (!x) return;
    const r = await database.reader();
    const out = await r.report(x.t, x.r, LIMIT);
    const c = x.t.cols.find((y) => y.name === x.r.group);
    const label = c && c.fk ? (await names(r, req.admin, database.defs(), { cols: [c] }, out.rows.map((y) => ({ [c.name]: y.key }))))[c.name] || {} : {};
    res.json({ ok: true, report: x.r, ...out, rows: out.rows.map((y) => ({ ...y, label: label[y.key] || '' })) });
  }));
  app.post('/api/admin/database/reports', requirePerm('database.design'), (req, res) => {
    const label = text(req.body && req.body.label, 60);
    if (label.length < 2) return bad(res, 'اكتب اسم التقرير.');
    const x = reportFor(req, res, req.body);
    if (!x) return undefined;
    if (Object.values(db().reports).some((r) => r.label === label)) return bad(res, 'يوجد تقرير بهذا الاسم.', 'EXISTS', 409);
    if (Object.keys(db().reports).length >= MAX.reports) return bad(res, `الحد الأقصى ${MAX.reports} تقريراً.`, 'LIMIT', 409);
    const r = { id: 'q' + crypto.randomBytes(5).toString('hex'), label, ...x.r, by: req.admin.username, createdAt: new Date().toISOString() };
    db().reports[r.id] = r;
    audit(req, 'database.report.add', { report: label });
    saveStore(store);
    return res.status(201).json({ ok: true, report: reportView(r, database.defs()) });
  });
  app.delete('/api/admin/database/reports/:report', requirePerm('database.design'), (req, res) => {
    const r = own(db().reports, String(req.params.report));
    if (!r) return bad(res, 'التقرير غير موجود.', 'NOT_FOUND', 404);
    delete db().reports[r.id];
    audit(req, 'database.report.delete', { report: r.label });
    saveStore(store);
    return res.json({ ok: true });
  });

  // ───── الهيكل والصيانة ─────
  app.get('/api/admin/database/structure', requirePerm('database.tune'), wrap(async (req, res) => {
    if (!database.live()) return void res.json({ ok: true, live: false });
    res.json({ ok: true, live: true, error: database.state.toolsError, optimizedAt: db().optimizedAt || null, ...(await tools.structure(storage.pool())) });
  }));
  let optimizing = false;
  app.post('/api/admin/database/optimize', requirePerm('database.tune'), wrap(async (req, res) => {
    if (!database.live()) return void bad(res, 'الخادم يحفظ في ملف الآن، ولا توجد قاعدة PostgreSQL مربوطة.', 'NO_DATABASE', 409);
    if (optimizing) return void bad(res, 'الصيانة جارية الآن.', 'BUSY', 409);
    optimizing = true;
    try {
      const r = await tools.optimize(storage.pool());
      db().optimizedAt = new Date().toISOString();
      audit(req, 'database.optimize', r);
      saveStore(store);
      res.json({ ok: true, ...r });
    } finally {
      optimizing = false;
    }
  }));

  // ───── القاعدة الثانية ─────
  app.post('/api/admin/database/mirror/test', requirePerm('database.mirror'), requireReauth, wrap(async (req, res) => {
    res.json({ ok: true, result: await database.testMirror() });
  }));
  app.post('/api/admin/database/mirror/copy', requirePerm('database.mirror'), requireReauth, (req, res) => {
    if (!keys.get('server.mirrorUrl')) return bad(res, 'أضف رابط القاعدة الثانية أولاً.', 'NOT_CONFIGURED');
    if (database.mirror.running) return bad(res, 'النسخ جارٍ الآن.', 'BUSY', 409);
    audit(req, 'database.mirror', {});
    saveStore(store);
    database.copyMirror().catch((e) => console.error('mirror copy failed:', e && (e.code || e.message)));
    return res.status(202).json({ ok: true, mirror: mirrorView() });
  });
  app.get('/api/admin/database/mirror', requirePerm('database.mirror'), (req, res) => res.json({ ok: true, mirror: mirrorView() }));

  // ───── المحفظة ─────
  const statement = (req, res) => {
    const u = own(store.users, String(req.params.userId));
    if (!u) return bad(res, 'User not found.', 'NOT_FOUND', 404);
    if (!inScope(req.admin, u)) return forbidden(res, 'هذا المستخدم خارج الدول المحددة لحسابك.');
    const s = wallet.statement(u.userId, { limit: 100, offset: Math.max(0, Math.trunc(Number(req.query.offset)) || 0), section: String(req.query.section || ''), type: String(req.query.type || '') });
    return res.json({ ok: true, user: { userId: u.userId, name: u.name || '' }, ...s, sections: walletLib.SECTIONS, types: walletLib.TYPES });
  };
  app.get('/api/admin/wallets/:userId', requirePerm('payments.view', 'coins.grant', 'coins.refund'), statement);
  app.post('/api/admin/wallets/:userId/refund', requirePerm('coins.refund'), requireReauth, (req, res) => {
    const entry = wallet.find(String((req.body || {}).entryId || ''));
    const reason = text((req.body || {}).reason, 200);
    if (!entry || entry.userId !== String(req.params.userId)) return bad(res, 'الحركة غير موجودة.', 'NOT_FOUND', 404);
    if (reason.length < 3) return bad(res, 'اكتب سبب الاسترداد.');
    if (req.admin.role !== 'owner' && req.admin.userId === entry.userId) return forbidden(res, 'لا يمكنك إعادة عملات لنفسك.');
    const back = wallet.refund(entry, reason, req.admin.username);
    if (!back) return bad(res, wallet.isRefunded(entry) ? 'أُعيدت عملات هذه الحركة من قبل.' : 'هذه الحركة لا تُسترد.', 'NOT_REFUNDABLE', 409);
    adminApi.notify({ title: `أُعيدت ${back.coins} عملة إلى رصيدك`, body: reason, audience: entry.userId, kind: 'wallet', ref: back.id, by: req.admin.username, raw: true });
    audit(req, 'coins.refund', { userId: entry.userId, coins: back.coins, entry: entry.id, reason });
    saveStore(store);
    return res.json({ ok: true, entry: back, balance: wallet.ledgerFor(entry.userId).balance });
  });
}
const walletLib = require('./wallet');

module.exports = { createDatabase, registerDatabaseRoutes, checkUrl, connectError };
