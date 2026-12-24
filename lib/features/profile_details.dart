import '../core/ui_text.dart';
import '../core/app_icons.dart';

import '../main.dart';
import 'address_picker.dart' show AddressField;
import 'jobs/cv_pages.dart' show CvLibraryPage, CandidateDetailPage;
import 'promote.dart';
import 'shared/uib_widgets.dart';

const educationLevels = {
  'secondary': 'ثانوي',
  'diploma': 'دبلوم',
  'bachelor': 'بكالوريوس',
  'master': 'ماجستير',
  'phd': 'دكتوراه',
  'other': 'أخرى',
};

/// روابط التواصل: المفتاح، الاسم، الأيقونة، ورابط الحساب.
const socialNetworks = <(String, String, IconData, String)>[
  ('instagram', 'إنستغرام', Icons.camera_alt_rounded, 'https://instagram.com/'),
  ('snapchat', 'سناب شات', Icons.chat_bubble_rounded, 'https://snapchat.com/add/'),
  ('x', 'إكس (تويتر)', Icons.alternate_email_rounded, 'https://x.com/'),
  ('tiktok', 'تيك توك', Icons.music_note_rounded, 'https://tiktok.com/@'),
  ('youtube', 'يوتيوب', Icons.smart_display_rounded, 'https://youtube.com/@'),
  ('linkedin', 'لينكدإن', Icons.work_rounded, 'https://linkedin.com/in/'),
];

/// نسبة اكتمال الملف (لتشجيع المستخدم على إكماله).
int profileCompletion(HarajState st) {
  final d = st.myDetails;
  final checks = <bool>[
    st.avatarUrl.isNotEmpty,
    st.coverUrl.isNotEmpty,
    st.bio.trim().isNotEmpty,
    st.myGender.isNotEmpty,
    '${d['city'] ?? ''}'.isNotEmpty,
    '${d['occupation'] ?? ''}'.isNotEmpty,
    '${d['education'] ?? ''}'.isNotEmpty,
    (d['languages'] as List?)?.isNotEmpty == true,
    (d['social'] as Map?)?.isNotEmpty == true,
    st.kycStatus == KycStatus.verified,
  ];
  return (checks.where((x) => x).length * 100 / checks.length).round();
}

// ═══════════════════════ تعديل الملف الشخصي ═══════════════════════

class EditProfilePage extends StatefulWidget {
  final HarajState st;
  const EditProfilePage(this.st, {super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  HarajState get st => widget.st;
  late final Map<String, dynamic> _d = {...st.myDetails};
  late final _name = TextEditingController(text: st.userName);
  late final _bio = TextEditingController(text: st.bio);
  late final _occupation = TextEditingController(text: '${_d['occupation'] ?? ''}');
  late final _workplace = TextEditingController(text: '${_d['workplace'] ?? ''}');
  late final _specialty = TextEditingController(text: '${_d['specialty'] ?? ''}');
  late final _website = TextEditingController(text: '${_d['website'] ?? ''}');
  final _langInput = TextEditingController();
  final _interestInput = TextEditingController();
  late final Map<String, TextEditingController> _social = {
    for (final n in socialNetworks) n.$1: TextEditingController(text: '${(_d['social'] as Map?)?[n.$1] ?? ''}'),
  };
  late String _gender = st.myGender;
  late String _education = '${_d['education'] ?? ''}';
  late String _region = '${_d['region'] ?? ''}';
  late String _city = '${_d['city'] ?? ''}';
  late String _district = '${_d['district'] ?? ''}';
  late final List<String> _langs = [for (final x in (_d['languages'] as List? ?? const [])) '$x'];
  late final List<String> _interests = [for (final x in (_d['interests'] as List? ?? const [])) '$x'];
  late bool _visible = _d['visible'] != false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _bio, _occupation, _workplace, _specialty, _website, _langInput, _interestInput, ..._social.values]) {
      c.dispose();
    }
    super.dispose();
  }

  void _addTo(List<String> list, TextEditingController c, int max) {
    final v = c.text.trim();
    if (v.isEmpty || list.contains(v) || list.length >= max) return;
    setState(() => list.add(v));
    c.clear();
  }

  Future<void> _save() async {
    if (_busy) return;
    final site = _website.text.trim();
    if (site.isNotEmpty && !site.startsWith('https://')) {
      showAppSnack(context, 'رابط الموقع يجب أن يبدأ بـ https://', error: true);
      return;
    }
    final name = _name.text.trim();
    final nameChanged = name != st.userName.trim();
    // الخادم يخصم تكلفة الاسم فقط عند تغيير اسم قائم، ويعيدها إن رُفض الطلب.
    final cost = st.nameChangeCostCoins;
    if (nameChanged && name.isNotEmpty && st.userName.trim().isNotEmpty && st.liveMode && cost > 0) {
      final ok = await confirmCoinPurchase(
        context,
        st,
        title: 'تغيير الاسم إلى «$name»',
        description: 'يُرسل الطلب للإدارة، وتُعاد العملات إن رُفض.',
        cost: cost,
        icon: Icons.badge_rounded,
        confirmLabel: 'تغيير الاسم',
      );
      if (!ok || !mounted) return;
    }
    final details = <String, dynamic>{
      'occupation': _occupation.text.trim(),
      'workplace': _workplace.text.trim(),
      'education': _education,
      'specialty': _specialty.text.trim(),
      'region': _region,
      'city': _city,
      'district': _district,
      'website': site,
      'languages': _langs,
      'interests': _interests,
      'social': {for (final e in _social.entries) if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim()},
      'visible': _visible,
    };
    setState(() => _busy = true);
    try {
      await st.updateMyProfile(
        name: nameChanged ? name : null,
        bio: st.may('editBio') ? _bio.text : null,
        gender: _gender != st.myGender ? _gender : null,
        details: st.may('editBio') ? details : null,
      );
      if (!mounted) return;
      showAppSnack(context, nameChanged && st.liveMode ? 'حُفظ ملفك، وأُرسل طلب تغيير الاسم للإدارة' : 'تم حفظ ملفك الشخصي ✅');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showCoinError(context, st, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget section(String t, IconData icon, {String? sub}) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            SectionTitle(t, icon: icon),
            if (sub != null) Text(sub, style: context.txSub),
            const SizedBox(height: 8),
          ],
        );
    Widget chipsInput(List<String> list, TextEditingController c, String hint, int max) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: c,
              onSubmitted: (_) => _addTo(list, c, max),
              decoration: InputDecoration(hintText: hint, suffixIcon: IconButton(tooltip: 'إضافة', icon: const Icon(Icons.add_circle_rounded), onPressed: () => _addTo(list, c, max))),
            ),
            if (list.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final s in list) InputChip(label: RawText(s), onDeleted: () => setState(() => list.remove(s))),
              ]),
            ],
          ],
        );
    final pct = profileCompletion(st);
    return Scaffold(
      appBar: AppBar(title: const Text('تعديل الملف الشخصي')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: BusyButton(busy: _busy, onPressed: _save, icon: Icons.save_rounded, label: 'حفظ'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                SizedBox.square(
                  dimension: MediaQuery.textScalerOf(context).scale(52),
                  child: Stack(fit: StackFit.expand, children: [
                    CircularProgressIndicator(value: pct / 100, strokeWidth: 4, backgroundColor: p.border),
                    Center(child: Text('$pct%', style: context.txTiny.copyWith(color: p.ink))),
                  ]),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(pct >= 100 ? 'ملفك مكتمل 👏' : 'أكمل ملفك ليزيد ثقة المشترين وأصحاب العمل بك',
                      style: context.txStrong),
                ),
              ]),
            ),
          ),
          section('البيانات الأساسية', Icons.person_rounded),
          TextField(
            controller: _name,
            enabled: st.may('changeName') || st.userName.trim().isEmpty,
            maxLength: 40,
            decoration: InputDecoration(
              labelText: 'الاسم',
              helperMaxLines: 3,
              helperText: !st.liveMode
                  ? null
                  : !st.may('changeName')
                  ? 'تغيير الاسم متوقف حالياً'
                  : 'تغيير الاسم لا يُعتمد إلا بعد موافقة الإدارة'
                      '${st.nameChangeCostCoins > 0 ? '، وتكلفته ${st.nameChangeCostCoins} عملة' : ''}',
            ),
          ),
          if (st.pendingName != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InfoNote(Icons.hourglass_top_rounded, 'بانتظار الموافقة: «${st.pendingName}»', color: p.gold),
            ),
          TextField(
            controller: _bio,
            maxLength: setting('social.bioMax', 300),
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'نبذة عنك', hintText: 'مثال: معرض سيارات في الرياض'),
          ),
          const SizedBox(height: 4),
          Text('الجنس', style: context.txStrong),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'male', icon: Icon(Icons.male_rounded, color: Color(0xFF3B82F6)), label: Text('ذكر')),
              ButtonSegment(value: 'female', icon: Icon(Icons.female_rounded, color: Color(0xFFEC4899)), label: Text('أنثى')),
            ],
            emptySelectionAllowed: true,
            selected: {if (_gender.isNotEmpty) _gender},
            onSelectionChanged: (v) => setState(() => _gender = v.isEmpty ? '' : v.first),
          ),
          section('العنوان', Icons.location_on_rounded, sub: 'من القوائم: المنطقة ثم المدينة ثم الحي'),
          AddressField(
            st: st,
            label: 'عنوان السكن',
            region: _region,
            city: _city,
            district: _district,
            onPicked: (a) => setState(() {
              _region = a.region;
              _city = a.city;
              _district = a.district;
            }),
          ),
          section('العمل والتعليم', Icons.work_rounded),
          TextField(controller: _occupation, maxLength: 60, decoration: const InputDecoration(labelText: 'المهنة / المسمى', prefixIcon: Icon(Icons.badge_rounded))),
          TextField(controller: _workplace, maxLength: 80, decoration: const InputDecoration(labelText: 'جهة العمل', prefixIcon: Icon(Icons.business_rounded))),
          DropdownButtonFormField<String>(
            initialValue: educationLevels.containsKey(_education) ? _education : '',
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'المؤهل الدراسي', prefixIcon: Icon(Icons.school_rounded)),
            items: [
              const DropdownMenuItem(value: '', child: Text('— اختر —')),
              for (final e in educationLevels.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => _education = v ?? ''),
          ),
          const SizedBox(height: 12),
          TextField(controller: _specialty, maxLength: 80, decoration: const InputDecoration(labelText: 'التخصص', prefixIcon: Icon(Icons.menu_book_rounded))),
          if (st.enableJobs && st.shows('jobs.cvs'))
            Card(
              margin: const EdgeInsets.only(top: 4),
              child: ListTile(
                leading: AppIcon(Icons.description_rounded, color: p.primary),
                title: Text('سيري الذاتية (CV)', style: context.txStrong),
                subtitle: Text(st.myPublicCvId.isNotEmpty ? 'لديك سيرة ظاهرة لأصحاب العمل' : 'أضف سيرتك للتقديم على الوظائف بضغطة'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.push(context, stateRoute(st, () => CvLibraryPage(st))),
              ),
            ),
          section('اللغات والاهتمامات', Icons.translate_rounded),
          chipsInput(_langs, _langInput, 'أضف لغة (مثال: الإنجليزية)', 8),
          const SizedBox(height: 12),
          chipsInput(_interests, _interestInput, 'أضف اهتماماً (مثال: السيارات الكلاسيكية)', 12),
          section('روابط التواصل', Icons.link_rounded, sub: 'اكتب اسم المستخدم فقط بدون @'),
          for (final n in socialNetworks) ...[
            TextField(
              controller: _social[n.$1],
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: n.$2, prefixIcon: Icon(n.$3)),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _website,
            textDirection: TextDirection.ltr,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'الموقع الإلكتروني', hintText: 'https://', prefixIcon: Icon(Icons.language_rounded)),
          ),
          section('الخصوصية', Icons.lock_rounded),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _visible,
            onChanged: (v) => setState(() => _visible = v),
            title: const Text('إظهار التفاصيل للزوار'),
            subtitle: const Text('العمل والتعليم والعنوان واللغات وروابط التواصل'),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════ بطاقة «عن المستخدم» ═══════════════════════

/// بطاقة التفاصيل في الملف الشخصي (لي وللزوار).
class ProfileAboutCard extends StatelessWidget {
  final HarajState st;
  final Map<String, dynamic> details;
  final String cvId;
  final bool mine;
  final VoidCallback? onEdit;
  const ProfileAboutCard({super.key, required this.st, required this.details, this.cvId = '', this.mine = false, this.onEdit});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = details;
    String v(String k) => '${d[k] ?? ''}'.trim();
    final edu = educationLevels[v('education')] ?? '';
    final place = [v('district'), v('city'), v('region')].where((x) => x.isNotEmpty).join('، ');
    final langs = [for (final x in (d['languages'] as List? ?? const [])) '$x'];
    final interests = [for (final x in (d['interests'] as List? ?? const [])) '$x'];
    final social = d['social'] is Map ? Map<String, dynamic>.from(d['social'] as Map) : const <String, dynamic>{};
    final rows = <(IconData, String)>[
      if (v('occupation').isNotEmpty) (Icons.badge_rounded, [v('occupation'), if (v('workplace').isNotEmpty) 'في ${v('workplace')}'].join(' ')),
      if (v('occupation').isEmpty && v('workplace').isNotEmpty) (Icons.business_rounded, v('workplace')),
      if (edu.isNotEmpty || v('specialty').isNotEmpty) (Icons.school_rounded, [edu, v('specialty')].where((x) => x.isNotEmpty).join(' • ')),
      if (place.isNotEmpty) (Icons.location_on_rounded, place),
      if (langs.isNotEmpty) (Icons.translate_rounded, langs.join('، ')),
    ];
    final hasLinks = social.isNotEmpty || v('website').isNotEmpty;
    final showCv = cvId.isNotEmpty && st.enableJobs && st.enableCandidates;
    if (rows.isEmpty && !hasLinks && interests.isEmpty && !showCv) {
      if (!mine || onEdit == null) return const SizedBox.shrink();
      return Card(
        child: ListTile(
          leading: Icon(Icons.person_add_alt_rounded, color: p.primary),
          title: Text('أكمل ملفك الشخصي', style: context.txStrong),
          subtitle: const Text('أضف عملك وتعليمك وعنوانك وروابط تواصلك'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onEdit,
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text('نبذة', style: context.txCard)),
              if (mine && onEdit != null)
                IconButton(tooltip: 'تعديل', onPressed: onEdit, icon: Icon(Icons.edit_rounded, size: 15, color: p.primary)),
            ]),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: IconLine(r.$1, r.$2, style: context.txBody, raw: true),
              ),
            if (interests.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final x in interests) TagChip(x, color: p.primary, raw: true),
              ]),
            ],
            if (hasLinks || showCv) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 4, children: [
                if (showCv)
                  ActionChip(
                    avatar: Icon(Icons.description_rounded, size: 16, color: p.primary),
                    label: const Text('السيرة الذاتية'),
                    onPressed: () => Navigator.push(context, stateRoute(st, () => CandidateDetailPage(st, id: cvId))),
                  ),
                for (final n in socialNetworks)
                  if ('${social[n.$1] ?? ''}'.isNotEmpty)
                    ActionChip(
                      avatar: Icon(n.$3, size: 16),
                      label: Text(n.$2),
                      onPressed: () => openExternal(context, '${n.$4}${social[n.$1]}'),
                    ),
                if (v('website').startsWith('https://'))
                  ActionChip(
                    avatar: const Icon(Icons.language_rounded, size: 16),
                    label: const Text('الموقع'),
                    onPressed: () => openExternal(context, v('website')),
                  ),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}
