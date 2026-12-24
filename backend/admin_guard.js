'use strict';
// حماية تطبيق الإدارة نفسه: من أين ومتى وبأي جهاز يُفتح. القيم من مجموعة «تطبيق الإدارة» في مركز التحكم.
// مخرج الطوارئ: ADMIN_SECURITY_OFF=true في متغيرات البيئة يوقف هذه القيود كلها.
const net = require('net');

const DEVICE_ID = /^[A-Za-z0-9_-]{16,64}$/;
const MAX_DEVICES = 30;
const text = (v, max) => String(v ?? '').replace(/[\u0000-\u001f\u007f]/g, ' ').trim().slice(0, max);
const deny = (status, code, error) => ({ status, code, error });
const plainIp = (ip) => String(ip || '').replace(/^::ffff:(?=\d+\.)/i, '');

/** قائمة العناوين: عنوان أو نطاق CIDR في كل سطر. يعيد { list } أو { error }. */
function parseIps(raw) {
  const list = new net.BlockList();
  const items = String(raw || '').split(/[\s,،]+/).filter(Boolean);
  if (items.length > 50) return { error: 'الحد الأعلى 50 عنواناً.' };
  for (const it of items) {
    const [ip, bits, extra] = it.split('/');
    const v = net.isIP(ip);
    const n = Number(bits);
    if (!v || extra !== undefined || (bits !== undefined && (!/^\d{1,3}$/.test(bits) || n > (v === 4 ? 32 : 128)))) return { error: `العنوان «${it.slice(0, 45)}» غير صحيح.` };
    const family = v === 4 ? 'ipv4' : 'ipv6';
    if (bits === undefined) list.addAddress(ip, family);
    else list.addSubnet(ip, n, family);
  }
  return { list, count: items.length };
}

/** الساعة الآن بتوقيت السعودية ضمن الفترة؟ تساوي الطرفين يعني كل اليوم، والفترة قد تعبر منتصف الليل. */
function withinHours(from, to, now = Date.now()) {
  if (from % 24 === to % 24) return true;
  const h = new Date(now + 3 * 3600000).getUTCHours();
  return from < to ? h >= from && h < to : h >= from || h < to;
}

function createAdminGuard({ store, control }) {
  const off = () => process.env.ADMIN_SECURITY_OFF === 'true';
  const exempt = (admin) => admin.role === 'owner' && control.get('adminApp.ownerExempt');
  const all = () => {
    if (!store.adminDevices || typeof store.adminDevices !== 'object') store.adminDevices = {};
    return store.adminDevices;
  };
  const keyOf = (username) => String(username || '').toLowerCase();
  const devicesOf = (username) => (Object.prototype.hasOwnProperty.call(all(), keyOf(username)) ? all()[keyOf(username)] : []);
  const find = (username, id) => devicesOf(username).find((d) => d.id === id);
  // المتصفح يرسل هذه الترويسات مع كل طلب كتابة، وتطبيق الجوال لا يرسلها.
  const fromBrowser = (req) => Boolean(req.headers.origin || req.headers['sec-fetch-site']);

  /** قيود المكان والوقت، لكل طلب. */
  function place(req, admin) {
    if (off() || exempt(admin)) return null;
    const ips = parseIps(control.get('adminApp.ipAllow'));
    if (ips.count) {
      const ip = plainIp(req.ip);
      const v = net.isIP(ip);
      if (!v || !ips.list.check(ip, v === 4 ? 'ipv4' : 'ipv6')) return deny(403, 'ADMIN_IP_DENIED', 'الدخول إلى الإدارة غير مسموح من هذه الشبكة.');
    }
    if (!withinHours(control.get('adminApp.hourFrom'), control.get('adminApp.hourTo'))) return deny(403, 'ADMIN_HOURS', 'الإدارة مغلقة الآن. حاول في ساعات العمل المحددة.');
    return null;
  }

  const portalClosed = () => !off() && !control.get('adminApp.staffPortal');
  const portalDenied = () => deny(403, 'STAFF_PORTAL_OFF', 'لوحة الإشراف داخل التطبيق متوقفة حالياً.');

  /** عند الدخول وبعد صحة كلمة المرور: يسجل الجهاز ويقرر. يعيد { deny } أو { claims } للرمز. */
  function login(req, admin, { staff = false } = {}) {
    const stop = place(req, admin);
    if (stop) return { deny: stop };
    if (staff) return portalClosed() ? { deny: portalDenied() } : { claims: {} };
    const free = off() || exempt(admin);
    const web = fromBrowser(req);
    if (web && !free && !control.get('adminApp.web')) return { deny: deny(403, 'ADMIN_WEB_OFF', 'الدخول من المتصفح متوقف. استخدم تطبيق الإدارة.') };
    const old = free ? null : outdated(req, web);
    if (old) return { deny: old };
    const b = req.body || {};
    const id = DEVICE_ID.test(String(b.deviceId || '')) ? String(b.deviceId) : '';
    const approval = control.get('adminApp.deviceApproval') && !free;
    if (!id) {
      return approval ? { deny: deny(403, 'ADMIN_DEVICE_REQUIRED', 'حدّث تطبيق الإدارة ثم أعد المحاولة: الدخول مقصور على الأجهزة المعتمدة.') } : { claims: web ? { w: 1 } : {} };
    }
    const now = new Date().toISOString();
    let d = find(admin.username, id);
    if (d && d.status === 'blocked') return { deny: deny(403, 'ADMIN_DEVICE_BLOCKED', 'هذا الجهاز محظور من دخول الإدارة.') };
    const max = control.get('adminApp.maxDevices');
    if (!free && max > 0 && !(d && d.status === 'approved') && devicesOf(admin.username).filter((x) => x.status === 'approved').length >= max) {
      return { deny: deny(403, 'ADMIN_DEVICE_LIMIT', `وصل هذا الحساب إلى الحد الأعلى للأجهزة (${max}). اطلب حذف جهاز قديم.`) };
    }
    if (!d) {
      d = { id, status: 'pending', firstAt: now };
      const list = [...devicesOf(admin.username), d];
      // الأقدم غير المعتمد يخرج أولاً.
      while (list.length > MAX_DEVICES) list.splice(Math.max(0, list.findIndex((x) => x.status === 'pending')), 1);
      all()[keyOf(admin.username)] = list;
    }
    Object.assign(d, { name: text(b.deviceName, 60) || (web ? 'متصفح' : 'جوال'), web, build: web ? 0 : buildOf(req), ip: plainIp(req.ip), lastAt: now });
    if (!approval) d.status = 'approved';
    if (d.status !== 'approved') return { deny: deny(403, 'ADMIN_DEVICE_PENDING', 'هذا جهاز جديد. سُجّل طلبه، ويمكنك الدخول بعد أن يعتمده المالك.') };
    return { claims: { dv: id, ...(web ? { w: 1 } : {}) } };
  }

  /** لكل طلب بجلسة قائمة، فيسري الحظر وتغيير القيود فوراً. */
  function check(req, admin, claims = {}) {
    const stop = place(req, admin);
    if (stop) return stop;
    if (admin.staffUser || claims.sp) return portalClosed() ? portalDenied() : null;
    const free = off() || exempt(admin);
    if (claims.w && !free && !control.get('adminApp.web')) return deny(401, 'ADMIN_WEB_OFF', 'الدخول من المتصفح متوقف. استخدم تطبيق الإدارة.');
    const old = free ? null : outdated(req, Boolean(claims.w) || fromBrowser(req));
    if (old) return old;
    if (claims.dv) {
      const d = find(admin.username, claims.dv);
      if (!d || d.status !== 'approved') return deny(401, 'ADMIN_DEVICE_REVOKED', 'أُلغي اعتماد هذا الجهاز. سجّل الدخول من جديد.');
      d.lastAt = new Date().toISOString();
      if (!d.web && buildOf(req)) d.build = buildOf(req);
    } else if (!free && control.get('adminApp.deviceApproval')) {
      return deny(401, 'ADMIN_DEVICE_REQUIRED', 'الدخول مقصور على الأجهزة المعتمدة. سجّل الدخول من جديد.');
    }
    return null;
  }

  /** هوية تطبيق الإدارة: تظهر قبل الدخول، فلا شيء سري فيها. */
  const identity = () => ({
    title: control.get('adminApp.title'),
    subtitle: control.get('adminApp.subtitle'),
    note: control.get('adminApp.note'),
    logoUrl: control.get('adminApp.logoUrl'),
    accent: control.get('adminApp.accent'),
    tone: control.get('adminApp.tone'),
    installName: control.get('adminApp.installName'),
    idleMinutes: control.get('adminApp.idleMinutes'),
  });

  let release = null;
  const useRelease = (r) => { release = r; };
  /** نسخة تطبيق الجوال من ترويسته؛ النسخ قبل هذه الميزة لا ترسلها فتُعد قديمة. */
  const buildOf = (req) => Number(/^\d{1,7}$/.exec(String(req.headers['x-admin-build'] || '')) || 0);
  /** نسخة أقدم من المسموح. المتصفح يعمل دائماً بآخر نسخة. */
  function outdated(req, web) {
    const min = release ? release.minBuild() : 0;
    return min && !web && buildOf(req) < min ? deny(426, 'ADMIN_UPDATE_REQUIRED', `نسخة تطبيق الإدارة قديمة. ثبّت النسخة ${min} أو أحدث من رابط التثبيت.`) : null;
  }
  const forget = (username) => delete all()[keyOf(username)];

  return { login, check, identity, useRelease, release: () => release, devicesOf, find, forget, webOpen: () => off() || control.get('adminApp.web') || control.get('adminApp.ownerExempt'), ip: (req) => plainIp(req.ip), pending: () => Object.values(all()).flat().filter((d) => d.status === 'pending').length };
}

module.exports = { createAdminGuard, parseIps, withinHours };
