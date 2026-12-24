'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const T = require('./helpers').start('business-store');
const { call, loginUser, owner, makeAdmin, store } = T;
const { TABLES } = require('../db_schema');

const user = (n) => loginUser(`+96655830${String(n).padStart(4, '0')}`);
const photo = (n) => `https://api.example.com/api/media/${String(n).padStart(32, 'a')}`;
const at = { lat: 24.7, lng: 46.6, city: 'الرياض' };
async function shop(n, name = 'مطعم البيت', type = 'restaurant') {
  const u = await user(n);
  store.partners[u.userId] = { userId: u.userId, type, businessName: name, status: 'approved', docs: {}, sections: [], createdAt: new Date().toISOString() };
  return u;
}
const menu = {
  ingredients: ['دجاج', 'خبز', 'دجاج'],
  groups: [
    { name: 'الحجم', min: 1, max: 1, options: [{ name: 'وسط', price: 0 }, { name: 'كبير', price: 6 }] },
    { name: 'المقبلات', min: 0, max: 2, options: [{ name: 'بطاطس', price: 5 }, { name: 'حمص', price: 7.5 }, { name: 'سلطة', price: 4 }] },
  ],
};
const add = (token, storeId, extra = {}) => call('POST', '/api/listings', { storeId, title: 'شاورما عربي', description: 'وجبة', priceSar: 20, categoryId: 'food_shawarma', images: [photo(1)], location: at, menu, ...extra }, token);
const sections = (token, id, list) => call('PUT', `/api/business/${id}/sections`, { sections: list }, token);
const invite = (token, id, phone, perms, extra = {}) => call('POST', `/api/business/${id}/staff`, { phone, name: 'سالم', perms, ...extra }, token);

test('store sections, items with ingredients and add-ons; only business accounts', async () => {
  const [a, other] = [await shop(1), await user(2)];
  store.appConfig.partnerListingCostCoins = 0;
  assert.equal((await call('GET', `/api/business/${a.userId}`)).status, 401);
  assert.equal((await call('GET', `/api/business/${a.userId}`, undefined, other.token)).status, 403);
  assert.equal((await add(other.token, other.userId)).status, 403);
  assert.equal((await add(other.token, a.userId)).status, 403);
  assert.equal((await sections(other.token, a.userId, [{ name: 'x' }])).status, 403);
  assert.equal((await sections(a.token, a.userId, [{ name: 'وجبات', imageUrl: 'https://evil.example/x.jpg' }])).data.code, 'MEDIA_REQUIRED');
  assert.equal((await sections(a.token, a.userId, [{ name: 'وجبات' }, { name: 'وجبات' }])).status, 400);
  assert.deepEqual((await sections(a.token, a.userId, [{ name: 'وجبات', imageUrl: photo(3) }, { name: 'عروض' }])).data.sections, [{ name: 'وجبات', imageUrl: photo(3) }, { name: 'عروض', imageUrl: '' }]);

  assert.equal((await add(a.token, a.userId, { section: 'غير موجود' })).status, 400);
  for (const groups of [[{ name: '', options: [{ name: 'x' }] }], [{ name: 'م', options: [] }], [{ name: 'م', options: [{ name: 'x', price: -1 }] }], [{ name: 'م', min: 2, max: 1, options: [{ name: 'x' }, { name: 'y' }] }]]) {
    assert.equal((await add(a.token, a.userId, { menu: { groups } })).status, 400, JSON.stringify(groups));
  }
  const made = await add(a.token, a.userId, { section: 'وجبات' });
  assert.equal(made.status, 201, JSON.stringify(made.data));
  const l = made.data.listing;
  assert.deepEqual([l.menu.ingredients, l.menu.groups.map((g) => [g.name, g.min, g.max, g.options.length]), l.section], [['دجاج', 'خبز'], [['الحجم', 1, 1, 2], ['المقبلات', 0, 2, 3]], 'وجبات']);
  // الصنف الثاني بلا موقع: موقع المتجر محفوظ.
  assert.equal((await add(a.token, a.userId, { title: 'فلافل', location: undefined, menu: undefined })).status, 201);

  // تغيير اسم القسم ينقل أصنافه، وحذفه يبقيها بلا قسم.
  await sections(a.token, a.userId, [{ name: 'الأطباق', from: 'وجبات' }]);
  assert.equal(store.listings[l.id].section, 'الأطباق');
  const list = (q) => call('GET', `/api/listings?stores=1&seller=${a.userId}${q}`, undefined, other.token);
  const all = (await list('')).data;
  assert.deepEqual([all.listings.length, all.stores.find((s) => s.id === a.userId).sections.map((s) => s.name)], [2, ['الأطباق']]);
  assert.deepEqual((await list(`&section=${encodeURIComponent('الأطباق')}`)).data.listings.map((x) => x.id), [l.id]);

  const edited = await call('PATCH', `/api/listings/${l.id}`, { images: [photo(5), photo(6)], menu: { ingredients: ['لحم'], groups: l.menu.groups }, section: '' }, a.token);
  assert.deepEqual([edited.status, edited.data.listing.images, edited.data.listing.menu.ingredients, edited.data.listing.section], [200, [photo(5), photo(6)], ['لحم'], '']);
  // معرّفات الخيارات ثابتة بعد التعديل، فلا تفسد سلة مفتوحة.
  assert.deepEqual(edited.data.listing.menu.groups, l.menu.groups);
  assert.equal((await call('PATCH', `/api/listings/${l.id}`, { images: [] }, a.token)).data.code, 'PHOTOS_REQUIRED');
  // إعلان شخصي عادي لا يقبل قائمة إضافات.
  store.listings.plain = { ...store.listings[l.id], id: 'plain', userId: other.userId, menu: undefined };
  assert.equal((await call('PATCH', '/api/listings/plain', { menu }, other.token)).status, 403);
  delete store.listings.plain;
});

test('cart with add-ons: priced by the server, required choices enforced', async () => {
  const [a, buyer] = [await shop(3), await user(4)];
  const l = (await add(a.token, a.userId)).data.listing;
  const [size, sides] = l.menu.groups;
  const send = (id, items, total) => call('POST', '/api/requests/cart', { id, items, total, mode: 'pickup' }, buyer.token);
  assert.equal((await send('bb1', [{ id: l.id, qty: 1 }], 20)).data.code, 'OPTIONS_REQUIRED');
  assert.equal((await send('bb1', [{ id: l.id, qty: 1, options: size.options.map((o) => o.id) }], 26)).data.code, 'OPTIONS_REQUIRED');
  assert.equal((await send('bb1', [{ id: l.id, qty: 1, options: [size.options[0].id, 'nope'] }], 20)).data.code, 'CART_CHANGED');
  const big = [size.options[1].id, sides.options[0].id, sides.options[1].id];
  assert.equal((await send('bb1', [{ id: l.id, qty: 2, options: big }], 40)).data.code, 'CART_CHANGED');
  assert.equal((await send('bb1', [{ id: l.id, qty: 1, options: big }, { id: l.id, qty: 1, options: [...big].reverse() }], 77)).status, 400);
  const ok = await send('bb1', [{ id: l.id, qty: 2, options: big }, { id: l.id, qty: 1, options: [size.options[0].id] }], 97);
  assert.equal(ok.status, 200, JSON.stringify(ok.data));
  assert.deepEqual(ok.data.order.items.map((i) => [i.price, i.options.map((o) => o.name)]), [[38.5, ['كبير', 'بطاطس', 'حمص']], [20, ['وسط']]]);
  const rows = (n) => TABLES[n].rows(store);
  const lines = rows('cart_order_items').filter((r) => r.order_id === 'bb1');
  assert.equal(new Set(lines.map((r) => r.id)).size, 2);
  assert.ok(rows('cart_item_options').filter((r) => lines.some((x) => x.id === r.item_id)).every((r) => rows('menu_options').some((o) => o.id === r.option_id)));
});

test('staff: invited by phone, accepts with their own account, limited to granted permissions', async () => {
  const [a, b, stranger] = [await shop(5), await shop(6, 'مطعم آخر'), await user(7)];
  await sections(a.token, a.userId, [{ name: 'وجبات' }]);
  const l = (await add(a.token, a.userId)).data.listing;
  const phone = '+966558300008';
  assert.equal((await invite(stranger.token, a.userId, phone, ['items'])).status, 403);
  assert.equal((await invite(a.token, a.userId, phone, ['everything'])).status, 400);
  const sent = await invite(a.token, a.userId, phone, ['items', 'orders'], { job: 'كاشير' });
  assert.equal(sent.status, 201, JSON.stringify(sent.data));
  assert.equal((await invite(a.token, a.userId, phone, ['items'])).status, 409);
  const s = await loginUser(phone);
  // الدعوة وحدها لا تعطي شيئاً، ولا يقبلها غير صاحب الرقم.
  assert.equal((await call('GET', `/api/business/${a.userId}`, undefined, s.token)).status, 403);
  const inv = (await call('GET', '/api/business', undefined, s.token)).data.invites;
  assert.deepEqual(inv.map((x) => [x.name, x.job, x.perms]), [['مطعم البيت', 'كاشير', ['items', 'orders']]]);
  assert.equal((await call('POST', `/api/business/invites/${inv[0].id}`, { accept: true }, stranger.token)).status, 404);
  assert.equal((await call('POST', `/api/business/invites/${inv[0].id}`, { accept: true }, s.token)).status, 200);

  const view = (await call('GET', `/api/business/${a.userId}`, undefined, s.token)).data;
  assert.deepEqual([view.owner, view.perms, view.staff, view.items.length], [false, ['items', 'orders'], [], 1]);
  const patch = (body, token = s.token) => call('PATCH', `/api/listings/${l.id}`, body, token);
  assert.equal((await patch({ title: 'شاورما دجاج', section: 'وجبات' })).status, 200);
  assert.equal((await patch({ status: 'paused' })).status, 200);
  assert.equal((await patch({ status: 'active' })).status, 200);
  assert.equal((await patch({ priceSar: 1 })).status, 403);
  const cheaper = JSON.parse(JSON.stringify(l.menu));
  cheaper.groups[0].options[1].price = 0;
  assert.equal((await patch({ menu: cheaper })).status, 403);
  assert.equal((await patch({ hideBidders: true })).status, 403);
  assert.equal((await add(s.token, a.userId)).status, 403);
  assert.equal((await call('DELETE', `/api/listings/${l.id}`, undefined, s.token)).status, 403);
  assert.equal((await call('POST', `/api/listings/${l.id}/bump`, {}, s.token)).status, 403);
  assert.equal((await sections(s.token, a.userId, [])).status, 403);
  assert.equal((await invite(s.token, a.userId, '+966558300010', ['items'])).status, 403);
  assert.equal((await call('GET', `/api/business/${b.userId}`, undefined, s.token)).status, 403);

  // الطلبات: تصله، ويعالجها، ولا يرى المشتري اسمه.
  const opt = [l.menu.groups[0].options[0].id];
  assert.equal((await call('POST', '/api/requests/cart', { id: 'st1', items: [{ id: l.id, qty: 1, options: opt }], total: 20, mode: 'pickup' }, stranger.token)).status, 200);
  const got = (uid) => store.notifications.filter((n) => n.kind === 'cart' && n.audience === uid).map((n) => n.title);
  assert.deepEqual([got(s.userId), got(a.userId)], [['طلب جديد من السلة 🛒'], ['طلب جديد من السلة 🛒']]);
  assert.equal((await call('POST', '/api/requests/cart/st1/status', { status: 'accepted' }, b.token)).status, 404);
  const done = await call('POST', '/api/requests/cart/st1/status', { status: 'accepted' }, s.token);
  assert.deepEqual([done.status, done.data.order.phone, done.data.order.handledBy.userId], [200, '+966558300007', s.userId]);
  assert.equal((await call('GET', '/api/requests/cart', undefined, stranger.token)).data.mine[0].handledBy, undefined);
  assert.equal(got(a.userId).length, 1);
  assert.deepEqual(got(stranger.userId), ['قُبل طلبك ✅']);

  // منح الأسعار: يضيف صنفاً على رصيد المتجر، ولا يرى الرصيد ولا يميّز.
  const staffUrl = `/api/business/${a.userId}/staff/${sent.data.member.id}`;
  assert.equal((await call('PATCH', staffUrl, { perms: ['items', 'prices'] }, s.token)).status, 403);
  assert.equal((await call('PATCH', staffUrl, { perms: ['items', 'prices'] }, a.token)).status, 200);
  assert.equal((await call('GET', '/api/requests/cart', undefined, s.token)).data.incoming.length, 0);
  assert.equal((await add(s.token, a.userId, { featured: true })).status, 403);
  const made = await add(s.token, a.userId, { title: 'وجبة الموظف', location: undefined });
  assert.deepEqual([made.status, made.data.balance, made.data.listing.sellerId], [201, undefined, a.userId]);
  store.appConfig.partnerListingCostCoins = 1000000;
  assert.deepEqual([(await add(s.token, a.userId)).data.code, (await add(s.token, a.userId)).data.balance], ['STORE_COINS', undefined]);
  store.appConfig.partnerListingCostCoins = 0;
  // منع صاحب المتجر من النشر يشمل موظفيه.
  store.users[a.userId].restriction = { ids: ['publish'], until: null };
  assert.equal((await add(s.token, a.userId)).status, 403);
  delete store.users[a.userId].restriction;

  // إيقاف الخاصية أو الموظف أو المتجر يقطع الوصول فوراً.
  const o = await owner();
  const see = async () => (await call('GET', `/api/business/${a.userId}`, undefined, s.token)).status;
  store.partners[a.userId].status = 'suspended';
  assert.equal(await see(), 403);
  store.partners[a.userId].status = 'approved';
  assert.equal((await call('PATCH', staffUrl, { active: false }, a.token)).status, 200);
  assert.equal(await see(), 403);
  assert.equal((await call('PATCH', staffUrl, { active: true }, a.token)).status, 200);
  assert.equal(await see(), 200);

  // الإدارة ترى الموظفين وتوقفهم، ولا يعيدهم صاحب المتجر.
  const adminUrl = `/api/admin/partners/${a.userId}`;
  const viewer = await makeAdmin('storeviewer', ['partners.view']);
  const seen = await call('GET', `${adminUrl}/store`, undefined, viewer);
  assert.equal(seen.status, 200, JSON.stringify(seen.data));
  assert.equal(seen.data.staff[0].name, 'سالم');
  assert.notEqual(seen.data.staff[0].phone, phone);
  assert.equal((await call('GET', `${adminUrl}/store`)).status, 401);
  assert.equal((await call('PATCH', `${adminUrl}/staff/${sent.data.member.id}`, { stopped: true }, viewer)).status, 403);
  assert.equal((await call('PATCH', `${adminUrl}/staff/${sent.data.member.id}`, { stopped: true }, o)).status, 200);
  assert.equal(await see(), 403);
  assert.equal((await call('PATCH', staffUrl, { active: true }, a.token)).status, 403);
  assert.equal((await call('DELETE', staffUrl, undefined, a.token)).status, 403);
  assert.equal((await call('PATCH', `${adminUrl}/staff/${sent.data.member.id}`, { stopped: false }, o)).status, 200);
  assert.equal((await call('POST', `/api/business/${a.userId}/leave`, {}, s.token)).status, 200);
  assert.equal(await see(), 403);

  assert.equal(TABLES.store_staff.rows(store).length, 0);
  assert.ok(TABLES.store_sections.rows(store).some((r) => r.partner_id === a.userId && r.name === 'وجبات'));
});
