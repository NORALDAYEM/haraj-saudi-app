'use strict';
// صور التصميم المدمجة: أيقونات التطبيق (app_icons، يقرؤها تطبيق المستخدمين من المستودع نفسه)،
// والمكتبة الجاهزة (design_library) التي يختار منها المسؤول، فتُنسخ الصورة المختارة إلى المخزن.
const crypto = require('crypto');
const express = require('express');
const fs = require('fs');
const path = require('path');
const { registerLandmarkImages } = require('./ad_boards');

const DIR = path.join(__dirname, 'app_icons');
const LIB = path.join(__dirname, 'design_library');
const ICONS = JSON.parse(fs.readFileSync(path.join(DIR, 'icons.json'), 'utf8'));
const GROUPS = { nav: 'الشريط السفلي', categories: 'الأقسام', services: 'الخدمات والأعمال', profile: 'صفحة حسابي', general: 'الشريط العلوي: الجرس والعملة وصورة المستخدم', glyphs: 'الأزرار والتفاصيل الصغيرة' };
// بقية رموز الواجهة (أزرار وإشارات)، المعرّف g_ ثم رقم الرمز. لا شكل ملوّن لها.
const GLYPHS = JSON.parse(fs.readFileSync(path.join(DIR, 'glyphs.json'), 'utf8')).map(([glyph, label]) => ({ key: `g_${glyph}`, label, group: 'glyphs', glyph }));
const PAGE = 120;

/** البحث لا يفرّق بين أشكال الألف والتاء والهاء ولا يتأثر بالتشكيل. */
const plain = (s) => String(s).toLowerCase().replace(/[\u064B-\u0652\u0640]/g, '').replace(/[أإآ]/g, 'ا').replace(/ة/g, 'ه').replace(/ى/g, 'ي').trim();

const index = JSON.parse(fs.readFileSync(path.join(LIB, 'index.json'), 'utf8'));
const LIBRARY = new Map(index.items.map(([id, name, group, tags]) => [id, { id, name, group, search: plain(`${name} ${tags} ${index.groups[group]}`) }]));
const COUNTS = Object.entries(index.groups).map(([id, label]) => ({ id, label, count: index.items.filter((x) => x[2] === id).length }));

/** خانات «أيقونات التطبيق» في استوديو التصميم، مجموعة لكل قسم. */
const schemaFields = () => Object.entries(GROUPS).map(([id, title]) => {
  const list = (id === 'glyphs' ? GLYPHS : ICONS).filter((x) => x.group === id);
  return {
    key: `appIcons.${id}`,
    label: `أيقونات ${title}`,
    options: Object.fromEntries(list.map((x) => [x.key, x.label])),
    images: Object.fromEntries(list.map((x) => [x.key, `/app-icons/${id === 'glyphs' ? 'glyphs' : 'classic'}/${x.glyph}.webp`])),
    imagesColor: Object.fromEntries(list.map((x) => [x.key, id === 'glyphs' ? `/app-icons/glyphs/${x.glyph}.webp` : `/app-icons/${x.key}.webp`])),
    preview: id === 'nav' ? 'bottomNav' : id === 'categories' || id === 'services' ? 'categories' : id === 'profile' ? 'profileTiles' : id === 'general' ? 'topBar' : 'home',
  };
});

function registerAppIcons(app, { store, saveStore, storage, requirePerm, viewPerms, usePerms, host, audit, view }) {
  const files = (dir) => express.static(dir, { index: false, maxAge: '7d', setHeaders: (res) => res.set('Cross-Origin-Resource-Policy', 'cross-origin') });
  app.use('/app-icons', files(DIR));
  registerLandmarkImages(app);
  app.use('/design-library', files(path.join(LIB, 'images')));

  app.get('/api/admin/design-library', requirePerm(...viewPerms), (req, res) => {
    const group = String(req.query.group || '').slice(0, 20);
    const words = plain(String(req.query.q || '').slice(0, 60)).split(/\s+/).filter(Boolean);
    const offset = Math.max(0, parseInt(req.query.offset, 10) || 0);
    const list = [...LIBRARY.values()].filter((x) => (!group || x.group === group) && words.every((w) => x.search.includes(w)));
    res.json({
      ok: true,
      groups: COUNTS,
      total: list.length,
      items: list.slice(offset, offset + PAGE).map(({ id, name, group: g }) => ({ id, name, group: g, path: `/design-library/${id}.webp` })),
    });
  });

  // المعرّف ثابت للصورة الواحدة: اختيارها مرة أخرى لا يكرر الملف في المخزن.
  app.post('/api/admin/design-library/:id/use', requirePerm(...usePerms), async (req, res, next) => {
    try {
      const x = LIBRARY.get(String(req.params.id));
      if (!x) return res.status(404).json({ error: 'الصورة غير موجودة في المكتبة الجاهزة.', code: 'NOT_FOUND' });
      const id = crypto.createHash('md5').update(`design-library:${x.id}`).digest('hex');
      if (!store.mediaLibrary[id]) {
        const buf = await fs.promises.readFile(path.join(LIB, 'images', `${x.id}.webp`));
        // نسخة بقيت من محاولة انقطعت تُستبدل.
        await storage.deleteMedia(id).catch(() => false);
        await storage.putImage(id, `lib:${req.admin.username}`, 'image/webp', buf);
        const at = new Date().toISOString();
        store.mediaLibrary[id] = { id, url: `${host(req)}/api/media/${id}`, mime: 'image/webp', kind: 'image', bytes: buf.length, name: x.name, folder: index.groups[x.group], tags: [], by: req.admin.name || req.admin.username, createdAt: at, updatedAt: at };
        audit(req, 'library.upload', { id, kind: 'image', from: x.id });
        saveStore(store);
      }
      const item = view(store.mediaLibrary[id]);
      res.json({ ok: true, item, url: item.url });
    } catch (e) {
      next(e);
    }
  });
}

module.exports = { registerAppIcons, schemaFields, ICONS, GROUPS, LIBRARY, GLYPHS };
