import '../core/ui_text.dart';

import '../features/shared/uia_widgets.dart';
import '../main.dart';

/// اختيار الثيم ووضع العرض. كل بطاقة مرسومة بألوان ثيمها وخطه وشكل أزراره، والاختيار يُطبّق فوراً.
class ThemeSettingsPage extends StatelessWidget {
  final HarajState st;
  const ThemeSettingsPage(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    final season = ThemeLibrary.season;
    final forced = season != null && season.force;
    final current = st.themePreset;
    return Scaffold(
      appBar: AppBar(title: const Text('المظهر والثيمات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SectionTitle('وضع العرض'),
          const SizedBox(height: 8),
          SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_rounded), label: Text('فاتح')),
              ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_rounded), label: Text('داكن')),
              ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto_rounded), label: Text('تلقائي')),
            ],
            selected: {st.themeMode},
            onSelectionChanged: (v) => st.setThemeMode(v.first),
          ),
          const SizedBox(height: 6),
          Text('الوضع التلقائي يتبع إعدادات الجهاز.', style: context.txSub),
          const SizedBox(height: 24),
          const SectionTitle('الثيم'),
          const SizedBox(height: 8),
          if (forced) ...[
            const InfoNote(Icons.celebration_rounded, 'ثيم المناسبة مفعّل للجميع الآن. يعود الثيم الذي اخترته بعد انتهائها.'),
            const SizedBox(height: 12),
          ],
          LayoutBuilder(
            builder: (context, c) {
              final cols = c.maxWidth > 520 ? 3 : 2;
              const gap = 12.0;
              final w = (c.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final preset in ThemePreset.all)
                    SizedBox(
                      width: w,
                      child: _PresetTile(
                        st: st,
                        preset: preset,
                        selected: current.id == preset.id,
                        onTap: forced ? null : () => st.setThemePreset(preset.id),
                      ),
                    ),
                ],
              );
            },
          ),
          if (st.themeChosenByUser) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: st.followAppTheme,
              icon: const Icon(Icons.restart_alt_rounded),
              label: const Text('استخدام ثيم التطبيق الافتراضي'),
            ),
          ],
        ],
      ),
    );
  }
}

class _PresetTile extends StatelessWidget {
  final HarajState st;
  final ThemePreset preset;
  final bool selected;
  final VoidCallback? onTap;

  const _PresetTile({required this.st, required this.preset, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final radius = BorderRadius.circular(18);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: p.card,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: selected ? p.primary : p.border, width: selected ? 2.2 : 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Theme(
                  data: st.buildTheme(preset, Theme.of(context).brightness),
                  child: const ExcludeSemantics(child: _MiniScreen()),
                ),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: RawText(preset.name, style: context.txStrong)),
                  if (selected) Icon(Icons.check_circle_rounded, color: p.primary, size: 20),
                ]),
                if (preset.tagline.isNotEmpty) RawText(preset.tagline, style: context.txSub),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// شاشة مصغّرة من أشكال فقط (بلا أزرار تُضغط) توضح ألوان الثيم واستدارته.
class _MiniScreen extends StatelessWidget {
  const _MiniScreen();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final cardShape = theme.cardTheme.shape;
    final cardRadius = cardShape is RoundedRectangleBorder ? cardShape.borderRadius.resolve(TextDirection.rtl).topLeft.x : 18.0;
    final buttonShape = theme.filledButtonTheme.style?.shape?.resolve(const {});
    final buttonRadius = buttonShape is RoundedRectangleBorder ? buttonShape.borderRadius.resolve(TextDirection.rtl).topLeft.x : 14.0;
    Widget line(double width, Color c, [double h = 6]) =>
        Container(width: width, height: h, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(h)));
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: ColoredBox(
        color: p.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(gradient: LinearGradient(colors: [p.primaryDark, p.primary, p.primaryLight])),
              child: Row(children: [
                CircleAvatar(radius: 7, backgroundColor: p.accent),
                const SizedBox(width: 6),
                line(36, Colors.white),
                const Spacer(),
                CircleAvatar(radius: 5, backgroundColor: p.gold),
              ]),
            ),
            Container(
              margin: const EdgeInsets.all(8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: p.card,
                border: Border.all(color: p.border),
                borderRadius: BorderRadius.circular(cardRadius * 0.6),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                line(64, p.ink),
                const SizedBox(height: 6),
                line(42, p.muted, 4),
                const SizedBox(height: 10),
                Container(
                  height: 18,
                  decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(buttonRadius * 0.5)),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
