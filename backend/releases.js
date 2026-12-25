'use strict';
// إصدارات تطبيق المستخدمين: رابط تحميل مباشر ثابت (/download) يعطي آخر ملف دائماً،
// والتحديث التلقائي الذي يعتمد كل إصدار جديد ويُظهر رسالته للمستخدمين دون تدخل.
const { page } = require('./share_page_html');

const CHECK_MS = 10 * 60 * 1000;
const HOUR = 3600000;
const APK = /^https:\/\/github\.com\/[\w.-]+\/[\w.-]+\/releases\/download\/[\w.-]+\/[\w.-]+\.apk$/;

function createReleases({ store, saveStore, control, keys, files, baseOf, notify, events }) {
  // يُستبدل في الاختبارات.
  const net = { fetch: (...a) => fetch(...a) };
  const { repo } = files;
  let checkedAt = 0;
  let running = null;
  let failed = '';

  function ensure() {
    const r = store.releases && typeof store.releases === 'object' ? store.releases : (store.releases = {});
    if (!Array.isArray(r.list)) r.list = [];
    r.announced = Number(r.announced) || 0;
    return r;
  }
  ensure();
  events.on('store.loaded', ensure);
  const latest = () => ensure().list[0] || null;

  /**
   * بديل واجهة GitHub البرمجية: حدّها يُحسب على عنوان الشبكة، والخطة المجانية تشارك عنوانها مع خوادم أخرى.
   * صفحة الإصدارات العامة تذكرها بتواريخها، ويُتأكد من وجود ملف كل إصدار جديد قبل اعتماده.
   */
  async function fromPage(status) {
    const site = `https://github.com/${repo()}/releases`;
    const res = await net.fetch(site, { headers: { 'User-Agent': 'haraj-backend' }, signal: AbortSignal.timeout(8000) });
    if (!res.ok) throw new Error(`GitHub ${status}, page ${res.status}`);
    const known = ensure().list;
    const out = [];
    for (const entry of (await res.text()).split('<section').slice(1)) {
      const tag = (/\/releases\/tag\/(v[\w.-]*demo\.\d+)"/.exec(entry) || [])[1];
      const at = (/datetime="(\d{4}-\d\d-\d\dT[^"]+)"/.exec(entry) || [])[1];
      if (!tag || !at) continue;
      const old = known.find((r) => r.tag === tag);
      const url = `${site}/download/${tag}/app-release.apk`;
      if (!old) {
        const file = await net.fetch(url, { method: 'HEAD', redirect: 'manual', signal: AbortSignal.timeout(8000) });
        if (file.status !== 302 && file.status !== 200) continue;
      }
      out.push({ tag_name: tag, published_at: old ? old.publishedAt : at, assets: [{ name: 'app-release.apk', browser_download_url: url, size: old ? old.size : 0 }] });
    }
    return out;
  }

  async function load() {
    const token = keys().get('github.token');
    const ask = (auth) => net.fetch(`https://api.github.com/repos/${repo()}/releases?per_page=15`, {
      headers: { Accept: 'application/vnd.github+json', 'User-Agent': 'haraj-backend', ...(auth ? { Authorization: `Bearer ${auth}` } : {}) },
      signal: AbortSignal.timeout(8000),
    });
    let res = await ask(token);
    // المفتاح منتهٍ أو بلا صلاحية: تُقرأ بدونه إن كان المستودع عاماً.
    if (token && [401, 403, 404].includes(res.status)) res = await ask('');
    const body = res.ok ? await res.json() : await fromPage(res.status);
    const list = (Array.isArray(body) ? body : [])
      .map((r) => {
        const m = /demo\.(\d+)$/.exec(String(r.tag_name || ''));
        const apk = (r.assets || []).find((a) => a.name === 'app-release.apk' && APK.test(String(a.browser_download_url)));
        return m && apk && !r.draft
          ? { build: Number(m[1]), tag: String(r.tag_name), apkUrl: apk.browser_download_url, size: Number(apk.size) || 0, publishedAt: String(r.published_at || '') }
          : null;
      })
      .filter(Boolean)
      .sort((a, b) => b.build - a.build)
      .slice(0, 10);
    checkedAt = Date.now();
    const r = ensure();
    if (list.length && JSON.stringify(list) !== JSON.stringify(r.list)) {
      r.list = list;
      saveStore(store);
    }
    announce();
    return latest();
  }

  /** يفحص الجديد الآن (طلب واحد مشترك مهما كثر المنتظرون). */
  function refresh() {
    if (!running) running = load().then((r) => { failed = ''; return r; }, (e) => { failed = 'تعذر الوصول إلى GitHub'; throw e; }).finally(() => { running = null; });
    return running;
  }
  /** فحص في الخلفية إن مرّت المدة، بلا تأخير لمن طلب. */
  function touch(always = false) {
    if (always !== true && !control.get('update.auto')) return;
    if (Date.now() - checkedAt < CHECK_MS) return announce();
    checkedAt = Date.now();
    refresh().catch((e) => console.warn('releases:', e && e.message));
  }

  /** أحدث إصدار مضت مهلته، وأقل بناء مسموح حسب طريقة التحديث. */
  function auto(now = Date.now()) {
    if (!control.get('update.auto')) return { latest: 0, min: 0, release: null };
    const age = (r) => now - Date.parse(r.publishedAt);
    const delay = control.get('update.delayMin') * 60000;
    const release = ensure().list.find((r) => age(r) >= delay) || null;
    if (!release) return { latest: 0, min: 0, release: null };
    const mode = control.get('update.mode');
    let min = 0;
    if (mode === 'required') min = release.build;
    if (mode === 'grace') {
      const old = ensure().list.find((r) => age(r) >= delay + control.get('update.graceHours') * HOUR);
      min = old ? old.build : 0;
    }
    return { latest: release.build, min, release };
  }

  /** إشعار واحد لكل إصدار يصل شاشة الجوال والجرس. */
  function announce() {
    if (!control.get('update.auto') || !control.get('update.push')) return;
    const { release } = auto();
    const r = ensure();
    if (!release || release.build <= r.announced) return;
    r.announced = release.build;
    const cfg = store.appConfig || {};
    notify({
      title: cfg.updateTitle || 'تحديث جديد متاح 🎉',
      body: cfg.updateMessage || 'حمّل النسخة الجديدة الآن وثبّتها فوق الحالية دون حذفها.',
      raw: cfg.updateTitle || cfg.updateMessage ? 'all' : '',
      audience: 'all',
      kind: 'update',
      ref: String(release.build),
    });
    saveStore(store);
  }

  /** إعدادات التطبيق كما تُنشر: الأكبر من رقم الإدارة والتلقائي، ورابط تحميل مباشر دائماً. */
  function applyTo(appConfig, base) {
    touch();
    const a = auto();
    const min = Math.max(Number(appConfig.minBuild) || 0, a.min);
    return {
      ...appConfig,
      latestBuild: Math.max(Number(appConfig.latestBuild) || 0, a.latest, min),
      minBuild: min,
      updateUrl: appConfig.updateUrl || (base ? `${base}/download` : ''),
    };
  }

  /** للإدارة: رابط التحميل يمر بالخادم، فيعمل من أي متصفح والمستودع خاص. */
  const shown = (r, req) => r && { ...r, apkUrl: `${baseOf(req)}/download/build/${r.build}` };

  function register(app) {
    // رابط ثابت يبدأ تنزيل آخر ملف مباشرة، بلا صفحة وسيطة.
    app.get('/download', async (req, res) => {
      const custom = String((store.appConfig || {}).updateUrl || '');
      const ios = /iPhone|iPad|iPod/.test(String(req.headers['user-agent'] || ''));
      const store_ = ios ? control.get('share.iosUrl') : control.get('share.androidUrl');
      res.set({ 'Cache-Control': 'no-store', Vary: 'User-Agent', 'X-Robots-Tag': 'noindex' });
      if (store_) return res.redirect(302, store_);
      if (!latest()) await refresh().catch((e) => console.warn('releases:', e && e.message));
      else touch(true);
      const newest = latest();
      const to = ios ? '' : newest ? await files.link(newest.tag, 'app-release.apk') : /^https:\/\//.test(custom) ? custom : '';
      if (to) return res.redirect(302, to);
      const appName = (store.appearance || {}).appName || 'حراج السعودية';
      page(res, ios ? 200 : 503, {
        title: ios ? `${appName} على الآيفون قريباً` : 'التحميل غير متاح الآن',
        appName,
        body: ios ? '<h1>نسخة الآيفون قريباً</h1><p>التطبيق متاح الآن لجوالات أندرويد. افتح الرابط من جوال أندرويد لتحميله.</p>' : '<h1>التحميل غير متاح الآن</h1><p>أعد المحاولة بعد دقائق.</p>',
      });
    });
    // إصدار محدد من المعروض في الإدارة.
    app.get('/download/build/:build', async (req, res, next) => {
      const r = ensure().list.find((x) => String(x.build) === req.params.build);
      if (!r) return next();
      res.set({ 'Cache-Control': 'no-store', 'X-Robots-Tag': 'noindex' });
      return res.redirect(302, await files.link(r.tag, 'app-release.apk'));
    });
  }

  return { net, latest, refresh, touch, auto, applyTo, register, error: () => failed, checkedAt: () => checkedAt, list: () => ensure().list, listFor: (req) => ensure().list.map((r) => shown(r, req)) };
}

module.exports = { createReleases };
