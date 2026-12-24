/// شكل النوافذ المنبثقة من الاستوديو: النوافذ السفلية ونوافذ وسط الشاشة.
/// تأتي من `ui_text.dart` بأسماء Flutter نفسها، فتشمل كل نوافذ التطبيق.
library;

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart' hide AlertDialog, showDialog, showModalBottomSheet;
import 'package:flutter/material.dart' as m;

import 'fine_look.dart';

/// لون نافذة بكثافتها؛ لون الاستوديو في الوضع الفاتح فقط.
Color _surface(BuildContext context, String color, String opacity, Color? usual) =>
    (context.tint(color) ?? usual ?? Theme.of(context).colorScheme.surface).withValues(alpha: fine(opacity));

ShapeBorder? _edged(ShapeBorder? usual, String width, String ink) {
  final line = fine(width);
  if (line == 0 || usual is! OutlinedBorder) return usual;
  return usual.copyWith(side: BorderSide(color: fineColor(ink) ?? Colors.black26, width: line));
}

Future<T?> showModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor,
  bool isScrollControlled = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool? showDragHandle,
  bool useSafeArea = false,
  ShapeBorder? shape,
}) {
  final screen = MediaQuery.sizeOf(context);
  final theme = Theme.of(context).bottomSheetTheme;
  // نافذة ترسم خلفيتها بنفسها تبقى شفافة، ويسري عليها المقاس والتعتيم والخط.
  final bare = backgroundColor?.a == 0;
  final width = fine('sheetWidth');
  final tall = fine('sheetHeight');
  final least = fine('sheetMin').clamp(0.0, tall);
  return m.showModalBottomSheet<T>(
    context: context,
    backgroundColor: bare ? backgroundColor : _surface(context, 'sheetBg', 'sheetOpacity', backgroundColor ?? theme.modalBackgroundColor),
    barrierColor: Colors.black.withValues(alpha: fine('sheetDim')),
    shape: bare ? shape : _edged(shape ?? theme.shape, 'sheetLine', 'sheetLineInk'),
    constraints: BoxConstraints(
      maxWidth: (screen.width * width).clamp(0.0, 640.0),
      minHeight: bare ? 0 : screen.height * least,
      maxHeight: tall == 1 ? double.infinity : screen.height * tall,
    ),
    isScrollControlled: isScrollControlled || tall < 1 || least > 0,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    showDragHandle: showDragHandle,
    useSafeArea: useSafeArea,
    builder: (_) => FineZoom('sheetText', child: Builder(builder: builder)),
  );
}

Future<T?> showDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) =>
    m.showDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      // تطبيق المستخدمين بمتنقل واحد؛ والمعاينة داخل الإدارة تبقى نوافذها داخلها.
      useRootNavigator: false,
      barrierColor: Colors.black.withValues(alpha: fine('dlgDim')),
      builder: (context) {
        final theme = Theme.of(context);
        final usual = theme.dialogTheme;
        final screen = MediaQuery.sizeOf(context);
        final width = screen.width * fine('dlgWidth');
        final side = (screen.width - width) / 2;
        final blur = fine('dlgBlur');
        final body = Theme(
          data: theme.copyWith(
            dialogTheme: usual.copyWith(
              backgroundColor: _surface(context, 'dlgBg', 'dlgOpacity', usual.backgroundColor),
              shape: _edged(usual.shape, 'dlgLine', 'dlgLineInk'),
              alignment: switch (fineText('dlgPlace')) { 'top' => Alignment.topCenter, 'bottom' => Alignment.bottomCenter, _ => Alignment.center },
              insetPadding: EdgeInsets.symmetric(horizontal: side, vertical: 24),
              constraints: BoxConstraints(minWidth: width.clamp(0.0, 560.0), maxWidth: 560, maxHeight: screen.height * fine('dlgHeight')),
            ),
          ),
          child: FineZoom('dlgText', child: Builder(builder: builder)),
        );
        return blur == 0 ? body : BackdropFilter(filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: body);
      },
    );

class AlertDialog extends m.AlertDialog {
  const AlertDialog({
    super.key,
    super.icon,
    super.title,
    super.titlePadding,
    super.content,
    super.contentPadding,
    super.actions,
    super.actionsAlignment,
    super.actionsPadding,
    super.scrollable,
  });

  /// النافذة الأقصر من محتواها تُمرَّر بدل أن يُقص.
  @override
  bool get scrollable => super.scrollable || fine('dlgHeight') < 1;
}
