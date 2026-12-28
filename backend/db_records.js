'use strict';
// تشغيل التطبيق من الجداول: سجل كل قسم يُحفظ كاملاً في عمود `_record` بصف جدوله، ويُقرأ منه عند التشغيل.
// كل حفظ يكتب السجلات التي تغيّرت فقط. العمود خارج `cols`، فلا يظهر في صفحات التصفح.
const crypto = require('crypto');
const { entryId, auditId, hash } = require('./db_schema');
const { SCHEMA, tab } = require('./db_engine');
const { stable } = require('./backups');

// أقسام لها صف مقابل في جدول مترابط: [الجدول، معرّف الصف من المفتاح والسجل].
const same = (k) => k;
const byId = (k, v) => v && v.id;
const HOME = {
  users: ['users', same], devices: ['devices', (k) => hash(k)], kyc: ['kyc_requests', same], partners: ['partners', same], storeStaff: ['store_staff', same], orderScreens: ['order_screens', same], storeCosts: ['store_costs', same], storeSales: ['store_instant_sales', same], storeDebts: ['store_debtors', same], invoices: ['invoices', same],
  admins: ['admins', (k) => k.toLowerCase()], roles: ['roles', same], packages: ['coin_packages', same],
  orders: ['payments', same], capturedOrders: ['payments', same], grants: ['wallet_entries', (k, v) => v && entryId(v)],
  paymentReviews: ['payment_reviews', byId], topups: ['topups', same], purchaseRequests: ['purchase_requests', same], cartOrders: ['cart_orders', same], driverDues: ['driver_dues', same],
  listings: ['listings', same], bids: ['auctions', same], comments: ['comments', same], jobs: ['jobs', same], jobApplications: ['job_applications', same],
  shippingRequests: ['shipping_requests', same], friendRequests: ['friend_requests', same], chats: ['chats', same], support: ['support_tickets', same],
  reports: ['reports', same], notifications: ['notifications', byId], auditLog: ['audit_log', (k, v) => v && auditId(v)],
  sectionVersions: ['section_versions', same], countryRules: ['country_rules', same], mediaLibrary: ['media_files', same], themes: ['themes', byId], dailyStats: ['daily_stats', same],
};
// بقية الأقسام (إعدادات وقوائم متداخلة موزعة على عدة جداول): سجلها الأصلي هنا، وتبقى جداولها للترابط والتصفح.
const REST = '_records';
// تبقى في صف البيانات: المفاتيح المشفرة، وتعريف القاعدة نفسها، وحالة النسخ.
const KEPT = { integrations: 'المفاتيح السرية', database: 'إعدادات قاعدة البيانات', backupState: 'حالة النسخ الاحتياطي' };
const BATCH = 500;
const BATCH_CHARS = 2e6;

const md5 = (s) => crypto.createHash('md5').update(s).digest('base64');
const homeOf = (section) => (HOME[section] ? HOME[section][0] : REST);
const TABLES_USED = [...new Set([...Object.values(HOME).map((h) => h[0]), REST])];
const sectionsOf = (store) => Object.keys(store).filter((k) => !KEPT[k] && store[k] && typeof store[k] === 'object');

/** سجلات قسم بترتيبها: { id: معرّف الصف، key: مفتاحه، json: نصه }. المعرّف المكرر يأخذ لاحقة، فلا يسقط سجل. */
function recordsOf(section, box) {
  const list = Array.isArray(box);
  const idOf = HOME[section] ? HOME[section][1] : (k, v) => `${section}:${list ? (v && v.id) || md5(JSON.stringify(v) || '') : k}`;
  const seen = new Map();
  const out = [];
  for (const [k, v] of list ? box.map((x, i) => [i, x]) : Object.entries(box)) {
    let json = JSON.stringify(v);
    if (json === undefined) {
      if (!list) continue;
      json = 'null';
    }
    const base = String(idOf(k, v) || md5(json));
    let id = base;
    for (let n = 2; seen.has(id); n += 1) id = `${base}~${n}`;
    seen.set(id, true);
    out.push({ id, key: list ? null : k, json });
  }
  return out;
}

/** ترتيب ثابت: السجل يحتفظ برقمه، فإضافة سجل أو حذف القديم لا يعيد كتابة البقية. */
function order(items, known) {
  const old = items.map((x) => (known.has(x.id) ? known.get(x.id).ord : null));
  const first = old.findIndex((x) => x !== null);
  let last = -Infinity;
  items.forEach((x, i) => {
    if (first < 0) x.ord = i;
    else if (i < first) x.ord = old[first] - (first - i);
    else x.ord = old[i] !== null && old[i] > last ? old[i] : last + 1;
    last = x.ord;
  });
}

async function readSection(db, section, table) {
  const r = await db.query(`SELECT id, _record->$1 AS r FROM ${tab(table)} WHERE _record ? $1`, [section]);
  return r.rows.map((x) => ({ id: x.id, ord: Number(x.r[0]), key: x.r[1], v: x.r[2] })).sort((a, b) => a.ord - b.ord);
}

function createRecords() {
  // ما في القاعدة الآن: القسم ← { print: بصمته، rows: المعرّف ← { h, ord } }. الفراغ يعني كتابة كل شيء من جديد.
  let cache = null;

  /** خطة الحفظ: تُحسب دفعة واحدة من البيانات الحالية قبل أي انتظار. */
  function plan(store) {
    const marks = {};
    const work = [];
    const next = new Map();
    const fresh = !cache;
    for (const section of sectionsOf(store)) {
      const box = store[section];
      const print = md5(JSON.stringify(box));
      const old = cache && cache.get(section);
      if (old && old.print === print) {
        next.set(section, old);
      } else {
        const known = old ? old.rows : new Map();
        const items = recordsOf(section, box);
        order(items, known);
        const rows = new Map();
        const write = [];
        for (const x of items) {
          const h = md5(`${x.ord}|${x.key}|${x.json}`);
          rows.set(x.id, { h, ord: x.ord });
          const was = known.get(x.id);
          if (!was || was.h !== h) write.push(x);
        }
        work.push({ section, write, lost: [...known.keys()].filter((id) => !rows.has(id)) });
        next.set(section, { print, rows });
      }
      marks[section] = { n: next.get(section).rows.size, t: homeOf(section), ...(Array.isArray(box) ? { list: true } : {}) };
    }
    if (cache) for (const [section, old] of cache) if (!next.has(section)) work.push({ section, write: [], lost: [...old.rows.keys()] });

    async function run(db) {
      if (fresh) await clear(db);
      for (const { section, write, lost } of work) {
        const table = tab(homeOf(section));
        for (let i = 0; i < write.length;) {
          const part = [];
          let size = 0;
          while (i < write.length && part.length < BATCH && (!part.length || size + write[i].json.length < BATCH_CHARS)) {
            const x = write[i];
            size += x.json.length;
            part.push(`{"id":${JSON.stringify(x.id)},"rec":{${JSON.stringify(section)}:[${x.ord},${JSON.stringify(x.key)},${x.json}]}}`);
            i += 1;
          }
          await db.query(`INSERT INTO ${table} AS t (id, _record) SELECT id, rec FROM jsonb_to_recordset($1::jsonb) AS x(id TEXT, rec JSONB)
            ON CONFLICT (id) DO UPDATE SET _record = COALESCE(t._record, '{}'::jsonb) || EXCLUDED._record`, [`[${part.join(',')}]`]);
        }
        if (lost.length) {
          await db.query(`UPDATE ${table} SET _record = NULLIF(_record - $2::text, '{}'::jsonb) WHERE id = ANY($1)`, [lost, section]);
          await db.query(`DELETE FROM ${table} WHERE id = ANY($1) AND _record IS NULL AND _hash IS NULL AND NOT _removed`, [lost]);
        }
      }
      // كتابة كاملة: تُقرأ من القاعدة وتُقارن قبل اعتمادها.
      if (fresh) {
        const bad = await compare(db, new Map(work.map((w) => [w.section, w.write])));
        if (bad.length) throw Object.assign(new Error('records differ'), { say: `الجداول لا تطابق التطبيق في: ${bad.join('، ')}.` });
      }
    }
    return { marks, run, done: () => { cache = next; } };
  }

  /** يعيد الأقسام التي يختلف ما في القاعدة عنها، سجلاً سجلاً وبالترتيب نفسه. */
  async function compare(db, want) {
    const bad = [];
    for (const [section, items] of want) {
      const got = await readSection(db, section, homeOf(section));
      if (got.length !== items.length || got.some((g, i) => g.key !== items[i].key || stable(g.v) !== stable(JSON.parse(items[i].json)))) bad.push(section);
    }
    return bad;
  }
  /** فحص بلا أثر داخل عملية تُلغى بعده: يكتب ما ينتظر الحفظ ثم يقارن كل شيء. */
  async function verify(db, store) {
    const p = plan(store);
    const want = new Map(sectionsOf(store).map((s) => [s, recordsOf(s, store[s])]));
    await p.run(db);
    return compare(db, want);
  }

  async function clear(db) {
    for (const t of TABLES_USED) {
      await db.query(`UPDATE ${tab(t)} SET _record = NULL WHERE _record IS NOT NULL`);
      await db.query(`DELETE FROM ${tab(t)} WHERE _hash IS NULL AND NOT _removed`);
    }
  }

  /** عند التشغيل: يعيد الأقسام إلى بيانات التطبيق. النقص يوقف التشغيل بدل البدء ببيانات ناقصة. */
  async function load(db, data, marks) {
    const next = new Map();
    let moved = false;
    for (const [section, m] of Object.entries(marks)) {
      if (!TABLES_USED.includes(m.t)) throw new Error(`Section "${section}" is stored in an unknown table`);
      const got = await readSection(db, section, m.t);
      if (got.length !== m.n && process.env.DB_ACCEPT_TABLES !== 'true') {
        throw new Error(`Section "${section}" has ${got.length} records in ${SCHEMA}.${m.t}, expected ${m.n}. Set DB_ACCEPT_TABLES=true to start with what exists`);
      }
      if (m.t !== homeOf(section)) moved = true;
      data[section] = m.list ? got.map((x) => x.v) : Object.fromEntries(got.map((x) => [x.key, x.v]));
      next.set(section, { print: '', rows: new Map(got.map((x) => [x.id, { ord: x.ord, h: md5(`${x.ord}|${x.key}|${JSON.stringify(x.v)}`) }])) });
    }
    cache = moved ? null : next;
  }

  return { plan, load, verify, clear, reset: () => { cache = null; }, primed: () => Boolean(cache) };
}

module.exports = { createRecords, REST, KEPT, HOME, sectionsOf };
