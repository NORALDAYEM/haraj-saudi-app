const { test } = require('node:test');
const assert = require('node:assert/strict');

const T = require('./helpers').start('perm5');
const { call, loginUser, owner, makeAdmin, store } = T;
const { MODERATOR_PERMS, PERMS_VERSION, PERMISSIONS, PERMISSION_GROUPS, ROLE_TEMPLATES } = require('../admin');
const user = (n) => loginUser(`+96655900${String(n).padStart(4, '0')}`, `مستخدم ${n}`);
const no = (r, msg) => {
  assert.equal(r.status, 403, `${msg || ''} ${JSON.stringify(r.data)}`);
  assert.equal(r.data.code, 'FORBIDDEN');
};
const ok = (r, msg) => assert.ok(r.status >= 200 && r.status < 300, `${msg || ''} ${r.status} ${JSON.stringify(r.data)}`);
const LOC = { lat: 24.7, lng: 46.6, city: 'الرياض', region: 'الرياض', district: 'العليا' };
const listing = async (token) =>
  (await call('POST', '/api/listings', { images: [1, 2, 3, 4].map((i) => `https://cdn.example.com/${i}.jpg`), videoUrl: 'https://cdn.example.com/v.mp4', title: 'كنب للبيع', description: 'وصف', priceSar: 100, categoryId: 'furniture', location: LOC, condition: 'مستعمل' }, token)).data.listing;

const SPLITS = {
  'users.view': ['users.dossier'], 'kyc.review': ['kyc.view'], 'partners.manage': ['partners.view', 'partners.suspend'],
  'listings.edit': ['listings.view', 'listings.delete'], 'comments.moderate': ['comments.delete'], 'jobs.manage': ['jobs.feature', 'jobs.delete', 'cvs.manage'],
  'requests.manage': ['requests.assign'], 'coins.grant': ['payments.resolve'], 'pricing.edit': ['packages.edit'], 'content.edit': ['categories.edit'],
  'control.history': ['control.rollback'], 'versions.manage': ['versions.build'], 'storage.manage': ['storage.delete', 'storage.backup'], 'admins.manage': ['moderators.manage'],
};

test('v5 split: current holders keep every ability, newly saved ones get exactly what was ticked', () => {
  for (const [old, extra] of Object.entries(SPLITS)) {
    const perms = MODERATOR_PERMS({ permissions: [old], permsVersion: 4 });
    for (const p of extra) assert.ok(perms.includes(p), `${old} → ${p}`);
    assert.deepEqual(MODERATOR_PERMS({ permissions: [old], permsVersion: PERMS_VERSION }), [old]);
  }
  const grouped = Object.values(PERMISSION_GROUPS).flat();
  assert.deepEqual([...grouped].sort(), Object.keys(PERMISSIONS).sort());
  assert.ok(ROLE_TEMPLATES.support.permissions.includes('requests.assign'));
  assert.ok(ROLE_TEMPLATES.finance.permissions.includes('payments.resolve'));
  assert.ok(!ROLE_TEMPLATES.manager.permissions.includes('moderators.manage'));
});

test('custom roles saved before v5 keep their abilities, and renaming does not change them', async () => {
  const o = await owner();
  store.roles.rold = { id: 'rold', name: 'قديم', permissions: ['comments.moderate'], createdAt: '2026-01-01', updatedAt: '2026-01-01' };
  const find = async () => (await call('GET', '/api/admin/roles', undefined, o)).data.roles.find((r) => r.id === 'rold').permissions;
  assert.deepEqual((await find()).sort(), ['comments.delete', 'comments.moderate', 'comments.restore']);
  ok(await call('PATCH', '/api/admin/roles/rold', { name: 'قديم 2' }, o));
  assert.equal((await find()).length, 3);
  ok(await call('PATCH', '/api/admin/roles/rold', { permissions: ['comments.moderate'] }, o));
  assert.deepEqual(await find(), ['comments.moderate']);
});

test('view-only permissions read without acting, and hide identity documents', async () => {
  const u = await user(1);
  store.kyc[u.userId] = { userId: u.userId, docType: 'iqama', maskedId: '***1', idHash: 'h', status: 'pending', submittedAt: new Date().toISOString(), documentUrl: '/api/media/doc1', selfieVideoUrl: '/api/media/vid1', livenessCode: '4321' };
  store.partners[u.userId] = { userId: u.userId, type: 'driver', businessName: 'نقل', status: 'pending', docs: { id_photo: '/api/media/doc2' }, createdAt: new Date().toISOString() };
  const v = await makeAdmin('viewer', ['kyc.view', 'partners.view', 'listings.view', 'support.view', 'reports.view']);
  const kyc = await call('GET', '/api/admin/kyc', undefined, v);
  ok(kyc);
  assert.equal(kyc.data.items.length, 1);
  const partners = await call('GET', '/api/admin/partners', undefined, v);
  ok(partners);
  assert.ok(!/doc1|vid1|4321|doc2/.test(JSON.stringify([kyc.data, partners.data])));
  for (const p of ['listings', 'support', 'reports']) ok(await call('GET', `/api/admin/${p}`, undefined, v), p);
  const l = await listing(u.token);
  no(await call('PATCH', `/api/admin/kyc/${u.userId}`, { status: 'verified' }, v));
  no(await call('PATCH', `/api/admin/partners/${u.userId}`, { status: 'approved' }, v));
  no(await call('PATCH', `/api/admin/listings/${l.id}`, { status: 'hidden' }, v));
  no(await call('DELETE', `/api/admin/listings/${l.id}`, undefined, v));
  no(await call('PATCH', '/api/admin/reports/x', { status: 'resolved' }, v));
  await call('POST', '/api/support/ticket', { text: 'مساعدة' }, u.token);
  const t = Object.values(store.support)[0];
  const seen = await call('GET', `/api/admin/support/${t.id}`, undefined, v);
  ok(seen);
  assert.equal(seen.data.dossier, null);
  no(await call('POST', `/api/admin/support/${t.id}/messages`, { text: 'رد' }, v));
  no(await call('GET', '/api/admin/kyc', undefined, await makeAdmin('nobody', ['dashboard.view'])));
  assert.equal((await call('GET', '/api/admin/kyc')).status, 401);
});

test('suspending and reviewing business accounts are separate', async () => {
  const u = await user(2);
  store.partners[u.userId] = { userId: u.userId, type: 'driver', businessName: 'نقل', status: 'pending', docs: {}, createdAt: new Date().toISOString() };
  const path = `/api/admin/partners/${u.userId}`;
  const review = await makeAdmin('previewer', ['partners.manage']);
  const suspend = await makeAdmin('psuspender', ['partners.suspend']);
  no(await call('PATCH', path, { status: 'approved' }, suspend));
  ok(await call('PATCH', path, { status: 'approved' }, review));
  no(await call('PATCH', path, { status: 'suspended' }, review));
  ok(await call('PATCH', path, { status: 'suspended' }, suspend));
  no(await call('PATCH', path, { status: 'approved' }, review), 'reactivation');
  ok(await call('PATCH', path, { status: 'approved' }, suspend));
});

test('delete, feature and hide are separate for listings, comments and jobs', async () => {
  const u = await user(3);
  const l = await listing(u.token);
  const editor = await makeAdmin('leditor', ['listings.edit']);
  no(await call('DELETE', `/api/admin/listings/${l.id}`, undefined, editor));
  store.comments.c5 = { id: 'c5', listingId: l.id, userId: u.userId, text: 'نص', createdAt: new Date().toISOString() };
  const mod = await makeAdmin('cmod', ['comments.moderate']);
  no(await call('PATCH', '/api/admin/comments/c5', { delete: true }, mod));
  ok(await call('PATCH', '/api/admin/comments/c5', { hidden: true }, mod));
  ok(await call('PATCH', '/api/admin/comments/c5', { delete: true }, await makeAdmin('cdel', ['comments.moderate', 'comments.delete'])));
  ok(await call('DELETE', `/api/admin/listings/${l.id}`, undefined, await makeAdmin('ldel', ['listings.delete'])));

  ok(await call('POST', '/api/jobs', { title: 'مندوب مبيعات', company: 'النور', description: 'نبحث عن مندوب مبيعات نشيط في الرياض براتب ثابت وعمولة.', category: 'sales', type: 'full', experience: 'junior', city: 'الرياض' }, u.token));
  const j = Object.values(store.jobs)[0].id;
  const jobs = await makeAdmin('jmod', ['jobs.manage']);
  no(await call('PATCH', `/api/admin/jobs/${j}`, { status: 'deleted' }, jobs));
  no(await call('PATCH', `/api/admin/jobs/${j}`, { featured: true }, jobs));
  ok(await call('PATCH', `/api/admin/jobs/${j}`, { status: 'hidden' }, jobs));
  const feat = await makeAdmin('jfeat', ['jobs.feature']);
  no(await call('PATCH', `/api/admin/jobs/${j}`, { status: 'active' }, feat));
  ok(await call('PATCH', `/api/admin/jobs/${j}`, { featured: true }, feat));
  ok(await call('PATCH', `/api/admin/jobs/${j}`, { status: 'deleted' }, await makeAdmin('jdel', ['jobs.delete'])));
  no(await call('PATCH', '/api/admin/cvs/x', { public: false }, jobs));
});

test('packages and fees, categories and content are saved by their own permission', async () => {
  const cfg = (await call('GET', '/api/config')).data;
  const packages = { ...cfg.packages, 777: { coins: 777, amount: '9.00', currency: 'USD' } };
  const fees = await makeAdmin('fees', ['pricing.edit']);
  const packs = await makeAdmin('packs', ['packages.edit']);
  no(await call('PUT', '/api/admin/config', { packages }, fees));
  ok(await call('PUT', '/api/admin/config', { packages }, packs));
  const [rule, val] = Object.entries(cfg.pricingRules).find(([, v]) => Number.isInteger(v) && v > 0);
  no(await call('PUT', '/api/admin/config', { pricingRules: { [rule]: val + 1 } }, packs));

  const cats = await makeAdmin('cats', ['categories.edit']);
  const text = await makeAdmin('contenter', ['content.edit']);
  const categories = cfg.content.categories.map((c, i) => (i ? c : { ...c, name: 'اسم جديد' }));
  no(await call('PUT', '/api/admin/content', { categories }, text));
  ok(await call('PUT', '/api/admin/content', { categories: cfg.content.categories, supportPhone: '920000000' }, text), 'unchanged categories never block');
  no(await call('PUT', '/api/admin/content', { supportPhone: '1' }, cats));
  ok(await call('PUT', '/api/admin/content', { categories }, cats));
  assert.equal(store.content.categories[0].name, 'اسم جديد');
});

test('sensitive operations need their own permission', async () => {
  const cases = [
    ['POST', '/api/admin/payment-reviews/x/resolve', 'coins.grant', 'payments.resolve'],
    ['POST', '/api/admin/control/history/x/rollback', 'control.history', 'control.rollback'],
    ['POST', '/api/admin/versions/build', 'versions.manage', 'versions.build'],
    ['DELETE', '/api/admin/library/x', 'storage.manage', 'storage.delete'],
    ['DELETE', '/api/admin/storage/files/x', 'storage.manage', 'storage.delete'],
    ['POST', '/api/admin/storage/backup', 'storage.manage', 'storage.backup'],
    ['GET', '/api/admin/users/x/dossier', 'users.view', 'users.dossier'],
  ];
  for (const [i, [method, path, old, needed]] of cases.entries()) {
    const body = method === 'POST' ? {} : undefined;
    no(await call(method, path, body, await makeAdmin(`old${i}`, [old])), path);
    assert.notEqual((await call(method, path, body, await makeAdmin(`new${i}`, [needed]))).status, 403, path);
  }
});

test('assigning a driver needs requests.assign; other request edits do not', async () => {
  const u = await user(4);
  store.shippingRequests.s5 = { id: 's5', userId: u.userId, status: 'pending', itemTitle: 'كنب', createdAt: new Date().toISOString() };
  const m = await makeAdmin('rman', ['requests.view', 'requests.manage']);
  const path = '/api/admin/requests/shipping/s5';
  no(await call('PATCH', path, { driverName: 'سعد' }, m));
  ok(await call('PATCH', path, { driverId: null, driverName: '', driverPhone: '', adminNote: 'تم' }, m));
  ok(await call('PATCH', path, { driverName: 'سعد' }, await makeAdmin('rassign', ['requests.view', 'requests.manage', 'requests.assign'])));
});

test('moderators.manage promotes users within its own powers only', async () => {
  const u = await user(5);
  const path = `/api/admin/users/${u.userId}/moderator`;
  const lead = await makeAdmin('lead', ['moderators.manage', 'support.chat', 'users.view']);
  ok(await call('GET', '/api/admin/moderators', undefined, lead));
  no(await call('GET', '/api/admin/admins', undefined, lead));
  no(await call('PUT', path, { permissions: ['coins.grant'] }, lead));
  no(await call('PUT', path, { permissions: ['moderators.manage'] }, lead));
  no(await call('PUT', path, { permissions: ['admins.manage'] }, lead));
  ok(await call('PUT', path, { permissions: ['support.chat'] }, lead));
  no(await call('PUT', path, { permissions: ['support.chat'] }, await makeAdmin('plain', ['users.view', 'support.chat'])));
});
