import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import 'guest_support_page.dart';
import 'support_page.dart';

/// مركز الدعم الفني: كل وسائل الدعم مترابطة في مكان واحد
/// (محادثة مباشرة، تذاكر برقم قابل للمتابعة، اتصال وواتساب).
class SupportHubPage extends StatelessWidget {
  final HarajState st;
  const SupportHubPage(this.st, {super.key});

  Future<void> _open(BuildContext context, Uri uri) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) showAppSnack(context, 'تعذر فتح الرابط على هذا الجهاز', error: true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final phone = st.supportPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    final wa = st.supportWhatsapp.replaceAll(RegExp(r'[^0-9]'), '');
    Widget tile(IconData icon, Color color, String title, String sub, VoidCallback onTap) => Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(14)),
              child: Icon(icon, color: color),
            ),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(sub),
            trailing: const Icon(Icons.chevron_left_rounded),
            onTap: onTap,
          ),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('الدعم الفني')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(colors: [p.primaryDark, p.primary]),
              border: Border.all(color: p.gold.withValues(alpha: 0.7)),
            ),
            child: const Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: Colors.white,
                  child: Icon(Icons.support_agent_rounded, size: 36, color: Color(0xFF065F46)),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text('كيف نقدر نساعدك؟ اختر الطريقة المناسبة، وكل تذكرة لها رقم تتابعه حتى تُحل.',
                      style: TextStyle(color: Colors.white, height: 1.5, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (st.liveMode && st.canSyncWithServer)
            tile(Icons.forum_rounded, p.primary, 'محادثة مباشرة مع الدعم', 'مشاكل الشحن والدفع والإعلانات في حسابك',
                () => Navigator.push(context, stateRoute(st, () => SupportChatPage(st)))),
          tile(Icons.confirmation_number_rounded, p.gold, 'بلاغ أو تذكرة جديدة', 'برقم تذكرة تتابع به من أي جهاز',
              () => Navigator.push(context, stateRoute(st, () => GuestSupportPage(st)))),
          tile(Icons.manage_search_rounded, const Color(0xFF6366F1), 'متابعة تذكرة برقمها', 'اكتب رقم التذكرة ورقم التواصل',
              () => Navigator.push(context, stateRoute(st, () => GuestSupportPage(st)))),
          if (phone.isNotEmpty)
            tile(Icons.call_rounded, p.success, 'اتصال بالدعم', st.supportPhone,
                () => _open(context, Uri(scheme: 'tel', path: phone))),
          if (wa.isNotEmpty)
            tile(Icons.chat_rounded, const Color(0xFF25D366), 'واتساب الدعم', st.supportWhatsapp,
                () => _open(context, Uri.parse('https://wa.me/$wa'))),
          if (st.termsUrl.isNotEmpty)
            tile(Icons.description_outlined, p.muted, 'الشروط والأحكام', 'سياسة الاستخدام',
                () => _open(context, Uri.parse(st.termsUrl))),
        ],
      ),
    );
  }
}
