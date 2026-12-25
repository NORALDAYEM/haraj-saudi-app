'use strict';
// التعليقات على الإعلانات مثل منشورات فيسبوك: تعليق وردود (مع الإشارة لمن تردّ عليه)،
// تفاعلات بالوجوه التعبيرية، تعديل، تثبيت من صاحب الإعلان، ترتيب «الأهم/الأحدث»،
// وإخفاء الهوية اختيارياً، وصاحب الإعلان يتحكم بمن يعلّق.
const { settingsOf } = require('./country_env');
const { own } = require('./safe');
const crypto = require('crypto');
const { isBlocked, hiddenFor } = require('./blocks');
const { str } = require('./admin');
const { REACTIONS, reactionSummary, setReaction } = require('./reactions');

const MODES = ['all', 'verified', 'followers', 'off'];
const MODE_LABELS = {
  all: 'الجميع',
  verified: 'الحسابات الموثقة فقط',
  followers: 'متابعيني فقط',
  off: 'التعليقات مغلقة',
};

function registerCommentRoutes(app, deps) {
  const { store, saveStore, requireAppKey, adminApi, isVerified, badges, control } = deps;
  const { requireUser, optionalUser, notify, requirePerm, audit, hasPerm, forbidden, scopeOf } = adminApi;
  store.comments = store.comments && typeof store.comments === 'object' ? store.comments : {};

  const rid = () => 'K' + crypto.randomBytes(8).toString('hex');
  const iso = () => new Date().toISOString();
  const all = () => Object.values(store.comments || {});
  const follows = (a, b) => Array.isArray((store.follows || {})[a]) && store.follows[a].includes(b);
  // الإعلان المحذوف لا يظهر، والمخفي من الإدارة يراه صاحبه فقط (مثل صفحة الإعلان).
  const listingOf = (id, viewerId) => {
    const l = own(store.listings, id);
    if (!l || l.status === 'deleted') return null;
    if (l.status === 'hidden' && l.userId !== viewerId) return null;
    // الحظر: إعلانات الطرف المحظور لا تظهر للطرفين.
    if (viewerId && isBlocked(store, viewerId, l.userId)) return null;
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
    const r = reactionSummary(c, viewerId);
    const replyTo = c.replyTo
      ? { commentId: c.replyTo.commentId, name: c.replyTo.name, userId: c.replyTo.userId || null }
      : null;
    return {
      id: c.id,
      listingId: c.listingId,
      parentId: c.parentId || null,
      text: c.hidden && !forAdmin ? 'تم إخفاء هذا التعليق من الإدارة' : c.text,
      hidden: Boolean(c.hidden),
      createdAt: c.createdAt,
      editedAt: c.editedAt || null,
      likes: r.total,
      likedByMe: Boolean(r.mine),
      reactions: { counts: r.counts, total: r.total, top: r.top },
      myReaction: r.mine,
      pinned: Boolean(l && l.pinnedCommentId === c.id),
      replyTo,
      isMine: Boolean(viewerId && c.userId === viewerId),
      canEdit: Boolean(viewerId && c.userId === viewerId && !c.hidden && control.get('act.editComment') !== 'off'),
      canPin: Boolean(viewerId && l && l.userId === viewerId && !c.parentId && !c.hidden),
      // صاحب الإعلان يُميَّز بعلامة «البائع» ما لم يعلّق بهوية مخفية.
      bySeller: Boolean(l && c.userId === l.userId && !c.anonymous),
      canDelete: Boolean(viewerId && control.get('act.deleteComment') !== 'off' && (c.userId === viewerId || (l && l.userId === viewerId))),
      author: authorView(c, viewerId, forAdmin),
      ...(forAdmin ? { listingTitle: l ? l.title : '', realUserId: c.userId } : {}),
      replies,
    };
  }

  /** شجرة التعليقات: المثبّت أولاً، ثم «الأهم» (تفاعلات وردود) أو «الأحدث». الردود بترتيبها الزمني. */
  function threadFor(l, viewerId, sort = 'top') {
    const hidden = hiddenFor(store, viewerId);
    const list = all()
      .filter((c) => c.listingId === l.id && !c.deleted && !hidden.has(c.userId))
      .sort((a, b) => String(a.createdAt).localeCompare(String(b.createdAt)));
    const tops = list.filter((c) => !c.parentId);
    const repliesOf = (id) => list.filter((r) => r.parentId === id);
    const score = (c) => reactionSummary(c).total * 2 + repliesOf(c.id).length * 3;
    tops.sort((a, b) => {
      const pin = Number(b.id === l.pinnedCommentId) - Number(a.id === l.pinnedCommentId);
      if (pin) return pin;
      if (sort === 'top') {
        const d = score(b) - score(a);
        if (d) return d;
      }
      return String(b.createdAt).localeCompare(String(a.createdAt));
    });
    return tops.map((c) => view(c, l, viewerId, { replies: repliesOf(c.id).map((r) => view(r, l, viewerId)) }));
  }

  /** عدد التعليقات وإعداداتها لعرضها مع الإعلان (يُحفظ العدد على الإعلان لسرعة القوائم). */
  function summaryFor(listingId) {
    const l = own(store.listings, listingId);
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
    const sort = req.query.sort === 'new' ? 'new' : 'top';
    res.json({
      ok: true,
      sort,
      reactionTypes: REACTIONS,
      mode: modeOf(l),
      modeLabel: MODE_LABELS[modeOf(l)],
      isOwner: viewerId === l.userId,
      canComment: !deny,
      denyReason: deny,
      comments: threadFor(l, viewerId, sort),
      ...summaryFor(l.id),
    });
  });

  app.post('/api/listings/:id/comments', requireAppKey, requireUser, (req, res) => {
    if (settingsOf(store, 'appConfig').enableComments === false) return res.status(403).json({ error: 'التعليقات متوقفة حالياً.', code: 'FEATURE_DISABLED' });

    const me = req.user.userId;
    const l = listingOf(str(req.params.id, 64), me);
    if (!l) return res.status(404).json({ error: 'Listing not found.', code: 'NOT_FOUND' });
    const deny = denyReason(l, me);
    if (deny) return res.status(403).json({ error: 'You cannot comment here.', code: deny });
    const text = str(req.body && req.body.text, control.get('comments.textMax')).trim();
    if (text.length < 1) return res.status(400).json({ error: 'Write a comment.', code: 'INVALID_INPUT' });
    const recent = all().filter((c) => c.userId === me && Date.now() - Date.parse(c.createdAt) < 60000).length;
    if (recent >= control.get('comments.perMinute')) return res.status(429).json({ error: 'Slow down.', code: 'RATE_LIMITED' });
    let parent = null;
    const parentId = str(req.body && req.body.parentId, 40);
    if (parentId) {
      parent = own(store.comments, parentId);
      if (!parent || parent.listingId !== l.id || parent.deleted) {
        return res.status(404).json({ error: 'Comment not found.', code: 'NOT_FOUND' });
      }
    }
    // مثل فيسبوك: الرد على رد يُضاف تحت التعليق الأصلي مع الإشارة لصاحب الرد.
    let replyTo = null;
    if (parent && parent.parentId) {
      replyTo = {
        commentId: parent.id,
        userId: parent.anonymous ? null : parent.userId,
        name: parent.anonymous ? 'مستخدم مجهول' : ((store.users || {})[parent.userId] || {}).name || 'مستخدم',
        notifyId: parent.userId,
      };
      parent = store.comments[parent.parentId] || parent;
    }
    const c = {
      id: rid(),
      listingId: l.id,
      userId: me,
      parentId: parent ? parent.id : null,
      text,
      anonymous: req.body && req.body.anonymous === true,
      likes: [],
      reactions: {},
      createdAt: iso(),
    };
    if (replyTo) c.replyTo = { commentId: replyTo.commentId, userId: replyTo.userId, name: replyTo.name };
    store.comments[c.id] = c;
    const who = c.anonymous ? 'مستخدم مجهول' : req.user.name || 'مستخدم';
    if (l.userId !== me) {
      notify({ title: `تعليق جديد على «${l.title}»`, body: `${who}: ${text.slice(0, 100)}`, audience: l.userId, kind: 'comment', ref: l.id });
    }
    const notified = new Set([me, l.userId]);
    for (const uid of [parent && parent.userId, replyTo && replyTo.notifyId]) {
      if (uid && !notified.has(uid)) {
        notified.add(uid);
        notify({ title: 'رد على تعليقك', body: `${who}: ${text.slice(0, 100)}`, audience: uid, kind: 'comment', ref: l.id });
      }
    }
    saveStore(store);
    res.status(201).json({ ok: true, comment: view(c, l, me), ...summaryFor(l.id) });
  });

  function reactableComment(req, res) {
    const c = own(store.comments, str(req.params.id, 40));
    const me = req.user.userId;
    if (!c || c.deleted || c.hidden || !listingOf(c.listingId, me)) {
      res.status(404).json({ error: 'Comment not found.', code: 'NOT_FOUND' });
      return null;
    }
    return c;
  }

  // تفاعل بوجه تعبيري على تعليق؛ نفس النوع مرة ثانية يلغيه.
  app.post('/api/comments/:id/react', requireAppKey, requireUser, (req, res) => {
    if (settingsOf(store, 'appConfig').enableReactions === false) return res.status(403).json({ error: 'التفاعلات متوقفة حالياً.', code: 'FEATURE_DISABLED' });

    const c = reactableComment(req, res);
    if (!c) return;
    const type = req.body && req.body.type ? String(req.body.type) : null;
    if (type && !REACTIONS.includes(type)) return res.status(400).json({ error: 'Invalid reaction.', code: 'INVALID_INPUT' });
    setReaction(c, req.user.userId, type);
    saveStore(store);
    const r = reactionSummary(c, req.user.userId);
    res.json({ ok: true, reactions: { counts: r.counts, total: r.total, top: r.top }, myReaction: r.mine, likes: r.total, likedByMe: Boolean(r.mine) });
  });

  // توافق مع النسخ القديمة: زر الإعجاب يبدّل «like».
  app.post('/api/comments/:id/like', requireAppKey, requireUser, (req, res) => {
    const c = reactableComment(req, res);
    if (!c) return;
    const had = reactionSummary(c, req.user.userId).mine;
    setReaction(c, req.user.userId, had ? null : 'like');
    saveStore(store);
    const r = reactionSummary(c, req.user.userId);
    res.json({ ok: true, likes: r.total, likedByMe: Boolean(r.mine), myReaction: r.mine });
  });

  // تعديل التعليق من صاحبه.
  app.patch('/api/comments/:id', requireAppKey, requireUser, (req, res) => {
    const c = own(store.comments, str(req.params.id, 40));
    const me = req.user.userId;
    if (!c || c.deleted || !listingOf(c.listingId, me)) return res.status(404).json({ error: 'Comment not found.', code: 'NOT_FOUND' });
    if (c.userId !== me || c.hidden) return res.status(403).json({ error: 'Not allowed.', code: 'FORBIDDEN' });
    const text = str(req.body && req.body.text, control.get('comments.textMax')).trim();
    if (!text) return res.status(400).json({ error: 'Write a comment.', code: 'INVALID_INPUT' });
    if (text !== c.text) {
      c.text = text;
      c.editedAt = iso();
      saveStore(store);
    }
    res.json({ ok: true, comment: view(c, store.listings[c.listingId], me) });
  });

  // صاحب الإعلان يثبّت تعليقاً أعلى القائمة (واحد فقط).
  app.post('/api/comments/:id/pin', requireAppKey, requireUser, (req, res) => {
    const c = own(store.comments, str(req.params.id, 40));
    const me = req.user.userId;
    const l = c && listingOf(c.listingId, me);
    if (!c || c.deleted || !l) return res.status(404).json({ error: 'Comment not found.', code: 'NOT_FOUND' });
    if (l.userId !== me) return res.status(403).json({ error: 'Not your listing.', code: 'FORBIDDEN' });
    if (c.parentId || c.hidden) return res.status(400).json({ error: 'Only visible top comments can be pinned.', code: 'INVALID_INPUT' });
    const pin = !(req.body && req.body.pinned === false);
    l.pinnedCommentId = pin ? c.id : l.pinnedCommentId === c.id ? null : l.pinnedCommentId;
    saveStore(store);
    res.json({ ok: true, pinnedCommentId: l.pinnedCommentId || null });
  });

  // تفاعل بوجه تعبيري على الإعلان نفسه (مثل منشور فيسبوك).
  app.post('/api/listings/:id/react', requireAppKey, requireUser, (req, res) => {
    if (settingsOf(store, 'appConfig').enableReactions === false) return res.status(403).json({ error: 'التفاعلات متوقفة حالياً.', code: 'FEATURE_DISABLED' });

    const me = req.user.userId;
    const l = listingOf(str(req.params.id, 64), me);
    if (!l) return res.status(404).json({ error: 'Listing not found.', code: 'NOT_FOUND' });
    const type = req.body && req.body.type ? String(req.body.type) : null;
    if (type && !REACTIONS.includes(type)) return res.status(400).json({ error: 'Invalid reaction.', code: 'INVALID_INPUT' });
    const { prev, next } = setReaction(l, me, type);
    // إشعار واحد لكل متفاعل حتى لا يتكرر مع الإلغاء وإعادة التفاعل.
    l.notifiedReactors = Array.isArray(l.notifiedReactors) ? l.notifiedReactors : [];
    if (!prev && next && l.userId !== me && !l.notifiedReactors.includes(me)) {
      l.notifiedReactors = [...l.notifiedReactors, me].slice(-500);
      const who = (store.users[me] || {}).name || 'مستخدم';
      notify({ title: 'تفاعل جديد على إعلانك', body: `${who} تفاعل مع «${l.title}»`, audience: l.userId, kind: 'reaction', ref: l.id });
    }
    saveStore(store);
    const r = reactionSummary(l, me);
    res.json({ ok: true, reactions: { counts: r.counts, total: r.total, top: r.top }, myReaction: r.mine });
  });

  app.delete('/api/comments/:id', requireAppKey, requireUser, (req, res) => {
    const c = own(store.comments, str(req.params.id, 40));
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
    if (l && l.pinnedCommentId === c.id) l.pinnedCommentId = null;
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
  app.get('/api/admin/comments', requirePerm('comments.moderate', 'comments.restore', 'comments.delete'), (req, res) => {
    const filter = str(req.query.filter, 16);
    const q = str(req.query.q, 80).toLowerCase();
    const mine = scopeOf(req.admin);
    const adCountry = (c) => {
      const l = own(store.listings, c.listingId) || {};
      return String(l.country || (own(store.users, l.userId) || {}).country || 'SA').toUpperCase();
    };
    let list = all().filter((c) => !c.deleted && (!mine || mine.has(adCountry(c))));
    if (filter === 'hidden') list = list.filter((c) => c.hidden);
    if (filter === 'anonymous') list = list.filter((c) => c.anonymous);
    if (q) list = list.filter((c) => String(c.text).toLowerCase().includes(q));
    list.sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)));
    res.json({
      ok: true,
      comments: list.slice(0, 300).map((c) => view(c, (store.listings || {})[c.listingId], null, { forAdmin: true })),
    });
  });

  app.patch('/api/admin/comments/:id', requirePerm('comments.moderate', 'comments.restore', 'comments.delete'), (req, res) => {
    const c = own(store.comments, str(req.params.id, 40));
    if (!c || c.deleted) return res.status(404).json({ error: 'Comment not found.', code: 'NOT_FOUND' });
    const b = req.body || {};
    if (b.delete === true && !hasPerm(req.admin, 'comments.delete')) return forbidden(res, 'لا تملك صلاحية حذف التعليقات.');
    if (b.delete !== true && typeof b.hidden === 'boolean' && !hasPerm(req.admin, b.hidden ? 'comments.moderate' : 'comments.restore')) return forbidden(res, b.hidden ? 'لا تملك صلاحية إخفاء التعليقات.' : 'لا تملك صلاحية إظهار التعليقات المخفية.');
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
