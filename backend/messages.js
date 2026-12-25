'use strict';
// التحكم بالرسائل المنبثقة في تطبيق المستخدمين (مثل «تم الحفظ» و«أُلغي طلب الصداقة»
// ورسائل الأخطاء): تعديل النص، إيقاف رسالة بعينها، وطريقة الظهور (المكان والمدة والأنواع).
const fs = require('fs');
const path = require('path');
const { str, events } = require('./admin');
const { pageOf, countryNow } = require('./country_env');

const CATALOG_FILE = path.join(__dirname, 'messages_catalog.json');
let catalog = [];
try {
  catalog = JSON.parse(fs.readFileSync(CATALOG_FILE, 'utf8'));
} catch (_) {
  catalog = [];
}
const byId = new Map(catalog.map((m) => [m.id, m]));

const DEFAULT_SETTINGS = {
  position: 'bottom', // bottom | top
  durationSec: 3,
  showSuccess: true,
  showErrors: true,
  showIcon: true,
  floating: true,
};

function registerMessageRoutes(app, { store, saveStore, adminApi, control }) {
  const { requirePerm, audit } = adminApi;
  const ensure = () => {
    const m = store.messageControl && typeof store.messageControl === 'object' ? store.messageControl : {};
    m.overrides = m.overrides && typeof m.overrides === 'object' ? m.overrides : {};
    m.muted = Array.isArray(m.muted) ? m.muted.filter((id) => byId.has(id)) : [];
    m.settings = { ...DEFAULT_SETTINGS, ...(m.settings || {}) };
    store.messageControl = m;
  };
  ensure();
  events.on('store.loaded', ensure);

  app.get('/api/admin/messages', requirePerm('messages.edit'), (req, res) => {
    const M = pageOf(store, 'messageControl');
    res.json({
      ok: true,
      settings: M.settings,
      messages: catalog.map((m) => ({
        id: m.id,
        text: m.text,
        kind: m.kind,
        group: m.group,
        file: m.file,
        override: M.overrides[m.id] || '',
        muted: M.muted.includes(m.id),
      })),
    });
  });

  // تعديل جزئي: {overrides:{id:text|''}, muted:{id:bool}, settings:{...}, resetAll}
  app.put('/api/admin/messages', requirePerm('messages.edit'), (req, res) => {
    const b = req.body || {};
    const M = JSON.parse(JSON.stringify(pageOf(store, 'messageControl')));
    if (b.resetAll === true) {
      M.overrides = {};
      M.muted = [];
      M.settings = { ...DEFAULT_SETTINGS };
    }
    if (b.overrides && typeof b.overrides === 'object') {
      for (const [id, v] of Object.entries(b.overrides)) {
        if (!byId.has(id)) continue;
        const t = str(v, 300);
        if (!t || t === byId.get(id).text) delete M.overrides[id];
        else M.overrides[id] = t;
      }
    }
    if (b.muted && typeof b.muted === 'object') {
      const set = new Set(M.muted);
      for (const [id, v] of Object.entries(b.muted)) {
        if (!byId.has(id)) continue;
        if (v === true) set.add(id);
        else set.delete(id);
      }
      M.muted = [...set];
    }
    if (b.settings && typeof b.settings === 'object') {
      const s = b.settings;
      if (s.position === 'top' || s.position === 'bottom') M.settings.position = s.position;
      if (s.durationSec !== undefined) {
        const d = Number(s.durationSec);
        if (!(d >= 1 && d <= 15)) return res.status(400).json({ error: 'مدة الظهور من 1 إلى 15 ثانية.', code: 'INVALID_INPUT' });
        M.settings.durationSec = Math.round(d * 10) / 10;
      }
      for (const k of ['showSuccess', 'showErrors', 'showIcon', 'floating']) {
        if (typeof s[k] === 'boolean') M.settings[k] = s[k];
      }
    }
    if (countryNow()) {
      const mine = control.savePage(req, 'messageControl', M);
      return res.json({ ok: true, settings: mine.settings, overrides: mine.overrides, muted: mine.muted });
    }
    store.messageControl = M;
    audit(req, 'messages.update', {
      overrides: Object.keys(M.overrides).length,
      muted: M.muted.length,
      reset: b.resetAll === true,
    });
    saveStore(store);
    res.json({ ok: true, settings: M.settings, overrides: M.overrides, muted: M.muted });
  });
}

/** ما يُنشر للتطبيق: مفتاح كل رسالة نصها الأصلي، ليطابقها التطبيق مباشرة. */
function publicMessages(store) {
  const m = pageOf(store, 'messageControl');
  const replace = {};
  for (const [id, t] of Object.entries(m.overrides || {})) {
    const def = byId.get(id);
    if (def) replace[def.text] = t;
  }
  const muted = (m.muted || []).map((id) => byId.get(id)).filter(Boolean).map((d) => d.text);
  return { replace, muted, settings: { ...DEFAULT_SETTINGS, ...(m.settings || {}) } };
}

module.exports = { registerMessageRoutes, publicMessages, DEFAULT_SETTINGS };
