const express = require('express');
const cors = require('cors');

const app = express();
app.use(cors());
app.use(express.json());

const PORT = process.env.PORT || 3000;
const PAYPAL_MODE = (process.env.PAYPAL_MODE || 'sandbox').toLowerCase() === 'live' ? 'live' : 'sandbox';
const PAYPAL_CLIENT_ID = process.env.PAYPAL_CLIENT_ID || '';
const PAYPAL_CLIENT_SECRET = process.env.PAYPAL_CLIENT_SECRET || '';
const PAYPAL_BASE_URL = PAYPAL_MODE === 'live' ? 'https://api-m.paypal.com' : 'https://api-m.sandbox.paypal.com';

const COIN_PACKAGES = {
  50: { coins: 50, amount: '5.00', currency: 'USD' },
  150: { coins: 150, amount: '13.00', currency: 'USD' },
  400: { coins: 400, amount: '32.00', currency: 'USD' },
  1000: { coins: 1000, amount: '72.00', currency: 'USD' },
};

const capturedOrders = new Map();
const createdOrders = new Map();

function isConfigured() {
  return Boolean(PAYPAL_CLIENT_ID && PAYPAL_CLIENT_SECRET);
}

function getBaseUrl(req) {
  if (process.env.PUBLIC_BASE_URL) {
    return process.env.PUBLIC_BASE_URL.replace(/\/+$/, '');
  }
  const proto = req.headers['x-forwarded-proto'] || req.protocol || 'http';
  return `${proto}://${req.get('host')}`;
}

async function getAccessToken() {
  const auth = Buffer.from(`${PAYPAL_CLIENT_ID}:${PAYPAL_CLIENT_SECRET}`).toString('base64');
  const res = await fetch(`${PAYPAL_BASE_URL}/v1/oauth2/token`, {
    method: 'POST',
    headers: {
      Authorization: `Basic ${auth}`,
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: 'grant_type=client_credentials',
  });
  if (!res.ok) {
    const errText = await res.text();
    throw new Error(`PayPal OAuth failed (${res.status}): ${errText}`);
  }
  const data = await res.json();
  return data.access_token;
}

app.get('/health', (req, res) => {
  res.json({
    ok: true,
    mode: PAYPAL_MODE,
    paypalConfigured: isConfigured(),
  });
});

app.post('/api/paypal/create-order', async (req, res) => {
  try {
    if (!isConfigured()) {
      return res.status(503).json({
        error: 'PayPal credentials are not configured on the server.',
      });
    }
    const requestedCoins = Number(req.body && req.body.coins);
    const pkg = COIN_PACKAGES[requestedCoins];
    if (!pkg) {
      return res.status(400).json({
        error: 'Invalid coin package. Allowed packages: 50, 150, 400, 1000.',
      });
    }

    const token = await getAccessToken();
    const baseUrl = getBaseUrl(req);
    const orderRes = await fetch(`${PAYPAL_BASE_URL}/v2/checkout/orders`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        intent: 'CAPTURE',
        purchase_units: [
          {
            custom_id: `coins_${pkg.coins}`,
            description: `شحن ${pkg.coins} عملة في تطبيق حراج السعودية`,
            amount: {
              currency_code: pkg.currency,
              value: pkg.amount,
            },
          },
        ],
        application_context: {
          brand_name: 'حراج السعودية',
          locale: 'ar-SA',
          user_action: 'PAY_NOW',
          return_url: `${baseUrl}/paypal/return`,
          cancel_url: `${baseUrl}/paypal/cancel`,
        },
      }),
    });

    const data = await orderRes.json();
    if (!orderRes.ok) {
      return res.status(orderRes.status).json({
        error: data.message || 'Failed to create PayPal order',
        details: data,
      });
    }

    const approveLink = Array.isArray(data.links)
      ? data.links.find((l) => l.rel === 'approve')
      : null;

    if (!approveLink || !approveLink.href) {
      return res.status(502).json({
        error: 'PayPal did not return an approveUrl.',
      });
    }

    createdOrders.set(data.id, {
      coins: pkg.coins,
      amount: pkg.amount,
      currency: pkg.currency,
    });

    return res.json({
      orderId: data.id,
      approveUrl: approveLink.href,
      coins: pkg.coins,
      amount: pkg.amount,
      currency: pkg.currency,
    });
  } catch (err) {
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
});

app.post('/api/paypal/capture-order', async (req, res) => {
  try {
    if (!isConfigured()) {
      return res.status(503).json({
        error: 'PayPal credentials are not configured on the server.',
      });
    }
    const orderId = String((req.body && req.body.orderId) || '').trim();
    if (!orderId) {
      return res.status(400).json({ error: 'orderId is required.' });
    }

    if (capturedOrders.has(orderId)) {
      const existing = capturedOrders.get(orderId);
      return res.status(409).json({
        error: 'Order already captured and credited.',
        alreadyCaptured: true,
        orderId,
        coins: existing.coins,
      });
    }

    const token = await getAccessToken();
    const captureRes = await fetch(
      `${PAYPAL_BASE_URL}/v2/checkout/orders/${encodeURIComponent(orderId)}/capture`,
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${token}`,
          'Content-Type': 'application/json',
        },
      }
    );

    const data = await captureRes.json();
    if (!captureRes.ok) {
      return res.status(captureRes.status).json({
        error: data.message || 'Failed to capture PayPal order',
        details: data,
      });
    }

    if (data.status !== 'COMPLETED') {
      return res.status(400).json({
        error: `Order status is ${data.status}, not COMPLETED.`,
        status: data.status,
      });
    }

    const meta = createdOrders.get(orderId);
    let coins = meta ? meta.coins : 0;
    if (!coins) {
      const customId =
        data.purchase_units &&
        data.purchase_units[0] &&
        data.purchase_units[0].payments &&
        data.purchase_units[0].payments.captures &&
        data.purchase_units[0].payments.captures[0] &&
        data.purchase_units[0].payments.captures[0].custom_id;
      if (typeof customId === 'string' && customId.startsWith('coins_')) {
        const parsed = Number(customId.replace('coins_', ''));
        if (COIN_PACKAGES[parsed]) coins = COIN_PACKAGES[parsed].coins;
      }
    }

    capturedOrders.set(orderId, { coins, capturedAt: new Date().toISOString() });

    return res.json({
      ok: true,
      status: 'COMPLETED',
      orderId,
      coins,
    });
  } catch (err) {
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
});

app.get('/paypal/return', (req, res) => {
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  res.send(`<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>تمت الموافقة على الدفع</title>
  <style>
    body { font-family: Tahoma, Arial, sans-serif; background: #f3f6f8; text-align: center; padding: 48px 20px; color: #1f2937; }
    .card { max-width: 420px; margin: 0 auto; background: #fff; border-radius: 16px; padding: 32px 24px; box-shadow: 0 4px 16px rgba(0,0,0,0.08); }
    h1 { color: #15803d; font-size: 22px; margin-bottom: 12px; }
    p { line-height: 1.7; font-size: 15px; }
  </style>
</head>
<body>
  <div class="card">
    <h1>تمت الموافقة على عملية الدفع</h1>
    <p>يرجى العودة الآن إلى تطبيق <strong>حراج السعودية</strong> والضغط على زر <strong>«تأكيد واستلام العملات»</strong> لإتمام التحقق وإضافة العملات إلى رصيدك.</p>
  </div>
</body>
</html>`);
});

app.get('/paypal/cancel', (req, res) => {
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  res.send(`<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>تم إلغاء عملية الدفع</title>
  <style>
    body { font-family: Tahoma, Arial, sans-serif; background: #f3f6f8; text-align: center; padding: 48px 20px; color: #1f2937; }
    .card { max-width: 420px; margin: 0 auto; background: #fff; border-radius: 16px; padding: 32px 24px; box-shadow: 0 4px 16px rgba(0,0,0,0.08); }
    h1 { color: #b91c1c; font-size: 22px; margin-bottom: 12px; }
    p { line-height: 1.7; font-size: 15px; }
  </style>
</head>
<body>
  <div class="card">
    <h1>تم إلغاء عملية الدفع</h1>
    <p>لم يتم خصم أي مبلغ. يمكنك العودة إلى تطبيق <strong>حراج السعودية</strong> والمحاولة مرة أخرى في أي وقت.</p>
  </div>
</body>
</html>`);
});

app.listen(PORT, () => {
  console.log(`PayPal backend listening on port ${PORT} (mode: ${PAYPAL_MODE})`);
});
