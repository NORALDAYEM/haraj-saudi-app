'use strict';
// مفتاح توقيع التطبيقين: يُدخل من الإدارة ويُرسل مشفراً إلى GitHub Secrets، ولا يُحفظ في الخادم.
const tls = require('tls');
const nacl = require('tweetnacl');
const { blake2b } = require('blakejs');

const SECRETS = { keystore: 'ANDROID_KEYSTORE_BASE64', password: 'ANDROID_KEYSTORE_PASSWORD' };

/** تشفير libsodium sealed box: الصيغة التي يطلبها GitHub للأسرار. */
function seal(text, publicKeyBase64) {
  const pk = new Uint8Array(Buffer.from(publicKeyBase64, 'base64'));
  const eph = nacl.box.keyPair();
  const nonce = blake2b(Buffer.concat([eph.publicKey, pk]), null, nacl.box.nonceLength);
  const boxed = nacl.box(new Uint8Array(Buffer.from(text, 'utf8')), nonce, pk, eph.secretKey);
  return Buffer.concat([eph.publicKey, boxed]).toString('base64');
}

/** يفتح ملف المفتاح بكلمة المرور فعلاً، فلا يُرسل ملف ناقص أو كلمة مرور خاطئة. */
function checkKeystore(keystore, password) {
  const b64 = typeof keystore === 'string' ? keystore.replace(/\s+/g, '') : '';
  const pass = typeof password === 'string' ? password.trim() : '';
  if (!b64 || !pass) return { error: 'أدخل ملف المفتاح وكلمة مروره معاً.' };
  if (b64.length > 24000 || !/^[A-Za-z0-9+/]+={0,2}$/.test(b64) || b64.length % 4) return { error: 'نص المفتاح ناقص أو فيه حروف زائدة. انسخ الملف كاملاً أو اختره من الجهاز.' };
  if (!/^[\x21-\x7e]{6,128}$/.test(pass)) return { error: 'كلمة مرور المفتاح غير صحيحة.' };
  try {
    tls.createSecureContext({ pfx: Buffer.from(b64, 'base64'), passphrase: pass });
  } catch (_) {
    return { error: 'تعذّر فتح المفتاح بكلمة المرور هذه. تأكد أن الملف كامل وأن كلمة المرور تخصه.' };
  }
  return { keystore: b64, password: pass };
}

function registerSigningRoutes(app, { store, saveStore, requirePerm, requireReauth, audit, keys, gh }) {
  const configured = () => Boolean(keys().get('github.token'));
  const reason = (status) =>
    status === 401 ? 'مفتاح GitHub منتهٍ أو غير صحيح. أنشئ مفتاحاً جديداً.'
      : status === 403 || status === 404 ? 'مفتاح GitHub لا يملك الصلاحية. فعّل له Secrets: Read and write على مستودع التطبيق.'
        : `رفض GitHub الطلب (${status}).`;
  // null = غير مضاف في GitHub.
  const readSecret = async (name) => {
    const r = await gh(`/actions/secrets/${name}`);
    if (r.ok) return (await r.json()).updated_at || '';
    if (r.status !== 404) throw Object.assign(new Error(reason(r.status)), { shown: true });
    return null;
  };
  const publicKey = async () => {
    const r = await gh('/actions/secrets/public-key');
    if (!r.ok) throw Object.assign(new Error(reason(r.status)), { shown: true });
    return r.json();
  };
  const state = async () => {
    await publicKey(); // يميّز نقص الصلاحية (404) عن سر غير مضاف (404)
    const [keystore, password] = await Promise.all([readSecret(SECRETS.keystore), readSecret(SECRETS.password)]);
    return { keystore: { set: keystore !== null, updatedAt: keystore || '' }, password: { set: password !== null, updatedAt: password || '' } };
  };
  const message = (e) => (e.shown ? e.message : 'تعذّر الاتصال بـ GitHub الآن.');

  app.get('/api/admin/signing', requirePerm('keys.view', 'keys.manage'), async (req, res) => {
    if (!configured()) return res.json({ ok: true, configured: false });
    try {
      res.json({ ok: true, configured: true, ...(await state()) });
    } catch (e) {
      res.json({ ok: true, configured: true, error: message(e) });
    }
  });

  app.put('/api/admin/signing', requirePerm('keys.manage'), requireReauth, async (req, res) => {
    if (!configured()) return res.status(400).json({ error: 'أضف مفتاح GitHub أولاً ثم احفظ.', code: 'NOT_CONFIGURED' });
    const b = req.body || {};
    const v = checkKeystore(b.keystore, b.password);
    if (v.error) return res.status(400).json({ error: v.error, code: 'INVALID_KEY' });
    let sent = 0;
    try {
      const cur = await state();
      if (cur.keystore.set && b.replace !== true) {
        return res.status(409).json({ error: 'يوجد مفتاح توقيع محفوظ. أكّد الاستبدال أولاً.', code: 'SIGNING_KEY_EXISTS' });
      }
      const pub = await publicKey();
      for (const field of ['keystore', 'password']) {
        const r = await gh(`/actions/secrets/${SECRETS[field]}`, {
          method: 'PUT',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ encrypted_value: seal(v[field], pub.key), key_id: pub.key_id }),
        });
        if (!r.ok) throw Object.assign(new Error(reason(r.status)), { shown: true });
        sent += 1;
      }
      audit(req, 'signing.update', { replaced: cur.keystore.set });
      saveStore(store);
      res.json({ ok: true });
    } catch (e) {
      if (sent) {
        audit(req, 'signing.partial', { sent });
        saveStore(store);
      }
      res.status(502).json({ error: sent ? `حُفظ ملف المفتاح دون كلمة المرور. أعد الحفظ قبل بناء إصدار جديد. ${message(e)}` : message(e), code: 'GITHUB_FAILED' });
    }
  });
}

module.exports = { registerSigningRoutes, checkKeystore, seal };
