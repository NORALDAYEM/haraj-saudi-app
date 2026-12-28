/// العناصر المشتركة لشاشات المشاوير والوظائف والأعمال والخرائط والطلبات.
/// كل شكل متكرر (رسالة الحالة، الوسم، رأس النافذة، زر الإرسال...) معرّف هنا مرة واحدة.
library;

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/ui_text.dart';
import '../../main.dart';
import '../maps/app_map.dart' show kMapInk;

/// سلّم الخطوط: 20 عنوان صفحة، 16 عنوان بطاقة، 14 نص، 12.5 ثانوي، 11 أصغر مسموح.
/// مبني على أنماط الثيم، فيبقى خط وحجم ولون وسماكة الإدارة سارياً.
extension UiaText on BuildContext {
  TextStyle _role(TextStyle? base, String role, double ratio, FontWeight weight, double height, Color fallback) {
    final spec = TypographySpec.current.roles[role];
    final s = base ?? const TextStyle(fontSize: 14);
    return s.copyWith(
      fontSize: (s.fontSize ?? 14) * ratio,
      height: height,
      letterSpacing: 0,
      fontWeight: spec?.weight ?? weight,
      color: isDarkMode ? fallback : spec?.color ?? fallback,
    );
  }

  TextTheme get _tt => Theme.of(this).textTheme;
  TextStyle get txTitle => _role(_tt.titleLarge, 'title', 20 / 22, FontWeight.w800, 1.35, palette.ink);
  TextStyle get txCard => _role(_tt.titleMedium, 'title', 1, FontWeight.w700, 1.4, palette.ink);
  TextStyle get txBody => _role(_tt.bodyMedium, 'body', 1, FontWeight.w400, 1.5, palette.ink);
  TextStyle get txStrong => _role(_tt.bodyMedium, 'body', 1, FontWeight.w700, 1.45, palette.ink);
  TextStyle get txSub => _role(_tt.bodySmall, 'small', 12.5 / 12, FontWeight.w400, 1.45, palette.muted);
  TextStyle get txTiny => _role(_tt.labelSmall, 'small', 1, FontWeight.w700, 1.35, palette.muted);
}

/// وسم صغير: أيقونة اختيارية ونص، بلون خفيف أو ممتلئ. يلتف النص ولا يُقص.
class TagChip extends StatelessWidget {
  final String text;
  final IconData? icon;
  final Color? color;
  final Color? ink;
  final bool solid;
  /// محتوى كتبه مستخدم: لا تستبدله نصوص الإدارة.
  final bool raw;
  const TagChip(this.text, {super.key, this.icon, this.color, this.ink, this.solid = false, this.raw = false});

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.palette.primary;
    final fg = ink ?? (solid ? Colors.white : c);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: solid ? c : c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 16, color: solid ? fg : c), const SizedBox(width: 4)],
          Flexible(child: (raw ? RawText.new : Text.new)(text, style: context.txTiny.copyWith(color: fg))),
        ],
      ),
    );
  }
}

/// سطر أيقونة ونص يلتف كاملاً، مع لاحقة اختيارية.
class IconLine extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? color;
  final TextStyle? style;
  final Widget? trailing;
  /// محتوى كتبه مستخدم: لا تستبدله نصوص الإدارة.
  final bool raw;
  const IconLine(this.icon, this.text, {super.key, this.color, this.style, this.trailing, this.raw = false});

  @override
  Widget build(BuildContext context) {
    final danger = color == context.palette.danger;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 20, color: (danger ? null : MenuLine.iconInk(context)) ?? color ?? context.palette.primary),
          const SizedBox(width: 8),
          Expanded(child: (raw ? RawText.new : Text.new)(text, style: MenuLine.styled(context, style ?? context.txBody, danger: danger))),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
  }
}

/// صندوق تنبيه أو شرح بلون خفيف.
class InfoNote extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? color;
  final Widget? leading;
  /// زر أسفل النص (إعادة المحاولة مثلاً).
  final Widget? trailing;
  const InfoNote(this.icon, this.text, {super.key, this.color, this.leading, this.trailing});

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.palette.primary;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          leading ?? Icon(icon, size: 20, color: c),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: context.txSub.copyWith(color: context.palette.ink)),
                if (trailing != null) trailing!,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// حالة الشاشة: تحميل، أو فارغ، أو خطأ مع إعادة المحاولة.
/// داخل [RefreshIndicator] تبقى قابلة للسحب بفضل [scrollable].
class StateView extends StatelessWidget {
  final IconData? icon;
  final String? text;
  final bool failed;
  final VoidCallback? onAction;
  final String actionLabel;
  final bool scrollable;
  const StateView.loading({super.key, this.scrollable = false})
      : icon = null,
        text = null,
        failed = false,
        onAction = null,
        actionLabel = '';
  const StateView.empty(IconData this.icon, String this.text, {super.key, this.scrollable = false, this.onAction, this.actionLabel = ''})
      : failed = false;
  const StateView.error(String this.text, VoidCallback this.onAction, {super.key, this.scrollable = false})
      : icon = Icons.cloud_off_rounded,
        failed = true,
        actionLabel = 'إعادة المحاولة';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tone = failed ? p.danger : p.primary;
    final body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: text == null
            ? const [CircularProgressIndicator()]
            : [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(shape: BoxShape.circle, color: tone.withValues(alpha: 0.1)),
                  child: Icon(icon, size: 36, color: tone),
                ),
                const SizedBox(height: 12),
                Text(text!, textAlign: TextAlign.center, style: context.txBody.copyWith(color: p.muted)),
                if (onAction != null) ...[
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: onAction,
                    icon: Icon(failed ? Icons.refresh_rounded : Icons.add_rounded),
                    label: Text(actionLabel),
                  ),
                ],
              ],
      ),
    );
    if (!scrollable) return Center(child: SingleChildScrollView(child: body));
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.hasBoundedHeight ? box.maxHeight : 0),
          child: Center(child: body),
        ),
      ),
    );
  }
}

/// زر رئيسي بعرض كامل: يتعطل ويعرض مؤشراً أثناء الانتظار، فلا ضغط مزدوج.
class BusyButton extends StatefulWidget {
  final VoidCallback? onPressed;
  final bool busy;
  final IconData? icon;
  final String label;
  final Color? color;
  const BusyButton({super.key, required this.onPressed, required this.label, this.busy = false, this.icon, this.color});

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  // ضغطتان قبل إعادة الرسم تصلان معًا رغم busy، فنقبل الأولى فقط.
  bool _tapped = false;

  void _tap() {
    if (_tapped) return;
    _tapped = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _tapped = false)
      ..scheduleFrame();
    widget.onPressed!();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: FilledButton(
          style: widget.color == null ? null : FilledButton.styleFrom(backgroundColor: widget.color, foregroundColor: Colors.white),
          onPressed: widget.busy || widget.onPressed == null ? null : _tap,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.busy)
                const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              else if (widget.icon != null)
                Icon(widget.icon, size: 20),
              if (widget.busy || widget.icon != null) const SizedBox(width: 8),
              Flexible(child: Text(widget.label, textAlign: TextAlign.center)),
            ],
          ),
        ),
      );
}

/// يفتح نافذة سفلية موحدة: مقبض، ومحتوى يُمرَّر فوق لوحة المفاتيح.
Future<T?> showUiaSheet<T>(BuildContext context, {required WidgetBuilder builder}) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: builder,
    );

class SheetBody extends StatelessWidget {
  final String? title;
  final String? subtitle;
  final List<Widget> children;
  const SheetBody({super.key, this.title, this.subtitle, required this.children});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + mq.viewInsets.bottom + mq.viewPadding.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) Text(title!, style: context.txTitle),
          if (subtitle != null) ...[const SizedBox(height: 4), Text(subtitle!, style: context.txSub)],
          if (title != null) const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }
}

/// اختيار واحد من قائمة قصيرة (سبب الإلغاء، موعد الطلب...).
Future<T?> pickOption<T>(BuildContext context,
        {required String title, required List<(T, String)> options, T? selected, String? dismiss}) =>
    showUiaSheet<T>(
      context,
      builder: (ctx) => SheetBody(
        title: title,
        children: [
          for (final o in options)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(o.$1 == selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded),
              title: Text(o.$2),
              onTap: () => Navigator.pop(ctx, o.$1),
            ),
          if (dismiss != null) ...[
            const SizedBox(height: 8),
            OutlinedButton(onPressed: () => Navigator.pop(ctx), child: Text(dismiss)),
          ],
        ],
      ),
    );

/// تأكيد قبل عملية مؤثرة أو لا رجعة فيها.
Future<bool> confirmAction(BuildContext context,
    {required String title, required String body, required String ok, String cancel = 'رجوع', bool danger = false}) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: ctx.txTitle),
      content: Text(body, style: ctx.txBody),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(cancel)),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: ctx.palette.danger, foregroundColor: Colors.white) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return yes == true;
}

/// اتصال أو رسالة نصية. إن لم يتوفر تطبيق يُنسخ الرقم بدل أن يبقى الزر بلا أثر.
Future<void> contactPhone(BuildContext context, String phone, {bool sms = false}) async {
  var ok = false;
  try {
    ok = await launchUrl(Uri(scheme: sms ? 'sms' : 'tel', path: phone));
  } catch (_) {}
  if (ok) return;
  await Clipboard.setData(ClipboardData(text: phone));
  if (context.mounted) showAppSnack(context, 'نسخنا رقم الجوال، اتصل به من هاتفك');
}

/// عنوان ومجموعة اختيارات تلتف على أكثر من سطر.
class ChoiceWrap extends StatelessWidget {
  final String label;
  final Map<String, String> options;
  final String value;
  final ValueChanged<String> onChanged;
  const ChoiceWrap({super.key, required this.label, required this.options, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: context.txStrong),
          const SizedBox(height: 8),
          Wrap(
            spacing: fine('pickGap'),
            runSpacing: 6,
            children: [
              for (final e in options.entries)
                PickChip(label: e.value, selected: value == e.key, onSelected: (_) => onChanged(e.key)),
            ],
          ),
        ],
      );
}

/// زر تصفية أو اختيار صغير، بمقاسه وألوانه من الاستوديو (`pick*`) في كل الصفحات.
class PickChip extends StatelessWidget {
  final Widget label;
  final IconData? icon;
  final Widget? avatar;
  final bool selected;
  final ValueChanged<bool>? onSelected;

  /// لون خاص بصفحة لها ثيمها، مثل متجر الأرقام.
  final Color? onColor, onInk;
  PickChip({super.key, required String label, required this.selected, required this.onSelected, this.icon})
      : label = Text(label),
        avatar = null,
        onColor = null,
        onInk = null;
  const PickChip.of(this.label, {super.key, this.selected = false, required this.onSelected, this.icon, this.avatar, this.onColor, this.onInk});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final size = fine('pickText');
    final line = fine('pickLine');
    final bg = selected ? onColor ?? fineColor('pickOnBg') ?? p.primary : context.tint('pickBg') ?? p.card;
    final ink = selected ? onInk ?? fineColor('pickOnInk') ?? Colors.white : context.tint('pickInk') ?? p.ink;
    final radius = BorderRadius.circular(fine('pickRadius'));
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(borderRadius: radius, side: line == 0 ? BorderSide.none : BorderSide(color: selected ? bg : p.border, width: line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onSelected == null ? null : () => onSelected!(!selected),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: fine('pickHeight') * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5)),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: fine('pickPad')),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (avatar != null) ...[avatar!, const SizedBox(width: 5)],
                if (icon != null) ...[Icon(icon, size: size + 3, color: selected ? ink : p.primary), const SizedBox(width: 5)],
                Flexible(child: DefaultTextStyle.merge(style: TextStyle(fontSize: size, height: 1.3, color: ink, fontWeight: FontWeight.w700), child: label)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// أزرار تصفية في صف واحد يُمرَّر، فلا تأخذ سطرين من مساحة القائمة.
class PickRow extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  const PickRow(this.children, {super.key, this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 0)});

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        heightFactor: 1,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: padding,
          child: Row(children: [
            for (final (i, x) in children.indexed) ...[if (i > 0) SizedBox(width: fine('pickGap')), x],
          ]),
        ),
      );
}

/// ارتفاع خانة البحث المختصرة وزر التصفية بجوارها، ويزيد مع حجم خط الجهاز.
double compactHeight(BuildContext context) => fine('findHeight') * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);

/// خانة بحث من سطر واحد قليل الارتفاع، حتى تبقى المساحة للنتائج.
class CompactSearch extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final VoidCallback onSearch;
  /// كل حرف، لصفحة تبحث أثناء الكتابة.
  final ValueChanged<String>? onChanged;
  final TextInputType? keyboardType;
  const CompactSearch({super.key, required this.controller, required this.hint, required this.onSearch, this.onChanged, this.keyboardType});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = context.txBody.copyWith(fontSize: fine('findText'), height: 1.2);
    final line = OutlineInputBorder(borderRadius: BorderRadius.circular(fine('findRadius')), borderSide: BorderSide(color: p.border));
    return SizedBox(
      height: compactHeight(context),
      child: ValueListenableBuilder(
        valueListenable: controller,
        builder: (context, v, _) => TextField(
          controller: controller,
          textInputAction: TextInputAction.search,
          textAlignVertical: TextAlignVertical.center,
          onSubmitted: (_) => onSearch(),
          onChanged: onChanged,
          keyboardType: keyboardType,
          style: style,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: style.copyWith(color: p.muted),
            hintMaxLines: 1,
            isDense: true,
            filled: true,
            fillColor: p.card,
            contentPadding: EdgeInsets.zero,
            border: line,
            enabledBorder: line,
            prefixIcon: Icon(Icons.search_rounded, size: 20, color: p.muted),
            suffixIcon: v.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'مسح البحث',
                    padding: EdgeInsets.zero,
                    onPressed: () {
                      controller.clear();
                      onChanged?.call('');
                      onSearch();
                    },
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
          ),
        ),
      ),
    );
  }
}

/// شبكة بأعمدة متساوية، وارتفاع كل صف حسب أطول محتوى فيه، فلا يُقص النص مع تكبير الخط.
class EvenGrid extends StatelessWidget {
  final int columns;
  final List<Widget> children;
  final double gap;
  const EvenGrid({super.key, required this.columns, required this.children, this.gap = 8});

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (var i = 0; i < children.length; i += columns)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var c = 0; c < columns; c++) ...[
                      if (c > 0) SizedBox(width: gap),
                      Expanded(child: i + c < children.length ? children[i + c] : const SizedBox.shrink()),
                    ],
                  ],
                ),
              ),
            ),
        ],
      );
}

/// مربع اختيار بأيقونة ونص: نوع النشاط، تصنيف الوظيفة...
class IconTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const IconTile({super.key, required this.icon, required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: selected ? p.primary : p.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: selected ? p.primary : p.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 28, color: selected ? Colors.white : p.primary),
              const SizedBox(height: 4),
              Text(label, textAlign: TextAlign.center, style: context.txTiny.copyWith(color: selected ? Colors.white : p.ink)),
            ],
          ),
        ),
      ),
    );
  }
}

/// وسم قابل للحذف يلتف نصه الطويل بدل أن يُقص (بديل InputChip ذي الارتفاع الثابت).
class RemovableChip extends StatelessWidget {
  final String text;
  final VoidCallback onRemove;
  const RemovableChip(this.text, {super.key, required this.onRemove});

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: context.palette.surface,
          border: Border.all(color: context.palette.border),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 0, 8),
                child: RawText(text, style: context.txStrong),
              ),
            ),
            IconButton(tooltip: 'حذف', onPressed: onRemove, icon: const Icon(Icons.close_rounded, size: 18)),
          ],
        ),
      );
}

/// مبلغ بالريال بفواصل الآلاف، مهما كان نوع القيمة القادمة من الخادم.
String sarText(Object? value) => formatSar(num.tryParse('${value ?? ''}')?.toDouble() ?? 0);

/// عنوان قسم داخل صفحة، مع أيقونة اختيارية.
class SectionTitle extends StatelessWidget {
  final String text;
  final IconData? icon;

  /// محتوى كتبه مستخدم: لا تستبدله نصوص الإدارة.
  final bool raw;
  const SectionTitle(this.text, {super.key, this.icon, this.raw = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 12),
        child: Row(
          children: [
            if (icon != null) ...[Icon(icon, size: 20, color: context.palette.primary), const SizedBox(width: 8)],
            Expanded(child: (raw ? RawText.new : Text.new)(text, style: context.txCard)),
          ],
        ),
      );
}

// ───────────────────────── عناصر الخرائط ─────────────────────────

/// زر فوق الخريطة، شكله وحجمه من الاستوديو.
class MapButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color? color;
  const MapButton({super.key, required this.icon, required this.tooltip, required this.onPressed, this.color});

  @override
  Widget build(BuildContext context) => Material(
        color: (context.tint('mapBtnBg') ?? context.palette.card).withValues(alpha: fine('mapBtnClear')),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(fine('mapBtnRadius')),
          side: fine('mapBtnLine') == 0 ? BorderSide.none : BorderSide(color: context.tint('mapBtnLineInk') ?? context.palette.border, width: fine('mapBtnLine')),
        ),
        clipBehavior: Clip.antiAlias,
        elevation: fine('mapBtnShadow'),
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          iconSize: fine('mapBtnIcon'),
          padding: EdgeInsets.zero,
          constraints: BoxConstraints.tightFor(width: fine('mapBtn'), height: fine('mapBtn')),
          style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
          icon: Icon(icon, color: context.tint('mapBtnInk') ?? color ?? context.palette.ink),
        ),
      );
}

/// اللوح السفلي القابل للسحب فوق الخريطة، بمقبض وحواف موحدة.
/// أجزاء شاشة أو بطاقة بترتيب الإدارة [ids]؛ والجزء الفارغ لا يترك مسافة.
List<Widget> laidOut(List<String> ids, Map<String, List<Widget>> parts, {double gap = 0}) {
  final out = <Widget>[];
  for (final id in ids) {
    final part = parts[id];
    if (part == null || part.isEmpty) continue;
    if (gap > 0 && out.isNotEmpty) out.add(SizedBox(height: gap));
    out.addAll(part);
  }
  return out;
}

class MapPanel extends StatelessWidget {
  final ScrollController scroll;
  final List<Widget> children;
  const MapPanel({super.key, required this.scroll, required this.children});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: p.card,
      elevation: 12,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.vertical(top: Radius.circular(fine('panelRadius'))),
      child: ListView(
        controller: scroll,
        padding: EdgeInsets.fromLTRB(fine('panelPad'), 8, fine('panelPad'), 16 + MediaQuery.of(context).padding.bottom),
        children: [
          if (!fineOn('panelGrip')) const SizedBox(height: 8) else Center(
            child: Container(
              width: 44,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: p.border, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

/// علامة نقطة الانطلاق (دائرة) والوجهة (مربع)، في الخريطة والقوائم.
class RouteDot extends StatelessWidget {
  final bool end;
  final double size;

  /// فوق الخريطة: ألوان ثابتة لأن بلاطاتها فاتحة دائماً.
  final bool onMap;
  const RouteDot({super.key, required this.end, this.size = 24, this.onMap = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shape = end ? BoxShape.rectangle : BoxShape.circle;
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: onMap ? kMapInk : p.ink,
          shape: shape,
          borderRadius: end ? BorderRadius.circular(size * 0.2) : null,
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: size / 4)],
        ),
        child: Container(width: size * 0.36, height: size * 0.36, decoration: BoxDecoration(color: onMap ? Colors.white : p.card, shape: shape)),
      ),
    );
  }
}
