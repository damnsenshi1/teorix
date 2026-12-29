import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teorix/services/app_settings_service.dart';
import 'package:teorix/services/app_update_service.dart';
import 'package:teorix/services/local_progress_service.dart';
import 'package:teorix/services/reminder_planner.dart';
import 'package:teorix/services/study_plan_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final today = DateTime(2026, 12, 29, 10, 30);
  StudyPlan plan(int m, [DateTime? s]) => StudyPlan(minutes: m, level: 2, start: s ?? today);

  test('takvim günü farkı saate ve yaz saatine takılmaz', () {
    expect(StudyPlanService.daysBetween(DateTime(2027, 1, 5, 23, 59), DateTime(2027, 1, 5)), 0);
    expect(StudyPlanService.daysBetween(DateTime(2027, 1, 5, 23, 59), DateTime(2027, 1, 6)), 1);
    expect(StudyPlanService.daysBetween(DateTime(2027, 3, 27, 12), DateTime(2027, 3, 29)), 2);
  });

  test('plan sınav günü biter, evreler geri dönmez, dersler aşılmaz', () {
    for (final (len, minutes, lessons) in [(1, 5, 69), (3, 15, 40), (7, 30, 69), (12, 15, 5), (30, 30, 32), (59, 5, 43), (45, 30, 0)]) {
      final d = StudyPlanService.schedule(plan: plan(minutes), today: today, exam: DateTime(2026, 12, 29 + len), lessonsLeft: lessons);
      expect(d.length, len + 1);
      expect(d.last.isExamDay, isTrue);
      expect(d.where((x) => x.isExamDay).length, 1);
      expect(d.fold<int>(0, (n, x) => n + x.lessons), lessThanOrEqualTo(lessons));
      for (var i = 1; i < d.length; i++) {
        expect(d[i].phase.index, greaterThanOrEqualTo(d[i - 1].phase.index), reason: '$len gün, $i. gün');
        expect(StudyPlanService.daysBetween(d[i - 1].date, d[i].date), 1);
      }
      expect(d.every((x) => x.lessons <= plan(minutes).lessonCap), isTrue);
    }
  });

  test('yeterli süre varsa bütün dersler sınavdan önce biter, yoksa uyarı verir', () {
    final long = StudyPlanService.schedule(plan: plan(30), today: today, exam: DateTime(2027, 2, 25), lessonsLeft: 69);
    expect(long.fold<int>(0, (n, x) => n + x.lessons), 69);
    expect(StudyPlanService.catchUp(plan(30), long, 69), isNull);
    final short = StudyPlanService.schedule(plan: plan(15), today: today, exam: DateTime(2027, 1, 5), lessonsLeft: 69);
    expect(StudyPlanService.catchUp(plan(15), short, 69), 10);
  });

  test('sınav bugünse, geçmişse ve tarih yoksa plan yine oluşur', () {
    expect(StudyPlanService.schedule(plan: plan(15), today: today, exam: DateTime(2026, 12, 29), lessonsLeft: 9).single.isExamDay, isTrue);
    final past = StudyPlanService.schedule(plan: plan(15, DateTime(2026, 11, 1)), today: today, exam: DateTime(2026, 12, 1), lessonsLeft: 9);
    expect(past, isNotEmpty);
    expect(past.any((d) => d.isExamDay), isFalse);
    for (var i = 0; i < 90; i++) {
      final open = StudyPlanService.schedule(plan: plan(5), today: DateTime(2026, 12, 29 + i), lessonsLeft: 30);
      expect(open, isNotEmpty);
      expect(open.length, lessThanOrEqualTo(StudyPlanService.openLength + 1));
    }
  });

  test('yol yüzdesi 0 ile 1 arasında kalır', () {
    expect(StudyPlanService.share(lessons: 0, questions: 0, exams: 0), 0);
    expect(StudyPlanService.share(lessons: 9, questions: 9, exams: 9), closeTo(1, 1e-9));
  });

  test('bugünün soruları: en çok üç yanlış, tekrarsız sekiz soru, her ülkede', () async {
    for (final c in ['tr', 'nl', 'de', 'us_ca', 'gb']) {
      SharedPreferences.setMockInitialValues({'app_country_v11': c, 'app_onboarding_v11': true});
      await AppSettingsService.instance.initialize();
      final s = StudyPlanService(), first = await s.dailySet();
      expect(first.ids.toSet().length, 8, reason: c);
      expect(first.wrongs, 0);
      for (final id in first.ids.take(5)) {
        await s.progress.markAnswer(id, false, selectedIndex: 0, correctIndex: 1);
      }
      final second = await s.dailySet();
      expect(second.wrongs, 3);
      expect(second.ids.where(first.ids.take(5).contains).length, 3, reason: c);
      expect(second.ids.toSet().length, 8);
    }
  });

  test('ders bitince görev tamam olur, gün başındaki sayı korunur; plan yedekle taşınır', () async {
    SharedPreferences.setMockInitialValues({'app_onboarding_v11': true});
    await AppSettingsService.instance.initialize();
    final s = StudyPlanService(), p = LocalProgressService();
    await s.save(StudyPlan(minutes: 30, level: 4, start: DateTime.now()));
    expect(await p.dailyGoal(), 35);
    var t = await s.today();
    expect(t.day.lessons, greaterThan(0));
    expect(t.lessonDone, isFalse);
    for (var i = 0; i < t.day.lessons; i++) {
      await p.setLessonCompleted((await s.today()).nextLesson!.id, true);
    }
    final after = await s.today();
    expect(after.day.lessons, t.day.lessons);
    expect(after.lessonDone, isTrue);
    await s.markDailyDone();
    expect((await s.today()).dailyDone, isTrue);

    final backup = await p.exportSnapshot();
    SharedPreferences.setMockInitialValues({'app_onboarding_v11': true});
    await AppSettingsService.instance.initialize();
    expect(await s.load(), isNull);
    await p.importSnapshot(backup);
    expect((await s.load())!.minutes, 30);
  });

  group('akıllı hatırlatıcı', () {
    List<Reminder> make({int solved = 0, int streak = 0, int wrongs = 0, DateTime? exam, String? lesson, String l = 'tr', int hour = 19}) =>
        ReminderPlanner.build(now: today, hour: hour, minute: 0, locale: l, solvedToday: solved, streak: streak, wrongs: wrongs, exam: exam, lesson: lesson);

    test('geçmiş saate bildirim kurulmaz, bugün çalışana bugün gelmez', () {
      expect(make().first.at, DateTime(2026, 12, 29, 19));
      expect(make(hour: 9).first.at, DateTime(2026, 12, 30, 9));
      expect(make(solved: 5).first.at, DateTime(2026, 12, 30, 19));
      expect(make().length, 14);
    });

    test('metin duruma göre değişir ve sınavdan sonra susar', () {
      final r = make(streak: 6, wrongs: 4, exam: DateTime(2027, 1, 3), lesson: 'Karayolu ve bölümleri');
      expect(r.length, 6);
      expect(r.first.title, contains('6 günlük seri'));
      expect(r[2].title, contains('4 yanlış'));
      expect(r[4].title, 'Sınav yarın');
      expect(r.last.title, 'Bugün sınav günün');
      expect(r.map((x) => x.title).toSet().length, greaterThan(3));
      expect(r[1].body, contains('Sınava 4 gün var'));
    });

    test('dört dilde de dolu metin üretir', () {
      for (final l in ['tr', 'nl', 'de', 'en']) {
        for (final r in make(l: l, streak: 2, wrongs: 1, solved: 3, exam: DateTime(2027, 1, 8))) {
          expect(r.title.trim(), isNotEmpty);
          expect(r.body.trim(), isNotEmpty);
        }
      }
    });
  });

  test('GitHub yayınlarından en yeni APK seçilir, yabancı adres kabul edilmez', () {
    Map<String, Object> r(String tag, String url, {bool draft = false}) => {'tag_name': tag, 'draft': draft, 'assets': [{'browser_download_url': url}]};
    const ok = 'https://github.com/damnsenshi1/teorix/releases/download/x/TeoriX.apk';
    final best = AppUpdateService.newestGithubRelease([r('v1.5.1-28', ok), r('v1.6.0-29', ok), r('v9.0.0-99', ok, draft: true), r('v8.0.0-88', 'https://ornek.com/a.apk'), r('v7.0.0-77', 'https://github.com/damnsenshi1/teorix/x-Play.aab'), r('beta', ok)], title: 't');
    expect(best!.versionCode, 29);
    expect(best.versionName, '1.6.0');
    expect(AppUpdateService.newestGithubRelease({'message': 'rate limit'}, title: 't'), isNull);
  });

  test('güncellemeyle gelen kullanıcı ilk giriş adımlarına dönmez, tur bir kez önerilir', () async {
    SharedPreferences.setMockInitialValues({'app_onboarding_v11': true, 'profile_name_v4': 'Ali', 'account_choice_v122': true});
    final s = AppSettingsService.instance;
    await s.initialize();
    expect((s.tourSeen, s.planAsked, s.offerTour), (true, true, true));
    await s.dismissTourCard();
    await s.initialize();
    expect((s.planAsked, s.offerTour), (true, false));
    SharedPreferences.setMockInitialValues({});
    await s.initialize();
    expect((s.tourSeen, s.planAsked, s.offerTour), (false, false, false));
  });
}
