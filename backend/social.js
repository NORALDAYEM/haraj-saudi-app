'use strict';

// الملفات الشخصية العامة، المتابعة، ورفع الصور (الصورة الشخصية، الغلاف، صور الإعلانات).

const { settingsOf } = require('./country_env');
const { own } = require('./safe');
const { STUDIO_PERMS } = require('./appearance_schema');
const { createPrivacy } = require('./privacy');
const crypto = require('crypto');
const { isBlocked, hiddenFor, BLOCKED_ERROR } = require('./blocks');
const express = require('express');
const { str, httpsUrl, phoneFor } = require('./admin');

const MAX_IMAGE_BYTES = 1.5 * 1024 * 1024;

function registerSocialRoutes(app, deps) {
  const { store, saveStore, requireAppKey, adminApi, storage, isVerified, badges, extras, ids, control, mediaLinks, isReceipt } = deps;
  const maxUploads = () => control.get('uploads.filesPerDay');
  const { requireUser, optionalUser, notify, adminWithPerm, resolveAdmin, spend, ledgerFor, requirePerm, audit, inScope } = adminApi;

  function refund(userId, coins, reason) {
    const paid = adminApi.wallet.lastSpend(userId, userId, 'profile');
    if (paid && paid.coins === coins) adminApi.wallet.refund(paid, reason);
    else adminApi.wallet.add({ type: 'REFUND', source: 'app', userId, coins: Math.abs(Number(coins) || 0), reason, section: 'profile' });
  }

  // ── طلبات تغيير الاسم: تعتمدها الإدارة أو المشرفون المخوّلون ──
  app.get('/api/admin/name-requests', requirePerm('users.names'), (req, res) => {
    const list = Object.values(store.users)
      .filter((u) => u.nameRequest && u.nameRequest.status === 'pending' && inScope(req.admin, u))
      .sort((a, b) => String(a.nameRequest.at).localeCompare(String(b.nameRequest.at)))
      .map((u) => ({ userId: u.userId, currentName: u.name || '', phone: phoneFor(req.admin, u.phone), avatarUrl: u.avatarUrl || '', ...u.nameRequest }));
    res.json({ ok: true, requests: list });
  });

  app.post('/api/admin/users/:userId/name-request', requirePerm('users.names'), (req, res) => {
    const u = own(store.users, str(req.params.userId, 64));
    if (!u || !u.nameRequest || u.nameRequest.status !== 'pending') {
      return res.status(404).json({ error: 'No pending name request.', code: 'NOT_FOUND' });
    }
    const approve = req.body && req.body.approve === true;
    const note = str(req.body && req.body.note, 200);
    const r = u.nameRequest;
    if (approve) {
      u.name = r.name;
      for (const l of Object.values(store.listings || {})) {
        if (l.userId === u.userId) l.sellerName = u.name;
      }
      notify({ title: 'تم اعتماد اسمك الجديد ✅', body: `أصبح اسمك «${u.name}»`, audience: u.userId, kind: 'profile' });
    } else {
      if (r.fee > 0) refund(u.userId, r.fee, 'استرداد رسوم تغيير الاسم المرفوض');
      notify({ title: 'لم يُعتمد تغيير الاسم', body: note || `تم رفض الاسم «${r.name}»`, audience: u.userId, kind: 'profile' });
    }
    u.nameRequest = { ...r, status: approve ? 'approved' : 'rejected', note, reviewedAt: new Date().toISOString(), reviewedBy: req.admin.username };
    audit(req, approve ? 'name.approve' : 'name.reject', { userId: u.userId, name: r.name });
    saveStore(store);
    res.json({ ok: true });
  });

  // ── مشاركة الموقع المباشر (يفعّلها المستخدم بنفسه، تظهر للإدارة فقط) ──
  app.post('/api/me/location', requireAppKey, requireUser, (req, res) => {
    if (settingsOf(store, 'appConfig').enableLiveTracking === false) {
      return res.status(403).json({ error: 'Live location sharing is disabled.', code: 'FEATURE_DISABLED' });
    }
    const user = store.users[req.user.userId];
    if (!user) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    const b = req.body || {};
    const lat = Number(b.lat);
    const lng = Number(b.lng);
    if (!Number.isFinite(lat) || !Number.isFinite(lng) || Math.abs(lat) > 90 || Math.abs(lng) > 180) {
      return res.status(400).json({ error: 'Invalid coordinates.', code: 'INVALID_INPUT' });
    }
    const now = Date.now();
    const prev = user.liveLocation;
    if (prev && prev.sharing && now - Date.parse(prev.at) < 10000) return res.json({ ok: true, throttled: true });
    const point = {
      lat: Math.round(lat * 1e5) / 1e5,
      lng: Math.round(lng * 1e5) / 1e5,
      accuracy: Number.isFinite(Number(b.accuracy)) ? Math.round(Number(b.accuracy)) : null,
      speed: Number.isFinite(Number(b.speed)) ? Math.round(Number(b.speed) * 3.6) : null,
      at: new Date(now).toISOString(),
    };
    user.liveLocation = { ...point, sharing: true, since: prev && prev.sharing ? prev.since : point.at };
    user.locationTrail = (Array.isArray(user.locationTrail) ? user.locationTrail : [])
      .filter((p) => now - Date.parse(p.at) < 48 * 3600000)
      .concat([point])
      .slice(-300);
    user.lastSeenAt = point.at;
    saveStore(store);
    res.json({ ok: true });
  });

  app.post('/api/me/location/stop', requireAppKey, requireUser, (req, res) => {
    const user = store.users[req.user.userId];
    if (user && user.liveLocation) {
      user.liveLocation = { ...user.liveLocation, sharing: false, stoppedAt: new Date().toISOString() };
      saveStore(store);
    }
    res.json({ ok: true });
  });

  // قائمة المستخدمين الذين يشاركون مواقعهم الآن (للإدارة).
  app.get('/api/admin/live-locations', (req, res) => {
    const viewer = adminWithPerm(req, 'users.location');
    if (!viewer) {
      return resolveAdmin(req)
        ? res.status(403).json({ error: 'Not allowed.', code: 'FORBIDDEN' })
        : res.status(401).json({ error: 'Admin login required.', code: 'UNAUTHORIZED' });
    }
    const now = Date.now();
    const list = Object.values(store.users)
      .filter((u) => u.liveLocation && u.liveLocation.sharing && inScope(viewer, u))
      .map((u) => ({
        userId: u.userId,
        name: u.name || '',
        phone: phoneFor(viewer, u.phone),
        ...u.liveLocation,
        stale: now - Date.parse(u.liveLocation.at) > 10 * 60000,
        trail: (u.locationTrail || []).slice(-50),
      }))
      .sort((a, b) => String(b.at).localeCompare(String(a.at)));
    res.json({ ok: true, users: list });
  });

  // ── معلومات الجهاز والموقع (تظهر للإدارة فقط في صفحة المستخدم) ──
  app.post('/api/me/device', requireAppKey, requireUser, (req, res) => {
    const user = store.users[req.user.userId];
    if (!user) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    const b = req.body || {};
    const d = b.device && typeof b.device === 'object' ? b.device : {};
    user.device = {
      platform: str(d.platform, 20),
      brand: str(d.brand, 40),
      model: str(d.model, 60),
      osVersion: str(d.osVersion, 40),
      appVersion: str(d.appVersion, 20),
      updatedAt: new Date().toISOString(),
    };
    const loc = b.location && typeof b.location === 'object' ? b.location : null;
    if (loc) {
      const lat = Number(loc.lat);
      const lng = Number(loc.lng);
      if (Number.isFinite(lat) && Number.isFinite(lng) && Math.abs(lat) <= 90 && Math.abs(lng) <= 180) {
        user.location = {
          lat: Math.round(lat * 1e5) / 1e5,
          lng: Math.round(lng * 1e5) / 1e5,
          city: str(loc.city, 60),
          district: str(loc.district, 60),
          country: str(loc.country, 60),
          updatedAt: new Date().toISOString(),
        };
      }
    }
    user.lastSeenAt = new Date().toISOString();
    saveStore(store);
    res.json({ ok: true });
  });

  /// مرفقات التوثيق خاصة: يراها صاحبها والمشرف المخوّل فقط.
  const ownerTag = (req) => (req.query && req.query.purpose === 'kyc' ? `kyc:${req.user.userId}` : req.user.userId);

  store.follows = store.follows && typeof store.follows === 'object' ? store.follows : {};
  const uploadsToday = new Map();

  const followingOf = (uid) => (Array.isArray(store.follows[uid]) ? store.follows[uid] : []);

  // ── الصداقة: طلب ثم قبول (منفصلة عن المتابعة) ──
  store.friendships = store.friendships && typeof store.friendships === 'object' ? store.friendships : {};
  store.friendRequests = store.friendRequests && typeof store.friendRequests === 'object' ? store.friendRequests : {};
  const friendsOf = (uid) => (Array.isArray(store.friendships[uid]) ? store.friendships[uid] : []);
  const requestBetween = (from, to) => Object.values(store.friendRequests).find((r) => r.from === from && r.to === to);
  function friendStatus(viewerId, uid) {
    if (!viewerId || viewerId === uid) return null;
    if (friendsOf(viewerId).includes(uid)) return 'friends';
    if (requestBetween(viewerId, uid)) return 'outgoing';
    if (requestBetween(uid, viewerId)) return 'incoming';
    return 'none';
  }
  function dropRequests(a, b) {
    for (const r of Object.values(store.friendRequests)) {
      if ((r.from === a && r.to === b) || (r.from === b && r.to === a)) delete store.friendRequests[r.id];
    }
  }
  function makeFriends(a, b) {
    store.friendships[a] = [...new Set([...friendsOf(a), b])];
    store.friendships[b] = [...new Set([...friendsOf(b), a])];
    dropRequests(a, b);
  }
  const followersOf = (uid) =>
    Object.entries(store.follows)
      .filter(([, list]) => Array.isArray(list) && list.includes(uid))
      .map(([follower]) => follower);

  function activeListings(uid) {
    return Object.values(store.listings || {}).filter(
      (l) => l.userId === uid && l.status === 'active' && Date.parse(l.expiresAt) > Date.now(),
    ).length;
  }

  function soldListings(uid) {
    return Object.values(store.listings || {}).filter((l) => l.userId === uid && l.status === 'sold').length;
  }

  const privacy = createPrivacy({ store, control });
  // من يرى رقم الجوال: nobody | everyone | followers | contacts (من تحادثهم).
  const PHONE_VIS = ['nobody', 'everyone', 'followers', 'contacts'];
  function canSeePhone(u, viewerId) {
    if (!viewerId) return u.phoneVisibility === 'everyone';
    if (viewerId === u.userId) return true;
    switch (u.phoneVisibility) {
      case 'everyone':
        return true;
      case 'followers':
        return followingOf(viewerId).includes(u.userId);
      case 'contacts':
        return Object.values(store.chats || {}).some(
          (t) => (t.buyerId === viewerId && t.sellerId === u.userId) || (t.sellerId === viewerId && t.buyerId === u.userId),
        );
      default:
        return false;
    }
  }

  // تفاصيل الملف الشخصي: العمل والتعليم والعنوان واللغات وروابط التواصل.
  const EDUCATION = { secondary: 'ثانوي', diploma: 'دبلوم', bachelor: 'بكالوريوس', master: 'ماجستير', phd: 'دكتوراه', other: 'أخرى' };
  const SOCIAL_KEYS = ['instagram', 'snapchat', 'x', 'tiktok', 'youtube', 'linkedin'];
  function sanitizeDetails(raw) {
    const d = raw && typeof raw === 'object' ? raw : {};
    const social = d.social && typeof d.social === 'object' ? d.social : {};
    const handle = (v) => str(v, 60).replace(/^@+/, '').replace(/[^A-Za-z0-9._-]/g, '').slice(0, 40);
    const website = str(d.website, 200);
    if (website && !/^https:\/\/[^\s]+\.[^\s]+$/.test(website)) return { error: 'رابط الموقع يجب أن يبدأ بـ https://' };
    return {
      value: {
        occupation: str(d.occupation, 60),
        workplace: str(d.workplace, 80),
        education: EDUCATION[d.education] ? d.education : '',
        specialty: str(d.specialty, 80),
        region: str(d.region, 60),
        city: str(d.city, 60),
        district: str(d.district, 60),
        website,
        languages: (Array.isArray(d.languages) ? d.languages : []).map((x) => str(x, 30)).filter(Boolean).slice(0, 8),
        interests: (Array.isArray(d.interests) ? d.interests : []).map((x) => str(x, 30)).filter(Boolean).slice(0, 12),
        social: Object.fromEntries(SOCIAL_KEYS.map((k) => [k, handle(social[k])]).filter(([, v]) => v)),
        visible: d.visible !== false,
      },
    };
  }
  function detailsView(u, own) {
    const d = u.details;
    if (!d || (!own && d.visible === false)) return undefined;
    return { ...d, educationLabel: EDUCATION[d.education] || '' };
  }
  // السيرة الذاتية العامة (إن وُجدت) ليفتحها الزوار من الملف.
  function publicCvId(uid) {
    const cfg = settingsOf(store, 'appConfig');
    if (cfg.enableCandidates === false || cfg.enableJobs === false) return undefined;
    const c = ((store.cvs || {})[uid] || []).find((x) => x && x.public);
    return c ? c.id : undefined;
  }

  function profileView(uid, viewerId) {
    const u = own(store.users, uid);
    if (!u || u.banned) return null;
    const can = privacy.can(uid, viewerId);
    const me = viewerId === uid;
    return {
      id: uid,
      name: u.name || 'مستخدم حراج',
      avatarUrl: u.avatarUrl || '',
      coverUrl: u.coverUrl || '',
      bio: u.bio || '',
      city: can.details ? u.city || '' : '',
      verified: isVerified(uid),
      phoneVerified: true,
      joinedAt: can.details ? u.createdAt || null : null,
      // ما يستطيعه الزائر حسب خصوصية صاحب الملف، وإعداداته كاملة لصاحبها فقط.
      can,
      privacy: me ? privacy.of(uid) : undefined,
      privacyLocked: me ? !control.get('privacy.userControl') : undefined,
      followers: followersOf(uid).length,
      following: followingOf(uid).length,
      listings: activeListings(uid),
      sold: can.stats ? soldListings(uid) : 0,
      isMe: viewerId === uid,
      isFollowing: Boolean(viewerId && followingOf(viewerId).includes(uid)),
      friends: friendsOf(uid).length,
      friendStatus: friendStatus(viewerId, uid),
      friendRequestId: (() => {
        const r = viewerId && viewerId !== uid ? requestBetween(uid, viewerId) : null;
        return r ? r.id : undefined;
      })(),
      ...(badges ? { badges: badges.badgesOf(uid), ...badges.profileTier(uid) } : {}),
      cosmetics: extras ? extras.cosmeticsOf(uid) : {},
      // رقم المعرّف (ID) ولونه حسب نوع الحساب.
      pid: ids ? ids.idView(uid) : null,
      // علامة الذكر أو الأنثى حسب اختيار المستخدم.
      gender: can.details && (u.gender === 'male' || u.gender === 'female') ? u.gender : '',
      phoneVisibility: viewerId === uid ? u.phoneVisibility || 'nobody' : undefined,
      online: isOnline(u),
      country: String(u.country || 'SA').toUpperCase(),
      hideOnline: viewerId === uid ? Boolean(u.hideOnline) : undefined,
      pendingName: viewerId === uid && u.nameRequest && u.nameRequest.status === 'pending' ? u.nameRequest.name : undefined,
      phone: canSeePhone(u, viewerId) ? u.phone : undefined,
      details: can.details ? detailsView(u, me) : undefined,
      cvId: publicCvId(uid),
    };
  }

  /** متصل الآن (ما لم يُخفِ المستخدم حالة اتصاله). */
  function isOnline(u) {
    return Boolean(u && !u.hideOnline && u.lastSeenAt && Date.now() - Date.parse(u.lastSeenAt) <= control.get('presence.onlineSec') * 1000);
  }

  function miniView(uid, viewerId = null) {
    const u = own(store.users, uid);
    if (!u || u.banned) return null;
    const t = badges ? badges.profileTier(uid) : {};
    return {
      id: uid,
      name: u.name || 'مستخدم حراج',
      avatarUrl: u.avatarUrl || '',
      verified: isVerified(uid),
      tier: t.tier || 0,
      staff: Boolean(t.staff),
      staffTitle: t.staffTitle || '',
      cosmetics: extras ? extras.cosmeticsOf(uid) : {},
      pid: ids ? ids.idView(uid) : null,
      gender: (u.gender === 'male' || u.gender === 'female') && privacy.allows(uid, 'details', viewerId) ? u.gender : '',
      online: isOnline(u),
    };
  }

  // ─────────────────────────── الملف الشخصي ───────────────────────────

  app.get('/api/me/profile', requireAppKey, requireUser, (req, res) => {
    res.json({ ok: true, profile: profileView(req.user.userId, req.user.userId) });
  });

  app.patch('/api/me/profile', requireAppKey, requireUser, (req, res) => {
    const u = store.users[req.user.userId];
    const body = req.body || {};
    if (body.privacy !== undefined) {
      if (!control.get('privacy.userControl')) return res.status(403).json({ error: 'إعدادات الخصوصية تديرها الإدارة حالياً.', code: 'FEATURE_DISABLED' });
      const error = privacy.set(u, body.privacy);
      if (error) return res.status(400).json({ error, code: 'INVALID_INPUT' });
    }
    if (body.gender !== undefined) {
      if (!['male', 'female', ''].includes(body.gender)) {
        return res.status(400).json({ error: 'Invalid gender.', code: 'INVALID_INPUT' });
      }
      u.gender = body.gender || undefined;
    }
    if (body.phoneVisibility !== undefined) {
      if (!PHONE_VIS.includes(body.phoneVisibility)) {
        return res.status(400).json({ error: 'Invalid phone visibility.', code: 'INVALID_INPUT' });
      }
      u.phoneVisibility = body.phoneVisibility;
    }
    if (body.name !== undefined) {
      const name = str(body.name, 40);
      if (name.length < 2) return res.status(400).json({ error: 'Name is too short.', code: 'INVALID_INPUT' });
      if (!u.name) {
        // أول اسم عند التسجيل يُعتمد مباشرة.
        u.name = name;
      } else if (name !== u.name) {
        // تغيير الاسم لا يُعتمد إلا بموافقة الإدارة، وقد يكون بالعملات (تُسترد عند الرفض).
        if (u.nameRequest && u.nameRequest.status === 'pending' && u.nameRequest.fee > 0) {
          refund(u.userId, u.nameRequest.fee, 'استرداد طلب تغيير اسم سابق');
        }
        const fee = Number(settingsOf(store, 'pricingRules').nameChangeCostCoins) || 0;
        if (fee > 0 && !spend(u.userId, fee, 'طلب تغيير الاسم', u.userId, 'profile')) {
          return res.status(402).json({
            error: 'Not enough coins.',
            code: 'INSUFFICIENT_COINS',
            needed: fee,
            balance: ledgerFor(u.userId).balance,
          });
        }
        u.nameRequest = { name, fee, status: 'pending', at: new Date().toISOString() };
      }
    }
    if (body.hideOnline !== undefined) u.hideOnline = body.hideOnline === true;
    if (body.showModeratorBadge !== undefined && u.moderator) u.moderator.showBadge = body.showModeratorBadge === true;
    if (body.bio !== undefined) u.bio = str(body.bio, control.get('social.bioMax'));
    if (body.city !== undefined) u.city = str(body.city, 60);
    if (body.details !== undefined) {
      const r = sanitizeDetails(body.details);
      if (r.error) return res.status(400).json({ error: r.error, code: 'INVALID_INPUT' });
      u.details = r.value;
      if (u.details.city) u.city = u.details.city;
    }
    for (const key of ['avatarUrl', 'coverUrl']) {
      if (body[key] === undefined) continue;
      const url = httpsUrl(body[key]);
      if (url === null) return res.status(400).json({ error: `${key} must be https.`, code: 'INVALID_INPUT' });
      u[key] = url;
    }
    // تحديث اسم البائع على إعلاناته.
    for (const l of Object.values(store.listings || {})) {
      if (l.userId === req.user.userId) l.sellerName = u.name || l.sellerName;
    }
    u.updatedAt = new Date().toISOString();
    saveStore(store);
    res.json({ ok: true, profile: profileView(req.user.userId, req.user.userId) });
  });

  // الأصدقاء: من أتابعهم ومن يتابعونني، المتصلون أولاً.
  app.get('/api/me/friends', requireAppKey, requireUser, (req, res) => {
    const me = req.user.userId;
    const following = new Set(followingOf(me));
    const followers = new Set(followersOf(me));
    const real = new Set(friendsOf(me));
    const hidden = hiddenFor(store, me);
    const ids = [...new Set([...real, ...following, ...followers])].filter((id) => !hidden.has(id));
    const friends = ids
      .map((id) => {
        const v = miniView(id, me);
        if (!v) return null;
        return {
          ...v,
          isFriend: real.has(id),
          iFollow: following.has(id),
          followsMe: followers.has(id),
          mutual: following.has(id) && followers.has(id),
        };
      })
      .filter(Boolean)
      .sort(
        (a, b) =>
          Number(b.online) - Number(a.online) ||
          Number(b.isFriend) - Number(a.isFriend) ||
          Number(b.mutual) - Number(a.mutual) ||
          a.name.localeCompare(b.name),
      );
    const incoming = Object.values(store.friendRequests).filter((r) => r.to === me && !hidden.has(r.from)).length;
    res.json({ ok: true, friends, online: friends.filter((f) => f.online).length, friendRequests: incoming });
  });

  // ── طلبات الصداقة ──
  app.post('/api/users/:id/friend', requireAppKey, requireUser, (req, res) => {
    if (settingsOf(store, 'appConfig').enableFriendRequests === false) return res.status(403).json({ error: 'طلبات الصداقة متوقفة حالياً.', code: 'FEATURE_DISABLED' });

    const me = req.user.userId;
    const target = str(req.params.id, 64);
    if (target === me) return res.status(400).json({ error: 'Cannot add yourself.', code: 'INVALID_INPUT' });
    if (!own(store.users, target) || own(store.users, target).banned) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    if (isBlocked(store, me, target)) return res.status(403).json(BLOCKED_ERROR);
    const meName = (store.users[me] && store.users[me].name) || 'مستخدم';
    const status = friendStatus(me, target);
    if (status === 'incoming') {
      // الطرف الآخر أرسل طلباً من قبل: الإضافة تعني القبول.
      makeFriends(me, target);
      notify({ title: 'تم قبول طلب الصداقة', body: `${meName} قبل طلب صداقتك`, audience: target, kind: 'friend', ref: me, iconUrl: store.users[me].avatarUrl });
    } else if (status === 'none') {
      if (!privacy.allows(target, 'friend', me)) return res.status(403).json({ error: 'هذا المستخدم أغلق طلبات الصداقة.', code: 'PRIVACY' });
      const outgoing = Object.values(store.friendRequests).filter((r) => r.from === me).length;
      if (outgoing >= 100) return res.status(429).json({ error: 'Too many pending requests.', code: 'LIMIT' });
      const id = 'F' + crypto.randomBytes(8).toString('hex');
      store.friendRequests[id] = { id, from: me, to: target, at: new Date().toISOString() };
      notify({ title: 'طلب صداقة جديد', body: `${meName} أرسل لك طلب صداقة`, audience: target, kind: 'friend', ref: me, iconUrl: store.users[me].avatarUrl });
    }
    saveStore(store);
    res.json({ ok: true, profile: profileView(target, me) });
  });

  // إلغاء الصداقة، أو سحب طلبي، أو رفض طلب وصلني.
  app.delete('/api/users/:id/friend', requireAppKey, requireUser, (req, res) => {
    const me = req.user.userId;
    const target = str(req.params.id, 64);
    store.friendships[me] = friendsOf(me).filter((x) => x !== target);
    store.friendships[target] = friendsOf(target).filter((x) => x !== me);
    dropRequests(me, target);
    saveStore(store);
    res.json({ ok: true, profile: profileView(target, me) });
  });

  app.get('/api/me/friend-requests', requireAppKey, requireUser, (req, res) => {
    const me = req.user.userId;
    const hidden = hiddenFor(store, me);
    const all = Object.values(store.friendRequests)
      .filter((r) => !hidden.has(r.from) && !hidden.has(r.to))
      .sort((a, b) => String(b.at).localeCompare(String(a.at)));
    const pack = (r, uid) => {
      const v = miniView(uid, me);
      return v ? { id: r.id, at: r.at, user: v } : null;
    };
    res.json({
      ok: true,
      incoming: all.filter((r) => r.to === me).map((r) => pack(r, r.from)).filter(Boolean),
      outgoing: all.filter((r) => r.from === me).map((r) => pack(r, r.to)).filter(Boolean),
    });
  });

  app.post('/api/friend-requests/:id/respond', requireAppKey, requireUser, (req, res) => {
    const me = req.user.userId;
    const r = own(store.friendRequests, str(req.params.id, 40));
    if (!r || r.to !== me) return res.status(404).json({ error: 'Request not found.', code: 'NOT_FOUND' });
    if (req.body && req.body.accept === true) {
      makeFriends(me, r.from);
      const meName = (store.users[me] && store.users[me].name) || 'مستخدم';
      notify({ title: 'تم قبول طلب الصداقة', body: `${meName} قبل طلب صداقتك`, audience: r.from, kind: 'friend', ref: me, iconUrl: store.users[me].avatarUrl });
    } else {
      delete store.friendRequests[r.id];
    }
    saveStore(store);
    res.json({ ok: true, profile: profileView(r.from, me) });
  });

  app.get('/api/users/:id', requireAppKey, (req, res) => {
    const viewer = optionalUser(req);
    const viewerId = viewer ? viewer.userId : null;
    const uid = str(req.params.id, 64);
    if (isBlocked(store, viewerId, uid)) {
      const blockedMe = Array.isArray((store.blocks || {})[uid]) && store.blocks[uid].includes(viewerId);
      const iBlocked = Array.isArray((store.blocks || {})[viewerId]) && store.blocks[viewerId].includes(uid);
      // من حظره الطرف الآخر لا يرى ملفه أبداً. ومن حظر غيره يرى اسمه فقط مع زر إلغاء الحظر.
      if (blockedMe || !iBlocked || !own(store.users, uid)) return res.status(404).json({ error: 'هذا المستخدم غير متاح.', code: 'NOT_FOUND' });
      const u = own(store.users, uid);
      return res.json({ ok: true, profile: { id: uid, name: u.name || 'مستخدم حراج', avatarUrl: '', blockedByMe: true } });
    }
    const p = profileView(uid, viewerId);
    if (!p) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    res.json({ ok: true, profile: p });
  });

  const viewerIdOf = (req) => (optionalUser(req) || {}).userId || null;
  const visibleTo = (req) => {
    const viewer = optionalUser(req);
    const hidden = hiddenFor(store, viewer ? viewer.userId : null);
    return (id) => !hidden.has(id);
  };

  app.get('/api/users/:id/followers', requireAppKey, (req, res) => {
    const uid = str(req.params.id, 64);
    if (!own(store.users, uid)) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    const ok = visibleTo(req);
    if (!ok(uid)) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    if (!privacy.allows(uid, 'followers', viewerIdOf(req))) return res.status(403).json({ error: 'هذا المستخدم أخفى قائمة متابعيه.', code: 'PRIVACY' });
    res.json({ ok: true, users: followersOf(uid).filter(ok).map((id) => miniView(id, viewerIdOf(req))).filter(Boolean).slice(0, 500) });
  });

  app.get('/api/users/:id/following', requireAppKey, (req, res) => {
    const uid = str(req.params.id, 64);
    if (!own(store.users, uid)) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    const ok = visibleTo(req);
    if (!ok(uid)) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    if (!privacy.allows(uid, 'following', viewerIdOf(req))) return res.status(403).json({ error: 'هذا المستخدم أخفى قائمة من يتابعهم.', code: 'PRIVACY' });
    res.json({ ok: true, users: followingOf(uid).filter(ok).map((id) => miniView(id, viewerIdOf(req))).filter(Boolean).slice(0, 500) });
  });

  // ─────────────────────────── النكز ───────────────────────────
  // تنبيه لطيف لمستخدم آخر، بفاصل زمني لنفس الشخص تحدده الإدارة.
  const pokes = new Map();
  app.post('/api/users/:id/poke', requireAppKey, requireUser, (req, res) => {
    if (settingsOf(store, 'appConfig').enablePokes === false) return res.status(403).json({ error: 'النكز متوقف حالياً.', code: 'FEATURE_DISABLED' });

    const me = req.user.userId;
    const target = str(req.params.id, 64);
    if (target === me || !own(store.users, target) || own(store.users, target).banned) {
      return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    }
    if (isBlocked(store, me, target)) return res.status(403).json(BLOCKED_ERROR);
    if (!privacy.allows(target, 'poke', me)) return res.status(403).json({ error: 'هذا المستخدم لا يستقبل النكز منك.', code: 'PRIVACY' });
    const key = `${me}>${target}`;
    const last = pokes.get(key) || 0;
    const cooldown = control.get('social.pokeCooldownMin') * 60 * 1000;
    if (Date.now() - last < cooldown) {
      return res.status(429).json({ error: 'نكزته قبل قليل، انتظر قليلاً.', code: 'POKE_COOLDOWN', retryAfterSec: Math.ceil((cooldown - (Date.now() - last)) / 1000) });
    }
    pokes.set(key, Date.now());
    if (pokes.size > 20000) pokes.clear();
    const meName = (store.users[me] && store.users[me].name) || 'مستخدم';
    notify({ title: 'نكزة 👋', body: `${meName} نكزك`, audience: target, kind: 'poke', ref: me, iconUrl: store.users[me].avatarUrl });
    saveStore(store);
    res.json({ ok: true });
  });

  // ─────────────────────────── المتابعة ───────────────────────────

  app.post('/api/users/:id/follow', requireAppKey, requireUser, (req, res) => {
    const me = req.user.userId;
    const target = str(req.params.id, 64);
    if (target === me) return res.status(400).json({ error: 'Cannot follow yourself.', code: 'INVALID_INPUT' });
    if (!own(store.users, target) || own(store.users, target).banned) {
      return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    }
    if (isBlocked(store, me, target)) return res.status(403).json(BLOCKED_ERROR);
    const list = followingOf(me);
    if (!list.includes(target)) {
      if (!privacy.allows(target, 'follow', me)) return res.status(403).json({ error: 'هذا المستخدم أغلق المتابعة.', code: 'PRIVACY' });
      if (list.length >= control.get('social.maxFollowing')) return res.status(429).json({ error: 'Following limit reached.', code: 'LIMIT' });
      store.follows[me] = [...list, target];
      const meName = (store.users[me] && store.users[me].name) || 'مستخدم';
      notify({ title: 'متابع جديد', body: `${meName} بدأ متابعتك`, audience: target, kind: 'follow', ref: me, iconUrl: store.users[me].avatarUrl });
      saveStore(store);
    }
    res.json({ ok: true, profile: profileView(target, me) });
  });

  app.delete('/api/users/:id/follow', requireAppKey, requireUser, (req, res) => {
    const me = req.user.userId;
    const target = str(req.params.id, 64);
    const list = followingOf(me);
    if (list.includes(target)) {
      store.follows[me] = list.filter((x) => x !== target);
      saveStore(store);
    }
    const p = profileView(target, me);
    res.json({ ok: true, profile: p });
  });

  // ─────────────────────────── رفع الصور ───────────────────────────

  app.post(
    '/api/uploads',
    requireAppKey,
    requireUser,
    express.raw({ type: ['image/jpeg', 'image/png', 'image/webp', 'application/octet-stream'], limit: MAX_IMAGE_BYTES }),
    async (req, res, next) => {
      try {
        const buf = req.body;
        if (!Buffer.isBuffer(buf) || buf.length === 0) {
          return res.status(400).json({ error: 'Send the image bytes.', code: 'INVALID_INPUT' });
        }
        const mime = storage.detectImageMime(buf);
        if (!mime) return res.status(415).json({ error: 'Only JPEG, PNG or WEBP images.', code: 'UNSUPPORTED_IMAGE' });
        const me = req.user.userId;
        const day = new Date().toISOString().slice(0, 10);
        const key = `${me}|${day}`;
        const count = uploadsToday.get(key) || 0;
        if (count >= maxUploads()) {
          return res.status(429).json({ error: 'Daily upload limit reached.', code: 'LIMIT' });
        }
        uploadsToday.set(key, count + 1);
        if (uploadsToday.size > 5000) uploadsToday.clear();
        const id = crypto.randomBytes(16).toString('hex');
        await storage.putImage(id, ownerTag(req), mime, buf);
        const url = `https://${req.get('host')}/api/media/${id}`;
        res.status(201).json({ ok: true, id, url, mime, bytes: buf.length });
      } catch (err) {
        next(err);
      }
    },
  );

  // رفع صور المظهر من لوحة الإدارة (الشعار، خلفية الدخول، البنر...). صور عامة.
  app.post(
    '/api/admin/uploads',
    (req, res, next) => {
      // صور المظهر تحتاج صلاحية؛ صورة بروفايل المسؤول (purpose=avatar) متاحة لأي مسؤول.
      const a = req.query.purpose === 'avatar'
        ? resolveAdmin(req)
        : STUDIO_PERMS.some((p) => adminWithPerm(req, p)) || adminWithPerm(req, 'countries.design') || adminWithPerm(req, 'content.edit') || adminWithPerm(req, 'categories.edit');
      if (!a) return res.status(403).json({ error: 'Not allowed.', code: 'FORBIDDEN' });
      req.adminUser = a;
      next();
    },
    express.raw({ type: ['image/jpeg', 'image/png', 'image/webp', 'application/octet-stream'], limit: 3 * 1024 * 1024 }),
    async (req, res, next) => {
      try {
        const buf = req.body;
        if (!Buffer.isBuffer(buf) || buf.length === 0) {
          return res.status(400).json({ error: 'Send the image bytes.', code: 'INVALID_INPUT' });
        }
        const mime = storage.detectImageMime(buf);
        if (!mime) return res.status(415).json({ error: 'Only JPEG, PNG or WEBP images.', code: 'UNSUPPORTED_IMAGE' });
        const id = crypto.randomBytes(16).toString('hex');
        await storage.putImage(id, 'admin', mime, buf);
        res.status(201).json({ ok: true, id, url: `https://${req.get('host')}/api/media/${id}`, mime, bytes: buf.length });
      } catch (err) {
        next(err);
      }
    },
  );

  // ملف السيرة الذاتية PDF حتى 5 ميجا (يُتحقق من محتواه وليس من اسمه).
  app.post(
    '/api/uploads/document',
    requireAppKey,
    requireUser,
    express.raw({ type: ['application/pdf', 'application/octet-stream'], limit: 5 * 1024 * 1024 }),
    async (req, res, next) => {
      try {
        const buf = req.body;
        if (!Buffer.isBuffer(buf) || buf.length < 8 || buf.slice(0, 5).toString('ascii') !== '%PDF-') {
          return res.status(415).json({ error: 'ارفع ملف PDF فقط.', code: 'UNSUPPORTED_FILE' });
        }
        const me = req.user.userId;
        const key = `${me}|${new Date().toISOString().slice(0, 10)}`;
        const count = uploadsToday.get(key) || 0;
        if (count >= maxUploads()) return res.status(429).json({ error: 'Daily upload limit reached.', code: 'LIMIT' });
        uploadsToday.set(key, count + 1);
        const id = crypto.randomBytes(16).toString('hex');
        await storage.putImage(id, `cv:${me}`, 'application/pdf', buf);
        // رابط موقّع مؤقت ليُعاين صاحبه الملف؛ ويُحفظ في السيرة بلا توقيع.
        res.status(201).json({ ok: true, id, url: mediaLinks.sign(`https://${req.get('host')}/api/media/${id}`, me), mime: 'application/pdf', bytes: buf.length });
      } catch (err) {
        next(err);
      }
    },
  );

  // رسائل صوتية للدردشة (AAC/M4A من مسجّل الجوال) حتى 5 ميجا.
  app.post(
    '/api/uploads/audio',
    requireAppKey,
    requireUser,
    express.raw({ type: ['audio/mp4', 'audio/m4a', 'audio/aac', 'audio/x-m4a', 'application/octet-stream'], limit: 5 * 1024 * 1024 }),
    async (req, res, next) => {
      try {
        const buf = req.body;
        if (!Buffer.isBuffer(buf) || buf.length < 12 || buf.slice(4, 8).toString('ascii') !== 'ftyp') {
          return res.status(415).json({ error: 'Only M4A/AAC voice notes.', code: 'UNSUPPORTED_MEDIA' });
        }
        const me = req.user.userId;
        const key = `${me}|${new Date().toISOString().slice(0, 10)}`;
        const count = uploadsToday.get(key) || 0;
        if (count >= maxUploads()) return res.status(429).json({ error: 'Daily upload limit reached.', code: 'LIMIT' });
        uploadsToday.set(key, count + 1);
        const id = crypto.randomBytes(16).toString('hex');
        await storage.putImage(id, me, 'audio/mp4', buf);
        res.status(201).json({ ok: true, id, url: `https://${req.get('host')}/api/media/${id}`, mime: 'audio/mp4', bytes: buf.length });
      } catch (err) {
        next(err);
      }
    },
  );

  // رفع فيديو الإعلان (MP4/MOV) بحد حجم من إعدادات الإدارة.
  app.post(
    '/api/uploads/video',
    requireAppKey,
    requireUser,
    express.raw({ type: ['video/mp4', 'video/quicktime', 'application/octet-stream'], limit: 50 * 1024 * 1024 }),
    async (req, res, next) => {
      try {
        const cfg = settingsOf(store, 'appConfig');
        if (cfg.videoMode === 'off' && !(req.query && req.query.purpose === 'kyc')) {
          return res.status(403).json({ error: 'Videos are disabled.', code: 'FEATURE_DISABLED' });
        }
        const buf = req.body;
        if (!Buffer.isBuffer(buf) || buf.length === 0) {
          return res.status(400).json({ error: 'Send the video bytes.', code: 'INVALID_INPUT' });
        }
        const maxMb = Number(cfg.maxVideoMB) || 25;
        if (buf.length > maxMb * 1024 * 1024) {
          return res.status(413).json({ error: `Video is larger than ${maxMb} MB.`, code: 'VIDEO_TOO_LARGE', maxVideoMB: maxMb });
        }
        const mime = storage.detectVideoMime(buf);
        if (!mime) return res.status(415).json({ error: 'Only MP4 videos.', code: 'UNSUPPORTED_VIDEO' });
        const me = req.user.userId;
        const day = new Date().toISOString().slice(0, 10);
        const key = `v|${me}|${day}`;
        const count = uploadsToday.get(key) || 0;
        if (count >= control.get('uploads.videosPerDay')) return res.status(429).json({ error: 'Daily video limit reached.', code: 'LIMIT' });
        uploadsToday.set(key, count + 1);
        const id = crypto.randomBytes(16).toString('hex');
        await storage.putImage(id, ownerTag(req), mime, buf);
        res.status(201).json({ ok: true, id, url: `https://${req.get('host')}/api/media/${id}`, mime, bytes: buf.length });
      } catch (err) {
        next(err);
      }
    },
  );

  /** من يفتح ملف سيرة: صاحبها، وصاحب عمل قُدمت له، ومسجل دخول إن كانت عامة، وصلاحية العرض، أو رابط موقّع. */
  function canSeeCv(req, mediaId, ownerId) {
    if (mediaLinks.valid(mediaId, ownerId, req.query)) return true;
    const staff = adminWithPerm(req, 'cvs.view');
    if (staff && inScope(staff, ownerId)) return true;
    const viewer = optionalUser(req);
    if (!viewer) return false;
    if (viewer.userId === ownerId) return true;
    const uses = (url) => String(url || '').endsWith(`/${mediaId}`);
    if ((Array.isArray((store.cvs || {})[ownerId]) ? store.cvs[ownerId] : []).some((c) => c.public && uses(c.fileUrl)) && !isBlocked(store, viewer.userId, ownerId)) return true;
    return Object.values(store.jobApplications || {}).some((a) => {
      if (a.userId !== ownerId || !(uses(a.cvUrl) || (a.cv && uses(a.cv.fileUrl)))) return false;
      const j = (store.jobs || {})[a.jobId];
      return Boolean(j && j.userId === viewer.userId);
    });
  }

  /** إيصال تحويل يراه من يراجع المدفوعات في نطاقه. */
  const seesReceipt = (req, ownerId) => isReceipt(String(req.params.id)) && ['payments.view', 'payments.resolve'].some((p) => {
    const a = adminWithPerm(req, p);
    return a && inScope(a, ownerId);
  });

  /// يقدّم الصور والفيديو مع دعم Range لتشغيل الفيديو بسلاسة.
  async function serveMedia(req, res, next) {
    try {
      const img = await storage.getImage(String(req.params.id || ''));
      if (!img) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
      if (String(img.owner || '').startsWith('kyc:')) {
        const ownerId = String(img.owner).slice(4);
        const viewer = optionalUser(req);
        if (!(viewer && viewer.userId === ownerId) && !['kyc.documents', 'partners.documents'].some((p) => {
          const a = adminWithPerm(req, p);
          return a && inScope(a, ownerId);
        }) && !(seesReceipt(req, ownerId))) {
          return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
        }
        res.set('Cache-Control', 'private, no-store');
      }
      if (String(img.owner || '').startsWith('cv:')) {
        if (!canSeeCv(req, String(req.params.id), String(img.owner).slice(3))) {
          return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
        }
        res.set('Cache-Control', 'private, no-store');
      }
      if (img.remote) {
        const os = storage.objectStore();
        if (!os) return res.status(503).json({ error: 'Cloud storage is not configured.', code: 'STORAGE_UNAVAILABLE' });
        // الاستدعاء المباشر: التطبيق يُحوَّل لرابط موقّع مؤقت فيحمّل الصورة أو الفيديو من التخزين
        // السحابي مباشرة (أسرع، ويدعم المقاطع للفيديو). ?proxy=1 يعيد البث عبر السيرفر لمن لا يتبع التحويل.
        // ولوحة الإدارة في المتصفح تقرأ الصورة من الخادم نفسه لأن المتصفح يمنع قراءتها من نطاق آخر.
        // الملفات الخاصة (الهوية والمستندات) والطلبات التي تحمل مفتاح دخول تُبث عبر السيرفر دائماً،
        // حتى لا يُرسل مفتاح الدخول للتخزين السحابي ولا يُكشف رابط ملف خاص.
        const isPrivate = /^(kyc|cv):/.test(String(img.owner || ''));
        if (typeof os.presign === 'function' && req.query.proxy !== '1' && req.headers['sec-fetch-site'] !== 'same-origin' && !isPrivate && !req.headers.authorization) {
          try {
            const url = await os.presign(img.key, {
              expiresIn: 6 * 3600,
              mime: img.mime,
              cacheControl: 'public, max-age=31536000, immutable',
            });
            res.set('Cache-Control', 'public, max-age=3600');
            res.set('Cross-Origin-Resource-Policy', 'cross-origin');
            return res.redirect(302, url);
          } catch (e) {
            console.warn('presign failed, streaming instead:', e && (e.name || e.message));
          }
        }
        // البث عبر السيرفر مع دعم المقاطع (Range) للفيديو والصوت.
        const obj = await os.get(img.key, req.headers.range ? String(req.headers.range) : undefined);
        if (!obj) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
        res.set('Content-Type', img.mime);
        if (!res.get('Cache-Control')) res.set('Cache-Control', 'public, max-age=31536000, immutable');
        res.set('Cross-Origin-Resource-Policy', 'cross-origin');
        res.set('Accept-Ranges', 'bytes');
        if (obj.contentLength != null) res.set('Content-Length', String(obj.contentLength));
        if (obj.contentRange) {
          res.status(206);
          res.set('Content-Range', obj.contentRange);
        }
        if (Buffer.isBuffer(obj.body)) return res.end(obj.body);
        obj.body.on('error', next);
        return obj.body.pipe(res);
      }
      const data = Buffer.isBuffer(img.data) ? img.data : Buffer.from(img.data);
      res.set('Content-Type', img.mime);
      if (!res.get('Cache-Control')) res.set('Cache-Control', 'public, max-age=31536000, immutable');
      res.set('Cross-Origin-Resource-Policy', 'cross-origin');
      res.set('Accept-Ranges', 'bytes');
      const range = /^bytes=(\d*)-(\d*)$/.exec(String(req.headers.range || ''));
      if (range && (range[1] || range[2])) {
        let start = range[1] ? parseInt(range[1], 10) : data.length - parseInt(range[2], 10);
        let end = range[1] && range[2] ? parseInt(range[2], 10) : data.length - 1;
        start = Math.max(0, start);
        end = Math.min(end, data.length - 1);
        if (start > end || start >= data.length) {
          res.set('Content-Range', `bytes */${data.length}`);
          return res.status(416).end();
        }
        res.status(206);
        res.set('Content-Range', `bytes ${start}-${end}/${data.length}`);
        return res.send(data.subarray(start, end + 1));
      }
      res.send(data);
    } catch (err) {
      next(err);
    }
  }

  app.get('/api/images/:id', serveMedia);
  app.get('/api/media/:id', serveMedia);

  return { profileView, miniView };
}

module.exports = { registerSocialRoutes };
