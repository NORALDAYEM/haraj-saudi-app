import '../core/ui_text.dart';

import '../features/shared/uia_widgets.dart';
import '../features/theme_scene.dart';
import '../main.dart';

/// اختيار الثيم ووضع العرض. الثيمات بأقسامها، وكل بطاقة بصورة خلفية ثيمها وألوانه، والاختيار يُطبّق فوراً.
class ThemeSettingsPage extends StatefulWidget {
  final HarajState st;
  const ThemeSettingsPage(this.st, {super.key});

  @override
  State<ThemeSettingsPage> createState() => _ThemeSettingsPageState();
}

class _ThemeSettingsPageState extends State<ThemeSettingsPage> {
  HarajState get st => widget.st;
  late String _group = '';

  /// ثيم دولة المستخدم أول ثيمات الدول.
  List<ThemePreset> _shown(String group) {
    final list = [for (final p in ThemePreset.all) if (group.isEmpty || p.group == group) p];
    final mine = st.countryIso.toUpperCase(), land = group == 'country' || group == 'flag';
    return [for (final p in list) if (land && p.country == mine) p, for (final p in list) if (!land || p.country != mine) p];
  }

  Future<void> _open(ThemePreset preset, bool forced) => Navigator.push<void>(
        context,
        MaterialPageRoute(builder: (_) => _ThemePreviewPage(st: st, preset: preset, onUse: forced ? null : () => st.setThemePreset(preset.id))),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: st, builder: (context, _) => _page(context));

  Widget _page(BuildContext context) {
    final season = ThemeLibrary.season;
    final forced = season != null && season.force;
    final current = st.themePreset;
    final groups = {for (final e in ThemeLibrary.groups.entries) if (ThemePreset.all.any((p) => p.group == e.key)) e.key: e.value};
    final list = _shown(groups.containsKey(_group) ? _group : '');
    return Scaffold(
      appBar: AppBar(title: const Text('المظهر والثيمات')),
      body: CustomScrollView(slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverList.list(children: [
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
            if (current.scene != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('خلفية متحركة'),
                subtitle: const Text('إيقافها يوفر البطارية وتبقى الصورة ثابتة'),
                value: st.themeMotion,
                onChanged: st.setThemeMotion,
              ),
            const SizedBox(height: 18),
            const SectionTitle('الثيم'),
            if (forced) ...[
              const SizedBox(height: 8),
              const InfoNote(Icons.celebration_rounded, 'ثيم المناسبة مفعّل للجميع الآن. يعود الثيم الذي اخترته بعد انتهائها.'),
            ],
            if (st.themeChosenByUser) ...[
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(onPressed: st.followAppTheme, icon: const Icon(Icons.restart_alt_rounded), label: const Text('استخدام ثيم التطبيق الافتراضي')),
              ),
            ],
          ]),
        ),
        if (groups.length > 1)
          SliverToBoxAdapter(
            child: PickRow(padding: const EdgeInsets.symmetric(horizontal: 16), [
              PickChip(label: 'الكل', selected: !groups.containsKey(_group), onSelected: (_) => setState(() => _group = '')),
              for (final e in groups.entries) PickChip(label: e.value, selected: _group == e.key, onSelected: (_) => setState(() => _group = e.key)),
            ]),
          ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + MediaQuery.paddingOf(context).bottom),
          sliver: SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 230, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: 172 + MediaQuery.textScalerOf(context).scale(46)),
            itemCount: list.length,
            itemBuilder: (_, i) => _PresetTile(
              key: ValueKey(list[i].id),
              st: st,
              preset: list[i],
              selected: current.id == list[i].id,
              onTap: list[i].scene != null ? () => _open(list[i], forced) : (forced ? null : () => st.setThemePreset(list[i].id)),
            ),
          ),
        ),
      ]),
    );
  }
}

/// معاينة الثيم بخلفيته المتحركة قبل تطبيقه.
class _ThemePreviewPage extends StatelessWidget {
  final HarajState st;
  final ThemePreset preset;
  final VoidCallback? onUse;
  const _ThemePreviewPage({required this.st, required this.preset, required this.onUse});

  @override
  Widget build(BuildContext context) {
    final scene = preset.scene!;
    return Theme(
      data: st.buildTheme(preset, Theme.of(context).brightness),
      child: Builder(builder: (context) {
        final p = context.palette;
        return Scaffold(
          backgroundColor: p.surface,
          body: Stack(fit: StackFit.expand, children: [
            ThemeSceneView(scene, moving: st.themeMotion, bare: true),
            SafeArea(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Align(
                  alignment: AlignmentDirectional.topStart,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: IconButton.filled(tooltip: 'رجوع', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back_rounded)),
                  ),
                ),
                const Spacer(),
                Container(
                  margin: const EdgeInsets.all(14),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: p.card.withValues(alpha: 0.95), borderRadius: BorderRadius.circular(22), border: Border.all(color: p.border)),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    RawText(preset.name, style: context.txTitle),
                    if (preset.tagline.isNotEmpty) RawText(preset.tagline, style: context.txSub),
                    const SizedBox(height: 10),
                    Row(children: [
                      for (final c in [p.primary, p.primaryLight, p.accent, p.gold, p.surface])
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: Container(width: 26, height: 26, decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: p.border))),
                        ),
                    ]),
                    if (scene.credit.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      RawText(scene.credit, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.txSub),
                    ],
                    const SizedBox(height: 12),
                    if (onUse == null)
                      const Text('ثيم المناسبة مفعّل للجميع الآن.')
                    else
                      FilledButton.icon(
                        onPressed: () {
                          onUse!();
                          Navigator.pop(context);
                        },
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('استخدام هذا الثيم'),
                      ),
                  ]),
                ),
              ]),
            ),
          ]),
        );
      }),
    );
  }
}

class _PresetTile extends StatelessWidget {
  final HarajState st;
  final ThemePreset preset;
  final bool selected;
  final VoidCallback? onTap;

  const _PresetTile({super.key, required this.st, required this.preset, required this.selected, required this.onTap});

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
                  child: ExcludeSemantics(child: _MiniScreen(preset.scene)),
                ),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: RawText(preset.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.txStrong)),
                  if (selected) Icon(Icons.check_circle_rounded, color: p.primary, size: 20),
                ]),
                if (preset.tagline.isNotEmpty) RawText(preset.tagline, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.txSub),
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
  final ThemeScene? scene;
  const _MiniScreen(this.scene);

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
    final photo = scene?.thumb ?? '';
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 148,
        decoration: BoxDecoration(
          color: p.surface,
          image: photo.isEmpty ? null : DecorationImage(image: ResizeImage(NetworkImage(photo), width: 480), fit: BoxFit.cover, onError: (_, __) {}),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                color: p.card.withValues(alpha: (scene?.card ?? 100) / 100),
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
