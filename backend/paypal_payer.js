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
  const city = text(user.city, 60);
  if (city) out.address.admin_area_2 = city;
  const digits = String(user.phone || '').replace(/\D/g, '');
  const national = digits.startsWith(dial) ? digits.slice(dial.length) : '';
  if (/^\d{4,14}$/.test(national)) out.phone = { phone_type: 'MOBILE', phone_number: { national_number: national } };
  return out;
}

module.exports = { payerOf };
