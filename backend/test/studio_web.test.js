const { test } = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('crypto');
const fs = require('fs');
const http = require('http');
const path = require('path');
const zlib = require('zlib');

const T = require('./helpers').start('studio-web');
const { call, raw, loginUser, owner, makeAdmin, store, adminWeb } = T;
const { ICONS, LIBRARY } = require('../app_icons');
const { untar } = require('../admin_web');

test('every icon has an image and the app knows the same icons', async () => {
  const dart = fs.readFileSync(path.join(__dirname, '../../lib/core/app_icons.dart'), 'utf8');
  const keys = new Set([...dart.matchAll(/^ {4}Icons\.\w+: '(\w+)'/gm)].map((m) => m[1]));
  for (const { key, glyph } of ICONS) {
    assert.ok(fs.existsSync(path.join(__dirname, `../app_icons/classic/${glyph}.webp`)), key);
    assert.ok(fs.existsSync(path.join(__dirname, `../app_icons/${key}.webp`)), key);
    assert.ok(keys.delete(key), `${key} غير مستخدم في التطبيق`);
  }
  assert.deepEqual([...keys], []);
  const res = await raw(`/app-icons/classic/${ICONS[0].glyph}.webp`);
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('content-type'), 'image/webp');
});

test('ready design library: every image exists, search works, choosing copies it to storage once', async () => {
  const dir = path.join(__dirname, '../design_library/images');
  assert.deepEqual(new Set(fs.readdirSync(dir)), new Set([...LIBRARY.keys()].map((id) => `${id}.webp`)));
  const o = await owner();
  const list = async (q) => (await call('GET', `/api/admin/design-library?${new URLSearchParams(q)}`, undefined, o)).data;
  const all = await list({});
  assert.equal(all.total, LIBRARY.size);
  assert.equal(all.groups.reduce((s, g) => s + g.count, 0), LIBRARY.size);
  assert.notEqual((await list({ offset: 120 })).items[0].id, all.items[0].id);
  // البحث لا يتأثر بالهمزة والتاء المربوطة.
  const cars = await list({ q: 'سياره' });
  assert.ok(cars.total > 5 && cars.items.every((x) => x.id));
  assert.ok((await list({ q: 'سيارة', group: 'sym_white' })).items.every((x) => x.group === 'sym_white'));
  assert.equal((await list({ q: 'لا يوجد شيء كهذا' })).total, 0);
  const pic = await raw(all.items[0].path);
  assert.equal(pic.headers.get('content-type'), 'image/webp');

  const use = (id, token = o) => call('POST', `/api/admin/design-library/${encodeURIComponent(id)}/use`, {}, token);
  const before = Object.keys(store.mediaLibrary).length;
  const first = await use(all.items[0].id);
  assert.equal(first.status, 200);
  assert.equal((await use(all.items[0].id)).data.url, first.data.url);
  assert.equal(Object.keys(store.mediaLibrary).length, before + 1);
  assert.equal((await raw(`/api/media/${first.data.item.id}`)).headers.get('content-type'), 'image/webp');
  assert.ok([400, 404].includes((await use('__proto__')).status));
  assert.ok([400, 404].includes((await use('../../server')).status));
  assert.equal((await call('GET', '/api/admin/design-library')).status, 401);
  const viewer = await makeAdmin('libviewer', ['storage.view']);
  assert.equal((await call('GET', '/api/admin/design-library', undefined, viewer)).status, 200);
  assert.equal((await use(all.items[1].id, viewer)).status, 403);
  assert.equal((await call('GET', '/api/admin/design-library', undefined, await makeAdmin('nolib', ['listings.view']))).status, 403);
});

test('an icon can be replaced from storage only', async () => {
  const o = await owner();
  const { url } = (await call('POST', `/api/admin/design-library/${[...LIBRARY.keys()][2]}/use`, {}, o)).data;
  const put = (body, token = o) => call('PUT', '/api/admin/appearance', body, token);
  assert.equal((await put({ appIcons: { nav: { nav_home: url, unknown: url } } })).status, 200);
  assert.deepEqual(store.appearance.appIcons.nav, { nav_home: url });
  assert.deepEqual((await call('GET', '/api/config')).data.appearance.appIcons.nav, { nav_home: url });
  // رابط خارجي مرفوض، ومن لا يملك المظهر مرفوض.
  assert.equal((await put({ appIcons: { nav: { nav_home: 'https://evil.test/x.png' } } })).status, 400);
  const other = await makeAdmin('noicons', ['listings.view']);
  assert.equal((await put({ appIcons: { nav: {} } }, other)).status, 403);
  assert.equal((await put({ listingCardStyle: 'huge' })).status, 400);
  assert.equal((await put({ listingCardStyle: 'large' })).status, 200);
});

test('preview needs a design permission and returns only published listings', async () => {
  assert.equal((await call('GET', '/api/admin/preview')).status, 401);
  assert.equal((await call('GET', '/api/admin/preview', undefined, await makeAdmin('nopreview', ['listings.view']))).status, 403);
  const u = await loginUser('+966558220001', 'بائع');
  const base = { userId: u.userId, sellerName: 'بائع', title: 'سيارة', description: '', categoryId: 'cars', priceSar: 5, images: [], bumpedAt: new Date().toISOString(), createdAt: new Date().toISOString(), expiresAt: new Date(Date.now() + 1e8).toISOString() };
  store.listings.live1 = { ...base, id: 'live1', status: 'active' };
  store.listings.hid1 = { ...base, id: 'hid1', status: 'hidden' };
  const r = await call('GET', '/api/admin/preview', undefined, await makeAdmin('designer', ['appearance.edit']));
  assert.equal(r.status, 200);
  assert.deepEqual(r.data.listings.map((l) => l.id), ['live1']);
  assert.ok(r.data.appearance && r.data.control && r.data.themes);
  assert.ok(!JSON.stringify(r.data).includes('558220001'));
});

const entry = (name, body, type = '0') => {
  const h = Buffer.alloc(512);
  h.write(name, 0);
  h.write(body.length.toString(8).padStart(11, '0'), 124);
  h.write(type, 156);
  return Buffer.concat([h, body, Buffer.alloc((512 - (body.length % 512)) % 512)]);
};
const release = (files) => {
  const gz = zlib.gzipSync(Buffer.concat([...files.map(([n, b, t]) => entry(n, Buffer.from(b), t)), Buffer.alloc(1024)]));
  return { gz, sha: crypto.createHash('sha256').update(gz).digest('hex') };
};

test('admin web is served from the verified release', async () => {
  let served = release([['./index.html', '<html>v1</html>'], ['./main.dart.js', 'a'.repeat(5000)]]);
  let sha = 'f'.repeat(64);
  adminWeb.net.fetch = async (url) => {
    assert.match(url, /^https:\/\/github\.com\/NORALDAYEM\/haraj-saudi-app\/releases\/download\/admin-app\//);
    return new Response(url.endsWith('.json') ? JSON.stringify({ sha256: sha }) : served.gz);
  };
  // بصمة لا تطابق: لا يُعرض شيء.
  const bad = await raw('/admin/');
  assert.equal(bad.status, 503);
  assert.match(await bad.text(), /غير متاحة الآن/);
  sha = served.sha;
  adminWeb.reset();
  const ok = await raw('/admin/');
  assert.equal(ok.status, 200);
  assert.equal(await ok.text(), '<html>v1</html>');
  assert.match(ok.headers.get('content-security-policy'), /frame-ancestors 'none'/);
  assert.equal((await raw('/admin', { redirect: 'manual' })).headers.get('location'), '/admin/');
  const js = await raw('/admin/main.dart.js');
  assert.equal(js.headers.get('content-encoding'), 'gzip');
  assert.equal((await js.text()).length, 5000);
  // http مباشرة: fetch في Node يضيف no-cache مع If-None-Match بخلاف المتصفح.
  const status = await new Promise((done) => http.get(js.url, { headers: { 'accept-encoding': 'gzip', 'if-none-match': js.headers.get('etag') } }, (r) => { r.resume(); done(r.statusCode); }));
  assert.equal(status, 304);
  for (const p of ['/admin/nope.js', '/admin/..%2f..%2fetc%2fpasswd']) assert.equal((await raw(p)).status, 404, p);
});

test('unsafe archives are refused', () => {
  assert.throws(() => untar(entry('../x', Buffer.from('1'))));
  assert.throws(() => untar(entry('/etc/x', Buffer.from('1'))));
  assert.throws(() => untar(entry('x', Buffer.alloc(0), '2')));
});

test('small interface icons: every icon the user app draws can be replaced', () => {
  const fs = require('fs');
  const path = require('path');
  const { GLYPHS } = require('../app_icons');
  assert.equal(new Set(GLYPHS.map((x) => x.key)).size, GLYPHS.length);
  assert.equal(new Set(GLYPHS.map((x) => x.label)).size, GLYPHS.length);
  for (const x of GLYPHS) assert.ok(fs.existsSync(path.join(__dirname, '..', 'app_icons', 'glyphs', `${x.glyph}.webp`)), x.label);
});
