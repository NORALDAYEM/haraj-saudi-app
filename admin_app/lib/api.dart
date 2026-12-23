import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

/// خطأ بالعربية من سيرفر الإدارة.
class AdminApiException implements Exception {
  final String message;
  final int? status;
  final String? code;
  /// رد السيرفر الكامل (مثل المفتاح المرفوض أو الحد المستهلك).
  final Map<String, dynamic> data;
  const AdminApiException(this.message, {this.status, this.code, this.data = const {}});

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
  /// تأكيد كلمة المرور للعمليات الحساسة (صالح بضع دقائق).
  String? reauthToken;
  DateTime? reauthUntil;

  AdminApi({required this.baseUrl, this.token, this.timeout = const Duration(seconds: 40)});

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
    // الرفع يحتاج وقتاً أطول من الطلبات العادية.
    final wait = bytes != null && bytes.length > 512 * 1024 ? timeout * 4 : timeout;
    final tt = testTransport;
    final (status, text) = tt != null
        ? await tt(method, path, body)
        : await _exchange(method, uri, body: body, bytes: bytes, bytesType: bytesType, wait: wait, retry: method == 'GET');
    final data = await _decode(text);
    if (status < 200 || status >= 300) {
      final code = data['code']?.toString();
      throw AdminApiException(_message(status, code, data), status: status, code: code, data: data);
    }
    return data;
  }

  /// للاختبارات فقط: ردود جاهزة بدل الشبكة.
  static Future<(int, String)> Function(String method, String path, Map<String, dynamic>? body)? testTransport;

  /// طلب واحد بمهلة صارمة: أي طلب يتأخر يُلغى ويُحرَّر اتصاله فوراً،
  /// فلا تتراكم اتصالات معلقة توقف بقية الطلبات (سبب التوقف التام سابقاً).
  Future<(int, String)> _exchange(
    String method,
    Uri uri, {
    Map<String, dynamic>? body,
    List<int>? bytes,
    String? bytesType,
    required Duration wait,
    bool retry = false,
  }) async {
    final sw = Stopwatch()..start();
    Timer? guard;
    try {
      final opening = _client.openUrl(method, uri);
      final HttpClientRequest req;
      try {
        req = await opening.timeout(wait);
      } on TimeoutException {
        // اتصال وصل متأخراً بعد انتهاء المهلة: نلغيه حتى لا يبقى محجوزاً.
        unawaited(opening.then((r) => r.abort(), onError: (Object _) {}));
        rethrow;
      }
      guard = Timer(wait, () => req.abort(TimeoutException('request timeout')));
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      req.headers.set(HttpHeaders.acceptEncodingHeader, 'gzip');
      final t = token;
      if (t != null && t.isNotEmpty) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $t');
      }
      final ra = reauthToken;
      final until = reauthUntil;
      if (ra != null && until != null && DateTime.now().isBefore(until)) {
        req.headers.set('x-admin-reauth', ra);
      }
      if (bytes != null) {
        req.headers.contentType = ContentType.parse(bytesType ?? 'application/octet-stream');
        req.contentLength = bytes.length;
        req.add(bytes);
      } else if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(body)));
      }
      final res = await req.close();
      final text = await res.transform(utf8.decoder).join();
      return (res.statusCode, text);
    } on TimeoutException {
      throw const AdminApiException('السيرفر بطيء أو يستيقظ الآن (الخطة المجانية تنام عند عدم الاستخدام). أعد المحاولة بعد ثوانٍ.');
    } on HandshakeException {
      throw const AdminApiException('تعذر إنشاء اتصال آمن مع السيرفر.');
    } on IOException {
      // اتصال قديم أغلقه السيرفر: نعيد طلب القراءة مرة واحدة باتصال جديد.
      if (retry && sw.elapsed < const Duration(seconds: 5)) {
        guard?.cancel();
        return _exchange(method, uri, body: body, bytes: bytes, bytesType: bytesType, wait: wait);
      }
      throw const AdminApiException('لا يوجد اتصال بالإنترنت أو أن السيرفر متوقف. أعد المحاولة.');
    } finally {
      guard?.cancel();
    }
  }

  /// اتصال واحد يُعاد استخدامه: بدون مصافحة TLS جديدة لكل طلب (أسرع على الجوال).
  static final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..idleTimeout = const Duration(seconds: 15)
    ..autoUncompress = true;

  /// فك JSON الكبير في الخلفية حتى لا تتجمد الواجهة.
  static Future<Map<String, dynamic>> _decode(String text) async {
    if (text.trim().isEmpty) return const {};
    try {
      final decoded = text.length > 60000 ? await Isolate.run(() => jsonDecode(text)) : jsonDecode(text);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } on FormatException {
      return const {};
    }
  }

  /// يوقظ السيرفر المجاني مبكراً (أثناء كتابة كلمة المرور مثلاً). لا يرمي أخطاء. يعيد زمن الاستجابة.
  Future<int?> warmUp() async {
    if (baseUrl.isEmpty || testTransport != null) return null;
    final sw = Stopwatch()..start();
    try {
      final (status, _) = await _exchange('GET', Uri.parse('$baseUrl/health'), wait: const Duration(seconds: 60), retry: true);
      return status < 500 ? sw.elapsedMilliseconds : null;
    } catch (_) {
      return null;
    }
  }


  /// ترجمة رسائل التحقق الإنجليزية الشائعة من السيرفر.
  static const Map<String, String> _en = {
    'Invalid price.': 'السعر غير صحيح.',
    'Invalid duration.': 'المدة غير صحيحة.',
    'Name is required.': 'الاسم مطلوب.',
    'Invalid id.': 'المعرّف غير صحيح.',
    'Invalid type.': 'النوع غير صحيح.',
    'Invalid status.': 'الحالة غير صحيحة.',
    'Invalid number.': 'الرقم غير صحيح.',
    'Invalid role.': 'الدور غير صحيح.',
    'Invalid final cost.': 'التكلفة النهائية غير صحيحة.',
    'User not found.': 'المستخدم غير موجود.',
    'Title is required.': 'العنوان مطلوب.',
    'At least one #RRGGBB color.': 'اختر لوناً واحداً على الأقل.',
    'Invalid vehicle type.': 'نوع السيارة غير صحيح.',
    'Invalid amount.': 'المبلغ غير صحيح أو أكبر من المستحق.',
    'Invalid featuredDays.': 'مدة التمييز غير صحيحة.',
    'Keep at least one vehicle type active.': 'أبقِ نوع سيارة واحداً على الأقل مفعّلاً.',
  };

  static String _detail(Map<String, dynamic> data) {
    final e = data['error']?.toString() ?? '';
    // نص إنجليزي غير معروف لا يُعرض لصاحب التطبيق.
    return _en[e] ?? _arabic(data) ?? 'راجع الحقول ثم أعد المحاولة.';
  }

  /// رسالة السيرفر إن كانت بالعربية.
  static String? _arabic(Map<String, dynamic> data) {
    final e = data['error']?.toString() ?? '';
    return RegExp(r'[\u0600-\u06FF]').hasMatch(e) ? e : null;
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
      case 'ADMIN_ACCESS_EXPIRED':
        return 'انتهت المدة المحددة لصلاحيتك. تواصل مع المالك لتمديدها.';
      case 'ADMIN_DISABLED':
        return 'هذا الحساب الإداري معطّل.';
      case 'ADMIN_NOT_CONFIGURED':
        return 'لا يوجد حساب مسؤول بعد — أنشئ حساب المالك الآن.';
      case 'TOP_ADMIN_USE_ADMIN_APP':
        return 'حسابات الإدارة العليا تدخل من تطبيق الإدارة فقط.';
      case 'SETUP_DONE':
        return 'تم إنشاء حساب المالك مسبقاً. سجّل الدخول.';
      case 'FORBIDDEN':
        return _arabic(data) ?? 'ليست لديك صلاحية لهذه العملية.';
      case 'INVALID_CONTROL':
        return _arabic(data) ?? 'قيمة غير صحيحة في الخيار (${data['key'] ?? ''}).';
      case 'CONTROL_CONFLICT':
        return 'عدّل مسؤول آخر الإعدادات قبلك. حُدّثت القيم وبقيت تغييراتك كما هي، راجعها ثم احفظ.';
      case 'SCHEDULE_CONFLICT':
        return _arabic(data) ?? 'لأحد هذه الخيارات تغيير مجدول آخر في الفترة نفسها. ألغه أو اختر وقتاً آخر.';
      case 'PASSWORD_REQUIRED':
        return _arabic(data) ?? 'أدخل كلمة المرور الحالية لإكمال العملية.';
      case 'REAUTH_REQUIRED':
        return 'هذه العملية تحتاج تأكيد كلمة مرورك.';
      case 'ROLE_IN_USE':
        return _arabic(data) ?? 'لا يمكن حذف دور يحمله مسؤولون أو مشرفون. انقلهم لدور آخر أولاً.';
      case 'GRANT_LIMIT':
        return _arabic(data) ?? 'تجاوزت حد العملات المسموح لك: الحد ${data['limit'] ?? '-'}، والمستخدم منه ${data['used'] ?? 0}.';
      case 'UNAUTHORIZED':
        return 'انتهت الجلسة، سجّل الدخول مرة أخرى.';
      case 'WEAK_PASSWORD':
        return 'كلمة المرور قصيرة جداً (6 خانات على الأقل).';
      case 'LAST_OWNER':
        return 'يجب أن يبقى مالك واحد على الأقل.';
      case 'CONFLICT':
        return _arabic(data) ?? 'العملية غير ممكنة الآن. حدّث الصفحة ثم أعد المحاولة.';
      case 'NOT_FOUND':
        return _arabic(data) ?? 'العنصر غير موجود.';
      case 'RATE_LIMITED':
        return 'طلبات كثيرة، انتظر قليلاً.';
      case 'INVALID_CONFIG':
      case 'INVALID_INPUT':
        return 'بيانات غير صحيحة: ${_detail(data)}';
      case 'MEDIA_REQUIRED':
        return 'ارفع الصورة أو الملف أولاً ثم احفظ.';
      case 'ID_TAKEN':
        return 'هذا الرقم مستخدم لحساب آخر.';
      case 'ID_NOT_FOR_SALE':
        return 'هذا الرقم غير متاح.';
      case 'ALREADY_OWNED':
        return 'يملكه المستخدم بالفعل.';
      case 'INSUFFICIENT_COINS':
        return 'رصيد العملات لا يكفي.';
      case 'PRICE_RANGE':
        return 'السعر خارج الحد المسموح.';
      case 'SESSION_EXPIRED':
        return 'انتهت الجلسة، سجّل الدخول مرة أخرى.';
    }
    // رسالة السيرفر بالعربية تظهر كما هي.
    final err = _arabic(data);
    if (err != null) return err;
    if (status == 401) return 'انتهت الجلسة، سجّل الدخول مرة أخرى.';
    if (status == 403) return 'ليست لديك صلاحية لهذه العملية.';
    // Render المجاني ينام ثم يستيقظ خلال ثوانٍ.
    if (status == 502 || status == 503 || status == 504) return 'السيرفر يستيقظ أو مشغول الآن، أعد المحاولة بعد ثوانٍ.';
    if (status >= 500) return 'خطأ في السيرفر، حاول لاحقاً.';
    return 'تعذر إتمام العملية (رمز $status).';
  }
}
