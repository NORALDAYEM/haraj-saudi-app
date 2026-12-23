import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'transport.dart';

final http.Client _client = http.Client();

/// طلب واحد في المتصفح (لا يتوفر فيه dart:io).
Future<(int, String)> exchangeHttp(
  String method,
  Uri uri, {
  required Map<String, String> headers,
  List<int>? body,
  required Duration wait,
}) async {
  try {
    final req = http.Request(method, uri)..headers.addAll(headers);
    if (body != null) req.bodyBytes = body;
    final res = await http.Response.fromStream(await _client.send(req).timeout(wait)).timeout(wait);
    return (res.statusCode, utf8.decode(res.bodyBytes, allowMalformed: true));
  } on http.ClientException {
    throw const TransportException();
  }
}
