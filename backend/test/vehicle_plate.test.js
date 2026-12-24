'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const T = require('./helpers').start('vehicle-plate');
const { call, loginUser, owner, store } = T;
const { cleanPlate, SERVICE_VEHICLES } = require('../ride_pricing');

const doc = `https://haraj.test/api/media/${'a'.repeat(32)}`;
const docs = Object.fromEntries(['car_photo', 'istimara', 'license', 'id_photo'].map((k) => [k, doc]));

test('plate: digits are unified and a plate without digits is refused', () => {
  assert.equal(cleanPlate(' أ ب ح  ١٢٣٤ '), 'أ ب ح 1234');
  assert.equal(cleanPlate('ABC<b>12'), 'ABCb12');
  assert.equal(cleanPlate('أ ب ح'), '');
  assert.equal(cleanPlate(null), '');
});

test('driver on a motorcycle: plate and its country are saved, and it serves parcels only', async () => {
  const u = await loginUser('+966558300001');
  const apply = (plate) => call('POST', '/api/partner/apply', { type: 'driver', businessName: 'مندوب', docs, vehicle: { kind: 'motorcycle', plate } }, u.token);
  assert.equal((await apply('بدون')).status, 400);
  const ok = await apply('أ ب ١٢٣');
  assert.equal(ok.status, 201, JSON.stringify(ok.data));
  const v = store.partners[u.userId].vehicle;
  assert.deepEqual([v.kind, v.plate, v.country], ['motorcycle', 'أ ب 123', 'SA']);
  assert.ok(SERVICE_VEHICLES.parcel.includes('motorcycle'));
  assert.ok(!SERVICE_VEHICLES.ride.includes('motorcycle'));
});
