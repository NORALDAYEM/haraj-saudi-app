'use strict';
// رموز الاستلام والتسليم: كل رمز يظهر لصاحبه فقط، والسائق لا ينتقل للخطوة التالية بدونه. ومعها تنبيه المشرفين بالتأخر.
const { own } = require('./safe');
const { newHandoverCode } = require('./ride_pricing');

const MIN = 60000;
const MAX_REMINDERS = 8;
const OLD = 3 * 24 * 60 * MIN;

// لكل خدمة مفتاح تشغيل رموزها.
const CODES_ON = { ride: 'rides.rideCodes', parcel: 'rides.codesParcel', transport: 'rides.codesTransport', delivery: 'rides.codesDelivery' };
/** رموز طلب جديد حسب إعداد خدمته: الخطوة المتوقفة بلا رمز (null). والصور الإجبارية تُثبت معه فلا يغيرها تعديل لاحق. */
function newCodes(control, service) {
  const steps = control.get(own(CODES_ON, service) || CODES_ON.transport) ? control.get('rides.codeSteps') : '';
  return {
    pickupCode: ['both', 'pickup'].includes(steps) ? newHandoverCode() : null,
    deliveryCode: ['both', 'delivery'].includes(steps) ? newHandoverCode() : null,
    photosOn: control.get('rides.handoverPhotos'),
  };
}

function createHandover({ store, saveStore, control, notify, moderatorOf, hasPerm, inScope, normalizePhone, userIdForPhone, serviceOf }) {
  const iso = () => new Date().toISOString();
  const user = (id) => (id ? own(store.users, id) : null);
  const hasCodes = (r) => Boolean(r.pickupCode || r.deliveryCode);
  const isRide = (r) => serviceOf(r) === 'ride';

  /** صاحب كل رمز: البائع يسلّم المشترى، والمستلم يستلم الطرد. من ليس له حساب يبقى رمزه مع صاحب الطلب. */
  function holders(r) {
    const other = (id) => (id && id !== r.userId && id !== r.driverId && user(id) && !user(id).banned ? id : null);
    const listing = r.listingId ? own(store.listings, r.listingId) : null;
    let recipient = null;
    const phone = r.parcel && r.parcel.recipientPhone;
    if (phone) {
      const n = normalizePhone(phone, (user(r.userId) || {}).country || 'SA');
      if (n) recipient = userIdForPhone(n.e164);
    }
    return { pickup: other(r.sellerId) || (!isRide(r) && other(listing && listing.userId)) || r.userId, delivery: other(recipient) || r.userId };
  }

  /** ما يراه أحد الأطراف من الرموز، ومع من الرمز الآخر. النص الفارغ يعني أنه ليس له. */
  function codesFor(r, uid) {
    if (!hasCodes(r)) return { pickupCode: null, deliveryCode: null };
    const h = holders(r);
    const ended = ['delivered', 'cancelled'].includes(r.status);
    return {
      // خطوة بلا رمز: كلا حقليها null، فلا يعرضها التطبيق.
      pickupCode: ended || !r.pickupCode ? null : h.pickup === uid ? r.pickupCode : '',
      deliveryCode: ended || !r.deliveryCode ? null : h.delivery === uid ? r.deliveryCode : '',
      pickupWith: !r.pickupCode ? null : h.pickup === uid ? 'me' : 'other',
      deliveryWith: !r.deliveryCode ? null : h.delivery === uid ? 'me' : 'other',
    };
  }
  const ownerView = (r) => {
    const { late, codesBy, ...rest } = r;
    return hasCodes(r) ? { ...rest, ...codesFor(r, r.userId) } : rest;
  };

  /** يرسل لكل طرف غير صاحب الطلب رمزه عند وقته. الرمز في نص الإشعار حتى يصل لمن لم يحدّث تطبيقه. */
  function announce(r, only = null) {
    if (!hasCodes(r)) return;
    const h = holders(r);
    const what = r.itemTitle || 'الطلبية';
    if (r.pickupCode && h.pickup !== r.userId && r.status === 'assigned' && only !== 'delivery') {
      notify({
        title: 'مندوب في الطريق لاستلام الطلبية 📦',
        body: `${what}: رمز الاستلام ${r.pickupCode}. أعطه للمندوب عند تسليمه الطلبية فقط.`,
        audience: h.pickup,
        kind: 'handover',
        ref: r.id,
      });
    }
    if (r.deliveryCode && h.delivery !== r.userId && (r.status === 'onTheWay' || only === 'delivery')) {
      notify({
        title: 'طلبية في الطريق إليك 🚚',
        body: `${what}: رمز التسليم ${r.deliveryCode}. أعطه للمندوب بعد استلام الطلبية والتأكد منها فقط.`,
        audience: h.delivery,
        kind: 'handover',
        ref: r.id,
      });
    }
  }

  // ───────────── التأخر ─────────────

  /** وقت بدء احتساب الاستلام: الطلب المؤجل يبدأ من نهاية يومه بتوقيت الرياض. */
  function pickupBase(r) {
    const at = Date.parse(r.assignedAt || r.updatedAt) || 0;
    if (r.schedule !== 'today' && r.schedule !== 'tomorrow') return at;
    const day = 24 * 60 * MIN;
    const shift = 3 * 60 * MIN;
    const end = (Math.floor(((Date.parse(r.createdAt) || at) + shift) / day) + (r.schedule === 'tomorrow' ? 2 : 1)) * day - shift;
    return Math.max(at, end);
  }
  /** المرحلة المتأخرة ومتى تجاوزت وقتها، أو null. */
  function overdue(r, now = Date.now()) {
    let stage;
    let due;
    if (r.status === 'assigned') {
      stage = 'pickup';
      due = pickupBase(r) + control.get('rides.pickupLateMin') * MIN;
    } else if (r.status === 'onTheWay') {
      stage = 'delivery';
      const travel = ((Number(r.distanceKm) || 0) / 40) * 60 * MIN;
      due = (Date.parse(r.pickedUpAt || r.updatedAt) || 0) + travel + control.get('rides.deliveryLateMin') * MIN;
    } else return null;
    return now > due ? { stage, since: due } : null;
  }

  /** المشرفون الذين يتابعون هذا الطلب حسب صلاحياتهم ودولهم. */
  const staffOf = (r) => Object.values(store.users).filter((u) => {
    const mod = u.moderator && moderatorOf(u);
    return mod && (hasPerm(mod, 'requests.view') || hasPerm(mod, 'requests.manage')) && inScope(mod, r.userId);
  });

  /** مبلغ الفاتورة لا يطابق قيمة الطلب: تنبيه للمتجر والمشرفين. */
  function alertReceipt(r) {
    const body = `${r.itemTitle || 'طلب'}: قيمة الطلب ${r.goodsTotal} ريال، والفاتورة ${r.receipt.amount} ريال.`;
    for (const audience of new Set([r.sellerId, ...staffOf(r).map((u) => u.userId)])) {
      const shop = audience === r.sellerId;
      notify({ title: 'مبلغ الفاتورة مختلف عن الطلب ⚠️', body, audience, kind: shop ? 'cart' : 'late', category: shop ? undefined : 'support', ref: shop ? r.cartOrderId : r.id });
    }
  }

  function alertStaff(r, late) {
    const what = `${r.itemTitle || 'طلب'} — ${r.driverName || 'السائق'}`;
    for (const u of staffOf(r)) {
      notify({
        title: late.stage === 'delivery' ? 'لم يسلّم المندوب الطلبية ⚠️' : 'لم يستلم المندوب الطلبية ⚠️',
        body: what,
        audience: u.userId,
        kind: 'late',
        category: 'support',
        ref: r.id,
      });
    }
    if (r.driverId && late.count === 1) {
      notify({
        title: late.stage === 'delivery' ? 'تأخر تسليم الطلبية ⏰' : 'تأخر استلام الطلبية ⏰',
        body: `${r.itemTitle || 'الطلب'}: أكمل الخطوة بإدخال الرمز، أو تواصل مع الدعم إن واجهت مشكلة.`,
        audience: r.driverId,
        kind: 'job',
        ref: r.id,
      });
    }
  }

  /** يفحص الطلبات الجارية وينبه المشرفين مرة، ثم يذكّرهم حتى تُتابع أو تنتهي. */
  function checkLate(now = Date.now()) {
    let changed = false;
    for (const r of Object.values(store.shippingRequests || {})) {
      // كل طلب بإعدادات دولة صاحبه.
      const [o, repeat] = control.inCountry(((store.users || {})[r.userId] || {}).country || 'SA', () => [control.get('rides.lateAlerts') ? overdue(r, now) : null, control.get('rides.lateRepeatMin') * MIN]);
      if (!o) {
        if (r.late) {
          delete r.late;
          changed = true;
        }
        continue;
      }
      if (!r.late || r.late.stage !== o.stage) {
        // المتروك من زمن بعيد يظهر في القائمة فقط، بلا سيل إشعارات.
        const old = now - o.since > OLD;
        r.late = { stage: o.stage, since: new Date(o.since).toISOString(), count: old ? MAX_REMINDERS : 1, lastAt: new Date(now).toISOString(), ackBy: null };
        if (!old) alertStaff(r, r.late);
        changed = true;
      } else if (!r.late.ackBy && repeat && r.late.count < MAX_REMINDERS && now - Date.parse(r.late.lastAt) >= repeat) {
        r.late.count += 1;
        r.late.lastAt = new Date(now).toISOString();
        alertStaff(r, r.late);
        changed = true;
      }
    }
    if (changed) saveStore(store);
  }
  setInterval(checkLate, MIN).unref();

  function register(app, { requireAppKey, requireUser, requirePerm, requireReauth, audit, adminRequestView }) {
    // طلبات أنا طرف فيها ولست من طلبها: بائع يسلّم، أو مستلم يستلم.
    app.get('/api/requests/incoming', requireAppKey, requireUser, (req, res) => {
      const me = req.user.userId;
      const out = [];
      for (const r of Object.values(store.shippingRequests || {})) {
        if (r.userId === me || !['assigned', 'onTheWay'].includes(r.status)) continue;
        const h = holders(r);
        const role = r.status === 'assigned' && h.pickup === me ? 'pickup' : h.delivery === me ? 'delivery' : '';
        if (!role) continue;
        const p = (r.driverId && own(store.partners || {}, r.driverId)) || {};
        out.push({
          id: r.id,
          role,
          trackable: control.get('rides.partiesTrack'),
          status: r.status,
          service: serviceOf(r),
          itemTitle: r.itemTitle || '',
          senderName: r.userName || '',
          code: (role === 'pickup' ? r.pickupCode : r.deliveryCode) || '',
          driverName: r.driverName || '',
          driverPhone: r.driverPhone || '',
          plate: (p.vehicle && p.vehicle.plate) || '',
          updatedAt: r.updatedAt,
        });
      }
      out.sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)));
      res.json({ ok: true, requests: out.slice(0, 50) });
    });

    // صاحب الطلب يعيد إرسال رمز التسليم للمستلم (الرمز نفسه لا يظهر له).
    app.post('/api/requests/shipping/:id/remind-code', requireAppKey, requireUser, (req, res) => {
      const r = own(store.shippingRequests, String(req.params.id).slice(0, 64));
      if (!r || r.userId !== req.user.userId) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
      if (!r.deliveryCode || !['assigned', 'onTheWay'].includes(r.status) || holders(r).delivery === r.userId) {
        return res.status(409).json({ error: 'لا يوجد رمز لإرساله الآن.', code: 'CONFLICT' });
      }
      if (Date.now() - (Date.parse(r.codeRemindedAt || '') || 0) < 2 * MIN) {
        return res.status(429).json({ error: 'أُرسل الرمز قبل قليل. حاول بعد دقيقتين.', code: 'TOO_SOON' });
      }
      r.codeRemindedAt = iso();
      announce(r, 'delivery');
      saveStore(store);
      return res.json({ ok: true });
    });

    // إلغاء رموز طلب محدد حين يتعذر إدخالها، أو إصدار رموز جديدة له. الرمز نفسه لا يظهر للمشرف.
    app.post('/api/admin/requests/:kind/:id/codes', requirePerm('requests.manage'), requireReauth, (req, res) => {
      const r = req.params.kind === 'shipping' ? own(store.shippingRequests, String(req.params.id).slice(0, 64)) : null;
      if (!r) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
      const { on } = req.body || {};
      const reason = String((req.body && req.body.reason) || '').trim().slice(0, 200);
      if (typeof on !== 'boolean') return res.status(400).json({ error: 'اختر إلغاء الرموز أو تفعيلها.', code: 'INVALID_INPUT' });
      if (!on && reason.length < 3) return res.status(400).json({ error: 'اكتب سبب إلغاء الرموز.', code: 'REASON_REQUIRED' });
      if (!['pending', 'assigned', 'onTheWay'].includes(r.status) || (!on && !hasCodes(r))) {
        return res.status(409).json({ error: 'لا يمكن تغيير رموز هذا الطلب الآن.', code: 'CONFLICT' });
      }
      Object.assign(r, {
        pickupCode: on && r.status !== 'onTheWay' ? newHandoverCode() : null, deliveryCode: on ? newHandoverCode() : null,
        codeAttempts: 0, codeLockUntil: null, codesBy: { on, by: req.admin.username, at: iso(), reason }, updatedAt: iso(),
      });
      const what = r.itemTitle || 'الطلب';
      if (on) announce(r);
      for (const audience of new Set([r.userId, r.driverId, r.sellerId].filter(Boolean))) {
        notify({
          title: on ? 'رموز جديدة للطلب 🔐' : 'أُلغيت رموز الطلب',
          body: on ? `${what}: الرمز السابق لم يعد صالحاً، والجديد يظهر في صفحة الطلب.` : `${what}: ألغى الدعم رموز الاستلام والتسليم، ويكتمل الطلب بتأكيد السائق.`,
          audience, kind: audience === r.driverId ? 'job' : 'request', ref: r.id,
        });
      }
      audit(req, 'request.shipping.codes', { id: r.id, on, reason });
      saveStore(store);
      return res.json({ ok: true, request: adminRequestView(req.admin, r) });
    });

    // المشرف يستلم المتابعة فيتوقف التذكير.
    app.post('/api/admin/requests/:kind/:id/late-ack', requirePerm('requests.manage'), (req, res) => {
      const r = req.params.kind === 'shipping' ? own(store.shippingRequests, String(req.params.id).slice(0, 64)) : null;
      if (!r) return res.status(404).json({ error: 'Not found.', code: 'NOT_FOUND' });
      if (!r.late) return res.status(409).json({ error: 'هذا الطلب غير متأخر الآن.', code: 'CONFLICT' });
      r.late.ackBy = req.admin.name || req.admin.username;
      r.late.ackAt = iso();
      audit(req, 'request.shipping.lateAck', { id: r.id, stage: r.late.stage });
      saveStore(store);
      return res.json({ ok: true, request: adminRequestView(req.admin, r) });
    });
  }

  return { holders, codesFor, ownerView, announce, alertReceipt, checkLate, isRide, register };
}

module.exports = { createHandover, newCodes };
