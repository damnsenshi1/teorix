import 'package:flutter_test/flutter_test.dart';
import 'package:teorix/services/billing/store_catalog.dart';
import 'package:teorix/models/country_profile.dart';

void main() {
  test('app config has stable product ids', () {
    // Must match Play Console exactly.
    expect(StoreIds.plus, 'teorix_plus');
    expect(StoreIds.pro, 'teorix_pro');
    expect(StoreIds.basePlans, ['monthly', 'quarterly', 'yearly']);
  });

  test('country packs expose all four supported study languages', () {
    expect(CountryCatalog.all.length, 5);
    for (final country in CountryCatalog.all) {
      expect(country.supportedLocales.toSet(), {'tr', 'nl', 'de', 'en'});
      for (final locale in country.supportedLocales) {
        expect(country.localizedCountryName(locale).trim(), isNotEmpty);
        expect(country.localizedLicenseLabel(locale).trim(), isNotEmpty);
        expect(country.passRuleSummary(locale).trim(), isNotEmpty);
      }
    }
  });
}
