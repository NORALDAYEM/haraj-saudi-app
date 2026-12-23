/// عناصر مشتركة لصفحة «حسابي» والدعم. الأساليب والأزرار والحالات العامة في uia_widgets.dart.
library;

import '../../core/ui_text.dart';
import '../../main.dart';
import '../ui_kit.dart' show SettingIcon;
import 'uia_widgets.dart';

/// سطر قائمة موحّد: أيقونة وعنوان وشرح وسهم.
class MenuRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final Color? color;
  /// رقم جوال أو رقم تذكرة: يُعرض من اليسار لليمين.
  final bool ltrSubtitle;
  final bool danger;
  const MenuRow(this.icon, this.title, this.onTap,
      {super.key, this.subtitle, this.color, this.ltrSubtitle = false, this.danger = false});

  static TextStyle _style(TextStyle? base, double size, String key, Color? color) => TextStyle(fontSize: base?.fontSize ?? size).fine(key, color);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = ListTileTheme.of(context);
    final sub = _style(theme.subtitleTextStyle, 14, 'rowSub', context.tint('rowSubColor'));
    return ListTile(
      minVerticalPadding: fine('rowPad'),
      leading: SettingIcon(icon, color: danger ? p.danger : color),
      title: Text(title, style: _style(theme.titleTextStyle, 16, 'rowTitle', danger ? p.danger : context.tint('rowTitleColor'))),
      subtitle: subtitle == null || subtitle!.isEmpty
          ? null
          : ltrSubtitle
              ? RawText(subtitle!, style: sub, textDirection: TextDirection.ltr, textAlign: TextAlign.end)
              : Text(subtitle!, style: sub),
      trailing: danger || !fineOn('rowArrow') ? null : const Icon(Icons.chevron_left_rounded),
      onTap: onTap,
    );
  }
}

/// بطاقة تضم أسطر القائمة بفواصل بينها.
class MenuCard extends StatelessWidget {
  final List<Widget> children;
  const MenuCard(this.children, {super.key});

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (final (i, w) in children.indexed) ...[if (i > 0) const Divider(height: 1), w],
        ]),
      );
}

/// ترويسة صفحات الدعم.
class SupportHeader extends StatelessWidget {
  final String text;
  const SupportHeader(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(colors: [p.primaryDark, p.primary]),
      ),
      child: Row(
        children: [
          const Icon(Icons.support_agent_rounded, size: 40, color: Colors.white),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: context.txBody.copyWith(color: Colors.white))),
        ],
      ),
    );
  }
}

/// رسائل محادثة الدعم أو التذكرة (الأحدث أسفل).
class SupportMessages extends StatelessWidget {
  final List<Map> messages;
  const SupportMessages(this.messages, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.all(12),
      itemCount: messages.length,
      itemBuilder: (context, i) {
        final m = messages[messages.length - 1 - i];
        final text = '${m['text'] ?? ''}';
        if (m['from'] == 'system') {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            child: RawText(text, textAlign: TextAlign.center, style: context.txSub),
          );
        }
        final mine = m['from'] == 'user';
        final at = DateTime.tryParse('${m['at'] ?? ''}')?.toLocal();
        final agent = '${m['agentName'] ?? ''}';
        return Align(
          alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
            decoration: BoxDecoration(
              color: mine ? p.primary : p.card,
              borderRadius: BorderRadiusDirectional.only(
                topStart: const Radius.circular(16),
                topEnd: const Radius.circular(16),
                bottomStart: Radius.circular(mine ? 16 : 4),
                bottomEnd: Radius.circular(mine ? 4 : 16),
              ),
              border: mine ? null : Border.all(color: p.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!mine)
                  RawText(agent.isEmpty ? uiText('الدعم الفني')! : agent, style: context.txTiny.copyWith(color: p.primary)),
                RawText(text, style: context.txBody.copyWith(color: mine ? Colors.white : p.ink)),
                if (at != null)
                  Text(formatAgo(at),
                      style: context.txTiny.copyWith(fontWeight: FontWeight.w400, color: mine ? Colors.white70 : p.muted)),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// حقل كتابة رسالة الدعم مع زر الإرسال.
class SupportComposer extends StatelessWidget {
  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;
  const SupportComposer({super.key, required this.controller, required this.sending, required this.onSend});

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => onSend(),
                  decoration: const InputDecoration(hintText: 'اكتب رسالتك للدعم...'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: 'إرسال',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: sending ? null : onSend,
                icon: sending
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.send_rounded),
              ),
            ],
          ),
        ),
      );
}

/// زر إرسال النوافذ السفلية: ينتظر رد السيرفر، ويعرض الخطأ داخل النافذة (رسائل الأسفل تختفي خلفها)،
/// ويغلقها بالقيمة true عند النجاح فقط. [onSubmit] يعيد نص خطأ الإدخال أو null.
class SheetSubmit extends StatefulWidget {
  final String label;
  final IconData icon;
  final Color? color;
  final bool enabled;
  final Future<String?> Function() onSubmit;
  const SheetSubmit(
      {super.key, required this.label, required this.icon, required this.onSubmit, this.color, this.enabled = true});

  @override
  State<SheetSubmit> createState() => _SheetSubmitState();
}

class _SheetSubmitState extends State<SheetSubmit> {
  bool _busy = false;
  String? _error;

  Future<void> _run() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      error = await widget.onSubmit();
    } catch (e) {
      error = friendlyError(e);
    }
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            InfoNote(Icons.error_outline_rounded, _error!, color: context.palette.danger),
            const SizedBox(height: 12),
          ],
          BusyButton(
            onPressed: widget.enabled ? _run : null,
            busy: _busy,
            icon: widget.icon,
            label: widget.label,
            color: widget.color,
          ),
        ],
      );
}
