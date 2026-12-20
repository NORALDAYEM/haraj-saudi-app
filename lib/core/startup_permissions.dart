import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kAsked = 'startup_permissions_asked_v1';

/// يطلب أذونات الموقع (الخرائط)، المايك، الإشعارات، الكاميرا والصور والملفات
/// مرة واحدة بعد التثبيت، مع شرح سبب كل إذن (أندرويد لا يمنحها وقت التثبيت).
Future<void> requestStartupPermissions(BuildContext context) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_kAsked) == true) return;
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('لتعمل كل الميزات بشكل أفضل'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Why(Icons.location_on_rounded, 'الموقع والخرائط', 'لعرض الإعلانات القريبة والمسافة وتتبع الشحن'),
            _Why(Icons.mic_rounded, 'المايك', 'لإرسال الرسائل الصوتية في الدردشة'),
            _Why(Icons.photo_library_rounded, 'الصور والملفات والكاميرا', 'لرفع صور ومقاطع الإعلانات والتوثيق'),
            _Why(Icons.notifications_active_rounded, 'الإشعارات', 'لتصلك الرسائل والعروض وحالة طلباتك'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لاحقاً')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('السماح')),
        ],
      ),
    );
    await prefs.setBool(_kAsked, true);
    if (ok != true) return;
    await [
      Permission.locationWhenInUse,
      Permission.microphone,
      Permission.camera,
      Permission.photos,
      Permission.videos,
      Permission.storage,
      Permission.notification,
    ].request();
  } catch (_) {
    // الأذونات تُطلب لاحقاً عند استخدام كل ميزة إن تعذر طلبها الآن.
  }
}

class _Why extends StatelessWidget {
  final IconData icon;
  final String title;
  final String why;
  const _Why(this.icon, this.title, this.why);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(why, style: const TextStyle(fontSize: 12.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
