'use strict';
// مفاتيح التطبيق: متغيرات البيئة أولاً، وإلا المحفوظة من تطبيق الإدارة (مشفرة AES-256-GCM).
const crypto = require('crypto');
const { checkServiceAccount, checkAndroidConfig } = require('./push');

const KEY_GROUPS = [
  { id: 'wallet', label: 'المحفظة والدفع (PayPal)', icon: 'wallet' },
  { id: 'sms', label: 'رسائل التحقق SMS', icon: 'sms' },
  { id: 'storage', label: 'التخزين السحابي للصور والفيديو (iDrive e2)', icon: 'cloud' },
  { id: 'push', label: 'إشعارات الجوال (Firebase)', icon: 'notifications' },
  { id: 'maps', label: 'الخرائط: TomTom أو Google (القمر الصناعي والبحث)', icon: 'map' },
  { id: 'build', label: 'البناء والنشر (GitHub)', icon: 'build' },
  { id: 'server', label: 'السيرفر وقاعدة البيانات', icon: 'server' },
];

const KEY_DEFS = [
  { id: 'paypal.mode', group: 'wallet', env: 'PAYPAL_MODE', label: 'وضع PayPal', help: 'sandbox للتجربة بدون أموال حقيقية، live للدفع الحقيقي بعد تفعيل حساب PayPal Business.', options: ['sandbox', 'live'] },
  { id: 'paypal.clientId', group: 'wallet', env: 'PAYPAL_CLIENT_ID', label: 'Client ID', help: 'من developer.paypal.com ← Apps & Credentials ← تطبيقك. يبدأ عادة بـ A ويتكون من حوالي 80 حرفاً.', pattern: /^[A-Za-z0-9_-]{20,200}$/ },
  { id: 'paypal.clientSecret', group: 'wallet', env: 'PAYPAL_CLIENT_SECRET', label: 'Secret', secret: true, help: 'من نفس صفحة التطبيق في PayPal، زر Show تحت Secret. لا تشاركه مع أحد.', pattern: /^[A-Za-z0-9_-]{20,200}$/ },
  { id: 'paypal.webhookId', group: 'wallet', env: 'PAYPAL_WEBHOOK_ID', label: 'Webhook ID', help: 'اختياري لتأكيد الدفعات تلقائياً: أنشئ Webhook في PayPal على الرابط /api/paypal/webhook وانسخ رقمه.', pattern: /^[A-Za-z0-9_-]{5,100}$/ },

  { id: 'textbee.apiKey', group: 'sms', env: 'TEXTBEE_API_KEY', label: 'textbee API Key', secret: true, help: 'من textbee.dev ← Dashboard ← API Keys. يرسل الرسائل من جوالك المربوط (مجاني).', pattern: /^\S{10,200}$/ },
  { id: 'textbee.deviceId', group: 'sms', env: 'TEXTBEE_DEVICE_ID', label: 'textbee Device ID', help: 'رقم الجهاز في textbee (يظهر في تطبيق textbee بعد الربط).', pattern: /^[A-Za-z0-9_-]{6,64}$/ },
  { id: 'twilio.accountSid', group: 'sms', env: 'TWILIO_ACCOUNT_SID', label: 'Twilio Account SID', help: 'من console.twilio.com، يبدأ بـ AC. (اختياري: مزود مدفوع وأكثر موثوقية)', pattern: /^AC[a-f0-9]{32}$/ },
  { id: 'twilio.authToken', group: 'sms', env: 'TWILIO_AUTH_TOKEN', label: 'Twilio Auth Token', secret: true, help: 'من نفس الصفحة في Twilio ← Auth Token.', pattern: /^[A-Za-z0-9]{20,64}$/ },
  { id: 'twilio.verifyServiceSid', group: 'sms', env: 'TWILIO_VERIFY_SERVICE_SID', label: 'Twilio Verify Service SID', help: 'من Twilio ← Verify ← Services، يبدأ بـ VA.', pattern: /^VA[a-f0-9]{32}$/ },
  { id: 'infobip.apiKey', group: 'sms', env: 'INFOBIP_API_KEY', label: 'Infobip API Key', secret: true, help: 'من portal.infobip.com ← API Keys. (اختياري)', pattern: /^\S{10,200}$/ },
  { id: 'infobip.baseUrl', group: 'sms', env: 'INFOBIP_BASE_URL', label: 'Infobip Base URL', help: 'الرابط الخاص بحسابك مثل xxxxx.api.infobip.com', pattern: /^(https:\/\/)?[a-z0-9.-]+\.[a-z]{2,}\/?$/i },
  { id: 'infobip.sender', group: 'sms', env: 'INFOBIP_SENDER', label: 'Infobip اسم المرسل', help: 'الاسم الظاهر للمستلم (حتى 11 حرفاً).', pattern: /^[A-Za-z0-9 ]{2,11}$/ },

  { id: 'e2.endpoint', group: 'storage', env: 'E2_ENDPOINT', label: 'Endpoint', help: 'من لوحة iDrive e2 ← Buckets ← اختر المنطقة، انسخ عنوان Endpoint مثل xxxx.idrivee2-12.com', pattern: /^(https:\/\/)?[a-z0-9.-]+\.[a-z]{2,}(:\d+)?\/?$/i },
  { id: 'e2.region', group: 'storage', env: 'E2_REGION', label: 'المنطقة (Region)', help: 'مثل us-west-4. اختياري: يُستنتج من الـ Endpoint إذا كان مثل s3.us-west-4.idrivee2.com.', pattern: /^[a-z0-9-]{2,40}$/i },
  { id: 'e2.bucket', group: 'storage', env: 'E2_BUCKET', label: 'اسم الـ Bucket (اختياري)', help: 'اتركه فارغاً وسيُنشئ السيرفر Bucket خاصاً تلقائياً، أو اكتب اسم Bucket خاص أنشأته في iDrive e2. الملفات تُعرض عبر السيرفر فلا يلزم جعله عاماً.', pattern: /^[a-z0-9][a-z0-9.-]{2,62}$/ },
  { id: 'e2.accessKeyId', group: 'storage', env: 'E2_ACCESS_KEY_ID', label: 'Access Key ID', help: 'من iDrive e2 ← Access Keys ← Create Access Key (صلاحية قراءة وكتابة على الـ Bucket).', pattern: /^[A-Za-z0-9]{10,128}$/ },
  { id: 'e2.secretAccessKey', group: 'storage', env: 'E2_SECRET_ACCESS_KEY', label: 'Secret Access Key', secret: true, help: 'يظهر مرة واحدة عند إنشاء المفتاح في iDrive e2. لا تشاركه مع أحد.', pattern: /^\S{20,128}$/ },

  { id: 'firebase.serviceAccount', group: 'push', env: 'FIREBASE_SERVICE_ACCOUNT', label: 'ملف حساب الخدمة (JSON)', secret: true, file: 'json', check: checkServiceAccount, help: 'من console.firebase.google.com ← إعدادات المشروع ← حسابات الخدمة ← إنشاء مفتاح خاص جديد. لا تشاركه مع أحد.' },
  { id: 'firebase.androidConfig', group: 'push', env: 'FIREBASE_ANDROID_CONFIG', label: 'ملف google-services.json', secret: true, file: 'json', check: checkAndroidConfig, help: 'من Firebase ← إضافة تطبيق أندرويد باسم الحزمة sa.haraj.haraj_saudi_app ← تنزيل الملف. يُدمج في التطبيق عند البناء التالي.' },

  { id: 'tomtom.apiKey', group: 'maps', env: 'TOMTOM_API_KEY', label: 'مفتاح TomTom (بديل Google للأفراد)', secret: true, help: 'من developer.tomtom.com ← سجّل بالبريد (بدون بطاقة ولا سجل تجاري) ← Dashboard ← Keys. يعطي خرائط وقمراً صناعياً وبحثاً عن الأماكن، مع حصة يومية مجانية.', pattern: /^[A-Za-z0-9]{20,64}$/ },
  { id: 'google.mapsKey', group: 'maps', env: 'GOOGLE_MAPS_API_KEY', label: 'مفتاح Google Maps (API Key)', secret: true, help: 'من console.cloud.google.com ← APIs & Services ← Credentials ← Create API key. فعّل في المشروع: Map Tiles API و Places API (New) و Geocoding API، واربط المشروع بحساب فوترة. يبدأ عادة بـ AIza.', pattern: /^AIza[0-9A-Za-z_-]{30,45}$/ },

  { id: 'github.token', group: 'build', env: 'GITHUB_TOKEN', label: 'مفتاح GitHub (Fine-grained token)', secret: true, help: 'من github.com ← Settings ← Developer settings ← Fine-grained tokens ← Generate. اختر مستودع التطبيق فقط وامنحه: Contents: Read-only، وActions وSecrets: Read and write. به يعمل تحميل التطبيقين وتحديثهما والمستودع خاص، وزر «بناء إصدار جديد»، وحفظ مفتاح التوقيع.', pattern: /^(github_pat_|gh[pousr]_)[A-Za-z0-9_]{20,255}$/ },
  { id: 'github.repo', group: 'build', env: 'GITHUB_RELEASES_REPO', label: 'مستودع التطبيق', help: 'بالصيغة owner/repo، مثل NORALDAYEM/haraj-saudi-app.', pattern: /^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/ },
  { id: 'server.publicBaseUrl', group: 'server', env: 'PUBLIC_BASE_URL', label: 'رابط السيرفر العام', help: 'رابط السيرفر على Render مثل https://haraj-saudi-backend.onrender.com. يُستخدم في روابط الدفع والصور.', pattern: /^https:\/\/[a-z0-9.-]+(:\d+)?$/i },
  { id: 'server.sessionSecret', group: 'server', env: 'SESSION_SECRET', label: 'مفتاح تشفير الجلسات', secret: true, readOnly: true, help: 'يولده Render تلقائياً ويشفر كل الجلسات والمفاتيح. لا يُعدّل من هنا حتى لا تنقطع كل الحسابات.' },
  { id: 'server.appApiKey', group: 'server', env: 'APP_API_KEY', label: 'مفتاح التطبيق', secret: true, readOnly: true, help: 'مفتاح اختياري مدمج في نسخة التطبيق. تغييره يتطلب إصدار تطبيق جديد، لذلك يُضبط من Render فقط.' },
  { id: 'server.mirrorUrl', group: 'server', env: 'MIRROR_DATABASE_URL', label: 'قاعدة بيانات ثانية (PostgreSQL)', secret: true, check: (v) => require('./database').checkUrl(v), help: 'الرابط الخارجي لقاعدة فارغة في Neon أو Supabase أو غيرهما، ويبدأ بـ postgresql://. تُنسخ إليها بيانات التطبيق من صفحة قاعدة البيانات.' },
  { id: 'server.databaseUrl', group: 'server', env: 'DATABASE_URL', label: 'قاعدة البيانات PostgreSQL', secret: true, readOnly: true, help: 'مربوطة تلقائياً من Render. القاعدة المجانية تنتهي بعد 30 يوماً من إنشائها؛ رقّها أو انقلها قبل ذلك.' },
];
const DEF_BY_ID = Object.fromEntries(KEY_DEFS.map((d) => [d.id, d]));

function createKeyStore(store, secret) {
  const encKey = crypto.createHash('sha256').update(`haraj-keys|${secret}`).digest();
  const bag = () => {
    if (!store.integrations || typeof store.integrations !== 'object') store.integrations = {};
    if (!store.integrations.keys || typeof store.integrations.keys !== 'object') store.integrations.keys = {};
    return store.integrations.keys;
  };
  const encrypt = (plain) => {
    const iv = crypto.randomBytes(12);
    const c = crypto.createCipheriv('aes-256-gcm', encKey, iv);
    const data = Buffer.concat([c.update(String(plain), 'utf8'), c.final()]);
    return `v1:${iv.toString('base64')}:${c.getAuthTag().toString('base64')}:${data.toString('base64')}`;
  };
  const decrypt = (blob) => {
    try {
      const [v, iv, tag, data] = String(blob).split(':');
      if (v !== 'v1') return '';
      const d = crypto.createDecipheriv('aes-256-gcm', encKey, Buffer.from(iv, 'base64'));
      d.setAuthTag(Buffer.from(tag, 'base64'));
      return Buffer.concat([d.update(Buffer.from(data, 'base64')), d.final()]).toString('utf8');
    } catch (_) {
      return '';
    }
  };
  // توافق مع الحفظ القديم لـ textbee.
  const legacy = (id) => {
    const t = (store.integrations && store.integrations.textbee) || {};
    if (id === 'textbee.apiKey') return t.apiKey || '';
    if (id === 'textbee.deviceId') return t.deviceId || '';
    return '';
  };

  function source(id) {
    const def = DEF_BY_ID[id];
    if (!def) return 'none';
    if (process.env[def.env]) return 'env';
    if (bag()[id] || legacy(id)) return 'admin';
    return 'none';
  }

  function get(id) {
    const def = DEF_BY_ID[id];
    if (!def) return '';
    if (process.env[def.env]) return process.env[def.env];
    const saved = bag()[id];
    if (saved) return decrypt(saved);
    return legacy(id);
  }

  function set(id, value) {
    const def = DEF_BY_ID[id];
    if (!def || def.readOnly) return { error: 'This key cannot be changed here.' };
    if (process.env[def.env]) return { error: `${def.label} is set on the server (Render) and overrides this value.` };
    const v = String(value == null ? '' : value).trim();
    if (!v) {
      delete bag()[id];
      if (id.startsWith('textbee.') && store.integrations.textbee) {
        delete store.integrations.textbee[id === 'textbee.apiKey' ? 'apiKey' : 'deviceId'];
      }
      return { ok: true };
    }
    if (def.options && !def.options.includes(v)) return { error: `${def.label}: invalid value.` };
    if (def.pattern && !def.pattern.test(v)) return { error: `${def.label}: invalid format.` };
    const problem = def.check ? def.check(v) : null;
    if (problem) return { error: `${def.label}: ${problem}` };
    bag()[id] = encrypt(v);
    return { ok: true };
  }

  const hint = (v) => (v ? `••••${String(v).slice(-4)}` : '');

  function view() {
    return KEY_GROUPS.map((g) => ({
      ...g,
      keys: KEY_DEFS.filter((d) => d.group === g.id).map((d) => {
        const value = get(d.id);
        const src = source(d.id);
        return {
          id: d.id,
          label: d.label,
          help: d.help,
          secret: Boolean(d.secret),
          options: d.options || null,
          file: d.file || '',
          configured: Boolean(value),
          source: src,
          editable: !d.readOnly && src !== 'env',
          value: d.secret ? '' : value,
          hint: d.file ? (value ? 'ملف محفوظ' : '') : d.secret ? hint(value) : '',
        };
      }),
    }));
  }

  return { get, set, view, source, readable: (blob) => Boolean(blob && decrypt(blob)) };
}

module.exports = { createKeyStore, KEY_DEFS, KEY_GROUPS };
