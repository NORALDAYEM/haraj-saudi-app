'use strict';
// حسابات التجربة: مستخدم تختاره الإدارة يأخذ أربعة حسابات (عميل وسائق وتاجر ومطعم) ويتنقل بينها من تطبيقه.
// حساباته عالم وحدها: لا يراها المستخدمون، ولا تصل طلباتها لسائق أو متجر حقيقي، ولا تصلها طلبات حقيقية.
const crypto = require('crypto');
const { own } = require('./safe');

const ROLES = { customer: 'عميل', driver: 'سائق', merchant: 'تاجر', restaurant: 'مطعم' };
const ERROR = { error: 'هذا العنصر خارج حسابات التجربة.', code: 'TEST_ONLY' };

/** صاحب مجموعة التجربة، أو فارغ للحساب الحقيقي. */
const groupOf = (store, uid) => {
  const u = uid ? own(store.users || {}, uid) : null;
  return (u && u.test && u.test.owner) || '';
};
/** حسابان لا يلتقيان: أحدهما تجربة والآخر خارج مجموعته. الزائر مثل أي مستخدم حقيقي. */
const apart = (store, a, b) => groupOf(store, a) !== groupOf(store, b);

const idFor = (ownerId, role) => `test_${role}_${crypto.createHash('sha256').update(String(ownerId)).digest('hex').slice(0, 16)}`;
const personasOf = (store, ownerId) => Object.keys(ROLES).map((r) => own(store.users, idFor(ownerId, r))).filter((u) => u && u.test && u.test.owner === ownerId);

/** يرفض أي إجراء من حساب تجربة على عنصر حقيقي أو العكس، بحسب صاحب العنصر في المسار أو الطلب. */
function guard(store, user, path, body) {
  const b = body && typeof body === 'object' ? body : {};
  const m = /^\/api\/(listings|users|jobs)\/([^/]+)/i.exec(path);
  const id = m ? decodeURIComponent(m[2]) : '';
  const box = m && { listings: store.listings, jobs: store.jobs }[m[1].toLowerCase()];
  const listing = b.listingId ? own(store.listings || {}, String(b.listingId)) : null;
  const ownerId = m && m[1].toLowerCase() === 'users' ? (own(store.users, id) ? id : '') : box ? (own(box, id) || {}).userId : listing ? listing.userId : '';
  if (ownerId && apart(store, user.userId, ownerId)) return ERROR;
  // الأرقام المميزة واحدة لكل التطبيق، فلا يحجزها حساب تجربة برصيد تجربة.
  if (groupOf(store, user.userId) && /^\/api\/ids(\/|$)/i.test(path)) return { error: 'لا يُحجز رقم مميز من حساب تجربة.', code: 'TEST_ONLY' };
  if (groupOf(store, user.userId) && /^\/api\/business\/[^/]+\/staff/i.test(path)) return { error: 'لا يُدعى موظف حقيقي إلى متجر تجربة.', code: 'TEST_ONLY' };
  return null;
}

function createTestAccounts({ store, control, wallet, endSessions, hashPassword }) {
  /** ينشئ حسابات المختبر الناقصة، ويطابق دولتها بدولته. */
  function open(owner) {
    const now = new Date().toISOString();
    for (const [role, label] of Object.entries(ROLES)) {
      const userId = idFor(owner.userId, role);
      if (!own(store.users, userId)) {
        store.users[userId] = {
          // كلمة مرور عشوائية لا يعرفها أحد: الدخول بالتنقل من حساب المختبر فقط.
          userId, name: `${label} تجربة`, phone: '', createdAt: now, verifiedAt: now, test: { owner: owner.userId, role }, pw: hashPassword(crypto.randomBytes(24).toString('hex')),
        };
        wallet.add({ key: `test:${userId}`, type: 'ADMIN_GRANT', source: 'test', userId, coins: control.get('test.coins'), reason: 'رصيد تجربة' });
      }
      store.users[userId].country = owner.country || 'SA';
      if (role !== 'customer' && !own(store.partners, userId)) {
        store.partners[userId] = {
          feePaid: 0, userId, type: role, businessName: `${label} تجربة`, city: owner.city || '', description: '', docs: {}, status: 'approved', note: '',
          vehicle: role === 'driver' ? { kind: 'sedan', plate: '', country: owner.country || 'SA', model: '', color: '' } : null, createdAt: now, submittedAt: now, reviewedAt: now, reviewedBy: 'system',
        };
      }
    }
  }
  function set(user, on) {
    user.tester = on;
    if (on) open(user);
    else personasOf(store, user.userId).forEach(endSessions);
  }
  const ownerOf = (user) => (user.test ? own(store.users, user.test.owner) : user);
  /** ما يعرضه التطبيق للتنقل، أو null لغير المختبِر. */
  function info(user) {
    const owner = ownerOf(user);
    if (!owner || owner.tester !== true || owner.banned) return null;
    return { role: user.test ? user.test.role : 'me', roles: [{ role: 'me', label: 'حسابي' }, ...Object.entries(ROLES).map(([role, label]) => ({ role, label }))] };
  }
  /** الحساب المطلوب التنقل إليه، أو null. */
  function target(user, role) {
    if (!info(user)) return null;
    const owner = ownerOf(user);
    if (role === 'me') return owner;
    if (!own(ROLES, role)) return null;
    open(owner);
    return own(store.users, idFor(owner.userId, role));
  }
  return { set, info, target, personas: (user) => personasOf(store, user.userId) };
}

module.exports = { createTestAccounts, guard, apart, groupOf, ROLES };
