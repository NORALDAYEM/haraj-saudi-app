/// بديل `material.dart` لملفات تطبيق المستخدم: يستبدل النصوص الثابتة بما كتبته الإدارة.
///
/// استورد هذا الملف بدل `package:flutter/material.dart`، واكتب [Text] و[InputDecoration]
/// و[IconButton] و[PopupMenuButton] و[Tooltip] و[Tab] كالمعتاد. النص المطابق حرفياً لمفتاح في
/// `control.texts` يظهر ببديله، والباقي كما هو.
///
/// محتوى المستخدمين (عناوين الإعلانات، الأسماء، الرسائل، التعليقات...) يُعرض بـ [RawText]
/// حتى لا يُستبدل إن صادف مطابقته لنص من التطبيق.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' as m;
import 'package:flutter/material.dart' hide Text, InputDecoration, IconButton, PopupMenuButton, Tooltip, Tab;

import 'remote_control.dart';

export 'package:flutter/material.dart' hide Text, InputDecoration, IconButton, PopupMenuButton, Tooltip, Tab;

/// نص لا يُستبدل أبداً (محتوى كتبه مستخدم).
typedef RawText = m.Text;

/// بديل النص [s] من الإدارة، أو هو نفسه.
String? uiText(String? s) {
  final texts = RemoteControl.current.texts;
  return texts.isEmpty || s == null ? s : texts[s] ?? s;
}

/// يوضع فوق التطبيق: عند وصول نصوص جديدة يعيد بناء ما تحته، حتى الودجات الثابتة (`const`).
class UiTextScope extends StatefulWidget {
  final Map<String, String> texts;
  final Widget child;
  const UiTextScope({super.key, required this.texts, required this.child});

  @override
  State<UiTextScope> createState() => _UiTextScopeState();
}

class _UiTextScopeState extends State<UiTextScope> {
  @override
  void didUpdateWidget(UiTextScope old) {
    super.didUpdateWidget(old);
    if (_same(old.texts, widget.texts)) return;
    // [Text] يتحدث عبر InheritedWidget، أما الحقول والتلميحات فتقرأ النص داخل ودجات Flutter
    // نفسها، فنطلب إعادة بنائها مرة واحدة (يحدث هذا فقط عندما تغيّر الإدارة نصاً).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.visitChildElements(_rebuildAll);
    });
  }

  static void _rebuildAll(Element e) {
    if (e is ComponentElement) e.markNeedsBuild();
    e.visitChildren(_rebuildAll);
  }

  @override
  Widget build(BuildContext context) => _UiTextData(texts: widget.texts, child: widget.child);
}

bool _same(Map<String, String> a, Map<String, String> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final e in a.entries) {
    if (b[e.key] != e.value) return false;
  }
  return true;
}

class _UiTextData extends InheritedWidget {
  final Map<String, String> texts;
  const _UiTextData({required this.texts, required super.child});

  @override
  bool updateShouldNotify(_UiTextData old) => !_same(old.texts, texts);
}

class Text extends StatelessWidget {
  final String data;
  final TextStyle? style;
  final StrutStyle? strutStyle;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final Locale? locale;
  final bool? softWrap;
  final TextOverflow? overflow;
  final TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;
  final TextWidthBasis? textWidthBasis;
  final TextHeightBehavior? textHeightBehavior;
  final Color? selectionColor;
  const Text(
    this.data, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  });

  @override
  Widget build(BuildContext context) {
    // الاعتماد على النطاق يُسجَّل دائماً (قراءة واحدة رخيصة) حتى يصل أول نص جديد لاحقاً.
    final texts =
        context.dependOnInheritedWidgetOfExactType<_UiTextData>()?.texts ?? RemoteControl.current.texts;
    return m.Text(
      texts.isEmpty ? data : texts[data] ?? data,
      style: style,
      strutStyle: strutStyle,
      textAlign: textAlign,
      textDirection: textDirection,
      locale: locale,
      softWrap: softWrap,
      overflow: overflow,
      textScaler: textScaler,
      maxLines: maxLines,
      semanticsLabel: semanticsLabel,
      textWidthBasis: textWidthBasis,
      textHeightBehavior: textHeightBehavior,
      selectionColor: selectionColor,
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(StringProperty('data', data, showName: false));
  }
}

/// الحقول تقرأ هذه الخصائص وقت البناء، فالاستبدال يحدث في القراءة نفسها.
class InputDecoration extends m.InputDecoration {
  const InputDecoration({
    super.icon,
    super.label,
    super.labelText,
    super.labelStyle,
    super.floatingLabelStyle,
    super.helperText,
    super.helperStyle,
    super.helperMaxLines,
    super.hintText,
    super.hintStyle,
    super.hintMaxLines,
    super.errorText,
    super.errorStyle,
    super.errorMaxLines,
    super.floatingLabelBehavior,
    super.isCollapsed,
    super.isDense,
    super.contentPadding,
    super.prefixIcon,
    super.prefixIconConstraints,
    super.prefix,
    super.prefixText,
    super.prefixStyle,
    super.prefixIconColor,
    super.suffixIcon,
    super.suffix,
    super.suffixText,
    super.suffixStyle,
    super.suffixIconColor,
    super.suffixIconConstraints,
    super.counter,
    super.counterText,
    super.counterStyle,
    super.filled,
    super.fillColor,
    super.errorBorder,
    super.focusedBorder,
    super.focusedErrorBorder,
    super.disabledBorder,
    super.enabledBorder,
    super.border,
    super.enabled,
    super.alignLabelWithHint,
    super.constraints,
  });

  @override
  String? get labelText => uiText(super.labelText);
  @override
  String? get hintText => uiText(super.hintText);
  @override
  String? get helperText => uiText(super.helperText);
  @override
  String? get errorText => uiText(super.errorText);
  @override
  String? get suffixText => uiText(super.suffixText);
  @override
  String? get prefixText => uiText(super.prefixText);
}

class IconButton extends m.IconButton {
  const IconButton({
    super.key,
    super.iconSize,
    super.visualDensity,
    super.padding,
    super.alignment,
    super.color,
    required super.onPressed,
    super.onLongPress,
    super.tooltip,
    super.constraints,
    super.style,
    super.isSelected,
    super.selectedIcon,
    required super.icon,
  });
  const IconButton.filled({
    super.key,
    super.iconSize,
    super.visualDensity,
    super.padding,
    super.color,
    required super.onPressed,
    super.tooltip,
    super.constraints,
    super.style,
    required super.icon,
  }) : super.filled();
  const IconButton.filledTonal({
    super.key,
    super.iconSize,
    super.visualDensity,
    super.padding,
    super.color,
    required super.onPressed,
    super.tooltip,
    super.constraints,
    super.style,
    required super.icon,
  }) : super.filledTonal();
  const IconButton.outlined({
    super.key,
    super.iconSize,
    super.visualDensity,
    super.padding,
    super.color,
    required super.onPressed,
    super.tooltip,
    super.constraints,
    super.style,
    required super.icon,
  }) : super.outlined();

  @override
  String? get tooltip => uiText(super.tooltip);
}

class PopupMenuButton<T> extends m.PopupMenuButton<T> {
  const PopupMenuButton({
    super.key,
    required super.itemBuilder,
    super.initialValue,
    super.onOpened,
    super.onSelected,
    super.onCanceled,
    super.tooltip,
    super.elevation,
    super.padding,
    super.child,
    super.icon,
    super.iconSize,
    super.offset,
    super.enabled,
    super.shape,
    super.color,
    super.iconColor,
    super.constraints,
    super.position,
    super.style,
  });

  @override
  String? get tooltip => uiText(super.tooltip);
}

class Tooltip extends m.Tooltip {
  const Tooltip({super.key, super.message, super.richMessage, super.preferBelow, super.triggerMode, super.child});

  @override
  String? get message => uiText(super.message);
}

class Tab extends m.Tab {
  const Tab({super.key, super.text, super.icon, super.iconMargin, super.height, super.child});

  @override
  String? get text => uiText(super.text);
}
