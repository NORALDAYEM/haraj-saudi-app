'use strict';
// قسم الوظائف: صاحب العمل ينشر وظيفة، والباحث يتصفح ويصفّي ويتقدم،
// وصاحب الوظيفة يدير المتقدمين (قائمة مختصرة، قبول، رفض) مع إشعارات، والإدارة تشرف.
const crypto = require('crypto');
const { str, events, liveSection, maskPhone } = require('./admin');
const { isBlocked, hiddenFor } = require('./blocks');

const JOB_TYPES = { full: 'دوام كامل', part: 'دوام جزئي', remote: 'عن بُعد', contract: 'عقد مؤقت', freelance: 'عمل حر', training: 'تدريب' };
const JOB_CATEGORIES = {
  sales: 'مبيعات وتسويق',
  drivers: 'سائقون وتوصيل',
  tech: 'تقنية وبرمجة',
  admin: 'إدارة وسكرتارية',
  accounting: 'محاسبة ومالية',
  engineering: 'هندسة',
  medical: 'صحة وتمريض',
  education: 'تعليم وتدريب',
  hospitality: 'مطاعم وضيافة',
  crafts: 'حرف وصيانة',
  security: 'حراسة وأمن',
  design: 'تصميم وإعلام',
  other: 'أخرى',
};
const EXPERIENCE = { none: 'بدون خبرة', junior: 'سنة إلى سنتين', mid: '3 إلى 5 سنوات', senior: 'أكثر من 5 سنوات' };
const APP_STATUS = { new: 'جديد', shortlisted: 'قائمة مختصرة', accepted: 'مقبول', rejected: 'مرفوض' };

function registerJobRoutes(app, deps) {
  const { store, saveStore, requireAppKey, adminApi, isVerified } = deps;
  const { requireUser, optionalUser, notify, requirePerm, audit, spend, ledgerFor, moderatorPermissions } = adminApi;
  // optionalUser دالة تعيد المستخدم (أو null) وليست وسيطاً، فنغلّفها.
  const viewerOf = (req, _res, next) => {
    const u = optionalUser(req);
    req.viewerId = u ? u.userId : null;
    next();
  };

  const ensure = () => {
    store.jobs = store.jobs && typeof store.jobs === 'object' ? store.jobs : {};
    store.jobApplications = store.jobApplications && typeof store.jobApplications === 'object' ? store.jobApplications : {};
  };
  ensure();
  events.on('store.loaded', ensure);
  // الوصول المباشر للقسم الحالي (يتجدد بعد إعادة تحميل المخزن)، مع دعم Object.values.
  const J = liveSection(store, 'jobs');
  const A = liveSection(store, 'jobApplications');
  const jobsList = () => Object.values(store.jobs || {});
  const appsList = () => Object.values(store.jobApplications || {});

  const cfg = () => store.appConfig || {};
  const enabled = () => cfg().enableJobs !== false;
  const iso = () => new Date().toISOString();
  const rid = (p) => p + crypto.randomBytes(8).toString('hex');
  const isLive = (j) => j.status === 'active' && (!j.expiresAt || Date.parse(j.expiresAt) > Date.now());
  const off = (res) => res.status(403).json({ error: 'قسم الوظائف متوقف حالياً.', code: 'FEATURE_DISABLED' });

  function jobView(j, viewerId, full = false) {
    const u = (store.users || {})[j.userId] || {};
    const mine = viewerId && viewerId === j.userId;
    const applied = viewerId ? appsList().find((a) => a.jobId === j.id && a.userId === viewerId) : null;
    return {
      id: j.id,
      title: j.title,
      company: j.company,
      category: j.category,
      categoryLabel: JOB_CATEGORIES[j.category] || '',
      type: j.type,
      typeLabel: JOB_TYPES[j.type] || '',
      experience: j.experience,
      experienceLabel: EXPERIENCE[j.experience] || '',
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
      featured: Boolean(j.featured),
      createdAt: j.createdAt,
      expiresAt: j.expiresAt || null,
      views: j.views || 0,
      applicants: appsList().filter((a) => a.jobId === j.id).length,
      mine: Boolean(mine),
      applied: applied ? { id: applied.id, status: applied.status, statusLabel: APP_STATUS[applied.status] } : null,
      employer: { id: j.userId, name: u.name || 'صاحب عمل', avatarUrl: u.avatarUrl || '', verified: isVerified ? isVerified(j.userId) : false },
    };
  }

  function sanitize(b, current) {
    const out = {};
    const title = str(b.title, 90);
    const company = str(b.company, 80);
    const description = str(b.description, 3000);
    if (title.length < 4) return { error: 'اكتب مسمى الوظيفة (4 أحرف على الأقل).' };
    if (company.length < 2) return { error: 'اكتب اسم الجهة أو الشركة.' };
    if (description.length < 20) return { error: 'اكتب وصفاً للوظيفة (20 حرفاً على الأقل).' };
    out.title = title;
    out.company = company;
    out.description = description;
    out.category = JOB_CATEGORIES[b.category] ? b.category : 'other';
    out.type = JOB_TYPES[b.type] ? b.type : 'full';
    out.experience = EXPERIENCE[b.experience] ? b.experience : 'none';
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
      types: JOB_TYPES,
      categories: JOB_CATEGORIES,
      experience: EXPERIENCE,
      statuses: APP_STATUS,
      postCostCoins: Number(cfg().jobPostCostCoins) || 0,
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
    const country = viewerUser && !isMod ? String(viewerUser.country || 'SA').toUpperCase() : str(req.query.country, 2).toUpperCase();
    const page = Math.max(0, parseInt(req.query.page, 10) || 0);
    const viewer = req.viewerId;
    const hidden = hiddenFor(store, viewer);
    let list = jobsList().filter((j) => isLive(j) && !hidden.has(j.userId));
    if (country) list = list.filter((j) => (j.country || 'SA') === country);
    if (cat && JOB_CATEGORIES[cat]) list = list.filter((j) => j.category === cat);
    if (type && JOB_TYPES[type]) list = list.filter((j) => j.type === type);
    if (city) list = list.filter((j) => j.city === city || j.region === city);
    if (q) list = list.filter((j) => `${j.title} ${j.company} ${j.description} ${j.city}`.toLowerCase().includes(q));
    list.sort((a, b) => Number(Boolean(b.featured)) - Number(Boolean(a.featured)) || String(b.createdAt).localeCompare(String(a.createdAt)));
    const size = 30;
    res.json({
      ok: true,
      total: list.length,
      hasMore: list.length > (page + 1) * size,
      jobs: list.slice(page * size, (page + 1) * size).map((j) => jobView(j, viewer)),
    });
  });

  app.get('/api/jobs/:id', requireAppKey, viewerOf, (req, res) => {
    const j = J[str(req.params.id, 40)];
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
    const r = sanitize(req.body || {});
    if (r.error) return res.status(400).json({ error: r.error, code: 'INVALID_INPUT' });
    const cost = Number(cfg().jobPostCostCoins) || 0;
    if (cost > 0 && !spend(uid, cost, 'نشر وظيفة', 'job')) {
      return res.status(402).json({ error: 'Not enough coins.', code: 'INSUFFICIENT_COINS', needed: cost, balance: ledgerFor(uid).balance });
    }
    const days = Math.max(1, Number(cfg().jobExpiryDays) || 30);
    const j = {
      id: rid('J'),
      userId: uid,
      ...r.value,
      // الوظيفة تُنشر في دولة صاحبها فقط.
      country: String(((store.users || {})[uid] || {}).country || 'SA').toUpperCase(),
      status: 'active',
      featured: false,
      views: 0,
      createdAt: iso(),
      updatedAt: iso(),
      expiresAt: new Date(Date.now() + days * 86400000).toISOString(),
    };
    J[j.id] = j;
    saveStore(store);
    res.status(201).json({ ok: true, job: jobView(j, uid, true) });
  });

  const ownJob = (req, res) => {
    const j = J[str(req.params.id, 40)];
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
      const r = sanitize({ ...j, ...b }, j);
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

  app.get('/api/me/jobs', requireAppKey, requireUser, (req, res) => {
    const uid = req.user.userId;
    const list = jobsList()
      .filter((j) => j.userId === uid && j.status !== 'deleted')
      .sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)))
      .map((j) => jobView(j, uid));
    res.json({ ok: true, jobs: list });
  });

  // ── التقديم ──
  app.post('/api/jobs/:id/apply', requireAppKey, requireUser, (req, res) => {
    if (!enabled()) return off(res);
    const uid = req.user.userId;
    const j = J[str(req.params.id, 40)];
    if (!j || !isLive(j)) return res.status(404).json({ error: 'هذه الوظيفة لم تعد متاحة.', code: 'NOT_FOUND' });
    if (j.userId === uid) return res.status(400).json({ error: 'لا يمكنك التقديم على وظيفتك.', code: 'INVALID_INPUT' });
    if (isBlocked(store, uid, j.userId)) return res.status(404).json({ error: 'هذه الوظيفة لم تعد متاحة.', code: 'NOT_FOUND' });
    if (appsList().some((a) => a.jobId === j.id && a.userId === uid)) {
      return res.status(409).json({ error: 'سبق أن تقدمت على هذه الوظيفة.', code: 'ALREADY_APPLIED' });
    }
    const b = req.body || {};
    const message = str(b.message, 1500);
    if (message.length < 10) return res.status(400).json({ error: 'اكتب نبذة عنك وسبب تقديمك (10 أحرف على الأقل).', code: 'INVALID_INPUT' });
    const cv = str(b.cvUrl, 300);
    const a = {
      id: rid('P'),
      jobId: j.id,
      userId: uid,
      message,
      experience: EXPERIENCE[b.experience] ? b.experience : 'none',
      cvUrl: /^https:\/\/[^/\s]+\/api\/media\/[a-f0-9]{32}$/.test(cv) ? cv : '',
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
          experienceLabel: EXPERIENCE[a.experience],
          cvUrl: a.cvUrl,
          createdAt: a.createdAt,
          applicant: { id: a.userId, name: u.name || 'متقدم', avatarUrl: u.avatarUrl || '', phone: u.phone || '', verified: isVerified ? isVerified(a.userId) : false },
        };
      });
    res.json({ ok: true, applications: list });
  });

  app.patch('/api/job-applications/:id', requireAppKey, requireUser, (req, res) => {
    const a = A[str(req.params.id, 40)];
    const j = a ? J[a.jobId] : null;
    if (!a || !j || j.userId !== req.user.userId) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    const status = str(req.body && req.body.status, 20);
    if (!APP_STATUS[status]) return res.status(400).json({ error: 'Invalid status.', code: 'INVALID_INPUT' });
    a.status = status;
    a.updatedAt = iso();
    const msg = {
      shortlisted: 'أنت في القائمة المختصرة 🌟',
      accepted: 'تم قبولك في الوظيفة 🎉',
      rejected: 'نعتذر، لم يتم اختيارك هذه المرة',
    }[status];
    if (msg) notify({ title: msg, body: `«${j.title}» — ${j.company}`, audience: a.userId, kind: 'job', ref: j.id });
    saveStore(store);
    res.json({ ok: true, status: a.status, statusLabel: APP_STATUS[a.status] });
  });

  // ── الإدارة ──
  app.get('/api/admin/jobs', requirePerm('jobs.manage'), (req, res) => {
    const status = str(req.query.status, 20);
    const q = str(req.query.q, 60).toLowerCase();
    let list = jobsList().filter((j) => j.status !== 'deleted');
    if (status) list = list.filter((j) => (status === 'active' ? isLive(j) : j.status === status));
    if (q) list = list.filter((j) => `${j.title} ${j.company}`.toLowerCase().includes(q));
    list.sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)));
    const all = jobsList().filter((j) => j.status !== 'deleted');
    res.json({
      ok: true,
      stats: {
        total: all.length,
        active: all.filter(isLive).length,
        hidden: all.filter((j) => j.status === 'hidden').length,
        applications: appsList().length,
      },
      jobs: list.slice(0, 300).map((j) => {
        const u = (store.users || {})[j.userId] || {};
        return { ...jobView(j, null), employerPhone: maskPhone(u.phone || ''), rawStatus: j.status };
      }),
    });
  });

  app.patch('/api/admin/jobs/:id', requirePerm('jobs.manage'), (req, res) => {
    const j = J[str(req.params.id, 40)];
    if (!j || j.status === 'deleted') return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
    const b = req.body || {};
    if (['active', 'hidden', 'closed', 'deleted'].includes(b.status)) j.status = b.status;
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

module.exports = { registerJobRoutes, JOB_TYPES, JOB_CATEGORIES };
