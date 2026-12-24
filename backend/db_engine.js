'use strict';
// محرك الجداول: يبني لقطة مترابطة من بيانات التطبيق، ويطابق بها جداول PostgreSQL داخل مخطط haraj.
const crypto = require('crypto');
const { TABLES, TYPE_SQL, SOURCES, cast } = require('./db_schema');

const SCHEMA = 'haraj';
const BATCH = 500;
const q = (n) => `"${String(n).replace(/"/g, '')}"`;
const tab = (n) => `${SCHEMA}.${q(n)}`;

/** كل الجداول: الأساسية ثم ما أنشأته الإدارة. */
function allTables(store) {
  const custom = Object.values((store.database || {}).tables || {});
  if (!custom.length) return TABLES;
  const out = { ...TABLES };
  for (const t of custom) {
    out[t.id] = {
      name: t.id, group: 'custom', label: t.label, perm: 'database.records', mode: 'sync', custom: true,
      cols: [{ name: 'id', type: 'text', label: 'المعرّف' }, ...t.columns.map((c) => ({ name: c.id, type: c.type === 'link' ? 'text' : c.type, label: c.label, required: c.required, ...(c.type === 'link' ? { fk: c.link } : {}) }))],
      rows: (s) => Object.entries((s.database.rows || {})[t.id] || {}).map(([id, r]) => ({ ...r, id })),
    };
  }
  return out;
}

const SOURCE_TABLES = new Set(SOURCES.map((x) => x.table));
/** السجلات الأصلية لكل جدول: المعرّف ← { القسم: السجل }، والقوائم مع ترتيبها. تكرار معرّف في قائمة يعني أن الجدول لا يحفظها كاملة. */
function originals(store) {
  const tables = new Map();
  const lossy = [];
  for (const x of SOURCES) {
    const m = tables.get(x.table) || tables.set(x.table, new Map()).get(x.table);
    const box = store[x.section];
    const items = x.idOf ? (Array.isArray(box) ? box : []).map((v, i) => [v && x.idOf(v), [i, v]]) : Object.entries(box || {});
    for (const [id, v] of items) {
      const rec = m.get(id) || {};
      if (!id || rec[x.section]) lossy.push(x.section);
      m.set(id, { ...rec, [x.section]: v });
    }
  }
  return { tables, lossy };
}
const countOf = (store, x) => (x.idOf ? (Array.isArray(store[x.section]) ? store[x.section].length : 0) : Object.keys(store[x.section] || {}).length);

/** يقرأ الأقسام من جداولها كما كانت في التطبيق. */
async function readOriginals(db, sections) {
  const out = {};
  for (const x of SOURCES) {
    if (!sections.includes(x.section)) continue;
    const rows = (await db.query(`SELECT id, _record->$1 AS v FROM ${tab(x.table)} WHERE _record ? $1 ORDER BY length(id), id`, [x.section])).rows;
    out[x.section] = x.idOf ? rows.map((r) => r.v).sort((a, b) => a[0] - b[0]).map((v) => v[1]) : Object.fromEntries(rows.map((r) => [r.id, r.v]));
  }
  return out;
}

/** جداول محددة مع كل ما ترتبط به، فتبقى روابطها صحيحة عند كتابتها وحدها. */
function pickTables(all, roots) {
  const out = {};
  const add = (n) => {
    if (out[n] || !all[n]) return;
    out[n] = all[n];
    for (const c of all[n].cols) if (c.fk) add(c.fk);
  };
  roots.forEach(add);
  return out;
}

/**
 * لقطة من البيانات: صفوف كل جدول بعد توحيد القيم، وكل رابط يشير إلى سجل موجود فعلاً.
 * رابط لسجل غير موجود يُفرَّغ ويُسجَّل في issues، والمستخدم المفقود يُنشأ له صف معلَّم كمحذوف.
 */
function snapshot(store, ctx, roots = null) {
  const all = allTables(store);
  const defs = roots ? pickTables(all, roots) : all;
  const source = originals(store);
  const tables = new Map();
  for (const t of Object.values(defs)) {
    const rows = new Map();
    for (const raw of t.rows(store, ctx)) {
      if (!raw.id) continue;
      const row = {};
      for (const c of t.cols) row[c.name] = cast(c.type, raw[c.name]);
      rows.set(row.id, row);
    }
    if (SOURCE_TABLES.has(t.name)) {
      for (const [id, rec] of source.tables.get(t.name)) {
        if (!id) continue;
        if (!rows.has(id)) rows.set(id, { ...Object.fromEntries(t.cols.map((c) => [c.name, null])), id });
        rows.get(id)._record = rec;
      }
    }
    tables.set(t.name, rows);
  }
  const ghosts = new Set();
  const issues = [];
  const users = tables.get('users');
  for (const t of Object.values(defs)) {
    const links = t.cols.filter((c) => c.fk);
    if (!links.length) continue;
    for (const row of tables.get(t.name).values()) {
      for (const c of links) {
        const v = row[c.name];
        if (v === null || (tables.get(c.fk) && tables.get(c.fk).has(v))) continue;
        if (c.fk === 'users' && !c.soft) ghosts.add(v);
        else row[c.name] = null;
        if (!c.soft) issues.push({ kind: 'link', table: t.name, id: row.id, column: c.name, value: v, text: `${t.label}: «${c.label}» يشير إلى سجل غير موجود في ${(defs[c.fk] || {}).label || c.fk}.` });
      }
    }
  }
  for (const id of ghosts) users.set(id, { ...Object.fromEntries(defs.users.cols.map((c) => [c.name, null])), id, _ghost: true });
  return { defs, tables, ghosts, issues, all, full: !roots, lossy: source.lossy };
}

const hashOf = (cols, row) => crypto.createHash('md5').update(JSON.stringify([cols.map((c) => row[c.name]), row._record])).digest('base64').slice(0, 16);

// السجل الدائم لا يُتابع حذفه، إلا إن كان التطبيق يقرأ منه: ما ليس في التطبيق لا يعود عند التشغيل.
const tracked = (t) => t.mode !== 'append' || SOURCE_TABLES.has(t.name);

/** يقود قاعدة واحدة (الأساسية أو الثانية): بناء الجداول ثم مطابقة ما تغيّر فقط. */
function createEngine() {
  let cache = null;
  let built = '';
  const shape = (defs) => JSON.stringify(Object.values(defs).map((t) => [t.name, t.cols.map((c) => [c.name, c.type, c.fk])]));

  /** روابط أُضيفت الآن إلى جداول فيها بيانات، تُفحص بعد كتابة الصفوف لا قبلها. */
  let fresh = [];
  async function ensure(db, defs) {
    fresh = [];
    const want = shape(defs);
    if (built === want) return;
    // قفل يمنع نسختين من الخادم من بناء الجداول معاً أثناء النشر.
    await db.query('SELECT pg_advisory_xact_lock(727401)');
    await db.query(`CREATE SCHEMA IF NOT EXISTS ${SCHEMA}`);
    await db.query(`CREATE TABLE IF NOT EXISTS ${tab('_meta')} (key TEXT PRIMARY KEY, value TEXT)`);
    const have = new Map();
    const cols = await db.query('SELECT table_name, column_name FROM information_schema.columns WHERE table_schema = $1', [SCHEMA]);
    for (const r of cols.rows) have.set(r.table_name, (have.get(r.table_name) || new Set()).add(r.column_name));
    const cons = new Set((await db.query('SELECT conname FROM pg_constraint c JOIN pg_namespace n ON n.oid = c.connamespace WHERE n.nspname = $1', [SCHEMA])).rows.map((r) => r.conname));
    for (const t of Object.values(defs)) {
      if (!have.has(t.name)) await db.query(`CREATE TABLE ${tab(t.name)} (id TEXT PRIMARY KEY, _hash TEXT, _removed BOOLEAN NOT NULL DEFAULT false)`);
      const old = have.get(t.name) || new Set(['id']);
      for (const c of t.cols) if (!old.has(c.name) && c.name !== 'id') await db.query(`ALTER TABLE ${tab(t.name)} ADD COLUMN ${q(c.name)} ${TYPE_SQL[c.type]}`);
      if (SOURCE_TABLES.has(t.name) && !old.has('_record')) await db.query(`ALTER TABLE ${tab(t.name)} ADD COLUMN _record JSONB`);
      await db.query(`COMMENT ON TABLE ${tab(t.name)} IS '${t.label.replace(/'/g, "''")}'`);
    }
    for (const t of Object.values(defs)) {
      for (const c of t.cols) {
        if (!c.fk || !defs[c.fk]) continue;
        const name = `fk_${t.name}_${c.name}`;
        if (cons.has(name)) continue;
        await db.query(`ALTER TABLE ${tab(t.name)} ADD CONSTRAINT ${q(name)} FOREIGN KEY (${q(c.name)}) REFERENCES ${tab(c.fk)} (id) ON DELETE SET NULL DEFERRABLE INITIALLY DEFERRED NOT VALID`);
        fresh.push([t.name, c, name]);
        await db.query(`CREATE INDEX IF NOT EXISTS ${q(`ix_${t.name}_${c.name}`)} ON ${tab(t.name)} (${q(c.name)})`);
      }
    }
    return want;
  }

  async function readCache(db, defs) {
    const out = new Map();
    for (const t of Object.values(defs)) {
      const m = new Map();
      // السجل الدائم يكبر، فلا تُقرأ بصماته: التكرار يمنعه المفتاح الأساسي.
      if (tracked(t)) for (const r of (await db.query(`SELECT id, _hash FROM ${tab(t.name)} WHERE NOT _removed`)).rows) m.set(r.id, r._hash);
      out.set(t.name, m);
    }
    return out;
  }

  /** داخل عملية واحدة (transaction). يعيد دالة تُستدعى بعد تثبيتها. */
  async function sync(db, snap) {
    const want = await ensure(db, snap.all);
    const seen = cache && !want ? cache : await readCache(db, snap.all);
    const next = [];
    let changed = 0;
    const gone = [];
    for (const t of Object.values(snap.defs)) {
      const before = seen.get(t.name) || new Map();
      const rows = snap.tables.get(t.name);
      const write = [];
      for (const row of rows.values()) {
        const h = hashOf(t.cols, row);
        if (before.get(row.id) === h) continue;
        next.push([t.name, row.id, h]);
        if (row._ghost) await db.query(`INSERT INTO ${tab(t.name)} (id, _removed) VALUES ($1, true) ON CONFLICT (id) DO UPDATE SET _removed = true`, [row.id]);
        else write.push({ ...row, _hash: h });
      }
      const source = SOURCE_TABLES.has(t.name);
      const names = [...t.cols.map((c) => c.name), '_hash', ...(source ? ['_record'] : [])];
      const types = [...t.cols.map((c) => `${q(c.name)} ${TYPE_SQL[c.type]}`), '_hash TEXT', ...(source ? ['_record JSONB'] : [])].join(', ');
      const conflict = t.mode === 'append' ? (source ? 'DO UPDATE SET _record = EXCLUDED._record, _hash = EXCLUDED._hash, _removed = false' : 'DO NOTHING') : `DO UPDATE SET ${names.filter((n) => n !== 'id').map((n) => `${q(n)} = EXCLUDED.${q(n)}`).join(', ')}, _removed = false`;
      for (let i = 0; i < write.length; i += BATCH) {
        const part = write.slice(i, i + BATCH).map((r) => {
          // النص المحفوظ كـJSON يدخل عمود JSONB ككائن لا كنص.
          const o = { ...r };
          for (const c of t.cols) if (c.type === 'json' && o[c.name] !== null) o[c.name] = JSON.parse(o[c.name]);
          return o;
        });
        await db.query(`INSERT INTO ${tab(t.name)} (${names.map(q).join(', ')}) SELECT ${names.map(q).join(', ')} FROM jsonb_to_recordset($1::jsonb) AS x(${types}) ON CONFLICT (id) ${conflict}`, [JSON.stringify(part)]);
      }
      changed += write.length;
      if (tracked(t)) {
        const lost = [...before.keys()].filter((id) => !rows.has(id));
        if (lost.length) gone.push([t, lost]);
      }
    }
    for (const [t, lost] of gone) {
      await db.query(t.mode !== 'sync' ? `UPDATE ${tab(t.name)} SET _removed = true, _hash = NULL${SOURCE_TABLES.has(t.name) ? ', _record = NULL' : ''} WHERE id = ANY($1)` : `DELETE FROM ${tab(t.name)} WHERE id = ANY($1)`, [lost]);
      changed += lost.length;
    }
    // تُفحص الروابط هنا لا عند التثبيت، فلا يُسقط خلل فيها حفظ بيانات التطبيق نفسها.
    await db.query('SET CONSTRAINTS ALL IMMEDIATE');
    // صف قديم محفوظ (كمستخدم محذوف) قد يحمل قيمة بلا سجل مقابل، فتُفرَّغ قبل اعتماد الرابط.
    if (snap.full) {
      for (const [name, c, key] of fresh) {
        await db.query(`UPDATE ${tab(name)} t SET ${q(c.name)} = NULL WHERE ${q(c.name)} IS NOT NULL AND NOT EXISTS (SELECT 1 FROM ${tab(c.fk)} p WHERE p.id = t.${q(c.name)})`);
        await db.query(`ALTER TABLE ${tab(name)} VALIDATE CONSTRAINT ${q(key)}`);
      }
    }
    return () => {
      if (want) built = want;
      cache = seen;
      for (const [t, id, h] of next) (seen.get(t) || seen.set(t, new Map()).get(t)).set(id, h);
      for (const [t, lost] of gone) for (const id of lost) seen.get(t.name).delete(id);
      return changed;
    };
  }

  return { sync, reset: () => { cache = null; built = ''; } };
}

module.exports = { countOf, readOriginals, SCHEMA, allTables, snapshot, createEngine, tab, q };
