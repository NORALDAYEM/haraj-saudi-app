'use strict';
// لوحات الإعلانات التي تنشئها الإدارة بمكانها وحجمها وشكلها (صور وفيديو وكتابة)، ومعالم الدول التي تظهر حين لا يوجد بنر مرفوع.
// تُحفظان ضمن محتوى مركز التحكم، فلهما سجل وتراجع وبيئة مستقلة لكل دولة.
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const express = require('express');

const COUNTRY = new Set(require('./countries.json').map((c) => c.iso));
const LANDMARKS = require('./landmarks/landmarks.json');
const BUILTIN = new Map(LANDMARKS.map((x) => [x.id, x]));

const BOARDS_MAX = 20;
const SLIDES_MAX = 12;
const LANDMARKS_MAX = 400;
const BOARD_PLACES = { home: 'أعلى الرئيسية', list: 'بين الإعلانات', listing: 'داخل صفحة الإعلان', profile: 'صفحة حسابي' };
const BOARD_SHAPES = { card: 'بطاقة بحواف مستديرة', wide: 'بعرض الشاشة كاملاً', pill: 'كبسولة', arch: 'قوس من أعلى', leaf: 'ورقة بحافتين', ticket: 'تذكرة' };
const BOARD_MOTIONS = { slide: 'انزلاق', fade: 'تلاشٍ', zoom: 'تكبير بطيء', flip: 'قلب الصفحة', up: 'صعود من أسفل', none: 'بلا حركة' };
const SLIDE_TYPES = { image: 'صورة', video: 'فيديو', text: 'كتابة' };
const SPOTS = { top: 'أعلى', center: 'الوسط', bottom: 'أسفل' };
const ALIGNS = { start: 'البداية', center: 'الوسط', end: 'النهاية' };

const isObj = (v) => Boolean(v) && typeof v === 'object' && !Array.isArray(v);
const has = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
const clean = (v, max) => (typeof v === 'string' ? v.replace(/[\u0000-\u001f\u007f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max) : '');
const HTTPS = /^https:\/\/[^\s]{4,290}$/;
const newId = (prefix) => prefix + crypto.randomBytes(5).toString('hex');

function numberIn(v, def, [min, max], label, fail) {
  if (v === undefined || v === null || v === '') return def;
  const n = Number(v);
  if (!Number.isFinite(n) || n < min || n > max) throw fail(`${label}: من ${min} إلى ${max}.`);
  return Math.round(n * 10) / 10;
}
function oneOf(v, list, def, label, fail) {
  if (v === undefined || v === null || v === '') return def;
  if (typeof v !== 'string' || !has(list, v)) throw fail(`${label}: اختر من القائمة.`);
  return v;
}
function hex(v, label, fail) {
  if (!v) return '';
  if (!/^#[0-9a-fA-F]{6}$/.test(String(v))) throw fail(`${label}: لون غير صحيح.`);
  return String(v).toUpperCase();
}
function dateOf(v, label, fail) {
  if (!v) return '';
  const t = Date.parse(String(v));
  if (!Number.isFinite(t)) throw fail(`${label}: تاريخ غير صحيح.`);
  return new Date(t).toISOString();
}

/** يفحص اللوحات كما ترسلها الإدارة. [targetOk] فحص الوجهات نفسه في المربعات والبنرات. */
function checkBoards(v, { current, sections = new Set(), fail, targetOk }) {
  if (!Array.isArray(v) || v.length > BOARDS_MAX) throw fail(`الحد الأقصى ${BOARDS_MAX} لوحة.`);
  const known = new Set(current.map((x) => x.id));
  const oldSections = new Set(current.flatMap((x) => x.sections || []));
  const seen = new Set();
  return v.map((x) => {
    if (!isObj(x)) throw fail('لوحة غير صحيحة.');
    const label = clean(x.label, 41);
    if (label.length < 2 || label.length > 40) throw fail('اسم اللوحة من حرفين إلى 40 حرفاً.');
    const id = x.id ? String(x.id) : newId('b');
    if ((!known.has(id) && !/^b[a-f0-9]{10}$/.test(id)) || seen.has(id)) throw fail(`معرّف اللوحة «${label}» غير صحيح.`);
    seen.add(id);
    const say = (t) => `«${label}»، ${t}`;
    const num = (key, def, range, name) => numberIn(x[key], def, range, say(name), fail);
    const from = dateOf(x.from, say('بداية العرض'), fail), to = dateOf(x.to, say('نهاية العرض'), fail);
    if (from && to && from >= to) throw fail(`نهاية عرض «${label}» قبل بدايتها.`);
    const only = [...new Set((Array.isArray(x.sections) ? x.sections : []).map(String))];
    if (only.some((s) => !sections.has(s) && !oldSections.has(s))) throw fail(`قسم رئيسي غير موجود في اللوحة «${label}».`);
    if (!Array.isArray(x.slides) || !x.slides.length || x.slides.length > SLIDES_MAX) throw fail(`أضف إلى «${label}» من إعلان واحد إلى ${SLIDES_MAX}.`);
    const slides = x.slides.map((s, i) => {
      const at = `«${label}»، الإعلان ${i + 1}`;
      if (!isObj(s)) throw fail(`${at}: غير صحيح.`);
      const type = oneOf(s.type, SLIDE_TYPES, 'image', `${at}، النوع`, fail);
      const url = clean(s.url, 300);
      if (url && !HTTPS.test(url)) throw fail(`${at}: ملف غير صحيح.`);
      if (type === 'image' && !url) throw fail(`${at}: اختر صورة.`);
      if (type === 'video' && !url) throw fail(`${at}: اختر فيديو.`);
      const title = clean(s.title, 80), body = clean(s.body, 200);
      if (type === 'text' && !title && !body) throw fail(`${at}: اكتب عنواناً أو نصاً.`);
      const target = clean(s.target, 20) || 'none', value = target === 'none' ? '' : clean(s.value, 300);
      if (target !== 'none' && !targetOk(target, value)) throw fail(`${at}: اختر وجهة صحيحة عند الضغط.`);
      const inside = (key, def, range, name) => numberIn(s[key], def, range, `${at}، ${name}`, fail);
      return {
        type, url, title, body, target, value,
        button: target === 'none' ? '' : clean(s.button, 24),
        spot: oneOf(s.spot, SPOTS, 'bottom', `${at}، مكان الكتابة`, fail),
        align: oneOf(s.align, ALIGNS, 'start', `${at}، محاذاة الكتابة`, fail),
        size: inside('size', 17, [10, 44], 'حجم العنوان'),
        ink: hex(s.ink, `${at}، لون الكتابة`, fail),
        bg: hex(s.bg, `${at}، لون الخلفية`, fail),
        bg2: hex(s.bg2, `${at}، لون الخلفية الثاني`, fail),
        shade: inside('shade', 45, [0, 90], 'تظليل الصورة'),
        contain: s.contain === true,
      };
    });
    return {
      id, label, slides, from, to,
      sections: only,
      active: x.active !== false,
      place: oneOf(x.place, BOARD_PLACES, 'home', say('المكان'), fail),
      after: Math.round(num('after', 4, [1, 60], 'بعد كم إعلان')),
      every: Math.round(num('every', 0, [0, 60], 'التكرار كل كم إعلان')),
      height: num('height', 140, [40, 600], 'الارتفاع'),
      width: num('width', 100, [30, 100], 'العرض'),
      align: oneOf(x.align, ALIGNS, 'center', say('المحاذاة'), fail),
      shape: oneOf(x.shape, BOARD_SHAPES, 'card', say('الشكل'), fail),
      radius: num('radius', 18, [0, 60], 'استدارة الحواف'),
      gap: num('gap', 10, [0, 60], 'المسافة حولها'),
      border: num('border', 0, [0, 8], 'سماكة الإطار'),
      borderColor: hex(x.borderColor, say('لون الإطار'), fail),
      shadow: num('shadow', 8, [0, 40], 'الظل'),
      opacity: num('opacity', 100, [10, 100], 'الوضوح'),
      motion: oneOf(x.motion, BOARD_MOTIONS, 'slide', say('الحركة'), fail),
      seconds: num('seconds', 5, [2, 60], 'مدة كل إعلان'),
      dots: x.dots !== false,
      close: x.close === true,
    };
  });
}

/** تعديلات الإدارة على المعالم: ما أخفته من الجاهز (`id` و`active: false`)، وما أضافته بصورته. */
function checkLandmarks(v, { current, fail }) {
  if (!Array.isArray(v) || v.length > LANDMARKS_MAX) throw fail(`الحد الأقصى ${LANDMARKS_MAX} معلم.`);
  const known = new Set(current.map((x) => x.id));
  const seen = new Set();
  return v.flatMap((x) => {
    if (!isObj(x)) throw fail('معلم غير صحيح.');
    const id = x.id ? String(x.id) : newId('l');
    if (seen.has(id)) throw fail('معلم مكرر.');
    seen.add(id);
    if (BUILTIN.has(id)) return x.active === false ? [{ id, active: false }] : [];
    if (!known.has(id) && !/^l[a-f0-9]{10}$/.test(id)) throw fail('معرّف المعلم غير صحيح.');
    const label = clean(x.label, 41);
    if (label.length < 2 || label.length > 40) throw fail('اسم المعلم من حرفين إلى 40 حرفاً.');
    const country = String(x.country || '').toUpperCase();
    if (!COUNTRY.has(country)) throw fail(`اختر دولة «${label}».`);
    const imageUrl = clean(x.imageUrl, 300);
    if (!HTTPS.test(imageUrl)) throw fail(`اختر صورة «${label}».`);
    return [{ id, label, country, imageUrl, place: clean(x.place, 40), credit: clean(x.credit, 80), active: x.active !== false }];
  });
}

const mediaId = (id) => crypto.createHash('md5').update(`landmark:${id}`).digest('hex');
/** صورة المعلم من مخزن التطبيق، وإلى أن تُنسخ إليه فمن ملفها المرفق مع الخادم. */
const imageOf = (x, library) => x.imageUrl || (library && library[mediaId(x.id)] ? `/api/media/${mediaId(x.id)}` : `/landmarks/${x.file}`);

/** ينسخ صور المعالم إلى المخزن السحابي مرة واحدة، صورة بعد صورة في الخلفية. يعيد عدد ما نُسخ. */
async function storeLandmarks({ store, storage, saveStore, items = LANDMARKS, dir = path.join(__dirname, 'landmarks', 'images') }) {
  let count = 0;
  for (const x of items) {
    if (!storage.objectStore()) break;
    const id = mediaId(x.id);
    if (store.mediaLibrary[id]) continue;
    const buf = await fs.promises.readFile(path.join(dir, x.file));
    // نسخة بقيت من محاولة انقطعت تُستبدل.
    await storage.deleteMedia(id).catch(() => false);
    await storage.putImage(id, 'lib:landmarks', 'image/webp', buf);
    const at = new Date().toISOString();
    store.mediaLibrary[id] = { id, url: `/api/media/${id}`, mime: 'image/webp', kind: 'image', bytes: buf.length, name: x.label, folder: 'معالم الدول', tags: [], by: 'التطبيق', createdAt: at, updatedAt: at };
    count++;
  }
  if (count) saveStore(store);
  return count;
}

/** معالم الدولة كما تصل للتطبيق: ما أضافته الإدارة أولاً ثم الجاهز. */
function landmarksFor(saved, cc, library = null) {
  const off = new Set(saved.filter((x) => x.active === false).map((x) => x.id));
  return [
    ...saved.filter((x) => x.country === cc && x.active !== false),
    ...LANDMARKS.filter((x) => x.country === cc && !off.has(x.id)),
  ].map((x) => ({ id: x.id, label: x.label, place: x.place || '', credit: x.credit || '', imageUrl: imageOf(x, library) }));
}

const activeBoards = (boards, now = Date.now()) => boards.filter((x) => x.active && (!x.to || Date.parse(x.to) > now));

function registerLandmarkImages(app) {
  app.use('/landmarks', express.static(path.join(__dirname, 'landmarks', 'images'), { index: false, maxAge: '30d', setHeaders: (res) => res.set('Cross-Origin-Resource-Policy', 'cross-origin') }));
}

module.exports = {
  BOARDS_MAX, LANDMARKS_MAX, LANDMARKS, checkBoards, checkLandmarks, landmarksFor, activeBoards, imageOf, storeLandmarks, mediaId, registerLandmarkImages,
  boardMeta: { places: BOARD_PLACES, shapes: BOARD_SHAPES, motions: BOARD_MOTIONS, types: SLIDE_TYPES, spots: SPOTS, aligns: ALIGNS },
};
