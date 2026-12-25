import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:video_player/video_player.dart';

import '../core/ui_text.dart';
import '../main.dart';
import 'experience/experience.dart' show AmbienceEffects;

/// خلفية الثيم خلف كل الشاشات: الفيديو أو الصورة بحركتها، ثم تغطية بلون الأرضية تحفظ وضوح النصوص، ثم التأثير المتحرك.
/// تتوقف الحركة حين يوقفها المستخدم أو يطلب جهازه تقليل الحركة أو يخرج من التطبيق.
class ThemeSceneView extends StatefulWidget {
  final ThemeScene scene;
  final bool moving;

  /// بلا تغطية: لعرض الصورة نفسها في صفحة اختيار الثيم.
  final bool bare;
  const ThemeSceneView(this.scene, {super.key, this.moving = true, this.bare = false});

  @override
  State<ThemeSceneView> createState() => _ThemeSceneViewState();
}

class _ThemeSceneViewState extends State<ThemeSceneView> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _move = AnimationController(vsync: this, duration: const Duration(seconds: 24));
  VideoPlayerController? _video;
  String _url = '';
  bool _on = false;
  bool _front = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ThemeSceneView old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _front = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    if (mounted) setState(_sync);
  }

  void _sync() {
    _on = widget.moving && _front && !MediaQuery.disableAnimationsOf(context);
    final duration = Duration(milliseconds: (24000 / widget.scene.speed.clamp(0.2, 3)).round());
    if (_move.duration != duration) {
      _move.duration = duration;
      if (_move.isAnimating) _move.repeat(reverse: true);
    }
    if (_on && widget.scene.motion != 'none') {
      if (!_move.isAnimating) _move.repeat(reverse: true);
    } else {
      _move.stop();
    }
    final url = widget.moving ? widget.scene.video : '';
    if (url != _url) {
      _url = url;
      _video?.dispose();
      _video = null;
      if (url.isNotEmpty) {
        final c = _video = VideoPlayerController.networkUrl(Uri.parse(url), videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
        c.initialize().then((_) async {
          if (!mounted || _video != c) return;
          await c.setVolume(0);
          await c.setLooping(true);
          if (!mounted || _video != c) return;
          if (_on) await c.play();
          if (mounted) setState(() {});
        }).catchError((Object _) {}); // تبقى الصورة مكانه.
      }
    } else if (_video case final c? when c.value.isInitialized) {
      _on ? c.play() : c.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _video?.dispose();
    _move.dispose();
    super.dispose();
  }

  Widget _moved(Widget child) => switch (widget.scene.motion) {
        'none' => child,
        final motion => AnimatedBuilder(
            animation: _move,
            child: child,
            builder: (context, child) {
              final t = Curves.easeInOut.transform(_move.value), size = MediaQuery.sizeOf(context);
              return switch (motion) {
                'pan' => Transform.translate(offset: Offset((t - 0.5) * size.width * 0.11, 0), child: Transform.scale(scale: 1.13, child: child)),
                'float' => Transform.translate(offset: Offset(0, math.sin(t * math.pi) * -size.height * 0.03), child: Transform.scale(scale: 1.09, child: child)),
                _ => Transform.scale(scale: 1 + 0.12 * t, child: child),
              };
            }),
      };

  @override
  Widget build(BuildContext context) {
    final s = widget.scene, video = _video;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final shade = (dark ? s.shadeDark : s.shadeLight) / 100;
    Widget? picture;
    if (video != null && video.value.isInitialized) {
      picture = FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: SizedBox(width: video.value.size.width, height: video.value.size.height, child: VideoPlayer(video)));
    } else if (s.image.isNotEmpty) {
      picture = _moved(SizedBox.expand(
        child: Image.network(
          s.image,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          excludeFromSemantics: true,
          frameBuilder: (_, child, frame, now) => now ? child : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: const Duration(milliseconds: 450), child: child),
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
      ));
    }
    if (picture != null && s.blur > 0) picture = ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: s.blur, sigmaY: s.blur), child: picture);
    return IgnorePointer(
      child: ClipRect(
        child: Stack(fit: StackFit.expand, children: [
          if (picture != null) RepaintBoundary(child: picture),
          if (picture != null && !widget.bare) ColoredBox(color: context.palette.surface.withValues(alpha: shade)),
          if (s.effect.isNotEmpty && _on)
            RepaintBoundary(child: AmbienceEffects(cfg: {'type': s.effect, 'density': s.density, 'speed': s.speed, 'color': s.color, 'opacity': 0.55})),
        ]),
      ),
    );
  }
}
