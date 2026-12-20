'use strict';
// تطبيق «حراج أعمال»: السائقون والمعارض والمكاتب والفنادق وأصحاب الشقق.
const { str, events, phoneFor } = require('./admin');

const PRIVATE_MEDIA = /^https:\/\/[^/\s]+\/api\/media\/[a-f0-9]{32}$/;
const PARTNER_TYPES = {
  driver: {
    label: 'سائق نقل',
    docs: { car_photo: 'صورة السيارة', istimara: 'الاستمارة', license: 'رخصة القيادة', id_photo: 'الهوية' },
  },
  car_showroom: {
    label: 'معرض سيارات',
    docs: { commercial_register: 'السجل التجاري', id_photo: 'هوية المالك', shop_photo: 'صورة المعرض' },
  },
  furniture_showroom: {
    label: 'معرض أثاث',
    docs: { commercial_register: 'السجل التجاري', id_photo: 'هوية المالك', shop_photo: 'صورة المعرض' },
  },
  real_estate: {
    label: 'مكتب عقار',
    docs: { commercial_register: 'السجل التجاري', fal_license: 'رخصة فال', id_photo: 'هوية المالك' },
  },
  hotel: {
    label: 'فندق أو شقق فندقية',
    docs: { commercial_register: 'السجل التجاري', tourism_license: 'ترخيص السياحة', id_photo: 'هوية المالك' },
  },
  merchant: {
    label: 'تاجر',
    docs: { commercial_register: 'السجل التجاري أو وثيقة العمل الحر', id_photo: 'الهوية' },
  },
  apartment_owner: {
    label: 'صاحب شقق',
    docs: { id_photo: 'الهوية', ownership_deed: 'صك الملكية أو عقد الإيجار' },
  },
};
const STATUSES = ['pending', 'approved', 'rejected', 'suspended'];

function distanceKm(a, b) {
  if (!a || !b) return null;
  const R = 6371;
  const dLat = ((b.lat - a.lat) * Math.PI) / 180;
  const dLng = ((b.lng - a.lng) * Math.PI) / 180;
  const x = Math.sin(dLat / 2) ** 2 + Math.cos((a.lat * Math.PI) / 180) * Math.cos((b.lat * Math.PI) / 180) * Math.sin(dLng / 2) ** 2;
  return Math.round(R * 2 * Math.atan2(Math.sqrt(x), Math.sqrt(1 - x)) * 10) / 10;
}

function registerPartnerRoutes(app, deps) {
  const { store, saveStore, requireAppKey, adminApi } = deps;
  const { requirePerm, requireUser, audit, notify, spend, ledgerFor } = adminApi;
  store.partners = store.partners && typeof store.partners === 'object' ? store.partners : {};

  const cfg = () => store.appConfig || {};
  const partnerOf = (uid) => store.partners[uid] || null;
  const isDriver = (p) => p && p.type === 'driver' && p.status === 'approved';

  const publicPartner = (p, { full = false, admin = null } = {}) => {
    if (!p) return null;
    const u = store.users[p.userId] || {};
    const out = {
      userId: p.userId,
      type: p.type,
      typeLabel: (PARTNER_TYPES[p.type] || {}).label || p.type,
      businessName: p.businessName,
      description: p.description || '',
      logoUrl: p.logoUrl || '',
      coverUrl: p.coverUrl || '',
      city: p.city || '',
      sections: p.sections || [],
      status: p.status,
      verified: p.status === 'approved',
      rating: p.rating || null,
      completedJobs: p.completedJobs || 0,
    };
    if (full) {
      Object.assign(out, {
        docs: p.docs || {},
        vehicle: p.vehicle || null,
        note: p.note || '',
        online: Boolean(p.online),
        lastLocation: p.lastLocation || null,
        createdAt: p.createdAt,
        reviewedAt: p.reviewedAt || null,
        // صاحب الطلب يرى رقمه، والإدارة حسب صلاحية رؤية الأرقام.
        phone: admin ? phoneFor(admin, u.phone) : u.phone,
        ownerName: u.name || '',
      });
    }
    return out;
  };

  // ── التسجيل ──
  app.get('/api/partner/types', requireAppKey, (req, res) => {
    res.json({ ok: true, types: PARTNER_TYPES });
  });

  app.get('/api/partner/me', requireAppKey, requireUser, (req, res) => {
    const p = partnerOf(req.user.userId);
    res.json({ ok: true, partner: publicPartner(p, { full: true }), balance: ledgerFor(req.user.userId).balance, config: {
      driverAcceptFeeCoins: Number(cfg().driverAcceptFeeCoins) || 0,
      driverRadiusKm: Number(cfg().driverRadiusKm) || 30,
      partnerListingCostCoins: Number(cfg().partnerListingCostCoins) || 0,
      partnerUpgradeCostCoins: Number(cfg().partnerUpgradeCostCoins) || 0,
    } });
  });

  app.post('/api/partner/apply', requireAppKey, requireUser, (req, res) => {
    const b = req.body || {};
    const type = PARTNER_TYPES[b.type] ? b.type : null;
    if (!type) return res.status(400).json({ error: 'Choose your business type.', code: 'INVALID_INPUT' });
    const businessName = str(b.businessName, 60).trim();
    if (businessName.length < 2) return res.status(400).json({ error: 'Business name is required.', code: 'INVALID_INPUT' });
    const cur = partnerOf(req.user.userId);
    if (cur && cur.status === 'approved' && cur.type === type) {
      return res.status(409).json({ error: 'Already approved.', code: 'ALREADY_APPROVED' });
    }
    if (cur && cur.status === 'suspended') return res.status(403).json({ error: 'Account suspended.', code: 'SUSPENDED' });
    const docs = {};
    const required = PARTNER_TYPES[type].docs;
    for (const key of Object.keys(required)) {
      const url = String((b.docs && b.docs[key]) || '');
      if (!PRIVATE_MEDIA.test(url)) {
        return res.status(400).json({ error: `Missing document: ${required[key]}`, code: 'DOCS_REQUIRED', doc: key });
      }
      docs[key] = url;
    }
    let vehicle = null;
    if (type === 'driver') {
      const v = b.vehicle || {};
      vehicle = {
        kind: ['pickup', 'dyna', 'lorry', 'carCarrier'].includes(v.kind) ? v.kind : 'pickup',
        plate: str(v.plate, 20),
        model: str(v.model, 40),
      };
      if (!vehicle.plate) return res.status(400).json({ error: 'Plate number is required.', code: 'INVALID_INPUT' });
    }
    // رسوم الترقية بالقطع الذهبية تُدفع مرة لكل طلب، وتُسترد إذا رُفض الطلب.
    const fee = Number(cfg().partnerUpgradeCostCoins) || 0;
    const alreadyPaid = cur && cur.status === 'pending' && cur.type === type && cur.feePaid > 0;
    let feePaid = alreadyPaid ? cur.feePaid : 0;
    if (fee > 0 && !alreadyPaid) {
      if (!spend(req.user.userId, fee, `ترقية الحساب: ${PARTNER_TYPES[type].label || type}`, req.user.userId)) {
        return res.status(402).json({
          error: 'Not enough coins.',
          code: 'INSUFFICIENT_COINS',
          needed: fee,
          balance: ledgerFor(req.user.userId).balance,
        });
      }
      feePaid = fee;
    }
    store.partners[req.user.userId] = {
      ...(cur || {}),
      feePaid,
      userId: req.user.userId,
      type,
      businessName,
      city: str(b.city, 40),
      description: str(b.description, 400),
      docs,
      vehicle,
      status: 'pending',
      note: '',
      createdAt: (cur && cur.createdAt) || new Date().toISOString(),
      submittedAt: new Date().toISOString(),
    };
    saveStore(store);
    res.status(201).json({ ok: true, partner: publicPartner(store.partners[req.user.userId], { full: true }) });
  });

  app.patch('/api/partner/me', requireAppKey, requireUser, (req, res) => {
    const p = partnerOf(req.user.userId);
    if (!p) return res.status(404).json({ error: 'Register first.', code: 'NOT_PARTNER' });
    const b = req.body || {};
    if (b.businessName !== undefined) {
      const n = str(b.businessName, 60).trim();
      if (n.length < 2) return res.status(400).json({ error: 'Business name is required.', code: 'INVALID_INPUT' });
      p.businessName = n;
    }
    if (b.description !== undefined) p.description = str(b.description, 400);
    for (const k of ['logoUrl', 'coverUrl']) {
      if (b[k] !== undefined) {
        const url = String(b[k] || '');
        if (url && !PRIVATE_MEDIA.test(url)) return res.status(400).json({ error: 'Upload the image first.', code: 'MEDIA_REQUIRED' });
        p[k] = url;
      }
    }
    if (b.sections !== undefined) {
      p.sections = (Array.isArray(b.sections) ? b.sections : []).map((x) => str(x, 30).trim()).filter(Boolean).slice(0, 20);
    }
    saveStore(store);
    res.json({ ok: true, partner: publicPartner(p, { full: true }) });
  });

  // ── متجر الجهة (عام) ──
  app.get('/api/stores/:userId', requireAppKey, (req, res) => {
    const p = partnerOf(str(req.params.userId, 64));
    if (!p || p.status !== 'approved' || p.type === 'driver') return res.status(404).json({ error: 'Store not found.', code: 'NOT_FOUND' });
    const listings = Object.values(store.listings || {})
      .filter((l) => l.userId === p.userId && l.status === 'active')
      .map((l) => ({ id: l.id, title: l.title, priceSar: l.priceSar, imageUrl: l.imageUrl || '', section: l.section || '', categoryId: l.categoryId }));
    res.json({ ok: true, store: publicPartner(p), listings });
  });

  app.get('/api/stores', requireAppKey, (req, res) => {
    const type = str(req.query.type, 30);
    const list = Object.values(store.partners)
      .filter((p) => p.status === 'approved' && p.type !== 'driver' && (!type || p.type === type))
      .map((p) => publicPartner(p));
    res.json({ ok: true, stores: list });
  });

  // ── السائقون: الحضور والطلبات القريبة ──
  app.post('/api/partner/online', requireAppKey, requireUser, (req, res) => {
    const p = partnerOf(req.user.userId);
    if (!isDriver(p)) return res.status(403).json({ error: 'Approved drivers only.', code: 'NOT_APPROVED' });
    const b = req.body || {};
    p.online = b.online === true;
    const lat = Number(b.lat);
    const lng = Number(b.lng);
    if (Number.isFinite(lat) && Number.isFinite(lng) && Math.abs(lat) <= 90 && Math.abs(lng) <= 180) {
      const speed = Number(b.speed);
      const heading = Number(b.heading);
      p.lastLocation = {
        lat: Math.round(lat * 1e5) / 1e5,
        lng: Math.round(lng * 1e5) / 1e5,
        speedKmh: Number.isFinite(speed) && speed >= 0 ? Math.round(speed * 3.6) : null,
        heading: Number.isFinite(heading) ? Math.round(heading) : null,
        at: new Date().toISOString(),
      };
      // مسار الرحلة الجارية لعرض حركة السيارة للعميل.
      for (const r of Object.values(store.shippingRequests || {})) {
        if (r.driverId === p.userId && ['assigned', 'onTheWay'].includes(r.status)) {
          r.track = (Array.isArray(r.track) ? r.track : []).concat([{ lat: p.lastLocation.lat, lng: p.lastLocation.lng, at: p.lastLocation.at }]).slice(-300);
        }
      }
    }
    if (b.online !== undefined) saveStore(store);
    res.json({ ok: true, online: p.online });
  });

  const jobView = (r, p) => {
    const listing = r.listingId ? (store.listings || {})[r.listingId] : null;
    const photos = [...(r.photos || []), ...((listing && listing.images) || [])].slice(0, 8);
    const mine = r.driverId === p.userId;
    return {
      id: r.id,
      itemTitle: r.itemTitle || (listing && listing.title) || 'شحنة',
      vehicle: r.vehicle,
      pickup: r.pickup,
      pickupLabel: r.pickupLabel || '',
      dropoff: r.dropoff,
      distanceKm: r.distanceKm,
      fromMeKm: distanceKm(p.lastLocation, r.pickup),
      estimatedCost: r.estimatedCost,
      finalCost: r.finalCost,
      schedule: r.schedule,
      helpers: r.helpers,
      note: r.note,
      photos,
      status: r.status,
      createdAt: r.createdAt,
      myOffer: (r.offers || []).find((o) => o.driverId === p.userId) || null,
      // بيانات الزبون تظهر للسائق بعد قبول الطلب فقط.
      customerName: mine ? r.userName : '',
      customerPhone: mine ? r.contactPhone || r.phone : '',
    };
  };

  app.get('/api/partner/jobs', requireAppKey, requireUser, (req, res) => {
    const p = partnerOf(req.user.userId);
    if (!isDriver(p)) return res.status(403).json({ error: 'Approved drivers only.', code: 'NOT_APPROVED' });
    const radius = Number(cfg().driverRadiusKm) || 30;
    const rejected = new Set(p.rejectedJobs || []);
    const all = Object.values(store.shippingRequests || {});
    const available = all
      .filter((r) => r.status === 'pending' && !rejected.has(r.id) && r.userId !== p.userId)
      .map((r) => jobView(r, p))
      .filter((j) => j.fromMeKm === null || j.fromMeKm <= radius)
      .sort((a, b) => (a.fromMeKm ?? 1e9) - (b.fromMeKm ?? 1e9));
    const mine = all
      .filter((r) => r.driverId === p.userId)
      .sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)))
      .slice(0, 50)
      .map((r) => jobView(r, p));
    res.json({ ok: true, available, mine, balance: ledgerFor(p.userId).balance, acceptFee: Number(cfg().driverAcceptFeeCoins) || 0 });
  });

  function jobFor(req, res) {
    const p = partnerOf(req.user.userId);
    if (!isDriver(p)) {
      res.status(403).json({ error: 'Approved drivers only.', code: 'NOT_APPROVED' });
      return [];
    }
    const r = (store.shippingRequests || {})[str(req.params.id, 64)];
    if (!r) {
      res.status(404).json({ error: 'Request not found.', code: 'NOT_FOUND' });
      return [];
    }
    return [p, r];
  }

  function assign(r, p, price) {
    const u = store.users[p.userId] || {};
    r.status = 'assigned';
    r.driverId = p.userId;
    r.driverName = p.businessName || u.name || 'سائق';
    r.driverPhone = u.phone || '';
    r.finalCost = price;
    r.assignedAt = new Date().toISOString();
    r.updatedAt = r.assignedAt;
    notify({
      title: 'تم قبول طلب الشحن 🚚',
      body: `${r.driverName} — ${r.driverPhone} — السعر ${price} ريال`,
      audience: r.userId,
      kind: 'request',
      ref: r.id,
    });
  }

  // قبول الطلب: يتطلب رصيداً يكفي عمولة القبول (أرباح التطبيق).
  app.post('/api/partner/jobs/:id/accept', requireAppKey, requireUser, (req, res) => {
    const [p, r] = jobFor(req, res);
    if (!p) return;
    if (r.status !== 'pending') return res.status(409).json({ error: 'Already taken.', code: 'JOB_TAKEN' });
    const fee = Number(cfg().driverAcceptFeeCoins) || 0;
    if (!spend(p.userId, fee, `عمولة قبول طلب شحن ${r.id}`, r.id)) {
      return res.status(402).json({ error: 'Top up your wallet to accept jobs.', code: 'INSUFFICIENT_COINS', needed: fee, balance: ledgerFor(p.userId).balance });
    }
    assign(r, p, Number(r.estimatedCost) || 0);
    saveStore(store);
    res.json({ ok: true, job: jobView(r, p), balance: ledgerFor(p.userId).balance });
  });

  // عرض سعر مختلف: يصل للزبون ويقرر هو.
  app.post('/api/partner/jobs/:id/offer', requireAppKey, requireUser, (req, res) => {
    const [p, r] = jobFor(req, res);
    if (!p) return;
    if (r.status !== 'pending') return res.status(409).json({ error: 'Already taken.', code: 'JOB_TAKEN' });
    const price = Math.round(Number(req.body && req.body.price));
    if (!Number.isFinite(price) || price < 1 || price > 1e6) return res.status(400).json({ error: 'Invalid price.', code: 'INVALID_INPUT' });
    const fee = Number(cfg().driverAcceptFeeCoins) || 0;
    if (ledgerFor(p.userId).balance < fee) {
      return res.status(402).json({ error: 'Top up your wallet first.', code: 'INSUFFICIENT_COINS', needed: fee, balance: ledgerFor(p.userId).balance });
    }
    const u = store.users[p.userId] || {};
    r.offers = (r.offers || []).filter((o) => o.driverId !== p.userId);
    r.offers.push({ driverId: p.userId, driverName: p.businessName || u.name || 'سائق', vehicle: (p.vehicle || {}).kind || '', price, at: new Date().toISOString() });
    r.updatedAt = new Date().toISOString();
    notify({ title: 'عرض سعر جديد لشحنتك', body: `${p.businessName}: ${price} ريال`, audience: r.userId, kind: 'request', ref: r.id });
    saveStore(store);
    res.json({ ok: true, job: jobView(r, p) });
  });

  app.post('/api/partner/jobs/:id/reject', requireAppKey, requireUser, (req, res) => {
    const [p, r] = jobFor(req, res);
    if (!p) return;
    p.rejectedJobs = [...new Set([...(p.rejectedJobs || []), r.id])].slice(-500);
    r.offers = (r.offers || []).filter((o) => o.driverId !== p.userId);
    saveStore(store);
    res.json({ ok: true });
  });

  app.post('/api/partner/jobs/:id/status', requireAppKey, requireUser, (req, res) => {
    const [p, r] = jobFor(req, res);
    if (!p) return;
    if (r.driverId !== p.userId) return res.status(403).json({ error: 'Not your job.', code: 'FORBIDDEN' });
    const next = req.body && req.body.status;
    const allowed = { assigned: ['onTheWay'], onTheWay: ['delivered'] };
    if (!(allowed[r.status] || []).includes(next)) return res.status(400).json({ error: 'Invalid status change.', code: 'INVALID_INPUT' });
    r.status = next;
    r.updatedAt = new Date().toISOString();
    if (next === 'delivered') p.completedJobs = (p.completedJobs || 0) + 1;
    notify({
      title: next === 'onTheWay' ? 'السائق في الطريق إليك 🚚' : 'تم توصيل شحنتك ✅',
      body: `${r.itemTitle || 'شحنتك'} — ${r.driverName}`,
      audience: r.userId,
      kind: 'request',
      ref: r.id,
    });
    saveStore(store);
    res.json({ ok: true, job: jobView(r, p) });
  });

  // العميل يتابع حركة السيارة مباشرة.
  app.get('/api/requests/shipping/:id/track', requireAppKey, requireUser, (req, res) => {
    const r = (store.shippingRequests || {})[str(req.params.id, 64)];
    if (!r || r.userId !== req.user.userId) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    const p = r.driverId ? partnerOf(r.driverId) : null;
    const live = ['assigned', 'onTheWay'].includes(r.status) && p ? p.lastLocation || null : null;
    const target = r.status === 'onTheWay' ? r.dropoff : r.pickup;
    const remainingKm = live ? distanceKm(live, target) : null;
    const speed = live && live.speedKmh && live.speedKmh > 5 ? live.speedKmh : 35;
    res.json({
      ok: true,
      status: r.status,
      driverName: r.driverName || '',
      driverPhone: ['assigned', 'onTheWay'].includes(r.status) ? r.driverPhone || '' : '',
      vehicle: p && p.vehicle ? p.vehicle : null,
      pickup: r.pickup,
      dropoff: r.dropoff,
      driver: live,
      stale: live ? Date.now() - Date.parse(live.at) > 2 * 60000 : null,
      remainingKm,
      etaMinutes: remainingKm === null ? null : Math.max(1, Math.round((remainingKm / speed) * 60)),
      track: (r.track || []).slice(-150),
      offers: r.status === 'pending' ? r.offers || [] : [],
    });
  });

  // الزبون يقبل عرض سائق (من تطبيق المستخدمين).
  app.post('/api/requests/shipping/:id/accept-offer', requireAppKey, requireUser, (req, res) => {
    const r = (store.shippingRequests || {})[str(req.params.id, 64)];
    if (!r || r.userId !== req.user.userId) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    if (r.status !== 'pending') return res.status(409).json({ error: 'Already assigned.', code: 'JOB_TAKEN' });
    const offer = (r.offers || []).find((o) => o.driverId === str(req.body && req.body.driverId, 64));
    const p = offer && partnerOf(offer.driverId);
    if (!offer || !isDriver(p)) return res.status(404).json({ error: 'Offer not available.', code: 'NOT_FOUND' });
    const fee = Number(cfg().driverAcceptFeeCoins) || 0;
    if (!spend(p.userId, fee, `عمولة قبول طلب شحن ${r.id}`, r.id)) {
      return res.status(409).json({ error: 'Driver cannot take the job right now.', code: 'DRIVER_UNAVAILABLE' });
    }
    assign(r, p, offer.price);
    notify({ title: 'قبل الزبون عرضك ✅', body: `${r.itemTitle || 'شحنة'} بسعر ${offer.price} ريال`, audience: p.userId, kind: 'job', ref: r.id });
    saveStore(store);
    res.json({ ok: true, request: r });
  });

  // تنبيه فوري للسائقين المتصلين القريبين عند طلب شحن جديد.
  events.on('shipping.created', (r) => {
    const radius = Number(cfg().driverRadiusKm) || 30;
    for (const p of Object.values(store.partners)) {
      if (!isDriver(p) || !p.online || p.userId === r.userId) continue;
      const d = distanceKm(p.lastLocation, r.pickup);
      if (d !== null && d > radius) continue;
      notify({
        title: 'طلب نقل جديد قريب منك 📦',
        body: `${r.itemTitle || 'شحنة'}${d !== null ? ` — يبعد ${d} كم` : ''} — ${r.estimatedCost || 0} ريال`,
        audience: p.userId,
        kind: 'job',
        ref: r.id,
      });
    }
    saveStore(store);
  });

  // ── الإدارة ──
  app.get('/api/admin/partners', requirePerm('partners.manage'), (req, res) => {
    const status = str(req.query.status, 16) || 'pending';
    const type = str(req.query.type, 30);
    const list = Object.values(store.partners)
      .filter((p) => (status === 'all' || p.status === status) && (!type || p.type === type))
      .sort((a, b) => String(b.submittedAt || b.createdAt).localeCompare(String(a.submittedAt || a.createdAt)))
      .map((p) => ({ ...publicPartner(p, { full: true, admin: req.admin }), balance: ledgerFor(p.userId).balance, docLabels: (PARTNER_TYPES[p.type] || {}).docs || {} }));
    const counts = {};
    for (const p of Object.values(store.partners)) counts[p.status] = (counts[p.status] || 0) + 1;
    res.json({ ok: true, partners: list, counts, types: PARTNER_TYPES });
  });

  app.patch('/api/admin/partners/:userId', requirePerm('partners.manage'), (req, res) => {
    const p = partnerOf(str(req.params.userId, 64));
    if (!p) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    const status = STATUSES.includes(req.body && req.body.status) ? req.body.status : null;
    if (!status) return res.status(400).json({ error: 'Invalid status.', code: 'INVALID_INPUT' });
    if (status === 'rejected' && p.feePaid > 0) {
      // استرداد رسوم الترقية عند الرفض.
      store.grants.push({
        id: 'g' + require('crypto').randomBytes(8).toString('hex'),
        type: 'REFUND',
        source: 'partner',
        userId: p.userId,
        coins: p.feePaid,
        reason: 'استرداد رسوم ترقية الحساب',
        recordedAt: new Date().toISOString(),
      });
      p.feePaid = 0;
    }
    p.status = status;
    p.note = str(req.body.note, 300);
    p.reviewedAt = new Date().toISOString();
    p.reviewedBy = req.admin.username;
    if (status !== 'approved') p.online = false;
    const msg = {
      approved: ['تم اعتماد حساب الأعمال ✅', 'يمكنك الآن البدء باستقبال الطلبات والبيع.'],
      rejected: ['تعذر اعتماد حسابك', p.note || 'راجع المستندات وأعد الإرسال.'],
      suspended: ['تم إيقاف حساب الأعمال', p.note || 'تواصل مع الدعم.'],
      pending: ['حسابك قيد المراجعة', ''],
    }[status];
    notify({ title: msg[0], body: msg[1], audience: p.userId, kind: 'partner' });
    audit(req, 'partner.review', { userId: p.userId, status });
    saveStore(store);
    res.json({ ok: true, partner: publicPartner(p, { full: true, admin: req.admin }) });
  });

  return { partnerOf, publicPartner, PARTNER_TYPES };
}

module.exports = { registerPartnerRoutes, PARTNER_TYPES, distanceKm };


