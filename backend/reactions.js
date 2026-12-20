'use strict';
// التفاعلات بالوجوه التعبيرية (مثل فيسبوك) على الإعلانات والتعليقات.
const REACTIONS = ['like', 'love', 'haha', 'wow', 'sad', 'angry'];

/** خريطة userId → نوع التفاعل، مع اعتبار الإعجابات القديمة «like». */
function reactionMap(obj) {
  const m = { ...((obj && obj.reactions && typeof obj.reactions === 'object') ? obj.reactions : {}) };
  for (const u of (obj && Array.isArray(obj.likes) ? obj.likes : [])) if (!m[u]) m[u] = 'like';
  return m;
}

/** ملخص للعرض: عدد كل نوع، المجموع، أكثر ثلاثة، وتفاعلي. */
function reactionSummary(obj, viewerId) {
  const m = reactionMap(obj);
  const counts = {};
  for (const t of Object.values(m)) if (REACTIONS.includes(t)) counts[t] = (counts[t] || 0) + 1;
  const total = Object.values(counts).reduce((a, b) => a + b, 0);
  const top = Object.keys(counts).sort((a, b) => counts[b] - counts[a]).slice(0, 3);
  return { counts, total, top, mine: (viewerId && m[viewerId]) || null };
}

/** يضبط تفاعل المستخدم: نفس النوع مرة ثانية أو null يزيله. يعيد النوع الجديد أو null. */
function setReaction(obj, userId, type) {
  const m = reactionMap(obj);
  const prev = m[userId] || null;
  if (!type || !REACTIONS.includes(type) || prev === type) delete m[userId];
  else m[userId] = type;
  obj.reactions = m;
  obj.likes = [];
  return { prev, next: m[userId] || null };
}

module.exports = { REACTIONS, reactionMap, reactionSummary, setReaction };
