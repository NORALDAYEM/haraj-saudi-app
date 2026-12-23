const { test } = require('node:test');
const assert = require('node:assert/strict');

const T = require('./helpers').start('themes');
const { call, owner, makeAdmin, loginUser, store } = T;
const config = async () => (await call('GET', '/api/config')).data;
const later = (h) => new Date(Date.now() + h * 3600000).toISOString();

test('library starts with the five built-in themes and is published to the app', async () => {
  const c = await config();
  assert.deepEqual(c.themes.items.map((t) => t.id), ['emerald', 'royal', 'desert', 'burgundy', 'slate']);
  assert.equal(c.themes.defaultId, 'emerald');
  assert.equal(c.themes.season, null);
});

test('themes need themes.manage', async () => {
  const no = await makeAdmin('nothemes', ['appearance.edit']);
  const u = await loginUser('+966558220001');
  for (const [m, p, b] of [['GET', ''], ['POST', '', { name: 'x' }], ['PUT', '/royal', { name: 'xx' }], ['PUT', '/order', { ids: [] }], ['POST', '/royal/default'], ['POST', '/royal/reset'], ['DELETE', '/royal']]) {
    assert.equal((await call(m, `/api/admin/themes${p}`, b, no)).status, 403, `${m} ${p}`);
    assert.equal((await call(m, `/api/admin/themes${p}`, b)).status, 401);
    assert.equal((await call(m, `/api/admin/themes${p}`, b, u.token)).status, 401);
  }
});

test('create, validate, set default, order, hide and delete', async () => {
  const a = await makeAdmin('themer', ['themes.manage', 'themes.default', 'themes.delete']);
  const post = (b) => call('POST', '/api/admin/themes', b, a);
  assert.equal((await post({ name: 'بلا لون' })).status, 400);
  for (const bad of [{ light: { primary: 'red' } }, { light: { primary: '#112233', constructor: '#000000' } }, { style: { fontFamily: 'Comic' } }, { style: { cardRadius: 99 } }, { style: { cardRadius: '' } }, { season: { from: later(2), to: later(1) } }]) {
    assert.equal((await post({ name: 'خطأ', light: { primary: '#112233' }, ...bad })).status, 400, JSON.stringify(bad));
  }
  const r = await post({ name: 'اليوم الوطني', light: { primary: '#006c35' }, dark: { surface: '#001a0d' }, style: { buttonStyle: 'soft', cardRadius: 0, fontFamily: 'Almarai' } });
  assert.equal(r.status, 201);
  const t = r.data.themes.find((x) => x.name === 'اليوم الوطني');
  assert.equal(t.light.primary, '#006C35');
  assert.equal(t.style.cardRadius, 0);
  assert.equal((await call('POST', `/api/admin/themes/${t.id}/default`, {}, a)).status, 200);
  assert.equal((await config()).appearance.defaultPreset, t.id);
  // الاستوديو يقبل ثيمات المكتبة ويرفض غيرها.
  assert.equal((await call('PUT', '/api/admin/appearance', { defaultPreset: t.id }, await owner())).status, 200);
  assert.equal((await call('PUT', '/api/admin/appearance', { defaultPreset: 'ghost' }, await owner())).status, 400);
  assert.equal((await call('DELETE', `/api/admin/themes/${t.id}`, undefined, a)).status, 409);
  assert.equal((await call('PUT', `/api/admin/themes/${t.id}`, { enabled: false }, a)).status, 409);
  assert.equal((await call('DELETE', '/api/admin/themes/royal', undefined, a)).status, 409);
  await call('POST', '/api/admin/themes/emerald/default', {}, a);
  assert.equal((await call('PUT', '/api/admin/themes/royal', { enabled: false, name: 'أزرق' }, a)).status, 200);
  assert.ok(!(await config()).themes.items.some((x) => x.id === 'royal'));
  const back = await call('POST', '/api/admin/themes/royal/reset', {}, a);
  assert.equal(back.data.themes.find((x) => x.id === 'royal').name, 'الأزرق الملكي');
  const ids = store.themes.map((x) => x.id).reverse();
  assert.equal((await call('PUT', '/api/admin/themes/order', { ids: ids.slice(1) }, a)).status, 409);
  assert.equal((await call('PUT', '/api/admin/themes/order', { ids }, a)).status, 200);
  assert.equal((await config()).themes.items[0].id, t.id);
  assert.equal((await call('DELETE', `/api/admin/themes/${t.id}`, undefined, a)).status, 200);
  assert.equal((await call('DELETE', `/api/admin/themes/${t.id}`, undefined, a)).status, 404);
});

test('a seasonal theme is active only inside its window', async () => {
  const o = await owner();
  await call('PUT', '/api/admin/themes/desert', { season: { from: later(1), to: later(5), force: true } }, o);
  assert.equal((await config()).themes.season, null);
  await call('PUT', '/api/admin/themes/desert', { season: { from: later(-1), to: later(5), force: true } }, o);
  assert.deepEqual([(await config()).themes.season.id, (await config()).themes.season.force], ['desert', true]);
  await call('PUT', '/api/admin/themes/desert', { season: null }, o);
  assert.equal((await config()).themes.season, null);
});
