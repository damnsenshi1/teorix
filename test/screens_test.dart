import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teorix/core/theme.dart';
import 'package:teorix/data/question_repository.dart';
import 'package:teorix/models/country_profile.dart';
import 'package:teorix/models/question.dart';
import 'package:teorix/screens/account_screen.dart';
import 'package:teorix/screens/auth_choice_screen.dart';
import 'package:teorix/screens/country_language_screen.dart';
import 'package:teorix/screens/exam_gate_screen.dart';
import 'package:teorix/screens/exam_plan_screen.dart';
import 'package:teorix/screens/home_shell.dart';
import 'package:teorix/screens/notifications_screen.dart';
import 'package:teorix/screens/plan_setup_screen.dart';
import 'package:teorix/screens/preferences_screen.dart';
import 'package:teorix/screens/profile_name_screen.dart';
import 'package:teorix/screens/profile_screen.dart';
import 'package:teorix/screens/question_session_screen.dart';
import 'package:teorix/screens/reminder_screen.dart';
import 'package:teorix/screens/stats_screen.dart';
import 'package:teorix/screens/store_screen.dart';
import 'package:teorix/screens/study_screen.dart';
import 'package:teorix/screens/tour_screen.dart';
import 'package:teorix/screens/traffic_sign_game_screen.dart';
import 'package:teorix/screens/traffic_signs_screen.dart';
import 'package:teorix/screens/wrongs_screen.dart';
import 'package:teorix/services/ad_service.dart';
import 'package:teorix/services/app_settings_service.dart';
import 'package:teorix/services/fx.dart';

/// Her ekran beş ülkede ve dört dilde küçük telefonda (360x640) taşmadan açılır.
void main() {
  setUpAll(() async {
    Fx.enabled = false;
    AdService.enabled = false;
    final loader = FontLoader('Overpass');
    for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold', 'Black']) {
      loader.addFont(rootBundle.load('assets/fonts/Overpass-$w.ttf'));
    }
    await loader.load();
  });

  Future<void> settle(WidgetTester t, [int n = 6]) async {
    for (var i = 0; i < n; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await t.pump(const Duration(milliseconds: 220));
    }
  }

  void phone(WidgetTester t, {double text = 1}) {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 640);
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
  }

  final d = DateTime.now();
  Map<String, Object> data(String c, String l) => {
        'app_country_v11': c,
        'app_locale_v12': l,
        'content_locale_v12': l,
        'app_onboarding_v11': true,
        'profile_name_v4': 'Maximiliane-Alexandra',
        'account_choice_v122': true,
        'exam_date_v4_$c': DateTime(d.year, d.month, d.day + 12).toIso8601String(),
        'correct_count_$c': 1284,
        'wrong_count_$c': 321,
        'study_plan_v16_$c': jsonEncode({'minutes': 30, 'level': 3, 'start': DateTime(d.year, d.month, d.day - 3).toIso8601String()}),
      };

  // Her ülkeden resimli birkaç soru.
  late Map<String, List<Question>> questions;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    questions = {for (final p in CountryCatalog.all) p.id: await QuestionRepository().loadSeedQuestions(profile: p)};
  });
  List<String> visualIds(String tag) => [for (final q in questions[AppSettingsService.instance.country.id]!) if (q.tags.contains(tag)) q.id].take(3).toList();

  final screens = <String, Widget Function()>{
    'tur': () => const TourScreen(onboarding: true),
    'ana ekran': () => const HomeShell(),
    'dersler': () => const Scaffold(body: StudyScreen(embedded: true)),
    'denemeler': () => const Scaffold(body: ExamGateScreen(embedded: true)),
    'istatistik': () => const Scaffold(body: StatsScreen(embedded: true)),
    'profil': () => const Scaffold(body: ProfileScreen()),
    'ayarlar': () => const PreferencesScreen(),
    'mağaza': () => const StoreScreen(),
    'hesap': () => const AccountScreen(),
    'hesap seçimi': () => const AuthChoiceScreen(),
    'isim': () => const ProfileNameScreen(onboarding: true),
    'ülke': () => const CountryLanguageScreen(onboarding: true),
    'plan kurma': () => const PlanSetupScreen(onboarding: true),
    'sınav planı': () => const ExamPlanScreen(),
    'hatırlatıcı': () => const ReminderScreen(),
    'bildirimler': () => const NotificationsScreen(),
    'yanlışlar': () => const WrongsScreen(),
    'levhalar': () => const TrafficSignsScreen(),
    'levha oyunu': () => const TrafficSignGameScreen(),
    'levha sorusu': () => QuestionSessionScreen(questionIds: visualIds('levha')),
    'kavşak sorusu': () => QuestionSessionScreen(questionIds: visualIds('kavsak')),
    'soru': () => const QuestionSessionScreen(questionCount: 8, daily: true),
  };

  for (final (c, scale) in [('tr', 1.0), ('nl', 1.0), ('de', 1.0), ('gb', 1.0), ('us_ca', 1.0), ('tr', 1.3), ('de', 1.3)]) {
    testWidgets('$c ekranları taşmaz (yazı x$scale)', timeout: const Timeout(Duration(minutes: 8)), (t) async {
      phone(t, text: scale);
      for (final l in ['tr', 'nl', 'de', 'en']) {
        SharedPreferences.setMockInitialValues(data(c, l));
        await AppSettingsService.instance.initialize();
        for (final e in screens.entries) {
          await t.pumpWidget(const SizedBox());
          await t.pumpWidget(MaterialApp(theme: buildTeoriXTheme(), home: e.value()));
          await settle(t);
          for (final list in find.byType(ListView).evaluate().take(1).toList()) {
            for (var i = 0; i < 6; i++) {
              await t.drag(find.byWidget(list.widget), const Offset(0, -520), warnIfMissed: false);
              await t.pump(const Duration(milliseconds: 60));
            }
          }
          expect(t.takeException(), isNull, reason: '${e.key}, ülke $c, dil $l');
        }
      }
      await t.pumpWidget(const SizedBox());
    });
  }
}
