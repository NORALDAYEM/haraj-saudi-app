'use strict';
// تطبيق «حراج أعمال»: السائقون والمعارض والمكاتب والفنادق وأصحاب الشقق.
const { settingsOf, countryNow } = require('./country_env');
const { apart, groupOf } = require('./test_accounts');
const { own } = require('./safe');
const { str, events, phoneFor } = require('./admin');
const {
  pricingOf,
  quote,
  sanitizePricing,
  recordCommission,
  duesOf,
  RIDE_VEHICLES,
  RIDE_SERVICES,
  SERVICE_VEHICLES,
  cleanPlate,
  serviceOf,
  mediaList,
  vehicleFits,
} = require('./ride_pricing');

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
  restaurant: {
    label: 'مطعم أو أسرة منتجة',
    docs: { commercial_register: 'السجل التجاري أو وثيقة العمل الحر', id_photo: 'هوية المالك', shop_photo: 'صورة المطعم أو المطبخ' },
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
  const { store, saveStore, requireAppKey, adminApi, control } = deps;
  const { requirePerm, requireUser, audit, notify, wallet, spend, ledgerFor, requireReauth, hasPerm, forbidden, inScope } = adminApi;
  store.partners = store.partners && typeof store.partners === 'object' ? store.partners : {};

  const cfg = () => settingsOf(store, 'appConfig');
  const partnerOf = (uid) => own(store.partners, uid) || null;
  const isDriver = (p) => p && p.type === 'driver' && p.status === 'approved';
  const iso = () => new Date().toISOString();

  // نموذج العمولة: رسوم القبول القديمة (5 عملات) تصبح صفراً مرة واحدة، والتطبيق يأخذ نسبة من المشوار.
  function ensureRides() {
    const a = store.appConfig || {};
    if (!a.ridesCommissionModel) {
      if (Number(a.driverAcceptFeeCoins) === 5) a.driverAcceptFeeCoins = 0;
      a.ridesCommissionModel = true;
    }
  }
  ensureRides();
  events.on('store.loaded', ensureRides);

  // ─────────── الإرسال لأقرب سائق: واحداً تلو الآخر، ثم للجميع إن لم يقبل أحد ───────────
  const duesBlocked = (driverId) => {
    const max = Number(pricingOf(store).maxDriverDuesSar) || 0;
    return max > 0 && duesOf(store, driverId) >= max;
  };
  /** موقع السائق مباشر: وصل منه تحديث خلال المدة التي تحددها الإدارة. */
  const isLiveAt = (p) => Boolean(p.lastLocation && Date.now() - Date.parse(p.lastLocation.at) <= control.get('rides.liveMaxAgeSec') * 1000);
  const liveOk = (p) => !control.get('rides.liveRequired') || isLiveAt(p);
  const activeTrips = (p) => Object.values(store.shippingRequests || {}).filter((r) => r.driverId === p.userId && ['assigned', 'onTheWay'].includes(r.status));
  /** يرد بالرفض ويعيد true إن كان الموقع المباشر إجبارياً وغير واصل. */
  const locationMissing = (p, res) => {
    if (liveOk(p)) return false;
    res.status(409).json({ error: 'شغّل الموقع المباشر أولاً. لا يمكن استلام الطلبات أو توصيلها بدونه.', code: 'DRIVER_LOCATION' });
    return true;
  };
  const eligible = (driverId, r) => {
    const p = partnerOf(driverId);
    return isDriver(p) && p.online && liveOk(p) && !partyOf(r, p.userId) && !duesBlocked(driverId) && takes(p, r);
  };
  /** صاحب الطلب ومطعمه لا يكونان مندوبه، وطلبات حسابات التجربة لسائقها وحده. */
  const partyOf = (r, uid) => r.userId === uid || r.sellerId === uid || apart(store, r.userId, uid);
  /** سيارته تناسب الطلب، ونوع الطلب مما اختار استقباله. سائق التجربة يستقبل كل الأنواع ليجربها صاحبه. */
  const takes = (p, r) => groupOf(store, p.userId) !== '' ||
    (!control.get('rides.vehicleMatch') || vehicleFits(p.vehicle && p.vehicle.kind, r.vehicle)) &&
    (!control.get('rides.pickServices') || !Array.isArray(p.services) || !p.services.length || p.services.includes(serviceOf(r)));
  /** السائقون المتصلون القريبون مرتبون: نفس نوع السيارة أولاً ثم الأقرب. */
  function candidates(r) {
    const radius = Number(cfg().driverRadiusKm) || 30;
    const from = r.pickup || r.dropoff;
    return Object.values(store.partners)
      .filter((p) => eligible(p.userId, r))
      .map((p) => ({
        id: p.userId,
        d: distanceKm(p.lastLocation, from),
        match: !p.vehicle || !p.vehicle.kind || p.vehicle.kind === r.vehicle,
      }))
      .filter((x) => x.d === null || x.d <= radius)
      // كل المرشحين يناسبون الطلب عند إلزام نوع السيارة، فالأقرب أولاً.
      .sort((a, b) => (control.get('rides.vehicleMatch') ? 0 : Number(b.match) - Number(a.match)) || (a.d ?? 1e9) - (b.d ?? 1e9))
      .map((x) => x.id)
      .slice(0, control.get('rides.maxCandidates'));
  }
  const currentDriver = (r) =>
    r.dispatch && r.dispatch.mode === 'sequential' ? r.dispatch.queue[r.dispatch.index] || null : null;
  const isBroadcast = (r) => !r.dispatch || r.dispatch.mode === 'broadcast';

  function offerTo(r) {
    const driverId = currentDriver(r);
    if (!driverId) return;
    r.dispatch.offeredAt = iso();
    const p = partnerOf(driverId);
    const d = p ? distanceKm(p.lastLocation, r.pickup || r.dropoff) : null;
    notify({
      title: 'طلب جديد لك 🚗',
      body: `${r.itemTitle || 'مشوار'} — ${r.estimatedCost || 0} ر.س كاش${d !== null ? ` — يبعد ${d} كم` : ''}. اقبل أو ارفض أو عدّل السعر خلال ${pricingOf(store).dispatchTimeoutSec} ثانية`,
      audience: driverId,
      kind: 'job',
      category: 'driverjobs',
      ref: r.id,
    });
  }

  function broadcast(r) {
    r.dispatch = { ...(r.dispatch || {}), mode: 'broadcast', broadcastAt: iso() };
    const radius = Number(cfg().driverRadiusKm) || 30;
    const declined = new Set(((r.dispatch && r.dispatch.declined) || []).map((x) => x.driverId));
    for (const p of Object.values(store.partners)) {
      if (!eligible(p.userId, r) || declined.has(p.userId)) continue;
      const d = distanceKm(p.lastLocation, r.pickup || r.dropoff);
      if (d !== null && d > radius) continue;
      notify({
        title: 'طلب نقل جديد قريب منك 📦',
        body: `${r.itemTitle || 'شحنة'}${d !== null ? ` — يبعد ${d} كم` : ''} — ${r.estimatedCost || 0} ر.س كاش`,
        audience: p.userId,
        kind: 'job',
        category: 'driverjobs',
        ref: r.id,
      });
    }
  }

  function startDispatch(r) {
    const queue = candidates(r);
    r.dispatch = { mode: 'sequential', queue, index: 0, offeredAt: iso(), declined: [] };
    if (!queue.length) broadcast(r);
    else offerTo(r);
  }

  /** السائق الحالي رفض أو انتهت مهلته: ننتقل للأقرب التالي. */
  function advance(r, reason) {
    const d = r.dispatch;
    if (!d || d.mode !== 'sequential') return;
    const cur = currentDriver(r);
    if (cur) d.declined = [...(d.declined || []), { driverId: cur, reason, at: iso() }];
    if (r.pendingOffer && r.pendingOffer.driverId === cur) {
      r.offers = (r.offers || []).filter((o) => o.driverId !== cur);
      r.pendingOffer = null;
    }
    d.index += 1;
    while (d.index < d.queue.length && !eligible(d.queue[d.index], r)) d.index += 1;
    r.updatedAt = iso();
    if (d.index >= d.queue.length) {
      broadcast(r);
      notify({
        title: 'نبحث لك عن سائق',
        body: 'أقرب السائقين لم يقبلوا بعد، وطلبك متاح الآن لكل السائقين القريبين.',
        audience: r.userId,
        kind: 'request',
        ref: r.id,
      });
    } else {
      offerTo(r);
    }
  }

  /** يتقدّم بالإرسال عند انتهاء المهلة. يعيد true إذا تغيّر الطلب. */
  function tick(r) {
    if (!r || r.status !== 'pending' || !r.dispatch || r.dispatch.mode !== 'sequential') return false;
    const P = pricingOf(store);
    const now = Date.now();
    if (r.pendingOffer) {
      if (now - Date.parse(r.pendingOffer.at) > P.customerOfferTimeoutSec * 1000) {
        advance(r, 'offerExpired');
        return true;
      }
      return false;
    }
    if (now - Date.parse(r.dispatch.offeredAt) > P.dispatchTimeoutSec * 1000) {
      advance(r, 'timeout');
      return true;
    }
    return false;
  }
  // المهمة الدورية بلا مستخدم، فتقرأ كل طلب بإعدادات دولة صاحبه.
  const countryOfRide = (r) => (own(store.users, r.userId) || {}).country || 'SA';
  const tickAll = () => {
    let changed = false;
    for (const r of Object.values(store.shippingRequests || {})) if (control.inCountry(countryOfRide(r), () => tick(r))) changed = true;
    if (checkLive()) changed = true;
    if (changed) saveStore(store);
  };

  /** سائق لديه طلب جارٍ وانقطع موقعه: تنبيه واحد لكل انقطاع. */
  function checkLive() {
    let changed = false;
    for (const p of Object.values(store.partners)) {
      if (!isDriver(p) || p.liveLostAt) continue;
      const lost = control.inCountry((own(store.users, p.userId) || {}).country || 'SA', () => control.get('rides.liveRequired') && control.get('rides.liveLostAlert') && !isLiveAt(p));
      if (!lost) continue;
      const r = activeTrips(p)[0];
      if (!r) continue;
      p.liveLostAt = iso();
      changed = true;
      notify({ title: 'موقعك المباشر متوقف 📍', body: `العميل لا يرى موقعك في طلب ${r.itemTitle || 'التوصيل'}. افتح التطبيق وشغّل الموقع.`, audience: p.userId, kind: 'job', ref: r.id });
    }
    return changed;
  }
  setInterval(tickAll, 10000).unref();

  const publicPartner = (p, { full = false, admin = null } = {}) => {
    if (!p) return null;
    const u = store.users[p.userId] || {};
    const out = {
      userId: p.userId,
      type: p.type,
      typeLabel: control.optionLabel('partner.types', p.type) || p.type,
      businessName: p.businessName,
      description: p.description || '',
      logoUrl: p.logoUrl || '',
      coverUrl: p.coverUrl || '',
      city: p.city || '',
      sections: p.sections || [],
      sectionPhotos: p.sectionPhotos || {},
      status: p.status,
      verified: p.status === 'approved',
      rating: p.rating || null,
      completedJobs: p.completedJobs || 0,
    };
    if (full) {
      Object.assign(out, {
        docs: p.docs || {},
        vehicle: p.vehicle || null,
        services: p.services || [],
        // ما تستطيعه مركبته، ليختار منه.
        ableServices: servicesFor(p.vehicle, null),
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

  /** الوثائق المطلوبة لنوع الحساب. النوع الذي أضافته الإدارة تكفيه وثائق النشاط العامة. */
  const docsOf = (type) => (own(PARTNER_TYPES, type) || { docs: { commercial_register: 'السجل التجاري', id_photo: 'هوية المالك' } }).docs;
  /** الأنواع بأسمائها من الإدارة: المفعّل للتقديم، والكل لعرض الحسابات القائمة. */
  const partnerTypes = (activeOnly) =>
    Object.fromEntries(control.options('partner.types').filter((t) => t.active || !activeOnly).map((t) => [t.id, { label: t.label, docs: docsOf(t.id) }]));

  function refundUpgrade(p, reason) {
    const paid = wallet.lastSpend(p.userId, p.userId, 'partners');
    if (paid && paid.coins === p.feePaid) wallet.refund(paid, reason);
    else wallet.add({ type: 'REFUND', source: 'partner', userId: p.userId, coins: p.feePaid, reason, section: 'partners' });
  }

  // ── التسجيل ──
  app.get('/api/partner/types', requireAppKey, (req, res) => {
    res.json({ ok: true, types: partnerTypes(true) });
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
    const types = partnerTypes(true);
    const type = own(types, b.type) ? b.type : null;
    if (!type) return res.status(400).json({ error: 'Choose your business type.', code: 'INVALID_INPUT' });
    const businessName = str(b.businessName, 60).trim();
    if (businessName.length < 2) return res.status(400).json({ error: 'Business name is required.', code: 'INVALID_INPUT' });
    const cur = partnerOf(req.user.userId);
    if (cur && cur.status === 'approved' && cur.type === type) {
      return res.status(409).json({ error: 'Already approved.', code: 'ALREADY_APPROVED' });
    }
    if (cur && cur.status === 'suspended') return res.status(403).json({ error: 'Account suspended.', code: 'SUSPENDED' });
    const docs = {};
    const required = types[type].docs;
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
        kind: RIDE_VEHICLES.includes(v.kind) ? v.kind : 'pickup',
        plate: cleanPlate(v.plate),
        // لوحة كل دولة بشكلها، ودولة السائق من رقم جواله.
        country: (store.users[req.user.userId] || {}).country || 'SA',
        model: str(v.model, 40),
        color: str(v.color, 20),
      };
      if (!vehicle.plate) return res.status(400).json({ error: 'اكتب أرقام اللوحة.', code: 'INVALID_INPUT' });
    }
    // رسوم الترقية بالقطع الذهبية تُدفع مرة لكل طلب، وتُسترد إذا رُفض الطلب.
    const fee = Number(cfg().partnerUpgradeCostCoins) || 0;
    // تغيير النوع قبل المراجعة لا يُدفع مرتين: الرسوم نفسها تنتقل إلى الطلب الجديد.
    const alreadyPaid = cur && cur.status === 'pending' && cur.feePaid > 0;
    let feePaid = alreadyPaid ? cur.feePaid : 0;
    if (fee > 0 && !alreadyPaid) {
      if (!spend(req.user.userId, fee, `ترقية الحساب: ${types[type].label}`, req.user.userId, 'partners')) {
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
      services: servicesFor(vehicle, b.services),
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
    if (b.services !== undefined) {
      const picked = Array.isArray(b.services) ? RIDE_SERVICES.filter((x) => b.services.includes(x)) : [];
      if (!picked.length) return res.status(400).json({ error: 'اختر نوعاً واحداً على الأقل من الطلبات.', code: 'INVALID_INPUT' });
      p.services = picked;
    }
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
    const viewerId = (adminApi.optionalUser(req) || {}).userId || null;
    const type = str(req.query.type, 30);
    const list = Object.values(store.partners)
      .filter((p) => p.status === 'approved' && p.type !== 'driver' && (!type || p.type === type) && !apart(store, viewerId, p.userId))
      .map((p) => publicPartner(p));
    res.json({ ok: true, stores: list });
  });

  // ── السائقون: الحضور والطلبات القريبة ──
  app.post('/api/partner/online', requireAppKey, requireUser, (req, res) => {
    const p = partnerOf(req.user.userId);
    if (!isDriver(p)) return res.status(403).json({ error: 'Approved drivers only.', code: 'NOT_APPROVED' });
    const b = req.body || {};
    const lat = b.lat == null ? NaN : Number(b.lat);
    const lng = b.lng == null ? NaN : Number(b.lng);
    const located = Number.isFinite(lat) && Number.isFinite(lng) && Math.abs(lat) <= 90 && Math.abs(lng) <= 180;
    if (b.online === true && !located && locationMissing(p, res)) return undefined;
    // تحديث الموقع وحده لا يغيّر حالة الاتصال.
    if (b.online !== undefined) p.online = b.online === true;
    if (located) {
      delete p.liveLostAt;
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
      for (const r of activeTrips(p)) {
        const track = Array.isArray(r.track) ? r.track : [];
        const last = track[track.length - 1];
        // السيارة الواقفة لا تملأ المسار بالنقطة نفسها.
        if (last && distanceKm(last, p.lastLocation) < 0.01) continue;
        r.track = track.concat([{ lat: p.lastLocation.lat, lng: p.lastLocation.lng, at: p.lastLocation.at }]).slice(-300);
      }
    }
    if (b.online !== undefined) saveStore(store);
    // الطلب المعروض عليه الآن، فيرن هاتفه ولو كان في صفحة أخرى من التطبيق.
    const offer = p.online ? Object.values(store.shippingRequests || {}).find((r) => r.status === 'pending' && !r.pendingOffer && currentDriver(r) === p.userId) : null;
    return res.json({ ok: true, online: p.online, activeTrips: activeTrips(p).length, offer: offer ? offer.id : null });
  });

  /** متوسط تقييم السائق وعدد التقييمات. */
  const ratingOf = (p) => ({
    avg: p.ratingCount ? Math.round(((Number(p.ratingSum) || 0) / p.ratingCount) * 10) / 10 : null,
    count: Number(p.ratingCount) || 0,
  });
  const P_VEHICLE_LABEL = (kind) => {
    const P = pricingOf(store);
    return (P.vehicles[kind] && P.vehicles[kind].label) || '';
  };

  /** بيانات الطرد للسائق: المحتوى والصور دائماً، وبيانات المستلم بعد قبول الطلب فقط. */
  const parcelForDriver = (r, mine) => {
    if (!r.parcel) return null;
    const { recipientName, recipientPhone, ...rest } = r.parcel;
    return {
      ...rest,
      categoryLabel: control.optionLabel('parcel.categories', rest.category) || '',
      sizeLabel: control.optionLabel('parcel.sizes', rest.size) || '',
      recipientName: mine ? recipientName : '',
      recipientPhone: mine ? recipientPhone : '',
    };
  };

  /** من يتتبع الطلب: صاحبه دائماً، ومستلمه، وبائعه حتى يستلم المندوب منه. */
  const viewerOf = (r, uid) => {
    if (r.userId === uid) return 'owner';
    if (!control.get('rides.partiesTrack')) return '';
    const h = adminApi.handover.holders(r);
    if (h.delivery === uid && ['assigned', 'onTheWay', 'delivered'].includes(r.status)) return 'recipient';
    return h.pickup === uid && ['assigned', 'onTheWay', 'delivered'].includes(r.status) ? 'seller' : '';
  };
  const codeHolder = (r, side) => (adminApi.handover.holders(r)[side] === r.userId ? 'customer' : side === 'pickup' ? 'seller' : 'recipient');
  const jobView = (r, p) => {
    const listing = r.listingId ? (store.listings || {})[r.listingId] : null;
    const photos = [...(r.photos || []), ...((listing && listing.images) || [])].slice(0, 8);
    const mine = r.driverId === p.userId;
    const service = serviceOf(r);
    return {
      id: r.id,
      service,
      parcel: parcelForDriver(r, mine),
      // رمز الخطوة القادمة فقط، فقد يكون لإحدى الخطوتين رمز دون الأخرى.
      // الطرد ونقل العفش: يلزم كود الاستلام عند الاستلام وكود التسليم عند التسليم، مع صور قبل وبعد.
      needsCode: Boolean(r.status === 'onTheWay' ? r.deliveryCode : r.pickupCode || (r.status === 'pending' && r.deliveryCode)),
      // من يعطي السائق الرمز: صاحب الطلب أو البائع والمستلم إن كان لهما حساب.
      codeWith: mine && (r.pickupCode || r.deliveryCode) ? { pickup: codeHolder(r, 'pickup'), delivery: codeHolder(r, 'delivery') } : null,
      needsPhotos: needsPhotos(r),
      // طلب مطعم أو متجر: يدفع المندوب قيمته للبائع عند الاستلام ويستلمها مع أجرته من العميل.
      cart: r.cartOrderId ? { sellerName: r.sellerName || '', goods: r.goodsTotal || 0, collect: Math.round(((r.goodsTotal || 0) + (Number(r.finalCost ?? r.estimatedCost) || 0)) * 100) / 100, receipt: mine ? r.receipt || null : null, receiptMode: control.get('cart.receipt'), sellerPhone: mine && r.status === 'assigned' ? (store.users[r.sellerId] || {}).phone || '' : '' } : null,
      pickupPhotos: r.pickupPhotos || [],
      deliveryPhotos: r.deliveryPhotos || [],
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
      dropoffLabel: r.dropoffLabel || '',
      paymentMethod: r.paymentMethod || 'cash',
      paymentLabel: r.paymentLabel || '',
      priceMin: r.priceMin || Math.round((Number(r.estimatedCost) || 0) * (1 - pricingOf(store).counterLimitPercent / 100)),
      priceMax: r.priceMax || Math.round((Number(r.estimatedCost) || 0) * (1 + pricingOf(store).counterLimitPercent / 100)),
      commission: r.commission ?? null,
      // الطلب معروض عليّ أنا تحديداً الآن (الأقرب): مع وقت انتهاء المهلة.
      offeredToMe: currentDriver(r) === p.userId && r.status === 'pending',
      offerExpiresAt:
        currentDriver(r) === p.userId && r.dispatch
          ? new Date(Date.parse(r.dispatch.offeredAt) + pricingOf(store).dispatchTimeoutSec * 1000).toISOString()
          : null,
      awaitingCustomer: Boolean(r.pendingOffer && r.pendingOffer.driverId === p.userId),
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
    let changed = false;
    for (const r of all) if (tick(r)) changed = true;
    if (changed) saveStore(store);
    // الطلب يظهر لأقرب سائق فقط، ثم لكل السائقين القريبين إن لم يقبله أحد.
    const available = all
      .filter((r) => r.status === 'pending' && !rejected.has(r.id) && !partyOf(r, p.userId) && takes(p, r))
      .filter((r) => (isBroadcast(r) ? true : currentDriver(r) === p.userId))
      .map((r) => jobView(r, p))
      .filter((j) => j.offeredToMe || j.fromMeKm === null || j.fromMeKm <= radius)
      .sort((a, b) => Number(b.offeredToMe) - Number(a.offeredToMe) || (a.fromMeKm ?? 1e9) - (b.fromMeKm ?? 1e9));
    const mine = all
      .filter((r) => r.driverId === p.userId)
      .sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)))
      .slice(0, 50)
      .map((r) => jobView(r, p));
    const P = pricingOf(store);
    res.json({
      ok: true,
      available,
      mine,
      balance: ledgerFor(p.userId).balance,
      acceptFee: Number(cfg().driverAcceptFeeCoins) || 0,
      dues: duesOf(store, p.userId),
      maxDues: P.maxDriverDuesSar,
      duesBlocked: duesBlocked(p.userId),
      rating: ratingOf(p),
      commissionPercent: P.commissionPercent,
      counterLimitPercent: P.counterLimitPercent,
      dispatchTimeoutSec: P.dispatchTimeoutSec,
      locationRequired: control.get('rides.liveRequired'),
      locationLive: isLiveAt(p),
    });
  });

  function jobFor(req, res) {
    const p = partnerOf(req.user.userId);
    if (!isDriver(p)) {
      res.status(403).json({ error: 'Approved drivers only.', code: 'NOT_APPROVED' });
      return [];
    }
    const r = own(store.shippingRequests, str(req.params.id, 64));
    if (!r) {
      res.status(404).json({ error: 'Request not found.', code: 'NOT_FOUND' });
      return [];
    }
    return [p, r];
  }

  const needsPhotos = (r) => (r.photosOn ?? Boolean(r.pickupCode && r.deliveryCode)) && serviceOf(r) !== 'ride' && !r.cartOrderId;
  const servicesFor = (vehicle, asked) => {
    if (!vehicle) return [];
    const able = RIDE_SERVICES.filter((s) => SERVICE_VEHICLES[s].some((v) => vehicleFits(vehicle.kind, v)));
    const picked = Array.isArray(asked) ? able.filter((s) => asked.includes(s)) : [];
    return picked.length ? picked : able;
  };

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
    adminApi.handover.announce(r);
  }

  // قبول الطلب: يتطلب رصيداً يكفي عمولة القبول (أرباح التطبيق).
  app.post('/api/partner/jobs/:id/accept', requireAppKey, requireUser, (req, res) => {
    const [p, r] = jobFor(req, res);
    if (!p) return;
    if (r.status !== 'pending') return res.status(409).json({ error: 'Already taken.', code: 'JOB_TAKEN' });
    if (locationMissing(p, res)) return;
    if (partyOf(r, p.userId) || !takes(p, r)) return res.status(409).json({ error: 'هذا الطلب لا يناسب سيارتك أو ما اخترت استقباله.', code: 'VEHICLE_MISMATCH' });
    tick(r);
    if (!isBroadcast(r) && currentDriver(r) !== p.userId) {
      return res.status(409).json({ error: 'This request is offered to another driver now.', code: 'NOT_OFFERED' });
    }
    if (duesBlocked(p.userId)) {
      return res.status(402).json({ error: 'Settle the app dues first.', code: 'DUES_LIMIT', dues: duesOf(store, p.userId) });
    }
    const fee = Number(cfg().driverAcceptFeeCoins) || 0;
    if (!spend(p.userId, fee, `عمولة قبول طلب شحن ${r.id}`, r.id, 'rides')) {
      return res.status(402).json({ error: 'Top up your wallet to accept jobs.', code: 'INSUFFICIENT_COINS', needed: fee, balance: ledgerFor(p.userId).balance });
    }
    r.pendingOffer = null;
    assign(r, p, Number(r.estimatedCost) || 0);
    saveStore(store);
    res.json({ ok: true, job: jobView(r, p), balance: ledgerFor(p.userId).balance });
  });

  // عرض سعر مختلف: يصل للزبون ويقرر هو.
  app.post('/api/partner/jobs/:id/offer', requireAppKey, requireUser, (req, res) => {
    const [p, r] = jobFor(req, res);
    if (!p) return;
    if (r.status !== 'pending') return res.status(409).json({ error: 'Already taken.', code: 'JOB_TAKEN' });
    if (locationMissing(p, res)) return;
    const price = Math.round(Number(req.body && req.body.price));
    if (!Number.isFinite(price) || price < 1 || price > 1e6) return res.status(400).json({ error: 'Invalid price.', code: 'INVALID_INPUT' });
    tick(r);
    if (!isBroadcast(r) && currentDriver(r) !== p.userId) {
      return res.status(409).json({ error: 'This request is offered to another driver now.', code: 'NOT_OFFERED' });
    }
    if (partyOf(r, p.userId) || !takes(p, r)) return res.status(409).json({ error: 'هذا الطلب لا يناسب سيارتك أو ما اخترت استقباله.', code: 'VEHICLE_MISMATCH' });
    // تعديل السعر مسموح ضمن حد تحدده الإدارة حول سعر التطبيق.
    const view = jobView(r, p);
    if (price < view.priceMin || price > view.priceMax) {
      return res.status(400).json({ error: 'Price out of the allowed range.', code: 'PRICE_RANGE', min: view.priceMin, max: view.priceMax });
    }
    if (duesBlocked(p.userId)) {
      return res.status(402).json({ error: 'Settle the app dues first.', code: 'DUES_LIMIT', dues: duesOf(store, p.userId) });
    }
    const fee = Number(cfg().driverAcceptFeeCoins) || 0;
    if (ledgerFor(p.userId).balance < fee) {
      return res.status(402).json({ error: 'Top up your wallet first.', code: 'INSUFFICIENT_COINS', needed: fee, balance: ledgerFor(p.userId).balance });
    }
    const u = store.users[p.userId] || {};
    r.offers = (r.offers || []).filter((o) => o.driverId !== p.userId);
    r.offers.push({ driverId: p.userId, driverName: p.businessName || u.name || 'سائق', vehicle: (p.vehicle || {}).kind || '', price, at: new Date().toISOString() });
    // في الإرسال المتسلسل ننتظر رد العميل على سعر هذا السائق قبل الانتقال لغيره.
    if (!isBroadcast(r)) r.pendingOffer = { driverId: p.userId, price, at: iso() };
    r.updatedAt = new Date().toISOString();
    notify({ title: 'عرض سعر جديد لشحنتك', body: `${p.businessName}: ${price} ريال`, audience: r.userId, kind: 'request', ref: r.id });
    saveStore(store);
    res.json({ ok: true, job: jobView(r, p) });
  });

  app.post('/api/partner/jobs/:id/reject', requireAppKey, requireUser, (req, res) => {
    const [p, r] = jobFor(req, res);
    if (!p) return;
    p.rejectedJobs = [...new Set([...(p.rejectedJobs || []), r.id])].slice(-500);
    if (r.status === 'pending' && currentDriver(r) === p.userId) advance(r, 'rejected');
    r.offers = (r.offers || []).filter((o) => o.driverId !== p.userId);
    saveStore(store);
    res.json({ ok: true });
  });

  /** فاتورة الدفع لطلب المتجر: المبلغ وصورته معاً. تعيد نص الخطأ إن وُجد. */
  function setReceipt(r, raw) {
    const mode = r.cartOrderId ? control.get('cart.receipt') : 'off';
    const given = raw && typeof raw === 'object' && mode !== 'off';
    if (!given) return mode === 'required' && !r.receipt ? 'صوّر فاتورة المتجر واكتب المبلغ الذي دفعته.' : '';
    const amount = typeof raw.amount === 'number' && Number.isFinite(raw.amount) ? Math.round(raw.amount * 100) / 100 : 0;
    const photos = mediaList(raw.photos, 3);
    if (amount <= 0 || amount > 1e6) return 'اكتب المبلغ الذي دفعته للمتجر.';
    if (!photos.length) return 'صوّر فاتورة المتجر.';
    const before = r.receipt && r.receipt.amount;
    r.receipt = { amount, photos, at: iso() };
    const gap = Math.round(Math.abs(amount - (r.goodsTotal || 0)) * 100) / 100;
    if (amount !== before && gap > control.get('cart.receiptGap')) adminApi.handover.alertReceipt(r);
    return '';
  }

  // إضافة الفاتورة بعد الاستلام أو تصحيحها، حتى تسليم الطلب.
  app.post('/api/partner/jobs/:id/receipt', requireAppKey, requireUser, (req, res) => {
    const [p, r] = jobFor(req, res);
    if (!p) return;
    if (r.driverId !== p.userId) return res.status(403).json({ error: 'Not your job.', code: 'FORBIDDEN' });
    if (!r.cartOrderId || r.status !== 'onTheWay' || control.get('cart.receipt') === 'off') {
      return res.status(409).json({ error: 'لا يمكن إضافة الفاتورة لهذا الطلب الآن.', code: 'CONFLICT' });
    }
    const wrong = setReceipt(r, req.body || {});
    if (wrong) return res.status(400).json({ error: wrong, code: 'RECEIPT_REQUIRED' });
    saveStore(store);
    return res.json({ ok: true, job: jobView(r, p) });
  });

  app.post('/api/partner/jobs/:id/status', requireAppKey, requireUser, (req, res) => {
    const [p, r] = jobFor(req, res);
    if (!p) return;
    if (r.driverId !== p.userId) return res.status(403).json({ error: 'Not your job.', code: 'FORBIDDEN' });
    const b = req.body || {};
    const next = b.status;
    const allowed = { assigned: ['onTheWay'], onTheWay: ['delivered'] };
    if (!(allowed[r.status] || []).includes(next)) return res.status(400).json({ error: 'Invalid status change.', code: 'INVALID_INPUT' });
    // البدء يشترط الموقع. الإنهاء يثبته رمز المستلم، فلا يعلق السائق عند ضعف الإشارة.
    if (next === 'onTheWay' && locationMissing(p, res)) return;
    const photos = mediaList(b.photos, 6);
    const ride = serviceOf(r) === 'ride';
    const expected = next === 'onTheWay' ? r.pickupCode : r.deliveryCode;
    if (expected) {
      // الطرد: كود الاستلام من المرسل وكود التسليم من المستلم، مع صور قبل وبعد التوصيل.
      const lockedUntil = Date.parse(r.codeLockUntil || '') || 0;
      if (lockedUntil > Date.now()) {
        return res.status(429).json({
          error: 'محاولات خاطئة كثيرة. حاول بعد قليل.',
          code: 'CODE_LOCKED',
          retryAfterSec: Math.ceil((lockedUntil - Date.now()) / 1000),
        });
      }
      const given = String(b.code || '').replace(/\D/g, '');
      if (given !== expected) {
        r.codeAttempts = (r.codeAttempts || 0) + 1;
        const left = Math.max(0, control.get('rides.codeTries') - r.codeAttempts);
        if (!left) {
          r.codeAttempts = 0;
          r.codeLockUntil = new Date(Date.now() + control.get('rides.codeLockMin') * 60000).toISOString();
          notify({
            title: 'تنبيه أمان على طلبك ⚠️',
            body: `أدخل السائق رمزاً خاطئاً عدة مرات لطلب ${r.itemTitle || 'التوصيل'}.`,
            audience: r.userId,
            kind: 'request',
            ref: r.id,
          });
        }
        saveStore(store);
        return res.status(400).json({
          error: ride
            ? next === 'onTheWay' ? 'رمز الركوب غير صحيح.' : 'رمز الوصول غير صحيح.'
            : next === 'onTheWay' ? 'رمز الاستلام غير صحيح.' : 'رمز التسليم غير صحيح.',
          code: 'WRONG_CODE',
          attemptsLeft: left,
        });
      }
      r.codeAttempts = 0;
    }
    if (needsPhotos(r) && !photos.length) {
      return res.status(400).json({
        error: next === 'onTheWay' ? 'صوّر الطلبية عند الاستلام.' : 'صوّر الطلبية عند التسليم.',
        code: 'HANDOVER_PHOTOS',
      });
    }
    if (next === 'onTheWay') {
      const wrong = setReceipt(r, b.receipt);
      if (wrong) return res.status(400).json({ error: wrong, code: 'RECEIPT_REQUIRED' });
      r.pickupPhotos = photos;
      r.pickedUpAt = iso();
    } else {
      r.deliveryPhotos = photos;
      r.deliveredAt = iso();
    }
    r.status = next;
    r.updatedAt = new Date().toISOString();
    if (next === 'delivered') {
      // العمولة تُسجَّل مرة لكل طلب، فوجودها يعني أن اكتماله احتُسب (مثلاً أعادته الإدارة ثم سلّمه السائق).
      if (!r.commissionRecorded) p.completedJobs = (p.completedJobs || 0) + 1;
      // الدفع كاش من العميل للسائق، وعمولة التطبيق تُسجَّل مستحقات على السائق.
      recordCommission(store, r);
    }
    const parcel = !ride;
    delete r.late;
    adminApi.handover.announce(r);
    adminApi.cart.followCourier(r);
    notify({
      title:
        next === 'onTheWay'
          ? parcel
            ? 'استلم المندوب طلبيتك 📦'
            : 'السائق في الطريق إليك 🚚'
          : parcel
            ? 'تم تسليم الطلبية للمستلم ✅'
            : ride ? 'وصلت وجهتك ✅' : 'تم توصيل شحنتك ✅',
      body: `${r.itemTitle || 'شحنتك'} — ${r.driverName}`,
      audience: r.userId,
      kind: 'request',
      ref: r.id,
    });
    saveStore(store);
    res.json({ ok: true, job: jobView(r, p) });
  });

  // العميل يتابع حركة السيارة مباشرة، ومعه المستلم، والبائع حتى يستلم المندوب منه.
  app.get('/api/requests/shipping/:id/track', requireAppKey, requireUser, (req, res) => {
    const r = own(store.shippingRequests, str(req.params.id, 64));
    const viewer = r ? viewerOf(r, req.user.userId) : '';
    if (!viewer) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    if (tick(r)) saveStore(store);
    const p = r.driverId ? partnerOf(r.driverId) : null;
    const sees = viewer === 'seller' ? ['assigned'] : ['assigned', 'onTheWay'];
    const live = sees.includes(r.status) && p ? p.lastLocation || null : null;
    const target = r.status === 'onTheWay' ? r.dropoff : r.pickup;
    const remainingKm = live ? distanceKm(live, target) : null;
    const speed = live && live.speedKmh && live.speedKmh > 5 ? live.speedKmh : 35;
    const du = r.driverId ? (store.users || {})[r.driverId] || {} : {};
    const owner = viewer === 'owner';
    const freshness = {
      stale: live ? !isLiveAt(p) : null,
      locationAgeSec: live ? Math.max(0, Math.round((Date.now() - Date.parse(live.at)) / 1000)) : null,
    };
    if (!owner) {
      // الطرف الآخر يرى المندوب ووجهته هو فقط، بلا عنوان الطرف الثاني ولا السعر.
      return res.json({
        ok: true,
        viewer,
        status: r.status,
        service: serviceOf(r),
        driverName: r.driverName || '',
        driverPhone: live ? r.driverPhone || '' : '',
        driverId: r.driverId || null,
        driverAvatar: du.avatarUrl || '',
        driverRating: p ? ratingOf(p) : null,
        rated: true,
        cancelable: false,
        vehicleLabel: p && p.vehicle && P_VEHICLE_LABEL(p.vehicle.kind),
        vehicle: p && p.vehicle ? p.vehicle : null,
        pickup: viewer === 'seller' ? r.pickup : null,
        dropoff: viewer === 'recipient' ? r.dropoff : null,
        driver: live,
        ...freshness,
        remainingKm: viewer === 'recipient' && r.status === 'assigned' ? null : remainingKm,
        etaMinutes: remainingKm === null || (viewer === 'recipient' && r.status === 'assigned') ? null : Math.max(1, Math.round((remainingKm / speed) * 60)),
        track: [],
        offers: [],
        ...adminApi.handover.codesFor(r, req.user.userId),
      });
    }
    return res.json({
      ok: true,
      viewer,
      status: r.status,
      driverName: r.driverName || '',
      driverPhone: ['assigned', 'onTheWay'].includes(r.status) ? r.driverPhone || '' : '',
      driverId: r.driverId || null,
      driverAvatar: du.avatarUrl || '',
      // تقييم السائق مثل أوبر.
      driverRating: p ? ratingOf(p) : null,
      rated: Boolean(r.rating),
      myRating: r.rating || null,
      cancelable: !r.cartOrderId && ['pending', 'assigned'].includes(r.status),
      vehicleLabel: p && p.vehicle && P_VEHICLE_LABEL(p.vehicle.kind),
      vehicle: p && p.vehicle ? p.vehicle : null,
      pickup: r.pickup,
      dropoff: r.dropoff,
      driver: live,
      ...freshness,
      remainingKm,
      etaMinutes: remainingKm === null ? null : Math.max(1, Math.round((remainingKm / speed) * 60)),
      track: (r.track || []).slice(-150),
      offers: r.status === 'pending' ? r.offers || [] : [],
      price: r.finalCost ?? r.estimatedCost,
      paymentMethod: r.paymentMethod || 'cash',
      paymentLabel: r.paymentLabel || '',
      service: serviceOf(r),
      parcel: r.parcel
        ? { ...r.parcel, categoryLabel: control.optionLabel('parcel.categories', r.parcel.category) || '', sizeLabel: control.optionLabel('parcel.sizes', r.parcel.size) || '' }
        : null,
      // كل رمز لصاحبه: رمز البائع أو المستلم المسجَّل يظهر في تطبيقه هو (handover.js).
      ...adminApi.handover.codesFor(r, req.user.userId),
      pickupPhotos: r.pickupPhotos || [],
      deliveryPhotos: r.deliveryPhotos || [],
      pickedUpAt: r.pickedUpAt || null,
      deliveredAt: r.deliveredAt || null,
      dispatch:
        r.status === 'pending' && r.dispatch
          ? {
              mode: r.dispatch.mode,
              position: r.dispatch.mode === 'sequential' ? r.dispatch.index + 1 : null,
              total: (r.dispatch.queue || []).length,
              waitingForYou: Boolean(r.pendingOffer),
            }
          : null,
    });
  });

  // تقييم السائق بعد انتهاء المشوار (مرة واحدة) مع تعليق اختياري.
  app.post('/api/requests/shipping/:id/rate', requireAppKey, requireUser, (req, res) => {
    const r = own(store.shippingRequests, str(req.params.id, 64));
    if (!r || r.userId !== req.user.userId) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    if (r.status !== 'delivered' || !r.driverId) return res.status(409).json({ error: 'قيّم بعد انتهاء المشوار.', code: 'CONFLICT' });
    if (r.rating) return res.status(409).json({ error: 'سبق أن قيّمت هذا المشوار.', code: 'ALREADY_RATED' });
    const stars = parseInt(req.body && req.body.stars, 10);
    if (!(stars >= 1 && stars <= 5)) return res.status(400).json({ error: 'اختر من 1 إلى 5 نجوم.', code: 'INVALID_INPUT' });
    const p = partnerOf(r.driverId);
    r.rating = { stars, comment: str(req.body && req.body.comment, 300), at: new Date().toISOString() };
    if (p) {
      p.ratingSum = (Number(p.ratingSum) || 0) + stars;
      p.ratingCount = (Number(p.ratingCount) || 0) + 1;
    }
    notify({
      title: `تقييم جديد ${'⭐'.repeat(stars)}`,
      body: r.rating.comment || `قيّم العميل مشوار ${r.itemTitle || ''}`,
      audience: r.driverId,
      kind: 'request',
      ref: r.id,
    });
    saveStore(store);
    res.json({ ok: true, rating: r.rating, driverRating: p ? ratingOf(p) : null });
  });

  // الزبون يقبل عرض سائق (من تطبيق المستخدمين).
  app.post('/api/requests/shipping/:id/accept-offer', requireAppKey, requireUser, (req, res) => {
    const r = own(store.shippingRequests, str(req.params.id, 64));
    if (!r || r.userId !== req.user.userId) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    if (r.status !== 'pending') return res.status(409).json({ error: 'Already assigned.', code: 'JOB_TAKEN' });
    const offer = (r.offers || []).find((o) => o.driverId === str(req.body && req.body.driverId, 64));
    const p = offer && partnerOf(offer.driverId);
    if (!offer || !isDriver(p)) return res.status(404).json({ error: 'Offer not available.', code: 'NOT_FOUND' });
    const fee = Number(cfg().driverAcceptFeeCoins) || 0;
    if (!spend(p.userId, fee, `عمولة قبول طلب شحن ${r.id}`, r.id, 'rides')) {
      return res.status(409).json({ error: 'Driver cannot take the job right now.', code: 'DRIVER_UNAVAILABLE' });
    }
    r.pendingOffer = null;
    assign(r, p, offer.price);
    notify({ title: 'قبل الزبون عرضك ✅', body: `${r.itemTitle || 'شحنة'} بسعر ${offer.price} ريال`, audience: p.userId, kind: 'job', ref: r.id });
    saveStore(store);
    res.json({ ok: true, request: r });
  });

  // طلب جديد: يُعرض على أقرب سائق متصل أولاً، ثم التالي عند الرفض أو انتهاء المهلة.
  events.on('shipping.created', (r) => {
    startDispatch(r);
    saveStore(store);
  });

  // العميل يرفض سعراً معدّلاً من السائق: ننتقل للسائق التالي.
  app.post('/api/requests/shipping/:id/decline-offer', requireAppKey, requireUser, (req, res) => {
    const r = own(store.shippingRequests, str(req.params.id, 64));
    if (!r || r.userId !== req.user.userId) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    const driverId = str(req.body && req.body.driverId, 64);
    r.offers = (r.offers || []).filter((o) => o.driverId !== driverId);
    if (r.status === 'pending' && r.pendingOffer && r.pendingOffer.driverId === driverId) advance(r, 'customerDeclined');
    notify({ title: 'رفض العميل السعر المعدّل', body: r.itemTitle || 'مشوار', audience: driverId, kind: 'job', ref: r.id });
    saveStore(store);
    res.json({ ok: true });
  });

  // ── تسعير المشوار (من السيرفر) ──
  app.get('/api/rides/pricing', requireAppKey, (req, res) => {
    const P = pricingOf(store);
    res.json({
      ok: true,
      vehicles: RIDE_VEHICLES.filter((id) => P.vehicles[id].active).map((id) => ({ id, ...P.vehicles[id] })),
      helperFee: P.helperFee,
      minKm: P.minKm,
      paymentMethod: 'cash',
      services: RIDE_SERVICES.map((id) => ({ id, vehicles: SERVICE_VEHICLES[id].filter((v) => P.vehicles[v].active) })),
      parcelCategories: Object.entries(control.optionMap('parcel.categories')).map(([id, label]) => ({ id, label })),
      parcelSizes: Object.entries(control.optionMap('parcel.sizes')).map(([id, label]) => ({ id, label })),
    });
  });

  // عروض النقل لعدة سيارات دفعة واحدة (مثلاً عند شراء عفش).
  app.post('/api/rides/quotes', requireAppKey, (req, res) => {
    const b = req.body || {};
    const point = (v) => {
      const lat = Number(v && v.lat);
      const lng = Number(v && v.lng);
      return Number.isFinite(lat) && Number.isFinite(lng) && Math.abs(lat) <= 90 && Math.abs(lng) <= 180 ? { lat, lng } : null;
    };
    const P = pricingOf(store);
    const wanted = (Array.isArray(b.vehicles) ? b.vehicles : SERVICE_VEHICLES.transport).filter(
      (v) => RIDE_VEHICLES.includes(v) && P.vehicles[v].active,
    );
    const pickup = point(b.pickup);
    const dropoff = point(b.dropoff);
    const online = Object.values(store.partners).filter((p) => isDriver(p) && p.online);
    res.json({
      ok: true,
      quotes: [...new Set(wanted)].slice(0, 6).map((vehicle) => ({
        vehicle,
        label: P.vehicles[vehicle].label,
        hint: P.vehicles[vehicle].hint,
        driversOnline: online.filter((p) => liveOk(p) && vehicleFits(p.vehicle && p.vehicle.kind, vehicle)).length,
        ...quote(store, { pickup, dropoff, vehicle, helpers: b.helpers }),
      })),
    });
  });

  app.post('/api/rides/quote', requireAppKey, (req, res) => {
    const b = req.body || {};
    const point = (v) => {
      const lat = Number(v && v.lat);
      const lng = Number(v && v.lng);
      return Number.isFinite(lat) && Number.isFinite(lng) && Math.abs(lat) <= 90 && Math.abs(lng) <= 180 ? { lat, lng } : null;
    };
    const vehicle = RIDE_VEHICLES.includes(b.vehicle) ? b.vehicle : null;
    if (!vehicle) return res.status(400).json({ error: 'Invalid vehicle type.', code: 'INVALID_INPUT' });
    res.json({ ok: true, quote: quote(store, { pickup: point(b.pickup), dropoff: point(b.dropoff), vehicle, helpers: b.helpers }) });
  });

  // ── مستحقات التطبيق على السائق (العمولة) ──
  app.get('/api/partner/dues', requireAppKey, requireUser, (req, res) => {
    const d = (store.driverDues || {})[req.user.userId] || { due: 0, total: 0, settled: 0, items: [] };
    const P = pricingOf(store);
    res.json({ ok: true, ...d, items: (d.items || []).slice(-100).reverse(), commissionPercent: P.commissionPercent, maxDues: P.maxDriverDuesSar });
  });

  // ── الإدارة ──
  app.get('/api/admin/ride-pricing', requirePerm('ridePricing.edit', 'settings.edit', 'requests.manage'), (req, res) => {
    res.json({ ok: true, pricing: pricingOf(store), vehicles: RIDE_VEHICLES });
  });

  app.put('/api/admin/ride-pricing', requirePerm('ridePricing.edit'), requireReauth, (req, res) => {
    const result = sanitizePricing(req.body || {}, pricingOf(store));
    if (result.error) return res.status(400).json({ error: result.error, code: 'INVALID_INPUT' });
    const before = control.snapshot();
    const old = pricingOf(store);
    if (countryNow()) {
      // لدولة وحدها: الأرقام قيم في مركز التحكم، والمركبات صفحة كاملة.
      const { vehicles, ...numbers } = result.value;
      const shared = control.inCountry('', () => pricingOf(store));
      const same = JSON.stringify(vehicles) === JSON.stringify(shared.vehicles);
      const changes = Object.fromEntries(Object.entries(numbers).filter(([k, v]) => v !== old[k]).map(([k, v]) => [`ridePricing.${k}`, v]));
      control.savePage(req, 'ridePricing', same ? {} : { vehicles }, changes);
      return res.json({ ok: true, pricing: pricingOf(store) });
    }
    store.ridePricing = result.value;
    control.recordDiff(req, before);
    const next = pricingOf(store);
    audit(req, 'rides.pricing', {
      ...Object.fromEntries(Object.keys(next).filter((k) => k !== 'vehicles' && next[k] !== old[k]).map((k) => [k, next[k]])),
      vehicles: RIDE_VEHICLES.filter((v) => JSON.stringify(next.vehicles[v]) !== JSON.stringify(old.vehicles[v])),
    });
    saveStore(store);
    res.json({ ok: true, pricing: pricingOf(store) });
  });

  app.get('/api/admin/driver-dues', requirePerm('dues.settle', 'partners.manage', 'payments.view'), (req, res) => {
    const list = Object.entries(store.driverDues || {})
      .filter(([driverId]) => inScope(req.admin, driverId))
      .map(([driverId, d]) => {
        const p = partnerOf(driverId) || {};
        const u = store.users[driverId] || {};
        return {
          driverId,
          name: p.businessName || u.name || 'سائق',
          phone: phoneFor(req.admin, u.phone),
          due: d.due || 0,
          total: d.total || 0,
          settled: d.settled || 0,
          items: (d.items || []).slice(-30).reverse(),
          blocked: duesBlocked(driverId),
        };
      })
      .sort((a, b) => b.due - a.due);
    const totals = list.reduce((t, x) => ({ due: t.due + x.due, total: t.total + x.total, settled: t.settled + x.settled }), { due: 0, total: 0, settled: 0 });
    res.json({ ok: true, drivers: list, totals, pricing: pricingOf(store) });
  });

  app.post('/api/admin/driver-dues/:driverId/settle', requirePerm('dues.settle'), requireReauth, (req, res) => {
    const driverId = str(req.params.driverId, 64);
    const d = own(store.driverDues, driverId);
    if (!d) return res.status(404).json({ error: 'No dues for this driver.', code: 'NOT_FOUND' });
    const amount = Math.round(Number(req.body && req.body.amount) * 100) / 100;
    if (!Number.isFinite(amount) || amount <= 0 || !(amount <= d.due + 0.001)) {
      return res.status(400).json({ error: 'Invalid amount.', code: 'INVALID_INPUT', due: d.due });
    }
    d.due = Math.max(0, Math.round((d.due - amount) * 100) / 100);
    d.settled = Math.round(((d.settled || 0) + amount) * 100) / 100;
    d.items = [...(d.items || []), { type: 'settle', amount, by: req.admin.username, at: iso() }].slice(-300);
    notify({ title: 'تم تسجيل سداد المستحقات', body: `سُجّل سداد ${amount} ر.س، والمتبقي ${d.due} ر.س`, audience: driverId, kind: 'job' });
    audit(req, 'rides.dues.settle', { driverId, amount });
    saveStore(store);
    res.json({ ok: true, due: d.due });
  });

  app.get('/api/admin/partners', requirePerm('partners.manage', 'partners.view', 'partners.suspend', 'partners.documents', 'partners.create'), (req, res) => {
    // المستندات (الهوية والرخص) لمن يراجعها فقط.
    const docs = hasPerm(req.admin, 'partners.documents');
    const status = str(req.query.status, 16) || 'pending';
    const type = str(req.query.type, 30);
    const inMine = Object.values(store.partners).filter((p) => inScope(req.admin, p.userId));
    const list = inMine
      .filter((p) => (status === 'all' || p.status === status) && (!type || p.type === type))
      .sort((a, b) => String(b.submittedAt || b.createdAt).localeCompare(String(a.submittedAt || a.createdAt)))
      .map((p) => ({ ...publicPartner(p, { full: true, admin: req.admin }), ...(docs ? {} : { docs: {} }), balance: ledgerFor(p.userId).balance, docLabels: docsOf(p.type) }));
    const counts = {};
    for (const p of inMine) counts[p.status] = (counts[p.status] || 0) + 1;
    res.json({ ok: true, partners: list, counts, types: partnerTypes(false) });
  });

  app.patch('/api/admin/partners/:userId', requirePerm('partners.manage', 'partners.suspend'), (req, res) => {
    const p = partnerOf(str(req.params.userId, 64));
    if (!p) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    const status = STATUSES.includes(req.body && req.body.status) ? req.body.status : null;
    if (!status) return res.status(400).json({ error: 'Invalid status.', code: 'INVALID_INPUT' });
    // الإيقاف وإعادة تفعيل الموقوف صلاحية، ومراجعة الطلبات صلاحية أخرى.
    const suspension = status === 'suspended' || p.status === 'suspended';
    if (!hasPerm(req.admin, suspension ? 'partners.suspend' : 'partners.manage')) {
      return forbidden(res, suspension ? 'لا تملك صلاحية إيقاف الحسابات أو إعادة تفعيلها.' : 'لا تملك صلاحية مراجعة حسابات الأعمال.');
    }
    if (status === 'rejected' && p.feePaid > 0) {
      // استرداد رسوم الترقية عند الرفض.
      refundUpgrade(p, 'استرداد رسوم ترقية الحساب');
      p.feePaid = 0;
    }
    p.status = status;
    p.note = str(req.body.note, 300);
    p.reviewedAt = new Date().toISOString();
    p.reviewedBy = req.admin.username;
    if (status !== 'approved') p.online = false;
    // نصوص إشعارات مراجعة حساب الأعمال
    const msg = {
      approved: ['تم اعتماد حساب الأعمال ✅', 'يمكنك الآن البدء باستقبال الطلبات والبيع.'],
      rejected: ['تعذر اعتماد حسابك', p.note || 'راجع المستندات وأعد الإرسال.'],
      suspended: ['تم إيقاف حساب الأعمال', p.note || 'تواصل مع الدعم.'],
      pending: ['حسابك قيد المراجعة', ''],
    }[status];
    notify({ title: msg[0], body: msg[1], audience: p.userId, kind: 'partner' });
    audit(req, 'partner.review', { userId: p.userId, status });
    saveStore(store);
    res.json({ ok: true, partner: { ...publicPartner(p, { full: true, admin: req.admin }), ...(hasPerm(req.admin, 'partners.documents') ? {} : { docs: {} }) } });
  });

  adminApi.checkDriversLive = checkLive;
  return { partnerOf, publicPartner, PARTNER_TYPES, PRIVATE_MEDIA };
}

module.exports = { registerPartnerRoutes, PARTNER_TYPES, distanceKm };


