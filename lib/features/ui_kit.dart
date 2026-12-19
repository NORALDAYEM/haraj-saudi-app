import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../main.dart';

/// يطبق مظهر الزجاج على الثيم: خلفية الصفحات شفافة لتظهر الخلفية الفاخرة،
/// والبطاقات والشريط السفلي شبه شفافة حسب إعداد الإدارة.
ThemeData applyGlass(ThemeData t, HarajState st) {
  final p = t.extension<HarajPalette>();
  if (p == null) return t;
  final card = p.card.withValues(alpha: st.glassOpacity.clamp(0.55, 1.0));
  return t.copyWith(
    scaffoldBackgroundColor: Colors.transparent,
    cardTheme: t.cardTheme.copyWith(color: card),
    navigationBarTheme: t.navigationBarTheme.copyWith(
      backgroundColor: p.card.withValues(alpha: 0.86),
    ),
    bottomSheetTheme: t.bottomSheetTheme.copyWith(backgroundColor: p.card),
  );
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
    final sigma = blur ?? 16;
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
  const AppAvatar({super.key, required this.source, required this.name, this.radius = 22, this.ring = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    ImageProvider? image;
    if (source.startsWith('https://')) {
      image = NetworkImage(source);
    } else if (source.isNotEmpty) {
      final f = File(source);
      if (f.existsSync()) image = FileImage(f);
    }
    final trimmed = name.trim();
    final initial = trimmed.isEmpty ? '؟' : String.fromCharCode(trimmed.runes.first);
    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: p.primary.withValues(alpha: 0.16),
      foregroundImage: image,
      onForegroundImageError: image == null ? null : (_, __) {},
      child: Text(initial,
          style: TextStyle(color: p.primary, fontSize: radius * 0.8, fontWeight: FontWeight.w800)),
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
  const CoinsPill({super.key, required this.st, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [p.gold, Color.lerp(p.gold, Colors.white, 0.35)!]),
            borderRadius: BorderRadius.circular(22),
            boxShadow: [BoxShadow(color: p.gold.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 3))],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.monetization_on_rounded, color: Colors.white, size: 18),
              const SizedBox(width: 4),
              Text('${st.goldCoins}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.all(1),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.3), shape: BoxShape.circle),
                child: const Icon(Icons.add_rounded, color: Colors.white, size: 14),
              ),
            ],
          ),
        ),
      ),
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
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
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
    final fallback = Icon(Icons.storefront_rounded, color: Colors.white, size: size * 0.86);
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
