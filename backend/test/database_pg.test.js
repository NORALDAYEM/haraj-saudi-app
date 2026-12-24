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
    store, storage, wallet, events: { on() {} }, saveStore: (s) => storage.scheduleSave(s), control: { get: (k) => settings[k], screenItems: () => [] },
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

  await t.test('المفاتيح الفريدة: تفرضها القاعدة، والمكرر يظهر في الفحص، والمحذوف لا يحجز رقمه', async () => {
    await assert.rejects(q("INSERT INTO haraj.users (id, phone) VALUES ('dup', '+966500000001')"), /unique/);
    store.users['u-7'] = { userId: 'u-7', name: 'مكرر', phone: '+966500000001', createdAt: at };
    await database.syncNow();
    assert.equal(database.state.error, '');
    const found = (await database.check()).issues.filter((i) => i.kind === 'unique');
    assert.deepEqual(found.map((i) => [i.table, i.id, i.column]), [['users', 'u-7', 'phone']]);
    assert.ok(!JSON.stringify(found).includes('+966500000001'));
    // حُذف الأول فانتقل الرقم للثاني، ثم تبادل مستخدمان رقميهما في مطابقة واحدة.
    const first = store.users['u-1'];
    delete store.users['u-1'];
    await database.syncNow();
    assert.equal(database.state.error, '');
    assert.equal((await q("SELECT phone FROM haraj.users WHERE id = 'u-7'"))[0].phone, '+966500000001');
    store.users = { 'u-1': first, 'u-7': { ...store.users['u-7'], phone: '+966500000002' } };
    await database.syncNow();
    [first.phone, store.users['u-7'].phone] = [store.users['u-7'].phone, first.phone];
    await database.syncNow();
    assert.equal(database.state.error, '');
    assert.equal((await q("SELECT phone FROM haraj.users WHERE id = 'u-7'"))[0].phone, '+966500000001');
    // ترقية من قاعدة قديمة بلا هذا القيد وفيها تكرار.
    await q('ALTER TABLE haraj.users DROP CONSTRAINT uq_users_phone');
    await q("INSERT INTO haraj.users (id, phone, _removed) VALUES ('old', '+966500000001', true)");
    await database.resync();
    assert.equal(database.state.error, '');
    assert.equal((await q("SELECT count(*)::int AS n FROM pg_constraint WHERE conname = 'uq_users_phone'"))[0].n, 1);
  });

  await t.test('الأقسام والتصنيفات مربوطة بسجلاتها لا بأسمائها', async () => {
    store.jobs = { J9: { id: 'J9', userId: 'u-1', title: 'بائع', category: 'sales', type: 'full', experience: 'none', createdAt: at } };
    wallet.add({ type: 'ADMIN_GRANT', userId: 'u-1', coins: 1, reason: 'هدية' });
    await database.syncNow();
    const [j] = await q("SELECT o.label FROM haraj.jobs j JOIN haraj.setting_options o ON o.id = j.category_id WHERE j.id = 'J9'");
    assert.equal(j.label, 'مبيعات وتسويق');
    assert.ok((await q('SELECT s.name FROM haraj.wallet_entries e JOIN haraj.app_sections s ON s.id = e.section'))[0].name);
    delete store.jobs;
  });

  await t.test('الترقيات تعمل مرة واحدة، والقاعدة ترفض تعديل حركة العملات وسجل العمليات', async () => {
    const tools = require('../db_tools');
    assert.equal(database.state.toolsError, '');
    assert.deepEqual((await q('SELECT id FROM haraj._migrations ORDER BY id')).map((r) => r.id), tools.MIGRATIONS.map((m) => m.id));
    const [e] = await q('SELECT id FROM haraj.wallet_entries WHERE _hash IS NOT NULL LIMIT 1');
    await assert.rejects(q('UPDATE haraj.wallet_entries SET change = change + 1 WHERE id = $1', [e.id]), /append only/);
    await assert.rejects(q('DELETE FROM haraj.wallet_entries WHERE id = $1', [e.id]), /append only/);
    await assert.rejects(q("UPDATE haraj.audit_log SET action = 'y'"), /append only/);
    // فرع الإعلان المحذوف يُفرَّغ من الحركة: ليس من أعمدتها المحمية.
    await q('UPDATE haraj.wallet_entries SET listing_id = NULL WHERE id = $1', [e.id]);
    let runs = 0;
    const list = [...tools.MIGRATIONS, { id: 99, label: 'جديدة', run: async () => { runs += 1; } }];
    assert.deepEqual(await storage.transaction((db) => tools.migrate(db, list)), [99]);
    assert.deepEqual(await storage.transaction((db) => tools.migrate(db, list)), []);
    assert.equal(runs, 1);
    await q('DELETE FROM haraj._migrations WHERE id = 99');
    const s = await tools.structure(storage.pool());
    assert.equal(s.guards, 2);
    assert.ok(s.indexes > 100 && s.unique >= 6 && s.links >= 160);
    assert.ok((await tools.optimize(storage.pool())).tables > 90);
    assert.ok((await q("SELECT 1 FROM pg_indexes WHERE indexname = 'it_users'")).length);
  });

  await t.test('التقرير من القاعدة ومن الذاكرة واحد', async () => {
    const tools = require('../db_tools');
    const old = { users: store.users, listings: store.listings };
    const cities = ['جدة', 'الرياض', null, 'أبها'];
    store.listings = Object.fromEntries(Array.from({ length: 40 }, (_, i) => [`R${i}`, { id: `R${i}`, userId: i % 3 ? 'u-1' : 'u-7', title: 'س', priceSar: i % 5 ? i * 10.5 : null, city: cities[i % 4], isAuction: i % 2 === 0, status: 'active', views: i, images: [], createdAt: new Date(Date.UTC(2026, 3, 28, 21) + i * 3600000 * 7).toISOString() }]));
    await database.syncNow();
    assert.equal(database.state.error, '');
    const def = database.defs().listings;
    const rows = [...database.snap().tables.get('listings').values()];
    const now = Date.UTC(2026, 4, 12);
    const specs = [
      {}, { group: 'city' }, { group: 'city', metric: 'sum', column: 'price' }, { group: 'user_id', metric: 'avg', column: 'views' }, { group: 'created_at' }, { group: 'created_at', bucket: 'month', metric: 'max', column: 'price' },
      { group: 'is_auction', metric: 'min', column: 'views' }, { metric: 'avg', column: 'price', days: 7 }, { group: 'city', filters: [{ column: 'views', op: 'gte', value: '10' }, { column: 'is_auction', op: 'eq', value: false }] },
      { filters: [{ column: 'city', op: 'ne', value: 'جدة' }] }, { filters: [{ column: 'city', op: 'empty' }] }, { filters: [{ column: 'created_at', op: 'lte', value: '2026-05-01T00:00:00Z' }] }, { group: 'views' },
    ];
    for (const spec of specs) {
      const { value, error } = tools.readReport(def, spec);
      assert.equal(error, undefined, JSON.stringify(spec));
      for (const limit of [3, 100]) assert.deepEqual(await tools.reportSql(storage.pool(), def, value, limit, now), tools.reportMemory(rows, def, value, limit, now), JSON.stringify(spec));
    }
    assert.equal((await tools.reportSql(storage.pool(), def, tools.readReport(def, {}).value, 5, now)).total, 40);
    Object.assign(store, old);
    await database.syncNow();
  });

  await t.test('جدول خاص: منع التكرار يُفرض في القاعدة ويُلغى منها', async () => {
    store.database.tables.x_u = { id: 'x_u', label: 'فريد', columns: [{ id: 'c1', label: 'الرقم', type: 'text', unique: true }, { id: 'c2', label: 'الحالة', type: 'choice', options: ['أ', 'ب'] }] };
    store.database.rows.x_u = { r1: { c1: '1', c2: 'أ' } };
    await database.syncNow();
    assert.equal(database.state.error, '');
    await assert.rejects(q("INSERT INTO haraj.x_u (id, c1) VALUES ('r9', '1')"), /unique/);
    delete store.database.tables.x_u.columns[0].unique;
    await database.syncNow();
    assert.equal((await q("SELECT count(*)::int AS n FROM pg_constraint WHERE conname = 'uq_x_u_c1'"))[0].n, 0);
    delete store.database.tables.x_u;
    delete store.database.rows.x_u;
    await database.syncNow();
  });

  await t.test('التشغيل من الجداول: كل الأقسام تُقرأ منها، ولا يضيع سجل عند خلل فيها', async () => {
    const raw = async () => (await q('SELECT data FROM public.app_store'))[0].data;
    const plain = (x) => JSON.parse(JSON.stringify(x));
    const save = async () => { storage.scheduleSave(store); await storage.flush(); };
    const boot = async () => {
      await storage.flush();
      await storage.close();
      return storage.init({ databaseUrl: url('main'), dataFilePath: path.join(dir, 'store.json') });
    };
    const same = async () => {
      const got = await boot();
      assert.ok(!('_tables' in got));
      assert.deepEqual(got, plain(store));
      // الجداول تحفظ الترتيب أيضاً، أما صف JSONB الواحد فيعيد ترتيب المفاتيح.
      if ((await raw())._tables) assert.deepEqual(Object.keys(got.users), Object.keys(store.users));
    };
    // قيود بلا معرّف، ومعرّفات مكررة وقيم فارغة، ومفتاح بحرف كبير، ودفعة بخانات لا عمود لها، وقسم لا جدول له.
    store.grants.unshift({ type: 'WELCOME', userId: 'u-1', coins: 5, recordedAt: at }, { type: 'CREDIT', userId: 'u-1', coins: 50, orderId: 'O-1', recordedAt: at });
    Object.assign(store, {
      orders: { 'O-1': { orderId: 'O-1', userId: 'u-1', coins: 50, packageId: 'p50' }, 'O-2': { orderId: 'O-2', userId: 'gone', coins: 9 } },
      capturedOrders: { 'O-1': { orderId: 'O-1', userId: 'u-1', raw: { fee: '1.2', list: [1, null] } } },
      admins: { Boss: { username: 'Boss', role: 'owner', passwordHash: 'not-a-real-hash' } },
      notifications: [{ id: 'n', title: 'أ' }, { id: 'n', title: 'ب' }, { title: 'بلا معرّف' }],
      bids: { L9: [{ userId: 'u-1', amount: 5 }] },
      follows: { 'u-1': ['u-2'] },
      brandNew: { a: 1, b: [2], c: null },
      brandList: ['x', 'x', null, { deep: { z: 1 } }],
      supportSeq: 7,
      integrations: { k: 'مشفر' },
    });

    await database.setSource(true);
    let saved = await raw();
    assert.deepEqual(Object.keys(saved).sort(), ['_tables', 'database', 'integrations', 'supportSeq']);
    await same();
    assert.equal((await database.check()).issues.filter((i) => i.kind === 'count').length, 0);
    // ما يُعرض في التصفح لا يحمل السجل الأصلي.
    const shown = await (await database.reader()).list(database.defs().admins, {});
    assert.ok(shown.rows.length && !JSON.stringify(shown).includes('not-a-real-hash') && !('_record' in shown.rows[0]));

    // الحفظ يكتب المتغير فقط، وإضافة في الأول أو الآخر لا تعيد كتابة البقية.
    const versions = async () => Object.fromEntries((await q("SELECT id, xmin::text AS v FROM haraj.wallet_entries WHERE _record ? 'grants'")).map((r) => [r.id, r.v]));
    // البيانات في الذاكرة هنا بترتيب خاناتها الأصلي لا كما قُرئت، فيستقر الحفظ أولاً.
    store.users['u-1'].city = 'جدة';
    await save();
    const before = await versions();
    const paid = wallet.spend('u-1', 10, 'شراء', 'PR-1', 'store');
    store.users['u-1'].name = 'اسم آخر';
    await save();
    const after = await versions();
    assert.deepEqual(Object.keys(after).filter((id) => after[id] !== before[id]), [paid.id]);
    await same();
    store.notifications.unshift({ id: 'new', title: 'أول' });
    store.users.aa = { userId: 'aa', name: 'جديد' };
    delete store.orders['O-2'];
    delete store.brandList;
    await save();
    await same();
    // المطابقة المجمّعة بعدها تملأ الأعمدة ولا تحذف سجلاً.
    await database.syncNow();
    assert.equal((await q("SELECT name FROM haraj.users WHERE id = 'aa'"))[0].name, 'جديد');
    await same();
    // السجل الدائم أيضاً: السجل الأصلي يُكتب أولاً، ثم تُملأ أعمدة صفه.
    const row = (await q('SELECT change, user_id FROM haraj.wallet_entries WHERE id = $1', [paid.id]))[0];
    assert.deepEqual([Number(row.change), row.user_id], [-10, 'u-1']);
    // مستخدم حُذف قبل الحفظ وبعد المطابقة، ثم عاد.
    const aa = store.users.aa;
    delete store.users.aa;
    await database.syncNow();
    await save();
    await same();
    store.users.aa = aa;
    await save();
    await database.syncNow();
    await same();

    // خلل في الجداول: يعود الصف كاملاً ولا يضيع القيد، ثم تعود الجداول مع الحفظ التالي.
    await q("ALTER TABLE haraj.comments ADD CONSTRAINT broken CHECK (id <> 'bad')");
    store.comments = { bad: { id: 'bad', text: 'x' } };
    wallet.spend('u-1', 1, 'مع الخلل', null, 'store');
    await save();
    saved = await raw();
    assert.ok(!saved._tables && saved.grants.length === store.grants.length);
    assert.ok(database.state.sourceError);
    await same();
    await q('ALTER TABLE haraj.comments DROP CONSTRAINT broken');
    await save();
    assert.ok((await raw())._tables);
    assert.equal(database.state.sourceError, '');
    await same();

    // استرداد نسخة أقدم: ما ليس فيها لا يعود من الجداول.
    store.grants = store.grants.slice(0, 3);
    store.auditLog = [{ id: 'old', at: '2020-01-01T00:00:00Z', action: 'x', by: 'boss' }];
    await save();
    await same();

    await save();
    // نقص في الجداول يُكشف ويوقف التشغيل.
    await q("UPDATE haraj.wallet_entries SET _record = NULL WHERE id = (SELECT id FROM haraj.wallet_entries WHERE _record IS NOT NULL LIMIT 1)");
    assert.ok((await database.check()).issues.some((i) => i.text.includes('grants')));
    await assert.rejects(boot(), /expected 3/);

    await database.setSource(false);
    saved = await raw();
    assert.ok(!saved._tables);
    assert.deepEqual(saved, plain(store));
    assert.equal((await q('SELECT count(*)::int AS n FROM haraj.users WHERE _record IS NOT NULL'))[0].n, 0);
    await same();
  });
});
