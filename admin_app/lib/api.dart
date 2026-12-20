import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// خطأ بالعربية من سيرفر الإدارة.
class AdminApiException implements Exception {
  final String message;
  final int? status;
  final String? code;
  const AdminApiException(this.message, {this.status, this.code});

  bool get isSessionExpired => status == 401 && code != 'BAD_CREDENTIALS';

  @override
  String toString() => message;
}

String adminError(Object e) =>
    e is AdminApiException ? e.message : 'حدث خطأ غير متوقع، حاول مرة أخرى.';

class AdminApi {
  String baseUrl;
  String? token;
  final Duration timeout;

  AdminApi({required this.baseUrl, this.token, this.timeout = const Duration(seconds: 25)});

  static String normalizeBaseUrl(String input) {
    final raw = input.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(raw);
    if (raw.isEmpty ||
        uri == null ||
        !(uri.scheme == 'https' || uri.scheme == 'http') ||
        uri.host.isEmpty) {
      throw const AdminApiException(
          'رابط السيرفر غير صالح. مثال: https://your-service.onrender.com');
    }
    return raw;
  }

  Future<Map<String, dynamic>> get(String path) => _send('GET', path);
  Future<Map<String, dynamic>> post(String path, [Map<String, dynamic>? body]) =>
      _send('POST', path, body: body ?? const {});
  Future<Map<String, dynamic>> put(String path, Map<String, dynamic> body) =>
      _send('PUT', path, body: body);
  Future<Map<String, dynamic>> patch(String path, Map<String, dynamic> body) =>
      _send('PATCH', path, body: body);
  Future<Map<String, dynamic>> delete(String path) => _send('DELETE', path);

  /// رفع بايتات (صورة) مثل الشعار وخلفية الدخول.
  Future<Map<String, dynamic>> postBytes(String path, List<int> bytes, String contentType) =>
      _send('POST', path, bytes: bytes, bytesType: contentType);

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    List<int>? bytes,
    String? bytesType,
  }) async {
    if (baseUrl.isEmpty) {
      throw const AdminApiException('اضبط رابط السيرفر أولاً.');
    }
    final uri = Uri.tryParse('$baseUrl$path');
    if (uri == null || uri.host.isEmpty) {
      throw const AdminApiException('رابط السيرفر غير صالح.');
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await client.openUrl(method, uri).timeout(timeout);
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final t = token;
      if (t != null && t.isNotEmpty) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $t');
      }
      if (bytes != null) {
        req.headers.contentType = ContentType.parse(bytesType ?? 'application/octet-stream');
        req.contentLength = bytes.length;
        req.add(bytes);
      } else if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(body)));
      }
      final res = await req.close().timeout(timeout);
      final text = await res.transform(utf8.decoder).join().timeout(timeout);
      Map<String, dynamic> data = const {};
      if (text.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(text);
          if (decoded is Map<String, dynamic>) data = decoded;
        } on FormatException {
          data = const {};
        }
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        final code = data['code']?.toString();
        throw AdminApiException(
          _message(res.statusCode, code, data),
          status: res.statusCode,
          code: code,
        );
      }
      return data;
    } on AdminApiException {
      rethrow;
    } on TimeoutException {
      throw const AdminApiException('انتهت مهلة الاتصال بالسيرفر.');
    } on SocketException {
      throw const AdminApiException('لا يوجد اتصال بالإنترنت أو أن السيرفر متوقف.');
    } on HandshakeException {
      throw const AdminApiException('تعذر إنشاء اتصال آمن مع السيرفر.');
    } on HttpException {
      throw const AdminApiException('انقطع الاتصال بالسيرفر.');
    } finally {
      client.close(force: true);
    }
  }

  static String _message(int status, String? code, Map<String, dynamic> data) {
    switch (code) {
      case 'BAD_CREDENTIALS':
        return 'اسم المستخدم أو كلمة المرور غير صحيحة.';
      case 'ADMIN_LOCKED':
        {
          final wait = (data['retryAfterSec'] as num?)?.toInt();
          return wait == null
              ? 'تم قفل الحساب مؤقتاً بسبب محاولات كثيرة.'
              : 'تم قفل الحساب مؤقتاً. حاول بعد ${(wait / 60).ceil()} دقيقة.';
        }
      case 'ADMIN_DISABLED':
        return 'هذا الحساب الإداري معطّل.';
      case 'ADMIN_NOT_CONFIGURED':
        return 'لا يوجد حساب مسؤول بعد — أنشئ حساب المالك الآن.';
      case 'TOP_ADMIN_USE_ADMIN_APP':
        return 'حسابات الإدارة العليا تدخل من تطبيق الإدارة فقط.';
      case 'SETUP_DONE':
        return 'تم إنشاء حساب المالك مسبقاً. سجّل الدخول.';
      case 'FORBIDDEN':
        return 'ليست لديك صلاحية لهذه العملية.';
      case 'UNAUTHORIZED':
        return 'انتهت الجلسة، سجّل الدخول مرة أخرى.';
      case 'WEAK_PASSWORD':
        return 'كلمة المرور قصيرة جداً (6 خانات على الأقل).';
      case 'LAST_OWNER':
        return 'يجب أن يبقى مالك واحد على الأقل.';
      case 'CONFLICT':
        return 'العملية غير ممكنة: ${data['error'] ?? 'تعارض في البيانات'}';
      case 'NOT_FOUND':
        return 'العنصر غير موجود.';
      case 'RATE_LIMITED':
        return 'طلبات كثيرة، انتظر قليلاً.';
      case 'INVALID_CONFIG':
      case 'INVALID_INPUT':
        return 'بيانات غير صحيحة: ${data['error'] ?? ''}';
    }
    if (status == 401) return 'انتهت الجلسة، سجّل الدخول مرة أخرى.';
    if (status == 403) return 'ليست لديك صلاحية لهذه العملية.';
    if (status >= 500) return 'خطأ في السيرفر، حاول لاحقاً.';
    return 'تعذر إتمام العملية (رمز $status).';
  }
}
