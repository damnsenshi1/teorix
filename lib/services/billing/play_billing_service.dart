import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import '../supabase_service.dart';
import 'renewal_checker.dart';
import 'store_catalog.dart';

enum CatalogStatus { idle, loading, ready, unavailable, error }

enum PurchaseOutcome { success, pending, cancelled, failed, alreadyOwnedElsewhere }

/// Google Play Billing for TeoriX.
///
/// * Products and prices are always loaded live from Google Play; nothing is
///   cached across launches, so Play Console price and campaign changes show
///   up without an app update.
/// * Every purchase is verified on the server (Supabase `play-verify`, which
///   asks the Google Play Developer API) before access is granted. Pending
///   payments never grant access.
class PlayBillingService extends ChangeNotifier {
  PlayBillingService._();
  static final instance = PlayBillingService._();

  final InAppPurchase _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _sub;
  AppLifecycleListener? _lifecycle;

  CatalogStatus status = CatalogStatus.idle;
  StoreCatalog catalog = StoreCatalog.empty;
  String? lastError;
  DateTime? loadedAt;

  /// Product currently being purchased (to disable buttons).
  String? busyKey;
  bool pendingPayment = false;

  final _results = StreamController<PurchaseOutcome>.broadcast();

  /// Emits the outcome of each purchase/restore verification.
  Stream<PurchaseOutcome> get outcomes => _results.stream;

  /// Called after the server confirmed a purchase, so the entitlement can be
  /// re-read. Set by EntitlementService to avoid a circular import.
  Future<void> Function()? onVerified;

  bool get _supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> initialize() async {
    if (!_supported || _sub != null) return;
    _sub = _iap.purchaseStream.listen(_onPurchases, onError: (Object e) {
      lastError = '$e';
      notifyListeners();
    });
    // Refresh prices and entitlement whenever the app returns to the
    // foreground, so Play Console changes show up without an update.
    _lifecycle = AppLifecycleListener(onResume: () {
      unawaited(loadCatalog());
      unawaited(onVerified?.call());
    });
    unawaited(loadCatalog());
  }

  /// Loads the live catalog. Called at launch, when the store screen opens
  /// and when the app returns to the foreground.
  Future<void> loadCatalog({bool force = false}) async {
    if (!_supported) {
      status = CatalogStatus.unavailable;
      notifyListeners();
      return;
    }
    if (status == CatalogStatus.loading) return;
    final fresh = loadedAt != null && DateTime.now().difference(loadedAt!) < const Duration(minutes: 2);
    if (!force && status == CatalogStatus.ready && fresh) return;

    status = CatalogStatus.loading;
    lastError = null;
    notifyListeners();
    try {
      if (!await _iap.isAvailable()) {
        status = CatalogStatus.error;
        lastError = 'billing_unavailable';
        catalog = StoreCatalog.empty;
        notifyListeners();
        return;
      }
      final res = await _iap.queryProductDetails(StoreIds.all);
      if (res.error != null) {
        status = CatalogStatus.error;
        lastError = res.error!.message;
        catalog = StoreCatalog.empty;
        notifyListeners();
        return;
      }
      StorePlan? plus;
      final offers = <StorePlan>[];
      for (final d in res.productDetails) {
        if (d is! GooglePlayProductDetails) continue;
        final plan = _toPlan(d);
        if (plan == null) continue;
        if (plan.productId == StoreIds.plus) {
          plus = plan;
        } else {
          offers.add(plan);
        }
      }
      catalog = StoreCatalog(plus: plus, pro: StoreCatalog.pickProPlans(offers));
      // Connected, but nothing is sold in this user's Play country.
      status = catalog.isEmpty ? CatalogStatus.unavailable : CatalogStatus.ready;
      loadedAt = DateTime.now();
    } catch (e) {
      status = CatalogStatus.error;
      lastError = '$e';
      catalog = StoreCatalog.empty;
    }
    notifyListeners();
  }

  StorePlan? _toPlan(GooglePlayProductDetails d) {
    final w = d.productDetails;
    if (w.productType == ProductType.inapp) {
      final o = w.oneTimePurchaseOfferDetails;
      if (o == null) return null;
      return StorePlan(
        productId: w.productId,
        nativeHandle: d,
        phases: [
          PricingPhase(
            formattedPrice: o.formattedPrice,
            priceMicros: o.priceAmountMicros,
            currencyCode: o.priceCurrencyCode,
            billingPeriod: '',
            recurrenceMode: 3,
          ),
        ],
      );
    }
    final i = d.subscriptionIndex;
    final offers = w.subscriptionOfferDetails;
    if (i == null || offers == null || i >= offers.length) return null;
    final offer = offers[i];
    return StorePlan(
      productId: w.productId,
      basePlanId: offer.basePlanId,
      offerId: offer.offerId,
      nativeHandle: d,
      phases: [
        for (final p in offer.pricingPhases)
          PricingPhase(
            formattedPrice: p.formattedPrice,
            priceMicros: p.priceAmountMicros,
            currencyCode: p.priceCurrencyCode,
            billingPeriod: p.billingPeriod,
            cycles: p.billingCycleCount,
            recurrenceMode: _recurrence(p.recurrenceMode),
          ),
      ],
    );
  }

  int _recurrence(RecurrenceMode m) => switch (m) {
        RecurrenceMode.infiniteRecurring => 1,
        RecurrenceMode.finiteRecurring => 2,
        RecurrenceMode.nonRecurring => 3,
      };

  /// Obfuscated account id sent to Play with each purchase, so the server can
  /// tie a purchase token to exactly one TeoriX account.
  String? _accountTag() {
    final uid = SupabaseService.client?.auth.currentUser?.id;
    if (uid == null) return null;
    return sha256.convert(utf8.encode('teorix:$uid')).toString().substring(0, 64);
  }

  /// Starts a purchase for [plan]. Prices and offers are refreshed first so
  /// the purchase always uses the current offer token.
  Future<bool> buy(StorePlan plan) async {
    if (!_supported || busyKey != null) return false;
    final key = '${plan.productId}:${plan.basePlanId ?? ''}';
    await loadCatalog(force: true);
    final current = plan.isSubscription ? catalog.proPlan(plan.basePlanId!) : catalog.plus;
    final handle = current?.nativeHandle;
    if (handle is! GooglePlayProductDetails) {
      lastError = 'product_not_available';
      notifyListeners();
      return false;
    }
    if (SupabaseService.client?.auth.currentUser == null) {
      await SupabaseService.signInAnonymouslyIfNeeded();
    }
    busyKey = key;
    notifyListeners();
    try {
      final param = GooglePlayPurchaseParam(productDetails: handle, applicationUserName: _accountTag());
      // Plus is non-consumable and subscriptions are bought the same way.
      return await _iap.buyNonConsumable(purchaseParam: param);
    } catch (e) {
      lastError = '$e';
      busyKey = null;
      notifyListeners();
      return false;
    }
  }

  /// Re-delivers owned purchases from Google Play; each is verified again.
  Future<void> restore() async {
    if (!_supported) return;
    if (SupabaseService.client?.auth.currentUser == null) {
      await SupabaseService.signInAnonymouslyIfNeeded();
    }
    await _iap.restorePurchases(applicationUserName: _accountTag());
  }

  late final RenewalChecker _renewals = RenewalChecker(queryOwned: _queryOwned, verify: _verifyQuietly);

  /// Quietly re-verifies purchases that Google Play reports as owned but this
  /// account has no access for, e.g. a subscription that just renewed. Shows no
  /// message and never creates an account. True when access was granted.
  Future<bool> syncOwned({required bool plus, required bool pro}) async {
    final uid = SupabaseService.client?.auth.currentUser?.id;
    if (!_supported || uid == null || busyKey != null) return false;
    return _renewals.run(accountId: uid, plus: plus, pro: pro, plusId: StoreIds.plus);
  }

  Future<List<OwnedPurchase>> _queryOwned() async {
    final addition = _iap.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
    final res = await addition.queryPastPurchases();
    if (res.error != null) throw StateError(res.error!.message);
    return [
      for (final p in res.pastPurchases)
        if (p.status == PurchaseStatus.purchased && StoreIds.all.contains(p.productID))
          OwnedPurchase(productId: p.productID, token: p.verificationData.serverVerificationData, handle: p),
    ];
  }

  Future<bool> _verifyQuietly(OwnedPurchase o) async {
    final p = o.handle! as PurchaseDetails;
    final res = await SupabaseService.client!.functions.invoke('play-verify', body: {'productId': o.productId, 'purchaseToken': o.token});
    final granted = res.data is Map && (res.data as Map)['state'] == 'granted';
    if (granted && p.pendingCompletePurchase) {
      try {
        await _iap.completePurchase(p);
      } catch (_) {}
    }
    return granted;
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      switch (p.status) {
        case PurchaseStatus.pending:
          // Payment not completed (e.g. cash at a shop). No access yet; Play
          // delivers the purchase again once it is paid.
          pendingPayment = true;
          busyKey = null;
          _results.add(PurchaseOutcome.pending);
          notifyListeners();
          break;
        case PurchaseStatus.canceled:
          busyKey = null;
          _results.add(PurchaseOutcome.cancelled);
          notifyListeners();
          break;
        case PurchaseStatus.error:
          busyKey = null;
          lastError = p.error?.message;
          _results.add(PurchaseOutcome.failed);
          notifyListeners();
          break;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          await _verify(p);
          break;
      }
    }
  }

  Future<void> _verify(PurchaseDetails p) async {
    final client = SupabaseService.client;
    if (client == null) {
      busyKey = null;
      _results.add(PurchaseOutcome.failed);
      notifyListeners();
      return;
    }
    try {
      final res = await client.functions.invoke('play-verify', body: {
        'productId': p.productID,
        'purchaseToken': p.verificationData.serverVerificationData,
      });
      final data = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : <String, dynamic>{};
      final state = data['state']?.toString();
      if (state == 'granted') {
        pendingPayment = false;
        // The server already acknowledged; completing again is harmless and
        // covers the case where the server acknowledgement failed.
        if (p.pendingCompletePurchase) {
          try {
            await _iap.completePurchase(p);
          } catch (_) {}
        }
        await onVerified?.call();
        _results.add(PurchaseOutcome.success);
      } else if (state == 'pending') {
        pendingPayment = true;
        _results.add(PurchaseOutcome.pending);
      } else if (state == 'owned_by_other_account') {
        _results.add(PurchaseOutcome.alreadyOwnedElsewhere);
      } else {
        _results.add(PurchaseOutcome.failed);
      }
    } catch (e) {
      lastError = '$e';
      // Not completed: Play keeps the purchase and redelivers it, and the
      // server can still grant it via RTDN, so nothing is lost.
      _results.add(PurchaseOutcome.failed);
    } finally {
      busyKey = null;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _lifecycle?.dispose();
    _results.close();
    super.dispose();
  }
}
