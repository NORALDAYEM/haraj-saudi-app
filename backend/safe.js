'use strict';
// قراءة آمنة من كائنات تُستخدم كقواميس: المعرّف القادم من الطلب لا يصل إلى خصائص موروثة.

const has = (o, k) => Object.prototype.hasOwnProperty.call(o, k);

/** قيمة مفتاح يملكه الكائن نفسه، وإلا undefined. */
function own(map, id) {
  return map && typeof map === 'object' && id !== undefined && id !== null && has(map, id) ? map[id] : undefined;
}

const RESERVED = new Set(['prototype', ...Object.getOwnPropertyNames(Object.prototype)].map((x) => x.toLowerCase()));
// تُزال كل المسافات والمحارف غير المرئية، فلا يختلف الفحص عن التنظيف اللاحق للنص.
const isReserved = (v) => typeof v === 'string' && RESERVED.has(v.replace(/[\s\p{C}]/gu, '').toLowerCase());
const BLOCKED_KEYS = new Set(['__proto__', 'constructor', 'prototype']);
// حقول تُستخدم معرّفات للبحث. النصوص الحرة (وصف، رسالة) لا تُفحص.
const ID_FIELD = /^(id|username|audience|role|token)$|(Id|_id|ID)$/;

function badValue(v, depth = 0) {
  if (!v || typeof v !== 'object' || depth > 20) return false;
  if (Array.isArray(v)) return v.some((x) => badValue(x, depth + 1));
  return Object.keys(v).some((k) => BLOCKED_KEYS.has(k) || (ID_FIELD.test(k) && isReserved(v[k])) || badValue(v[k], depth + 1));
}

/** يرفض المعرّفات المحجوزة في المسار والاستعلام والمحتوى قبل أن تصل إلى أي مسار. */
function guardIds(req, res, next) {
  let parts;
  try {
    parts = req.path.split('/').map(decodeURIComponent);
  } catch (_) {
    return res.status(400).json({ error: 'الرابط غير صحيح.', code: 'INVALID_INPUT' });
  }
  if (parts.some(isReserved) || badValue(req.query) || badValue(req.body)) {
    return res.status(400).json({ error: 'معرّف غير صحيح.', code: 'INVALID_INPUT' });
  }
  return next();
}

module.exports = { own, isReserved, guardIds };
