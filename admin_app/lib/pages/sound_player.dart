import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../ui.dart';

/// النغمات المدمجة داخل التطبيق وملفاتها.
const kToneAssets = {'haraj': 'assets/sounds/haraj_notify.wav', 'chime': 'assets/sounds/chime.wav', 'bell': 'assets/sounds/bell.wav', 'pop': 'assets/sounds/pop.wav', 'ring': 'assets/sounds/ring.wav'};

/// زر تشغيل وإيقاف لأي ملف صوتي: رابط من المخازن أو نغمة مدمجة. تشغيل صوت يوقف ما قبله.
class SoundPlayButton extends StatefulWidget {
  /// رابط https أو معرّف نغمة مدمجة.
  final String source;
  final double volume;
  const SoundPlayButton(this.source, {super.key, this.volume = 1});

  static bool playable(String s) => s.startsWith('https://') || kToneAssets.containsKey(s);

  @override
  State<SoundPlayButton> createState() => _SoundPlayButtonState();
}

class _SoundPlayButtonState extends State<SoundPlayButton> {
  static _SoundPlayButtonState? _active;
  VideoPlayerController? _c;
  bool _loading = false;

  void _tick() {
    final v = _c?.value;
    if (v == null) return;
    if (v.hasError || (v.isInitialized && v.position >= v.duration && !v.isPlaying)) _stop();
  }

  void _stop() {
    final c = _c;
    _c = null;
    _loading = false;
    if (_active == this) _active = null;
    c?.removeListener(_tick);
    c?.dispose();
    if (mounted) setState(() {});
  }

  Future<void> _toggle() async {
    if (_c != null) return _stop();
    _active?._stop();
    _active = this;
    final asset = kToneAssets[widget.source];
    final c = asset != null ? VideoPlayerController.asset(asset) : VideoPlayerController.networkUrl(Uri.parse(widget.source));
    setState(() {
      _c = c;
      _loading = true;
    });
    try {
      await c.initialize();
      if (_c != c) return;
      await c.setVolume(widget.volume.clamp(0, 1));
      await c.play();
      if (_c != c) return;
      c.addListener(_tick);
      if (mounted) setState(() => _loading = false);
    } catch (_) {
      if (_c == c) _stop();
      if (mounted) showMsg(context, 'تعذر تشغيل الملف الصوتي. تأكد من الاتصال ومن صيغة الملف.', error: true);
    }
  }

  @override
  void didUpdateWidget(SoundPlayButton old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source && _c != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _stop());
    }
  }

  @override
  void dispose() {
    final c = _c;
    _c = null;
    if (_active == this) _active = null;
    c?.removeListener(_tick);
    c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
        tooltip: _c == null ? 'تشغيل' : 'إيقاف',
        onPressed: SoundPlayButton.playable(widget.source) ? _toggle : null,
        icon: _loading
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : Icon(_c == null ? Icons.play_arrow_rounded : Icons.stop_rounded),
      );
}
