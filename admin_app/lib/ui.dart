import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'control_kit.dart' show UnsavedGuard;
import 'session.dart';

/// ثيم تطبيق الإدارة: يُحفظ على الجهاز ويتغير فوراً من «ثيم الإدارة».
class AdminTheme {
  static const options = <(String, Color)>[
    ('زمردي', Color(0xFF10B981)),
    ('أزرق ملكي', Color(0xFF3B82F6)),
    ('بنفسجي', Color(0xFF8B5CF6)),
    ('ذهبي', Color(0xFFF59E0B)),
    ('وردي', Color(0xFFEC4899)),
    ('فيروزي', Color(0xFF06B6D4)),
    ('أحمر', Color(0xFFEF4444)),
    ('نيلي', Color(0xFF6366F1)),
    ('برتقالي', Color(0xFFF97316)),
    ('ليموني', Color(0xFF84CC16)),
  ];
  /// درجات الخلفية: (الاسم، الخلفية، السطح، البطاقة، الحدود).
  static const tones = <String, (String, Color, Color, Color, Color)>{
    'midnight': ('ليلي أزرق', Color(0xFF0B1220), Color(0xFF121A2B), Color(0xFF172036), Color(0xFF26324D)),
    'graphite': ('رمادي فحمي', Color(0xFF111214), Color(0xFF18191C), Color(0xFF1F2125), Color(0xFF2E3137)),
    'royal': ('ملكي بنفسجي', Color(0xFF110E1F), Color(0xFF181430), Color(0xFF201A3D), Color(0xFF332A5C)),
    'emerald': ('زمردي داكن', Color(0xFF07130F), Color(0xFF0C1C16), Color(0xFF10241C), Color(0xFF1E3D31)),
    'black': ('أسود فاخر', Color(0xFF000000), Color(0xFF0A0A0A), Color(0xFF121212), Color(0xFF262626)),
  };
  static final ValueNotifier<Color> accent = ValueNotifier(options.first.$2);
  static String tone = 'midnight';
  static double radius = 18;
  static String density = 'comfortable'; // compact | comfortable
  static double fontScale = 1.0;
  static String cardStyle = 'outlined'; // outlined | filled | glass
  static bool gradientHeaders = true;
  /// يزيد مع كل تغيير ليعاد بناء التطبيق بالثيم الجديد.
  static final ValueNotifier<int> version = ValueNotifier(0);

  /// لون وخلفية تفرضهما «هوية تطبيق الإدارة» على كل المسؤولين. null: اختيار المسؤول.
  static Color? forcedAccent;
  static String? forcedTone;
  static void force({Color? accent, String? tone}) {
    final t = tones.containsKey(tone) ? tone : null;
    if (accent == forcedAccent && t == forcedTone) return;
    forcedAccent = accent;
    forcedTone = t;
    version.value++;
  }

  static Color get color => forcedAccent ?? accent.value;
  static (String, Color, Color, Color, Color) get palette => tones[forcedTone ?? tone] ?? tones['midnight']!;

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final v = p.getInt('admin_accent_color');
      if (v != null) accent.value = Color(v);
      tone = tones.containsKey(p.getString('admin_tone')) ? p.getString('admin_tone')! : 'midnight';
      radius = (p.getDouble('admin_radius') ?? 18).clamp(6, 28).toDouble();
      density = p.getString('admin_density') == 'compact' ? 'compact' : 'comfortable';
      fontScale = (p.getDouble('admin_font_scale') ?? 1).clamp(0.85, 1.25).toDouble();
      cardStyle = const ['outlined', 'filled', 'glass'].contains(p.getString('admin_card_style')) ? p.getString('admin_card_style')! : 'outlined';
      gradientHeaders = p.getBool('admin_gradient_headers') ?? true;
    } catch (_) {}
  }

  static Future<void> _save() async {
    version.value++;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt('admin_accent_color', accent.value.toARGB32());
      await p.setString('admin_tone', tone);
      await p.setDouble('admin_radius', radius);
      await p.setString('admin_density', density);
      await p.setDouble('admin_font_scale', fontScale);
      await p.setString('admin_card_style', cardStyle);
      await p.setBool('admin_gradient_headers', gradientHeaders);
    } catch (_) {}
  }

  static Future<void> setAccent(Color c) async {
    accent.value = c;
    await _save();
  }

  static Future<void> update({String? tone, double? radius, String? density, double? fontScale, String? cardStyle, bool? gradientHeaders}) async {
    if (tone != null) AdminTheme.tone = tone;
    if (radius != null) AdminTheme.radius = radius;
    if (density != null) AdminTheme.density = density;
    if (fontScale != null) AdminTheme.fontScale = fontScale;
    if (cardStyle != null) AdminTheme.cardStyle = cardStyle;
    if (gradientHeaders != null) AdminTheme.gradientHeaders = gradientHeaders;
    await _save();
  }

  static Future<void> reset() async {
    accent.value = options.first.$2;
    tone = 'midnight';
    radius = 18;
    density = 'comfortable';
    fontScale = 1;
    cardStyle = 'outlined';
    gradientHeaders = true;
    await _save();
  }
}

/// ألوان تطبيق الإدارة (هوية داكنة فاخرة).
class AdminColors {
  static const Color bg = Color(0xFF0B1220);
  static const Color surface = Color(0xFF121A2B);
  static const Color card = Color(0xFF172036);
  static const Color border = Color(0xFF26324D);
  static const Color primary = Color(0xFF10B981);
  static const Color gold = Color(0xFFF5B942);
  static const Color danger = Color(0xFFF87171);
  static const Color info = Color(0xFF60A5FA);
  static const Color ink = Color(0xFFE6EAF2);
  static const Color muted = Color(0xFF94A3B8);
}

ThemeData? _themeCache;
int _themeCacheKey = -1;

/// الثيم يُبنى مرة واحدة لكل تغيير (بناؤه مكلف)، لا مع كل إعادة رسم.
ThemeData buildAdminTheme() {
  final key = Object.hash(AdminTheme.version.value, AdminTheme.accent.value.toARGB32(), AdminTheme.tone, AdminTheme.radius,
      AdminTheme.density, AdminTheme.cardStyle);
  final cached = _themeCache;
  if (cached != null && key == _themeCacheKey) return cached;
  _themeCacheKey = key;
  return _themeCache = _buildAdminTheme();
}

ThemeData _buildAdminTheme() {
  final accent = AdminTheme.color;
  final (_, bg, surface, card, borderC) = AdminTheme.palette;
  final r = AdminTheme.radius;
  final compact = AdminTheme.density == 'compact';
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: Brightness.dark,
  ).copyWith(
    primary: accent,
    secondary: AdminColors.gold,
    surface: card,
    onSurface: AdminColors.ink,
    error: AdminColors.danger,
    outline: borderC,
  );
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(r * 0.78),
        borderSide: BorderSide(color: c, width: w),
      );
  final cardColor = switch (AdminTheme.cardStyle) {
    'filled' => Color.alphaBlend(accent.withValues(alpha: 0.06), card),
    'glass' => card.withValues(alpha: 0.72),
    _ => card,
  };
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Tajawal',
    brightness: Brightness.dark,
    colorScheme: scheme,
    visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
    scaffoldBackgroundColor: bg,
    canvasColor: surface,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: AdminColors.ink,
      elevation: 0,
      centerTitle: true,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: const TextStyle(fontFamily: 'Tajawal', fontSize: 17, fontWeight: FontWeight.w800, color: AdminColors.ink),
    ),
    cardTheme: CardThemeData(
      color: cardColor,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.symmetric(vertical: compact ? 3 : 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(r),
        side: AdminTheme.cardStyle == 'filled' ? BorderSide.none : BorderSide(color: borderC),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r + 4), side: BorderSide(color: borderC)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(r + 6))),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r * 0.8), side: BorderSide(color: borderC)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      isDense: compact,
      labelStyle: const TextStyle(color: AdminColors.muted),
      hintStyle: const TextStyle(color: AdminColors.muted),
      border: border(borderC),
      enabledBorder: border(borderC),
      focusedBorder: border(accent, 1.6),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 48),
        padding: EdgeInsets.symmetric(horizontal: 18, vertical: compact ? 10 : 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r * 0.78)),
        textStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w800),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AdminColors.ink,
        side: BorderSide(color: borderC),
        minimumSize: const Size(64, 48),
        padding: EdgeInsets.symmetric(horizontal: 18, vertical: compact ? 10 : 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r * 0.78)),
        textStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accent,
        textStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r * 0.6)),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: surface,
      side: BorderSide(color: borderC),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r * 0.6)),
      labelStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w600, color: AdminColors.ink),
      selectedColor: accent.withValues(alpha: 0.22),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : AdminColors.muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accent : surface),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF1F2A40),
      contentTextStyle: const TextStyle(color: Colors.white, fontFamily: 'Tajawal'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r * 0.7)),
    ),
    dividerTheme: DividerThemeData(color: borderC, space: 1),
    listTileTheme: ListTileThemeData(
      iconColor: accent,
      textColor: AdminColors.ink,
      dense: compact,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r * 0.7)),
    ),
    navigationDrawerTheme: NavigationDrawerThemeData(
      backgroundColor: surface,
      indicatorColor: accent.withValues(alpha: 0.20),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: accent,
      unselectedLabelColor: AdminColors.muted,
      indicatorColor: accent,
      dividerColor: borderC,
      labelStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w800),
    ),
  );
}

/// فاصل فاخر: خط متدرج يتلاشى من الطرفين مع عنوان اختياري في المنتصف.
class LuxDivider extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final EdgeInsetsGeometry padding;
  const LuxDivider({super.key, this.label, this.icon, this.padding = const EdgeInsets.symmetric(vertical: 14)});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.primary;
    Widget line(bool start) => Expanded(
          child: Container(
            height: 1.2,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: start ? [Colors.transparent, c.withValues(alpha: 0.55)] : [c.withValues(alpha: 0.55), Colors.transparent],
              ),
            ),
          ),
        );
    return Padding(
      padding: padding,
      child: Row(children: [
        line(true),
        if (label != null) ...[
          const SizedBox(width: 10),
          if (icon != null) ...[Icon(icon, size: 16, color: c), const SizedBox(width: 6)],
          Flexible(
            flex: 3,
            child: Text(label!,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c, fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: 0.2)),
          ),
          const SizedBox(width: 10),
        ],
        line(false),
      ]),
    );
  }
}

/// بطاقة قسم: عنوان بأيقونة ملونة ووصف اختياري، ثم المحتوى.
class SectionCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData icon;
  final Color? color;
  final List<Widget> children;
  final Widget? trailing;
  const SectionCard({super.key, required this.title, required this.icon, required this.children, this.subtitle, this.color, this.trailing});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            decoration: BoxDecoration(
              gradient: AdminTheme.gradientHeaders
                  ? LinearGradient(colors: [c.withValues(alpha: 0.16), Colors.transparent], begin: AlignmentDirectional.centerStart, end: AlignmentDirectional.centerEnd)
                  : null,
            ),
            child: Row(children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: c.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(AdminTheme.radius * 0.55)),
                child: Icon(icon, size: 19, color: c),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                  if (subtitle != null) Text(subtitle!, style: const TextStyle(color: AdminColors.muted, fontSize: 12)),
                ]),
              ),
              if (trailing != null) trailing!,
            ]),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ],
      ),
    );
  }
}

void showMsg(BuildContext context, String text, {bool error = false}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      backgroundColor: error ? AdminColors.danger : null,
      // فوق شريط الحفظ حتى لا تحجب الرسالة زر «حفظ».
      margin: UnsavedGuard.dirty ? const EdgeInsets.fromLTRB(15, 5, 15, 125) : null,
      content: Text(text),
    ));
}

/// ينفذ عملية على السيرفر مع رسالة نجاح أو خطأ.
Future<bool> runAction(
  BuildContext context,
  AdminSession session,
  Future<void> Function() action, {
  String? success,
}) async {
  try {
    await session.guard(action);
    if (context.mounted && success != null) showMsg(context, success);
    return true;
  } catch (e) {
    if (context.mounted) showMsg(context, adminError(e), error: true);
    return false;
  }
}

Future<bool> confirm(BuildContext context, String title, String body,
    {String ok = 'تأكيد', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: AdminColors.danger) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return r == true;
}

/// صفحة تحمّل بيانات من السيرفر مع حالات التحميل والخطأ والسحب للتحديث.
class Loader extends StatefulWidget {
  final AdminSession session;
  final Future<Map<String, dynamic>> Function() load;
  final Widget Function(BuildContext context, Map<String, dynamic> data, VoidCallback reload) builder;

  /// صفحات العرض فقط: يعرض آخر بيانات معروفة فوراً عند الرجوع للصفحة ثم يحدّثها بهدوء.
  /// لا يُستخدم في صفحات التعديل حتى لا يكتب المستخدم فوق قيم قديمة.
  final String Function()? cacheKey;

  const Loader({super.key, required this.session, required this.load, required this.builder, this.cacheKey});

  @override
  State<Loader> createState() => LoaderState();
}

class LoaderState extends State<Loader> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;
  bool _slow = false;
  bool _inFlight = false;
  String _sig = '';
  Timer? _slowTimer;
  Timer? _barTimer;
  // المؤشر يتأخر قليلاً: التحميل السريع لا يومض.
  bool _showBar = false;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    final cached = _cached;
    if (cached != null) {
      _data = cached.$2;
      _sig = cached.$1;
    }
    reload();
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    _barTimer?.cancel();
    super.dispose();
  }

  static final Map<String, (String, Map<String, dynamic>)> _cache = {};
  static String? _cacheOwner;

  /// بيانات حساب لا تظهر لحساب آخر: تغيّر رمز الدخول أو السيرفر يمسحها.
  String? get _cacheId {
    final key = widget.cacheKey?.call();
    if (key == null) return null;
    final api = widget.session.api;
    final owner = '${api.baseUrl}|${api.token}|${api.country}';
    if (_cacheOwner != owner) {
      _cache.clear();
      _cacheOwner = owner;
    }
    return key;
  }

  (String, Map<String, dynamic>)? get _cached => _cache[_cacheId];

  /// [silent]: تحديث دوري بالخلفية بدون مؤشر تحميل، ولا يعيد الرسم إن لم تتغير البيانات.
  Future<void> reload({bool silent = false}) async {
    if (_inFlight && silent) return;
    _inFlight = true;
    final mine = ++_seq;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
      _barTimer?.cancel();
      _barTimer = Timer(const Duration(milliseconds: 400), () {
        if (mounted && _loading) setState(() => _showBar = true);
      });
      _slowTimer?.cancel();
      _slowTimer = Timer(const Duration(seconds: 5), () {
        if (mounted && _loading) setState(() => _slow = true);
      });
    }
    try {
      final id = _cacheId;
      final d = await widget.session.guard(widget.load);
      // رد متأخر لتصفية سابقة لا يستبدل الأحدث.
      if (!mounted || mine != _seq) return;
      String sig;
      try {
        sig = jsonEncode(d);
      } catch (_) {
        sig = '${DateTime.now().microsecondsSinceEpoch}';
      }
      if (sig != _sig || _data == null) {
        _sig = sig;
        setState(() => _data = d);
      }
      if (id != null && id == _cacheId) {
        if (_cache.length > 40) _cache.remove(_cache.keys.first);
        _cache[id] = (sig, d);
      }
    } catch (e) {
      if (!mounted || mine != _seq) return;
      if (!silent || _data == null) setState(() => _error = adminError(e));
    } finally {
      if (mine == _seq) {
        _inFlight = false;
        _slowTimer?.cancel();
        _barTimer?.cancel();
      }
      if (mounted && mine == _seq && (_loading || _slow)) {
        setState(() {
          _showBar = false;
          _loading = false;
          _slow = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) {
      if (_loading) {
        if (!_showBar) return const SizedBox.expand();
        return Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircularProgressIndicator(),
            if (_slow) ...[
              const SizedBox(height: 14),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 32),
                child: Text('السيرفر يستيقظ الآن (الخطة المجانية تنام عند عدم الاستخدام)... قد يستغرق حتى دقيقة.',
                    textAlign: TextAlign.center, style: TextStyle(color: AdminColors.muted)),
              ),
            ],
          ]),
        );
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 48, color: AdminColors.danger),
              const SizedBox(height: 10),
              Text(_error ?? '', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: reload, child: const Text('إعادة المحاولة')),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: reload,
      child: Stack(
        children: [
          widget.builder(context, data, reload),
          if (_loading && _showBar)
            const Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator(minHeight: 2)),
        ],
      ),
    );
  }
}

/// رقم جوال: يُعرض من اليسار لليمين دائماً حتى داخل نص عربي (وإلا تنعكس علامة + والأرقام).
class PhoneText extends StatelessWidget {
  final Object? phone;
  final TextStyle? style;
  final bool selectable;
  const PhoneText(this.phone, {super.key, this.style, this.selectable = false});

  @override
  Widget build(BuildContext context) {
    final p = '${phone ?? ''}'.trim();
    if (p.isEmpty) return Text('بدون رقم', style: style);
    return selectable
        ? SelectableText(p, textDirection: TextDirection.ltr, style: style)
        : Text(p, textDirection: TextDirection.ltr, style: style, maxLines: 1, overflow: TextOverflow.ellipsis);
  }
}

/// يعزل نصاً لاتينياً (رقم، معرّف) داخل جملة عربية حتى لا ينعكس ترتيبه.
String ltr(Object? v) {
  final s = '${v ?? ''}'.trim();
  return s.isEmpty ? '' : '\u2066$s\u2069';
}

/// زر عملية: يتعطل أثناء التنفيذ فلا يُرسل الطلب مرتين بالضغط المزدوج.
class ActionButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final Future<void> Function()? onPressed;
  final bool outlined;
  final bool danger;
  final Color? color;
  const ActionButton({super.key, required this.label, required this.onPressed, this.icon, this.outlined = false, this.danger = false, this.color});

  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tap = _busy || widget.onPressed == null ? null : _run;
    final c = widget.danger ? AdminColors.danger : widget.color;
    final icon = _busy
        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
        : (widget.icon == null ? null : Icon(widget.icon));
    final label = Text(widget.label);
    if (widget.outlined) {
      return OutlinedButton.icon(style: c == null ? null : OutlinedButton.styleFrom(foregroundColor: c), onPressed: tap, icon: icon, label: label);
    }
    return FilledButton.icon(style: c == null ? null : FilledButton.styleFrom(backgroundColor: c), onPressed: tap, icon: icon, label: label);
  }
}

/// حالة خطأ واضحة مع إعادة المحاولة (لا تظهر كأنها «لا نتائج»).
class ErrorView extends StatelessWidget {
  final String text;
  final VoidCallback onRetry;
  const ErrorView(this.text, {super.key, required this.onRetry});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.cloud_off_rounded, size: 40, color: AdminColors.danger),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center),
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh_rounded), label: const Text('إعادة المحاولة')),
        ]),
      );
}

class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? hint;

  /// التغيّر عن المدة السابقة: النسبة، وهل هو ارتفاع.
  final (int, bool)? delta;
  final VoidCallback? onTap;

  const StatTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.color = AdminColors.primary,
    this.hint,
    this.delta,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (onTap == null) return _box();
    return Semantics(
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(borderRadius: BorderRadius.circular(14), onTap: onTap, child: _box()),
      ),
    );
  }

  Widget _box() {
    final d = delta;
    // العنوان ورمزه فوق، ثم الرقم، ثم التغيّر أو التوضيح.
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 15),
              const SizedBox(width: 5),
              Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AdminColors.muted, fontSize: 11.5))),
              if (onTap != null) const Icon(Icons.chevron_right_rounded, size: 14, color: AdminColors.muted),
            ],
          ),
          FittedBox(
            alignment: AlignmentDirectional.centerStart,
            fit: BoxFit.scaleDown,
            child: Text(value, style: const TextStyle(fontSize: 18, height: 1.3, fontWeight: FontWeight.w800, color: AdminColors.ink)),
          ),
          if (d != null)
            Row(children: [
              Icon(d.$2 ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 12, color: d.$2 ? AdminColors.primary : AdminColors.danger),
              const SizedBox(width: 3),
              Flexible(child: Text('${d.$1}% عن السابق', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AdminColors.muted, fontSize: 10.5))),
            ])
          else if (hint != null)
            Text(hint!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AdminColors.muted, fontSize: 10.5)),
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionHeader(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(text,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w800, color: AdminColors.ink)),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  const Pill(this.text, {super.key, this.color = AdminColors.primary});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(text,
          style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700)),
    );
  }
}

class EmptyView extends StatelessWidget {
  final String text;
  final IconData icon;
  const EmptyView(this.text, {super.key, this.icon = Icons.inbox_outlined});

  @override
  Widget build(BuildContext context) {
    // صفحة كاملة: قابلة للسحب للتحديث. داخل قائمة أخرى: عمود عادي (القائمة داخل قائمة تكسر الرسم).
    return LayoutBuilder(builder: (context, c) {
      final full = c.maxHeight.isFinite;
      final children = [
        SizedBox(height: full ? 80 : 24),
        Icon(icon, size: 52, color: AdminColors.muted),
        const SizedBox(height: 10),
        Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AdminColors.muted)),
        if (!full) const SizedBox(height: 16),
      ];
      if (full) return ListView(physics: const AlwaysScrollableScrollPhysics(), children: children);
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    });
  }
}

String fmtDate(Object? iso) {
  final d = DateTime.tryParse(iso?.toString() ?? '')?.toLocal();
  if (d == null) return '—';
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year}/${two(d.month)}/${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

String fmtNum(Object? v) {
  final n = (v is num) ? v : num.tryParse(v?.toString() ?? '');
  if (n == null) return '—';
  final isInt = n == n.roundToDouble();
  final s = isInt ? n.toInt().toString() : n.toStringAsFixed(2);
  final parts = s.split('.');
  final buf = StringBuffer();
  final digits = parts[0].replaceAll('-', '');
  for (var i = 0; i < digits.length; i++) {
    final fromEnd = digits.length - i;
    buf.write(digits[i]);
    if (fromEnd > 1 && fromEnd % 3 == 1) buf.write(',');
  }
  return '${n < 0 ? '-' : ''}$buf${parts.length > 1 ? '.${parts[1]}' : ''}';
}

List<Map<String, dynamic>> asMapList(Object? v) =>
    (v is List ? v : const []).whereType<Map<String, dynamic>>().toList();

Map<String, dynamic> asMap(Object? v) => v is Map<String, dynamic> ? v : <String, dynamic>{};

/// اختيار مستخدم بالبحث التلقائي: اكتب بداية الرقم (05.. أو 9665..) أو جزءاً من الاسم
/// فتظهر الأسماء والأرقام فوراً، واضغط على المستخدم لاختياره.
class UserPickerField extends StatefulWidget {
  final AdminSession session;
  final ValueChanged<Map<String, dynamic>?> onSelected;
  final String label;
  const UserPickerField({super.key, required this.session, required this.onSelected, this.label = 'المستخدم'});

  @override
  State<UserPickerField> createState() => _UserPickerFieldState();
}

class _UserPickerFieldState extends State<UserPickerField> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _results = const [];
  Map<String, dynamic>? _selected;
  bool _loading = false;
  String? _error;
  int _seq = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _search(String q) async {
    final mine = ++_seq;
    if (q.trim().isEmpty) {
      return setState(() {
        _loading = false;
        _error = null;
        _results = const [];
      });
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await widget.session.guard(
          () => widget.session.api.get('/api/admin/users/lookup?q=${Uri.encodeQueryComponent(q.trim())}'));
      if (!mounted || mine != _seq) return;
      setState(() => _results = asMapList(d['users']));
    } catch (e) {
      if (mounted && mine == _seq) setState(() => _error = adminError(e));
    } finally {
      if (mounted && mine == _seq) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sel = _selected;
    if (sel != null) {
      return Card(
        color: AdminColors.primary.withValues(alpha: 0.12),
        child: ListTile(
          leading: const Icon(Icons.person_pin_rounded, color: AdminColors.primary),
          title: Text((sel['name'] ?? '').toString().isEmpty ? 'بدون اسم' : sel['name'].toString(),
              style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Align(alignment: AlignmentDirectional.centerStart, child: PhoneText(sel['phone'])),
          trailing: IconButton(
            tooltip: 'تغيير',
            icon: const Icon(Icons.close_rounded),
            onPressed: () {
              setState(() => _selected = null);
              widget.onSelected(null);
            },
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _ctrl,
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: 'اكتب بداية الرقم أو الاسم',
            prefixIcon: const Icon(Icons.person_search_rounded),
            suffixIcon: _loading
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : null,
          ),
          onChanged: (v) {
            _debounce?.cancel();
            setState(() => _loading = v.trim().isNotEmpty);
            _debounce = Timer(const Duration(milliseconds: 300), () => _search(v));
          },
        ),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 260),
          child: Card(
            child: _error != null
                ? SingleChildScrollView(child: ErrorView(_error!, onRetry: () => _search(_ctrl.text)))
                : _results.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(_loading ? 'جاري البحث...' : (_ctrl.text.trim().isEmpty ? 'اكتب الاسم أو الرقم لتظهر النتائج' : 'لا توجد نتائج'), textAlign: TextAlign.center, style: const TextStyle(color: AdminColors.muted)),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    itemCount: _results.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final u = _results[i];
                      return ListTile(
                        dense: true,
                        leading: AdminAvatar(url: '${u['avatarUrl'] ?? ''}', name: '${u['name'] ?? ''}', radius: 17),
                        title: Text((u['name'] ?? '').toString().isEmpty ? 'بدون اسم' : u['name'].toString()),
                        subtitle: Align(alignment: AlignmentDirectional.centerStart, child: PhoneText(u['phone'])),
                        trailing: u['banned'] == true ? const Icon(Icons.block_rounded, color: AdminColors.danger, size: 18) : null,
                        onTap: () {
                          setState(() => _selected = u);
                          widget.onSelected(u);
                        },
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

/// صورة المسؤول أو أول حرف من اسمه.
class AdminAvatar extends StatelessWidget {
  final String url;
  final String name;
  final double radius;
  const AdminAvatar({super.key, required this.url, required this.name, this.radius = 22});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.primary;
    final letter = name.trim().isEmpty ? '؟' : name.trim().characters.first;
    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: [c, Color.lerp(c, Colors.black, 0.35)!]),
        border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: url.startsWith('https://')
          ? NetImage(url, width: radius * 2, height: radius * 2, error: Center(child: Text(letter, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: radius * 0.8))))
          : Center(child: Text(letter, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: radius * 0.8))),
    );
  }
}

/// صورة من الشبكة تُفك بحجم عرضها فقط (لا بدقتها الأصلية): أخف على الذاكرة وأسرع بكثير في القوائم والشبكات.
class NetImage extends StatelessWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget? error;
  final Map<String, String>? headers;
  const NetImage(this.url, {super.key, this.width, this.height, this.fit = BoxFit.cover, this.error, this.headers});

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    Widget img(double? box) {
      // «تغطية» قد تكبّر الصورة لتملأ المربع، فنفكها بدقة أعلى قليلاً.
      final px = ((box ?? 400) * dpr * (fit == BoxFit.cover ? 1.8 : 1.2)).round().clamp(48, 1600);
      return Image.network(
        url,
        width: width,
        height: height,
        fit: fit,
        headers: headers,
        cacheWidth: px,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        // الصورة المحمّلة سابقاً تظهر فوراً، والجديدة تظهر بتدرج بدل القفز.
        frameBuilder: (_, child, frame, sync) =>
            sync ? child : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: const Duration(milliseconds: 180), child: child),
        errorBuilder: (_, __, ___) => error ?? const Center(child: Icon(Icons.broken_image_rounded, color: AdminColors.muted)),
      );
    }

    final w = width != null && width!.isFinite ? width : null;
    final h = height != null && height!.isFinite ? height : null;
    if (w != null) return img(h != null && h > w ? h : w);
    if (h != null) return img(h);
    return LayoutBuilder(builder: (context, c) {
      final bw = c.maxWidth.isFinite ? c.maxWidth : null;
      final bh = c.maxHeight.isFinite ? c.maxHeight : null;
      final box = bw == null ? bh : (bh != null && bh > bw ? bh : bw);
      return img(box);
    });
  }
}

/// شاشات تطبيق المستخدمين التي يفتحها بنر أو زر منبثق (`TILE_SCREENS` في الخادم).
const appScreens = {
  'home': 'الرئيسية',
  'auctions': 'المزادات',
  'chats': 'الرسائل',
  'add_listing': 'إضافة إعلان',
  'jobs': 'الوظائف',
  'rides': 'المشاوير',
  'coins': 'شحن العملات',
  'store': 'متجر الزينة',
  'notifications': 'الإشعارات',
  'support': 'الدعم الفني',
  'profile': 'حسابي',
  'my_listings': 'إعلاناتي',
  'purchases': 'طلبات الشراء',
  'shipping': 'طلبات السيارة',
  'business': 'حساب الأعمال',
  'kyc': 'توثيق الهوية',
};
