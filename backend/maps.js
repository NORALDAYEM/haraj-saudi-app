'use strict';
// الخرائط: Google (خرائط وصور فضائية + بحث الأماكن + العناوين) عند ضبط المفتاح،
// وإلا OpenStreetMap مجاناً. البحث والعناوين تمر عبر السيرفر لحماية الحصة وتخزين النتائج مؤقتاً.

const DAY = 24 * 60 * 60 * 1000;
const UA = 'HarajSaudi/1.0 (support@haraj-saudi.app)';

function registerMapRoutes(app, { store, saveStore, requireAppKey, keys, adminApi }) {
  const key = () => (keys().get('google.mapsKey') || '').trim();
  const googleOn = () => Boolean(key()) && (store.appConfig || {}).mapsUseGoogle !== false;
  const sessions = { roadmap: null, satellite: null, forKey: '' };
  const cache = new Map();
  const remember = (k, v) => {
    cache.set(k, { v, at: Date.now() });
    if (cache.size > 800) cache.delete(cache.keys().next().value);
    return v;
  };
  const recall = (k, ttl) => {
    const c = cache.get(k);
    return c && Date.now() - c.at < ttl ? c.v : undefined;
  };
  const timed = (url, opts = {}) => fetch(url, { ...opts, signal: AbortSignal.timeout(8000) });

  /** جلسة بلاطات Google (صالحة نحو أسبوعين) لكل نوع خريطة. */
  async function tileSession(mapType) {
    const k = key();
    if (sessions.forKey !== k) {
      sessions.roadmap = null;
      sessions.satellite = null;
      sessions.forKey = k;
    }
    const s = sessions[mapType];
    if (s && s.expiresAt - Date.now() > DAY) return s.session;
    // الصور الفضائية مع أسماء الشوارع والأحياء فوقها (هجين).
    const body = { mapType, language: 'ar', region: 'SA', ...(mapType === 'satellite' ? { layerTypes: ['layerRoadmap'] } : {}) };
    const r = await timed(`https://tile.googleapis.com/v1/createSession?key=${encodeURIComponent(k)}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    });
    const d = await r.json().catch(() => ({}));
    if (!r.ok || !d.session) throw new Error(`createSession ${r.status} ${(d.error && d.error.status) || ''}`);
    sessions[mapType] = { session: d.session, expiresAt: Number(d.expiry) * 1000 || Date.now() + 10 * DAY };
    return d.session;
  }

  // ── الإدارة (صلاحية «إعدادات الخرائط»): حالة Google والتبديل بينها وبين الخرائط المجانية ──
  if (adminApi) {
    const { requirePerm, audit } = adminApi;
    app.get('/api/admin/maps', requirePerm('maps.manage', 'settings.edit'), async (req, res) => {
      const hasKey = Boolean(key());
      const out = { ok: true, hasKey, useGoogle: (store.appConfig || {}).mapsUseGoogle !== false, provider: googleOn() ? 'google' : 'osm' };
      if (googleOn()) {
        try {
          await tileSession('roadmap');
          out.googleOk = true;
          out.satellite = Boolean(await tileSession('satellite').catch(() => null));
        } catch (e) {
          out.googleOk = false;
          out.error = 'تعذّر تشغيل خرائط Google: فعّل Map Tiles API والفوترة في Google Cloud وتأكد من المفتاح.';
        }
      }
      out.cached = cache.size;
      res.json(out);
    });
    app.put('/api/admin/maps', requirePerm('maps.manage', 'settings.edit'), (req, res) => {
      const b = req.body || {};
      if (typeof b.useGoogle !== 'boolean') return res.status(400).json({ error: 'useGoogle must be boolean.', code: 'INVALID_INPUT' });
      store.appConfig = { ...(store.appConfig || {}), mapsUseGoogle: b.useGoogle };
      if (b.clearCache === true) cache.clear();
      audit(req, 'maps.update', { useGoogle: b.useGoogle });
      saveStore(store);
      res.json({ ok: true, useGoogle: b.useGoogle });
    });
  }

  app.get('/api/maps/config', requireAppKey, async (req, res) => {
    const osm = {
      ok: true,
      provider: 'osm',
      tiles: { roadmap: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png' },
      attribution: 'OpenStreetMap',
      search: true,
    };
    if (!googleOn()) return res.json(osm);
    try {
      const [road, sat] = await Promise.all([tileSession('roadmap'), tileSession('satellite').catch(() => null)]);
      const k = encodeURIComponent(key());
      const tiles = { roadmap: `https://tile.googleapis.com/v1/2dtiles/{z}/{x}/{y}?session=${road}&key=${k}` };
      if (sat) tiles.satellite = `https://tile.googleapis.com/v1/2dtiles/{z}/{x}/{y}?session=${sat}&key=${k}`;
      res.set('Cache-Control', 'private, max-age=3600');
      return res.json({ ok: true, provider: 'google', tiles, attribution: 'Google', search: true });
    } catch (e) {
      console.warn('google maps tiles unavailable, using OSM:', e && e.message);
      return res.json({ ...osm, googleError: 'تعذّر تشغيل خرائط Google: تأكد من المفتاح وتفعيل Map Tiles API والفوترة.' });
    }
  });

  /** بحث عن مكان أو عنوان بالاسم. */
  app.get('/api/maps/search', requireAppKey, async (req, res) => {
    const q = String(req.query.q || '').trim().slice(0, 120);
    if (q.length < 2) return res.json({ ok: true, results: [] });
    const lat = Number(req.query.lat);
    const lng = Number(req.query.lng);
    const near = Number.isFinite(lat) && Number.isFinite(lng) && Math.abs(lat) <= 90 && Math.abs(lng) <= 180;
    const ck = `s|${googleOn()}|${q}|${near ? `${lat.toFixed(1)},${lng.toFixed(1)}` : ''}`;
    const hit = recall(ck, DAY);
    if (hit) return res.json({ ok: true, results: hit });
    try {
      let results = [];
      if (googleOn()) {
        const r = await timed('https://places.googleapis.com/v1/places:searchText', {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'X-Goog-Api-Key': key(),
            'X-Goog-FieldMask': 'places.displayName,places.formattedAddress,places.location',
          },
          body: JSON.stringify({
            textQuery: q,
            languageCode: 'ar',
            regionCode: 'SA',
            maxResultCount: 8,
            ...(near ? { locationBias: { circle: { center: { latitude: lat, longitude: lng }, radius: 50000 } } } : {}),
          }),
        });
        const d = await r.json().catch(() => ({}));
        if (!r.ok) throw new Error(`places ${r.status}`);
        results = (d.places || [])
          .filter((p) => p.location)
          .map((p) => ({
            name: (p.displayName && p.displayName.text) || '',
            address: p.formattedAddress || '',
            lat: p.location.latitude,
            lng: p.location.longitude,
          }));
      } else {
        const u = new URL('https://nominatim.openstreetmap.org/search');
        u.search = new URLSearchParams({ format: 'jsonv2', q, 'accept-language': 'ar', limit: '8', addressdetails: '0' }).toString();
        const r = await timed(u, { headers: { 'User-Agent': UA } });
        const d = await r.json().catch(() => []);
        results = (Array.isArray(d) ? d : []).map((p) => ({
          name: String(p.name || p.display_name || '').split('،')[0].split(',')[0],
          address: p.display_name || '',
          lat: Number(p.lat),
          lng: Number(p.lon),
        }));
      }
      return res.json({ ok: true, results: remember(ck, results.filter((x) => Number.isFinite(x.lat) && Number.isFinite(x.lng))) });
    } catch (e) {
      return res.status(502).json({ error: 'تعذّر البحث عن المكان الآن. حاول مرة أخرى.', code: 'MAPS_UNAVAILABLE', results: [] });
    }
  });

  /** العنوان التفصيلي لنقطة على الخريطة (الحي والمدينة والمنطقة والدولة). */
  app.get('/api/maps/reverse', requireAppKey, async (req, res) => {
    const lat = Number(req.query.lat);
    const lng = Number(req.query.lng);
    if (!(Number.isFinite(lat) && Number.isFinite(lng) && Math.abs(lat) <= 90 && Math.abs(lng) <= 180)) {
      return res.status(400).json({ error: 'Invalid point.', code: 'INVALID_INPUT' });
    }
    const ck = `r|${googleOn()}|${lat.toFixed(4)},${lng.toFixed(4)}`;
    const hit = recall(ck, 7 * DAY);
    if (hit) return res.json({ ok: true, address: hit });
    try {
      let a = null;
      if (googleOn()) {
        const u = new URL('https://maps.googleapis.com/maps/api/geocode/json');
        u.search = new URLSearchParams({ latlng: `${lat},${lng}`, language: 'ar', key: key() }).toString();
        const r = await timed(u);
        const d = await r.json().catch(() => ({}));
        const top = (d.results || [])[0];
        if (top) {
          const comp = (type, short = false) => {
            const c = (top.address_components || []).find((x) => (x.types || []).includes(type));
            return c ? (short ? c.short_name : c.long_name) : '';
          };
          a = {
            district: comp('sublocality') || comp('neighborhood') || comp('sublocality_level_1'),
            city: comp('locality') || comp('administrative_area_level_2'),
            region: comp('administrative_area_level_1'),
            country: comp('country', true),
            street: comp('route'),
            formatted: top.formatted_address || '',
          };
        }
      } else {
        const u = new URL('https://nominatim.openstreetmap.org/reverse');
        u.search = new URLSearchParams({ format: 'jsonv2', lat: String(lat), lon: String(lng), 'accept-language': 'ar', zoom: '18' }).toString();
        const r = await timed(u, { headers: { 'User-Agent': UA } });
        const d = await r.json().catch(() => ({}));
        const ad = d.address || {};
        if (d && d.display_name) {
          a = {
            district: ad.suburb || ad.neighbourhood || ad.quarter || ad.city_district || '',
            city: ad.city || ad.town || ad.village || ad.county || '',
            region: ad.state || ad.region || '',
            country: String(ad.country_code || '').toUpperCase(),
            street: ad.road || '',
            formatted: d.display_name,
          };
        }
      }
      if (!a) return res.json({ ok: true, address: null });
      return res.json({ ok: true, address: remember(ck, a) });
    } catch (e) {
      return res.status(502).json({ error: 'تعذّر جلب العنوان الآن.', code: 'MAPS_UNAVAILABLE' });
    }
  });
}

module.exports = { registerMapRoutes };
