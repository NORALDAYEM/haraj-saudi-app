const { test } = require('node:test');
const assert = require('node:assert/strict');
const T = require('./helpers').start('control-content');
const { call, loginUser, owner, makeAdmin, store, control } = T;
const catalog = require('../control_catalog.json');

const PHOTOS = { images: [1, 2, 3, 4].map((i) => `https://cdn.example.com/${i}.jpg`), videoUrl: 'https://cdn.example.com/v.mp4' };
const listing = (token, extra = {}) =>
  call('POST', '/api/listings', { ...PHOTOS, title: 'كنب للبيع', description: 'وصف', priceSar: 100, categoryId: 'furniture', condition: 'مستعمل', location: { lat: 24.7, lng: 46.6, city: 'الرياض' }, ...extra }, token);
const user = (n) => loginUser(`+96655810${String(n).padStart(4, '0')}`);
const pub = async () => (await call('GET', '/api/config')).data.control;
const textId = (text) => catalog.texts.find((t) => t.text === text).id;
const setTexts = async (changes) => call('PUT', '/api/admin/control/texts', { changes: Object.fromEntries(Object.entries(changes).map(([t, v]) => [textId(t), v])) }, await owner());
const setContent = async (id, items, token) => call('PUT', `/api/admin/control/content/${id}`, { items }, token || (await owner()));
const rollbackLast = async () => {
  const h = (await call('GET', '/api/admin/control/history?limit=1', undefined, await owner())).data.items[0];
  return call('POST', `/api/admin/control/history/${h.id}/rollback`, {}, await owner());
};

test('notification texts: edited templates keep their values, user messages are never touched', async () => {
  const [a, b] = [await user(1), await user(2)];
  store.users[a.userId].name = 'سالم $& (تجربة)';
  const befriend = async (from, to) => call('POST', `/api/users/${to.userId}/friend`, { action: 'request' }, from.token);
  const r = await setTexts({ 'طلب صداقة جديد': 'صديق ينتظرك', '{الاسم} أرسل لك طلب صداقة': 'يريد {الاسم} أن يصادقك' });
  assert.equal(r.status, 200, JSON.stringify(r.data));
  const sent = await befriend(a, b);
  assert.equal(sent.status, 200, JSON.stringify(sent.data));
  const n = store.notifications.at(-1);
  assert.deepEqual([n.title, n.body], ['صديق ينتظرك', 'يريد سالم $& (تجربة) أن يصادقك']);

  // رسالة خاصة نصها يطابق نصاً عدّلته الإدارة تصل كما كتبها صاحبها.
  await call('POST', `/api/users/${b.userId}/follow`, { follow: true }, a.token);
  const chat = await call('POST', '/api/chats/direct', { userId: b.userId }, a.token);
  assert.equal((await call('POST', `/api/chats/${chat.data.chat.id}/messages`, { text: 'طلب صداقة جديد' }, a.token)).status, 201);
  const m = store.notifications.at(-1);
  assert.equal(m.kind, 'chat');
  assert.equal(m.body, 'طلب صداقة جديد');
  // نصوص الخادم وحدها لا تُرسل للتطبيق.
  assert.ok(!('طلب صداقة جديد' in (await pub()).texts));
  await setTexts({ 'طلب صداقة جديد': null, '{الاسم} أرسل لك طلب صداقة': null });
  assert.equal(control.translate('طلب صداقة جديد'), 'طلب صداقة جديد');
});

test('server errors use the edited text; app templates are published; unknown placeholders are refused', async () => {
  const u = await user(3);
  await setTexts({ 'النكز متوقف حالياً.': 'أوقفنا النكز مؤقتاً' });
  await call('PUT', '/api/admin/control', { changes: { 'appConfig.enablePokes': false } }, await owner());
  const r = await call('POST', `/api/users/${(await user(4)).userId}/poke`, {}, u.token);
  assert.deepEqual([r.status, r.data.error], [403, 'أوقفنا النكز مؤقتاً']);

  const t = catalog.texts.find((x) => x.vars && x.app !== false && x.vars.length === 1);
  const bad = await call('PUT', '/api/admin/control/texts', { changes: { [t.id]: 'نص {مجهول}' } }, await owner());
  assert.deepEqual([bad.status, bad.data.code], [400, 'INVALID_CONTROL']);
  assert.match(bad.data.error, new RegExp(`\\{${t.vars[0]}\\}`));
  assert.equal((await call('PUT', '/api/admin/control/texts', { changes: { [t.id]: `جديد {${t.vars[0]}}` } }, await owner())).status, 200);
  const c = await pub();
  assert.deepEqual(c.templates, { [t.text]: `جديد {${t.vars[0]}}` });
  assert.ok(!(t.text in c.texts));
});

test('every template in the catalog matches its own text and gives the values back', () => {
  for (const t of catalog.texts.filter((x) => x.vars)) {
    const names = [...t.text.matchAll(/\{([^{}]+)\}/g)].map((m) => m[1]);
    assert.deepEqual([...names].sort(), [...t.vars].sort(), t.text);
    assert.ok(!/\}\{/.test(t.text), t.text);
  }
});

test('listing fields: validated on the server per category, shown on the listing, optional for old apps', async () => {
  const u = await user(5);
  await call('PUT', '/api/admin/control', { changes: { 'appConfig.listingsPaid': false } }, await owner());
  assert.equal((await call('PUT', '/api/admin/control/content/listingFields', { items: [] })).status, 401);
  assert.equal((await setContent('listingFields', [], await makeAdmin('nofields', ['content.edit']))).status, 403);
  for (const bad of [
    [{ label: 'ا', type: 'text' }],
    [{ label: 'لون', type: 'color' }],
    [{ label: 'لون', type: 'choice', options: ['أحمر'] }],
    [{ label: 'لون', type: 'text', categories: ['nope'] }],
    [{ label: 'لون', type: 'text' }, { label: 'لون', type: 'text' }],
    [{ id: '__proto__', label: 'لون', type: 'text' }],
    'x',
  ]) assert.equal((await setContent('listingFields', bad)).status, 400, JSON.stringify(bad));

  const r = await setContent('listingFields', [
    { label: 'الموديل', type: 'number', unit: 'م', required: true, categories: ['cars'] },
    { label: 'اللون', type: 'choice', options: ['أحمر', 'أسود'], required: true, categories: [] },
    { label: 'فيه ضمان', type: 'bool' },
  ]);
  assert.equal(r.status, 200, JSON.stringify(r.data));
  const [model, color, warranty] = r.data.items;
  assert.equal((await pub()).listingFields.length, 3);

  assert.equal((await listing(u.token)).status, 201, 'an installed app that does not know the fields still publishes');
  const missing = await listing(u.token, { attributes: {} });
  assert.deepEqual([missing.status, missing.data.code], [400, 'INVALID_FIELD']);
  assert.match(missing.data.error, /اللون/);
  assert.equal((await listing(u.token, { attributes: { [color.id]: 'أخضر' } })).status, 400);
  assert.equal((await listing(u.token, { attributes: [] })).status, 400);
  const ok = await listing(u.token, { categoryId: 'cars', attributes: { [color.id]: 'أسود', [model.id]: '٢٠٢٠', [warranty.id]: true, junk: 'x' } });
  assert.equal(ok.status, 201, JSON.stringify(ok.data));
  assert.deepEqual(ok.data.listing.attributes.map((x) => [x.label, x.value, x.unit]), [['الموديل', 2020, 'م'], ['اللون', 'أسود', ''], ['فيه ضمان', true, '']]);
  const furniture = await listing(u.token, { attributes: { [color.id]: 'أحمر', [model.id]: 5 } });
  assert.deepEqual(furniture.data.listing.attributes.map((x) => x.label), ['اللون'], 'a field of another category is dropped');

  // تعديل: القيمة الحالية تبقى ولو حُذف خيارها، ولا يعدّل غير المالك.
  assert.equal((await setContent('listingFields', [{ ...color, type: 'text' }])).status, 400, 'type of a used field is fixed');
  await setContent('listingFields', [model, { ...color, options: ['أحمر', 'أزرق'] }, warranty]);
  const id = ok.data.listing.id;
  const edit = (attributes, token = u.token) => call('PATCH', `/api/listings/${id}`, { attributes }, token);
  assert.equal((await edit({ [color.id]: 'أسود', [model.id]: 2021 })).data.listing.attributes[0].value, 2021);
  assert.equal((await edit({ [color.id]: 'أسود', [model.id]: 1 }, (await user(6)).token)).status, 403);
  assert.equal((await edit({ [color.id]: 'أسود', [model.id]: -1 })).status, 400);
  // إيقاف الخانة يخفي قيمتها ولا يمحوها.
  await setContent('listingFields', [{ ...model, active: false }, color]);
  assert.deepEqual((await edit({ [color.id]: 'أسود' })).data.listing.attributes.map((x) => x.label), ['اللون']);
  await setContent('listingFields', [model, color]);
  assert.deepEqual((await call('GET', `/api/listings/${id}`)).data.listing.attributes.map((x) => x.label), ['الموديل', 'اللون']);
  await setContent('listingFields', []);
  assert.deepEqual((await pub()).listingFields, []);
  assert.equal((await rollbackLast()).status, 200);
  assert.equal((await pub()).listingFields.length, 2, 'history restores deleted fields with their ids');
});

test('tiles: only real destinations, layout permission, published and rolled back', async () => {
  assert.equal((await call('GET', '/api/admin/control/content/tiles')).status, 401);
  assert.equal((await setContent('tiles', [], await makeAdmin('notiles', ['options.edit', 'layout.edit']))).status, 403);
  assert.equal((await setContent('nope', [])).status, 404);
  const good = { label: 'عروض اليوم', place: 'home', target: 'category', value: 'cars' };
  for (const bad of [{ target: 'screen', value: 'admin' }, { target: 'url', value: 'javascript:alert(1)' }, { target: 'url', value: 'http://a.com' }, { target: 'category', value: 'zzz' }, { target: '__proto__', value: 'x' }, { place: 'x' }, { imageUrl: 'data:x' }, { label: 'ا' }]) {
    assert.equal((await setContent('tiles', [{ ...good, ...bad }])).status, 400, JSON.stringify(bad));
  }
  const editor = await makeAdmin('tiles', ['tiles.edit']);
  const r = await setContent('tiles', [good, { ...good, label: 'موقعنا', target: 'url', value: 'https://example.com/a', place: 'profile', active: false }], editor);
  assert.equal(r.status, 200, JSON.stringify(r.data));
  assert.deepEqual((await pub()).tiles.map((x) => x.label), ['عروض اليوم'], 'hidden tiles are not published');
  const view = (await call('GET', '/api/admin/control/content/tiles', undefined, editor)).data;
  assert.ok(view.screens.my_listings && view.categories.some((c) => c.id === 'cars') && view.items.length === 2);
  assert.equal((await rollbackLast()).status, 200);
  assert.deepEqual((await pub()).tiles, []);
});

test('job, parcel and business lists come from the admin, and old values keep their names', async () => {
  const o = await owner();
  const set = (id, items) => call('PUT', `/api/admin/control/options/${id}`, { items }, o);
  const jobs = await set('jobs.categories', [{ id: 'tech', label: 'برمجة وتقنية' }, { label: 'زراعة' }]);
  assert.equal(jobs.status, 200, JSON.stringify(jobs.data));
  const meta = (await call('GET', '/api/jobs/meta')).data;
  assert.deepEqual(Object.values(meta.categories), ['برمجة وتقنية', 'زراعة']);
  const u = await user(7);
  store.appConfig.kycEnabled = false;
  const post = (category) => call('POST', '/api/jobs', { title: 'مهندس زراعي', company: 'مزرعة', description: 'وصف طويل كاف لإعلان الوظيفة', category, city: 'الرياض' }, u.token);
  const added = Object.keys(meta.categories)[1];
  const job = await post(added);
  assert.equal(job.status, 201, JSON.stringify(job.data));
  assert.equal(job.data.job.categoryLabel, 'زراعة');
  assert.equal((await post('sales')).data.job.category, 'tech', 'a disabled category falls to the first enabled one');

  await set('parcel.sizes', [{ label: 'ضخم' }]);
  assert.deepEqual((await call('GET', '/api/rides/pricing')).data.parcelSizes.map((x) => x.label), ['ضخم']);

  await set('partner.types', [{ id: 'merchant', label: 'متجر' }, { label: 'ورشة' }]);
  const types = (await call('GET', '/api/partner/types')).data.types;
  assert.deepEqual(Object.values(types).map((t) => t.label), ['متجر', 'ورشة']);
  assert.deepEqual(Object.keys(types[Object.keys(types)[1]].docs), ['commercial_register', 'id_photo']);
  const refused = await call('POST', '/api/partner/apply', { type: 'hotel', businessName: 'فندق', docs: {} }, u.token);
  assert.equal(refused.status, 400);
});

test('dollar rate: pricing permission, bounds, and public value', async () => {
  const put = (v, t) => call('PUT', '/api/admin/control', { changes: { 'payments.sarPerUsd': v } }, t);
  assert.equal((await put(3.8, await makeAdmin('norate', ['limits.manage']))).status, 403);
  assert.equal((await put(0, await owner())).status, 400);
  assert.equal((await put(3.8, await owner())).status, 200);
  assert.equal((await pub()).values['payments.sarPerUsd'], 3.8);
});

test('text styles: validated, published by original text, in history with rollback', async () => {
  const id = textId('إضافة إعلان جديد');
  const put = async (style) => call('PUT', '/api/admin/control/texts', { styles: { [id]: style } }, await owner());
  for (const bad of ['x', { color: 'red' }, { scale: 3 }, { bold: 1 }, { hidden: 'yes' }]) assert.equal((await put(bad)).status, 400, JSON.stringify(bad));
  assert.equal((await put({ color: '#ff0000', scale: 1.2, hidden: false, other: 1 })).status, 200);
  assert.deepEqual((await pub()).styles, { 'إضافة إعلان جديد': { color: '#FF0000', scale: 1.2 } });
  const row = (await call('GET', '/api/admin/control/texts?modified=1&q=' + encodeURIComponent('إضافة إعلان جديد'), undefined, await owner())).data.items[0];
  assert.deepEqual([row.id, row.style.scale, row.modified], [id, 1.2, false]);
  assert.equal((await rollbackLast()).status, 200);
  assert.deepEqual((await pub()).styles, {});
  // نصوص الإشعارات لا شكل لها، ومن لا يملك الصلاحية يُرفض.
  const server = catalog.texts.find((t) => t.app === false).id;
  assert.equal((await call('PUT', '/api/admin/control/texts', { styles: { [server]: { bold: true } } }, await owner())).status, 400);
  assert.equal((await call('PUT', '/api/admin/control/texts', { styles: { [id]: { bold: true } } }, await makeAdmin('styler', ['layout.edit']))).status, 403);
  assert.equal((await call('PUT', '/api/admin/control/texts', { styles: { [id]: { bold: true } } })).status, 401);
});

test('description minimum and message length follow the control center', async () => {
  const [a, b] = [await user(21), await user(22)];
  const set = async (changes) => assert.equal((await call('PUT', '/api/admin/control', { changes }, await owner())).status, 200);
  await set({ 'listings.descMin': 20, 'chat.textMax': 200 });
  assert.equal((await listing(a.token)).status, 400);
  const ok = await listing(a.token, { description: 'وصف طويل بما يكفي لهذا الإعلان' });
  assert.equal(ok.status, 201, JSON.stringify(ok.data));
  await call('POST', `/api/users/${a.userId}/follow`, {}, b.token);
  const chat = await call('POST', '/api/chats', { listingId: ok.data.listing.id, text: 'س'.repeat(500) }, b.token);
  assert.equal(chat.status, 201, JSON.stringify(chat.data));
  assert.equal(Object.values(store.chats).at(-1).messages.at(-1).text.length, 200);
  await set({ 'listings.descMin': 0, 'chat.textMax': 1000 });
});

test('fixed lists accept only their own items; banners can open an app screen', async () => {
  const token = await owner();
  const url = '/api/admin/control/options/auction.durations';
  assert.equal((await call('PUT', url, { items: [{ label: '4 أيام', active: true }] }, token)).status, 400);
  assert.equal((await call('PUT', url, { items: [{ id: 'h48', label: 'يومان', active: true }] }, token)).status, 200);
  assert.deepEqual((await pub()).options['auction.durations'].filter((x) => x.active).map((x) => x.id), ['h48']);
  await rollbackLast();
  const banner = (link) => call('PUT', '/api/admin/content', { banners: [{ imageUrl: `https://cdn.example.com/api/media/${'a'.repeat(32)}`, linkType: 'screen', link }] }, token);
  assert.equal((await banner('ghost')).status, 400);
  const r = await banner('jobs');
  assert.equal(r.status, 200, JSON.stringify(r.data));
  assert.deepEqual(store.appConfig && [store.content.banners[0].linkType, store.content.banners[0].link], ['screen', 'jobs']);
});

test('main sections: seeded over the market categories, one place per sub-section, published and linked', async () => {
  const first = await pub();
  assert.deepEqual(first.mainSections.map((s) => [s.label, s.kind]), [['حراج', 'market'], ['عقارات', 'market'], ['مطاعم', 'market'], ['إيجار سيارة', 'services'], ['وظائف', 'jobs']]);
  const ids = store.content.categories.map((c) => c.id);
  assert.deepEqual(first.mainSections.filter((s) => s.kind === 'market').flatMap((s) => s.items).sort(), [...ids].sort(), 'every category has a main section');
  assert.equal(store.content.categories.find((c) => c.id === 'shared_housing').rental, true);

  assert.equal((await call('GET', '/api/admin/control/content/mainSections')).status, 401);
  assert.equal((await setContent('mainSections', [], await makeAdmin('nomains', ['tiles.edit']))).status, 403);
  const good = { label: 'أجهزة', kind: 'market', icon: 'phone', items: ['phones'], button: 'بيع جهاز', buttonIcon: 'phone' };
  for (const bad of [{ label: '' }, { kind: 'x' }, { items: [] }, { items: ['nope'] }, { items: ['__proto__'] }, { kind: 'services', items: ['phones'] }, { button: 'ا'.repeat(17) }, { imageUrl: 'http://x' }, { id: 'zz' }]) {
    assert.equal((await setContent('mainSections', [{ ...good, ...bad }])).status, 400, JSON.stringify(bad));
  }
  assert.equal((await setContent('mainSections', [good, { ...good, label: 'أخرى' }])).status, 400, 'a sub-section belongs to one main section');
  const editor = await makeAdmin('mains', ['categories.edit']);
  const r = await setContent('mainSections', [good, { ...good, label: 'مخفي', items: ['cars'], active: false }], editor);
  assert.equal(r.status, 200, JSON.stringify(r.data));
  assert.deepEqual((await pub()).mainSections.map((s) => s.label), ['أجهزة']);
  const { TABLES } = require('../db_schema');
  const rows = (n) => (TABLES[n] || Object.values(TABLES).find((t) => t.name === n)).rows(store);
  assert.deepEqual(rows('main_section_items').map((x) => x.category_id), ['phones', 'cars']);
  await rollbackLast();
  assert.equal((await pub()).mainSections.length, 5);
});

test('listings: a main section asks for its categories, the first one for what is not in the others', async () => {
  const u = await user(40);
  for (const categoryId of ['furniture', 'shops_sale', 'shared_housing']) {
    const r = await listing(u.token, { title: `قسم ${categoryId}`, categoryId, isRental: categoryId === 'shared_housing' });
    assert.equal(r.status, 201, JSON.stringify(r.data));
  }
  const cats = async (q) => [...new Set((await call('GET', `/api/listings?${q}`)).data.listings.map((l) => l.categoryId))].sort();
  assert.deepEqual(await cats('categories=shops_sale,shared_housing'), ['shared_housing', 'shops_sale']);
  const rest = await cats('notCategories=shops_sale,shared_housing');
  assert.ok(rest.includes('furniture') && !rest.includes('shops_sale'));
});

test('restaurants: food sub-sections, a small-card grid, and one restaurant or all of them', async () => {
  const food = (await pub()).mainSections.find((s) => s.label === 'مطاعم');
  const names = food.items.map((id) => store.content.categories.find((c) => c.id === id).name);
  for (const n of ['شاورما', 'بيتزا', 'فطائر', 'حلويات', 'عصائر']) assert.ok(names.includes(n), n);
  assert.deepEqual([food.layout, food.columns, food.stores, food.allLabel], ['grid', 3, true, 'كل المأكولات']);

  const good = { label: 'أجهزة', kind: 'market', items: ['phones'] };
  for (const bad of [{ layout: 'x' }, { layout: '__proto__' }, { columns: 1 }, { columns: 5 }, { columns: '3' }, { allLabel: 'ا'.repeat(21) }]) {
    assert.equal((await setContent('mainSections', [{ ...good, ...bad }])).status, 400, JSON.stringify(bad));
  }

  const [a, b] = [await user(41), await user(42)];
  store.partners[a.userId] = { userId: a.userId, type: 'restaurant', status: 'approved', businessName: 'مطعم البيت', logoUrl: 'https://cdn.example.com/l.webp', sections: [] };
  for (const [u, title, categoryId] of [[a, 'شاورما دجاج', 'food_shawarma'], [a, 'بيتزا خضار', 'food_pizza'], [b, 'بيتزا جبن', 'food_pizza']]) {
    // قسم متاجر: لا يقبل إعلاناً عادياً، وما نُشر فيه سابقاً يبقى.
    assert.equal((await listing(u.token, { title, categoryId })).data.code, 'STORE_ONLY');
    const r = await listing(u.token, { title, categoryId, ...(u === a ? { storeId: a.userId } : { categoryId: 'phones' }) });
    assert.equal(r.status, 201, JSON.stringify(r.data));
    store.listings[r.data.listing.id].categoryId = categoryId;
  }
  const get = async (q) => (await call('GET', `/api/listings?stores=1&${q}`)).data;
  const all = await get(`categories=${food.items.join(',')}`);
  assert.deepEqual([all.total, all.stores.length, all.stores[0].name, all.stores[0].count, all.stores[0].avatarUrl], [3, 2, 'مطعم البيت', 2, 'https://cdn.example.com/l.webp']);
  const one = await get(`categories=${food.items.join(',')}&seller=${a.userId}`);
  assert.deepEqual([one.total, one.stores.length], [2, 2], 'the other restaurants stay in the strip');
  assert.ok(one.listings.every((l) => l.sellerId === a.userId));
  assert.equal((await get('category=food_pizza')).stores.length, 2);
  assert.ok(!('phone' in all.stores[0]));
  assert.equal((await call('GET', '/api/listings')).data.stores, undefined);
  delete store.partners[a.userId];
});

test('main sections: a whole new group with its sub-sections, publish options and button', async () => {
  const saved = (await call('GET', '/api/admin/control/content/mainSections', undefined, await owner())).data;
  assert.deepEqual([Object.keys(saved.styles).length, Object.keys(saved.modes).length], [4, 2]);
  const before = store.content.categories.length;
  const group = {
    label: 'مزارع', kind: 'market', icon: 'food', items: ['new:a', 'new:b'], button: 'أضف محصول', buttonIcon: 'food', buttonColor: '#aa3300', buttonInk: '#FFFFFF', buttonStyle: 'ring', buttonSize: 80,
    newItems: [{ id: 'new:a', name: 'تمور', icon: 'food' }, { id: 'new:b', name: 'خضار', icon: 'nope' }, { id: 'new:c', name: 'غير مختار' }],
    publish: { mode: 'direct', auction: false, condition: false, minPhotos: 0, video: 'off', nameLabel: 'اسم المحصول' },
  };
  const send = async (extra) => setContent('mainSections', [...saved.items, { ...group, ...extra }]);
  for (const bad of [{ buttonColor: 'red' }, { buttonStyle: 'x' }, { buttonSize: 500 }, { publish: { minPhotos: 99 } }, { publish: { video: 'x' } }, { publish: { title: 'ا'.repeat(41) } }, { newItems: [{ id: 'new:a', name: 'أثاث' }] }, { newItems: [{ id: '__proto__', name: 'اسم' }] }, { newItems: [] }]) {
    assert.equal((await send(bad)).status, 400, JSON.stringify(bad));
  }
  assert.equal(store.content.categories.length, before, 'a refused group leaves no sub-sections behind');
  const r = await send({});
  assert.equal(r.status, 200, JSON.stringify(r.data));
  assert.equal(store.content.categories.length, before + 2);
  const mine = (await pub()).mainSections.at(-1);
  assert.deepEqual([mine.buttonColor, mine.buttonStyle, mine.buttonSize, mine.publish.minPhotos, mine.newItems], ['#AA3300', 'ring', 80, 0, undefined]);
  const [dates] = mine.items;
  assert.equal(store.content.categories.find((c) => c.id === dates).name, 'تمور');

  // خيارات النشر يفرضها الخادم.
  const u = await user(41);
  const ok = await listing(u.token, { title: 'تمر سكري', categoryId: dates, images: [], videoUrl: '' });
  assert.equal(ok.status, 201, JSON.stringify(ok.data));
  assert.equal(ok.data.listing.condition, '');
  assert.equal((await listing(u.token, { title: 'تمر مزاد', categoryId: dates, isAuction: true, durationHours: 5, minIncrement: 5 })).status, 403);
  assert.equal((await call('POST', `/api/listings/${ok.data.listing.id}/auction`, { durationHours: 5, minIncrement: 5 }, u.token)).status, 403);
  assert.equal((await listing(u.token, { title: 'كنب بلا صور', images: [] })).status, 400, 'other sections keep the general rules');
  await rollbackLast();
});
