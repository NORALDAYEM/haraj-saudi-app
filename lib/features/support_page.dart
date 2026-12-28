import 'dart:async';

import '../core/ui_text.dart';

import '../main.dart';
import 'requests_pages.dart';
import 'shared/uia_widgets.dart';
import 'shared/uic_widgets.dart';

/// دردشة الدعم الفني: تبقى «بانتظار مشرف» حتى يستلمها أحد فريق الدعم.
class SupportChatPage extends StatefulWidget {
  final HarajState st;

  /// محادثة عن طلب أو إعلان محدد، أو محادثة سابقة بمعرّفها [ticketId].
  final String refKind, refId, title, ticketId;
  const SupportChatPage(this.st, {super.key, this.refKind = '', this.refId = '', this.title = '', this.ticketId = ''});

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
    if (_own) widget.st.supportTicket = null;
    _refresh();
    _timer = Timer.periodic(Duration(seconds: setting('client.supportPollSec', 8)), (_) => _refresh(silent: true));
  }

  /// محادثة بعينها لا تبقى مكان المحادثة العامة بعد إغلاق الصفحة.
  bool get _own => widget.refKind.isNotEmpty || widget.ticketId.isNotEmpty;

  @override
  void dispose() {
    _timer?.cancel();
    if (_own) widget.st.supportTicket = null;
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
      await st.fetchSupportTicket(id: widget.ticketId, kind: widget.refKind, ref: widget.refId);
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
      await st.sendSupportMessage(text, kind: widget.refKind, ref: widget.refId);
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
              if ('${(t?['ref'] as Map?)?['title'] ?? widget.title}' case final about when about.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: IconLine(Icons.link_rounded, [if ('${t?['categoryLabel'] ?? ''}'.isNotEmpty) '${t!['categoryLabel']}', about].join(' • '), raw: true, style: context.txStrong),
                ),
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

/// محادثاتي مع الدعم: لكل طلب أو إعلان محادثته وحالتها.
class SupportTicketsPage extends StatefulWidget {
  final HarajState st;
  const SupportTicketsPage(this.st, {super.key});

  @override
  State<SupportTicketsPage> createState() => _SupportTicketsPageState();
}

class _SupportTicketsPageState extends State<SupportTicketsPage> {
  late Future<List<Map<String, dynamic>>> _list = _load();

  Future<List<Map<String, dynamic>>> _load() async =>
      [if ((await widget.st.api.get('/api/support/tickets'))['tickets'] case final List l) for (final x in l) if (x is Map) Map<String, dynamic>.from(x)];

  Future<void> _reload() async {
    final next = _load();
    setState(() => _list = next);
    await next.catchError((_) => <Map<String, dynamic>>[]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('محادثاتي مع الدعم')),
        body: FutureBuilder(
          future: _list,
          builder: (context, snap) {
            if (snap.hasError) return StateView.error(friendlyError(snap.error!), _reload);
            if (!snap.hasData) return const StateView.loading();
            final p = context.palette;
            return AppRefresh(
              onRefresh: _reload,
              child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
                if (snap.data!.isEmpty) const StateView.empty(Icons.support_agent_rounded, 'لا توجد محادثات مع الدعم بعد'),
                for (final t in snap.data!)
                  Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      leading: Icon(
                        switch ((t['ref'] as Map?)?['kind']) {
                          'cart' || 'purchase' => Icons.receipt_long_rounded,
                          'shipping' => Icons.local_shipping_rounded,
                          'listing' => Icons.storefront_rounded,
                          'coins' => Icons.monetization_on_rounded,
                          _ => Icons.support_agent_rounded,
                        },
                        color: p.primary,
                      ),
                      title: RawText('${t['subject'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txStrong),
                      subtitle: RawText([if (t['number'] != null) '#${t['number']}', if ('${t['categoryLabel'] ?? ''}'.isNotEmpty) '${t['categoryLabel']}'].join(' • '), style: context.txSub),
                      trailing: TagChip(
                        switch (t['status']) { 'closed' => 'انتهت', 'open' => 'جارية', _ => 'بالانتظار' },
                        color: switch (t['status']) { 'closed' => p.muted, 'open' => p.success, _ => p.gold },
                      ),
                      onTap: () async {
                        await Navigator.push(context, stateRoute(widget.st, () => SupportChatPage(widget.st, ticketId: '${t['id']}')));
                        if (mounted) await _reload();
                      },
                    ),
                  ),
              ]),
            );
          },
        ),
      );
}
