'use strict';
// دفتر العملات: كل زيادة أو خصم يمر من هنا، ومعه الرصيد قبل الحركة وبعدها. القيد لا يُعدَّل بعد كتابته.
const crypto = require('crypto');

const DEBIT = new Set(['REVOKE', 'ADMIN_DEDUCT', 'SPEND']);
const TYPES = {
  WELCOME: 'هدية الترحيب',
  CREDIT: 'شحن PayPal',
  TRANSFER: 'شحن بتحويل',
  REVOKE: 'استرداد PayPal',
  ADMIN_GRANT: 'منحة إدارية',
  ADMIN_DEDUCT: 'خصم إداري',
  SPEND: 'شراء داخل التطبيق',
  REFUND: 'استرداد',
};
const SECTIONS = {
  topup: 'شحن الرصيد',
  listings: 'الإعلانات',
  auctions: 'المزادات',
  jobs: 'الوظائف',
  rides: 'المشاوير والشحن',
  chat: 'المحادثات',
  store: 'متجر الزينة',
  ids: 'الأرقام المميزة',
  partners: 'حسابات الأعمال',
  profile: 'الملف الشخصي',
  gifts: 'الهدايا والمنح',
  other: 'أخرى',
};
// القيود المكتوبة قبل حفظ القسم معها: يُعرف قسمها من سببها.
const OLD_REASONS = [
  [/^عمولة قبول/, 'rides'], [/مزاد/, 'auctions'], [/وظيفة|باحث عن عمل/, 'jobs'], [/الدردشة/, 'chat'], [/متجر الزينة/, 'store'],
  [/الرقم المميز/, 'ids'], [/ترقية/, 'partners'], [/الاسم|اسم سابق/, 'profile'], [/إعلان/, 'listings'],
];
// المنتجات المميزة: الزينة والأرقام وتمييز الإعلانات والوظائف ونشرها. منها تُمنح شعارات التميز.
const PREMIUM = new Set(['store', 'ids', 'listings', 'jobs']);
const isDebit = (e) => DEBIT.has(e.type);
const coinsOf = (e) => Math.abs(Number(e.coins) || 0);
const signed = (e) => (isDebit(e) ? -coinsOf(e) : Number(e.coins) || 0);

function sectionOf(e) {
  if (e.section && SECTIONS[e.section]) return e.section;
  if (e.type === 'CREDIT' || e.type === 'TRANSFER' || e.type === 'REVOKE') return 'topup';
  if (e.type === 'SPEND' || e.type === 'REFUND') return (OLD_REASONS.find(([re]) => re.test(e.reason || '')) || [0, 'other'])[1];
  return 'gifts';
}

function createWallet({ store }) {
  let ix = null;
  /** فهرس الأرصدة: يُقرأ الجديد من الدفتر فقط، ويُبنى من جديد إن استُبدل الدفتر. */
  function index() {
    if (!Array.isArray(store.grants)) store.grants = [];
    const list = store.grants;
    if (!ix || ix.list !== list || ix.n > list.length) ix = { list, n: 0, users: new Map(), keys: new Map(), refunded: new Set() };
    for (; ix.n < list.length; ix.n += 1) {
      const e = list[ix.n];
      const w = ix.users.get(e.userId) || { balance: 0, credited: 0, debited: 0, premium: 0, entries: [] };
      const d = signed(e);
      if ((e.type === 'SPEND' || e.type === 'REFUND') && PREMIUM.has(sectionOf(e))) w.premium -= d;
      w.balance += d;
      if (isDebit(e)) w.debited -= d;
      else w.credited += d;
      w.entries.push(e);
      ix.users.set(e.userId, w);
      // قيود الدفع المكتوبة قبل المفاتيح تُحمى أيضاً من التكرار.
      const key = e.key || (e.orderId && ['CREDIT', 'REVOKE'].includes(e.type) ? `${e.type}:${e.orderId}` : '');
      if (key && !ix.keys.has(key)) ix.keys.set(key, e);
      if (e.refundOf) ix.refunded.add(e.refundOf);
    }
    return ix;
  }
  const of = (uid) => index().users.get(uid) || { balance: 0, credited: 0, debited: 0, premium: 0, entries: [] };
  /** ما أنفقه على المنتجات المميزة بعد طرح المسترد. */
  const premiumSpent = (uid) => of(uid).premium;
  let watcher = null;
  /** يُستدعى بعد كل شراء بما أنفقه قبله وبعده. */
  const onSpend = (fn) => {
    watcher = fn;
  };
  const ledgerFor = (uid) => {
    const w = of(uid);
    return { balance: w.balance, credited: w.credited };
  };

  /** يضيف قيداً. المفتاح key يمنع تكرار العملية نفسها: يعيد القيد السابق بدل إضافة ثانٍ. */
  function add(e) {
    const old = e.key ? index().keys.get(e.key) : null;
    if (old) return old;
    const coins = e.type === 'ADMIN_GRANT' || !isDebit(e) ? Number(e.coins) || 0 : coinsOf(e);
    const before = of(e.userId).balance;
    const entry = { id: 'g' + crypto.randomBytes(8).toString('hex'), ...e, coins };
    entry.section = sectionOf(entry);
    entry.balanceBefore = before;
    entry.balanceAfter = before + signed(entry);
    entry.recordedAt = new Date().toISOString();
    store.grants.push(entry);
    return entry;
  }

  /** يخصم من الرصيد. يعيد null عند نقصه. */
  function spend(userId, coins, reason, ref = null, section = '') {
    const amount = Math.max(0, Math.round(Number(coins) || 0));
    if (amount === 0) return { id: null, coins: 0 };
    if (of(userId).balance < amount) return null;
    const before = premiumSpent(userId);
    const entry = add({ type: 'SPEND', source: 'app', userId, coins: amount, reason: String(reason || '').slice(0, 200), ref, ...(section ? { section } : {}) });
    if (watcher) watcher(userId, before, premiumSpent(userId));
    return entry;
  }

  const find = (id) => index().list.find((e) => e.id && e.id === id) || null;
  const isRefunded = (e) => Boolean(e && e.id && index().refunded.has(e.id));
  /** يعيد عملات عملية خصم واحدة إلى صاحبها، مرة واحدة فقط. */
  function refund(entry, reason, by = '') {
    if (!entry || !entry.id || !['SPEND', 'ADMIN_DEDUCT'].includes(entry.type) || isRefunded(entry)) return null;
    return add({
      type: 'REFUND', source: by ? 'admin' : 'app', userId: entry.userId, coins: coinsOf(entry), reason: String(reason || '').slice(0, 200),
      ref: entry.ref || null, section: sectionOf(entry), refundOf: entry.id, key: `refund:${entry.id}`, ...(by ? { by } : {}),
    });
  }
  /** آخر خصم لم يُسترد لهذا المستخدم على عنصر محدد. */
  const lastSpend = (userId, ref, section) =>
    [...of(userId).entries].reverse().find((e) => e.type === 'SPEND' && e.ref === ref && sectionOf(e) === section && !isRefunded(e)) || null;

  /** كشف حساب من الأحدث، مع الرصيد بعد كل حركة حتى للقيود القديمة. */
  function statement(userId, { limit = 100, offset = 0, section = '', type = '' } = {}) {
    let run = 0;
    const all = of(userId).entries.map((e) => {
      const before = run;
      run += signed(e);
      const s = sectionOf(e);
      return {
        id: e.id || '', type: e.type, typeLabel: TYPES[e.type] || e.type, section: s, sectionLabel: SECTIONS[s], coins: coinsOf(e), change: signed(e),
        balanceBefore: before, balanceAfter: run, reason: e.reason || '', ref: e.ref || e.orderId || '', by: e.by || '', at: e.recordedAt,
        refundOf: e.refundOf || '', refunded: isRefunded(e), refundable: Boolean(e.id) && ['SPEND', 'ADMIN_DEDUCT'].includes(e.type) && !isRefunded(e),
      };
    });
    const w = of(userId);
    const hit = all.reverse().filter((e) => (!section || e.section === section) && (!type || e.type === type));
    const sections = {};
    for (const e of all) if (e.change < 0) sections[e.section] = (sections[e.section] || 0) - e.change;
    return { balance: w.balance, credited: w.credited, debited: w.debited, total: hit.length, items: hit.slice(offset, offset + limit), spentBySection: sections };
  }

  /** يعيد حساب كل محفظة من أول قيد ويقارنها بالمدفوعات. لا يغيّر شيئاً. */
  function verify() {
    const out = [];
    const note = (kind, userId, id, text) => out.push({ kind, userId, id, text });
    const { users, list } = index();
    for (const [uid, w] of users) {
      let run = 0;
      for (const e of w.entries) {
        const before = run;
        run += signed(e);
        if (e.balanceAfter !== undefined && (e.balanceAfter !== run || e.balanceBefore !== before)) note('balance', uid, e.id, `الرصيد المحفوظ مع القيد ${e.balanceAfter}، والصحيح ${run}.`);
        if (!Number.isFinite(Number(e.coins))) note('amount', uid, e.id, 'قيد بلا عدد عملات صحيح.');
      }
      if (run < 0) note('negative', uid, '', `الرصيد بالسالب: ${run} عملة.`);
      if (!Object.prototype.hasOwnProperty.call(store.users || {}, uid)) note('owner', uid, '', 'محفظة بلا حساب مستخدم.');
    }
    const credits = new Map();
    for (const e of list) if (e.type === 'CREDIT' && e.orderId) credits.set(e.orderId, (credits.get(e.orderId) || 0) + 1);
    for (const o of Object.values(store.capturedOrders || {})) {
      if (o.coins > 0 && !credits.get(o.orderId)) note('payment', o.userId, o.orderId, `دفعة مكتملة بلا إضافة ${o.coins} عملة.`);
    }
    for (const [id, n] of credits) if (n > 1) note('payment', '', id, `أُضيفت عملات الدفعة ${n} مرات.`);
    return out;
  }

  return { premiumSpent, onSpend, ledgerFor, add, spend, refund, lastSpend, find, isRefunded, statement, verify, index, seq: () => index().list.length };
}

/**
 * طلبات تمس العملات: لا يصل الرد قبل حفظ الحركة في القاعدة، والطلب المكرر نفسه خلال ثوانٍ
 * (ضغطتان على الزر أو إعادة إرسال) يأخذ الرد الأول بدل خصم ثانٍ.
 */
// تكرار شراء الزينة تجديد مقصود لمدتها، والدائمة يرفض مسارها شراءها مرتين.
const REPEATABLE = /^\/api\/cosmetics\//;

function moneyGate({ wallet, storage, userOf, seconds }) {
  const recent = new Map();
  return (req, res, next) => {
    if (req.method === 'GET' || req.method === 'OPTIONS' || !req.path.startsWith('/api/')) return next();
    const from = wallet().seq();
    const user = /^\/api\/(admin|auth|paypal)\//.test(req.path) ? null : userOf(req);
    const now = Date.now();
    let key = '';
    if (user && seconds() > 0 && !REPEATABLE.test(req.path)) {
      key = crypto.createHash('sha256').update(JSON.stringify([user.userId, req.method, req.originalUrl, req.body || null])).digest('hex');
      const hit = recent.get(key);
      if (hit && hit.until > now) return res.status(hit.status).json(hit.body);
      if (recent.size > 300) for (const [k, v] of recent) if (v.until <= now) recent.delete(k);
    }
    const json = res.json.bind(res);
    res.json = (body) => {
      const added = addedSince(wallet(), from);
      if (!added.length) return json(body);
      if (key && res.statusCode < 400 && added.some((e) => e.type === 'SPEND' && e.userId === user.userId)) {
        recent.set(key, { until: Date.now() + seconds() * 1000, status: res.statusCode, body: JSON.parse(JSON.stringify(body)) });
      }
      storage.flush().finally(() => json(body));
      return res;
    };
    return next();
  };
}
const addedSince = (w, from) => w.index().list.slice(from);

module.exports = { PREMIUM, createWallet, moneyGate, sectionOf, signed, coinsOf, isDebit, TYPES, SECTIONS };
