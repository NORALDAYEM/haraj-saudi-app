'use strict';
// يبني كتالوج الرسائل المنبثقة من كود تطبيق المستخدمين: كل نص ثابت يمرّ عبر showAppSnack
// ورسائل الأخطاء المعروفة، ليتحكم بها تطبيق الإدارة (تعديل النص، الإيقاف).
// التشغيل: node scripts/build_messages.js   (اختبار يتأكد أن الكتالوج محدّث).
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const ROOT = path.join(__dirname, '..', '..', 'lib');
const OUT = path.join(__dirname, '..', 'messages_catalog.json');

const GROUPS = [
  [/auth|login|phone|password|otp/i, 'الدخول والحساب'],
  [/chat|friend|message/i, 'الرسائل والأصدقاء'],
  [/user_profile|profile|follow|kyc|change_phone/i, 'الملف الشخصي والمتابعة'],
  [/ride|track|parcel|business|partner|shipping|requests/i, 'المشاوير والتوصيل وحسابات الأعمال'],
  [/job/i, 'الوظائف'],
  [/badge|cosmetic|ids_store|coin|wallet|paypal/i, 'المتجر والعملات والأرقام'],
  [/comment|reaction/i, 'التعليقات والتفاعلات'],
  [/moderation|live_edit|support|report/i, 'الإشراف والدعم'],
  [/auction|listing|add_|map|home|main/i, 'الإعلانات والمزادات والرئيسية'],
  [/api_client/i, 'أخطاء الاتصال والتحقق'],
];
const groupOf = (file) => (GROUPS.find(([re]) => re.test(file)) || [null, 'عام'])[1];

function walk(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((d) =>
    d.isDirectory() ? walk(path.join(dir, d.name)) : d.name.endsWith('.dart') ? [path.join(dir, d.name)] : [],
  );
}

// نص Dart بين علامتي ' ' بدون متغيرات ($).
const LIT = `'((?:[^'\\\\$]|\\\\.)*)'`;
function build() {
  const seen = new Map();
  for (const file of walk(ROOT).sort()) {
    const rel = path.relative(path.join(ROOT, '..'), file).replace(/\\/g, '/');
    const src = fs.readFileSync(file, 'utf8');
    const snack = new RegExp(`showAppSnack\\(\\s*[A-Za-z_.]+\\s*,\\s*${LIT}\\s*(,\\s*error:\\s*true)?`, 'g');
    let m;
    while ((m = snack.exec(src))) {
      const text = m[1].replace(/\\'/g, "'").replace(/\\n/g, '\n');
      if (!/[\u0600-\u06FF]/.test(text) || seen.has(text)) continue;
      seen.set(text, { text, kind: m[2] ? 'error' : 'success', group: groupOf(rel), file: rel });
    }
    if (/api_client\.dart$/.test(file)) {
      const ret = new RegExp(`return ${LIT};`, 'g');
      while ((m = ret.exec(src))) {
        const text = m[1].replace(/\\'/g, "'");
        if (!/[\u0600-\u06FF]/.test(text) || seen.has(text)) continue;
        seen.set(text, { text, kind: 'error', group: groupOf(rel), file: rel });
      }
    }
  }
  return [...seen.values()]
    .map((x) => ({ id: crypto.createHash('sha1').update(x.text).digest('hex').slice(0, 12), ...x }))
    .sort((a, b) => a.group.localeCompare(b.group, 'ar') || a.text.localeCompare(b.text, 'ar'));
}

if (require.main === module) {
  const list = build();
  fs.writeFileSync(OUT, JSON.stringify(list, null, 1) + '\n');
  console.log(`messages: ${list.length}`);
}
module.exports = { build, OUT };
