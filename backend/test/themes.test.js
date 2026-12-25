const { test } = require('node:test');
const assert = require('node:assert/strict');

const fs = require('fs');
const path = require('path');
const { BUILTIN, SCENES, GROUPS, scenes, luminance, NATIONAL } = require('../theme_library');
const { windowOf } = require('../theme_dates');
const { storeThemeScenes, sanitizeTheme } = require('../themes');
const T = require('./helpers').start('themes');
const { call, owner, makeAdmin, loginUser, store } = T;
const config = async () => (await call('GET', '/api/config')).data;
const later = (h) => new Date(Date.now() + h * 3600000).toISOString();

test('library starts with the built-in themes and is published to the app', async () => {
  const c = await config();
  assert.deepEqual(c.themes.items.slice(0, 5).map((t) => t.id), ['emerald', 'royal', 'desert', 'burgundy', 'slate']);
  assert.equal(c.themes.items.length, BUILTIN.length);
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

const contrast = (a, b) => (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);

test('every ready theme has readable colours, alone and over its photo', () => {
  assert.ok(BUILTIN.length >= 80);
  assert.equal(new Set(BUILTIN.map((t) => t.id)).size, BUILTIN.length);
  assert.equal(new Set(BUILTIN.map((t) => t.name)).size, BUILTIN.length);
  for (const g of Object.keys(GROUPS)) assert.ok(BUILTIN.filter((t) => t.group === g).length >= 5, g);
  const low = [];
  for (const t of BUILTIN.filter((x) => x.scene)) {
    const s = scenes.get(t.id);
    assert.ok(s && t.scene.image === `scene:${t.id}`, `${t.id} بلا صورة`);
    assert.ok(!sanitizeTheme(t, t).error, t.id);
    for (const [mode, dark] of [['light', false], ['dark', true]]) {
      const c = t[mode], L = (k) => luminance(c[k]), check = (what, a, b, min) => contrast(a, b) < min && low.push(`${t.id} ${mode} ${what} ${contrast(a, b).toFixed(2)}`);
      check('نص/بطاقة', L('ink'), L('card'), 7);
      check('ثانوي/بطاقة', L('muted'), L('card'), 4.5);
      check('أساسي/بطاقة', L('primary'), L('card'), 3);
      check('أبيض/أساسي', 1, L('primary'), 4.4);
      check('ذهبي/بطاقة', L('gold'), L('card'), 3);
      // فوق أغمق وأفتح بقع الصورة بعد التغطية.
      const shade = (dark ? t.scene.shadeDark : t.scene.shadeLight) / 100;
      for (const spot of s.range) {
        const mixed = [1, 3, 5].map((i) => parseInt(c.surface.slice(i, i + 2), 16) * shade + spot * (1 - shade));
        const under = luminance(`#${mixed.map((v) => Math.round(v).toString(16).padStart(2, '0')).join('')}`);
        check('نص/صورة', L('ink'), under, 4.5);
        check('ثانوي/صورة', L('muted'), under, 3);
      }
    }
  }
  assert.deepEqual(low, []);
});

test('each photo ships with a file, a thumbnail, a source and a free licence', () => {
  const dir = path.join(__dirname, '..', 'theme_scenes');
  const notice = fs.readFileSync(path.join(dir, 'NOTICE.md'), 'utf8');
  for (const s of SCENES) {
    assert.ok(BUILTIN.some((t) => t.id === s.id), `${s.id} بلا ثيم`);
    assert.ok(fs.statSync(path.join(dir, 'images', `${s.id}.webp`)).size > 15000, s.id);
    assert.ok(fs.existsSync(path.join(dir, 'thumbs', `${s.id}.webp`)), s.id);
    if (s.video) assert.ok(fs.existsSync(path.join(dir, 'videos', `${s.id}.mp4`)), s.id);
    assert.ok(s.credit.length > 3 && notice.includes(`images/${s.id}.webp`), s.id);
  }
});

test('yearly occasions follow Umm al-Qura and national days, and only show to their country', async () => {
  const day = (iso) => Date.parse(`${iso}T12:00:00+03:00`);
  const inside = (when, iso, cc = 'SA') => {
    const w = windowOf(when, cc, day(iso));
    return w.from <= day(iso) && w.to > day(iso);
  };
  // رمضان 1448 يبدأ 8 فبراير 2027، والعيد 9 مارس.
  assert.ok(!inside('ramadan', '2027-02-07') && inside('ramadan', '2027-02-08') && inside('ramadan', '2027-03-08'));
  assert.ok(inside('eid_fitr', '2027-03-09') && !inside('ramadan', '2027-03-09'));
  assert.ok(inside('hajj', '2027-05-14') && inside('eid_adha', '2027-05-16'));
  assert.ok(inside('national', '2027-09-23') && !inside('national', '2027-09-26'));
  assert.ok(inside('national', '2026-12-31', 'SD'), 'اليوم السابق في السنة السابقة');
  assert.equal(windowOf('national', 'GB'), null);
  for (const cc of Object.keys(NATIONAL)) assert.ok(windowOf('national', cc).to > Date.now(), cc);

  const real = Date.now;
  try {
    const at = async (iso, country) => {
      Date.now = () => day(iso);
      return (await call('GET', `/api/config?country=${country}`)).data.themes.season;
    };
    assert.equal((await at('2027-02-20', 'EG')).id, 'ramadan');
    assert.equal((await at('2027-09-23', 'SA')).id, 'saudi');
    assert.equal(await at('2027-09-23', 'EG'), null);
  } finally {
    Date.now = real;
  }
});

test('scene, group, occasion and group visibility are validated and published', async () => {
  const a = await makeAdmin('scener', ['themes.manage', 'themes.delete']);
  const none = await makeAdmin('noscene', ['appearance.edit']);
  const post = (b) => call('POST', '/api/admin/themes', { name: 'ثيمي', light: { primary: '#0B5D34' }, ...b }, a);
  for (const bad of [
    { scene: { image: 'http://x.com/a.jpg' } }, { scene: { image: 'scene:constructor' } }, { scene: { image: '/api/media/abc' } }, { scene: { effect: 'toString' } }, { scene: { motion: 'spin' } },
    { scene: { shadeLight: 99 } }, { scene: { card: '10' } }, { scene: { color: 'red' } }, { group: 'constructor' }, { country: 'XX' }, { yearly: { when: 'toString' } },
    { yearly: { when: 'national' }, country: 'GB' }, { style: { topSkin: 'valueOf' } }, { style: { iconStyle: 'x' } },
  ]) assert.equal((await post(bad)).status, 400, JSON.stringify(bad));
  const r = await post({ group: 'business', scene: { image: 'https://cdn.example.com/a.webp', video: 'https://cdn.example.com/a.mp4', motion: 'float', effect: 'sand', shadeLight: 60 }, yearly: { when: 'eid_adha', force: true }, style: { topSkin: 'gold', iconStyle: 'color' } });
  assert.equal(r.status, 201);
  const t = r.data.themes.at(-1);
  assert.deepEqual([t.yearly.on, t.yearly.force, t.scene.card, t.style.topSkin], [true, true, 90, 'gold']);
  assert.ok(t.next.from);
  const shown = (await config()).themes.items.find((x) => x.id === t.id);
  assert.deepEqual([shown.group, shown.scene.video, shown.scene.effect], ['business', 'https://cdn.example.com/a.mp4', 'sand']);
  assert.equal(shown.yearly, undefined);

  const group = (g, b, who = a) => call('PUT', `/api/admin/themes/groups/${g}`, b, who);
  assert.equal((await group('nature', { enabled: false }, none)).status, 403);
  assert.equal((await group('nature', { enabled: false }, null)).status, 401);
  assert.equal((await group('toString', { enabled: false })).status, 400);
  assert.equal((await group('zzz', { enabled: false })).status, 404);
  assert.equal((await group('nature', {})).status, 400);
  assert.equal((await group('nature', { enabled: false })).status, 200);
  assert.ok(!(await config()).themes.items.some((x) => x.group === 'nature'));
  await group('basic', { enabled: false });
  assert.ok((await config()).themes.items.some((x) => x.id === 'emerald'), 'الافتراضي يبقى');
  await group('basic', { enabled: true });
  await group('nature', { enabled: true });
  assert.equal((await call('DELETE', `/api/admin/themes/${t.id}`, undefined, a)).status, 200);
});

test('scenes are copied to cloud storage once and served from it', async () => {
  const put = [];
  const cloud = { objectStore: () => ({ name: 'x' }), deleteMedia: async () => false, putImage: async (id, o, mime) => put.push([id, mime]) };
  const lib = { mediaLibrary: {} };
  const items = SCENES.slice(0, 2);
  const n = await storeThemeScenes({ store: lib, storage: cloud, saveStore() {}, items });
  assert.equal(n, items.length + items.filter((x) => x.video).length);
  assert.equal(await storeThemeScenes({ store: lib, storage: cloud, saveStore() {}, items }), 0);
  assert.ok(Object.values(lib.mediaLibrary).every((x) => x.folder === 'خلفيات الثيمات' && /^[a-f0-9]{32}$/.test(x.id)));
  assert.equal(await storeThemeScenes({ store: { mediaLibrary: {} }, storage: { ...cloud, objectStore: () => null }, saveStore() {}, items }), 0);
  const id = SCENES[0].id, image = async () => (await config()).themes.items.find((x) => x.id === id).scene.image;
  assert.equal(await image(), `/theme-scenes/images/${id}.webp`);
  Object.assign(store.mediaLibrary, lib.mediaLibrary);
  assert.match(await image(), /^\/api\/media\/[a-f0-9]{32}$/);
  for (const k of Object.keys(lib.mediaLibrary)) delete store.mediaLibrary[k];
});
