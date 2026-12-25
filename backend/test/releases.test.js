const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-releases-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'releases-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
for (const k of ['DATABASE_URL', 'TWILIO_ACCOUNT_SID', 'TEXTBEE_API_KEY', 'GITHUB_TOKEN', 'PUBLIC_BASE_URL']) delete process.env[k];

const { app, releases, githubFiles, adminRelease, store } = require('../server');
let server;
let base;
let owner;
const HOUR = 3600000;
const apk = (n) => `https://github.com/NORALDAYEM/haraj-saudi-app/releases/download/v1.0.0-demo.${n}/app-release.apk`;
const rel = (n, hoursAgo) => ({ tag_name: `v1.0.0-demo.${n}`, published_at: new Date(Date.now() - hoursAgo * HOUR).toISOString(), assets: [{ name: 'app-release.apk', size: 1000, browser_download_url: apk(n) }] });
let published = [];
let calls = 0;

releases.net.fetch = async () => {
  calls += 1;
  return { ok: true, status: 200, json: async () => published };
};
const req = async (method, p, body, token, headers = {}) => {
  const res = await fetch(base + p, {
    method,
    redirect: 'manual',
    headers: { 'Content-Type': 'application/json', 'x-app-key': 'app-key', ...(token ? { Authorization: `Bearer ${token}` } : {}), ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  let data = text;
  try { data = JSON.parse(text); } catch (_) { /* صفحة ويب */ }
  return { status: res.status, data, headers: res.headers };
};
const set = (values, token = owner) => {
  Object.assign((store.control.values = store.control.values || {}), values);
  return token;
};
const config = async () => (await req('GET', '/api/config')).data.appConfig;
const ANDROID = { 'user-agent': 'Mozilla/5.0 (Linux; Android 14; SM-S918B) Chrome/126 Mobile' };
const IPHONE = { 'user-agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)' };

before(async () => {
  await new Promise((r) => { server = app.listen(0, r); });
  base = `http://127.0.0.1:${server.address().port}`;
  owner = (await req('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data.token;
});
after(() => {
  server.close();
  fs.rmSync(tmpDir, { recursive: true, force: true });
});

test('download link gives the newest file directly, never a GitHub page', async () => {
  const none = await req('GET', '/download', undefined, undefined, ANDROID);
  assert.equal(none.status, 503);
  assert.doesNotMatch(none.data, /github/i);
  published = [rel(150, 50), rel(152, 1), rel(151, 30), { tag_name: 'admin-app', assets: [] }];
  const r = await req('GET', '/download', undefined, undefined, ANDROID);
  assert.equal(r.status, 302);
  assert.equal(r.headers.get('location'), apk(152));
  const before = calls;
  await req('GET', '/download', undefined, undefined, ANDROID);
  assert.equal(calls, before, 'cached between downloads');
  // الآيفون لا يفتح ملف أندرويد.
  const ios = await req('GET', '/download', undefined, undefined, IPHONE);
  assert.equal(ios.status, 200);
  assert.match(ios.data, /نسخة الآيفون قريباً/);
  set({ 'share.androidUrl': 'https://play.google.com/store/apps/details?id=x' });
  assert.equal((await req('GET', '/download', undefined, undefined, ANDROID)).headers.get('location'), 'https://play.google.com/store/apps/details?id=x');
  set({ 'share.androidUrl': '' });
});

test('installed apps get the direct link even with auto update off', async () => {
  const c = await config();
  assert.equal(c.latestBuild, 0);
  assert.equal(c.updateUrl, `${base}/download`);
  assert.equal(store.appConfig.updateUrl, '', 'the stored setting is untouched');
});

test('auto update: waits, offers, then becomes required after the grace period, with one push per release', async () => {
  const inbox = () => store.notifications.filter((n) => n.kind === 'update');
  set({ 'update.auto': true, 'update.delayMin': 120, 'update.mode': 'optional' });
  let c = await config();
  assert.deepEqual([c.latestBuild, c.minBuild], [151, 0], '152 is younger than the wait');
  assert.equal(inbox().length, 1);
  assert.equal(inbox()[0].ref, '151');
  set({ 'update.delayMin': 0 });
  c = await config();
  assert.deepEqual([c.latestBuild, c.minBuild], [152, 0]);
  await config();
  assert.equal(inbox().length, 2);
  set({ 'update.mode': 'grace', 'update.graceHours': 40 });
  assert.equal((await config()).minBuild, 150);
  set({ 'update.graceHours': 24 });
  assert.equal((await config()).minBuild, 151);
  set({ 'update.mode': 'required' });
  c = await config();
  assert.deepEqual([c.latestBuild, c.minBuild], [152, 152]);
  // رقم أعلى كتبته الإدارة لا يُخفض.
  store.appConfig.minBuild = 160;
  assert.deepEqual([(await config()).minBuild, (await config()).latestBuild], [160, 160]);
  store.appConfig.minBuild = 0;
  const v = (await req('GET', '/api/admin/versions', undefined, owner)).data;
  assert.equal(v.auto.enabled, true);
  assert.equal(v.config.latestBuild, 152);
  assert.equal(v.releases.length, 3);
  set({ 'update.auto': false });
  assert.equal((await config()).latestBuild, 0);
});

test('update settings need the versions permission', async () => {
  const w = (token) => req('PUT', '/api/admin/control', { changes: { 'update.auto': true } }, token);
  assert.equal((await w()).status, 401);
  await req('POST', '/api/admin/admins', { username: 'editor1', password: 'Ed1tor!pass', name: 'محرر', role: 'support' }, owner);
  const t = (await req('POST', '/api/admin/login', { username: 'editor1', password: 'Ed1tor!pass' })).data.token;
  assert.ok(t);
  assert.equal((await w(t)).status, 403);
  assert.equal((await config()).latestBuild, 0);
});

test('share pages: editable invitation, one automatic download per phone, missing items say so', async () => {
  store.users.uX = { userId: 'uX', name: 'سالم <b>', publicId: '777' };
  store.listings.LX = { id: 'LX', userId: 'uX', title: 'كامري 2022', priceSar: 85000, gov: 'الرياض', region: 'منطقة الرياض', status: 'active', imageUrl: 'https://c.x/1.jpg' };
  set({ 'share.pageTitle': 'حمّل <تطبيقنا>', 'share.pageButton': 'نزّل الآن' });
  const a = await req('GET', '/l/LX', undefined, undefined, ANDROID);
  assert.equal(a.status, 200);
  assert.match(a.data, /كامري 2022/);
  assert.match(a.data, /85,000 ر\.س/);
  assert.match(a.data, /حمّل &lt;تطبيقنا&gt;/);
  assert.match(a.data, /href="\/download">نزّل الآن/);
  assert.match(a.data, /http-equiv="refresh" content="2;url=\/download"/);
  assert.doesNotMatch(a.data, /github/i);
  const cookie = a.headers.get('set-cookie').split(';')[0];
  assert.doesNotMatch((await req('GET', '/l/LX', undefined, undefined, { ...ANDROID, cookie })).data, /http-equiv="refresh"/);
  assert.doesNotMatch((await req('GET', '/u/uX', undefined, undefined, { 'user-agent': 'WhatsApp/2.24 A' })).data, /http-equiv="refresh"/);
  const u = await req('GET', '/u/uX', undefined, undefined, IPHONE);
  assert.match(u.data, /سالم &lt;b&gt;/);
  assert.match(u.data, /جوالات أندرويد/);
  for (const p of ['/l/none', '/u/none', '/u/toString']) assert.ok([400, 404].includes((await req('GET', p, undefined, undefined, ANDROID)).status), p);
  set({ 'share.autoDownload': false });
  assert.doesNotMatch((await req('GET', '/l/LX', undefined, undefined, ANDROID)).data, /http-equiv="refresh"/);
});

test('GitHub API limit: the public releases page gives the same list, and a release without its file is skipped', async () => {
  const saved = releases.net.fetch;
  const list = store.releases.list;
  const section = (n) => `<section id="r"><a href="/NORALDAYEM/haraj-saudi-app/releases/tag/v1.0.0-demo.${n}">x</a><relative-time datetime="2026-12-0${n - 200}T10:00:00Z">`;
  store.releases.list = [];
  let page = 200;
  releases.net.fetch = async (url, opts = {}) => {
    if (url.startsWith('https://api.github.com/')) return { ok: false, status: 403 };
    if (opts.method === 'HEAD') return { status: url === apk(203) ? 404 : 302 };
    return { ok: page === 200, status: page, text: async () => `<section>${section(203)}${section(202)}${section(201)}` };
  };
  try {
    page = 500;
    await assert.rejects(releases.refresh(), /403.*500/);
    assert.equal(releases.list().length, 0);
    page = 200;
    await releases.refresh();
    assert.deepEqual(releases.list().map((r) => [r.build, r.publishedAt]), [[202, '2026-12-02T10:00:00Z'], [201, '2026-12-01T10:00:00Z']]);
    set({ 'share.androidUrl': '' });
    assert.equal((await req('GET', '/download', undefined, undefined, ANDROID)).headers.get('location'), apk(202));
  } finally {
    releases.net.fetch = saved;
    store.releases.list = list;
  }
});

test('private repository: files come through the server key, which never leaves it, and no GitHub page is shown', async () => {
  const saved = [releases.net.fetch, adminRelease.net.fetch];
  const list = store.releases.list;
  store.releases.list = [150, 152].reverse().map((n) => ({ build: n, tag: `v1.0.0-demo.${n}`, apkUrl: apk(n), size: 1, publishedAt: '2026-12-01T10:00:00Z' }));
  process.env.GITHUB_TOKEN = `github_pat_${'x'.repeat(30)}`;
  const seen = [];
  let allowed = true;
  let to = 'https://release-assets.githubusercontent.com/file?sig=1';
  githubFiles.net.fetch = async (url, opts) => {
    seen.push([url, opts]);
    assert.match(url, /^https:\/\/api\.github\.com\/repos\/NORALDAYEM\/haraj-saudi-app\/releases\//);
    if (!allowed) return new Response('{}', { status: 404 });
    if (url.includes('/tags/')) return new Response(JSON.stringify({ assets: [{ id: url.includes('admin-app') ? 9 : 7, name: url.includes('admin-app') ? 'haraj-admin.apk' : 'app-release.apk' }] }));
    return new Response(null, { status: 302, headers: { location: to } });
  };
  const where = async (p) => {
    const r = await req('GET', p, undefined, undefined, ANDROID);
    return [r.status, r.headers.get('location')];
  };
  try {
    assert.deepEqual(await where('/download'), [302, to]);
    assert.match(seen[0][0], /tags\/v1\.0\.0-demo\.152$/);
    assert.equal(seen[1][1].redirect, 'manual');
    await where('/download');
    assert.equal(seen.length, 2, 'one link serves the crowd');
    assert.deepEqual(await where('/download/build/150'), [302, to]);
    assert.deepEqual(await where('/download/admin'), [302, to]);
    for (const p of ['/download/build/999', '/download/build/toString']) assert.ok([400, 404].includes((await where(p))[0]), p);
    assert.equal((await req('GET', '/health')).data.releaseFiles, 'token');
    const v = (await req('GET', '/api/admin/versions', undefined, owner)).data;
    assert.deepEqual([v.latestRelease.apkUrl, v.releases[1].apkUrl], [`${base}/download/build/152`, `${base}/download/build/150`]);
    assert.doesNotMatch(JSON.stringify([v, (await req('GET', '/health')).data]), /github_pat_/);
    // تحويل إلى خارج GitHub مرفوض.
    githubFiles.reset();
    to = 'https://evil.example/file';
    assert.deepEqual(await where('/download'), [302, apk(152)]);
    // مفتاح بلا صلاحية: الرابط العام، وتظهر الحالة.
    allowed = false;
    assert.deepEqual(await where('/download'), [302, apk(152)]);
    assert.equal((await req('GET', '/health')).data.releaseFiles, 'public');
  } finally {
    delete process.env.GITHUB_TOKEN;
    githubFiles.reset();
    [releases.net.fetch, adminRelease.net.fetch] = saved;
    store.releases.list = list;
  }
});
