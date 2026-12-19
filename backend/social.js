'use strict';

// الملفات الشخصية العامة، المتابعة، ورفع الصور (الصورة الشخصية، الغلاف، صور الإعلانات).

const crypto = require('crypto');
const express = require('express');
const { str, httpsUrl } = require('./admin');

const MAX_IMAGE_BYTES = 1.5 * 1024 * 1024;
const MAX_UPLOADS_PER_DAY = 80;

function registerSocialRoutes(app, deps) {
  const { store, saveStore, requireAppKey, adminApi, storage, isVerified } = deps;
  const { requireUser, optionalUser, notify } = adminApi;

  store.follows = store.follows && typeof store.follows === 'object' ? store.follows : {};
  const uploadsToday = new Map();

  const followingOf = (uid) => (Array.isArray(store.follows[uid]) ? store.follows[uid] : []);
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

  function profileView(uid, viewerId) {
    const u = store.users[uid];
    if (!u || u.banned) return null;
    return {
      id: uid,
      name: u.name || 'مستخدم حراج',
      avatarUrl: u.avatarUrl || '',
      coverUrl: u.coverUrl || '',
      bio: u.bio || '',
      city: u.city || '',
      verified: isVerified(uid),
      phoneVerified: true,
      joinedAt: u.createdAt || null,
      followers: followersOf(uid).length,
      following: followingOf(uid).length,
      listings: activeListings(uid),
      sold: soldListings(uid),
      isMe: viewerId === uid,
      isFollowing: Boolean(viewerId && followingOf(viewerId).includes(uid)),
    };
  }

  function miniView(uid) {
    const u = store.users[uid];
    if (!u || u.banned) return null;
    return { id: uid, name: u.name || 'مستخدم حراج', avatarUrl: u.avatarUrl || '', verified: isVerified(uid) };
  }

  // ─────────────────────────── الملف الشخصي ───────────────────────────

  app.get('/api/me/profile', requireAppKey, requireUser, (req, res) => {
    res.json({ ok: true, profile: profileView(req.user.userId, req.user.userId) });
  });

  app.patch('/api/me/profile', requireAppKey, requireUser, (req, res) => {
    const u = store.users[req.user.userId];
    const body = req.body || {};
    if (body.name !== undefined) {
      const name = str(body.name, 40);
      if (name.length < 2) return res.status(400).json({ error: 'Name is too short.', code: 'INVALID_INPUT' });
      u.name = name;
    }
    if (body.bio !== undefined) u.bio = str(body.bio, 300);
    if (body.city !== undefined) u.city = str(body.city, 60);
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

  app.get('/api/users/:id', requireAppKey, (req, res) => {
    const viewer = optionalUser(req);
    const p = profileView(str(req.params.id, 64), viewer ? viewer.userId : null);
    if (!p) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    res.json({ ok: true, profile: p });
  });

  app.get('/api/users/:id/followers', requireAppKey, (req, res) => {
    const uid = str(req.params.id, 64);
    if (!store.users[uid]) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    res.json({ ok: true, users: followersOf(uid).map(miniView).filter(Boolean).slice(0, 500) });
  });

  app.get('/api/users/:id/following', requireAppKey, (req, res) => {
    const uid = str(req.params.id, 64);
    if (!store.users[uid]) return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    res.json({ ok: true, users: followingOf(uid).map(miniView).filter(Boolean).slice(0, 500) });
  });

  // ─────────────────────────── المتابعة ───────────────────────────

  app.post('/api/users/:id/follow', requireAppKey, requireUser, (req, res) => {
    const me = req.user.userId;
    const target = str(req.params.id, 64);
    if (target === me) return res.status(400).json({ error: 'Cannot follow yourself.', code: 'INVALID_INPUT' });
    if (!store.users[target] || store.users[target].banned) {
      return res.status(404).json({ error: 'User not found.', code: 'NOT_FOUND' });
    }
    const list = followingOf(me);
    if (!list.includes(target)) {
      if (list.length >= 2000) return res.status(429).json({ error: 'Following limit reached.', code: 'LIMIT' });
      store.follows[me] = [...list, target];
      const meName = (store.users[me] && store.users[me].name) || 'مستخدم';
      notify({ title: 'متابع جديد', body: `${meName} بدأ متابعتك`, audience: target, kind: 'follow', ref: me });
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
        if (count >= MAX_UPLOADS_PER_DAY) {
          return res.status(429).json({ error: 'Daily upload limit reached.', code: 'LIMIT' });
        }
        uploadsToday.set(key, count + 1);
        if (uploadsToday.size > 5000) uploadsToday.clear();
        const id = crypto.randomBytes(16).toString('hex');
        await storage.putImage(id, me, mime, buf);
        const url = `https://${req.get('host')}/api/images/${id}`;
        res.status(201).json({ ok: true, id, url, mime, bytes: buf.length });
      } catch (err) {
        next(err);
      }
    },
  );

  app.get('/api/images/:id', async (req, res, next) => {
    try {
      const img = await storage.getImage(String(req.params.id || ''));
      if (!img) return res.status(404).json({ error: 'Image not found.', code: 'NOT_FOUND' });
      res.set('Content-Type', img.mime);
      res.set('Cache-Control', 'public, max-age=31536000, immutable');
      res.set('Cross-Origin-Resource-Policy', 'cross-origin');
      res.send(img.data);
    } catch (err) {
      next(err);
    }
  });

  return { profileView, miniView };
}

module.exports = { registerSocialRoutes };
