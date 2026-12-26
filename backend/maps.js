'use strict';
// الخرائط: Google (خرائط وصور فضائية + بحث الأماكن + العناوين) عند ضبط المفتاح،
// وإلا OpenStreetMap مجاناً. البحث والعناوين تمر عبر السيرفر لحماية الحصة وتخزين النتائج مؤقتاً.

const DAY = 24 * 60 * 60 * 1000;
const UA = 'HarajSaudi/1.0 (support@haraj-saudi.app)';

const PROVIDERS = ['auto', 'google', 'tomtom', 'osm'];
const TT = 'https://api.tomtom.com';

function registerMapRoutes(app, { store, saveStore, requireAppKey, keys, adminApi, control }) {
  const key = () => (keys().get('google.mapsKey') || '').trim();
  const ttKey = () => (keys().get('tomtom.apiKey') || '').trim();
  const cfg = () => store.appConfig || {};
  /** المزوّد الفعلي: اختيار الإدارة إن توفر مفتاحه، وإلا البديل المتاح، وأخيراً OpenStreetMap المجانية. */
  function provider() {
    const want = PROVIDERS.includes(cfg().mapsProvider) ? cfg().mapsProvider : 'auto';
    if (want === 'osm') return 'osm';
    const g = Boolean(key()) && (want === 'google' || cfg().mapsUseGoogle !== false);
    const t = Boolean(ttKey());
    if (want === 'tomtom') return t ? 'tomtom' : g ? 'google' : 'osm';
    return g ? 'google' : t ? 'tomtom' : 'osm';
  }
  const googleOn = () => provider() === 'google';
  const tomtomOn = () => provider() === 'tomtom';
  const tomtomTiles = () => {
    const k = encodeURIComponent(ttKey());
    return {
      roadmap: `${TT}/map/1/tile/basic/main/{z}/{x}/{y}.png?key=${k}&language=ar`,
      satellite: `${TT}/map/1/tile/sat/main/{z}/{x}/{y}.jpg?key=${k}`,
      // أسماء الشوارع والأحياء فوق صور القمر الصناعي.
      satelliteOverlay: `${TT}/map/1/tile/hybrid/main/{z}/{x}/{y}.png?key=${k}&language=ar`,
    };
  };
  async function nominatimSearch(q) {
    const u = new URL('https://nominatim.openstreetmap.org/search');
    u.search = new URLSearchParams({ format: 'jsonv2', q, 'accept-language': 'ar', limit: '8', addressdetails: '0' }).toString();
    const r = await timed(u, { headers: { 'User-Agent': UA } });
    const d = await r.json().catch(() => []);
    return (Array.isArray(d) ? d : []).map((p) => ({
      name: String(p.name || p.display_name || '').split('،')[0].split(',')[0],
      address: p.display_name || '',
      lat: Number(p.lat),
      lng: Number(p.lon),
    }));
  }
  async function nominatimReverse(lat, lng, lang) {
    const u = new URL('https://nominatim.openstreetmap.org/reverse');
    u.search = new URLSearchParams({ format: 'jsonv2', lat: String(lat), lon: String(lng), 'accept-language': lang, zoom: '18' }).toString();
    const r = await timed(u, { headers: { 'User-Agent': UA } });
    const d = await r.json().catch(() => ({}));
    const ad = d.address || {};
    if (!d || !d.display_name) return null;
    return {
      district: ad.suburb || ad.neighbourhood || ad.quarter || ad.city_district || '',
      city: ad.city || ad.town || ad.village || ad.county || '',
      region: ad.state || ad.region || '',
      regionCode: String(ad['ISO3166-2-lvl4'] || '').split('-')[1] || '',
      postal: ad.postcode || '',
      country: String(ad.country_code || '').toUpperCase(),
      street: ad.road || '',
      formatted: d.display_name,
    };
  }
  async function tomtomSearch(q, near, lat, lng) {
    const u = new URL(`${TT}/search/2/search/${encodeURIComponent(q)}.json`);
    u.search = new URLSearchParams({
      key: ttKey(),
      language: 'ar',
      limit: '8',
      ...(near ? { lat: String(lat), lon: String(lng) } : {}),
    }).toString();
    const r = await timed(u);
    const d = await r.json().catch(() => ({}));
    if (!r.ok) throw new Error(`tomtom search ${r.status}`);
    return (d.results || [])
      .filter((p) => p.position)
      .map((p) => {
        const ad = p.address || {};
        return {
          name: (p.poi && p.poi.name) || ad.streetName || ad.municipalitySubdivision || ad.municipality || '',
          address: ad.freeformAddress || '',
          lat: Number(p.position.lat),
          lng: Number(p.position.lon),
        };
      });
  }
  async function tomtomReverse(lat, lng, lang) {
    const u = new URL(`${TT}/search/2/reverseGeocode/${lat},${lng}.json`);
    u.search = new URLSearchParams({ key: ttKey(), language: lang === 'ar' ? 'ar' : 'en-GB' }).toString();
    const r = await timed(u);
    const d = await r.json().catch(() => ({}));
    if (!r.ok) throw new Error(`tomtom reverse ${r.status}`);
    const ad = ((d.addresses || [])[0] || {}).address;
    if (!ad) return null;
    return {
      district: ad.municipalitySubdivision || ad.neighbourhood || '',
      city: ad.municipality || ad.countrySecondarySubdivision || '',
      region: ad.countrySubdivisionName || ad.countrySubdivision || '',
      regionCode: ad.countrySubdivisionCode || '',
      postal: ad.postalCode || '',
      country: String(ad.countryCode || '').toUpperCase(),
      street: ad.streetName || '',
      formatted: ad.freeformAddress || '',
    };
  }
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
      const hasTomTom = Boolean(ttKey());
      const p = provider();
      const out = {
        ok: true,
        hasKey,
        hasTomTom,
        useGoogle: cfg().mapsUseGoogle !== false,
        choice: PROVIDERS.includes(cfg().mapsProvider) ? cfg().mapsProvider : 'auto',
        provider: p,
      };
      if (p === 'google') {
        try {
          await tileSession('roadmap');
          out.googleOk = true;
          out.satellite = Boolean(await tileSession('satellite').catch(() => null));
        } catch (e) {
          out.googleOk = false;
          out.error = 'تعذّر تشغيل خرائط Google: فعّل Map Tiles API والفوترة في Google Cloud وتأكد من المفتاح.';
        }
      }
      if (p === 'tomtom') {
        try {
          const r = await timed(`${TT}/map/1/tile/basic/main/0/0/0.png?key=${encodeURIComponent(ttKey())}`);
          out.tomtomOk = r.ok;
          out.satellite = r.ok;
          if (!r.ok) out.error = `مفتاح TomTom لا يعمل (${r.status}). تأكد من نسخه كاملاً من developer.tomtom.com ← Keys.`;
        } catch (e) {
          out.tomtomOk = false;
          out.error = 'تعذّر الاتصال بـ TomTom الآن.';
        }
      }
      out.cached = cache.size;
      res.json(out);
    });
    app.put('/api/admin/maps', requirePerm('maps.manage', 'settings.edit'), (req, res) => {
      const b = req.body || {};
      const next = { ...(store.appConfig || {}) };
      if (b.provider !== undefined) {
        if (!PROVIDERS.includes(b.provider)) return res.status(400).json({ error: 'Invalid provider.', code: 'INVALID_INPUT' });
        next.mapsProvider = b.provider;
        if (b.provider === 'google') next.mapsUseGoogle = true;
      }
      if (b.useGoogle !== undefined) {
        if (typeof b.useGoogle !== 'boolean') return res.status(400).json({ error: 'useGoogle must be boolean.', code: 'INVALID_INPUT' });
        next.mapsUseGoogle = b.useGoogle;
        if (!b.useGoogle && next.mapsProvider === 'google') next.mapsProvider = 'auto';
      }
      if (b.provider === undefined && b.useGoogle === undefined && b.clearCache !== true) {
        return res.status(400).json({ error: 'Nothing to update.', code: 'INVALID_INPUT' });
      }
      const before = control.snapshot();
      store.appConfig = next;
      control.recordDiff(req, before);
      if (b.clearCache === true) cache.clear();
      audit(req, 'maps.update', { provider: next.mapsProvider, useGoogle: next.mapsUseGoogle });
      saveStore(store);
      res.json({ ok: true, choice: next.mapsProvider || 'auto', useGoogle: next.mapsUseGoogle !== false, provider: provider() });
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
    if (tomtomOn()) {
      res.set('Cache-Control', 'private, max-age=3600');
      return res.json({ ok: true, provider: 'tomtom', tiles: tomtomTiles(), maxZoom: { roadmap: 22, satellite: 19 }, attribution: 'TomTom', search: true });
    }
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
    const ck = `s|${provider()}|${q}|${near ? `${lat.toFixed(1)},${lng.toFixed(1)}` : ''}`;
    const hit = recall(ck, DAY);
    if (hit) return res.json({ ok: true, results: hit });
    try {
      let results = [];
      try {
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
        } else if (tomtomOn()) {
          results = await tomtomSearch(q, near, lat, lng);
        } else {
          results = await nominatimSearch(q);
        }
      } catch (e) {
        // تعذّر المزوّد المدفوع (حصة أو مفتاح): نكمل بالبحث المجاني بدل الخطأ.
        if (provider() === 'osm') throw e;
        console.warn('maps search fallback to OSM:', e && e.message);
        results = await nominatimSearch(q);
      }
      return res.json({ ok: true, results: remember(ck, results.filter((x) => Number.isFinite(x.lat) && Number.isFinite(x.lng))) });
    } catch (e) {
      return res.status(502).json({ error: 'تعذّر البحث عن المكان الآن. حاول مرة أخرى.', code: 'MAPS_UNAVAILABLE', results: [] });
    }
  });

  /** العنوان التفصيلي لنقطة بلغة محددة، أو null. يرمي خطأ عند تعذّر كل المزوّدين. */
  async function reverse(lat, lng, lang = 'ar') {
    const ck = `r|${provider()}|${lang}|${lat.toFixed(4)},${lng.toFixed(4)}`;
    const hit = recall(ck, 7 * DAY);
    if (hit) return hit;
    let a = null;
    try {
      if (googleOn()) {
        const u = new URL('https://maps.googleapis.com/maps/api/geocode/json');
        u.search = new URLSearchParams({ latlng: `${lat},${lng}`, language: lang, key: key() }).toString();
        const r = await timed(u);
        const d = await r.json().catch(() => ({}));
        if (!r.ok || (d.status && !['OK', 'ZERO_RESULTS'].includes(d.status))) throw new Error(`geocode ${r.status} ${d.status || ''}`);
        const top = (d.results || [])[0];
        if (top) {
          const comp = (type, short = false) => {
            const c = (top.address_components || []).find((x) => (x.types || []).includes(type));
            return c ? (short ? c.short_name : c.long_name) || '' : '';
          };
          a = {
            district: comp('sublocality') || comp('neighborhood') || comp('sublocality_level_1'),
            city: comp('locality') || comp('administrative_area_level_2'),
            region: comp('administrative_area_level_1'),
            regionCode: comp('administrative_area_level_1', true),
            postal: comp('postal_code'),
            country: comp('country', true),
            street: comp('route'),
            formatted: top.formatted_address || '',
          };
        }
      } else if (tomtomOn()) {
        a = await tomtomReverse(lat, lng, lang);
      } else {
        a = await nominatimReverse(lat, lng, lang);
      }
    } catch (e) {
      if (provider() === 'osm') throw e;
      console.warn('maps reverse fallback to OSM:', e && e.message);
      a = await nominatimReverse(lat, lng, lang);
    }
    return a ? remember(ck, a) : null;
  }

  /** العنوان التفصيلي لنقطة على الخريطة (الحي والمدينة والمنطقة والدولة). */
  app.get('/api/maps/reverse', requireAppKey, async (req, res) => {
    const lat = Number(req.query.lat);
    const lng = Number(req.query.lng);
    if (!(Number.isFinite(lat) && Number.isFinite(lng) && Math.abs(lat) <= 90 && Math.abs(lng) <= 180)) {
      return res.status(400).json({ error: 'Invalid point.', code: 'INVALID_INPUT' });
    }
    try {
      return res.json({ ok: true, address: await reverse(lat, lng) });
    } catch (e) {
      return res.status(502).json({ error: 'تعذّر جلب العنوان الآن.', code: 'MAPS_UNAVAILABLE' });
    }
  });

  return { reverse };
}

module.exports = { registerMapRoutes };
