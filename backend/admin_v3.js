'use strict';
// تطوير الإدارة (الإصدار 3): المخازن، الإشعارات المنبثقة، الخلفيات الحية (موسيقى/فيديو/تأثيرات)،
// أذونات الجهاز، هوية التطبيق (الاسم والأيقونة)، تعديل بيانات المستخدمين، وبناء إصدار جديد من GitHub.

const { registerAppIcons } = require('./app_icons');
const { TILE_SCREENS } = require('./control_content');
const { registerSigningRoutes } = require('./signing');
const { own } = require('./safe');
const { createPrivacy } = require('./privacy');
const crypto = require('crypto');
const express = require('express');
const { str, events } = require('./admin');
const { pageOf, countryNow } = require('./country_env');
const { scopeOf, popupCountry } = require('./admin_scope');

const MEDIA = /^https:\/\/[^/\s]+\/api\/media\/([a-f0-9]{32})$/;
const HEX = /^#[0-9a-fA-F]{6}$/;
const iso = () => new Date().toISOString();
const clamp = (v, min, max, def) => {
  const n = Number(v);
  return Number.isFinite(n) ? Math.min(max, Math.max(min, n)) : def;
};
const color = (v, def = '') => (HEX.test(String(v || '')) ? String(v).toUpperCase() : def);
const media = (v) => {
  const s = String(v || '').trim();
  return MEDIA.test(s) ? s : '';
};
const pick = (v, list, def) => (list.includes(v) ? v : def);
const isoOrEmpty = (v) => {
  const t = Date.parse(String(v || ''));
  return Number.isFinite(t) ? new Date(t).toISOString() : '';
};

// ─────────────────────────── الأنواع ───────────────────────────
function detectAudioMime(buf) {
  if (!Buffer.isBuffer(buf) || buf.length < 12) return null;
  if (buf.slice(0, 3).toString('ascii') === 'ID3' || (buf[0] === 0xff && (buf[1] & 0xe0) === 0xe0)) return 'audio/mpeg';
  if (buf.slice(0, 4).toString('ascii') === 'OggS') return 'audio/ogg';
  if (buf.slice(0, 4).toString('ascii') === 'RIFF' && buf.slice(8, 12).toString('ascii') === 'WAVE') return 'audio/wav';
  if (buf.slice(4, 8).toString('ascii') === 'ftyp' && /^M4[AB]/.test(buf.slice(8, 12).toString('ascii'))) return 'audio/mp4';
  return null;
}
const kindOf = (mime) => (/^image\//.test(mime) ? 'image' : /^video\//.test(mime) ? 'video' : /^audio\//.test(mime) ? 'audio' : mime === 'application/pdf' ? 'pdf' : 'file');
/** مالك الملف بلغة مفهومة (لقائمة «كل الملفات»). */
function ownerLabel(owner) {
  const o = String(owner || '');
  if (o.startsWith('lib:') || o === 'admin') return { type: 'library', label: 'مكتبة التطبيق' };
  if (o.startsWith('kyc:')) return { type: 'kyc', label: 'توثيق هوية (خاص)' };
  if (o.startsWith('cv:')) return { type: 'cv', label: 'سيرة ذاتية' };
  if (o.startsWith('chat:')) return { type: 'chat', label: 'دردشة' };
  return { type: 'user', label: 'رفع مستخدم' };
}

// ─────────────────────────── القيم الافتراضية ───────────────────────────
const POPUP_LAYOUTS = ['dialog', 'sheet', 'banner', 'fullscreen', 'toast'];
const POPUP_ANIMATIONS = ['fade', 'slide', 'zoom', 'bounce'];
const POPUP_ICONS = ['campaign', 'celebration', 'local_offer', 'info', 'warning', 'new_releases', 'card_giftcard', 'star', 'notifications', 'favorite', 'local_shipping', 'sell', 'gavel', 'work', 'bolt', 'verified', 'emoji_events', 'percent'];
const POPUP_SOUNDS = ['none', 'default', 'haraj', 'chime', 'bell', 'pop', 'ring', 'custom'];
const AUDIENCES = ['all', 'guests', 'users', 'country', 'user', 'moderators'];
const FREQUENCIES = ['once', 'every_open', 'daily'];
const BUTTON_ACTIONS = ['close', 'link', 'screen'];
const SCREENS = Object.keys(TILE_SCREENS);
const EFFECTS = ['snow', 'stars', 'confetti', 'bubbles', 'hearts', 'rain', 'sparkles', 'leaves', 'balloons', 'lanterns', 'fanous', 'crescents', 'petals', 'fireflies', 'sand'];
const PLACES = ['all', 'home', 'login'];
const PERMISSION_IDS = ['location', 'notifications', 'camera', 'photos', 'microphone'];

const DEFAULT_AMBIENCE = {
  music: { enabled: false, url: '', name: '', volume: 0.35, loop: true, screens: ['home'], userCanMute: true, startMuted: false },
  video: { enabled: false, url: '', targets: ['login'], opacity: 1, blur: 0, fit: 'cover', tint: '#000000', tintOpacity: 0.25, muted: true },
  effect: { enabled: false, type: 'snow', density: 40, speed: 1, size: 1, color: '', opacity: 0.8, screens: ['home'], startAt: '', endAt: '' },
};

const PERMISSION_DEFAULTS = {
  location: { title: 'تحديد موقعك', message: 'نستخدم موقعك لعرض الإعلانات القريبة منك وتحديد مكان الاستلام والتوصيل بدقة.', icon: '📍' },
  notifications: { title: 'الإشعارات', message: 'لتصلك الرسائل والعروض وتحديثات طلباتك فور حدوثها.', icon: '🔔' },
  camera: { title: 'الكاميرا', message: 'لتصوير منتجاتك وإضافتها للإعلان مباشرة وتوثيق هويتك.', icon: '📷' },
  photos: { title: 'الصور', message: 'لاختيار صور منتجاتك وصورتك الشخصية من معرض الجهاز.', icon: '🖼️' },
  microphone: { title: 'الميكروفون', message: 'لإرسال الرسائل الصوتية في الدردشة.', icon: '🎙️' },
};
const DEFAULT_APP_PERMISSIONS = {
  enabled: true,
  // custom: شرح من التطبيق ثم رسالة النظام. system: رسالة النظام مباشرة.
  mode: 'custom',
  // كم يوماً ينتظر قبل إعادة طلب إذن اختياري مرفوض (0: لا يعاد).
  repeatDays: 0,
  block: { title: 'لا يمكن المتابعة بدون الأذونات', message: 'فعّل الأذونات التالية لتستخدم التطبيق.', buttonText: 'منح الأذونات', exitText: 'خروج من التطبيق' },
  timing: 'first-launch',
  style: { layout: 'fullscreen', accent: '', imageUrl: '', showSkip: true, stepIndicator: true },
  intro: { title: 'مرحباً بك في حراج', message: 'لنجهّز التطبيق لك. نحتاج بعض الأذونات لتعمل الخدمات بأفضل شكل.' },
  items: PERMISSION_IDS.map((id, i) => ({
    id,
    enabled: ['location', 'notifications'].includes(id),
    when: ['location', 'notifications'].includes(id) ? 'launch' : 'before',
    required: false,
    allowText: 'السماح',
    denyText: 'ليس الآن',
    order: i,
    ...PERMISSION_DEFAULTS[id],
  })),
  deniedMessage: 'يمكنك تفعيل الإذن لاحقاً من إعدادات الجهاز.',
  settingsButtonText: 'فتح الإعدادات',
};

const DEFAULT_BRANDING = { appName: 'حراج السعودية', iconUrl: '', iconBg: '#FFFFFF', adaptive: true, splashColor: '', looks: [], activeLook: 0, trialUserId: '', updatedAt: '' };
// أشكال بديلة (أيقونة واسم) تُدمج في التطبيق وقت البناء، ثم يبدّل بينها دون تحديث. العدد ثابت في app_identity.py وMainActivity.kt.
const LOOK_SLOTS = 6;
/** بصمة محتوى الشكل: التطبيق لا يبدّل إلى شكل تغيّر بعد بناء نسخته. */
const lookRev = (x) => `r${crypto.createHash('sha256').update(JSON.stringify([x.name, x.iconUrl, x.iconBg])).digest('hex').slice(0, 12)}`;
/** ما يظهر على جوال هذا المستخدم: الشكل المختار للجميع، أو لحساب التجربة وحده. */
function launcherFor(b, user) {
  const look = (b.looks || []).find((x) => x.slot === b.activeLook);
  return look && (!b.trialUserId || (user && user.userId === b.trialUserId)) ? { slot: look.slot, rev: lookRev(look) } : { slot: 0, rev: '' };
}

// ─────────────────────────── التحقق ───────────────────────────
function sanitizePopup(b, cur = {}) {
  const style = b.style && typeof b.style === 'object' ? b.style : {};
  const sound = b.sound && typeof b.sound === 'object' ? b.sound : {};
  const aud = b.audience && typeof b.audience === 'object' ? b.audience : {};
  const sch = b.schedule && typeof b.schedule === 'object' ? b.schedule : {};
  const del = b.delivery && typeof b.delivery === 'object' ? b.delivery : {};
  const title = str(b.title, 80);
  const body = String(b.body || '').replace(/\r/g, '').trim().slice(0, 600);
  if (!title && !body && !media(style.imageUrl)) return { error: 'اكتب عنواناً أو نصاً أو أضف صورة.' };
  const buttons = (Array.isArray(b.buttons) ? b.buttons : [])
    .slice(0, 2)
    .map((x) => ({
      text: str(x && x.text, 30),
      action: pick(x && x.action, BUTTON_ACTIONS, 'close'),
      value: str(x && x.value, 300),
    }))
    .filter((x) => x.text);
  for (const btn of buttons) {
    if (btn.action === 'link' && !/^https:\/\/\S+$/.test(btn.value)) return { error: `رابط الزر «${btn.text}» يجب أن يبدأ بـ https://` };
    if (btn.action === 'screen' && !SCREENS.includes(btn.value)) return { error: `اختر شاشة صحيحة للزر «${btn.text}».` };
  }
  const who = pick(aud.who, AUDIENCES, 'all');
  const country = String(aud.country || '').toUpperCase();
  if (who === 'country' && !/^[A-Z]{2}$/.test(country)) return { error: 'اختر الدولة المستهدفة.' };
  if (who === 'user' && !str(aud.userId, 64)) return { error: 'اختر المستخدم المستهدف.' };
  const sndType = pick(sound.type, POPUP_SOUNDS, 'default');
  if (sndType === 'custom' && !media(sound.url)) return { error: 'ارفع ملف النغمة أو اخترها من المخازن.' };
  const startAt = isoOrEmpty(sch.startAt);
  const endAt = isoOrEmpty(sch.endAt);
  if (startAt && endAt && endAt <= startAt) return { error: 'وقت الانتهاء يجب أن يكون بعد وقت البدء.' };
  return {
    value: {
      title,
      body,
      status: pick(b.status, ['draft', 'active', 'paused'], cur.status || 'draft'),
      style: {
        layout: pick(style.layout, POPUP_LAYOUTS, 'dialog'),
        animation: pick(style.animation, POPUP_ANIMATIONS, 'zoom'),
        bg: color(style.bg),
        fg: color(style.fg),
        accent: color(style.accent),
        radius: Math.round(clamp(style.radius, 0, 40, 22)),
        blur: style.blur === true,
        iconType: pick(style.iconType, ['icon', 'emoji', 'image', 'none'], 'icon'),
        icon: pick(style.icon, POPUP_ICONS, 'campaign'),
        emoji: str(style.emoji, 8),
        iconUrl: media(style.iconUrl),
        imageUrl: media(style.imageUrl),
        imageFit: pick(style.imageFit, ['cover', 'contain'], 'cover'),
        dismissible: style.dismissible !== false,
        autoCloseSec: Math.round(clamp(style.autoCloseSec, 0, 60, 0)),
      },
      sound: { type: sndType, url: media(sound.url), volume: clamp(sound.volume, 0, 1, 0.8), vibrate: sound.vibrate === true },
      buttons,
      audience: { who, country: who === 'country' ? country : '', userId: who === 'user' ? str(aud.userId, 64) : '' },
      schedule: {
        startAt,
        endAt,
        frequency: pick(sch.frequency, FREQUENCIES, 'once'),
        delaySec: Math.round(clamp(sch.delaySec, 0, 120, 1)),
        priority: Math.round(clamp(sch.priority, 0, 10, 5)),
      },
      delivery: { inbox: del.inbox === true, tray: del.tray === true },
    },
  };
}

function sanitizeAmbience(b, cur) {
  const m = { ...cur.music, ...(b.music && typeof b.music === 'object' ? b.music : {}) };
  const v = { ...cur.video, ...(b.video && typeof b.video === 'object' ? b.video : {}) };
  const e = { ...cur.effect, ...(b.effect && typeof b.effect === 'object' ? b.effect : {}) };
  const places = (x, def) => {
    const list = (Array.isArray(x) ? x : []).filter((p) => PLACES.includes(p));
    return list.length ? [...new Set(list)] : def;
  };
  const out = {
    music: {
      enabled: m.enabled === true,
      url: media(m.url),
      name: str(m.name, 60),
      volume: clamp(m.volume, 0, 1, 0.35),
      loop: m.loop !== false,
      screens: places(m.screens, ['home']),
      userCanMute: m.userCanMute !== false,
      startMuted: m.startMuted === true,
    },
    video: {
      enabled: v.enabled === true,
      url: media(v.url),
      targets: (Array.isArray(v.targets) ? v.targets : []).filter((t) => ['login', 'home', 'appBackground'].includes(t)),
      opacity: clamp(v.opacity, 0, 1, 1),
      blur: clamp(v.blur, 0, 20, 0),
      fit: pick(v.fit, ['cover', 'contain'], 'cover'),
      tint: color(v.tint, '#000000'),
      tintOpacity: clamp(v.tintOpacity, 0, 0.9, 0.25),
      muted: v.muted !== false,
    },
    effect: {
      enabled: e.enabled === true,
      type: pick(e.type, EFFECTS, 'snow'),
      density: Math.round(clamp(e.density, 5, 150, 40)),
      speed: clamp(e.speed, 0.2, 3, 1),
      size: clamp(e.size, 0.5, 3, 1),
      color: color(e.color),
      opacity: clamp(e.opacity, 0.1, 1, 0.8),
      screens: places(e.screens, ['home']),
      startAt: isoOrEmpty(e.startAt),
      endAt: isoOrEmpty(e.endAt),
    },
  };
  if (out.music.enabled && !out.music.url) return { error: 'اختر ملف الموسيقى من المخازن أولاً.' };
  if (out.video.enabled && !out.video.url) return { error: 'اختر مقطع الفيديو من المخازن أولاً.' };
  if (out.video.enabled && !out.video.targets.length) return { error: 'اختر مكان ظهور الفيديو.' };
  return { value: out };
}

function sanitizeAppPermissions(b, cur) {
  const style = { ...cur.style, ...(b.style && typeof b.style === 'object' ? b.style : {}) };
  const intro = { ...cur.intro, ...(b.intro && typeof b.intro === 'object' ? b.intro : {}) };
  const block = { ...DEFAULT_APP_PERMISSIONS.block, ...(cur.block || {}), ...(b.block && typeof b.block === 'object' ? b.block : {}) };
  const byId = Object.fromEntries((Array.isArray(b.items) ? b.items : cur.items).filter((x) => x && PERMISSION_IDS.includes(x.id)).map((x) => [x.id, x]));
  const items = PERMISSION_IDS.map((id, i) => {
    const c = cur.items.find((x) => x.id === id) || {};
    const x = { ...c, ...(byId[id] || {}) };
    return {
      id,
      enabled: x.enabled === true,
      when: pick(x.when, ['launch', 'before', 'off'], 'before'),
      required: x.required === true,
      title: str(x.title, 60) || PERMISSION_DEFAULTS[id].title,
      message: String(x.message || '').trim().slice(0, 300) || PERMISSION_DEFAULTS[id].message,
      icon: str(x.icon, 8) || PERMISSION_DEFAULTS[id].icon,
      allowText: str(x.allowText, 24) || 'السماح',
      denyText: str(x.denyText, 24) || 'ليس الآن',
      order: Math.round(clamp(x.order, 0, 20, i)),
    };
  }).sort((a, z) => a.order - z.order);
  return {
    value: {
      enabled: b.enabled === undefined ? cur.enabled : b.enabled === true,
      mode: pick(b.mode === undefined ? cur.mode : b.mode, ['custom', 'system'], 'custom'),
      repeatDays: Math.round(clamp(b.repeatDays === undefined ? cur.repeatDays : b.repeatDays, 0, 90, 0)),
      block: Object.fromEntries(Object.entries({ title: 60, message: 300, buttonText: 30, exitText: 30 }).map(([k, max]) => [k, str(block[k], max) || DEFAULT_APP_PERMISSIONS.block[k]])),
      timing: pick(b.timing === undefined ? cur.timing : b.timing, ['first-launch', 'after-login'], 'first-launch'),
      style: {
        layout: pick(style.layout, ['fullscreen', 'sheet', 'dialog'], 'fullscreen'),
        accent: color(style.accent),
        imageUrl: media(style.imageUrl),
        showSkip: style.showSkip !== false,
        stepIndicator: style.stepIndicator !== false,
      },
      intro: { title: str(intro.title, 60), message: String(intro.message || '').trim().slice(0, 300) },
      items,
      deniedMessage: str(b.deniedMessage === undefined ? cur.deniedMessage : b.deniedMessage, 200),
      settingsButtonText: str(b.settingsButtonText === undefined ? cur.settingsButtonText : b.settingsButtonText, 30) || 'فتح الإعدادات',
      // رقم الإصدار: يزيد عند كل حفظ ليعرض التطبيق الأذونات الجديدة لمن رآها سابقاً (اختياري).
      revision: (Number(cur.revision) || 0) + (b.reaskAll === true ? 1 : 0),
    },
  };
}

// ─────────────────────────── المسارات ───────────────────────────
function registerAdminV3Routes(app, deps) {
  const { store, saveStore, requireAppKey, adminApi, storage, keys, control, files } = deps;
  const { requirePerm, requireUser, optionalUser, audit, notify, hasPerm, requireReauth, reauthOk, forbidden, push } = adminApi;

  const privacy = createPrivacy({ store, control });

  const ensure = () => {
    store.mediaLibrary = store.mediaLibrary && typeof store.mediaLibrary === 'object' ? store.mediaLibrary : {};
    store.popups = Array.isArray(store.popups) ? store.popups : [];
    store.popupStats = store.popupStats && typeof store.popupStats === 'object' ? store.popupStats : {};
    store.ambience = sanitizeAmbience(store.ambience || {}, DEFAULT_AMBIENCE).value || DEFAULT_AMBIENCE;
    store.appPermissions = sanitizeAppPermissions(store.appPermissions || {}, DEFAULT_APP_PERMISSIONS).value;
    if (store.appPermissions && store.appPermissions.revision === undefined) store.appPermissions.revision = 0;
    store.branding = { ...DEFAULT_BRANDING, ...(store.branding || {}) };
  };
  ensure();
  events.on('store.loaded', ensure);

  const host = (req) => `https://${req.get('host')}`;
  const mediaUrl = (req, id) => `${host(req)}/api/media/${id}`;
  const PICKER_PERMS = ['users.photos', 'sounds.tones', 'tiles.edit', 'ads.boards', 'adminApp.identity', 'storage.view', 'storage.manage', 'storage.delete', 'categories.edit', ...require('./appearance_schema').STUDIO_PERMS, 'countries.design', 'content.edit', 'popups.manage', 'sounds.manage', 'ambience.manage', 'branding.manage', 'notifications.send', 'badges.manage', 'store.manage', 'appPermissions.manage', 'users.edit'];

  /** أماكن استخدام الملف (المظهر، المحتوى، الإشعارات المنبثقة، الخلفيات...). */
  function usageOf(id) {
    const sections = {
      appearance: 'المظهر',
      content: 'المحتوى والأقسام',
      popups: 'الإشعارات المنبثقة',
      sounds: 'الصوتيات',
      ambience: 'الخلفيات الحية',
      themes: 'مكتبة الثيمات',
      branding: 'هوية التطبيق',
      appPermissions: 'أذونات الجهاز',
      badges: 'الشارات',
      cosmetics: 'متجر الزينة',
    };
    const out = [];
    for (const [k, label] of Object.entries(sections)) {
      if (store[k] === undefined) continue;
      try {
        if (JSON.stringify(store[k]).includes(id)) out.push(label);
      } catch (_) {}
    }
    return out;
  }
  const libView = (x) => ({ ...x, usage: usageOf(x.id) });

  // ── المخازن: مكتبة الصور والملفات ──
  app.get('/api/admin/library', requirePerm(...PICKER_PERMS), (req, res) => {
    const kind = str(req.query.kind, 10);
    const folder = str(req.query.folder, 40);
    const q = str(req.query.q, 60).toLowerCase();
    let list = Object.values(store.mediaLibrary);
    const folders = {};
    for (const x of list) folders[x.folder || 'عام'] = (folders[x.folder || 'عام'] || 0) + 1;
    const counts = { image: 0, video: 0, audio: 0, pdf: 0 };
    for (const x of list) counts[x.kind] = (counts[x.kind] || 0) + 1;
    if (kind) list = list.filter((x) => x.kind === kind);
    if (folder) list = list.filter((x) => (x.folder || 'عام') === folder);
    if (q) list = list.filter((x) => `${x.name} ${x.folder} ${(x.tags || []).join(' ')}`.toLowerCase().includes(q));
    list.sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)));
    const totalBytes = Object.values(store.mediaLibrary).reduce((s, x) => s + (Number(x.bytes) || 0), 0);
    res.json({ ok: true, items: list.slice(0, 300).map((x) => ({ ...libView(x), url: x.url.startsWith('/') ? host(req) + x.url : x.url })), folders, counts, total: Object.keys(store.mediaLibrary).length, totalBytes, canManage: hasPerm(req.admin, 'storage.manage') });
  });

  // عرض المخزن لا يكفي للإضافة إليه.
  const UPLOAD_PERMS = PICKER_PERMS.filter((p) => p !== 'storage.view');
  registerAppIcons(app, { store, saveStore, storage, requirePerm, viewPerms: PICKER_PERMS, usePerms: UPLOAD_PERMS, host, audit, view: libView });

  app.post(
    '/api/admin/library',
    requirePerm(...UPLOAD_PERMS),
    express.raw({ type: () => true, limit: 30 * 1024 * 1024 }),
    async (req, res, next) => {
      try {
        const buf = req.body;
        if (!Buffer.isBuffer(buf) || buf.length === 0) return res.status(400).json({ error: 'أرسل الملف.', code: 'INVALID_INPUT' });
        const mime = storage.detectImageMime(buf) || detectAudioMime(buf) || storage.detectVideoMime(buf) || (buf.slice(0, 5).toString('ascii') === '%PDF-' ? 'application/pdf' : null);
        if (!mime) return res.status(415).json({ error: 'الصيغة غير مدعومة: صور (JPG/PNG/WEBP) أو فيديو MP4 أو صوت (MP3/M4A/OGG/WAV) أو PDF.', code: 'UNSUPPORTED' });
        const kind = kindOf(mime);
        const limits = { image: 5, audio: 15, video: 30, pdf: 10 };
        if (buf.length > (limits[kind] || 5) * 1024 * 1024) return res.status(413).json({ error: `الحد الأقصى للحجم ${limits[kind]} ميجا.`, code: 'TOO_LARGE' });
        const id = crypto.randomBytes(16).toString('hex');
        await storage.putImage(id, `lib:${req.admin.username}`, mime, buf);
        const item = {
          id,
          url: mediaUrl(req, id),
          mime,
          kind,
          bytes: buf.length,
          name: str(req.query.name, 80) || `${{ image: 'صورة', video: 'فيديو', audio: 'صوت', pdf: 'ملف' }[kind] || 'ملف'} ${new Date().toISOString().slice(0, 10)}`,
          folder: str(req.query.folder, 40) || 'عام',
          tags: [],
          by: req.admin.name || req.admin.username,
          createdAt: iso(),
          updatedAt: iso(),
        };
        store.mediaLibrary[id] = item;
        audit(req, 'library.upload', { id, kind, bytes: buf.length });
        saveStore(store);
        res.status(201).json({ ok: true, item: libView(item), url: item.url, mime, bytes: buf.length });
      } catch (e) {
        next(e);
      }
    },
  );

  app.patch('/api/admin/library/:id', requirePerm('storage.manage'), (req, res) => {
    const x = own(store.mediaLibrary, str(req.params.id, 40));
    if (!x) return res.status(404).json({ error: 'الملف غير موجود.', code: 'NOT_FOUND' });
    const b = req.body || {};
    if (b.name !== undefined) x.name = str(b.name, 80) || x.name;
    if (b.folder !== undefined) x.folder = str(b.folder, 40) || 'عام';
    if (b.tags !== undefined) x.tags = (Array.isArray(b.tags) ? b.tags : []).map((t) => str(t, 20)).filter(Boolean).slice(0, 10);
    x.updatedAt = iso();
    audit(req, 'library.update', { id: x.id });
    saveStore(store);
    res.json({ ok: true, item: libView(x) });
  });

  app.delete('/api/admin/library/:id', requirePerm('storage.delete'), async (req, res, next) => {
    try {
      const id = str(req.params.id, 40);
      const x = own(store.mediaLibrary, id);
      if (!x) return res.status(404).json({ error: 'الملف غير موجود.', code: 'NOT_FOUND' });
      const used = usageOf(id);
      if (used.length && req.query.force !== '1') {
        return res.status(409).json({ error: `الملف مستخدم في: ${used.join('، ')}. احذفه من هناك أولاً أو أكّد الحذف.`, code: 'IN_USE', usage: used });
      }
      await storage.deleteMedia(id);
      delete store.mediaLibrary[id];
      audit(req, 'library.delete', { id, name: x.name });
      saveStore(store);
      res.json({ ok: true });
    } catch (e) {
      next(e);
    }
  });

  // ── المخازن: كل الملفات المرفوعة في التطبيق ──
  app.get('/api/admin/storage/files', requirePerm('storage.view', 'storage.manage', 'storage.delete'), async (req, res, next) => {
    try {
      const type = str(req.query.type, 20);
      const prefixes = { library: 'lib:', kyc: 'kyc:', cv: 'cv:', chat: 'chat:' };
      const can = (p) => hasPerm(req.admin, p);
      // الملفات الشخصية تظهر لمن يملك صلاحية قسمها. رفع المستخدم يشمل مرفقات محادثاته، فيحتاج الصلاحيتين.
      const allowed = { kyc: can('kyc.documents'), cv: can('cvs.view'), chat: can('chats.monitor'), user: can('users.view') && can('chats.monitor') };
      if (own(allowed, type) === false) return forbidden(res, 'لا تملك صلاحية عرض هذا النوع من الملفات.');
      const exclude = ['kyc', 'cv', 'chat'].filter((k) => !allowed[k]).map((k) => prefixes[k]);
      // مالك رفع المستخدم هو معرّفه، وكل المعرّفات تبدأ بـ u.
      if (!allowed.user) exclude.push('u');
      const r = await storage.listMedia({
        limit: req.query.limit,
        offset: req.query.offset,
        ownerPrefix: prefixes[type] || '',
        excludePrefixes: type === 'user' ? ['lib:', 'kyc:', 'cv:', 'chat:', 'admin'] : exclude,
      });
      const counts = await storage.mediaCounts().catch(() => null);
      res.json({
        ok: true,
        total: r.total,
        counts,
        items: r.items.map((x) => ({ ...x, kind: kindOf(x.mime), url: mediaUrl(req, x.id), ...ownerLabel(x.owner), owner: undefined, name: (store.mediaLibrary[x.id] || {}).name || '' })),
      });
    } catch (e) {
      next(e);
    }
  });

  app.delete('/api/admin/storage/files/:id', requirePerm('storage.delete'), requireReauth, async (req, res, next) => {
    try {
      const id = str(req.params.id, 40);
      const ok = await storage.deleteMedia(id);
      if (!ok) return res.status(404).json({ error: 'الملف غير موجود.', code: 'NOT_FOUND' });
      delete store.mediaLibrary[id];
      audit(req, 'storage.delete', { id });
      saveStore(store);
      res.json({ ok: true });
    } catch (e) {
      next(e);
    }
  });

  // ── الإشعارات المنبثقة ──
  const popupView = (p) => ({ ...p, stats: store.popupStats[p.id] || { views: 0, clicks: 0, dismiss: 0 } });
  app.get('/api/admin/popups', requirePerm('popups.manage', 'popups.delete'), (req, res) => {
    res.json({
      ok: true,
      popups: store.popups.filter((p) => { const mine = scopeOf(req.admin); return !mine || mine.has(popupCountry(store, p)); }).sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt))).map(popupView),
      options: { layouts: POPUP_LAYOUTS, animations: POPUP_ANIMATIONS, icons: POPUP_ICONS, sounds: POPUP_SOUNDS, audiences: AUDIENCES, frequencies: FREQUENCIES, screens: SCREENS },
    });
  });
  const deliverInbox = (p, by) => {
    if (!p.delivery.inbox || p.status !== 'active') return;
    const a = p.audience;
    const audience = a.who === 'user' ? a.userId : ['all', 'users'].includes(a.who) ? 'all' : a.who === 'country' ? `country:${a.country}` : null;
    if (!audience) return;
    notify({ title: p.title || 'إشعار', body: p.body, audience, kind: 'popup', ref: p.id, by, imageUrl: p.style.imageUrl, raw: 'all' });
    p.inboxSentAt = iso();
    p.inboxPushed = true;
  };
  /** خيار «شريط الجوال»: يصل لشاشة الجوال عند بدء النشر حتى والتطبيق مغلق. مرة لكل نشر. */
  const inWindow = (p, t = iso()) => (!p.schedule.startAt || p.schedule.startAt <= t) && (!p.schedule.endAt || p.schedule.endAt > t);
  function pushTray(p) {
    if (!p.trayPending || p.status !== 'active' || !inWindow(p)) return false;
    p.trayPending = false;
    // من وصله عبر صندوق الإشعارات وصله تنبيهه معه.
    if (!p.inboxPushed) {
      const a = p.audience;
      const audience = {
        all: 'all',
        users: 'all',
        user: a.userId,
        country: (u) => String(u.country || 'SA').toUpperCase() === a.country,
        moderators: (u) => Boolean(u.moderator && u.moderator.active !== false),
      }[a.who];
      if (audience) push.send({ id: p.id, title: p.title || 'إشعار', body: p.body, kind: 'popup', ref: p.id, imageUrl: p.style.imageUrl }, audience);
    }
    delete p.inboxPushed;
    return true;
  }
  setInterval(() => {
    if (store.popups.filter(pushTray).length) saveStore(store);
  }, 60000).unref();
  /** مدير الدولة يرسل لدولته: «الجميع» عنده تعني مستخدمي الدولة. */
  function narrow(req, v) {
    const mine = scopeOf(req.admin);
    if (!mine) return '';
    if (['all', 'users'].includes(v.audience.who) && (req.admin.env || mine.size === 1)) v.audience = { who: 'country', country: req.admin.env || [...mine][0], userId: '' };
    return mine.has(popupCountry(store, v)) ? '' : 'اختر جمهوراً من الدول المحددة لحسابك.';
  }
  /** فحص يعتمد على البيانات: المستخدم المستهدف موجود، والوصول لصندوق الجميع بصلاحيته. */
  function popupDenied(req, res, v, delivers) {
    if (v.audience.who === 'user' && !own(store.users, v.audience.userId)) {
      res.status(400).json({ error: 'المستخدم المستهدف غير موجود.', code: 'INVALID_INPUT' });
      return true;
    }
    const wide = ['all', 'users'].includes(v.audience.who);
    // delivers: ما سيُرسل فعلاً بهذا الحفظ (صندوق الإشعارات و/أو شريط الجوال).
    if (v.status === 'active' && ((delivers.inbox && v.delivery.inbox && (wide || v.audience.who === 'country')) || (delivers.tray && v.delivery.tray && (wide || v.audience.who === 'country')))) {
      if (!hasPerm(req.admin, 'notifications.broadcast')) {
        forbidden(res, 'لا تملك صلاحية الإرسال لكل المستخدمين.');
        return true;
      }
      if (!reauthOk(req)) {
        requireReauth(req, res);
        return true;
      }
    }
    return false;
  }
  app.post('/api/admin/popups', requirePerm('popups.manage'), (req, res) => {
    const r = sanitizePopup(req.body || {});
    if (r.error) return res.status(400).json({ error: r.error, code: 'INVALID_INPUT' });
    const away = narrow(req, r.value);
    if (away) return forbidden(res, away);
    if (popupDenied(req, res, r.value, { inbox: true, tray: true })) return;
    const p = { id: 'pp' + crypto.randomBytes(6).toString('hex'), ...r.value, createdAt: iso(), updatedAt: iso(), by: req.admin.name || req.admin.username };
    store.popups.push(p);
    if (store.popups.length > 200) store.popups.splice(0, store.popups.length - 200);
    deliverInbox(p, req.admin.username);
    p.trayPending = p.delivery.tray;
    pushTray(p);
    audit(req, 'popup.create', { id: p.id, title: p.title, status: p.status });
    saveStore(store);
    res.status(201).json({ ok: true, popup: popupView(p) });
  });
  app.put('/api/admin/popups/:id', requirePerm('popups.manage'), (req, res) => {
    const p = store.popups.find((x) => x.id === str(req.params.id, 40));
    if (!p) return res.status(404).json({ error: 'غير موجود.', code: 'NOT_FOUND' });
    const r = sanitizePopup({ ...p, ...(req.body || {}) }, p);
    if (r.error) return res.status(400).json({ error: r.error, code: 'INVALID_INPUT' });
    const away = narrow(req, r.value);
    if (away) return forbidden(res, away);
    const wasActive = p.status === 'active';
    const resend = (req.body || {}).resend === true;
    if (popupDenied(req, res, r.value, { inbox: !wasActive && !p.inboxSentAt, tray: !wasActive || resend })) return;
    Object.assign(p, r.value, { updatedAt: iso() });
    // نسخة جديدة: يظهر مجدداً لمن رآه سابقاً (إن طُلب).
    if (resend) p.revision = (Number(p.revision) || 0) + 1;
    if (!wasActive && !p.inboxSentAt) deliverInbox(p, req.admin.username);
    if (resend || !wasActive) p.trayPending = p.delivery.tray;
    pushTray(p);
    audit(req, 'popup.update', { id: p.id, status: p.status });
    saveStore(store);
    res.json({ ok: true, popup: popupView(p) });
  });
  app.delete('/api/admin/popups/:id', requirePerm('popups.delete'), (req, res) => {
    const i = store.popups.findIndex((x) => x.id === str(req.params.id, 40));
    if (i < 0) return res.status(404).json({ error: 'غير موجود.', code: 'NOT_FOUND' });
    const [p] = store.popups.splice(i, 1);
    delete store.popupStats[p.id];
    audit(req, 'popup.delete', { id: p.id, title: p.title });
    saveStore(store);
    res.json({ ok: true });
  });

  // للمستخدمين والزوار (بدون تسجيل دخول): الإشعارات المنبثقة النشطة لهم الآن.
  app.get('/api/popups', requireAppKey, (req, res) => {
    const viewer = optionalUser(req);
    const u = viewer ? store.users[viewer.userId] : null;
    const country = String((u && u.country) || req.query.country || 'SA').toUpperCase();
    const now = iso();
    const list = store.popups
      .filter((p) => p.status === 'active')
      .filter((p) => (!p.schedule.startAt || p.schedule.startAt <= now) && (!p.schedule.endAt || p.schedule.endAt > now))
      .filter((p) => {
        const a = p.audience;
        if (a.who === 'all') return true;
        if (a.who === 'guests') return !u;
        if (a.who === 'users') return Boolean(u);
        if (a.who === 'country') return country === a.country;
        if (a.who === 'user') return Boolean(u) && u.userId === a.userId;
        if (a.who === 'moderators') return Boolean(u && u.moderator && u.moderator.active !== false);
        return false;
      })
      .sort((a, b) => b.schedule.priority - a.schedule.priority)
      .slice(0, 10)
      .map((p) => ({ id: p.id, revision: Number(p.revision) || 0, title: p.title, body: p.body, style: p.style, sound: p.sound, buttons: p.buttons, schedule: p.schedule, delivery: { tray: p.delivery.tray } }));
    res.json({ ok: true, now, popups: list });
  });
  app.post('/api/popups/:id/event', requireAppKey, (req, res) => {
    const p = store.popups.find((x) => x.id === str(req.params.id, 40));
    const type = pick(req.body && req.body.type, ['view', 'click', 'dismiss'], null);
    if (!p || !type) return res.json({ ok: true });
    const s = (store.popupStats[p.id] = store.popupStats[p.id] || { views: 0, clicks: 0, dismiss: 0 });
    s[type === 'view' ? 'views' : type === 'click' ? 'clicks' : 'dismiss'] += 1;
    res.json({ ok: true });
  });

  // ── الخلفيات الحية: موسيقى، فيديو، تأثيرات ──
  app.get('/api/admin/ambience', requirePerm('ambience.manage'), (req, res) => {
    res.json({ ok: true, ambience: pageOf(store, 'ambience'), options: { effects: EFFECTS, places: PLACES } });
  });
  app.put('/api/admin/ambience', requirePerm('ambience.manage'), (req, res) => {
    const r = sanitizeAmbience(req.body || {}, pageOf(store, 'ambience'));
    if (r.error) return res.status(400).json({ error: r.error, code: 'INVALID_INPUT' });
    if (countryNow()) return res.json({ ok: true, ambience: control.savePage(req, 'ambience', r.value) });
    store.ambience = r.value;
    audit(req, 'ambience.update', { music: r.value.music.enabled, video: r.value.video.enabled, effect: r.value.effect.enabled ? r.value.effect.type : false });
    saveStore(store);
    res.json({ ok: true, ambience: store.ambience });
  });

  // ── أذونات الجهاز ──
  app.get('/api/admin/app-permissions', requirePerm('appPermissions.manage'), (req, res) => {
    res.json({ ok: true, appPermissions: pageOf(store, 'appPermissions') });
  });
  app.put('/api/admin/app-permissions', requirePerm('appPermissions.manage'), (req, res) => {
    const r = sanitizeAppPermissions(req.body || {}, pageOf(store, 'appPermissions'));
    if (r.error) return res.status(400).json({ error: r.error, code: 'INVALID_INPUT' });
    if (countryNow()) return res.json({ ok: true, appPermissions: control.savePage(req, 'appPermissions', r.value) });
    store.appPermissions = r.value;
    audit(req, 'appPermissions.update', { enabled: r.value.enabled, items: r.value.items.filter((x) => x.enabled).map((x) => `${x.id}:${x.when}`) });
    saveStore(store);
    res.json({ ok: true, appPermissions: store.appPermissions });
  });

  // ── هوية التطبيق: اسم وأيقونة التطبيق على الجوال (تُطبَّق في الإصدار التالي) ──
  app.get('/api/admin/branding', requirePerm('branding.manage'), (req, res) => {
    const trial = own(store.users, store.branding.trialUserId);
    res.json({ ok: true, branding: store.branding, inAppName: (store.appearance || {}).appName || '', lookSlots: LOOK_SLOTS, trialName: trial ? trial.name || trial.phone || '' : '' });
  });
  app.put('/api/admin/branding', requirePerm('branding.manage'), (req, res) => {
    const b = req.body || {};
    const next = { ...store.branding };
    if (b.appName !== undefined) {
      const n = str(b.appName, 30);
      if (n.length < 2) return res.status(400).json({ error: 'اسم التطبيق حرفان على الأقل.', code: 'INVALID_INPUT' });
      next.appName = n;
    }
    if (b.iconUrl !== undefined) {
      if (b.iconUrl && !media(b.iconUrl)) return res.status(400).json({ error: 'اختر الأيقونة من المخازن (صورة PNG مربعة 512×512 أو أكبر).', code: 'INVALID_INPUT' });
      next.iconUrl = media(b.iconUrl);
    }
    if (b.iconBg !== undefined) next.iconBg = color(b.iconBg, '#FFFFFF');
    if (b.splashColor !== undefined) next.splashColor = color(b.splashColor);
    if (b.adaptive !== undefined) next.adaptive = b.adaptive === true;
    if (b.looks !== undefined) {
      if (!Array.isArray(b.looks) || b.looks.length > LOOK_SLOTS) return res.status(400).json({ error: `الأشكال البديلة ${LOOK_SLOTS} على الأكثر.`, code: 'INVALID_INPUT' });
      const looks = b.looks.map((x) => ({ slot: Number(x && x.slot), name: str(x && x.name, 30), iconUrl: media(x && x.iconUrl), iconBg: color(x && x.iconBg, '#FFFFFF') }));
      if (looks.some((x) => !Number.isInteger(x.slot) || x.slot < 1 || x.slot > LOOK_SLOTS) || new Set(looks.map((x) => x.slot)).size !== looks.length) return res.status(400).json({ error: 'رقم الشكل غير صحيح.', code: 'INVALID_INPUT' });
      if (looks.some((x) => x.name.length < 2 || !x.iconUrl)) return res.status(400).json({ error: 'لكل شكل اسم من حرفين على الأقل وصورة من المخازن.', code: 'INVALID_INPUT' });
      next.looks = looks;
    }
    if (b.activeLook !== undefined) next.activeLook = Number(b.activeLook) || 0;
    if (next.activeLook && !next.looks.some((x) => x.slot === next.activeLook)) return res.status(400).json({ error: 'اختر شكلاً موجوداً، أو ارجع للشكل الأساسي قبل حذفه.', code: 'INVALID_INPUT' });
    if (b.trialUserId !== undefined) {
      next.trialUserId = str(b.trialUserId, 64);
      if (next.trialUserId && !own(store.users, next.trialUserId)) return res.status(404).json({ error: 'حساب التجربة غير موجود.', code: 'NOT_FOUND' });
    }
    next.updatedAt = iso();
    store.branding = next;
    // نفس الاسم داخل التطبيق (أعلى الرئيسية وشاشة الدخول) إن طُلب.
    if (b.syncInApp === true && store.appearance) store.appearance.appName = next.appName;
    audit(req, 'branding.update', { appName: next.appName, icon: Boolean(next.iconUrl), look: next.activeLook, trial: next.trialUserId });
    saveStore(store);
    res.json({ ok: true, branding: store.branding });
  });
  // عام (يقرأه البناء على GitHub لتوليد أيقونة واسم التطبيق).
  app.get('/api/public/branding', (req, res) => {
    const b = store.branding || DEFAULT_BRANDING;
    res.set('Cache-Control', 'no-store');
    res.json({ ok: true, appName: b.appName, iconUrl: b.iconUrl ? `${b.iconUrl}?proxy=1` : '', iconBg: b.iconBg, adaptive: b.adaptive !== false, splashColor: b.splashColor || '', looks: (b.looks || []).map((x) => ({ ...x, iconUrl: `${x.iconUrl}?proxy=1`, rev: lookRev(x) })) });
  });

  // ── بناء إصدار جديد من لوحة الإدارة (GitHub Actions) ──
  const { repo } = files;
  const gh = (path, opts = {}) =>
    fetch(`https://api.github.com/repos/${repo()}${path}`, {
      ...opts,
      headers: { Accept: 'application/vnd.github+json', 'User-Agent': 'haraj-backend', Authorization: `Bearer ${keys().get('github.token')}`, 'X-GitHub-Api-Version': '2022-11-28', ...(opts.headers || {}) },
      signal: AbortSignal.timeout(10000),
    });
  registerSigningRoutes(app, { store, saveStore, requirePerm, requireReauth, audit, keys, gh });
  app.get('/api/admin/versions/builds', requirePerm('versions.manage', 'versions.build'), async (req, res) => {
    if (!keys().get('github.token')) return res.json({ ok: true, configured: false, runs: [] });
    try {
      const r = await gh('/actions/runs?per_page=8&branch=main');
      const d = await r.json().catch(() => ({}));
      if (!r.ok) return res.json({ ok: true, configured: true, error: `GitHub ${r.status}: تأكد من صلاحيات المفتاح (Actions: Read and write).`, runs: [] });
      res.json({
        ok: true,
        configured: true,
        runs: (d.workflow_runs || []).map((x) => ({ id: x.id, number: x.run_number, status: x.status, conclusion: x.conclusion, event: x.event, title: x.display_title, createdAt: x.created_at, url: x.html_url })),
      });
    } catch (e) {
      res.json({ ok: true, configured: true, error: 'تعذّر الاتصال بـ GitHub الآن.', runs: [] });
    }
  });
  app.post('/api/admin/versions/build', requirePerm('versions.build'), requireReauth, async (req, res) => {
    if (!keys().get('github.token')) {
      return res.status(400).json({ error: 'أضف مفتاح GitHub أولاً من «المفاتيح والربط» ← «البناء والنشر».', code: 'NOT_CONFIGURED' });
    }
    try {
      const r = await gh('/actions/workflows/build_release.yml/dispatches', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ ref: 'main' }) });
      if (r.status !== 204) {
        const d = await r.json().catch(() => ({}));
        return res.status(502).json({ error: `رفض GitHub الطلب (${r.status}): ${String(d.message || '').slice(0, 120)}`, code: 'BUILD_FAILED' });
      }
      audit(req, 'versions.build', { repo: repo() });
      saveStore(store);
      res.json({ ok: true, message: 'بدأ بناء الإصدار الجديد. يظهر الرابط خلال 15–20 دقيقة.' });
    } catch (e) {
      res.status(502).json({ error: 'تعذّر الاتصال بـ GitHub الآن.', code: 'BUILD_FAILED' });
    }
  });

  // ── تعديل بيانات المستخدم بالكامل ──
  const userOr404 = (req, res) => {
    const u = own(store.users, str(req.params.userId, 64));
    if (!u) {
      res.status(404).json({ error: 'المستخدم غير موجود.', code: 'NOT_FOUND' });
      return null;
    }
    return u;
  };
  app.patch('/api/admin/users/:userId/profile', requirePerm('users.edit', 'users.photos', 'users.bio', 'users.privacy'), (req, res) => {
    const u = userOr404(req, res);
    if (!u) return;
    const b = req.body || {};
    // النموذج يرسل كل الخانات، فلا يُرفض إلا تغيير ما لا يملكه المشرف.
    const lacks = (perm) => !hasPerm(req.admin, perm);
    const differs = (k) => b[k] !== undefined && String(b[k] ?? '').trim() !== String(u[k] ?? (k === 'country' ? 'SA' : ''));
    const details = b.details && typeof b.details === 'object' ? b.details : {};
    if (lacks('users.edit') && ['name', 'gender', 'country'].some(differs)) return res.status(403).json({ error: 'لا تملك صلاحية تعديل الاسم والدولة والجنس.', code: 'FORBIDDEN' });
    if (lacks('users.photos') && ['avatarUrl', 'coverUrl'].some(differs)) return res.status(403).json({ error: 'لا تملك صلاحية تغيير صور المستخدم.', code: 'FORBIDDEN' });
    if (lacks('users.bio') && (['bio', 'city'].some(differs) || Object.keys(details).some((k) => String(details[k] ?? '') !== String((u.details || {})[k] ?? '')))) return res.status(403).json({ error: 'لا تملك صلاحية تعديل النبذة والتفاصيل.', code: 'FORBIDDEN' });
    if (lacks('users.privacy') && (b.privacy !== undefined || (b.hideOnline !== undefined && (b.hideOnline === true) !== Boolean(u.hideOnline)))) return res.status(403).json({ error: 'لا تملك صلاحية تعديل خصوصية المستخدم.', code: 'FORBIDDEN' });
    const changed = [];
    if (b.privacy !== undefined) {
      const error = privacy.set(u, b.privacy);
      if (error) return res.status(400).json({ error, code: 'INVALID_INPUT' });
      changed.push('privacy');
    }
    if (b.name !== undefined) {
      const n = str(b.name, 40);
      if (n.length < 2) return res.status(400).json({ error: 'الاسم حرفان على الأقل.', code: 'INVALID_INPUT' });
      u.name = n;
      if (u.nameRequest && u.nameRequest.status === 'pending') u.nameRequest.status = 'replaced';
      for (const l of Object.values(store.listings || {})) if (l.userId === u.userId) l.sellerName = n;
      changed.push('name');
    }
    if (b.gender !== undefined) {
      if (!['male', 'female', ''].includes(b.gender)) return res.status(400).json({ error: 'الجنس غير صحيح.', code: 'INVALID_INPUT' });
      u.gender = b.gender || undefined;
      changed.push('gender');
    }
    if (b.country !== undefined) {
      const c = String(b.country || '').toUpperCase();
      if (!/^[A-Z]{2}$/.test(c)) return res.status(400).json({ error: 'الدولة غير صحيحة.', code: 'INVALID_INPUT' });
      u.country = c;
      changed.push('country');
    }
    for (const [k, max] of [['bio', 300], ['city', 60]]) {
      if (b[k] === undefined) continue;
      u[k] = str(b[k], max);
      changed.push(k);
    }
    for (const k of ['avatarUrl', 'coverUrl']) {
      if (b[k] === undefined) continue;
      const v = String(b[k] || '').trim();
      if (v && !/^https:\/\/\S+$/.test(v)) return res.status(400).json({ error: 'رابط الصورة غير صالح.', code: 'INVALID_INPUT' });
      u[k] = v;
      changed.push(k);
    }
    if (b.hideOnline !== undefined) {
      u.hideOnline = b.hideOnline === true;
      changed.push('hideOnline');
    }
    if (b.details !== undefined && b.details && typeof b.details === 'object') {
      const d = { ...(u.details || {}) };
      for (const [k, max] of [['occupation', 60], ['workplace', 80], ['specialty', 80], ['region', 60], ['city', 60], ['district', 60]]) {
        if (b.details[k] !== undefined) d[k] = str(b.details[k], max);
      }
      u.details = d;
      changed.push('details');
    }
    if (!changed.length) return res.status(400).json({ error: 'لا يوجد تعديل.', code: 'INVALID_INPUT' });
    u.updatedAt = iso();
    audit(req, 'user.edit', { userId: u.userId, fields: changed });
    saveStore(store);
    res.json({ ok: true, user: { userId: u.userId, name: u.name, gender: u.gender || '', country: u.country || 'SA', bio: u.bio || '', city: u.city || '', avatarUrl: u.avatarUrl || '', coverUrl: u.coverUrl || '', hideOnline: Boolean(u.hideOnline), details: u.details || {} } });
  });
  app.get('/api/admin/users/:userId/profile', requirePerm('users.view', 'users.edit', 'users.photos', 'users.bio', 'users.privacy', 'users.phoneEdit'), (req, res) => {
    const u = userOr404(req, res);
    if (!u) return;
    res.json({
      ok: true,
      user: {
        userId: u.userId,
        name: u.name || '',
        gender: u.gender || '',
        country: u.country || 'SA',
        bio: u.bio || '',
        city: u.city || '',
        avatarUrl: u.avatarUrl || '',
        coverUrl: u.coverUrl || '',
        hideOnline: Boolean(u.hideOnline),
        details: u.details || {},
        phone: hasPerm(req.admin, 'users.phone') || hasPerm(req.admin, 'users.phoneEdit') ? u.phone || '' : '',
        createdAt: u.createdAt || null,
      },
      privacy: privacy.of(u.userId),
      canEdit: ['users.edit', 'users.photos', 'users.bio', 'users.privacy'].some((p) => hasPerm(req.admin, p)),
      canEditPhone: hasPerm(req.admin, 'users.phoneEdit'),
    });
  });

  return { repo, publicConfig: () => ({ ambience: pageOf(store, 'ambience'), appPermissions: pageOf(store, 'appPermissions') }) };
}

module.exports = { registerAdminV3Routes, launcherFor, LOOK_SLOTS, sanitizePopup, sanitizeAmbience, sanitizeAppPermissions, detectAudioMime, EFFECTS, PERMISSION_IDS };
