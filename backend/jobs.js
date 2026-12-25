'use strict';
// قسم الوظائف: صاحب العمل ينشر وظيفة، والباحث يتصفح ويصفّي ويتقدم،
// وصاحب الوظيفة يدير المتقدمين (قائمة مختصرة، قبول، رفض) مع إشعارات، والإدارة تشرف.
const { settingsOf } = require('./country_env');
const { ALL_COUNTRIES } = require('./country_rules');
const { own } = require('./safe');
const { featurePrice } = require('./feature_price');
const crypto = require('crypto');
const { str, events, liveSection, maskPhone } = require('./admin');
const { isBlocked, hiddenFor } = require('./blocks');

const APP_STATUS = { new: 'جديد', shortlisted: 'قائمة مختصرة', accepted: 'مقبول', rejected: 'مرفوض' };
// نوعا الإعلان: وظيفة شاغرة من صاحب عمل، أو إعلان شخص يبحث عن عمل.
const JOB_KINDS = { offer: 'وظيفة شاغرة', seeker: 'باحث عن عمل' };

function registerJobRoutes(app, deps) {
  const { store, saveStore, requireAppKey, adminApi, isVerified, control, mediaLinks, storage } = deps;
  const { requireUser, optionalUser, notify, requirePerm, audit, spend, ledgerFor, moderatorPermissions, hasPerm, forbidden, moderatorOf, scopeOf, inScope, countries } = adminApi;
  // optionalUser دالة تعيد المستخدم (أو null) وليست وسيطاً، فنغلّفها.
  const viewerOf = (req, _res, next) => {
    const u = optionalUser(req);
    req.viewerId = u ? u.userId : null;
    next();
  };

  const ensure = () => {
    store.jobs = store.jobs && typeof store.jobs === 'object' ? store.jobs : {};
    store.jobApplications = store.jobApplications && typeof store.jobApplications === 'object' ? store.jobApplications : {};
    // السير الذاتية: لكل مستخدم أكثر من سيرة، وواحدة افتراضية للتقديم السريع.
    store.cvs = store.cvs && typeof store.cvs === 'object' ? store.cvs : {};
    store.jobInvites = Array.isArray(store.jobInvites) ? store.jobInvites.slice(-5000) : [];
  };
  ensure();
  events.on('store.loaded', ensure);
  // الوصول المباشر للقسم الحالي (يتجدد بعد إعادة تحميل المخزن)، مع دعم Object.values.
  const J = liveSection(store, 'jobs');
  const A = liveSection(store, 'jobApplications');
  const jobsList = () => Object.values(store.jobs || {});
  const appsList = () => Object.values(store.jobApplications || {});

  const cfg = () => settingsOf(store, 'appConfig');
  const enabled = () => cfg().enableJobs !== false;
  const iso = () => new Date().toISOString();
  const rid = (p) => p + crypto.randomBytes(8).toString('hex');
  const isLive = (j) => j.status === 'active' && (!j.expiresAt || Date.parse(j.expiresAt) > Date.now());
  /** اختيار من قائمة تديرها الإدارة: القيمة الحالية تبقى ولو عُطّلت، وغير المتاح يصبح الافتراضي أو أول مفعّل. */
  const pick = (listId, v, fallback, current) => {
    if ((v && v === current) || control.activeOption(listId, v)) return v;
    return control.activeOption(listId, fallback) ? fallback : Object.keys(control.optionMap(listId))[0];
  };
  const kindOf = (j) => (j.kind === 'seeker' ? 'seeker' : 'offer');
  // التمييز المدفوع بالعملات (بمدة) أو من الإدارة.
  const isFeatured = (j) => Boolean(j.featured) || Boolean(j.featuredUntil && Date.parse(j.featuredUntil) > Date.now());
  // أسعار العملات من «أسعار وقواعد التطبيق» في الإدارة.
  const prices = () => {
    const r = settingsOf(store, 'pricingRules');
    const n = (v, d) => (Number.isFinite(Number(v)) ? Math.max(0, Math.round(Number(v))) : d);
    return {
      post: n(cfg().jobPostCostCoins, 0),
      seekerPost: n(r.seekerPostCostCoins, 5),
      feature: n(r.jobFeatureCostCoins, 30),
      featureDays: Math.max(1, n(r.jobFeatureDays, 7)),
      bump: n(r.jobBumpCostCoins, 5),
    };
  };
  const off = (res) => res.status(403).json({ error: 'قسم الوظائف متوقف حالياً.', code: 'FEATURE_DISABLED' });

  function jobView(j, viewerId, full = false) {
    const u = (store.users || {})[j.userId] || {};
    const mine = viewerId && viewerId === j.userId;
    const applied = viewerId ? appsList().find((a) => a.jobId === j.id && a.userId === viewerId) : null;
    const seeker = kindOf(j) === 'seeker';
    // إعلان الباحث يُرفق سيرته المختارة (إن كانت علنية أو كان صاحبها هو المشاهد).
    const cv = seeker && j.cvId ? cvsOf(j.userId).find((c) => c.id === j.cvId) : null;
    return {
      id: j.id,
      kind: kindOf(j),
      kindLabel: JOB_KINDS[kindOf(j)],
      title: j.title,
      company: j.company,
      category: j.category,
      categoryLabel: control.optionLabel('jobs.categories', j.category) || '',
      type: j.type,
      typeLabel: control.optionLabel('jobs.types', j.type) || '',
      experience: j.experience,
      experienceLabel: control.optionLabel('jobs.experience', j.experience) || '',
      country: j.country || '',
      region: j.region || '',
      city: j.city || '',
      salaryMin: j.salaryMin || 0,
      salaryMax: j.salaryMax || 0,
      salaryHidden: Boolean(j.salaryHidden),
      description: full ? j.description : String(j.description || '').slice(0, 180),
      requirements: full ? j.requirements || [] : undefined,
      benefits: full ? j.benefits || [] : undefined,
      logoUrl: j.logoUrl || '',
      status: isLive(j) ? 'active' : j.status === 'active' ? 'expired' : j.status,
      featured: isFeatured(j),
      featuredUntil: j.featuredUntil || null,
      bumpedAt: j.bumpedAt || j.createdAt,
      cv: cv && (cv.public || mine) ? (viewerId ? signed(cvView(cv, false), j.userId) : cvView(cv, false)) : null,
      createdAt: j.createdAt,
      expiresAt: j.expiresAt || null,
      views: j.views || 0,
      applicants: appsList().filter((a) => a.jobId === j.id).length,
      mine: Boolean(mine),
      applied: applied ? { id: applied.id, status: applied.status, statusLabel: APP_STATUS[applied.status] } : null,
      employer: { id: j.userId, name: u.name || 'صاحب عمل', avatarUrl: u.avatarUrl || '', verified: isVerified ? isVerified(j.userId) : false },
    };
  }

  function sanitize(b, current, uid) {
    const out = {};
    const kind = current ? kindOf(current) : b.kind === 'seeker' ? 'seeker' : 'offer';
    const seeker = kind === 'seeker';
    const title = str(b.title, control.get('jobs.titleMax'));
    const company = str(b.company, 80);
    const description = str(b.description, control.get('jobs.descMax'));
    if (title.length < 4) return { error: seeker ? 'اكتب المسمى أو المجال الذي تبحث عنه (4 أحرف على الأقل).' : 'اكتب مسمى الوظيفة (4 أحرف على الأقل).' };
    if (!seeker && company.length < 2) return { error: 'اكتب اسم الجهة أو الشركة.' };
    if (description.length < 20) return { error: seeker ? 'اكتب نبذة عنك وخبراتك (20 حرفاً على الأقل).' : 'اكتب وصفاً للوظيفة (20 حرفاً على الأقل).' };
    out.kind = kind;
    if (seeker) {
      const owner = uid || (current && current.userId);
      const cvId = str(b.cvId, 40);
      out.cvId = cvId && cvsOf(owner).some((c) => c.id === cvId) ? cvId : '';
    }
    out.title = title;
    out.company = seeker ? company || 'باحث عن عمل' : company;
    out.description = description;
    out.category = pick('jobs.categories', b.category, 'other', current && current.category);
    out.type = pick('jobs.types', b.type, 'full', current && current.type);
    out.experience = pick('jobs.experience', b.experience, 'none', current && current.experience);
    out.country = (current && current.country) || str(b.country, 2).toUpperCase() || 'SA';
    out.region = str(b.region, 60);
    out.city = str(b.city, 60);
    const min = Math.max(0, Math.round(Number(b.salaryMin) || 0));
    const max = Math.max(0, Math.round(Number(b.salaryMax) || 0));
    if (min > 1e7 || max > 1e7) return { error: 'الراتب غير منطقي.' };
    if (max && min > max) return { error: 'الحد الأدنى للراتب أكبر من الحد الأعلى.' };
    out.salaryMin = min;
    out.salaryMax = max;
    out.salaryHidden = b.salaryHidden === true;
    const list = (v, n) => (Array.isArray(v) ? v : []).map((x) => str(x, 160)).filter(Boolean).slice(0, n);
    out.requirements = list(b.requirements, 15);
    out.benefits = list(b.benefits, 10);
    const logo = str(b.logoUrl, 300);
    out.logoUrl = /^https:\/\//.test(logo) ? logo : '';
    out.applyByPhone = b.applyByPhone === true;
    return { value: out };
  }

  // ── التصفح ──
  app.get('/api/jobs/meta', requireAppKey, (req, res) => {
    res.json({
      ok: true,
      enabled: enabled(),
      types: control.optionMap('jobs.types'),
      categories: control.optionMap('jobs.categories'),
      experience: control.optionMap('jobs.experience'),
      statuses: APP_STATUS,
      kinds: JOB_KINDS,
      postCostCoins: prices().post,
      seekerPostCostCoins: prices().seekerPost,
      featureCostCoins: prices().feature,
      featureDays: prices().featureDays,
      bumpCostCoins: prices().bump,
      expiryDays: Number(cfg().jobExpiryDays) || 30,
    });
  });

  app.get('/api/jobs', requireAppKey, viewerOf, (req, res) => {
    if (!enabled()) return off(res);
    const q = str(req.query.q, 60).toLowerCase();
    const cat = str(req.query.category, 20);
    const type = str(req.query.type, 20);
    const city = str(req.query.city, 60);
    // مثل الإعلانات: المستخدم يرى وظائف دولته فقط، والمشرف يرى كل الدول.
    const viewerUser = req.viewerId ? (store.users || {})[req.viewerId] : null;
    const isMod = viewerUser && moderatorPermissions && moderatorPermissions(viewerUser).length > 0;
    const asked = str(req.query.country, 2).toUpperCase();
    const modScope = isMod ? scopeOf(moderatorOf(viewerUser)) : null;
    const view = countries.viewOf(req, viewerUser);
    const visible = view && view !== ALL_COUNTRIES ? new Set([view]) : isMod ? (asked && !view ? new Set([asked]) : modScope) : viewerUser || asked ? countries.visible(viewerUser ? viewerUser.country || 'SA' : asked, viewerUser) : null;
    const page = Math.max(0, parseInt(req.query.page, 10) || 0);
    const viewer = req.viewerId;
    const hidden = hiddenFor(store, viewer);
    const kind = req.query.kind === 'seeker' ? 'seeker' : 'offer';
    let list = jobsList().filter((j) => isLive(j) && !hidden.has(j.userId) && kindOf(j) === kind);
    list = list.filter((j) => (!visible || visible.has(j.country || 'SA')) && (isMod || !countries.blocked(j.country || 'SA')));
    if (cat && control.optionLabel('jobs.categories', cat)) list = list.filter((j) => j.category === cat);
    if (type && control.optionLabel('jobs.types', type)) list = list.filter((j) => j.type === type);
    if (city) list = list.filter((j) => j.city === city || j.region === city);
    if (q) list = list.filter((j) => `${j.title} ${j.company} ${j.description} ${j.city}`.toLowerCase().includes(q));
    // المميز أولاً، ثم الأحدث رفعاً (الرفع للأعلى بالعملات يعيد الإعلان لأول القائمة).
    list.sort((a, b) => Number(isFeatured(b)) - Number(isFeatured(a)) || String(b.bumpedAt || b.createdAt).localeCompare(String(a.bumpedAt || a.createdAt)));
    const size = 30;
    res.json({
      ok: true,
      total: list.length,
      hasMore: list.length > (page + 1) * size,
      jobs: list.slice(page * size, (page + 1) * size).map((j) => jobView(j, viewer)),
    });
  });

  app.get('/api/jobs/:id', requireAppKey, viewerOf, (req, res) => {
    const j = own(J, str(req.params.id, 40));
    const viewer = req.viewerId;
    if (!j || j.status === 'deleted' || (j.status === 'hidden' && j.userId !== viewer) || isBlocked(store, viewer, j.userId)) {
      return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    }
    if (viewer !== j.userId) {
      j.views = (j.views || 0) + 1;
      saveStore(store);
    }
    const out = jobView(j, viewer, true);
    // رقم صاحب العمل يظهر فقط إذا سمح بالتقديم بالهاتف.
    if (j.applyByPhone && viewer) out.contactPhone = ((store.users || {})[j.userId] || {}).phone || '';
    res.json({ ok: true, job: out });
  });

  // ── النشر والتعديل ──
  app.post('/api/jobs', requireAppKey, requireUser, (req, res) => {
    if (!enabled()) return off(res);
    const uid = req.user.userId;
    const mine = jobsList().filter((j) => j.userId === uid && isLive(j));
    const max = Number(cfg().maxJobsPerUser) || 20;
    if (mine.length >= max) return res.status(429).json({ error: `الحد الأقصى ${max} وظيفة نشطة.`, code: 'LIMIT' });
    const r = sanitize(req.body || {}, null, uid);
    if (r.error) return res.status(400).json({ error: r.error, code: 'INVALID_INPUT' });
    const seeker = r.value.kind === 'seeker';
    const cost = seeker ? prices().seekerPost : prices().post;
    const jobId = rid('J');
    if (cost > 0 && !spend(uid, cost, seeker ? 'نشر إعلان باحث عن عمل' : 'نشر وظيفة', jobId, 'jobs')) {
      return res.status(402).json({ error: 'Not enough coins.', code: 'INSUFFICIENT_COINS', needed: cost, balance: ledgerFor(uid).balance });
    }
    const days = Math.max(1, Number(cfg().jobExpiryDays) || 30);
    const j = {
      id: jobId,
      userId: uid,
      ...r.value,
      // الوظيفة تُنشر في دولة صاحبها فقط.
      country: String(((store.users || {})[uid] || {}).country || 'SA').toUpperCase(),
      status: 'active',
      featured: false,
      featuredUntil: null,
      bumpedAt: iso(),
      views: 0,
      createdAt: iso(),
      updatedAt: iso(),
      expiresAt: new Date(Date.now() + days * 86400000).toISOString(),
    };
    J[j.id] = j;
    saveStore(store);
    res.status(201).json({ ok: true, job: jobView(j, uid, true), balance: ledgerFor(uid).balance });
  });

  const ownJob = (req, res) => {
    const j = own(J, str(req.params.id, 40));
    if (!j || j.status === 'deleted' || j.userId !== req.user.userId) {
      res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
      return null;
    }
    return j;
  };

  app.patch('/api/jobs/:id', requireAppKey, requireUser, (req, res) => {
    const j = ownJob(req, res);
    if (!j) return;
    const b = req.body || {};
    if (b.status === 'closed' || b.status === 'active') {
      if (j.status === 'hidden') return res.status(403).json({ error: 'أخفت الإدارة هذه الوظيفة.', code: 'FORBIDDEN' });
      j.status = b.status;
      if (b.status === 'active' && j.expiresAt && Date.parse(j.expiresAt) < Date.now()) {
        j.expiresAt = new Date(Date.now() + Math.max(1, Number(cfg().jobExpiryDays) || 30) * 86400000).toISOString();
      }
    }
    if (b.title !== undefined) {
      const r = sanitize({ ...j, ...b }, j, j.userId);
      if (r.error) return res.status(400).json({ error: r.error, code: 'INVALID_INPUT' });
      Object.assign(j, r.value);
    }
    j.updatedAt = iso();
    saveStore(store);
    res.json({ ok: true, job: jobView(j, j.userId, true) });
  });

  app.delete('/api/jobs/:id', requireAppKey, requireUser, (req, res) => {
    const j = ownJob(req, res);
    if (!j) return;
    j.status = 'deleted';
    saveStore(store);
    res.json({ ok: true });
  });

  // ── التمييز والرفع لأعلى بالعملات الذهبية ──
  app.post('/api/jobs/:id/feature', requireAppKey, requireUser, (req, res) => {
    const j = ownJob(req, res);
    if (!j) return;
    if (!isLive(j)) return res.status(409).json({ error: 'الإعلان غير نشط. أعد نشره أولاً.', code: 'CONFLICT' });
    const p = featurePrice({ control, rules: settingsOf(store, 'pricingRules') }, 'job', req.body);
    if (p.error) return res.status(p.status).json({ error: p.error, code: p.code });
    if (p.cost > 0 && !spend(j.userId, p.cost, 'تمييز إعلان وظيفة', j.id, 'jobs')) {
      return res.status(402).json({ error: 'Not enough coins.', code: 'INSUFFICIENT_COINS', needed: p.cost, balance: ledgerFor(j.userId).balance });
    }
    const from = j.featuredUntil && Date.parse(j.featuredUntil) > Date.now() ? Date.parse(j.featuredUntil) : Date.now();
    j.featuredUntil = new Date(from + p.days * 86400000).toISOString();
    j.updatedAt = iso();
    saveStore(store);
    res.json({ ok: true, job: jobView(j, j.userId, true), balance: ledgerFor(j.userId).balance });
  });

  app.post('/api/jobs/:id/bump', requireAppKey, requireUser, (req, res) => {
    const j = ownJob(req, res);
    if (!j) return;
    if (!isLive(j)) return res.status(409).json({ error: 'الإعلان غير نشط. أعد نشره أولاً.', code: 'CONFLICT' });
    const p = prices();
    if (p.bump > 0 && !spend(j.userId, p.bump, 'رفع إعلان وظيفة لأعلى', j.id, 'jobs')) {
      return res.status(402).json({ error: 'Not enough coins.', code: 'INSUFFICIENT_COINS', needed: p.bump, balance: ledgerFor(j.userId).balance });
    }
    j.bumpedAt = iso();
    j.updatedAt = iso();
    saveStore(store);
    res.json({ ok: true, job: jobView(j, j.userId, true), balance: ledgerFor(j.userId).balance });
  });

  app.get('/api/me/jobs', requireAppKey, requireUser, (req, res) => {
    const uid = req.user.userId;
    const list = jobsList()
      .filter((j) => j.userId === uid && j.status !== 'deleted')
      .sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)))
      .map((j) => jobView(j, uid));
    res.json({ ok: true, jobs: list });
  });

  // ── التقديم ──
  app.post('/api/jobs/:id/apply', requireAppKey, requireUser, (...a) => ownFile('cvUrl')(...a), (req, res) => {
    if (!enabled()) return off(res);
    const uid = req.user.userId;
    const j = own(J, str(req.params.id, 40));
    if (!j || !isLive(j)) return res.status(404).json({ error: 'هذه الوظيفة لم تعد متاحة.', code: 'NOT_FOUND' });
    if (kindOf(j) === 'seeker') return res.status(400).json({ error: 'هذا إعلان باحث عن عمل: تواصل معه بالمراسلة.', code: 'INVALID_INPUT' });
    if (j.userId === uid) return res.status(400).json({ error: 'لا يمكنك التقديم على وظيفتك.', code: 'INVALID_INPUT' });
    if (isBlocked(store, uid, j.userId)) return res.status(404).json({ error: 'هذه الوظيفة لم تعد متاحة.', code: 'NOT_FOUND' });
    if (appsList().some((a) => a.jobId === j.id && a.userId === uid)) {
      return res.status(409).json({ error: 'سبق أن تقدمت على هذه الوظيفة.', code: 'ALREADY_APPLIED' });
    }
    const b = req.body || {};
    const message = str(b.message, control.get('jobs.applyMax'));
    if (message.length < 10) return res.status(400).json({ error: 'اكتب نبذة عنك وسبب تقديمك (10 أحرف على الأقل).', code: 'INVALID_INPUT' });
    const cv = bareUrl(b.cvUrl);
    // السيرة المختارة (أو الافتراضية) تُرفق بنسخة ثابتة وقت التقديم.
    const mine = cvsOf(uid);
    const chosen = mine.find((c) => c.id === str(b.cvId, 40)) || (b.cvId === undefined ? mine.find((c) => c.isDefault) : null);
    const a = {
      id: rid('P'),
      jobId: j.id,
      userId: uid,
      message,
      experience: pick('jobs.experience', b.experience, (chosen && chosen.experience) || 'none', chosen && chosen.experience),
      cv: chosen ? cvView(chosen, true) : null,
      cvUrl: /^https:\/\/[^/\s]+\/api\/media\/[a-f0-9]{32}$/.test(cv) ? cv : (chosen && chosen.fileUrl) || '',
      status: 'new',
      createdAt: iso(),
      updatedAt: iso(),
    };
    A[a.id] = a;
    const name = ((store.users || {})[uid] || {}).name || 'متقدم';
    notify({ title: 'متقدم جديد على وظيفتك 💼', body: `${name} تقدّم على «${j.title}»`, audience: j.userId, kind: 'job', ref: j.id });
    saveStore(store);
    res.status(201).json({ ok: true, application: { id: a.id, status: a.status, statusLabel: APP_STATUS[a.status] } });
  });

  app.get('/api/me/applications', requireAppKey, requireUser, (req, res) => {
    const uid = req.user.userId;
    const list = appsList()
      .filter((a) => a.userId === uid)
      .sort((x, y) => String(y.createdAt).localeCompare(String(x.createdAt)))
      .map((a) => ({
        id: a.id,
        status: a.status,
        statusLabel: APP_STATUS[a.status],
        createdAt: a.createdAt,
        updatedAt: a.updatedAt,
        job: J[a.jobId] ? jobView(J[a.jobId], uid) : null,
      }));
    res.json({ ok: true, applications: list });
  });

  // صاحب الوظيفة يرى المتقدمين وأرقامهم ليتواصل معهم.
  app.get('/api/jobs/:id/applications', requireAppKey, requireUser, (req, res) => {
    const j = ownJob(req, res);
    if (!j) return;
    const list = appsList()
      .filter((a) => a.jobId === j.id)
      .sort((x, y) => String(y.createdAt).localeCompare(String(x.createdAt)))
      .map((a) => {
        const u = (store.users || {})[a.userId] || {};
        return {
          id: a.id,
          status: a.status,
          statusLabel: APP_STATUS[a.status],
          message: a.message,
          experience: a.experience,
          experienceLabel: control.optionLabel('jobs.experience', a.experience),
          cvUrl: mediaLinks.sign(a.cvUrl, a.userId),
          cv: signed(a.cv || null, a.userId),
          createdAt: a.createdAt,
          applicant: { id: a.userId, name: u.name || 'متقدم', avatarUrl: u.avatarUrl || '', phone: u.phone || '', verified: isVerified ? isVerified(a.userId) : false },
        };
      });
    res.json({ ok: true, applications: list });
  });

  app.patch('/api/job-applications/:id', requireAppKey, requireUser, (req, res) => {
    const a = own(A, str(req.params.id, 40));
    const j = a ? J[a.jobId] : null;
    if (!a || !j || j.userId !== req.user.userId) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    const status = str(req.body && req.body.status, 20);
    if (!APP_STATUS[status]) return res.status(400).json({ error: 'Invalid status.', code: 'INVALID_INPUT' });
    a.status = status;
    a.updatedAt = iso();
    // نصوص إشعارات التقديم
    const msg = {
      shortlisted: 'أنت في القائمة المختصرة 🌟',
      accepted: 'تم قبولك في الوظيفة 🎉',
      rejected: 'نعتذر، لم يتم اختيارك هذه المرة',
    }[status];
    if (msg) notify({ title: msg, body: `«${j.title}» — ${j.company}`, audience: a.userId, kind: 'job', ref: j.id });
    saveStore(store);
    res.json({ ok: true, status: a.status, statusLabel: APP_STATUS[a.status] });
  });

  // ── السير الذاتية ──
  function cvsOf(uid) {
    const list = (store.cvs || {})[uid];
    return Array.isArray(list) ? list : [];
  }
  const MEDIA = /^https:\/\/[^/\s]+\/api\/media\/[a-f0-9]{32}$/;
  // الروابط تُحفظ بلا توقيع وتُوقَّع عند الإرسال؛ التطبيق يعيد الرابط الموقّع كما وصله عند الحفظ.
  const bareUrl = (v) => (typeof v === 'string' ? str(v.split('?')[0], 300) : '');
  // التوقيع مربوط بصاحب السيرة، فلا يفتح ملفاً يملكه غيره ولو كان رابطه محفوظاً في سيرته.
  const signed = (v, ownerId = v && v.userId) => (v && v.fileUrl ? { ...v, fileUrl: mediaLinks.sign(v.fileUrl, ownerId) } : v);
  /** ملف السيرة المرسل يجب أن يكون من رفع المستخدم نفسه. */
  const ownFile = (field) => async (req, res, next) => {
    try {
      const url = bareUrl(req.body && req.body[field]);
      if (!MEDIA.test(url)) return next();
      const owner = await storage.mediaOwner(url.slice(-32));
      const uid = req.user.userId;
      if (owner === null || owner === uid || owner === `cv:${uid}`) return next();
      return res.status(400).json({ error: 'ارفع ملف سيرتك من حسابك أولاً.', code: 'MEDIA_REQUIRED' });
    } catch (e) {
      return next(e);
    }
  };
  function sanitizeCv(b, current = {}) {
    const list = (v, n, len = 80) => (Array.isArray(v) ? v : []).map((x) => str(x, len)).filter(Boolean).slice(0, n);
    const items = (v, n, fields) =>
      (Array.isArray(v) ? v : [])
        .filter((x) => x && typeof x === 'object')
        .slice(0, n)
        .map((x) => Object.fromEntries(fields.map(([k, len]) => [k, str(x[k], len)])))
        .filter((x) => Object.values(x).some(Boolean));
    const out = {
      title: str(b.title, 60) || current.title || 'سيرتي الذاتية',
      fullName: str(b.fullName, 80),
      headline: str(b.headline, 100),
      summary: str(b.summary, control.get('jobs.cvSummaryMax')),
      category: pick('jobs.categories', b.category, 'other', current && current.category),
      experience: pick('jobs.experience', b.experience, 'none', current && current.experience),
      years: Math.max(0, Math.min(60, Math.round(Number(b.years) || 0))),
      city: str(b.city, 60),
      nationality: str(b.nationality, 40),
      skills: list(b.skills, 25, 40),
      languages: list(b.languages, 10, 30),
      education: items(b.education, 8, [['degree', 80], ['school', 100], ['year', 10]]),
      jobsHistory: items(b.jobsHistory, 12, [['title', 80], ['company', 80], ['from', 20], ['to', 20], ['description', 400]]),
      expectedSalary: Math.max(0, Math.round(Number(b.expectedSalary) || 0)),
      fileUrl: MEDIA.test(bareUrl(b.fileUrl)) ? bareUrl(b.fileUrl) : '',
      photoUrl: MEDIA.test(str(b.photoUrl, 300)) ? str(b.photoUrl, 300) : '',
      public: b.public === true,
      showPhone: b.showPhone === true,
    };
    if (!out.fullName || out.fullName.length < 2) return { error: 'اكتب اسمك الكامل في السيرة.' };
    if (!out.headline && !out.summary && !out.fileUrl) return { error: 'أضف نبذة عنك أو ارفع ملف سيرتك PDF.' };
    return { value: out };
  }
  function cvView(c, full = false, viewer = null) {
    const u = (store.users || {})[c.userId] || {};
    return {
      id: c.id,
      title: c.title,
      fullName: c.fullName,
      headline: c.headline,
      summary: full ? c.summary : String(c.summary || '').slice(0, 220),
      category: c.category,
      categoryLabel: control.optionLabel('jobs.categories', c.category) || '',
      experience: c.experience,
      experienceLabel: control.optionLabel('jobs.experience', c.experience) || '',
      years: c.years || 0,
      city: c.city,
      nationality: c.nationality || '',
      skills: c.skills || [],
      languages: full ? c.languages || [] : undefined,
      education: full ? c.education || [] : undefined,
      jobsHistory: full ? c.jobsHistory || [] : undefined,
      expectedSalary: c.expectedSalary || 0,
      fileUrl: c.fileUrl || '',
      photoUrl: c.photoUrl || u.avatarUrl || '',
      public: Boolean(c.public),
      showPhone: Boolean(c.showPhone),
      isDefault: Boolean(c.isDefault),
      updatedAt: c.updatedAt,
      userId: c.userId,
      verified: isVerified ? isVerified(c.userId) : false,
      ...(viewer && c.public && c.showPhone ? { phone: u.phone || '' } : {}),
    };
  }

  app.get('/api/me/cvs', requireAppKey, requireUser, (req, res) => {
    res.json({ ok: true, max: Number(cfg().maxCvsPerUser) || 5, cvs: cvsOf(req.user.userId).map((c) => signed(cvView(c, true))) });
  });

  app.post('/api/me/cvs', requireAppKey, requireUser, ownFile('fileUrl'), (req, res) => {
    const uid = req.user.userId;
    const list = cvsOf(uid);
    const max = Number(cfg().maxCvsPerUser) || 5;
    if (list.length >= max) return res.status(429).json({ error: `الحد الأقصى ${max} سير ذاتية.`, code: 'LIMIT' });
    const r = sanitizeCv(req.body || {});
    if (r.error) return res.status(400).json({ error: r.error, code: 'INVALID_INPUT' });
    const c = { id: rid('C'), userId: uid, ...r.value, isDefault: list.length === 0 || req.body.isDefault === true, createdAt: iso(), updatedAt: iso() };
    if (c.isDefault) list.forEach((x) => (x.isDefault = false));
    // سيرة عامة واحدة فقط تظهر لأصحاب العمل في «البحث عن موظفين».
    if (c.public) list.forEach((x) => (x.public = false));
    store.cvs[uid] = [...list, c];
    saveStore(store);
    res.status(201).json({ ok: true, cv: signed(cvView(c, true)) });
  });

  app.patch('/api/me/cvs/:id', requireAppKey, requireUser, ownFile('fileUrl'), (req, res) => {
    const uid = req.user.userId;
    const list = cvsOf(uid);
    const c = list.find((x) => x.id === str(req.params.id, 40));
    if (!c) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    const b = req.body || {};
    if (b.fullName !== undefined) {
      const r = sanitizeCv({ ...c, ...b }, c);
      if (r.error) return res.status(400).json({ error: r.error, code: 'INVALID_INPUT' });
      Object.assign(c, r.value);
    } else if (typeof b.public === 'boolean') {
      c.public = b.public;
    }
    if (b.isDefault === true) list.forEach((x) => (x.isDefault = x === c));
    if (c.public) list.forEach((x) => x !== c && (x.public = false));
    c.updatedAt = iso();
    saveStore(store);
    res.json({ ok: true, cv: signed(cvView(c, true)) });
  });

  app.delete('/api/me/cvs/:id', requireAppKey, requireUser, (req, res) => {
    const uid = req.user.userId;
    const list = cvsOf(uid);
    const next = list.filter((x) => x.id !== str(req.params.id, 40));
    if (next.length === list.length) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    if (next.length && !next.some((x) => x.isDefault)) next[0].isDefault = true;
    store.cvs[uid] = next;
    saveStore(store);
    res.json({ ok: true });
  });

  // ── البحث عن موظفين: السير الذاتية العامة ──
  const candidatesOn = () => cfg().enableCandidates !== false && enabled();
  app.get('/api/candidates', requireAppKey, viewerOf, (req, res) => {
    if (!candidatesOn()) return off(res);
    const q = str(req.query.q, 60).toLowerCase();
    const cat = str(req.query.category, 20);
    const city = str(req.query.city, 60);
    const exp = str(req.query.experience, 20);
    const page = Math.max(0, parseInt(req.query.page, 10) || 0);
    const viewerUser = req.viewerId ? (store.users || {})[req.viewerId] : null;
    const isMod = viewerUser && moderatorPermissions && moderatorPermissions(viewerUser).length > 0;
    const hidden = hiddenFor(store, req.viewerId);
    const view = countries.viewOf(req, viewerUser);
    let list = [];
    for (const [uid, cvs] of Object.entries(store.cvs || {})) {
      const u = (store.users || {})[uid];
      if (!u || u.banned || hidden.has(uid) || uid === req.viewerId) continue;
      if (view && view !== ALL_COUNTRIES && (u.country || 'SA') !== view) continue;
      if (viewerUser && !isMod && !countries.sees(viewerUser.country || 'SA', u.country || 'SA', viewerUser)) continue;
      if (isMod && scopeOf(moderatorOf(viewerUser)) && !scopeOf(moderatorOf(viewerUser)).has(u.country || 'SA')) continue;
      const c = (Array.isArray(cvs) ? cvs : []).find((x) => x.public);
      if (c) list.push(c);
    }
    if (cat && control.optionLabel('jobs.categories', cat)) list = list.filter((c) => c.category === cat);
    if (exp && control.optionLabel('jobs.experience', exp)) list = list.filter((c) => c.experience === exp);
    if (city) list = list.filter((c) => c.city === city);
    if (q) list = list.filter((c) => `${c.fullName} ${c.headline} ${c.summary} ${(c.skills || []).join(' ')} ${c.city}`.toLowerCase().includes(q));
    list.sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)));
    const size = 30;
    res.json({ ok: true, total: list.length, hasMore: list.length > (page + 1) * size, candidates: list.slice(page * size, (page + 1) * size).map((c) => (req.viewerId ? signed(cvView(c)) : cvView(c))) });
  });

  app.get('/api/candidates/:id', requireAppKey, viewerOf, (req, res) => {
    if (!candidatesOn()) return off(res);
    const id = str(req.params.id, 40);
    for (const cvs of Object.values(store.cvs || {})) {
      const c = (Array.isArray(cvs) ? cvs : []).find((x) => x.id === id);
      if (c) {
        if (!c.public || isBlocked(store, req.viewerId, c.userId)) break;
        return res.json({ ok: true, candidate: req.viewerId ? signed(cvView(c, true, req.viewerId)) : cvView(c, true) });
      }
    }
    return res.status(404).json({ error: 'هذه السيرة لم تعد متاحة.', code: 'NOT_FOUND' });
  });

  // صاحب العمل يدعو المرشح للتقديم على إحدى وظائفه (إشعار للمرشح).
  app.post('/api/candidates/:id/invite', requireAppKey, requireUser, (req, res) => {
    if (!candidatesOn()) return off(res);
    const me = req.user.userId;
    const id = str(req.params.id, 40);
    let c = null;
    for (const cvs of Object.values(store.cvs || {})) {
      c = (Array.isArray(cvs) ? cvs : []).find((x) => x.id === id) || null;
      if (c) break;
    }
    if (!c || !c.public || c.userId === me || isBlocked(store, me, c.userId)) {
      return res.status(404).json({ error: 'هذه السيرة لم تعد متاحة.', code: 'NOT_FOUND' });
    }
    const today = new Date().toISOString().slice(0, 10);
    const sent = store.jobInvites.filter((x) => x.from === me && String(x.at).startsWith(today)).length;
    if (sent >= control.get('jobs.invitesPerDay')) return res.status(429).json({ error: 'وصلت للحد اليومي من الدعوات.', code: 'LIMIT' });
    const reinviteDays = control.get('jobs.reinviteDays');
    if (store.jobInvites.some((x) => x.from === me && x.to === c.userId && Date.now() - Date.parse(x.at) < reinviteDays * 86400000)) {
      return res.status(409).json({ error: reinviteDays === 7 ? 'سبق أن دعوت هذا المرشح خلال الأسبوع.' : `سبق أن دعوت هذا المرشح خلال ${reinviteDays} يوم.`, code: 'ALREADY_INVITED' });
    }
    const job = str(req.body && req.body.jobId, 40);
    const j = job ? own(J, job) : null;
    if (job && (!j || j.userId !== me || !isLive(j))) return res.status(400).json({ error: 'اختر وظيفة نشطة من وظائفك.', code: 'INVALID_INPUT' });
    const note = str(req.body && req.body.message, 300);
    const meName = ((store.users || {})[me] || {}).name || 'صاحب عمل';
    store.jobInvites.push({ from: me, to: c.userId, jobId: j ? j.id : null, at: iso() });
    notify({
      title: 'دعوة وظيفية 💼',
      body: `${meName} يدعوك${j ? ` للتقديم على «${j.title}»` : ' للتواصل بخصوص فرصة عمل'}${note ? ` — ${note}` : ''}`,
      audience: c.userId,
      kind: j ? 'job' : 'jobInvite',
      ref: j ? j.id : me,
    });
    saveStore(store);
    res.json({ ok: true });
  });

  // ── الإدارة ──
  // ── السير الذاتية في الإدارة: عرض العامة منها وإخفاء المخالفة عن أصحاب العمل ──
  app.get('/api/admin/cvs', requirePerm('cvs.view', 'cvs.manage'), (req, res) => {
    const q = str(req.query.q, 60).toLowerCase();
    let list = [];
    let total = 0;
    for (const [uid, cvs] of Object.entries(store.cvs || {})) {
      if (!inScope(req.admin, uid)) continue;
      for (const c of Array.isArray(cvs) ? cvs : []) {
        total += 1;
        if (req.query.public === '1' && !c.public) continue;
        list.push({ ...signed(cvView(c, true)), userName: ((store.users || {})[uid] || {}).name || '' });
      }
    }
    if (q) list = list.filter((c) => `${c.fullName} ${c.headline} ${c.city} ${(c.skills || []).join(' ')}`.toLowerCase().includes(q));
    list.sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)));
    res.json({ ok: true, total, publicCount: list.filter((c) => c.public).length, cvs: list.slice(0, 200) });
  });

  app.patch('/api/admin/cvs/:id', requirePerm('cvs.manage'), (req, res) => {
    const id = str(req.params.id, 40);
    for (const [uid, cvs] of Object.entries(store.cvs || {})) {
      const c = (Array.isArray(cvs) ? cvs : []).find((x) => x.id === id);
      if (!c) continue;
      if (req.body && req.body.public === false) c.public = false;
      c.updatedAt = iso();
      audit(req, 'cv.hide', { id, userId: uid });
      notify({ title: 'تم إخفاء سيرتك الذاتية', body: 'أخفى فريق الإشراف سيرتك عن أصحاب العمل. راجعها ثم أظهرها من جديد.', audience: uid, kind: 'jobs', ref: id });
      saveStore(store);
      return res.json({ ok: true, cv: signed(cvView(c, true)) });
    }
    return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
  });

  app.get('/api/admin/jobs', requirePerm('jobs.manage', 'jobs.feature', 'jobs.delete', 'jobs.restore'), (req, res) => {
    const status = str(req.query.status, 20);
    const q = str(req.query.q, 60).toLowerCase();
    const mine = scopeOf(req.admin);
    const owned = jobsList().filter((j) => !mine || mine.has(j.country || 'SA'));
    let list = owned.filter((j) => j.status !== 'deleted');
    if (req.query.kind === 'seeker' || req.query.kind === 'offer') list = list.filter((j) => kindOf(j) === req.query.kind);
    if (status) list = list.filter((j) => (status === 'active' ? isLive(j) : j.status === status));
    if (q) list = list.filter((j) => `${j.title} ${j.company}`.toLowerCase().includes(q));
    list.sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)));
    const all = owned.filter((j) => j.status !== 'deleted');
    res.json({
      ok: true,
      stats: {
        total: all.length,
        active: all.filter(isLive).length,
        hidden: all.filter((j) => j.status === 'hidden').length,
        applications: appsList().length,
        seekers: all.filter((j) => kindOf(j) === 'seeker').length,
      },
      jobs: list.slice(0, 300).map((j) => {
        const u = (store.users || {})[j.userId] || {};
        return { ...jobView(j, null), employerPhone: maskPhone(u.phone || ''), rawStatus: j.status };
      }),
    });
  });

  app.patch('/api/admin/jobs/:id', requirePerm('jobs.manage', 'jobs.feature', 'jobs.delete', 'jobs.restore'), (req, res) => {
    const j = own(J, str(req.params.id, 40));
    if (!j || j.status === 'deleted') return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    const b = req.body || {};
    if (b.status !== undefined && !['active', 'hidden', 'closed', 'deleted'].includes(b.status)) {
      return res.status(400).json({ error: 'حالة الوظيفة غير صحيحة.', code: 'INVALID_INPUT' });
    }
    const needs = b.status === 'deleted' ? 'jobs.delete' : b.status !== undefined && b.status !== j.status ? (b.status === 'active' ? 'jobs.restore' : 'jobs.manage') : null;
    if (needs && !hasPerm(req.admin, needs)) return forbidden(res, needs === 'jobs.delete' ? 'لا تملك صلاحية حذف الوظائف.' : needs === 'jobs.restore' ? 'لا تملك صلاحية إظهار الوظائف المخفية.' : 'لا تملك صلاحية إخفاء الوظائف وإظهارها.');
    if (typeof b.featured === 'boolean' && b.featured !== Boolean(j.featured) && !hasPerm(req.admin, 'jobs.feature')) return forbidden(res, 'لا تملك صلاحية تمييز الوظائف.');
    if (b.status !== undefined) j.status = b.status;
    if (typeof b.featured === 'boolean') j.featured = b.featured;
    j.updatedAt = iso();
    if (b.status === 'hidden') {
      notify({ title: 'أُخفيت وظيفتك', body: `«${j.title}» أخفتها الإدارة لمخالفتها الشروط.`, audience: j.userId, kind: 'job', ref: j.id });
    }
    audit(req, 'jobs.update', { id: j.id, status: j.status, featured: j.featured });
    saveStore(store);
    res.json({ ok: true, job: jobView(j, null) });
  });
}

module.exports = { registerJobRoutes };
