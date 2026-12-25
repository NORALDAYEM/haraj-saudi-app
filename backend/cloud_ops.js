'use strict';
// إدارة التخزين السحابي من تطبيق الإدارة (للمالك فقط): حالة التخزين، نقل الملفات القديمة
// إلى السحابة، والنسخ الاحتياطي اليومي لكل بيانات التطبيق.

const { storeLandmarks } = require('./ad_boards');
const { storeThemeScenes } = require('./themes');
const crypto = require('crypto');
const { createBackups, registerBackupRoutes, pick, groupOf, cleanGroups, ALL } = require('./backups');

const KEEP_BACKUPS = 60;

function createCloudOps({ store, storage, applyLoadedStore, saveStore, keys }) {
  const state = {
    migrating: false,
    moved: 0,
    failed: 0,
    total: 0,
    lastError: '',
    startedAt: null,
    finishedAt: null,
    backingUp: false,
  };
  const backups = createBackups({ store, storage, saveStore, state });

  async function startMigration() {
    if (state.migrating || !storage.objectStore()) return false;
    Object.assign(state, { migrating: true, moved: 0, failed: 0, total: 0, lastError: '', startedAt: new Date().toISOString(), finishedAt: null });
    storage
      .migrateToCloud((p) => Object.assign(state, p))
      .then((r) => Object.assign(state, r))
      .catch((e) => {
        state.lastError = String((e && (e.name || e.message)) || e).slice(0, 160);
      })
      .finally(() => {
        state.migrating = false;
        state.finishedAt = new Date().toISOString();
        if (state.moved) console.log(`cloud: moved ${state.moved} media files to ${storage.objectStore() ? storage.objectStore().name : 'cloud'}`);
      });
    return true;
  }

  async function backupNow() {
    if (state.backingUp) throw new Error('A backup is already running');
    state.backingUp = true;
    try {
      const r = await storage.backupToCloud(store);
      // الاحتفاظ بآخر 60 نسخة (نحو 15 يوماً).
      const os = storage.objectStore();
      const all = await storage.listBackups(1000);
      for (const old of all.slice(KEEP_BACKUPS)) await os.del(old.key).catch(() => {});
      return r;
    } finally {
      state.backingUp = false;
    }
  }

  /**
   * النسخ الدوري حسب الجدول الذي تضبطه الإدارة (backups.js) + نقل أي ملفات محلية متبقية. وبدون قاعدة بيانات (قرص Render مؤقت)
   * تُرفع البيانات للسحابة كل 10 دقائق عند تغيّرها، فتبقى محفوظة وتُستعاد تلقائياً بعد إعادة التشغيل.
   */
  function startSchedule() {
    const tick = async () => {
      if (!(await backups.tick())) return;
      const c = await storage.mediaCounts().catch(() => null);
      if (c && c.local > 0) startMigration();
    };
    // صور معالم الدول ملفات في مخزن التطبيق. ما لم يُنسخ منها يُعاد كل ساعة، وتظهر حتى ذلك من ملفها المرفق.
    const landmarks = () => storeLandmarks({ store, storage, saveStore }).then(() => storeThemeScenes({ store, storage, saveStore })).catch((e) => console.warn('landmarks store failed:', e && (e.name || e.message)));
    setTimeout(landmarks, 3 * 60 * 1000).unref();
    setInterval(landmarks, 60 * 60 * 1000).unref();
    // المهلة الأولى تترك الخادم يكمل إقلاعه.
    setTimeout(() => setInterval(tick, 60 * 1000).unref(), 4 * 60 * 1000).unref();
    let lastHash = '';
    setInterval(async () => {
      if (storage.usingDatabase() || !storage.objectStore() || state.backingUp) return;
      const hash = crypto.createHash('sha1').update(JSON.stringify(store)).digest('hex');
      if (hash === lastHash) return;
      try {
        await storage.syncLatest(store);
        lastHash = hash;
      } catch (e) {
        console.warn('cloud sync failed:', e && (e.name || e.message));
      }
    }, 10 * 60 * 1000).unref();
  }

  /** مفتاح محفوظ في نسخة ولا يُفك تشفيره يعني أن SESSION_SECRET تغيّر بعدها. */
  const savedKeys = (data) => Object.keys(((data.integrations || {}).keys) || {});
  const size = (x) => (Array.isArray(x) ? x.length : Object.keys(x || {}).length);
  async function preview(key) {
    const data = await storage.readBackup(key);
    if (!data) return null;
    const ids = savedKeys(data);
    return {
      groups: ALL.filter((g) => Object.keys(data).some((k) => k !== storage.MEDIA_INDEX && groupOf(k) === g)),
      users: size(data.users), listings: size(data.listings), jobs: size(data.jobs), chats: size(data.chats), requests: size(data.shippingRequests), coins: size(data.grants),
      keys: ids.length, readableKeys: ids.filter((id) => keys().readable(data.integrations.keys[id])).length,
      current: { users: size(store.users), listings: size(store.listings) },
    };
  }

  /**
   * يستبدل بيانات التطبيق بنسخة محفوظة، كلها أو الأقسام المختارة فقط. يُحفظ الوضع الحالي نسخةً أولاً، ويبقى حساب المالك الذي
   * ينفذ العملية كما هو، ومفاتيح الربط الحالية تبقى مكان ما لا يُفك تشفيره.
   */
  async function restore(key, admin, groups = ALL) {
    if (state.backingUp || state.restoring) throw new Error('A backup is already running');
    state.restoring = true;
    try {
      const data = await storage.readBackup(key);
      if (!data) return null;
      const part = pick(data, groups);
      if (!Object.keys(part).length || ('users' in part && !storage.hasUsers(part))) return null;
      const before = await storage.backupToCloud(store);
      const mineKey = Object.keys(store.admins || {}).find((k) => k.toLowerCase() === String(admin.username).toLowerCase());
      const mine = mineKey && store.admins[mineKey];
      const now = { ...((store.integrations || {}).keys || {}) };
      const media = { ...part, [storage.MEDIA_INDEX]: data[storage.MEDIA_INDEX] };
      applyLoadedStore({ ...store, ...part });
      if (mine) {
        for (const k of Object.keys(store.admins)) if (k.toLowerCase() === mineKey.toLowerCase()) delete store.admins[k];
        store.admins[mineKey] = mine;
      }
      store.integrations = store.integrations && typeof store.integrations === 'object' ? store.integrations : {};
      const box = (store.integrations.keys = store.integrations.keys && typeof store.integrations.keys === 'object' ? store.integrations.keys : {});
      const lost = [];
      for (const id of new Set([...Object.keys(box), ...Object.keys(now)])) {
        // مفاتيح السحابة التي قرأت النسخة تعمل الآن، فلا تُستبدل بقديمة.
        const live = now[id] && keys().readable(now[id]);
        if (live && (id.startsWith('e2.') || !keys().readable(box[id]))) box[id] = now[id];
        else if (!keys().readable(box[id])) {
          delete box[id];
          lost.push(id);
        }
      }
      saveStore(store);
      const linked = await storage.relinkMedia(media).catch((e) => ({ linked: 0, missing: 0, error: String(e.message || e).slice(0, 120) }));
      return { users: size(store.users), listings: size(store.listings), media: linked, lostKeys: lost, safety: before.key };
    } finally {
      state.restoring = false;
    }
  }

  return { state, startMigration, backupNow, startSchedule, preview, restore, backups };
}

function registerCloudRoutes(app, { store, saveStore, storage, adminApi, ops }) {
  const { requirePerm, requireReauth, forbidden } = adminApi;
  const notConfigured = (res) =>
    res.status(400).json({ error: 'أكمل مفاتيح التخزين السحابي واحفظها أولاً.', code: 'STORAGE_NOT_CONFIGURED' });

  app.get('/api/admin/storage', requirePerm('storage.view', 'storage.manage', 'storage.backup'), async (req, res) => {
    const os = storage.objectStore();
    const counts = await storage.mediaCounts().catch(() => ({ local: 0, localBytes: 0, cloud: 0 }));
    let backups = [];
    let error = '';
    if (os) {
      backups = await storage.listBackups(60).catch((e) => {
        error = String((e && (e.name || e.message)) || e).slice(0, 160);
        return [];
      });
    }
    res.json({
      ok: true,
      configured: Boolean(os),
      bucket: os ? os.bucket || os.name : '',
      autoBucket: Boolean(os && os.autoBucket),
      database: storage.usingDatabase(),
      counts,
      migration: { ...ops.state },
      backups,
      error,
    });
  });

  const badKey = (res) => res.status(400).json({ error: 'اختر نسخة من القائمة.', code: 'INVALID_INPUT' });
  const failed = (res, e) => res.status(502).json({ error: `تعذرت قراءة النسخة: ${String((e && (e.name || e.message)) || e).slice(0, 120)}`, code: 'BACKUP_FAILED' });
  // الاسترداد يستبدل كل شيء حتى حسابات المشرفين، فهو للمالك وحده.
  const ownerOnly = (req, res, next) => (req.admin.role === 'owner' ? next() : forbidden(res, 'استرداد النسخ للمالك فقط.'));

  registerBackupRoutes(app, { store, storage, adminApi, backups: ops.backups, saveStore, ownerOnly });

  app.get('/api/admin/storage/backup-info', requirePerm('storage.backup'), ownerOnly, async (req, res) => {
    if (!storage.objectStore()) return notConfigured(res);
    if (!storage.isBackupKey(req.query.key)) return badKey(res);
    try {
      const info = await ops.preview(String(req.query.key));
      if (!info) return res.status(404).json({ error: 'النسخة غير موجودة في السحابة.', code: 'NOT_FOUND' });
      return res.json({ ok: true, info });
    } catch (e) {
      return failed(res, e);
    }
  });

  app.post('/api/admin/storage/restore', requirePerm('storage.backup'), ownerOnly, requireReauth, async (req, res) => {
    if (!storage.objectStore()) return notConfigured(res);
    const key = (req.body || {}).key;
    if (!storage.isBackupKey(key)) return badKey(res);
    const groups = req.body.groups === undefined ? ALL : cleanGroups(req.body.groups);
    if (!groups.length) return res.status(400).json({ error: 'اختر قسماً واحداً على الأقل.', code: 'INVALID_INPUT' });
    try {
      const result = await ops.restore(key, req.admin, groups);
      if (!result) return res.status(409).json({ error: 'هذه النسخة بلا بيانات في الأقسام المختارة، فلم يتغير شيء.', code: 'EMPTY_BACKUP' });
      adminApi.audit(req, 'storage.restore', { key, groups, users: result.users, safety: result.safety });
      await storage.flush();
      return res.json({ ok: true, result });
    } catch (e) {
      return failed(res, e);
    }
  });

  app.post('/api/admin/storage/migrate', requirePerm('storage.backup'), async (req, res) => {
    if (!storage.objectStore()) return notConfigured(res);
    const started = await ops.startMigration();
    adminApi.audit(req, 'storage.migrate', { started });
    res.json({ ok: true, started, migration: { ...ops.state } });
  });

  app.post('/api/admin/storage/backup', requirePerm('storage.backup'), async (req, res) => {
    if (!storage.objectStore()) return notConfigured(res);
    try {
      const r = await ops.backupNow();
      adminApi.audit(req, 'storage.backup', {});
      res.json({ ok: true, backup: r });
    } catch (e) {
      res.status(502).json({ error: `فشل النسخ الاحتياطي: ${String((e && (e.name || e.message)) || e).slice(0, 120)}`, code: 'BACKUP_FAILED' });
    }
  });
}

module.exports = { createCloudOps, registerCloudRoutes };
