'use strict';
// أدوات الجداول: الترقيات المرقّمة، وفهارس العرض، وحماية السجلات الدائمة، والتقارير، والصيانة.
const { SCHEMA, tab, q } = require('./db_engine');
const { cast } = require('./db_schema');

const ZONE = 'Asia/Riyadh';
const TIME_COLUMNS = ['at', 'created_at', 'updated_at', 'last_entry_at', 'granted_at'];
const timeCol = (t) => TIME_COLUMNS.find((n) => t.cols.some((c) => c.name === n)) || '';

/** يمنع تغيير أعمدة سجل دائم بعد كتابته، ولو كان التعديل من خارج التطبيق. */
const guard = (table, cols, noDelete) => async (db) => {
  const fn = `${SCHEMA}.${q(`keep_${table}`)}`;
  await db.query(`CREATE OR REPLACE FUNCTION ${fn}() RETURNS trigger LANGUAGE plpgsql AS $$
    BEGIN
      IF TG_OP = 'DELETE' THEN
        IF OLD._hash IS NOT NULL THEN RAISE EXCEPTION '${table} is append only'; END IF;
        RETURN OLD;
      END IF;
      IF OLD._hash IS NOT NULL AND (${cols.map((c) => `OLD.${q(c)} IS DISTINCT FROM NEW.${q(c)}`).join(' OR ')}) THEN
        RAISE EXCEPTION '${table} is append only';
      END IF;
      RETURN NEW;
    END $$`);
  await db.query(`DROP TRIGGER IF EXISTS ${q(`keep_${table}`)} ON ${tab(table)}`);
  await db.query(`CREATE TRIGGER ${q(`keep_${table}`)} BEFORE UPDATE${noDelete ? ' OR DELETE' : ''} ON ${tab(table)} FOR EACH ROW EXECUTE FUNCTION ${fn}()`);
};

/**
 * ترقيات تُنفَّذ مرة واحدة بالترتيب، وتُسجَّل في _migrations. الجديدة تُضاف في الآخر برقم جديد، ولا يُعدَّل ما نُشر.
 * إضافة جدول أو عمود أو ربط لا تحتاج ترقية: يبنيها المحرك من db_schema.js.
 */
const MIGRATIONS = [
  { id: 1, label: 'حماية حركات العملات من التعديل والحذف', run: guard('wallet_entries', ['user_id', 'type', 'change', 'balance_before', 'balance_after', 'at'], true) },
  // حذف القديم من سجل العمليات مسموح: مدته من «ضبط القاعدة».
  { id: 2, label: 'حماية سجل عمليات الإدارة من التعديل', run: guard('audit_log', ['by', 'action', 'details', 'at'], false) },
];

async function migrate(db, list = MIGRATIONS) {
  await db.query(`CREATE TABLE IF NOT EXISTS ${tab('_migrations')} (id INT PRIMARY KEY, label TEXT NOT NULL, at TIMESTAMPTZ NOT NULL DEFAULT now())`);
  const done = new Set((await db.query(`SELECT id FROM ${tab('_migrations')}`)).rows.map((r) => r.id));
  const ran = [];
  for (const m of list) {
    if (done.has(m.id)) continue;
    await m.run(db);
    await db.query(`INSERT INTO ${tab('_migrations')} (id, label) VALUES ($1, $2)`, [m.id, m.label]);
    ran.push(m.id);
  }
  return ran;
}

/** فهرس بترتيب العرض نفسه (الأحدث أولاً) لكل جدول فيه وقت، فلا تُقرأ كل سجلاته لعرض صفحة. */
async function indexes(db, defs) {
  const have = new Set((await db.query('SELECT indexname FROM pg_indexes WHERE schemaname = $1', [SCHEMA])).rows.map((r) => r.indexname));
  for (const t of Object.values(defs)) {
    const by = timeCol(t);
    if (by && !have.has(`it_${t.name}`)) await db.query(`CREATE INDEX IF NOT EXISTS ${q(`it_${t.name}`)} ON ${tab(t.name)} (${q(by)} DESC NULLS LAST, id)`);
  }
}

async function structure(pool) {
  const one = async (sql, args) => (await pool.query(sql, args)).rows[0];
  const [ix, links, unique, guards, cache, dead, size] = [
    await one('SELECT count(*)::int AS n FROM pg_indexes WHERE schemaname = $1', [SCHEMA]),
    await one("SELECT count(*)::int AS n FROM pg_constraint c JOIN pg_namespace n ON n.oid = c.connamespace WHERE n.nspname = $1 AND contype = 'f' AND convalidated", [SCHEMA]),
    await one("SELECT count(*)::int AS n FROM pg_constraint c JOIN pg_namespace n ON n.oid = c.connamespace WHERE n.nspname = $1 AND contype = 'u'", [SCHEMA]),
    await one("SELECT count(*)::int AS n FROM pg_trigger g JOIN pg_class c ON c.oid = g.tgrelid JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = $1 AND NOT g.tgisinternal AND g.tgenabled <> 'D'", [SCHEMA]),
    await one('SELECT sum(heap_blks_hit)::float8 AS hit, sum(heap_blks_read)::float8 AS read FROM pg_statio_user_tables'),
    await one('SELECT COALESCE(sum(n_dead_tup), 0)::float8 AS dead, COALESCE(sum(n_live_tup), 0)::float8 AS live FROM pg_stat_user_tables'),
    await one('SELECT pg_database_size(current_database())::float8 AS b'),
  ];
  const seen = (cache.hit || 0) + (cache.read || 0);
  return {
    migrations: (await pool.query(`SELECT id, label, at FROM ${tab('_migrations')} ORDER BY id`)).rows,
    indexes: ix.n, links: links.n, unique: unique.n, guards: guards.n, bytes: size.b,
    fromMemory: seen ? Math.round((cache.hit / seen) * 100) : null, dead: dead.dead, live: dead.live,
  };
}

/** يستعيد مساحة الصفوف القديمة ويحدّث إحصاءات القاعدة. لا يوقف القراءة ولا الكتابة. */
async function optimize(pool) {
  const at = Date.now();
  const names = (await pool.query("SELECT schemaname AS s, relname AS t FROM pg_stat_user_tables WHERE schemaname = $1 OR (schemaname = 'public' AND relname = 'app_store')", [SCHEMA])).rows;
  for (const x of names) await pool.query(`VACUUM (ANALYZE) ${q(x.s)}.${q(x.t)}`);
  return { tables: names.length, ms: Date.now() - at };
}

// ───── التقارير ─────
const METRICS = { count: 'عدد السجلات', sum: 'المجموع', avg: 'المتوسط', min: 'الأقل', max: 'الأعلى' };
const BUCKETS = { day: ['YYYY-MM-DD', 10], month: ['YYYY-MM', 7], year: ['YYYY', 4] };
const kindOf = (c) => (c.fk ? 'text' : c.type);
const OPS = {
  text: ['eq', 'ne', 'empty', 'filled'], int: ['eq', 'ne', 'gte', 'lte', 'empty', 'filled'], num: ['eq', 'ne', 'gte', 'lte', 'empty', 'filled'],
  bool: ['eq', 'empty', 'filled'], time: ['gte', 'lte', 'empty', 'filled'],
};
const OP_LABELS = { eq: 'يساوي', ne: 'لا يساوي', gte: 'من', lte: 'حتى', empty: 'فارغة', filled: 'ليست فارغة' };
const usable = (c) => !c.mask && !c.secretOf && c.type !== 'json';

/** يتحقق من تعريف التقرير على جدوله. الأعمدة المخفية لا تدخل فيه، فلا تُعرف قيمها بالتصفية. */
function readReport(t, b) {
  const col = (n) => t.cols.find((c) => c.name === n && usable(c));
  const out = { table: t.name, group: '', bucket: '', metric: 'count', column: '', days: 0, filters: [] };
  if (b.group) {
    const c = col(String(b.group));
    if (!c || c.type === 'num') return { error: 'لا يمكن التجميع بهذه الخانة.' };
    out.group = c.name;
    if (c.type === 'time') out.bucket = Object.keys(BUCKETS).includes(b.bucket) ? b.bucket : 'day';
  }
  if (b.metric !== undefined && !Object.keys(METRICS).includes(b.metric)) return { error: 'اختر طريقة الحساب.' };
  out.metric = b.metric || 'count';
  if (out.metric !== 'count') {
    const c = col(String(b.column || ''));
    if (!c || c.fk || !['int', 'num'].includes(c.type)) return { error: 'اختر خانة رقمية للحساب.' };
    out.column = c.name;
  }
  out.days = Math.max(0, Math.min(3650, Math.trunc(Number(b.days)) || 0));
  if (out.days && !timeCol(t)) return { error: 'هذا الجدول بلا تاريخ، فاختر كل المدة.' };
  const filters = Array.isArray(b.filters) ? b.filters : [];
  if (filters.length > 5) return { error: 'الحد الأقصى 5 شروط.' };
  for (const f of filters) {
    const c = f && col(String(f.column));
    if (!c || !OPS[kindOf(c)].includes(f.op)) return { error: 'أحد الشروط غير صحيح.' };
    if (f.op === 'empty' || f.op === 'filled') {
      out.filters.push({ column: c.name, op: f.op });
      continue;
    }
    const value = c.type === 'bool' ? (typeof f.value === 'boolean' ? f.value : null) : ['string', 'number'].includes(typeof f.value) ? cast(kindOf(c), String(f.value).trim().slice(0, 200)) : null;
    if (value === null) return { error: `اكتب قيمة صحيحة لشرط «${c.label}».` };
    out.filters.push({ column: c.name, op: f.op, value });
  }
  return { value: out };
}

/** شروط التقرير مع مدته، بصيغة واحدة للقاعدة والذاكرة. */
function conditions(t, r, now) {
  const out = r.filters.map((f) => ({ ...f, type: kindOf(t.cols.find((c) => c.name === f.column)) }));
  if (r.days) out.push({ column: timeCol(t), op: 'gte', type: 'time', value: new Date(now - r.days * 86400000).toISOString() });
  return out;
}

async function reportSql(pool, t, r, limit, now) {
  const args = [];
  const cond = ['_hash IS NOT NULL', 'NOT _removed'];
  const TYPE = { int: 'float8', num: 'float8', time: 'timestamptz', bool: 'boolean', text: 'text' };
  for (const f of conditions(t, r, now)) {
    const c = q(f.column);
    if (f.op === 'empty') cond.push(`${c} IS NULL`);
    else if (f.op === 'filled') cond.push(`${c} IS NOT NULL`);
    else cond.push(`${c} ${{ eq: '=', ne: 'IS DISTINCT FROM', gte: '>=', lte: '<=' }[f.op]} $${args.push(f.value)}::${TYPE[f.type]}`);
  }
  const from = `FROM ${tab(t.name)} WHERE ${cond.join(' AND ')}`;
  const value = r.metric === 'count' ? 'count(*)::float8' : `${r.metric}(${q(r.column)})::float8`;
  const total = (await pool.query(`SELECT ${value} AS v, count(*)::int AS n ${from}`, args)).rows[0];
  if (!r.group) return { total: total.v, records: total.n, groups: 0, rows: [] };
  const key = r.bucket ? `to_char(${q(r.group)} AT TIME ZONE '${ZONE}', '${BUCKETS[r.bucket][0]}')` : `${q(r.group)}::text`;
  const rows = (await pool.query(`SELECT k AS key, v AS value, count(*) OVER ()::int AS groups FROM (SELECT ${key} COLLATE "C" AS k, ${value} AS v ${from} GROUP BY 1) x
    ORDER BY ${r.bucket ? 'k DESC NULLS LAST' : 'v DESC NULLS LAST, k NULLS LAST'} LIMIT ${Number(limit)}`, args)).rows;
  return { total: total.v, records: total.n, groups: rows.length ? rows[0].groups : 0, rows: rows.map(({ key: k, value: v }) => ({ key: k, value: v })) };
}

/** التقرير نفسه من الذاكرة، حين لا توجد قاعدة. */
function reportMemory(all, t, r, limit, now) {
  const cond = conditions(t, r, now);
  const rows = all.filter((x) => cond.every((f) => {
    const v = x[f.column];
    if (f.op === 'empty') return v === null;
    if (f.op === 'filled') return v !== null;
    if (f.op === 'ne') return v !== f.value;
    if (v === null) return false;
    return f.op === 'eq' ? v === f.value : f.op === 'gte' ? v >= f.value : v <= f.value;
  }));
  const calc = (list) => {
    if (r.metric === 'count') return list.length;
    const n = list.map((x) => x[r.column]).filter((v) => v !== null);
    if (!n.length) return null;
    const sum = n.reduce((a, b) => a + b, 0);
    return r.metric === 'sum' ? sum : r.metric === 'avg' ? sum / n.length : n.reduce((a, b) => (r.metric === 'min' ? Math.min(a, b) : Math.max(a, b)));
  };
  const total = calc(rows);
  if (!r.group) return { total, records: rows.length, groups: 0, rows: [] };
  const box = new Map();
  for (const x of rows) {
    const v = x[r.group];
    // السعودية بلا توقيت صيفي، ففرقها ثابت.
    const k = v === null ? null : r.bucket ? new Date(Date.parse(v) + 3 * 3600000).toISOString().slice(0, BUCKETS[r.bucket][1]) : String(v);
    if (!box.has(k)) box.set(k, []);
    box.get(k).push(x);
  }
  const byKey = (a, b) => (a.key === null) - (b.key === null) || (a.key < b.key ? -1 : a.key > b.key ? 1 : 0);
  const out = [...box].map(([key, list]) => ({ key, value: calc(list) }));
  out.sort(r.bucket ? (a, b) => (a.key === null) - (b.key === null) || byKey(b, a) : (a, b) => (a.value === null) - (b.value === null) || b.value - a.value || byKey(a, b));
  return { total, records: rows.length, groups: out.length, rows: out.slice(0, limit) };
}

module.exports = { MIGRATIONS, METRICS, OPS, OP_LABELS, TIME_COLUMNS, timeCol, migrate, indexes, structure, optimize, usable, kindOf, readReport, reportSql, reportMemory };
