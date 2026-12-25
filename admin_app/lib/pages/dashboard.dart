import 'package:flutter/material.dart';

import '../nav.dart';
import '../sections.dart' show adminTree;
import '../session.dart';
import '../ui.dart';

class DashboardPage extends StatelessWidget {
  final AdminSession session;
  const DashboardPage({super.key, required this.session});

  /// يفتح صفحة القسم فوق اللوحة. null إن لم يملك المشرف صلاحيتها، فتبقى البطاقة للعرض.
  VoidCallback? _open(BuildContext context, String id) {
    for (final root in adminTree) {
      for (final path in root.leaves(session)) {
        if (path.last.id != id) continue;
        final node = path.last;
        return () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => Theme(data: Theme.of(context), child: Scaffold(appBar: AppBar(title: Text(node.title)), body: NodeView(node: node, session: session)))),
            );
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Loader(
      session: session,
      cacheKey: () => '/api/admin/overview',
      load: () => session.api.get('/api/admin/overview'),
      builder: (context, d, reload) {
        final users = asMap(d['users']);
        final payments = d['payments'] is Map<String, dynamic> ? asMap(d['payments']) : null;
        final coins = asMap(d['coins']);
        final req = asMap(d['requests']);
        final sys = asMap(d['system']);
        final cfg = asMap(d['appConfig']);
        final audit = asMapList(d['recentAudit']);
        final market = asMap(d['market']);
        // تنبيهات تقنية للمشرفين فقط (لا تظهر للمستخدمين أبداً).
        final alerts = <(IconData, Color, String, String, String)>[
          if (sys['smsProvider'] == 'none')
            (Icons.sms_failed_rounded, AdminColors.danger, 'رسائل التحقق غير مفعّلة',
                'لا يستطيع المستخدمون الدخول برقم الجوال. أضف مفتاح textbee من «المفاتيح والربط».', 'keys'),
          if (sys['smsProvider'] == 'dev')
            (Icons.bug_report_rounded, AdminColors.gold, 'رسائل التحقق في وضع التجربة',
                'الرمز يظهر داخل التطبيق بدون SMS — غير آمن للمستخدمين الحقيقيين.', 'keys'),
          if (sys['storage'] == 'file')
            (Icons.storage_rounded, AdminColors.danger, 'التخزين مؤقت',
                'البيانات تُحفظ في ملف وقد تُمسح عند إعادة التشغيل. اربط قاعدة بيانات.', ''),
          if (sys['paypalConfigured'] != true)
            (Icons.payments_outlined, AdminColors.gold, 'الدفع عبر PayPal غير مضبوط',
                'شحن العملات معطّل للمستخدمين حتى تُضاف مفاتيح PayPal.', 'keys'),
          if ((req['shippingLate'] as num? ?? 0) > 0)
            (Icons.timer_off_rounded, AdminColors.danger, 'مندوبون متأخرون',
                '${fmtNum(req['shippingLate'])} طلب تجاوز وقته ولم يتابعه أحد.', 'requests'),
          if ((market['kycPending'] as num? ?? 0) > 0)
            (Icons.verified_user_outlined, AdminColors.info, 'طلبات توثيق بانتظارك',
                '${fmtNum(market['kycPending'])} طلب توثيق هوية بحاجة لمراجعة.', 'kyc'),
          for (final a in asMapList(d['alerts']))
            if (a['id'] == 'monSecurity' || a['id'] == 'monAbuse')
              (a['id'] == 'monSecurity' ? Icons.gpp_maybe_rounded : Icons.sentiment_very_dissatisfied_rounded, AdminColors.danger, a['id'] == 'monSecurity' ? 'محاولات مشبوهة' : 'مخالفات ألفاظ', '${a['text']}', '${a['id']}'),
        ];
        final width = MediaQuery.of(context).size.width;
        final cols = width > 1100 ? 6 : (width > 700 ? 4 : (width < 380 ? 2 : 3));

        Widget grid(List<Widget> tiles) => GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                mainAxisExtent: MediaQuery.textScalerOf(context).scale(82),
              ),
              children: tiles,
            );

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (cfg['maintenanceMode'] == true)
              Card(
                color: AdminColors.gold.withValues(alpha: 0.15),
                child: ListTile(
                  onTap: _open(context, 'features') ?? _open(context, 'controlCenter'),
                  leading: const Icon(Icons.construction_rounded, color: AdminColors.gold),
                  title: const Text('التطبيق في وضع الصيانة الآن'),
                  subtitle: const Text('المستخدمون لا يستطيعون التصفح حتى تُلغيه من الإعدادات.'),
                ),
              ),
            if (alerts.isNotEmpty) ...[
              const SectionHeader('تنبيهات المشرف'),
              for (final a in alerts)
                Card(
                  color: a.$2.withValues(alpha: 0.10),
                  child: ListTile(
                    onTap: _open(context, a.$5),
                    trailing: _open(context, a.$5) == null ? null : const Icon(Icons.chevron_right_rounded, color: AdminColors.muted),
                    leading: Icon(a.$1, color: a.$2),
                    title: Text(a.$3, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(a.$4),
                  ),
                ),
            ],
            const SectionHeader('السوق'),
            grid([
              StatTile(
                  label: 'إعلانات نشطة',
                  onTap: _open(context, 'listings'),
                  value: fmtNum(market['activeListings']),
                  hint: '+${fmtNum(market['newListings7d'])} خلال 7 أيام',
                  icon: Icons.storefront_rounded),
              StatTile(
                  label: 'مزادات جارية',
                  onTap: _open(context, 'listings'),
                  value: fmtNum(market['openAuctions']),
                  icon: Icons.gavel_rounded,
                  color: AdminColors.gold),
              StatTile(
                  label: 'محادثات',
                  onTap: _open(context, 'chats'),
                  value: fmtNum(market['chats']),
                  icon: Icons.forum_rounded,
                  color: AdminColors.info),
              StatTile(
                  label: 'إعلانات مخفية',
                  onTap: _open(context, 'listings'),
                  value: fmtNum(market['hiddenListings']),
                  icon: Icons.visibility_off_rounded,
                  color: AdminColors.danger),
            ]),
            const SectionHeader('المستخدمون'),
            grid([
              StatTile(
                  label: 'إجمالي المستخدمين',
                  onTap: _open(context, 'users'),
                  value: fmtNum(users['total']),
                  icon: Icons.groups_rounded),
              StatTile(
                  label: 'جدد آخر 7 أيام',
                  onTap: _open(context, 'users'),
                  value: fmtNum(users['newLast7Days']),
                  icon: Icons.person_add_alt_1_rounded,
                  color: AdminColors.info),
              StatTile(
                  label: 'محظورون',
                  onTap: _open(context, 'users'),
                  value: fmtNum(users['banned']),
                  icon: Icons.block_rounded,
                  color: AdminColors.danger),
            ]),
            if (payments != null) ...[
              const SectionHeader('المدفوعات'),
              grid([
                StatTile(
                    label: 'الإيرادات (ر.س)',
                  onTap: _open(context, 'payments'),
                    value: fmtNum(((payments['revenueUsd'] as num?) ?? 0) * ((d['sarPerUsd'] as num?) ?? 3.75)),
                    icon: Icons.payments_rounded,
                    color: AdminColors.gold),
                StatTile(
                    label: 'عمليات مكتملة',
                  onTap: _open(context, 'payments'),
                    value: fmtNum(payments['completed']),
                    icon: Icons.check_circle_rounded),
                StatTile(
                    label: 'عملات مُباعة',
                  onTap: _open(context, 'payments'),
                    value: fmtNum(payments['coinsSold']),
                    icon: Icons.monetization_on_rounded,
                    color: AdminColors.gold),
                StatTile(
                    label: 'مستردة أو ملغاة',
                  onTap: _open(context, 'payments'),
                    value: fmtNum(payments['refundedOrReversed']),
                    icon: Icons.undo_rounded,
                    color: AdminColors.danger),
              ]),
            ],
            const SectionHeader('الطلبات والعملات'),
            grid([
              StatTile(
                  label: 'طلبات شراء مفتوحة',
                  onTap: _open(context, 'requests'),
                  value: fmtNum(req['purchaseOpen']),
                  hint: 'من ${fmtNum(req['purchaseTotal'])}',
                  icon: Icons.shopping_bag_rounded,
                  color: AdminColors.info),
              StatTile(
                  label: 'طلبات شحن نشطة',
                  onTap: _open(context, 'requests'),
                  value: fmtNum(req['shippingOpen']),
                  hint: 'من ${fmtNum(req['shippingTotal'])}',
                  icon: Icons.local_shipping_rounded),
              StatTile(
                  label: 'عملات ممنوحة',
                  onTap: _open(context, 'payments'),
                  value: fmtNum(coins['adminGranted']),
                  icon: Icons.card_giftcard_rounded,
                  color: AdminColors.gold),
              StatTile(
                  label: 'عملات مخصومة',
                  onTap: _open(context, 'payments'),
                  value: fmtNum(coins['adminDeducted']),
                  icon: Icons.remove_circle_outline_rounded,
                  color: AdminColors.danger),
            ]),
            const SectionHeader('حالة النظام'),
            Card(
              child: Column(
                children: [
                  _sysRow('PayPal', sys['paypalConfigured'] == true
                      ? 'مفعّل (${sys['paypalMode']})'
                      : 'غير مضبوط', sys['paypalConfigured'] == true),
                  const Divider(),
                  _sysRow('مزود رسائل التحقق', switch (sys['smsProvider']) {
                    'twilio' => 'Twilio',
                    'infobip' => 'Infobip',
                    'textbee' => 'textbee',
                    'dev' => 'وضع تجريبي',
                    _ => 'غير مفعّل',
                  }, sys['smsProvider'] != 'none' && sys['smsProvider'] != 'dev'),
                  const Divider(),
                  _sysRow('قاعدة البيانات', sys['storage'] == 'postgres' ? 'PostgreSQL (دائمة)' : 'ملف مؤقت',
                      sys['storage'] == 'postgres'),
                  _sysRow('تخزين الصور والفيديو', sys['mediaStorage'] == 'cloud' ? 'سحابي (iDrive e2)' : 'داخل قاعدة البيانات',
                      sys['mediaStorage'] == 'cloud'),
                  const Divider(),
                  _sysRow('مدة التشغيل',
                      '${((sys['uptimeSec'] as num? ?? 0) / 3600).toStringAsFixed(1)} ساعة', true),
                  const Divider(),
                  _sysRow('حسابات المسؤولين', fmtNum(sys['admins']), true),
                ],
              ),
            ),
            if (audit.isNotEmpty) ...[
              const SectionHeader('آخر العمليات'),
              Card(
                child: Column(
                  children: audit
                      .map((e) => ListTile(
                            dense: true,
                            leading: const Icon(Icons.history_rounded),
                            title: Text(auditLabel(e['action']?.toString() ?? '')),
                            subtitle: Text('${e['by']} • ${fmtDate(e['at'])}'),
                          ))
                      .toList(),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _sysRow(String label, String value, bool ok) => ListTile(
        dense: true,
        leading: Icon(ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            color: ok ? AdminColors.primary : AdminColors.gold),
        title: Text(label),
        subtitle: Text(value, style: const TextStyle(color: AdminColors.muted)),
      );
}

String auditLabel(String action) => switch (action) {
      'admin.login' => 'تسجيل دخول مسؤول',
      'admin.password.change' => 'تغيير كلمة المرور',
      'admins.create' => 'إضافة مسؤول',
      'admins.update' => 'تعديل مسؤول',
      'admins.delete' => 'حذف مسؤول',
      'user.restrict' => 'تقييد مستخدم',
      'user.sections' => 'تغيير الأقسام الظاهرة لمستخدم',
      'user.unrestrict' => 'رفع قيود مستخدم',
      'user.ban' => 'حظر مستخدم',
      'user.unban' => 'فك حظر مستخدم',
      'coins.grant' => 'منح عملات',
      'coins.deduct' => 'خصم عملات',
      'coins.refund' => 'إعادة عملات',
      'database.source' => 'تغيير مصدر بيانات التطبيق',
      'database.sync' => 'مطابقة جداول القاعدة',
      'database.link.add' => 'إضافة ربط بين الجداول',
      'database.link.remove' => 'حذف ربط بين الجداول',
      'database.table.add' => 'إنشاء جدول خاص',
      'database.table.edit' => 'تعديل جدول خاص',
      'database.table.delete' => 'حذف جدول خاص',
      'database.row.add' => 'إضافة سجل في جدول خاص',
      'database.row.edit' => 'تعديل سجل في جدول خاص',
      'database.row.delete' => 'حذف سجل من جدول خاص',
      'database.report.add' => 'حفظ تقرير من الجداول',
      'database.report.delete' => 'حذف تقرير محفوظ',
      'admin.owner.env' => 'اعتماد بيانات المالك من Render',
      'user.create' => 'إضافة مستخدم',
      'database.optimize' => 'صيانة قاعدة البيانات',
      'database.mirror' => 'نسخ إلى القاعدة الثانية',
      'app-config.update' => 'تعديل إعدادات التطبيق',
      'country.update' => 'تعديل إعدادات دولة',
      'country.design' => 'تعديل تصميم دولة',
      'appearance.update' => 'تعديل المظهر',
      'content.update' => 'تعديل المحتوى',
      'notifications.send' => 'إرسال إشعار',
      'request.shipping.update' => 'تحديث طلب شحن',
      'request.purchase.update' => 'تحديث طلب شراء',
      'admin.profile.update' => 'تعديل ملف مسؤول',
      'reauth.failed' => 'محاولة تأكيد كلمة مرور خاطئة',
      'keys.update' => 'تعديل المفاتيح',
      'user.edit' => 'تعديل بيانات مستخدم',
      'user.phone' => 'تغيير رقم جوال مستخدم',
      'library.upload' => 'رفع ملف للمخازن',
      'library.update' => 'تعديل ملف في المخازن',
      'library.delete' => 'حذف ملف من المخازن',
      'storage.delete' => 'حذف ملف مرفوع',
      'popup.create' => 'إنشاء إشعار منبثق',
      'popup.update' => 'تعديل إشعار منبثق',
      'popup.delete' => 'حذف إشعار منبثق',
      'ambience.update' => 'تعديل الخلفيات الحية',
      'appPermissions.update' => 'تعديل أذونات الجهاز',
      'branding.update' => 'تعديل هوية التطبيق',
      'versions.build' => 'بدء بناء إصدار جديد',
      'versions.useLatest' => 'اعتماد آخر إصدار',
      'maps.update' => 'تعديل مزوّد الخرائط',
      'listing.update' => 'تعديل إعلان (إشراف)',
      'listing.delete' => 'حذف إعلان (إشراف)',
      'listing.auction.cancel' => 'إلغاء مزاد (إشراف)',
      'cv.hide' => 'إخفاء سيرة ذاتية',
      'integrations.update' => 'تعديل الربط',
      _ => action,
    };
