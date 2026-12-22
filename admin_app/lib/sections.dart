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

/// أيقونة ولون كل مجموعة في القائمة الجانبية (الترتيب هنا هو ترتيب الظهور).
const adminGroups = <String, (IconData, Color)>{
  'نظرة عامة': (Icons.insights_rounded, Color(0xFF10B981)),
  'المستخدمون والحسابات': (Icons.people_alt_rounded, Color(0xFF3B82F6)),
  'السوق والإعلانات': (Icons.storefront_rounded, Color(0xFFF59E0B)),
  'المشاوير والطلبات': (Icons.local_taxi_rounded, Color(0xFF8B5CF6)),
  'الدعم والمراقبة': (Icons.support_agent_rounded, Color(0xFF06B6D4)),
  'المال والمتاجر': (Icons.account_balance_wallet_rounded, Color(0xFF22C55E)),
  'التحكم بالتطبيق': (Icons.tune_rounded, Color(0xFFEC4899)),
  'المحتوى والتصميم': (Icons.palette_rounded, Color(0xFFF97316)),
  'الأمان والحساب': (Icons.lock_rounded, Color(0xFFEF4444)),
};

/// كل أقسام تطبيق الإدارة (تُستخدم أيضاً داخل تطبيق المستخدمين للمشرفين).
/// مرتبة حسب المجموعات، ولم تُحذف أي صلاحية.
final List<AdminSection> adminSections = [
  // ── نظرة عامة ──
  AdminSection('لوحة الإحصائيات', Icons.space_dashboard_rounded, 'dashboard.view', (s) => DashboardPage(session: s), 'نظرة عامة'),
  AdminSection('التثبيت والمتصلون', Icons.insights_rounded, 'stats.view', (s) => StatsPage(session: s), 'نظرة عامة'),
  // ── المستخدمون والحسابات ──
  AdminSection('المستخدمون', Icons.groups_rounded, 'users.view', (s) => UsersPage(session: s), 'المستخدمون والحسابات'),
  AdminSection('طلبات تغيير الأسماء', Icons.badge_rounded, 'users.names', (s) => NameRequestsPage(session: s), 'المستخدمون والحسابات'),
  AdminSection('توثيق الهوية', Icons.verified_user_rounded, 'kyc.review', (s) => KycReviewPage(session: s), 'المستخدمون والحسابات'),
  AdminSection('حسابات الأعمال والسائقون', Icons.business_center_rounded, 'partners.manage', (s) => PartnersPage(session: s), 'المستخدمون والحسابات'),
  AdminSection('الشارات والمستويات', Icons.military_tech_rounded, 'badges.manage', (s) => BadgesPage(session: s), 'المستخدمون والحسابات'),
  // ── السوق والإعلانات ──
  AdminSection('الإعلانات والمزادات', Icons.storefront_rounded, 'listings.manage', (s) => ListingsPage(session: s), 'السوق والإعلانات'),
  AdminSection('التعليقات', Icons.mode_comment_rounded, 'comments.moderate', (s) => CommentsPage(session: s), 'السوق والإعلانات'),
  AdminSection('الوظائف والسير الذاتية', Icons.work_rounded, 'jobs.manage', (s) => JobsAdminPage(session: s), 'السوق والإعلانات'),
  // ── المشاوير والطلبات ──
  AdminSection('الطلبات والشحن', Icons.local_shipping_rounded, 'requests.view', (s) => RequestsPage(session: s), 'المشاوير والطلبات'),
  AdminSection('المشاوير والعمولات', Icons.local_taxi_rounded, 'requests.manage', (s) => RidesPage(session: s), 'المشاوير والطلبات'),
  AdminSection('المواقع المباشرة', Icons.my_location_rounded, 'users.view', (s) => LiveLocationsPage(session: s), 'المشاوير والطلبات'),
  // ── الدعم والمراقبة ──
  AdminSection('الدعم الفني', Icons.support_agent_rounded, 'support.chat', (s) => SupportPage(session: s), 'الدعم والمراقبة'),
  AdminSection('البلاغات والشكاوى', Icons.flag_rounded, 'reports.manage', (s) => ReportsPage(session: s), 'الدعم والمراقبة'),
  AdminSection('مراقبة الدردشات', Icons.forum_rounded, 'chats.monitor', (s) => ChatMonitorPage(session: s), 'الدعم والمراقبة'),
  // ── المال والمتاجر ──
  AdminSection('المدفوعات والعملات', Icons.account_balance_wallet_rounded, 'payments.view', (s) => PaymentsPage(session: s), 'المال والمتاجر'),
  AdminSection('متجر زينة البروفايل', Icons.auto_awesome_rounded, 'store.manage', (s) => CosmeticsPage(session: s), 'المال والمتاجر'),
  AdminSection('الأرقام المميزة (ID)', Icons.tag_rounded, 'store.manage', (s) => IdsAdminPage(session: s), 'المال والمتاجر'),
  // ── التحكم بالتطبيق ──
  AdminSection('تشغيل وإيقاف الخصائص', Icons.toggle_on_rounded, 'settings.edit', (s) => FeaturesPage(session: s), 'التحكم بالتطبيق'),
  AdminSection('إعدادات التطبيق', Icons.tune_rounded, 'settings.edit', (s) => SettingsPage(session: s), 'التحكم بالتطبيق'),
  AdminSection('الخرائط والمواقع', Icons.map_rounded, 'maps.manage', (s) => MapsAdminPage(session: s), 'التحكم بالتطبيق'),
  AdminSection('الإشعارات', Icons.notifications_active_rounded, 'notifications.send', (s) => NotificationsPage(session: s), 'التحكم بالتطبيق'),
  AdminSection('الرسائل المنبثقة', Icons.chat_bubble_outline_rounded, 'messages.edit', (s) => PopupMessagesPage(session: s), 'التحكم بالتطبيق'),
  AdminSection('التثبيت والإصدارات', Icons.system_update_rounded, 'settings.edit', (s) => VersionsPage(session: s), 'التحكم بالتطبيق'),
  // ── المحتوى والتصميم ──
  AdminSection('استوديو التصميم', Icons.palette_rounded, 'appearance.edit', (s) => DesignStudioPage(session: s), 'المحتوى والتصميم'),
  AdminSection('المحتوى والأقسام', Icons.dashboard_customize_rounded, 'content.edit', (s) => ContentPage(session: s), 'المحتوى والتصميم'),
  AdminSection('النصوص وإظهار العناصر', Icons.text_fields_rounded, 'content.edit', (s) => UiTextsPage(session: s), 'المحتوى والتصميم'),
  AdminSection('المناطق والمدن والأحياء', Icons.location_city_rounded, 'geo.edit', (s) => GeoPage(session: s), 'المحتوى والتصميم'),
  // ── الأمان والحساب ──
  AdminSection('المسؤولون والصلاحيات', Icons.admin_panel_settings_rounded, 'admins.manage', (s) => AdminsPage(session: s), 'الأمان والحساب'),
  AdminSection('المفاتيح والربط', Icons.key_rounded, '#owner', (s) => KeysPage(session: s), 'الأمان والحساب'),
  AdminSection('سجل العمليات', Icons.history_rounded, 'audit.view', (s) => AuditPage(session: s), 'الأمان والحساب'),
  AdminSection('حسابي', Icons.account_circle_rounded, null, (s) => AccountPage(session: s), 'الأمان والحساب'),
];
