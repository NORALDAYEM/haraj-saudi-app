'use strict';
// إدارة التخزين السحابي من تطبيق الإدارة (للمالك فقط): حالة التخزين، نقل الملفات القديمة
// إلى السحابة، والنسخ الاحتياطي اليومي لكل بيانات التطبيق.

const crypto = require('crypto');

const BACKUP_EVERY = 6 * 60 * 60 * 1000;
const KEEP_BACKUPS = 60;

function createCloudOps({ store, storage }) {
  const state = {
    migrating: false,
    moved: 0,
    failed: 0,
    total: 0,
    lastError: '',
    startedAt: null,
    finishedAt: null,
    backingUp: false,
    lastBackup: null,
    lastBackupError: '',
  };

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
      state.lastBackup = r;
      state.lastBackupError = '';
      // الاحتفاظ بآخر 60 نسخة (نحو 15 يوماً).
      const os = storage.objectStore();
      const all = await storage.listBackups(1000);
      for (const old of all.slice(KEEP_BACKUPS)) await os.del(old.key).catch(() => {});
      return r;
    } catch (e) {
      state.lastBackupError = String((e && (e.name || e.message)) || e).slice(0, 160);
      throw e;
    } finally {
      state.backingUp = false;
    }
  }

  /**
   * نسخة احتياطية كل 6 ساعات + نقل أي ملفات محلية متبقية. وبدون قاعدة بيانات (قرص Render مؤقت)
   * تُرفع البيانات للسحابة كل 10 دقائق عند تغيّرها، فتبقى محفوظة وتُستعاد تلقائياً بعد إعادة التشغيل.
   */
  function startSchedule() {
    const tick = async () => {
      if (!storage.objectStore()) return;
      await backupNow().catch((e) => console.warn('cloud backup failed:', e && (e.name || e.message)));
      const c = await storage.mediaCounts().catch(() => null);
      if (c && c.local > 0) startMigration();
    };
    setTimeout(tick, 5 * 60 * 1000).unref();
    setInterval(tick, BACKUP_EVERY).unref();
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

  return { state, startMigration, backupNow, startSchedule };
}

function registerCloudRoutes(app, { storage, adminApi, ops }) {
  const { requirePerm } = adminApi;
  const ownerOnly = (req, res) => {
    if (!req.admin || req.admin.role !== 'owner') {
      res.status(403).json({ error: 'التخزين السحابي للمالك فقط.', code: 'FORBIDDEN' });
      return false;
    }
    return true;
  };
  const notConfigured = (res) =>
    res.status(400).json({ error: 'أكمل مفاتيح التخزين السحابي واحفظها أولاً.', code: 'STORAGE_NOT_CONFIGURED' });

  app.get('/api/admin/storage', requirePerm('settings.edit'), async (req, res) => {
    if (!ownerOnly(req, res)) return;
    const os = storage.objectStore();
    const counts = await storage.mediaCounts().catch(() => ({ local: 0, localBytes: 0, cloud: 0 }));
    let backups = [];
    let error = '';
    if (os) {
      backups = await storage.listBackups(10).catch((e) => {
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

  app.post('/api/admin/storage/migrate', requirePerm('settings.edit'), async (req, res) => {
    if (!ownerOnly(req, res)) return;
    if (!storage.objectStore()) return notConfigured(res);
    const started = await ops.startMigration();
    res.json({ ok: true, started, migration: { ...ops.state } });
  });

  app.post('/api/admin/storage/backup', requirePerm('settings.edit'), async (req, res) => {
    if (!ownerOnly(req, res)) return;
    if (!storage.objectStore()) return notConfigured(res);
    try {
      const r = await ops.backupNow();
      res.json({ ok: true, backup: r });
    } catch (e) {
      res.status(502).json({ error: `فشل النسخ الاحتياطي: ${String((e && (e.name || e.message)) || e).slice(0, 120)}`, code: 'BACKUP_FAILED' });
    }
  });
}

module.exports = { createCloudOps, registerCloudRoutes };
