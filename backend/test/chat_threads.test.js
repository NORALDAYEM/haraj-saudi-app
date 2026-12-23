'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');

const T = require('./helpers').start('chatthreads');
const { call, loginUser, owner, store } = T;
const { createChatThreads } = require('../chat_threads');
const user = (n) => loginUser(`+96655820${String(n).padStart(4, '0')}`, `مستخدم ${n}`);
const is = (r, status, code) => {
  assert.equal(r.status, status, JSON.stringify(r.data));
  if (code) assert.equal(r.data.code, code);
  return r.data;
};
const LOC = { lat: 24.7, lng: 46.6, city: 'الرياض', region: 'الرياض', district: 'العليا' };
const post = async (token, title) =>
  is(await call('POST', '/api/listings', { images: [1, 2, 3, 4].map((i) => `https://cdn.example.com/${i}.jpg`), videoUrl: 'https://cdn.example.com/v.mp4', title, description: 'وصف', priceSar: 100, categoryId: 'furniture', location: LOC, condition: 'مستعمل' }, token), 201).listing;
const set = async (changes) => is(await call('PUT', '/api/admin/control', { changes }, await owner()), 200);
const ask = async (l, text, token) => is(await call('POST', '/api/chats', { listingId: l.id, text }, token), 201);
const chats = async (token) => is(await call('GET', '/api/chats', undefined, token), 200).chats;
const read = async (id, token) => is(await call('GET', `/api/chats/${id}/messages`, undefined, token), 200).messages;
const ago = (days) => new Date(Date.now() - days * 86400000).toISOString();

test('one chat per person: every listing is asked about in the same chat, on its own card', async () => {
  const [s, b, x] = [await user(1), await user(2), await user(3)];
  const [sofa, car, hers] = [await post(s.token, 'كنب'), await post(s.token, 'سيارة'), await post(b.token, 'جوال')];
  const first = await ask(sofa, 'متوفر؟', b.token);
  const second = await ask(car, 'كم الحد؟', b.token);
  assert.equal(second.chat.id, first.chat.id);
  assert.equal(second.message.listing.id, car.id);
  assert.equal((await ask(car, 'والموديل؟', b.token)).message.listing, null, 'same listing: the card is not repeated');
  // البائع يسأل عن إعلان المشتري: المحادثة نفسها، ودور كل طرف حسب الإعلان.
  const back = await ask(hers, 'جوالك متوفر؟', s.token);
  assert.deepEqual([back.chat.id, back.chat.iAmSeller, back.message.listing.id], [first.chat.id, false, hers.id]);
  const mine = await chats(b.token);
  assert.deepEqual([mine.length, mine[0].iAmSeller, mine[0].listingTitle, mine[0].unread], [1, true, 'جوال', 1]);
  is(await call('POST', `/api/users/${s.userId}/follow`, {}, b.token), 200);
  assert.equal(is(await call('POST', '/api/chats/direct', { userId: s.userId }, b.token), 200).chat.id, first.chat.id);
  assert.deepEqual((await read(first.chat.id, b.token)).filter((m) => m.listing).map((m) => m.listing.title), ['كنب', 'سيارة', 'جوال']);
  const stranger = await post(x.token, 'غريب');
  const sent = is(await call('POST', `/api/chats/${first.chat.id}/messages`, { text: 'x', listingId: stranger.id }, b.token), 201);
  assert.equal(sent.message.listing, null, 'a third person listing never becomes the topic');
  assert.equal(is(await call('POST', `/api/chats/${first.chat.id}/messages`, { text: 'y', listingId: sofa.id }, b.token), 201).message.listing.id, sofa.id);
});

test('unread messages can be unsent by their sender only; read ones cannot', async () => {
  const [s, b, x] = [await user(4), await user(5), await user(6)];
  const { chat, message } = await ask(await post(s.token, 'طاولة'), 'رسالة خاطئة', b.token);
  const url = `/api/chats/${chat.id}/messages/`;
  is(await call('DELETE', url + message.id), 401);
  is(await call('DELETE', url + message.id, undefined, x.token), 404);
  is(await call('DELETE', url + message.id, undefined, s.token), 403, 'FORBIDDEN');
  const bell = () => store.notifications.filter((n) => n.kind === 'chat' && n.audience === s.userId && n.body === 'رسالة خاطئة').length;
  assert.equal(bell(), 1);
  is(await call('DELETE', url + message.id, undefined, b.token), 200);
  assert.equal(bell(), 0);
  assert.equal((await read(chat.id, s.token)).length, 0);
  const next = is(await call('POST', `/api/chats/${chat.id}/messages`, { text: 'مقروءة' }, b.token), 201).message;
  await read(chat.id, s.token);
  is(await call('DELETE', url + next.id, undefined, b.token), 409, 'MESSAGE_READ');
  await set({ 'chat.deleteMessage': false });
  is(await call('DELETE', url + next.id, undefined, b.token), 403, 'FEATURE_DISABLED');
  await set({ 'chat.deleteMessage': true });
});

test('deleting a chat clears my side only, and a new message brings it back empty', async () => {
  const [s, b, x] = [await user(7), await user(8), await user(9)];
  const { chat } = await ask(await post(s.token, 'مكتب'), 'قديمة', b.token);
  is(await call('DELETE', `/api/chats/${chat.id}`), 401);
  is(await call('DELETE', `/api/chats/${chat.id}`, undefined, x.token), 404);
  is(await call('DELETE', `/api/chats/${chat.id}`, undefined, b.token), 200);
  assert.equal((await chats(b.token)).length, 0);
  assert.equal((await chats(s.token))[0].lastMessage.text, 'قديمة');
  is(await call('POST', `/api/chats/${chat.id}/messages`, { text: 'رد' }, s.token), 201);
  assert.deepEqual((await read(chat.id, b.token)).map((m) => m.text), ['رد']);
  assert.equal((await chats(b.token)).length, 1);
  for (const u of [s, b]) is(await call('DELETE', `/api/chats/${chat.id}`, undefined, u.token), 200);
  assert.equal(store.chats[chat.id].messages.length, 0, 'gone for good once both deleted it');
});

test('auto delete: mine by my choice and never an unread one; the admin limit applies to all', async () => {
  const [s, b] = [await user(10), await user(11)];
  const { chat } = await ask(await post(s.token, 'رفوف'), 'قديمة', b.token);
  is(await call('PATCH', '/api/chats/settings', { autoDeleteDays: 7 }), 401);
  is(await call('PATCH', '/api/chats/settings', { autoDeleteDays: 5 }, b.token), 400);
  is(await call('POST', `/api/chats/${chat.id}/messages`, { text: 'رد لم يُقرأ' }, s.token), 201);
  for (const m of store.chats[chat.id].messages) m.at = ago(10);
  is(await call('PATCH', '/api/chats/settings', { autoDeleteDays: 7 }, b.token), 200);
  assert.equal(is(await call('GET', '/api/chats', undefined, b.token), 200).settings.autoDeleteDays, 7);
  assert.deepEqual((await read(chat.id, b.token)).map((m) => m.text), ['رد لم يُقرأ']);
  assert.equal((await read(chat.id, s.token)).length, 2);
  await set({ 'chat.autoDeleteUser': false });
  is(await call('PATCH', '/api/chats/settings', { autoDeleteDays: 0 }, b.token), 403, 'FEATURE_DISABLED');
  const get = { 'chat.autoDeleteUser': false, 'chat.autoDeleteDays': 9 };
  createChatThreads({ store, control: { get: (k) => get[k] }, listingCard: (l) => l }).sweep();
  assert.equal(store.chats[chat.id].messages.length, 0);
  assert.equal((await chats(s.token)).length, 0);
  await set({ 'chat.autoDeleteUser': true });
});

test('old per-listing chats merge into one without losing a message, and old ids still open', () => {
  const m = (id, from, day) => ({ id, from, text: id, at: ago(day), readBy: [from] });
  const old = {
    listings: { L1: { id: 'L1', title: 'أ' }, L2: { id: 'L2', title: 'ب' } },
    users: {},
    notifications: [{ kind: 'chat', ref: 'C1' }, { kind: 'admin', ref: 'C1' }],
    chats: {
      C1: { id: 'C1', listingId: 'L1', buyerId: 'u1', sellerId: 'u2', createdAt: ago(9), updatedAt: ago(1), messages: [m('a', 'u1', 9), m('c', 'u1', 1)] },
      C2: { id: 'C2', listingId: 'L2', buyerId: 'u2', sellerId: 'u1', createdAt: ago(5), updatedAt: ago(5), messages: [m('b', 'u2', 5)] },
      C3: { id: 'C3', listingId: 'L1', buyerId: 'u3', sellerId: 'u2', createdAt: ago(2), updatedAt: ago(2), messages: [m('z', 'u3', 2)] },
    },
  };
  const t = createChatThreads({ store: old, control: { get: () => 0 }, listingCard: (l) => ({ id: l.id }) });
  assert.equal(t.migrate(), 3);
  assert.equal(Object.keys(old.chats).length, 2);
  const one = t.find('C1');
  assert.equal(one, t.find('C2'));
  assert.deepEqual(one.messages.map((x) => [x.id, x.listing.id]), [['a', 'L1'], ['b', 'L2'], ['c', 'L1']]);
  assert.deepEqual([one.listingId, one.buyerId, one.createdAt.slice(0, 10)], ['L1', 'u1', ago(9).slice(0, 10)]);
  assert.deepEqual(old.notifications.map((n) => n.ref), [one.id, 'C1']);
  assert.equal(t.migrate(), 0, 'runs once');
});
