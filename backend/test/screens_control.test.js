'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { SCHEMA, FIELDS, PERM_BY_KEY } = require('../appearance_schema');
const catalog = require('../control_catalog.json');

test('خانات المشاوير والطلبات والتعليقات والدخول في الاستوديو بصلاحياتها وبلا تكرار', () => {
  for (const [id, perm, some] of [['rides', 'appearance.home', 'trackCar'], ['orders', 'appearance.home', 'ordPhoto'], ['market', 'appearance.home', 'cmFace'], ['login', 'appearance.login', 'lgQuick']]) {
    const group = SCHEMA.find((g) => g.id === id);
    assert.ok(group.fields.some((f) => f.key === `fine.${some}`), id);
    for (const f of group.fields) assert.equal(PERM_BY_KEY[f.key], perm);
    // لا اسمان متطابقان في القسم نفسه.
    const names = group.fields.map((f) => `${f.section}|${f.label}`);
    assert.equal(new Set(names).size, names.length, id);
  }
  assert.equal(new Set(FIELDS.map((f) => f.key)).size, FIELDS.length);
});

test('قوائم الترتيب الجديدة لها عناوين، وما يحتاجه الطلب لا يُخفى', () => {
  const must = { 'track.sections': ['codes', 'driver', 'summary'], 'ride.sections': ['details', 'vehicles'], 'job.parts': ['route', 'customer', 'store'], 'order.parts': ['items', 'total', 'actions'], 'trip.parts': ['route', 'cost', 'actions'], 'login.sections': ['tabs', 'card'], 'login.quick': ['guest'], 'auction.sections': ['figures', 'bid'] };
  for (const [id, ids] of Object.entries(must)) {
    const l = catalog.layouts[id];
    assert.match(l.title, /[\u0600-\u06FF]/, id);
    for (const x of ids) assert.equal(l.items.find((i) => i.id === x).locked, true, `${id}.${x}`);
  }
});
