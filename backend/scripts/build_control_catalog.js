'use strict';
// يبني control_catalog.json من كود تطبيق المستخدمين: عناصر الواجهة القابلة للترتيب، وكل النصوص العربية الثابتة.
// التشغيل: node scripts/build_control_catalog.js   (اختبار يتأكد أن الكتالوج محدّث).
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const ROOT = path.join(__dirname, '..', '..', 'lib');
const OUT = path.join(__dirname, '..', 'control_catalog.json');
const FINE_OUT = path.join(__dirname, '..', 'fine_look.json');
const SKIP = [/^core\/(countries|geo|control_layouts|fine_look)\.dart$/, /^features\/moderation(\/|\.dart$)/, /^features\/live_edit\.dart$/];
const ARABIC = /[\u0600-\u06FF]/;

const LAYOUT_TITLES = {
  'home.sections': 'أقسام الصفحة الرئيسية',
  'nav.tabs': 'أزرار التنقل السفلي',
  'profile.tiles': 'مربعات حسابي',
  'profile.menu': 'قائمة حسابي',
  'listing.ownerActions': 'إجراءات صاحب الإعلان',
  'details.sections': 'أقسام صفحة الإعلان',
  'details.actions': 'أزرار أسفل صفحة الإعلان',
  'add.fields': 'خانات «إضافة إعلان»',
  'jobs.tabs': 'تبويبات الوظائف',
  'support.items': 'خيارات الدعم الفني',
  'track.sections': 'أجزاء شاشة التتبع',
  'ride.sections': 'أجزاء شاشة طلب السيارة',
  'job.parts': 'بطاقة الرحلة عند السائق والمندوب',
  'order.parts': 'بطاقة طلب المتجر',
  'trip.parts': 'بطاقة طلب السيارة',
  'map.buttons': 'أزرار الخرائط',
  'login.sections': 'أجزاء شاشة الدخول',
  'login.quick': 'الأزرار الدائرية في شاشة الدخول',
  'auction.sections': 'أجزاء صفحة المزاد',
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
const NOTICE_GROUP = 'الإشعارات';
const ERROR_GROUP = 'رسائل الخطأ من الخادم';
const groupOf = (file) => (GROUPS.find(([re]) => re.test(file)) || [null, 'عام'])[1];

function walk(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((d) =>
    d.isDirectory() ? walk(path.join(dir, d.name)) : d.name.endsWith('.dart') ? [path.join(dir, d.name)] : [],
  );
}

const ESC = { n: '\n', t: '\t', r: '\r', b: '\b', f: '\f', v: '\v' };

// اسم القيمة المتغيرة كما يراه المسؤول داخل النص، مثل {الاسم}. أول نمط يطابق آخر معرّف في التعبير.
const VAR_NAMES = [
  [/phone/i, 'الجوال'],
  [/reason|note|comment/i, 'الملاحظة'],
  [/company|businessName/i, 'الجهة'],
  [/who|name|seller|sender|driver|buyer|winner|user/i, 'الاسم'],
  [/title|subject/i, 'العنوان'],
  [/label|text/i, 'النص'],
  [/city|region|district|place|address/i, 'المكان'],
  [/km|distance|meters/i, 'المسافة'],
  [/sec|minute|hour|day|time|duration|date|ago/i, 'المدة'],
  [/price|cost|amount|bid|sar|fee|due|total|salary/i, 'المبلغ'],
  [/coin|balance/i, 'العملات'],
  [/count|length|num|max|min|size|limit|left|remaining|percent/i, 'العدد'],
];
function varName(expr, used) {
  const words = expr.replace(/(['"`])(?:\\.|(?!\1).)*\1/g, '').match(/[A-Za-z_][A-Za-z0-9_]*/g) || [];
  const skip = /^(st|widget|context|this|toStringAsFixed|toString|slice|join|get|control|str|String|Number|const|null|true|false|if|for|final|in)$/;
  const last = words.filter((w) => !skip.test(w)).reverse();
  let base = 'قيمة';
  for (const w of last) {
    const hit = VAR_NAMES.find(([re]) => re.test(w));
    if (hit) {
      base = hit[1];
      break;
    }
  }
  let name = base;
  for (let i = 2; used.includes(name); i++) name = `${base} ${i}`;
  used.push(name);
  return name;
}

/**
 * يقرأ نصوص الكود حرفاً حرفاً (يتخطى التعليقات)، ويضم النصوص المتجاورة كما يفعل مترجم Dart.
 * النص الذي فيه متغير يصبح قالباً: ‎`لديك {العدد} رسالة`‎ مع أسماء متغيراته في vars.
 * js: يقرأ قوالب JavaScript، وstop يوقف القراءة عند نهاية التعبير الذي بدأ من start.
 */
function scanTexts(src, { js = false, start = 0, stop = '' } = {}) {
  let out = [];
  let i = start;
  let run = null; // { text, vars }
  let joined = false; // نص موصول بعلامة + لا يصل كاملاً لمن يعرضه، فلا يفيد تعديله.
  const flush = () => {
    if (run) {
      if (js && joined && ARABIC.test(run.text)) throw new Error(`اكتب النص كقالب واحد بدل الوصل بعلامة +: ${run.text}`);
      out.push(run);
    }
    run = null;
    joined = false;
  };
  const literal = (raw) => {
    const q = ["'''", '"""'].find((x) => src.startsWith(x, i)) || src[i];
    const plain = js && q !== '`';
    i += q.length;
    let text = '';
    const vars = run ? run.vars : [];
    let nested = [];
    const placeholder = (expr) => {
      // متغيران متلاصقان لا يمكن التفريق بينهما عند المطابقة، فيصبحان واحداً.
      if (vars.length && /\{[^{}]+\}$/.test((run ? run.text : '') + text)) return;
      text += `{${varName(expr, vars)}}`;
    };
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
      } else if (c === '$' && !raw && !plain && (!js || src[i + 1] === '{')) {
        i += 1;
        if (src[i] !== '{') {
          const id = /^[A-Za-z_][A-Za-z0-9_]*/.exec(src.slice(i, i + 80));
          i += id ? id[0].length : 0;
          placeholder(id ? id[0] : '');
          continue;
        }
        // تعبير داخل النص: قد يحوي نصوصاً أخرى، فتُقرأ مستقلة ويُتخطى حتى قوس الإغلاق.
        const outer = [run, joined, out];
        run = null;
        joined = false;
        out = [];
        i += 1;
        const from = i;
        code('}');
        nested = nested.concat(out);
        [run, joined, out] = outer;
        placeholder(src.slice(from, i - 1));
      } else {
        text += c;
        i += 1;
      }
    }
    i += q.length;
    // النص الداخلي يُعرض وحده فقط إذا كان هو كل النص الخارجي؛ وإلا فهو جزء من قيمة متغيرة.
    if (!text.replace(/\{[^{}]+\}/g, '').trim()) out.push(...nested);
    run = run ? { text: run.text + text, vars } : { text, vars };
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
      } else if (c === "'" || c === '"' || (js && c === '`')) {
        if (js) {
          const plus = joined;
          flush();
          joined = plus;
        }
        literal(false);
      } else if (!js && c === 'r' && (src[i + 1] === "'" || src[i + 1] === '"') && !/[A-Za-z0-9_$]/.test(src[i - 1] || '')) {
        i += 1;
        literal(true);
      } else {
        if (!/\s/.test(c)) {
          if (js && c === '+' && run) joined = true;
          flush();
          joined = js && c === '+';
        }
        if (until && !depth && until.includes(c)) {
          i += 1;
          return;
        }
        i += 1;
        if (until && '{[('.includes(c)) depth += 1;
        if (until && '}])'.includes(c)) depth -= 1;
      }
    }
    flush();
  }
  code(stop || null);
  flush();
  return out;
}
/** النصوص الثابتة فقط. */
const dartStrings = (src) => scanTexts(src).filter((t) => !t.vars.length).map((t) => t.text);

// ملفات الخادم التي يصل نصها للمستخدم. رسائل صفحات الإدارة نفسها خارجها.
const SERVER_FILES = ['admin', 'badges', 'blocks', 'chat_threads', 'comments', 'country_rules', 'database', 'extras', 'handover', 'ids', 'jobs', 'maps', 'marketplace', 'monitor', 'ops', 'partners', 'privacy', 'push', 'ride_pricing', 'server', 'social', 'user_actions'];
/** نصوص الإشعارات (عنوان ونص كل notify، وما بعد تعليق «نصوص إشعارات») ورسائل الخطأ في كود الخادم. */
function serverTexts(src) {
  const notices = [];
  for (const m of src.matchAll(/notify\(\{|\/\/ نصوص إشعارات[^\n]*\n[^=\n]*=\s*\{/g)) notices.push(...scanTexts(src, { js: true, start: m.index + m[0].length, stop: '}' }));
  const errors = [];
  for (const m of src.matchAll(/\berror: /g)) errors.push(...scanTexts(src, { js: true, start: m.index + m[0].length, stop: ',}' }));
  return { notices, errors };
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

/** خانات المظهر الدقيقة وشاشاته من core/fine_look.dart. */
function parseFine(src) {
  const items = [];
  for (const [, key, type, label, group, section, preview, rest] of src.matchAll(
    /FineItem\('(\w+)', '([npcbs])', '([^']+)', '(\w+)', '([^']+)', '(\w+)'(?:, (.*))?\),$/gm,
  )) {
    if (items.some((x) => x.key === key)) throw new Error(`duplicate FineItem ${key}`);
    const x = Object.fromEntries([...(rest || '').matchAll(/(\w+): ([\w.]+)/g)].map(([, k, v]) => [k, v]));
    items.push({
      key, type, label, group, section, preview,
      ...(type === 's' ? { options: Object.fromEntries(rest.match(/options: '([^']+)'/)[1].split('|').map((o) => o.split(':'))) } : {}),
      ...(type === 'b' ? { def: x.on !== 'false' } : {}),
      ...(type === 'n' || type === 'p' ? { def: Number(x.def), min: Number(x.min), max: Number(x.max), step: Number(x.step) } : {}),
    });
  }
  const pages = [...src.matchAll(/FinePage\('(\w+)', '([^']+)', '(\w+)'\),/g)].map(([, id, label, preview]) => ({ id, label, preview }));
  return { items, pages };
}
const readFine = (root = ROOT) => parseFine(fs.readFileSync(path.join(root, 'core', 'fine_look.dart'), 'utf8'));

function build(root = ROOT) {
  const layoutsFile = path.join(root, 'core', 'control_layouts.dart');
  const texts = new Map();
  /** [server]: يظهر النص من الخادم (إشعار أو خطأ). النص نفسه في الجهتين عنصر واحد يُستبدل فيهما. */
  const add = ({ text: raw, vars }, group, file, server) => {
    // الخادم يحد البديل بألف حرف، والمسافات الطرفية جزء من تركيب الجملة فلا يُعرض النص بدونها.
    if (!ARABIC.test(raw) || raw !== raw.trim() || raw.length > 1000) return;
    if (vars.length) {
      const fixed = vars.reduce((t, v) => t.replace(`{${v}}`, ''), raw);
      // قالب بلا كلمات كافية قد يطابق نصوصاً لا علاقة له بها، والقوس الحرفي يلتبس باسم المتغير.
      if ((fixed.match(/[\u0621-\u064A]/g) || []).length < 3 || /[{}]/.test(fixed)) return;
    }
    const old = texts.get(raw);
    if (old) {
      if (server) old.server = true;
      return;
    }
    const id = crypto.createHash('sha1').update(raw).digest('hex').slice(0, 12);
    texts.set(raw, { id, text: raw, group, file, ...(vars.length ? { vars } : {}), ...(server ? { server: true, app: false } : {}) });
  };
  for (const file of walk(root).sort()) {
    const rel = path.relative(root, file).replace(/\\/g, '/');
    if (SKIP.some((re) => re.test(rel))) continue;
    for (const t of scanTexts(fs.readFileSync(file, 'utf8'))) add(t, groupOf(rel), `lib/${rel}`, false);
  }
  const server = SERVER_FILES.map((name) => [name, serverTexts(fs.readFileSync(path.join(__dirname, '..', `${name}.js`), 'utf8'))]);
  for (const [name, t] of server) for (const x of t.notices) add(x, NOTICE_GROUP, `backend/${name}.js`, true);
  for (const [name, t] of server) for (const x of t.errors) add(x, ERROR_GROUP, `backend/${name}.js`, true);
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
  const fine = readFine();
  const rows = (list) => list.map((x) => '  ' + JSON.stringify(x)).join(',\n');
  fs.writeFileSync(FINE_OUT, `{\n "items": [\n${rows(fine.items)}\n ],\n "pages": [\n${rows(fine.pages)}\n ]\n}\n`);
  console.log(`fine: ${fine.items.length}, layouts: ${Object.keys(c.layouts).length}, texts: ${c.texts.length}`);
}
module.exports = { build, readFine, FINE_OUT, parseLayouts, dartStrings, scanTexts, serverTexts, OUT };
