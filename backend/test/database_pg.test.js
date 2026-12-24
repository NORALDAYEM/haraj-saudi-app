'use strict';
// الجداول على PostgreSQL حقيقي: المفاتيح الأجنبية، والمطابقة، والحفظ مع حركة العملات، والنسخ إلى قاعدة ثانية.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFileSync } = require('child_process');

const root = '/usr/lib/postgresql';
const bin = fs.existsSync(root) ? fs.readdirSync(root).sort((a, b) => b - a).map((v) => path.join(root, v, 'bin')).find((d) => fs.existsSync(path.join(d, 'initdb'))) : null;

test('postgres: tables, foreign keys, atomic wallet writes, and the second database', { skip: bin ? false : 'PostgreSQL غير مثبت على هذا الجهاز' }, async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-pg-'));
  const asRoot = process.getuid && process.getuid() === 0;
  const pg = (cmd, ...args) => (asRoot ? execFileSync('runuser', ['-u', 'postgres', '--', path.join(bin, cmd), ...args], { stdio: 'pipe', cwd: dir }) : execFileSync(path.join(bin, cmd), args, { stdio: 'pipe', cwd: dir }));
  if (asRoot) execFileSync('chown', ['postgres', dir]);
  const data = path.join(dir, 'data');
  const port = 40000 + (process.pid % 20000);
  pg('initdb', '-D', data, '-U', 'postgres', '-A', 'trust', '-E', 'UTF8', '--no-sync');
  pg('pg_ctl', '-D', data, '-w', '-l', path.join(dir, 'log'), '-o', `-p ${port} -k ${dir} -c listen_addresses=127.0.0.1 -c fsync=off`, 'start');
  const storage = require('../storage');
  const { Pool } = require('pg');
  const url = (db) => ['postgresql://', 'haraj:x', `@127.0.0.1:${port}/${db}`].join('');
  const pools = [];
  t.after(async () => {
    storage.setCompanion(null);
    await storage.close().catch(() => {});
    for (const p of pools) await p.end().catch(() => {});
    pg('pg_ctl', '-D', data, '-w', '-m', 'immediate', 'stop');
    fs.rmSync(dir, { recursive: true, force: true });
  });
  // نفس اسم مستخدم القاعدة على Render: يطابق اسم مخطط الجداول، فيتقدّم على public في البحث.
  pg('psql', '-h', '127.0.0.1', '-p', String(port), '-U', 'postgres', '-c', 'CREATE ROLE haraj LOGIN');
  pg('createdb', '-h', '127.0.0.1', '-p', String(port), '-U', 'postgres', '-O', 'haraj', 'main');
  pg('createdb', '-h', '127.0.0.1', '-p', String(port), '-U', 'postgres', '-O', 'haraj', 'second');
  await storage.init({ databaseUrl: url('main'), dataFilePath: path.join(dir, 'store.json') });

  const { createWallet } = require('../wallet');
  const { createDatabase } = require('../database');
  const at = '2026-05-01T10:00:00.000Z';
  const store = {
    users: { 'u-1': { userId: 'u-1', name: "سعد 'التاجر'", phone: '+966500000001', createdAt: at }, 'u-2': { userId: 'u-2', name: 'منى', createdAt: at } },
    grants: [], listings: { L1: { id: 'L1', userId: 'u-1', title: 'كنب', priceSar: 300, images: ['a', 'b'], status: 'active', createdAt: at } },
    comments: { K2: { id: 'K2', listingId: 'L1', userId: 'u-2', parentId: 'K1', text: 'رد', createdAt: at }, K1: { id: 'K1', listingId: 'L1', userId: 'u-1', text: 'سؤال', createdAt: at } },
    auditLog: [{ id: 'a1', at, action: 'x', by: 'boss', details: { userId: 'u-1', n: [1, 2] } }],
  };
  const wallet = createWallet({ store });
  const settings = { 'database.syncSeconds': 3600, 'database.keepDays': 0, 'database.mirrorHours': 0 };
  let mirrorUrl = url('second');
  const database = createDatabase({
    store, storage, wallet, events: { on() {} }, saveStore: (s) => storage.scheduleSave(s), control: { get: (k) => settings[k] },
    access: { PERMISSIONS: { 'users.view': 'ع' }, PERMISSION_GROUPS: { ن: ['users.view'] }, SENSITIVE_PERMISSIONS: [], effectivePermissions: () => [] }, keys: { get: () => mirrorUrl },
  });
  const q = async (sql, args) => (await storage.pool().query(sql, args)).rows;
  await database.start();
  assert.equal(database.state.error, '');
  assert.equal((await q('SELECT name FROM haraj.users WHERE id = $1', ['u-1']))[0].name, "سعد 'التاجر'");
  assert.equal((await q("SELECT count(*)::int AS n FROM haraj.comments c JOIN haraj.comments p ON p.id = c.parent_id JOIN haraj.listings l ON l.id = c.listing_id"))[0].n, 1);
  assert.deepEqual((await q('SELECT details FROM haraj.audit_log'))[0].details, { userId: 'u-1', n: [1, 2] });
  const fks = (await q("SELECT count(*)::int AS n FROM pg_constraint c JOIN pg_namespace n ON n.oid = c.connamespace WHERE n.nspname = 'haraj' AND contype = 'f'"))[0].n;
  assert.equal(fks, database.relations(database.defs()).length);
  await assert.rejects(q("INSERT INTO haraj.wallets (id, user_id) VALUES ('z', 'nobody')"), /foreign key/);

  await t.test('حركة العملات تصل الجداول مع الحفظ نفسه', async () => {
    wallet.add({ type: 'ADMIN_GRANT', userId: 'u-1', coins: 100, reason: 'هدية' });
    const paid = wallet.spend('u-1', 30, 'نشر إعلان', 'L1', 'listings');
    storage.scheduleSave(store);
    await storage.flush();
    const [e] = await q('SELECT * FROM haraj.wallet_entries WHERE id = $1', [paid.id]);
    assert.equal(Number(e.change), -30);
    assert.equal(Number(e.balance_after), 70);
    assert.equal(e.listing_id, 'L1');
    assert.equal(Number((await q("SELECT balance FROM haraj.wallets WHERE user_id = 'u-1'"))[0].balance), 70);
    assert.equal(Number((await q('SELECT data FROM public.app_store'))[0].data.grants.length), 2);
  });

  await t.test('الحذف والتعديل والسجل الدائم', async () => {
    delete store.listings.L1;
    store.comments = {};
    store.auditLog = [];
    delete store.users['u-2'];
    store.users['u-1'].name = 'سعد الجديد';
    await database.syncNow();
    assert.equal((await q('SELECT count(*)::int AS n FROM haraj.listings'))[0].n, 0);
    assert.equal((await q('SELECT count(*)::int AS n FROM haraj.listing_images'))[0].n, 0);
    assert.equal((await q('SELECT count(*)::int AS n FROM haraj.audit_log'))[0].n, 1);
    assert.equal((await q("SELECT _removed FROM haraj.users WHERE id = 'u-2'"))[0]._removed, true);
    assert.equal((await q("SELECT name FROM haraj.users WHERE id = 'u-1'"))[0].name, 'سعد الجديد');
    await database.syncNow();
    assert.equal(database.state.changed, 0);
  });

  await t.test('ربط جديد على جدول فيه بيانات قديمة لا يفشل، ويُعتمد بعد تنظيفها', async () => {
    await q('ALTER TABLE haraj.users DROP CONSTRAINT fk_users_country');
    await q("UPDATE haraj.users SET country = 'ZZ' WHERE id = 'u-2'");
    await database.resync();
    assert.equal(database.state.error, '');
    assert.equal((await q("SELECT country FROM haraj.users WHERE id = 'u-2'"))[0].country, null);
    assert.equal((await q("SELECT country FROM haraj.users WHERE id = 'u-1'"))[0].country, 'SA');
    assert.equal((await q("SELECT count(*)::int AS n FROM pg_constraint c JOIN pg_namespace n ON n.oid = c.connamespace WHERE n.nspname = 'haraj' AND contype = 'f' AND NOT convalidated"))[0].n, 0);
    await assert.rejects(q("UPDATE haraj.users SET country = 'ZZ' WHERE id = 'u-1'"), /foreign key/);
  });

  await t.test('استرداد نسخة في قاعدة جديدة يعيد ربط صور السحابة، ووثائق الهوية تبقى خاصة', async () => {
    const png = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.alloc(80, 1)]);
    const files = new Set(['a'.repeat(32), 'b'.repeat(32)]);
    storage.setObjectStore(() => ({ name: 'e2:t', get: async (k) => (files.has(k.slice(6)) ? { body: png } : null) }));
    const u = (c) => `https://x.example/api/media/${c.repeat(32)}`;
    const old = { users: { 'u-1': {} }, listings: { L: { images: [u('a'), u('d')] } }, kyc: { 'u-1': { documentUrl: u('b') } } };
    assert.deepEqual(await storage.relinkMedia(old), { linked: 2, missing: 1 });
    assert.equal(await storage.mediaOwner('b'.repeat(32)), 'kyc:u-1');
    assert.equal((await storage.getImage('a'.repeat(32))).mime, 'image/png');
    assert.deepEqual(await storage.relinkMedia({ ...old, _media: [{ id: 'c'.repeat(32), owner: 'cv:u-1', mime: 'application/pdf' }] }), { linked: 1, missing: 0 });
    assert.equal(await storage.mediaOwner('c'.repeat(32)), 'cv:u-1');
    storage.setObjectStore(null);
    await q("DELETE FROM public.app_images WHERE remote = 'e2:t'");
  });

  await t.test('جدول خاص وخانة تضاف إليه بعد إنشائه', async () => {
    store.database.tables.x_a = { id: 'x_a', label: 'عقود', columns: [{ id: 'c1', label: 'المورد', type: 'link', link: 'users' }] };
    store.database.rows.x_a = { r1: { c1: 'u-1' } };
    await database.syncNow();
    store.database.tables.x_a.columns.push({ id: 'c2', label: 'القيمة', type: 'int' });
    store.database.rows.x_a.r1.c2 = 5;
    await database.syncNow();
    const r = await (await database.reader()).list(database.defs().x_a, { where: [['c1', 'u-1']], text: '5', searchable: ['c2'] });
    assert.deepEqual(r, { total: 1, rows: [{ id: 'r1', c1: 'u-1', c2: 5 }] });
    assert.equal((await (await database.reader()).list(database.defs().users, { text: "%' OR 1=1 --", searchable: ['name'] })).total, 0);
    const c = await database.check();
    assert.equal(c.total, 0, JSON.stringify(c.issues));
  });

  await t.test('خلل في الجداول لا يمنع حفظ بيانات التطبيق، ويُصلح نفسه', async () => {
    await q('DROP TABLE haraj.wallets CASCADE');
    wallet.add({ type: 'ADMIN_GRANT', userId: 'u-1', coins: 5, reason: 'x' });
    storage.scheduleSave(store);
    await storage.flush();
    assert.equal((await q('SELECT data FROM public.app_store'))[0].data.grants.length, 3);
    assert.ok(database.state.error);
    await database.syncNow();
    assert.equal(database.state.error, '');
    assert.equal(Number((await q('SELECT balance FROM haraj.wallets'))[0].balance), 75);
  });

  await t.test('القاعدة الثانية: نسخ ومطابقة، ولا يُكتب فوق بيانات أخرى', async () => {
    await assert.rejects(database.testMirror(), (e) => /الخارجي/.test(database.sayOf(e)));
    process.env.DB_MIRROR_PRIVATE = 'true';
    t.after(() => { delete process.env.DB_MIRROR_PRIVATE; delete process.env.DATABASE_URL; });
    await storage.pool().query("INSERT INTO public.app_images (id, owner, mime, data) VALUES ('i1', 'u-1', 'image/png', '\\x0102')");
    assert.equal((await database.testMirror()).content, 'empty');
    await database.copyMirror();
    const p2 = new Pool({ connectionString: url('second') });
    pools.push(p2);
    assert.equal((await p2.query('SELECT count(*)::int AS n FROM public.app_images')).rows[0].n, 1);
    assert.equal(Number((await p2.query('SELECT balance FROM haraj.wallets')).rows[0].balance), 75);
    assert.equal((await p2.query('SELECT data FROM public.app_store')).rows[0].data.grants.length, 3);
    assert.equal((await database.testMirror()).content, 'copy');
    await database.copyMirror();
    await p2.query("UPDATE public.app_store SET data = jsonb_set(data, '{database,id}', '\"other\"')");
    await assert.rejects(database.copyMirror(), (e) => /تطبيق آخر/.test(database.sayOf(e)));
    process.env.DATABASE_URL = url('main');
    mirrorUrl = url('main');
    await assert.rejects(database.testMirror(), (e) => /نفسها/.test(database.sayOf(e)));
  });

  await t.test('إعادة التشغيل تقرأ البيانات نفسها، ولو وُجد جدول فارغ بالاسم نفسه في مخطط الجداول', async () => {
    await storage.flush();
    const before = (await q('SELECT data FROM public.app_store'))[0].data;
    await q('CREATE TABLE haraj.app_store (LIKE public.app_store INCLUDING ALL)');
    await q('CREATE TABLE haraj.app_images (LIKE public.app_images INCLUDING ALL)');
    await q("INSERT INTO haraj.app_store (id, data) VALUES (1, '{\"users\":{}}')");
    await q("INSERT INTO haraj.app_images (id, owner, mime, data) VALUES ('strayimage', 'u-1', 'image/png', 'x')");
    await storage.close();
    const loaded = await storage.init({ databaseUrl: url('main'), dataFilePath: path.join(dir, 'store.json') });
    assert.deepEqual(loaded, before);
    assert.ok(loaded.users['u-1']);
    assert.equal(await storage.mediaOwner('strayimage'), 'u-1', 'images uploaded meanwhile are kept');
    storage.scheduleSave({ ...loaded, probe: 1 });
    await storage.flush();
    assert.equal((await q('SELECT data FROM public.app_store'))[0].data.probe, 1);
    assert.deepEqual((await q('SELECT data FROM haraj.app_store'))[0].data, { users: {} }, 'the stray copy is left as it was');
  });

  await t.test('التشغيل من الجداول: الأرصدة والمدفوعات تُقرأ منها، ولا يضيع قيد عند خلل فيها', async () => {
    const raw = async () => (await q('SELECT data FROM public.app_store'))[0].data;
    const boot = async () => {
      await storage.flush();
      await storage.close();
      const got = await storage.init({ databaseUrl: url('main'), dataFilePath: path.join(dir, 'store.json') });
      return got;
    };
    const plain = (x) => JSON.parse(JSON.stringify(x));
    // قيود قديمة بلا معرّف، وترتيب لا يطابق المعرّفات، ودفعة بخانات لا عمود لها.
    store.grants.unshift({ type: 'WELCOME', userId: 'u-1', coins: 5, recordedAt: at }, { type: 'CREDIT', userId: 'u-1', coins: 50, orderId: 'O-1', captureId: 'C-1', recordedAt: at });
    store.orders = { 'O-1': { orderId: 'O-1', userId: 'u-1', coins: 50, status: 'COMPLETED', packageId: 'p50' }, 'O-2': { orderId: 'O-2', userId: 'gone', coins: 9, status: 'CREATED' } };
    store.capturedOrders = { 'O-1': { orderId: 'O-1', userId: 'u-1', coins: 50, captureId: 'C-1', raw: { fee: '1.2', list: [1, null] } } };
    store.purchaseRequests = { 'PR-1': { id: 'PR-1', userId: 'u-1', note: 'خاص', status: 'pending', messages: [{ a: 1 }] } };
    store.driverDues = { 'u-1': { due: 3.5, total: 3.5, settled: 0, items: [{ type: 'due', amount: 3.5, at }] } };
    store.paymentReviews = [{ id: 'z9', orderId: 'O-2', status: 'open' }, { id: 'a1', orderId: 'O-1', status: 'open', extra: true }];
    const money = ['grants', 'orders', 'capturedOrders', 'purchaseRequests', 'driverDues', 'paymentReviews'];
    const want = () => plain(Object.fromEntries(money.map((k) => [k, store[k]])));

    await database.setSource(true);
    let saved = await raw();
    for (const k of money) assert.ok(!(k in saved), `${k} is no longer in the single row`);
    assert.equal(saved._tables.grants, store.grants.length);
    assert.ok(saved.users['u-1']);
    let got = await boot();
    assert.deepEqual(Object.fromEntries(money.map((k) => [k, got[k]])), want());
    assert.ok(!('_tables' in got));

    // حركة جديدة تصل مع الحفظ نفسه، وحفظ لا يمس المال لا يعيد كتابة الجداول.
    const paid = wallet.spend('u-1', 10, 'شراء', 'PR-1', 'store');
    store.driverDues['u-1'].due = 1;
    storage.scheduleSave(store);
    await storage.flush();
    assert.equal((await q('SELECT _record FROM haraj.wallet_entries WHERE id = $1', [paid.id]))[0]._record.grants[1].coins, 10);
    const [{ xmin }] = await q("SELECT xmin::text FROM haraj.wallets WHERE id = 'u-1'");
    store.users['u-1'].name = 'اسم آخر';
    storage.scheduleSave(store);
    await storage.flush();
    assert.equal((await q("SELECT xmin::text FROM haraj.wallets WHERE id = 'u-1'"))[0].xmin, xmin);
    got = await boot();
    assert.deepEqual(Object.fromEntries(money.map((k) => [k, got[k]])), want());
    assert.equal(got.users['u-1'].name, 'اسم آخر');

    // خلل في الجداول: يعود الصف كاملاً ولا يضيع القيد، ثم تعود الجداول وحدها.
    await q("ALTER TABLE haraj.wallet_entries ADD CONSTRAINT broken CHECK (reason IS DISTINCT FROM 'خلل')");
    wallet.spend('u-1', 1, 'خلل', null, 'store');
    storage.scheduleSave(store);
    await storage.flush();
    saved = await raw();
    assert.ok(!saved._tables && saved.grants.length === store.grants.length);
    assert.deepEqual((await boot()).grants, want().grants);
    await q('ALTER TABLE haraj.wallet_entries DROP CONSTRAINT broken');
    await database.syncNow();
    assert.equal(database.state.error, '');
    assert.deepEqual((await boot()).grants, want().grants);
    assert.ok((await raw())._tables);

    // استرداد نسخة أقدم: ما ليس فيها لا يعود من الجداول.
    store.grants = store.grants.slice(0, 3);
    delete store.orders['O-2'];
    storage.scheduleSave(store);
    got = await boot();
    assert.equal(got.grants.length, 3);
    assert.deepEqual(Object.keys(got.orders), ['O-1']);

    // نقص في الجداول يوقف التشغيل بدل محافظ ناقصة.
    await q("CREATE TABLE haraj.keep_entries AS SELECT * FROM haraj.wallet_entries");
    await q("UPDATE haraj.wallet_entries SET _record = NULL WHERE id = (SELECT id FROM haraj.wallet_entries WHERE _record IS NOT NULL LIMIT 1)");
    await assert.rejects(boot(), /expected 3/);
    await q('UPDATE haraj.wallet_entries w SET _record = k._record FROM haraj.keep_entries k WHERE k.id = w.id');
    await q('DROP TABLE haraj.keep_entries');

    // معرّف مكرر لا يحفظه الجدول كاملاً: يبقى الصف هو المرجع.
    store.paymentReviews.push({ ...store.paymentReviews[0] });
    storage.scheduleSave(store);
    await storage.flush();
    assert.equal((await raw()).paymentReviews.length, 3);
    store.paymentReviews.pop();
    await database.syncNow();

    await database.setSource(false);
    saved = await raw();
    assert.ok(!saved._tables);
    assert.deepEqual(plain(saved.grants), want().grants);
  });
});
