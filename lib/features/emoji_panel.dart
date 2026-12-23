import '../core/ui_text.dart';
import '../main.dart' show HarajThemeContext, setting;

/// الوجوه الأساسية، وتستبدلها الإدارة من مركز التحكم (`chat.emojis`).
const _defaults = '😀 😁 😂 🤣 😊 😇 🙂 😉 😍 🥰 😘 😋 😎 🤩 🥳 🤔 🤨 😐 😏 🙄 😬 😴 😷 🤒 🥵 🥶 😱 😳 🥺 😢 😭 😤 😡 🤝 👍 👎 👌 ✌️ 🤞 👏 🙌 🙏 💪 👋 🫡 👀 ❤️ 🧡 💛 💚 💙 💜 🤍 💔 💯 🔥 ✨ 🎉 🎁 🌹 ☕ 🚗 🏠 📱 📍 💰 ✅ ❌ ⏰ 📞';

List<String> chatEmojis() {
  final raw = setting('chat.emojis', '').trim();
  return {...(raw.isEmpty ? _defaults : raw).split(RegExp(r'\s+'))}.where((e) => e.isNotEmpty).toList();
}

/// رسالة من وجه إلى ثلاثة بلا كلام: تظهر كبيرة.
bool isEmojiOnly(String text) {
  final t = text.replaceAll(RegExp(r'\s'), '');
  if (t.isEmpty || t.characters.length > 3) return false;
  return t.characters.every((c) => RegExp(r'[\u{1F000}-\u{1FAFF}\u2600-\u27BF\u2B00-\u2BFF\u231A\u231B\u23E9-\u23F3]', unicode: true).hasMatch(c));
}

/// لوحة الوجوه تحت خانة الكتابة: تضيف الوجه مكان المؤشر.
class EmojiPanel extends StatelessWidget {
  final TextEditingController controller;
  final int maxLength;
  const EmojiPanel({super.key, required this.controller, required this.maxLength});

  void _set(String text, int caret) =>
      controller.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: caret));

  (String, String) _split() {
    final v = controller.value;
    final s = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    return (v.text.substring(0, s.start), v.text.substring(s.end));
  }

  void _add(String emoji) {
    final (before, after) = _split();
    if ((before + emoji + after).characters.length > maxLength) return;
    _set(before + emoji + after, before.length + emoji.length);
  }

  void _erase() {
    final selected = controller.selection.isValid && !controller.selection.isCollapsed;
    final (before, after) = _split();
    final kept = selected ? before : before.characters.skipLast(1).toString();
    _set(kept + after, kept.length);
  }

  @override
  Widget build(BuildContext context) {
    final list = chatEmojis();
    final size = fine('emojiSize');
    final cell = MediaQuery.textScalerOf(context).scale(size) * 1.5;
    return Container(
      height: fine('emojiHeight'),
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: context.palette.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.palette.border),
      ),
      child: Stack(children: [
        GridView.builder(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 56),
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: cell, mainAxisExtent: cell),
          itemCount: list.length,
          itemBuilder: (_, i) => InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _add(list[i]),
            child: Center(child: RawText(list[i], style: TextStyle(fontSize: size, height: 1.2))),
          ),
        ),
        PositionedDirectional(
          end: 4,
          bottom: 4,
          child: IconButton.filled(tooltip: 'مسح', onPressed: _erase, icon: const Icon(Icons.backspace_outlined, size: 20)),
        ),
      ]),
    );
  }
}
