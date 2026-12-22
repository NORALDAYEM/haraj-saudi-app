import 'package:flutter/material.dart';

import '../session.dart';
import '../ui.dart';

// ─────────────────────────── تشغيل وإيقاف الخصائص ───────────────────────────

/// تشغيل وإيقاف كل خاصية في تطبيق المستخدمين، مجمّعة حسب القسم، مع حدودها الرقمية.
class FeaturesPage extends StatelessWidget {
  final AdminSession session;
  const FeaturesPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/overview'),
      builder: (context, d, reload) =>
          _FeaturesView(key: ValueKey(d.hashCode), session: session, config: asMap(d['appConfig']), onSaved: reload),
    );
  }
}

class _Flag {
  final String key;
  final String label;
  final String hint;
  final IconData icon;
  const _Flag(this.key, this.label, this.hint, this.icon);
}

class _Num {
  final String key;
  final String label;
  final int min;
  final int max;
  const _Num(this.key, this.label, this.min, this.max);
}

const _groups = <String, List<_Flag>>{
  'السوق والإعلانات': [
    _Flag('enableAuctions', 'المزادات', 'إظهار المزادات والمزايدة', Icons.gavel_rounded),
    _Flag('enableRentals', 'الإيجار والحجز', 'إعلانات الإيجار اليومي والشهري', Icons.key_rounded),
    _Flag('listingsPaid', 'نشر الإعلانات بالعملات', 'إيقافه يجعل النشر مجانياً', Icons.paid_rounded),
    _Flag('enableComments', 'التعليقات على الإعلانات', 'إيقافه يمنع إضافة تعليقات جديدة', Icons.mode_comment_rounded),
    _Flag('enableReactions', 'التفاعلات (الوجوه التعبيرية)', 'على الإعلانات والتعليقات', Icons.emoji_emotions_rounded),
  ],
  'المشاوير والتوصيل': [
    _Flag('enableShipping', 'طلب السيارات عموماً', 'المفتاح الرئيسي لكل خدمات النقل', Icons.local_shipping_rounded),
    _Flag('enableRides', 'توصيل مشوار (أسلوب أوبر)', 'اقتصادي ومريح وعائلي', Icons.local_taxi_rounded),
    _Flag('enableParcels', 'توصيل الطرود', 'بالصور والإفصاح وكودي الاستلام والتسليم', Icons.inventory_2_rounded),
    _Flag('enableLiveTracking', 'مشاركة الموقع المباشر', 'خيار للمستخدمين في حسابهم', Icons.my_location_rounded),
    _Flag('mapsUseGoogle', 'السماح بخرائط Google', 'عند وجود مفتاحها (اختيار المزوّد من «الخرائط والمواقع»)', Icons.map_rounded),
  ],
  'التواصل الاجتماعي': [
    _Flag('enableFriendRequests', 'طلبات الصداقة', 'الإضافة والقبول', Icons.person_add_alt_1_rounded),
    _Flag('enableDirectChats', 'المراسلة الخاصة بين الأصدقاء', 'بدون إعلان', Icons.chat_rounded),
    _Flag('enablePokes', 'النكز', 'تنبيه لطيف بين المستخدمين', Icons.waving_hand_rounded),
    _Flag('notificationSound', 'نغمة حراج للإشعارات', 'بدلاً من نغمة الجوال الافتراضية', Icons.music_note_rounded),
  ],
  'المتاجر والوظائف': [
    _Flag('enableCosmeticStore', 'متجر زينة البروفايل', 'الإطارات والأسماء والعلامات والغلاف', Icons.auto_awesome_rounded),
    _Flag('enableIdStore', 'متجر الأرقام المميزة (ID)', 'شراء الأرقام المميزة', Icons.tag_rounded),
    _Flag('enableJobs', 'قسم الوظائف', 'نشر الوظائف والتقديم عليها', Icons.work_rounded),
    _Flag('enableCandidates', 'ابحث عن موظف (المرشحون)', 'السير الذاتية العامة ودعوة المرشحين', Icons.person_search_rounded),
    _Flag('enablePayPal', 'شحن العملات عبر PayPal', 'شراء الباقات', Icons.account_balance_wallet_rounded),
    _Flag('paypalCardFirst', 'الدفع بالبطاقة مباشرة', 'صفحة PayPal تفتح على إدخال الفيزا بدل تسجيل الدخول', Icons.credit_card_rounded),
  ],
  'الحساب والأمان': [
    _Flag('passwordLogin', 'الدخول بكلمة المرور', 'بعد أول تحقق برسالة SMS', Icons.password_rounded),
    _Flag('kycEnabled', 'توثيق الهوية', 'العلامة الزرقاء', Icons.verified_user_rounded),
    _Flag('requireKycToBid', 'اشتراط التوثيق للمزايدة', 'المزايدة للموثقين فقط', Icons.shield_rounded),
    _Flag('maintenanceMode', 'وضع الصيانة', 'يوقف التطبيق مؤقتاً للمستخدمين', Icons.construction_rounded),
  ],
};

const _numbers = <_Num>[
  _Num('jobPostCostCoins', 'سعر نشر وظيفة (عملة، 0 = مجاني)', 0, 100000),
  _Num('jobExpiryDays', 'مدة ظهور الوظيفة (يوم)', 1, 365),
  _Num('maxJobsPerUser', 'أقصى عدد وظائف نشطة للمستخدم', 1, 500),
  _Num('maxCvsPerUser', 'أقصى عدد سير ذاتية محفوظة للمستخدم', 1, 20),
  _Num('rideSearchTimeoutSec', 'مهلة البحث عن كابتن قبل التنبيه (ثانية)', 30, 1800),
];

class _FeaturesView extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> config;
  final VoidCallback onSaved;
  const _FeaturesView({super.key, required this.session, required this.config, required this.onSaved});

  @override
  State<_FeaturesView> createState() => _FeaturesViewState();
}

class _FeaturesViewState extends State<_FeaturesView> {
  late final Map<String, bool> _flags = {
    for (final g in _groups.values)
      for (final f in g) f.key: widget.config[f.key] is bool ? widget.config[f.key] as bool : f.key != 'maintenanceMode' && f.key != 'requireKycToBid',
  };
  late final Map<String, TextEditingController> _nums = {
    for (final n in _numbers) n.key: TextEditingController(text: '${widget.config[n.key] ?? ''}'),
  };
  final _q = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _nums.values) {
      c.dispose();
    }
    _q.dispose();
    super.dispose();
  }

  Map<String, dynamic> get _changes {
    final out = <String, dynamic>{};
    for (final e in _flags.entries) {
      final before = widget.config[e.key];
      if (before != e.value) out[e.key] = e.value;
    }
    for (final n in _numbers) {
      final v = int.tryParse(_nums[n.key]!.text.trim());
      if (v != null && v != widget.config[n.key]) out[n.key] = v;
    }
    return out;
  }

  Future<void> _save() async {
    for (final n in _numbers) {
      final v = int.tryParse(_nums[n.key]!.text.trim());
      if (v == null || v < n.min || v > n.max) {
        showMsg(context, '${n.label}: من ${n.min} إلى ${n.max}', error: true);
        return;
      }
    }
    final body = _changes;
    if (body.isEmpty) {
      showMsg(context, 'لا توجد تغييرات');
      return;
    }
    if (body['maintenanceMode'] == true &&
        !await confirm(context, 'تفعيل وضع الصيانة؟', 'سيتوقف التطبيق عن المستخدمين حتى تُطفئه.', danger: true)) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    final ok = await runAction(context, widget.session, () => widget.session.api.put('/api/admin/app-config', body),
        success: 'تم الحفظ وتطبيق التغييرات على تطبيق المستخدمين');
    if (mounted) setState(() => _saving = false);
    if (ok) widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.text.trim();
    final pending = _changes.length;
    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 100),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: const LinearGradient(colors: [Color(0xFF065F46), Color(0xFF10B981)]),
              ),
              child: const Row(children: [
                Icon(Icons.toggle_on_rounded, color: Colors.white, size: 34),
                SizedBox(width: 10),
                Expanded(
                  child: Text('شغّل أو أوقف أي خاصية في تطبيق المستخدمين. الخيار المتوقف يختفي من التطبيق ويرفضه السيرفر.',
                      style: TextStyle(color: Colors.white, height: 1.5, fontWeight: FontWeight.w700)),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _q,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'ابحث عن خاصية'),
            ),
            for (final g in _groups.entries) ...[
              if (g.value.any((f) => q.isEmpty || f.label.contains(q) || f.hint.contains(q))) ...[
                SectionHeader(g.key),
                Card(
                  child: Column(children: [
                    for (final f in g.value)
                      if (q.isEmpty || f.label.contains(q) || f.hint.contains(q))
                        SwitchListTile(
                          secondary: Icon(f.icon, color: _flags[f.key]! ? AdminColors.primary : AdminColors.muted),
                          title: Text(f.label, style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text(f.hint),
                          value: _flags[f.key]!,
                          onChanged: (v) => setState(() => _flags[f.key] = v),
                        ),
                  ]),
                ),
              ],
            ],
            if (q.isEmpty || _numbers.any((n) => n.label.contains(q))) ...[
              const SectionHeader('الحدود والأسعار'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(children: [
                    for (final n in _numbers)
                      if (q.isEmpty || n.label.contains(q))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: TextField(
                            controller: _nums[n.key],
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(labelText: n.label, helperText: 'من ${n.min} إلى ${n.max}'),
                          ),
                        ),
                  ]),
                ),
              ),
            ],
          ],
        ),
        Positioned(
          left: 14,
          right: 14,
          bottom: 14,
          child: SafeArea(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.save_rounded),
              label: Text(pending == 0 ? 'حفظ' : 'حفظ $pending تغيير'),
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────── الرسائل المنبثقة ───────────────────────────

/// الرسائل التي تظهر للمستخدمين (تم الحفظ، أُلغي طلب الصداقة، الأخطاء...):
/// تعديل نص أي رسالة، إيقافها، وطريقة ظهورها (المكان والمدة والأنواع).
class PopupMessagesPage extends StatelessWidget {
  final AdminSession session;
  const PopupMessagesPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/messages'),
      builder: (context, d, reload) => _MessagesView(key: ValueKey(d.hashCode), session: session, data: d, onReload: reload),
    );
  }
}

class _MessagesView extends StatefulWidget {
  final AdminSession session;
  final Map<String, dynamic> data;
  final VoidCallback onReload;
  const _MessagesView({super.key, required this.session, required this.data, required this.onReload});

  @override
  State<_MessagesView> createState() => _MessagesViewState();
}

class _MessagesViewState extends State<_MessagesView> {
  late final List<Map<String, dynamic>> _all = asMapList(widget.data['messages']);
  late final Map<String, dynamic> _settings = {...asMap(widget.data['settings'])};
  final _q = TextEditingController();
  String _group = '';
  String _filter = 'all'; // all | edited | muted | error | success

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _put(Map<String, dynamic> body, String ok) async {
    final done = await runAction(context, widget.session, () => widget.session.api.put('/api/admin/messages', body), success: ok);
    if (done) widget.onReload();
  }

  Future<void> _edit(Map<String, dynamic> m) async {
    final ctrl = TextEditingController(text: (m['override'] ?? '').toString().isNotEmpty ? m['override'].toString() : m['text'].toString());
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تعديل نص الرسالة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('النص الأصلي:', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
            Text('${m['text']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            TextField(controller: ctrl, maxLines: 3, maxLength: 300, decoration: const InputDecoration(labelText: 'النص الجديد')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(ctx, ''), child: const Text('استعادة الأصلي')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('حفظ')),
        ],
      ),
    );
    ctrl.dispose();
    if (res == null || !mounted) return;
    await _put({'overrides': {m['id']: res}}, res.isEmpty ? 'عاد النص الأصلي' : 'تم تعديل الرسالة');
  }

  @override
  Widget build(BuildContext context) {
    final groups = <String>{for (final m in _all) m['group'].toString()}.toList()..sort();
    final q = _q.text.trim();
    final list = _all.where((m) {
      if (_group.isNotEmpty && m['group'] != _group) return false;
      if (q.isNotEmpty && !'${m['text']} ${m['override']}'.contains(q)) return false;
      return switch (_filter) {
        'edited' => (m['override'] ?? '').toString().isNotEmpty,
        'muted' => m['muted'] == true,
        'error' => m['kind'] == 'error',
        'success' => m['kind'] == 'success',
        _ => true,
      };
    }).toList();
    final edited = _all.where((m) => (m['override'] ?? '').toString().isNotEmpty).length;
    final muted = _all.where((m) => m['muted'] == true).length;
    bool sv(String k, bool d) => _settings[k] is bool ? _settings[k] as bool : d;
    final dur = (_settings['durationSec'] as num?)?.toDouble() ?? 3;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 30),
      children: [
        Row(children: [
          Expanded(child: StatTile(label: 'كل الرسائل', value: '${_all.length}', icon: Icons.chat_bubble_rounded)),
          const SizedBox(width: 8),
          Expanded(child: StatTile(label: 'معدّلة', value: '$edited', icon: Icons.edit_rounded, color: AdminColors.gold)),
          const SizedBox(width: 8),
          Expanded(child: StatTile(label: 'موقوفة', value: '$muted', icon: Icons.notifications_off_rounded, color: AdminColors.danger)),
        ]),
        const SectionHeader('طريقة الظهور'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'bottom', icon: Icon(Icons.vertical_align_bottom_rounded), label: Text('أسفل الشاشة')),
                    ButtonSegment(value: 'top', icon: Icon(Icons.vertical_align_top_rounded), label: Text('أعلى الشاشة')),
                  ],
                  selected: {_settings['position'] == 'top' ? 'top' : 'bottom'},
                  onSelectionChanged: (v) {
                    setState(() => _settings['position'] = v.first);
                    _put({'settings': {'position': v.first}}, 'تم الحفظ');
                  },
                ),
                const SizedBox(height: 10),
                Text('مدة الظهور: ${dur.toStringAsFixed(1)} ثانية', style: const TextStyle(fontWeight: FontWeight.w700)),
                Slider(
                  value: dur.clamp(1, 15).toDouble(),
                  min: 1,
                  max: 15,
                  divisions: 28,
                  label: dur.toStringAsFixed(1),
                  onChanged: (v) => setState(() => _settings['durationSec'] = v),
                  onChangeEnd: (v) => _put({'settings': {'durationSec': v}}, 'تم الحفظ'),
                ),
                for (final e in const {
                  'showSuccess': 'إظهار رسائل النجاح (تم الحفظ، تم الإرسال...)',
                  'showErrors': 'إظهار رسائل الأخطاء',
                  'showIcon': 'أيقونة بجانب الرسالة',
                  'floating': 'رسالة عائمة بحواف دائرية',
                }.entries)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(e.value),
                    value: sv(e.key, true),
                    onChanged: (v) {
                      setState(() => _settings[e.key] = v);
                      _put({'settings': {e.key: v}}, 'تم الحفظ');
                    },
                  ),
              ],
            ),
          ),
        ),
        SectionHeader(
          'الرسائل (${list.length})',
          trailing: TextButton.icon(
            onPressed: () async {
              if (await confirm(context, 'استعادة كل الرسائل؟', 'تعود النصوص الأصلية وتعمل كل الرسائل بالإعدادات الافتراضية.')) {
                await _put({'resetAll': true}, 'تمت الاستعادة');
              }
            },
            icon: const Icon(Icons.restore_rounded),
            label: const Text('استعادة الكل'),
          ),
        ),
        TextField(
          controller: _q,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'ابحث في نصوص الرسائل'),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final f in const {'all': 'الكل', 'success': 'نجاح', 'error': 'أخطاء', 'edited': 'معدّلة', 'muted': 'موقوفة'}.entries)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(label: Text(f.value), selected: _filter == f.key, onSelected: (_) => setState(() => _filter = f.key)),
              ),
          ]),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: _group,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'القسم'),
          items: [
            const DropdownMenuItem(value: '', child: Text('كل الأقسام')),
            for (final g in groups) DropdownMenuItem(value: g, child: Text(g, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => _group = v ?? ''),
        ),
        const SizedBox(height: 8),
        if (list.isEmpty)
          const Padding(padding: EdgeInsets.all(30), child: Center(child: Text('لا توجد رسائل مطابقة')))
        else
          for (final m in list)
            Card(
              child: ListTile(
                leading: Icon(
                  m['kind'] == 'error' ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
                  color: m['muted'] == true ? AdminColors.muted : (m['kind'] == 'error' ? AdminColors.danger : AdminColors.primary),
                ),
                title: Text(
                  (m['override'] ?? '').toString().isNotEmpty ? m['override'].toString() : m['text'].toString(),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    decoration: m['muted'] == true ? TextDecoration.lineThrough : null,
                    color: m['muted'] == true ? AdminColors.muted : null,
                  ),
                ),
                subtitle: Text(
                  [
                    m['group'].toString(),
                    if ((m['override'] ?? '').toString().isNotEmpty) 'الأصلي: ${m['text']}',
                  ].join('\n'),
                  style: const TextStyle(fontSize: 11.5),
                ),
                isThreeLine: (m['override'] ?? '').toString().isNotEmpty,
                onTap: () => _edit(m),
                trailing: Switch(
                  value: m['muted'] != true,
                  onChanged: (v) => _put({'muted': {m['id']: !v}}, v ? 'تم تشغيل الرسالة' : 'أُوقفت الرسالة'),
                ),
              ),
            ),
      ],
    );
  }
}

// ─────────────────────────── الوظائف ───────────────────────────

/// الإشراف على قسم الوظائف: البحث، الإخفاء، التمييز، والحذف.
class JobsAdminPage extends StatefulWidget {
  final AdminSession session;
  const JobsAdminPage({super.key, required this.session});

  @override
  State<JobsAdminPage> createState() => _JobsAdminPageState();
}

class _JobsAdminPageState extends State<JobsAdminPage> {
  final _key = GlobalKey<LoaderState>();
  String _status = '';
  String _q = '';
  String _kind = '';

  String get _path {
    final qs = <String, String>{if (_status.isNotEmpty) 'status': _status, if (_q.isNotEmpty) 'q': _q, if (_kind.isNotEmpty) 'kind': _kind};
    return Uri(path: '/api/admin/jobs', queryParameters: qs.isEmpty ? null : qs).toString();
  }

  Future<void> _set(Map<String, dynamic> j, Map<String, dynamic> body, String ok) async {
    if (body['status'] == 'deleted' &&
        !await confirm(context, 'حذف الوظيفة؟', '«${j['title']}» ستُحذف نهائياً من التطبيق.', danger: true)) {
      return;
    }
    if (!mounted) return;
    final done = await runAction(context, widget.session,
        () => widget.session.api.patch('/api/admin/jobs/${Uri.encodeComponent(j['id'].toString())}', body),
        success: ok);
    if (done) _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(children: [
        const TabBar(tabs: [
          Tab(icon: Icon(Icons.work_rounded, size: 20), text: 'الوظائف'),
          Tab(icon: Icon(Icons.description_rounded, size: 20), text: 'السير الذاتية'),
        ]),
        Expanded(child: TabBarView(children: [_jobsTab(context), _CvsAdminTab(session: widget.session)])),
      ]),
    );
  }

  Widget _jobsTab(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
          child: TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'ابحث بالمسمى أو الشركة'),
            onSubmitted: (v) {
              setState(() => _q = v.trim());
              _key.currentState?.reload();
            },
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            for (final k in const {'': 'كل الإعلانات', 'offer': 'وظائف شاغرة', 'seeker': 'باحثون عن عمل'}.entries)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(
                  label: Text(k.value),
                  selected: _kind == k.key,
                  onSelected: (_) {
                    setState(() => _kind = k.key);
                    _key.currentState?.reload();
                  },
                ),
              ),
            const SizedBox(width: 10),
            for (final s in const {'': 'الكل', 'active': 'نشطة', 'hidden': 'مخفية', 'closed': 'مغلقة'}.entries)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(
                  label: Text(s.value),
                  selected: _status == s.key,
                  onSelected: (_) {
                    setState(() => _status = s.key);
                    _key.currentState?.reload();
                  },
                ),
              ),
          ]),
        ),
        Expanded(
          child: Loader(
            key: _key,
            session: widget.session,
            load: () => widget.session.api.get(_path),
            builder: (context, d, reload) {
              final stats = asMap(d['stats']);
              final jobs = asMapList(d['jobs']);
              return ListView(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 30),
                children: [
                  Row(children: [
                    Expanded(child: StatTile(label: 'الوظائف', value: fmtNum(stats['total']), icon: Icons.work_rounded)),
                    const SizedBox(width: 8),
                    Expanded(child: StatTile(label: 'نشطة', value: fmtNum(stats['active']), icon: Icons.check_circle_rounded)),
                    const SizedBox(width: 8),
                    Expanded(
                        child: StatTile(label: 'طلبات التقديم', value: fmtNum(stats['applications']), icon: Icons.send_rounded, color: AdminColors.gold)),
                    const SizedBox(width: 8),
                    Expanded(child: StatTile(label: 'باحثون عن عمل', value: fmtNum(stats['seekers']), icon: Icons.person_search_rounded, color: AdminColors.info)),
                  ]),
                  const SizedBox(height: 10),
                  if (jobs.isEmpty)
                    const Padding(padding: EdgeInsets.all(30), child: Center(child: Text('لا توجد وظائف')))
                  else
                    for (final j in jobs)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Expanded(
                                  child: Text('${j['title']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                                ),
                                if (j['kind'] == 'seeker') const Pill('باحث عن عمل', color: AdminColors.info),
                                const SizedBox(width: 4),
                                if (j['featured'] == true) const Pill('مميزة', color: AdminColors.gold),
                                const SizedBox(width: 4),
                                Pill(
                                  switch (j['rawStatus']) { 'hidden' => 'مخفية', 'closed' => 'مغلقة', _ => j['status'] == 'expired' ? 'منتهية' : 'نشطة' },
                                  color: j['rawStatus'] == 'hidden' ? AdminColors.danger : AdminColors.primary,
                                ),
                              ]),
                              Text('${j['company']} • ${j['categoryLabel']} • ${j['typeLabel']} • ${j['city']}',
                                  style: const TextStyle(color: AdminColors.muted, fontSize: 12.5)),
                              Text(
                                  'صاحب العمل: ${asMap(j['employer'])['name']} (${j['employerPhone']}) • ${j['applicants']} متقدم • ${j['views']} مشاهدة • ${fmtDate(j['createdAt'])}',
                                  style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
                              const SizedBox(height: 6),
                              Text('${j['description']}', maxLines: 3, overflow: TextOverflow.ellipsis),
                              const SizedBox(height: 6),
                              Wrap(spacing: 6, runSpacing: 6, children: [
                                if (j['rawStatus'] != 'hidden')
                                  ActionChip(
                                    avatar: const Icon(Icons.visibility_off_rounded, size: 16),
                                    label: const Text('إخفاء'),
                                    onPressed: () => _set(j, {'status': 'hidden'}, 'أُخفيت الوظيفة وأُشعر صاحبها'),
                                  )
                                else
                                  ActionChip(
                                    avatar: const Icon(Icons.visibility_rounded, size: 16),
                                    label: const Text('إظهار'),
                                    onPressed: () => _set(j, {'status': 'active'}, 'أُعيد إظهار الوظيفة'),
                                  ),
                                ActionChip(
                                  avatar: Icon(j['featured'] == true ? Icons.star_outline_rounded : Icons.star_rounded, size: 16),
                                  label: Text(j['featured'] == true ? 'إلغاء التمييز' : 'تمييز'),
                                  onPressed: () => _set(j, {'featured': j['featured'] != true}, 'تم'),
                                ),
                                ActionChip(
                                  avatar: const Icon(Icons.delete_rounded, size: 16, color: AdminColors.danger),
                                  label: const Text('حذف'),
                                  onPressed: () => _set(j, {'status': 'deleted'}, 'حُذفت الوظيفة'),
                                ),
                              ]),
                            ],
                          ),
                        ),
                      ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// السير الذاتية: العامة (الظاهرة لأصحاب العمل) والكل، مع إخفاء المخالفة.
class _CvsAdminTab extends StatefulWidget {
  final AdminSession session;
  const _CvsAdminTab({required this.session});

  @override
  State<_CvsAdminTab> createState() => _CvsAdminTabState();
}

class _CvsAdminTabState extends State<_CvsAdminTab> {
  final _key = GlobalKey<LoaderState>();
  bool _onlyPublic = true;
  String _q = '';

  String get _path {
    final qs = <String, String>{if (_onlyPublic) 'public': '1', if (_q.isNotEmpty) 'q': _q};
    return Uri(path: '/api/admin/cvs', queryParameters: qs.isEmpty ? null : qs).toString();
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
        child: TextField(
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'ابحث بالاسم أو المهارة أو المدينة'),
          onSubmitted: (v) {
            setState(() => _q = v.trim());
            _key.currentState?.reload();
          },
        ),
      ),
      SwitchListTile(
        dense: true,
        title: const Text('الظاهرة لأصحاب العمل فقط'),
        value: _onlyPublic,
        onChanged: (v) {
          setState(() => _onlyPublic = v);
          _key.currentState?.reload();
        },
      ),
      Expanded(
        child: Loader(
          key: _key,
          session: widget.session,
          load: () => widget.session.api.get(_path),
          builder: (context, d, reload) {
            final cvs = asMapList(d['cvs']);
            return ListView(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 30),
              children: [
                Row(children: [
                  Expanded(child: StatTile(label: 'كل السير', value: fmtNum(d['total']), icon: Icons.description_rounded)),
                  const SizedBox(width: 8),
                  Expanded(child: StatTile(label: 'المعروضة', value: fmtNum(cvs.length), icon: Icons.filter_list_rounded, color: AdminColors.info)),
                ]),
                const SizedBox(height: 10),
                if (cvs.isEmpty)
                  const Padding(padding: EdgeInsets.all(30), child: Center(child: Text('لا توجد سير ذاتية')))
                else
                  for (final c in cvs)
                    Card(
                      child: ListTile(
                        title: Text('${c['fullName']} — ${c['headline']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text(
                          '${c['categoryLabel']} • ${c['experienceLabel']} • ${c['city']}\nالحساب: ${c['userName']} • ${fmtDate(c['updatedAt'])}',
                          style: const TextStyle(color: AdminColors.muted, fontSize: 12),
                        ),
                        isThreeLine: true,
                        trailing: c['public'] == true
                            ? IconButton(
                                tooltip: 'إخفاء عن أصحاب العمل',
                                icon: const Icon(Icons.visibility_off_rounded, color: AdminColors.danger),
                                onPressed: () async {
                                  if (!await confirm(context, 'إخفاء السيرة؟', 'لن تظهر لأصحاب العمل، وسيُشعر صاحبها.', danger: true)) return;
                                  if (!context.mounted) return;
                                  final ok = await runAction(context, widget.session,
                                      () => widget.session.api.patch('/api/admin/cvs/${Uri.encodeComponent('${c['id']}')}', {'public': false}),
                                      success: 'أُخفيت السيرة');
                                  if (ok) reload();
                                },
                              )
                            : const Pill('خاصة', color: AdminColors.muted),
                      ),
                    ),
              ],
            );
          },
        ),
      ),
    ]);
  }
}

// ─────────────────────────── الخرائط والمواقع ───────────────────────────

/// مزوّد الخرائط: Google أو TomTom أو OpenStreetMap المجانية، مع حالة المفاتيح.
class MapsAdminPage extends StatelessWidget {
  final AdminSession session;
  const MapsAdminPage({super.key, required this.session});

  static const _names = {'google': 'Google', 'tomtom': 'TomTom', 'osm': 'OpenStreetMap (مجانية)'};

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      load: () => session.api.get('/api/admin/maps'),
      builder: (context, d, reload) {
        final hasKey = d['hasKey'] == true;
        final hasTomTom = d['hasTomTom'] == true;
        final provider = (d['provider'] ?? 'osm').toString();
        final choice = (d['choice'] ?? 'auto').toString();
        final error = (d['error'] ?? '').toString();
        Future<void> setProvider(String v) async {
          final done = await runAction(context, session, () => session.api.put('/api/admin/maps', {'provider': v}),
              success: 'تم حفظ مزوّد الخرائط');
          if (done) reload();
        }

        Widget option(String value, String title, String sub, IconData icon, {bool enabled = true}) => RadioListTile<String>(
              value: value,
              groupValue: choice,
              onChanged: enabled ? (v) => setProvider(v ?? 'auto') : null,
              secondary: Icon(icon),
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(sub, style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
            );
        Widget step(String n, String t) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(radius: 10, backgroundColor: AdminColors.primary.withValues(alpha: 0.2), child: Text(n, style: const TextStyle(fontSize: 11, color: AdminColors.primary))),
                const SizedBox(width: 8),
                Expanded(child: Text(t, style: const TextStyle(height: 1.45))),
              ]),
            );
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(children: [
              Expanded(
                child: StatTile(
                  label: 'المزوّد الذي يعمل الآن',
                  value: _names[provider] ?? provider,
                  icon: Icons.map_rounded,
                  color: provider == 'osm' ? AdminColors.info : AdminColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: StatTile(
                  label: 'القمر الصناعي',
                  value: d['satellite'] == true ? 'يعمل' : '—',
                  icon: Icons.satellite_alt_rounded,
                  color: d['satellite'] == true ? AdminColors.primary : AdminColors.muted,
                ),
              ),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: StatTile(label: 'مفتاح TomTom', value: hasTomTom ? 'مضاف' : 'غير مضاف', icon: Icons.key_rounded,
                    color: hasTomTom ? AdminColors.primary : AdminColors.gold),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: StatTile(label: 'مفتاح Google', value: hasKey ? 'مضاف' : 'غير مضاف', icon: Icons.key_rounded,
                    color: hasKey ? AdminColors.primary : AdminColors.muted),
              ),
            ]),
            if (error.isNotEmpty) ...[
              const SizedBox(height: 12),
              Card(
                color: AdminColors.danger.withValues(alpha: 0.12),
                child: ListTile(leading: const Icon(Icons.error_outline_rounded, color: AdminColors.danger), title: Text(error)),
              ),
            ],
            const SizedBox(height: 12),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 0, 4, 6),
              child: Text('مزوّد الخرائط', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
            Card(
              child: Column(children: [
                option('auto', 'تلقائي', 'Google إن وُجد مفتاحها، ثم TomTom، ثم المجانية', Icons.auto_mode_rounded),
                option('tomtom', 'TomTom', hasTomTom ? 'خرائط وقمر صناعي وبحث — مناسب للأفراد' : 'أضف مفتاح TomTom أولاً من «المفاتيح والربط»',
                    Icons.public_rounded,
                    enabled: hasTomTom),
                option('google', 'Google', hasKey ? 'خرائط وقمر صناعي وبحث Google' : 'يحتاج مفتاح Google (حساب فوترة عبر CNTXT في السعودية)',
                    Icons.travel_explore_rounded,
                    enabled: hasKey),
                option('osm', 'OpenStreetMap (مجانية)', 'بدون مفتاح وبدون قمر صناعي', Icons.layers_rounded),
              ]),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.cleaning_services_rounded),
                title: const Text('مسح نتائج البحث والعناوين المخزنة'),
                subtitle: Text('مخزن الآن: ${d['cached'] ?? 0} نتيجة'),
                onTap: () async {
                  final done = await runAction(context, session, () => session.api.put('/api/admin/maps', {'clearCache': true}),
                      success: 'تم مسح النتائج المخزنة');
                  if (done) reload();
                },
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('مفتاح TomTom (للأفراد، بدون بطاقة)', style: TextStyle(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  step('1', 'افتح developer.tomtom.com واضغط Register وسجّل ببريدك ثم فعّل الحساب من رسالة البريد.'),
                  step('2', 'من Dashboard افتح Keys — ستجد مفتاحاً جاهزاً، أو أنشئ مفتاحاً جديداً.'),
                  step('3', 'انسخ المفتاح وأدخله في «المفاتيح والربط» ← «مفتاح TomTom» ثم احفظ (سيُطلب تأكيد كلمة المرور).'),
                  step('4', 'ارجع هنا واختر TomTom أو «تلقائي»، وتأكد أن المزوّد الذي يعمل الآن أصبح TomTom.'),
                ]),
              ),
            ),
          ],
        );
      },
    );
  }
}
