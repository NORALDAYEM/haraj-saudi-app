import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// هوية لونية جاهزة يمكن للمستخدم اختيارها من صفحة المظهر.
class ThemePreset {
  final String id;
  final String name;
  final String tagline;
  final Color primary;
  final Color primaryLight;
  final Color primaryDark;
  final Color accent;

  const ThemePreset({
    required this.id,
    required this.name,
    required this.tagline,
    required this.primary,
    required this.primaryLight,
    required this.primaryDark,
    required this.accent,
  });

  static const ThemePreset emerald = ThemePreset(
    id: 'emerald',
    name: 'الزمردي',
    tagline: 'هوية حراج الأصلية',
    primary: Color(0xFF065F46),
    primaryLight: Color(0xFF059669),
    primaryDark: Color(0xFF064E3B),
    accent: Color(0xFF10B981),
  );

  static const ThemePreset royal = ThemePreset(
    id: 'royal',
    name: 'الأزرق الملكي',
    tagline: 'رسمي وهادئ',
    primary: Color(0xFF1E3A8A),
    primaryLight: Color(0xFF2563EB),
    primaryDark: Color(0xFF172554),
    accent: Color(0xFF3B82F6),
  );

  static const ThemePreset desert = ThemePreset(
    id: 'desert',
    name: 'الصحراوي',
    tagline: 'دافئ بلون الرمال',
    primary: Color(0xFF9A3412),
    primaryLight: Color(0xFFC2410C),
    primaryDark: Color(0xFF7C2D12),
    accent: Color(0xFFF97316),
  );

  static const ThemePreset burgundy = ThemePreset(
    id: 'burgundy',
    name: 'العنابي',
    tagline: 'فاخر وجريء',
    primary: Color(0xFF881337),
    primaryLight: Color(0xFFBE123C),
    primaryDark: Color(0xFF4C0519),
    accent: Color(0xFFF43F5E),
  );

  static const ThemePreset slate = ThemePreset(
    id: 'slate',
    name: 'الرمادي الفاخر',
    tagline: 'بسيط واحترافي',
    primary: Color(0xFF334155),
    primaryLight: Color(0xFF475569),
    primaryDark: Color(0xFF0F172A),
    accent: Color(0xFF14B8A6),
  );

  static const List<ThemePreset> all = [emerald, royal, desert, burgundy, slate];

  static ThemePreset byId(String? id) {
    for (final p in all) {
      if (p.id == id) return p;
    }
    return emerald;
  }
}

/// ألوان التطبيق الدلالية (تتغير حسب الهوية والوضع الفاتح/الداكن).
/// تُقرأ داخل الواجهات عبر `context.palette`.
@immutable
class HarajPalette extends ThemeExtension<HarajPalette> {
  final Color primary;
  final Color primaryLight;
  final Color primaryDark;
  final Color accent;
  final Color gold;
  final Color goldLight;
  final Color paypalBlue;
  final Color verifiedBlue;
  final Color danger;
  final Color success;
  final Color surface;
  final Color card;
  final Color inputFill;
  final Color ink;
  final Color muted;
  final Color border;

  const HarajPalette({
    required this.primary,
    required this.primaryLight,
    required this.primaryDark,
    required this.accent,
    required this.gold,
    required this.goldLight,
    required this.paypalBlue,
    required this.verifiedBlue,
    required this.danger,
    required this.success,
    required this.surface,
    required this.card,
    required this.inputFill,
    required this.ink,
    required this.muted,
    required this.border,
  });

  /// القيم الافتراضية (الزمردي الفاتح) تُستخدم إذا لم يتوفر الثيم لأي سبب.
  static const HarajPalette fallback = HarajPalette(
    primary: Color(0xFF065F46),
    primaryLight: Color(0xFF059669),
    primaryDark: Color(0xFF064E3B),
    accent: Color(0xFF10B981),
    gold: Color(0xFFB45309),
    goldLight: Color(0xFFFFFBEB),
    paypalBlue: Color(0xFF0070BA),
    verifiedBlue: Color(0xFF1D9BF0),
    danger: Color(0xFFDC2626),
    success: Color(0xFF16A34A),
    surface: Color(0xFFF3F6F5),
    card: Color(0xFFFFFFFF),
    inputFill: Color(0xFFFFFFFF),
    ink: Color(0xFF0F172A),
    muted: Color(0xFF64748B),
    border: Color(0xFFE2E8F0),
  );

  factory HarajPalette.from(ThemePreset preset, Brightness brightness) {
    if (brightness == Brightness.dark) {
      return HarajPalette(
        // في الوضع الداكن نرفع درجة اللون الأساسي ليبقى مقروءاً.
        primary: preset.primaryLight,
        primaryLight: preset.accent,
        primaryDark: preset.primaryDark,
        accent: preset.accent,
        gold: const Color(0xFFF59E0B),
        goldLight: const Color(0xFF3A2A0C),
        paypalBlue: const Color(0xFF0079C1),
        verifiedBlue: const Color(0xFF38BDF8),
        danger: const Color(0xFFF87171),
        success: const Color(0xFF4ADE80),
        surface: const Color(0xFF0B1120),
        card: const Color(0xFF151C2C),
        inputFill: const Color(0xFF1B2437),
        ink: const Color(0xFFE5E9F0),
        muted: const Color(0xFF94A3B8),
        border: const Color(0xFF273349),
      );
    }
    return HarajPalette(
      primary: preset.primary,
      primaryLight: preset.primaryLight,
      primaryDark: preset.primaryDark,
      accent: preset.accent,
      gold: fallback.gold,
      goldLight: fallback.goldLight,
      paypalBlue: fallback.paypalBlue,
      verifiedBlue: fallback.verifiedBlue,
      danger: fallback.danger,
      success: fallback.success,
      surface: fallback.surface,
      card: fallback.card,
      inputFill: fallback.inputFill,
      ink: fallback.ink,
      muted: fallback.muted,
      border: fallback.border,
    );
  }

  @override
  HarajPalette copyWith({
    Color? primary,
    Color? primaryLight,
    Color? primaryDark,
    Color? accent,
    Color? gold,
    Color? goldLight,
    Color? paypalBlue,
    Color? verifiedBlue,
    Color? danger,
    Color? success,
    Color? surface,
    Color? card,
    Color? inputFill,
    Color? ink,
    Color? muted,
    Color? border,
  }) {
    return HarajPalette(
      primary: primary ?? this.primary,
      primaryLight: primaryLight ?? this.primaryLight,
      primaryDark: primaryDark ?? this.primaryDark,
      accent: accent ?? this.accent,
      gold: gold ?? this.gold,
      goldLight: goldLight ?? this.goldLight,
      paypalBlue: paypalBlue ?? this.paypalBlue,
      verifiedBlue: verifiedBlue ?? this.verifiedBlue,
      danger: danger ?? this.danger,
      success: success ?? this.success,
      surface: surface ?? this.surface,
      card: card ?? this.card,
      inputFill: inputFill ?? this.inputFill,
      ink: ink ?? this.ink,
      muted: muted ?? this.muted,
      border: border ?? this.border,
    );
  }

  @override
  HarajPalette lerp(covariant ThemeExtension<HarajPalette>? other, double t) {
    if (other is! HarajPalette) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t) ?? b;
    return HarajPalette(
      primary: l(primary, other.primary),
      primaryLight: l(primaryLight, other.primaryLight),
      primaryDark: l(primaryDark, other.primaryDark),
      accent: l(accent, other.accent),
      gold: l(gold, other.gold),
      goldLight: l(goldLight, other.goldLight),
      paypalBlue: l(paypalBlue, other.paypalBlue),
      verifiedBlue: l(verifiedBlue, other.verifiedBlue),
      danger: l(danger, other.danger),
      success: l(success, other.success),
      surface: l(surface, other.surface),
      card: l(card, other.card),
      inputFill: l(inputFill, other.inputFill),
      ink: l(ink, other.ink),
      muted: l(muted, other.muted),
      border: l(border, other.border),
    );
  }
}

extension HarajThemeContext on BuildContext {
  HarajPalette get palette =>
      Theme.of(this).extension<HarajPalette>() ?? HarajPalette.fallback;

  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;
}

/// يبني ThemeData كامل ومتسق لكل المكوّنات من هوية لونية ووضع عرض.
class AppTheme {
  AppTheme._();

  static const double radiusSm = 12;
  static const double radiusMd = 14;
  static const double radiusLg = 18;
  static const double radiusXl = 24;

  /// [primary] و[accent] و[buttonStyle] وأنصاف الأقطار تأتي من لوحة الإدارة.
  static ThemeData build(
    ThemePreset preset,
    Brightness brightness, {
    Color? primary,
    Color? accent,
    String buttonStyle = 'filled',
    double buttonRadius = radiusMd,
    double cardRadius = radiusLg,
    Map<String, Color> colorOverrides = const {},
    Map<String, SurfaceSpec> surfaces = const {},
  }) {
    var p = HarajPalette.from(preset, brightness);
    final isDark = brightness == Brightness.dark;
    if (primary != null) {
      final hsl = HSLColor.fromColor(primary);
      p = p.copyWith(
        primary: isDark ? hsl.withLightness((hsl.lightness + 0.08).clamp(0.0, 1.0)).toColor() : primary,
        primaryDark: hsl.withLightness((hsl.lightness - 0.14).clamp(0.0, 1.0)).toColor(),
        primaryLight: hsl.withLightness((hsl.lightness + 0.18).clamp(0.0, 1.0)).toColor(),
      );
    }
    if (accent != null) {
      final hsl = HSLColor.fromColor(accent);
      p = p.copyWith(gold: accent, goldLight: hsl.withLightness((hsl.lightness + 0.2).clamp(0.0, 1.0)).toColor());
    }
    // ألوان دقيقة لكل عنصر من استوديو التصميم (للوضع الفاتح حتى لا تفسد قراءة الوضع الداكن).
    if (!isDark && colorOverrides.isNotEmpty) {
      final o = colorOverrides;
      p = p.copyWith(
        ink: o['ink'],
        muted: o['muted'],
        surface: o['surface'],
        card: o['card'],
        inputFill: o['inputFill'],
        border: o['border'],
        gold: o['gold'],
        danger: o['danger'],
        success: o['success'],
        verifiedBlue: o['verifiedBlue'],
      );
    }

    final scheme = ColorScheme.fromSeed(
      seedColor: primary ?? preset.primary,
      brightness: brightness,
    ).copyWith(
      primary: p.primary,
      onPrimary: Colors.white,
      secondary: p.gold,
      onSecondary: Colors.white,
      tertiary: p.accent,
      error: p.danger,
      onError: Colors.white,
      surface: p.card,
      onSurface: p.ink,
      onSurfaceVariant: p.muted,
      outline: p.border,
      outlineVariant: p.border,
    );

    final base = ThemeData(
      useMaterial3: true,
      fontFamily: 'Tajawal',
      brightness: brightness,
      colorScheme: scheme,
      visualDensity: VisualDensity.adaptivePlatformDensity,
    );

    final colored =
        base.textTheme.apply(bodyColor: p.ink, displayColor: p.ink);
    final textTheme = colored.copyWith(
      titleLarge: colored.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      titleMedium: colored.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      bodyMedium: colored.bodyMedium?.copyWith(height: 1.5),
      bodyLarge: colored.bodyLarge?.copyWith(height: 1.5),
      headlineSmall: colored.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
      labelLarge: colored.labelLarge?.copyWith(fontWeight: FontWeight.w700),
    );

    OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: color, width: width),
        );

    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(buttonRadius),
    );
    // شكل الأزرار الرئيسية: ممتلئ، ناعم، أو بإطار.
    final (Color btnBg, Color btnFg, BorderSide btnSide) = switch (buttonStyle) {
      'soft' => (p.primary.withValues(alpha: isDark ? 0.28 : 0.14), isDark ? Colors.white : p.primaryDark, BorderSide.none),
      'outlined' => (Colors.transparent, p.primary, BorderSide(color: p.primary, width: 1.6)),
      _ => (p.primary, Colors.white, BorderSide.none),
    };
    const buttonPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 14);
    const buttonText = TextStyle(fontWeight: FontWeight.w700, fontSize: 15);

    return base.copyWith(
      scaffoldBackgroundColor: p.surface,
      canvasColor: p.surface,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[p, HarajSurfaces(surfaces)],
      appBarTheme: AppBarTheme(
        centerTitle: true,
        backgroundColor: isDark ? p.card : p.primary,
        foregroundColor: isDark ? p.ink : Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: isDark ? p.ink : Colors.white,
        ),
        iconTheme: IconThemeData(color: isDark ? p.ink : Colors.white),
      ),
      cardTheme: CardThemeData(
        color: p.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: p.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.inputFill,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        labelStyle: TextStyle(color: p.muted),
        hintStyle: TextStyle(color: p.muted),
        prefixIconColor: p.muted,
        suffixIconColor: p.muted,
        border: inputBorder(p.border),
        enabledBorder: inputBorder(p.border),
        focusedBorder: inputBorder(p.primary, 1.6),
        errorBorder: inputBorder(p.danger),
        focusedErrorBorder: inputBorder(p.danger, 1.6),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: btnBg,
          foregroundColor: btnFg,
          disabledBackgroundColor: p.border,
          disabledForegroundColor: p.muted,
          padding: buttonPadding,
          textStyle: buttonText,
          shape: buttonShape,
          side: btnSide,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: btnBg,
          foregroundColor: btnFg,
          side: btnSide,
          elevation: 0,
          padding: buttonPadding,
          textStyle: buttonText,
          shape: buttonShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.primary,
          side: BorderSide(color: p.border),
          padding: buttonPadding,
          textStyle: buttonText,
          shape: buttonShape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.primary,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        indicatorColor: p.primary.withValues(alpha: isDark ? 0.24 : 0.14),
        elevation: 0,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w800
                : FontWeight.w500,
            color: states.contains(WidgetState.selected) ? p.primary : p.muted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? p.primary : p.muted,
          ),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: isDark ? p.primary : Colors.white,
        unselectedLabelColor:
            isDark ? p.muted : Colors.white.withValues(alpha: 0.72),
        indicatorColor: isDark ? p.primary : Colors.white,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
        labelStyle: const TextStyle(fontWeight: FontWeight.w800),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.card,
        selectedColor: p.primary,
        side: BorderSide(color: p.border),
        labelStyle: TextStyle(color: p.ink, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusXl),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: p.primary,
        textColor: p.ink,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLg),
        ),
      ),
      dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? Colors.white : p.muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? p.primary
              : p.border,
        ),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? p.primary.withValues(alpha: isDark ? 0.28 : 0.14)
                : p.card,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) ? p.primary : p.ink,
          ),
          side: WidgetStateProperty.all(BorderSide(color: p.border)),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.primary,
        linearTrackColor: p.border,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? const Color(0xFF1F2A40) : p.ink,
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        actionTextColor: p.accent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusSm),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: p.card,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radiusXl)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusXl),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
        ),
      ),
    );
  }
}


/// خلفية عنصر من استوديو التصميم: لون أو تدرج أو صورة، مع الشفافية والحجم وطريقة الملء.
@immutable
class SurfaceSpec {
  final String mode; // color | gradient | image
  final Color? color;
  final Color? color2;
  final double angle;
  final String imageUrl;
  final String fit; // cover | contain | fill | repeat
  final double scale;
  final String align; // center | top | bottom
  final double opacity;
  final Color? tint;
  final double tintOpacity;

  const SurfaceSpec({
    required this.mode,
    this.color,
    this.color2,
    this.angle = 135,
    this.imageUrl = '',
    this.fit = 'cover',
    this.scale = 1,
    this.align = 'center',
    this.opacity = 1,
    this.tint,
    this.tintOpacity = 0.3,
  });

  static Color? _hex(Object? v) {
    final s = v?.toString() ?? '';
    if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(s)) return null;
    return Color(int.parse('FF${s.substring(1)}', radix: 16));
  }

  static SurfaceSpec? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final mode = raw['mode']?.toString() ?? '';
    final color = _hex(raw['color']);
    final url = raw['imageUrl']?.toString() ?? '';
    if (mode == 'color' && color == null) return null;
    if (mode == 'gradient' && (color == null || _hex(raw['color2']) == null)) return null;
    if (mode == 'image' && !url.startsWith('https://')) return null;
    if (!const {'color', 'gradient', 'image'}.contains(mode)) return null;
    double n(String k, double d, double lo, double hi) => ((raw[k] as num?)?.toDouble() ?? d).clamp(lo, hi).toDouble();
    return SurfaceSpec(
      mode: mode,
      color: color,
      color2: _hex(raw['color2']),
      angle: n('angle', 135, 0, 360),
      imageUrl: url,
      fit: raw['fit']?.toString() ?? 'cover',
      scale: n('scale', 1, 0.3, 3),
      align: raw['align']?.toString() ?? 'center',
      opacity: n('opacity', 1, 0, 1),
      tint: _hex(raw['tint']),
      tintOpacity: n('tintOpacity', 0.3, 0, 1),
    );
  }

  static Map<String, SurfaceSpec> mapFrom(Object? raw) {
    if (raw is! Map) return const {};
    return {
      for (final e in raw.entries)
        if (SurfaceSpec.fromJson(e.value) != null) e.key.toString(): SurfaceSpec.fromJson(e.value)!,
    };
  }
}

/// خلفيات العناصر المخصصة من الإدارة، متاحة لأي واجهة عبر `context.surface('topBar')`.
@immutable
class HarajSurfaces extends ThemeExtension<HarajSurfaces> {
  final Map<String, SurfaceSpec> items;
  const HarajSurfaces(this.items);

  @override
  HarajSurfaces copyWith({Map<String, SurfaceSpec>? items}) => HarajSurfaces(items ?? this.items);

  @override
  HarajSurfaces lerp(covariant ThemeExtension<HarajSurfaces>? other, double t) =>
      other is HarajSurfaces && t >= 0.5 ? other : this;
}

extension HarajSurfaceContext on BuildContext {
  SurfaceSpec? surface(String key) => Theme.of(this).extension<HarajSurfaces>()?.items[key];
}

/// يرسم خلفية [SurfaceSpec] بملء المساحة المتاحة.
class SurfaceFill extends StatelessWidget {
  final SurfaceSpec spec;
  const SurfaceFill(this.spec, {super.key});

  @override
  Widget build(BuildContext context) {
    final s = spec;
    Widget layer;
    switch (s.mode) {
      case 'color':
        layer = ColoredBox(color: s.color!);
      case 'gradient':
        final rad = (s.angle - 90) * math.pi / 180;
        layer = DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-math.cos(rad), -math.sin(rad)),
              end: Alignment(math.cos(rad), math.sin(rad)),
              colors: [s.color!, s.color2!],
            ),
          ),
        );
      default:
        final fit = switch (s.fit) {
          'contain' => BoxFit.contain,
          'fill' => BoxFit.fill,
          'repeat' => BoxFit.none,
          _ => BoxFit.cover,
        };
        final align = switch (s.align) {
          'top' => Alignment.topCenter,
          'bottom' => Alignment.bottomCenter,
          _ => Alignment.center,
        };
        layer = Stack(
          fit: StackFit.expand,
          children: [
            ClipRect(
              child: Transform.scale(
                scale: s.scale,
                alignment: align,
                child: Image.network(
                  s.imageUrl,
                  fit: fit,
                  alignment: align,
                  repeat: s.fit == 'repeat' ? ImageRepeat.repeat : ImageRepeat.noRepeat,
                  errorBuilder: (context, error, stack) => const SizedBox.shrink(),
                ),
              ),
            ),
            if (s.tint != null) ColoredBox(color: s.tint!.withValues(alpha: s.tintOpacity)),
          ],
        );
    }
    return IgnorePointer(child: Opacity(opacity: s.opacity, child: layer));
  }
}

/// يضع خلفية العنصر [surfaceKey] من استوديو التصميم خلف [child] (إن وُجدت).
class SurfaceClip extends StatelessWidget {
  final String surfaceKey;
  final Widget child;
  final double radius;
  final BorderRadius? borderRadius;
  const SurfaceClip({super.key, required this.surfaceKey, required this.child, this.radius = 0, this.borderRadius});

  @override
  Widget build(BuildContext context) {
    final spec = context.surface(surfaceKey);
    if (spec == null) return child;
    return ClipRRect(
      borderRadius: borderRadius ?? BorderRadius.circular(radius),
      child: Stack(
        children: [
          Positioned.fill(child: SurfaceFill(spec)),
          child,
        ],
      ),
    );
  }
}


/// حجم الخط المتكيف مع الشاشة: يصغر قليلاً على الشاشات الضيقة ويكبر على التابلت،
/// ويحترم تكبير الخط في النظام ضمن حدود آمنة حتى لا تُقص النصوص داخل الأزرار.
double adaptiveTextScale(MediaQueryData mq, [double userScale = 1]) {
  final w = mq.size.shortestSide;
  final screen = w < 330
      ? 0.86
      : w < 370
          ? 0.93
          : w >= 900
              ? 1.15
              : w >= 600
                  ? 1.08
                  : 1.0;
  final system = mq.textScaler.scale(1).clamp(0.85, 1.3).toDouble();
  return (system * screen * userScale).clamp(0.8, 1.45).toDouble();
}
