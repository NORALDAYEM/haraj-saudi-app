import 'dart:typed_data';

import '../core/ui_text.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../main.dart';
import 'shared/uib_widgets.dart';
import 'ui_kit.dart';
import 'experience/experience.dart' show PermissionsFlow;

class _Photo {
  /// فارغة لصورة مرفوعة من قبل.
  final Uint8List? bytes;
  String? url;
  String? error;
  _Photo(this.bytes, [this.url]);
  bool get uploading => url == null && error == null;
}

/// اختيار صور وفيديو الإعلان ورفعها للسيرفر فوراً، مع قواعد الإدارة
/// (أقل عدد صور، أقصى عدد، الفيديو إجباري/اختياري/معطّل).
class ListingMediaPicker extends StatefulWidget {
  final HarajState st;
  /// قواعد القسم المختار: أقل عدد صور، والفيديو.
  final int minPhotos;
  final String videoMode;

  /// صور مرفوعة من قبل، عند تعديل صنف.
  final List<String> initial;
  ListingMediaPicker({super.key, required this.st, int? minPhotos, String? videoMode, this.initial = const []})
      : minPhotos = minPhotos ?? st.minPhotos,
        videoMode = videoMode ?? st.videoMode;

  @override
  State<ListingMediaPicker> createState() => ListingMediaPickerState();
}

class ListingMediaPickerState extends State<ListingMediaPicker> {
  late final List<_Photo> _photos = [for (final u in widget.initial) _Photo(null, u)];
  Uint8List? _videoBytes;
  String? _videoUrl;
  String? _videoError;
  bool _videoUploading = false;

  List<String> get photoUrls => [for (final p in _photos) if (p.url != null) p.url!];
  String get videoUrl => _videoUrl ?? '';
  bool get busy => _videoUploading || _photos.any((p) => p.uploading);

  /// رسالة توضح الناقص قبل النشر، أو null إذا كل شيء مكتمل.
  String? validate() {
    if (busy) return 'انتظر حتى يكتمل رفع الصور والفيديو';
    if (photoUrls.length < widget.minPhotos) {
      return 'أضف ${widget.minPhotos} صور على الأقل (أضفت ${photoUrls.length})';
    }
    if (widget.videoMode == 'required' && videoUrl.isEmpty) return 'أضف مقطع فيديو للإعلان';
    return null;
  }

  void clear() => setState(() {
        _photos.clear();
        _videoBytes = null;
        _videoUrl = null;
        _videoError = null;
      });

  Future<void> _upload(_Photo p) async {
    try {
      final url = await widget.st.uploadImage(p.bytes!, contentType: imageMimeOf(p.bytes!));
      if (mounted) setState(() => p.url = url);
    } catch (e) {
      if (mounted) setState(() => p.error = friendlyError(e));
    }
  }

  Future<void> _addPhotos(ImageSource source) async {
    final st = widget.st;
    final room = st.maxPhotos - _photos.length;
    if (room <= 0) {
      showAppSnack(context, 'وصلت للحد الأقصى ${st.maxPhotos} صور', error: true);
      return;
    }
    if (!await PermissionsFlow.rationale(context, st, source == ImageSource.camera ? 'camera' : 'photos')) return;
    if (!mounted) return;
    try {
      final picker = ImagePicker();
      final List<XFile> files;
      if (source == ImageSource.camera) {
        final one = await picker.pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 80);
        files = one == null ? const [] : [one];
      } else {
        files = await picker.pickMultiImage(maxWidth: 1600, maxHeight: 1600, imageQuality: 80, limit: room > 1 ? room : null);
      }
      for (final f in files.take(room)) {
        final p = _Photo(await f.readAsBytes());
        setState(() => _photos.add(p));
        await _upload(p);
      }
    } catch (_) {
      if (mounted) showAppSnack(context, 'تعذر الوصول للصور أو الكاميرا. تحقق من الأذونات.', error: true);
    }
  }

  Future<void> _addVideo(ImageSource source) async {
    final st = widget.st;
    if (!await PermissionsFlow.rationale(context, st, source == ImageSource.camera ? 'camera' : 'photos')) return;
    try {
      final f = await ImagePicker().pickVideo(source: source, maxDuration: Duration(seconds: st.maxVideoSeconds));
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (bytes.length > st.maxVideoMB * 1024 * 1024) {
        if (mounted) {
          showAppSnack(context, 'حجم الفيديو ${(bytes.length / 1048576).toStringAsFixed(1)} ميجا والحد ${st.maxVideoMB} ميجا. صوّر مقطعاً أقصر.',
              error: true);
        }
        return;
      }
      setState(() {
        _videoBytes = bytes;
        _videoUrl = null;
        _videoError = null;
        _videoUploading = true;
      });
      final url = await st.uploadVideo(bytes);
      if (mounted) setState(() => _videoUrl = url);
    } catch (e) {
      if (mounted) setState(() => _videoError = friendlyError(e));
    } finally {
      if (mounted) setState(() => _videoUploading = false);
    }
  }

  Future<void> _chooseSource({required bool video}) async {
    final source = await showUiaSheet<ImageSource>(
      context,
      builder: (ctx) => SheetBody(
        title: video ? 'فيديو الإعلان' : 'صور الإعلان',
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(video ? Icons.video_library_outlined : Icons.photo_library_outlined),
            title: Text(video ? 'اختيار فيديو من المعرض' : 'اختيار صور من المعرض'),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(video ? Icons.videocam_outlined : Icons.photo_camera_outlined),
            title: Text(video ? 'تصوير فيديو' : 'التقاط صورة'),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
        ],
      ),
    );
    if (source == null || !mounted) return;
    if (video) {
      await _addVideo(source);
    } else {
      await _addPhotos(source);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final p = context.palette;
    final done = photoUrls.length;
    final enough = done >= widget.minPhotos;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(
          Icons.photo_library_rounded,
          'صور الإعلان',
          TagChip(widget.minPhotos > 0 ? '$done / ${widget.minPhotos} إجباري' : '$done / ${st.maxPhotos}',
              color: enough ? p.success : p.danger),
        ),
        const SizedBox(height: 4),
        Text('الصورة الأولى هي غلاف الإعلان. اضغط «غلاف» على أي صورة لتغييره.', style: context.txSub),
        const SizedBox(height: 8),
        SizedBox(
          height: 120,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              if (_photos.length < st.maxPhotos)
                _AddTile(icon: Icons.add_a_photo_rounded, label: 'إضافة صور', onTap: () => _chooseSource(video: false)),
              for (var i = 0; i < _photos.length; i++) _photoTile(i),
            ],
          ),
        ),
        if (widget.videoMode != 'off') ...[
          const SizedBox(height: 16),
          _heading(
            Icons.videocam_rounded,
            'فيديو الإعلان',
            TagChip(widget.videoMode == 'required' ? 'إجباري' : 'اختياري',
                color: widget.videoMode == 'required' ? p.danger : p.muted),
          ),
          const SizedBox(height: 4),
          Text('حتى ${st.maxVideoSeconds} ث • ${st.maxVideoMB} ميجا', style: context.txSub),
          const SizedBox(height: 8),
          _videoBytes == null
              ? _AddTile(
                  icon: Icons.video_call_rounded,
                  label: 'إضافة مقطع فيديو',
                  wide: true,
                  onTap: () => _chooseSource(video: true),
                )
              : Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.card,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _videoError != null ? p.danger : p.border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [p.primaryDark, p.primary]),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: _videoUploading
                            ? const Padding(
                                padding: EdgeInsets.all(15),
                                child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                              )
                            : const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 32),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _videoUploading
                                  ? 'جاري رفع الفيديو...'
                                  : _videoError != null
                                      ? 'تعذر رفع الفيديو'
                                      : 'الفيديو جاهز ✓',
                              style: context.txStrong.copyWith(color: _videoError != null ? p.danger : p.ink),
                            ),
                            Text(
                              _videoError ?? '${(_videoBytes!.length / 1048576).toStringAsFixed(1)} ميجا',
                              style: context.txSub,
                            ),
                          ],
                        ),
                      ),
                      if (_videoUrl != null)
                        IconButton(
                          tooltip: 'معاينة',
                          onPressed: () => Navigator.push(
                              context, MaterialPageRoute(builder: (_) => VideoPlayerPage(url: _videoUrl!))),
                          icon: const Icon(Icons.visibility_outlined),
                        ),
                      IconButton(
                        tooltip: 'إزالة',
                        onPressed: _videoUploading
                            ? null
                            : () => setState(() {
                                  _videoBytes = null;
                                  _videoUrl = null;
                                  _videoError = null;
                                }),
                        icon: Icon(Icons.delete_outline_rounded, color: p.danger),
                      ),
                    ],
                  ),
                ),
        ],
      ],
    );
  }

  /// عنوان القسم وحالته، وتنزل الحالة سطراً إن ضاق العرض.
  Widget _heading(IconData icon, String title, Widget status) => Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: context.palette.primary),
              const SizedBox(width: 8),
              Text(title, style: context.txCard),
            ],
          ),
          status,
        ],
      );

  Widget _photoTile(int i) {
    final p = context.palette;
    final photo = _photos[i];
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 120,
          height: 120,
          child: Stack(
            fit: StackFit.expand,
            children: [
              photo.bytes == null ? NetworkPhoto(url: photo.url!, borderRadius: BorderRadius.zero) : Image.memory(photo.bytes!, fit: BoxFit.cover),
              if (photo.uploading)
                const ColoredBox(
                  color: Color(0x66000000),
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)),
                ),
              if (photo.error != null)
                Material(
                  color: p.danger.withValues(alpha: 0.75),
                  child: InkWell(
                    onTap: () {
                      setState(() => photo.error = null);
                      _upload(photo);
                    },
                    child: const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.refresh_rounded, color: Colors.white),
                          Text('إعادة', style: TextStyle(color: Colors.white, fontSize: 12.5)),
                        ],
                      ),
                    ),
                  ),
                ),
              if (photo.url != null)
                PositionedDirectional(
                  bottom: 0,
                  start: 0,
                  child: i == 0
                      ? Padding(
                          padding: const EdgeInsets.all(8),
                          child: TagChip('الغلاف', color: p.gold, solid: true),
                        )
                      : InkWell(
                          onTap: () => setState(() => _photos.insert(0, _photos.removeAt(i))),
                          child: const Padding(
                            padding: EdgeInsets.fromLTRB(8, 16, 8, 8),
                            child: TagChip('غلاف', icon: Icons.star_border_rounded, color: Color(0xCC000000), solid: true),
                          ),
                        ),
                ),
              PositionedDirectional(
                top: 0,
                end: 0,
                child: IconButton(
                  tooltip: 'إزالة الصورة',
                  onPressed: photo.uploading ? null : () => setState(() => _photos.removeAt(i)),
                  icon: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(color: Color(0x99000000), shape: BoxShape.circle),
                    child: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool wide;
  const _AddTile({required this.icon, required this.label, required this.onTap, this.wide = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: p.primary.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          width: wide ? double.infinity : 120,
          constraints: BoxConstraints(minHeight: wide ? 72 : 120),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.primary.withValues(alpha: 0.45), width: 1.4),
          ),
          child: wide
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, color: p.primary),
                    const SizedBox(width: 8),
                    Flexible(child: Text(label, style: context.txStrong.copyWith(color: p.primary))),
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, color: p.primary, size: 28),
                    const SizedBox(height: 4),
                    Text(label, textAlign: TextAlign.center, style: context.txTiny.copyWith(color: p.primary)),
                  ],
                ),
        ),
      ),
    );
  }
}

/// بطاقة تشغيل فيديو الإعلان في صفحة التفاصيل.
class ListingVideoCard extends StatelessWidget {
  final String url;
  final String cover;
  const ListingVideoCard({super.key, required this.url, required this.cover});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Material(
        color: Colors.black,
        child: InkWell(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => VideoPlayerPage(url: url))),
          child: SizedBox(
            height: 180,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Opacity(opacity: 0.55, child: NetworkPhoto(url: cover, width: double.infinity)),
                Center(
                  child: GlassBox(
                    radius: 40,
                    opacity: 0.25,
                    padding: const EdgeInsets.all(14),
                    child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 44),
                  ),
                ),
                PositionedDirectional(
                  bottom: 12,
                  start: 12,
                  end: 12,
                  child: Row(
                    children: [
                      Icon(Icons.videocam_rounded, color: p.goldLight, size: 18),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text('شاهد فيديو الإعلان', style: context.txStrong.copyWith(color: Colors.white)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// مشغّل فيديو بملء الشاشة.
class VideoPlayerPage extends StatefulWidget {
  final String url;
  /// ترويسات للملفات الخاصة (مثل فيديو التوثيق للمشرفين).
  final Map<String, String> headers;
  const VideoPlayerPage({super.key, required this.url, this.headers = const {}});

  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage> {
  late VideoPlayerController _c;
  String? _error;

  @override
  void initState() {
    super.initState();
    _open();
  }

  void _open() {
    _c = VideoPlayerController.networkUrl(Uri.parse(widget.url), httpHeaders: widget.headers);
    _c.addListener(_tick);
    _c.initialize().then((_) {
      if (!mounted) return;
      setState(() {});
      _c.play();
    }, onError: (Object _) {
      if (mounted) setState(() => _error = 'تعذر تشغيل الفيديو. تحقق من الإنترنت وحاول مجدداً.');
    });
  }

  void _retry() {
    _c.removeListener(_tick);
    _c.dispose();
    setState(() {
      _error = null;
      _open();
    });
  }

  void _tick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_tick);
    _c.dispose();
    super.dispose();
  }

  String _fmt(Duration d) =>
      '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final v = _c.value;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: const Text('فيديو الإعلان')),
      body: Center(
        child: _error != null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, style: context.txBody.copyWith(color: Colors.white70), textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _retry,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
              )
            : !v.isInitialized
                ? const CircularProgressIndicator(color: Colors.white)
                : GestureDetector(
                    onTap: () => v.isPlaying ? _c.pause() : _c.play(),
                    child: AspectRatio(
                      aspectRatio: v.aspectRatio,
                      child: Stack(
                        alignment: Alignment.bottomCenter,
                        children: [
                          VideoPlayer(_c),
                          if (!v.isPlaying)
                            const Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white70, size: 72)),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Row(
                                children: [
                                  Text(_fmt(v.position), style: const TextStyle(color: Colors.white, fontSize: 12.5)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: VideoProgressIndicator(_c,
                                        allowScrubbing: true,
                                        colors: const VideoProgressColors(playedColor: Colors.white)),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(_fmt(v.duration), style: const TextStyle(color: Colors.white, fontSize: 12.5)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
      ),
    );
  }
}
