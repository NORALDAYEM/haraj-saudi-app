const { test } = require('node:test');
const assert = require('node:assert/strict');

const T = require('./helpers').start('guard');
const { call, owner, makeAdmin, loginUser, store, PASSWORD } = T;
const { parseIps, withinHours } = require('../admin_guard');
const is = (r, status, code) => {
  assert.equal(r.status, status, JSON.stringify(r.data));
  if (code) assert.equal(r.data.code, code);
  return r.data;
};
let seq = 0;
const login = (username, body = {}, headers = {}) => call('POST', '/api/admin/login', { username, password: PASSWORD, ...body }, undefined, { 'x-forwarded-for': `10.7.0.${(seq += 1)}`, ...headers });
const me = (token, headers) => call('GET', '/api/admin/me', undefined, token, headers);
const set = async (changes, token) => call('PUT', '/api/admin/control', { changes }, token || (await owner()));
const DEV = (n) => ({ deviceId: `device-0000000000-${n}`, deviceName: `جوال ${n}` });

test('ip list and hours parsing', () => {
  assert.equal(parseIps('').count, 0);
  assert.equal(parseIps('10.0.0.1\n192.168.0.0/16, 2001:db8::/32').count, 3);
  for (const bad of ['10.0.0', '10.0.0.1/33', '10.0.0.1/8/8', 'office', '10.0.0.1/']) assert.ok(parseIps(bad).error, bad);
  const at = (h) => Date.UTC(2026, 0, 1, h - 3 < 0 ? h + 21 : h - 3);
  assert.ok(withinHours(0, 24, at(5)) && withinHours(9, 9, at(5)));
  assert.ok(withinHours(9, 17, at(9)) && !withinHours(9, 17, at(17)));
  assert.ok(withinHours(16, 2, at(1)) && withinHours(16, 2, at(16)) && !withinHours(16, 2, at(3)));
});

test('new devices wait for approval; blocking one ends its session at once', async () => {
  const early = await makeAdmin('dev', ['users.view']);
  is(await call('GET', '/api/admin/devices', undefined, early), 403);
  is(await set({ 'adminApp.deviceApproval': true }), 200);
  try {
    is(await me(early), 401, 'ADMIN_DEVICE_REQUIRED');
    is(await login('dev'), 403, 'ADMIN_DEVICE_REQUIRED');
    is(await login('dev', DEV(1)), 403, 'ADMIN_DEVICE_PENDING');
    is(await login('dev', { ...DEV(1), password: 'wrong-pass-1' }), 401);
    const list = is(await call('GET', '/api/admin/devices', undefined, await owner()), 200).devices;
    const d = list.find((x) => x.username === 'dev');
    assert.deepEqual([d.status, d.deviceName], ['pending', 'جوال 1']);
    const url = `/api/admin/devices/dev/${d.id}`;
    is(await call('PATCH', url, { status: 'weird' }, await owner()), 400);
    is(await call('PATCH', url, { status: 'approved' }, await owner()), 200);
    const { token } = is(await login('dev', DEV(1)), 200);
    is(await me(token), 200);
    is(await call('PATCH', url, { status: 'blocked' }, await owner()), 200);
    is(await me(token), 401, 'ADMIN_DEVICE_REVOKED');
    is(await login('dev', DEV(1)), 403, 'ADMIN_DEVICE_BLOCKED');
    // المالك لا يُقفل عليه.
    is(await login('boss'), 200);
  } finally {
    await set({ 'adminApp.deviceApproval': false });
  }
});
test('networks, browser, device limit and single session', async () => {
  const t = await makeAdmin('net', ['users.view']);
  is(await set({ 'adminApp.ipAllow': 'bad ip' }), 400);
  is(await set({ 'adminApp.ipAllow': '203.0.113.0/24' }), 200);
  is(await me(t), 403, 'ADMIN_IP_DENIED');
  is(await me(t, { 'x-forwarded-for': '203.0.113.9' }), 200);
  is(await me(await owner()), 200);
  is(await set({ 'adminApp.ipAllow': '', 'adminApp.web': false }), 200);
  is(await login('net', {}, { origin: 'https://example.test' }), 403, 'ADMIN_WEB_OFF');
  is(await login('net'), 200);
  is(await set({ 'adminApp.web': true, 'adminApp.maxDevices': 1 }), 200);
  is(await login('net', DEV(5)), 200);
  is(await login('net', DEV(6)), 403, 'ADMIN_DEVICE_LIMIT');
  is(await set({ 'adminApp.maxDevices': 0, 'adminApp.singleSession': true }), 200);
  const first = is(await login('net', DEV(5)), 200).token;
  const second = is(await login('net', DEV(6)), 200).token;
  is(await me(first), 401);
  is(await me(second), 200);
  is(await set({ 'adminApp.singleSession': false }), 200);
});

test('staff portal can be closed; the user stays signed in to the app', async () => {
  const u = await loginUser('+966558200001', 'مشرف');
  store.users[u.userId].moderator = { active: true, permissions: ['reports.view'], permsVersion: 6 };
  is(await call('GET', '/api/admin/reports', undefined, u.token), 200);
  is(await set({ 'adminApp.staffPortal': false }), 200);
  is(await call('GET', '/api/admin/reports', undefined, u.token), 403, 'STAFF_PORTAL_OFF');
  is(await call('GET', '/api/me/blocks', undefined, u.token), 200);
  is(await set({ 'adminApp.staffPortal': true }), 200);
});

test('who can change what: security, identity and the owner exemption are separate', async () => {
  const sec = await makeAdmin('sec', ['adminApp.security']);
  const brand = await makeAdmin('brand', ['adminApp.identity']);
  is(await set({ 'adminApp.idleMinutes': 10 }, sec), 200);
  is(await set({ 'adminApp.title': 'x' }, sec), 403);
  is(await set({ 'adminApp.ownerExempt': false }, sec), 403);
  is(await set({ 'adminApp.title': 'إدارة سوقي', 'adminApp.accent': 'EC4899' }, brand), 200);
  is(await set({ 'adminApp.web': false }, brand), 403);
  const pub = is(await call('GET', '/api/public/admin-app'), 200);
  assert.deepEqual([pub.title, pub.accent, pub.idleMinutes], ['إدارة سوقي', 'EC4899', 10]);
  assert.ok(!/ipAllow|maxDevices|deviceApproval/.test(JSON.stringify(pub)));
});
