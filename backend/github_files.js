'use strict';
// ملفات الإصدارات من GitHub والمستودع خاص أو عام: يطلب الخادم الملف بمفتاحه، فيعطيه GitHub رابطاً مؤقتاً
// يُحوَّل إليه المستخدم. المفتاح لا يغادر الخادم، والمستخدم لا يحتاج حساباً ولا يصل إلى الكود.
const LINK_MS = 60 * 1000;
const HOSTS = /^https:\/\/[a-z0-9-]+\.githubusercontent\.com\//;

function createGithubFiles({ keys }) {
  const net = { fetch: (...a) => global.fetch(...a) };
  const repo = () => String(keys().get('github.repo') || process.env.GITHUB_RELEASES_REPO || 'NORALDAYEM/haraj-saudi-app').trim();
  const links = new Map(); // tag/name ← { at, url }
  const running = new Map();
  let source = '';

  const headers = (token, accept) => ({ Accept: accept, 'User-Agent': 'haraj-backend', 'X-GitHub-Api-Version': '2022-11-28', Authorization: `Bearer ${token}` });
  const publicUrl = (tag, name) => `https://github.com/${repo()}/releases/download/${tag}/${name}`;

  async function signed(tag, name, token) {
    const api = `https://api.github.com/repos/${repo()}/releases`;
    const res = await net.fetch(`${api}/tags/${encodeURIComponent(tag)}`, { headers: headers(token, 'application/vnd.github+json'), signal: AbortSignal.timeout(8000) });
    if (!res.ok) throw new Error(`release ${res.status}`);
    const asset = ((await res.json()).assets || []).find((a) => a.name === name);
    if (!asset || !Number.isInteger(asset.id)) throw new Error('asset missing');
    // التحويل يدوي حتى لا يصل المفتاح إلى خادم الملفات.
    const file = await net.fetch(`${api}/assets/${asset.id}`, { headers: headers(token, 'application/octet-stream'), redirect: 'manual', signal: AbortSignal.timeout(8000) });
    const to = String(file.headers.get('location') || '');
    if (!HOSTS.test(to)) throw new Error(`asset ${file.status}`);
    return to;
  }

  /** رابط تنزيل الملف: مؤقت بمفتاح الخادم، أو العام إن لم يُضبط المفتاح أو رُفض. */
  function link(tag, name) {
    const id = `${tag}/${name}`;
    const token = keys().get('github.token');
    if (!token) {
      source = 'public';
      return Promise.resolve(publicUrl(tag, name));
    }
    const old = links.get(id);
    if (old && Date.now() - old.at < LINK_MS) return Promise.resolve(old.url);
    if (!running.has(id)) {
      running.set(id, signed(tag, name, token).then((url) => {
        source = 'token';
        if (links.size > 50) links.clear();
        links.set(id, { at: Date.now(), url });
        return url;
      }, (e) => {
        source = 'public';
        console.warn('github files:', e && e.message);
        return publicUrl(tag, name);
      }).finally(() => running.delete(id)));
    }
    return running.get(id);
  }

  return { net, repo, link, reset: () => links.clear(), /** token: يعمل والمستودع خاص، وpublic: يحتاجه عاماً. */ source: () => source || 'unknown' };
}

module.exports = { createGithubFiles };
