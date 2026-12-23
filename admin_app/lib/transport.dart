/// انقطاع الشبكة، أو فشل الاتصال الآمن ([insecure]).
class TransportException implements Exception {
  final bool insecure;
  const TransportException({this.insecure = false});
}
