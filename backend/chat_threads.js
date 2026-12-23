'use strict';
// محادثة واحدة لكل شخصين. الإعلان «موضوع» يتغير داخلها، وتحمله الرسالة ليعرف الطرف الآخر عمّ يُسأل.
const crypto = require('crypto');
const { own } = require('./safe');

const AUTO_DAYS = [0, 1, 7, 30, 90];
const DAY = 86400000;

function createChatThreads({ store, control, listingCard }) {
  const iso = () => new Date().toISOString();
  const pairOf = (a, b) => [String(a), String(b)].sort();
  const idFor = (a, b) => 'D' + crypto.createHash('sha256').update(`direct|${pairOf(a, b).join('|')}`).digest('hex').slice(0, 20);

  /** بالمعرّف الحالي، أو بمعرّف محادثة قديمة دُمجت فيها (إشعار سابق أو نسخة قديمة من التطبيق). */
  const find = (id) => own(store.chats, id) || (id && Object.values(store.chats).find((t) => (t.aliases || []).includes(id))) || null;
  const between = (a, b) => own(store.chats, idFor(a, b));

  function open(a, b) {
    const id = idFor(a, b);
    if (!own(store.chats, id)) {
      const [x, y] = pairOf(a, b);
      store.chats[id] = { id, direct: true, listingId: null, listingTitle: '', buyerId: x, sellerId: y, createdAt: iso(), updatedAt: iso(), messages: [] };
    }
    return store.chats[id];
  }

  /** الإعلان المقصود الآن. صاحبه هو البائع أياً كان من بدأ المحادثة. */
  function setTopic(t, l) {
    const other = t.buyerId === l.userId ? t.sellerId : t.buyerId;
    Object.assign(t, { direct: false, listingId: l.id, listingTitle: l.title, sellerId: l.userId, buyerId: other });
  }

  const visible = (t, uid) => t.messages.filter((m) => !(m.hiddenFor || []).includes(uid));
  const listed = (t, uid) => !(t.hidden || []).includes(uid);
  const show = (t, uid) => {
    t.hidden = (t.hidden || []).filter((x) => x !== uid);
  };

  /** يخفي رسائل عن أحد الطرفين، وما أخفاه الاثنان يُحذف نهائياً. */
  function hide(t, uid, match = () => true) {
    let n = 0;
    for (const m of visible(t, uid)) {
      if (!match(m)) continue;
      m.hiddenFor = [...(m.hiddenFor || []), uid];
      n += 1;
    }
    if (!n) return 0;
    t.messages = t.messages.filter((m) => ![t.buyerId, t.sellerId].every((x) => (m.hiddenFor || []).includes(x)));
    return n;
  }

  /** حذف المحادثة من عندي فقط. رسالة جديدة تعيدها بلا القديم. */
  function clear(t, uid) {
    hide(t, uid);
    t.hidden = [...new Set([...(t.hidden || []), uid])];
    store.notifications = (store.notifications || []).filter((n) => !(n.kind === 'chat' && n.ref === t.id && n.audience === uid));
  }

  const isRead = (m) => (m.readBy || []).some((u) => u !== m.from);

  /** سحب رسالة لم تُقرأ: تختفي عند الطرفين مع إشعارها في الجرس. */
  function unsend(t, m) {
    t.messages = t.messages.filter((x) => x !== m);
    if (m.nid) store.notifications = (store.notifications || []).filter((n) => n.id !== m.nid);
  }

  const autoDays = (uid) => {
    const d = (own(store.users, uid) || {}).chatAutoDays;
    return control.get('chat.autoDeleteUser') && AUTO_DAYS.includes(d) ? d : 0;
  };

  /** الحذف التلقائي: مدة الإدارة تحذف من الطرفين، ومدة المستخدم تحذف من عنده ما أرسله أو قرأه. */
  function sweep(only = null) {
    const now = Date.now();
    const all = control.get('chat.autoDeleteDays');
    let changed = 0;
    for (const t of Object.values(store.chats)) {
      const sides = [t.buyerId, t.sellerId];
      if (only && !sides.includes(only)) continue;
      const older = (m, days) => now - Date.parse(m.at) > days * DAY;
      const had = sides.map((uid) => visible(t, uid).length);
      if (all > 0) {
        const keep = t.messages.filter((m) => !older(m, all));
        changed += t.messages.length - keep.length;
        t.messages = keep;
      }
      for (const uid of sides) {
        const days = (!only || only === uid) && autoDays(uid);
        if (days) changed += hide(t, uid, (m) => older(m, days) && (m.from === uid || (m.readBy || []).includes(uid)));
      }
      sides.forEach((uid, i) => {
        if (had[i] && !visible(t, uid).length) t.hidden = [...new Set([...(t.hidden || []), uid])];
      });
      // محادثة فارغة حذفها الطرفان.
      if (!t.messages.length && sides.every((uid) => !listed(t, uid)) && now - Date.parse(t.updatedAt) > DAY) {
        delete store.chats[t.id];
        changed += 1;
      }
    }
    return changed;
  }

  /** يدمج المحادثات القديمة (واحدة لكل إعلان) في محادثة واحدة لكل شخصين، دون فقد رسالة. */
  function migrate() {
    const groups = new Map();
    for (const t of Object.values(store.chats)) {
      if (!t || !t.buyerId || !t.sellerId || !Array.isArray(t.messages)) continue;
      const id = idFor(t.buyerId, t.sellerId);
      groups.set(id, [...(groups.get(id) || []), t]);
    }
    const moved = new Map();
    for (const [id, list] of groups) {
      if (list.length === 1 && list[0].id === id) continue;
      list.sort((a, b) => String(a.updatedAt).localeCompare(String(b.updatedAt)));
      const topic = list.filter((t) => !t.direct && t.listingId).at(-1) || list.at(-1);
      const rows = list.flatMap((t) => t.messages.map((m) => ({ t, m }))).sort((a, b) => Date.parse(a.m.at) - Date.parse(b.m.at));
      // عند الانتقال من إعلان لآخر تحمل الرسالة إعلانها، فيبقى واضحاً عمّ كان السؤال.
      let prev = '';
      for (const { t, m } of rows) {
        const l = t.direct ? null : own(store.listings, t.listingId);
        if (l && prev !== l.id && !m.listing) m.listing = listingCard(l);
        prev = t.direct ? '' : t.listingId;
      }
      const aliases = [...new Set(list.flatMap((t) => [t.id, ...(t.aliases || [])]))].filter((x) => x !== id);
      const merged = {
        ...topic,
        id,
        aliases,
        createdAt: list.map((t) => String(t.createdAt)).sort()[0],
        updatedAt: list.at(-1).updatedAt,
        messages: rows.map((r) => r.m),
        hidden: [topic.buyerId, topic.sellerId].filter((uid) => list.every((t) => !listed(t, uid))),
      };
      for (const t of list) delete store.chats[t.id];
      store.chats[id] = merged;
      for (const a of aliases) moved.set(a, id);
    }
    if (moved.size) for (const n of store.notifications || []) if (n.kind === 'chat' && moved.has(n.ref)) n.ref = moved.get(n.ref);
    return moved.size;
  }

  return { find, between, open, setTopic, visible, listed, show, clear, isRead, unsend, sweep, migrate, autoDays };
}

module.exports = { createChatThreads, AUTO_DAYS };
