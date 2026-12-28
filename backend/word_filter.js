'use strict';
// الكلمات المحظورة: ما يكتبه المستخدم يُفحص هنا في الخادم، ولكل مكان قراره (words.* في مركز التحكم).
const { routePath } = require('./user_actions');

const MARKS = '\\u0610-\\u061a\\u064b-\\u065f\\u0670\\u0640';
// ما يُحشر بين الحروف للتحايل: تشكيل وتطويل ونقاط وشرطات. المسافة ليست منها حتى لا تلتصق كلمتان.
const GAP = `[${MARKS}._*\\-]*`;
const SAME = { ا: 'اأإآٱ', ي: 'يىئ', ه: 'هة', و: 'وؤ', ك: 'كگ' };
const BASE = Object.fromEntries(Object.entries(SAME).flatMap(([b, all]) => [...all].map((c) => [c, b])));
const MAX_WORDS = 500;

const PLACES = {
  chat: { label: 'رسائل المحادثات', fields: ['text', 'note', 'address'], re: /^\/api\/(chats(\/direct|\/[^/]+\/messages)?|requests\/cart|me\/debts|business\/[^/]+\/debts|debts\/[^/]+\/(pay|entries\/[^/]+\/dispute))$/ },
  comments: { label: 'التعليقات', fields: ['text'], re: /^\/api\/(listings\/[^/]+\/comments|comments\/[^/]+)$/ },
  listings: { label: 'عناوين الإعلانات وأوصافها', fields: ['title', 'description', 'menu', 'sections'], re: /^\/api\/(listings(\/[^/]+)?|business\/[^/]+\/sections)$/ },
  profile: { label: 'أسماء المستخدمين ونبذاتهم', fields: ['name', 'bio'], re: /^\/api\/me\/profile$/ },
  jobs: { label: 'الوظائف والسير الذاتية', fields: ['title', 'company', 'description', 'message', 'fullName', 'headline', 'summary'], re: /^\/api\/(jobs(\/[^/]+(\/apply)?)?|me\/cvs(\/[^/]+)?|candidates\/[^/]+\/invite)$/ },
};

const wordsOf = (raw) => [...new Set(String(raw || '').split(/[\n,،]+/).map((w) => w.replace(new RegExp(`[${MARKS}]`, 'g'), '').replace(/\s+/g, ' ').trim()).filter((w) => /[\p{L}\p{N}]/u.test(w)))];
/** سبب رفض القائمة، أو undefined. */
function listError(raw) {
  const w = wordsOf(raw);
  if (w.length > MAX_WORDS) return `الحد الأعلى ${MAX_WORDS} كلمة أو عبارة.`;
  const short = w.find((x) => [...x].length < 2);
  return short ? `«${short}» قصيرة جداً، وستمنع كلاماً عادياً.` : undefined;
}

function pattern(word) {
  const one = (part) => {
    // الحرف المكرر يُطابق بأي عدد، فيُختصر أولاً حتى لا يتداخل النمط مع نفسه.
    const chars = [...part.toLowerCase().replace(/[._*\-]/g, '')].map((c) => BASE[c] || c).filter((c, i, a) => c !== a[i - 1]);
    return chars.map((c) => (SAME[c] ? `[${SAME[c]}]+` : `${c.replace(/[.*+?^${}()|[\]\\/-]/g, '\\$&')}+`)).join(GAP);
  };
  return word.split(' ').map(one).join('[\\s._*\\-]+');
}

let cached = { raw: null, re: null, words: [] };
function compile(raw) {
  if (cached.raw === raw) return cached;
  const words = wordsOf(raw).slice(0, MAX_WORDS);
  const body = words.map(pattern).sort((a, b) => b.length - a.length).join('|');
  // قبل الكلمة قد تأتي: و، ف، ب، ل، ك، ال، يا الملتصقة. وبعدها نهاية كلمة.
  const re = body ? new RegExp(`(?<![\\p{L}\\p{N}])(?:[وف]?(?:[بلك]?ال|لل|[بلك])?)(${body})[${MARKS}]*(?![\\p{L}\\p{N}${MARKS}])`, 'giu') : null;
  cached = { raw, re, words };
  return cached;
}

/** الكلمات المطابقة في النص، والنص بعد إخفائها. */
function scan(raw, text) {
  const { re } = compile(raw);
  const hits = [];
  if (!re || typeof text !== 'string' || !text) return { hits, masked: text };
  const masked = text.replace(re, (all) => {
    hits.push(all);
    return '*'.repeat(Math.min(12, [...all].length));
  });
  return { hits, masked };
}

/** يفحص الطلب. يعيد null أو { place, action, hits, excerpt }، ويستبدل النص في الطلب عند الإخفاء. */
function inspect({ control, method, path, body }) {
  if (!['POST', 'PATCH', 'PUT'].includes(method) || !body || typeof body !== 'object') return null;
  const p = routePath(path);
  const place = Object.keys(PLACES).find((k) => PLACES[k].re.test(p));
  if (!place) return null;
  const action = control.get(`words.${place}`);
  if (action === 'off') return null;
  const raw = control.get('words.list');
  const hits = [];
  let excerpt = '';
  // القوائم المتداخلة (مكونات الصنف وأقسام المتجر) تُفحص نصوصها كلها.
  const visit = (box, key, depth) => {
    const v = box[key];
    if (v && typeof v === 'object') {
      if (depth < 6) for (const k of Object.keys(v)) visit(v, k, depth + 1);
      return;
    }
    const r = scan(raw, v);
    if (!r.hits.length) return;
    hits.push(...r.hits);
    if (!excerpt) excerpt = String(v).replace(/\s+/g, ' ').trim().slice(0, 200);
    if (action === 'mask') box[key] = r.masked;
  };
  for (const f of PLACES[place].fields) visit(body, f, 0);
  return hits.length ? { place, action, hits: [...new Set(hits)].slice(0, 5), excerpt } : null;
}

module.exports = { PLACES, inspect, scan, wordsOf, listError };
