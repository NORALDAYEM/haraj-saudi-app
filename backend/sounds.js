'use strict';
// كل أصوات التطبيق: نغمات ترفعها الإدارة لإشعارات الجوال، وأصوات الأحداث داخل التطبيق.
const crypto = require('crypto');
const { own } = require('./safe');
const { pageOf, countryNow, inCountry } = require('./country_env');

const MEDIA = /^https:\/\/[^/\s]+\/api\/media\/([a-f0-9]{32})$/;
const BUILTIN = { haraj: 'نغمة حراج', chime: 'رنين هادئ', bell: 'جرس', pop: 'فقاعة', ring: 'رنين الطلبات' };
// نغمة الإشعار تُدمج داخل ملف التطبيق، فالملف الكبير يثقل التحميل على الجميع.
const TONE_MAX_BYTES = 1024 * 1024;
const MAX_TONES = 30;
const EVENTS = [
  { id: 'orderIn', label: 'طلب جديد للمتجر أو المطعم (يتكرر حتى الرد)', tone: 'ring' },
  { id: 'jobIn', label: 'طلب جديد للسائق أو المندوب (يتكرر حتى الرد)', tone: 'ring' },
  { id: 'chatIn', label: 'وصول رسالة والمحادثة مفتوحة', tone: 'pop' },
  { id: 'chatOut', label: 'إرسال رسالة', tone: 'none' },
  { id: 'bell', label: 'إشعار «الجرس فقط» والتطبيق مفتوح', tone: 'none' },
  { id: 'listingPublished', label: 'نشر إعلان بنجاح', tone: 'none' },
  { id: 'bidPlaced', label: 'تسجيل مزايدة', tone: 'none' },
  { id: 'coins', label: 'إضافة عملات بعد الشحن', tone: 'none' },
];
const map = (v) => (v && typeof v === 'object' && !Array.isArray(v) ? v : {});
const clean = (v, max) => (typeof v === 'string' ? v.replace(/[\u0000-\u001f\u007f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max) : '');

function createSounds({ store }) {
  const ensure = () => {
    const s = (store.sounds = map(store.sounds));
    s.tones = map(s.tones);
    s.events = map(s.events);
    return s;
  };
  const tones = () => Object.values(ensure().tones);
  const has = (id) => Object.prototype.hasOwnProperty.call(BUILTIN, id) || Boolean(own(ensure().tones, id));
  const events = () => EVENTS.map((e) => {
    ensure();
    const s = map(own(pageOf(store, 'soundEvents'), e.id));
    const tone = s.tone === 'none' || has(s.tone) ? s.tone : e.tone;
    return { id: e.id, label: e.label, tone, volume: typeof s.volume === 'number' ? s.volume : 0.8, url: (own(ensure().tones, tone) || {}).url || '' };
  });
  return {
    ensure,
    has,
    tones,
    events,
    labels: () => ({ ...BUILTIN, ...Object.fromEntries(tones().map((t) => [t.id, t.label])) }),
    publicConfig: () => ({ tones: tones().map(({ id, label, url }) => ({ id, label, url })), events: events().map(({ id, tone, volume, url }) => ({ id, tone, volume, url })) }),
  };
}

function registerSoundRoutes(app, { store, saveStore, adminApi, sounds, control }) {
  const { requirePerm, audit, push } = adminApi;
  const bad = (res, error, code = 'INVALID_INPUT', status = 400) => res.status(status).json({ error, code });
  const usedBy = (id) => [
    ...push.toneUsers(id).map((x) => `تنبيه «${x}»`),
    // في كل الدول، حتى لا تُحذف نغمة تستخدمها دولة.
    ...new Set(['', ...Object.keys(map(store.countryControl))].flatMap((cc) => inCountry(cc, () => sounds.events()).filter((e) => e.tone === id).map((e) => `صوت «${e.label}»${cc ? ` (${cc})` : ''}`))),
  ];
  const popupSounds = () => (Array.isArray(store.popups) ? store.popups : [])
    .filter((p) => p && map(p.sound).type === 'custom' && p.sound.url)
    .map((p) => ({ title: p.title || 'إشعار منبثق', url: p.sound.url }));
  const view = () => {
    const music = map(map(pageOf(store, 'ambience')).music);
    return {
      ok: true,
      builtin: Object.entries(BUILTIN).map(([id, label]) => ({ id, label })),
      tones: sounds.tones().map((t) => ({ ...t, usedBy: usedBy(t.id) })),
      events: sounds.events(),
      push: push.toneSummary(),
      music: { enabled: music.enabled === true, name: music.name || '', url: music.url || '' },
      popups: popupSounds(),
      maxBytes: TONE_MAX_BYTES,
    };
  };

  app.get('/api/admin/sounds', requirePerm('sounds.manage', 'sounds.tones'), (req, res) => res.json(view()));

  app.post('/api/admin/sounds/tones', requirePerm('sounds.tones'), (req, res) => {
    const b = map(req.body);
    const label = clean(b.label, 40);
    const m = MEDIA.exec(String(b.url || ''));
    const file = m && own(store.mediaLibrary, m[1]);
    if (!label) return bad(res, 'اكتب اسم النغمة.');
    if (!file || file.kind !== 'audio') return bad(res, 'اختر ملفاً صوتياً من المخزن.');
    if (Number(file.bytes) > TONE_MAX_BYTES) return bad(res, 'حجم النغمة أكبر من 1 ميجابايت. اختر مقطعاً أقصر.');
    if (sounds.tones().length >= MAX_TONES) return bad(res, `الحد الأعلى ${MAX_TONES} نغمة.`, 'LIMIT', 409);
    const id = `c${crypto.randomBytes(4).toString('hex')}`;
    sounds.ensure().tones[id] = { id, label, url: m[0], createdAt: new Date().toISOString() };
    audit(req, 'sounds.tone.add', { id, label });
    saveStore(store);
    res.status(201).json({ ...view(), id });
  });

  app.put('/api/admin/sounds/tones/:id', requirePerm('sounds.tones'), (req, res) => {
    const t = own(sounds.ensure().tones, req.params.id);
    if (!t) return bad(res, 'النغمة غير موجودة.', 'NOT_FOUND', 404);
    const label = clean(map(req.body).label, 40);
    if (!label) return bad(res, 'اكتب اسم النغمة.');
    t.label = label;
    audit(req, 'sounds.tone.rename', { id: t.id, label });
    saveStore(store);
    res.json(view());
  });

  app.delete('/api/admin/sounds/tones/:id', requirePerm('sounds.tones'), (req, res) => {
    const t = own(sounds.ensure().tones, req.params.id);
    if (!t) return bad(res, 'النغمة غير موجودة.', 'NOT_FOUND', 404);
    const used = usedBy(t.id);
    if (used.length) return bad(res, `النغمة مستخدمة في: ${used.join('، ')}. اختر نغمة أخرى هناك أولاً.`, 'IN_USE', 409);
    delete sounds.ensure().tones[t.id];
    audit(req, 'sounds.tone.delete', { id: t.id, label: t.label });
    saveStore(store);
    res.json(view());
  });

  app.put('/api/admin/sounds/events', requirePerm('sounds.manage'), (req, res) => {
    sounds.ensure();
    const next = { ...pageOf(store, 'soundEvents') };
    for (const [id, v] of Object.entries(map(map(req.body).events))) {
      if (!EVENTS.some((e) => e.id === id)) return bad(res, 'الصوت غير معروف.');
      const x = { ...map(own(next, id)) };
      if (v.tone !== undefined) {
        if (v.tone !== 'none' && !sounds.has(String(v.tone))) return bad(res, 'النغمة غير موجودة.');
        x.tone = String(v.tone);
      }
      if (v.volume !== undefined) {
        if (typeof v.volume !== 'number' || !(v.volume >= 0 && v.volume <= 1)) return bad(res, 'مستوى الصوت بين 0 و1.');
        x.volume = v.volume;
      }
      next[id] = x;
    }
    if (countryNow()) {
      control.savePage(req, 'soundEvents', next);
      return res.json(view());
    }
    sounds.ensure().events = next;
    audit(req, 'sounds.events', { events: Object.keys(map(map(req.body).events)) });
    saveStore(store);
    res.json(view());
  });

  // البناء ينزّل هذه الملفات ويدمجها في التطبيق حتى يعزفها أندرويد والتطبيق مغلق.
  app.get('/api/public/push-tones', (req, res) => res.json({ tones: sounds.tones().map(({ id, url }) => ({ id, url })) }));
}

module.exports = { createSounds, registerSoundRoutes, EVENTS, BUILTIN };
