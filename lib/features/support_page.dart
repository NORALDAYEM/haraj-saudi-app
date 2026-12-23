import 'dart:async';

import '../core/ui_text.dart';

import '../main.dart';
import 'requests_pages.dart';
import 'shared/uia_widgets.dart';
import 'shared/uic_widgets.dart';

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
  bool _closing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(Duration(seconds: setting('client.supportPollSec', 8)), (_) => _refresh(silent: true));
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
      _error = null;
    } catch (e) {
      if (!silent) _error = friendlyError(e);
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
    if (_closing) return;
    if (!await confirmAction(context,
        title: 'إنهاء المحادثة؟', body: 'يمكنك فتح محادثة جديدة مع الدعم في أي وقت.', ok: 'إنهاء')) {
      return;
    }
    if (!mounted) return;
    setState(() => _closing = true);
    try {
      await widget.st.closeSupportTicket();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _closing = false);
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
        final tone = status == 'open' ? p.success : status == 'closed' ? p.muted : p.gold;
        return Scaffold(
          appBar: AppBar(
            title: const Text('محادثة الدعم'),
            actions: [
              if (t != null && status != 'closed')
                IconButton(
                    tooltip: 'إنهاء المحادثة', onPressed: _closing ? null : _close, icon: const Icon(Icons.task_alt_rounded)),
            ],
          ),
          body: Column(
            children: [
              if (t != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: InfoNote(
                    status == 'open'
                        ? Icons.support_agent_rounded
                        : status == 'closed'
                            ? Icons.check_circle_outline_rounded
                            : Icons.hourglass_top_rounded,
                    switch (status) {
                      'closed' => 'انتهت هذه المحادثة. اكتب رسالة جديدة لفتح محادثة أخرى.',
                      'open' => 'أنت تتحدث مع ${t['agentName'] ?? uiText('الدعم الفني')} من الدعم الفني',
                      _ => 'بانتظار انضمام مشرف دعم فني... سنبلغك فور انضمامه.',
                    },
                    color: tone,
                  ),
                ),
              Expanded(
                child: _loading && t == null
                    ? const StateView.loading()
                    : _error != null && t == null
                        ? StateView.error(_error!, () {
                            setState(() => _loading = true);
                            _refresh();
                          })
                        : msgs.isEmpty
                            ? StateView.empty(Icons.headset_mic_rounded,
                                '${st.tx('support.welcome', 'كيف نقدر نساعدك؟')}\n${uiText('اكتب مشكلتك وسيتم توصيلك بأحد مشرفي الدعم الفني.')}')
                            : SupportMessages(msgs),
              ),
              SupportComposer(controller: _ctrl, sending: _sending, onSend: _send),
            ],
          ),
        );
      },
    );
  }
}
