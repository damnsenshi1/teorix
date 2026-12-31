/// A purchase Google Play says this device's account owns right now.
class OwnedPurchase {
  const OwnedPurchase({required this.productId, required this.token, this.handle});
  final String productId;
  final String token;

  /// The billing library's own object; opaque here.
  final Object? handle;
}

/// Closes the gap between Google Play and the server record.
///
/// A subscription renews on Google's side without the app hearing about it, so
/// the server still holds the old expiry date and a paying user would lose Pro.
/// Whenever Play reports an owned purchase whose access is missing here, the
/// server is asked to verify it again. The server stays the only source of
/// truth: this never grants anything by itself.
class RenewalChecker {
  RenewalChecker({required this.queryOwned, required this.verify, DateTime Function()? now}) : _now = now ?? DateTime.now;

  /// Purchases currently owned on Google Play. May throw when offline.
  final Future<List<OwnedPurchase>> Function() queryOwned;

  /// Sends one purchase to the server. True when access was granted.
  final Future<bool> Function(OwnedPurchase) verify;
  final DateTime Function() _now;

  /// The same purchase is not sent again for the same account within this time.
  static const retryAfter = Duration(minutes: 30);

  final Map<String, DateTime> _asked = {};
  bool _running = false;

  /// True when at least one purchase was granted, so access must be re-read.
  Future<bool> run({required String accountId, required bool plus, required bool pro, required String plusId}) async {
    if (_running) return false;
    _running = true;
    try {
      var granted = false;
      for (final p in await queryOwned()) {
        if (p.token.isEmpty || (p.productId == plusId ? plus : pro)) continue;
        final key = '$accountId|${p.token}';
        final last = _asked[key];
        if (last != null && _now().difference(last) < retryAfter) continue;
        // Marked only after the server answered; a network error is retried
        // the next time the app comes to the foreground.
        final ok = await verify(p);
        _asked[key] = _now();
        granted = granted || ok;
      }
      return granted;
    } catch (_) {
      return false;
    } finally {
      _running = false;
    }
  }
}
