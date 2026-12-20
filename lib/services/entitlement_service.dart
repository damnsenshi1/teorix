import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/app_config.dart';
import 'supabase_service.dart';
import 'purchases/purchase_backend_stub.dart'
    if (dart.library.io) 'purchases/purchase_backend_revenuecat.dart';

class TxStorePackage {
  final String productId;
  final String priceString;
  final Object? nativePackage;
  const TxStorePackage({required this.productId, required this.priceString, this.nativePackage});
}

class EntitlementService extends ChangeNotifier {
  EntitlementService._();
  static final instance = EntitlementService._();

  final PurchaseBackend _backend = PurchaseBackend();
  bool _pro = false;
  bool _plus = false;
  DateTime? _lastVerified;

  // Last store-verified state is cached so a paying user keeps access while
  // offline or when RevenueCat is briefly unreachable. The cache only ever
  // holds state returned by RevenueCat and expires after [_offlineGrace].
  static const _cacheProKey = 'ent_cache_pro_v1';
  static const _cachePlusKey = 'ent_cache_plus_v1';
  static const _cacheAtKey = 'ent_cache_at_ms_v1';
  static const _offlineGrace = Duration(days: 3);
  static const _refreshThrottle = Duration(seconds: 60);

  bool get pro => _pro;
  bool get plus => _plus || _pro;
  bool get adFree => plus;
  bool get configured => _backend.configured;

  String get _apiKey {
    if (kIsWeb) return '';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => AppConfig.revenueCatAndroidKey,
      TargetPlatform.iOS => AppConfig.revenueCatIosKey,
      _ => '',
    };
  }

  Future<void> initialize() async {
    // Every launch starts from Free. Paid state is restored only from the
    // verified store/RevenueCat state; stale local debug flags are never trusted.
    _pro = false;
    _plus = false;

    if (kIsWeb || _apiKey.isEmpty) {
      notifyListeners();
      return;
    }
    await _loadCachedState();
    notifyListeners();
    try {
      final uid = SupabaseService.client?.auth.currentUser?.id;
      await _backend.initialize(
        apiKey: _apiKey,
        userId: uid,
        proEntitlementId: AppConfig.proEntitlementId,
        plusEntitlementId: AppConfig.plusEntitlementId,
        onState: (pro, plus) {
          _applyState({'pro': pro, 'plus': plus});
        },
      );
      await refresh(force: true);
    } catch (_) {
      // Keep the cached verified state; never grant anything new here.
      notifyListeners();
    }
  }

  Future<void> _loadCachedState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final at = prefs.getInt(_cacheAtKey);
      if (at == null) return;
      final when = DateTime.fromMillisecondsSinceEpoch(at);
      if (DateTime.now().difference(when) > _offlineGrace) return;
      _pro = prefs.getBool(_cacheProKey) ?? false;
      _plus = (prefs.getBool(_cachePlusKey) ?? false) || _pro;
    } catch (_) {}
  }

  Future<void> _saveCachedState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_cacheProKey, _pro);
      await prefs.setBool(_cachePlusKey, _plus);
      await prefs.setInt(_cacheAtKey, DateTime.now().millisecondsSinceEpoch);
    } catch (_) {}
  }

  Future<void> _clearCachedState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_cacheProKey);
      await prefs.remove(_cachePlusKey);
      await prefs.remove(_cacheAtKey);
    } catch (_) {}
  }

  /// Applies a state verified by RevenueCat. A null state means the backend
  /// gave no answer, so the current state is kept.
  Future<void> _applyState(Map<String, bool>? state) async {
    if (state == null) return;
    _pro = state['pro'] ?? false;
    _plus = (state['plus'] ?? false) || _pro;
    _lastVerified = DateTime.now();
    await _saveCachedState();
    notifyListeners();
  }

  Future<void> refresh({bool force = false}) async {
    if (!configured) return;
    final last = _lastVerified;
    if (!force && last != null && DateTime.now().difference(last) < _refreshThrottle) return;
    try {
      await _applyState(await _backend.refresh(
        proEntitlementId: AppConfig.proEntitlementId,
        plusEntitlementId: AppConfig.plusEntitlementId,
      ));
    } catch (_) {
      // Network/store error: keep the last verified state instead of
      // silently downgrading a paying user.
    }
  }

  Future<bool> currentPro() async {
    await refresh();
    return _pro;
  }

  Future<bool> currentPlus() async {
    await refresh();
    return plus;
  }

  Future<bool> currentAdFree() async => currentPlus();

  Future<List<TxStorePackage>> loadPackages() async {
    if (!configured) return [];
    try {
      final raw = await _backend.loadPackages();
      return raw
          .map((e) => TxStorePackage(
                productId: e['productId']?.toString() ?? '',
                priceString: e['priceString']?.toString() ?? '',
                nativePackage: e['native'],
              ))
          .where((e) => e.productId.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<bool> buyPackage(TxStorePackage package) async {
    if (!configured) return false;
    try {
      final state = await _backend.buy(
        package.nativePackage,
        proEntitlementId: AppConfig.proEntitlementId,
        plusEntitlementId: AppConfig.plusEntitlementId,
      );
      if (state == null) return false;
      await _applyState(state);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> restore() async {
    if (!configured) return false;
    try {
      final state = await _backend.restore(
        proEntitlementId: AppConfig.proEntitlementId,
        plusEntitlementId: AppConfig.plusEntitlementId,
      );
      if (state == null) return false;
      await _applyState(state);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> identifySupabaseUser() async {
    if (!configured) return;
    final uid = SupabaseService.client?.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) return;
    try {
      await _applyState(await _backend.logIn(
        uid,
        proEntitlementId: AppConfig.proEntitlementId,
        plusEntitlementId: AppConfig.plusEntitlementId,
      ));
    } catch (_) {
      // Keep current state; the next successful refresh corrects it.
    }
  }

  Future<void> detachAccountIdentity() async {
    // Signing out must never leave the previous account's access behind.
    _pro = false;
    _plus = false;
    _lastVerified = null;
    await _clearCachedState();
    notifyListeners();
    if (!configured) return;
    try {
      await _applyState(await _backend.logOut(
        proEntitlementId: AppConfig.proEntitlementId,
        plusEntitlementId: AppConfig.plusEntitlementId,
      ));
    } catch (_) {}
  }

  /// Debug builds only: lets developers preview Plus/Pro screens without a
  /// store purchase. Release builds compile this to a no-op that always
  /// resets to Free, and the value is never written to the cache.
  Future<void> setDebugEntitlements({required bool pro, required bool plus}) async {
    if (kDebugMode) {
      _pro = pro;
      _plus = plus || pro;
      _lastVerified = DateTime.now().add(const Duration(days: 365));
    } else {
      _pro = false;
      _plus = false;
    }
    notifyListeners();
  }
}
