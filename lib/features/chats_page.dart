import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../main.dart';
import 'chat_media.dart';
import 'location_gate.dart';
import 'requests_pages.dart';
import 'ui_kit.dart';

String _clock(DateTime t) {
  final now = DateTime.now();
  final sameDay = t.year == now.year && t.month == now.month && t.day == now.day;
  final hh = t.hour.toString().padLeft(2, '0');
  final mm = t.minute.toString().padLeft(2, '0');
  return sameDay ? '$hh:$mm' : '${t.day}/${t.month} $hh:$mm';
}

/// يفتح محادثة مع بائع الإعلان (أو المحادثة الموجودة).
Future<void> openChatWithSeller(BuildContext context, HarajState st, ListingItem listing) async {
  if (!st.liveMode) {
    showAppSnack(context, 'المراسلة غير متاحة حالياً', error: true);
    return;
  }
  if (!await ensureSignedIn(context, st)) return;
  if (!context.mounted) return;
  if (st.isOwnListing(listing)) {
    showAppSnack(context, 'هذا إعلانك', error: true);
    return;
  }
  final existing = st.chats.where((c) => c.listingId == listing.id && !c.iAmSeller);
  Navigator.push(
    context,
    stateRoute(
      st,
      () => ChatThreadPage(
        st,
        threadId: existing.isEmpty ? null : existing.first.id,
        listing: listing,
        title: listing.seller,
      ),
    ),
  );
}

/// تبويب الرسائل: محادثاتك الحقيقية مع البائعين والمشترين.
class ChatsPage extends StatefulWidget {
  final HarajState st;
  const ChatsPage(this.st, {super.key});

  @override
  State<ChatsPage> createState() => _ChatsPageState();
}

class _ChatsPageState extends State<ChatsPage> {
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    unawaited(widget.st.fetchChats());
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => widget.st.fetchChats());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Widget _list(BuildContext context, List<ChatThread> items, String emptyText) {
    final st = widget.st;
    final p = context.palette;
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: st.fetchChats,
        child: ListView(children: [
          const SizedBox(height: 110),
          _Notice(icon: Icons.chat_bubble_outline_rounded, text: emptyText),
        ]),
      );
    }
    return RefreshIndicator(
      onRefresh: st.fetchChats,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: 6),
        itemCount: items.length,
        separatorBuilder: (_, __) => const Divider(height: 1, indent: 84),
        itemBuilder: (_, i) {
          final c = items[i];
          final status = switch (c.listingStatus) {
            'sold' => 'تم البيع',
            'expired' => 'انتهى الإعلان',
            'hidden' || 'deleted' => 'الإعلان غير متاح',
            _ => null,
          };
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            leading: Stack(
              clipBehavior: Clip.none,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: NetworkPhoto(
                    url: c.imageUrl.isNotEmpty ? c.imageUrl : AppImages.fallbackForCategory(''),
                    width: 56,
                    height: 56,
                  ),
                ),
                PositionedDirectional(
                  bottom: -4,
                  end: -4,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(color: p.card, shape: BoxShape.circle),
                    child: Icon(c.iAmSeller ? Icons.storefront_rounded : Icons.shopping_bag_rounded,
                        size: 14, color: c.iAmSeller ? p.gold : p.primary),
                  ),
                ),
              ],
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(c.otherName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: c.unread > 0 ? FontWeight.w900 : FontWeight.w700)),
                ),
                Text(_clock(c.updatedAt), style: TextStyle(color: c.unread > 0 ? p.primary : p.muted, fontSize: 11)),
              ],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status == null ? c.listingTitle : '${c.listingTitle} • $status',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: status == null ? p.primary : p.muted, fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Expanded(
                      child: Text('${c.lastMine ? 'أنت: ' : ''}${c.lastText}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.unread > 0 ? p.ink : p.muted)),
                    ),
                    if (c.unread > 0)
                      Container(
                        margin: const EdgeInsetsDirectional.only(start: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(10)),
                        child: Text('${c.unread}', style: const TextStyle(color: Colors.white, fontSize: 11)),
                      ),
                  ],
                ),
              ],
            ),
            onTap: () => Navigator.push(
              context,
              stateRoute(st, () => ChatThreadPage(st, threadId: c.id, title: c.otherName)),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    if (!st.canSyncWithServer) {
      return Scaffold(
        appBar: AppBar(title: const Text('الرسائل')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _Notice(icon: Icons.forum_outlined, text: 'سجّل الدخول برقم جوالك لتصلك رسائل المشترين والبائعين'),
              FilledButton.icon(
                onPressed: () => ensureSignedIn(context, st),
                icon: const Icon(Icons.login_rounded),
                label: const Text('تسجيل الدخول'),
              ),
            ],
          ),
        ),
      );
    }
    final ongoing = st.chats.where((c) => c.isOngoing).toList();
    final old = st.chats.where((c) => !c.isOngoing).toList();
    final unreadOngoing = ongoing.fold<int>(0, (s, c) => s + c.unread);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('الرسائل'),
          bottom: TabBar(
            tabs: [
              Tab(text: unreadOngoing > 0 ? 'الجارية ($unreadOngoing)' : 'الجارية (${ongoing.length})'),
              Tab(text: 'السابقة (${old.length})'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _list(context, ongoing, 'لا توجد محادثات جارية\nابدأ من زر «مراسلة البائع» في أي إعلان'),
            _list(context, old, 'لا توجد محادثات سابقة'),
          ],
        ),
      ),
    );
  }
}

class ChatThreadPage extends StatefulWidget {
  final HarajState st;

  /// null = محادثة جديدة تُنشأ مع أول رسالة على [listing].
  final String? threadId;
  final ListingItem? listing;
  final String title;
  const ChatThreadPage(this.st, {super.key, this.threadId, this.listing, required this.title});

  @override
  State<ChatThreadPage> createState() => _ChatThreadPageState();
}

class _ChatThreadPageState extends State<ChatThreadPage> {
  late String? threadId = widget.threadId;
  List<ChatMessage> messages = const [];
  final textCtrl = TextEditingController();
  final scrollCtrl = ScrollController();
  bool _loading = false;
  bool _sending = false;
  String? _error;
  Timer? _poll;
  final VoiceRecorder _voice = VoiceRecorder();
  Timer? _recTick;
  bool _recording = false;

  @override
  void initState() {
    super.initState();
    if (threadId != null) _load();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) {
      if (threadId != null) _load(silent: true);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _recTick?.cancel();
    _voice.dispose();
    textCtrl.dispose();
    scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    final id = threadId;
    if (id == null) return;
    if (!silent) setState(() => _loading = true);
    try {
      final list = await widget.st.fetchMessages(id);
      if (!mounted) return;
      final grew = list.length != messages.length;
      setState(() {
        messages = list;
        _error = null;
      });
      if (grew) _scrollToEnd();
    } catch (e) {
      if (mounted && !silent) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scrollCtrl.hasClients) {
        scrollCtrl.animateTo(scrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _send({GeoPoint? location}) async {
    final text = location != null ? 'موقعي: ${location.label}' : textCtrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final id = threadId;
      if (id == null) {
        threadId = await widget.st.startChat(widget.listing!, text, location: location);
      } else {
        await widget.st.sendChatMessage(id, text, location: location);
      }
      if (location == null) textCtrl.clear();
      await _load(silent: true);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  bool _needThread() {
    if (threadId != null) return false;
    showAppSnack(context, 'اكتب أول رسالة نصية لبدء المحادثة، ثم أرسل الصور والصوت', error: true);
    return true;
  }

  Future<void> _sendAttachment(ChatAttachment a) async {
    final id = threadId;
    if (id == null) return;
    await widget.st.sendChatMessage(id, '', attachment: a);
    await _load(silent: true);
  }

  Future<void> _pickMedia() async {
    if (_needThread()) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(leading: const Icon(Icons.photo_library_rounded), title: const Text('صورة من المعرض'), onTap: () => Navigator.pop(ctx, 'gallery')),
            ListTile(leading: const Icon(Icons.photo_camera_rounded), title: const Text('التقاط صورة'), onTap: () => Navigator.pop(ctx, 'camera')),
            ListTile(leading: const Icon(Icons.video_library_rounded), title: const Text('فيديو من المعرض'), onTap: () => Navigator.pop(ctx, 'video')),
            ListTile(leading: const Icon(Icons.videocam_rounded), title: const Text('تصوير فيديو'), onTap: () => Navigator.pop(ctx, 'record')),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    setState(() => _sending = true);
    try {
      final picker = ImagePicker();
      if (choice == 'gallery' || choice == 'camera') {
        final f = await picker.pickImage(
          source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
          maxWidth: 1400,
          maxHeight: 1400,
          imageQuality: 80,
        );
        if (f == null) return;
        final bytes = await f.readAsBytes();
        final url = await widget.st.uploadImage(bytes, contentType: imageMimeOf(bytes));
        await _sendAttachment(ChatAttachment('image', url));
      } else {
        final f = await picker.pickVideo(
          source: choice == 'record' ? ImageSource.camera : ImageSource.gallery,
          maxDuration: const Duration(seconds: 60),
        );
        if (f == null) return;
        final url = await widget.st.uploadVideo(await f.readAsBytes());
        await _sendAttachment(ChatAttachment('video', url));
      }
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _startVoice() async {
    if (_needThread()) return;
    try {
      final ok = await _voice.start();
      if (!ok) {
        if (mounted) showAppSnack(context, 'اسمح للتطبيق باستخدام الميكروفون من الإعدادات', error: true);
        return;
      }
      setState(() => _recording = true);
      _recTick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {});
        if (_voice.elapsed.inSeconds >= 120) _finishVoice();
      });
    } catch (_) {
      if (mounted) showAppSnack(context, 'تعذر بدء التسجيل', error: true);
    }
  }

  Future<void> _finishVoice({bool cancel = false}) async {
    _recTick?.cancel();
    setState(() => _recording = false);
    if (cancel) {
      await _voice.cancel();
      return;
    }
    setState(() => _sending = true);
    try {
      final r = await _voice.stop();
      if (r == null) {
        if (mounted) showAppSnack(context, 'التسجيل قصير جداً', error: true);
        return;
      }
      final url = await widget.st.uploadAudio(r.$1);
      await _sendAttachment(ChatAttachment('audio', url, durationSec: r.$2));
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _shareLocation() async {
    final loc = await requireLocation(context, widget.st, reason: 'لمشاركة موقعك مع الطرف الآخر في المحادثة.');
    if (loc != null && mounted) await _send(location: loc);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        bottom: widget.listing == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(28),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(widget.listing!.title, style: TextStyle(color: p.muted, fontSize: 12)),
                ),
              ),
      ),
      body: Column(
        children: [
          if (_error != null)
            MaterialBanner(
              content: Text(_error!),
              actions: [TextButton(onPressed: _load, child: const Text('إعادة المحاولة'))],
            ),
          Expanded(
            child: _loading && messages.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : messages.isEmpty
                    ? Center(
                        child: Text(
                          threadId == null ? 'اكتب أول رسالة للبائع' : 'لا توجد رسائل',
                          style: TextStyle(color: p.muted),
                        ),
                      )
                    : ListView.builder(
                        controller: scrollCtrl,
                        padding: const EdgeInsets.all(12),
                        itemCount: messages.length,
                        itemBuilder: (_, i) {
                          final m = messages[i];
                          return Align(
                            alignment: m.mine ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
                            child: Container(
                              constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: m.mine ? p.primary : p.card,
                                borderRadius: BorderRadius.circular(14),
                                border: m.mine ? null : Border.all(color: p.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (m.attachment != null) AttachmentView(a: m.attachment!, mine: m.mine),
                                  if (m.text.isNotEmpty)
                                    Text(m.text, style: TextStyle(color: m.mine ? Colors.white : p.ink)),
                                  if (m.location != null)
                                    TextButton.icon(
                                      style: TextButton.styleFrom(
                                          foregroundColor: m.mine ? Colors.white : p.primary,
                                          padding: EdgeInsets.zero),
                                      onPressed: () => openInMaps(context, m.location!),
                                      icon: const Icon(Icons.map_outlined, size: 18),
                                      label: const Text('فتح الموقع في الخريطة'),
                                    ),
                                  const SizedBox(height: 2),
                                  Text(_clock(m.at),
                                      style: TextStyle(
                                          fontSize: 10,
                                          color: m.mine ? Colors.white70 : p.muted)),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: _recording
                  ? Row(
                      children: [
                        IconButton(
                          tooltip: 'إلغاء',
                          onPressed: () => _finishVoice(cancel: true),
                          icon: Icon(Icons.delete_outline_rounded, color: p.danger),
                        ),
                        Icon(Icons.fiber_manual_record_rounded, color: p.danger, size: 14),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'جاري التسجيل ${_voice.elapsed.inMinutes}:${(_voice.elapsed.inSeconds % 60).toString().padLeft(2, '0')}',
                            style: TextStyle(color: p.ink, fontWeight: FontWeight.w700),
                          ),
                        ),
                        IconButton.filled(onPressed: () => _finishVoice(), icon: const Icon(Icons.send_rounded)),
                      ],
                    )
                  : Row(
                children: [
                  if (widget.st.shows('chat.location'))
                  IconButton(
                    tooltip: 'مشاركة موقعي',
                    onPressed: _sending ? null : _shareLocation,
                    icon: Icon(Icons.my_location_rounded, color: p.primary),
                  ),
                  if (widget.st.shows('chat.media'))
                  IconButton(
                    tooltip: 'صورة أو فيديو',
                    onPressed: _sending ? null : _pickMedia,
                    icon: Icon(Icons.attach_file_rounded, color: p.primary),
                  ),
                  Expanded(
                    child: TextField(
                      controller: textCtrl,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 1000,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(hintText: widget.st.tx('chat.placeholder', 'اكتب رسالة...'), counterText: ''),
                    ),
                  ),
                  if (widget.st.shows('chat.voice'))
                  IconButton(
                    tooltip: 'رسالة صوتية',
                    onPressed: _sending ? null : _startVoice,
                    icon: Icon(Icons.mic_rounded, color: p.primary),
                  ),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox(
                            width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Notice({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: p.muted),
          const SizedBox(height: 10),
          Text(text, textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
        ],
      ),
    );
  }
}
