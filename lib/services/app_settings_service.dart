import 'package:flutter/widgets.dart' show ChangeNotifier, WidgetsBinding;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/country_profile.dart';

class AppSettingsService extends ChangeNotifier {
  AppSettingsService._();
  static final instance = AppSettingsService._();

  static const _countryKey = 'app_country_v11';
  static const _localeKey = 'app_locale_v12';
  static const _contentLocaleKey = 'content_locale_v12';
  static const _onboardingKey = 'app_onboarding_v11';
  static const _profileNameKey = 'profile_name_v4';
  static const _accountChoiceKey = 'account_choice_v122';
  static const _tourKey = 'tour_seen_v16';
  static const _planKey = 'plan_asked_v16';
  static const _soundsKey = 'fx_sounds_v16';
  static const _hapticsKey = 'fx_haptics_v16';
  static const _introKey = 'fx_intro_v16';
  static const _tourCardKey = 'tour_card_v16';

  String _countryId = 'tr';
  String _locale = 'tr';
  String _contentLocale = 'tr';
  bool _onboardingComplete = false;
  bool _accountChoiceComplete = false;
  String _profileName = '';
  bool _tourSeen = false, _planAsked = false, _sounds = true, _haptics = true, _intro = true, _tourCard = false;

  /// İlk açılış turu izlendi ya da geçildi mi?
  bool get tourSeen => _tourSeen;

  /// Çalışma planı ilk girişte soruldu mu?
  bool get planAsked => _planAsked;

  /// Turu hiç görmemiş eski kullanıcıya ana ekranda bir kez önerilir.
  bool get offerTour => _tourCard;
  bool get sounds => _sounds;
  bool get haptics => _haptics;
  bool get intro => _intro;

  String get countryId => _countryId;
  String get locale => _locale;
  String get contentLocale => _contentLocale;
  bool get onboardingComplete => _onboardingComplete;
  bool get accountChoiceComplete => _accountChoiceComplete;
  String get profileName => _profileName;
  CountryProfile get country => CountryCatalog.byId(_countryId);

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    _countryId = prefs.getString(_countryKey) ?? 'tr';
    final profile = CountryCatalog.byId(_countryId);
    _locale = prefs.getString(_localeKey) ?? profile.primaryLocale;
    _contentLocale = prefs.getString(_contentLocaleKey) ?? profile.primaryLocale;
    if (!profile.supportedLocales.contains(_contentLocale)) _contentLocale = profile.primaryLocale;
    _onboardingComplete = prefs.getBool(_onboardingKey) ?? false;
    _accountChoiceComplete = prefs.getBool(_accountChoiceKey) ?? false;
    // Güncellemeyle gelen kullanıcı ilk giriş adımlarına geri döndürülmez.
    _tourSeen = prefs.getBool(_tourKey) ?? _onboardingComplete;
    _planAsked = prefs.getBool(_planKey) ?? _onboardingComplete;
    if (prefs.getBool(_planKey) == null && _onboardingComplete) {
      await prefs.setBool(_planKey, true);
      await prefs.setBool(_tourCardKey, true);
    }
    _tourCard = prefs.getBool(_tourCardKey) ?? false;
    _sounds = prefs.getBool(_soundsKey) ?? true;
    _haptics = prefs.getBool(_hapticsKey) ?? true;
    _intro = prefs.getBool(_introKey) ?? true;
    // Hiç kurulum yapılmamışsa uygulama telefonun diliyle başlar.
    if (!_onboardingComplete && prefs.getString(_localeKey) == null) {
      final device = WidgetsBinding.instance.platformDispatcher.locale, phone = device.languageCode;
      if (prefs.getString(_countryKey) == null) {
        // Ülke de telefonun bölgesinden önerilir; ülke ekranında değiştirilebilir.
        _countryId = switch (device.countryCode) { 'NL' => 'nl', 'DE' => 'de', 'GB' => 'gb', 'US' => 'us_ca', _ => 'tr' };
        _contentLocale = country.primaryLocale;
      }
      _locale = country.supportedLocales.contains(phone) ? phone : 'en';
    }
    final savedName = (prefs.getString(_profileNameKey) ?? '').trim();
    _profileName = savedName == 'Senshi' ? '' : savedName;
  }

  Future<void> setCountry(String id, {bool resetLocaleToPrimary = true}) async {
    final profile = CountryCatalog.byId(id);
    _countryId = profile.id;
    if (resetLocaleToPrimary) {
      _locale = profile.primaryLocale;
      _contentLocale = profile.primaryLocale;
    } else if (!profile.supportedLocales.contains(_contentLocale)) {
      _contentLocale = profile.primaryLocale;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_countryKey, _countryId);
    await prefs.setString(_localeKey, _locale);
    await prefs.setString(_contentLocaleKey, _contentLocale);
    notifyListeners();
  }

  Future<void> setLocale(String locale) async {
    _locale = locale;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_localeKey, locale);
    notifyListeners();
  }

  Future<void> setContentLocale(String locale) async {
    final profile = country;
    _contentLocale = profile.supportedLocales.contains(locale) ? locale : profile.primaryLocale;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_contentLocaleKey, _contentLocale);
    notifyListeners();
  }


  Future<void> setProfileName(String value) async {
    _profileName = value.trim();
    final prefs = await SharedPreferences.getInstance();
    if (_profileName.isEmpty) {
      await prefs.remove(_profileNameKey);
    } else {
      await prefs.setString(_profileNameKey, _profileName);
    }
    notifyListeners();
  }

  Future<void> completeAccountChoice() async {
    _accountChoiceComplete = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_accountChoiceKey, true);
    notifyListeners();
  }

  Future<void> _flag(String key, bool value) async {
    await (await SharedPreferences.getInstance()).setBool(key, value);
    notifyListeners();
  }

  Future<void> completeTour() {
    _tourSeen = true;
    return _flag(_tourKey, true);
  }

  Future<void> completePlan() {
    _planAsked = true;
    return _flag(_planKey, true);
  }

  Future<void> dismissTourCard() {
    _tourCard = false;
    return _flag(_tourCardKey, false);
  }

  Future<void> setSounds(bool v) {
    _sounds = v;
    return _flag(_soundsKey, v);
  }

  Future<void> setHaptics(bool v) {
    _haptics = v;
    return _flag(_hapticsKey, v);
  }

  Future<void> setIntro(bool v) {
    _intro = v;
    return _flag(_introKey, v);
  }

  Future<void> completeOnboarding() async {
    _onboardingComplete = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingKey, true);
    notifyListeners();
  }
}
