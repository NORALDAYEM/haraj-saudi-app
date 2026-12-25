'use strict';
// إصدار تطبيق الإدارة نفسه: آخر نسخة منشورة، ورابط تثبيت ثابت، وطلب التحديث من المسؤولين.
const CHECK_MS = 10 * 60 * 1000;

function createAdminRelease({ control, repo }) {
  const net = { fetch: (...a) => global.fetch(...a) };
  const file = (name) => `https://github.com/${repo()}/releases/download/admin-app/${name}`;
  let info = { build: 0, size: 0, publishedAt: '' };
  let checkedAt = 0;
  let error = '';
  let running = null;

  async function load() {
    const res = await net.fetch(file('admin-web.json'), { signal: AbortSignal.timeout(10000) });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const d = await res.json();
    info = { build: Number.isInteger(d.build) && d.build > 0 ? d.build : 0, size: Number(d.apkSize) || 0, publishedAt: String(d.builtAt || '').slice(0, 30) };
  }
  function refresh() {
    checkedAt = Date.now();
    if (!running) running = load().then(() => { error = ''; }, (e) => { error = String((e && e.message) || e).slice(0, 80); }).finally(() => { running = null; });
    return running;
  }
  const touch = () => { if (Date.now() - checkedAt > CHECK_MS) refresh(); };

  /** أقل نسخة مسموحة: رقم المالك، أو آخر نسخة إن كان التحديث إلزامياً. */
  const minBuild = () => Math.max(control.get('adminApp.minBuild'), control.get('adminApp.updateMode') === 'required' ? info.build : 0);
  /** ما يحتاجه تطبيق الإدارة ليعرض رسالة التحديث، ولا شيء سري فيه. */
  function view(base) {
    touch();
    return {
      mode: control.get('adminApp.updateMode'),
      latest: info.build,
      min: minBuild(),
      message: control.get('adminApp.updateMessage'),
      title: control.get('adminApp.updateTitle'),
      style: control.get('adminApp.updateStyle'),
      remindHours: control.get('adminApp.remindHours'),
      url: control.get('adminApp.installLink') && base ? `${base}/download/admin` : '',
    };
  }

  function register(app) {
    app.get('/download/admin', (req, res) => {
      res.set({ 'Cache-Control': 'no-store', 'X-Robots-Tag': 'noindex' });
      if (control.get('adminApp.installLink')) return res.redirect(302, file('haraj-admin.apk'));
      return res.status(403).type('html').send('<!DOCTYPE html><html lang="ar" dir="rtl"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>تطبيق الإدارة</title><body style="font-family:sans-serif;text-align:center;padding:48px 20px"><h2>رابط التثبيت متوقف</h2><p>اطلب من مالك التطبيق تشغيله.</p></body></html>');
    });
  }
  return { net, refresh, view, minBuild, register, state: () => ({ ...info, checkedAt: checkedAt ? new Date(checkedAt).toISOString() : null, error }) };
}

module.exports = { createAdminRelease };
