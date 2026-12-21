import 'package:flutter/material.dart';

import 'pages/admins.dart';
import 'pages/badges.dart';
import 'pages/commerce.dart';
import 'pages/control.dart';
import 'pages/dashboard.dart';
import 'pages/ids.dart';
import 'pages/market.dart';
import 'pages/notifications.dart';
import 'pages/ops.dart';
import 'pages/payments.dart';
import 'pages/requests.dart';
import 'pages/rides.dart';
import 'pages/settings.dart';
import 'pages/studio.dart';
import 'pages/users.dart';
import 'pages/versions.dart';
import 'session.dart';

/// قسم في تطبيق الإدارة: العنوان والأيقونة والصلاحية المطلوبة والصفحة والمجموعة.
class AdminSection {
  final String title;
  final IconData icon;
  final String? permission;
  final Widget Function(AdminSession s) page;
  final String group;
  const AdminSection(this.title, this.icon, this.permission, this.page, [this.group = '']);
}

/// كل أقسام تطبيق الإدارة (تُستخدم أيضاً داخل تطبيق المستخدمين للمشرفين).
final List<AdminSection> adminSections = [
  AdminSection('لوحة الإحصائيات', Icons.space_dashboard_rounded, 'dashboard.view',
      (s) => DashboardPage(session: s), 'نظرة عامة'),
  AdminSection('التثبيت والمتصلون', Icons.insights_rounded, 'stats.view', (s) => StatsPage(session: s), 'نظرة عامة'),
  AdminSection('الدعم الفني', Icons.support_agent_rounded, 'support.chat', (s) => SupportPage(session: s), 'الدعم والمراقبة'),
  AdminSection('المواقع المباشرة', Icons.my_location_rounded, 'users.view', (s) => LiveLocationsPage(session: s), 'الدعم والمراقبة'),
  AdminSection('مراقبة الدردشات', Icons.forum_rounded, 'chats.monitor', (s) => ChatMonitorPage(session: s), 'الدعم والمراقبة'),
  AdminSection('المستخدمون', Icons.groups_rounded, 'users.view', (s) => UsersPage(session: s), 'السوق والعمليات'),
  AdminSection('طلبات تغيير الأسماء', Icons.badge_rounded, 'users.names', (s) => NameRequestsPage(session: s), 'السوق والعمليات'),
  AdminSection('التعليقات', Icons.forum_rounded, 'comments.moderate', (s) => CommentsPage(session: s), 'الدعم والمراقبة'),
  AdminSection('الإعلانات والمزادات', Icons.storefront_rounded, 'listings.manage',
      (s) => ListingsPage(session: s), 'السوق والعمليات'),
  AdminSection('الوظائف', Icons.work_rounded, 'jobs.manage', (s) => JobsAdminPage(session: s), 'السوق والعمليات'),
  AdminSection('الطلبات والشحن', Icons.local_shipping_rounded, 'requests.view',
      (s) => RequestsPage(session: s), 'السوق والعمليات'),
  AdminSection('المشاوير والعمولات', Icons.local_taxi_rounded, 'requests.manage', (s) => RidesPage(session: s), 'السوق والعمليات'),
  AdminSection('الشارات والمستويات', Icons.military_tech_rounded, 'badges.manage', (s) => BadgesPage(session: s), 'السوق والعمليات'),
  AdminSection('الجهات والسائقون', Icons.business_center_rounded, 'partners.manage', (s) => PartnersPage(session: s), 'حسابات الأعمال'),
  AdminSection('متجر زينة البروفايل', Icons.storefront_rounded, 'store.manage', (s) => CosmeticsPage(session: s), 'السوق والعمليات'),
  AdminSection('الأرقام المميزة (ID)', Icons.tag_rounded, 'store.manage', (s) => IdsAdminPage(session: s), 'السوق والعمليات'),
  AdminSection('البلاغات والشكاوى', Icons.flag_rounded, 'reports.manage', (s) => ReportsPage(session: s), 'الدعم والمراقبة'),
  AdminSection('توثيق الهوية', Icons.verified_user_rounded, 'kyc.review',
      (s) => KycReviewPage(session: s), 'السوق والعمليات'),
  AdminSection('المدفوعات والعملات', Icons.account_balance_wallet_rounded, 'payments.view',
      (s) => PaymentsPage(session: s), 'السوق والعمليات'),
  AdminSection('تشغيل وإيقاف الخصائص', Icons.toggle_on_rounded, 'settings.edit', (s) => FeaturesPage(session: s), 'التحكم بالتطبيق'),
  AdminSection('الرسائل المنبثقة', Icons.chat_bubble_outline_rounded, 'messages.edit', (s) => PopupMessagesPage(session: s), 'التحكم بالتطبيق'),
  AdminSection('إعدادات التطبيق', Icons.tune_rounded, 'settings.edit', (s) => SettingsPage(session: s), 'التحكم بالتطبيق'),
  AdminSection('النصوص والأقسام', Icons.text_fields_rounded, 'content.edit', (s) => UiTextsPage(session: s), 'التحكم بالتطبيق'),
  AdminSection('استوديو التصميم', Icons.palette_rounded, 'appearance.edit',
      (s) => DesignStudioPage(session: s), 'التحكم بالتطبيق'),
  AdminSection('التثبيت والإصدارات', Icons.system_update_rounded, 'settings.edit', (s) => VersionsPage(session: s), 'التحكم بالتطبيق'),
  AdminSection('المناطق والمدن والأحياء', Icons.map_rounded, 'geo.edit', (s) => GeoPage(session: s), 'التحكم بالتطبيق'),
  AdminSection('المحتوى والأقسام', Icons.dashboard_customize_rounded, 'content.edit',
      (s) => ContentPage(session: s), 'التحكم بالتطبيق'),
  AdminSection('الإشعارات', Icons.notifications_active_rounded, 'notifications.send',
      (s) => NotificationsPage(session: s), 'التحكم بالتطبيق'),
  AdminSection('المسؤولون والصلاحيات', Icons.admin_panel_settings_rounded, 'admins.manage',
      (s) => AdminsPage(session: s), 'الأمان والحساب'),
  AdminSection('المفاتيح والربط', Icons.key_rounded, '#owner', (s) => KeysPage(session: s), 'الأمان والحساب'),
  AdminSection('سجل العمليات', Icons.history_rounded, 'audit.view', (s) => AuditPage(session: s), 'الأمان والحساب'),
  AdminSection('حسابي', Icons.account_circle_rounded, null, (s) => AccountPage(session: s), 'الأمان والحساب'),
];

