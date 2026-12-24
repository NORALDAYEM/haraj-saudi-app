'use strict';
const test = require('node:test');
const assert = require('node:assert');
const { call, raw, loginUser, owner, makeAdmin, store, monitor, adminRelease, control, aged } = require('./helpers').start('monitor');
const words = require('../word_filter');
const { redact } = require('../monitor');

const set = async (changes) => {
  const t = await owner();
  const rev = (await call('GET', '/api/admin/control', undefined, t)).data.rev;
  return call('PUT', '/api/admin/control', { baseRev: rev, changes }, t);
};
const from = (ip) => ({ 'x-forwarded-for': ip });

test('فلتر الكلمات يكشف التحايل ولا يمنع الكلام العادي', () => {
  const list = 'غبي، يا كلب\nspam';
  for (const s of ['غبي', 'أنت غَبِيّ', 'غـبـي', 'غ.ب.ي', 'غبييييي', 'والغبي', 'يا كلب!', 'يا   كلـب', 'SPAM']) assert.ok(words.scan(list, s).hits.length, s);
  for (const s of ['غبيات القمر', 'كلب حراسة للبيع', 'يا كلبشة', 'spammer', 'غاب يومين', '']) assert.equal(words.scan(list, s).hits.length, 0, s);
  assert.equal(words.scan(list, 'هذا غبي جدا').masked, 'هذا *** جدا');
  assert.ok(words.listError('ا'));
  assert.ok(words.listError(Array.from({ length: 501 }, (_, i) => `كلمة${i}`).join(',')));
  assert.equal(words.listError(list), undefined);
  assert.equal(words.scan('', 'أي نص').hits.length, 0);
  const at = Date.now();
  words.scan('ككككككككككككككب، aaaaaaaaaaaab، (((', 'ك'.repeat(5000) + 'a'.repeat(5000));
  assert.ok(Date.now() - at < 1000);
});

test('الكلمة المحظورة: رفض وإخفاء وتسجيل، ثم تقييد تلقائي', async () => {
  const a = await loginUser('+966500007001', 'كاتب');
  const b = await loginUser('+966500007002', 'مستلم');
  await call('POST', `/api/users/${b.userId}/follow`, {}, a.token);
  const say = (text) => call('POST', '/api/chats/direct', { userId: b.userId, text }, a.token);
  assert.equal((await set({ 'words.list': 'كلمةسيئة', 'words.chat': 'block' })).status, 200);
  const no = await say('أنت كلمة سيئة وكلمةسيئة');
  assert.equal(no.status, 400);
  assert.equal(no.data.code, 'WORD_BLOCKED');
  assert.ok((await say('مرحباً')).status < 300);

  await set({ 'words.chat': 'mask', 'words.strikes': 3, 'words.strikeDays': 2 });
  assert.ok((await say('هذه كلمةسيئة هنا')).status < 300);
  assert.match(JSON.stringify(store.chats), /هذه \*+ هنا/);
  await set({ 'words.chat': 'flag' });
  assert.ok((await say('كلمةسيئة')).status < 300);
  assert.equal((await say('بعد المخالفة الثالثة')).status, 403);
  assert.deepEqual(store.users[a.userId].restriction.ids, ['chat', 'comment']);

  const t = await makeAdmin('abuse1', ['monitor.abuse']);
  const list = (await call('GET', '/api/admin/monitor/abuse', undefined, t)).data;
  assert.equal(list.open, 3);
  assert.equal(list.items[0].userName, 'كاتب');
  assert.deepEqual(list.items[0].words, ['كلمةسيئة']);
  assert.equal((await call('POST', `/api/admin/monitor/abuse/${list.items[0].id}/close`, {}, t)).status, 200);
  assert.equal((await call('GET', '/api/admin/monitor/abuse', undefined, t)).data.open, 2);
  assert.equal((await call('POST', '/api/admin/monitor/abuse/none/close', {}, t)).status, 404);
  // من ملف كاتبه من دولة أخرى لا يراه المشرف المحصور.
  const eg = await makeAdmin('abuse2', ['monitor.abuse'], { limits: { countries: ['EG'] } });
  assert.equal((await call('GET', '/api/admin/monitor/abuse', undefined, eg)).data.total, 0);
  assert.equal((await call('POST', `/api/admin/monitor/abuse/${list.items[1].id}/close`, {}, eg)).status, 403);
  await set({ 'words.chat': 'off', 'words.strikes': 0 });
});

test('محاولات الاختراق تُجمّع وتُعرض دون أسرار، والمالك يحظر الشبكة', async () => {
  const bad = '203.0.113.9';
  for (let i = 0; i < 3; i++) await raw('/wp-login.php?token=SECRETVALUE', { headers: from(bad) });
  await call('POST', '/api/admin/login', { username: 'MyPassw0rdTyped', password: 'wrongpass' }, undefined, from(bad));
  await call('GET', '/api/admin/users', undefined, undefined, from(bad));
  await new Promise((r) => setTimeout(r, 50));
  const t = await owner();
  const d = (await call('GET', '/api/admin/monitor/security', undefined, t)).data;
  const probe = d.events.find((e) => e.kind === 'probe');
  assert.equal(probe.count, 3);
  assert.equal(probe.ip, bad);
  assert.equal(probe.level, 'medium');
  assert.equal(d.events.find((e) => e.kind === 'adminLogin').who, 'اسم غير مسجل');
  assert.ok(!/SECRETVALUE|MyPassw0rd|wrongpass/i.test(JSON.stringify(store.monitor)));

  const blocker = await makeAdmin('blocker1', ['monitor.block']);
  const only = (await call('GET', '/api/admin/monitor/security', undefined, blocker)).data;
  assert.equal(only.events.length, 0);
  assert.equal((await call('POST', '/api/admin/monitor/blocks', { ip: bad, hours: 1 }, aged(blocker))).data.code, 'REAUTH_REQUIRED');
  assert.equal((await call('POST', '/api/admin/monitor/blocks', { ip: 'abc', hours: 1 }, blocker)).status, 400);
  assert.equal((await call('POST', '/api/admin/monitor/blocks', { ip: bad, hours: 1 }, blocker, from(bad))).status, 409);
  assert.equal((await call('POST', '/api/admin/monitor/blocks', { ip: bad, hours: 1, reason: 'فحص' }, blocker)).status, 200);
  assert.equal((await call('GET', '/api/config', undefined, undefined, from(bad))).data.code, 'NETWORK_BLOCKED');
  assert.equal((await raw('/health', { headers: from(bad) })).status, 200);
  assert.equal((await call('GET', '/api/admin/overview', undefined, t, from(bad))).status, 200, 'المالك لا يُقفل عليه');
  process.env.ADMIN_SECURITY_OFF = 'true';
  assert.equal((await call('GET', '/api/config', undefined, undefined, from(bad))).status, 200);
  delete process.env.ADMIN_SECURITY_OFF;
  assert.equal((await call('DELETE', `/api/admin/monitor/blocks/${bad}`, undefined, blocker)).status, 200);
  assert.equal((await call('GET', '/api/config', undefined, undefined, from(bad))).status, 200);
});

test('شبكة عليها مستخدمون تُطلب لها موافقة، ولا تُحظر تلقائياً', async () => {
  await set({ 'monitor.autoBlock': true, 'monitor.autoBlockCount': 5 });
  const shared = '203.0.113.50';
  for (const p of ['+966500007011', '+966500007012', '+966500007013']) {
    const u = await loginUser(p);
    assert.equal((await call('GET', '/api/me/blocks', undefined, u.token, from(shared))).status, 200);
  }
  const scan = async (ip) => { for (let i = 0; i < 6; i++) await raw('/.env', { headers: from(ip) }); };
  await scan(shared);
  await scan('203.0.113.51');
  await new Promise((r) => setTimeout(r, 50));
  assert.equal(monitor.blockOf(shared), null);
  assert.equal(monitor.blockOf('203.0.113.51').by, 'تلقائي');
  const t = await owner();
  const ask = await call('POST', '/api/admin/monitor/blocks', { ip: shared, hours: 1 }, t);
  assert.equal(ask.data.code, 'SHARED_NETWORK');
  assert.equal(ask.data.users, 3);
  assert.equal((await call('POST', '/api/admin/monitor/blocks', { ip: shared, hours: 1, confirm: true }, t)).status, 200);
  await call('DELETE', `/api/admin/monitor/blocks/${shared}`, undefined, t);
  await set({ 'monitor.autoBlock': false });
});

test('الأداء والأخطاء والنسخ المؤقتة بصلاحياتها', async () => {
  const t = await makeAdmin('perf1', ['monitor.performance']);
  const p = (await call('GET', '/api/admin/monitor/performance', undefined, t)).data;
  assert.ok(p.requests.total > 0);
  assert.ok(p.routes.some((r) => r.route.includes('/api/config')));
  assert.ok(p.saves.count > 0 && p.saves.bytes > 0);
  assert.equal(p.services.length, 6);
  assert.deepEqual(p.caches, []);
  assert.equal((await call('POST', '/api/admin/monitor/cache/release/refresh', {}, t)).status, 403);
  const c = await makeAdmin('cache1', ['monitor.cache']);
  const only = (await call('GET', '/api/admin/monitor/performance', undefined, c)).data;
  assert.equal(only.caches.length, 3);
  assert.equal(only.routes, undefined);
  assert.equal((await call('POST', '/api/admin/monitor/cache/none/refresh', {}, c)).status, 404);

  const id = 'install-0123456789abcdef';
  const body = { installId: id, build: 170, openMs: 1800, apiMs: 240, errors: [{ message: 'Null check at user@mail.com 0500007001 token eyJhbGciOiJIUzI1NiJ9abcdefgh', where: 'home' }] };
  assert.equal((await call('POST', '/api/telemetry/health', body)).status, 200);
  assert.equal((await call('POST', '/api/telemetry/health', { installId: 'x' })).status, 400);
  assert.equal((await raw('/api/telemetry/health', { method: 'POST' })).status, 401);
  const e = await makeAdmin('err1', ['monitor.errors']);
  const list = (await call('GET', '/api/admin/monitor/errors', undefined, e)).data;
  const mine = list.errors.find((x) => x.source === 'app');
  assert.equal(mine.build, 170);
  assert.ok(!/mail\.com|0500007001|eyJ/.test(mine.message), mine.message);
  assert.equal((await call('GET', '/api/admin/monitor/performance', undefined, t)).data.app.open, 1800);
  assert.equal((await call('DELETE', `/api/admin/monitor/errors/${mine.id}`, undefined, e)).status, 200);
  assert.equal((await call('GET', '/api/admin/monitor/errors', undefined, t)).status, 403);
  for (const p2 of ['security', 'abuse', 'performance', 'errors']) assert.equal((await call('GET', `/api/admin/monitor/${p2}`)).status, 401);
  assert.equal(redact('postgres://u:p@host/db failed'), '[رابط] failed');
});

test('تحديث تطبيق الإدارة: الرابط والإلزام واستثناء المالك', async () => {
  adminRelease.net.fetch = async () => ({ ok: true, json: async () => ({ build: 170, apkSize: 66000000, builtAt: '2026-12-24T00:00:00Z' }) });
  await adminRelease.refresh();
  const pub = (await call('GET', '/api/public/admin-app')).data.update;
  assert.deepEqual([pub.mode, pub.latest, pub.min], ['optional', 170, 0]);
  assert.match(pub.url, /\/download\/admin$/);
  const dl = await raw('/download/admin', { redirect: 'manual' });
  assert.equal(dl.status, 302);
  assert.match(dl.headers.get('location'), /releases\/download\/admin-app\/haraj-admin\.apk$/);

  const t = await makeAdmin('upd1', ['adminApp.updates']);
  const boss = await owner();
  assert.equal((await set({ 'adminApp.updateMode': 'required' })).status, 200);
  const old = await call('GET', '/api/admin/admin-release', undefined, t, { 'x-admin-build': '169' });
  assert.equal(old.status, 426);
  assert.equal(old.data.code, 'ADMIN_UPDATE_REQUIRED');
  assert.equal((await call('GET', '/api/admin/admin-release', undefined, t)).status, 426, 'نسخة لا ترسل رقمها');
  assert.equal((await call('GET', '/api/admin/admin-release', undefined, t, { 'x-admin-build': '170' })).status, 200);
  assert.equal((await call('GET', '/api/admin/overview', undefined, boss)).status, 200, 'المالك مستثنى');
  await set({ 'adminApp.updateMode': 'off', 'adminApp.installLink': false });
  assert.equal((await raw('/download/admin', { redirect: 'manual' })).status, 403);
  assert.equal((await call('GET', '/api/public/admin-app')).data.update.url, '');
  await set({ 'adminApp.updateMode': 'optional', 'adminApp.installLink': true });
  assert.equal(control.get('adminApp.minBuild'), 0);
});
