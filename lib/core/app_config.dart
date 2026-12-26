import 'package:flutter/foundation.dart' show kReleaseMode;

class AppConfig {
  static const appName = 'TeoriX';
  static const developerName = 'Senshi Labs';

  // TeoriX cloud defaults. Build-time dart-defines can still override these.
  // The publishable key is safe to ship in the client; privileged service keys
  // must never be placed in the app.
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://cenqhsofncpajvcnjbhp.supabase.co',
  );
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: String.fromEnvironment(
      'SUPABASE_ANON_KEY',
      defaultValue: 'sb_publishable_wXWu7qB3t7nKb_HWgAXWrQ_u2JBezfT',
    ),
  );

  // Google Play product ids live in services/billing/store_catalog.dart
  // (StoreIds). Prices always come from Google Play at runtime.

  // AdMob (TeoriX app ca-app-pub-7535388691423199~3232805908).
  // Release builds serve real ads; debug/profile builds always use Google's
  // official test units so developers never click their own live ads.
  // Build-time dart-defines can still override every unit.
  static const _realBannerId = 'ca-app-pub-7535388691423199/4766892191';
  static const _realInterstitialId = 'ca-app-pub-7535388691423199/7890236210';
  static const _realRewardedId = 'ca-app-pub-7535388691423199/7248072531';
  static const _testBannerId = 'ca-app-pub-3940256099942544/6300978111';
  static const _testInterstitialId = 'ca-app-pub-3940256099942544/1033173712';
  static const _testRewardedId = 'ca-app-pub-3940256099942544/5224354917';

  static const bannerAdUnitId = String.fromEnvironment(
    'ADMOB_BANNER_ID',
    defaultValue: kReleaseMode ? _realBannerId : _testBannerId,
  );
  static const interstitialAdUnitId = String.fromEnvironment(
    'ADMOB_INTERSTITIAL_ID',
    defaultValue: kReleaseMode ? _realInterstitialId : _testInterstitialId,
  );
  static const rewardedAdUnitId = String.fromEnvironment(
    'ADMOB_REWARDED_ID',
    defaultValue: kReleaseMode ? _realRewardedId : _testRewardedId,
  );

  // Plan limits (see store screen):
  //   Free: 3 full tests + up to 3 via optional rewarded ads; banners/interstitials.
  //   Plus: no banners/interstitials; 6 full tests + optional rewarded extras.
  //   Pro:  no ads at all; unlimited.
  static const freeDailyExamLimit = 3;
  static const plusDailyExamLimit = 6;
  static const freeDailyTeacherLimit = 3;
  static const plusDailyTeacherLimit = 8;
  static const proDailyTeacherFairUse = 40;
  static const maxRewardedExamBonusesPerDay = 3;
  static const maxRewardedTeacherBonusesPerDay = 5;
}
