'use strict';
// أدوات مشتركة لاختبارات السيرفر: بيئة معزولة، وسيرفر على منفذ عشوائي، ودخول المستخدمين والمسؤولين.
const { before, after } = require('node:test');
const fs = require('fs');
const os = require('os');
const path = require('path');

const PASSWORD = 'S3cure!pass';

function start(name, env = {}) {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), `haraj-${name}-`));
  for (const k of ['DATABASE_URL', 'TWILIO_ACCOUNT_SID', 'TEXTBEE_API_KEY', 'INFOBIP_API_KEY', 'E2_ENDPOINT', 'GITHUB_TOKEN', 'ADMIN_API_KEY']) delete process.env[k];
  Object.assign(process.env, {
    DATA_FILE_PATH: path.join(tmpDir, 'store.json'),
    APP_API_KEY: 'app-key',
    SESSION_SECRET: `${name}-secret`,
    OTP_DEV_MODE: 'true',
    ADMIN_USERNAME: 'boss',
    ADMIN_PASSWORD: PASSWORD,
    ...env,
  });
  const realFetch = global.fetch;
  let ipSeq = 0;
  const mod = require('../server');
  let server;
  let base;
  before(async () => {
    await new Promise((r) => {
      server = mod.app.listen(0, r);
    });
    base = `http://127.0.0.1:${server.address().port}`;
  });
  after(() => {
    server.close();
    fs.rmSync(tmpDir, { recursive: true, force: true });
  });
  const raw = (p, opts) => realFetch((p.startsWith('http') ? '' : base) + p, opts);
  const call = async (method, p, body, token, headers = {}) => {
    const res = await raw(p, {
      method,
      headers: { 'Content-Type': 'application/json', 'x-app-key': 'app-key', ...(token ? { Authorization: `Bearer ${token}` } : {}), ...headers },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    const text = await res.text();
    return { status: res.status, data: text ? JSON.parse(text) : {} };
  };
  async function loginUser(phone, userName = 'مستخدم تجريبي') {
    // عنوان مختلف لكل دخول حتى لا يوقف محدد المعدل الاختبارات.
    const ip = { 'x-forwarded-for': `10.0.${(ipSeq += 1) >> 8}.${ipSeq & 255}` };
    const sent = await call('POST', '/api/auth/otp/send', { phone }, undefined, ip);
    return (await call('POST', '/api/auth/otp/verify', { phone, code: sent.data.devCode, name: userName }, undefined, ip)).data;
  }
  const loginAdmin = async (username, password = PASSWORD) => (await call('POST', '/api/admin/login', { username, password }, undefined, { 'x-forwarded-for': `10.1.0.${(ipSeq += 1) & 255}` })).data.token;
  let ownerToken;
  const owner = async () => (ownerToken = ownerToken || (await loginAdmin('boss')));
  /** مسؤول جديد بصلاحيات محددة. يعيد رمز دخوله. */
  async function makeAdmin(username, permissions, extra = {}) {
    const r = await call('POST', '/api/admin/admins', { username, password: PASSWORD, role: 'custom', permissions, ...extra }, await owner());
    if (r.status !== 200) throw new Error(`makeAdmin ${username}: ${JSON.stringify(r.data)}`);
    return loginAdmin(username);
  }
  /** رمز بتاريخ إصدار قديم: يتجاوز نافذة تأكيد كلمة المرور. */
  const aged = (token, ms = 60 * 60 * 1000) => {
    const p = mod.verifyToken(token);
    return mod.signToken({ ...p, iat: p.iat - ms, ...(p.authAt ? { authAt: p.authAt - ms } : {}) });
  };
  return { ...mod, raw, call, loginUser, loginAdmin, owner, makeAdmin, aged, PASSWORD };
}

module.exports = { start };
