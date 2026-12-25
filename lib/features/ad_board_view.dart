import 'dart:async';
import 'dart:math';

import 'package:video_player/video_player.dart';

import '../core/ad_board.dart';
import '../core/countries.dart';
import '../core/fine_look.dart';
import '../core/market_countries.dart';
import '../core/ui_text.dart';
import '../main.dart';
import 'custom_content.dart';
import 'home_layout.dart' show homeBannerHeight;
import 'shared/country_flag.dart';

/// لوحات الإعلانات في مكان من التطبيق، بترتيب الإدارة.
List<AdBoard> boardsIn(HarajState st, String place, {String? section}) => [
      for (final b in st.control.boards)
        if (b.showsIn(place, section) && !st.closedBoards.contains(b.id) && AdBoardView.open(st, b).isNotEmpty) b,
    ];

/// معالم دولة المستخدم مكان البنر الفارغ، بخانات «معالم الدولة» في الاستوديو. null إن لم توجد أو أُوقفت.
Widget? landmarksBanner(BuildContext context, HarajState st) {
  if (!fineOn('landShow') || st.control.landmarks.isEmpty) return null;
  final base = st.paypalBackendUrl;
  return AdBoardView(
    key: ValueKey('landmarks-${st.shownCountry}'),
    st: st,
    board: AdBoard(
      id: 'landmarks',
      height: homeBannerHeight(context, st),
      radius: st.bannerRadius,
      gap: 0,
      motion: fineText('landMotion'),
      seconds: fine('landSeconds'),
      dots: fineOn('landDots'),
      slides: [
        for (final l in st.control.landmarks)
          AdSlide(
            url: l.imageUrl.startsWith('/') ? '$base${l.imageUrl}' : l.imageUrl,
            title: fineOn('landName') ? l.label : '',
            body: fineOn('landName') ? l.place : '',
            credit: l.credit,
            size: fine('landText'),
            shade: fine('landShade') * 100,
          ),
      ],
    ),
  );
}

/// لوحة واحدة: تتقلب إعلاناتها وحدها أو بالسحب، والضغط يفتح وجهة الإعلان.
class AdBoardView extends StatefulWidget {
  final HarajState st;
  final AdBoard board;
  const AdBoardView({super.key, required this.st, required this.board});

  /// إعلانات اللوحة بلا ما أوقفت الإدارة وجهته.
  static List<AdSlide> open(HarajState st, AdBoard b) => [for (final s in b.slides) if (s.target == 'none' || st.linkOn(s.target, s.value)) s];

  @override
  State<AdBoardView> createState() => _AdBoardViewState();
}

class _AdBoardViewState extends State<AdBoardView> {
  Timer? _timer;
  int _at = 0;
  bool _back = false;

  AdBoard get b => widget.board;
  List<AdSlide> get _slides => AdBoardView.open(widget.st, b);

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(AdBoardView old) {
    super.didUpdateWidget(old);
    if (old.board.seconds != b.seconds) _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start() {
    _timer?.cancel();
    _timer = Timer.periodic(Duration(milliseconds: (b.seconds * 1000).round()), (_) {
      // لا تتقلب وهي خلف صفحة أخرى أو في تبويب مخفي.
      if (mounted && TickerMode.valuesOf(context).enabled) _go(1, restart: false);
    });
  }

  void _go(int step, {bool restart = true}) {
    final n = _slides.length;
    if (n < 2) return;
    setState(() {
      _back = step < 0;
      _at = (_at % n + step + n) % n;
    });
    if (restart) _start();
  }

  Widget _motion(Widget child, Animation<double> a, bool entering) {
    final side = (_back ? 1.0 : -1.0) * (Directionality.of(context) == TextDirection.rtl ? 1 : -1);
    return switch (b.motion) {
      'fade' => FadeTransition(opacity: a, child: child),
      'zoom' => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: 1.18, end: 1.0).animate(a), child: child)),
      'up' => SlideTransition(position: Tween(begin: Offset(0, entering ? 1 : -1), end: Offset.zero).animate(a), child: child),
      'flip' => AnimatedBuilder(
          animation: a,
          child: child,
          // النصف الأول يطوي القديم، والثاني يفتح الجديد.
          builder: (_, c) => a.value < 0.5
              ? const SizedBox.shrink()
              : Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0012)
                    ..rotateY((1 - a.value) * pi * (entering ? side : -side)),
                  child: c,
                ),
        ),
      'none' => child,
      _ => SlideTransition(position: Tween(begin: Offset(entering ? side : -side, 0), end: Offset.zero).animate(a), child: child),
    };
  }

  @override
  Widget build(BuildContext context) {
    final slides = _slides;
    if (slides.isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    final i = _at % slides.length;
    final slide = slides[i];
    final many = slides.length > 1;
    final shape = boardShape(b, BorderSide(color: b.borderColor ?? p.gold, width: b.border, style: b.border > 0 ? BorderStyle.solid : BorderStyle.none));
    final wide = b.shape == 'wide';
    final calm = MediaQuery.disableAnimationsOf(context) || b.motion == 'none';
    final next = slides[(i + 1) % slides.length];
    if (many && next.type == 'image') precacheImage(_photo(context, next), context, onError: (_, __) {});
    final face = GestureDetector(
      onTap: slide.target == 'none' ? null : () => openContentLink(context, widget.st, slide.target, slide.value),
      onHorizontalDragEnd: !many
          ? null
          : (d) {
              final v = d.primaryVelocity ?? 0;
              if (v.abs() > 80) _go((v > 0) == (Directionality.of(context) == TextDirection.rtl) ? 1 : -1);
            },
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: shape, textDirection: Directionality.of(context)),
        child: Stack(fit: StackFit.expand, children: [
          AnimatedSwitcher(
            duration: Duration(milliseconds: calm ? 0 : 620),
            switchInCurve: Curves.easeInOutCubic,
            switchOutCurve: Curves.easeInOutCubic,
            layoutBuilder: (current, old) => Stack(fit: StackFit.expand, children: [...old, if (current != null) current]),
            transitionBuilder: (child, a) => _motion(child, a, child.key == ValueKey(i)),
            child: KeyedSubtree(key: ValueKey(i), child: _SlideFace(slide)),
          ),
          if (many && b.dots) PositionedDirectional(bottom: 6, start: 0, end: 0, child: _Dots(count: slides.length, at: i)),
        ]),
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: b.gap),
      child: Align(
        alignment: switch (b.align) { 'start' => AlignmentDirectional.centerStart, 'end' => AlignmentDirectional.centerEnd, _ => Alignment.center },
        child: FractionallySizedBox(
          widthFactor: wide ? 1 : b.width / 100,
          child: Opacity(
            opacity: b.opacity / 100,
            child: Container(
              height: b.height,
              decoration: ShapeDecoration(
                shape: shape,
                shadows: [if (b.shadow > 0) BoxShadow(color: p.primaryDark.withValues(alpha: 0.28), blurRadius: b.shadow, offset: Offset(0, b.shadow / 2.5))],
              ),
              foregroundDecoration: ShapeDecoration(shape: shape),
              child: !b.close ? face : Stack(fit: StackFit.expand, children: [face,
          // فوق الشكل لا داخله: زاوية القوس والكبسولة مقصوصة.
            PositionedDirectional(
              top: 0,
              end: 0,
              child: IconButton(
                tooltip: 'إغلاق الإعلان',
                onPressed: () => widget.st.closeBoard(b.id),
                icon: const DecoratedBox(
                  decoration: BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
                  child: Padding(padding: EdgeInsets.all(4), child: Icon(Icons.close_rounded, size: 16, color: Colors.white)),
                ),
              ),
            ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// الصورة بدقة الجوال نفسها، بلا ما يزيد عنها في الذاكرة.
ImageProvider _photo(BuildContext context, AdSlide s) =>
    ResizeImage.resizeIfNeeded((MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context)).ceil(), null, NetworkImage(s.url));

ShapeBorder boardShape(AdBoard b, BorderSide side) {
  final r = Radius.circular(b.radius);
  return switch (b.shape) {
    'wide' => RoundedRectangleBorder(side: side),
    'pill' => StadiumBorder(side: side),
    'arch' => RoundedRectangleBorder(side: side, borderRadius: BorderRadius.vertical(top: Radius.circular(b.height * 0.9), bottom: r)),
    'leaf' => RoundedRectangleBorder(side: side, borderRadius: BorderRadius.only(topRight: Radius.circular(b.radius * 2.4), bottomLeft: Radius.circular(b.radius * 2.4), topLeft: const Radius.circular(4), bottomRight: const Radius.circular(4))),
    'ticket' => _TicketBorder(side: side, radius: b.radius),
    _ => RoundedRectangleBorder(side: side, borderRadius: BorderRadius.all(r)),
  };
}

/// تذكرة: ثلمة نصف دائرية في وسط كل جانب.
class _TicketBorder extends OutlinedBorder {
  final double radius;
  const _TicketBorder({super.side, this.radius = 16});

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final cut = min(14.0, rect.height / 5);
    return Path.combine(
      PathOperation.difference,
      Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(min(radius, rect.height / 2 - cut)))),
      Path()
        ..addOval(Rect.fromCircle(center: rect.centerLeft, radius: cut))
        ..addOval(Rect.fromCircle(center: rect.centerRight, radius: cut)),
    );
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => getOuterPath(rect.deflate(side.width));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || side.width == 0) return;
    canvas.drawPath(getOuterPath(rect.deflate(side.width / 2)), side.toPaint());
  }

  @override
  OutlinedBorder copyWith({BorderSide? side}) => _TicketBorder(side: side ?? this.side, radius: radius);
  @override
  ShapeBorder scale(double t) => _TicketBorder(side: side.scale(t), radius: radius * t);
}

class _Dots extends StatelessWidget {
  final int count, at;
  const _Dots({required this.count, required this.at});

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.symmetric(horizontal: 2),
              width: i == at ? 14 : 5,
              height: 5,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: i == at ? 1 : 0.55),
                borderRadius: BorderRadius.circular(5),
                boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 3)],
              ),
            ),
        ]),
      );
}

class _SlideFace extends StatelessWidget {
  final AdSlide s;
  const _SlideFace(this.s);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bg = s.bg ?? p.primaryDark, bg2 = s.bg2 ?? s.bg ?? p.primary;
    final written = s.title.isNotEmpty || s.body.isNotEmpty || s.button.isNotEmpty;
    final ink = s.ink ?? (s.type == 'text' && Color.lerp(bg, bg2, 0.5)!.computeLuminance() > 0.45 ? Colors.black87 : Colors.white);
    final x = switch (s.align) { 'center' => 0.0, 'end' => 1.0, _ => -1.0 };
    final y = switch (s.spot) { 'top' => -1.0, 'center' => 0.0, _ => 1.0 };
    final shade = Colors.black.withValues(alpha: s.shade / 100);
    final cross = switch (s.align) { 'center' => CrossAxisAlignment.center, 'end' => CrossAxisAlignment.end, _ => CrossAxisAlignment.start };
    final textAlign = switch (s.align) { 'center' => TextAlign.center, 'end' => TextAlign.end, _ => TextAlign.start };
    return Stack(fit: StackFit.expand, children: [
      DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [bg, bg2]))),
      if (s.type == 'image')
        Image(
          image: _photo(context, s),
          fit: s.contain ? BoxFit.contain : BoxFit.cover,
          filterQuality: FilterQuality.high,
          semanticLabel: s.title.isEmpty ? null : s.title,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
      if (s.type == 'video') _SilentVideo(key: ValueKey(s.url), url: s.url, contain: s.contain),
      if (s.type != 'text' && written && s.shade > 0)
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: s.spot == 'center'
                ? LinearGradient(colors: [shade, shade])
                : LinearGradient(
                    begin: s.spot == 'top' ? Alignment.topCenter : Alignment.bottomCenter,
                    end: Alignment.center,
                    colors: [shade, shade.withValues(alpha: 0)],
                    stops: const [0, 1],
                  ),
          ),
        ),
      if (written)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: LayoutBuilder(
            // عند ارتفاع صغير تصغر الكتابة كلها بدل أن تفيض.
            builder: (context, box) => FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional(x, y),
              child: SizedBox(
                width: box.maxWidth,
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: cross, children: [
                  if (s.title.isNotEmpty)
                    RawText(s.title,
                        textAlign: textAlign,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: ink, fontSize: s.size, height: 1.3, fontWeight: FontWeight.w900, shadows: [if (s.type != 'text') const Shadow(color: Colors.black54, blurRadius: 6)])),
                  if (s.body.isNotEmpty)
                    RawText(s.body,
                        textAlign: textAlign,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: ink.withValues(alpha: 0.88), fontSize: max(10, s.size * 0.72), height: 1.35, shadows: [if (s.type != 'text') const Shadow(color: Colors.black54, blurRadius: 6)])),
                  if (s.button.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                      decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(20)),
                      child: RawText(s.button, style: TextStyle(color: ink.computeLuminance() > 0.5 ? Colors.black87 : Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                    ),
                ]),
              ),
            ),
          ),
        ),
      if (s.credit.isNotEmpty)
        PositionedDirectional(
          top: 4,
          start: 40,
          end: 10,
          child: RawText(s.credit, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.left, textDirection: TextDirection.ltr, textScaler: TextScaler.noScaling, style: const TextStyle(color: Colors.white70, fontSize: 11, height: 1.2, shadows: [Shadow(color: Colors.black87, blurRadius: 4)])),
        ),
    ]);
  }
}

/// فيديو الإعلان: بلا صوت ويعيد نفسه، ولا يُحمَّل إلا وإعلانه ظاهر.
class _SilentVideo extends StatefulWidget {
  final String url;
  final bool contain;
  const _SilentVideo({super.key, required this.url, required this.contain});

  @override
  State<_SilentVideo> createState() => _SilentVideoState();
}

class _SilentVideoState extends State<_SilentVideo> {
  late final VideoPlayerController _c = VideoPlayerController.networkUrl(Uri.parse(widget.url), videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      await _c.initialize();
      if (!mounted) return;
      await _c.setVolume(0);
      await _c.setLooping(true);
      if (!mounted) return;
      setState(() => _ready = true);
      if (TickerMode.valuesOf(context).enabled) await _c.play();
    } catch (_) {
      // لا اتصال أو صيغة غير مدعومة: تبقى خلفية الإعلان وكتابته.
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final on = TickerMode.valuesOf(context).enabled;
    if (_ready) on ? _c.play() : _c.pause();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !_ready
      ? const SizedBox.shrink()
      : FittedBox(
          fit: widget.contain ? BoxFit.contain : BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(width: _c.value.size.width, height: _c.value.size.height, child: VideoPlayer(_c)),
        );
}

/// تبديل الدول أعلى الرئيسية لمن يرى أكثر من دولة: علم الدولة المعروضة، وقائمتها «الكل» ثم الدول.
class CountrySwitch extends StatelessWidget {
  final HarajState st;
  final Color ink;
  const CountrySwitch({super.key, required this.st, required this.ink});

  static bool shown(HarajState st) => st.countryChoices.isNotEmpty && fineOn('pillSwitchShow');

  @override
  Widget build(BuildContext context) {
    final size = fine('pillSwitch');
    final all = st.viewing == 'ALL';
    final now = all ? null : Countries.byIso(st.viewing);
    Widget flag(String iso, double s) => iso == 'ALL' ? Icon(Icons.public_rounded, size: s * 1.2, color: context.palette.primary) : CountryFlag(Countries.byIso(iso), size: s);
    return PopupMenuButton<String>(
      tooltip: 'تبديل الدولة',
      initialValue: st.viewing,
      onSelected: st.showCountry,
      itemBuilder: (_) => [
        for (final iso in ['ALL', ...st.countryChoices])
          PopupMenuItem(
            value: iso,
            child: Row(children: [
              SizedBox(width: 32, child: Center(child: flag(iso, 18))),
              const SizedBox(width: 10),
              Expanded(child: iso == 'ALL' ? const Text('كل الدول') : RawText(MarketCountries.name(Countries.byIso(iso)))),
              if (iso == st.viewing) Icon(Icons.check_rounded, size: 18, color: context.palette.primary),
            ]),
          ),
      ],
      child: Container(
        constraints: const BoxConstraints(minHeight: 34),
        padding: const EdgeInsets.symmetric(horizontal: 7),
        decoration: BoxDecoration(color: ink.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20), border: Border.all(color: ink.withValues(alpha: 0.28))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (all) Icon(Icons.public_rounded, size: size * 1.2, color: ink) else CountryFlag(now!, size: size),
          if (fineOn('pillSwitchName')) ...[
            const SizedBox(width: 5),
            if (all) Text('الكل', style: TextStyle(color: ink, fontSize: 12, fontWeight: FontWeight.w800)) else RawText(MarketCountries.name(now!), style: TextStyle(color: ink, fontSize: 12, fontWeight: FontWeight.w800)),
          ],
          Icon(Icons.arrow_drop_down_rounded, size: size * 1.1, color: ink),
        ]),
      ),
    );
  }
}
