/// شكل القوائم المنسدلة من الاستوديو («القوائم المنسدلة»): قوائم الاختيار في النماذج وقوائم النقاط الثلاث.
/// تأتي من `ui_text.dart` بأسماء Flutter نفسها، فتشمل كل قوائم التطبيق.
library;

import 'package:flutter/material.dart' hide DropdownButtonFormField, PopupMenuItem;
import 'package:flutter/material.dart' as m;

import 'fine_look.dart';

/// لون القائمة بشفافيتها؛ [usual] لون الثيم.
Color menuColor(Color usual, {required bool dark}) =>
    ((dark ? null : fineColor('menuBg')) ?? usual).withValues(alpha: usual.a * fine('menuOpacity'));

/// استدارة قائمة النقاط الثلاث وإطارها فوق شكلها المعتاد.
ShapeBorder? menuShape(ShapeBorder? usual) {
  if (usual is! RoundedRectangleBorder) return usual;
  final line = fine('popLine');
  return usual.copyWith(
    borderRadius: usual.borderRadius * fine('popRadius'),
    side: line == 0 ? null : BorderSide(color: fineColor('popLineInk') ?? Colors.black26, width: line),
  );
}

BoxConstraints menuConstraints() {
  final max = fine('popWidth');
  return BoxConstraints(minWidth: fine('popMin').clamp(0, max), maxWidth: max, maxHeight: fine('popMax'));
}

/// سطر داخل قائمة مفتوحة: حجم خطه ورموزه ولونهما وارتفاعه.
class MenuLine extends StatelessWidget {
  final double? fontSize;
  final Widget child;
  const MenuLine({super.key, this.fontSize, required this.child});

  /// اللون والسماكة لنص له أسلوبه الخاص داخل سطر قائمة. لا يغيّران شيئاً خارج القوائم.
  /// [danger]: خيار حذف أو حظر يبقى بلونه المنبّه.
  static TextStyle styled(BuildContext context, TextStyle own, {bool danger = false}) {
    if (!_inside(context)) return own;
    final style = own.merge(_style(context));
    return danger ? style.copyWith(color: own.color) : style;
  }

  static Color? iconInk(BuildContext context) => _inside(context) ? context.tint('menuIconInk') : null;

  static bool _inside(BuildContext context) => context.findAncestorWidgetOfExactType<MenuLine>() != null;

  static TextStyle _style(BuildContext context) =>
      TextStyle(color: context.tint('menuInk'), fontWeight: fineOn('menuBold') ? FontWeight.w800 : null);

  @override
  Widget build(BuildContext context) => FineZoom(
        'menuText',
        icons: 'menuIcon',
        child: DefaultTextStyle.merge(
          style: _style(context).copyWith(fontSize: fontSize),
          child: IconTheme.merge(
            data: IconThemeData(color: context.tint('menuIconInk')),
            child: Container(
              constraints: BoxConstraints(minHeight: fine('menuRow')),
              alignment: AlignmentDirectional.centerStart,
              child: child,
            ),
          ),
        ),
      );
}

class PopupMenuItem<T> extends m.PopupMenuItem<T> {
  const PopupMenuItem({super.key, super.value, super.onTap, super.enabled, super.textStyle, super.labelTextStyle, required super.child});

  @override
  double get height => fine('menuRow');
  @override
  EdgeInsets get padding => EdgeInsets.symmetric(horizontal: fine('popPad'));
  @override
  Widget? get child => MenuLine(child: super.child ?? const SizedBox.shrink());
}

class DropdownButtonFormField<T> extends StatelessWidget {
  final T? initialValue;
  final List<DropdownMenuItem<T>>? items;
  final ValueChanged<T?>? onChanged;
  final InputDecoration decoration;
  final FormFieldValidator<T>? validator;
  final Widget? hint;
  final bool isExpanded;
  const DropdownButtonFormField({
    super.key,
    required this.items,
    required this.onChanged,
    this.initialValue,
    this.decoration = const InputDecoration(),
    this.validator,
    this.hint,
    this.isExpanded = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final usual = theme.textTheme.titleMedium ?? const TextStyle(fontSize: 16);
    final style = fine('dropText') == 1 ? null : usual.fine('dropText');
    final clear = fine('menuOpacity') < 1;
    final color = menuColor(theme.canvasColor, dark: theme.brightness == Brightness.dark);
    final width = fine('dropWidth');
    final arrow = context.tint('dropArrowInk');
    // ظل قوائم الاختيار يُرسم تحت لونها، فيعكّرها إن كانت شفافة.
    final shadow = clear ? 0 : _elevation(fine('dropShadow'));
    final radius = BorderRadius.circular(fine('dropRadius'));
    final rows = [
      for (final i in items ?? <DropdownMenuItem<T>>[])
        DropdownMenuItem<T>(
          key: i.key,
          value: i.value,
          onTap: i.onTap,
          enabled: i.enabled,
          alignment: i.alignment,
          child: MenuLine(fontSize: usual.fontSize, child: i.child),
        ),
    ];
    return Theme(
      data: theme.copyWith(focusColor: context.tint('dropPicked')),
      child: width == 1
          ? m.DropdownButtonFormField<T>(
              initialValue: initialValue,
              items: rows,
              // المختار داخل الخانة المغلقة بشكله المعتاد، لا بشكل سطر القائمة.
              selectedItemBuilder: (_) => items ?? const [],
              onChanged: onChanged,
              decoration: decoration,
              validator: validator,
              hint: hint,
              isExpanded: isExpanded,
              style: style,
              iconSize: fine('dropArrow'),
              iconEnabledColor: arrow,
              dropdownColor: color,
              menuMaxHeight: fine('dropMax'),
              elevation: shadow,
              borderRadius: radius,
            )
          : FormField<T>(
              initialValue: initialValue,
              validator: validator,
              // خانة Flutter لا تسمح بعرض مختلف للقائمة، فالإطار هنا داخل الزر نفسه.
              builder: (field) => LayoutBuilder(builder: (context, box) {
                Widget shell(Widget? value) => InputDecorator(
                      decoration: decoration.applyDefaults(InputDecorationTheme.of(context)).copyWith(errorText: field.errorText),
                      isEmpty: value == null,
                      child: Row(children: [
                        Expanded(child: value ?? const SizedBox.shrink()),
                        Icon(Icons.arrow_drop_down, size: fine('dropArrow'), color: onChanged == null ? theme.disabledColor : arrow ?? theme.colorScheme.onSurfaceVariant),
                      ]),
                    );
                return DropdownButtonHideUnderline(
                  child: DropdownButton<T>(
                    value: rows.any((r) => r.value == field.value) ? field.value : null,
                    items: rows,
                    selectedItemBuilder: (_) => [for (final i in items ?? <DropdownMenuItem<T>>[]) i.value == field.value ? shell(i.child) : const SizedBox.shrink()],
                    hint: shell(hint),
                    onChanged: onChanged == null
                        ? null
                        : (v) {
                            field.didChange(v);
                            onChanged!(v);
                          },
                    isExpanded: true,
                    // الارتفاع من MenuLine، والقيمة الأساسية هنا تثبّته على 48.
                    itemHeight: null,
                    icon: const SizedBox.shrink(),
                    iconSize: 0,
                    style: style,
                    dropdownColor: color,
                    menuMaxHeight: fine('dropMax'),
                    menuWidth: box.maxWidth * width,
                    elevation: shadow,
                    borderRadius: radius,
                  ),
                );
              }),
            ),
    );
  }

  /// درجات الظل المعرّفة في Flutter؛ يُختار الأقرب.
  static int _elevation(double v) => kElevationToShadow.keys.reduce((a, b) => (a - v).abs() <= (b - v).abs() ? a : b);
}
