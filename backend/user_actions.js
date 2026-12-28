'use strict';
// من يستطيع ماذا في تطبيق المستخدمين: كل إجراء متاح للجميع أو للموثقين أو متوقف (إعدادات act.*)،
// ومعه تقييد مستخدم محدد عن إجراءات بعينها لمدة. يُفرض هنا على كل طلب، لا بإخفاء الزر.
const { own } = require('./safe');

const at = (method, re) => (m, p) => m === method && re.test(p);
const profile = (keys) => (m, p, b) => m === 'PATCH' && p === '/api/me/profile' && keys.some((k) => b[k] !== undefined);
const ONE = '[^/]+';
const re = (s) => new RegExp(`^${s.replace(/:id/g, ONE)}$`);

// [المعرّف، الصلاحية، الاسم، المطابقة، شرح]
const ACTIONS = [
  ['publish', 'actions.listings', 'نشر إعلان جديد', at('POST', re('/api/listings'))],
  // الإخفاء و«تم البيع» يغيّران الحالة فقط، فيبقيان متاحين لصاحب الإعلان.
  ['editListing', 'actions.listings', 'تعديل الإعلان بعد نشره', (m, p, b) => m === 'PATCH' && re('/api/listings/:id').test(p) && Object.keys(b).some((k) => k !== 'status'), 'الإخفاء و«تم البيع» يبقيان متاحين.'],
  ['deleteListing', 'actions.listings', 'حذف الإعلان من صاحبه', at('DELETE', re('/api/listings/:id'))],
  ['bump', 'actions.listings', 'رفع الإعلان لأعلى القائمة', at('POST', re('/api/listings/:id/bump'))],
  ['feature', 'actions.listings', 'تمييز الإعلان', at('POST', re('/api/listings/:id/feature'))],
  ['toAuction', 'actions.listings', 'تحويل إعلان منشور إلى مزاد', at('POST', re('/api/listings/:id/auction'))],
  ['buy', 'actions.listings', 'إرسال طلب شراء أو حجز أو سلة', at('POST', /^\/api\/requests\/(purchase|cart)$/)],
  ['askSeller', 'actions.listings', 'مراسلة البائع من الإعلان', at('POST', re('/api/chats'))],
  ['follow', 'actions.social', 'متابعة المستخدمين', at('POST', re('/api/users/:id/follow'))],
  ['chatMedia', 'actions.social', 'إرسال الصور والملفات والصوت في الدردشة', (m, p, b) => m === 'POST' && re('/api/chats/:id/messages').test(p) && Boolean(b.attachment)],
  ['editComment', 'actions.social', 'تعديل التعليق بعد نشره', at('PATCH', re('/api/comments/:id'))],
  ['deleteComment', 'actions.social', 'حذف التعليق', at('DELETE', re('/api/comments/:id')), 'لصاحب التعليق وصاحب الإعلان.'],
  ['pinComment', 'actions.social', 'تثبيت تعليق أعلى الإعلان', at('POST', re('/api/comments/:id/pin'))],
  // أول اسم عند التسجيل ليس تغييراً.
  ['changeName', 'actions.account', 'طلب تغيير الاسم', (m, p, b, u) => profile(['name'])(m, p, b) && Boolean(u.name) && String(b.name).trim() !== u.name],
  ['changePhoto', 'actions.account', 'تغيير الصورة الشخصية والغلاف', profile(['avatarUrl', 'coverUrl'])],
  ['editBio', 'actions.account', 'تعديل النبذة وبيانات الملف', profile(['bio', 'city', 'details'])],
  ['changePhone', 'actions.account', 'تغيير رقم الجوال', at('POST', re('/api/me/phone'))],
  ['manageStaff', 'actions.account', 'إضافة موظفين لحساب الأعمال', at('POST', re('/api/business/:id/staff'))],
  ['becomePartner', 'actions.account', 'طلب حساب أعمال', at('POST', re('/api/partner/apply'))],
  ['postJob', 'actions.jobs', 'نشر وظيفة أو طلب عمل', at('POST', re('/api/jobs'))],
  ['applyJob', 'actions.jobs', 'التقديم على الوظائف', at('POST', re('/api/jobs/:id/apply'))],
  ['addCv', 'actions.jobs', 'إضافة سيرة ذاتية', at('POST', re('/api/me/cvs'))],
  ['inviteCandidate', 'actions.jobs', 'دعوة المرشحين للتقديم', at('POST', re('/api/candidates/:id/invite'))],
  ['rateRide', 'actions.service', 'تقييم السائق بعد المشوار', at('POST', re('/api/requests/shipping/:id/rate'))],
  ['useDebts', 'actions.service', 'تسجيل الديون على الآخرين', at('POST', re('/api/me/debts')), 'من سُجل عليه دين يستطيع دائماً قبوله أو رفضه أو الاعتراض عليه.'],
  ['askSupport', 'actions.service', 'مراسلة الدعم الفني', at('POST', re('/api/support/(ticket|topup)')), 'إيقافها يقطع وصول شكاوى المسجلين إليك.'],
].map(([id, perm, label, match, help = '']) => ({ id, perm, label, match, help }));

const WHO = [{ id: 'everyone', label: 'كل المسجلين' }, { id: 'verified', label: 'الموثقون فقط' }, { id: 'off', label: 'متوقف' }];

// ما يُمنع منه مستخدم محدد دون حظر حسابه كله.
const POST = (m) => m === 'POST';
const LIMITS = {
  publish: ['نشر الإعلانات والوظائف', (m, p) => POST(m) && /^\/api\/(listings|jobs)$/.test(p)],
  bid: ['المزايدة', at('POST', re('/api/listings/:id/bids'))],
  buy: ['طلبات الشراء', at('POST', /^\/api\/requests\/(purchase|cart)$/)],
  rides: ['طلب المشاوير والتوصيل', at('POST', re('/api/requests/shipping'))],
  chat: ['المراسلة', (m, p) => POST(m) && /^\/api\/chats(\/direct|\/[^/]+\/messages)?$/.test(p)],
  comment: ['التعليقات والتفاعلات', (m, p) => (POST(m) && /^\/api\/(listings\/[^/]+\/(comments|react)|comments\/[^/]+\/(react|like))$/.test(p)) || (m === 'PATCH' && re('/api/comments/:id').test(p))],
  social: ['المتابعة والصداقة والنكز', (m, p) => POST(m) && /^\/api\/users\/[^/]+\/(follow|friend|poke)$/.test(p)],
  profile: ['تعديل الملف الشخصي', profile(['name', 'avatarUrl', 'coverUrl', 'bio', 'city', 'details'])],
};

const map = (v) => (v && typeof v === 'object' && !Array.isArray(v) ? v : {});
/** المسار كما يطابقه Express: بلا فرق بين الحروف الكبيرة والصغيرة وبلا شرطة أخيرة. */
const routePath = (path) => String(path).toLowerCase().replace(/(.)\/$/, '$1');

/** القيد الساري على المستخدم، أو null إن انتهت مدته. */
function restrictionOf(u) {
  const r = u && u.restriction;
  return r && Array.isArray(r.ids) && r.ids.length && (!r.until || Date.parse(r.until) > Date.now()) ? r : null;
}

/** سبب رفض الطلب { error, code }، أو null. */
function check({ store, control, user, method, path, body }) {
  const p = routePath(path);
  const b = map(body);
  const r = restrictionOf(user);
  const hit = r && r.ids.find((id) => own(LIMITS, id) && LIMITS[id][1](method, p, b, user));
  if (hit) {
    const day = r.until ? r.until.slice(0, 10) : '';
    const why = r.reason ? ` السبب: ${r.reason}` : '';
    return { error: day ? `أوقفت الإدارة «${LIMITS[hit][0]}» لحسابك حتى ${day}.${why}` : `أوقفت الإدارة «${LIMITS[hit][0]}» لحسابك.${why}`, code: 'USER_RESTRICTED' };
  }
  const act = ACTIONS.find((a) => a.match(method, p, b, user));
  if (!act) return null;
  const who = control.get(`act.${act.id}`);
  if (who === 'off') return { error: `«${act.label}» متوقف حالياً.`, code: 'FEATURE_DISABLED' };
  const kyc = own(map(store.kyc), user.userId);
  if (who === 'verified' && !(kyc && kyc.status === 'verified')) return { error: `«${act.label}» للحسابات الموثقة فقط. وثّق هويتك من «حسابي».`, code: 'KYC_REQUIRED' };
  return null;
}

/** تقييد مستخدم من الإدارة. يعيد { value } أو { error }؛ value=null يرفع القيد. */
function readRestriction(input) {
  const b = map(input);
  const ids = Array.isArray(b.ids) ? [...new Set(b.ids.map(String))] : null;
  if (!ids || !ids.every((id) => own(LIMITS, id))) return { error: 'قائمة الإجراءات غير صحيحة.' };
  if (!ids.length) return { value: null };
  const days = b.days === undefined ? 0 : b.days;
  if (!Number.isInteger(days) || days < 0 || days > 3650) return { error: 'المدة عدد أيام صحيح، والصفر يعني حتى ترفع القيد.' };
  return { value: { ids, reason: String(b.reason || '').trim().slice(0, 200), until: days ? new Date(Date.now() + days * 86400000).toISOString() : null, at: new Date().toISOString() } };
}

const LIMIT_LABELS = Object.fromEntries(Object.entries(LIMITS).map(([id, [label]]) => [id, label]));

module.exports = { ACTIONS, WHO, LIMIT_LABELS, check, restrictionOf, readRestriction, routePath };
