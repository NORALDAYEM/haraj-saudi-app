'use strict';

// السوق: الإعلانات، المزادات والمزايدات، المحادثات بين المشتري والبائع،
// وتوثيق الهوية. كل العمليات تُحفظ على السيرفر وتُخصم العملات من المحفظة
// المركزية، فلا يوجد في التطبيق أي رصيد أو إعلان وهمي.

const { AD_CHECKS } = require('./dashboard');
const { settingsOf } = require('./country_env');
const { ALL_COUNTRIES } = require('./country_rules');
const { own } = require('./safe');
const crypto = require('crypto');
const { str, num, geo, httpsUrl, phoneFor } = require('./admin');
const { publishRules, cartSection, mayPublish, readAttributes, attributesView } = require('./control_content');
const { reactionSummary } = require('./reactions');
const { createPrivacy } = require('./privacy');
const { featurePrice } = require('./feature_price');
const { isBlocked, hiddenFor, BLOCKED_ERROR } = require('./blocks');
const listingSearch = require('./listing_search');
const { createChatThreads, AUTO_DAYS } = require('./chat_threads');

const PUBLISH_REFUSED = {
  verified: 'النشر في هذا القسم للحسابات الموثقة. وثّق حسابك أولاً.',
  business: 'النشر في هذا القسم لحسابات الأعمال المعتمدة.',
  trusted: 'النشر في هذا القسم للحسابات الموثقة أو حسابات الأعمال.',
};

function id(prefix) {
  return prefix + crypto.randomBytes(9).toString('hex');
}

function registerMarketplaceRoutes(app, deps) {
  const { store, saveStore, requireAppKey, adminApi, kycSecret, control, events } = deps;
  const { requireUser, optionalUser, requirePerm, audit, notify, ledgerFor, spend, moderatorPermissions, hasPerm, moderatorOf, scopeOf, inScope, countries, business } = adminApi;

  store.listings = store.listings && typeof store.listings === 'object' ? store.listings : {};
  store.bids = store.bids && typeof store.bids === 'object' ? store.bids : {};
  store.chats = store.chats && typeof store.chats === 'object' ? store.chats : {};
  store.kyc = store.kyc && typeof store.kyc === 'object' ? store.kyc : {};

  const rules = () => settingsOf(store, 'pricingRules');
  const privacy = createPrivacy({ store, control });
  const now = () => Date.now();
  const iso = (t = now()) => new Date(t).toISOString();

  function isVerified(userId) {
    const k = store.kyc[userId];
    return Boolean(k && k.status === 'verified');
  }

  function isLive(l) {
    return l.status === 'active' && Date.parse(l.expiresAt) > now();
  }

  function auctionOpen(l) {
    return l.isAuction && l.auction && isLive(l) && Date.parse(l.auction.endsAt) > now();
  }

  function featured(l) {
    return Boolean(l.featuredUntil && Date.parse(l.featuredUntil) > now());
  }

  function listingCountry(l) {
    return String(l.country || (store.users[l.userId] || {}).country || 'SA').toUpperCase();
  }

  /** هل أسماء المزايدين مخفية؟ الإدارة تفرض، أو تترك القرار لصاحب المزاد. */
  function biddersHidden(a) {
    const mode = control.get('auction.bidderNames');
    if (mode !== 'seller') return mode === 'hide';
    return typeof a.hideBidders === 'boolean' ? a.hideBidders : control.get('auction.hideBiddersDefault');
  }
  /** المزايد كما يراه هذا الزائر: اسمه وملفه، أو «مزايد 1» بلا ملف. صاحب المزاد يرى الاسم دائماً. */
  function bidderView(l, userId, viewerId) {
    const u = own(store.users, userId);
    const open = viewerId === l.userId || viewerId === userId || !biddersHidden(l.auction);
    if (open && u && !u.banned && !(viewerId && isBlocked(store, viewerId, userId))) {
      return { userId, name: u.name || 'مزايد', avatarUrl: u.avatarUrl || '', verified: isVerified(userId), hidden: false };
    }
    return { userId: '', name: `مزايد ${(l.auction.entrants || []).indexOf(userId) + 1}`, avatarUrl: '', verified: false, hidden: true };
  }

  function publicListing(l, viewerId = null) {
    const out = {
      country: listingCountry(l),
      commentsCount: Number(l.commentsCount) || 0,
      ...(() => {
        const r = reactionSummary(l, viewerId);
        return { reactions: { counts: r.counts, total: r.total, top: r.top }, myReaction: r.mine };
      })(),
      commentsMode: l.commentsMode || 'all',
      id: l.id,
      sellerId: l.userId,
      seller: (store.users[l.userId] && store.users[l.userId].name) || l.sellerName,
      sellerAvatar: (store.users[l.userId] && store.users[l.userId].avatarUrl) || '',
      businessName: l.businessName || '',
      section: l.section || '',
      menu: l.menu || null,
      ...business.rules.itemView(l),
      sellerVerified: isVerified(l.userId),
      title: l.title,
      description: l.description,
      attributes: attributesView(control.allFields(), l),
      categoryId: l.categoryId,
      condition: l.condition,
      priceSar: l.priceSar,
      isAuction: l.isAuction,
      isRental: l.isRental,
      rentalPeriod: l.rentalPeriod,
      imageUrl: l.imageUrl,
      images: Array.isArray(l.images) && l.images.length ? l.images : l.imageUrl ? [l.imageUrl] : [],
      videoUrl: l.videoUrl || '',
      region: l.region,
      gov: l.gov,
      district: l.district,
      location: l.location,
      isFeatured: featured(l),
      featuredUntil: l.featuredUntil || null,
      bumpedAt: l.bumpedAt,
      createdAt: l.createdAt,
      expiresAt: l.expiresAt,
      status: isLive(l) ? l.status : l.status === 'active' ? 'expired' : l.status,
      views: l.views || 0,
      mine: Boolean(viewerId && viewerId === l.userId),
    };
    if (l.isAuction && l.auction) {
      out.auction = {
        startPrice: l.auction.startPrice,
        buyNowPrice: l.auction.buyNowPrice || null,
        winnerName: l.auction.winnerId ? bidderView(l, l.auction.winnerId, viewerId).name : '',
        hideBidders: biddersHidden(l.auction),
        topBidder: l.auction.leaderId && control.get('auction.topBidder') ? bidderView(l, l.auction.leaderId, viewerId) : null,
        closedByBuyNow: Boolean(l.auction.closedByBuyNow),
        minIncrement: l.auction.minIncrement,
        endsAt: l.auction.endsAt,
        currentBid: l.auction.currentBid,
        bidCount: l.auction.bidCount,
        open: auctionOpen(l),
        joined: Boolean(viewerId && (l.auction.entrants || []).includes(viewerId)),
        leading: Boolean(viewerId && l.auction.leaderId === viewerId),
      };
    }
    return out;
  }

  function insufficient(res, needed, userId) {
    return res.status(402).json({
      error: 'Not enough coins.',
      code: 'INSUFFICIENT_COINS',
      needed,
      balance: ledgerFor(userId).balance,
    });
  }

  function categoryExists(catId) {
    const cats = (store.content && store.content.categories) || [];
    return cats.some((c) => c.id === catId && c.active !== false);
  }

  // ───────────────────────────── الإعلانات ─────────────────────────────

  /** أصحاب الإعلانات بالاسم الظاهر على بطاقاتهم، الأكثر إعلانات أولاً. */
  function storesOf(list) {
    const found = new Map();
    for (const l of list) {
      const s = found.get(l.userId);
      if (s) {
        s.count += 1;
        s.used.add(l.section);
        continue;
      }
      const u = store.users[l.userId] || {};
      const p = own(store.partners || {}, l.userId);
      const open = p && p.status === 'approved' && p.type !== 'driver';
      found.set(l.userId, { id: l.userId, name: (open && p.businessName) || l.businessName || u.name || l.sellerName || '', avatarUrl: (open && p.logoUrl) || u.avatarUrl || '', count: 1, used: new Set([l.section]), all: open ? business.sectionsOf(p) : [] });
    }
    // أقسام كل متجر التي فيها أصناف ظاهرة فقط.
    return [...found.values()].sort((a, b) => b.count - a.count).slice(0, 60).map(({ used, all, ...s }) => ({ ...s, sections: all.filter((x) => used.has(x.name)) }));
  }

  app.get('/api/listings', requireAppKey, (req, res) => {
    const viewer = optionalUser(req);
    const viewerId = viewer ? viewer.userId : null;
    const category = str(req.query.category, 32);
    const wanted = listingSearch.parse(req.query);
    if (wanted.error) return res.status(400).json({ error: wanted.error, code: 'INVALID_INPUT' });
    const mine = req.query.mine === '1';
    const seller = str(req.query.seller, 64);
    // قسم داخل المتجر المختار.
    const section = seller ? str(req.query.section, 30) : '';
    const type = str(req.query.type, 16);
    const followedOnly = req.query.following === '1';
    const followed = followedOnly && viewerId && store.follows && Array.isArray(store.follows[viewerId])
      ? store.follows[viewerId]
      : [];
    const limit = Math.min(Math.max(parseInt(req.query.limit, 10) || 30, 1), 120);
    const offset = Math.max(parseInt(req.query.offset, 10) || 0, 0);
    const cfg = settingsOf(store, 'appConfig');
    // إعلانات دولة المستخدم فقط (حسب مفتاح رقم جواله)، أو الدولة المختارة للزائر.
    // المستخدم المسجل يرى إعلانات دولته فقط مهما طلب، والمشرف يرى كل الدول (أو الدولة التي يختارها).
    const qc = str(req.query.country, 2).toUpperCase();
    const isMod = viewer && moderatorPermissions(viewer).length > 0;
    const asked = /^[A-Z]{2}$/.test(qc) && !(isMod && req.query.allCountries === '1') ? qc : '';
    const modScope = isMod ? scopeOf(moderatorOf(viewer)) : null;
    // null = كل الدول. وللإدارة أن توسّع ما تراه كل دولة من «التحكم حسب الدولة».
    // اختار دولة من أعلى التطبيق: إعلاناتها وحدها بأقسامها، و«الكل» كل ما يراه.
    const view = countries.viewOf(req, viewer);
    const one = view && view !== ALL_COUNTRIES ? view : '';
    const seer = one ? { ...viewer, country: one } : viewer;
    const visible = one ? new Set([one]) : isMod ? (asked && !view ? new Set([asked]) : modScope) : countries.visible(viewer ? viewer.country || 'SA' : asked || 'SA', viewer);
    const viewerCountry = seer ? seer.country || 'SA' : asked || 'SA';
    const offNow = (s) => (seer ? countries.offFor(seer, s) : countries.off(viewerCountry, s));
    const auctionsOff = cfg.enableAuctions === false || (!isMod && offNow('auctions'));
    const rentalsOff = cfg.enableRentals === false || (!isMod && offNow('rentals'));
    const hidden = hiddenFor(store, viewerId);
    const hiddenItems = isMod ? new Set() : countries.hiddenFor(seer, viewerCountry);
    // أقسام القسم الرئيسي، أو كل ما ليس في غيره.
    const idSet = (v) => (typeof v === 'string' && v ? new Set(v.split(',').slice(0, 40)) : null);
    const among = idSet(req.query.categories);
    const except = idSet(req.query.notCategories);
    // أصحاب الإعلانات المطابقة (مطاعم أو متاجر) مع النتائج، قبل حصرها بواحد منهم.
    const withStores = req.query.stores === '1';

    let list = Object.values(store.listings).filter((l) => {
      if (mine) return viewerId && l.userId === viewerId && l.status !== 'deleted';
      if (hidden.has(l.userId)) return false;
      if (!isMod && countries.blocked(listingCountry(l))) return false;
      if (visible && !visible.has(listingCountry(l))) return false;
      if (!isLive(l)) return false;
      if (store.users[l.userId] && store.users[l.userId].banned) return false;
      if (seller && !withStores && (l.userId !== seller || (section && l.section !== section))) return false;
      if (followedOnly && !followed.includes(l.userId)) return false;
      if (hiddenItems.has(`c:${l.categoryId}`)) return false;
      if (category && category !== 'all' && l.categoryId !== category) return false;
      if (among && !among.has(l.categoryId)) return false;
      if (except && except.has(l.categoryId)) return false;
      if (type === 'auction' && !l.isAuction) return false;
      if (l.isAuction && auctionsOff) return false;
      if (l.isRental && rentalsOff) return false;
      return true;
    });
    const categories = new Map(((store.content && store.content.categories) || []).map((c) => [c.id, c.name || '']));
    list = listingSearch.search(list, wanted.value, {
      featured,
      isVerified,
      priceOf: business.rules.priceOf,
      sellerName: (l) => l.businessName || (store.users[l.userId] || {}).name || l.sellerName || '',
      categoryName: (cid) => categories.get(cid) || '',
    });
    let stores;
    if (withStores) {
      stores = storesOf(list);
      if (seller) list = list.filter((l) => l.userId === seller && (!section || l.section === section));
    }
    const total = list.length;
    list = list.slice(offset, offset + limit).map((l) => publicListing(l, viewerId));
    res.json({ ok: true, total, listings: list, stores });
  });

  app.get('/api/listings/:id', requireAppKey, (req, res) => {
    const l = own(store.listings, str(req.params.id, 64));
    const viewer = optionalUser(req);
    const viewerId = viewer ? viewer.userId : null;
    if (!l || l.status === 'deleted' || (['hidden', 'paused'].includes(l.status) && l.userId !== viewerId && !(l.status === 'paused' && viewerId && business.can(l.userId, viewerId, 'items'))) || isBlocked(store, viewerId, l.userId) || (viewer && viewerId !== l.userId && !moderatorOf(viewer) && countries.hiddenFor(viewer).has(`c:${l.categoryId}`))) {
      return res.status(404).json({ error: 'Listing not found.', code: 'NOT_FOUND' });
    }
    if (viewerId !== l.userId) l.views = (l.views || 0) + 1;
    res.json({ ok: true, listing: publicListing(l, viewerId) });
  });

  /** قيمة من قائمة تديرها الإدارة: المعطّل مرفوض إلا إن كان قيمة الإعلان الحالية. */
  const pickOption = (listId, v, current) => v === current || control.activeOption(listId, v);

  function validateListing(body, { partial = false, current = null, desc = '' } = {}) {
    const out = {};
    if (!partial || body.title !== undefined) {
      const title = str(body.title, control.get('listings.titleMax'));
      const min = control.get('listings.titleMin');
      // عنوان إعلان قديم لم يتغير لا يُرفض عند رفع الحد.
      if (title.length < min && !(current && title === current.title)) return { error: `Title must be at least ${min} characters.` };
      out.title = title;
    }
    if (!partial || body.description !== undefined) {
      out.description = str(body.description, control.get('listings.descMax'));
      // وصف القسم يحل محل الحد العام: إجباري أو اختياري أو مخفي.
      if (desc === 'off') out.description = current ? current.description || '' : '';
      const min = desc === 'required' ? Math.max(1, control.get('listings.descMin')) : desc ? 0 : control.get('listings.descMin');
      if (out.description.length < min && !(current && out.description === current.description)) return { error: `اكتب وصفاً للإعلان (${min} حرفاً على الأقل).` };
    }
    if (!partial || body.priceSar !== undefined) {
      const price = num(body.priceSar, 1, 1e9);
      if (price === null) return { error: 'Invalid price.' };
      out.priceSar = Math.round(price * 100) / 100;
    }
    if (!partial || body.condition !== undefined) {
      const list = control.options('listing.conditions');
      const known = list.find((x) => x.id === body.condition);
      if (known && !pickOption('listing.conditions', body.condition, current && current.condition)) {
        return { error: `الحالة «${known.label}» لم تعد متاحة. اختر حالة أخرى.` };
      }
      // نسخ قديمة لا ترسل الحالة: «مستعمل» كما كان، أو أول حالة مفعّلة.
      out.condition = known ? known.id : (list.find((x) => x.active && x.id === 'مستعمل') || list.find((x) => x.active)).id;
    }
    if (!partial || body.imageUrl !== undefined) {
      const url = httpsUrl(body.imageUrl);
      if (url === null) return { error: 'Image URL must start with https://' };
      out.imageUrl = url;
    }
    return { value: out };
  }

  /// قواعد الصور والفيديو من إعدادات الإدارة.
  function validateMedia(body, cfg) {
    const minPhotos = Number.isInteger(cfg.minPhotos) ? cfg.minPhotos : 4;
    const maxPhotos = Number.isInteger(cfg.maxPhotos) ? cfg.maxPhotos : 10;
    const videoMode = cfg.videoMode || 'required';
    const raw = Array.isArray(body.images) ? body.images : body.imageUrl ? [body.imageUrl] : [];
    const images = [];
    for (const u of raw.slice(0, 30)) {
      const url = httpsUrl(u);
      if (url === null) return { error: 'Image URLs must be https.', code: 'INVALID_INPUT' };
      if (url && !images.includes(url)) images.push(url);
    }
    if (images.length < minPhotos) {
      return { error: `At least ${minPhotos} photos are required.`, code: 'PHOTOS_REQUIRED', extra: { minPhotos } };
    }
    if (images.length > maxPhotos) {
      return { error: `At most ${maxPhotos} photos.`, code: 'TOO_MANY_PHOTOS', extra: { maxPhotos } };
    }
    let videoUrl = '';
    if (videoMode !== 'off' && body.videoUrl) {
      const v = httpsUrl(body.videoUrl);
      if (v === null) return { error: 'Video URL must be https.', code: 'INVALID_INPUT' };
      videoUrl = v;
    }
    if (videoMode === 'required' && !videoUrl) {
      return { error: 'A video is required.', code: 'VIDEO_REQUIRED' };
    }
    return { images, videoUrl };
  }

  app.post('/api/listings', requireAppKey, requireUser, (req, res) => {
    let body = req.body || {};
    // storeId: صنف لمتجر حساب أعمال، من صاحبه أو من موظف يملك الأصناف والأسعار.
    const shop = body.storeId === undefined ? null : business.open(str(body.storeId, 64));
    const staff = Boolean(shop) && shop.userId !== req.user.userId;
    if (body.storeId !== undefined && !(shop && ['items', 'prices'].every((x) => business.can(shop.userId, req.user.userId, x)))) {
      return res.status(403).json({ error: 'لا تملك صلاحية إضافة صنف وسعره في هذا المتجر.', code: 'FORBIDDEN' });
    }
    if (staff && (body.isAuction === true || body.featured === true)) return res.status(403).json({ error: 'المزاد والتمييز لصاحب المتجر فقط.', code: 'FORBIDDEN' });
    const user = shop ? store.users[shop.userId] : req.user;
    const cost = shop ? business.books.readCost(body, !staff) : {};
    if (cost.error) return res.status(cost.status || 400).json({ error: cost.error, code: cost.code || 'INVALID_INPUT' });
    if (cost.priceSar) body = { ...body, priceSar: cost.priceSar };
    const menu = business.readMenu(shop ? body.menu : undefined);
    if (menu.error) return res.status(400).json({ error: menu.error, code: 'INVALID_INPUT' });
    if (shop && body.section && !(shop.sections || []).includes(body.section)) return res.status(400).json({ error: 'القسم غير موجود في المتجر.', code: 'INVALID_INPUT' });
    const cfg = settingsOf(store, 'appConfig');
    // خيارات النشر الخاصة بالقسم الرئيسي تحل محل العامة.
    const own = publishRules(control.content('mainSections'), str(body.categoryId, 32)) || {};
    const base = validateListing(body, { desc: own.description });
    if (base.error) return res.status(400).json({ error: base.error, code: 'INVALID_INPUT' });
    const extra = shop ? business.rules.readItem(body, base.value.priceSar, true) : { value: {} };
    if (extra.error) return res.status(400).json({ error: extra.error, code: extra.code || 'INVALID_INPUT' });
    const categoryId = str(body.categoryId, 32);
    if (!categoryExists(categoryId)) {
      return res.status(400).json({ error: 'Unknown category.', code: 'INVALID_INPUT' });
    }
    if (!shop && !moderatorOf(req.user) && cartSection(control.content('mainSections'), categoryId)) {
      return res.status(403).json({ error: 'هذا قسم متاجر. أضف أصنافك من «إدارة المتجر» في حساب الأعمال.', code: 'STORE_ONLY' });
    }
    if (!moderatorOf(req.user) && !mayPublish(own, countries.whoIs(user))) {
      return res.status(403).json({ error: PUBLISH_REFUSED[own.who], code: 'PUBLISH_LIMITED' });
    }
    if (own.feature === false && body.featured === true) return res.status(403).json({ error: 'التمييز غير متاح في هذا القسم.', code: 'FEATURE_DISABLED' });
    if (own.condition === false) base.value.condition = '';
    if (own.auction === false && body.isAuction === true) return res.status(403).json({ error: 'المزاد غير متاح في هذا القسم.', code: 'FEATURE_DISABLED' });
    const attributes = readAttributes(control.content('listingFields'), categoryId, body.attributes);
    if (attributes.error) return res.status(400).json({ error: attributes.error, code: 'INVALID_FIELD' });
    // موقع المتجر المحفوظ يغني عن تحديده مع كل صنف.
    const saved = geo(body.location) ? null : shop && shop.location;
    const place = saved ? shop.place : null;
    const location = saved || geo(body.location);
    if (!location) return res.status(400).json({ error: 'Location is required.', code: 'LOCATION_REQUIRED' });
    const media = validateMedia(body, shop ? { ...cfg, minPhotos: control.get('store.minPhotos'), videoMode: cfg.videoMode === 'off' ? 'off' : 'optional' } : { ...cfg, ...(Number.isInteger(own.minPhotos) ? { minPhotos: Math.min(own.minPhotos, Number.isInteger(cfg.maxPhotos) ? cfg.maxPhotos : 10) } : {}), ...(own.video ? { videoMode: own.video } : {}) });
    if (media.error) return res.status(400).json({ error: media.error, code: media.code, ...media.extra });
    const isAuction = body.isAuction === true;
    const isRental = body.isRental === true && !isAuction;
    const period = isRental && control.optionLabel('listing.rentalPeriods', body.rentalPeriod);
    if (period && !control.activeOption('listing.rentalPeriods', body.rentalPeriod)) {
      return res.status(400).json({ error: `فترة الإيجار «${period}» لم تعد متاحة. اختر فترة أخرى.`, code: 'INVALID_INPUT' });
    }
    if (isAuction && cfg.enableAuctions === false) {
      return res.status(403).json({ error: 'Auctions are disabled.', code: 'FEATURE_DISABLED' });
    }
    if (isRental && cfg.enableRentals === false) {
      return res.status(403).json({ error: 'Rentals are disabled.', code: 'FEATURE_DISABLED' });
    }
    const active = Object.values(store.listings).filter((l) => l.userId === user.userId && isLive(l)).length;
    if (active >= (shop ? Math.max(control.get('store.maxItems'), control.get('listings.maxActive')) : control.get('listings.maxActive'))) {
      return res.status(429).json({ error: 'Too many active listings.', code: 'LISTING_LIMIT' });
    }
    let auction = null;
    if (isAuction) {
      const hours = num(body.durationHours, 1, control.get('auction.maxHours'));
      const minIncrement = num(body.minIncrement, 1, 1e7);
      if (hours === null || minIncrement === null) {
        return res.status(400).json({ error: `Auction needs duration (1–${control.get('auction.maxHours')}h) and a minimum increment.`, code: 'INVALID_INPUT' });
      }
      // سعر الإغلاق الفوري: أول مزايدة تصل له تُغلق المزاد للمشتري.
      let buyNowPrice = null;
      if (body.buyNowPrice !== undefined && body.buyNowPrice !== null && body.buyNowPrice !== '') {
        buyNowPrice = num(body.buyNowPrice, 1, 1e10);
        if (buyNowPrice === null || buyNowPrice <= base.value.priceSar) {
          return res.status(400).json({ error: 'Buy-now price must be above the start price.', code: 'INVALID_BUY_NOW' });
        }
        buyNowPrice = Math.round(buyNowPrice);
      }
      auction = {
        startPrice: base.value.priceSar,
        buyNowPrice,
        minIncrement: Math.round(minIncrement),
        endsAt: iso(now() + Math.round(hours) * 3600 * 1000),
        currentBid: null,
        leaderId: null,
        bidCount: 0,
        entrants: [],
        closed: false,
        ...(typeof body.hideBidders === 'boolean' ? { hideBidders: body.hideBidders } : {}),
      };
    }
    const wantsFeatured = body.featured === true;
    const r = rules();
    // الإدارة تحدد هل النشر مدفوع بالعملات أم مجاني.
    const paid = settingsOf(store, 'appConfig').listingsPaid !== false;
    const boost = wantsFeatured ? featurePrice({ control, rules: r }, 'listing', body) : { cost: 0, days: 0 };
    if (boost.error) return res.status(boost.status).json({ error: boost.error, code: boost.code });
    // الجهات المعتمدة (معارض، مكاتب، فنادق) لها سعر نشر خاص من الإدارة.
    const partner = (store.partners || {})[user.userId];
    const isBusiness = Boolean(partner && partner.status === 'approved' && partner.type !== 'driver');
    const baseCost = isBusiness ? Number(settingsOf(store, 'appConfig').partnerListingCostCoins) || 0 : Number(r.standardAdCostCoins) || 0;
    const fee = (paid ? baseCost : 0) + boost.cost;
    const listingId = id('L');
    const charge = spend(user.userId, fee, wantsFeatured ? 'نشر إعلان مميز' : 'نشر إعلان', listingId, 'listings');
    if (!charge && staff) return res.status(402).json({ error: 'رصيد المتجر لا يكفي لإضافة الصنف. أبلغ صاحب المتجر.', code: 'STORE_COINS' });
    if (!charge) return insufficient(res, fee, user.userId);

    const t = now();
    const listing = {
      id: listingId,
      userId: user.userId,
      country: String(user.country || 'SA').toUpperCase(),
      sellerName: user.name || 'مستخدم حراج',
      ...base.value,
      images: media.images,
      imageUrl: media.images[0] || base.value.imageUrl || '',
      videoUrl: media.videoUrl,
      categoryId,
      attributes: attributes.value,
      section: isBusiness ? str(body.section, 30) : '',
      ...(menu.value ? { menu: menu.value } : {}),
      ...Object.fromEntries(Object.entries(extra.value).filter(([, v]) => v !== null)),
      ...(staff ? { addedBy: req.user.userId } : {}),
      businessName: isBusiness ? partner.businessName : '',
      isAuction,
      isRental,
      rentalPeriod: isRental && control.activeOption('listing.rentalPeriods', body.rentalPeriod) ? body.rentalPeriod : '',
      location,
      region: str(body.region || (place && place.region) || location.region, 60),
      gov: str(body.gov || (place && place.gov) || location.city, 60),
      district: str(body.district || (place && place.district) || location.district, 60),
      status: 'active',
      createdAt: iso(t),
      bumpedAt: iso(t),
      expiresAt: iso(t + (shop && !isAuction ? control.get('store.itemDays') : Number(r.adDurationDays) || 30) * 86400000),
      featuredUntil: wantsFeatured ? iso(t + boost.days * 86400000) : null,
      views: 0,
      auction,
    };
    store.listings[listingId] = listing;
    if (cost.value) business.books.saveCost(listing, cost.value);
    if (shop && !staff && !shop.location) Object.assign(shop, { location, place: { region: listing.region, gov: listing.gov, district: listing.district } });
    saveStore(store);
    res.status(201).json({
      ok: true,
      listing: publicListing(listing, user.userId),
      ...(staff ? {} : { charged: charge.coins, balance: ledgerFor(user.userId).balance }),
    });
  });

  /** إعلان صاحب الطلب. ومع [perms] يُسمح لموظف متجره الذي يملك واحدة منها. */
  function ownListing(req, res, ...perms) {
    const l = own(store.listings, str(req.params.id, 64));
    if (!l || l.status === 'deleted') {
      res.status(404).json({ error: 'Listing not found.', code: 'NOT_FOUND' });
      return null;
    }
    if (l.userId !== req.user.userId && !perms.some((x) => business.can(l.userId, req.user.userId, x))) {
      res.status(403).json({ error: 'Not your listing.', code: 'FORBIDDEN' });
      return null;
    }
    return l;
  }

  app.patch('/api/listings/:id', requireAppKey, requireUser, (req, res) => {
    const l = ownListing(req, res, 'items', 'prices');
    if (!l) return;
    let body = req.body || {};
    // الأقسام والمكونات والإضافات وتغيير الصور لحسابات الأعمال.
    const shop = business.open(l.userId);
    const menu = business.readMenu(body.menu);
    if (menu.error) return res.status(400).json({ error: menu.error, code: 'INVALID_INPUT' });
    if (!shop && ['menu', 'section', 'images', 'stock', 'sale', 'cost', 'margin'].some((k) => body[k] !== undefined)) return res.status(403).json({ error: 'هذا التعديل لحسابات الأعمال فقط.', code: 'FORBIDDEN' });
    const refused = l.userId !== req.user.userId && business.staffEditError(l, req.user.userId, body, menu.value);
    if (refused) return res.status(403).json(refused);
    const cost = shop ? business.books.readCost(body, true) : {};
    if (cost.error) return res.status(cost.status || 400).json({ error: cost.error, code: cost.code || 'INVALID_INPUT' });
    if (cost.priceSar) body = { ...body, priceSar: cost.priceSar };
    if (body.section !== undefined && body.section !== '' && !(shop.sections || []).includes(body.section)) return res.status(400).json({ error: 'القسم غير موجود في المتجر.', code: 'INVALID_INPUT' });
    const photos = body.images === undefined ? null : validateMedia({ images: body.images }, { ...settingsOf(store, 'appConfig'), minPhotos: control.get('store.minPhotos'), videoMode: 'off' });
    if (photos && photos.error) return res.status(400).json({ error: photos.error, code: photos.code, ...photos.extra });
    const v = validateListing(body, { partial: true, current: l, desc: (publishRules(control.content('mainSections'), l.categoryId) || {}).description });
    if (v.error) return res.status(400).json({ error: v.error, code: 'INVALID_INPUT' });
    const extra = shop ? business.rules.readItem(body, v.value.priceSar === undefined ? l.priceSar : v.value.priceSar) : { value: {} };
    if (extra.error) return res.status(400).json({ error: extra.error, code: extra.code || 'INVALID_INPUT' });
    const attributes = readAttributes(control.content('listingFields'), l.categoryId, body.attributes, l.attributes || {});
    if (attributes.error) return res.status(400).json({ error: attributes.error, code: 'INVALID_FIELD' });
    if (l.isAuction && v.value.priceSar !== undefined && l.auction && l.auction.bidCount > 0) {
      return res.status(409).json({ error: 'Cannot change the start price after bids.', code: 'CONFLICT' });
    }
    if (body.hideBidders !== undefined) {
      if (typeof body.hideBidders !== 'boolean' || !l.isAuction || !l.auction) return res.status(400).json({ error: 'هذا الخيار للمزادات فقط.', code: 'INVALID_INPUT' });
      if (control.get('auction.bidderNames') !== 'seller') return res.status(403).json({ error: 'ظهور أسماء المزايدين تحدده الإدارة.', code: 'FEATURE_DISABLED' });
      l.auction.hideBidders = body.hideBidders;
    }
    // اختيار صورة الغلاف: يجب أن تكون من صور الإعلان نفسه.
    if (body.coverUrl !== undefined) {
      const imgs = Array.isArray(l.images) ? l.images : [];
      const cover = String(body.coverUrl || '');
      if (!imgs.includes(cover)) {
        return res.status(400).json({ error: 'Cover must be one of the listing photos.', code: 'INVALID_INPUT' });
      }
      l.images = [cover, ...imgs.filter((u) => u !== cover)];
      l.imageUrl = cover;
    }
    if (photos) {
      l.images = photos.images;
      l.imageUrl = photos.images[0] || '';
    }
    if (body.menu !== undefined) l.menu = menu.value;
    if (body.section !== undefined) l.section = body.section;
    if (v.value.imageUrl !== undefined && body.coverUrl === undefined && Array.isArray(l.images) && l.images.length) {
      delete v.value.imageUrl;
    }
    const reprice = v.value.priceSar !== undefined && v.value.priceSar !== l.priceSar;
    Object.assign(l, v.value);
    business.rules.applyItem(l, extra.value);
    if (cost.value) business.books.saveCost(l, cost.value);
    else if (reprice) business.books.priceChanged(l);
    if (body.attributes !== undefined) l.attributes = attributes.value;
    if (l.isAuction && v.value.priceSar !== undefined && l.auction) l.auction.startPrice = v.value.priceSar;
    if (body.status !== undefined) {
      // paused: إخفاء مؤقت من صاحب الإعلان (لا يظهر لأحد غيره) ويمكنه إظهاره متى شاء.
      if (!['active', 'sold', 'paused'].includes(body.status) || l.status === 'hidden') {
        return res.status(400).json({ error: l.status === 'hidden' ? 'أخفت الإدارة هذا الإعلان.' : 'Invalid status.', code: 'INVALID_INPUT' });
      }
      if (body.status === 'paused' && auctionOpen(l) && l.auction.bidCount > 0) {
        return res.status(409).json({ error: 'لا يمكن إخفاء مزاد عليه مزايدات.', code: 'CONFLICT' });
      }
      l.status = body.status;
    }
    l.updatedAt = iso();
    saveStore(store);
    res.json({ ok: true, listing: publicListing(l, req.user.userId) });
  });

  // تحويل الإعلان لمزاد (من قائمة النقاط الثلاث) أو إلغاء المزاد قبل أي مزايدة.
  app.post('/api/listings/:id/auction', requireAppKey, requireUser, (req, res) => {
    const l = ownListing(req, res);
    if (!l) return;
    if (settingsOf(store, 'appConfig').enableAuctions === false) {
      return res.status(403).json({ error: 'المزادات متوقفة حالياً.', code: 'FEATURE_DISABLED' });
    }
    if ((publishRules(control.content('mainSections'), l.categoryId) || {}).auction === false) {
      return res.status(403).json({ error: 'المزاد غير متاح في هذا القسم.', code: 'FEATURE_DISABLED' });
    }
    if (!isLive(l)) return res.status(409).json({ error: 'الإعلان غير نشط.', code: 'CONFLICT' });
    if (auctionOpen(l)) return res.status(409).json({ error: 'الإعلان في مزاد بالفعل.', code: 'CONFLICT' });
    if (l.isRental) return res.status(400).json({ error: 'إعلانات الإيجار لا تُعرض في المزاد.', code: 'INVALID_INPUT' });
    const b = req.body || {};
    const hours = num(b.durationHours, 1, control.get('auction.maxHours'));
    const minIncrement = num(b.minIncrement, 1, 1e7);
    const startPrice = b.startPrice === undefined ? Number(l.priceSar) : num(b.startPrice, 1, 1e10);
    if (hours === null || minIncrement === null || !startPrice) {
      return res.status(400).json({ error: `حدد مدة المزاد (من ساعة إلى ${control.get('auction.maxHours')} ساعة) وأقل زيادة وسعر البداية.`, code: 'INVALID_INPUT' });
    }
    let buyNowPrice = null;
    if (b.buyNowPrice !== undefined && b.buyNowPrice !== null && b.buyNowPrice !== '') {
      buyNowPrice = num(b.buyNowPrice, 1, 1e10);
      if (buyNowPrice === null || buyNowPrice <= startPrice) {
        return res.status(400).json({ error: 'سعر الشراء الفوري يجب أن يكون أعلى من سعر البداية.', code: 'INVALID_BUY_NOW' });
      }
      buyNowPrice = Math.round(buyNowPrice);
    }
    l.isAuction = true;
    l.priceSar = Math.round(startPrice);
    l.auction = {
      startPrice: Math.round(startPrice),
      buyNowPrice,
      minIncrement: Math.round(minIncrement),
      endsAt: iso(now() + Math.round(hours) * 3600 * 1000),
      currentBid: null,
      leaderId: null,
      bidCount: 0,
      entrants: [],
      closed: false,
      ...(typeof b.hideBidders === 'boolean' ? { hideBidders: b.hideBidders } : {}),
    };
    // المزاد يبقى ظاهراً حتى نهايته.
    if (Date.parse(l.expiresAt) < Date.parse(l.auction.endsAt)) l.expiresAt = l.auction.endsAt;
    l.updatedAt = iso();
    saveStore(store);
    res.json({ ok: true, listing: publicListing(l, req.user.userId) });
  });

  app.delete('/api/listings/:id/auction', requireAppKey, requireUser, (req, res) => {
    const l = ownListing(req, res);
    if (!l) return;
    if (!l.isAuction || !l.auction) return res.status(409).json({ error: 'الإعلان ليس في مزاد.', code: 'CONFLICT' });
    if (l.auction.bidCount > 0 && !l.auction.closed) {
      return res.status(409).json({ error: 'لا يمكن إلغاء المزاد بعد وجود مزايدات.', code: 'CONFLICT' });
    }
    l.isAuction = false;
    l.auction = null;
    l.updatedAt = iso();
    saveStore(store);
    res.json({ ok: true, listing: publicListing(l, req.user.userId) });
  });

  app.delete('/api/listings/:id', requireAppKey, requireUser, (req, res) => {
    const l = ownListing(req, res, 'remove');
    if (!l) return;
    if (auctionOpen(l) && l.auction.bidCount > 0) {
      return res.status(409).json({ error: 'Auction has bids.', code: 'CONFLICT' });
    }
    l.status = 'deleted';
    l.updatedAt = iso();
    saveStore(store);
    res.json({ ok: true });
  });

  app.post('/api/listings/:id/bump', requireAppKey, requireUser, (req, res) => {
    const l = ownListing(req, res);
    if (!l) return;
    if (!isLive(l)) return res.status(409).json({ error: 'Listing is not active.', code: 'CONFLICT' });
    const cost = Number(rules().bumpCostCoins) || 0;
    const charge = spend(req.user.userId, cost, 'تحديث إعلان', l.id, 'listings');
    if (!charge) return insufficient(res, cost, req.user.userId);
    l.bumpedAt = iso();
    saveStore(store);
    res.json({ ok: true, listing: publicListing(l, req.user.userId), balance: ledgerFor(req.user.userId).balance });
  });

  app.post('/api/listings/:id/feature', requireAppKey, requireUser, (req, res) => {
    const l = ownListing(req, res);
    if (!l) return;
    if (!isLive(l)) return res.status(409).json({ error: 'Listing is not active.', code: 'CONFLICT' });
    if ((publishRules(control.content('mainSections'), l.categoryId) || {}).feature === false) return res.status(403).json({ error: 'التمييز غير متاح في هذا القسم.', code: 'FEATURE_DISABLED' });
    const { cost, days, error, code, status } = featurePrice({ control, rules: rules() }, 'listing', req.body);
    if (error) return res.status(status).json({ error, code });
    const charge = spend(req.user.userId, cost, 'تمييز إعلان', l.id, 'listings');
    if (!charge) return insufficient(res, cost, req.user.userId);
    const from = featured(l) ? Date.parse(l.featuredUntil) : now();
    l.featuredUntil = iso(from + days * 86400000);
    saveStore(store);
    res.json({ ok: true, charged: cost, days, listing: publicListing(l, req.user.userId), balance: ledgerFor(req.user.userId).balance });
  });

  // ───────────────────────────── المزايدات ─────────────────────────────

  const bidList = (l, viewerId) => (store.bids[l.id] || [])
    .slice(-100)
    .reverse()
    .map((b) => ({ id: b.id, amount: b.amount, at: b.at, ...bidderView(l, b.userId, viewerId) }));

  // أسماء المزايدين كاملة للإدارة، ولو أخفاها صاحب المزاد.
  app.get('/api/admin/listings/:id/bids', requirePerm('auctions.bidders'), (req, res) => {
    const l = own(store.listings, str(req.params.id, 64));
    if (!l || !l.isAuction || !l.auction) return res.status(404).json({ error: 'Auction not found.', code: 'NOT_FOUND' });
    res.json({ ok: true, title: l.title, hidden: biddersHidden(l.auction), bids: bidList(l, l.userId) });
  });

  app.get('/api/listings/:id/bids', requireAppKey, (req, res) => {
    const l = own(store.listings, str(req.params.id, 64));
    if (!l || !l.isAuction) return res.status(404).json({ error: 'Auction not found.', code: 'NOT_FOUND' });
    const viewer = optionalUser(req);
    if (!l.auction || (l.status !== 'active' && l.status !== 'sold' && !(viewer && viewer.userId === l.userId))) return res.status(404).json({ error: 'Auction not found.', code: 'NOT_FOUND' });
    res.json({ ok: true, hidden: biddersHidden(l.auction), bidders: new Set((store.bids[l.id] || []).map((b) => b.userId)).size, bids: bidList(l, viewer ? viewer.userId : null) });
  });

  app.post('/api/listings/:id/bids', requireAppKey, requireUser, (req, res) => {
    const l = own(store.listings, str(req.params.id, 64));
    const user = req.user;
    const cfg = settingsOf(store, 'appConfig');
    if (cfg.enableAuctions === false) {
      return res.status(403).json({ error: 'Auctions are disabled.', code: 'FEATURE_DISABLED' });
    }
    if (!l || !auctionOpen(l)) return res.status(409).json({ error: 'Auction is closed.', code: 'AUCTION_CLOSED' });
    if (l.userId === user.userId) return res.status(403).json({ error: 'Cannot bid on your own auction.', code: 'FORBIDDEN' });
    if (cfg.requireKycToBid && !isVerified(user.userId)) {
      return res.status(403).json({ error: 'Identity verification required.', code: 'KYC_REQUIRED' });
    }
    const a = l.auction;
    const minimum = a.currentBid === null ? a.startPrice : a.currentBid + a.minIncrement;
    const amount = num(req.body && req.body.amount, 1, 1e10);
    if (amount === null || amount < minimum) {
      return res.status(400).json({ error: 'Bid is too low.', code: 'BID_TOO_LOW', minimum });
    }
    if (a.leaderId === user.userId) {
      return res.status(409).json({ error: 'You are already the highest bidder.', code: 'ALREADY_LEADING' });
    }
    let charged = 0;
    if (!a.entrants.includes(user.userId)) {
      const fee = Number(rules().auctionEntryFeeCoins) || 0;
      const charge = spend(user.userId, fee, 'رسوم دخول مزاد', l.id, 'auctions');
      if (!charge) return insufficient(res, fee, user.userId);
      charged = charge.coins;
      a.entrants.push(user.userId);
    }
    const previousLeader = a.leaderId;
    const bid = { id: id('B'), userId: user.userId, name: user.name || 'مزايد', amount: Math.round(amount), at: iso() };
    store.bids[l.id] = store.bids[l.id] || [];
    store.bids[l.id].push(bid);
    a.currentBid = bid.amount;
    a.leaderId = user.userId;
    a.bidCount += 1;
    if (a.buyNowPrice && bid.amount >= a.buyNowPrice) {
      closeByBuyNow(l, user, bid.amount);
      saveStore(store);
      return res.json({
        ok: true,
        won: true,
        listing: publicListing(l, user.userId),
        charged,
        balance: ledgerFor(user.userId).balance,
      });
    }
    // تمديد تلقائي إذا جاءت المزايدة في آخر اللحظات لمنع القنص.
    const extend = control.get('auction.antiSnipeSec') * 1000;
    if (Date.parse(a.endsAt) - now() < extend) a.endsAt = iso(now() + extend);
    notify({
      title: `مزايدة جديدة على «${l.title}»`,
      body: `أعلى سعر الآن ${bid.amount} ريال`,
      audience: l.userId,
      kind: 'auction',
      ref: l.id,
      imageUrl: l.imageUrl || '',
    });
    if (previousLeader && previousLeader !== user.userId) {
      notify({
        title: 'تم تجاوز مزايدتك',
        body: `«${l.title}» — أعلى سعر الآن ${bid.amount} ريال`,
        audience: previousLeader,
        kind: 'auction',
        ref: l.id,
        imageUrl: l.imageUrl || '',
      });
    }
    saveStore(store);
    res.json({
      ok: true,
      listing: publicListing(l, user.userId),
      charged,
      balance: ledgerFor(user.userId).balance,
    });
  });

  /// إغلاق المزاد عند الوصول لسعر الإغلاق: يُباع للمشتري ويُرسل للبائع اسمه ورقمه.
  function closeByBuyNow(l, buyer, amount) {
    const a = l.auction;
    a.closed = true;
    a.closedByBuyNow = true;
    a.winnerId = buyer.userId;
    a.endsAt = iso();
    l.status = 'sold';
    l.updatedAt = iso();
    const b = store.users[buyer.userId] || {};
    const buyerName = b.name || 'مشتري';
    const phone = b.phone || '';
    const text = `تم إغلاق المزاد على «${l.title}» بسعر ${amount} ريال ✅\nالمشتري: ${buyerName}\nرقم التواصل: ${phone}`;
    const t = threads.open(buyer.userId, l.userId);
    const threadId = t.id;
    threads.setTopic(t, l);
    pushMessage(t, buyer.userId, text);
    notify({
      category: 'auction',
      title: `بيع مزادك «${l.title}» 🎉`,
      body: `المشتري ${buyerName} — ${phone} — بسعر ${amount} ريال`,
      audience: l.userId,
      kind: 'chat',
      ref: threadId,
      imageUrl: l.imageUrl || '',
    });
    notify({
      category: 'auction',
      title: 'مبروك! فزت بالمزاد 🏆',
      body: `«${l.title}» بسعر ${amount} ريال. تواصل مع البائع من الدردشة.`,
      audience: buyer.userId,
      kind: 'chat',
      ref: threadId,
      imageUrl: l.imageUrl || '',
    });
  }

  /**
   * تنبيهات الوقت في المزادات: قبل الانتهاء للمزايدين، وعند الانتهاء للفائز والبائع وبقية المزايدين.
   * كل تنبيه مرة واحدة. ما انتهى قبل أكثر من ساعة (نسخة سابقة أو توقف طويل) يُعلَّم بصمت.
   */
  const SOON_MS = 15 * 60000;
  function auctionAlerts(t = now()) {
    let changed = false;
    for (const l of Object.values(store.listings)) {
      const a = l.isAuction && l.auction;
      if (!a || a.closed || a.endNotified || !['active', 'sold'].includes(l.status)) continue;
      const left = Date.parse(a.endsAt) - t;
      if (left > SOON_MS) continue;
      const base = { kind: 'auction', ref: l.id, imageUrl: l.imageUrl || '' };
      const bidders = [...new Set((store.bids[l.id] || []).map((b) => b.userId))].filter((u) => u !== l.userId);
      if (left > 0) {
        if (a.soonNotified || l.status !== 'active') continue;
        a.soonNotified = true;
        changed = true;
        for (const u of bidders) {
          notify({ ...base, title: 'المزاد ينتهي قريباً ⏳', body: `«${l.title}»: ${u === a.leaderId ? 'أنت صاحب أعلى مزايدة' : 'تم تجاوز مزايدتك'} (${a.currentBid} ريال).`, audience: u });
        }
        continue;
      }
      a.endNotified = true;
      changed = true;
      if (left < -3600000) continue;
      if (!a.leaderId) {
        notify({ ...base, title: 'انتهى مزادك بلا مزايدات', body: `«${l.title}». يمكنك إعادة عرضه من إعلاناتي.`, audience: l.userId });
        continue;
      }
      const winner = (own(store.users, a.leaderId) || {}).name || 'مزايد';
      notify({ ...base, title: `انتهى مزادك «${l.title}» 🎉`, body: `أعلى مزايدة ${a.currentBid} ريال من ${winner}. تواصل معه لإتمام البيع.`, audience: l.userId });
      notify({ ...base, title: 'مبروك! فزت بالمزاد 🏆', body: `«${l.title}» بسعر ${a.currentBid} ريال. تواصل مع البائع لإتمام الشراء.`, audience: a.leaderId });
      for (const u of bidders) if (u !== a.leaderId) notify({ ...base, title: 'انتهى المزاد', body: `«${l.title}» بيع بأعلى سعر ${a.currentBid} ريال.`, audience: u });
    }
    if (changed) saveStore(store);
    return changed;
  }
  setInterval(auctionAlerts, 60000).unref();

  // ───────────────────────────── المحادثات ─────────────────────────────

  // بطاقة الإعلان في المحادثة: ليعرف الطرفان أي إعلان يقصدان.
  const listingCard = (l) => ({ id: l.id, title: l.title, imageUrl: l.imageUrl || '', price: Number((l.isAuction && l.auction && l.auction.currentBid) || l.priceSar) || 0, isAuction: Boolean(l.isAuction), place: [l.region, l.gov].filter(Boolean).join(' • ') });

  const threads = createChatThreads({ store, control, listingCard });
  const mergeOld = () => {
    if (threads.migrate()) saveStore(store);
  };
  mergeOld();
  if (events) events.on('store.loaded', mergeOld);
  setInterval(() => {
    if (threads.sweep()) saveStore(store);
  }, 3600000).unref();

  /** قرأ الطرف الآخر رسالتي؟ (ما لم تُوقف علامات القراءة عند أحدنا) */
  const readBy = (t, m) => threads.isRead(m) && privacy.receipts(t.buyerId, t.sellerId);

  function threadView(t, me) {
    const other = me === t.buyerId ? t.sellerId : t.buyerId;
    const mine = threads.visible(t, me);
    const last = mine[mine.length - 1] || null;
    const listing = t.direct ? null : store.listings[t.listingId];
    const direct = Boolean(t.direct);
    return {
      id: t.id,
      direct,
      listingId: direct ? '' : t.listingId,
      listingTitle: direct ? 'محادثة خاصة' : listing ? listing.title : t.listingTitle,
      imageUrl: direct ? (own(store.users, other) && own(store.users, other).avatarUrl) || '' : listing ? listing.imageUrl : '',
      otherName: (own(store.users, other) && own(store.users, other).name) || 'مستخدم حراج',
      otherId: other,
      otherAvatar: (own(store.users, other) && own(store.users, other).avatarUrl) || '',
      otherOnline: (() => {
        const o = own(store.users, other);
        return Boolean(o && !o.hideOnline && o.lastSeenAt && Date.now() - Date.parse(o.lastSeenAt) <= control.get('presence.onlineSec') * 1000);
      })(),
      iAmSeller: !direct && me === t.sellerId,
      listing: listing && listing.status !== 'deleted' && listing.status !== 'hidden' ? listingCard(listing) : null,
      listingActive: direct || Boolean(listing && isLive(listing)),
      listingStatus: direct ? 'active' : listing ? (isLive(listing) ? 'active' : listing.status === 'active' ? 'expired' : listing.status) : 'deleted',
      lastMessage: last
        ? { text: last.text || (last.attachment ? attachmentLabel[last.attachment.type] : ''), at: last.at, mine: last.from === me, ...(last.from === me ? { read: readBy(t, last) } : {}) }
        : null,
      unread: mine.filter((m) => m.from !== me && !(m.readBy || []).includes(me)).length,
      updatedAt: t.updatedAt,
    };
  }

  function myThread(req, res) {
    const t = threads.find(str(req.params.id, 64));
    const me = req.user.userId;
    if (!t || (t.buyerId !== me && t.sellerId !== me) || isBlocked(store, t.buyerId, t.sellerId)) {
      res.status(404).json({ error: 'Chat not found.', code: 'NOT_FOUND' });
      return null;
    }
    return t;
  }

  // مرفق الدردشة: صورة أو فيديو أو مقطع صوتي مرفوع على السيرفر نفسه.
  const MEDIA_URL = /^https:\/\/[^/\s]+\/api\/media\/[a-f0-9]{32}$/;
  function attachmentFrom(raw) {
    if (!raw || typeof raw !== 'object') return null;
    const type = ['image', 'video', 'audio'].includes(raw.type) ? raw.type : null;
    const url = String(raw.url || '');
    if (!type || !MEDIA_URL.test(url)) return undefined;
    const out = { type, url };
    const dur = Number(raw.durationSec);
    if (Number.isFinite(dur) && dur > 0 && dur < 3600) out.durationSec = Math.round(dur);
    return out;
  }
  const attachmentLabel = { image: '📷 صورة', video: '🎬 فيديو', audio: '🎤 رسالة صوتية' };

  function pushMessage(t, from, text, location, attachment) {
    const msg = { id: id('M'), from, text, at: iso(), readBy: [from] };
    const l = t.direct ? null : own(store.listings, t.listingId);
    const to = from === t.buyerId ? t.sellerId : t.buyerId;
    // بداية الحديث، أو الانتقال لإعلان آخر، أو عودة بعد يوم: الرسالة تحمل الإعلان المقصود.
    const seen = threads.visible(t, to);
    const last = seen[seen.length - 1];
    const card = seen.filter((m) => m.listing).at(-1);
    if (l && control.get('chat.listingCard') && (!card || card.listing.id !== l.id || Date.now() - Date.parse(last.at) > 86400000)) msg.listing = listingCard(l);
    if (location) msg.location = location;
    if (attachment) msg.attachment = attachment;
    t.messages.push(msg);
    const keep = control.get('chat.maxMessages');
    if (t.messages.length > keep) t.messages.splice(0, t.messages.length - keep);
    t.updatedAt = msg.at;
    t.hidden = [];
    const fromName = (store.users[from] && store.users[from].name) || 'مستخدم';
    const n = notify({
      title: l ? `${fromName} بخصوص «${l.title}»` : `رسالة من ${fromName}`,
      body: (text || (attachment ? attachmentLabel[attachment.type] : '')).slice(0, 120),
      raw: 'body',
      audience: to,
      kind: 'chat',
      ref: t.id,
      imageUrl: attachment && attachment.type === 'image' ? attachment.url : l ? l.imageUrl : '',
      iconUrl: (own(store.users, from) || {}).avatarUrl,
    });
    if (n) msg.nid = n.id;
    return msg;
  }

  /** إعادة إرسال رسالة وصلت فعلاً وضاع ردّها (انقطاع الشبكة): نعيدها بدل تكرارها. */
  const clientIdOf = (req) => (/^[A-Za-z0-9_-]{8,40}$/.test(String((req.body || {}).clientId || '')) ? String(req.body.clientId) : '');
  /** الرسالة كما يراها مرسلها، بلا حقول داخلية. */
  const sentView = (m) => ({ id: m.id, text: m.text, at: m.at, mine: true, read: false, location: m.location || null, attachment: m.attachment || null, listing: m.listing || null });
  const alreadySent = (t, me, cid) => (cid && t && t.messages.slice(-50).find((m) => m.cid === cid && m.from === me)) || null;

  app.get('/api/chats', requireAppKey, requireUser, (req, res) => {
    const me = req.user.userId;
    const hidden = hiddenFor(store, me);
    const list = Object.values(store.chats)
      .filter((t) => (t.buyerId === me || t.sellerId === me) && threads.listed(t, me) && !hidden.has(t.buyerId === me ? t.sellerId : t.buyerId))
      .sort((a, b) => Date.parse(b.updatedAt) - Date.parse(a.updatedAt))
      .slice(0, 200)
      .map((t) => threadView(t, me));
    res.json({ ok: true, chats: list, settings: { autoDeleteDays: threads.autoDays(me) } });
  });

  // الحذف التلقائي من عندي بعد مدة. يُطبق فوراً ثم كل ساعة.
  app.patch('/api/chats/settings', requireAppKey, requireUser, (req, res) => {
    if (!control.get('chat.autoDeleteUser')) return res.status(403).json({ error: 'الحذف التلقائي متوقف حالياً.', code: 'FEATURE_DISABLED' });
    const days = req.body && req.body.autoDeleteDays;
    if (!AUTO_DAYS.includes(days)) return res.status(400).json({ error: 'اختر مدة من القائمة.', code: 'INVALID_INPUT' });
    store.users[req.user.userId].chatAutoDays = days;
    threads.sweep(req.user.userId);
    saveStore(store);
    res.json({ ok: true, settings: { autoDeleteDays: days } });
  });

  // من عندي فقط، وتبقى عند الطرف الآخر حتى يحذفها هو.
  app.delete('/api/chats/:id', requireAppKey, requireUser, (req, res) => {
    if (!control.get('chat.deleteChat')) return res.status(403).json({ error: 'حذف المحادثات متوقف حالياً.', code: 'FEATURE_DISABLED' });
    const t = myThread(req, res);
    if (!t) return;
    threads.clear(t, req.user.userId);
    saveStore(store);
    res.json({ ok: true });
  });

  app.delete('/api/chats/:id/messages/:messageId', requireAppKey, requireUser, (req, res) => {
    if (!control.get('chat.deleteMessage')) return res.status(403).json({ error: 'حذف الرسائل متوقف حالياً.', code: 'FEATURE_DISABLED' });
    const t = myThread(req, res);
    if (!t) return;
    const me = req.user.userId;
    const m = threads.visible(t, me).find((x) => x.id === String(req.params.messageId));
    if (!m) return res.status(404).json({ error: 'الرسالة غير موجودة.', code: 'NOT_FOUND' });
    if (m.from !== me) return res.status(403).json({ error: 'تحذف رسائلك فقط.', code: 'FORBIDDEN' });
    if (threads.isRead(m)) {
      // من أوقف علامات القراءة لا يُكشف أنه قرأ.
      return res.status(409).json({ error: privacy.receipts(t.buyerId, t.sellerId) ? 'لا يمكن حذف رسالة بعد قراءتها.' : 'لم يعد حذف هذه الرسالة ممكناً.', code: 'MESSAGE_READ' });
    }
    threads.unsend(t, m);
    saveStore(store);
    res.json({ ok: true });
  });

  app.post('/api/chats', requireAppKey, requireUser, (req, res) => {
    const me = req.user.userId;
    const l = own(store.listings, str(req.body && req.body.listingId, 64));
    const text = str(req.body && req.body.text, control.get('chat.textMax'));
    if (!l || l.status === 'deleted' || l.status === 'hidden') {
      return res.status(404).json({ error: 'Listing not found.', code: 'NOT_FOUND' });
    }
    if (l.userId === me) return res.status(400).json({ error: 'This is your own listing.', code: 'INVALID_INPUT' });
    if (isBlocked(store, me, l.userId)) return res.status(403).json(BLOCKED_ERROR);
    if (!text) return res.status(400).json({ error: 'Message is empty.', code: 'INVALID_INPUT' });
    const t = threads.open(me, l.userId);
    const cid = clientIdOf(req);
    const sent = alreadySent(t, me, cid);
    if (sent) return res.json({ ok: true, chat: threadView(t, me), message: sentView(sent) });
    threads.setTopic(t, l);
    const msg = pushMessage(t, me, text, geo(req.body && req.body.location));
    if (cid) msg.cid = cid;
    saveStore(store);
    res.status(201).json({ ok: true, chat: threadView(t, me), message: sentView(msg) });
  });

  // محادثة خاصة مع صديق (بدون إعلان): للأصدقاء أو إذا كان أحدكما يتابع الآخر.
  /** المراسلة المباشرة حسب خصوصية الطرف الآخر. من بدأ هو مراسلتك يمكنك الرد عليه. */
  const directClosed = (me, other, t) => !privacy.allows(other, 'message', me) && !(t && t.messages.some((m) => m.from === other));
  const DIRECT_CLOSED = { error: 'هذا المستخدم لا يستقبل رسائل مباشرة منك.', code: 'PRIVACY' };

  app.post('/api/chats/direct', requireAppKey, requireUser, (req, res) => {
    if (settingsOf(store, 'appConfig').enableDirectChats === false) return res.status(403).json({ error: 'المراسلة الخاصة متوقفة حالياً.', code: 'FEATURE_DISABLED' });

    const me = req.user.userId;
    const other = str(req.body && req.body.userId, 64);
    const u = own(store.users, other);
    if (!u || u.banned || other === me) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    if (isBlocked(store, me, other)) return res.status(403).json(BLOCKED_ERROR);
    const follows = store.follows || {};
    const friends = store.friendships || {};
    // التواصل مع صاحب إعلان وظيفة أو باحث عن عمل مسموح دون صداقة.
    const jobId = str(req.body && req.body.jobId, 40);
    const job = jobId ? (store.jobs || {})[jobId] : null;
    const viaJob = Boolean(job && job.status === 'active' && job.userId === other);
    const related =
      viaJob ||
      (Array.isArray(friends[me]) && friends[me].includes(other)) ||
      (Array.isArray(follows[me]) && follows[me].includes(other)) ||
      (Array.isArray(follows[other]) && follows[other].includes(me));
    if (!related) {
      return res.status(403).json({ error: 'المراسلة الخاصة متاحة للأصدقاء ومن تتابعهم أو يتابعونك.', code: 'NOT_FRIENDS' });
    }
    if (!viaJob && directClosed(me, other, threads.between(me, other))) return res.status(403).json(DIRECT_CLOSED);
    const t = threads.open(me, other);
    threads.show(t, me);
    if (viaJob) Object.assign(t, { direct: true, listingId: null, listingTitle: str(job.title, 90) });
    const text = str(req.body && req.body.text, control.get('chat.textMax'));
    if (text) pushMessage(t, me, text);
    saveStore(store);
    res.json({ ok: true, chat: threadView(t, me) });
  });

  app.get('/api/chats/:id/messages', requireAppKey, requireUser, (req, res) => {
    const t = myThread(req, res);
    if (!t) return;
    const me = req.user.userId;
    const mine = threads.visible(t, me);
    let changed = false;
    for (const m of mine) {
      if (m.from !== me && !(m.readBy || []).includes(me)) {
        m.readBy = [...(m.readBy || []), me];
        changed = true;
      }
    }
    if (changed) saveStore(store);
    const receipts = privacy.receipts(t.buyerId, t.sellerId);
    res.json({
      ok: true,
      chat: threadView(t, me),
      messages: mine.slice(-200).map((m) => ({
        id: m.id,
        text: m.text,
        at: m.at,
        mine: m.from === me,
        ...(m.from === me ? { read: Boolean(m.readBy && m.readBy.length > 1 && receipts) } : {}),
        location: m.location || null,
        attachment: m.attachment || null,
        listing: m.listing || null,
      })),
    });
  });

  app.post('/api/chats/:id/messages', requireAppKey, requireUser, (req, res) => {
    const t = myThread(req, res);
    if (!t) return;
    const text = str(req.body && req.body.text, control.get('chat.textMax'));
    const attachment = attachmentFrom(req.body && req.body.attachment);
    // محادثة الوظيفة تحمل عنوانها، فلا تشملها.
    if (t.direct && !t.listingTitle && directClosed(req.user.userId, req.user.userId === t.buyerId ? t.sellerId : t.buyerId, t)) return res.status(403).json(DIRECT_CLOSED);
    if (attachment === undefined) {
      return res.status(400).json({ error: 'Upload the file first.', code: 'MEDIA_REQUIRED' });
    }
    if (!text && !attachment) return res.status(400).json({ error: 'Message is empty.', code: 'INVALID_INPUT' });
    const cid = clientIdOf(req);
    const sent = alreadySent(t, req.user.userId, cid);
    if (sent) return res.json({ ok: true, message: sentView(sent) });
    if (attachment) {
      const fee = Number(rules().chatMediaCostCoins) || 0;
      if (fee > 0 && !spend(req.user.userId, fee, 'إرسال وسائط في الدردشة', t.id, 'chat')) return insufficient(res, fee, req.user.userId);
    }
    // مرفق أُرسل من صفحة إعلان: ينتقل الموضوع إليه إن كان لأحد الطرفين.
    const about = own(store.listings, str(req.body && req.body.listingId, 64));
    if (about && [t.buyerId, t.sellerId].includes(about.userId) && !['deleted', 'hidden'].includes(about.status)) threads.setTopic(t, about);
    const msg = pushMessage(t, req.user.userId, text, geo(req.body && req.body.location), attachment);
    if (cid) msg.cid = cid;
    saveStore(store);
    res.status(201).json({ ok: true, message: sentView(msg) });
  });

  // ─────────────────────────── توثيق الهوية ───────────────────────────

  function kycView(k) {
    return k
      ? { status: k.status, docType: k.docType, maskedId: k.maskedId, submittedAt: k.submittedAt, note: k.note || '' }
      : { status: 'unverified' };
  }

  app.get('/api/kyc/me', requireAppKey, requireUser, (req, res) => {
    res.json({ ok: true, kyc: kycView(store.kyc[req.user.userId]) });
  });

  app.get('/api/kyc/rules', requireAppKey, (req, res) => {
    const cfg = settingsOf(store, 'appConfig');
    res.json({
      ok: true,
      enabled: cfg.kycEnabled !== false,
      documentPhoto: cfg.kycDocumentPhoto || 'required',
      selfieVideo: cfg.kycSelfieVideo || 'optional',
    });
  });

  app.post('/api/kyc', requireAppKey, requireUser, (req, res) => {
    const me = req.user.userId;
    const cfg = settingsOf(store, 'appConfig');
    if (cfg.kycEnabled === false) {
      return res.status(403).json({ error: 'Verification is disabled.', code: 'FEATURE_DISABLED' });
    }
    const docType = control.activeOption('kyc.documents', req.body && req.body.docType) ? req.body.docType : null;
    const idNumber = str(req.body && req.body.idNumber, 30).replace(/\s+/g, '');
    if (!docType) return res.status(400).json({ error: 'Invalid document type.', code: 'INVALID_INPUT' });
    if (!/^[A-Za-z0-9]{6,20}$/.test(idNumber)) {
      return res.status(400).json({ error: 'Invalid document number.', code: 'INVALID_INPUT' });
    }
    // المرفقات يجب أن تكون من رفع المستخدم نفسه عبر /api/uploads?purpose=kyc
    const ownMedia = (v) => {
      const url = httpsUrl(v);
      return url && /\/api\/media\/[a-f0-9]{32}$/.test(url) ? url : '';
    };
    const documentUrl = ownMedia(req.body && req.body.documentUrl);
    const selfieVideoUrl = ownMedia(req.body && req.body.selfieVideoUrl);
    const docMode = cfg.kycDocumentPhoto || 'required';
    const videoMode = cfg.kycSelfieVideo || 'optional';
    if (docMode === 'required' && !documentUrl) {
      return res.status(400).json({ error: 'A photo of the document is required.', code: 'KYC_DOCUMENT_REQUIRED' });
    }
    if (videoMode === 'required' && !selfieVideoUrl) {
      return res.status(400).json({ error: 'A selfie video is required.', code: 'KYC_VIDEO_REQUIRED' });
    }
    const current = store.kyc[me];
    if (current && current.status === 'verified') {
      return res.status(409).json({ error: 'Already verified.', code: 'CONFLICT' });
    }
    // لا يُحفظ رقم الهوية كاملاً: بصمة مشفرة + آخر 4 خانات فقط.
    store.kyc[me] = {
      userId: me,
      docType,
      idHash: crypto.createHmac('sha256', typeof kycSecret === 'function' ? kycSecret() : String(kycSecret || '')).update(idNumber.toUpperCase()).digest('hex'),
      maskedId: '•'.repeat(Math.max(idNumber.length - 4, 2)) + idNumber.slice(-4),
      documentUrl: docMode === 'off' ? '' : documentUrl,
      selfieVideoUrl: videoMode === 'off' ? '' : selfieVideoUrl,
      livenessCode: /^\d{4}$/.test(String((req.body && req.body.livenessCode) || '')) ? String(req.body.livenessCode) : '',
      status: 'pending',
      submittedAt: iso(),
      note: '',
    };
    saveStore(store);
    res.status(201).json({ ok: true, kyc: kycView(store.kyc[me]) });
  });

  app.get('/api/admin/kyc', requirePerm('kyc.review', 'kyc.view', 'kyc.documents', 'kyc.revoke'), (req, res) => {
    // «عرض فقط» لا يشمل صور الهوية ولا فيديو التحقق.
    const docs = hasPerm(req.admin, 'kyc.documents');
    const status = str(req.query.status, 16) || 'pending';
    const list = Object.values(store.kyc)
      .filter((k) => (status === 'all' || k.status === status) && inScope(req.admin, k.userId))
      .sort((a, b) => Date.parse(b.submittedAt) - Date.parse(a.submittedAt))
      .slice(0, 500)
      .map((k) => {
        const u = store.users[k.userId] || {};
        const duplicate = Object.values(store.kyc).some(
          (o) => o.userId !== k.userId && o.idHash === k.idHash && o.status === 'verified',
        );
        return {
          ...kycView(k),
          userId: k.userId,
          name: u.name || '',
          phone: phoneFor(req.admin, u.phone),
          duplicate,
          documentUrl: (docs && k.documentUrl) || '',
          selfieVideoUrl: (docs && k.selfieVideoUrl) || '',
          livenessCode: (docs && k.livenessCode) || '',
        };
      });
    res.json({ ok: true, items: list });
  });

  app.patch('/api/admin/kyc/:userId', requirePerm('kyc.review', 'kyc.revoke'), (req, res) => {
    const k = own(store.kyc, str(req.params.userId, 64));
    if (!k) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    const status = req.body && req.body.status;
    if (!['verified', 'rejected'].includes(status)) {
      return res.status(400).json({ error: 'Invalid status.', code: 'INVALID_INPUT' });
    }
    const revoke = k.status === 'verified' && status === 'rejected';
    if (!hasPerm(req.admin, revoke ? 'kyc.revoke' : 'kyc.review')) return res.status(403).json({ error: revoke ? 'لا تملك صلاحية سحب التوثيق.' : 'لا تملك صلاحية مراجعة التوثيق.', code: 'FORBIDDEN' });
    k.status = status;
    k.note = str(req.body && req.body.note, 200);
    k.reviewedAt = iso();
    k.reviewedBy = req.admin.username;
    notify({
      title: status === 'verified' ? 'تم توثيق هويتك ✅' : 'تعذر توثيق هويتك',
      body: status === 'verified' ? 'أصبح حسابك موثقاً ويظهر شعار التوثيق على إعلاناتك.' : k.note || 'أعد إرسال بيانات صحيحة.',
      audience: k.userId,
      kind: 'kyc',
    });
    audit(req, `kyc.${status}`, { userId: k.userId });
    saveStore(store);
    res.json({ ok: true, kyc: kycView(k) });
  });

  // ─────────────────────── إدارة الإعلانات ───────────────────────

  app.get('/api/admin/listings', requirePerm('listings.view', 'listings.delete', 'listings.manage', 'listings.restore', 'listings.notes', 'listings.feature', 'listings.edit', 'listings.price', 'auctions.cancel', 'auctions.bidders'), (req, res) => {
    const status = str(req.query.status, 16) || 'active';
    const q = str(req.query.q, 80).toLowerCase();
    const cc = str(req.query.country, 2).toUpperCase();
    const category = str(req.query.category, 60);
    const only = str(req.query.only, 16);
    const since = Date.now() - (num(req.query.days, 1, 365) || 7) * 86400000;
    const list = Object.values(store.listings)
      .filter((l) => (status === 'all' ? l.status !== 'deleted' : l.status === status))
      .filter((l) => !scopeOf(req.admin) || scopeOf(req.admin).has(listingCountry(l)))
      .filter((l) => !cc || listingCountry(l) === cc)
      .filter((l) => !category || l.categoryId === category)
      .filter((l) => (only === 'new' ? Date.parse(l.createdAt) > since : !only || Date.parse(l.expiresAt) > Date.now()))
      .filter((l) => (only === 'auction' ? l.isAuction && l.auction && Date.parse(l.auction.endsAt) > Date.now() : only !== 'featured' || Date.parse(l.featuredUntil) > Date.now()))
      .filter((l) => !Object.hasOwn(AD_CHECKS, only) || AD_CHECKS[only](l, Date.now()))
      .filter((l) => !q || `${l.title} ${l.sellerName} ${l.id}`.toLowerCase().includes(q))
      .sort((a, b) => Date.parse(b.createdAt) - Date.parse(a.createdAt))
      .slice(0, 500)
      .map((l) => ({
        ...publicListing(l),
        rawStatus: l.status,
        adminNote: l.adminNote || '',
        phone: phoneFor(req.admin, (store.users[l.userId] || {}).phone),
      }));
    res.json({ ok: true, total: list.length, listings: list });
  });

  app.patch('/api/admin/listings/:id', requirePerm('listings.manage', 'listings.restore', 'listings.notes', 'listings.feature', 'listings.edit', 'listings.price'), (req, res) => {
    const l = own(store.listings, str(req.params.id, 64));
    if (!l || l.status === 'deleted') return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    const body = req.body || {};
    const can = (perm) => req.admin.role === 'owner' || (req.admin.permissions || []).includes(perm);
    // صفحة التمييز ترسل الملاحظة كما هي، فلا يُرفض الطلب إلا إن غيّرها فعلاً من لا يملك ذلك.
    const note = body.adminNote === undefined ? undefined : str(body.adminNote, 300);
    const noteChanged = Boolean(note) && note !== (l.adminNote || '');
    if (body.status !== undefined && !['active', 'hidden'].includes(body.status)) {
      return res.status(400).json({ error: 'Invalid status.', code: 'INVALID_INPUT' });
    }
    const days = body.featuredDays === undefined ? undefined : num(body.featuredDays, 0, 365);
    if (days === null) return res.status(400).json({ error: 'Invalid featuredDays.', code: 'INVALID_INPUT' });
    const statusPerm = body.status === 'active' ? 'listings.restore' : 'listings.manage';
    // سبب الإخفاء جزء من الإخفاء، والملاحظة وحدها صلاحية مستقلة.
    const hiding = body.status === 'hidden' && can('listings.manage');
    if ((body.status !== undefined && body.status !== l.status && !can(statusPerm)) || (noteChanged && !hiding && !can('listings.notes'))) {
      return res.status(403).json({ error: 'You do not have permission for this action.', code: 'FORBIDDEN' });
    }
    if (body.featuredDays !== undefined && !can('listings.feature')) {
      return res.status(403).json({ error: 'You do not have permission for this action.', code: 'FORBIDDEN' });
    }
    const editKeys = ['title', 'description', 'priceSar', 'condition'].filter((k) => body[k] !== undefined);
    let edits = {};
    if (editKeys.length) {
      const same = (k) => (k === 'priceSar' ? Number(body[k]) === Number(l[k]) : String(body[k]) === String(l[k] ?? ''));
      if (editKeys.some((k) => !same(k) && !can(k === 'priceSar' ? 'listings.price' : 'listings.edit'))) {
        return res.status(403).json({ error: 'You do not have permission for this action.', code: 'FORBIDDEN' });
      }
      const picked = {};
      for (const k of editKeys) picked[k] = body[k];
      const v = validateListing(picked, { partial: true, current: l });
      if (v.error) return res.status(400).json({ error: v.error, code: 'INVALID_INPUT' });
      edits = v.value || {};
      if (edits.priceSar !== undefined && l.isAuction && l.auction && l.auction.bidCount > 0) {
        return res.status(409).json({ error: 'لا يمكن تغيير سعر مزاد عليه مزايدات.', code: 'CONFLICT' });
      }
    }
    const before = l.status;
    for (const [k, val] of Object.entries(edits)) {
      if (['title', 'description', 'priceSar', 'condition'].includes(k)) l[k] = val;
    }
    if (edits.priceSar !== undefined && l.isAuction && l.auction && !l.auction.bidCount) l.auction.startPrice = edits.priceSar;
    if (body.status !== undefined) l.status = body.status;
    if (days !== undefined) {
      l.featuredUntil = days === 0 ? null : iso(now() + days * 86400000);
    }
    if (note !== undefined && (hiding || can('listings.notes'))) l.adminNote = note;
    l.updatedAt = iso();
    if (before !== l.status && l.status === 'hidden') {
      notify({
        title: `تم إخفاء إعلانك «${l.title}»`,
        body: l.adminNote || 'تواصل مع الدعم لمعرفة السبب.',
        audience: l.userId,
        kind: 'listing',
        ref: l.id,
      });
    }
    audit(req, 'listing.update', { id: l.id, status: l.status, featuredUntil: l.featuredUntil, edited: Object.keys(edits) });
    saveStore(store);
    res.json({ ok: true, listing: { ...publicListing(l), rawStatus: l.status, adminNote: l.adminNote || '' } });
  });

  // المشرف بصلاحية «تعديل الإعلانات»: إلغاء مزاد بلا مزايدات. والحذف بصلاحيته المستقلة.
  app.delete('/api/admin/listings/:id/auction', requirePerm('auctions.cancel'), (req, res) => {
    const l = own(store.listings, str(req.params.id, 64));
    if (!l || l.status === 'deleted') return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    if (!l.isAuction || !l.auction) return res.status(409).json({ error: 'الإعلان ليس في مزاد.', code: 'CONFLICT' });
    if (l.auction.bidCount > 0 && !l.auction.closed) {
      return res.status(409).json({ error: 'لا يمكن إلغاء المزاد بعد وجود مزايدات.', code: 'CONFLICT' });
    }
    l.isAuction = false;
    l.auction = null;
    l.updatedAt = iso();
    audit(req, 'listing.auction.cancel', { id: l.id });
    saveStore(store);
    res.json({ ok: true, listing: publicListing(l) });
  });

  app.delete('/api/admin/listings/:id', requirePerm('listings.delete'), (req, res) => {
    const l = own(store.listings, str(req.params.id, 64));
    if (!l || l.status === 'deleted') return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    if (auctionOpen(l) && l.auction.bidCount > 0) {
      return res.status(409).json({ error: 'لا يمكن حذف مزاد عليه مزايدات — أخفه بدلاً من ذلك.', code: 'CONFLICT' });
    }
    l.status = 'deleted';
    l.updatedAt = iso();
    notify({ title: `حُذف إعلانك «${l.title}»`, body: 'حذفه فريق الإشراف. تواصل مع الدعم لمعرفة السبب.', audience: l.userId, kind: 'listing', ref: l.id });
    audit(req, 'listing.delete', { id: l.id });
    saveStore(store);
    res.json({ ok: true });
  });

  /** أحدث الإعلانات المنشورة كما يراها الزائر (لمعاينة الواجهات في الإدارة). */
  const guestListings = (limit, cc = '') => Object.values(store.listings)
    .filter((l) => isLive(l) && (!cc || countries.sees(cc, listingCountry(l))) && !(store.users[l.userId] && store.users[l.userId].banned))
    .sort((a, b) => Number(featured(b)) - Number(featured(a)) || Date.parse(b.bumpedAt) - Date.parse(a.bumpedAt))
    .slice(0, limit)
    .map((l) => publicListing(l, null));
  return { isVerified, auctionAlerts, guestListings, publicListing };
}

module.exports = { registerMarketplaceRoutes };
