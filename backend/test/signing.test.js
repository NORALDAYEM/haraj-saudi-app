const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFileSync } = require('child_process');
const nacl = require('tweetnacl');
const { blake2b } = require('blakejs');

const T = require('./helpers').start('signing');
const { call, loginUser, owner, makeAdmin, store } = T;
const PASS = 'test-only-password';
const box = nacl.box.keyPair();
const realFetch = global.fetch;
let dir, keystore, secrets, denied;

// يفك ما وصل إلى GitHub الوهمي، فيثبت أن التشفير بالصيغة الصحيحة.
const open = (b64) => {
  const raw = new Uint8Array(Buffer.from(b64, 'base64'));
  const eph = raw.slice(0, 32);
  const nonce = blake2b(Buffer.concat([eph, box.publicKey]), null, 24);
  return Buffer.from(nacl.box.open(raw.slice(32), nonce, eph, box.secretKey)).toString();
};

before(() => {
  dir = fs.mkdtempSync(path.join(os.tmpdir(), 'signing-'));
  const f = (n) => path.join(dir, n);
  execFileSync('openssl', ['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-keyout', f('k.pem'), '-out', f('c.pem'), '-subj', '/CN=test', '-days', '2'], { stdio: 'ignore' });
  execFileSync('openssl', ['pkcs12', '-export', '-inkey', f('k.pem'), '-in', f('c.pem'), '-out', f('t.p12'), '-passout', `pass:${PASS}`], { stdio: 'ignore' });
  keystore = fs.readFileSync(f('t.p12')).toString('base64');
  secrets = {};
  denied = false;
  global.fetch = async (url, opts = {}) => {
    if (!String(url).startsWith('https://api.github.com/')) return realFetch(url, opts);
    const json = (status, body) => ({ ok: status < 300, status, json: async () => body });
    const name = String(url).split('/actions/secrets/')[1];
    if (denied) return json(403, {});
    if (name === 'public-key') return json(200, { key_id: '1', key: Buffer.from(box.publicKey).toString('base64') });
    if (opts.method === 'PUT') {
      secrets[name] = open(JSON.parse(opts.body).encrypted_value);
      return json(201, {});
    }
    return name in secrets ? json(200, { name, updated_at: '2026-01-01T00:00:00Z' }) : json(404, {});
  };
});
after(() => {
  global.fetch = realFetch;
  fs.rmSync(dir, { recursive: true, force: true });
});

test('signing key goes to GitHub sealed, checked first, and is never stored or returned', async () => {
  const o = await owner();
  const put = (body, tok = o) => call('PUT', '/api/admin/signing', body, tok);
  const good = { keystore, password: PASS };
  assert.equal((await call('GET', '/api/admin/signing')).status, 401);
  assert.equal((await call('GET', '/api/admin/signing', undefined, o)).data.configured, false);
  assert.equal((await put(good)).data.code, 'NOT_CONFIGURED');
  assert.equal((await call('PUT', '/api/admin/keys', { values: { 'github.token': `ghp_${'x'.repeat(30)}` } }, o)).status, 200);

  assert.equal((await put({ keystore })).status, 400);
  assert.equal((await put({ keystore, password: 'wrong-password' })).status, 400);
  assert.equal((await put({ keystore: keystore.slice(0, 400), password: PASS })).status, 400);
  assert.deepEqual(secrets, {});

  assert.equal((await put({ keystore: `${keystore.slice(0, 80)}\n${keystore.slice(80)}\n`, password: `${PASS}\n` })).status, 200);
  assert.deepEqual(secrets, { ANDROID_KEYSTORE_BASE64: keystore, ANDROID_KEYSTORE_PASSWORD: PASS });
  assert.equal((await put(good)).data.code, 'SIGNING_KEY_EXISTS');
  assert.equal((await put({ ...good, replace: true })).status, 200);

  const view = (await call('GET', '/api/admin/signing', undefined, o)).data;
  assert.equal(view.keystore.set && view.password.set, true);
  for (const text of [JSON.stringify(view), JSON.stringify(store)]) {
    assert.ok(!text.includes(PASS));
    assert.ok(!text.includes(keystore.slice(100, 160)));
  }
  denied = true;
  assert.match((await call('GET', '/api/admin/signing', undefined, o)).data.error, /Secrets/);
  assert.equal((await put({ ...good, replace: true })).status, 502);
  denied = false;
});

test('only key managers can change the signing key', async () => {
  const u = await loginUser('+966558129999', 'مستخدم');
  assert.ok([401, 403].includes((await call('PUT', '/api/admin/signing', { keystore, password: PASS }, u.token)).status));
  const viewer = await makeAdmin('signview', ['keys.view']);
  const tok = viewer.token || viewer;
  assert.equal((await call('GET', '/api/admin/signing', undefined, tok)).status, 200);
  assert.equal((await call('PUT', '/api/admin/signing', { keystore, password: PASS }, tok)).status, 403);
});
