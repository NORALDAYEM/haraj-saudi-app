import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../session.dart';
import '../ui.dart';
import 'sound_player.dart';

const _kindLabels = {'': 'الكل', 'image': 'صور', 'video': 'فيديو', 'audio': 'صوت', 'pdf': 'ملفات PDF'};
const _kindIcons = {
  '': Icons.all_inclusive_rounded,
  'image': Icons.image_rounded,
  'video': Icons.movie_rounded,
  'audio': Icons.music_note_rounded,
  'pdf': Icons.picture_as_pdf_rounded,
};

String fmtBytes(Object? v) {
  final n = (v as num?)?.toDouble() ?? 0;
  if (n <= 0) return '—';
  if (n < 1024) return '${n.toInt()} ب';
  if (n < 1024 * 1024) return '${(n / 1024).toStringAsFixed(0)} ك.ب';
  return '${(n / 1024 / 1024).toStringAsFixed(1)} م.ب';
}

/// الصلاحيات التي يقبل السيرفر معها الرفع إلى المكتبة («عرض المخازن» وحدها للقراءة).
const _uploadPerms = [
  'storage.manage', ...kStudioPermissions, 'countries.design', 'content.edit', 'popups.manage', 'ambience.manage', 'branding.manage', //
  'notifications.send', 'badges.manage', 'store.manage', 'appPermissions.manage', 'users.edit',
];

/// يرفع ملفاً من الجهاز إلى مكتبة المخازن ويعيد عنصره.
Future<Map<String, dynamic>?> uploadToLibrary(BuildContext context, AdminSession session, String kind,
    {String folder = '', bool square = false}) async {
  try {
    List<int>? bytes;
    String name = '';
    if (kind == 'image') {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: square ? 1024 : 2048, maxHeight: square ? 1024 : 2048, imageQuality: 90);
      if (f == null) return null;
      bytes = await f.readAsBytes();
      name = f.name;
    } else if (kind == 'video') {
      final f = await ImagePicker().pickVideo(source: ImageSource.gallery, maxDuration: const Duration(minutes: 3));
      if (f == null) return null;
      bytes = await f.readAsBytes();
      name = f.name;
    } else {
      final r = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: kind == 'audio' ? const ['mp3', 'm4a', 'aac', 'ogg', 'wav'] : const ['pdf'],
        withData: true,
      );
      final f = r == null || r.files.isEmpty ? null : r.files.first;
      if (f == null || f.bytes == null) return null;
      bytes = f.bytes;
      name = f.name;
    }
    if (bytes == null || bytes.isEmpty) return null;
    final q = Uri(queryParameters: {if (name.isNotEmpty) 'name': name.replaceAll(RegExp(r'\.[A-Za-z0-9]+$'), ''), if (folder.isNotEmpty) 'folder': folder}).query;
    final data = await session.guard(() => session.api.postBytes('/api/admin/library${q.isEmpty ? '' : '?$q'}', bytes!, 'application/octet-stream'));
    if (context.mounted) showMsg(context, 'تم الرفع إلى المخازن');
    return asMap(data['item']);
  } catch (e) {
    if (context.mounted) showMsg(context, adminError(e), error: true);
    return null;
  }
}

/// صورة المسؤول الشخصية: مسار رفع خاص متاح لكل مسؤول بلا صلاحية المخازن.
Future<String?> uploadMyAvatar(BuildContext context, AdminSession session) async {
  try {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1024, maxHeight: 1024, imageQuality: 90);
    if (f == null) return null;
    final bytes = await f.readAsBytes();
    final d = await session.guard(() => session.api.postBytes('/api/admin/uploads?purpose=avatar', bytes, 'application/octet-stream'));
    return d['url']?.toString();
  } catch (e) {
    if (context.mounted) showMsg(context, adminError(e), error: true);
    return null;
  }
}

/// منتقي المخازن: يظهر في كل مكان يحتاج صورة أو فيديو أو صوتاً — اختيار من المخزن أو رفع جديد.
Future<String?> pickMedia(BuildContext context, AdminSession session, {String kind = 'image', bool square = false, String title = ''}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => SizedBox(
      height: MediaQuery.of(ctx).size.height * 0.82,
      child: _MediaPicker(session: session, kind: kind, square: square, title: title),
    ),
  );
}

class _MediaPicker extends StatefulWidget {
  final AdminSession session;
  final String kind;
  final bool square;
  final String title;
  const _MediaPicker({required this.session, required this.kind, required this.square, required this.title});

  @override
  State<_MediaPicker> createState() => _MediaPickerState();
}

class _MediaPickerState extends State<_MediaPicker> {
  List<Map<String, dynamic>> _items = const [];
  bool _loading = true;
  bool _uploading = false;
  String? _error;
  String _q = '';
  /// المكتبة الجاهزة بدل ملفات المخزن.
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_error != null) {
      setState(() {
        _error = null;
        _loading = true;
      });
    }
    try {
      final d = await widget.session.guard(() => widget.session.api.get('/api/admin/library?kind=${widget.kind}'));
      if (mounted) {
        setState(() {
          _items = asMapList(d['items']);
          // مخزن بلا صور: نفتح المكتبة الجاهزة مباشرة.
          _ready = _items.isEmpty && widget.kind == 'image' && widget.session.canAny(_uploadPerms);
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _upload() async {
    setState(() => _uploading = true);
    final item = await uploadToLibrary(context, widget.session, widget.kind, square: widget.square);
    if (!mounted) return;
    setState(() => _uploading = false);
    if (item != null && item['url'] != null) Navigator.pop(context, item['url'].toString());
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.primary;
    final canUpload = widget.session.canAny(_uploadPerms);
    final list = _items.where((x) => _q.isEmpty || '${x['name']} ${x['folder']}'.contains(_q)).toList();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Row(children: [
          Icon(Icons.inventory_2_rounded, color: c),
          const SizedBox(width: 8),
          Expanded(
            child: Text(widget.title.isNotEmpty ? widget.title : 'اختيار ${_kindLabels[widget.kind] ?? ''} من المخازن',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          ),
          if (canUpload) FilledButton.icon(
            onPressed: _uploading ? null : _upload,
            icon: _uploading
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.cloud_upload_rounded),
            label: const Text('رفع جديد'),
          ),
        ]),
      ),
      if (widget.kind == 'image' && canUpload)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, icon: Icon(Icons.inventory_2_rounded), label: Text('ملفات المخزن')),
              ButtonSegment(value: true, icon: Icon(Icons.auto_awesome_mosaic_rounded), label: Text('المكتبة الجاهزة')),
            ],
            selected: {_ready},
            onSelectionChanged: (v) => setState(() => _ready = v.first),
          ),
        ),
      if (_ready)
        Expanded(child: DesignLibraryView(session: widget.session, onUsed: (item) => Navigator.pop(context, '${item['url']}')))
      else ...[
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextField(
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'ابحث بالاسم أو المجلد', isDense: true),
          onChanged: (v) => setState(() => _q = v.trim()),
        ),
      ),
      const SizedBox(height: 8),
      Expanded(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: SingleChildScrollView(child: ErrorView(_error!, onRetry: _load)))
            : list.isEmpty
                ? EmptyView(_q.isNotEmpty ? 'لا توجد ملفات مطابقة' : canUpload ? 'لا توجد ملفات بعد. اضغط «رفع جديد»' : 'لا توجد ملفات بعد', icon: Icons.inventory_2_outlined)
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 160, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 0.82),
                    itemCount: list.length,
                    itemBuilder: (_, i) => MediaTile(item: list[i], onTap: () => Navigator.pop(context, list[i]['url'].toString())),
                  ),
      ),
      ],
    ]);
  }
}

/// المكتبة الجاهزة: آلاف الصور والرموز والأشكال المدمجة في السيرفر.
/// اختيار صورة ينسخها إلى المخزن ثم يعيد ملفها في [onUsed].
class DesignLibraryView extends StatefulWidget {
  final AdminSession session;
  final ValueChanged<Map<String, dynamic>> onUsed;
  const DesignLibraryView({super.key, required this.session, required this.onUsed});

  @override
  State<DesignLibraryView> createState() => _DesignLibraryViewState();
}

class _DesignLibraryViewState extends State<DesignLibraryView> {
  final _scroll = ScrollController();
  final List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _groups = const [];
  int _total = 0;
  String _group = '';
  String _q = '';
  String? _error;
  String? _using;
  bool _loading = false;
  Timer? _typing;
  /// يتجاهل رد بحث قديم وصل بعد بحث أحدث.
  int _run = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600 && !_loading && _error == null && _items.length < _total) _load();
    });
    _load();
  }

  @override
  void dispose() {
    _typing?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _restart() {
    setState(() {
      _items.clear();
      _total = 0;
    });
    _load();
  }

  Future<void> _load() async {
    final run = ++_run;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final path = Uri(path: '/api/admin/design-library', queryParameters: {
        if (_group.isNotEmpty) 'group': _group,
        if (_q.isNotEmpty) 'q': _q,
        'offset': '${_items.length}',
      });
      final d = await widget.session.guard(() => widget.session.api.get('$path'));
      if (!mounted || run != _run) return;
      setState(() {
        _groups = asMapList(d['groups']);
        _total = (d['total'] as num?)?.toInt() ?? 0;
        _items.addAll(asMapList(d['items']));
        _loading = false;
      });
    } catch (e) {
      if (!mounted || run != _run) return;
      setState(() {
        _error = adminError(e);
        _loading = false;
      });
    }
  }

  Future<void> _use(Map<String, dynamic> x) async {
    if (_using != null) return;
    setState(() => _using = '${x['id']}');
    try {
      final d = await widget.session.guard(() => widget.session.api.post('/api/admin/design-library/${x['id']}/use', {}));
      if (mounted) widget.onUsed(asMap(d['item']));
    } catch (e) {
      if (mounted) showMsg(context, adminError(e), error: true);
    } finally {
      if (mounted) setState(() => _using = null);
    }
  }

  Widget _tile(Map<String, dynamic> x) {
    final group = '${x['group']}';
    final wide = group == 'banners' || group == 'backgrounds' || group == 'patterns' || group == 'photos';
    return Tooltip(
      message: '${x['name']}',
      child: Material(
        // الصور البيضاء لا تظهر على أرضية فاتحة، والداكنة لا تظهر على أرضية داكنة.
        color: group == 'sym_white' || '${x['id']}'.endsWith('-white') ? const Color(0xFF334155) : const Color(0xFFE8EDF3),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _use(x),
          child: Stack(fit: StackFit.expand, children: [
            Padding(
              padding: EdgeInsets.all(wide ? 0 : 10),
              child: NetImage('${widget.session.api.baseUrl}${x['path']}',
                  fit: wide ? BoxFit.cover : BoxFit.contain, error: const Icon(Icons.broken_image_outlined, color: Colors.black38)),
            ),
            if (_using == x['id']) const ColoredBox(color: Colors.black45, child: Center(child: CircularProgressIndicator())),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _groups.fold<int>(0, (s, g) => s + ((g['count'] as num?)?.toInt() ?? 0));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextField(
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'ابحث: سيارة، نجمة، خصم، واتساب…', isDense: true),
          onChanged: (v) {
            _typing?.cancel();
            _typing = Timer(const Duration(milliseconds: 350), () {
              _q = v.trim();
              _restart();
            });
          },
        ),
      ),
      SizedBox(
        height: 54,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6), children: [
          for (final (id, label, count) in [('', 'الكل', all), for (final g in _groups) ('${g['id']}', '${g['label']}', g['count'])])
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: ChoiceChip(
                label: Text('$label ($count)'),
                selected: _group == id,
                onSelected: (_) {
                  _group = id;
                  _restart();
                },
              ),
            ),
        ]),
      ),
      Expanded(
        child: _error != null && _items.isEmpty
            ? Center(child: SingleChildScrollView(child: ErrorView(_error!, onRetry: _load)))
            : _items.isEmpty
                ? (_loading ? const Center(child: CircularProgressIndicator()) : const EmptyView('لا توجد صور مطابقة', icon: Icons.image_search_rounded))
                : GridView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: const {'banners', 'backgrounds', 'patterns', 'photos'}.contains(_group) ? 220 : 104,
                      childAspectRatio: const {'banners', 'backgrounds', 'patterns', 'photos'}.contains(_group) ? 2 : 1,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                    ),
                    itemCount: _items.length,
                    itemBuilder: (_, i) => _tile(_items[i]),
                  ),
      ),
      if (_error != null && _items.isNotEmpty) TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh_rounded), label: Text(_error!)),
    ]);
  }
}

/// المكتبة الجاهزة صفحةً كاملة من المخازن: الضغط يضيف الصورة إلى ملفات المخزن.
class DesignLibraryPage extends StatelessWidget {
  final AdminSession session;
  const DesignLibraryPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('المكتبة الجاهزة')),
        body: Column(children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Text('اضغط الصورة لإضافتها إلى ملفات المخزن. وتجد هذه المكتبة أيضاً عند اختيار أي صورة في صفحات التصميم.',
                style: TextStyle(color: AdminColors.muted, fontSize: 12.5, height: 1.5)),
          ),
          Expanded(child: DesignLibraryView(session: session, onUsed: (item) => showMsg(context, 'أُضيفت «${item['name']}» إلى المخزن'))),
        ]),
      );
}

/// مربع ملف: معاينة الصورة أو أيقونة النوع، والاسم والحجم.
class MediaTile extends StatelessWidget {
  final Map<String, dynamic> item;
  final VoidCallback? onTap;
  final bool selected;
  const MediaTile({super.key, required this.item, this.onTap, this.selected = false});

  @override
  Widget build(BuildContext context) {
    final kind = '${item['kind'] ?? ''}';
    final c = Theme.of(context).colorScheme.primary;
    final used = (item['usage'] as List?)?.isNotEmpty == true;
    return Material(
      color: Theme.of(context).cardTheme.color,
      borderRadius: BorderRadius.circular(AdminTheme.radius * 0.8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: selected ? c : AdminColors.border, width: selected ? 2 : 1),
            borderRadius: BorderRadius.circular(AdminTheme.radius * 0.8),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Stack(fit: StackFit.expand, children: [
                if (kind == 'image')
                  NetImage('${item['url']}')
                else
                  Container(
                    color: c.withValues(alpha: 0.08),
                    child: Icon(_kindIcons[kind] ?? Icons.insert_drive_file_rounded, size: 40, color: c),
                  ),
                if (used)
                  PositionedDirectional(
                    top: 6,
                    start: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(8)),
                      child: const Text('مستخدم', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${item['name'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                Text('${item['folder'] ?? item['label'] ?? ''} • ${fmtBytes(item['bytes'])}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AdminColors.muted, fontSize: 11)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// حقل ملف من المخازن (صورة/فيديو/صوت) مع معاينة وأزرار الاختيار والإزالة.
class MediaField extends StatelessWidget {
  final AdminSession session;
  final String label;
  final String value;
  final String kind;
  final bool square;
  final String? help;
  final ValueChanged<String> onChanged;
  const MediaField({super.key, required this.session, required this.label, required this.value, required this.onChanged, this.kind = 'image', this.square = false, this.help});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.primary;
    final has = value.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AdminTheme.radius * 0.6),
          child: Container(
            width: 64,
            height: 64,
            color: c.withValues(alpha: 0.08),
            child: has && kind == 'image'
                ? NetImage(value, width: 64, height: 64)
                : Icon(has ? (_kindIcons[kind] ?? Icons.insert_drive_file_rounded) : Icons.add_photo_alternate_outlined, color: has ? c : AdminColors.muted),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(has ? 'مختار من المخازن' : (help ?? 'لم يتم الاختيار'), style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
          ]),
        ),
        if (has && kind == 'audio') SoundPlayButton(value),
        TextButton(
          onPressed: () async {
            final u = await pickMedia(context, session, kind: kind, square: square, title: label);
            if (u != null) onChanged(u);
          },
          child: Text(has ? 'تغيير' : 'اختيار'),
        ),
        if (has)
          IconButton(tooltip: 'إزالة', onPressed: () => onChanged(''), icon: const Icon(Icons.close_rounded, color: AdminColors.danger)),
      ]),
    );
  }
}

// ═══════════════════════ المخازن: مكتبة التطبيق ═══════════════════════
class StorageLibraryPage extends StatefulWidget {
  final AdminSession session;
  const StorageLibraryPage({super.key, required this.session});

  @override
  State<StorageLibraryPage> createState() => _StorageLibraryPageState();
}

class _StorageLibraryPageState extends State<StorageLibraryPage> {
  final _key = GlobalKey<LoaderState>();
  String _kind = '';
  String _folder = '';
  String _q = '';

  String get _path {
    final qs = {if (_kind.isNotEmpty) 'kind': _kind, if (_folder.isNotEmpty) 'folder': _folder, if (_q.isNotEmpty) 'q': _q};
    return Uri(path: '/api/admin/library', queryParameters: qs.isEmpty ? null : qs).toString();
  }

  Future<void> _upload(String kind) async {
    final item = await uploadToLibrary(context, widget.session, kind, folder: _folder);
    if (item != null) _key.currentState?.reload();
  }

  Future<void> _details(Map<String, dynamic> x, bool canManage) async {
    final name = TextEditingController(text: '${x['name'] ?? ''}');
    final folder = TextEditingController(text: '${x['folder'] ?? ''}');
    final usage = [for (final u in (x['usage'] as List? ?? const [])) '$u'];
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (x['kind'] == 'image')
              ClipRRect(
                borderRadius: BorderRadius.circular(AdminTheme.radius),
                child: AspectRatio(aspectRatio: 16 / 10, child: NetImage('${x['url']}', fit: BoxFit.contain)),
              )
            else
              ListTile(leading: Icon(_kindIcons[x['kind']] ?? Icons.insert_drive_file_rounded, size: 36), title: Text('${x['name']}'), subtitle: Text('${x['mime']}'), trailing: x['kind'] == 'audio' ? SoundPlayButton('${x['url']}') : null),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              Pill('${_kindLabels[x['kind']] ?? x['kind']}'),
              Pill(fmtBytes(x['bytes']), color: AdminColors.info),
              Pill('رفعه: ${x['by'] ?? '—'}', color: AdminColors.muted),
              Pill(fmtDate(x['createdAt']), color: AdminColors.muted),
            ]),
            const LuxDivider(label: 'أماكن الاستخدام', icon: Icons.link_rounded),
            Text(usage.isEmpty ? 'غير مستخدم حالياً في أي مكان' : usage.join('، '),
                style: TextStyle(color: usage.isEmpty ? AdminColors.muted : AdminColors.gold, fontWeight: FontWeight.w700)),
            const LuxDivider(label: 'البيانات', icon: Icons.edit_note_rounded),
            TextField(controller: name, enabled: canManage, decoration: const InputDecoration(labelText: 'الاسم')),
            const SizedBox(height: 8),
            TextField(controller: folder, enabled: canManage, decoration: const InputDecoration(labelText: 'المجلد', hintText: 'مثل: بنرات، نغمات، أيقونات')),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: '${x['url']}'));
                    showMsg(ctx, 'تم نسخ الرابط');
                  },
                  icon: const Icon(Icons.copy_rounded),
                  label: const Text('نسخ الرابط'),
                ),
              ),
              if (canManage) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: ActionButton(
                    onPressed: () async {
                      final ok = await runAction(ctx, widget.session,
                          () => widget.session.api.patch('/api/admin/library/${x['id']}', {'name': name.text.trim(), 'folder': folder.text.trim()}),
                          success: 'تم الحفظ');
                      if (ok && ctx.mounted) Navigator.pop(ctx, true);
                    },
                    icon: Icons.save_rounded,
                    label: 'حفظ',
                  ),
                ),
              ],
            ]),
            if (widget.session.can('storage.delete')) ...[
              const SizedBox(height: 8),
              ActionButton(
                outlined: true,
                danger: true,
                onPressed: () async {
                  final sure = await confirm(ctx, 'حذف «${x['name'] ?? 'الملف'}» نهائياً؟',
                      usage.isEmpty ? 'سيُحذف من المخزن السحابي ولا يمكن استرجاعه.' : 'الملف مستخدم في: ${usage.join('، ')}. حذفه سيُظهر مكانه فارغاً.',
                      danger: true, ok: 'حذف');
                  if (!sure || !ctx.mounted) return;
                  final ok = await runAction(ctx, widget.session, () => widget.session.api.delete('/api/admin/library/${x['id']}?force=1'), success: 'حُذف الملف');
                  if (ok && ctx.mounted) Navigator.pop(ctx, true);
                },
                icon: Icons.delete_forever_rounded,
                label: 'حذف الملف',
              ),
            ],
          ]),
        ),
      ),
    );
    name.dispose();
    folder.dispose();
    if (changed == true) _key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Loader(
      key: _key,
      session: widget.session,
      cacheKey: () => _path,
      load: () => widget.session.api.get(_path),
      builder: (context, d, reload) {
        final items = asMapList(d['items']);
        final folders = asMap(d['folders']);
        final counts = asMap(d['counts']);
        final canManage = d['canManage'] == true;
        // الشبكة كسولة: تُبنى المربعات الظاهرة فقط (المكتبة قد تحوي مئات الصور).
        return CustomScrollView(slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
            Row(children: [
              Expanded(child: StatTile(label: 'كل الملفات', value: fmtNum(d['total']), icon: Icons.inventory_2_rounded)),
              const SizedBox(width: 8),
              Expanded(child: StatTile(label: 'المساحة', value: fmtBytes(d['totalBytes']), icon: Icons.storage_rounded, color: AdminColors.info)),
              const SizedBox(width: 8),
              Expanded(child: StatTile(label: 'صور', value: fmtNum(counts['image'] ?? 0), icon: Icons.image_rounded, color: AdminColors.gold)),
            ]),
            const SizedBox(height: 10),
            if (widget.session.canAny(_uploadPerms)) Wrap(spacing: 8, runSpacing: 8, children: [
              for (final k in const ['image', 'video', 'audio', 'pdf'])
                ActionButton(outlined: true, onPressed: () => _upload(k), icon: _kindIcons[k], label: 'رفع ${_kindLabels[k]}'),
              ActionButton(
                onPressed: () async {
                  await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DesignLibraryPage(session: widget.session)));
                  if (mounted) reload();
                },
                icon: Icons.auto_awesome_mosaic_rounded,
                label: 'المكتبة الجاهزة',
              ),
            ]),
            const LuxDivider(label: 'التصفية', icon: Icons.filter_alt_rounded),
            TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'ابحث بالاسم أو المجلد'),
              onSubmitted: (v) {
                setState(() => _q = v.trim());
                reload();
              },
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final e in _kindLabels.entries)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      avatar: Icon(_kindIcons[e.key], size: 16),
                      label: Text(e.value),
                      selected: _kind == e.key,
                      onSelected: (_) {
                        setState(() => _kind = e.key);
                        reload();
                      },
                    ),
                  ),
              ]),
            ),
            if (folders.isNotEmpty) ...[
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: FilterChip(
                      avatar: const Icon(Icons.folder_open_rounded, size: 16),
                      label: const Text('كل المجلدات'),
                      selected: _folder.isEmpty,
                      onSelected: (_) {
                        setState(() => _folder = '');
                        reload();
                      },
                    ),
                  ),
                  for (final f in folders.entries)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: FilterChip(
                        avatar: const Icon(Icons.folder_rounded, size: 16),
                        label: Text('${f.key} (${f.value})'),
                        selected: _folder == f.key,
                        onSelected: (_) {
                          setState(() => _folder = f.key);
                          reload();
                        },
                      ),
                    ),
                ]),
              ),
            ],
            const SizedBox(height: 12),
              ]),
            ),
          ),
          if (items.isEmpty)
            const SliverToBoxAdapter(child: EmptyView('لا توجد ملفات مطابقة', icon: Icons.inventory_2_outlined))
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 30),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 170, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 0.82),
                itemCount: items.length,
                itemBuilder: (_, i) => MediaTile(item: items[i], onTap: () => _details(items[i], canManage)),
              ),
            ),
        ]);
      },
    );
  }
}

// ═══════════════════════ المخازن: كل الملفات المرفوعة ═══════════════════════
class StorageFilesPage extends StatefulWidget {
  final AdminSession session;
  const StorageFilesPage({super.key, required this.session});

  @override
  State<StorageFilesPage> createState() => _StorageFilesPageState();
}

class _StorageFilesPageState extends State<StorageFilesPage> {
  final _key = GlobalKey<LoaderState>();
  String _type = '';
  int _offset = 0;
  static const _types = {'': 'الكل', 'library': 'مكتبة التطبيق', 'user': 'رفع المستخدمين', 'chat': 'الدردشات', 'cv': 'السير الذاتية', 'kyc': 'التوثيق (خاص)'};

  @override
  Widget build(BuildContext context) {
    return Loader(
      key: _key,
      session: widget.session,
      cacheKey: () => '/api/admin/storage/files?limit=60&offset=$_offset${_type.isEmpty ? '' : '&type=$_type'}',
      load: () => widget.session.api.get('/api/admin/storage/files?limit=60&offset=$_offset${_type.isEmpty ? '' : '&type=$_type'}'),
      builder: (context, d, reload) {
        final items = asMapList(d['items']);
        final counts = asMap(d['counts']);
        final total = (d['total'] as num?)?.toInt() ?? 0;
        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
          children: [
            Row(children: [
              Expanded(child: StatTile(label: 'الملفات', value: fmtNum(total), icon: Icons.folder_copy_rounded)),
              const SizedBox(width: 8),
              Expanded(child: StatTile(label: 'في السحابة', value: fmtNum(counts['cloud'] ?? 0), icon: Icons.cloud_done_rounded, color: AdminColors.info)),
              const SizedBox(width: 8),
              Expanded(child: StatTile(label: 'محلياً', value: fmtNum(counts['local'] ?? 0), icon: Icons.sd_storage_rounded, color: AdminColors.gold)),
            ]),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final e in _types.entries)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      label: Text(e.value),
                      selected: _type == e.key,
                      onSelected: (_) {
                        setState(() {
                          _type = e.key;
                          _offset = 0;
                        });
                        reload();
                      },
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 10),
            if (items.isEmpty) const EmptyView('لا توجد ملفات', icon: Icons.folder_off_rounded),
            for (final x in items)
              Card(
                child: ListTile(
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: x['kind'] == 'image' && x['type'] != 'kyc'
                          ? NetImage('${x['url']}')
                          : Icon(_kindIcons[x['kind']] ?? Icons.insert_drive_file_rounded),
                    ),
                  ),
                  title: Text('${(x['name'] ?? '').toString().isNotEmpty ? x['name'] : x['label']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${x['label']} • ${x['mime']} • ${fmtBytes(x['bytes'])} • ${x['cloud'] == true ? 'سحابي' : 'محلي'}\n${fmtDate(x['createdAt'])}',
                      style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
                  isThreeLine: true,
                  trailing: PopupMenuButton<String>(
                    tooltip: 'خيارات الملف',
                    onSelected: (a) async {
                      if (a == 'copy') {
                        Clipboard.setData(ClipboardData(text: '${x['url']}'));
                        showMsg(context, 'تم نسخ الرابط');
                      } else if (a == 'delete') {
                        final sure = await confirm(context, 'حذف «${'${x['name'] ?? ''}'.isNotEmpty ? x['name'] : x['label']}» نهائياً؟',
                            'سيختفي من أي إعلان أو رسالة أو ملف يستخدمه. يُطلب تأكيد كلمة المرور.', danger: true, ok: 'حذف');
                        if (!sure || !context.mounted) return;
                        final ok = await runAction(context, widget.session, () => widget.session.api.delete('/api/admin/storage/files/${x['id']}'), success: 'حُذف الملف');
                        if (ok) reload();
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'copy', child: Text('نسخ الرابط')),
                      if (widget.session.can('storage.delete')) const PopupMenuItem(value: 'delete', child: Text('حذف نهائي', style: TextStyle(color: AdminColors.danger))),
                    ],
                  ),
                ),
              ),
            if (total > 60)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconButton(
                    tooltip: 'السابق',
                    onPressed: _offset == 0
                        ? null
                        : () {
                            setState(() => _offset = (_offset - 60).clamp(0, total));
                            reload();
                          },
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                  Text('${_offset + 1}–${(_offset + 60).clamp(0, total)} من $total'),
                  IconButton(
                    tooltip: 'التالي',
                    onPressed: _offset + 60 >= total
                        ? null
                        : () {
                            setState(() => _offset += 60);
                            reload();
                          },
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                ]),
              ),
          ],
        );
      },
    );
  }
}

/// التخزين السحابي (iDrive e2): الحالة والنقل والنسخ الاحتياطي.
class CloudStoragePage extends StatelessWidget {
  final AdminSession session;
  const CloudStoragePage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(14), children: [CloudPanel(session: session)]);
  }
}

/// حالة التخزين السحابي: عدد الملفات محلياً وفي السحابة، نقل القديمة، والنسخ الاحتياطي.
class CloudPanel extends StatefulWidget {
  final AdminSession session;
  const CloudPanel({super.key, required this.session});

  @override
  State<CloudPanel> createState() => CloudPanelState();
}

class CloudPanelState extends State<CloudPanel> {
  Map<String, dynamic>? _d;
  String? _error;
  Timer? _poll;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    try {
      final d = await widget.session.guard(() => widget.session.api.get('/api/admin/storage'));
      if (!mounted) return;
      setState(() {
        _d = d;
        _error = null;
      });
      final migrating = asMap(d['migration'])['migrating'] == true;
      _poll?.cancel();
      if (migrating) _poll = Timer(const Duration(seconds: 2), refresh);
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    }
  }

  Future<void> _act(String path, String ok) async {
    if (_busy) return;
    setState(() => _busy = true);
    await runAction(context, widget.session, () => widget.session.api.post(path), success: ok);
    if (!mounted) return;
    setState(() => _busy = false);
    await refresh();
  }

  /// اختيار نسخة، ثم عرض محتواها، ثم التأكيد. الخادم يحفظ الوضع الحالي قبل الاستبدال.
  Future<void> _restore(List<Map<String, dynamic>> backups) async {
    final pick = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.75),
          child: ListView(shrinkWrap: true, children: [
            const ListTile(title: Text('اختر النسخة', style: TextStyle(fontWeight: FontWeight.w800)), subtitle: Text('الأحدث أولاً. النسخة الأصغر كثيراً قد تكون فارغة.')),
            for (final b in backups)
              ListTile(
                leading: const Icon(Icons.history_rounded),
                title: Text(fmtDate(b['at'])),
                subtitle: Text(fmtBytes(b['size'])),
                onTap: () => Navigator.pop(ctx, b),
              ),
          ]),
        ),
      ),
    );
    if (pick == null || !mounted) return;
    setState(() => _busy = true);
    Map<String, dynamic> info = const {};
    final read = await runAction(context, widget.session, () async {
      info = asMap((await widget.session.api.get('/api/admin/storage/backup-info?key=${Uri.encodeQueryComponent('${pick['key']}')}'))['info']);
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (!read) return;
    final now = asMap(info['current']);
    final locked = (info['keys'] as num? ?? 0) - (info['readableKeys'] as num? ?? 0);
    final ok = await confirm(
      context,
      'استرداد نسخة ${fmtDate(pick['at'])}؟',
      'في النسخة: ${fmtNum(info['users'])} مستخدم، ${fmtNum(info['listings'])} إعلان، ${fmtNum(info['chats'])} محادثة، ${fmtNum(info['coins'])} حركة عملات.\n'
          'الموجود الآن: ${fmtNum(now['users'])} مستخدم، ${fmtNum(now['listings'])} إعلان.\n\n'
          'تحل النسخة محل كل البيانات الحالية، ويُحفظ الوضع الحالي نسخةً قبلها.'
          '${locked > 0 ? '\n\nتنبيه: ${fmtNum(locked)} من مفاتيح الربط في هذه النسخة لا يمكن فتحها، وستُدخلها من جديد.' : ''}',
      ok: 'استرداد',
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    await runAction(context, widget.session, () => widget.session.api.post('/api/admin/storage/restore', {'key': pick['key']}), success: 'تم استرداد النسخة');
    if (!mounted) return;
    setState(() => _busy = false);
    await refresh();
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) {
      return _error == null
          ? const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()))
          : ErrorView(_error!, onRetry: refresh);
    }
    final configured = d['configured'] == true;
    final c = asMap(d['counts']);
    final m = asMap(d['migration']);
    final backups = asMapList(d['backups']);
    final migrating = m['migrating'] == true;
    final total = (m['total'] as num?)?.toInt() ?? 0;
    final moved = (m['moved'] as num?)?.toInt() ?? 0;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: configured ? AdminColors.primary.withValues(alpha: 0.5) : AdminColors.gold.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(configured ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                color: configured ? AdminColors.primary : AdminColors.gold),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                configured ? 'متصل بالـ Bucket: ${d['bucket']}${d['autoBucket'] == true ? ' (أُنشئ تلقائياً)' : ''}' : 'التخزين السحابي غير مفعّل بعد',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            IconButton(tooltip: 'تحديث', onPressed: refresh, icon: const Icon(Icons.refresh_rounded)),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: StatTile(label: 'في السحابة', value: fmtNum(c['cloud']), icon: Icons.cloud_rounded)),
            const SizedBox(width: 8),
            Expanded(
              child: StatTile(
                label: 'محلياً (${fmtBytes(c['localBytes'])})',
                value: fmtNum(c['local']),
                icon: Icons.storage_rounded,
                color: (c['local'] ?? 0) == 0 ? AdminColors.primary : AdminColors.gold,
              ),
            ),
          ]),
          if (migrating) ...[
            const SizedBox(height: 10),
            Text('جاري نقل الملفات للسحابة: $moved من $total', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            LinearProgressIndicator(value: total == 0 ? null : moved / total),
          ] else if ((m['finishedAt'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('آخر نقل: $moved ملف${(m['failed'] ?? 0) != 0 ? ' • تعذّر ${m['failed']}' : ''} • ${fmtDate(m['finishedAt'])}',
                style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
          ],
          if (_error != null) Text('تعذر التحديث: $_error', style: const TextStyle(color: AdminColors.danger, fontSize: 12)),
          if ((m['lastError'] ?? '').toString().isNotEmpty)
            Text('آخر خطأ: ${m['lastError']}', style: const TextStyle(color: AdminColors.danger, fontSize: 12)),
          if ((d['error'] ?? '').toString().isNotEmpty)
            Text('خطأ في الاتصال: ${d['error']}', style: const TextStyle(color: AdminColors.danger, fontSize: 12)),
          const SizedBox(height: 10),
          if (widget.session.can('storage.backup')) Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              onPressed: !configured || _busy || migrating || (c['local'] ?? 0) == 0
                  ? null
                  : () => _act('/api/admin/storage/migrate', 'بدأ نقل الصور والملفات القديمة للسحابة'),
              icon: const Icon(Icons.drive_folder_upload_rounded),
              label: const Text('نقل الملفات القديمة'),
            ),
            OutlinedButton.icon(
              onPressed: !configured || _busy ? null : () => _act('/api/admin/storage/backup', 'تم رفع نسخة احتياطية من كل البيانات'),
              icon: const Icon(Icons.backup_rounded),
              label: const Text('نسخة احتياطية الآن'),
            ),
            if (widget.session.profile?.role == 'owner')
              OutlinedButton.icon(
                onPressed: !configured || _busy || backups.isEmpty ? null : () => _restore(backups),
                icon: const Icon(Icons.settings_backup_restore_rounded),
                label: const Text('استرداد نسخة'),
              ),
          ]),
          const SizedBox(height: 8),
          Text(
            backups.isEmpty
                ? 'تُرفع نسخة كل 6 ساعات بعد تفعيل التخزين (يُحتفظ بآخر 60 نسخة).'
                : 'آخر نسخة احتياطية: ${fmtDate(backups.first['at'])} • ${fmtBytes(backups.first['size'])} • عدد النسخ ${backups.length}',
            style: const TextStyle(color: AdminColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 4),
          const Text(
            'إذا انتهت قاعدة البيانات المجانية وبدأ السيرفر بقاعدة فارغة، تُستعاد آخر نسخة تلقائياً بشرط ضبط مفاتيح التخزين في متغيرات Render (E2_ENDPOINT و E2_ACCESS_KEY_ID و E2_SECRET_ACCESS_KEY).',
            style: TextStyle(color: AdminColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
