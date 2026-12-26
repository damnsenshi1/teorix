// Store catalog model for TeoriX.
//
// Pure Dart (no plugin types) so the pricing logic can be unit tested.
// Every price shown in the app comes from Google Play at runtime; nothing in
// this file contains a price.

/// Play Console identifiers. They must match Play Console exactly.
class StoreIds {
  static const plus = 'teorix_plus';
  static const pro = 'teorix_pro';
  static const monthly = 'monthly';
  static const quarterly = 'quarterly';
  static const yearly = 'yearly';

  static const all = {plus, pro};
  static const basePlans = [monthly, quarterly, yearly];
}

/// One pricing phase of a Play offer (trial, intro price or regular price).
class PricingPhase {
  final String formattedPrice;
  final int priceMicros;
  final String currencyCode;

  /// ISO 8601 period such as P1W, P1M, P3M, P1Y.
  final String billingPeriod;

  /// Number of billing cycles for finite phases (0 when infinite).
  final int cycles;

  /// Play recurrence mode: 1 infinite, 2 finite, 3 non recurring.
  final int recurrenceMode;

  const PricingPhase({
    required this.formattedPrice,
    required this.priceMicros,
    required this.currencyCode,
    required this.billingPeriod,
    this.cycles = 0,
    this.recurrenceMode = 1,
  });

  bool get isFree => priceMicros == 0;
  bool get isInfinite => recurrenceMode == 1;

  /// Length of one billing period in months (weeks/days approximated).
  double get periodMonths => periodToMonths(billingPeriod);
}

/// Converts an ISO 8601 period (P1M, P3M, P1Y, P7D, P2W) into months.
double periodToMonths(String iso) {
  final m = RegExp(r'^P(?:(\d+)Y)?(?:(\d+)M)?(?:(\d+)W)?(?:(\d+)D)?$').firstMatch(iso);
  if (m == null) return 0;
  final y = int.tryParse(m.group(1) ?? '') ?? 0;
  final mo = int.tryParse(m.group(2) ?? '') ?? 0;
  final w = int.tryParse(m.group(3) ?? '') ?? 0;
  final d = int.tryParse(m.group(4) ?? '') ?? 0;
  return y * 12 + mo + w * 7 / 30.4375 + d / 30.4375;
}

/// A purchasable option as shown on the store screen: the Plus one-time
/// product, or one Pro base plan together with the best eligible offer.
class StorePlan {
  final String productId;

  /// Base plan id for subscriptions, null for Plus.
  final String? basePlanId;

  /// Promotional offer id (trial / intro), null for the plain base plan.
  final String? offerId;

  /// Phases in order. The last infinite phase is the regular renewal price.
  final List<PricingPhase> phases;

  /// Opaque handle passed back to the billing service to start the purchase
  /// with the correct offer token.
  final Object? nativeHandle;

  const StorePlan({
    required this.productId,
    required this.phases,
    this.basePlanId,
    this.offerId,
    this.nativeHandle,
  });

  bool get isSubscription => basePlanId != null;
  bool get hasPromotion => offerId != null && phases.length > 1;

  /// Regular (renewal) price phase.
  PricingPhase get regular =>
      phases.lastWhere((p) => p.isInfinite, orElse: () => phases.last);

  /// Promotional phases before the regular price (trial and intro prices).
  List<PricingPhase> get promoPhases =>
      hasPromotion ? phases.where((p) => !identical(p, regular)).toList() : const [];

  PricingPhase? get freeTrial {
    for (final p in promoPhases) {
      if (p.isFree) return p;
    }
    return null;
  }

  PricingPhase? get introPrice {
    for (final p in promoPhases) {
      if (!p.isFree) return p;
    }
    return null;
  }

  /// Regular price normalised to one month, in micros.
  double get monthlyMicros {
    final months = regular.periodMonths;
    if (months <= 0) return regular.priceMicros.toDouble();
    return regular.priceMicros / months;
  }
}

/// Builds the plan list from raw offers and computes comparisons.
class StoreCatalog {
  final StorePlan? plus;

  /// Pro base plans in display order (monthly, quarterly, yearly).
  final List<StorePlan> pro;

  const StoreCatalog({this.plus, this.pro = const []});

  static const empty = StoreCatalog();

  bool get isEmpty => plus == null && pro.isEmpty;

  StorePlan? proPlan(String basePlanId) {
    for (final p in pro) {
      if (p.basePlanId == basePlanId) return p;
    }
    return null;
  }

  /// Saving of [plan] versus paying the monthly plan for the same time,
  /// in whole percent, from live store prices. Null when not comparable.
  int? savingPercent(StorePlan plan) {
    final monthly = proPlan(StoreIds.monthly);
    if (monthly == null || plan.basePlanId == StoreIds.monthly) return null;
    if (monthly.regular.currencyCode != plan.regular.currencyCode) return null;
    final base = monthly.monthlyMicros;
    if (base <= 0) return null;
    final pct = ((1 - plan.monthlyMicros / base) * 100).floor();
    return pct > 0 ? pct : null;
  }

  /// The Pro plan with the lowest monthly price (the "best value" badge).
  StorePlan? get bestValue {
    if (pro.length < 2) return null;
    StorePlan? best;
    for (final p in pro) {
      if (best == null || p.monthlyMicros < best.monthlyMicros) best = p;
    }
    return best;
  }

  /// Chooses, per base plan, the offer to show: the promotional offer with
  /// the lowest first-year cost if Play reports one as eligible, otherwise
  /// the plain base plan. Plans are returned in [StoreIds.basePlans] order.
  static List<StorePlan> pickProPlans(Iterable<StorePlan> offers) {
    final byBase = <String, List<StorePlan>>{};
    for (final o in offers) {
      if (o.productId != StoreIds.pro || o.basePlanId == null || o.phases.isEmpty) continue;
      byBase.putIfAbsent(o.basePlanId!, () => []).add(o);
    }
    final out = <StorePlan>[];
    for (final id in StoreIds.basePlans) {
      final list = byBase[id];
      if (list == null || list.isEmpty) continue;
      StorePlan? base;
      StorePlan? promo;
      for (final o in list) {
        if (o.offerId == null) {
          base = o;
        } else if (o.hasPromotion) {
          if (promo == null || _firstYearCost(o) < _firstYearCost(promo)) promo = o;
        }
      }
      out.add(promo ?? base ?? list.first);
    }
    return out;
  }

  static double _firstYearCost(StorePlan p) {
    var months = 0.0;
    var cost = 0.0;
    for (final ph in p.phases) {
      final len = ph.periodMonths;
      if (len <= 0) continue;
      final cycles = ph.isInfinite ? 1 << 20 : (ph.cycles <= 0 ? 1 : ph.cycles);
      for (var i = 0; i < cycles && months < 12; i++) {
        cost += ph.priceMicros;
        months += len;
      }
      if (months >= 12) break;
    }
    return cost;
  }
}
