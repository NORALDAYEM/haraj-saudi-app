import 'dart:async';

import '../core/ui_text.dart';

import '../main.dart';
import 'requests_pages.dart';

/// دردشة الدعم الفني: تبقى «بانتظار مشرف» حتى يستلمها أحد فريق الدعم.
class SupportChatPage extends StatefulWidget {
  final HarajState st;
  const SupportChatPage(this.st, {super.key});

  @override
  State<SupportChatPage> createState() => _SupportChatPageState();
}

class _SupportChatPageState extends State<SupportChatPage> {
  final _ctrl = TextEditingController();
  Timer? _timer;
  bool _loading = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) => _refresh(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    final st = widget.st;
    if (!st.canSyncWithServer) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      await st.fetchSupportTicket();
    } catch (e) {
      if (!silent && mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final st = widget.st;
    if (!await ensureSignedIn(context, st)) return;
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await st.sendSupportMessage(text);
      _ctrl.clear();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _close() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إنهاء المحادثة؟'),
        content: const Text('يمكنك فتح محادثة جديدة مع الدعم في أي وقت.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إنهاء')),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await widget.st.closeSupportTicket();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final p = context.palette;
    return AnimatedBuilder(
      animation: st,
      builder: (context, _) {
        final t = st.supportTicket;
        final status = t?['status']?.toString();
        final msgs = (t?['messages'] as List? ?? const []).whereType<Map>().toList();
        return Scaffold(
          appBar: AppBar(
            title: const Text('الدعم الفني'),
            actions: [
              if (t != null && status != 'closed')
                IconButton(tooltip: 'إنهاء المحادثة', onPressed: _close, icon: const Icon(Icons.task_alt_rounded)),
            ],
          ),
          body: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                color: (status == 'open' ? p.success : status == 'closed' ? p.muted : p.gold).withValues(alpha: 0.12),
                child: Row(
                  children: [
                    Icon(status == 'open' ? Icons.support_agent_rounded : Icons.hourglass_top_rounded,
                        color: status == 'open' ? p.success : p.gold),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        t == null
                            ? 'اكتب مشكلتك وسيتم توصيلك بأحد مشرفي الدعم الفني.'
                            : status == 'closed'
                                ? 'انتهت هذه المحادثة. اكتب رسالة جديدة لفتح محادثة أخرى.'
                                : status == 'open'
                                ? 'أنت تتحدث مع ${t['agentName']} من الدعم الفني'
                                : 'بانتظار انضمام مشرف دعم فني... سنبلغك فور انضمامه.',
                        style: TextStyle(color: p.ink, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : msgs.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.headset_mic_rounded, size: 64, color: p.primary),
                                  const SizedBox(height: 10),
                                  Text(st.tx('support.welcome', 'كيف نقدر نساعدك؟'),
                                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink)),
                                  const SizedBox(height: 6),
                                  Text('مشاكل الشحن، الدفع، الإعلانات أو الحساب.',
                                      textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                                ],
                              ),
                            ),
                          )
                        : ListView.builder(
                            reverse: true,
                            padding: const EdgeInsets.all(12),
                            itemCount: msgs.length,
                            itemBuilder: (_, i) {
                              final m = msgs[msgs.length - 1 - i];
                              final from = m['from'];
                              if (from == 'system') {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  child: RawText('${m['text']}',
                                      textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12)),
                                );
                              }
                              final mine = from == 'user';
                              return Align(
                                alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                                child: Container(
                                  margin: const EdgeInsets.symmetric(vertical: 4),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
                                  decoration: BoxDecoration(
                                    color: mine ? p.primary : p.card,
                                    borderRadius: BorderRadius.circular(16),
                                    border: mine ? null : Border.all(color: p.border),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (!mine)
                                        RawText('${m['agentName'] ?? uiText('الدعم الفني')}',
                                            style: TextStyle(fontSize: 11, color: p.primary, fontWeight: FontWeight.w700)),
                                      RawText('${m['text']}', style: TextStyle(color: mine ? Colors.white : p.ink)),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _ctrl,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: const InputDecoration(hintText: 'اكتب رسالتك للدعم...'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: _sending ? null : _send,
                        icon: _sending
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.send_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
