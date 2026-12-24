import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/api.dart';
import 'package:haraj_admin/nav.dart';
import 'package:haraj_admin/session.dart';
import 'package:haraj_admin/ui.dart';

void main() {
  test('server url is validated and normalized', () {
    expect(AdminApi.normalizeBaseUrl('https://x.onrender.com///'), 'https://x.onrender.com');
    expect(() => AdminApi.normalizeBaseUrl('not a url'), throwsA(isA<AdminApiException>()));
    expect(() => AdminApi.normalizeBaseUrl(''), throwsA(isA<AdminApiException>()));
  });

  test('permissions: owner can do everything, others only what they have', () {
    final session = AdminSession();
    expect(session.can('users.view'), isFalse);
    session.profile = const AdminProfile(
        username: 'sara', role: 'support', roleLabel: 'دعم فني', permissions: ['requests.view']);
    expect(session.can('requests.view'), isTrue);
    expect(session.can('admins.manage'), isFalse);
    session.profile = const AdminProfile(
        username: 'Admin', role: 'owner', roleLabel: 'المالك', permissions: []);
    expect(session.can('admins.manage'), isTrue);
    expect(kPermissionLabels.length, 158);
    // الصلاحيات الحساسة جزء من القائمة.
    expect(kSensitivePermissions.every(kPermissionLabels.containsKey), isTrue);
    // كل صلاحية في مجموعة واحدة.
    final grouped = kPermissionGroups.values.expand((e) => e).toList();
    expect(grouped.toSet(), kPermissionLabels.keys.toSet());
    expect(grouped.length, kPermissionLabels.length);
  });

  test('profile json round trip', () {
    final p = AdminProfile.fromJson({
      'username': 'Admin',
      'role': 'owner',
      'roleLabel': 'المالك',
      'permissions': ['a', 'b'],
    });
    expect(AdminProfile.fromJson(p.toJson()).permissions, ['a', 'b']);
    expect(p.isOwner, isTrue);
  });

  test('number and date formatting', () {
    expect(fmtNum(1234567), '1,234,567');
    expect(fmtNum(12.5), '12.50');
    expect(fmtNum(-1500), '-1,500');
    expect(fmtNum(null), '—');
    expect(fmtDate('bad'), '—');
  });

  test('session expired errors are detected', () {
    expect(const AdminApiException('x', status: 401, code: 'UNAUTHORIZED').isSessionExpired, isTrue);
    expect(const AdminApiException('x', status: 401, code: 'BAD_CREDENTIALS').isSessionExpired, isFalse);
    expect(adminError(Exception('boom')), contains('خطأ'));
  });

  test('anyOf: one matching permission opens the node', () {
    const node = AdminNode('x', 'س', Icons.abc, anyOf: ['pricing.edit', 'settings.edit']);
    final s = AdminSession()..profile = const AdminProfile(username: 'u', role: 'custom', roleLabel: '', permissions: ['settings.edit']);
    expect(node.visibleFor(s), isTrue);
    expect(node.permissions.first, 'pricing.edit');
    s.profile = const AdminProfile(username: 'u', role: 'custom', roleLabel: '', permissions: ['users.view']);
    expect(node.visibleFor(s), isFalse);
  });

  test('server connection page: admin app only, hidden in the staff portal', () {
    const node = AdminNode('server', 'الاتصال بالسيرفر', Icons.dns_rounded, permission: '#app');
    const owner = AdminProfile(username: 'Admin', role: 'owner', roleLabel: 'المالك', permissions: []);
    final app = AdminSession(defaultBaseUrl: 'https://example.com')..profile = owner;
    final staff = AdminSession(staffPortal: true)..profile = owner;
    expect(node.visibleFor(app), isTrue);
    expect(node.visibleFor(staff), isFalse);
    expect(app.defaultBaseUrl, 'https://example.com');
  });
}
