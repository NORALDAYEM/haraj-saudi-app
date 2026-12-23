import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import '../core/ui_text.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../main.dart';
import 'media.dart';
import 'shared/uib_widgets.dart';

/// تسجيل رسالة صوتية (AAC/M4A).
class VoiceRecorder {
  final AudioRecorder _rec = AudioRecorder();
  DateTime? _startedAt;
  String? _path;

  bool get recording => _startedAt != null;
  Duration get elapsed => _startedAt == null ? Duration.zero : DateTime.now().difference(_startedAt!);

  Future<bool> start() async {
    if (!await _rec.hasPermission()) return false;
    final dir = await getTemporaryDirectory();
    _path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 44100), path: _path!);
    _startedAt = DateTime.now();
    return true;
  }

  /// يوقف التسجيل ويعيد البايتات والمدة، أو null إذا كان قصيراً جداً.
  Future<(List<int>, int)?> stop() async {
    final dur = elapsed.inSeconds;
    _startedAt = null;
    final path = await _rec.stop() ?? _path;
    if (path == null) return null;
    final f = File(path);
    if (!await f.exists()) return null;
    final bytes = await f.readAsBytes();
    unawaited(f.delete().then((_) => null, onError: (_) => null));
    if (dur < 1 || bytes.length < 1000) return null;
    return (bytes, dur);
  }

  Future<void> cancel() async {
    _startedAt = null;
    final path = await _rec.stop();
    if (path != null) {
      unawaited(File(path).delete().then((_) => null, onError: (_) => null));
    }
  }

  Future<void> dispose() => _rec.dispose();
}

/// فقاعة رسالة صوتية مع تشغيل وإيقاف وشريط تقدم.
class VoiceBubble extends StatefulWidget {
  final String url;
  final int? durationSec;
  final Color color;
  const VoiceBubble({super.key, required this.url, this.durationSec, required this.color});

  @override
  State<VoiceBubble> createState() => _VoiceBubbleState();
}

class _VoiceBubbleState extends State<VoiceBubble> {
  final AudioPlayer _player = AudioPlayer();
  PlayerState _state = PlayerState.stopped;
  Duration _pos = Duration.zero;
  Duration _dur = Duration.zero;
  final List<StreamSubscription<Object?>> _subs = [];

  @override
  void initState() {
    super.initState();
    _dur = Duration(seconds: widget.durationSec ?? 0);
    _subs.add(_player.onPlayerStateChanged.listen((s) => mounted ? setState(() => _state = s) : null));
    _subs.add(_player.onPositionChanged.listen((p) => mounted ? setState(() => _pos = p) : null));
    _subs.add(_player.onDurationChanged.listen((d) => mounted ? setState(() => _dur = d) : null));
    _subs.add(_player.onPlayerComplete.listen((_) => mounted ? setState(() => _pos = Duration.zero) : null));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    try {
      if (_state == PlayerState.playing) {
        await _player.pause();
      } else if (_state == PlayerState.paused) {
        await _player.resume();
      } else {
        await _player.play(UrlSource(widget.url));
      }
    } catch (_) {
      if (mounted) showAppSnack(context, 'تعذر تشغيل الرسالة الصوتية', error: true);
    }
  }

  String _fmt(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final playing = _state == PlayerState.playing;
    final total = _dur.inMilliseconds == 0 ? 1 : _dur.inMilliseconds;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 240),
      child: Row(
        children: [
          IconButton(
            tooltip: playing ? 'إيقاف' : 'تشغيل',
            onPressed: _toggle,
            icon: Icon(playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded, color: widget.color, size: 36),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (_pos.inMilliseconds / total).clamp(0.0, 1.0),
                    minHeight: 4,
                    color: widget.color,
                    backgroundColor: widget.color.withValues(alpha: 0.25),
                  ),
                ),
                const SizedBox(height: 4),
                Text(_fmt(playing || _pos > Duration.zero ? _pos : _dur),
                    style: context.txTiny.copyWith(color: widget.color)),
              ],
            ),
          ),
          Icon(Icons.mic_rounded, size: 16, color: widget.color.withValues(alpha: 0.7)),
        ],
      ),
    );
  }
}

/// عرض مرفق داخل فقاعة الدردشة.
class AttachmentView extends StatelessWidget {
  final ChatAttachment a;
  final bool mine;
  const AttachmentView({super.key, required this.a, required this.mine});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = mine ? Colors.white : p.primary;
    switch (a.type) {
      case 'audio':
        return VoiceBubble(url: a.url, durationSec: a.durationSec, color: fg);
      case 'video':
        return GestureDetector(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => VideoPlayerPage(url: a.url))),
          child: Container(
            width: 220,
            height: 140,
            decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(12)),
            child: const Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 52)),
          ),
        );
      default:
        return GestureDetector(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => Scaffold(
                backgroundColor: Colors.black,
                appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
                body: InteractiveViewer(maxScale: 5, child: Center(child: Image.network(a.url))),
              ),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              a.url,
              width: 220,
              height: 220,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, progress) => progress == null
                  ? child
                  : const SizedBox(width: 220, height: 220, child: Center(child: CircularProgressIndicator())),
              errorBuilder: (context, error, stack) =>
                  const SizedBox(width: 220, height: 120, child: Center(child: Icon(Icons.broken_image_outlined))),
            ),
          ),
        );
    }
  }
}
