'use strict';
// طرق الدفع لكل دولة: PayPal ونقداً وتحويل أو محفظة محلية. تُحفظ مع محتوى التحكم (paymentMethods) فلكل دولة قائمتها.
// شحن العملات بالتحويل: يرسل المستخدم رقم العملية وصورتها، ولا تُضاف العملات إلا بعد قبول الإدارة.
const crypto = require('crypto');
const { own } = require('./safe');
const PRIVATE_MEDIA = /^https:\/\/[^/\s]+\/api\/media\/[a-f0-9]{32}$/;

const KINDS = { paypal: 'بطاقة أو PayPal', cash: 'نقداً عند الاستلام', transfer: 'تحويل بنكي أو محفظة', support: 'عبر الدعم الفني' };
const USES = { coins: 'شحن العملات', orders: 'طلبات المتاجر والمطاعم', rides: 'المشاوير والتوصيل' };
const METHODS_MAX = 20;
// ما كان ثابتاً في التطبيق قبل أن تخصص الإدارة طرقها.
const DEFAULT_METHODS = [
  { id: 'paypal', label: 'بطاقة أو PayPal', kind: 'paypal', uses: ['coins'] },
  { id: 'support', label: 'الشحن عبر الدعم الفني', kind: 'support', uses: ['coins'], note: 'راسلنا وندلك على أنسب طريقة دفع في مدينتك.' },
  { id: 'cash', label: 'نقداً', kind: 'cash', uses: ['orders', 'rides'] },
].map((m) => ({ imageUrl: '', color: '', note: '', account: '', holder: '', currency: '', rate: 1, active: true, ...m }));

const isObj = (v) => Boolean(v) && typeof v === 'object' && !Array.isArray(v);
const clean = (v, max) => (typeof v === 'string' ? v.replace(/[\u0000-\u001f\u007f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max) : '');

function checkMethods(v, { current, fail }) {
  if (!Array.isArray(v) || !v.length || v.length > METHODS_MAX) throw fail(`من طريقة واحدة إلى ${METHODS_MAX} طريقة دفع.`);
  const seen = new Set();
  const known = new Set(current.map((x) => x.id));
  const list = v.map((x) => {
    if (!isObj(x)) throw fail('طريقة دفع غير صحيحة.');
    const label = clean(x.label, 31);
    if (label.length < 2 || label.length > 30) throw fail('اسم طريقة الدفع من حرفين إلى 30 حرفاً.');
    if (!own(KINDS, x.kind)) throw fail(`اختر نوع «${label}».`);
    const id = clean(x.id, 40) || `p${crypto.randomBytes(5).toString('hex')}`;
    if (!known.has(id) && !/^(paypal|cash|support|p[a-f0-9]{10})$/.test(id)) throw fail('معرّف طريقة الدفع غير صحيح.');
    if (seen.has(id)) throw fail(`«${label}» مكررة.`);
    seen.add(id);
    const uses = Object.keys(USES).filter((u) => Array.isArray(x.uses) && x.uses.includes(u));
    if (!uses.length) throw fail(`حدد أين تُستخدم «${label}».`);
    if (x.kind === 'cash' && uses.includes('coins')) throw fail('العملات لا تُشحن نقداً. اختر تحويلاً أو محفظة.');
    if (x.kind === 'paypal' && uses.join() !== 'coins') throw fail('PayPal لشحن العملات فقط، لأن المبلغ يصل لحساب التطبيق.');
    if (x.kind === 'support' && uses.join() !== 'coins') throw fail('الدفع عبر الدعم الفني لشحن العملات فقط.');
    const account = clean(x.account, 60);
    const topup = x.kind === 'transfer' && uses.includes('coins');
    if (topup && account.length < 4) throw fail(`اكتب رقم الحساب أو المحفظة الذي يحوّل إليه المستخدم في «${label}».`);
    const rate = topup ? Number(x.rate === undefined ? 1 : x.rate) : 1;
    if (!Number.isFinite(rate) || rate <= 0 || rate > 1e6) throw fail(`سعر الصرف في «${label}» غير صحيح.`);
    const imageUrl = clean(x.imageUrl, 300);
    if (imageUrl && !/^https:\/\/\S+$/.test(imageUrl)) throw fail('رابط الصورة غير صحيح.');
    if (x.color && !/^#[0-9A-Fa-f]{6}$/.test(x.color)) throw fail('اللون غير صحيح.');
    return { id, label, kind: x.kind, uses, imageUrl, color: x.color || '', note: clean(x.note, 200), account: topup ? account : '', holder: topup ? clean(x.holder, 60) : '', currency: topup ? clean(x.currency, 12) : '', rate, active: x.active !== false };
  });
  if (new Set(list.map((x) => x.label)).size !== list.length) throw fail('اسم طريقة الدفع مكرر.');
  if (list.filter((x) => x.kind === 'paypal').length > 1) throw fail('PayPal طريقة واحدة.');
  if (list.filter((x) => x.kind === 'support').length > 1) throw fail('الشحن عبر الدعم الفني طريقة واحدة.');
  return list;
}

/** طرق الدفع المفعّلة لاستخدام معين في دولة الطلب الحالية. */
const methodsFor = (control, use) => control.content('paymentMethods').filter((m) => m.active && m.uses.includes(use));
/** ما يُنشر مع إعدادات التطبيق: رقم الحساب للمسجلين فقط من مساره. */
const publicMethods = (list) => list.filter((m) => m.active).map(({ account, holder, rate, currency, ...m }) => m);

/** طريقة الدفع التي اختارها صاحب الطلب: { value } أو { error }. نسخة قديمة لا ترسلها تأخذ النقد أو أول طريقة. */
function pickMethod(control, use, id) {
  const list = methodsFor(control, use);
  if (!list.length) return { error: 'لا توجد طريقة دفع مفعّلة لهذه الخدمة الآن.' };
  const m = id ? list.find((x) => x.id === id) : list.find((x) => x.kind === 'cash') || list[0];
  if (!m) return { error: 'طريقة الدفع لم تعد متاحة. اختر غيرها.' };
  return { value: { paymentMethod: m.id, paymentLabel: m.label } };
}

function registerPaymentRoutes(app, { store, saveStore, control, events, requireAppKey, adminApi, priceOf, support }) {
  const { requireUser, requirePerm, requireReauth, audit, notify, wallet, inScope, moderatorOf, hasPerm } = adminApi;
  const ensure = () => {
    store.topups = isObj(store.topups) ? store.topups : {};
  };
  ensure();
  events.on('store.loaded', ensure);
  const bad = (res, error, code = 'INVALID_INPUT', status = 400) => res.status(status).json({ error, code });
  const refKey = (v) => String(v || '').replace(/[^\p{L}\p{N}]/gu, '').toLowerCase();
  const amountOf = (m, sar) => Math.ceil(sar * m.rate * 100 - 1e-6) / 100;
  const transfers = () => methodsFor(control, 'coins').filter((m) => m.kind === 'transfer');
  const used = (reference, same = () => true) => Object.values(store.topups).some((t) => t.status !== 'rejected' && same(t) && refKey(t.reference) === refKey(reference));
  const mineView = ({ decidedBy, ...t }) => t;

  // طرق الشحن في دولة المستخدم بأسعارها، وطلباته السابقة.
  app.get('/api/topups', requireAppKey, requireUser, (req, res) => {
    const prices = (m) => Object.fromEntries(Object.keys(store.packages).map((c) => [c, amountOf(m, priceOf(Number(c), false).sar)]));
    const mine = Object.values(store.topups).filter((t) => t.userId === req.user.userId).sort((a, b) => String(b.at).localeCompare(String(a.at))).slice(0, 30).map(mineView);
    res.json({ ok: true, methods: transfers().map((m) => ({ ...m, currency: m.currency || 'ر.س', prices: prices(m) })), topups: mine });
  });

  app.post('/api/topups', requireAppKey, requireUser, (req, res) => {
    const b = req.body || {};
    const m = transfers().find((x) => x.id === b.methodId);
    if (!m) return bad(res, 'طريقة الدفع لم تعد متاحة. اختر غيرها.');
    const price = priceOf(Number(b.coins), b.custom === true);
    if (price.error) return bad(res, price.error, 'INVALID_PACKAGE');
    const reference = clean(b.reference, 60);
    if (refKey(reference).length < 4) return bad(res, 'اكتب رقم عملية التحويل كما يظهر في الإيصال.');
    const receiptUrl = String(b.receiptUrl || '');
    if (!PRIVATE_MEDIA.test(receiptUrl)) return bad(res, 'أرفق صورة إيصال التحويل.', 'MEDIA_REQUIRED');
    const all = Object.values(store.topups);
    // الإيصال الواحد لا يُستخدم مرتين، ولو من حساب آخر. المرفوض يُصحح ويُعاد إرساله.
    if (used(reference, (t) => t.methodId === m.id)) return bad(res, 'رقم العملية مسجل من قبل.', 'CONFLICT', 409);
    if (all.filter((t) => t.userId === req.user.userId && t.status === 'pending').length >= control.get('payments.topupMaxOpen')) return bad(res, 'لديك طلبات شحن بانتظار المراجعة.', 'RATE_LIMITED', 429);
    const t = {
      id: `tp${crypto.randomBytes(8).toString('hex')}`, userId: req.user.userId, country: req.user.country || 'SA', methodId: m.id, methodLabel: m.label, account: m.account,
      coins: price.coins, sar: price.sar, amount: amountOf(m, price.sar), currency: m.currency || 'ر.س', reference, receiptUrl, status: 'pending', note: '', at: new Date().toISOString(),
    };
    store.topups[t.id] = t;
    for (const u of Object.values(store.users)) {
      const mod = u.moderator ? moderatorOf(u) : null;
      if (mod && hasPerm(mod, 'payments.resolve') && inScope(mod, t.userId)) notify({ title: 'طلب شحن بالتحويل', body: `${t.coins} عملة بمبلغ ${t.amount} ${t.currency}`, audience: u.userId, kind: 'payment', ref: t.id });
    }
    saveStore(store);
    res.status(201).json({ ok: true, topup: mineView(t) });
  });

  app.get('/api/admin/topups', requirePerm('payments.view', 'payments.resolve'), (req, res) => {
    const all = req.query.status === 'all';
    const list = Object.values(store.topups).filter((t) => (all || t.status === 'pending') && inScope(req.admin, t.userId)).sort((a, b) => String(b.at).localeCompare(String(a.at))).slice(0, 300);
    res.json({ ok: true, topups: list.map((t) => ({ ...t, userName: (own(store.users, t.userId) || {}).name || '' })) });
  });

  app.post('/api/admin/topups/:id/decide', requirePerm('payments.resolve'), requireReauth, (req, res) => {
    const t = own(store.topups, clean(req.params.id, 40));
    if (!t || !inScope(req.admin, t.userId)) return bad(res, 'الطلب غير موجود.', 'NOT_FOUND', 404);
    if (t.status !== 'pending') return bad(res, 'سبقت مراجعة هذا الطلب.', 'CONFLICT', 409);
    if (req.admin.userId && req.admin.userId === t.userId) return bad(res, 'لا تراجع طلب شحن من حسابك.', 'FORBIDDEN', 403);
    const { approve } = req.body || {};
    if (typeof approve !== 'boolean') return bad(res, 'اختر القبول أو الرفض.');
    const note = clean(req.body.note, 200);
    if (!approve && note.length < 3) return bad(res, 'اكتب سبب الرفض ليصل للمستخدم.', 'REASON_REQUIRED');
    if (approve) wallet.add({ key: `topup:${t.id}`, type: 'TRANSFER', source: 'admin', userId: t.userId, coins: t.coins, reason: `شحن بـ${t.methodLabel}`, ref: t.id, by: req.admin.username });
    Object.assign(t, { status: approve ? 'approved' : 'rejected', note, decidedBy: req.admin.username, decidedAt: new Date().toISOString() });
    if (approve) notify({ title: 'تم شحن رصيدك ✅', body: `أُضيفت ${t.coins} عملة إلى محفظتك.`, audience: t.userId, kind: 'payment', ref: t.id });
    else notify({ title: 'لم يُقبل طلب الشحن', body: `السبب: ${note}`, audience: t.userId, kind: 'payment', ref: t.id });
    audit(req, 'topup.decide', { id: t.id, userId: t.userId, coins: t.coins, approve, note });
    saveStore(store);
    res.json({ ok: true, topup: t });
  });

  // ───── الشحن عبر الدعم الفني: يطلبه المستخدم في محادثة، ويضيف المشرف العملات منها بعد استلام المبلغ ─────
  const supportMethod = () => methodsFor(control, 'coins').find((m) => m.kind === 'support');
  app.post('/api/support/topup', requireAppKey, requireUser, (req, res) => {
    if (!supportMethod()) return bad(res, 'الشحن عبر الدعم الفني غير متاح في دولتك الآن.', 'FEATURE_DISABLED', 403);
    const b = req.body || {};
    const price = priceOf(Number(b.coins), b.custom === true);
    if (price.error) return bad(res, price.error, 'INVALID_PACKAGE');
    const out = support.request(req.user, { coins: price.coins, sar: price.sar });
    if (out.error) return bad(res, out.error, out.code, out.status);
    saveStore(store);
    return res.status(201).json({ ok: true, ticket: out.ticket });
  });

  app.post('/api/admin/support/:id/topup', requirePerm('support.topup'), requireReauth, (req, res) => {
    const t = support.ticket(req, res);
    if (!t) return undefined;
    const user = own(store.users, t.userId || '');
    if (!user) return bad(res, 'المحادثة لزائر بلا حساب، فلا رصيد يُشحن.', 'NOT_FOUND', 404);
    if (t.status === 'closed') return bad(res, 'المحادثة مغلقة.', 'CONFLICT', 409);
    if (user.banned) return bad(res, 'الحساب محظور.', 'CONFLICT', 409);
    const b = req.body || {};
    const price = control.inCountry(user.country || 'SA', () => priceOf(Number(b.coins), true));
    if (price.error) return bad(res, price.error, 'INVALID_PACKAGE');
    const reference = clean(b.reference, 60);
    if (refKey(reference).length < 4) return bad(res, 'اكتب رقم عملية الدفع أو الإيصال.');
    if (used(reference)) return bad(res, 'رقم العملية مسجل من قبل.', 'CONFLICT', 409);
    const blocked = adminApi.grantBlocked(req.admin, user.userId, price.coins);
    if (blocked) return res.status(blocked.status).json({ ...blocked, status: undefined });
    const at = new Date().toISOString();
    const m = control.inCountry(user.country || 'SA', supportMethod) || DEFAULT_METHODS.find((x) => x.kind === 'support');
    const p = {
      id: `tp${crypto.randomBytes(8).toString('hex')}`, userId: user.userId, country: user.country || 'SA', methodId: m.id, methodLabel: m.label, account: '', ticketId: t.id,
      coins: price.coins, sar: price.sar, amount: price.sar, currency: 'ر.س', reference, receiptUrl: '', status: 'approved', note: '', at, decidedBy: req.admin.username, decidedAt: at,
    };
    store.topups[p.id] = p;
    wallet.add({ key: `topup:${p.id}`, type: 'TRANSFER', source: 'support', userId: p.userId, coins: p.coins, reason: p.methodLabel, ref: p.id, by: req.admin.username });
    support.done(t, p);
    notify({ title: 'تم شحن رصيدك ✅', body: `أُضيفت ${p.coins} عملة إلى محفظتك.`, audience: p.userId, kind: 'payment', ref: p.id });
    audit(req, 'support.topup', { ticket: t.id, id: p.id, userId: p.userId, coins: p.coins, sar: p.sar, reference });
    saveStore(store);
    return res.status(201).json({ ok: true, topup: p });
  });

  /** إيصال تحويل يفتحه من يراجع المدفوعات. */
  return { ownsReceipt: (mediaId) => Object.values(store.topups).some((t) => t.receiptUrl.endsWith(`/${mediaId}`)) };
}

module.exports = { KINDS, USES, METHODS_MAX, DEFAULT_METHODS, checkMethods, methodsFor, publicMethods, pickMethod, registerPaymentRoutes };
