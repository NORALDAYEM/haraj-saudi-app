'use strict';
// نوع كل حساب (عميل، سائق، حساب أعمال)، وإنشاء حسابات الأعمال وتوليد كلمات المرور من الإدارة.
const crypto = require('crypto');
const { own } = require('./safe');
const { RIDE_VEHICLES, cleanPlate } = require('./ride_pricing');
const { scopeOf } = require('./admin_scope');
const COUNTRIES = require('./countries.json');

const clean = (v, max) => (typeof v === 'string' ? v.replace(/[\u0000-\u001f\u007f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max) : '');
// بلا الحروف المتشابهة (0 وO و1 وl) لأنها تُقرأ وتُملى على صاحب الحساب.
const ALPHABET = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789';
const generatePassword = (n = 10) => Array.from({ length: n }, () => ALPHABET[crypto.randomInt(ALPHABET.length)]).join('');

function createAccounts({ store, control }) {
  const partner = (u) => own(store.partners, u.userId) || null;
  /** نوع الحساب الفعلي: المعتمد فقط سائق أو حساب أعمال، وما قبله عميل قدّم طلباً. */
  function of(u) {
    const p = partner(u);
    const approved = Boolean(p && p.status === 'approved');
    const typeLabel = p ? control.optionLabel('partner.types', p.type) || p.type : '';
    const kind = !approved ? 'customer' : p.type === 'driver' ? 'driver' : 'business';
    return {
      kind,
      label: kind === 'customer' ? 'عميل' : typeLabel,
      partnerType: p ? p.type : '',
      partnerLabel: typeLabel,
      partnerStatus: p ? p.status : '',
      businessName: p ? p.businessName || '' : '',
      moderator: Boolean(u.moderator && u.moderator.active !== false),
      test: Boolean(u.test),
      tester: u.tester === true,
    };
  }
  function matches(u, type) {
    const a = of(u);
    if (type === 'moderator') return a.moderator;
    if (type === 'pending') return a.partnerStatus === 'pending';
    return a.kind === type || (a.kind !== 'customer' && a.partnerType === type);
  }
  function counts() {
    const out = { all: 0, customer: 0, driver: 0, business: 0, moderator: 0, pending: 0 };
    for (const u of Object.values(store.users)) {
      const a = of(u);
      out.all += 1;
      out[a.kind] += 1;
      if (a.moderator) out.moderator += 1;
      if (a.partnerStatus === 'pending') out.pending += 1;
    }
    return out;
  }
  return { of, matches, counts };
}

function registerAccountRoutes(app, { store, saveStore, adminApi, control, hashPassword, normalizePhone, userIdForPhone, validNewPassword }) {
  const { requirePerm, requireReauth, canManage, forbidden, endSessions, audit, notify, welcomeBonus } = adminApi;
  const bad = (res, error, code = 'INVALID_INPUT', status = 400) => res.status(status).json({ error, code });
  const accounts = createAccounts({ store, control });

  const PHONE_HELP = 'رقم الجوال غير صحيح لهذه الدولة. اختر الدولة ثم اكتب الرقم كما يكتبه صاحبه.';
  /** الرقم مع دولته المختارة. المكتوب بمفتاحه (+249 أو 249) يُقرأ ولو اختلفت الدولة، وبلا دولة يُعد سعودياً. */
  const readPhone = (b) => {
    const raw = String(b.phone || '').trim();
    const digits = raw.replace(/\D/g, '');
    return normalizePhone(raw, b.country || 'SA') || (/^[1-9]/.test(digits) ? normalizePhone(`+${digits}`) : null);
  };
  /** كلمة المرور المكتوبة، أو واحدة مولّدة إن تُركت فارغة. */
  const readPassword = (v) => (v === undefined || v === null || v === '' ? generatePassword() : validNewPassword(v) ? v : null);
  function setPassword(user, password) {
    user.pw = hashPassword(password);
    user.pwUpdatedAt = new Date().toISOString();
  }

  // كلمة المرور الحالية بصمة لا يمكن قراءتها، فالبديل كلمة جديدة تظهر في هذا الرد فقط ولا تُحفظ ولا تُسجَّل.
  app.post('/api/admin/users/:userId/password', requirePerm('users.password'), requireReauth, (req, res) => {
    const user = own(store.users, clean(req.params.userId, 64));
    if (!user) return bad(res, 'المستخدم غير موجود.', 'NOT_FOUND', 404);
    const deny = canManage(req.admin, user);
    if (deny) return forbidden(res, deny);
    const password = readPassword(req.body && req.body.password);
    if (!password) return bad(res, 'كلمة المرور من 6 أحرف على الأقل.', 'WEAK_PASSWORD');
    setPassword(user, password);
    endSessions(user);
    notify({ title: 'تغيرت كلمة مرورك', body: 'غيّرت الإدارة كلمة مرور حسابك. إن لم تطلب ذلك فتواصل مع الدعم الفني.', audience: user.userId, kind: 'account' });
    audit(req, 'user.password', { userId: user.userId });
    saveStore(store);
    res.set('Cache-Control', 'no-store');
    res.json({ ok: true, password, passwordLogin: store.appConfig.passwordLogin !== false });
  });

  /** مستخدم عادي جاهز للدخول بكلمة مرور مؤقتة، ويمنعه الخادم من استخدام الحساب حتى يغيّرها. */
  app.post('/api/admin/accounts/user', requirePerm('users.create'), requireReauth, (req, res) => {
    const b = req.body || {};
    const normalized = readPhone(b);
    if (!normalized) return bad(res, PHONE_HELP, 'INVALID_PHONE');
    const { e164, country } = normalized;
    const mine = scopeOf(req.admin);
    if (mine && !mine.has(String(country).toUpperCase())) return forbidden(res, 'حسابك مخصص لدول محددة، وهذا الرقم من دولة أخرى.');
    if (adminApi.countries.blocked(country)) return bad(res, 'دولة هذا الرقم محظورة، فلن يستطيع صاحبه الدخول.', 'COUNTRY_BLOCKED', 409);
    const password = readPassword(b.password);
    if (!password) return bad(res, 'كلمة المرور من 6 أحرف على الأقل.', 'WEAK_PASSWORD');
    const userId = userIdForPhone(e164);
    const existing = own(store.users, userId);
    if (existing && existing.banned) return bad(res, 'هذا الرقم لحساب محظور.', 'USER_BANNED', 409);
    if (existing && existing.verifiedAt) return bad(res, 'هذا الرقم مسجل من قبل. ابحث عنه في «المستخدمون».', 'USER_EXISTS', 409);
    const now = new Date().toISOString();
    const user = (store.users[userId] = {
      ...(existing || {}),
      userId,
      name: clean(b.name, 40) || (existing && existing.name) || '',
      phone: e164,
      country,
      createdAt: (existing && existing.createdAt) || now,
      verifiedAt: now,
      createdBy: req.admin.username,
      mustChangePassword: true,
    });
    setPassword(user, password);
    if (!existing || !existing.createdAt) welcomeBonus(userId);
    audit(req, 'user.create', { userId });
    saveStore(store);
    res.set('Cache-Control', 'no-store');
    res.status(201).json({ ok: true, userId, phone: e164, password, passwordLogin: store.appConfig.passwordLogin !== false });
  });

  // أنواع الحسابات التي يستطيع هذا المسؤول إنشاءها: «عميل» بصلاحيته، وبقية الفئات بصلاحية حسابات الأعمال.
  app.get('/api/admin/accounts/options', requirePerm('users.create', 'partners.create'), (req, res) => {
    const customer = adminApi.hasPerm(req.admin, 'users.create') ? [{ id: 'customer', label: 'عميل' }] : [];
    const business = adminApi.hasPerm(req.admin, 'partners.create') ? control.options('partner.types').filter((t) => t.active).map((t) => ({ id: t.id, label: t.label })) : [];
    const mine = scopeOf(req.admin);
    const countries = COUNTRIES.filter((c) => (!mine || mine.has(c.iso)) && !adminApi.countries.blocked(c.iso)).map(({ iso, name, dial }) => ({ iso, name, dial }));
    res.json({ ok: true, types: [...customer, ...business], vehicles: RIDE_VEHICLES, countries });
  });

  // الإدارة تتجاوز الخانات: ما تُرك فارغاً يأخذ اسم صاحبه أو نوع الحساب، ويُكمَّل لاحقاً.
  const partnerName = (b, type) => clean(b.businessName, 60) || clean(b.name, 40) || control.optionLabel('partner.types', type) || type;
  /** يعتمد المستخدم حساب أعمال من نوع [type]. ما له من بيانات سابقة يبقى إن لم يُكتب بديله. */
  function approve(req, user, type, b) {
    const { userId } = user;
    const old = own(store.partners, userId) || {};
    const now = new Date().toISOString();
    let vehicle = null;
    if (type === 'driver') {
      const v = b.vehicle && typeof b.vehicle === 'object' ? b.vehicle : old.vehicle || {};
      vehicle = { kind: RIDE_VEHICLES.includes(v.kind) ? v.kind : 'pickup', plate: cleanPlate(v.plate), country: user.country || 'SA', model: clean(v.model, 40), color: clean(v.color, 20) };
    }
    store.partners[userId] = {
      ...old,
      feePaid: 0,
      userId,
      type,
      businessName: clean(b.businessName, 60) || old.businessName || partnerName({ name: b.name || user.name }, type),
      city: clean(b.city, 40) || old.city || '',
      description: clean(b.description, 400) || old.description || '',
      docs: old.docs || {},
      vehicle,
      online: false,
      status: 'approved',
      note: '',
      createdAt: old.createdAt || now,
      submittedAt: old.submittedAt || now,
      reviewedAt: now,
      reviewedBy: req.admin.username,
      createdBy: old.createdBy || req.admin.username,
    };
    notify({ title: 'تم اعتماد حساب الأعمال ✅', body: 'يمكنك الآن البدء باستقبال الطلبات والبيع.', audience: userId, kind: 'partner' });
  }

  /** المستخدم المطلوب بعد فحص أن للمسؤول إدارته، أو null بعد الرد بالرفض. */
  function targetUser(req, res) {
    const user = own(store.users, clean(req.params.userId, 64));
    if (!user || user.test) return void bad(res, user ? 'هذا حساب تجربة تابع لمختبِر.' : 'المستخدم غير موجود.', user ? 'CONFLICT' : 'NOT_FOUND', user ? 409 : 404);
    const deny = adminApi.inScope(req.admin, user.userId) ? canManage(req.admin, user) : 'حسابك مخصص لدول محددة، وهذا المستخدم من دولة أخرى.';
    if (deny) return void forbidden(res, deny);
    if (user.banned) return void bad(res, 'هذا الحساب محظور.', 'USER_BANNED', 409);
    return user;
  }

  /** ترقية مستخدم مسجل إلى حساب أعمال، أو تغيير نوعه، أو إعادته عميلاً. بياناته وإعلاناته ورصيده تبقى. */
  app.post('/api/admin/users/:userId/account-type', requirePerm('partners.create'), requireReauth, (req, res) => {
    const user = targetUser(req, res);
    if (!user) return;
    const b = req.body || {};
    const type = String(b.type || '');
    const p = own(store.partners, user.userId);
    const from = accounts.of(user);
    if (type !== 'customer' && !control.activeOption('partner.types', type)) return bad(res, 'اختر نوع الحساب.');
    if (type === 'customer' ? !p || p.status === 'rejected' : p && p.status === 'approved' && p.type === type) return bad(res, 'الحساب من هذا النوع أصلاً.', 'CONFLICT', 409);
    // تغيير النوع والمشوار أو الطلب جارٍ يترك العميل بلا من يخدمه.
    const busy = Object.values(store.shippingRequests || {}).some((r) => r.driverId === user.userId && ['assigned', 'onTheWay'].includes(r.status)) ||
      Object.values(store.cartOrders || {}).some((o) => o.sellerId === user.userId && ['pending', 'accepted', 'ready'].includes(o.status));
    if (busy) return bad(res, 'لهذا الحساب طلبات جارية. غيّر نوعه بعد اكتمالها.', 'CONFLICT', 409);
    if (type === 'customer') {
      Object.assign(p, { status: 'rejected', online: false, note: 'أعادته الإدارة إلى حساب عميل.', reviewedAt: new Date().toISOString(), reviewedBy: req.admin.username });
      notify({ title: 'تغيّر نوع حسابك', body: 'حسابك الآن حساب عميل.', audience: user.userId, kind: 'partner' });
    } else approve(req, user, type, b);
    audit(req, 'user.accountType', { userId: user.userId, from: from.partnerType || 'customer', type });
    saveStore(store);
    res.json({ ok: true, account: accounts.of(user) });
  });

  /** يفتح للمستخدم حسابات التجربة أو يغلقها. */
  app.post('/api/admin/users/:userId/tester', requirePerm('partners.create'), requireReauth, (req, res) => {
    const user = targetUser(req, res);
    if (!user) return;
    const { on } = req.body || {};
    if (typeof on !== 'boolean') return bad(res, 'اختر التشغيل أو الإيقاف.');
    adminApi.tests.set(user, on);
    if (on) notify({ title: 'فُتحت لك حسابات التجربة', body: 'من «حسابي» تتنقل بين عميل وسائق وتاجر ومطعم.', audience: user.userId, kind: 'account' });
    audit(req, 'user.tester', { userId: user.userId, on });
    saveStore(store);
    res.json({ ok: true, tester: on });
  });

  /** حساب أعمال جاهز ومعتمد. الرقم المسجل يُرقّى حسابه نفسه دون المساس بكلمة مروره. */
  app.post('/api/admin/accounts/business', requirePerm('partners.create'), requireReauth, (req, res) => {
    const b = req.body || {};
    const normalized = readPhone(b);
    if (!normalized) return bad(res, PHONE_HELP, 'INVALID_PHONE');
    const mine = scopeOf(req.admin);
    if (mine && !mine.has(String(normalized.country).toUpperCase())) return forbidden(res, 'حسابك مخصص لدول محددة، وهذا الرقم من دولة أخرى.');
    const type = control.activeOption('partner.types', String(b.type || '')) ? String(b.type) : '';
    if (!type) return bad(res, 'اختر نوع الحساب.');
    const userId = userIdForPhone(normalized.e164);
    const existing = own(store.users, userId);
    const isNew = !existing || !existing.verifiedAt;
    if (existing) {
      if (existing.banned) return bad(res, 'هذا الرقم لحساب محظور.', 'USER_BANNED', 409);
      const deny = canManage(req.admin, existing);
      if (deny) return forbidden(res, deny);
      const p = own(store.partners, userId);
      if (p && p.status !== 'rejected') return bad(res, 'لهذا الرقم حساب أعمال. راجعه من «حسابات الأعمال والسائقون».', 'ALREADY_PARTNER', 409);
    }
    const needsPassword = isNew || !(existing.pw && existing.pw.hash);
    const password = needsPassword ? readPassword(b.password) : '';
    if (needsPassword && !password) return bad(res, 'كلمة المرور من 6 أحرف على الأقل.', 'WEAK_PASSWORD');
    const now = new Date().toISOString();
    const user = (store.users[userId] = {
      ...(existing || {}),
      userId,
      name: (existing && existing.name) || clean(b.name, 40) || partnerName(b, type).slice(0, 40),
      phone: normalized.e164,
      country: normalized.country,
      createdAt: (existing && existing.createdAt) || now,
      verifiedAt: (existing && existing.verifiedAt) || now,
      ...(isNew ? { createdBy: req.admin.username, mustChangePassword: true } : {}),
    });
    if (needsPassword) setPassword(user, password);
    if (!existing || !existing.createdAt) welcomeBonus(userId);
    approve(req, user, type, b);
    audit(req, 'partner.create', { userId, type, newUser: isNew });
    saveStore(store);
    res.set('Cache-Control', 'no-store');
    res.status(201).json({ ok: true, userId, newUser: isNew, phone: normalized.e164, password, account: accounts.of(user), passwordLogin: store.appConfig.passwordLogin !== false });
  });
}

module.exports = { createAccounts, registerAccountRoutes, generatePassword };
