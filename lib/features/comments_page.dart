import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import 'badges_ui.dart';
import 'share_qr.dart' show shareListing;
import 'requests_pages.dart' show ensureSignedIn;
import 'ui_kit.dart';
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

/// التفاعلات بالوجوه التعبيرية: (الوجه، الاسم، اللون).
const kReactions = <String, (String, String, Color)>{
  'like': ('👍', 'أعجبني', Color(0xFF2563EB)),
  'love': ('❤️', 'أحببته', Color(0xFFE11D48)),
  'haha': ('😂', 'أضحكني', Color(0xFFF59E0B)),
  'wow': ('😮', 'أدهشني', Color(0xFFF59E0B)),
  'sad': ('😢', 'أحزنني', Color(0xFFF59E0B)),
  'angry': ('😡', 'أغضبني', Color(0xFFEA580C)),
};

/// ملخص تفاعلات قابل للتعديل محلياً (للتحديث الفوري قبل رد السيرفر).
class ReactionState {
  Map<String, int> counts;
  String? mine;
  ReactionState({Map<String, int>? counts, this.mine}) : counts = {...?counts};

  factory ReactionState.fromJson(Object? reactions, Object? mine) {
    final counts = <String, int>{};
    if (reactions is Map && reactions['counts'] is Map) {
      for (final e in (reactions['counts'] as Map).entries) {
        counts[e.key.toString()] = (e.value as num?)?.toInt() ?? 0;
      }
    }
    return ReactionState(counts: counts, mine: mine?.toString());
  }

  int get total => counts.values.fold(0, (a, b) => a + b);
  List<String> get top {
    final keys = counts.keys.where((k) => (counts[k] ?? 0) > 0).toList()
      ..sort((a, b) => (counts[b] ?? 0).compareTo(counts[a] ?? 0));
    return keys.take(3).toList();
  }

  /// يطبّق التفاعل محلياً ويعيد الحالة السابقة للتراجع عند الفشل.
  ReactionState apply(String? type) {
    final before = ReactionState(counts: counts, mine: mine);
    if (mine != null) counts[mine!] = math.max(0, (counts[mine!] ?? 1) - 1);
    if (type != null) counts[type] = (counts[type] ?? 0) + 1;
    mine = type;
    return before;
  }
}

/// شريط اختيار التفاعل (ضغطة مطوّلة على «أعجبني»)، بوجوه تقفز بحركة مرنة.
Future<String?> showReactionPicker(BuildContext anchor, {String? current}) {
  final box = anchor.findRenderObject() as RenderBox?;
  final origin = box == null || !box.hasSize ? Offset.zero : box.localToGlobal(Offset.zero);
  final size = box == null || !box.hasSize ? Size.zero : box.size;
  HapticFeedback.mediumImpact();
  return showGeneralDialog<String>(
    context: anchor,
    barrierDismissible: true,
    barrierLabel: 'التفاعلات',
    barrierColor: Colors.black.withValues(alpha: 0.06),
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (ctx, a1, a2) {
      final mq = MediaQuery.of(ctx);
      const width = 6 * 48.0 + 16;
      final double left =
          (origin.dx + size.width / 2 - width / 2).clamp(8.0, math.max(8.0, mq.size.width - width - 8)).toDouble();
      var top = origin.dy - 70;
      if (top < mq.padding.top + 8) top = origin.dy + size.height + 8;
      return Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            child: _ReactionBar(current: current, onPick: (t) => Navigator.pop(ctx, t)),
          ),
        ],
      );
    },
    transitionBuilder: (ctx, anim, a2, child) => FadeTransition(opacity: anim, child: child),
  );
}

class _ReactionBar extends StatefulWidget {
  final String? current;
  final ValueChanged<String> onPick;
  const _ReactionBar({required this.current, required this.onPick});

  @override
  State<_ReactionBar> createState() => _ReactionBarState();
}

class _ReactionBarState extends State<_ReactionBar> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final entries = kReactions.entries.toList();
    return Material(
      elevation: 10,
      color: p.card,
      shadowColor: Colors.black54,
      borderRadius: BorderRadius.circular(32),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.ltr,
          children: [
            for (var i = 0; i < entries.length; i++)
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: Duration(milliseconds: 320 + i * 70),
                curve: Curves.elasticOut,
                builder: (context, v, child) => Transform.scale(scale: v, child: child),
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (context, child) => Transform.translate(
                    offset: Offset(0, -4 * math.sin(2 * math.pi * (_c.value + i / entries.length)).abs()),
                    child: child,
                  ),
                  child: Tooltip(
                    message: entries[i].value.$2,
                    child: GestureDetector(
                      onTap: () => widget.onPick(entries[i].key),
                      child: Container(
                        width: 48,
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: widget.current == entries[i].key ? entries[i].value.$3.withValues(alpha: 0.15) : null,
                        ),
                        child: Text(entries[i].value.$1, style: const TextStyle(fontSize: 31)),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// زر «أعجبني»: ضغطة تعجب أو تلغي، وضغطة مطوّلة تفتح الوجوه.
class ReactionButton extends StatelessWidget {
  final String? mine;
  final ValueChanged<String?> onReact;
  final bool compact;
  final bool enabled;
  const ReactionButton({super.key, required this.mine, required this.onReact, this.compact = false, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = mine == null ? null : kReactions[mine];
    return Builder(
      builder: (anchor) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: !enabled ? null : () => onReact(mine == null ? 'like' : null),
        onLongPress: !enabled
            ? null
            : () async {
                final t = await showReactionPicker(anchor, current: mine);
                if (t != null) onReact(t == mine ? null : t);
              },
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 8, vertical: compact ? 4 : 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (!compact) ...[
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
                  child: r == null
                      ? Icon(Icons.thumb_up_alt_outlined, key: const ValueKey('none'), size: 19, color: p.muted)
                      : Text(r.$1, key: ValueKey(mine), style: const TextStyle(fontSize: 18)),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                r?.$2 ?? 'أعجبني',
                style: TextStyle(
                  color: r?.$3 ?? p.muted,
                  fontWeight: FontWeight.w800,
                  fontSize: compact ? 12 : 13.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ملخص التفاعلات: وجوه متراكبة والعدد، وعند الضغط تفصيل كل نوع.
class ReactionSummary extends StatelessWidget {
  final ReactionState state;
  final double size;
  final bool pill;
  const ReactionSummary({super.key, required this.state, this.size = 18, this.pill = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final top = state.top;
    if (top.isEmpty) return const SizedBox.shrink();
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size + (top.length - 1) * size * 0.7,
          height: size,
          child: Stack(
            children: [
              for (var i = 0; i < top.length; i++)
                PositionedDirectional(
                  start: i * size * 0.7,
                  child: Container(
                    width: size,
                    height: size,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: p.card, border: Border.all(color: p.card, width: 1.2)),
                    child: Text(kReactions[top[i]]?.$1 ?? '👍', style: TextStyle(fontSize: size * 0.72, height: 1.1)),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        Text('${state.total}', style: TextStyle(color: p.muted, fontSize: size * 0.68, fontWeight: FontWeight.w700)),
      ],
    );
    return GestureDetector(
      onTap: () => _details(context),
      child: pill
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.14), blurRadius: 4, offset: const Offset(0, 1))],
              ),
              child: row,
            )
          : row,
    );
  }

  void _details(BuildContext context) {
    final p = context.palette;
    final entries = state.counts.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('التفاعلات (${state.total})', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: p.ink)),
              const SizedBox(height: 10),
              for (final e in entries)
                ListTile(
                  dense: true,
                  leading: Text(kReactions[e.key]?.$1 ?? '👍', style: const TextStyle(fontSize: 24)),
                  title: Text(kReactions[e.key]?.$2 ?? e.key, style: const TextStyle(fontWeight: FontWeight.w700)),
                  trailing: Text('${e.value}', style: TextStyle(fontWeight: FontWeight.w900, color: kReactions[e.key]?.$3)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// حالة التعليقات لإعلان واحد (تُستخدم في صفحة الإعلان وصفحة التعليقات الكاملة).
class CommentsController extends ChangeNotifier {
  final HarajState st;
  final String listingId;
  CommentsController(this.st, this.listingId);

  Map<String, dynamic>? data;
  String? error;
  String sort = 'top';
  bool loading = false;
  final reactions = <String, ReactionState>{};

  String get _base => '/api/listings/${Uri.encodeComponent(listingId)}/comments';
  List<Map<String, dynamic>> get comments =>
      (data?['comments'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  bool get canComment => data?['canComment'] == true;
  bool get isOwner => data?['isOwner'] == true;
  int get count => (data?['commentsCount'] as num?)?.toInt() ?? 0;
  String get mode => data?['mode']?.toString() ?? 'all';
  String? get denyReason => data?['denyReason']?.toString();

  ReactionState reactionOf(Map<String, dynamic> c) =>
      reactions.putIfAbsent(c['id'].toString(), () => ReactionState.fromJson(c['reactions'], c['myReaction']));

  Future<void> load() async {
    loading = true;
    notifyListeners();
    try {
      data = await st.api.get('$_base?sort=$sort');
      reactions.clear();
      error = null;
    } catch (e) {
      error = friendlyError(e);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> setSort(String s) async {
    if (s == sort) return;
    sort = s;
    await load();
  }

  Future<void> send(String text, {bool anonymous = false, String? parentId}) async {
    await st.api.post(_base, {
      'text': text,
      'anonymous': anonymous,
      if (parentId != null) 'parentId': parentId,
    });
    await load();
  }

  Future<void> react(Map<String, dynamic> c, String? type) async {
    final r = reactionOf(c);
    final before = r.apply(type);
    notifyListeners();
    try {
      final res = await st.api.post('/api/comments/${c['id']}/react', {'type': type});
      reactions[c['id'].toString()] = ReactionState.fromJson(res['reactions'], res['myReaction']);
    } catch (e) {
      reactions[c['id'].toString()] = before;
      rethrow;
    } finally {
      notifyListeners();
    }
  }

  Future<void> edit(Map<String, dynamic> c, String text) async {
    await st.api.patch('/api/comments/${c['id']}', {'text': text});
    await load();
  }

  Future<void> remove(Map<String, dynamic> c) async {
    await st.api.delete('/api/comments/${c['id']}');
    await load();
  }

  Future<void> pin(Map<String, dynamic> c, bool pinned) async {
    await st.api.post('/api/comments/${c['id']}/pin', {'pinned': pinned});
    await load();
  }

  Future<void> setMode(String mode) async {
    await st.api.patch('$_base-settings', {'mode': mode});
    await load();
  }
}

String _friendly(Object e) {
  if (e is ApiException && _denyText.containsKey(e.code)) return _denyText[e.code]!;
  return friendlyError(e);
}

/// تعليق بشكل منشورات فيسبوك: فقاعة الاسم والنص، وتحتها الوقت وأعجبني ورد والمزيد.
class CommentTile extends StatelessWidget {
  final CommentsController ctrl;
  final Map<String, dynamic> c;
  final bool reply;
  final VoidCallback? onReply;
  const CommentTile({super.key, required this.ctrl, required this.c, this.reply = false, this.onReply});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final st = ctrl.st;
    final a = Map<String, dynamic>.from((c['author'] as Map?) ?? const {});
    final anon = a['id'] == null;
    final hidden = c['hidden'] == true;
    final seller = c['bySeller'] == true;
    final pinned = c['pinned'] == true;
    final when = DateTime.tryParse(c['createdAt']?.toString() ?? '')?.toLocal();
    final reaction = ctrl.reactionOf(c);
    final replyTo = c['replyTo'] is Map ? Map<String, dynamic>.from(c['replyTo'] as Map) : null;
    final radius = reply ? 14.0 : 17.0;

    void openProfile() {
      if (anon) return;
      Navigator.push(
        context,
        stateRoute(st, () => UserProfilePage(st,
            userId: a['id'].toString(), name: a['name']?.toString() ?? '', avatar: a['avatarUrl']?.toString() ?? '')),
      );
    }

    Future<void> run(Future<void> Function() job) async {
      try {
        await job();
      } catch (e) {
        if (context.mounted) showAppSnack(context, _friendly(e), error: true);
      }
    }

    return Padding(
      padding: EdgeInsetsDirectional.only(start: reply ? 44 : 0, top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (pinned)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 44, bottom: 4),
              child: Row(
                children: [
                  Icon(Icons.push_pin_rounded, size: 13, color: p.gold),
                  const SizedBox(width: 4),
                  Text('مثبّت من البائع', style: TextStyle(fontSize: 11, color: p.muted, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: openProfile,
                child: anon
                    ? CircleAvatar(
                        radius: radius,
                        backgroundColor: p.muted.withValues(alpha: 0.18),
                        child: Icon(Icons.theater_comedy_rounded, size: radius * 1.05, color: p.muted),
                      )
                    : TierAvatar(
                        source: a['avatarUrl']?.toString() ?? '',
                        name: a['name']?.toString() ?? '?',
                        radius: radius,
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
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          margin: EdgeInsets.only(bottom: reaction.total > 0 ? 8 : 0),
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 9),
                          decoration: BoxDecoration(
                            color: seller ? p.primary.withValues(alpha: 0.09) : p.inputFill,
                            borderRadius: BorderRadius.circular(18),
                            border: pinned ? Border.all(color: p.gold.withValues(alpha: 0.7)) : null,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              GestureDetector(
                                onTap: openProfile,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        a['name']?.toString() ?? '',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontWeight: FontWeight.w900, color: anon ? p.muted : p.ink, fontSize: 13),
                                      ),
                                    ),
                                    if (a['verified'] == true) ...[
                                      const SizedBox(width: 3),
                                      Icon(Icons.verified_rounded, size: 14, color: p.verifiedBlue),
                                    ],
                                    if (seller) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                        decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(8)),
                                        child: const Text('البائع',
                                            style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
                                      ),
                                    ],
                                    if (c['isMine'] == true && a['anonymous'] == true) ...[
                                      const SizedBox(width: 6),
                                      Text('(هويتك مخفية)', style: TextStyle(fontSize: 10.5, color: p.muted)),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text.rich(
                                TextSpan(children: [
                                  if (replyTo != null && !hidden)
                                    TextSpan(
                                      text: '${replyTo['name']} ',
                                      style: TextStyle(color: p.primary, fontWeight: FontWeight.w800),
                                    ),
                                  TextSpan(text: c['text']?.toString() ?? ''),
                                ]),
                                style: TextStyle(
                                  color: hidden ? p.muted : p.ink,
                                  fontStyle: hidden ? FontStyle.italic : null,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (reaction.total > 0)
                          PositionedDirectional(
                            end: 6,
                            bottom: 0,
                            child: ReactionSummary(state: reaction, size: 16, pill: true),
                          ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 6),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 4,
                        children: [
                          if (when != null) Text(formatAgo(when), style: TextStyle(fontSize: 11.5, color: p.muted)),
                          if (!hidden && st.enableReactions)
                            ReactionButton(
                              compact: true,
                              mine: reaction.mine,
                              onReact: (t) async {
                                if (!await ensureSignedIn(context, st)) return;
                                await run(() => ctrl.react(c, t));
                              },
                            ),
                          if (!hidden && ctrl.canComment && st.enableComments && onReply != null)
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: onReply,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                                child: Text('رد', style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w800)),
                              ),
                            ),
                          if (c['editedAt'] != null) Text('تم التعديل', style: TextStyle(fontSize: 11, color: p.muted)),
                          if (c['canEdit'] == true || c['canDelete'] == true || c['canPin'] == true || !hidden)
                            _MoreMenu(ctrl: ctrl, c: c, run: run),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MoreMenu extends StatelessWidget {
  final CommentsController ctrl;
  final Map<String, dynamic> c;
  final Future<void> Function(Future<void> Function()) run;
  const _MoreMenu({required this.ctrl, required this.c, required this.run});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PopupMenuButton<String>(
      tooltip: 'المزيد',
      padding: EdgeInsets.zero,
      icon: Icon(Icons.more_horiz_rounded, size: 18, color: p.muted),
      onSelected: (v) async {
        switch (v) {
          case 'copy':
            await Clipboard.setData(ClipboardData(text: c['text']?.toString() ?? ''));
            if (context.mounted) showAppSnack(context, 'تم نسخ التعليق');
          case 'edit':
            final text = await _editDialog(context, c['text']?.toString() ?? '');
            if (text != null && text.trim().isNotEmpty) await run(() => ctrl.edit(c, text.trim()));
          case 'pin':
            await run(() => ctrl.pin(c, true));
          case 'unpin':
            await run(() => ctrl.pin(c, false));
          case 'delete':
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
            if (ok == true) await run(() => ctrl.remove(c));
        }
      },
      itemBuilder: (_) => [
        if (c['hidden'] != true) const PopupMenuItem(value: 'copy', child: Text('نسخ النص')),
        if (c['canEdit'] == true) const PopupMenuItem(value: 'edit', child: Text('تعديل')),
        if (c['canPin'] == true)
          PopupMenuItem(
            value: c['pinned'] == true ? 'unpin' : 'pin',
            child: Text(c['pinned'] == true ? 'إلغاء التثبيت' : 'تثبيت أعلى التعليقات'),
          ),
        if (c['canDelete'] == true) const PopupMenuItem(value: 'delete', child: Text('حذف')),
      ],
    );
  }

  Future<String?> _editDialog(BuildContext context, String initial) {
    final field = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تعديل التعليق'),
        content: TextField(controller: field, autofocus: true, minLines: 1, maxLines: 5, maxLength: 1000),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, field.text), child: const Text('حفظ')),
        ],
      ),
    ).whenComplete(() => Future<void>.delayed(const Duration(milliseconds: 500), field.dispose));
  }
}

/// خانة كتابة التعليق: صورتي، حقل بيضاوي، قناع إخفاء الهوية، وإرسال.
class CommentComposer extends StatefulWidget {
  final CommentsController ctrl;
  final FocusNode focus;
  final Map<String, dynamic>? replyTo;
  final VoidCallback onCancelReply;
  const CommentComposer({super.key, required this.ctrl, required this.focus, this.replyTo, required this.onCancelReply});

  @override
  State<CommentComposer> createState() => _CommentComposerState();
}

class _CommentComposerState extends State<CommentComposer> {
  final _text = TextEditingController();
  bool _anonymous = false;
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || _sending) return;
    final st = widget.ctrl.st;
    if (!await ensureSignedIn(context, st)) return;
    setState(() => _sending = true);
    try {
      await widget.ctrl.send(text, anonymous: _anonymous, parentId: widget.replyTo?['id']?.toString());
      _text.clear();
      widget.onCancelReply();
      if (mounted) FocusScope.of(context).unfocus();
    } catch (e) {
      if (mounted) showAppSnack(context, _friendly(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final st = widget.ctrl.st;
    final ctrl = widget.ctrl;
    // أوقفت الإدارة التعليقات: لا خانة كتابة، وتبقى التعليقات السابقة للقراءة.
    if (!st.enableComments) return const SizedBox.shrink();
    if (ctrl.data != null && !ctrl.canComment) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: p.inputFill, borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            Icon(Icons.lock_outline_rounded, size: 18, color: p.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(_denyText[ctrl.denyReason] ?? 'التعليق غير متاح',
                  style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
    }
    final reply = widget.replyTo;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (reply != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                Icon(Icons.reply_rounded, size: 16, color: p.primary),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'ترد على ${(reply['author'] as Map?)?['name'] ?? ''}',
                    style: TextStyle(fontSize: 12, color: p.primary, fontWeight: FontWeight.w700),
                  ),
                ),
                InkWell(onTap: widget.onCancelReply, child: Icon(Icons.close_rounded, size: 16, color: p.muted)),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _anonymous
                ? CircleAvatar(
                    radius: 17,
                    backgroundColor: p.muted.withValues(alpha: 0.18),
                    child: Icon(Icons.theater_comedy_rounded, size: 18, color: p.muted),
                  )
                : AppAvatar(source: st.avatarSource, name: st.userName, radius: 17),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _text,
                focusNode: widget.focus,
                minLines: 1,
                maxLines: 5,
                maxLength: 1000,
                textInputAction: TextInputAction.newline,
                decoration: InputDecoration(
                  hintText: _anonymous ? 'اكتب تعليقاً بهوية مخفية...' : 'اكتب تعليقاً...',
                  counterText: '',
                  isDense: true,
                  filled: true,
                  fillColor: p.inputFill,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide(color: p.primary.withValues(alpha: 0.5)),
                  ),
                  suffixIcon: IconButton(
                    tooltip: _anonymous ? 'إظهار هويتي' : 'إخفاء هويتي',
                    onPressed: () => setState(() => _anonymous = !_anonymous),
                    icon: Icon(
                      _anonymous ? Icons.theater_comedy_rounded : Icons.theater_comedy_outlined,
                      color: _anonymous ? p.primary : p.muted,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filled(
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.send_rounded),
            ),
          ],
        ),
      ],
    );
  }
}

/// قائمة التعليقات مع الردود (تُطوى إذا كثرت) — مشتركة بين صفحة الإعلان وصفحة التعليقات.
class CommentsList extends StatefulWidget {
  final CommentsController ctrl;
  final void Function(Map<String, dynamic> c) onReply;
  final int? limit;
  const CommentsList({super.key, required this.ctrl, required this.onReply, this.limit});

  @override
  State<CommentsList> createState() => _CommentsListState();
}

class _CommentsListState extends State<CommentsList> {
  final _openReplies = <String>{};

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final all = widget.ctrl.comments;
    final shown = widget.limit == null ? all : all.take(widget.limit!).toList();
    if (all.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Column(
          children: [
            Icon(Icons.forum_outlined, size: 40, color: p.muted),
            const SizedBox(height: 6),
            Text('لا توجد تعليقات بعد، كن أول من يعلّق', style: TextStyle(color: p.muted)),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in shown) ...[
          CommentTile(ctrl: widget.ctrl, c: c, onReply: () => widget.onReply(c)),
          ..._replies(c),
        ],
      ],
    );
  }

  List<Widget> _replies(Map<String, dynamic> c) {
    final p = context.palette;
    final replies = (c['replies'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    if (replies.isEmpty) return const [];
    final id = c['id'].toString();
    final open = _openReplies.contains(id) || replies.length <= 2;
    final visible = open ? replies : replies.take(1).toList();
    return [
      for (final r in visible) CommentTile(ctrl: widget.ctrl, c: r, reply: true, onReply: () => widget.onReply(r)),
      if (!open)
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 52, top: 4),
          child: InkWell(
            onTap: () => setState(() => _openReplies.add(id)),
            child: Row(
              children: [
                Icon(Icons.subdirectory_arrow_left_rounded, size: 16, color: p.muted),
                const SizedBox(width: 4),
                Text('عرض ${replies.length - 1} ردود أخرى',
                    style: TextStyle(color: p.muted, fontWeight: FontWeight.w800, fontSize: 12.5)),
              ],
            ),
          ),
        ),
    ];
  }
}

Future<void> pickCommentMode(BuildContext context, CommentsController ctrl) async {
  final current = ctrl.mode;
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
    await ctrl.setMode(picked);
    if (context.mounted) showAppSnack(context, 'تم: ${commentModes[picked]}');
  } catch (e) {
    if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
  }
}

Widget _sortChip(BuildContext context, CommentsController ctrl) {
  final p = context.palette;
  return PopupMenuButton<String>(
    tooltip: 'ترتيب التعليقات',
    onSelected: ctrl.setSort,
    itemBuilder: (_) => const [
      PopupMenuItem(value: 'top', child: Text('الأهم')),
      PopupMenuItem(value: 'new', child: Text('الأحدث')),
    ],
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: p.inputFill, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(ctrl.sort == 'new' ? 'الأحدث' : 'الأهم', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: p.ink)),
          Icon(Icons.expand_more_rounded, size: 18, color: p.muted),
        ],
      ),
    ),
  );
}

/// قسم «المنشور» في صفحة الإعلان: التفاعلات، أزرار أعجبني/تعليق/مشاركة، والتعليقات مباشرة.
class ListingPostSection extends StatefulWidget {
  final HarajState st;
  final ListingItem item;
  const ListingPostSection({super.key, required this.st, required this.item});

  @override
  State<ListingPostSection> createState() => _ListingPostSectionState();
}

class _ListingPostSectionState extends State<ListingPostSection> {
  late final CommentsController _ctrl = CommentsController(widget.st, widget.item.id)..addListener(_changed);
  late ReactionState _reaction =
      ReactionState(counts: widget.item.reactionCounts, mine: widget.item.myReaction);
  final _focus = FocusNode();
  Map<String, dynamic>? _replyTo;
  bool _showAll = false;

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _ctrl.load();
  }

  @override
  void didUpdateWidget(covariant ListingPostSection old) {
    super.didUpdateWidget(old);
    if (old.item.id != widget.item.id) {
      _reaction = ReactionState(counts: widget.item.reactionCounts, mine: widget.item.myReaction);
    }
  }

  @override
  void dispose() {
    _ctrl.removeListener(_changed);
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _react(String? type) async {
    final st = widget.st;
    if (!await ensureSignedIn(context, st)) return;
    final before = _reaction.apply(type);
    setState(() {});
    try {
      final res = await st.api.post('/api/listings/${Uri.encodeComponent(widget.item.id)}/react', {'type': type});
      if (mounted) setState(() => _reaction = ReactionState.fromJson(res['reactions'], res['myReaction']));
    } catch (e) {
      if (mounted) {
        setState(() => _reaction = before);
        showAppSnack(context, friendlyError(e), error: true);
      }
    }
  }

  void _reply(Map<String, dynamic> c) {
    setState(() => _replyTo = c);
    _focus.requestFocus();
  }

  Future<void> _share() => shareListing(context, widget.st, widget.item);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ctrl = _ctrl;
    final count = ctrl.data == null ? widget.item.commentsCount : ctrl.count;
    final total = ctrl.comments.length;
    final limit = _showAll ? null : 6;
    Widget action(IconData icon, String label, VoidCallback onTap) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 19, color: p.muted),
                  const SizedBox(width: 6),
                  Text(label, style: TextStyle(color: p.muted, fontWeight: FontWeight.w800, fontSize: 13.5)),
                ],
              ),
            ),
          ),
        );
    return Container(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.border),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 3))],
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // سطر الملخص: التفاعلات وعدد التعليقات.
          Row(
            children: [
              if (_reaction.total > 0) ReactionSummary(state: _reaction, size: 20) else const SizedBox(height: 20),
              const Spacer(),
              GestureDetector(
                onTap: widget.st.enableComments ? () => _focus.requestFocus() : null,
                child: Text('$count تعليق', style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Divider(height: 1, color: p.border),
          Row(
            children: [
              if (widget.st.enableReactions) Expanded(child: ReactionButton(mine: _reaction.mine, onReact: _react)),
              if (widget.st.enableComments) action(Icons.mode_comment_outlined, 'تعليق', () => _focus.requestFocus()),
              if (widget.st.shows('listing.share')) action(Icons.share_outlined, 'مشاركة', _share),
            ],
          ),
          Divider(height: 1, color: p.border),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('التعليقات', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: p.ink)),
              const SizedBox(width: 8),
              if (ctrl.loading) const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
              const Spacer(),
              _sortChip(context, ctrl),
              if (ctrl.isOwner && widget.st.enableComments)
                IconButton(
                  tooltip: 'من يعلّق على إعلاني',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => pickCommentMode(context, ctrl),
                  icon: Icon(Icons.tune_rounded, color: p.muted),
                ),
            ],
          ),
          if (ctrl.data != null && ctrl.mode != 'all' && ctrl.mode != 'off')
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('التعليق متاح لـ: ${commentModes[ctrl.mode]}', style: TextStyle(color: p.muted, fontSize: 12)),
            ),
          if (ctrl.data == null && ctrl.error != null)
            TextButton(onPressed: ctrl.load, child: Text('${ctrl.error}\nإعادة المحاولة', textAlign: TextAlign.center))
          else if (ctrl.data == null)
            const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
          else ...[
            CommentsList(ctrl: ctrl, onReply: _reply, limit: limit),
            if (!_showAll && total > 6)
              TextButton(
                onPressed: () => setState(() => _showAll = true),
                child: Text('عرض كل التعليقات ($total)', style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            CommentComposer(
              ctrl: ctrl,
              focus: _focus,
              replyTo: _replyTo,
              onCancelReply: () => setState(() => _replyTo = null),
            ),
          ],
        ],
      ),
    );
  }
}

/// صفحة التعليقات الكاملة (تُفتح من الإشعارات أو مباشرة).
class ListingCommentsPage extends StatefulWidget {
  final HarajState st;
  final ListingItem item;
  const ListingCommentsPage(this.st, {super.key, required this.item});

  @override
  State<ListingCommentsPage> createState() => _ListingCommentsPageState();
}

class _ListingCommentsPageState extends State<ListingCommentsPage> {
  late final CommentsController _ctrl = CommentsController(widget.st, widget.item.id)..addListener(_changed);
  final _focus = FocusNode();
  Map<String, dynamic>? _replyTo;

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _ctrl.load();
  }

  @override
  void dispose() {
    _ctrl.removeListener(_changed);
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _ctrl;
    return Scaffold(
      appBar: AppBar(
        title: Text('التعليقات (${ctrl.data == null ? widget.item.commentsCount : ctrl.count})'),
        actions: [
          Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: _sortChip(context, ctrl)),
          if (ctrl.isOwner && widget.st.enableComments)
            IconButton(tooltip: 'من يعلّق على إعلاني', onPressed: () => pickCommentMode(context, ctrl), icon: const Icon(Icons.tune_rounded)),
        ],
      ),
      body: ctrl.data == null
          ? Center(
              child: ctrl.error == null
                  ? const CircularProgressIndicator()
                  : TextButton(onPressed: ctrl.load, child: Text('${ctrl.error}\nإعادة المحاولة', textAlign: TextAlign.center)),
            )
          : Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: ctrl.load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                      children: [
                        CommentsList(
                          ctrl: ctrl,
                          onReply: (c) {
                            setState(() => _replyTo = c);
                            _focus.requestFocus();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                    child: CommentComposer(
                      ctrl: ctrl,
                      focus: _focus,
                      replyTo: _replyTo,
                      onCancelReply: () => setState(() => _replyTo = null),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
