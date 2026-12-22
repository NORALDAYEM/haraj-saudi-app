'use strict';
// يبني control_catalog.json من كود تطبيق المستخدمين: عناصر الواجهة القابلة للترتيب، وكل النصوص العربية الثابتة.
// التشغيل: node scripts/build_control_catalog.js   (اختبار يتأكد أن الكتالوج محدّث).
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const ROOT = path.join(__dirname, '..', '..', 'lib');
const OUT = path.join(__dirname, '..', 'control_catalog.json');
const SKIP = [/^core\/(countries|geo|control_layouts)\.dart$/, /^features\/moderation(\/|\.dart$)/, /^features\/live_edit\.dart$/];
const ARABIC = /[\u0600-\u06FF]/;

const LAYOUT_TITLES = {
  'home.sections': 'أقسام الصفحة الرئيسية',
  'nav.tabs': 'أزرار التنقل السفلي',
  'profile.tiles': 'مربعات حسابي',
  'profile.menu': 'قائمة حسابي',
  'listing.ownerActions': 'إجراءات صاحب الإعلان',
};
const GROUPS = [
  [/auth|login|phone|password|otp/i, 'الدخول والحساب'],
  [/chat|friend|message/i, 'الرسائل والأصدقاء'],
  [/job|cv/i, 'الوظائف'],
  [/profile|follow|kyc/i, 'الملف الشخصي'],
  [/ride|track|parcel|business|partner|shipping|request/i, 'المشاوير وحسابات الأعمال'],
  [/badge|cosmetic|ids_store|coin|wallet|paypal/i, 'المتجر والعملات'],
  [/comment|reaction/i, 'التعليقات والتفاعلات'],
  [/support|report/i, 'الدعم والبلاغات'],
  [/auction|listing|add_|map|home/i, 'الإعلانات والمزادات'],
  [/main\.dart$/i, 'الصفحات الأساسية'],
  [/api_client/i, 'أخطاء الاتصال والتحقق'],
];
const groupOf = (file) => (GROUPS.find(([re]) => re.test(file)) || [null, 'عام'])[1];

function walk(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((d) =>
    d.isDirectory() ? walk(path.join(dir, d.name)) : d.name.endsWith('.dart') ? [path.join(dir, d.name)] : [],
  );
}

const ESC = { n: '\n', t: '\t', r: '\r', b: '\b', f: '\f', v: '\v' };
/**
 * يقرأ نصوص Dart حرفاً حرفاً (يتخطى التعليقات)، ويضم النصوص المتجاورة كما يفعل المترجم.
 * النص الذي فيه متغير ($) يُترك، ومعه كل ما جاوره، لأن قيمته تُعرف وقت التشغيل فقط.
 */
function dartStrings(src) {
  const out = [];
  let i = 0;
  let run = null; // { text, dynamic }
  const flush = () => {
    if (run && !run.dynamic) out.push(run.text);
    run = null;
  };
  const literal = (raw) => {
    const q = src.startsWith("'''", i) ? "'''" : src.startsWith('"""', i) ? '"""' : src[i];
    i += q.length;
    let text = '';
    let dynamic = false;
    while (i < src.length && !src.startsWith(q, i)) {
      const c = src[i];
      if (c === '\\' && !raw) {
        const u = /^\\u(?:\{([0-9a-fA-F]+)\}|([0-9a-fA-F]{4}))/.exec(src.slice(i, i + 12));
        if (u) {
          text += String.fromCodePoint(parseInt(u[1] || u[2], 16));
          i += u[0].length;
        } else {
          text += ESC[src[i + 1]] || src[i + 1];
          i += 2;
        }
      } else if (c === '$' && !raw) {
        dynamic = true;
        i += 1;
        if (src[i] !== '{') continue;
        // تعبير داخل النص: قد يحوي نصوصاً أخرى، فتُقرأ مستقلة ويُتخطى حتى قوس الإغلاق.
        const outer = run;
        run = null;
        i += 1;
        code('}');
        run = outer;
      } else {
        text += c;
        i += 1;
      }
    }
    i += q.length;
    run = run ? { text: run.text + text, dynamic: run.dynamic || dynamic } : { text, dynamic };
  };
  function code(until) {
    let depth = 0;
    while (i < src.length) {
      const c = src[i];
      if (src.startsWith('//', i)) {
        const e = src.indexOf('\n', i);
        i = e < 0 ? src.length : e;
      } else if (src.startsWith('/*', i)) {
        const e = src.indexOf('*/', i);
        i = e < 0 ? src.length : e + 2;
      } else if (c === "'" || c === '"') {
        literal(false);
      } else if (c === 'r' && (src[i + 1] === "'" || src[i + 1] === '"') && !/[A-Za-z0-9_$]/.test(src[i - 1] || '')) {
        i += 1;
        literal(true);
      } else {
        if (!/\s/.test(c)) flush();
        i += 1;
        if (until && c === '{') depth += 1;
        if (until && c === until) {
          if (!depth) return;
          depth -= 1;
        }
      }
    }
    flush();
  }
  code(null);
  return out;
}

function parseLayouts(src) {
  const layouts = {};
  const re = /ControlItem\(\s*'([^']+)'\s*,\s*'([^']+)'\s*,\s*'((?:[^'\\]|\\.)*)'\s*,\s*locked:\s*(true|false)\s*(?:,\s*visible:\s*(true|false)\s*)?,?\s*\)/g;
  for (const [, layout, id, label, locked, visible] of src.matchAll(re)) {
    const l = (layouts[layout] = layouts[layout] || { title: LAYOUT_TITLES[layout] || layout, items: [] });
    if (l.items.some((x) => x.id === id)) throw new Error(`duplicate ControlItem ${layout}/${id}`);
    // visible:false يعني مخفي افتراضياً، وغيابه ظاهر.
    l.items.push({ id, label: label.replace(/\\(.)/g, '$1'), locked: locked === 'true', ...(visible === 'false' ? { visible: false } : {}) });
  }
  return layouts;
}

function build(root = ROOT) {
  const layoutsFile = path.join(root, 'core', 'control_layouts.dart');
  const texts = new Map();
  for (const file of walk(root).sort()) {
    const rel = path.relative(root, file).replace(/\\/g, '/');
    if (SKIP.some((re) => re.test(rel))) continue;
    for (const raw of dartStrings(fs.readFileSync(file, 'utf8'))) {
      // الخادم يحد البديل بألف حرف، والمسافات الطرفية جزء من تركيب الجملة فلا يُعرض النص بدونها.
      if (!ARABIC.test(raw) || raw !== raw.trim() || raw.length > 1000 || texts.has(raw)) continue;
      const id = crypto.createHash('sha1').update(raw).digest('hex').slice(0, 12);
      texts.set(raw, { id, text: raw, group: groupOf(rel), file: `lib/${rel}` });
    }
  }
  return {
    layouts: fs.existsSync(layoutsFile) ? parseLayouts(fs.readFileSync(layoutsFile, 'utf8')) : {},
    texts: [...texts.values()].sort((a, b) => (a.group === b.group ? (a.text < b.text ? -1 : 1) : a.group < b.group ? -1 : 1)),
  };
}

if (require.main === module) {
  const c = build();
  // عنصر في كل سطر: فروقات git مقروءة والملف أصغر.
  const layouts = Object.entries(c.layouts).map(([id, l]) => `  ${JSON.stringify(id)}: ${JSON.stringify(l)}`).join(',\n');
  fs.writeFileSync(OUT, `{\n "layouts": {\n${layouts}\n },\n "texts": [\n${c.texts.map((t) => '  ' + JSON.stringify(t)).join(',\n')}\n ]\n}\n`);
  console.log(`layouts: ${Object.keys(c.layouts).length}, texts: ${c.texts.length}`);
}
module.exports = { build, parseLayouts, dartStrings, OUT };
