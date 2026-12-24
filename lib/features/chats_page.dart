import 'dart:async';
import 'dart:math' show Random;

import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../core/ui_text.dart';
import 'package:image_picker/image_picker.dart';

import '../core/app_sounds.dart';
import '../core/push.dart';
import '../main.dart';
import 'chat_media.dart';
import 'experience/experience.dart' show PermissionsFlow;
import 'emoji_panel.dart';
import 'location_gate.dart';
import 'privacy_page.dart';
import 'promote.dart';
import 'requests_pages.dart';
import 'shared/uib_widgets.dart';
import 'ui_kit.dart';

String _clock(DateTime t) {
  final now = DateTime.now();
  final sameDay = t.year == now.year && t.month == now.month && t.day == now.day;
  final hh = t.hour.toString().padLeft(2, '0');
  final mm = t.minute.toString().padLeft(2, '0');
  return sameDay ? '$hh:$mm' : '${t.day}/${t.month} $hh:$mm';
}

/// مدد الحذف التلقائي، مطابقة لما يقبله الخادم.
const _autoDays = [(0, 'متوقف'), (1, 'بعد يوم'), (7, 'بعد أسبوع'), (30, 'بعد شهر'), (90, 'بعد 3 أشهر')];
String chatAutoLabel(int days) => _autoDays.firstWhere((o) => o.$1 == days, orElse: () => _autoDays.first).$2;

/// يختار المستخدم متى تُحذف رسائله القديمة من عنده.
Future<void> chooseChatAutoDelete(BuildContext context, HarajState st) async {
  final days = await pickOption<int>(context, title: 'حذف رسائلي القديمة تلقائياً', options: _autoDays, selected: st.chatAutoDays);
  if (days == null || days == st.chatAutoDays || !context.mounted) return;
  if (days > 0 &&
      !await confirmAction(context,
          title: 'تفعيل الحذف التلقائي؟',
          body: 'تُحذف الرسائل الأقدم من المدة من عندك نهائياً، وتبقى عند الطرف الآخر. غير المقروءة لا تُحذف.',
          ok: 'تفعيل',
          danger: true)) {
    return;
  }
  try {
    await st.setChatAutoDays(days);
    if (context.mounted) showAppSnack(context, days > 0 ? 'تم تفعيل الحذف التلقائي' : 'أُوقف الحذف التلقائي');
  } catch (e) {
    if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
  }
}

/// يؤكد ثم يحذف المحادثة من عندي. يعيد true عند الحذف.
Future<bool> confirmDeleteChat(BuildContext context, HarajState st, String threadId) async {
  if (!await confirmAction(context,
      title: 'حذف المحادثة؟',
      body: 'تُحذف كل رسائلها من عندك نهائياً، وتبقى عند الطرف الآخر.',
      ok: 'حذف',
      danger: true)) {
    return false;
  }
  try {
    await st.deleteChat(threadId);
    if (context.mounted) showAppSnack(context, 'حُذفت المحادثة');
    return true;
  } catch (e) {
    if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
    return false;
  }
}

/// يفتح محادثتك مع صاحب الإعلان، وهي واحدة لكل شخص مهما تعددت إعلاناته.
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
  final existing = st.chats.where((c) => c.otherId.isNotEmpty && c.otherId == listing.sellerId);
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

class _ChatsPageState extends State<ChatsPage> with BusyGuard {
  RemotePoller? _poll;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = RemotePoller('client.chatListPollSec', 20, () => widget.st.fetchChats());
  }

  Future<void> _load() async {
    try {
      await widget.st.fetchChats(silent: false);
      _error = null;
    } catch (e) {
      if (!mounted) return;
      _error = friendlyError(e);
      // القائمة المعروضة تبقى، والخطأ يظهر رسالةً فوقها.
      if (widget.st.chats.isNotEmpty) showAppSnack(context, _error!, error: true);
    }
    if (mounted) setState(() => _loading = false);
  }

  void _retry() {
    setState(() => _loading = true);
    _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Widget _list(BuildContext context, List<ChatThread> items, String emptyText) {
    final st = widget.st;
    return AppRefresh(
      onRefresh: _load,
      child: items.isEmpty
          ? _loading
              ? const StateView.loading()
              : _error != null
                  ? StateView.error(_error!, _retry, scrollable: true)
                  : StateView.empty(Icons.chat_bubble_outline_rounded, emptyText, scrollable: true)
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: items.length,
              separatorBuilder: (_, __) => fineOn('chatDivider') ? Divider(height: 1, indent: fine('chatPhoto') + 28) : const SizedBox.shrink(),
              itemBuilder: (_, i) => _ThreadRow(
                items[i],
                onLongPress: setting('chat.deleteChat', true) ? () => confirmDeleteChat(context, st, items[i].id) : null,
                onTap: () => Navigator.push(
                  context,
                  stateRoute(st, () => ChatThreadPage(st, threadId: items[i].id, title: items[i].otherName)),
                ),
              ),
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
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const StateView.empty(Icons.forum_outlined, 'سجّل الدخول برقم جوالك لتصلك رسائل المشترين والبائعين'),
                BusyButton(
                  onPressed: () => ensureSignedIn(context, st),
                  icon: Icons.login_rounded,
                  label: 'تسجيل الدخول',
                ),
              ],
            ),
          ),
        ),
      );
    }
    final unread = st.chats.fold<int>(0, (s, c) => s + c.unread);
    final p = context.palette;
    // مفتوحة من إشعار: زر الرجوع يبقى بجوار الترس.
    final canPop = Navigator.canPop(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leadingWidth: canPop ? 100 : 56,
          leading: Row(
            children: [
              if (canPop) const Expanded(child: BackButton()),
              Expanded(
                child: IconButton(
                  tooltip: 'خصوصية الرسائل والملف',
                  icon: const Icon(Icons.settings_rounded),
                  onPressed: () => Navigator.push(context, stateRoute(st, () => PrivacyPage(st))),
                ),
              ),
            ],
          ),
          title: const Text('الرسائل'),
          actions: [
            // إظهار/إخفاء حالة الاتصال (النقطة الخضراء) عن الآخرين.
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ActionChip(
                avatar: st.hideOnline
                    ? Icon(Icons.visibility_off_rounded, size: 16, color: p.muted)
                    : const OnlineDot(size: 12),
                label: Text(st.hideOnline ? 'مخفي' : 'متصل'),
                tooltip: st.hideOnline ? 'إظهار حالة اتصالي' : 'إخفاء حالة اتصالي',
                onPressed: busy
                    ? null
                    : () => guarded(() async {
                          await st.setHideOnline(!st.hideOnline);
                          if (context.mounted) {
                            showAppSnack(context, st.hideOnline ? 'حالة اتصالك مخفية الآن' : 'يظهر للآخرين أنك متصل');
                          }
                        }),
              ),
            ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(text: unread > 0 ? 'الرسائل ($unread)' : 'الرسائل'),
              const Tab(text: 'الأصدقاء'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _MessagesTab(chats: st.chats, list: (items, empty) => _list(context, items, empty)),
            FriendsTab(st),
          ],
        ),
      ),
    );
  }
}

/// صف محادثة: صورة الشخص، الاسم والوقت، ثم الإعلان وآخر رسالة.
class _ThreadRow extends StatelessWidget {
  final ChatThread c;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  const _ThreadRow(this.c, {required this.onTap, this.onLongPress});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fresh = c.unread > 0;
    final status = switch (c.listingStatus) {
      'sold' => 'تم البيع',
      'expired' => 'انتهى الإعلان',
      'hidden' || 'deleted' => 'الإعلان غير متاح',
      _ => null,
    };
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: fine('chatRowPad')),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AppAvatar(source: c.otherAvatar, name: c.otherName, radius: fine('chatPhoto') / 2),
                if (c.otherOnline) const PositionedDirectional(top: -2, start: -2, child: OnlineDot(size: 14)),
                if (fineOn('chatRoleShow')) PositionedDirectional(
                  bottom: -4,
                  end: -4,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(color: p.card, shape: BoxShape.circle),
                    child: Icon(
                      c.direct
                          ? Icons.people_alt_rounded
                          : (c.iAmSeller ? Icons.storefront_rounded : Icons.shopping_bag_rounded),
                      size: 14,
                      color: c.direct ? p.success : (c.iAmSeller ? p.gold : p.primary),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: RawText(c.otherName, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.txStrong.fine('chatName', context.tint('chatNameColor'))),
                      ),
                      const SizedBox(width: 8),
                      Text(_clock(c.updatedAt), style: context.txTiny.fine('chatTime', fresh ? p.primary : p.muted)),
                    ],
                  ),
                  if (fineOn('chatSubShow') && !c.direct) RawText(
                    status == null ? c.listingTitle : '${c.listingTitle} • $status',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.txSub.copyWith(color: status == null ? p.primary : p.muted),
                  ),
                  Row(
                    children: [
                      if (c.lastMine) ...[MessageTick(SendState.sent, read: c.lastRead, color: p.muted), const SizedBox(width: 4)],
                      Expanded(
                        child: RawText(
                          '${c.lastMine ? 'أنت: ' : ''}${c.lastText}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.txBody.fine('chatLast', fresh ? p.ink : p.muted),
                        ),
                      ),
                      if (fresh) ...[const SizedBox(width: 8), TagChip('${c.unread}', solid: true, color: fineColor('chatUnread'))],
                    ],
                  ),
                ],
              ),
            ),
            // آخر إعلان دار الحديث عنه.
            if (!c.direct && fineOn('chatSubShow')) ...[
              const SizedBox(width: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(fine('chatPhotoRadius')),
                child: NetworkPhoto(url: c.imageUrl.isNotEmpty ? c.imageUrl : AppImages.fallbackForCategory(''), width: 44, height: 44),
              ),
            ],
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

  /// الإعلان الذي دخلت منه، حتى تُرسل أول رسالة عنه.
  late ListingItem? _ask = widget.listing;
  List<ChatMessage> messages = const [];
  final textCtrl = TextEditingController();
  final scrollCtrl = ScrollController();
  bool _loading = false;
  bool _sending = false;
  String? _error;
  RemotePoller? _poll;
  final VoiceRecorder _voice = VoiceRecorder();
  Timer? _recTick;
  bool _recording = false;
  bool _emoji = false;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    if (threadId != null) _load();
    _poll = RemotePoller('client.chatPollSec', 5, () {
      if (threadId != null) _load(silent: true);
    });
  }

  @override
  void dispose() {
    if (PushService.instance.openThreadId == threadId) PushService.instance.openThreadId = null;
    _poll?.cancel();
    _recTick?.cancel();
    _voice.dispose();
    textCtrl.dispose();
    _focus.dispose();
    scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    PushService.instance.openThreadId = threadId;
    final id = threadId;
    if (id == null) return;
    if (!silent) setState(() => _loading = true);
    try {
      final list = await widget.st.fetchMessages(id);
      if (!mounted) return;
      final now = widget.st.chatMoved[id];
      if (now != null) PushService.instance.openThreadId = threadId = now;
      final grew = list.length != messages.length;
      // رسالة وصلت والمحادثة مفتوحة (لا أول تحميل).
      if (messages.isNotEmpty && grew && list.isNotEmpty && !list.last.mine && list.last.id != messages.last.id) AppSounds.play('chatIn');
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

  /// رسائلي المنتظرة والمتعذرة لهذه المحادثة. قبل إنشائها تُحفظ باسم الإعلان.
  String get _outKey => threadId ?? 'listing:${widget.listing?.id ?? ''}';
  List<ChatMessage> get _outbox => widget.st.outbox[_outKey] ?? const [];
  bool _pumping = false;

  void _setOut(String id, ChatMessage? next) {
    final list = [
      for (final m in _outbox)
        if (m.id != id) m else if (next != null) next,
    ];
    list.isEmpty ? widget.st.outbox.remove(_outKey) : widget.st.outbox[_outKey] = list;
    if (mounted) setState(() {});
  }

  Future<void> _send({GeoPoint? location}) async {
    final text = location != null ? 'موقعي: ${location.label}' : textCtrl.text.trim();
    if (text.isEmpty) return;
    // المعرّف يبقى نفسه عند إعادة الإرسال، فلا يكرر الخادم رسالة وصلته وانقطع ردها.
    final rnd = Random.secure();
    final id = 'm${DateTime.now().microsecondsSinceEpoch}${rnd.nextInt(1 << 30)}';
    final m = ChatMessage(id: id, text: text, at: DateTime.now(), mine: true, location: location, state: SendState.sending);
    setState(() => widget.st.outbox[_outKey] = [..._outbox, m]);
    if (location == null) textCtrl.clear();
    _scrollToEnd();
    await _pump();
  }

  /// يرسل المنتظر واحدة تلو الأخرى حفاظاً على الترتيب.
  Future<void> _pump() async {
    if (_pumping) return;
    _pumping = true;
    try {
      while (true) {
        final m = _outbox.where((x) => x.state == SendState.sending).firstOrNull;
        if (m == null) break;
        try {
          final id = threadId;
          final ask = _ask;
          if (ask != null || id == null) {
            final created = await widget.st.startChat(ask ?? widget.listing!, m.text, location: m.location, clientId: m.id);
            final waiting = widget.st.outbox.remove(_outKey);
            threadId = created;
            _ask = null;
            if (waiting != null) widget.st.outbox[_outKey] = waiting;
          } else {
            await widget.st.sendChatMessage(id, m.text, location: m.location, clientId: m.id);
          }
          AppSounds.play('chatOut');
          if (mounted) await _load(silent: true);
          _setOut(m.id, null);
        } catch (e) {
          _setOut(m.id, m.withState(SendState.failed));
          if (mounted) showAppSnack(context, friendlyError(e), error: true);
        }
      }
    } finally {
      _pumping = false;
    }
  }

  Future<void> _failedTap(ChatMessage m) async {
    final pick = await pickOption<String>(context,
        title: 'لم تُرسل الرسالة', options: const [('retry', 'إعادة الإرسال'), ('delete', 'حذف الرسالة')]);
    if (pick == 'delete') _setOut(m.id, null);
    if (pick != 'retry') return;
    _setOut(m.id, m.withState(SendState.sending));
    await _pump();
  }

  /// ضغطة مطولة: نسخ النص، وحذف رسالتي ما دامت لم تُقرأ.
  Future<void> _messageMenu(ChatMessage m) async {
    final id = threadId;
    final copy = m.text.isNotEmpty;
    final remove = id != null && m.mine && !m.read && m.state == SendState.sent && setting('chat.deleteMessage', true);
    if (!copy && !remove) return;
    final pick = !remove
        ? 'copy'
        : await pickOption<String>(context,
            title: 'خيارات الرسالة', options: [if (copy) ('copy', 'نسخ النص'), ('delete', 'حذف من الطرفين')]);
    if (!mounted) return;
    if (pick == 'copy') {
      Clipboard.setData(ClipboardData(text: m.text));
      showAppSnack(context, 'نُسخت الرسالة');
    } else if (pick == 'delete') {
      try {
        await widget.st.deleteChatMessage(id!, m.id);
        if (mounted) setState(() => messages = [for (final x in messages) if (x.id != m.id) x]);
        unawaited(widget.st.fetchChats());
      } catch (e) {
        if (mounted) showAppSnack(context, friendlyError(e), error: true);
        await _load(silent: true);
      }
    }
  }

  Future<void> _threadMenu(String action) async {
    if (action == 'auto') return chooseChatAutoDelete(context, widget.st);
    final id = threadId;
    if (id == null) return;
    if (await confirmDeleteChat(context, widget.st, id) && mounted) Navigator.pop(context);
  }

  /// تكلفة إرسال الوسائط (تحددها الإدارة) تظهر قبل الرفع والخصم.
  Future<bool> _confirmMediaCost(String what, IconData icon) async {
    final cost = widget.st.chatMediaCostCoins;
    if (cost <= 0) return true;
    final ok = await confirmCoinPurchase(
      context,
      widget.st,
      title: 'إرسال $what',
      description: 'تُخصم العملات عند إرسال $what في المحادثة.',
      cost: cost,
      icon: icon,
      confirmLabel: 'متابعة',
    );
    return ok && mounted;
  }

  bool _needThread() {
    if (threadId != null) return false;
    showAppSnack(context, 'اكتب أول رسالة نصية لبدء المحادثة، ثم أرسل الصور والصوت', error: true);
    return true;
  }

  Future<void> _sendAttachment(ChatAttachment a) async {
    final id = threadId;
    if (id == null) return;
    await widget.st.sendChatMessage(id, '', attachment: a, listingId: _ask?.id);
    _ask = null;
    await _load(silent: true);
  }

  Future<void> _pickMedia() async {
    if (_needThread()) return;
    final choice = await showUiaSheet<String>(
      context,
      builder: (ctx) => SheetBody(
        children: [
          for (final (value, icon, label) in const [
            ('gallery', Icons.photo_library_rounded, 'صورة من المعرض'),
            ('camera', Icons.photo_camera_rounded, 'التقاط صورة'),
            ('video', Icons.video_library_rounded, 'فيديو من المعرض'),
            ('record', Icons.videocam_rounded, 'تصوير فيديو'),
          ])
            ListTile(leading: Icon(icon), title: Text(label), onTap: () => Navigator.pop(ctx, value)),
        ],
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
        if (f == null || !await _confirmMediaCost('الصورة', Icons.photo_rounded)) return;
        final bytes = await f.readAsBytes();
        final url = await widget.st.uploadImage(bytes, contentType: imageMimeOf(bytes));
        await _sendAttachment(ChatAttachment('image', url));
      } else {
        final f = await picker.pickVideo(
          source: choice == 'record' ? ImageSource.camera : ImageSource.gallery,
          maxDuration: Duration(seconds: setting('chat.videoSec', 60)),
        );
        if (f == null || !await _confirmMediaCost('الفيديو', Icons.videocam_rounded)) return;
        final url = await widget.st.uploadVideo(await f.readAsBytes());
        await _sendAttachment(ChatAttachment('video', url));
      }
    } catch (e) {
      if (mounted) showCoinError(context, widget.st, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _startVoice() async {
    if (_needThread()) return;
    if (!await _confirmMediaCost('رسالة صوتية', Icons.mic_rounded)) return;
    if (!mounted) return;
    // شرح إذن المايك قبل الطلب إن ضبطته الإدارة «قبل الاستخدام».
    if (!await PermissionsFlow.rationale(context, widget.st, 'microphone')) return;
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
        if (_voice.elapsed.inSeconds >= setting('chat.voiceSec', 120)) _finishVoice();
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
      if (mounted) showCoinError(context, widget.st, e);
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
    final st = widget.st;
    final info = st.chats.where((c) => c.id == threadId).firstOrNull;
    final other = info?.otherId ?? widget.listing?.sellerId ?? '';
    final shown = [...messages, ..._outbox];
    return Scaffold(
      appBar: AppBar(
        title: InkWell(
          onTap: other.isEmpty
              ? null
              : () => openUserProfile(context, st, other, name: widget.title, avatar: info?.otherAvatar ?? ''),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              widthFactor: 1,
              child: RawText(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
        ),
        actions: [
          if (threadId != null && (setting('chat.deleteChat', true) || setting('chat.autoDeleteUser', true)))
            PopupMenuButton<String>(
              tooltip: 'خيارات المحادثة',
              onSelected: _threadMenu,
              itemBuilder: (_) => [
                if (setting('chat.autoDeleteUser', true)) const PopupMenuItem(value: 'auto', child: IconLine(Icons.auto_delete_rounded, 'الحذف التلقائي')),
                if (setting('chat.deleteChat', true)) PopupMenuItem(value: 'delete', child: IconLine(Icons.delete_outline_rounded, 'حذف المحادثة', color: p.danger)),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          _listingBar(info),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: InfoNote(
                Icons.cloud_off_rounded,
                _error!,
                color: p.danger,
                trailing: TextButton(onPressed: _load, child: const Text('إعادة المحاولة')),
              ),
            ),
          Expanded(
            child: shown.isEmpty
                ? _loading
                    ? const StateView.loading()
                    : _error != null
                        ? const SizedBox.shrink()
                        : StateView.empty(
                            Icons.forum_outlined, threadId == null ? 'اكتب أول رسالة للبائع' : 'لا توجد رسائل')
                : ListView.builder(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.all(12),
                    itemCount: shown.length,
                    itemBuilder: (_, i) {
                      final bubble = _MessageBubble(
                        shown[i],
                        onListing: (id) => openListingById(context, st, id),
                        onMenu: () => _messageMenu(shown[i]),
                        onRetry: shown[i].state == SendState.failed ? () => _failedTap(shown[i]) : null,
                      );
                      if (i > 0 && DateUtils.isSameDay(shown[i - 1].at, shown[i].at)) return bubble;
                      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_DayMark(shown[i].at), bubble]);
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              child: _recording
                  ? _recordingBar(p)
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      _composer(p),
                      if (_emoji) EmojiPanel(controller: textCtrl, maxLength: setting('chat.textMax', 1000)),
                    ]),
            ),
          ),
        ],
      ),
    );
  }

  /// الإعلان موضوع المحادثة: يفتح صفحته بضغطة.
  Widget _listingBar(ChatThread? info) {
    final title = _ask?.title ?? (info == null || info.direct ? '' : info.listingTitle);
    final id = _ask?.id ?? info?.listingId ?? '';
    if (title.isEmpty || id.isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    final own = _ask;
    // ما لم يُرسل عنه شيء بعد لا يعرفه الخادم، فالبطاقة من الإعلان نفسه.
    final card = !setting('chat.listingCard', true)
        ? null
        : own == null
            ? info?.listing
            : ChatListing(id: own.id, title: own.title, imageUrl: own.primaryImage, price: own.priceSar, place: own.locationLabel, isAuction: own.isAuction);
    if (card != null) {
      return Material(
        color: p.card,
        shape: Border(bottom: BorderSide(color: p.border)),
        child: InkWell(onTap: () => openListingById(context, widget.st, id), child: ChatListingCard(card, lead: own == null ? '' : 'تسأل عن هذا الإعلان')),
      );
    }
    return Material(
      color: p.card,
      child: InkWell(
        onTap: () => openListingById(context, widget.st, id),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border))),
          child: Row(
            children: [
              Icon(Icons.storefront_rounded, size: 20, color: p.primary),
              const SizedBox(width: 8),
              Expanded(child: RawText(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.txSub)),
              Icon(Icons.chevron_right_rounded, size: 20, color: p.muted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _recordingBar(HarajPalette p) {
    final t = _voice.elapsed;
    return Row(
      children: [
        IconButton(
          tooltip: 'إلغاء',
          onPressed: () => _finishVoice(cancel: true),
          icon: Icon(Icons.delete_outline_rounded, color: p.danger),
        ),
        Icon(Icons.fiber_manual_record_rounded, color: p.danger, size: 16),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'جاري التسجيل ${t.inMinutes}:${(t.inSeconds % 60).toString().padLeft(2, '0')}',
            style: context.txStrong,
          ),
        ),
        IconButton.filled(tooltip: 'إرسال', onPressed: () => _finishVoice(), icon: const Icon(Icons.send_rounded)),
      ],
    );
  }

  void _toggleEmoji() {
    setState(() => _emoji = !_emoji);
    _emoji ? _focus.unfocus() : _focus.requestFocus();
  }

  /// حقل الكتابة: زر المرفقات يجمع الموقع والصور والفيديو، فيبقى الحقل واسعاً على الشاشات الضيقة.
  Widget _composer(HarajPalette p) {
    final st = widget.st;
    final location = st.shows('chat.location');
    final media = st.shows('chat.media') && st.may('chatMedia');
    final icon = fine('chatIcon');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (location && media)
          PopupMenuButton<String>(
            tooltip: 'إرفاق',
            enabled: !_sending,
            onSelected: (v) => v == 'media' ? _pickMedia() : _shareLocation(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'media', child: IconLine(Icons.photo_library_rounded, 'صورة أو فيديو')),
              PopupMenuItem(value: 'location', child: IconLine(Icons.my_location_rounded, 'مشاركة موقعي')),
            ],
            icon: Icon(Icons.add_circle_outline_rounded, size: icon, color: p.primary),
          )
        else if (media)
          IconButton(
            tooltip: 'صورة أو فيديو',
            onPressed: _sending ? null : _pickMedia,
            icon: Icon(Icons.attach_file_rounded, size: icon, color: p.primary),
          )
        else if (location)
          IconButton(
            tooltip: 'مشاركة موقعي',
            onPressed: _sending ? null : _shareLocation,
            icon: Icon(Icons.my_location_rounded, size: icon, color: p.primary),
          ),
        if (setting('chat.emoji', true))
          IconButton(
            tooltip: _emoji ? 'لوحة المفاتيح' : 'وجوه تعبيرية',
            onPressed: _toggleEmoji,
            icon: Icon(_emoji ? Icons.keyboard_rounded : Icons.emoji_emotions_outlined, size: icon, color: p.primary),
          ),
        Expanded(
          child: TextField(
            controller: textCtrl,
            focusNode: _focus,
            onTap: () {
              if (_emoji) setState(() => _emoji = false);
            },
            minLines: 1,
            maxLines: 4,
            maxLength: setting('chat.textMax', 1000),
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
            decoration: InputDecoration(
              hintText: st.tx('chat.placeholder', 'اكتب رسالة...'),
              hintMaxLines: 1,
              counterText: '',
            ),
          ),
        ),
        if (st.shows('chat.voice') && st.may('chatMedia'))
          IconButton(
            tooltip: 'رسالة صوتية',
            onPressed: _sending ? null : _startVoice,
            icon: Icon(Icons.mic_rounded, size: icon, color: p.primary),
          ),
        IconButton.filled(
          tooltip: 'إرسال',
          onPressed: _sending ? null : _send,
          icon: _sending ? const BusyDot(color: Colors.white) : Icon(Icons.send_rounded, size: icon),
        ),
      ],
    );
  }
}

/// بطاقة الإعلان المقصود: صورته وعنوانه وسعره ومكانه.
class ChatListingCard extends StatelessWidget {
  final ChatListing l;
  final String lead;
  const ChatListingCard(this.l, {super.key, this.lead = ''});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: NetworkPhoto(url: l.imageUrl.isNotEmpty ? l.imageUrl : AppImages.fallbackForCategory(''), width: 60, height: 60),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (lead.isNotEmpty) Text(lead, style: context.txTiny.copyWith(color: p.muted)),
            RawText(l.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.txStrong),
            if (l.price > 0) Text(formatSar(l.price.toDouble()), style: context.txStrong.copyWith(color: p.primary)),
            if (l.place.isNotEmpty) RawText(l.place, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.txSub),
          ]),
        ),
        Icon(Icons.chevron_right_rounded, color: p.muted),
      ]),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final ChatMessage m;
  final void Function(String id) onListing;
  final VoidCallback onMenu;
  final VoidCallback? onRetry;
  const _MessageBubble(this.m, {required this.onListing, required this.onMenu, this.onRetry});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fill = m.mine ? fineColor('bubbleMine') ?? p.primary : context.tint('bubbleOther') ?? p.card;
    final fg = m.mine ? fineColor('bubbleMineInk') ?? Colors.white : context.tint('bubbleOtherInk') ?? p.ink;
    final soft = m.mine || context.tint('bubbleOtherInk') != null ? fg.withValues(alpha: 0.8) : p.muted;
    final corner = Radius.circular(fine('bubbleRadius'));
    final tail = Radius.circular(fine('bubbleRadius').clamp(0, 4));
    final pad = fine('bubblePad');
    final big = m.attachment == null && m.location == null && isEmojiOnly(m.text);
    return GestureDetector(
      onTap: onRetry,
      onLongPress: onMenu,
      child: Align(
      alignment: m.mine ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * fine('bubbleWidth')),
        margin: EdgeInsets.symmetric(vertical: fine('bubbleGap')),
        padding: EdgeInsets.symmetric(horizontal: pad, vertical: pad * 2 / 3),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadiusDirectional.only(
            topStart: corner,
            topEnd: corner,
            bottomStart: m.mine ? tail : corner,
            bottomEnd: m.mine ? corner : tail,
          ),
          border: m.mine ? null : Border.all(color: p.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (m.listing != null) ...[
              Material(
                color: p.card,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: p.border)),
                child: InkWell(onTap: () => onListing(m.listing!.id), child: ChatListingCard(m.listing!, lead: 'بخصوص هذا الإعلان')),
              ),
              const SizedBox(height: 8),
            ],
            if (m.attachment != null) AttachmentView(a: m.attachment!, mine: m.mine),
            if (m.text.isNotEmpty) RawText(m.text, style: big ? TextStyle(fontSize: fine('bubbleEmoji'), height: 1.2) : context.txBody.fine('bubbleText', fg)),
            if (m.location != null)
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: m.mine ? fg : p.primary,
                  padding: EdgeInsets.zero,
                ),
                onPressed: () => openInMaps(context, m.location!),
                icon: const Icon(Icons.map_outlined, size: 20),
                label: const Text('فتح الموقع في الخريطة'),
              ),
            const SizedBox(height: 4),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(_clock(m.at),
                  style: context.txTiny.copyWith(fontWeight: FontWeight.w500).fine('bubbleTime', soft)),
              if (m.mine) ...[const SizedBox(width: 4), MessageTick(m.state, read: m.read, color: soft)],
              if (m.state == SendState.failed) ...[
                const SizedBox(width: 4),
                Flexible(child: Text('لم تُرسل، اضغط للإعادة', style: context.txTiny.copyWith(color: fg))),
              ],
            ]),
          ],
        ),
      ),
      ),
    );
  }
}

/// حال رسالتي: ساعة أثناء الإرسال، صح للوصول، صحان للقراءة، وتنبيه عند التعذر.
class MessageTick extends StatelessWidget {
  final SendState state;
  final bool read;
  final Color color;
  const MessageTick(this.state, {super.key, required this.read, required this.color});

  @override
  Widget build(BuildContext context) {
    final seen = read && setting('chat.readReceipts', true);
    final (icon, label, tint) = switch (state) {
      SendState.sending => (Icons.schedule_rounded, 'قيد الإرسال', color),
      SendState.failed => (Icons.error_rounded, 'لم تُرسل', context.palette.goldLight),
      _ => seen ? (Icons.done_all_rounded, 'قُرئت', fineColor('bubbleSeen') ?? const Color(0xFF4FC3F7)) : (Icons.done_rounded, 'أُرسلت', color),
    };
    return Icon(icon, size: fine('bubbleTick'), color: tint, semanticLabel: uiText(label));
  }
}

/// فاصل اليوم بين الرسائل.
class _DayMark extends StatelessWidget {
  final DateTime at;
  const _DayMark(this.at);

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final label = DateUtils.isSameDay(at, now)
        ? 'اليوم'
        : DateUtils.isSameDay(at, now.subtract(const Duration(days: 1)))
            ? 'أمس'
            : '${at.day}/${at.month}/${at.year}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(child: TagChip(uiText(label)!)),
    );
  }
}

/// بحث في المحادثات، والجارية والسابقة وغير المقروءة.
class _MessagesTab extends StatefulWidget {
  final List<ChatThread> chats;
  final Widget Function(List<ChatThread> items, String empty) list;
  const _MessagesTab({required this.chats, required this.list});

  @override
  State<_MessagesTab> createState() => _MessagesTabState();
}

class _MessagesTabState extends State<_MessagesTab> {
  String _show = 'ongoing';
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final groups = {
      'ongoing': widget.chats.where((c) => c.isOngoing).toList(),
      'unread': widget.chats.where((c) => c.unread > 0).toList(),
      'old': widget.chats.where((c) => !c.isOngoing).toList(),
    };
    final q = _query.trim().toLowerCase();
    final items = q.isEmpty
        ? groups[_show]!
        : widget.chats.where((c) => '${c.otherName} ${c.listingTitle} ${c.lastText}'.toLowerCase().contains(q)).toList();
    return Column(
      children: [
        if (widget.chats.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: 'ابحث بالاسم أو الإعلان أو نص الرسالة',
                hintMaxLines: 1,
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
              ),
            ),
          ),
        // البحث يشمل كل المحادثات، فلا معنى للتصفية معه.
        if (q.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(
              spacing: 8,
              children: [
                for (final (id, label) in [
                  ('ongoing', 'الجارية (${groups['ongoing']!.length})'),
                  ('unread', 'غير المقروءة (${groups['unread']!.length})'),
                  ('old', 'السابقة (${groups['old']!.length})'),
                ])
                  PickChip(label: label, selected: _show == id, onSelected: (_) => setState(() => _show = id)),
              ],
            ),
          ),
        Expanded(
          child: widget.list(
              items,
              q.isNotEmpty
                  ? 'لا توجد محادثة مطابقة'
                  : switch (_show) {
                      'old' => 'لا توجد محادثات سابقة',
                      'unread' => 'قرأت كل رسائلك',
                      _ => 'لا توجد محادثات جارية\nابدأ من زر «مراسلة البائع» في أي إعلان',
                    }),
        ),
      ],
    );
  }
}

/// الأصدقاء: من أتابعهم ومن يتابعونني، مع النقطة الخضراء للمتصلين الآن.
class FriendsTab extends StatefulWidget {
  final HarajState st;
  const FriendsTab(this.st, {super.key});

  @override
  State<FriendsTab> createState() => _FriendsTabState();
}

class _FriendsTabState extends State<FriendsTab> with BusyGuard {
  List<Map<String, dynamic>>? _friends;
  List<Map<String, dynamic>> _incoming = const [];
  List<Map<String, dynamic>> _outgoing = const [];
  String? _error;
  RemotePoller? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = RemotePoller('client.chatListPollSec', 20, _load);
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final f = await widget.st.fetchFriends();
      if (mounted) {
        setState(() {
          _friends = f;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
    try {
      final r = await widget.st.api.get('/api/me/friend-requests');
      List<Map<String, dynamic>> list(Object? raw) =>
          (raw as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      if (mounted) {
        setState(() {
          _incoming = list(r['incoming']);
          _outgoing = list(r['outgoing']);
        });
      }
    } catch (_) {}
  }

  void _say(String text) {
    if (mounted) showAppSnack(context, text);
  }

  Future<void> _respond(Map r, bool accept) => guarded(() async {
        await widget.st.respondFriendRequest(r['id'].toString(), accept);
        _say(accept ? 'أصبحتما صديقين' : 'تم رفض الطلب');
        await _load();
      });

  Future<void> _cancelRequest(Map<String, dynamic> u) => guarded(() async {
        await widget.st.api.delete('/api/users/${Uri.encodeComponent(u['id'].toString())}/friend');
        _say('سُحب طلب الصداقة');
        await _load();
      });

  Future<void> _friendAction(Map<String, dynamic> u, String action) async {
    final st = widget.st;
    final id = Uri.encodeComponent(u['id'].toString());
    final name = u['name']?.toString() ?? '';
    if (action == 'block' && !await confirmBlock(context, name)) return;
    if (!mounted) return;
    await guarded(() async {
      switch (action) {
        case 'unfriend':
          await st.api.delete('/api/users/$id/friend');
          _say('أُلغيت الصداقة');
        case 'unfollow':
          await st.api.delete('/api/users/$id/follow');
          _say('ألغيت متابعة $name');
        case 'block':
          await blockUser(st, u['id'].toString());
          _say('تم حظر $name');
      }
      await _load();
    });
  }

  Widget _avatar(Map<String, dynamic> u, {double radius = 24, bool ring = false}) => PersonAvatar(
        source: u['avatarUrl']?.toString() ?? '',
        name: u['name']?.toString() ?? '?',
        radius: radius,
        ring: ring,
        online: u['online'] == true,
      );

  Widget _requestsSection(HarajPalette p) {
    if (_incoming.isEmpty && _outgoing.isEmpty) return const SizedBox.shrink();
    Widget row(Map<String, dynamic> r, bool incoming) {
      final u = r['user'] is Map ? Map<String, dynamic>.from(r['user'] as Map) : <String, dynamic>{};
      return PersonRow(
        onTap: () => _open(u),
        avatar: _avatar(u),
        name: u['name']?.toString() ?? '',
        subtitle: incoming ? 'يريد إضافتك صديقاً' : 'بانتظار قبوله',
        below: Padding(
          padding: const EdgeInsetsDirectional.only(start: 60),
          child: Wrap(
            spacing: 8,
            children: incoming
                ? [
                    FilledButton(onPressed: busy ? null : () => _respond(r, true), child: const Text('قبول')),
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: p.danger),
                      onPressed: busy ? null : () => _respond(r, false),
                      child: const Text('رفض'),
                    ),
                  ]
                : [TextButton(onPressed: busy ? null : () => _cancelRequest(u), child: const Text('سحب الطلب'))],
          ),
        ),
      );
    }

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: _incoming.isNotEmpty,
          leading: Icon(Icons.person_add_alt_1_rounded, color: p.primary),
          title: Text('طلبات الصداقة', style: context.txCard),
          subtitle: Text('واردة ${_incoming.length} • مرسلة ${_outgoing.length}', style: context.txSub),
          children: [
            for (final r in _incoming) row(r, true),
            for (final r in _outgoing) row(r, false),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final f = _friends;
    if (f == null) {
      return _error == null ? const StateView.loading() : StateView.error(_error!, _load);
    }
    final online = f.where((x) => x['online'] == true).toList();
    return AppRefresh(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _requestsSection(p),
          if (f.isEmpty)
            const StateView.empty(Icons.group_add_rounded, 'لا يوجد أصدقاء بعد\nتابع البائعين من صفحاتهم ليظهروا هنا'),
          if (online.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SectionTitle('متصلون الآن (${online.length})'),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final u in online)
                    InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _open(u),
                      child: Container(
                        width: 76,
                        padding: const EdgeInsets.all(4),
                        child: Column(
                          children: [
                            _avatar(u, radius: 26, ring: true),
                            const SizedBox(height: 4),
                            RawText(u['name']?.toString() ?? '',
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: context.txSub),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(),
          ],
          for (final u in f)
            PersonRow(
              onTap: () => _open(u),
              avatar: _avatar(u),
              name: u['name']?.toString() ?? '',
              verified: u['verified'] == true,
              subtitle: u['online'] == true
                  ? 'متصل الآن'
                  : u['mutual'] == true
                      ? 'صديق (متابعة متبادلة)'
                      : u['iFollow'] == true
                          ? 'تتابعه'
                          : 'يتابعك',
              subtitleColor: u['online'] == true ? p.success : null,
              trailing: [
                // مراسلة الصديق مباشرة من قائمة الأصدقاء.
                if (widget.st.enableDirectChats)
                  IconButton(
                    tooltip: 'إرسال رسالة',
                    onPressed: busy ? null : () => _message(u),
                    icon: Icon(Icons.chat_bubble_rounded, color: p.primary),
                  ),
                PopupMenuButton<String>(
                  tooltip: 'خيارات',
                  enabled: !busy,
                  onSelected: (a) => _friendAction(u, a),
                  itemBuilder: (_) => [
                    if (u['isFriend'] == true) const PopupMenuItem(value: 'unfriend', child: Text('إلغاء الصداقة')),
                    if (u['iFollow'] == true) const PopupMenuItem(value: 'unfollow', child: Text('إلغاء المتابعة')),
                    const PopupMenuItem(value: 'block', child: Text('حظر')),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }

  void _open(Map<String, dynamic> u) => openUserProfile(context, widget.st, u['id']?.toString() ?? '',
      name: u['name']?.toString() ?? '', avatar: u['avatarUrl']?.toString() ?? '');

  Future<void> _message(Map<String, dynamic> u) => guarded(() async {
        final st = widget.st;
        final id = await st.openDirectChat(u['id'].toString());
        if (!mounted) return;
        Navigator.push(
            context, stateRoute(st, () => ChatThreadPage(st, threadId: id, title: u['name']?.toString() ?? '')));
      });
}
