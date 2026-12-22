import 'dart:async';
import 'dart:convert';

import '../core/ui_text.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';

const _kGuestTickets = 'guest_support_tickets';

const supportCategories = <String, String>{
  'account': 'مشكلة في الحساب أو الدخول',
  'payment': 'الدفع والعملات',
  'listing': 'الإعلانات',
  'fraud': 'بلاغ احتيال أو مخالفة',
  'shipping': 'الشحن والتوصيل',
  'technical': 'مشكلة تقنية في التطبيق',
  'other': 'أخرى',
};

const _categoryIcons = <String, IconData>{
  'account': Icons.manage_accounts_rounded,
  'payment': Icons.payments_rounded,
  'listing': Icons.storefront_rounded,
  'fraud': Icons.gpp_maybe_rounded,
  'shipping': Icons.local_shipping_rounded,
  'technical': Icons.build_circle_rounded,
  'other': Icons.help_center_rounded,
};

/// تذاكر الزائر محفوظة على جهازه (رقم التذكرة + رمز المتابعة).
Future<List<Map<String, dynamic>>> _loadSaved() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kGuestTickets);
    if (raw == null) return [];
    return (jsonDecode(raw) as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  } catch (_) {
    return [];
  }
}

Future<void> _saveAll(List<Map<String, dynamic>> list) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_kGuestTickets, jsonEncode(list.take(30).toList()));
}

/// زر الدعم الفني بشكل شخص يرتدي سماعة (يظهر في شاشة الدخول).
class SupportHeadsetButton extends StatefulWidget {
  final HarajState st;
  const SupportHeadsetButton(this.st, {super.key});

  @override
  State<SupportHeadsetButton> createState() => _SupportHeadsetButtonState();
}

class _SupportHeadsetButtonState extends State<SupportHeadsetButton> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: 'الدعم الفني',
      child: GestureDetector(
        onTap: () => Navigator.push(context, stateRoute(widget.st, () => GuestSupportPage(widget.st))),
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, child) => Container(
            padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              gradient: LinearGradient(colors: [p.primaryDark, p.primary]),
              border: Border.all(color: p.gold, width: 1.4),
              boxShadow: [
                BoxShadow(
                  color: p.gold.withValues(alpha: 0.25 + 0.3 * _pulse.value),
                  blurRadius: 10 + 8 * _pulse.value,
                ),
              ],
            ),
            child: child,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: Icon(Icons.support_agent_rounded, color: p.primary, size: 26),
              ),
              const SizedBox(width: 6),
              const Text('الدعم الفني',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12.5)),
            ],
          ),
        ),
      ),
    );
  }
}

/// الدعم الفني للزوار: بلاغ جديد برقم تواصل ونوع المشكلة، ومتابعة التذاكر السابقة.
class GuestSupportPage extends StatefulWidget {
  final HarajState st;
  const GuestSupportPage(this.st, {super.key});

  @override
  State<GuestSupportPage> createState() => _GuestSupportPageState();
}

class _GuestSupportPageState extends State<GuestSupportPage> {
  List<Map<String, dynamic>> _saved = const [];
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _text = TextEditingController();
  final _lookNumber = TextEditingController();
  final _lookPhone = TextEditingController();
  String? _category;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    if (widget.st.userName.isNotEmpty && widget.st.userName != 'أحمد الشمري') _name.text = widget.st.userName;
    // المستخدم المسجل: رقم التواصل هو رقم جواله تلقائياً.
    if (widget.st.canSyncWithServer && widget.st.userPhone.startsWith('+')) _phone.text = widget.st.userPhone;
    _loadSaved().then((v) {
      if (mounted) setState(() => _saved = v);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _text.dispose();
    _lookNumber.dispose();
    _lookPhone.dispose();
    super.dispose();
  }

  /// متابعة تذكرة من أي جهاز برقمها ورقم التواصل المسجل فيها.
  Future<void> _lookup() async {
    FocusScope.of(context).unfocus();
    final number = normalizeDigits(_lookNumber.text).replaceAll(RegExp(r'[^\d]'), '');
    if (number.isEmpty || normalizeDigits(_lookPhone.text).replaceAll(RegExp(r'[^\d]'), '').length < 7) {
      showAppSnack(context, 'اكتب رقم التذكرة ورقم التواصل', error: true);
      return;
    }
    setState(() => _sending = true);
    try {
      final data = await widget.st.api.post('/api/support/guest/lookup', {
        'number': number,
        'phone': normalizeDigits(_lookPhone.text),
      });
      final t = Map<String, dynamic>.from(data['ticket'] as Map);
      final entry = {
        'id': t['id'],
        'number': t['number'],
        'token': data['token'],
        'subject': t['categoryLabel']?.toString().isNotEmpty == true ? t['categoryLabel'] : 'تذكرة دعم',
        'at': DateTime.now().toIso8601String(),
      };
      final list = [entry, ..._saved.where((e) => e['id'] != entry['id'])];
      await _saveAll(list);
      if (!mounted) return;
      setState(() => _saved = list);
      await Navigator.push(context, stateRoute(widget.st, () => GuestTicketPage(widget.st, entry: entry)));
    } catch (e) {
      if (mounted) {
        showAppSnack(context, e is ApiException && e.code == 'NOT_FOUND' ? 'لم نجد تذكرة بهذا الرقم ورقم التواصل' : friendlyError(e),
            error: true);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_category == null) {
      showAppSnack(context, 'اختر نوع المشكلة', error: true);
      return;
    }
    if (normalizeDigits(_phone.text).replaceAll(RegExp(r'[^\d]'), '').length < 7) {
      showAppSnack(context, 'اكتب رقم تواصل صحيح', error: true);
      return;
    }
    if (_text.text.trim().length < 5) {
      showAppSnack(context, 'اشرح المشكلة باختصار', error: true);
      return;
    }
    setState(() => _sending = true);
    try {
      final data = await widget.st.api.post('/api/support/guest', {
        'name': _name.text.trim(),
        'phone': normalizeDigits(_phone.text),
        'category': _category,
        'text': _text.text.trim(),
      });
      final t = Map<String, dynamic>.from(data['ticket'] as Map);
      final entry = {
        'id': t['id'],
        'number': t['number'],
        'token': data['token'],
        'subject': supportCategories[_category] ?? '',
        'at': DateTime.now().toIso8601String(),
      };
      final list = [entry, ..._saved];
      await _saveAll(list);
      if (!mounted) return;
      setState(() {
        _saved = list;
        _text.clear();
        _category = null;
      });
      await Navigator.push(context, stateRoute(widget.st, () => GuestTicketPage(widget.st, entry: entry)));
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(title: const Text('الدعم الفني')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(colors: [p.primaryDark, p.primary]),
              border: Border.all(color: p.gold.withValues(alpha: 0.7)),
            ),
            child: const Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: Colors.white,
                  child: Icon(Icons.support_agent_rounded, size: 34, color: Color(0xFF065F46)),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'فريق الدعم هنا لمساعدتك حتى لو لم يكن لديك حساب. اكتب رقم تواصل ونوع المشكلة، وتابع تذكرتك من هنا.',
                    style: TextStyle(color: Colors.white, height: 1.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          if (_saved.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('تذاكري', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: p.ink)),
            const SizedBox(height: 6),
            for (final e in _saved)
              Card(
                child: ListTile(
                  leading: Icon(Icons.confirmation_number_rounded, color: p.gold),
                  title: RawText(e['subject']?.toString() ?? uiText('تذكرة دعم')!),
                  subtitle: Text('رقم التذكرة: ${e['number'] ?? e['id']}'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () => Navigator.push(context, stateRoute(widget.st, () => GuestTicketPage(widget.st, entry: e))),
                ),
              ),
          ],
          const SizedBox(height: 16),
          Text('متابعة تذكرة برقمها', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: p.ink)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _lookNumber,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'رقم التذكرة', prefixIcon: Icon(Icons.confirmation_number_rounded)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _lookPhone,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'رقم التواصل'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _sending ? null : _lookup,
            icon: const Icon(Icons.manage_search_rounded),
            label: const Text('متابعة الطلب'),
          ),
          const SizedBox(height: 16),
          Text('بلاغ جديد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: p.ink)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final c in supportCategories.entries)
                ChoiceChip(
                  avatar: Icon(_categoryIcons[c.key], size: 18),
                  label: Text(c.value),
                  selected: _category == c.key,
                  onSelected: (_) => setState(() => _category = c.key),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'الاسم (اختياري)', prefixIcon: Icon(Icons.person_outline_rounded)),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              labelText: 'رقم التواصل',
              hintText: '05xxxxxxxx',
              prefixIcon: Icon(Icons.phone_rounded),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _text,
            minLines: 3,
            maxLines: 6,
            maxLength: 1500,
            decoration: const InputDecoration(labelText: 'اشرح المشكلة', alignLabelWithHint: true),
          ),
          const SizedBox(height: 6),
          FilledButton.icon(
            onPressed: _sending ? null : _submit,
            icon: _sending
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.send_rounded),
            label: const Text('إرسال البلاغ'),
          ),
        ],
      ),
    );
  }
}

/// متابعة تذكرة زائر: الرسائل والرد، وتحديث تلقائي.
class GuestTicketPage extends StatefulWidget {
  final HarajState st;
  final Map<String, dynamic> entry;
  const GuestTicketPage(this.st, {super.key, required this.entry});

  @override
  State<GuestTicketPage> createState() => _GuestTicketPageState();
}

class _GuestTicketPageState extends State<GuestTicketPage> {
  Map<String, dynamic>? _t;
  String? _error;
  final _msg = TextEditingController();
  bool _sending = false;
  Timer? _poll;

  String get _path => '/api/support/guest/${widget.entry['id']}';
  String get _token => widget.entry['token']?.toString() ?? '';

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _msg.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final d = await widget.st.api.get('$_path?token=${Uri.encodeQueryComponent(_token)}');
      if (mounted) setState(() => _t = Map<String, dynamic>.from(d['ticket'] as Map));
    } catch (e) {
      if (mounted && !silent) setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _send() async {
    final text = _msg.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final d = await widget.st.api.post('$_path/messages', {'token': _token, 'text': text});
      _msg.clear();
      if (mounted) setState(() => _t = Map<String, dynamic>.from(d['ticket'] as Map));
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = _t;
    final msgs = (t?['messages'] as List? ?? const []).whereType<Map>().toList();
    final status = t?['status']?.toString() ?? '';
    final statusText = {'waiting': 'بانتظار مشرف الدعم', 'open': 'مشرف الدعم يتابع تذكرتك', 'closed': 'أُغلقت التذكرة'}[status] ?? '';
    return Scaffold(
      appBar: AppBar(title: RawText(widget.entry['subject']?.toString() ?? uiText('تذكرة دعم')!)),
      body: t == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : TextButton(onPressed: _load, child: Text('$_error\nإعادة المحاولة', textAlign: TextAlign.center)),
            )
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  color: (status == 'closed' ? p.muted : p.gold).withValues(alpha: 0.14),
                  child: Text('رقم التذكرة: ${t['number'] ?? widget.entry['number'] ?? widget.entry['id']} • $statusText',
                      style: TextStyle(fontWeight: FontWeight.w700, color: p.ink, fontSize: 12.5)),
                ),
                Expanded(
                  child: ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(12),
                    itemCount: msgs.length,
                    itemBuilder: (context, i) {
                      final m = msgs[msgs.length - 1 - i];
                      final from = m['from']?.toString();
                      if (from == 'system') {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: RawText(m['text']?.toString() ?? '',
                              textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12)),
                        );
                      }
                      final mine = from == 'user';
                      return Align(
                        alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.75),
                          decoration: BoxDecoration(
                            color: mine ? p.primary : p.card,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (!mine)
                                RawText(m['agentName']?.toString() ?? uiText('الدعم الفني')!,
                                    style: TextStyle(fontSize: 11, color: p.gold, fontWeight: FontWeight.w800)),
                              RawText(m['text']?.toString() ?? '', style: TextStyle(color: mine ? Colors.white : p.ink)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (status != 'closed')
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _msg,
                              minLines: 1,
                              maxLines: 4,
                              decoration: const InputDecoration(hintText: 'اكتب رسالتك'),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton.filled(
                            onPressed: _sending ? null : _send,
                            icon: const Icon(Icons.send_rounded),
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
