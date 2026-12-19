const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const rateLimit = require('express-rate-limit');

const PORT = Number(process.env.PORT) || 3000;
const PAYPAL_MODE = (process.env.PAYPAL_MODE || 'sandbox').toLowerCase() === 'live' ? 'live' : 'sandbox';
const PAYPAL_CLIENT_ID = process.env.PAYPAL_CLIENT_ID || '';
const PAYPAL_CLIENT_SECRET = process.env.PAYPAL_CLIENT_SECRET || '';
const PAYPAL_WEBHOOK_ID = process.env.PAYPAL_WEBHOOK_ID || '';
const PAYPAL_BASE_URL =
  PAYPAL_MODE === 'live' ? 'https://api-m.paypal.com' : 'https://api-m.sandbox.paypal.com';

const APP_API_KEY = process.env.APP_API_KEY || '';
const ADMIN_API_KEY = process.env.ADMIN_API_KEY || '';
const DATA_FILE_PATH = path.resolve(process.env.DATA_FILE_PATH || './data/store.json');

const ALLOWED_ORIGINS = (process.env.CORS_ORIGIN || '')
  .split(',')
  .map((s) => s.trim())
  .filter(Boolean);

const DEFAULT_PACKAGES = {
  50: { coins: 50, amount: '5.00', currency: 'USD' },
  150: { coins: 150, amount: '13.00', currency: 'USD' },
  400: { coins: 400, amount: '32.00', currency: 'USD' },
  1000: { coins: 1000, amount: '72.00', currency: 'USD' },
};

const DEFAULT_PRICING_RULES = {
  auctionEntryFeeCoins: 10,
  standardAdCostCoins: 15,
  featuredAdCostCoins: 40,
  adDurationDays: 30,
  featuredDurationDays: 7,
};

function createDefaultStore() {
  return {
    orders: {},
    capturedOrders: {},
    packages: DEFAULT_PACKAGES,
    pricingRules: DEFAULT_PRICING_RULES,
    grants: [],
  };
}

function loadStore() {
  try {
    if (!fs.existsSync(DATA_FILE_PATH)) {
      const initial = createDefaultStore();
      saveStore(initial);
      return initial;
    }
    const raw = fs.readFileSync(DATA_FILE_PATH, 'utf8');
    const parsed = JSON.parse(raw);
    return {
      orders: parsed && typeof parsed.orders === 'object' ? parsed.orders : {},
      capturedOrders:
        parsed && typeof parsed.capturedOrders === 'object' ? parsed.capturedOrders : {},
      packages:
        parsed && typeof parsed.packages === 'object' && Object.keys(parsed.packages).length > 0
          ? parsed.packages
          : { ...DEFAULT_PACKAGES },
      pricingRules: {
        ...DEFAULT_PRICING_RULES,
        ...(parsed && typeof parsed.pricingRules === 'object' ? parsed.pricingRules : {}),
      },
      grants: Array.isArray(parsed && parsed.grants) ? parsed.grants : [],
    };
  } catch (err) {
    console.error('Failed to load store file, initializing defaults:', err.message);
    return createDefaultStore();
  }
}

function saveStore(data) {
  const dir = path.dirname(DATA_FILE_PATH);
  fs.mkdirSync(dir, { recursive: true });
  const tmpPath = `${DATA_FILE_PATH}.${process.pid}.${Date.now()}.tmp`;
  fs.writeFileSync(tmpPath, JSON.stringify(data, null, 2), 'utf8');
  fs.renameSync(tmpPath, DATA_FILE_PATH);
}

const store = loadStore();

const app = express();
app.set('trust proxy', 1);
app.use(helmet());

app.use(
  cors({
    origin(origin, callback) {
      if (!origin || ALLOWED_ORIGINS.length === 0 || ALLOWED_ORIGINS.includes('*')) {
        return callback(null, true);
      }
      if (ALLOWED_ORIGINS.includes(origin)) {
        return callback(null, true);
      }
      return callback(null, false);
    },
    methods: ['GET', 'POST', 'PUT', 'OPTIONS'],
    allowedHeaders: ['Content-Type', 'Authorization', 'x-app-key', 'x-admin-key'],
  })
);

app.use(express.json({ limit: '32kb' }));

const apiLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 120,
  standardHeaders: true,
  legacyHeaders: false,
  message: { error: 'Too many requests. Please try again later.', code: 'RATE_LIMITED' },
});

app.use('/api/', apiLimiter);

function safeEqual(provided, expected) {
  if (!expected) return true;
  if (typeof provided !== 'string' || provided.length === 0) return false;
  const a = Buffer.from(provided, 'utf8');
  const b = Buffer.from(expected, 'utf8');
  if (a.length !== b.length) return false;
  return crypto.timingSafeEqual(a, b);
}

function requireAppKey(req, res, next) {
  if (!APP_API_KEY) return next();
  const key = req.headers['x-app-key'];
  if (!safeEqual(String(key || ''), APP_API_KEY)) {
    return res.status(401).json({ error: 'Unauthorized app request.', code: 'UNAUTHORIZED' });
  }
  return next();
}

function requireAdminKey(req, res, next) {
  if (!ADMIN_API_KEY) {
    return res.status(503).json({ error: 'ADMIN_API_KEY is not configured on the server.', code: 'ADMIN_NOT_CONFIGURED' });
  }
  const key = req.headers['x-admin-key'];
  if (!safeEqual(String(key || ''), ADMIN_API_KEY)) {
    return res.status(401).json({ error: 'Unauthorized admin request.', code: 'UNAUTHORIZED' });
  }
  return next();
}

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

function sanitizeAmount(value) {
  const num = Number(value);
  if (!Number.isFinite(num) || num <= 0 || num > 100000) return null;
  return num.toFixed(2);
}

function sanitizePositiveInt(value, min = 0, max = 1000000) {
  const num = Number(value);
  if (!Number.isInteger(num) || num < min || num > max) return null;
  return num;
}

function sanitizeUserId(value) {
  const raw = String(value || '').trim();
  if (!raw) return 'anonymous';
  // النقاط مسموحة لأن التطبيق يرسل معرفات بصيغة 10.24.x.y
  return raw.replace(/[^a-zA-Z0-9_.-]/g, '').slice(0, 64) || 'anonymous';
}

const PAYPAL_TIMEOUT_MS = Number(process.env.PAYPAL_TIMEOUT_MS) || 15000;

class HttpError extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

async function paypalFetch(url, options) {
  try {
    return await fetch(url, { ...options, signal: AbortSignal.timeout(PAYPAL_TIMEOUT_MS) });
  } catch (err) {
    if (err && (err.name === 'TimeoutError' || err.name === 'AbortError')) {
      throw new HttpError(504, 'PAYPAL_TIMEOUT', 'PayPal did not respond in time.');
    }
    throw new HttpError(502, 'PAYPAL_UNREACHABLE', 'Unable to reach PayPal.');
  }
}

async function readJsonSafe(res) {
  try {
    return await res.json();
  } catch (_) {
    return {};
  }
}

function sendError(res, err, fallbackMessage) {
  if (err instanceof HttpError) {
    return res.status(err.status).json({ error: err.message, code: err.code });
  }
  console.error(fallbackMessage, err && err.message);
  return res.status(500).json({ error: fallbackMessage, code: 'INTERNAL_ERROR' });
}

function parseCustomId(customId) {
  if (typeof customId !== 'string') return { coins: 0, userId: 'anonymous' };
  const parts = customId.split('|');
  let coins = 0;
  let userId = 'anonymous';
  for (const part of parts) {
    if (part.startsWith('coins_')) {
      const parsed = Number(part.slice(6));
      if (Number.isInteger(parsed) && parsed > 0) coins = parsed;
    } else if (part.startsWith('user_')) {
      userId = sanitizeUserId(part.slice(5));
    }
  }
  return { coins, userId };
}

let cachedToken = null;
let cachedTokenExpiresAt = 0;

async function getAccessToken() {
  if (cachedToken && Date.now() < cachedTokenExpiresAt) {
    return cachedToken;
  }
  const auth = Buffer.from(`${PAYPAL_CLIENT_ID}:${PAYPAL_CLIENT_SECRET}`).toString('base64');
  const res = await paypalFetch(`${PAYPAL_BASE_URL}/v1/oauth2/token`, {
    method: 'POST',
    headers: {
      Authorization: `Basic ${auth}`,
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: 'grant_type=client_credentials',
  });
  if (!res.ok) {
    throw new HttpError(502, 'PAYPAL_AUTH_FAILED', 'PayPal authentication failed.');
  }
  const data = await readJsonSafe(res);
  if (!data.access_token) {
    throw new HttpError(502, 'PAYPAL_AUTH_FAILED', 'PayPal authentication failed.');
  }
  cachedToken = data.access_token;
  // نجدد التوكن قبل انتهائه بدقيقة
  const ttl = Number(data.expires_in) > 120 ? Number(data.expires_in) - 60 : 60;
  cachedTokenExpiresAt = Date.now() + ttl * 1000;
  return cachedToken;
}

async function verifyWebhookSignature(headers, body) {
  if (!PAYPAL_WEBHOOK_ID || !isConfigured()) {
    return false;
  }
  const transmissionId = headers['paypal-transmission-id'];
  const transmissionTime = headers['paypal-transmission-time'];
  const transmissionSig = headers['paypal-transmission-sig'];
  const certUrl = headers['paypal-cert-url'];
  const authAlgo = headers['paypal-auth-algo'];

  if (!transmissionId || !transmissionTime || !transmissionSig || !certUrl || !authAlgo) {
    return false;
  }

  const token = await getAccessToken();
  const verifyRes = await paypalFetch(`${PAYPAL_BASE_URL}/v1/notifications/verify-webhook-signature`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      auth_algo: authAlgo,
      cert_url: certUrl,
      transmission_id: transmissionId,
      transmission_sig: transmissionSig,
      transmission_time: transmissionTime,
      webhook_id: PAYPAL_WEBHOOK_ID,
      webhook_event: body,
    }),
  });

  if (!verifyRes.ok) {
    return false;
  }
  const verifyData = await readJsonSafe(verifyRes);
  return verifyData.verification_status === 'SUCCESS';
}

function recordGrant(entry) {
  store.grants.push({
    ...entry,
    recordedAt: new Date().toISOString(),
  });
}

app.get('/health', (req, res) => {
  res.json({
    ok: true,
    mode: PAYPAL_MODE,
    paypalConfigured: isConfigured(),
    webhookConfigured: Boolean(PAYPAL_WEBHOOK_ID),
    appKeyRequired: Boolean(APP_API_KEY),
    time: new Date().toISOString(),
  });
});

app.get('/api/config', requireAppKey, (req, res) => {
  res.json({
    ok: true,
    packages: store.packages,
    pricingRules: store.pricingRules,
  });
});

app.put('/api/admin/config', requireAdminKey, (req, res) => {
  try {
    const body = req.body || {};

    if (body.packages !== undefined) {
      if (typeof body.packages !== 'object' || body.packages === null || Array.isArray(body.packages)) {
        return res.status(400).json({ error: 'packages must be an object keyed by coin amount.', code: 'INVALID_CONFIG' });
      }
      const nextPackages = {};
      for (const [key, pkg] of Object.entries(body.packages)) {
        const coins = sanitizePositiveInt(pkg && pkg.coins !== undefined ? pkg.coins : key, 1, 1000000);
        const amount = sanitizeAmount(pkg && pkg.amount);
        const currency = String((pkg && pkg.currency) || 'USD').toUpperCase();
        if (!coins || !amount || currency !== 'USD') {
          return res.status(400).json({
            error: `Invalid package definition for key "${key}". Currency must be USD.`,
            code: 'INVALID_CONFIG',
          });
        }
        nextPackages[coins] = { coins, amount, currency: 'USD' };
      }
      if (Object.keys(nextPackages).length === 0) {
        return res.status(400).json({ error: 'At least one coin package is required.', code: 'INVALID_CONFIG' });
      }
      store.packages = nextPackages;
    }

    if (body.pricingRules !== undefined) {
      if (typeof body.pricingRules !== 'object' || body.pricingRules === null || Array.isArray(body.pricingRules)) {
        return res.status(400).json({ error: 'pricingRules must be an object.', code: 'INVALID_CONFIG' });
      }
      const nextRules = { ...store.pricingRules };
      const fields = [
        ['auctionEntryFeeCoins', 0, 100000],
        ['standardAdCostCoins', 0, 100000],
        ['featuredAdCostCoins', 0, 100000],
        ['adDurationDays', 1, 365],
        ['featuredDurationDays', 1, 365],
      ];
      for (const [field, min, max] of fields) {
        if (body.pricingRules[field] !== undefined) {
          const valid = sanitizePositiveInt(body.pricingRules[field], min, max);
          if (valid === null) {
            return res.status(400).json({ error: `Invalid value for pricingRules.${field}.`, code: 'INVALID_CONFIG' });
          }
          nextRules[field] = valid;
        }
      }
      store.pricingRules = nextRules;
    }

    saveStore(store);

    return res.json({
      ok: true,
      packages: store.packages,
      pricingRules: store.pricingRules,
    });
  } catch (err) {
    console.error('Error updating config:', err.message);
    return res.status(500).json({ error: 'Failed to update configuration.' });
  }
});

app.post('/api/paypal/create-order', requireAppKey, async (req, res) => {
  try {
    if (!isConfigured()) {
      return res.status(503).json({
        error: 'PayPal credentials are not configured on the server.',
        code: 'PAYPAL_NOT_CONFIGURED',
      });
    }

    const requestedCoins = Number(req.body && req.body.coins);
    const pkg = store.packages[requestedCoins];
    if (!pkg) {
      return res.status(400).json({
        error: 'Invalid coin package.',
        code: 'INVALID_PACKAGE',
        allowedPackages: Object.keys(store.packages).map(Number),
      });
    }

    const userId = sanitizeUserId(req.body && req.body.userId);
    const customId = `coins_${pkg.coins}|user_${userId}`;

    const token = await getAccessToken();
    const baseUrl = getBaseUrl(req);
    const orderRes = await paypalFetch(`${PAYPAL_BASE_URL}/v2/checkout/orders`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        intent: 'CAPTURE',
        purchase_units: [
          {
            custom_id: customId,
            description: `شحن ${pkg.coins} عملة في تطبيق حراج السعودية`,
            amount: {
              currency_code: 'USD',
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

    const data = await readJsonSafe(orderRes);
    if (!orderRes.ok) {
      console.error('PayPal create-order rejected with status:', orderRes.status);
      return res.status(502).json({
        error: 'Failed to create PayPal order.',
        code: 'PAYPAL_CREATE_FAILED',
      });
    }

    const approveLink = Array.isArray(data.links)
      ? data.links.find((l) => l.rel === 'approve')
      : null;

    if (!approveLink || !approveLink.href) {
      return res.status(502).json({
        error: 'PayPal did not return an approval URL.',
        code: 'PAYPAL_CREATE_FAILED',
      });
    }

    store.orders[data.id] = {
      orderId: data.id,
      userId,
      coins: pkg.coins,
      amount: pkg.amount,
      currency: 'USD',
      customId,
      status: 'CREATED',
      createdAt: new Date().toISOString(),
    };
    saveStore(store);

    return res.json({
      orderId: data.id,
      approveUrl: approveLink.href,
      coins: pkg.coins,
      amount: pkg.amount,
      currency: 'USD',
      userId,
    });
  } catch (err) {
    return sendError(res, err, 'Unable to create payment order.');
  }
});

app.post('/api/paypal/capture-order', requireAppKey, async (req, res) => {
  try {
    if (!isConfigured()) {
      return res.status(503).json({
        error: 'PayPal credentials are not configured on the server.',
        code: 'PAYPAL_NOT_CONFIGURED',
      });
    }

    const orderId = String((req.body && req.body.orderId) || '').trim();
    if (!orderId || !/^[A-Za-z0-9-]{5,64}$/.test(orderId)) {
      return res.status(400).json({ error: 'A valid orderId is required.', code: 'INVALID_ORDER_ID' });
    }

    if (store.capturedOrders[orderId]) {
      const existing = store.capturedOrders[orderId];
      return res.status(409).json({
        error: 'Order already captured and credited.',
        code: 'ALREADY_CAPTURED',
        alreadyCaptured: true,
        orderId,
        coins: existing.coins,
        userId: existing.userId,
      });
    }

    const orderMeta = store.orders[orderId] || null;

    const token = await getAccessToken();
    const captureRes = await paypalFetch(
      `${PAYPAL_BASE_URL}/v2/checkout/orders/${encodeURIComponent(orderId)}/capture`,
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${token}`,
          'Content-Type': 'application/json',
        },
      }
    );

    const data = await readJsonSafe(captureRes);
    if (!captureRes.ok) {
      console.error('PayPal capture-order rejected with status:', captureRes.status);
      const issue =
        Array.isArray(data.details) && data.details[0] && data.details[0].issue
          ? String(data.details[0].issue)
          : '';
      if (issue === 'ORDER_NOT_APPROVED' || issue === 'PAYER_ACTION_REQUIRED') {
        return res.status(400).json({
          error: 'The buyer has not approved this payment yet.',
          code: 'ORDER_NOT_APPROVED',
        });
      }
      if (issue === 'ORDER_ALREADY_CAPTURED') {
        return res.status(409).json({
          error: 'Order already captured.',
          code: 'ALREADY_CAPTURED',
          alreadyCaptured: true,
        });
      }
      if (captureRes.status === 404) {
        return res.status(404).json({ error: 'PayPal order not found.', code: 'ORDER_NOT_FOUND' });
      }
      return res.status(502).json({
        error: 'Failed to capture PayPal order.',
        code: 'PAYPAL_CAPTURE_FAILED',
      });
    }

    if (data.status !== 'COMPLETED') {
      return res.status(400).json({
        error: 'Payment order is not completed.',
        code: 'ORDER_NOT_APPROVED',
        status: data.status,
      });
    }

    const captureObj =
      data.purchase_units &&
      data.purchase_units[0] &&
      data.purchase_units[0].payments &&
      data.purchase_units[0].payments.captures &&
      data.purchase_units[0].payments.captures[0];

    if (!captureObj || captureObj.status !== 'COMPLETED') {
      return res.status(400).json({
        error: 'Payment capture is not completed.',
        code: 'CAPTURE_PENDING',
      });
    }

    const capturedAmount = captureObj.amount && sanitizeAmount(captureObj.amount.value);
    const capturedCurrency = String(
      (captureObj.amount && captureObj.amount.currency_code) || ''
    ).toUpperCase();

    if (capturedCurrency !== 'USD' || !capturedAmount) {
      return res.status(400).json({
        error: 'Invalid captured currency or amount.',
      });
    }

    const parsedCustom = parseCustomId(captureObj.custom_id);
    let coins = orderMeta ? orderMeta.coins : parsedCustom.coins;
    const userId = orderMeta ? orderMeta.userId : parsedCustom.userId;

    if (orderMeta) {
      if (orderMeta.currency !== capturedCurrency || orderMeta.amount !== capturedAmount) {
        return res.status(400).json({
          error: 'Captured amount or currency does not match the original order.',
        });
      }
    } else {
      const pkg = store.packages[coins];
      if (!pkg || pkg.amount !== capturedAmount || pkg.currency !== capturedCurrency) {
        return res.status(400).json({
          error: 'Unable to match captured payment to a valid coin package.',
        });
      }
    }

    const capturedRecord = {
      orderId,
      captureId: captureObj.id || null,
      userId,
      coins,
      amount: capturedAmount,
      currency: capturedCurrency,
      status: 'COMPLETED',
      capturedAt: new Date().toISOString(),
    };

    store.capturedOrders[orderId] = capturedRecord;
    if (store.orders[orderId]) {
      store.orders[orderId].status = 'COMPLETED';
    }
    recordGrant({
      type: 'CREDIT',
      source: 'capture-order',
      orderId,
      captureId: capturedRecord.captureId,
      userId,
      coins,
    });
    saveStore(store);

    return res.json({
      ok: true,
      status: 'COMPLETED',
      orderId,
      captureId: capturedRecord.captureId,
      userId,
      coins,
      amount: capturedAmount,
      currency: capturedCurrency,
    });
  } catch (err) {
    return sendError(res, err, 'Unable to capture payment order.');
  }
});

app.post('/api/paypal/webhook', async (req, res) => {
  try {
    if (!PAYPAL_WEBHOOK_ID) {
      return res.status(503).json({ error: 'PAYPAL_WEBHOOK_ID is not configured.' });
    }

    const isValid = await verifyWebhookSignature(req.headers, req.body);
    if (!isValid) {
      return res.status(400).json({ error: 'Invalid PayPal webhook signature.' });
    }

    const eventType = String((req.body && req.body.event_type) || '');
    const resource = (req.body && req.body.resource) || {};
    const relatedOrderId =
      (resource.supplementary_data &&
        resource.supplementary_data.related_ids &&
        resource.supplementary_data.related_ids.order_id) ||
      resource.id ||
      null;
    const captureId = resource.id || null;
    const parsedCustom = parseCustomId(resource.custom_id);

    if (eventType === 'PAYMENT.CAPTURE.COMPLETED') {
      if (relatedOrderId && !store.capturedOrders[relatedOrderId]) {
        const orderMeta = store.orders[relatedOrderId] || null;
        const amount = resource.amount && sanitizeAmount(resource.amount.value);
        const currency = String((resource.amount && resource.amount.currency_code) || '').toUpperCase();
        const coins = orderMeta ? orderMeta.coins : parsedCustom.coins;
        const userId = orderMeta ? orderMeta.userId : parsedCustom.userId;

        if (currency === 'USD' && amount && coins > 0) {
          store.capturedOrders[relatedOrderId] = {
            orderId: relatedOrderId,
            captureId,
            userId,
            coins,
            amount,
            currency,
            status: 'COMPLETED',
            capturedAt: new Date().toISOString(),
          };
          if (store.orders[relatedOrderId]) {
            store.orders[relatedOrderId].status = 'COMPLETED';
          }
          recordGrant({
            type: 'CREDIT',
            source: 'webhook',
            orderId: relatedOrderId,
            captureId,
            userId,
            coins,
          });
          saveStore(store);
        }
      }
    } else if (
      eventType === 'PAYMENT.CAPTURE.REFUNDED' ||
      eventType === 'PAYMENT.CAPTURE.REVERSED'
    ) {
      const targetOrder =
        (relatedOrderId && store.capturedOrders[relatedOrderId]) ||
        Object.values(store.capturedOrders).find((entry) => entry.captureId === captureId);

      if (targetOrder && targetOrder.status !== 'REVERSED' && targetOrder.status !== 'REFUNDED') {
        targetOrder.status = eventType === 'PAYMENT.CAPTURE.REFUNDED' ? 'REFUNDED' : 'REVERSED';
        targetOrder.updatedAt = new Date().toISOString();
        if (store.orders[targetOrder.orderId]) {
          store.orders[targetOrder.orderId].status = targetOrder.status;
        }
        recordGrant({
          type: 'REVOKE',
          source: 'webhook',
          eventType,
          orderId: targetOrder.orderId,
          captureId,
          userId: targetOrder.userId,
          coins: targetOrder.coins,
        });
        saveStore(store);
      }
    }

    return res.json({ ok: true, received: eventType });
  } catch (err) {
    console.error('Error processing webhook:', err.message);
    return res.status(500).json({ error: 'Webhook processing failed.' });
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

app.use((req, res) => {
  res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
});

app.use((err, req, res, next) => {
  if (res.headersSent) return next(err);
  if (err && err.type === 'entity.parse.failed') {
    return res.status(400).json({ error: 'Invalid JSON body.', code: 'INVALID_JSON' });
  }
  if (err && err.type === 'entity.too.large') {
    return res.status(413).json({ error: 'Request body too large.', code: 'BODY_TOO_LARGE' });
  }
  console.error('Unhandled server error:', err && err.message);
  return res.status(500).json({ error: 'Internal server error.', code: 'INTERNAL_ERROR' });
});

if (require.main === module) {
  const server = app.listen(PORT, () => {
    console.log(`PayPal backend listening on port ${PORT} (mode: ${PAYPAL_MODE})`);
  });
  const shutdown = () => server.close(() => process.exit(0));
  process.on('SIGTERM', shutdown);
  process.on('SIGINT', shutdown);
}

module.exports = { app, sanitizeUserId, parseCustomId };
