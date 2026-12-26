import 'package:flutter_test/flutter_test.dart';
import 'package:teorix/services/billing/store_catalog.dart';

PricingPhase _ph(int micros, String period, {int mode = 1, int cycles = 0, String cur = 'TRY'}) =>
    PricingPhase(
      formattedPrice: '₺${(micros / 1e6).toStringAsFixed(2)}',
      priceMicros: micros,
      currencyCode: cur,
      billingPeriod: period,
      recurrenceMode: mode,
      cycles: cycles,
    );

StorePlan _pro(String base, int micros, String period, {String? offer, List<PricingPhase>? promo}) =>
    StorePlan(
      productId: StoreIds.pro,
      basePlanId: base,
      offerId: offer,
      phases: [...?promo, _ph(micros, period)],
    );

void main() {
  test('ISO periods convert to months', () {
    expect(periodToMonths('P1M'), 1);
    expect(periodToMonths('P3M'), 3);
    expect(periodToMonths('P1Y'), 12);
    expect(periodToMonths('P1W'), closeTo(0.23, 0.01));
    expect(periodToMonths('bogus'), 0);
  });

  // Turkish prices from the pricing brief: 99.99 / 249.99 / 599.99 TRY.
  final monthly = _pro(StoreIds.monthly, 99990000, 'P1M');
  final quarterly = _pro(StoreIds.quarterly, 249990000, 'P3M');
  final yearly = _pro(StoreIds.yearly, 599990000, 'P1Y');

  test('savings are computed from live prices, not fixed percentages', () {
    final c = StoreCatalog(pro: [monthly, quarterly, yearly]);
    expect(c.savingPercent(monthly), isNull);
    expect(c.savingPercent(quarterly), 16); // 83.33 vs 99.99 per month
    expect(c.savingPercent(yearly), 49); // 50.00 vs 99.99 per month
    expect(c.bestValue?.basePlanId, StoreIds.yearly);
  });

  test('a price change in Play changes savings and best value', () {
    final cheapQuarter = _pro(StoreIds.quarterly, 149990000, 'P3M'); // 50/month
    final c = StoreCatalog(pro: [monthly, cheapQuarter, yearly]);
    expect(c.savingPercent(cheapQuarter), 49);
    // yearly 49.999/month vs quarterly 49.997/month
    expect(c.bestValue?.basePlanId, StoreIds.quarterly);
  });

  test('different currencies are never compared', () {
    final eurYearly = StorePlan(productId: StoreIds.pro, basePlanId: StoreIds.yearly, phases: [_ph(34990000, 'P1Y', cur: 'EUR')]);
    final c = StoreCatalog(pro: [monthly, eurYearly]);
    expect(c.savingPercent(eurYearly), isNull);
  });

  test('eligible promotional offer is preferred over the plain base plan', () {
    final trial = _pro(StoreIds.monthly, 99990000, 'P1M',
        offer: 'trial7', promo: [_ph(0, 'P1W', mode: 2, cycles: 1)]);
    final picked = StoreCatalog.pickProPlans([monthly, trial, yearly, quarterly]);
    expect(picked.map((p) => p.basePlanId), [StoreIds.monthly, StoreIds.quarterly, StoreIds.yearly]);
    final m = picked.first;
    expect(m.offerId, 'trial7');
    expect(m.freeTrial, isNotNull);
    expect(m.regular.priceMicros, 99990000);
    // Savings use the regular price, so a trial does not distort them.
    expect(StoreCatalog(pro: picked).savingPercent(picked.last), 49);
  });

  test('cheapest first-year promotion wins when several are eligible', () {
    final intro = _pro(StoreIds.monthly, 99990000, 'P1M',
        offer: 'intro', promo: [_ph(49990000, 'P1M', mode: 2, cycles: 3)]);
    final trial = _pro(StoreIds.monthly, 99990000, 'P1M',
        offer: 'trial', promo: [_ph(0, 'P1W', mode: 2, cycles: 1)]);
    final picked = StoreCatalog.pickProPlans([monthly, intro, trial]);
    expect(picked.single.offerId, 'intro');
    expect(picked.single.introPrice?.priceMicros, 49990000);
  });

  test('missing base plans are skipped and plus is optional', () {
    final picked = StoreCatalog.pickProPlans([yearly]);
    final c = StoreCatalog(pro: picked);
    expect(c.pro.single.basePlanId, StoreIds.yearly);
    expect(c.savingPercent(yearly), isNull);
    expect(c.bestValue, isNull);
    expect(StoreCatalog.empty.isEmpty, isTrue);
  });
}
