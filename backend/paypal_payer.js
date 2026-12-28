'use strict';
// بيانات المشتري المرسلة إلى PayPal لتعبئة صفحة الدفع: ما يخص صاحب الجلسة وحده، وما كان صالحاً منها فقط.
const COUNTRIES = require('./countries.json');
const DIAL = new Map(COUNTRIES.map((c) => [c.iso, String(c.dial).replace(/\D/g, '')]));

const text = (v, max) => String(v || '').replace(/[\u0000-\u001f<>]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max);

/** يعيد حقول payment_source.paypal المعروفة عن المستخدم، أو كائناً فارغاً. */
function payerOf(user) {
  if (!user) return {};
  const out = {};
  // الاسم من كلمتين فأكثر؛ الكلمة الواحدة غالباً لقب، وPayPal يشترط اسم العائلة.
  const words = text(user.name, 120).split(' ').filter(Boolean);
  if (words.length > 1) out.name = { given_name: words[0], surname: words.slice(1).join(' ') };
  const country = String(user.country || '').toUpperCase();
  const dial = DIAL.get(country);
  if (!dial) return out;
  // PayPal يستخدم C2 للصين.
  out.address = { country_code: country === 'CN' ? 'C2' : country };
  // عنوان الموقع يُستخدم داخل دولة الحساب فقط، حتى لا تختلط مدينة دولة برمز دولة أخرى.
  const at = user.payAddress && user.payAddress.country === country ? user.payAddress : {};
  const put = (k, v) => {
    if (v) out.address[k] = v;
  };
  put('address_line_1', text(at.street, 120));
  put('admin_area_2', text(at.city || user.city, 60));
  put('admin_area_1', text(at.region, 60));
  put('postal_code', /^[A-Za-z0-9][A-Za-z0-9 -]{2,9}$/.test(at.postal || '') ? at.postal : '');
  const digits = String(user.phone || '').replace(/\D/g, '');
  const national = digits.startsWith(dial) ? digits.slice(dial.length) : '';
  if (/^\d{4,14}$/.test(national)) out.phone = { phone_type: 'MOBILE', phone_number: { national_number: national } };
  return out;
}

// الدول التي يعرض لها PayPal صفحته بالعربية (sdk-constants). العربية بلا دولة تعني عنده مصر، فلا بد من ذكرها.
const ARABIC = new Set(['SA', 'AE', 'BH', 'DZ', 'EG', 'JO', 'KW', 'MA', 'OM', 'QA', 'TN', 'YE']);

/** لغة صفحة الدفع مع دولة المشتري مثل ar_KW، أو فارغ إن كانت دولته خارج القائمة. */
const localeOf = (country) => (ARABIC.has(String(country || '').toUpperCase()) ? `ar_${String(country).toUpperCase()}` : '');

const WAIT_MS = 4000;
const near = (a, b) => Math.abs(a.lat - b.lat) < 0.002 && Math.abs(a.lng - b.lng) < 0.002;
const point = (l) => {
  const lat = Number(l && l.lat);
  const lng = Number(l && l.lng);
  return l && l.lat != null && l.lng != null && Math.abs(lat) <= 90 && Math.abs(lng) <= 180 ? { lat, lng } : null;
};

/**
 * يحفظ في حساب المشتري عنوان موقعه (الدولة والمنطقة والمدينة والرمز البريدي والشارع) بالإنجليزية كما تطلبه صفحة الدفع.
 * الموقع من الطلب، وإلا آخر موقع محفوظ. لا يؤخر الدفع أكثر من أربع ثوانٍ ولا يفشله.
 */
async function locatePayer(user, sent, reverse) {
  const at = point(sent) || point(user.location) || point(user.liveLocation);
  if (!at || (user.payAddress && near(user.payAddress, at))) return false;
  let timer;
  const a = await Promise.race([
    Promise.resolve(reverse(at.lat, at.lng, 'en')).catch(() => null),
    new Promise((r) => { timer = setTimeout(() => r(null), WAIT_MS); }),
  ]);
  clearTimeout(timer);
  if (!a || !a.country) return false;
  const country = String(a.country).toUpperCase();
  user.payAddress = {
    country,
    region: text(['US', 'CA'].includes(country) ? a.regionCode : a.region, 60),
    city: text(a.city, 60),
    postal: text(a.postal, 12),
    street: text([a.street, a.district].filter(Boolean).join(', '), 120),
    lat: Math.round(at.lat * 1e5) / 1e5,
    lng: Math.round(at.lng * 1e5) / 1e5,
    at: new Date().toISOString(),
  };
  return true;
}

module.exports = { payerOf, locatePayer, localeOf };
