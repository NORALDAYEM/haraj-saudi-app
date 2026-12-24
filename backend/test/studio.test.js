const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-studio-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'studio-test-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
delete process.env.TWILIO_ACCOUNT_SID;
delete process.env.ADMIN_API_KEY;

const { app } = require('../server');
let server;
let base;

before(async () => {
  await new Promise((r) => {
    server = app.listen(0, r);
  });
  base = `http://127.0.0.1:${server.address().port}`;
});
after(() => {
  server.close();
  fs.rmSync(tmpDir, { recursive: true, force: true });
});

const call = (method, p, body, headers = {}) =>
  fetch(base + p, {
    method,
    headers: { 'Content-Type': 'application/json', 'x-app-key': 'app-key', ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });

const ownerAuth = async () => {
  const ol = await (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).json();
  return { Authorization: `Bearer ${ol.token}` };
};

test('design studio: schema with defaults, surfaces with images, precise colors, and reset', async () => {
  const owner = await ownerAuth();
  const schema = await (await call('GET', '/api/admin/appearance/schema', undefined, owner)).json();
  const keys = schema.groups.flatMap((g) => g.fields.map((f) => f.key));
  assert.ok(keys.includes('surfaces.bottomNav'));
  assert.ok(keys.includes('colorOverrides.ink'));
  assert.equal(schema.groups.flatMap((g) => g.fields).find((f) => f.key === 'navBarHeight').default, 60);

  // لون أو تدرج أو صورة مع الشفافية.
  assert.equal((await call('PUT', '/api/admin/appearance', { surfaces: { topBar: { mode: 'gradient', color: '#112233' } } }, owner)).status, 400);
  assert.equal((await call('PUT', '/api/admin/appearance', { surfaces: { topBar: { mode: 'image', imageUrl: 'http://x/a.jpg' } } }, owner)).status, 400);
  const ok = await (await call('PUT', '/api/admin/appearance', {
    surfaces: { topBar: { mode: 'gradient', color: '#112233', color2: '#445566', opacity: 0.8, angle: 90 } },
    colorOverrides: { ink: '#101010' },
    navBarHeight: 100,
  }, owner)).json();
  assert.equal(ok.appearance.surfaces.topBar.color2, '#445566');
  assert.equal(ok.appearance.colorOverrides.ink, '#101010');
  assert.equal(ok.appearance.navBarHeight, 100);
  const cfg = await (await call('GET', '/api/config')).json();
  assert.equal(cfg.appearance.surfaces.topBar.mode, 'gradient');

  // إعادة ضبط خانة واحدة ثم الكل.
  let r = await (await call('POST', '/api/admin/appearance/reset', { keys: ['navBarHeight'] }, owner)).json();
  assert.equal(r.appearance.navBarHeight, 60);
  assert.equal(r.appearance.colorOverrides.ink, '#101010');
  r = await (await call('POST', '/api/admin/appearance/reset', {}, owner)).json();
  assert.deepEqual(r.appearance.surfaces, {});
  assert.deepEqual(r.appearance.colorOverrides, {});
});

test('versions: build numbers from telemetry and update settings', async () => {
  const owner = await ownerAuth();
  await call('POST', '/api/telemetry', { installId: 'install-aaaaaaaaaaaa-1', event: 'open', appVersion: '1.0.0+105', platform: 'android' });
  await call('POST', '/api/telemetry', { installId: 'install-aaaaaaaaaaaa-2', event: 'open', appVersion: '1.0.0', build: 110, platform: 'android' });
  assert.equal((await call('PUT', '/api/admin/app-config', { updateUrl: 'http://x' }, owner)).status, 400);
  await call('PUT', '/api/admin/app-config', { latestBuild: 110, minBuild: 106, updateUrl: 'https://example.com/app.apk', updateMessage: 'تحديث مهم' }, owner);
  const v = await (await call('GET', '/api/admin/versions', undefined, owner)).json();
  assert.equal(v.config.latestBuild, 110);
  const b105 = v.builds.find((x) => x.build === '105');
  assert.equal(b105.outdated, true);
  assert.equal(b105.blocked, true);
  assert.equal(v.builds.find((x) => x.build === '110').outdated, false);
  const cfg = await (await call('GET', '/api/config')).json();
  assert.equal(cfg.appConfig.minBuild, 106);
  assert.equal(cfg.appConfig.updateUrl, 'https://example.com/app.apk');
});
test('dropdown menus: values saved within limits, sent to the app, and only for its permission', async () => {
  const owner = await ownerAuth();
  const make = async (username, permissions) => {
    const r = await call('POST', '/api/admin/admins', { username, password: 'Test!pass9', name: username, permissions, reauthPassword: 'S3cure!pass' }, owner);
    assert.ok(r.ok, await r.clone().text());
    return { Authorization: `Bearer ${(await (await call('POST', '/api/admin/login', { username, password: 'Test!pass9' })).json()).token}` };
  };
  const designer = await make('menus1', ['appearance.buttons']);
  const other = await make('menus2', ['appearance.chats']);
  const ids = async (auth) => (await (await call('GET', '/api/admin/appearance/schema', undefined, auth)).json()).groups.map((g) => g.id);
  assert.ok((await ids(designer)).includes('menus'));
  assert.ok(!(await ids(other)).includes('menus'));

  const fine = { menuBg: '#102030', menuOpacity: 0.6, menuText: 1.3, dropWidth: 0.7, popMax: 300 };
  assert.equal((await call('PUT', '/api/admin/appearance', { fine }, {})).status, 401);
  assert.equal((await call('PUT', '/api/admin/appearance', { fine }, other)).status, 403);
  for (const bad of [{ menuOpacity: 0 }, { dropWidth: 2 }, { menuBg: 'red' }, { popMax: 5 }]) {
    assert.equal((await call('PUT', '/api/admin/appearance', { fine: bad }, designer)).status, 400, JSON.stringify(bad));
  }
  assert.equal((await call('PUT', '/api/admin/appearance', { fine }, designer)).status, 200);
  assert.deepEqual((await (await call('GET', '/api/config')).json()).appearance.fine, fine);
});
