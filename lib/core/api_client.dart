import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'health_log.dart';
import 'location_service.dart';
import 'orders.dart';

/// خطأ موحّد لطبقة الاتصال برسالة عربية جاهزة للعرض للمستخدم.
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final String? code;
  final Map<String, dynamic> data;

  const ApiException(
    this.message, {
    this.statusCode,
    this.code,
    this.data = const {},
  });

  bool get isNetworkError =>
      code == ApiErrorCodes.offline || code == ApiErrorCodes.timeout;

  @override
  String toString() => message;
}

class ApiErrorCodes {
  ApiErrorCodes._();
  static const noBackend = 'NO_BACKEND';
  static const invalidUrl = 'INVALID_URL';
  static const offline = 'OFFLINE';
  static const timeout = 'TIMEOUT';
  static const ssl = 'SSL_ERROR';
  static const badResponse = 'BAD_RESPONSE';
  static const unauthorized = 'UNAUTHORIZED';
  static const alreadyCaptured = 'ALREADY_CAPTURED';
  static const orderNotFound = 'ORDER_NOT_FOUND';
  static const paymentDeclined = 'PAYMENT_DECLINED';
  static const orderNotApproved = 'ORDER_NOT_APPROVED';
  static const paypalNotConfigured = 'PAYPAL_NOT_CONFIGURED';
  static const invalidPackage = 'INVALID_PACKAGE';
  static const invalidPhone = 'INVALID_PHONE';
  static const smsNotConfigured = 'SMS_NOT_CONFIGURED';
  static const smsSendFailed = 'SMS_SEND_FAILED';
  static const otpCooldown = 'OTP_COOLDOWN';
  static const accountExists = 'ACCOUNT_EXISTS';
  static const accountNotFound = 'ACCOUNT_NOT_FOUND';
  static const otpTooManySends = 'OTP_TOO_MANY_SENDS';
  static const otpInvalid = 'OTP_INVALID';
  static const otpExpired = 'OTP_EXPIRED';
  static const otpTooManyAttempts = 'OTP_TOO_MANY_ATTEMPTS';
  static const rateLimited = 'RATE_LIMITED';
  static const sessionExpired = 'SESSION_EXPIRED';
  static const userBanned = 'USER_BANNED';
  static const countryBlocked = 'COUNTRY_BLOCKED';
  static const maintenance = 'MAINTENANCE';
  static const insufficientCoins = 'INSUFFICIENT_COINS';
  static const bidTooLow = 'BID_TOO_LOW';
  static const auctionClosed = 'AUCTION_CLOSED';
  static const alreadyLeading = 'ALREADY_LEADING';
  static const kycRequired = 'KYC_REQUIRED';
  static const locationRequired = 'LOCATION_REQUIRED';
  static const featureDisabled = 'FEATURE_DISABLED';
  static const listingLimit = 'LISTING_LIMIT';
  static const notFound = 'NOT_FOUND';
  static const forbidden = 'FORBIDDEN';
  static const unsupportedImage = 'UNSUPPORTED_IMAGE';
  static const limit = 'LIMIT';
}

/// يحوّل أي خطأ إلى رسالة عربية مفهومة بدلاً من "Exception: ...".
String friendlyError(Object error) {
  if (error is ApiException) return error.message;
  // رسائل التحقق والموقع مكتوبة بالعربية للمستخدم مباشرة.
  if (error is AppValidationException) return error.message;
  if (error is LocationException) return error.message;
  if (error is TimeoutException) {
    return 'انتهت مهلة العملية. حاول مرة أخرى.';
  }
  if (error is SocketException) {
    return 'لا يوجد اتصال بالإنترنت حالياً.';
  }
  return 'حدث خطأ غير متوقع، حاول مرة أخرى.';
}

/// عميل HTTP صغير فوق dart:io مع مهلة اتصال، ومفاتيح حماية،
/// وتحويل كل أنواع الأخطاء إلى [ApiException].
class ApiClient {
  final String baseUrl;
  final String appKey;

  /// رمز جلسة المستخدم بعد توثيق رقمه (يُرسل كـ Bearer).
  final String userToken;
  final Duration timeout;

  /// الدولة التي يتصفحها من يرى أكثر من دولة (`ALL` أو رمزها). الخادم يتحقق أنها مسموحة له.
  final String viewCountry;

  /// يُستدعى عند رد الخادم «وضع الصيانة» على أي طلب، ومعه رسالة الإدارة إن وُجدت.
  final void Function(String message)? onMaintenance;

  const ApiClient({
    required this.baseUrl,
    this.appKey = '',
    this.userToken = '',
    this.viewCountry = '',
    this.timeout = const Duration(seconds: 20),
    this.onMaintenance,
  });

  /// يتحقق من صحة رابط السيرفر ويعيده بصيغة موحدة (بدون / في النهاية).
  static String normalizeBaseUrl(String input) {
    final raw = input.trim().replaceAll(RegExp(r'/+$'), '');
    if (raw.isEmpty) return '';
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        !(uri.scheme == 'https' || uri.scheme == 'http') ||
        uri.host.isEmpty) {
      throw const ApiException(
        'رابط السيرفر غير صالح. مثال صحيح: https://your-service.onrender.com',
        code: ApiErrorCodes.invalidUrl,
      );
    }
    return raw;
  }

  Future<Map<String, dynamic>> get(String path) async {
    final sw = Stopwatch()..start();
    try {
      return await _send('GET', path);
    } on ApiException catch (e) {
      // اتصال قديم أغلقه السيرفر: إعادة القراءة مرة واحدة باتصال جديد.
      if (e.code == ApiErrorCodes.offline && sw.elapsed < const Duration(seconds: 5)) return _send('GET', path);
      rethrow;
    }
  }

  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body) =>
      _send('POST', path, body: body);

  Future<Map<String, dynamic>> patch(String path, Map<String, dynamic> body) =>
      _send('PATCH', path, body: body);

  Future<Map<String, dynamic>> put(String path, Map<String, dynamic> body) =>
      _send('PUT', path, body: body);

  Future<Map<String, dynamic>> delete(String path) => _send('DELETE', path);

  /// رفع ملف ثنائي (صورة) كما هو.
  Future<Map<String, dynamic>> postBytes(String path, List<int> bytes, String contentType) =>
      _send('POST', path, bytes: bytes, contentType: contentType);

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    List<int>? bytes,
    String? contentType,
  }) async {
    if (baseUrl.isEmpty) {
      throw const ApiException(
        'الخدمة غير متاحة حالياً. حاول لاحقاً.',
        code: ApiErrorCodes.noBackend,
      );
    }
    final uri = Uri.tryParse('$baseUrl$path');
    if (uri == null || uri.host.isEmpty) {
      throw const ApiException(
        'الخدمة غير متاحة حالياً. حاول لاحقاً.',
        code: ApiErrorCodes.invalidUrl,
      );
    }

    Timer? guard;
    final took = Stopwatch()..start();
    try {
      // مهلة صارمة: الطلب المتأخر يُلغى ويُحرَّر اتصاله (لا تتراكم اتصالات معلقة).
      final opening = _client.openUrl(method, uri);
      final HttpClientRequest req;
      try {
        req = await opening.timeout(timeout);
      } on TimeoutException {
        unawaited(opening.then((r) => r.abort(), onError: (Object _) {}));
        rethrow;
      }
      guard = Timer(timeout, () => req.abort(TimeoutException('request timeout')));
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      req.headers.set(HttpHeaders.acceptEncodingHeader, 'gzip');
      if (appKey.isNotEmpty) req.headers.set('x-app-key', appKey);
      if (viewCountry.isNotEmpty) req.headers.set('x-view-country', viewCountry);
      if (userToken.isNotEmpty) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $userToken');
      }
      if (bytes != null) {
        req.headers.contentType = ContentType.parse(contentType ?? 'application/octet-stream');
        req.contentLength = bytes.length;
        req.add(bytes);
      } else if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(body)));
      }
      final res = await req.close();
      final text = await res.transform(utf8.decoder).join();
      final ok = res.statusCode >= 200 && res.statusCode < 300;

      Map<String, dynamic> data = const {};
      if (text.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(text);
          data = decoded is Map<String, dynamic>
              ? decoded
              : <String, dynamic>{'data': decoded};
        } on FormatException {
          if (ok) {
            throw ApiException(
              'حدث خطأ غير متوقع. حاول مرة أخرى.',
              statusCode: res.statusCode,
              code: ApiErrorCodes.badResponse,
            );
          }
        }
      }

      if (!ok) {
        final code = data['code']?.toString();
        if (code == ApiErrorCodes.maintenance) onMaintenance?.call(data['error']?.toString() ?? '');
        throw ApiException(
          _messageFor(res.statusCode, code, data),
          statusCode: res.statusCode,
          code: code,
          data: data,
        );
      }
      // رفع الملفات يتبع حجمها، فلا يدخل في قياس سرعة الخادم.
      if (bytes == null) HealthLog.apiTook(took.elapsed);
      return data;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
        'الاتصال بطيء. تحقق من الإنترنت وحاول مجدداً.',
        code: ApiErrorCodes.timeout,
      );
    } on HandshakeException {
      throw const ApiException(
        'تعذر إنشاء اتصال آمن. تحقق من الشبكة وحاول مجدداً.',
        code: ApiErrorCodes.ssl,
      );
    } on SocketException {
      throw const ApiException(
        'لا يوجد اتصال بالإنترنت. تحقق من الشبكة وحاول مجدداً.',
        code: ApiErrorCodes.offline,
      );
    } on HttpException {
      throw const ApiException(
        'انقطع الاتصال. حاول مرة أخرى.',
        code: ApiErrorCodes.offline,
      );
    } finally {
      guard?.cancel();
    }
  }

  /// اتصال واحد يُعاد استخدامه: بدون مصافحة TLS جديدة لكل طلب (أسرع على شبكات الجوال).
  static final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 12)
    ..idleTimeout = const Duration(seconds: 15)
    ..autoUncompress = true;

  static String _messageFor(
      int status, String? code, Map<String, dynamic> data) {
    // رسالة الخادم العربية أدق من العامة حين تذكر الإجراء الموقوف.
    final raw = data['error']?.toString() ?? '';
    final arabicNote = RegExp(r'[\u0600-\u06FF]').hasMatch(raw) ? raw : null;
    switch (code) {
      case 'PHONE_IN_USE':
        return 'هذا الرقم مستخدم في حساب آخر.';
      case 'SAME_PHONE':
        return 'هذا هو رقمك الحالي نفسه.';
      case ApiErrorCodes.accountExists:
        return 'هذا الرقم مسجل لدينا مسبقاً. سجّل الدخول برقمك وكلمة المرور.';
      case ApiErrorCodes.accountNotFound:
        return 'لا يوجد حساب بهذا الرقم. أنشئ حساباً جديداً.';
      case ApiErrorCodes.invalidPhone:
        return 'رقم الجوال غير صحيح لهذه الدولة أو لا يستقبل رسائل SMS.';
      case ApiErrorCodes.smsNotConfigured:
        return 'تعذر إرسال رمز التحقق حالياً. حاول بعد قليل.';
      case ApiErrorCodes.smsSendFailed:
        return 'تعذر إرسال رسالة التحقق. حاول بعد قليل.';
      case ApiErrorCodes.otpCooldown:
        {
          final wait = (data['retryAfterSec'] as num?)?.toInt();
          return wait == null
              ? 'انتظر قليلاً قبل طلب رمز جديد.'
              : 'انتظر $wait ثانية قبل طلب رمز جديد.';
        }
      case ApiErrorCodes.otpTooManySends:
        return 'طلبت رموزاً كثيرة لهذا الرقم. حاول بعد ساعة.';
      case ApiErrorCodes.otpInvalid:
        {
          final left = (data['attemptsLeft'] as num?)?.toInt();
          return left == null
              ? 'رمز التحقق غير صحيح.'
              : 'رمز التحقق غير صحيح. المحاولات المتبقية: $left';
        }
      case ApiErrorCodes.otpExpired:
        return 'انتهت صلاحية الرمز. اطلب رمزاً جديداً.';
      case ApiErrorCodes.otpTooManyAttempts:
        return 'محاولات خاطئة كثيرة. اطلب رمزاً جديداً لاحقاً.';
      case ApiErrorCodes.rateLimited:
        return 'طلبات كثيرة خلال وقت قصير. انتظر قليلاً ثم حاول.';
      case ApiErrorCodes.orderNotApproved:
        return 'لم تكتمل الموافقة على الدفع في PayPal بعد. أكمل الدفع ثم أعد المحاولة.';
      case ApiErrorCodes.alreadyCaptured:
        return 'تم تأكيد هذا الطلب مسبقاً ولا يمكن احتسابه مرتين.';
      case ApiErrorCodes.paypalNotConfigured:
        return 'الدفع غير متاح حالياً. حاول لاحقاً.';
      case ApiErrorCodes.invalidPackage:
        return 'هذه الباقة لم تعد متوفرة. حدّث الصفحة وحاول مجدداً.';
      case ApiErrorCodes.sessionExpired:
        return 'انتهت جلستك. سجّل الدخول برقم جوالك مرة أخرى.';
      case ApiErrorCodes.userBanned:
        return 'تم إيقاف حسابك من الإدارة. تواصل مع الدعم.';
      case ApiErrorCodes.maintenance:
        {
          final note = data['error']?.toString() ?? '';
          return RegExp(r'[\u0600-\u06FF]').hasMatch(note) ? note : 'التطبيق في وضع الصيانة حالياً.';
        }
      case ApiErrorCodes.insufficientCoins:
        {
          final need = (data['needed'] as num?)?.toInt();
          final have = (data['balance'] as num?)?.toInt();
          return need == null
              ? 'رصيد العملات لا يكفي. اشحن رصيدك ثم حاول.'
              : 'تحتاج $need عملة ورصيدك ${have ?? 0}. اشحن رصيدك ثم حاول.';
        }
      case ApiErrorCodes.bidTooLow:
        {
          final min = (data['minimum'] as num?)?.toInt();
          return min == null ? 'المزايدة أقل من الحد الأدنى.' : 'أقل مزايدة مسموحة الآن $min ريال.';
        }
      case ApiErrorCodes.auctionClosed:
        return 'انتهى هذا المزاد.';
      case ApiErrorCodes.alreadyLeading:
        return 'أنت صاحب أعلى مزايدة حالياً.';
      case ApiErrorCodes.kycRequired:
        return arabicNote ?? 'المزايدة تتطلب توثيق الهوية أولاً.';
      case ApiErrorCodes.locationRequired:
        return 'حدد موقع الإعلان أولاً.';
      case ApiErrorCodes.featureDisabled:
        return arabicNote ?? 'هذه الخدمة متوقفة مؤقتاً من الإدارة.';
      case ApiErrorCodes.listingLimit:
        return 'وصلت للحد الأقصى من الإعلانات النشطة.';
      case ApiErrorCodes.notFound:
        return 'العنصر غير موجود أو تم حذفه.';
      case ApiErrorCodes.forbidden:
        return 'غير مسموح لك بهذه العملية.';
      case ApiErrorCodes.unsupportedImage:
        return 'نوع الصورة غير مدعوم. استخدم JPG أو PNG.';
      case 'COMMENTS_CLOSED':
        return 'أغلق صاحب الإعلان التعليقات.';
      case 'VERIFIED_ONLY':
        return 'التعليق متاح للحسابات الموثقة فقط.';
      case 'FOLLOWERS_ONLY':
        return 'التعليق متاح لمتابعي صاحب الإعلان فقط.';
      case 'LOGIN_REQUIRED':
        return 'سجّل الدخول أولاً.';
      case 'ALREADY_REPORTED':
        return 'أبلغت عن هذا من قبل، وبلاغك قيد المراجعة.';
      case 'INVALID_BUY_NOW':
        return 'سعر الإغلاق الفوري يجب أن يكون أعلى من سعر البداية.';
      case 'ALREADY_OWNED':
        return 'تملك هذه القطعة بالفعل.';
      case 'NOT_OWNED':
        return 'اشترِ القطعة أولاً من المتجر.';
      case 'MEDIA_REQUIRED':
        return 'ارفع الملف أولاً ثم أعد المحاولة.';
      case 'BAD_CREDENTIALS':
        {
          final left = (data['attemptsLeft'] as num?)?.toInt();
          return left == null
              ? 'رقم الجوال أو كلمة المرور غير صحيحة.'
              : 'رقم الجوال أو كلمة المرور غير صحيحة. المحاولات المتبقية: $left';
        }
      case 'LOGIN_LOCKED':
        {
          final wait = (data['retryAfterSec'] as num?)?.toInt();
          return wait == null
              ? 'تم إيقاف الدخول مؤقتاً بسبب محاولات كثيرة.'
              : 'تم إيقاف الدخول مؤقتاً. حاول بعد ${(wait / 60).ceil()} دقيقة، أو استخدم «نسيت كلمة المرور».';
        }
      case 'WRONG_PASSWORD':
        return 'كلمة المرور الحالية غير صحيحة.';
      case 'WEAK_PASSWORD':
        return 'كلمة المرور 6 خانات على الأقل.';
      case 'KYC_DOCUMENT_REQUIRED':
        return 'أرفق صورة واضحة للهوية أو الجواز.';
      case 'KYC_VIDEO_REQUIRED':
        return 'سجّل فيديو التحقق الحي (صورة وجهك).';
      case 'PHOTOS_REQUIRED':
        {
          final n = (data['minPhotos'] as num?)?.toInt();
          return n == null ? 'أضف صوراً أكثر للإعلان.' : 'أضف $n صور على الأقل للإعلان.';
        }
      case 'TOO_MANY_PHOTOS':
        return 'عدد الصور أكثر من المسموح.';
      case 'VIDEO_REQUIRED':
        return 'أضف مقطع فيديو للإعلان.';
      case 'VIDEO_TOO_LARGE':
        return 'حجم الفيديو أكبر من المسموح. صوّر مقطعاً أقصر.';
      case 'UNSUPPORTED_VIDEO':
        return 'صيغة الفيديو غير مدعومة. استخدم MP4.';
      case 'BODY_TOO_LARGE':
        return 'الملف كبير جداً. اختر صورة أصغر.';
      case ApiErrorCodes.limit:
        return 'وصلت للحد المسموح مؤقتاً. حاول لاحقاً.';
      case 'WRONG_CODE':
        {
          final left = (data['attemptsLeft'] as num?)?.toInt();
          final base = data['error']?.toString() ?? 'الكود غير صحيح.';
          return left == null ? base : '$base المحاولات المتبقية: $left';
        }
      case 'CODE_LOCKED':
        {
          final wait = (data['retryAfterSec'] as num?)?.toInt();
          return wait == null
              ? 'محاولات خاطئة كثيرة. حاول بعد قليل.'
              : 'محاولات خاطئة كثيرة. حاول بعد ${(wait / 60).ceil()} دقيقة.';
        }
      case 'HANDOVER_PHOTOS':
        return data['error']?.toString() ?? 'صوّر الطرد أولاً.';
      case 'DRIVER_LOCATION':
        return 'شغّل الموقع المباشر أولاً. لا يمكن استلام الطلبات أو توصيلها بدونه.';
      case 'NOT_OFFERED':
        return 'هذا الطلب معروض الآن على سائق أقرب منك.';
      case 'JOB_TAKEN':
        return 'قبل سائق آخر هذا الطلب.';
      case 'DUES_LIMIT':
        return 'سدّد مستحقات التطبيق أولاً لتستقبل طلبات جديدة.';
      case 'PRICE_RANGE':
        {
          final min = (data['min'] as num?)?.toInt();
          final max = (data['max'] as num?)?.toInt();
          return min == null || max == null ? 'السعر خارج الحد المسموح.' : 'السعر المسموح بين $min و$max ريال.';
        }
      case 'ID_TAKEN':
        return 'هذا الرقم المميز محجوز لشخص آخر.';
      case 'ID_NOT_FOR_SALE':
        return 'هذا الرقم غير متاح للبيع.';
    }
    // رسائل السيرفر المكتوبة بالعربية تظهر كما هي.
    final serverMsg = data['error']?.toString() ?? '';
    if (RegExp(r'[\u0600-\u06FF]').hasMatch(serverMsg)) return serverMsg;
    switch (status) {
      case 400:
        return 'البيانات المرسلة غير صحيحة.';
      case 401:
      case 403:
        return 'غير مصرّح بهذه العملية. سجّل الدخول مرة أخرى.';
      case 404:
        return 'الخدمة غير متاحة حالياً. حاول لاحقاً.';
      case 409:
        return 'تعارض في البيانات: العملية نُفذت مسبقاً.';
      case 429:
        return 'طلبات كثيرة خلال وقت قصير. انتظر قليلاً ثم حاول.';
      case 502:
      case 503:
      case 504:
        return 'الخدمة غير متاحة مؤقتاً. حاول بعد قليل.';
      default:
        return status >= 500
            ? 'حدث خطأ مؤقت. حاول لاحقاً.'
            : 'تعذر إتمام الطلب (رمز $status).';
    }
  }
}

/// عنوان الخادم العام للروابط التي تُفتح خارج التطبيق (المشاركة والتحميل).
String publicBase(String baseUrl) {
  final b = baseUrl.trim();
  return (b.startsWith('https://') ? b : 'https://haraj-saudi-backend.onrender.com').replaceAll(RegExp(r'/+$'), '');
}
