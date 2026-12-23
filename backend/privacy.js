'use strict';
// خصوصية الملف الشخصي: ما يختاره المستخدم، وافتراضه من الإدارة. كل مسار يسأل allows() قبل أن يعرض أو ينفّذ.
const AUDIENCES = ['everyone', 'followers', 'friends', 'nobody'];
const OPEN_CLOSED = ['everyone', 'nobody'];
const FIELDS = {
  follow: OPEN_CLOSED,
  followers: AUDIENCES,
  following: AUDIENCES,
  details: AUDIENCES,
  stats: AUDIENCES,
  message: AUDIENCES,
  friend: OPEN_CLOSED,
  poke: AUDIENCES,
};

function createPrivacy({ store, control }) {
  const has = (map, a, b) => Boolean(map && Array.isArray(map[a]) && map[a].includes(b));
  const user = (uid) => (Object.prototype.hasOwnProperty.call(store.users, uid) ? store.users[uid] : null);

  /** الإعدادات الفعلية: اختيار المستخدم إن سمحت الإدارة، وإلا الافتراضي. */
  function of(uid) {
    const u = user(uid);
    const mine = (control.get('privacy.userControl') && u && u.privacy) || {};
    const out = {};
    for (const [k, options] of Object.entries(FIELDS)) out[k] = options.includes(mine[k]) ? mine[k] : control.get(`privacy.${k}`);
    out.readReceipts = control.get('chat.readReceipts') && mine.readReceipts !== false;
    return out;
  }

  function allows(uid, field, viewerId) {
    if (viewerId === uid) return true;
    switch (of(uid)[field]) {
      case 'everyone':
        return true;
      case 'followers':
        return Boolean(viewerId) && (has(store.follows, viewerId, uid) || has(store.friendships, uid, viewerId));
      case 'friends':
        return Boolean(viewerId) && has(store.friendships, uid, viewerId);
      default:
        return false;
    }
  }

  /** يتحقق من التعديل ثم يحفظه كاملاً، أو يعيد نص الخطأ بلا تعديل. */
  function set(u, raw) {
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return 'إعدادات الخصوصية غير صحيحة.';
    const next = { ...(u.privacy || {}) };
    for (const [k, v] of Object.entries(raw)) {
      if (k === 'readReceipts' ? typeof v !== 'boolean' : !Object.prototype.hasOwnProperty.call(FIELDS, k) || !FIELDS[k].includes(v)) return 'إعدادات الخصوصية غير صحيحة.';
      next[k] = v;
    }
    u.privacy = next;
    return null;
  }

  /** إيصالات القراءة متبادلة: من أوقفها لا يُرى ولا يرى. */
  const receipts = (a, b) => of(a).readReceipts && of(b).readReceipts;

  /** ما يستطيعه الزائر في هذا الملف، لتُظهر الواجهة المتاح فقط. */
  const can = (uid, viewerId) => Object.fromEntries(Object.keys(FIELDS).map((k) => [k, allows(uid, k, viewerId)]));

  return { of, allows, set, receipts, can };
}

module.exports = { createPrivacy, FIELDS, AUDIENCES };
