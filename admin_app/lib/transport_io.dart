import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'transport.dart';

/// اتصال واحد يُعاد استخدامه: بدون مصافحة TLS جديدة لكل طلب (أسرع على الجوال).
final HttpClient _client = HttpClient()
  ..connectionTimeout = const Duration(seconds: 15)
  ..idleTimeout = const Duration(seconds: 15)
  ..autoUncompress = true;

/// طلب واحد على الجوال بمهلة صارمة: المتأخر يُلغى ويُحرَّر اتصاله فوراً.
Future<(int, String)> exchangeHttp(
  String method,
  Uri uri, {
  required Map<String, String> headers,
  List<int>? body,
  required Duration wait,
}) async {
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
    headers.forEach(req.headers.set);
    req.headers.set(HttpHeaders.acceptEncodingHeader, 'gzip');
    if (body != null) {
      req.contentLength = body.length;
      req.add(body);
    }
    final res = await req.close();
    final text = await res.transform(utf8.decoder).join();
    return (res.statusCode, text);
  } on HandshakeException {
    throw const TransportException(insecure: true);
  } on IOException {
    throw const TransportException();
  } finally {
    guard?.cancel();
  }
}
