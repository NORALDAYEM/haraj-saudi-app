import '../core/ui_text.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import 'guest_support_page.dart';
import 'shared/uia_widgets.dart' show contactPhone;
import 'shared/uic_widgets.dart';
import 'support_page.dart';

/// مركز الدعم الفني: كل وسائل الدعم مترابطة في مكان واحد
/// (محادثة مباشرة، تذاكر برقم قابل للمتابعة، اتصال وواتساب).
class SupportHubPage extends StatelessWidget {
  final HarajState st;
  const SupportHubPage(this.st, {super.key});

  Future<void> _open(BuildContext context, String url) async {
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && context.mounted) showAppSnack(context, 'تعذر فتح الرابط على هذا الجهاز', error: true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final phone = st.supportPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    final wa = st.supportWhatsapp.replaceAll(RegExp(r'[^0-9]'), '');
    return Scaffold(
      appBar: AppBar(title: const Text('الدعم الفني')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SupportHeader('كيف نقدر نساعدك؟ اختر الطريقة المناسبة، وكل تذكرة لها رقم تتابعه حتى تُحل.'),
          const SizedBox(height: 12),
          MenuCard([
            for (final item in st.control.visibleIds('support.items'))
              ...switch (item) {
                'chat' => [
            if (st.liveMode && st.canSyncWithServer && st.may('askSupport'))
              MenuRow(Icons.forum_rounded, 'محادثة مباشرة مع الدعم',
                  () => Navigator.push(context, stateRoute(st, () => SupportChatPage(st))),
                  subtitle: 'مشاكل الشحن والدفع والإعلانات في حسابك'),
            if (st.liveMode && st.canSyncWithServer)
              MenuRow(Icons.history_rounded, 'محادثاتي مع الدعم', () => Navigator.push(context, stateRoute(st, () => SupportTicketsPage(st))),
                  subtitle: 'عن طلباتك وإعلاناتك، الجارية والسابقة'),
                ],
                'tickets' => [
            // البلاغ الجديد ومتابعة التذكرة برقمها في صفحة واحدة.
            MenuRow(Icons.confirmation_number_rounded, 'تذاكر الدعم',
                () => Navigator.push(context, stateRoute(st, () => GuestSupportPage(st))),
                color: p.gold, subtitle: 'بلاغ جديد، أو متابعة تذكرة برقمها من أي جهاز'),
                ],
                'phone' => [
            if (phone.isNotEmpty)
              MenuRow(Icons.call_rounded, 'اتصال بالدعم', () => contactPhone(context, phone),
                  color: p.success, subtitle: st.supportPhone, ltrSubtitle: true),
                ],
                'whatsapp' => [
            if (wa.isNotEmpty)
              MenuRow(Icons.chat_rounded, 'واتساب الدعم', () => _open(context, 'https://wa.me/$wa'),
                  color: p.success, subtitle: st.supportWhatsapp, ltrSubtitle: true),
                ],
                'terms' => [
            if (st.termsUrl.isNotEmpty)
              MenuRow(Icons.description_outlined, 'الشروط والأحكام', () => _open(context, st.termsUrl),
                  color: p.muted, subtitle: 'سياسة الاستخدام'),
                ],
                _ => const <MenuRow>[],
              },
          ]),
        ],
      ),
    );
  }
}
