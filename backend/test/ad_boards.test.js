'use strict';
// لوحات الإعلانات ومعالم الدول، وتصفح دولة أخرى لمن يرى أكثر من دولة.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { start } = require('./helpers');
const { raw, call, loginUser, makeAdmin, owner, store } = start('ad-boards');
const { TABLES } = require('../db_schema');
const { checkLandmarks, landmarksFor, LANDMARKS, storeLandmarks, mediaId } = require('../ad_boards');

const put = async (id, items, token) => call('PUT', `/api/admin/control/content/${id}`, { items }, token || (await owner()));
const good = { label: 'عروض الصيف', place: 'home', slides: [{ type: 'image', url: 'https://cdn.example.com/a.webp', title: 'خصم', target: 'screen', value: 'auctions', button: 'شاهد' }, { type: 'text', title: 'أهلاً' }] };
const as = async (method, path, token, view, body) => {
  const res = await raw(path, { method, headers: { 'content-type': 'application/json', 'x-app-key': 'app-key', authorization: `Bearer ${token}`, ...(view ? { 'x-view-country': view } : {}) }, ...(body ? { body: JSON.stringify(body) } : {}) });
  return { status: res.status, data: await res.json() };
};

test('boards need their own permission, are checked, published and tabled', async () => {
  assert.equal((await call('PUT', '/api/admin/control/content/boards', { items: [good] })).status, 401);
  assert.equal((await put('boards', [good], await makeAdmin('noboards', ['tiles.edit']))).status, 403);
  const own = await makeAdmin('boards', ['ads.boards']);
  const r = await put('boards', [good], own);
  assert.equal(r.status, 200, JSON.stringify(r.data));
  const [b] = r.data.items;
  assert.match(b.id, /^b[a-f0-9]{10}$/);
  assert.deepEqual([b.shape, b.motion, b.width, b.slides[1].target, b.slides[1].button], ['card', 'slide', 100, 'none', '']);
  for (const bad of [{ label: 'x' }, { place: 'nowhere' }, { height: 5 }, { width: 500 }, { shape: 'constructor' }, { slides: [] }, { sections: ['none'] }, { from: '2027-02-01', to: '2027-01-01' }, { borderColor: 'red' }, { id: '__proto__' }, { slides: [{ type: 'video' }] }, { slides: [{ type: 'image', url: 'javascript:alert(1)' }] }, { slides: [{ type: 'text', title: 'أ', target: 'url', value: 'http://x' }] }]) {
    assert.equal((await put('boards', [{ ...good, ...bad }], own)).status, 400, JSON.stringify(bad));
  }
  const meta = (await call('GET', '/api/admin/control/content/boards', undefined, own)).data;
  assert.ok(meta.places.home && meta.shapes.arch && meta.targets.none && meta.mains);
  const old = { ...good, label: 'منتهية', to: '2020-01-01' }, off = { ...good, label: 'موقوفة', active: false };
  assert.equal((await put('boards', [b, old, off], own)).status, 200);
  assert.deepEqual((await call('GET', '/api/config')).data.control.boards.map((x) => x.id), [b.id]);
  assert.equal(TABLES.ad_boards.rows(store).length, 3);
  assert.equal(TABLES.ad_board_slides.rows(store).filter((x) => x.board_id === b.id).length, 2);
});

test('landmarks: hidden built-ins and added ones, by country', async () => {
  const fail = (m) => new Error(m);
  assert.throws(() => checkLandmarks([{ label: 'برج', country: 'XX', imageUrl: 'https://a.example.com/x.jpg' }], { current: [], fail }));
  assert.throws(() => checkLandmarks([{ label: 'برج', country: 'SA', imageUrl: 'x' }], { current: [], fail }));
  const r = await put('landmarks', [{ label: 'برج المملكة', country: 'SA', place: 'الرياض', imageUrl: 'https://cdn.example.com/k.webp' }]);
  assert.equal(r.status, 200, JSON.stringify(r.data));
  assert.equal((await call('GET', '/api/config?country=SA')).data.control.landmarks[0].label, 'برج المملكة');
  assert.ok(!(await call('GET', '/api/config?country=EG')).data.control.landmarks.some((x) => x.label === 'برج المملكة'));
  assert.ok(TABLES.landmarks.rows(store).some((x) => x.country_id === 'SA' && !x.builtin));
  const first = LANDMARKS[0];
  if (first) assert.ok(!landmarksFor([{ id: first.id, active: false }], first.country).some((x) => x.id === first.id));
});

test('switching countries: only allowed ones, their ads and look, own prices stay', async () => {
  const eg = await loginUser('+201012345655');
  const sa = await loginUser('+966558400055');
  const jo = await loginUser('+962791234567');
  const now = new Date().toISOString();
  const ad = (id, u, country) => { store.listings[id] = { id, userId: u.userId, country, title: `إعلان ${id}`, description: '', categoryId: 'cars', type: 'sale', priceSar: 10, images: [], status: 'active', createdAt: now, bumpedAt: now, expiresAt: '2099-01-01T00:00:00Z' }; };
  ad('EGAD1', eg, 'EG'); ad('SAAD1', sa, 'SA'); ad('JOAD1', jo, 'JO');
  const ids = async (view) => (await as('GET', '/api/listings', sa.token, view)).data.listings.map((l) => l.id).sort();
  assert.deepEqual((await as('GET', '/api/config', sa.token, 'EG')).data.viewing, { choices: [], view: 'ALL' }, 'one country: nothing to switch');
  assert.deepEqual(await ids('EG'), ['SAAD1'], 'a forged header changes nothing');

  store.users[sa.userId].view = { see: 'list', seeList: ['EG'] };
  assert.deepEqual((await as('GET', '/api/config', sa.token)).data.viewing, { choices: ['SA', 'EG'], view: 'ALL' });
  assert.deepEqual([await ids(), await ids('ALL'), await ids('EG'), await ids('SA'), await ids('JO')], [['EGAD1', 'SAAD1'], ['EGAD1', 'SAAD1'], ['EGAD1'], ['SAAD1'], ['EGAD1', 'SAAD1']]);

  const token = await owner();
  assert.equal((await call('PUT', '/api/admin/countries/EG', { announcement: 'أهلاً بمصر', themeId: 'emerald' }, token)).status, 200);
  store.countryControl = { EG: { rev: 1, values: { 'pricingRules.standardAdCostCoins': 77, 'listings.titleMax': 33 } } };
  const [all, there] = [(await as('GET', '/api/config', sa.token, 'ALL')).data, (await as('GET', '/api/config', sa.token, 'EG')).data];
  assert.notEqual(all.appConfig.announcement, 'أهلاً بمصر');
  assert.deepEqual([there.appConfig.announcement, there.control.values['listings.titleMax'], there.viewing.view], ['أهلاً بمصر', 33, 'EG']);
  assert.equal(there.pricingRules.standardAdCostCoins, all.pricingRules.standardAdCostCoins, 'he pays the price of his own country');
  assert.equal(there.country.iso, 'SA');
});

test('landmark photos are copied once to the cloud store and served from it', async () => {
  const dir = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'lm-'));
  require('fs').writeFileSync(`${dir}/a.webp`, 'x');
  const items = [{ id: 'sa-a', file: 'a.webp', label: 'معلم', country: 'SA' }];
  const puts = [];
  const box = { mediaLibrary: {} };
  let cloud = null;
  const storage = { objectStore: () => cloud, deleteMedia: async () => false, putImage: async (...a) => puts.push(a) };
  const run = () => storeLandmarks({ store: box, storage, saveStore: () => {}, items, dir });
  assert.equal(await run(), 0, 'no cloud keys: the bundled file is used');
  cloud = {};
  assert.deepEqual([await run(), await run(), puts.length], [1, 0, 1]);
  assert.equal(box.mediaLibrary[mediaId('sa-a')].name, 'معلم');
});

test('صور المعالم الجاهزة: لكل معلم ملف وصاحب ورخصة ومعرّف لا يتكرر', () => {
  const fs = require('node:fs');
  const path = require('node:path');
  const dir = path.join(__dirname, '..', 'landmarks');
  const list = require('../landmarks/landmarks.json');
  assert.ok(list.length >= 60);
  assert.equal(new Set(list.map((x) => x.id)).size, list.length);
  assert.deepEqual(fs.readdirSync(path.join(dir, 'images')).sort(), list.map((x) => x.file).sort());
  const notice = fs.readFileSync(path.join(dir, 'NOTICE.md'), 'utf8');
  for (const x of list) {
    assert.match(x.credit, /^\S.*, (CC|Public domain)/, x.id);
    assert.ok(notice.includes(`\`${x.id}\``), x.id);
  }
});
