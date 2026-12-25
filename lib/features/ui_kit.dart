import '../core/fine_look.dart';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import '../core/ui_text.dart';
import 'package:image_picker/image_picker.dart';
import '../core/app_icons.dart';

import '../main.dart';
import 'experience/experience.dart' show AmbienceStage;
import 'theme_scene.dart';

/// يطبق مظهر الزجاج على الثيم: خلفية الصفحات شفافة لتظهر الخلفية الفاخرة،
/// والبطاقات والشريط السفلي شبه شفافة حسب إعداد الإدارة.
ThemeData applyGlass(ThemeData t, HarajState st) {
  final p = t.extension<HarajPalette>();
  if (p == null) return t;
  final card = p.card.withValues(alpha: ((st.themePreset.scene?.card ?? st.glassOpacity * 100) / 100).clamp(0.55, 1.0));
  return t.copyWith(
    scaffoldBackgroundColor: Colors.transparent,
    cardTheme: t.cardTheme.copyWith(color: card),
    navigationBarTheme: t.navigationBarTheme.copyWith(
      backgroundColor: p.card.withValues(alpha: 0.86),
    ),
    // النوافذ المنبثقة شفافة وبارزة بإطار ذهبي خفيف.
    bottomSheetTheme: t.bottomSheetTheme.copyWith(
      backgroundColor: p.card.withValues(alpha: 0.97),
      modalBackgroundColor: p.card.withValues(alpha: 0.97),
      surfaceTintColor: Colors.transparent,
      elevation: 16,
      modalElevation: 16,
      showDragHandle: true,
      dragHandleColor: p.gold,
      dragHandleSize: const Size(44, 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(st.typography.sheetRadius)),
        side: BorderSide(color: p.gold.withValues(alpha: 0.35), width: 1.2),
      ),
    ),
    dialogTheme: t.dialogTheme.copyWith(
      backgroundColor: p.card.withValues(alpha: 0.97),
      surfaceTintColor: Colors.transparent,
      elevation: 18,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(st.typography.dialogRadius),
        side: BorderSide(color: p.gold.withValues(alpha: 0.35), width: 1.2),
      ),
    ),
    // مؤشر التمرير: بارز بلون مميز على اليسار (اتجاه عربي).
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(p.gold.withValues(alpha: 0.9)),
      trackColor: WidgetStatePropertyAll(p.gold.withValues(alpha: 0.12)),
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(10),
      crossAxisMargin: 2,
      mainAxisMargin: 6,
      interactive: true,
      minThumbLength: 42,
    ),
  );
}

/// يظهر مؤشر التمرير في كل القوائم الرأسية الطويلة (حتى على الجوال).
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) {
    if (axisDirectionToAxis(details.direction) != Axis.vertical) return child;
    return Scrollbar(controller: details.controller, child: child);
  }
}

/// الخلفية الفاخرة خلف كل الشاشات: متدرجة من ألوان الهوية، أو صورة من الإدارة،
/// مع طبقة تضمن وضوح النصوص.
class AppBackground extends StatelessWidget {
  final HarajState st;
  final Widget child;
  const AppBackground({super.key, required this.st, required this.child});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final image = st.backgroundStyle == 'image' && st.backgroundImageUrl.isNotEmpty;
    // الخلفيات الحية من الإدارة: فيديو خلف كل الشاشات وتأثيرات «كل التطبيق».
    final child = AmbienceStage(st: st, screen: 'all', videoTarget: 'appBackground', child: this.child);
    // خلفية من استوديو التصميم تتقدم على النمط الافتراضي.
    // خلفية الثيم المختار تسبقهما.
    if (st.themePreset.scene case final scene?) {
      return Stack(fit: StackFit.expand, children: [ColoredBox(color: p.surface), ThemeSceneView(scene, moving: st.themeMotion), child]);
    }
    final custom = context.surface('appBackground');
    if (custom != null) {
      return Stack(fit: StackFit.expand, children: [ColoredBox(color: p.surface), SurfaceFill(custom), child]);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        if (st.backgroundStyle == 'plain')
          ColoredBox(color: p.surface)
        else
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: dark
                    ? [p.surface, Color.lerp(p.surface, p.primaryDark, 0.35)!, p.surface]
                    : [
                        Color.lerp(p.surface, p.primaryLight, 0.22)!,
                        p.surface,
                        Color.lerp(p.surface, p.gold, 0.12)!,
                      ],
              ),
            ),
          ),
        if (image)
          Opacity(
            opacity: dark ? 0.35 : 0.5,
            child: Image.network(
              st.backgroundImageUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
        if (image) ColoredBox(color: p.surface.withValues(alpha: dark ? 0.55 : 0.6)),
        child,
      ],
    );
  }
}

/// لوح زجاجي: ضبابية خلفه وحدود فاتحة.
class GlassBox extends StatelessWidget {
  final Widget child;
  final double radius;
  final double? blur;
  final double opacity;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  const GlassBox({
    super.key,
    required this.child,
    this.radius = 22,
    this.blur,
    this.opacity = 0.18,
    this.padding = EdgeInsets.zero,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    // «قوة الضبابية خلف الزجاج» من تطبيق الإدارة.
    final sigma = blur ?? HarajState.glassBlur;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: (tint ?? Colors.white).withValues(alpha: opacity),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// صورة شخصية من رابط السيرفر أو ملف محلي، وإلا الحرف الأول من الاسم.
class AppAvatar extends StatelessWidget {
  final String source;
  final String name;
  final double radius;
  final bool ring;

  /// استدارة الزوايا نسبةً من الدائرة (1 دائرة، 0 مربع)، وطريقة ملء الصورة لمساحتها.
  final double round;
  final BoxFit fit;
  const AppAvatar({super.key, required this.source, required this.name, this.radius = 22, this.ring = false, this.round = 1, this.fit = BoxFit.cover});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final radius = this.radius * PageLook.photoScale(context);
    ImageProvider? image;
    if (source.startsWith('https://')) {
      image = NetworkImage(source);
    } else if (source.isNotEmpty) {
      final f = File(source);
      if (f.existsSync()) image = FileImage(f);
    }
    // صورة من لا صورة له كما اختارتها الإدارة، وبدونها أول حرف من الاسم.
    final blank = AppIcon.custom['avatar'];
    if (image == null && blank != null) image = NetworkImage(blank);
    final trimmed = name.trim();
    final initial = trimmed.isEmpty ? '؟' : String.fromCharCode(trimmed.runes.first);
    final letter = Text(initial, style: TextStyle(color: p.primary, fontSize: radius * 0.8, fontWeight: FontWeight.w800));
    if (round < 1 || fit != BoxFit.cover) {
      return Container(
        width: radius * 2,
        height: radius * 2,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(radius * round), color: Color.alphaBlend(p.primary.withValues(alpha: 0.16), p.card)),
        child: Stack(fit: StackFit.expand, children: [
          if (image == null) Center(child: letter),
          if (image != null) Image(image: image, fit: fit, errorBuilder: (_, __, ___) => Center(child: letter)),
        ]),
      );
    }
    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: p.primary.withValues(alpha: 0.16),
      foregroundImage: image,
      onForegroundImageError: image == null ? null : (_, __) {},
      child: letter,
    );
    if (!ring) return avatar;
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: [p.gold, p.primaryLight, p.primary]),
      ),
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(shape: BoxShape.circle, color: p.card),
        child: avatar,
      ),
    );
  }
}

/// زر رصيد العملات: يفتح متجر الشحن.
class CoinsPill extends StatelessWidget {
  final HarajState st;
  final VoidCallback onTap;
  final double textSize;
  final double coinSize;

  /// في الشريط العلوي: شكلها من خانات «المحفظة» في الإدارة.
  final bool top;
  const CoinsPill({super.key, required this.st, required this.onTap, this.textSize = 13.5, this.coinSize = 24, this.top = false});

  static String _tidy(double v) => v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
  static String short(int n) => n >= 1000000 ? '${_tidy((n / 100000).floor() / 10)} مليون' : n >= 10000 ? '${_tidy((n / 100).floor() / 10)} ألف' : '$n';

  static const gold = Color(0xFFF5B942);

  @override
  Widget build(BuildContext context) {
    // خلفية داكنة ثابتة: الرقم الذهبي لا يُقرأ فوق خلفية فاتحة.
    final base = (top ? fineColor('pillCoinsBg') : null) ?? (fineText('topSkin') == 'navy' ? const Color(0xFF070B16) : Color.lerp(context.palette.primaryDark, Colors.black, 0.35)!);
    final line = (top ? fineColor('pillCoinsLineInk') : null) ?? gold.withValues(alpha: 0.7);
    final lineWidth = top ? fine('pillCoinsLine') : 1.2, glow = top ? fine('pillCoinsGlow') : 10.0, depth = top ? fine('pillCoinsDepth') : 0.0;
    final radius = BorderRadius.circular(top ? fine('pillCoinsRound') : 20);
    final padX = top ? fine('pillCoinsPadX') : 10.0, padY = top ? fine('pillCoinsPadY') : 4.0;
    final ink = top ? fineColor('pillCoinsInk') : null;
    final coin = !top || fineOn('pillCoinShow');
    final style = TextStyle(color: ink ?? Colors.white, fontWeight: FontWeight.w900, fontSize: textSize);
    final amount = RawText(top && fineOn('pillCoinsShort') ? short(st.goldCoins) : '${st.goldCoins}', maxLines: 1, style: top ? style.fineFont('pillCoins') : style);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: base.withValues(alpha: top ? fine('pillCoinsFull') : 1),
        borderRadius: radius,
        border: lineWidth > 0 ? Border.all(color: line, width: lineWidth) : null,
        boxShadow: [
          if (glow > 0) BoxShadow(color: line.withValues(alpha: 0.25), blurRadius: glow, offset: Offset(0, 3 + depth)),
          if (depth > 0) BoxShadow(color: Color.lerp(base, Colors.black, 0.45)!, offset: Offset(0, depth)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(padX, padY, coin ? padX / 2 : padX, padY),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ink != null
                  ? amount
                  : ShaderMask(
                      shaderCallback: (r) => const LinearGradient(
                        colors: [Color(0xFFF5B942), Color(0xFFFFE08A), Color(0xFFF5B942)],
                      ).createShader(r),
                      child: amount,
                    ),
              if (coin) ...[const SizedBox(width: 6), GoldCoin3D(size: coinSize, spin: !top || fineOn('pillCoinSpin'))],
            ],
          ),
        ),
        ),
      ),
    );
  }
}

/// محفظة مصغّرة: أيقونة محفظة ذهبية + الرصيد + عملة ذهبية صغيرة.
class WalletChip extends StatelessWidget {
  final HarajState st;
  final VoidCallback onTap;
  const WalletChip({super.key, required this.st, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: 'المحفظة',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Ink(
            padding: const EdgeInsetsDirectional.fromSTEB(3, 3, 8, 3),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [p.primaryDark, Color.lerp(p.primaryDark, Colors.black, 0.35)!]),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: CoinsPill.gold.withValues(alpha: 0.8), width: 1),
              boxShadow: [BoxShadow(color: CoinsPill.gold.withValues(alpha: 0.25), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(3.5),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFFFE08A), Color(0xFFF5B942), Color(0xFFB8860B)],
                    ),
                  ),
                  child: const Icon(Icons.account_balance_wallet_rounded, size: 14, color: Color(0xFF3B2A00)),
                ),
                const SizedBox(width: 6),
                Text(
                  '${st.goldCoins}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12.5),
                ),
                const SizedBox(width: 4),
                GoldCoin3D(size: 14 * fine('profWallet')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// قطعة نقدية ذهبية بمظهر ثلاثي الأبعاد مع دوران ولمعة خفيفة.
class GoldCoin3D extends StatefulWidget {
  final double size;
  final bool spin;
  const GoldCoin3D({super.key, this.size = 24, this.spin = true});

  @override
  State<GoldCoin3D> createState() => _GoldCoin3DState();
}

class _GoldCoin3DState extends State<GoldCoin3D> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 4));

  @override
  void initState() {
    super.initState();
    if (widget.spin) _c.repeat();
  }

  @override
  void didUpdateWidget(GoldCoin3D old) {
    super.didUpdateWidget(old);
    if (widget.spin == old.spin) return;
    widget.spin ? _c.repeat() : _c.value = 0;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        // ميلان ذهاباً وإياباً حول المحور الرأسي يعطي إحساس العمق.
        final angle = math.sin(_c.value * 2 * math.pi) * 0.55;
        final edge = (math.sin(angle).abs() * s * 0.12).clamp(0.0, s * 0.12);
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.002)
            ..rotateY(angle),
          // صورة العملة التي اختارتها الإدارة تحل محل المرسومة في كل التطبيق.
          child: AppIcon.custom['coins'] != null ? NetworkPhoto(url: AppIcon.custom['coins']!, width: s, height: s, fit: BoxFit.contain) : SizedBox(
            width: s + edge,
            height: s,
            child: Stack(
              children: [
                // حافة القطعة (سماكتها).
                Positioned(
                  left: edge,
                  child: Container(
                    width: s,
                    height: s,
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF8A6209)),
                  ),
                ),
                Container(
                  width: s,
                  height: s,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const RadialGradient(
                      center: Alignment(-0.35, -0.4),
                      radius: 0.9,
                      colors: [Color(0xFFFFF4C2), Color(0xFFF5C542), Color(0xFFC8920E), Color(0xFF9A6B08)],
                      stops: [0.0, 0.35, 0.8, 1.0],
                    ),
                    boxShadow: [
                      BoxShadow(color: const Color(0xFF9A6B08).withValues(alpha: 0.55), blurRadius: 4, offset: const Offset(1, 2)),
                    ],
                  ),
                  child: Center(
                    child: Container(
                      width: s * 0.72,
                      height: s * 0.72,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFFFFE9A0).withValues(alpha: 0.9), width: s * 0.05),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFFE5AE1F), Color(0xFFFFD966), Color(0xFFC08A0C)],
                        ),
                      ),
                      child: Icon(Icons.star_rounded,
                          size: s * 0.42,
                          color: const Color(0xFFFFF6D0),
                          shadows: const [Shadow(color: Color(0xAA7A5205), offset: Offset(0.6, 0.8), blurRadius: 0.5)]),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// يختار صورة من المعرض أو الكاميرا ويعيد بايتاتها بعد التصغير.
Future<List<int>?> pickImageBytes(BuildContext context,
    {bool cover = false, bool allowRemove = false, bool document = false}) async {
  final source = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: const Icon(Icons.photo_library_outlined),
          title: const Text('اختيار من المعرض'),
          onTap: () => Navigator.pop(ctx, 'gallery'),
        ),
        ListTile(
          leading: const Icon(Icons.photo_camera_outlined),
          title: const Text('التقاط بالكاميرا'),
          onTap: () => Navigator.pop(ctx, 'camera'),
        ),
        if (allowRemove)
          ListTile(
            leading: Icon(Icons.delete_outline_rounded, color: ctx.palette.danger),
            title: Text('إزالة الصورة', style: TextStyle(color: ctx.palette.danger)),
            onTap: () => Navigator.pop(ctx, 'remove'),
          ),
        const SizedBox(height: 8),
      ],
    ),
  );
  if (source == null) return null;
  if (source == 'remove') return const <int>[];
  try {
    final picked = await ImagePicker().pickImage(
      source: source == 'camera' ? ImageSource.camera : ImageSource.gallery,
      maxWidth: document ? 1400 : (cover ? 1400 : 700),
      maxHeight: document ? 1400 : (cover ? 900 : 700),
      imageQuality: 82,
    );
    if (picked == null) return null;
    return await picked.readAsBytes();
  } catch (_) {
    if (context.mounted) {
      showAppSnack(context, 'تعذر الوصول إلى الصور أو الكاميرا. تحقق من أذونات التطبيق.', error: true);
    }
    return null;
  }
}

/// نوع الصورة من أول بايتات الملف.
String imageMimeOf(List<int> bytes) {
  if (bytes.length > 8 && bytes[0] == 0x89 && bytes[1] == 0x50) return 'image/png';
  if (bytes.length > 12 && bytes[8] == 0x57 && bytes[9] == 0x45) return 'image/webp';
  return 'image/jpeg';
}

/// خلفية زجاجية لشريط علوي ثابت.
class GlassBar extends StatelessWidget {
  const GlassBar({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final custom = context.surface('topBar');
    if (custom != null) {
      return ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            SurfaceFill(custom),
            DecoratedBox(
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border.withValues(alpha: 0.6)))),
            ),
          ],
        ),
      );
    }
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: HarajState.glassBlur, sigmaY: HarajState.glassBlur),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: p.card.withValues(alpha: 0.55),
            border: Border(bottom: BorderSide(color: p.border.withValues(alpha: 0.6))),
          ),
        ),
      ),
    );
  }
}

/// شعار التطبيق: صورة من لوحة الإدارة، أو أيقونة المتجر الافتراضية.
class AppLogo extends StatelessWidget {
  final HarajState st;
  final double size;
  final bool framed;
  const AppLogo({super.key, required this.st, this.size = 40, this.framed = false});

  @override
  Widget build(BuildContext context) {
    // أيقونة التطبيق الرسمية عند عدم رفع شعار من الإدارة.
    final icon = Icon(Icons.storefront_rounded, color: Colors.white, size: size * 0.86);
    final fallback = ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: Image.asset(
        'assets/icon/app_icon.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stack) => icon,
      ),
    );
    final img = st.logoUrl.isEmpty
        ? fallback
        : ClipRRect(
            borderRadius: BorderRadius.circular(size * 0.22),
            child: Image.network(
              st.logoUrl,
              width: size,
              height: size,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stack) => fallback,
            ),
          );
    return SizedBox(width: size, height: size, child: Center(child: img));
  }
}

/// أيقونة موحّدة لقوائم الإعدادات والخيارات: مربع بزوايا دائرية ولون خفيف من ألوان الثيم نفسه.
class SettingIcon extends StatelessWidget {
  final IconData icon;
  final Color? color;
  const SettingIcon(this.icon, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.tint('rowIconColor') ?? context.palette.primary;
    final box = math.max(fine('rowBox'), fine('rowIcon') * PageLook.iconScale(context) + 6);
    return Container(
      width: box,
      height: box,
      decoration: BoxDecoration(color: c.withValues(alpha: 0.11), borderRadius: BorderRadius.circular(fine('rowRadius'))),
      child: Center(child: AppIcon(icon, size: fine('rowIcon') * (AppIcon.has(icon) ? 1.35 : 1), color: c)),
    );
  }
}

/// حركة المربعات من الإدارة («أحجام المربعات والحركة»): ثابتة، أو تنضغط عند اللمس،
/// أو ترتفع مع ظل عند اللمس أو مرور المؤشر. لا تعترض اللمسات (المستمع سلبي).
class MotionBox extends StatefulWidget {
  final Widget child;
  final double radius;
  const MotionBox({super.key, required this.child, this.radius = 18});

  @override
  State<MotionBox> createState() => _MotionBoxState();
}

class _MotionBoxState extends State<MotionBox> {
  bool _down = false;
  bool _hover = false;

  void _set({bool? down, bool? hover}) {
    if (!mounted) return;
    setState(() {
      if (down != null) _down = down;
      if (hover != null) _hover = hover;
    });
  }

  @override
  Widget build(BuildContext context) {
    final mode = TypographySpec.current.boxMotion;
    if (mode == 'none') return widget.child;
    if (mode == '3d') {
      return _listen(FxBox(
        pressed: _down,
        radius: widget.radius,
        fx: 'raised',
        haptic: fineOn('btnHaptic'),
        child: widget.child,
      ));
    }
    final lift = mode == 'lift';
    final active = _down || (lift && _hover);
    Widget c = AnimatedScale(
      scale: lift ? (active ? 1.02 : 1.0) : (_down ? 0.965 : 1.0),
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      child: widget.child,
    );
    if (lift) {
      c = AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        transform: Matrix4.translationValues(0, active ? -3 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          boxShadow: active ? [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 16, offset: const Offset(0, 8))] : const [],
        ),
        child: c,
      );
    }
    return _listen(c);
  }

  Widget _listen(Widget c) {
    return MouseRegion(
      onEnter: (_) => _set(hover: true),
      onExit: (_) => _set(hover: false, down: false),
      child: Listener(
        onPointerDown: (_) => _set(down: true),
        onPointerUp: (_) => _set(down: false),
        onPointerCancel: (_) => _set(down: false),
        child: c,
      ),
    );
  }
}
