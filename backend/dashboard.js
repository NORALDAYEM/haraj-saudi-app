'use strict';
// تقرير الرئيسية في لوحة الإدارة: التطبيق والدول والمستخدمون وسير العمل خلال مدة مختارة.
// كل رقم يخص دول الحساب والدولة المفتوحة فقط، وكل قسم لمن يملك صلاحيته.
const { own } = require('./safe');
const { restrictionOf } = require('./user_actions');
const { reportCountry } = require('./admin_scope');
const { serviceOf } = require('./ride_pricing');

const DAY = 86400000;
const PERIODS = [1, 7, 30, 90];
/** ما يُراجع في الإعلانات: تصفية واحدة للرقم في الرئيسية وللصفحة التي يفتحها. */
const AD_CHECKS = {
  expiring: (l, now) => Date.parse(l.expiresAt) - now < 3 * DAY,
  nophoto: (l) => !(l.images || []).length && !l.imageUrl,
  noplace: (l) => !Number.isFinite((l.location || {}).lat),
};
const vals = (m) => (m && typeof m === 'object' ? Object.values(m).filter((x) => x && typeof x === 'object') : []);
/** لم يدخل منذ 30 يوماً، ومن لم يُسجل له دخول فمن يوم إنشائه. */
const idle = (u) => !(Date.parse(u.lastSeenAt || u.createdAt) > Date.now() - 30 * DAY);
/** عليه تقييد سارٍ. */
const limited = (u) => Boolean(restrictionOf(u));
const count = (list, f) => list.reduce((n, x) => n + (f(x) ? 1 : 0), 0);

function registerDashboardRoutes(app, { store, adminApi, control }) {
  const { requirePerm, hasPerm, scopeOf, accounts, systemInfo, alertsFor } = adminApi;
  const names = new Map(require('./countries.json').map((c) => [c.iso, c.name]));
  const countryOf = (u) => String((u && u.country) || 'SA').toUpperCase();
  const userOf = (id) => own(store.users, String(id || ''));

  function report(admin, days) {
    const now = Date.now();
    const from = now - days * DAY;
    const scope = scopeOf(admin);
    const can = (...p) => p.some((x) => hasPerm(admin, x));
    const mine = (cc) => !scope || scope.has(cc);
    const byUser = (id) => mine(countryOf(userOf(id)));
    const at = (t) => Date.parse(t) || 0;
    const fresh = (t) => at(t) > from;
    const before = (t) => at(t) > from - days * DAY && at(t) <= from;
    const added = (list, key = 'createdAt') => ({ total: list.length, fresh: count(list, (x) => fresh(x[key])), before: count(list, (x) => before(x[key])) });

    const users = vals(store.users).filter((u) => mine(countryOf(u)));
    const adCountry = (l) => String(l.country || countryOf(userOf(l.userId))).toUpperCase();
    const ads = vals(store.listings).filter((l) => l.status !== 'deleted' && mine(adCountry(l)));
    const live = ads.filter((l) => l.status === 'active' && at(l.expiresAt) > now);
    const ships = vals(store.shippingRequests).filter((r) => byUser(r.userId));
    const buys = vals(store.purchaseRequests).filter((r) => byUser(r.userId));
    const carts = vals(store.cartOrders).filter((r) => byUser(r.userId));
    const jobs = vals(store.jobs).filter((j) => j.status !== 'deleted' && mine(String(j.country || 'SA').toUpperCase()));
    const comments = vals(store.comments).filter((c) => !c.deleted && mine(adCountry(own(store.listings, c.listingId) || {})));
    const online = control.get('presence.onlineSec') * 1000;
    const recent = (u, ms) => now - at(u.lastSeenAt) <= ms;

    // ما ينتظر إجراءً: معرّف الصفحة وتصفيتها، والاسم والرمز في التطبيق.
    const todo = [];
    const need = (id, page, n, args = {}) => { if (n) todo.push({ id, page, count: n, args }); };
    if (can('requests.view', 'requests.manage')) need('late', 'requests', count(ships, (r) => r.late && !r.late.ackBy), { kind: 'shipping', status: 'late' });
    if (can('support.view', 'support.chat')) need('support', 'tickets', count(vals(store.support), (t) => t.status === 'waiting' && (!t.userId || byUser(t.userId))), { status: 'waiting' });
    if (can('reports.view', 'reports.manage')) need('reports', 'reports', count(vals(store.reports), (r) => r.status === 'open' && (!scope || scope.has(reportCountry(store, r)))), { status: 'open' });
    if (can('kyc.view', 'kyc.review')) need('kyc', 'kyc', count(Object.entries(store.kyc || {}), ([id, k]) => k.status === 'pending' && byUser(k.userId || id)), { status: 'pending' });
    if (can('partners.view', 'partners.manage')) need('partners', 'partners', count(Object.entries(store.partners || {}), ([id, p]) => p.status === 'pending' && byUser(p.userId || id)), { status: 'pending' });
    if (can('users.names')) need('names', 'names', count(users, (u) => u.nameRequest && u.nameRequest.status === 'pending'));
    if (can('payments.view')) need('payments', 'paymentReviews', count(store.paymentReviews || [], (x) => x.status === 'open' && byUser(x.userId)));
    for (const a of alertsFor(admin)) if (a.id !== 'paymentReviews') todo.push({ id: a.id, page: a.id === 'scheduleFailed' ? 'schedule' : a.id, count: a.count || 0, args: {}, text: a.text });

    // سلسلة الأيام: كل نقطة يوم، وفي المدد الطويلة أسبوع.
    const step = days > 31 ? 7 : 1;
    const points = Math.max(7, Math.ceil(days / step));
    const day = (t) => Math.floor((t + 3 * 3600000) / DAY);
    const last = day(now);
    const series = { users: Array(points).fill(0), listings: Array(points).fill(0), orders: Array(points).fill(0) };
    const put = (name, list) => {
      for (const x of list) {
        const i = points - 1 - Math.floor((last - day(at(x.createdAt))) / step);
        if (i >= 0 && i < points) series[name][i] += 1;
      }
    };
    put('users', users);
    put('listings', ads);
    put('orders', [...ships, ...buys, ...carts]);
    if (!scope) {
      series.opens = Array(points).fill(0);
      for (const [k, d] of Object.entries(store.dailyStats || {})) {
        const i = points - 1 - Math.floor((last - Math.floor(at(`${k}T00:00:00Z`) / DAY)) / step);
        if (i >= 0 && i < points) series.opens[i] += Number(d.opens) || 0;
      }
    }
    const labels = Array.from({ length: points }, (_, i) => new Date((last - (points - 1 - i) * step) * DAY).toISOString().slice(0, 10));

    // سير العمل خلال المدة: من الطلب الجديد إلى التسليم أو الإلغاء.
    const flow = (kind, list, open) => {
      const period = list.filter((r) => fresh(r.createdAt));
      const status = {};
      for (const r of period) status[r.status] = (status[r.status] || 0) + 1;
      const times = period.filter((r) => r.deliveredAt).map((r) => at(r.deliveredAt) - at(r.createdAt)).filter((x) => x > 0);
      return {
        kind, ...added(list), status, open: count(list, (r) => open.includes(r.status)),
        ...(times.length ? { minutes: Math.round(times.reduce((a, b) => a + b, 0) / times.length / 60000) } : {}),
      };
    };

    const rows = new Map();
    const row = (cc) => {
      if (!rows.has(cc)) rows.set(cc, { id: cc, name: (control.content('countries').find((c) => c.id === cc) || {}).label || names.get(cc) || cc, users: 0, fresh: 0, online: 0, listings: 0, orders: 0 });
      return rows.get(cc);
    };
    for (const u of users) {
      const r = row(countryOf(u));
      r.users += 1;
      if (fresh(u.createdAt)) r.fresh += 1;
      if (recent(u, online)) r.online += 1;
    }
    for (const l of live) row(adCountry(l)).listings += 1;
    for (const o of [...ships, ...buys, ...carts]) if (fresh(o.createdAt)) row(countryOf(userOf(o.userId))).orders += 1;

    const types = { customer: 0, driver: 0, business: 0, moderator: 0 };
    for (const u of users) for (const t of Object.keys(types)) if (accounts.matches(u, t)) types[t] += 1;
    const cats = {};
    for (const l of live) cats[l.categoryId || l.category] = (cats[l.categoryId || l.category] || 0) + 1;
    const catName = (id) => ((store.content.categories || []).find((c) => c.id === id) || {}).name || id;

    let money = null;
    if (can('payments.view')) {
      const paid = vals(store.capturedOrders).filter((o) => byUser(o.userId));
      const done = paid.filter((o) => o.status === 'COMPLETED');
      const when = (o) => o.capturedAt || o.createdAt || o.at;
      const sar = (list) => Math.round(list.reduce((s, o) => s + (Number(o.amount) || 0), 0) * control.get('payments.sarPerUsd'));
      const grants = (store.grants || []).filter((g) => byUser(g.userId));
      const coins = (f) => grants.filter((g) => fresh(g.createdAt || g.at) && f(g)).reduce((s, g) => s + Math.abs(Number(g.coins) || 0), 0);
      money = {
        revenue: sar(done), revenueFresh: sar(done.filter((o) => fresh(when(o)))), completed: done.length, refunded: paid.length - done.length,
        coinsSold: done.reduce((s, o) => s + (Number(o.coins) || 0), 0), granted: coins((g) => g.type === 'ADMIN_GRANT'), spent: coins((g) => g.type === 'SPEND'),
      };
    }
    const devices = vals(store.devices);
    // نشاط ساعات اليوم بتوقيت السعودية: الإعلانات والطلبات الجديدة خلال المدة.
    const hours = Array(24).fill(0);
    for (const x of [...ads, ...ships, ...buys, ...carts]) if (fresh(x.createdAt)) hours[new Date(at(x.createdAt) + 3 * 3600000).getUTCHours()] += 1;
    const services = {};
    for (const r of ships) if (fresh(r.createdAt)) services[serviceOf(r)] = (services[serviceOf(r)] || 0) + 1;
    const adIds = new Set(ads.map((l) => l.id));
    const bids = Object.entries(store.bids || {}).reduce((n, [id, list]) => n + (adIds.has(id) ? count(list || [], (b) => fresh(b.at)) : 0), 0);
    const tickets = can('support.view', 'support.chat') ? vals(store.support).filter((t) => !t.userId || byUser(t.userId)) : null;
    const reports = can('reports.view', 'reports.manage') ? vals(store.reports).filter((r) => !scope || scope.has(reportCountry(store, r))) : null;
    return {
      ok: true, days, step, country: admin.env || '', at: new Date(now).toISOString(), labels, series, todo,
      hours, services,
      care: {
        ...(tickets ? { tickets: { ...added(tickets), waiting: count(tickets, (t) => t.status === 'waiting'), open: count(tickets, (t) => t.status !== 'closed') } } : {}),
        ...(reports ? { reports: { ...added(reports), open: count(reports, (r) => r.status === 'open') } } : {}),
      },
      users: {
        idle: count(users, idle), restricted: count(users, (u) => limited(u)),
        ...added(users), online: count(users, (u) => recent(u, online)), active: count(users, (u) => recent(u, days * DAY)), banned: count(users, (u) => u.banned),
        verified: count(users, (u) => (own(store.kyc || {}, u.userId) || {}).status === 'verified'), types,
      },
      market: {
        active: live.length, fresh: count(ads, (l) => fresh(l.createdAt)), before: count(ads, (l) => before(l.createdAt)),
        auctions: count(live, (l) => l.isAuction && l.auction && at(l.auction.endsAt) > now), featured: count(live, (l) => at(l.featuredUntil) > now),
        ...Object.fromEntries(Object.entries(AD_CHECKS).map(([k, f]) => [k, count(live, (l) => f(l, now))])), bids,
        hidden: count(ads, (l) => l.status === 'hidden'), sold: count(ads, (l) => l.status === 'sold'), comments: count(comments, (c) => fresh(c.createdAt)),
        top: Object.entries(cats).sort((a, b) => b[1] - a[1]).slice(0, 6).map(([id, n]) => ({ id, name: catName(id), count: n })),
      },
      flows: [
        flow('shipping', ships, ['pending', 'assigned', 'onTheWay']),
        flow('cart', carts, ['pending', 'accepted', 'ready']),
        flow('purchase', buys, ['pending']),
      ],
      jobs: { ...added(jobs), active: count(jobs, (j) => j.status === 'active') },
      drivers: { online: count(Object.entries(store.partners || {}), ([id, p]) => p.online && byUser(p.userId || id)), total: types.driver },
      countries: [...rows.values()].sort((a, b) => b.users - a.users || b.listings - a.listings).slice(0, 50),
      money,
      // ما لا ينتمي لدولة: لمن يعمل على كل الدول.
      app: scope ? null : { devices: devices.length, activeDevices: count(devices, (d) => now - at(d.lastSeen) <= days * DAY), installs: count(devices, (d) => fresh(d.firstSeen || d.createdAt)), chats: Object.keys(store.chats || {}).length },
      system: scope ? null : systemInfo(),
      audit: !scope && can('audit.view') ? store.auditLog.slice(-8).reverse() : [],
    };
  }

  app.get('/api/admin/dashboard', requirePerm('dashboard.view'), (req, res) => {
    const days = Number(req.query.days) || 7;
    if (!PERIODS.includes(days)) return res.status(400).json({ error: 'اختر مدة من القائمة.', code: 'INVALID_INPUT' });
    return res.json(report(req.admin, days));
  });
}

module.exports = { registerDashboardRoutes, AD_CHECKS, limited, idle };
