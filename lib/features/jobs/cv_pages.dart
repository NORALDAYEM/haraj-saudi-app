import 'package:file_picker/file_picker.dart';
import '../../core/ui_text.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../main.dart';
import '../address_picker.dart' show showAddressPicker;
import '../jobs_page.dart' show JobsMeta, jobCategoryIcon;
import '../requests_pages.dart' show ensureSignedIn;
import '../ui_kit.dart';
import '../user_profile_page.dart';

List<Map<String, dynamic>> _maps(Object? raw) =>
    (raw as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
List<String> _strings(Object? raw) => (raw as List? ?? const []).map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList();

Future<void> openCvFile(BuildContext context, String url) async {
  if (!url.startsWith('https://')) return;
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) showAppSnack(context, 'تعذر فتح الملف', error: true);
}

// ═══════════════════════ مكتبة سيري الذاتية ═══════════════════════

/// سيري الذاتية: أكثر من سيرة، واحدة افتراضية تُرفق تلقائياً عند التقديم،
/// وواحدة عامة تظهر لأصحاب العمل في «ابحث عن موظف».
class CvLibraryPage extends StatefulWidget {
  final HarajState st;
  final bool embedded;
  const CvLibraryPage(this.st, {super.key, this.embedded = false});

  @override
  State<CvLibraryPage> createState() => _CvLibraryPageState();
}

class _CvLibraryPageState extends State<CvLibraryPage> {
  List<Map<String, dynamic>> _cvs = const [];
  int _max = 5;
  bool _loading = true;
  String? _error;

  HarajState get st => widget.st;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await st.api.get('/api/me/cvs');
      if (!mounted) return;
      setState(() {
        _cvs = _maps(d['cvs']);
        _max = (d['max'] as num?)?.toInt() ?? st.maxCvsPerUser;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? cv]) async {
    if (cv == null && _cvs.length >= _max) {
      showAppSnack(context, 'الحد الأقصى $_max سير ذاتية — احذف واحدة أولاً', error: true);
      return;
    }
    final saved = await Navigator.push<bool>(context, stateRoute(st, () => CvEditorPage(st, cv: cv)));
    if (saved == true) _load();
  }

  Future<void> _patch(Map cv, Map<String, dynamic> body, String ok) async {
    try {
      await st.api.patch('/api/me/cvs/${Uri.encodeComponent(cv['id'].toString())}', body);
      if (mounted) showAppSnack(context, ok);
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _delete(Map cv) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف السيرة؟'),
        content: Text('ستُحذف «${cv['title']}» نهائياً. الطلبات التي أرسلتها سابقاً تبقى بنسختها.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await st.api.delete('/api/me/cvs/${Uri.encodeComponent(cv['id'].toString())}');
      if (mounted) showAppSnack(context, 'حُذفت السيرة');
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
            ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_error!, style: TextStyle(color: p.muted)),
                TextButton(onPressed: _load, child: const Text('إعادة المحاولة')),
              ]))
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: p.primary.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(14)),
                      child: Row(children: [
                        Icon(Icons.info_outline_rounded, color: p.primary, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'احفظ سيرتك مرة واحدة وقدّم بها بضغطة. «الافتراضية» تُرفق تلقائياً، و«العامة» يراها أصحاب العمل في البحث عن موظفين. (${_cvs.length} من $_max)',
                            style: TextStyle(color: p.ink, fontSize: 12.5, height: 1.45),
                          ),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    if (_cvs.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        child: Column(children: [
                          Icon(Icons.description_outlined, size: 56, color: p.muted),
                          const SizedBox(height: 8),
                          Text('لم تضف سيرة ذاتية بعد', style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
                        ]),
                      ),
                    for (final c in _cvs) ...[
                      CvCard(
                        cv: c,
                        onTap: () => _edit(c),
                        trailing: PopupMenuButton<String>(
                          tooltip: 'خيارات السيرة',
                          position: PopupMenuPosition.under,
                          icon: const Icon(Icons.more_vert_rounded),
                          onSelected: (a) {
                            switch (a) {
                              case 'edit':
                                _edit(c);
                              case 'default':
                                _patch(c, {'isDefault': true}, 'أصبحت السيرة الافتراضية');
                              case 'public':
                                _patch(c, {'public': c['public'] != true},
                                    c['public'] == true ? 'لم تعد ظاهرة لأصحاب العمل' : 'سيرتك ظاهرة الآن لأصحاب العمل');
                              case 'file':
                                openCvFile(context, '${c['fileUrl']}');
                              case 'delete':
                                _delete(c);
                            }
                          },
                          itemBuilder: (_) => [
                            const PopupMenuItem(value: 'edit', child: ListTile(dense: true, leading: Icon(Icons.edit_rounded), title: Text('تعديل'))),
                            if (c['isDefault'] != true)
                              const PopupMenuItem(value: 'default', child: ListTile(dense: true, leading: Icon(Icons.check_circle_outline_rounded), title: Text('اجعلها الافتراضية'))),
                            if (st.enableCandidates)
                              PopupMenuItem(
                                value: 'public',
                                child: ListTile(
                                  dense: true,
                                  leading: Icon(c['public'] == true ? Icons.visibility_off_rounded : Icons.travel_explore_rounded),
                                  title: Text(c['public'] == true ? 'إخفاء عن أصحاب العمل' : 'إظهار لأصحاب العمل'),
                                ),
                              ),
                            if ('${c['fileUrl'] ?? ''}'.isNotEmpty)
                              const PopupMenuItem(value: 'file', child: ListTile(dense: true, leading: Icon(Icons.picture_as_pdf_rounded), title: Text('فتح ملف PDF'))),
                            const PopupMenuItem(value: 'delete', child: ListTile(dense: true, leading: Icon(Icons.delete_outline_rounded), title: Text('حذف'))),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
              );
    final fab = FloatingActionButton.extended(
      heroTag: 'cv-add',
      onPressed: () => _edit(),
      icon: const Icon(Icons.note_add_rounded),
      label: const Text('سيرة جديدة'),
    );
    if (widget.embedded) {
      return Stack(children: [
        Positioned.fill(child: body),
        PositionedDirectional(end: 16, bottom: 16, child: fab),
      ]);
    }
    return Scaffold(appBar: AppBar(title: const Text('سيري الذاتية')), floatingActionButton: fab, body: body);
  }
}

/// بطاقة سيرة مختصرة (للمكتبة وقائمة المرشحين).
class CvCard extends StatelessWidget {
  final Map<String, dynamic> cv;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool candidate;
  const CvCard({super.key, required this.cv, this.onTap, this.trailing, this.candidate = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final skills = _strings(cv['skills']);
    final city = '${cv['city'] ?? ''}';
    final exp = '${cv['experienceLabel'] ?? ''}';
    final salary = (cv['expectedSalary'] as num?)?.toInt() ?? 0;
    Widget tag(String t, {Color? c, IconData? icon}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: (c ?? p.primary).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 13, color: c ?? p.primary), const SizedBox(width: 3)],
            Text(t, style: TextStyle(color: c ?? p.primary, fontSize: 11.5, fontWeight: FontWeight.w700)),
          ]),
        );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppAvatar(source: '${cv['photoUrl'] ?? ''}', name: '${cv['fullName'] ?? ''}', radius: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Flexible(
                        child: RawText(candidate ? '${cv['fullName']}' : '${cv['title']}',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w900, color: p.ink, fontSize: 15)),
                      ),
                      if (cv['verified'] == true) ...[const SizedBox(width: 4), Icon(Icons.verified_rounded, size: 16, color: p.verifiedBlue)],
                    ]),
                    if ('${cv['headline'] ?? ''}'.isNotEmpty)
                      RawText('${cv['headline']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 12.5)),
                    if (!candidate) RawText('${cv['fullName']}', style: TextStyle(color: p.muted, fontSize: 12)),
                    const SizedBox(height: 6),
                    Wrap(spacing: 5, runSpacing: 5, children: [
                      if (!candidate && cv['isDefault'] == true) tag('الافتراضية', c: p.success, icon: Icons.check_circle_rounded),
                      if (!candidate && cv['public'] == true) tag('ظاهرة لأصحاب العمل', c: p.gold, icon: Icons.travel_explore_rounded),
                      if ('${cv['categoryLabel'] ?? ''}'.isNotEmpty) tag('${cv['categoryLabel']}', icon: jobCategoryIcon('${cv['category']}')),
                      if (exp.isNotEmpty) tag(exp, icon: Icons.timeline_rounded),
                      if (city.isNotEmpty) tag(city, icon: Icons.place_rounded),
                      if (salary > 0) tag('$salary ر.س', icon: Icons.payments_rounded),
                      if ('${cv['fileUrl'] ?? ''}'.isNotEmpty) tag('PDF', c: p.danger, icon: Icons.picture_as_pdf_rounded),
                    ]),
                    if (candidate && skills.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      RawText(skills.take(6).join(' • '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.ink, fontSize: 12)),
                    ],
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════ محرر السيرة ═══════════════════════

class CvEditorPage extends StatefulWidget {
  final HarajState st;
  final Map<String, dynamic>? cv;
  const CvEditorPage(this.st, {super.key, this.cv});

  @override
  State<CvEditorPage> createState() => _CvEditorPageState();
}

class _CvEditorPageState extends State<CvEditorPage> {
  late final Map<String, dynamic> _c = {...?widget.cv};
  late final _title = TextEditingController(text: '${_c['title'] ?? 'سيرتي الذاتية'}');
  late final _name = TextEditingController(text: '${_c['fullName'] ?? widget.st.userName}');
  late final _headline = TextEditingController(text: '${_c['headline'] ?? ''}');
  late final _summary = TextEditingController(text: '${_c['summary'] ?? ''}');
  late final _years = TextEditingController(text: '${_c['years'] ?? ''}'.replaceAll('null', ''));
  late final _salary = TextEditingController(text: ((_c['expectedSalary'] as num?)?.toInt() ?? 0) > 0 ? '${_c['expectedSalary']}' : '');
  late final _nationality = TextEditingController(text: '${_c['nationality'] ?? ''}');
  final _skillInput = TextEditingController();
  final _langInput = TextEditingController();
  late String _city = '${_c['city'] ?? widget.st.userLocation?.city ?? ''}';
  late String _category = '${_c['category'] ?? 'other'}';
  late String _experience = '${_c['experience'] ?? 'none'}';
  late List<String> _skills = _strings(_c['skills']);
  late List<String> _langs = _strings(_c['languages']);
  late List<Map<String, dynamic>> _edu = _maps(_c['education']);
  late List<Map<String, dynamic>> _work = _maps(_c['jobsHistory']);
  late String _fileUrl = '${_c['fileUrl'] ?? ''}';
  late String _photoUrl = '${_c['photoUrl'] ?? ''}';
  late bool _public = _c['public'] == true;
  late bool _showPhone = _c['showPhone'] == true;
  late bool _isDefault = _c['isDefault'] == true;
  bool _busy = false;
  bool _uploading = false;

  HarajState get st => widget.st;
  bool get _isNew => widget.cv == null;

  @override
  void dispose() {
    for (final c in [_title, _name, _headline, _summary, _years, _salary, _nationality, _skillInput, _langInput]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPdf() async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['pdf'], withData: true);
      final f = r == null || r.files.isEmpty ? null : r.files.first;
      final bytes = f?.bytes;
      if (bytes == null) return;
      setState(() => _uploading = true);
      final url = await st.uploadDocument(bytes);
      if (mounted) setState(() => _fileUrl = url);
      if (mounted) showAppSnack(context, 'تم رفع ملف السيرة ✅');
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _pickPhoto() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 900, imageQuality: 82);
      if (x == null) return;
      setState(() => _uploading = true);
      final url = await st.uploadImage(await x.readAsBytes());
      if (mounted) setState(() => _photoUrl = url);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _pickCity() async {
    final a = await showAddressPicker(context, st, title: 'مدينة السكن');
    if (a == null || !mounted) return;
    setState(() => _city = a.city.isNotEmpty ? a.city : a.region);
  }

  void _addTo(List<String> list, TextEditingController c, int max) {
    final v = c.text.trim();
    if (v.isEmpty || list.contains(v) || list.length >= max) return;
    setState(() => list.add(v));
    c.clear();
  }

  Future<void> _editItem(List<Map<String, dynamic>> list, {Map<String, dynamic>? item, required bool education}) async {
    final fields = education
        ? const [('degree', 'المؤهل / التخصص'), ('school', 'الجامعة / المعهد'), ('year', 'سنة التخرج')]
        : const [('title', 'المسمى الوظيفي'), ('company', 'جهة العمل'), ('from', 'من (مثال 2021)'), ('to', 'إلى (أو «حالياً»)'), ('description', 'المهام والإنجازات')];
    final ctrls = {for (final f in fields) f.$1: TextEditingController(text: '${item?[f.$1] ?? ''}')};
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(education ? 'مؤهل دراسي' : 'خبرة عملية', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            const SizedBox(height: 10),
            for (final f in fields) ...[
              TextField(controller: ctrls[f.$1], maxLines: f.$1 == 'description' ? 3 : 1, decoration: InputDecoration(labelText: f.$2)),
              const SizedBox(height: 8),
            ],
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
          ]),
        ),
      ),
    );
    final value = {for (final e in ctrls.entries) e.key: e.value.text.trim()};
    for (final c in ctrls.values) {
      c.dispose();
    }
    if (ok != true || value.values.every((v) => v.isEmpty)) return;
    setState(() {
      if (item == null) {
        list.add(value);
      } else {
        list[list.indexOf(item)] = value;
      }
    });
  }

  Future<void> _save() async {
    if (_name.text.trim().length < 2) {
      showAppSnack(context, 'اكتب اسمك الكامل', error: true);
      return;
    }
    if (_headline.text.trim().isEmpty && _summary.text.trim().isEmpty && _fileUrl.isEmpty) {
      showAppSnack(context, 'أضف نبذة عنك أو ارفع ملف سيرتك PDF', error: true);
      return;
    }
    final body = <String, dynamic>{
      'title': _title.text.trim(),
      'fullName': _name.text.trim(),
      'headline': _headline.text.trim(),
      'summary': _summary.text.trim(),
      'category': _category,
      'experience': _experience,
      'years': int.tryParse(normalizeDigits(_years.text).trim()) ?? 0,
      'city': _city,
      'nationality': _nationality.text.trim(),
      'skills': _skills,
      'languages': _langs,
      'education': _edu,
      'jobsHistory': _work,
      'expectedSalary': int.tryParse(normalizeDigits(_salary.text).trim()) ?? 0,
      'fileUrl': _fileUrl,
      'photoUrl': _photoUrl,
      'public': _public,
      'showPhone': _showPhone,
      if (_isDefault) 'isDefault': true,
    };
    setState(() => _busy = true);
    try {
      if (_isNew) {
        await st.api.post('/api/me/cvs', body);
      } else {
        await st.api.patch('/api/me/cvs/${Uri.encodeComponent(_c['id'].toString())}', body);
      }
      if (!mounted) return;
      showAppSnack(context, 'تم حفظ السيرة ✅');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final meta = JobsMeta.instance;
    Widget section(String t, IconData icon) => Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 8),
          child: Row(children: [
            Icon(icon, size: 19, color: p.primary),
            const SizedBox(width: 6),
            Text(t, style: TextStyle(fontWeight: FontWeight.w900, color: p.ink, fontSize: 15)),
          ]),
        );
    Widget chipsInput(List<String> list, TextEditingController c, String hint, int max) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: c,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _addTo(list, c, max),
              decoration: InputDecoration(
                hintText: hint,
                suffixIcon: IconButton(icon: const Icon(Icons.add_circle_rounded), onPressed: () => _addTo(list, c, max)),
              ),
            ),
            if (list.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final s in list) InputChip(label: RawText(s), onDeleted: () => setState(() => list.remove(s))),
              ]),
            ],
          ],
        );
    Widget itemsList(List<Map<String, dynamic>> list, bool education) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final it in list)
              Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  dense: true,
                  leading: Icon(education ? Icons.school_rounded : Icons.work_history_rounded, color: p.primary),
                  title: RawText(education ? '${it['degree']}' : '${it['title']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: RawText(education
                      ? [it['school'], it['year']].where((x) => '${x ?? ''}'.isNotEmpty).join(' • ')
                      : [it['company'], [it['from'], it['to']].where((x) => '${x ?? ''}'.isNotEmpty).join(' – ')].where((x) => '$x'.isNotEmpty).join(' • ')),
                  onTap: () => _editItem(list, item: it, education: education),
                  trailing: IconButton(icon: const Icon(Icons.close_rounded, size: 18), onPressed: () => setState(() => list.remove(it))),
                ),
              ),
            OutlinedButton.icon(
              onPressed: () => _editItem(list, education: education),
              icon: const Icon(Icons.add_rounded),
              label: Text(education ? 'أضف مؤهلاً' : 'أضف خبرة'),
            ),
          ],
        );
    return Scaffold(
      appBar: AppBar(title: Text(_isNew ? 'سيرة ذاتية جديدة' : 'تعديل السيرة')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: FilledButton.icon(
            onPressed: _busy || _uploading ? null : _save,
            icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_rounded),
            label: const Text('حفظ السيرة'),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Row(children: [
            GestureDetector(
              onTap: _uploading ? null : _pickPhoto,
              child: Stack(children: [
                AppAvatar(source: _photoUrl.isNotEmpty ? _photoUrl : st.avatarUrl, name: _name.text, radius: 34),
                PositionedDirectional(
                  bottom: 0,
                  end: 0,
                  child: CircleAvatar(radius: 12, backgroundColor: p.primary, child: const Icon(Icons.camera_alt_rounded, size: 13, color: Colors.white)),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(child: TextField(controller: _title, maxLength: 60, decoration: const InputDecoration(labelText: 'اسم السيرة (لك فقط)', hintText: 'مثال: سيرة المبيعات'))),
          ]),
          section('البيانات الأساسية', Icons.person_rounded),
          TextField(controller: _name, maxLength: 80, decoration: const InputDecoration(labelText: 'الاسم الكامل *')),
          TextField(controller: _headline, maxLength: 100, decoration: const InputDecoration(labelText: 'المسمى المهني', hintText: 'مثال: مندوب مبيعات ميداني')),
          const SizedBox(height: 4),
          InkWell(
            onTap: _pickCity,
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'مدينة السكن', suffixIcon: Icon(Icons.arrow_drop_down_rounded)),
              child: Text(_city.isEmpty ? 'اختر من القائمة' : _city, style: TextStyle(color: _city.isEmpty ? p.muted : p.ink)),
            ),
          ),
          const SizedBox(height: 10),
          TextField(controller: _nationality, maxLength: 40, decoration: const InputDecoration(labelText: 'الجنسية')),
          section('المجال والخبرة', Icons.work_rounded),
          DropdownButtonFormField<String>(
            initialValue: meta.categories.containsKey(_category) ? _category : 'other',
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'المجال'),
            items: [
              for (final e in meta.categories.entries)
                DropdownMenuItem(value: e.key, child: Row(children: [Icon(jobCategoryIcon(e.key), size: 18, color: p.primary), const SizedBox(width: 8), Text(e.value)])),
            ],
            onChanged: (v) => setState(() => _category = v ?? 'other'),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: meta.experience.containsKey(_experience) ? _experience : 'none',
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'الخبرة'),
                items: [for (final e in meta.experience.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) => setState(() => _experience = v ?? 'none'),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(width: 96, child: TextField(controller: _years, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سنوات'))),
          ]),
          const SizedBox(height: 10),
          TextField(controller: _salary, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الراتب المتوقع (ر.س شهرياً)')),
          section('نبذة عنك', Icons.notes_rounded),
          TextField(controller: _summary, maxLines: 5, maxLength: 1500, decoration: const InputDecoration(hintText: 'عرّف بنفسك وبأهم إنجازاتك ومهاراتك', alignLabelWithHint: true)),
          section('المهارات', Icons.bolt_rounded),
          chipsInput(_skills, _skillInput, 'اكتب مهارة واضغط +', 25),
          section('اللغات', Icons.translate_rounded),
          chipsInput(_langs, _langInput, 'مثال: العربية، الإنجليزية', 10),
          section('الخبرات العملية', Icons.work_history_rounded),
          itemsList(_work, false),
          section('التعليم', Icons.school_rounded),
          itemsList(_edu, true),
          section('ملف السيرة (PDF)', Icons.picture_as_pdf_rounded),
          if (_fileUrl.isNotEmpty)
            Card(
              child: ListTile(
                leading: Icon(Icons.picture_as_pdf_rounded, color: p.danger),
                title: const Text('ملف السيرة مرفوع'),
                subtitle: const Text('يراه صاحب العمل عند تقديمك'),
                onTap: () => openCvFile(context, _fileUrl),
                trailing: IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _fileUrl = '')),
              ),
            ),
          OutlinedButton.icon(
            onPressed: _uploading ? null : _pickPdf,
            icon: _uploading ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.upload_file_rounded),
            label: Text(_fileUrl.isEmpty ? 'رفع ملف PDF (حتى 5 ميجا)' : 'استبدال الملف'),
          ),
          section('الظهور', Icons.tune_rounded),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _isDefault,
            onChanged: (v) => setState(() => _isDefault = v),
            title: const Text('السيرة الافتراضية'),
            subtitle: const Text('تُرفق تلقائياً عند التقديم على الوظائف'),
          ),
          if (st.enableCandidates) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _public,
              onChanged: (v) => setState(() => _public = v),
              title: const Text('إظهارها لأصحاب العمل'),
              subtitle: const Text('تظهر في «ابحث عن موظف» (سيرة واحدة فقط تكون عامة)'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _showPhone && _public,
              onChanged: _public ? (v) => setState(() => _showPhone = v) : null,
              title: const Text('إظهار رقم جوالي في السيرة العامة'),
            ),
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════ اختيار سيرة عند التقديم ═══════════════════════

/// يعيد: null عند الإلغاء، '' للتقديم بلا سيرة، أو معرف السيرة.
Future<String?> pickCvForApply(BuildContext context, HarajState st) async {
  List<Map<String, dynamic>> cvs;
  try {
    cvs = _maps((await st.api.get('/api/me/cvs'))['cvs']);
  } catch (_) {
    cvs = const [];
  }
  if (!context.mounted) return null;
  var chosen = cvs.where((c) => c['isDefault'] == true).map((c) => '${c['id']}').firstOrNull ?? (cvs.isEmpty ? '' : '${cvs.first['id']}');
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('أرفق سيرتك الذاتية', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            const SizedBox(height: 8),
            if (cvs.isEmpty)
              Text('لا توجد لديك سيرة محفوظة. أنشئ واحدة لتقدم بها بسرعة في كل مرة.', style: TextStyle(color: ctx.palette.muted)),
            for (final c in cvs)
              ListTile(
                contentPadding: EdgeInsets.zero,
                onTap: () => set(() => chosen = '${c['id']}'),
                leading: Icon(chosen == '${c['id']}' ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: ctx.palette.primary),
                title: RawText('${c['title']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: RawText([c['headline'], if ('${c['fileUrl'] ?? ''}'.isNotEmpty) 'مع ملف PDF'].where((x) => '${x ?? ''}'.isNotEmpty).join(' • ')),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              onTap: () => set(() => chosen = ''),
              leading: Icon(chosen == '' ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: ctx.palette.primary),
              title: const Text('بدون سيرة (النبذة فقط)'),
            ),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final saved = await Navigator.push<bool>(ctx, stateRoute(st, () => CvEditorPage(st)));
                    if (saved == true && ctx.mounted) Navigator.pop(ctx, '__reload__');
                  },
                  icon: const Icon(Icons.note_add_rounded),
                  label: const Text('سيرة جديدة'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(onPressed: () => Navigator.pop(ctx, chosen), child: const Text('متابعة'))),
            ]),
          ]),
        ),
      ),
    ),
  ).then<String?>((v) => v == '__reload__' && context.mounted ? pickCvForApply(context, st) : Future<String?>.value(v));
}

// ═══════════════════════ ابحث عن موظف ═══════════════════════

/// قائمة المرشحين (السير العامة) مع البحث والتصفية.
class CandidatesView extends StatefulWidget {
  final HarajState st;
  const CandidatesView(this.st, {super.key});

  @override
  State<CandidatesView> createState() => _CandidatesViewState();
}

class _CandidatesViewState extends State<CandidatesView> {
  final _q = TextEditingController();
  List<Map<String, dynamic>> _list = const [];
  int _total = 0;
  bool _loading = true;
  String? _error;
  String _cat = '';
  String _exp = '';
  String _city = '';
  int _seq = 0;

  HarajState get st => widget.st;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final qs = <String, String>{
        if (_q.text.trim().isNotEmpty) 'q': _q.text.trim(),
        if (_cat.isNotEmpty) 'category': _cat,
        if (_exp.isNotEmpty) 'experience': _exp,
        if (_city.isNotEmpty) 'city': _city,
      };
      final d = await st.api.get(Uri(path: '/api/candidates', queryParameters: qs.isEmpty ? null : qs).toString());
      if (!mounted || seq != _seq) return;
      setState(() {
        _list = _maps(d['candidates']);
        _total = (d['total'] as num?)?.toInt() ?? _list.length;
      });
    } catch (e) {
      if (mounted && seq == _seq) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  Future<void> _pickCity() async {
    final a = await showAddressPicker(context, st, title: 'مدينة المرشح');
    if (a == null || !mounted) return;
    setState(() => _city = a.city);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final meta = JobsMeta.instance;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 90),
        children: [
          TextField(
            controller: _q,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              hintText: 'ابحث بالمهارة أو المسمى أو الاسم',
              prefixIcon: const Icon(Icons.person_search_rounded),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: FilterChip(
                  avatar: const Icon(Icons.place_rounded, size: 16),
                  label: Text(_city.isEmpty ? 'كل المدن' : _city),
                  selected: _city.isNotEmpty,
                  onSelected: (v) {
                    if (v) {
                      _pickCity();
                    } else {
                      setState(() => _city = '');
                      _load();
                    }
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: PopupMenuButton<String>(
                  position: PopupMenuPosition.under,
                  onSelected: (v) {
                    setState(() => _cat = v);
                    _load();
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: '', child: Text('كل المجالات')),
                    for (final e in meta.categories.entries)
                      PopupMenuItem(value: e.key, child: Row(children: [Icon(jobCategoryIcon(e.key), size: 18), const SizedBox(width: 8), Text(e.value)])),
                  ],
                  child: Chip(
                    avatar: Icon(_cat.isEmpty ? Icons.category_rounded : jobCategoryIcon(_cat), size: 16),
                    label: Text(_cat.isEmpty ? 'المجال' : meta.categories[_cat] ?? _cat),
                  ),
                ),
              ),
              for (final e in meta.experience.entries)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    label: Text(e.value),
                    selected: _exp == e.key,
                    onSelected: (v) {
                      setState(() => _exp = v ? e.key : '');
                      _load();
                    },
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 6),
          if (!_loading && _error == null)
            Text('$_total مرشح', style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          if (_loading && _list.isEmpty)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (_error != null && _list.isEmpty)
            Padding(
              padding: const EdgeInsets.all(30),
              child: Column(children: [
                Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                TextButton(onPressed: _load, child: const Text('إعادة المحاولة')),
              ]),
            )
          else if (_list.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Column(children: [
                Icon(Icons.person_search_rounded, size: 56, color: p.muted),
                const SizedBox(height: 8),
                Text('لا يوجد مرشحون مطابقون حالياً', style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
              ]),
            )
          else
            for (final c in _list) ...[
              CvCard(
                cv: c,
                candidate: true,
                onTap: () => Navigator.push(context, stateRoute(st, () => CandidateDetailPage(st, id: '${c['id']}'))),
              ),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}

/// عرض سيرة كاملة (للمرشح العام أو نسخة مرفقة بطلب تقديم).
class CvDetailsView extends StatelessWidget {
  final Map<String, dynamic> cv;
  const CvDetailsView({super.key, required this.cv});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final skills = _strings(cv['skills']);
    final langs = _strings(cv['languages']);
    final edu = _maps(cv['education']);
    final work = _maps(cv['jobsHistory']);
    Widget section(String t, IconData icon, Widget child) => Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, size: 18, color: p.primary),
              const SizedBox(width: 6),
              Text(t, style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
            ]),
            const SizedBox(height: 6),
            child,
          ]),
        );
    final facts = <(IconData, String)>[
      if ('${cv['categoryLabel'] ?? ''}'.isNotEmpty) (jobCategoryIcon('${cv['category']}'), '${cv['categoryLabel']}'),
      if ('${cv['experienceLabel'] ?? ''}'.isNotEmpty) (Icons.timeline_rounded, '${cv['experienceLabel']}${((cv['years'] as num?) ?? 0) > 0 ? ' (${cv['years']} سنة)' : ''}'),
      if ('${cv['city'] ?? ''}'.isNotEmpty) (Icons.place_rounded, '${cv['city']}'),
      if ('${cv['nationality'] ?? ''}'.isNotEmpty) (Icons.flag_rounded, '${cv['nationality']}'),
      if (((cv['expectedSalary'] as num?) ?? 0) > 0) (Icons.payments_rounded, 'الراتب المتوقع ${cv['expectedSalary']} ر.س'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (facts.isNotEmpty)
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final f in facts)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(10), border: Border.all(color: p.border)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(f.$1, size: 15, color: p.primary),
                  const SizedBox(width: 5),
                  Text(f.$2, style: TextStyle(color: p.ink, fontSize: 12.5, fontWeight: FontWeight.w700)),
                ]),
              ),
          ]),
        if ('${cv['summary'] ?? ''}'.isNotEmpty)
          section('نبذة', Icons.notes_rounded, RawText('${cv['summary']}', style: TextStyle(color: p.ink, height: 1.5))),
        if (skills.isNotEmpty)
          section('المهارات', Icons.bolt_rounded, Wrap(spacing: 6, runSpacing: 6, children: [for (final s in skills) Chip(label: RawText(s), visualDensity: VisualDensity.compact)])),
        if (work.isNotEmpty)
          section(
            'الخبرات العملية',
            Icons.work_history_rounded,
            Column(children: [
              for (final w in work)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Icon(Icons.circle, size: 10, color: p.primary),
                  title: Text('${w['title']}${'${w['company'] ?? ''}'.isNotEmpty ? ' — ${w['company']}' : ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: RawText([
                    [w['from'], w['to']].where((x) => '${x ?? ''}'.isNotEmpty).join(' – '),
                    w['description'],
                  ].where((x) => '${x ?? ''}'.isNotEmpty).join('\n')),
                ),
            ]),
          ),
        if (edu.isNotEmpty)
          section(
            'التعليم',
            Icons.school_rounded,
            Column(children: [
              for (final e in edu)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Icon(Icons.circle, size: 10, color: p.primary),
                  title: RawText('${e['degree']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: RawText([e['school'], e['year']].where((x) => '${x ?? ''}'.isNotEmpty).join(' • ')),
                ),
            ]),
          ),
        if (langs.isNotEmpty) section('اللغات', Icons.translate_rounded, Text(langs.join('، '), style: TextStyle(color: p.ink))),
        if ('${cv['fileUrl'] ?? ''}'.isNotEmpty) ...[
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: () => openCvFile(context, '${cv['fileUrl']}'),
            icon: Icon(Icons.picture_as_pdf_rounded, color: p.danger),
            label: const Text('فتح ملف السيرة PDF'),
          ),
        ],
      ],
    );
  }
}

class CandidateDetailPage extends StatefulWidget {
  final HarajState st;
  final String id;
  const CandidateDetailPage(this.st, {super.key, required this.id});

  @override
  State<CandidateDetailPage> createState() => _CandidateDetailPageState();
}

class _CandidateDetailPageState extends State<CandidateDetailPage> {
  Map<String, dynamic>? _c;
  String? _error;
  bool _busy = false;

  HarajState get st => widget.st;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await st.api.get('/api/candidates/${Uri.encodeComponent(widget.id)}');
      if (mounted) setState(() => _c = d['candidate'] is Map ? Map<String, dynamic>.from(d['candidate'] as Map) : null);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _invite() async {
    if (!await ensureSignedIn(context, st)) return;
    if (!mounted) return;
    List<Map<String, dynamic>> jobs = const [];
    try {
      jobs = _maps((await st.api.get('/api/me/jobs'))['jobs']).where((j) => j['status'] == 'active').toList();
    } catch (_) {}
    if (!mounted) return;
    var jobId = jobs.isEmpty ? '' : '${jobs.first['id']}';
    final note = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('دعوة ${_c?['fullName']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: jobId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'للتقديم على'),
              items: [
                const DropdownMenuItem(value: '', child: Text('تواصل عام (بدون وظيفة محددة)')),
                for (final j in jobs) DropdownMenuItem(value: '${j['id']}', child: RawText('${j['title']}', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => set(() => jobId = v ?? ''),
            ),
            const SizedBox(height: 10),
            TextField(controller: note, maxLength: 300, maxLines: 3, decoration: const InputDecoration(labelText: 'رسالة قصيرة (اختياري)')),
            FilledButton.icon(onPressed: () => Navigator.pop(ctx, true), icon: const Icon(Icons.send_rounded), label: const Text('إرسال الدعوة')),
          ]),
        ),
      ),
    );
    final text = note.text.trim();
    note.dispose();
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await st.api.post('/api/candidates/${Uri.encodeComponent(widget.id)}/invite', {if (jobId.isNotEmpty) 'jobId': jobId, if (text.isNotEmpty) 'message': text});
      if (mounted) showAppSnack(context, 'أُرسلت الدعوة، وسيصله إشعار ✅');
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = _c;
    final phone = '${c?['phone'] ?? ''}';
    return Scaffold(
      appBar: AppBar(title: const Text('السيرة الذاتية')),
      bottomNavigationBar: c == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: Row(children: [
                  if (phone.isNotEmpty) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone)),
                        icon: const Icon(Icons.call_rounded),
                        label: const Text('اتصال'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _invite,
                      icon: const Icon(Icons.mark_email_unread_rounded),
                      label: const Text('دعوة للتقديم'),
                    ),
                  ),
                ]),
              ),
            ),
      body: c == null
          ? Center(child: _error != null ? Text(_error!, style: TextStyle(color: p.muted)) : const CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(children: [
                  GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      stateRoute(st, () => UserProfilePage(st, userId: '${c['userId']}', name: '${c['fullName']}', avatar: '${c['photoUrl'] ?? ''}')),
                    ),
                    child: AppAvatar(source: '${c['photoUrl'] ?? ''}', name: '${c['fullName']}', radius: 34),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Flexible(child: RawText('${c['fullName']}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: p.ink))),
                        if (c['verified'] == true) ...[const SizedBox(width: 4), Icon(Icons.verified_rounded, size: 18, color: p.verifiedBlue)],
                      ]),
                      if ('${c['headline'] ?? ''}'.isNotEmpty) RawText('${c['headline']}', style: TextStyle(color: p.muted)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 8),
                CvDetailsView(cv: c),
              ],
            ),
    );
  }
}
