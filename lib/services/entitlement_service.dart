import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'billing/play_billing_service.dart';
import 'supabase_service.dart';

/// Plus/Pro access for the signed-in account.
///
/// The only source of truth is the `entitlements` row that the server writes
/// after verifying a purchase with the Google Play Developer API (functions
/// `play-verify` and `play-rtdn`). The app never grants access by itself.
class EntitlementService extends ChangeNotifier {
  EntitlementService._();
  static final instance = EntitlementService._();

  bool _pro = false;
  bool _plus = false;
  DateTime? _proExpires;
  DateTime? _lastVerified;

  // Last server-verified state is cached so a paying user keeps access while
  // offline. It only ever holds server state and expires after [_offlineGrace]
  // (or at the subscription's expiry, whichever comes first).
  static const _cacheProKey = 'ent_cache_pro_v2';
  static const _cachePlusKey = 'ent_cache_plus_v2';
  static const _cacheAtKey = 'ent_cache_at_ms_v2';
  static const _cacheExpKey = 'ent_cache_pro_exp_ms_v2';
  static const _offlineGrace = Duration(days: 3);
  static const _refreshThrottle = Duration(seconds: 60);

  bool get pro => _pro && (_proExpires == null || _proExpires!.isAfter(DateTime.now()));
  bool get plus => _plus || pro;
  bool get adFree => plus;
  DateTime? get proExpires => _proExpires;

  /// Billing is available on Android builds with a Supabase backend.
  bool get configured => !kIsWeb && SupabaseService.client != null;

  Future<void> initialize() async {
    _pro = false;
    _plus = false;
    await _loadCachedState();
    notifyListeners();
    PlayBillingService.instance.onVerified = () => refresh(force: true);
    await PlayBillingService.instance.initialize();
    await refresh(force: true);
  }

  Future<void> _loadCachedState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final at = prefs.getInt(_cacheAtKey);
      if (at == null) return;
      if (DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(at)) > _offlineGrace) return;
      _pro = prefs.getBool(_cacheProKey) ?? false;
      _plus = prefs.getBool(_cachePlusKey) ?? false;
      final exp = prefs.getInt(_cacheExpKey);
      _proExpires = exp == null ? null : DateTime.fromMillisecondsSinceEpoch(exp);
    } catch (_) {}
  }

  Future<void> _saveCachedState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_cacheProKey, _pro);
      await prefs.setBool(_cachePlusKey, _plus);
      await prefs.setInt(_cacheAtKey, DateTime.now().millisecondsSinceEpoch);
      if (_proExpires == null) {
        await prefs.remove(_cacheExpKey);
      } else {
        await prefs.setInt(_cacheExpKey, _proExpires!.millisecondsSinceEpoch);
      }
    } catch (_) {}
  }

  Future<void> _clearCachedState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final k in [_cacheProKey, _cachePlusKey, _cacheAtKey, _cacheExpKey]) {
        await prefs.remove(k);
      }
    } catch (_) {}
  }

  /// Re-reads the server entitlement for the current account.
  Future<void> refresh({bool force = false}) async {
    final client = SupabaseService.client;
    final uid = client?.auth.currentUser?.id;
    if (client == null || uid == null) return;
    final last = _lastVerified;
    if (!force && last != null && DateTime.now().difference(last) < _refreshThrottle) return;
    try {
      final row = await client
          .from('entitlements')
          .select('plus_active, pro_active, expires_at')
          .eq('user_id', uid)
          .maybeSingle();
      _plus = row?['plus_active'] == true;
      _pro = row?['pro_active'] == true;
      final exp = row?['expires_at']?.toString();
      _proExpires = exp == null ? null : DateTime.tryParse(exp)?.toLocal();
      _lastVerified = DateTime.now();
      await _saveCachedState();
      notifyListeners();
      unawaited(_checkPlay());
    } catch (_) {
      // Network error: keep the last verified state instead of silently
      // downgrading a paying user.
    }
  }

  /// The server only learns about a renewal when it is asked. If Google Play
  /// says something is owned but it is not active here, ask and read again.
  Future<void> _checkPlay() async {
    if (await PlayBillingService.instance.syncOwned(plus: _plus, pro: pro)) await refresh(force: true);
  }

  Future<bool> currentPro() async {
    await refresh();
    return pro;
  }

  Future<bool> currentPlus() async {
    await refresh();
    return plus;
  }

  Future<bool> currentAdFree() async => currentPlus();

  /// Asks Google Play for owned purchases; each one is verified again on the
  /// server. Returns whether the account has any paid access afterwards.
  Future<bool> restore() async {
    try {
      await PlayBillingService.instance.restore();
      // Restored purchases are verified asynchronously; give them a moment.
      await Future<void>.delayed(const Duration(seconds: 3));
      await refresh(force: true);
      return plus;
    } catch (_) {
      return false;
    }
  }

  /// Called after sign-in/sign-up: the entitlement belongs to the account.
  Future<void> identifySupabaseUser() async {
    await refresh(force: true);
  }

  Future<void> detachAccountIdentity() async {
    // Signing out must never leave the previous account's access behind.
    _pro = false;
    _plus = false;
    _proExpires = null;
    _lastVerified = null;
    await _clearCachedState();
    notifyListeners();
  }

  /// Debug builds only: lets developers preview Plus/Pro screens without a
  /// store purchase. Release builds always reset to Free; never cached.
  Future<void> setDebugEntitlements({required bool pro, required bool plus}) async {
    if (kDebugMode) {
      _pro = pro;
      _plus = plus || pro;
      _proExpires = null;
      _lastVerified = DateTime.now().add(const Duration(days: 365));
    } else {
      _pro = false;
      _plus = false;
    }
    notifyListeners();
  }
}
