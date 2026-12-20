import 'package:flutter/material.dart';

import '../main.dart';
import 'badges_ui.dart';
import 'requests_pages.dart' show ensureSignedIn;
import 'user_profile_page.dart';

const commentModes = {
  'all': 'الجميع',
  'verified': 'الحسابات الموثقة فقط',
  'followers': 'متابعيني فقط',
  'off': 'إغلاق التعليقات',
};

const _denyText = {
  'LOGIN_REQUIRED': 'سجّل الدخول لتتمكن من التعليق',
  'COMMENTS_CLOSED': 'أغلق صاحب الإعلان التعليقات',
  'VERIFIED_ONLY': 'التعليق متاح للحسابات الموثقة فقط',
  'FOLLOWERS_ONLY': 'التعليق متاح لمتابعي صاحب الإعلان فقط',
};

/// بطاقة مختصرة في صفحة الإعلان تفتح التعليقات.
class CommentsEntryCard extends StatelessWidget {
  final HarajState st;
  final ListingItem item;
  const CommentsEntryCard({super.key, required this.st, required this.item});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final closed = item.commentsMode == 'off';
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: p.primary.withValues(alpha: 0.12),
          child: Icon(Icons.forum_rounded, color: p.primary),
        ),
        title: Text('التعليقات (${item.commentsCount})', style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(closed
            ? 'أغلق صاحب الإعلان التعليقات'
            : item.commentsMode == 'all'
                ? 'اسأل عن المنتج أو شارك رأيك'
                : 'التعليق متاح لـ: ${commentModes[item.commentsMode]}'),
        trailing: const Icon(Icons.chevron_left_rounded),
        onTap: () async {
          await Navigator.push(context, stateRoute(st, () => ListingCommentsPage(st, item: item)));
          // تحديث عدد التعليقات في صفحة الإعلان بعد العودة.
          st.fetchListing(item.id).then((_) {}, onError: (Object _) {});
        },
      ),
    );
  }
}

/// التعليقات على الإعلان: إعجاب ورد وإخفاء الهوية، وصاحب الإعلان يحدد من يعلّق.
class ListingCommentsPage extends StatefulWidget {
  final HarajState st;
  final ListingItem item;
  const ListingCommentsPage(this.st, {super.key, required this.item});

  @override
  State<ListingCommentsPage> createState() => _ListingCommentsPageState();
}

class _ListingCommentsPageState extends State<ListingCommentsPage> {
  Map<String, dynamic>? _data;
  String? _error;
  final _text = TextEditingController();
  final _focus = FocusNode();
  bool _anonymous = false;
  bool _sending = false;
  Map<String, dynamic>? _replyTo;

  HarajState get st => widget.st;
  String get _base => '/api/listings/${widget.item.id}/comments';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await st.api.get(_base);
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || _sending) return;
    if (!await ensureSignedIn(context, st)) return;
    setState(() => _sending = true);
    try {
      await st.api.post(_base, {
        'text': text,
        'anonymous': _anonymous,
        if (_replyTo != null) 'parentId': _replyTo!['id'],
      });
      _text.clear();
      setState(() => _replyTo = null);
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, _friendly(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _friendly(Object e) {
    if (e is ApiException && _denyText.containsKey(e.code)) return _denyText[e.code]!;
    return friendlyError(e);
  }

  Future<void> _like(Map<String, dynamic> c) async {
    if (!await ensureSignedIn(context, st)) return;
    try {
      final r = await st.api.post('/api/comments/${c['id']}/like', const {});
      setState(() {
        c['likes'] = r['likes'];
        c['likedByMe'] = r['likedByMe'];
      });
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _delete(Map<String, dynamic> c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف التعليق؟'),
        content: const Text('تُحذف معه الردود عليه.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await st.api.delete('/api/comments/${c['id']}');
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _settings() async {
    final current = _data?['mode']?.toString() ?? 'all';
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: Text('من يستطيع التعليق على إعلانك؟', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            ),
            for (final e in commentModes.entries)
              ListTile(
                leading: Icon(e.key == current ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded),
                title: Text(e.value),
                onTap: () => Navigator.pop(ctx, e.key),
              ),
          ],
        ),
      ),
    );
    if (picked == null || picked == current) return;
    try {
      await st.api.patch('$_base-settings', {'mode': picked});
      if (mounted) showAppSnack(context, 'تم: ${commentModes[picked]}');
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  Widget _comment(Map<String, dynamic> c, {bool reply = false}) {
    final p = context.palette;
    final a = Map<String, dynamic>.from((c['author'] as Map?) ?? const {});
    final anon = a['id'] == null;
    final hidden = c['hidden'] == true;
    final when = DateTime.tryParse(c['createdAt']?.toString() ?? '')?.toLocal();
    return Padding(
      padding: EdgeInsetsDirectional.only(start: reply ? 42 : 0, top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: anon
                ? null
                : () => Navigator.push(
                    context,
                    stateRoute(st, () => UserProfilePage(st,
                        userId: a['id'].toString(), name: a['name']?.toString() ?? '', avatar: a['avatarUrl']?.toString() ?? '')),
                  ),
            child: anon
                ? CircleAvatar(
                    radius: reply ? 15 : 18,
                    backgroundColor: p.muted.withValues(alpha: 0.2),
                    child: Icon(Icons.person_off_rounded, size: reply ? 16 : 20, color: p.muted),
                  )
                : TierAvatar(
                    source: a['avatarUrl']?.toString() ?? '',
                    name: a['name']?.toString() ?? '?',
                    radius: reply ? 15 : 18,
                    tier: (a['tier'] as num?)?.toInt() ?? 0,
                    staff: a['staff'] == true,
                    verified: a['verified'] == true,
                  ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: c['bySeller'] == true ? p.primary.withValues(alpha: 0.08) : p.card,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: c['bySeller'] == true ? p.primary.withValues(alpha: 0.4) : p.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              a['name']?.toString() ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w800, color: anon ? p.muted : p.ink, fontSize: 13),
                            ),
                          ),
                          if (c['bySeller'] == true) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(8)),
                              child: const Text('البائع', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
                            ),
                          ],
                          if (c['isMine'] == true && a['anonymous'] == true) ...[
                            const SizedBox(width: 6),
                            Text('(هويتك مخفية)', style: TextStyle(fontSize: 10.5, color: p.muted)),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(c['text']?.toString() ?? '',
                          style: TextStyle(color: hidden ? p.muted : p.ink, fontStyle: hidden ? FontStyle.italic : null)),
                    ],
                  ),
                ),
                Row(
                  children: [
                    if (when != null)
                      Text(formatAgo(when), style: TextStyle(fontSize: 11, color: p.muted)),
                    TextButton.icon(
                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                      onPressed: hidden ? null : () => _like(c),
                      icon: Icon(c['likedByMe'] == true ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          size: 16, color: c['likedByMe'] == true ? p.danger : p.muted),
                      label: Text('${c['likes'] ?? 0}', style: TextStyle(fontSize: 12, color: p.muted)),
                    ),
                    if (!reply && _data?['canComment'] == true && !hidden)
                      TextButton(
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                        onPressed: () {
                          setState(() => _replyTo = c);
                          _focus.requestFocus();
                        },
                        child: const Text('رد', style: TextStyle(fontSize: 12)),
                      ),
                    if (c['canDelete'] == true)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'حذف',
                        onPressed: () => _delete(c),
                        icon: Icon(Icons.delete_outline_rounded, size: 18, color: p.muted),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = _data;
    final comments = (d?['comments'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    final canComment = d?['canComment'] == true;
    final isOwner = d?['isOwner'] == true;
    return Scaffold(
      appBar: AppBar(
        title: Text('التعليقات (${d?['commentsCount'] ?? widget.item.commentsCount})'),
        actions: [
          if (isOwner)
            IconButton(tooltip: 'من يعلّق على إعلاني', onPressed: _settings, icon: const Icon(Icons.tune_rounded)),
        ],
      ),
      body: d == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : TextButton(onPressed: _load, child: Text('$_error\nإعادة المحاولة', textAlign: TextAlign.center)),
            )
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  color: p.primary.withValues(alpha: 0.06),
                  child: Text(
                    '${widget.item.title} • التعليق: ${d['modeLabel'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: p.ink, fontWeight: FontWeight.w700),
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _load,
                    child: comments.isEmpty
                        ? ListView(children: [
                            const SizedBox(height: 100),
                            Icon(Icons.forum_outlined, size: 54, color: p.muted),
                            const SizedBox(height: 8),
                            Text('لا توجد تعليقات بعد، كن أول من يعلّق', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                          ])
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                            children: [
                              for (final c in comments) ...[
                                _comment(c),
                                for (final r in (c['replies'] as List? ?? const []).whereType<Map>())
                                  _comment(Map<String, dynamic>.from(r), reply: true),
                              ],
                            ],
                          ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: canComment
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_replyTo != null)
                                Row(
                                  children: [
                                    Icon(Icons.reply_rounded, size: 16, color: p.primary),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        'رد على ${(_replyTo!['author'] as Map?)?['name'] ?? ''}',
                                        style: TextStyle(fontSize: 12, color: p.primary),
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => setState(() => _replyTo = null),
                                      icon: const Icon(Icons.close_rounded, size: 16),
                                    ),
                                  ],
                                ),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _text,
                                      focusNode: _focus,
                                      minLines: 1,
                                      maxLines: 4,
                                      maxLength: 1000,
                                      decoration: const InputDecoration(hintText: 'اكتب تعليقك...', counterText: '', isDense: true),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  IconButton.filled(
                                    onPressed: _sending ? null : _send,
                                    icon: _sending
                                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                        : const Icon(Icons.send_rounded),
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  SizedBox(
                                    height: 30,
                                    child: Switch(value: _anonymous, onChanged: (v) => setState(() => _anonymous = v)),
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      _anonymous ? 'هويتك مخفية: يظهر «مستخدم مجهول»' : 'إخفاء هويتي في هذا التعليق',
                                      style: TextStyle(fontSize: 12, color: p.muted),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        )
                      : Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          color: p.card,
                          child: Text(
                            _denyText[d['denyReason']] ?? 'التعليق غير متاح',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: p.muted, fontWeight: FontWeight.w700),
                          ),
                        ),
                ),
              ],
            ),
    );
  }
}
