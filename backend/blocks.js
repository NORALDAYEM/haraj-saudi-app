'use strict';
const { own } = require('./safe');
const { apart } = require('./test_accounts');
// الحظر بين المستخدمين: يلغي الصداقة وطلباتها والمتابعة في الاتجاهين، ويخفي عن الطرفين
// الإعلانات والتعليقات والملف الشخصي والمحادثات والوظائف، ويمنع أي تواصل جديد.
const { str, events } = require('./admin');

const listOf = (store, uid) => {
  const m = store.blocks && typeof store.blocks === 'object' ? store.blocks : {};
  return Array.isArray(m[uid]) ? m[uid] : [];
};

/** هل بين المستخدمين حظر (من أي طرف)؟ */
function isBlocked(store, a, b) {
  // حسابات التجربة لا تلتقي بغيرها، ولو كان الناظر زائراً.
  if (apart(store, a, b)) return true;
  if (!a || !b || a === b) return false;
  return listOf(store, a).includes(b) || listOf(store, b).includes(a);
}

/** من حظرهم المستخدم ومن حظروه: مجموعة واحدة لإخفاء كل ما يخصهم. */
function hiddenFor(store, uid) {
  const out = new Set();
  const has = out.has.bind(out);
  out.has = (id) => has(id) || apart(store, uid, id);
  if (!uid) return out;
  for (const id of listOf(store, uid)) out.add(id);
  const m = store.blocks && typeof store.blocks === 'object' ? store.blocks : {};
  for (const [blocker, list] of Object.entries(m)) {
    if (Array.isArray(list) && list.includes(uid)) out.add(blocker);
  }
  return out;
}

const BLOCKED_ERROR = { error: 'لا يمكن التواصل مع هذا المستخدم.', code: 'BLOCKED' };

function registerBlockRoutes(app, { store, saveStore, requireAppKey, adminApi, control }) {
  const { requireUser } = adminApi;
  const ensure = () => {
    store.blocks = store.blocks && typeof store.blocks === 'object' ? store.blocks : {};
  };
  ensure();
  events.on('store.loaded', ensure);

  function cutTies(a, b) {
    const without = (arr, x) => (Array.isArray(arr) ? arr.filter((y) => y !== x) : arr);
    if (store.friendships) {
      store.friendships[a] = without(store.friendships[a], b);
      store.friendships[b] = without(store.friendships[b], a);
    }
    for (const r of Object.values(store.friendRequests || {})) {
      if ((r.from === a && r.to === b) || (r.from === b && r.to === a)) delete store.friendRequests[r.id];
    }
    if (store.follows) {
      store.follows[a] = without(store.follows[a], b);
      store.follows[b] = without(store.follows[b], a);
    }
  }

  app.post('/api/users/:id/block', requireAppKey, requireUser, (req, res) => {
    const me = req.user.userId;
    const target = str(req.params.id, 64);
    if (target === me) return res.status(400).json({ error: 'لا يمكنك حظر نفسك.', code: 'INVALID_INPUT' });
    if (!own(store.users, target)) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    const list = listOf(store, me);
    if (list.length >= control.get('blocks.max')) return res.status(429).json({ error: 'وصلت للحد الأقصى من المحظورين.', code: 'LIMIT' });
    store.blocks[me] = [...new Set([...list, target])];
    cutTies(me, target);
    saveStore(store);
    res.json({ ok: true, blocked: true });
  });

  app.delete('/api/users/:id/block', requireAppKey, requireUser, (req, res) => {
    const me = req.user.userId;
    const target = str(req.params.id, 64);
    store.blocks[me] = listOf(store, me).filter((x) => x !== target);
    saveStore(store);
    res.json({ ok: true, blocked: false });
  });

  app.get('/api/me/blocks', requireAppKey, requireUser, (req, res) => {
    const users = listOf(store, req.user.userId)
      .map((id) => {
        const u = (store.users || {})[id];
        return u ? { id, name: u.name || 'مستخدم حراج', avatarUrl: u.avatarUrl || '' } : null;
      })
      .filter(Boolean);
    res.json({ ok: true, users });
  });
}

module.exports = { registerBlockRoutes, isBlocked, hiddenFor, BLOCKED_ERROR };
