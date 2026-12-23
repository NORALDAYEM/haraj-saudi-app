import 'dart:async';
import 'dart:convert';

import '../core/ui_text.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';
import 'shared/uia_widgets.dart';
import 'shared/uic_widgets.dart';

const _kGuestTickets = 'guest_support_tickets';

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

/// الدعم الفني للزوار: بلاغ جديد برقم تواصل ونوع المشكلة، ومتابعة التذاكر السابقة.
class GuestSupportPage extends StatefulWidget {
  final HarajState st;
  const GuestSupportPage(this.st, {super.key});

  @override
  State<GuestSupportPage> createState() => _GuestSupportPageState();
}

class _GuestSupportPageState extends State<GuestSupportPage> {
  /// null: لم تُقرأ من الجهاز بعد.
  List<Map<String, dynamic>>? _saved;
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _text = TextEditingController();
  final _lookNumber = TextEditingController();
  final _lookPhone = TextEditingController();
  String? _category;
  bool _sending = false;
  bool _looking = false;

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
    setState(() => _looking = true);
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
      final list = [entry, ...?_saved?.where((e) => e['id'] != entry['id'])];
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
      if (mounted) setState(() => _looking = false);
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
        'subject': widget.st.control.optionLabel('support.categories', _category ?? ''),
        'at': DateTime.now().toIso8601String(),
      };
      final list = [entry, ...?_saved];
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
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('تذاكر الدعم'),
          bottom: const TabBar(tabs: [Tab(text: 'بلاغ جديد'), Tab(text: 'متابعة تذكرة')]),
        ),
        body: TabBarView(children: [_newTicket(), _followUp()]),
      ),
    );
  }

  Widget _newTicket() => ListView(
        key: const PageStorageKey('ticket-new'),
        padding: const EdgeInsets.all(16),
        children: [
          const SupportHeader('فريق الدعم هنا لمساعدتك حتى لو لم يكن لديك حساب. اكتب رقم تواصل ونوع المشكلة، وتابع تذكرتك من هنا.'),
          const SectionTitle('نوع المشكلة'),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final o in widget.st.control.activeOptions('support.categories'))
                PickChip(
                  icon: _categoryIcons[o.id] ?? Icons.help_center_rounded,
                  label: o.label,
                  selected: _category == o.id,
                  onSelected: (_) => setState(() => _category = o.id),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            maxLength: 60,
            decoration: const InputDecoration(
                labelText: 'الاسم (اختياري)', counterText: '', prefixIcon: Icon(Icons.person_outline_rounded)),
          ),
          const SizedBox(height: 12),
          _phoneField(_phone),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            minLines: 3,
            maxLines: 6,
            maxLength: 1500,
            decoration: const InputDecoration(labelText: 'اشرح المشكلة', alignLabelWithHint: true),
          ),
          const SizedBox(height: 8),
          BusyButton(onPressed: _submit, busy: _sending, icon: Icons.send_rounded, label: 'إرسال البلاغ'),
        ],
      );

  Widget _phoneField(TextEditingController c) => TextField(
        controller: c,
        keyboardType: TextInputType.phone,
        textDirection: TextDirection.ltr,
        decoration: const InputDecoration(labelText: 'رقم التواصل', hintText: '05xxxxxxxx', prefixIcon: Icon(Icons.phone_rounded)),
      );

  Widget _followUp() {
    final saved = _saved;
    return ListView(
      key: const PageStorageKey('ticket-follow'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        const SectionTitle('تذاكري على هذا الجهاز'),
        if (saved == null)
          const StateView.loading()
        else if (saved.isEmpty)
          const InfoNote(Icons.confirmation_number_outlined, 'لا توجد تذاكر محفوظة هنا. ابحث عن تذكرتك برقمها ورقم التواصل المسجل فيها.')
        else
          MenuCard([
            for (final e in saved)
              MenuRow(Icons.confirmation_number_rounded, e['subject']?.toString() ?? 'تذكرة دعم',
                  () => Navigator.push(context, stateRoute(widget.st, () => GuestTicketPage(widget.st, entry: e))),
                  color: context.palette.gold, subtitle: 'رقم التذكرة: ${e['number'] ?? e['id']}'),
          ]),
        const SectionTitle('متابعة تذكرة برقمها'),
        TextField(
          controller: _lookNumber,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'رقم التذكرة', prefixIcon: Icon(Icons.confirmation_number_rounded)),
        ),
        const SizedBox(height: 12),
        _phoneField(_lookPhone),
        const SizedBox(height: 12),
        BusyButton(onPressed: _lookup, busy: _looking, icon: Icons.manage_search_rounded, label: 'بحث عن التذكرة'),
      ],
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
      if (mounted) {
        setState(() {
          _t = Map<String, dynamic>.from(d['ticket'] as Map);
          _error = null;
        });
      }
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
      appBar: AppBar(title: Text(widget.entry['subject']?.toString() ?? 'تذكرة دعم')),
      body: t == null
          ? _error == null
              ? const StateView.loading()
              : StateView.error(_error!, () {
                  setState(() => _error = null);
                  _load();
                })
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: InfoNote(
                    status == 'closed' ? Icons.check_circle_outline_rounded : Icons.confirmation_number_rounded,
                    'رقم التذكرة: ${t['number'] ?? widget.entry['number'] ?? widget.entry['id']}\n${uiText(statusText)}',
                    color: status == 'closed' ? p.muted : status == 'open' ? p.success : p.gold,
                  ),
                ),
                Expanded(child: SupportMessages(msgs)),
                if (status != 'closed') SupportComposer(controller: _msg, sending: _sending, onSend: _send),
              ],
            ),
    );
  }
}
