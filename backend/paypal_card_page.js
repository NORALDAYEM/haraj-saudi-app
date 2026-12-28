'use strict';
// صفحة الدفع بالبطاقة: زر البطاقة الرسمي من PayPal داخل صفحة الخادم، فلا يظهر تسجيل الدخول ولو كان
// الجوال مسجلاً في PayPal. بيانات البطاقة تُكتب في إطار PayPal نفسه ولا تصل إلى هذا الخادم.
// إن لم يتح PayPal البطاقة لهذا المشتري يظهر السبب مع زر الدفع بالحساب، وإن تعذّر تحميل الزر تُفتح صفحة PayPal المعتادة.

const esc = (v) => String(v == null ? '' : v).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
/** قيمة داخل script: لا تستطيع إغلاق الوسم. */
const js = (v) => JSON.stringify(v).replace(/</g, '\\u003c').replace(/[\u2028\u2029]/g, ' ');

function cardPageHeaders(nonce) {
  const pp = 'https://*.paypal.com https://*.paypalobjects.com';
  return {
    'Content-Security-Policy': [
      "default-src 'none'", `script-src 'nonce-${nonce}' ${pp}`, "style-src 'unsafe-inline'", 'img-src https: data:', `font-src ${pp}`,
      `connect-src ${pp}`, `frame-src ${pp}`, `child-src ${pp}`, "base-uri 'none'", "form-action 'none'", "frame-ancestors 'none'",
    ].join('; '),
    // PayPal يحتاج اسم الموقع، ونافذة تحقق البنك تحتاج الرجوع إلى هذه الصفحة.
    'Referrer-Policy': 'strict-origin-when-cross-origin',
    'Cross-Origin-Opener-Policy': 'same-origin-allow-popups',
    'Cache-Control': 'no-store',
    'X-Robots-Tag': 'noindex, nofollow',
    'Content-Type': 'text/html; charset=utf-8',
  };
}

function cardPage({ order, clientId, nonce, sar, locale }) {
  const id = encodeURIComponent(order.orderId);
  const sdk = `https://www.paypal.com/sdk/js?${new URLSearchParams({ 'client-id': clientId, currency: 'USD', intent: 'capture', components: 'buttons', 'enable-funding': 'card', ...(locale ? { locale } : {}) })}`;
  return `<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>الدفع بالبطاقة</title>
  <style>
    * { box-sizing: border-box; }
    body { margin: 0; font-family: Tahoma, Arial, sans-serif; background: #f3f6f8; color: #1f2937; padding: 20px 14px 40px; }
    main { max-width: 460px; margin: 0 auto; background: #fff; border-radius: 18px; padding: 22px 18px; box-shadow: 0 4px 16px rgba(0,0,0,.08); }
    h1 { font-size: 20px; margin: 0 0 14px; text-align: center; }
    .sum { background: #f0fdf4; border: 1px solid #bbf7d0; border-radius: 14px; padding: 14px; margin-bottom: 18px; display: flex; justify-content: space-between; align-items: center; gap: 10px; }
    .sum b { font-size: 18px; color: #14532d; }
    .sum small { display: block; color: #4b5563; margin-top: 4px; }
    .note { text-align: center; color: #4b5563; font-size: 14px; line-height: 1.8; margin: 12px 0; }
    .err { color: #b91c1c; }
    a { display: block; text-align: center; padding: 14px; border-radius: 14px; text-decoration: none; font-weight: bold; margin-top: 10px; }
    .other { color: #14532d; border: 1px solid #14532d; }
    .back { background: #14532d; color: #fff; }
    .cancel { color: #6b7280; font-weight: normal; }
    [hidden] { display: none; }
  </style>
</head>
<body>
  <main>
    <h1>حراج السعودية</h1>
    <div class="sum"><div><b>${Number(order.coins) || 0} عملة</b><small>${esc(sar)} ر.س</small></div><b dir="ltr">$${esc(order.amount)}</b></div>
    <p class="note" id="note" role="status">جارٍ تجهيز الدفع بالبطاقة…</p>
    <div id="card"></div>
    <a class="back" id="back" href="/paypal/return?token=${id}" hidden>العودة إلى التطبيق</a>
    <a class="other" id="other" href="${esc(order.approveUrl)}">الدفع بحساب PayPal</a>
    <a class="cancel" id="cancel" href="/paypal/cancel?token=${id}">إلغاء والعودة إلى التطبيق</a>
  </main>
  <script nonce="${nonce}">
    var order = ${js({ id: order.orderId, url: order.approveUrl, done: `/paypal/return?token=${id}` })};
    var el = function (id) { return document.getElementById(id); };
    var say = function (text, bad) { el('note').textContent = text; el('note').className = bad ? 'note err' : 'note'; };
    var left = false;
    function usual() { if (!left) { left = true; location.replace(order.url); } }
    function start() {
      if (left) return;
      if (!window.paypal || !window.paypal.Buttons) return usual();
      try {
        var button = window.paypal.Buttons({
          fundingSource: window.paypal.FUNDING.CARD,
          style: { shape: 'pill', height: 50 },
          createOrder: function () { return order.id; },
          onApprove: function () {
            say('جارٍ تأكيد الدفع…');
            el('card').hidden = el('other').hidden = el('cancel').hidden = true;
            el('back').hidden = false;
            location.href = order.done;
          },
          onCancel: function () { say('لم يكتمل الدفع. يمكنك المحاولة مرة أخرى.'); },
          onError: function () { say('تعذّر الدفع بهذه البطاقة. راجع بياناتها أو جرّب وسيلة أخرى.', true); }
        });
        if (!button.isEligible()) {
          clearTimeout(timer);
          return say('PayPal لا يتيح الدفع بالبطاقة دون حساب في دولتك. ادفع بحساب PayPal من الزر أدناه.', true);
        }
        button.render('#card').then(function () {
          clearTimeout(timer);
          say('اضغط زر البطاقة واكتب بياناتها. لا تحتاج إلى حساب PayPal.');
        }, usual);
      } catch (e) { usual(); }
    }
    var timer = setTimeout(usual, 20000);
    var s = document.createElement('script');
    s.src = ${js(sdk)};
    s.nonce = ${js(nonce)};
    s.setAttribute('data-csp-nonce', ${js(nonce)});
    s.onload = start;
    s.onerror = usual;
    document.head.appendChild(s);
  </script>
</body>
</html>`;
}

module.exports = { cardPage, cardPageHeaders };
