# حراج الإدارة (تطبيق منفصل)

تطبيق التحكم الكامل في «حراج السعودية»: المستخدمون، العملات، الطلبات، المدفوعات، الإعدادات، المظهر، المحتوى، الإشعارات، المسؤولون وصلاحياتهم، وسجل العمليات.

## أول تشغيل

في إعدادات السيرفر على Render (Environment) أضف:

| المتغير | الوصف |
|---|---|
| `ADMIN_USERNAME` | اسم المالك الأول، مثلاً `Admin` |
| `ADMIN_PASSWORD` | كلمة المرور الأولى (تُشفّر عند أول تشغيل ويمكن تغييرها من داخل التطبيق) |
| `SESSION_SECRET` | نص عشوائي طويل لتوقيع الجلسات |

بعد الدخول غيّر كلمة المرور من صفحة «حسابي». كلمة المرور لا تُحفظ في الكود أو في المستودع.

## البناء

```bash
cd admin_app
flutter create --org sa.haraj --project-name haraj_admin --platforms=android .
flutter build apk --release --dart-define=BACKEND_URL=https://your-backend.onrender.com
```

الـ CI يبني الملف تلقائياً باسم `haraj-admin.apk` ويرفقه مع كل إصدار.
