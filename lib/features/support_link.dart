import '../core/ui_text.dart';
import '../main.dart';
import 'requests_pages.dart' show ensureSignedIn;
import 'support_page.dart';

/// هل يفتح الدعم من داخل الطلبات والإعلانات.
bool supportLinks(HarajState st) => st.liveMode && setting('support.refs', true) && st.may('askSupport');

/// محادثة دعم عن طلب أو إعلان محدد: تصل لفريقه وفيها رقمه، فلا يشرحه المستخدم من جديد.
Future<void> openSupportFor(BuildContext context, HarajState st, String kind, String id, String title) async {
  if (!await ensureSignedIn(context, st) || !context.mounted) return;
  await Navigator.push(context, stateRoute(st, () => SupportChatPage(st, refKind: kind, refId: id, title: title)));
}

class SupportButton extends StatelessWidget {
  final HarajState st;
  final String kind, id, title;
  const SupportButton(this.st, {super.key, required this.kind, required this.id, required this.title});

  @override
  Widget build(BuildContext context) => supportLinks(st)
      ? TextButton.icon(onPressed: () => openSupportFor(context, st, kind, id, title), icon: const Icon(Icons.support_agent_rounded, size: 20), label: const Text('مشكلة؟ تواصل مع الدعم'))
      : const SizedBox.shrink();
}
