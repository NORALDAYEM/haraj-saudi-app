import 'package:flutter/material.dart';

/// رمز العلم النصي (SA → 🇸🇦)، لما لا يقبل إلا نصاً.
String flagOf(Object? iso) {
  final c = '${iso ?? ''}'.toUpperCase();
  if (!RegExp(r'^[A-Z]{2}$').hasMatch(c)) return '';
  return String.fromCharCodes(c.codeUnits.map((u) => 0x1F1E6 + u - 65));
}

/// علم الدولة صورةً من داخل التطبيق، فيظهر بالشكل نفسه على كل جوال ومتصفح. الرمز الفارغ أو «*» = كل الدول.
class FlagImage extends StatelessWidget {
  final String iso;
  final double size;
  const FlagImage(this.iso, {super.key, this.size = 22});

  @override
  Widget build(BuildContext context) {
    final cc = iso.toUpperCase();
    if (cc.isEmpty || cc == '*') return Icon(Icons.public_rounded, size: size, color: Theme.of(context).colorScheme.primary);
    return Image.asset(
      'assets/flags/$cc.png',
      package: 'haraj_admin',
      width: size * 1.33,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: cc,
      errorBuilder: (_, __, ___) => Text(flagOf(cc), style: TextStyle(fontSize: size * .9)),
    );
  }
}

/// العلم ثم الاسم في سطر واحد، للقوائم.
class FlagName extends StatelessWidget {
  final String iso;
  final String name;
  final TextStyle? style;
  const FlagName(this.iso, this.name, {super.key, this.style});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        FlagImage(iso, size: 18),
        const SizedBox(width: 8),
        Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
      ]);
}
