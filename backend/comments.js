'use strict';
// التعليقات على الإعلانات: تعليق وردود وإعجاب، مع إخفاء الهوية اختيارياً،
// وصاحب الإعلان يتحكم بمن يعلّق (الكل، الموثقون، المتابعون، أو إغلاق التعليقات).
const crypto = require('crypto');
const { str } = require('./admin');

const MODES = ['all', 'verified', 'followers', 'off'];
const MODE_LABELS = {
  all: 'الجميع',
  verified: 'الحسابات الموثقة فقط',
  followers: 'متابعيني فقط',
  off: 'التعليقات مغلقة',
};
const MAX_PER_MINUTE = 6;

function registerCommentRoutes(app, deps) {
  const { store, saveStore, requireAppKey, adminApi, isVerified, badges } = deps;
  const { requireUser, optionalUser, notify, requirePerm, audit } = adminApi;
  store.comments = store.comments && typeof store.comments === 'object' ? store.comments : {};

  const rid = () => 'K' + crypto.randomBytes(8).toString('hex');
  const iso = () => new Date().toISOString();
  const all = () => Object.values(store.comments || {});
  const follows = (a, b) => Array.isArray((store.follows || {})[a]) && store.follows[a].includes(b);
  // الإعلان المحذوف لا يظهر، والمخفي من الإدارة يراه صاحبه فقط (مثل صفحة الإعلان).
  const listingOf = (id, viewerId) => {
    const l = (store.listings || {})[id];
    if (!l || l.status === 'deleted') return null;
    if (l.status === 'hidden' && l.userId !== viewerId) return null;
    return l;
  };
  const modeOf = (l) => (MODES.includes(l.commentsMode) ? l.commentsMode : 'all');

  /** هل يستطيع هذا المستخدم التعليق على الإعلان؟ يعيد null أو سبب الرفض. */
  function denyReason(l, userId) {
    if (l.userId === userId) return null; // صاحب الإعلان يرد دائماً
    const mode = modeOf(l);
    if (mode === 'off') return 'COMMENTS_CLOSED';
    if (mode === 'verified' && !isVerified(userId)) return 'VERIFIED_ONLY';
    if (mode === 'followers' && !follows(userId, l.userId)) return 'FOLLOWERS_ONLY';
    return null;
  }

  function authorView(c, viewerId, forAdmin) {
    const u = (store.users || {})[c.userId] || {};
    if (c.anonymous && !forAdmin && c.userId !== viewerId) {
      return { anonymous: true, name: 'مستخدم مجهول', avatarUrl: '', verified: false, id: null };
    }
    const t = badges ? badges.profileTier(c.userId) : {};
    return {
      anonymous: Boolean(c.anonymous),
      id: c.userId,
      name: u.name || 'مستخدم حراج',
      avatarUrl: u.avatarUrl || '',
      verified: isVerified(c.userId),
      tier: t.tier || 0,
      staff: Boolean(t.staff),
    };
  }

  function view(c, l, viewerId, { forAdmin = false, replies = [] } = {}) {
    const likes = Array.isArray(c.likes) ? c.likes : [];
    return {
      id: c.id,
      listingId: c.listingId,
      parentId: c.parentId || null,
      text: c.hidden && !forAdmin ? 'تم إخفاء هذا التعليق من الإدارة' : c.text,
      hidden: Boolean(c.hidden),
      createdAt: c.createdAt,
      likes: likes.length,
      likedByMe: Boolean(viewerId && likes.includes(viewerId)),
      isMine: Boolean(viewerId && c.userId === viewerId),
      // صاحب الإعلان يُميَّز بعلامة «البائع» ما لم يعلّق بهوية مخفية.
      bySeller: Boolean(l && c.userId === l.userId && !c.anonymous),
      canDelete: Boolean(viewerId && (c.userId === viewerId || (l && l.userId === viewerId))),
      author: authorView(c, viewerId, forAdmin),
      ...(forAdmin ? { listingTitle: l ? l.title : '', realUserId: c.userId } : {}),
      replies,
    };
  }

  function threadFor(l, viewerId) {
    const list = all()
      .filter((c) => c.listingId === l.id && !c.deleted)
      .sort((a, b) => String(a.createdAt).localeCompare(String(b.createdAt)));
    const tops = list.filter((c) => !c.parentId);
    return tops
      .map((c) =>
        view(c, l, viewerId, {
          replies: list.filter((r) => r.parentId === c.id).map((r) => view(r, l, viewerId)),
        }),
      )
      .reverse(); // الأحدث أولاً
  }

  /** عدد التعليقات وإعداداتها لعرضها مع الإعلان (يُحفظ العدد على الإعلان لسرعة القوائم). */
  function summaryFor(listingId) {
    const l = (store.listings || {})[listingId];
    const count = all().filter((c) => c.listingId === listingId && !c.deleted && !c.hidden).length;
    if (l) l.commentsCount = count;
    return { commentsCount: count, commentsMode: l ? modeOf(l) : 'all' };
  }

  app.get('/api/listings/:id/comments', requireAppKey, (req, res) => {
    const viewer = optionalUser(req);
    const viewerId = viewer ? viewer.userId : null;
    const l = listingOf(str(req.params.id, 64), viewerId);
    if (!l) return res.status(404).json({ error: 'Listing not found.', code: 'NOT_FOUND' });
    const deny = viewerId ? denyReason(l, viewerId) : 'LOGIN_REQUIRED';
    res.json({
      ok: true,
      mode: modeOf(l),
      modeLabel: MODE_LABELS[modeOf(l)],
      isOwner: viewerId === l.userId,
      canComment: !deny,
      denyReason: deny,
      comments: threadFor(l, viewerId),
      ...summaryFor(l.id),
    });
  });

  app.post('/api/listings/:id/comments', requireAppKey, requireUser, (req, res) => {
    const me = req.user.userId;
    const l = listingOf(str(req.params.id, 64), me);
    if (!l) return res.status(404).json({ error: 'Listing not found.', code: 'NOT_FOUND' });
    const deny = denyReason(l, me);
    if (deny) return res.status(403).json({ error: 'You cannot comment here.', code: deny });
    const text = str(req.body && req.body.text, 1000).trim();
    if (text.length < 1) return res.status(400).json({ error: 'Write a comment.', code: 'INVALID_INPUT' });
    const recent = all().filter((c) => c.userId === me && Date.now() - Date.parse(c.createdAt) < 60000).length;
    if (recent >= MAX_PER_MINUTE) return res.status(429).json({ error: 'Slow down.', code: 'RATE_LIMITED' });
    let parent = null;
    const parentId = str(req.body && req.body.parentId, 40);
    if (parentId) {
      parent = store.comments[parentId];
      if (!parent || parent.listingId !== l.id || parent.deleted) {
        return res.status(404).json({ error: 'Comment not found.', code: 'NOT_FOUND' });
      }
      // الردود على مستوى واحد: الرد على رد يُضاف تحت التعليق الأصلي.
      if (parent.parentId) parent = store.comments[parent.parentId] || parent;
    }
    const c = {
      id: rid(),
      listingId: l.id,
      userId: me,
      parentId: parent ? parent.id : null,
      text,
      anonymous: req.body && req.body.anonymous === true,
      likes: [],
      createdAt: iso(),
    };
    store.comments[c.id] = c;
    const who = c.anonymous ? 'مستخدم مجهول' : req.user.name || 'مستخدم';
    if (l.userId !== me) {
      notify({ title: `تعليق جديد على «${l.title}»`, body: `${who}: ${text.slice(0, 100)}`, audience: l.userId, kind: 'comment', ref: l.id });
    }
    if (parent && parent.userId !== me && parent.userId !== l.userId) {
      notify({ title: 'رد على تعليقك', body: `${who}: ${text.slice(0, 100)}`, audience: parent.userId, kind: 'comment', ref: l.id });
    }
    saveStore(store);
    res.status(201).json({ ok: true, comment: view(c, l, me), ...summaryFor(l.id) });
  });

  app.post('/api/comments/:id/like', requireAppKey, requireUser, (req, res) => {
    const c = store.comments[str(req.params.id, 40)];
    const me = req.user.userId;
    if (!c || c.deleted || c.hidden || !listingOf(c.listingId, me)) {
      return res.status(404).json({ error: 'Comment not found.', code: 'NOT_FOUND' });
    }
    c.likes = Array.isArray(c.likes) ? c.likes : [];
    const i = c.likes.indexOf(me);
    if (i >= 0) c.likes.splice(i, 1);
    else c.likes.push(me);
    saveStore(store);
    res.json({ ok: true, likes: c.likes.length, likedByMe: i < 0 });
  });

  app.delete('/api/comments/:id', requireAppKey, requireUser, (req, res) => {
    const c = store.comments[str(req.params.id, 40)];
    if (!c || c.deleted) return res.status(404).json({ error: 'Comment not found.', code: 'NOT_FOUND' });
    const l = (store.listings || {})[c.listingId];
    const me = req.user.userId;
    if (c.userId !== me && !(l && l.userId === me)) {
      return res.status(403).json({ error: 'Not allowed.', code: 'FORBIDDEN' });
    }
    c.deleted = true;
    c.deletedBy = me;
    // حذف تعليق يحذف ردوده.
    for (const r of all()) if (r.parentId === c.id) r.deleted = true;
    saveStore(store);
    res.json({ ok: true, ...summaryFor(c.listingId) });
  });

  // صاحب الإعلان يحدد من يعلّق: الجميع، الموثقون، المتابعون، أو إغلاق التعليقات.
  app.patch('/api/listings/:id/comments-settings', requireAppKey, requireUser, (req, res) => {
    const l = listingOf(str(req.params.id, 64), req.user.userId);
    if (!l) return res.status(404).json({ error: 'Listing not found.', code: 'NOT_FOUND' });
    if (l.userId !== req.user.userId) return res.status(403).json({ error: 'Not your listing.', code: 'FORBIDDEN' });
    const mode = req.body && req.body.mode;
    if (!MODES.includes(mode)) return res.status(400).json({ error: 'Invalid mode.', code: 'INVALID_INPUT' });
    l.commentsMode = mode;
    saveStore(store);
    res.json({ ok: true, mode, modeLabel: MODE_LABELS[mode] });
  });

  // ── الإدارة: مراجعة التعليقات (الهوية الحقيقية تظهر للمشرفين فقط) ──
  app.get('/api/admin/comments', requirePerm('comments.moderate'), (req, res) => {
    const filter = str(req.query.filter, 16);
    const q = str(req.query.q, 80).toLowerCase();
    let list = all().filter((c) => !c.deleted);
    if (filter === 'hidden') list = list.filter((c) => c.hidden);
    if (filter === 'anonymous') list = list.filter((c) => c.anonymous);
    if (q) list = list.filter((c) => String(c.text).toLowerCase().includes(q));
    list.sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)));
    res.json({
      ok: true,
      comments: list.slice(0, 300).map((c) => view(c, (store.listings || {})[c.listingId], null, { forAdmin: true })),
    });
  });

  app.patch('/api/admin/comments/:id', requirePerm('comments.moderate'), (req, res) => {
    const c = store.comments[str(req.params.id, 40)];
    if (!c || c.deleted) return res.status(404).json({ error: 'Comment not found.', code: 'NOT_FOUND' });
    const b = req.body || {};
    if (b.delete === true) {
      c.deleted = true;
      c.deletedBy = req.admin.username;
      for (const r of all()) if (r.parentId === c.id) r.deleted = true;
    } else if (typeof b.hidden === 'boolean') {
      c.hidden = b.hidden;
      if (b.hidden) {
        notify({ title: 'تم إخفاء تعليقك', body: 'خالف التعليق شروط الاستخدام.', audience: c.userId, kind: 'comment', ref: c.listingId });
      }
    } else {
      return res.status(400).json({ error: 'Nothing to change.', code: 'INVALID_INPUT' });
    }
    summaryFor(c.listingId);
    audit(req, b.delete === true ? 'comment.delete' : b.hidden ? 'comment.hide' : 'comment.show', {
      comment: c.id,
      listing: c.listingId,
      userId: c.userId,
    });
    saveStore(store);
    res.json({ ok: true });
  });

  return { summaryFor };
}

module.exports = { registerCommentRoutes, COMMENT_MODES: MODES, MODE_LABELS };
