import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teorix/app.dart';
import 'package:teorix/core/theme.dart';
import 'package:teorix/screens/question_session_screen.dart';
import 'package:teorix/services/ad_service.dart';
import 'package:teorix/services/app_settings_service.dart';
import 'package:teorix/services/fx.dart';
import 'package:teorix/services/study_plan_service.dart';

/// Yeni kullanıcının ve günlük çalışmanın baştan sona akışı.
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

  setUp(rootBundle.clear);

  testWidgets('ilk giriş baştan sona: tur, misafir, isim, ülke, plan, ana ekran', timeout: const Timeout(Duration(minutes: 3)), (t) async {
    phone(t);
    t.platformDispatcher.localeTestValue = const Locale('tr');
    SharedPreferences.setMockInitialValues({});
    await AppSettingsService.instance.initialize();
    await t.pumpWidget(const TeoriXApp());
    await settle(t);
    expect(find.text('Sınav yoluna hoş geldin'), findsOneWidget);
    for (final next in ['Yola çık', 'Devam et', 'Dururum', 'Devam et', 'Devam et', 'Devam et']) {
      await t.tap(find.text(next));
      await settle(t, 11);
    }
    await t.tap(find.text('Planımı kuralım'));
    await settle(t);
    await t.scrollUntilVisible(find.text('Misafir Olarak Devam Et'), 80);
    await t.tap(find.text('Misafir Olarak Devam Et'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'Zeynep');
    await t.tap(find.byType(FilledButton));
    await settle(t);
    await t.scrollUntilVisible(find.text('Devam Et'), 300, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Devam Et'));
    await settle(t);
    expect(find.text('Sınavın ne zaman?'), findsOneWidget);
    await t.tap(find.text('2 hafta içinde'));
    await settle(t, 2);
    await t.tap(find.text('Devam Et'));
    await settle(t, 3);
    await t.tap(find.text('30 dakika'));
    await settle(t, 2);
    await t.tap(find.text('Devam Et'));
    await settle(t, 3);
    await t.scrollUntilVisible(find.text('Hatırlatma'), 80, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Hatırlatma'));
    await settle(t, 2);
    await t.tap(find.text('Devam Et'));
    await settle(t, 3);
    expect(find.text('Nereden başlıyorsun?'), findsOneWidget);
    await t.tap(find.text('Testi geç, planı hazırla'));
    await settle(t);
    expect(find.text('Sana özel planın hazır'), findsOneWidget);
    await t.tap(find.text('Planımı başlat'));
    await settle(t);
    expect(find.text('Bugün 5 dakika'), findsOneWidget);
    expect(find.text('14 gün'), findsOneWidget);
    expect((await StudyPlanService().load())!.minutes, 30);
    await t.pumpWidget(const SizedBox());
    expect(t.takeException(), isNull);
  });

  testWidgets('Bugün 5 dakika: cevaplanır, sonuç çıkar, görev işlenir', (t) async {
    phone(t);
    SharedPreferences.setMockInitialValues(data('tr', 'tr'));
    await AppSettingsService.instance.initialize();
    final ids = (await t.runAsync(() => StudyPlanService().dailySet()))!.ids;
    await t.pumpWidget(MaterialApp(theme: buildTeoriXTheme(), home: QuestionSessionScreen(questionIds: ids, daily: true)));
    await settle(t);
    for (var i = 0; i < ids.length; i++) {
      await t.ensureVisible(find.text('A').first);
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.text('A').first);
      await settle(t, 4);
      await t.tap(find.byType(FilledButton).last);
      await settle(t, 3);
    }
    await settle(t);
    expect(find.text('Sonucu paylaş'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('study_plan_day_v16_tr'), contains('"daily":true'));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
