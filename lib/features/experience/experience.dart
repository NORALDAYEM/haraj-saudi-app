import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import '../../core/ui_text.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../core/local_notify.dart';
import '../../core/push.dart';
import '../../main.dart';
import '../shared/uia_widgets.dart';

Color? _hex(Object? v) {
  final s = '${v ?? ''}';
  if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(s)) return null;
  return Color(int.parse('FF${s.substring(1)}', radix: 16));
}

Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<String> _list(Object? v) => [for (final x in (v as List? ?? const [])) '$x'];

bool _inWindow(Map<String, dynamic> m) {
  final now = DateTime.now().toUtc();
  final s = DateTime.tryParse('${m['startAt'] ?? ''}');
  final e = DateTime.tryParse('${m['endAt'] ?? ''}');
  return (s == null || !now.isBefore(s)) && (e == null || now.isBefore(e));
}

// ═══════════════════════ الموسيقى ═══════════════════════

/// موسيقى الخلفية: تعمل في الشاشات المحددة من الإدارة، وتتوقف عند الخروج من التطبيق،
/// ويستطيع المستخدم كتمها إن سمحت الإدارة.
class AmbienceMusic {
  AmbienceMusic._();
  static final AmbienceMusic instance = AmbienceMusic._();
  static const _kMuted = 'ambience_music_muted';

  final AudioPlayer _player = AudioPlayer();
  final Map<String, int> _screens = {};
  Map<String, dynamic> _cfg = const {};
  String _playingUrl = '';
  bool _foreground = true;
  bool? _userMuted;
  final ValueNotifier<bool> muted = ValueNotifier(false);

  bool get available => _cfg['enabled'] == true && '${_cfg['url'] ?? ''}'.startsWith('https://');
  bool get userCanMute => _cfg['userCanMute'] != false;

  Future<void> _loadPref() async {
    if (_userMuted != null) return;
    try {
      final p = await SharedPreferences.getInstance();
      _userMuted = p.getBool(_kMuted);
    } catch (_) {}
  }

  Future<void> setMuted(bool v) async {
    _userMuted = v;
    muted.value = v;
    try {
      (await SharedPreferences.getInstance()).setBool(_kMuted, v);
    } catch (_) {}
    await _sync();
  }

  void configure(Map<String, dynamic> cfg) {
    _cfg = cfg;
    unawaited(_sync());
  }

  void enter(String screen) {
    _screens[screen] = (_screens[screen] ?? 0) + 1;
    unawaited(_sync());
  }

  void leave(String screen) {
    final n = (_screens[screen] ?? 1) - 1;
    if (n <= 0) {
      _screens.remove(screen);
    } else {
      _screens[screen] = n;
    }
    unawaited(_sync());
  }

  void lifecycle(AppLifecycleState s) {
    _foreground = s == AppLifecycleState.resumed;
    unawaited(_sync());
  }

  Future<void> _sync() async {
    await _loadPref();
    final isMuted = userCanMute ? (_userMuted ?? (_cfg['startMuted'] == true)) : false;
    muted.value = isMuted;
    final where = _list(_cfg['screens']);
    final here = where.contains('all') || where.any((w) => (_screens[w] ?? 0) > 0);
    final should = available && _foreground && here && !isMuted;
    try {
      if (!should) {
        if (_player.state == PlayerState.playing) await _player.pause();
        return;
      }
      final url = '${_cfg['url']}';
      await _player.setVolume(((_cfg['volume'] as num?)?.toDouble() ?? 0.35).clamp(0, 1).toDouble());
      await _player.setReleaseMode(_cfg['loop'] == false ? ReleaseMode.stop : ReleaseMode.loop);
      if (_playingUrl != url) {
        _playingUrl = url;
        await _player.play(UrlSource(url));
      } else if (_player.state != PlayerState.playing) {
        await _player.resume();
      }
    } catch (_) {}
  }
}

// ═══════════════════════ المسرح: فيديو + تأثيرات + موسيقى ═══════════════════════

/// يضيف الخلفيات الحية لشاشة: فيديو خلف المحتوى، وتأثيرات متحركة فوقه، ويُعلم الموسيقى بالشاشة الحالية.
class AmbienceStage extends StatefulWidget {
  final HarajState st;
  final String screen;
  final String? videoTarget;
  final Widget child;
  const AmbienceStage({super.key, required this.st, required this.screen, required this.child, this.videoTarget});

  @override
  State<AmbienceStage> createState() => _AmbienceStageState();
}

class _AmbienceStageState extends State<AmbienceStage> {
  @override
  void initState() {
    super.initState();
    AmbienceMusic.instance.enter(widget.screen);
  }

  @override
  void dispose() {
    AmbienceMusic.instance.leave(widget.screen);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.st,
      builder: (context, _) {
        final cfg = widget.st.ambienceCfg;
        final music = _map(cfg['music']);
        final sig = music.toString();
        if (sig != _lastMusicSig) {
          _lastMusicSig = sig;
          AmbienceMusic.instance.configure(music);
        }
        final effect = _map(cfg['effect']);
        final where = _list(effect['screens']);
        // «كل التطبيق» تُرسم مرة واحدة في الخلفية العامة، فلا تتكرر فوق الرئيسية أو الدخول.
        final here = where.contains(widget.screen) && (widget.screen == 'all' || !where.contains('all'));
        final showEffect = effect['enabled'] == true && here && _inWindow(effect);
        final target = widget.videoTarget;
        return Stack(fit: StackFit.expand, children: [
          if (target != null) Positioned.fill(child: AmbienceVideo(st: widget.st, target: target)),
          widget.child,
          if (showEffect) Positioned.fill(child: IgnorePointer(child: AmbienceEffects(cfg: effect))),
        ]);
      },
    );
  }

  static String _lastMusicSig = '';
}

/// فيديو الخلفية المتكرر (بدون صوت عادةً) بشفافية وتمويه وتظليل من الإدارة.
class AmbienceVideo extends StatefulWidget {
  final HarajState st;
  final String target;
  const AmbienceVideo({super.key, required this.st, required this.target});

  @override
  State<AmbienceVideo> createState() => _AmbienceVideoState();
}

class _AmbienceVideoState extends State<AmbienceVideo> {
  VideoPlayerController? _c;
  String _url = '';

  @override
  void initState() {
    super.initState();
    widget.st.addListener(_check);
    _check();
  }

  @override
  void dispose() {
    widget.st.removeListener(_check);
    _c?.dispose();
    super.dispose();
  }

  Map<String, dynamic> get _cfg => _map(widget.st.ambienceCfg['video']);

  String _sig = '';

  void _check() {
    final v = _cfg;
    final sig = v.toString();
    if (sig == _sig) return;
    _sig = sig;
    final on = v['enabled'] == true && _list(v['targets']).contains(widget.target);
    final url = on ? '${v['url'] ?? ''}' : '';
    if (url == _url) {
      _c?.setVolume(v['muted'] == false ? 0.6 : 0);
      if (mounted) setState(() {});
      return;
    }
    _url = url;
    final old = _c;
    _c = null;
    old?.dispose();
    if (!url.startsWith('https://')) {
      if (mounted) setState(() {});
      return;
    }
    final c = VideoPlayerController.networkUrl(Uri.parse(url), videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    _c = c;
    c.initialize().then((_) {
      if (!mounted || _c != c) return;
      c.setLooping(true);
      c.setVolume(v['muted'] == false ? 0.6 : 0);
      c.play();
      setState(() {});
    }).catchError((Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null || !c.value.isInitialized) return const SizedBox.shrink();
    final v = _cfg;
    final blur = ((v['blur'] as num?)?.toDouble() ?? 0).clamp(0, 20).toDouble();
    Widget video = FittedBox(
      fit: v['fit'] == 'contain' ? BoxFit.contain : BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(width: c.value.size.width, height: c.value.size.height, child: VideoPlayer(c)),
    );
    if (blur > 0) video = ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: video);
    final tint = _hex(v['tint']) ?? Colors.black;
    final tintOpacity = ((v['tintOpacity'] as num?)?.toDouble() ?? 0.25).clamp(0, 0.9).toDouble();
    return IgnorePointer(
      child: Opacity(
        opacity: ((v['opacity'] as num?)?.toDouble() ?? 1).clamp(0, 1).toDouble(),
        child: Stack(fit: StackFit.expand, children: [video, ColoredBox(color: tint.withValues(alpha: tintOpacity))]),
      ),
    );
  }
}

// ═══════════════════════ التأثيرات المتحركة ═══════════════════════

class _Particle {
  double x, y, vx, vy, size, rot, vr, phase;
  Color color;
  _Particle(this.x, this.y, this.vx, this.vy, this.size, this.rot, this.vr, this.phase, this.color);
}

/// تأثيرات خفيفة فوق الشاشة: ثلج، نجوم، قصاصات، فقاعات، قلوب، مطر، لمعان، أوراق، بالونات، فوانيس.
class AmbienceEffects extends StatefulWidget {
  final Map<String, dynamic> cfg;
  const AmbienceEffects({super.key, required this.cfg});

  @override
  State<AmbienceEffects> createState() => _AmbienceEffectsState();
}

class _AmbienceEffectsState extends State<AmbienceEffects> with SingleTickerProviderStateMixin {
  late final AnimationController _ticker = AnimationController(vsync: this, duration: const Duration(days: 1))..forward();
  final _rnd = math.Random();
  List<_Particle> _ps = const [];
  Size _size = Size.zero;
  Duration _last = Duration.zero;
  String _sig = '';

  @override
  void initState() {
    super.initState();
    _ticker.addListener(_step);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  String get _type => '${widget.cfg['type'] ?? 'snow'}';
  bool get _rises => const ['bubbles', 'hearts', 'balloons', 'lanterns', 'fireflies'].contains(_type);
  bool get _still => const ['stars', 'sparkles'].contains(_type);

  static const _confetti = [Color(0xFFF43F5E), Color(0xFFF59E0B), Color(0xFF10B981), Color(0xFF3B82F6), Color(0xFFA855F7), Color(0xFFEAB308)];

  _Particle _spawn(bool anywhere) {
    final speed = ((widget.cfg['speed'] as num?)?.toDouble() ?? 1).clamp(0.2, 3).toDouble();
    final scale = ((widget.cfg['size'] as num?)?.toDouble() ?? 1).clamp(0.5, 3).toDouble();
    final w = _size.width, h = _size.height;
    final base = _hex(widget.cfg['color']);
    final x = _rnd.nextDouble() * w;
    final double y = anywhere || _still || _type == 'sand' ? _rnd.nextDouble() * h : (_rises ? h + 20 : -20.0);
    double vy = switch (_type) {
      'rain' => 520.0,
      'confetti' => 140.0,
      'leaves' => 70.0,
      'snow' || 'petals' || 'crescents' => 55.0,
      'fanous' => 26.0,
      'sand' => 6.0,
      _ => _rises ? -60.0 : 0.0,
    };
    vy *= speed * (0.7 + _rnd.nextDouble() * 0.6);
    final double vx = (_type == 'rain' ? -40.0 : _type == 'sand' ? 70 + _rnd.nextDouble() * 90 : (_rnd.nextDouble() - 0.5) * 40) * speed;
    final double size = (switch (_type) {
      'rain' => 14.0,
      'confetti' => 7.0,
      'snow' => 3.0 + _rnd.nextDouble() * 3,
      'stars' || 'sparkles' => 2.0 + _rnd.nextDouble() * 3,
      'bubbles' => 6.0 + _rnd.nextDouble() * 10,
      'sand' => 1.0 + _rnd.nextDouble() * 1.6,
      'fireflies' => 1.8 + _rnd.nextDouble() * 1.8,
      'petals' => 6.0 + _rnd.nextDouble() * 5,
      'crescents' => 7.0 + _rnd.nextDouble() * 6,
      _ => 16.0 + _rnd.nextDouble() * 10,
    }) * scale;
    final color = base ??
        switch (_type) {
          'confetti' => _confetti[_rnd.nextInt(_confetti.length)],
          'rain' => const Color(0xFF93C5FD),
          'stars' || 'sparkles' || 'fireflies' => const Color(0xFFFDE68A),
          'sand' => const Color(0xFFE9C08A),
          'petals' => const Color(0xFFF7A8BC),
          'crescents' || 'fanous' => const Color(0xFFF2C14E),
          _ => Colors.white,
        };
    return _Particle(x, y, vx, vy, size, _rnd.nextDouble() * math.pi * 2, (_rnd.nextDouble() - 0.5) * 3, _rnd.nextDouble() * math.pi * 2, color);
  }

  void _step() {
    if (_size == Size.zero) return;
    final now = _ticker.lastElapsedDuration ?? Duration.zero;
    final dt = ((now - _last).inMicroseconds / 1e6).clamp(0, 0.05).toDouble();
    _last = now;
    final n = ((widget.cfg['density'] as num?)?.toInt() ?? 40).clamp(5, 150);
    final sig = '$_type|$n|${_size.width.toInt()}x${_size.height.toInt()}|${widget.cfg['color']}|${widget.cfg['size']}';
    if (sig != _sig) {
      _sig = sig;
      _ps = [for (var i = 0; i < n; i++) _spawn(true)];
    }
    for (var i = 0; i < _ps.length; i++) {
      final p = _ps[i];
      p.phase += dt * 2;
      final sway = const ['snow', 'leaves', 'petals', 'fanous', 'fireflies', 'crescents'].contains(_type) ? math.sin(p.phase) * 18 : 0.0;
      p.x += (p.vx + sway) * dt;
      p.y += p.vy * dt;
      p.rot += p.vr * dt;
      final out = p.y > _size.height + 30 || p.y < -40 || p.x < -40 || p.x > _size.width + 40;
      if (out && !_still) _ps[i] = _spawn(false);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      _size = Size(box.maxWidth, box.maxHeight);
      return CustomPaint(
        size: _size,
        painter: _EffectsPainter(_ps, _type, ((widget.cfg['opacity'] as num?)?.toDouble() ?? 0.8).clamp(0.1, 1).toDouble()),
      );
    });
  }
}

class _EffectsPainter extends CustomPainter {
  final List<_Particle> ps;
  final String type;
  final double opacity;
  _EffectsPainter(this.ps, this.type, this.opacity);

  static final Map<String, TextPainter> _emoji = {};
  static TextPainter _glyph(String g, double size) {
    final key = '$g${size.round()}';
    return _emoji.putIfAbsent(key, () => TextPainter(text: TextSpan(text: g, style: TextStyle(fontSize: size.roundToDouble())), textDirection: TextDirection.ltr)..layout());
  }

  Path _star(double r) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final rr = i.isEven ? r : r * 0.45;
      final pt = Offset(math.cos(a) * rr, math.sin(a) * rr);
      if (i == 0) {
        p.moveTo(pt.dx, pt.dy);
      } else {
        p.lineTo(pt.dx, pt.dy);
      }
    }
    return p..close();
  }

  /// فانوس معلّق يتأرجح: حلقة وقبة وزجاج مضيء وقاعدة.
  static void _fanous(Canvas canvas, double s, Color gold, double a, double swing) {
    canvas.translate(0, -s);
    canvas.rotate(swing * 0.12);
    final metal = Paint()..color = gold.withValues(alpha: a);
    final wire = Paint()
      ..color = gold.withValues(alpha: a)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.07;
    canvas.drawCircle(Offset(0, s * 0.12), s * 0.13, wire);
    canvas.drawPath(Path()..moveTo(-s * 0.36, s * 0.62)..quadraticBezierTo(-s * 0.3, s * 0.3, 0, s * 0.24)..quadraticBezierTo(s * 0.3, s * 0.3, s * 0.36, s * 0.62)..close(), metal);
    final glass = Path()..moveTo(-s * 0.32, s * 0.64)..lineTo(s * 0.32, s * 0.64)..lineTo(s * 0.42, s * 1.12)..lineTo(s * 0.24, s * 1.52)..lineTo(-s * 0.24, s * 1.52)..lineTo(-s * 0.42, s * 1.12)..close();
    final glow = 0.55 + 0.2 * swing;
    canvas.drawCircle(Offset(0, s * 1.08), s * 0.8, Paint()..color = const Color(0xFFFFB84D).withValues(alpha: a * 0.16));
    canvas.drawPath(glass, Paint()..color = const Color(0xFFFFD98A).withValues(alpha: a * glow));
    canvas.drawPath(glass, wire);
    canvas.drawLine(Offset(0, s * 0.64), Offset(0, s * 1.52), wire);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(-s * 0.32, s * 1.52, s * 0.32, s * 1.66), Radius.circular(s * 0.05)), metal);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = true;
    for (final p in ps) {
      final a = (type == 'stars' || type == 'sparkles' || type == 'fireflies') ? (0.35 + 0.65 * (0.5 + 0.5 * math.sin(p.phase * 2))) * opacity : opacity;
      paint.color = p.color.withValues(alpha: a);
      canvas.save();
      canvas.translate(p.x, p.y);
      switch (type) {
        case 'snow':
          canvas.drawCircle(Offset.zero, p.size, paint);
        case 'rain':
          paint
            ..strokeWidth = 1.4
            ..strokeCap = StrokeCap.round;
          canvas.drawLine(Offset.zero, Offset(-p.size * 0.15, p.size), paint);
        case 'confetti':
          canvas.rotate(p.rot);
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.55), paint);
        case 'bubbles':
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3;
          canvas.drawCircle(Offset.zero, p.size, paint);
          paint.style = PaintingStyle.fill;
        case 'stars':
          canvas.rotate(p.rot * 0.2);
          canvas.drawPath(_star(p.size * 1.6), paint);
        case 'sparkles':
          final r = p.size * 2.2;
          final path = Path()
            ..moveTo(0, -r)
            ..quadraticBezierTo(0, 0, r, 0)
            ..quadraticBezierTo(0, 0, 0, r)
            ..quadraticBezierTo(0, 0, -r, 0)
            ..quadraticBezierTo(0, 0, 0, -r);
          canvas.drawPath(path, paint);
        case 'sand':
          canvas.drawCircle(Offset.zero, p.size, paint);
        case 'fireflies':
          canvas.drawCircle(Offset.zero, p.size * 3.2, Paint()..color = p.color.withValues(alpha: a * 0.18));
          canvas.drawCircle(Offset.zero, p.size, paint);
        case 'petals':
          canvas.rotate(p.rot);
          canvas.scale(1, 0.45 + 0.4 * math.sin(p.phase).abs());
          canvas.drawPath(
              Path()
                ..moveTo(0, -p.size)
                ..quadraticBezierTo(p.size, -p.size * 0.3, 0, p.size)
                ..quadraticBezierTo(-p.size, -p.size * 0.3, 0, -p.size),
              paint);
        case 'crescents':
          canvas.rotate(math.sin(p.phase * 0.5) * 0.35);
          canvas.drawPath(
              Path.combine(PathOperation.difference, Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: p.size)),
                  Path()..addOval(Rect.fromCircle(center: Offset(p.size * 0.45, -p.size * 0.12), radius: p.size * 0.82))),
              paint);
        case 'fanous':
          _fanous(canvas, p.size, p.color, a, math.sin(p.phase));
        default:
          final g = switch (type) { 'hearts' => '❤️', 'leaves' => '🍂', 'balloons' => '🎈', 'lanterns' => '🏮', _ => '✨' };
          canvas.rotate(type == 'leaves' ? p.rot : math.sin(p.phase) * 0.15);
          final tp = _glyph(g, p.size);
          final faded = opacity < 0.99;
          if (faded) canvas.saveLayer(Rect.fromCircle(center: Offset.zero, radius: p.size * 1.5), Paint()..color = Colors.white.withValues(alpha: opacity));
          tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
          if (faded) canvas.restore();
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _EffectsPainter old) => true;
}

// ═══════════════════════ الإشعارات المنبثقة ═══════════════════════

const _popupIcons = <String, IconData>{
  'campaign': Icons.campaign_rounded,
  'celebration': Icons.celebration_rounded,
  'local_offer': Icons.local_offer_rounded,
  'info': Icons.info_rounded,
  'warning': Icons.warning_rounded,
  'new_releases': Icons.new_releases_rounded,
  'card_giftcard': Icons.card_giftcard_rounded,
  'star': Icons.star_rounded,
  'notifications': Icons.notifications_active_rounded,
  'favorite': Icons.favorite_rounded,
  'local_shipping': Icons.local_shipping_rounded,
  'sell': Icons.sell_rounded,
  'gavel': Icons.gavel_rounded,
  'work': Icons.work_rounded,
  'bolt': Icons.bolt_rounded,
  'verified': Icons.verified_rounded,
  'emoji_events': Icons.emoji_events_rounded,
  'percent': Icons.percent_rounded,
};

/// يجلب الإشعارات المنبثقة من السيرفر (للمسجلين والزوار) ويعرضها بالشكل والنغمة المحددين.
class PopupCenter {
  PopupCenter._();
  static final PopupCenter instance = PopupCenter._();
  static void Function(String screen)? openScreen;
  static bool Function(String screen) screenOn = (_) => true;

  final Set<String> _shownThisRun = {};
  final AudioPlayer _sound = AudioPlayer();
  DateTime _lastCheck = DateTime.fromMillisecondsSinceEpoch(0);
  bool _busy = false;

  @visibleForTesting
  void reset() {
    _busy = false;
    _shownThisRun.clear();
  }

  Future<void> check(HarajState st, {bool force = false}) async {
    if (!st.liveMode || _busy) return;
    if (!force && DateTime.now().difference(_lastCheck) < const Duration(minutes: 3)) return;
    _lastCheck = DateTime.now();
    _busy = true;
    try {
      final d = await st.api.get('/api/popups?country=${Uri.encodeQueryComponent(st.countryIso)}');
      final list = [for (final x in (d['popups'] as List? ?? const [])) _map(x)];
      final prefs = await SharedPreferences.getInstance();
      final today = DateTime.now().toIso8601String().substring(0, 10);
      for (final p in list) {
        final key = 'popup_${p['id']}_${p['revision'] ?? 0}';
        final freq = '${_map(p['schedule'])['frequency'] ?? 'once'}';
        final last = prefs.getString(key);
        final skip = switch (freq) {
          'every_open' => _shownThisRun.contains(key),
          'daily' => last == today,
          _ => last != null,
        };
        if (skip) continue;
        final delay = ((_map(p['schedule'])['delaySec'] as num?)?.toInt() ?? 1).clamp(0, 120);
        await Future<void>.delayed(Duration(seconds: delay));
        final ctx = appNavigatorKey.currentContext;
        if (ctx == null || !ctx.mounted) return;
        _shownThisRun.add(key);
        await prefs.setString(key, today);
        unawaited(_event(st, p, 'view'));
        await _present(ctx, st, p);
      }
    } catch (_) {
      // الإشعارات المنبثقة إضافية: لا نزعج المستخدم بأخطائها.
    } finally {
      _busy = false;
    }
  }

  Future<void> _event(HarajState st, Map<String, dynamic> p, String type) async {
    try {
      await st.api.post('/api/popups/${p['id']}/event', {'type': type});
    } catch (_) {}
  }

  Future<void> _playSound(Map<String, dynamic> snd) async {
    final type = '${snd['type'] ?? 'default'}';
    final vol = ((snd['volume'] as num?)?.toDouble() ?? 0.8).clamp(0, 1).toDouble();
    if (snd['vibrate'] == true) unawaited(HapticFeedback.heavyImpact());
    try {
      await _sound.setVolume(vol);
      switch (type) {
        case 'none':
          return;
        case 'custom':
          final url = '${snd['url'] ?? ''}';
          if (url.startsWith('https://')) await _sound.play(UrlSource(url));
        case 'chime' || 'bell' || 'pop' || 'ring':
          await _sound.play(AssetSource('sounds/$type.wav'));
        case 'haraj':
          await _sound.play(AssetSource('sounds/haraj_notify.wav'));
        default:
          await SystemSound.play(SystemSoundType.alert);
      }
    } catch (_) {}
  }

  Future<void> _present(BuildContext context, HarajState st, Map<String, dynamic> p) async {
    final style = _map(p['style']);
    final snd = _map(p['sound']);
    // مع إشعارات الجوال يصل الشريط من الخادم وقت النشر، فلا يكرره التطبيق.
    final tray = _map(p['delivery'])['tray'] == true && !PushService.instance.active;
    // مع إشعار الشريط تُعزف النغمة من الإشعار نفسه، فلا نكررها داخل التطبيق.
    if (!tray) {
      unawaited(_playSound(snd));
    } else if (snd['vibrate'] == true) {
      unawaited(HapticFeedback.heavyImpact());
    }
    if (tray) {
      final tone = '${snd['type'] ?? 'haraj'}';
      unawaited(LocalNotify.instance.show(
        id: p['id'].hashCode & 0x7fffffff,
        title: '${p['title'] ?? ''}',
        body: '${p['body'] ?? ''}',
        imageUrl: '${style['imageUrl'] ?? ''}',
        tone: tone == 'custom' ? 'haraj' : tone,
      ));
    }
    final layout = '${style['layout'] ?? 'dialog'}';
    final dismissible = style['dismissible'] != false;
    final autoClose = ((style['autoCloseSec'] as num?)?.toInt() ?? 0);
    Timer? timer;
    var acted = false;
    Future<void> onButton(BuildContext ctx, Map<String, dynamic> b) async {
      if (acted) return;
      acted = true;
      unawaited(_event(st, p, b['action'] == 'close' ? 'dismiss' : 'click'));
      Navigator.of(ctx).maybePop();
      if (b['action'] == 'link' && '${b['value']}'.startsWith('https://')) {
        var ok = false;
        try {
          ok = await launchUrl(Uri.parse('${b['value']}'), mode: LaunchMode.externalApplication);
        } catch (_) {}
        if (!ok && context.mounted) showAppSnack(context, 'تعذر فتح الرابط على هذا الجهاز', error: true);
      } else if (b['action'] == 'screen') {
        openScreen?.call('${b['value']}');
      }
    }

    Widget card(BuildContext ctx, {bool compact = false}) =>
        _PopupCard(p: p, compact: compact, onButton: (b) => onButton(ctx, b), onClose: dismissible ? () => Navigator.of(ctx).maybePop() : null);

    void armAutoClose(BuildContext ctx) {
      if (autoClose > 0) {
        timer ??= Timer(Duration(seconds: autoClose), () {
          if (ctx.mounted) Navigator.of(ctx).maybePop();
        });
      }
    }

    final anim = '${style['animation'] ?? 'zoom'}';
    final blur = style['blur'] == true;
    switch (layout) {
      case 'sheet':
        await showModalBottomSheet<void>(
          context: context,
          isDismissible: dismissible,
          enableDrag: dismissible,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (ctx) {
            armAutoClose(ctx);
            return SafeArea(child: Padding(padding: const EdgeInsets.all(12), child: card(ctx)));
          },
        );
      case 'banner' || 'toast':
        await showGeneralDialog<void>(
          context: context,
          barrierDismissible: true,
          barrierLabel: 'popup',
          barrierColor: Colors.transparent,
          transitionDuration: const Duration(milliseconds: 320),
          pageBuilder: (ctx, _, __) {
            armAutoClose(ctx);
            return SafeArea(
              child: Align(
                alignment: layout == 'banner' ? Alignment.topCenter : Alignment.bottomCenter,
                child: Padding(padding: const EdgeInsets.all(12), child: Material(color: Colors.transparent, child: card(ctx, compact: layout == 'toast'))),
              ),
            );
          },
          transitionBuilder: (ctx, a, _, child) => SlideTransition(
            position: Tween(begin: Offset(0, layout == 'banner' ? -1 : 1), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
            child: child,
          ),
        );
      default:
        final full = layout == 'fullscreen';
        await showGeneralDialog<void>(
          context: context,
          barrierDismissible: dismissible,
          barrierLabel: 'popup',
          barrierColor: Colors.black.withValues(alpha: blur ? 0.35 : 0.55),
          transitionDuration: const Duration(milliseconds: 380),
          pageBuilder: (ctx, _, __) {
            armAutoClose(ctx);
            Widget body = full
                ? _PopupCard(p: p, fullscreen: true, onButton: (b) => onButton(ctx, b), onClose: () => Navigator.of(ctx).maybePop())
                : Center(child: Padding(padding: const EdgeInsets.all(24), child: Material(color: Colors.transparent, child: card(ctx))));
            if (blur) body = BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6), child: body);
            return body;
          },
          transitionBuilder: (ctx, a, _, child) {
            final c = CurvedAnimation(parent: a, curve: anim == 'bounce' ? Curves.elasticOut : Curves.easeOutCubic);
            return switch (anim) {
              'fade' => FadeTransition(opacity: c, child: child),
              'slide' => SlideTransition(position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(c), child: FadeTransition(opacity: a, child: child)),
              _ => ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(c), child: FadeTransition(opacity: a, child: child)),
            };
          },
        );
    }
    timer?.cancel();
    if (!acted) unawaited(_event(st, p, 'dismiss'));
  }
}

class _PopupCard extends StatelessWidget {
  final Map<String, dynamic> p;
  final bool compact;
  final bool fullscreen;
  final ValueChanged<Map<String, dynamic>> onButton;
  final VoidCallback? onClose;
  const _PopupCard({required this.p, required this.onButton, this.onClose, this.compact = false, this.fullscreen = false});

  @override
  Widget build(BuildContext context) {
    final style = _map(p['style']);
    final theme = Theme.of(context);
    final bg = _hex(style['bg']) ?? theme.colorScheme.surface;
    final fg = _hex(style['fg']) ?? (bg.computeLuminance() > 0.5 ? const Color(0xFF111827) : Colors.white);
    final accent = _hex(style['accent']) ?? theme.colorScheme.primary;
    final r = ((style['radius'] as num?)?.toDouble() ?? 22).clamp(0, 40).toDouble();
    // زر يفتح شاشة أوقفتها الإدارة يختفي، ويبقى زر إغلاق إن لم يبق غيره.
    final all = [for (final b in (p['buttons'] as List? ?? const [])) _map(b)];
    final on = [for (final b in all) if (b['action'] != 'screen' || PopupCenter.screenOn('${b['value']}')) b];
    final buttons = on.isEmpty && all.isNotEmpty
        ? [
            <String, dynamic>{'text': uiText('إغلاق'), 'action': 'close'}
          ]
        : on;
    final image = '${style['imageUrl'] ?? ''}';
    Widget? icon;
    switch ('${style['iconType'] ?? 'icon'}') {
      case 'emoji':
        if ('${style['emoji'] ?? ''}'.isNotEmpty) icon = Text('${style['emoji']}', style: TextStyle(fontSize: compact ? 24 : 38));
      case 'image':
        if ('${style['iconUrl'] ?? ''}'.startsWith('https://')) {
          icon = ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network('${style['iconUrl']}', width: compact ? 36 : 56, height: compact ? 36 : 56, fit: BoxFit.cover));
        }
      case 'none':
        icon = null;
      default:
        icon = Icon(_popupIcons[style['icon']] ?? Icons.campaign_rounded, color: accent, size: compact ? 26 : 40);
    }
    final title = '${p['title'] ?? ''}';
    final body = '${p['body'] ?? ''}';
    final content = Column(
      mainAxisSize: fullscreen ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: compact ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        if (image.startsWith('https://') && !compact)
          ClipRRect(
            borderRadius: BorderRadius.circular(r * 0.7),
            child: Image.network(image, height: fullscreen ? 280 : 170, width: double.infinity, fit: style['imageFit'] == 'contain' ? BoxFit.contain : BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink()),
          ),
        if (image.startsWith('https://') && !compact) const SizedBox(height: 12),
        if (compact)
          Row(children: [
            if (icon != null) ...[icon, const SizedBox(width: 10)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (title.isNotEmpty) Text(title, style: context.txStrong.copyWith(color: fg)),
                if (body.isNotEmpty) Text(body, maxLines: 3, overflow: TextOverflow.ellipsis, style: context.txSub.copyWith(color: fg.withValues(alpha: 0.8))),
              ]),
            ),
            if (onClose != null) IconButton(onPressed: onClose, icon: Icon(Icons.close_rounded, color: fg.withValues(alpha: 0.7))),
          ])
        else ...[
          if (icon != null) ...[icon, const SizedBox(height: 10)],
          if (title.isNotEmpty) Text(title, textAlign: TextAlign.center, style: context.txTitle.copyWith(color: fg)),
          if (body.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(body, textAlign: TextAlign.center, style: context.txBody.copyWith(color: fg.withValues(alpha: 0.85))),
          ],
        ],
        if (buttons.isNotEmpty) ...[
          const SizedBox(height: 16),
          // زران متجاوران، وما زاد تحت بعضه حتى يظهر نص كل زر كاملاً.
          EvenGrid(columns: buttons.length == 2 ? 2 : 1, children: [
            for (var i = 0; i < buttons.length; i++)
                i == 0
                    ? FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r * 0.55))),
                        onPressed: () => onButton(buttons[i]),
                        child: Text('${buttons[i]['text']}', textAlign: TextAlign.center),
                      )
                    : OutlinedButton(
                        style: OutlinedButton.styleFrom(foregroundColor: accent, side: BorderSide(color: accent), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r * 0.55))),
                        onPressed: () => onButton(buttons[i]),
                        child: Text('${buttons[i]['text']}', textAlign: TextAlign.center),
                      ),
          ]),
        ] else if (!compact && onClose != null) ...[
          const SizedBox(height: 12),
          TextButton(onPressed: onClose, child: Text('حسناً', style: TextStyle(color: accent))),
        ],
      ],
    );
    if (fullscreen) {
      return Material(
        color: bg,
        child: SafeArea(
          child: Stack(children: [
            Padding(padding: const EdgeInsets.all(24), child: Center(child: SingleChildScrollView(child: content))),
            if (onClose != null) PositionedDirectional(top: 8, end: 8, child: IconButton(onPressed: onClose, icon: Icon(Icons.close_rounded, color: fg))),
          ]),
        ),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: Container(
        padding: EdgeInsets.all(compact ? 10 : 20),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(r), boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 24, offset: Offset(0, 10))]),
        // النص الطويل يُمرَّر داخل البطاقة بدل أن يخرج عن الشاشة.
        child: SingleChildScrollView(child: content),
      ),
    );
  }
}

// ═══════════════════════ أذونات الجهاز ═══════════════════════

/// شاشة الأذونات بالأسلوب المحدد من الإدارة: ترحيب ثم خطوة لكل إذن مع شرح السبب.
class PermissionsFlow {
  static const _kDone = 'app_permissions_flow_rev';
  static const _kAt = 'app_permissions_flow_at';

  /// تُستبدل في الاختبارات.
  @visibleForTesting
  static Future<bool> Function(String id)? probe;
  @visibleForTesting
  static Future<void> Function(String id)? asker;

  static bool _ok(PermissionStatus s) => s.isGranted || s.isLimited || s.isProvisional;

  static Future<bool> granted(String id) async {
    if (probe != null) return probe!(id);
    final perm = _perm(id);
    return perm == null || _ok(await perm.status);
  }

  /// رسالة النظام مباشرة. [settings]: إن رُفض نهائياً ولم تعد تظهر تُفتح إعدادات التطبيق.
  static Future<bool> ask(String id, {bool settings = false}) async {
    if (asker != null) {
      await asker!(id);
      return granted(id);
    }
    final perm = _perm(id);
    if (perm == null) return true;
    final s = await perm.request();
    if (settings && s.isPermanentlyDenied) await openAppSettings();
    return _ok(s);
  }

  static List<Map<String, dynamic>> _launch(Map<String, dynamic> cfg) => cfg['enabled'] != true
      ? const []
      : [
          for (final x in (cfg['items'] as List? ?? const []))
            if (_map(x)['enabled'] == true && _map(x)['when'] == 'launch') _map(x),
        ];

  /// الأذونات الإجبارية غير الممنوحة: ما دامت هنا يتوقف التطبيق.
  static Future<List<Map<String, dynamic>>> blocking(HarajState st) async {
    final cfg = st.appPermissionsCfg;
    if (cfg['timing'] == 'after-login' && st.isGuest) return const [];
    final out = <Map<String, dynamic>>[];
    for (final it in _launch(cfg)) {
      if (it['required'] != true) continue;
      try {
        if (!await granted('${it['id']}')) out.add(it);
      } catch (_) {
        // جوال لا يدعم فحص الإذن: لا نوقف صاحبه.
      }
    }
    return out;
  }

  static Permission? _perm(String id) => switch (id) {
        'location' => Permission.locationWhenInUse,
        'notifications' => Permission.notification,
        'camera' => Permission.camera,
        'photos' => Permission.photos,
        'microphone' => Permission.microphone,
        _ => null,
      };

  static IconData _icon(String id) => switch (id) {
        'location' => Icons.location_on_rounded,
        'notifications' => Icons.notifications_active_rounded,
        'camera' => Icons.photo_camera_rounded,
        'photos' => Icons.photo_library_rounded,
        'microphone' => Icons.mic_rounded,
        _ => Icons.lock_rounded,
      };

  static Future<void> run(BuildContext context, HarajState st, {required VoidCallback fallback}) async {
    final cfg = st.appPermissionsCfg;
    final items = [for (final x in (cfg['items'] as List? ?? const [])) _map(x)];
    final launch = _launch(cfg);
    if (cfg['enabled'] != true || items.isEmpty) {
      fallback();
      await LocalNotify.instance.requestPermission();
      return;
    }
    if (cfg['timing'] == 'after-login' && st.isGuest) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final rev = (cfg['revision'] as num?)?.toInt() ?? 0;
      final days = (cfg['repeatDays'] as num?)?.toInt() ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      final again = days > 0 && now - (prefs.getInt(_kAt) ?? now) >= Duration(days: days).inMilliseconds;
      if (prefs.getInt(_kDone) == rev && !again) {
        await _notifyFallback(items);
        return;
      }
      // لا نعرض خطوة لإذن ممنوح أصلاً.
      final pending = <Map<String, dynamic>>[];
      for (final it in launch) {
        if (!await granted('${it['id']}')) pending.add(it);
      }
      if (cfg['mode'] == 'system') {
        for (final it in pending) {
          await ask('${it['id']}');
        }
      } else if (pending.isNotEmpty && context.mounted) {
        await _show(context, cfg, pending);
      }
      await prefs.setInt(_kDone, rev);
      await prefs.setInt(_kAt, now);
      await _notifyFallback(items);
    } catch (_) {}
  }

  /// إذا لم تكن الإشعارات ضمن الشاشة المخصصة: نطلبها بالطريقة الافتراضية.
  static Future<void> _notifyFallback(List<Map<String, dynamic>> items) async {
    final n = items.where((x) => x['id'] == 'notifications').firstOrNull;
    if (n == null || n['enabled'] != true || n['when'] == 'off') await LocalNotify.instance.requestPermission();
  }

  /// شرح الإذن قبل استخدام الميزة (إن ضبطته الإدارة «قبل الاستخدام»). يعيد false إذا اختار المستخدم «ليس الآن».
  static Future<bool> rationale(BuildContext context, HarajState st, String id) async {
    final cfg = st.appPermissionsCfg;
    if (cfg['enabled'] != true) return true;
    final it = [for (final x in (cfg['items'] as List? ?? const [])) _map(x)].where((x) => x['id'] == id).firstOrNull;
    if (it == null || it['enabled'] != true || it['when'] != 'before') return true;
    final perm = _perm(id);
    if (perm == null || await granted(id)) return true;
    if (!context.mounted) return false;
    // بلا إذن إجباري لا تُفتح الميزة، ويعرف المستخدم السبب.
    Future<bool> finish() async {
      final ok = await ask(id, settings: it['required'] == true);
      if (ok || it['required'] != true) return true;
      if (context.mounted) {
        final why = '${cfg['deniedMessage'] ?? ''}';
        showAppSnack(context, why.isEmpty ? 'هذه الميزة تحتاج الإذن لتعمل.' : why, error: true);
      }
      return false;
    }

    if (cfg['mode'] == 'system') return finish();
    final accent = _hex(_map(cfg['style'])['accent']) ?? Theme.of(context).colorScheme.primary;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Text('${it['icon'] ?? ''}'.isEmpty ? '🔒' : '${it['icon']}', style: const TextStyle(fontSize: 40)),
        title: Text('${it['title'] ?? ''}'),
        content: Text('${it['message'] ?? ''}', textAlign: TextAlign.center),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('${it['denyText'] ?? 'ليس الآن'}')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: accent), onPressed: () => Navigator.pop(ctx, true), child: Text('${it['allowText'] ?? 'السماح'}')),
        ],
      ),
    );
    if (ok != true) return false;
    return finish();
  }

  static Future<void> _show(BuildContext context, Map<String, dynamic> cfg, List<Map<String, dynamic>> items) {
    final style = _map(cfg['style']);
    final layout = '${style['layout'] ?? 'fullscreen'}';
    final flow = _FlowView(cfg: cfg, items: items);
    if (layout == 'sheet') {
      return showModalBottomSheet<void>(context: context, isScrollControlled: true, isDismissible: false, enableDrag: false, useSafeArea: true, builder: (_) => flow);
    }
    if (layout == 'dialog') {
      return showDialog<void>(context: context, barrierDismissible: false, builder: (_) => Dialog(child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 560), child: flow)));
    }
    return Navigator.of(context).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => Scaffold(body: SafeArea(child: flow))));
  }
}

/// شاشة توقف التطبيق حتى تُمنح الأذونات الإجبارية.
class PermissionBlockPage extends StatefulWidget {
  final Map<String, dynamic> cfg;
  final List<Map<String, dynamic>> items;
  final Future<void> Function() onRecheck;
  const PermissionBlockPage({super.key, required this.cfg, required this.items, required this.onRecheck});

  @override
  State<PermissionBlockPage> createState() => _PermissionBlockPageState();
}

class _PermissionBlockPageState extends State<PermissionBlockPage> {
  bool _busy = false;

  Future<void> _grant() async {
    setState(() => _busy = true);
    try {
      for (final it in widget.items) {
        // المرفوض نهائياً يُفتح له الإعداد، ونكمل عند العودة.
        if (!await PermissionsFlow.ask('${it['id']}', settings: true)) break;
      }
    } catch (_) {
      await openAppSettings();
    }
    await widget.onRecheck();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final b = _map(widget.cfg['block']);
    String text(String key, String def) => '${b[key] ?? ''}'.isEmpty ? def : '${b[key]}';
    final accent = _hex(_map(widget.cfg['style'])['accent']) ?? context.palette.primary;
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Icon(Icons.lock_person_rounded, size: 72, color: accent),
                const SizedBox(height: 14),
                RawText(text('title', 'لا يمكن المتابعة بدون الأذونات'), textAlign: TextAlign.center, style: context.txTitle),
                const SizedBox(height: 8),
                RawText(text('message', 'فعّل الأذونات التالية لتستخدم التطبيق.'), textAlign: TextAlign.center, style: context.txBody),
                const SizedBox(height: 14),
                for (final it in widget.items)
                  Card(
                    child: ListTile(
                      leading: Icon(PermissionsFlow._icon('${it['id']}'), color: accent),
                      title: RawText('${it['title'] ?? ''}'),
                      subtitle: RawText('${it['message'] ?? ''}'),
                    ),
                  ),
                const SizedBox(height: 14),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(48)),
                  onPressed: _busy ? null : _grant,
                  child: RawText(text('buttonText', 'منح الأذونات')),
                ),
                TextButton(onPressed: SystemNavigator.pop, child: RawText(text('exitText', 'خروج من التطبيق'))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _FlowView extends StatefulWidget {
  final Map<String, dynamic> cfg;
  final List<Map<String, dynamic>> items;
  const _FlowView({required this.cfg, required this.items});

  @override
  State<_FlowView> createState() => _FlowViewState();
}

class _FlowViewState extends State<_FlowView> {
  int _step = -1; // -1 = الترحيب
  bool _denied = false;

  Map<String, dynamic> get _style => _map(widget.cfg['style']);

  Future<void> _allow() async {
    final it = widget.items[_step];
    final perm = PermissionsFlow._perm('${it['id']}');
    final status = perm == null ? PermissionStatus.granted : await perm.request();
    if (!mounted) return;
    if (!status.isGranted && it['required'] == true) {
      setState(() => _denied = true);
      return;
    }
    _next();
  }

  void _next() {
    setState(() => _denied = false);
    if (_step + 1 >= widget.items.length) {
      Navigator.of(context).maybePop();
    } else {
      setState(() => _step++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = _hex(_style['accent']) ?? Theme.of(context).colorScheme.primary;
    final intro = _map(widget.cfg['intro']);
    final image = '${_style['imageUrl'] ?? ''}';
    final total = widget.items.length;
    final it = _step >= 0 ? widget.items[_step] : null;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_style['stepIndicator'] != false && _step >= 0)
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < total; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _step ? 22 : 8,
                  height: 8,
                  decoration: BoxDecoration(color: i <= _step ? accent : accent.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(8)),
                ),
            ]),
          const SizedBox(height: 16),
          if (image.startsWith('https://') && _step < 0)
            ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.network(image, height: 170, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink())),
          if (it == null) ...[
            const SizedBox(height: 14),
            Icon(Icons.verified_user_rounded, size: 64, color: accent),
            const SizedBox(height: 12),
            Text('${intro['title'] ?? 'مرحباً بك'}', textAlign: TextAlign.center, style: context.txTitle),
            const SizedBox(height: 8),
            Text('${intro['message'] ?? ''}', textAlign: TextAlign.center, style: context.txBody),
            const SizedBox(height: 14),
            for (final x in widget.items)
              ListTile(
                leading: Text('${x['icon'] ?? ''}', style: const TextStyle(fontSize: 22)),
                title: Text('${x['title'] ?? ''}'),
                trailing: Icon(PermissionsFlow._icon('${x['id']}'), color: accent),
              ),
            const SizedBox(height: 10),
            FilledButton(style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(48)), onPressed: () => setState(() => _step = 0), child: const Text('متابعة')),
          ] else ...[
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 108,
                height: 108,
                decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), shape: BoxShape.circle),
                child: Center(child: Text('${it['icon'] ?? ''}'.isEmpty ? '🔒' : '${it['icon']}', style: const TextStyle(fontSize: 52))),
              ),
            ),
            const SizedBox(height: 16),
            Text('${it['title'] ?? ''}', textAlign: TextAlign.center, style: context.txTitle),
            const SizedBox(height: 8),
            Text('${it['message'] ?? ''}', textAlign: TextAlign.center, style: context.txBody),
            if (_denied) ...[
              const SizedBox(height: 12),
              Text('${widget.cfg['deniedMessage'] ?? ''}', textAlign: TextAlign.center, style: context.txStrong.copyWith(color: context.palette.danger)),
              TextButton.icon(onPressed: openAppSettings, icon: const Icon(Icons.settings_rounded), label: Text('${widget.cfg['settingsButtonText'] ?? 'فتح الإعدادات'}')),
            ],
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(48)),
              onPressed: _allow,
              child: Text('${it['allowText'] ?? 'السماح'}'),
            ),
            if (it['required'] != true || _denied)
              TextButton(onPressed: _next, child: Text('${it['denyText'] ?? 'ليس الآن'}')),
          ],
          if (_style['showSkip'] != false && (it == null || it['required'] != true))
            TextButton(onPressed: () => Navigator.of(context).maybePop(), child: Text('تخطي الكل', style: TextStyle(color: context.palette.muted))),
        ],
      ),
    );
  }
}
