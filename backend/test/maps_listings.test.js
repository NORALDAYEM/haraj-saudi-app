const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'haraj-maps-'));
process.env.DATA_FILE_PATH = path.join(tmpDir, 'store.json');
process.env.APP_API_KEY = 'app-key';
process.env.SESSION_SECRET = 'maps-secret';
process.env.OTP_DEV_MODE = 'true';
process.env.ADMIN_USERNAME = 'boss';
process.env.ADMIN_PASSWORD = 'S3cure!pass';
for (const k of ['DATABASE_URL', 'TWILIO_ACCOUNT_SID', 'TEXTBEE_API_KEY', 'E2_ENDPOINT', 'GOOGLE_MAPS_API_KEY']) delete process.env[k];

// محاكاة Google: جلسات البلاطات والبحث والعناوين.
const realFetch = global.fetch;
const googleCalls = [];
global.fetch = async (url, opts) => {
  const u = String(url);
  if (!/googleapis\.com|nominatim|api\.tomtom\.com/.test(u)) return realFetch(url, opts);
  googleCalls.push(u);
  const json = (b) => new Response(JSON.stringify(b), { status: 200, headers: { 'Content-Type': 'application/json' } });
  if (u.includes('api.tomtom.com/map/1/tile')) return new Response('png', { status: u.includes('key=BADKEY') ? 403 : 200 });
  if (u.includes('api.tomtom.com/search/2/search/')) {
    if (u.includes(encodeURIComponent('عطل'))) return new Response('{}', { status: 429 });
    return json({ results: [{ poi: { name: 'حديقة الملك عبدالله' }, address: { freeformAddress: 'الملز، الرياض' }, position: { lat: 24.66, lon: 46.74 } }] });
  }
  if (u.includes('api.tomtom.com/search/2/reverseGeocode/')) {
    return json({ addresses: [{ address: { municipalitySubdivision: 'الملز', municipality: 'الرياض', countrySubdivision: 'منطقة الرياض', countryCode: 'SA', streetName: 'شارع الجامعة', freeformAddress: 'شارع الجامعة، الملز، الرياض' } }] });
  }
  if (u.includes('createSession')) return json({ session: `S-${JSON.parse(opts.body).mapType}`, expiry: String(Math.floor(Date.now() / 1000) + 14 * 86400) });
  if (u.includes('places:searchText')) {
    return json({ places: [{ displayName: { text: 'برج المملكة' }, formattedAddress: 'العليا، الرياض', location: { latitude: 24.711, longitude: 46.674 } }] });
  }
  if (u.includes('geocode')) {
    return json({
      results: [
        {
          formatted_address: 'العليا، الرياض السعودية',
          address_components: [
            { long_name: 'العليا', types: ['sublocality'] },
            { long_name: 'الرياض', types: ['locality'] },
            { long_name: 'منطقة الرياض', types: ['administrative_area_level_1'] },
            { long_name: 'السعودية', short_name: 'SA', types: ['country'] },
          ],
        },
      ],
    });
  }
  return json([]);
};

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
const call = async (method, p, body, token) => {
  const res = await realFetch(base + p, {
    method,
    headers: { 'Content-Type': 'application/json', 'x-app-key': 'app-key', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  return { status: res.status, data: text ? JSON.parse(text) : {} };
};
async function loginUser(phone, name) {
  const sent = await call('POST', '/api/auth/otp/send', { phone });
  return (await call('POST', '/api/auth/otp/verify', { phone, code: sent.data.devCode, name })).data;
}

test('maps: OpenStreetMap without a key, Google tiles, search and addresses with a key', async () => {
  let c = (await call('GET', '/api/maps/config')).data;
  assert.equal(c.provider, 'osm');
  const owner = (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data.token;
  const saved = await call('PUT', '/api/admin/keys', { values: { 'google.mapsKey': 'AIzaSyTESTKEY000000000000000000000000000' } }, owner);
  assert.equal(saved.status, 200, JSON.stringify(saved.data));
  c = (await call('GET', '/api/maps/config')).data;
  assert.equal(c.provider, 'google');
  assert.match(c.tiles.roadmap, /^https:\/\/tile\.googleapis\.com\/v1\/2dtiles\/\{z\}\/\{x\}\/\{y\}\?session=S-roadmap&key=/);
  assert.match(c.tiles.satellite, /session=S-satellite/);

  const s = (await call('GET', '/api/maps/search?q=' + encodeURIComponent('برج المملكة') + '&lat=24.7&lng=46.6')).data;
  assert.equal(s.results[0].name, 'برج المملكة');
  const r = (await call('GET', '/api/maps/reverse?lat=24.711&lng=46.674')).data;
  assert.equal(r.address.district, 'العليا');
  assert.equal(r.address.city, 'الرياض');
  assert.equal(r.address.country, 'SA');
  // نتيجة مخزنة: لا طلب جديد لنفس النقطة.
  const before = googleCalls.length;
  await call('GET', '/api/maps/reverse?lat=24.711&lng=46.674');
  assert.equal(googleCalls.length, before);

  // حالة الخرائط في الإدارة.
  const st = (await call('GET', '/api/admin/maps', undefined, owner)).data;
  assert.equal(st.hasKey, true);
  assert.equal(st.googleOk, true);
  assert.equal(st.satellite, true);
  // الإدارة تستطيع إيقاف Google والعودة للخرائط المجانية.
  await call('PUT', '/api/admin/maps', { useGoogle: false }, owner);
  assert.equal((await call('GET', '/api/maps/config')).data.provider, 'osm');
  await call('PUT', '/api/admin/app-config', { mapsUseGoogle: true }, owner);
  assert.equal((await call('GET', '/api/maps/config')).data.provider, 'google');
  await call('PUT', '/api/admin/app-config', { mapsUseGoogle: false }, owner);
  assert.equal((await call('GET', '/api/maps/config')).data.provider, 'osm');
});

test('maps: TomTom provider for individuals (tiles, satellite, search, addresses) and free fallback', async () => {
  const owner = (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data.token;
  const saved = await call('PUT', '/api/admin/keys', { values: { 'tomtom.apiKey': 'TTkeyTEST0000000000000000000000AB' } }, owner);
  assert.equal(saved.status, 200, JSON.stringify(saved.data));
  assert.equal((await call('PUT', '/api/admin/maps', { provider: 'mapbox' }, owner)).status, 400);
  await call('PUT', '/api/admin/maps', { provider: 'tomtom' }, owner);
  const c = (await call('GET', '/api/maps/config')).data;
  assert.equal(c.provider, 'tomtom');
  assert.match(c.tiles.roadmap, /^https:\/\/api\.tomtom\.com\/map\/1\/tile\/basic\/main\/\{z\}\/\{x\}\/\{y\}\.png\?key=TTkey/);
  assert.match(c.tiles.satellite, /tile\/sat\/main/);
  assert.match(c.tiles.satelliteOverlay, /tile\/hybrid\/main/);
  assert.equal(c.maxZoom.satellite, 19);

  const s = (await call('GET', '/api/maps/search?q=' + encodeURIComponent('حديقة') + '&lat=24.7&lng=46.7')).data;
  assert.equal(s.results[0].name, 'حديقة الملك عبدالله');
  assert.equal(s.results[0].lng, 46.74);
  const r = (await call('GET', '/api/maps/reverse?lat=24.66&lng=46.74')).data;
  assert.equal(r.address.district, 'الملز');
  assert.equal(r.address.city, 'الرياض');
  // تعطل TomTom (حصة منتهية): البحث يكمل بالمجاني بدل الخطأ.
  const f = await call('GET', '/api/maps/search?q=' + encodeURIComponent('عطل'));
  assert.equal(f.status, 200);

  const st = (await call('GET', '/api/admin/maps', undefined, owner)).data;
  assert.equal(st.choice, 'tomtom');
  assert.equal(st.provider, 'tomtom');
  assert.equal(st.tomtomOk, true);
  assert.equal(st.hasTomTom, true);
  // تلقائي: Google أولاً إذا مفعّلة، وإلا TomTom.
  await call('PUT', '/api/admin/maps', { provider: 'auto' }, owner);
  assert.equal((await call('GET', '/api/maps/config')).data.provider, 'tomtom');
  await call('PUT', '/api/admin/maps', { provider: 'google' }, owner);
  assert.equal((await call('GET', '/api/maps/config')).data.provider, 'google');
  await call('PUT', '/api/admin/maps', { provider: 'osm' }, owner);
  assert.equal((await call('GET', '/api/maps/config')).data.provider, 'osm');
});

test('listing three-dot menu: hide, show, start and cancel auction', async () => {
  const owner = (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data.token;
  await call('PUT', '/api/admin/app-config', { listingsPaid: false }, owner);
  const u = await loginUser('+966557800001', 'بائع');
  const other = await loginUser('+966557800002', 'زائر');
  const MEDIA = { images: ['https://c.x/1.jpg', 'https://c.x/2.jpg', 'https://c.x/3.jpg', 'https://c.x/4.jpg'], videoUrl: 'https://c.x/v.mp4' };
  const loc = { lat: 24.7, lng: 46.7, district: 'العليا', city: 'الرياض', region: 'منطقة الرياض' };
  const l = (await call('POST', '/api/listings', { ...MEDIA, title: 'جوال للبيع', priceSar: 900, categoryId: 'phones', location: loc }, u.token)).data.listing;
  assert.ok(l && l.id);

  // إخفاء مؤقت: يختفي عن الآخرين ويبقى لصاحبه.
  assert.equal((await call('PATCH', `/api/listings/${l.id}`, { status: 'paused' }, u.token)).status, 200);
  assert.equal((await call('GET', `/api/listings/${l.id}`, undefined, other.token)).status, 404);
  assert.equal((await call('GET', `/api/listings/${l.id}`, undefined, u.token)).status, 200);
  assert.equal((await call('PATCH', `/api/listings/${l.id}`, { status: 'active' }, u.token)).status, 200);
  assert.equal((await call('GET', `/api/listings/${l.id}`, undefined, other.token)).status, 200);

  // رفع للمزاد ثم الإلغاء قبل المزايدات.
  assert.equal((await call('POST', `/api/listings/${l.id}/auction`, { durationHours: 0 }, u.token)).status, 400);
  assert.equal((await call('POST', `/api/listings/${l.id}/auction`, { durationHours: 24, minIncrement: 10 }, other.token)).status, 403);
  const a = await call('POST', `/api/listings/${l.id}/auction`, { durationHours: 24, minIncrement: 10, startPrice: 500 }, u.token);
  assert.equal(a.status, 200, JSON.stringify(a.data));
  assert.equal(a.data.listing.isAuction, true);
  assert.equal((await call('POST', `/api/listings/${l.id}/auction`, { durationHours: 24, minIncrement: 10 }, u.token)).status, 409);
  const c = await call('DELETE', `/api/listings/${l.id}/auction`, undefined, u.token);
  assert.equal(c.status, 200);
  assert.equal(c.data.listing.isAuction, false);
});

test('CV library: several CVs, default CV on apply, public CV appears to employers, invites', async () => {
  const seeker = await loginUser('+966557700081', 'باحث عمل');
  const boss = await loginUser('+966557700082', 'مدير');
  assert.equal((await call('POST', '/api/me/cvs', { fullName: 'ع' }, seeker.token)).status, 400);
  const cv1 = (await call('POST', '/api/me/cvs', { title: 'مبيعات', fullName: 'علي أحمد', headline: 'مندوب مبيعات', category: 'sales', experience: 'junior', skills: ['تفاوض', 'إكسل'], city: 'الرياض' }, seeker.token)).data.cv;
  assert.equal(cv1.isDefault, true);
  const cv2 = (await call('POST', '/api/me/cvs', { title: 'سائق', fullName: 'علي أحمد', headline: 'سائق خاص', category: 'drivers', public: true, showPhone: true }, seeker.token)).data.cv;
  assert.equal(cv2.isDefault, false);
  assert.equal((await call('GET', '/api/me/cvs', undefined, seeker.token)).data.cvs.length, 2);

  // التقديم يرفق السيرة الافتراضية تلقائياً.
  const job = (await call('POST', '/api/jobs', { title: 'مندوب مبيعات ميداني', company: 'شركة', description: 'وظيفة مبيعات ميدانية في الرياض بدوام كامل.', category: 'sales' }, boss.token)).data.job;
  await call('POST', `/api/jobs/${job.id}/apply`, { message: 'أرغب في التقديم على الوظيفة.' }, seeker.token);
  const apps = (await call('GET', `/api/jobs/${job.id}/applications`, undefined, boss.token)).data.applications;
  assert.equal(apps[0].cv.headline, 'مندوب مبيعات');

  // البحث عن موظفين: السيرة العامة فقط، والرقم يظهر لأنه سمح بذلك.
  const list = (await call('GET', '/api/candidates?category=drivers', undefined, boss.token)).data.candidates;
  assert.equal(list.length, 1);
  assert.equal(list[0].id, cv2.id);
  const full = (await call('GET', `/api/candidates/${cv2.id}`, undefined, boss.token)).data.candidate;
  assert.equal(full.phone, '+966557700081');
  assert.equal((await call('GET', `/api/candidates/${cv1.id}`, undefined, boss.token)).status, 404);
  assert.equal((await call('POST', `/api/candidates/${cv2.id}/invite`, { jobId: job.id }, boss.token)).status, 200);
  assert.equal((await call('POST', `/api/candidates/${cv2.id}/invite`, { jobId: job.id }, boss.token)).data.code, 'ALREADY_INVITED');
  // جعل الأولى افتراضية وحذف الثانية.
  await call('PATCH', `/api/me/cvs/${cv2.id}`, { isDefault: true }, seeker.token);
  assert.equal((await call('DELETE', `/api/me/cvs/${cv2.id}`, undefined, seeker.token)).status, 200);
  const left = (await call('GET', '/api/me/cvs', undefined, seeker.token)).data.cvs;
  assert.equal(left.length, 1);
  assert.equal(left[0].isDefault, true);
});

test('profile details: work, education, address, socials, visibility and public CV link', async () => {
  const me = await loginUser('+966557800011', 'سارة');
  const viewer = await loginUser('+966557800012', 'زائر');
  const bad = await call('PATCH', '/api/me/profile', { details: { website: 'http://x.com' } }, me.token);
  assert.equal(bad.status, 400);
  const saved = await call(
    'PATCH',
    '/api/me/profile',
    {
      gender: 'female',
      details: {
        occupation: 'مصممة',
        workplace: 'استوديو',
        education: 'bachelor',
        specialty: 'تصميم جرافيك',
        region: 'منطقة الرياض',
        city: 'الرياض',
        district: 'العليا',
        website: 'https://example.com/me',
        languages: ['العربية', 'الإنجليزية'],
        social: { instagram: '@sara.design', x: 'sara<script>' },
      },
    },
    me.token,
  );
  assert.equal(saved.status, 200, JSON.stringify(saved.data));
  assert.equal(saved.data.profile.details.educationLabel, 'بكالوريوس');
  assert.equal(saved.data.profile.details.social.instagram, 'sara.design');
  assert.equal(saved.data.profile.details.social.x, 'sarascript');
  assert.equal(saved.data.profile.city, 'الرياض');

  let seen = (await call('GET', `/api/users/${me.userId}`, undefined, viewer.token)).data.profile;
  assert.equal(seen.details.occupation, 'مصممة');
  assert.equal(seen.gender, 'female');
  assert.equal(seen.cvId, undefined);

  // سيرة عامة تظهر كرابط في الملف.
  const cv = (await call('POST', '/api/me/cvs', { fullName: 'سارة', headline: 'مصممة جرافيك', public: true }, me.token)).data.cv;
  seen = (await call('GET', `/api/users/${me.userId}`, undefined, viewer.token)).data.profile;
  assert.equal(seen.cvId, cv.id);

  // إخفاء التفاصيل عن الزوار مع بقائها لصاحبها.
  await call('PATCH', '/api/me/profile', { details: { ...saved.data.profile.details, visible: false } }, me.token);
  seen = (await call('GET', `/api/users/${me.userId}`, undefined, viewer.token)).data.profile;
  assert.equal(seen.details, undefined);
  const mine = (await call('GET', '/api/me/profile', undefined, me.token)).data.profile;
  assert.equal(mine.details.occupation, 'مصممة');
});

test('moderator listing edit permission: edit fields, cancel auction, delete', async () => {
  const owner = (await call('POST', '/api/admin/login', { username: 'boss', password: 'S3cure!pass' })).data.token;
  const seller = await loginUser('+966557800021', 'بائع ثاني');
  const MEDIA = { images: ['https://c.x/1.jpg', 'https://c.x/2.jpg', 'https://c.x/3.jpg', 'https://c.x/4.jpg'], videoUrl: 'https://c.x/v.mp4' };
  const loc = { lat: 24.7, lng: 46.7, district: 'العليا', city: 'الرياض', region: 'منطقة الرياض' };
  const l = (await call('POST', '/api/listings', { ...MEDIA, title: 'كنب مستعمل', priceSar: 500, categoryId: 'furniture', location: loc }, seller.token)).data.listing;
  const edited = await call('PATCH', `/api/admin/listings/${l.id}`, { title: 'كنب مستعمل نظيف', priceSar: 450 }, owner);
  assert.equal(edited.status, 200, JSON.stringify(edited.data));
  assert.equal(edited.data.listing.title, 'كنب مستعمل نظيف');
  assert.equal(edited.data.listing.priceSar, 450);
  assert.equal((await call('POST', `/api/listings/${l.id}/auction`, { durationHours: 24, minIncrement: 10 }, seller.token)).status, 200);
  assert.equal((await call('DELETE', `/api/admin/listings/${l.id}/auction`, undefined, owner)).status, 200);
  assert.equal((await call('DELETE', `/api/admin/listings/${l.id}`, undefined, owner)).status, 200);
  assert.equal((await call('GET', `/api/listings/${l.id}`)).status, 404);

  // الإدارة: السير العامة وإخفاء المخالفة عن أصحاب العمل.
  const cvs = (await call('GET', '/api/admin/cvs?public=1', undefined, owner)).data;
  assert.ok(cvs.cvs.length >= 1);
  const target = cvs.cvs[0];
  assert.equal((await call('PATCH', `/api/admin/cvs/${target.id}`, { public: false }, owner)).data.cv.public, false);
  assert.equal((await call('GET', `/api/candidates/${target.id}`, undefined, seller.token)).status, 404);
});
