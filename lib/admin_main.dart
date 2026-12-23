import 'package:haraj_admin/main.dart' as admin;

import 'features/live_preview.dart';

/// تطبيق الإدارة (الجوال والمتصفح): يُبنى من جذر المستودع لتعرض معاينته واجهات تطبيق المستخدمين الحقيقية.
Future<void> main() {
  installLivePreview();
  return admin.main();
}
