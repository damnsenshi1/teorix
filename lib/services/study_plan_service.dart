import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../data/lesson_repository.dart';
import '../data/question_repository.dart';
import '../models/country_profile.dart';
import '../models/lesson.dart';
import 'app_settings_service.dart';
import 'local_progress_service.dart';

/// Çalışma döneminin evresi: önce öğren, sonra pekiştir, en son dene.
enum PlanPhase { learn, practice, exam, review }

/// Kullanıcının seçtikleri. Sınav tarihi ilerleme servisinde durur.
class StudyPlan {
  const StudyPlan({required this.minutes, required this.level, required this.start});

  /// Günde ayrılan süre: 5, 15 ya da 30 dakika.
  final int minutes;

  /// Seviye testindeki doğru sayısı; test yapılmadıysa -1.
  final int level;
  final DateTime start;

  int get questions => minutes <= 5 ? 10 : minutes <= 15 ? 20 : 35;
  int get lessonCap => minutes >= 30 ? 2 : 1;

  Map<String, dynamic> toJson() => {'minutes': minutes, 'level': level, 'start': start.toIso8601String()};
  static StudyPlan? fromJson(Object? v) {
    if (v is! Map) return null;
    final m = v['minutes'], s = DateTime.tryParse('${v['start']}');
    return m is! num || s == null ? null : StudyPlan(minutes: m.toInt(), level: v['level'] is num ? (v['level'] as num).toInt() : -1, start: s);
  }
}

class PlanDay {
  const PlanDay({required this.date, required this.phase, required this.questions, required this.lessons, required this.exam, this.isExamDay = false});
  final DateTime date;
  final PlanPhase phase;
  final int questions, lessons;
  final bool exam, isExamDay;
}

/// Bugünün görevleri ve ne kadarı bitti.
class Today {
  const Today({required this.day, required this.solved, required this.goal, required this.dailyDone, required this.lessonsDone, required this.examDone, this.nextLesson});
  final PlanDay day;
  final int solved, goal, lessonsDone;
  final bool dailyDone, examDone;
  final Lesson? nextLesson;
  bool get lessonDone => day.lessons == 0 || lessonsDone >= day.lessons;
  bool get goalDone => solved >= goal;
  bool get complete => dailyDone && goalDone && lessonDone && (!day.exam || examDone);
}

class StudyPlanService {
  StudyPlanService({LocalProgressService? progress}) : progress = progress ?? LocalProgressService();
  final LocalProgressService progress;
  static const _planKey = 'study_plan_v16', _dayKey = 'study_plan_day_v16';

  /// Tarih seçilmediyse plan bu uzunlukta hazırlanır.
  static const openLength = 28;

  static String _key(String k) => '${k}_${AppSettingsService.instance.countryId}';
  static DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Takvim günü farkı; saat ve yaz saati geçişi sonucu değiştirmez.
  static int daysBetween(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

  Future<StudyPlan?> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key(_planKey));
    if (raw == null) return null;
    try {
      return StudyPlan.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> save(StudyPlan p) async {
    await (await SharedPreferences.getInstance()).setString(_key(_planKey), jsonEncode(p.toJson()));
    await progress.setDailyGoal(p.questions);
  }

  /// Planın [today] gününden sınava kadar olan günleri; en çok [limit].
  static List<PlanDay> schedule({required StudyPlan plan, required DateTime today, DateTime? exam, required int lessonsLeft, int limit = 60}) {
    final t = dayOf(today), start = dayOf(plan.start);
    final end = exam != null && daysBetween(t, exam) >= 0 ? dayOf(exam) : DateTime(t.year, t.month, t.day + openLength - max(0, daysBetween(start, t)) % openLength);
    final left = daysBetween(t, end), whole = max(1, daysBetween(start.isAfter(t) ? t : start, end));
    final out = <PlanDay>[];
    var lessons = lessonsLeft;
    for (var i = 0; i < min(limit, left + 1); i++) {
      final toExam = left - i, date = DateTime(t.year, t.month, t.day + i);
      final fixed = exam != null && daysBetween(t, exam) >= 0;
      if (toExam == 0 && fixed) {
        out.add(PlanDay(date: date, phase: PlanPhase.review, questions: 10, lessons: 0, exam: false, isExamDay: true));
        break;
      }
      // Evreler kalan güne göre; dersler bitince pekiştirmeye erken geçilir.
      final share = toExam / whole;
      final phase = toExam <= 1 && fixed ? PlanPhase.review : share <= .22 || toExam <= 3 ? PlanPhase.exam : share <= .5 || lessons == 0 ? PlanPhase.practice : PlanPhase.learn;
      // Dersler son evreden önce bitecek hızda dağıtılır.
      final lessonDays = max(1, toExam - max(1, (whole * .22).ceil()));
      final n = phase == PlanPhase.review || lessons == 0 ? 0 : min(plan.lessonCap, phase == PlanPhase.exam ? 1 : (lessons / lessonDays).ceil());
      lessons -= n;
      final test = switch (phase) {
        PlanPhase.learn => i % 7 == 6,
        PlanPhase.practice => i % 3 == 2,
        PlanPhase.exam => i % 2 == 0,
        PlanPhase.review => false,
      };
      out.add(PlanDay(date: date, phase: phase, questions: plan.questions, lessons: n, exam: test));
    }
    return out;
  }

  /// Dersler sınava yetişmiyorsa günde kaç ders gerektiği; yetişiyorsa null.
  static int? catchUp(StudyPlan plan, List<PlanDay> days, int lessonsLeft) {
    final planned = days.fold<int>(0, (n, d) => n + d.lessons);
    if (lessonsLeft <= planned || days.isEmpty) return null;
    return (lessonsLeft / max(1, days.where((d) => !d.isExamDay).length)).ceil();
  }

  Future<Map<String, dynamic>> _dayRecord(int lessonsDone) async {
    final prefs = await SharedPreferences.getInstance(), now = dayOf(DateTime.now()).toIso8601String();
    try {
      final v = jsonDecode(prefs.getString(_key(_dayKey)) ?? 'null');
      if (v is Map && v['date'] == now) return Map<String, dynamic>.from(v);
    } catch (_) {}
    final fresh = {'date': now, 'lessons': lessonsDone, 'daily': false};
    await prefs.setString(_key(_dayKey), jsonEncode(fresh));
    return fresh;
  }

  /// "Bugün 5 dakika" bitti.
  Future<void> markDailyDone() async {
    final r = await _dayRecord((await progress.completedLessonIds()).length);
    r['daily'] = true;
    await (await SharedPreferences.getInstance()).setString(_key(_dayKey), jsonEncode(r));
  }

  Future<Today> today({CountryProfile? profile}) async {
    final active = profile ?? AppSettingsService.instance.country;
    final lessons = await LessonRepository().loadLessons(profile: active, localizePreviews: false);
    final done = await progress.completedLessonIds();
    // Sınavda en çok soru çıkan konu önce: ülke paketindeki konu ağırlığı.
    int rank(Lesson l) {
      final i = active.categories.indexWhere((c) => c.id == l.category);
      return i < 0 ? 0 : (active.categories[i].questionWeight ?? 0) * 100 - i;
    }

    final open = lessons.where((l) => !done.contains(l.id)).toList()..sort((a, b) => rank(a) != rank(b) ? rank(b).compareTo(rank(a)) : a.order.compareTo(b.order));
    final doneCount = lessons.length - open.length;
    final record = await _dayRecord(doneCount), before = (record['lessons'] as num?)?.toInt() ?? doneCount;
    final lessonsToday = max(0, doneCount - before);
    final plan = await load() ?? StudyPlan(minutes: 15, level: -1, start: DateTime.now());
    // Bugün biten ders, bugünün görevini değiştirmesin diye gün başındaki sayı kullanılır.
    final days = schedule(plan: plan, today: DateTime.now(), exam: await progress.examDate(), lessonsLeft: open.length + lessonsToday, limit: 1);
    return Today(
      day: days.first,
      solved: await progress.todaySolved(),
      goal: await progress.dailyGoal(),
      dailyDone: record['daily'] == true,
      lessonsDone: lessonsToday,
      examDone: await progress.todayExamCount() > 0,
      nextLesson: await _nextLesson(open),
    );
  }

  /// Sıradaki ders; zorlanılan konu varsa önce o konudan.
  Future<Lesson?> _nextLesson(List<Lesson> open) async {
    if (open.isEmpty) return null;
    final weak = weakest(await progress.categoryStats());
    for (final l in open) {
      if (l.category == weak) return l;
    }
    return open.first;
  }

  /// En az beş cevap verilmiş konulardan başarısı %70'in altındaki en zayıfı.
  static String? weakest(Map<String, Map<String, int>> stats) {
    String? key;
    var worst = .7;
    for (final e in stats.entries) {
      final c = e.value['correct'] ?? 0, n = c + (e.value['wrong'] ?? 0);
      if (n >= 5 && c / n < worst) {
        worst = c / n;
        key = e.key;
      }
    }
    return key;
  }

  /// "Bugün 5 dakika" için sorular: en çok üç eski yanlış, kalanı hiç görülmemiş
  /// ya da en eski çözülmüş sorular; zayıf konu öne alınır.
  Future<({List<String> ids, int wrongs})> dailySet({int count = 8, Random? random}) async {
    final r = random ?? Random();
    final all = await QuestionRepository().loadSeedQuestions();
    final known = {for (final q in all) q.id};
    final wrongs = (await progress.wrongIds()).where(known.contains).toList()..shuffle(r);
    final picked = wrongs.take(3).toList();
    final seen = await progress.answerDetails(), weak = weakest(await progress.categoryStats());
    final fresh = all.where((q) => !seen.containsKey(q.id) && !picked.contains(q.id)).toList()..shuffle(r);
    final first = fresh.where((q) => q.category == weak).take(2).toList();
    picked.addAll(first.map((q) => q.id));
    for (final q in fresh) {
      if (picked.length >= count) break;
      if (!picked.contains(q.id)) picked.add(q.id);
    }
    if (picked.length < count) {
      final old = all.where((q) => !picked.contains(q.id)).toList()..sort((a, b) => '${seen[a.id]?['updatedAt'] ?? ''}'.compareTo('${seen[b.id]?['updatedAt'] ?? ''}'));
      picked.addAll(old.take(count - picked.length).map((q) => q.id));
    }
    return (ids: picked, wrongs: min(3, wrongs.length));
  }

  /// Yolun ne kadarı bitti: dersler, farklı sorular ve geçilen denemeler.
  Future<double> roadProgress({CountryProfile? profile}) async {
    final active = profile ?? AppSettingsService.instance.country;
    final lessons = (await LessonRepository().loadLessons(profile: active, localizePreviews: false)).map((l) => l.id).toSet();
    final done = (await progress.completedLessonIds()).where(lessons.contains).length;
    final asked = (await progress.answerDetails()).length;
    final total = (await QuestionRepository().loadSeedQuestions(profile: active)).length;
    final passed = (await progress.examHistory()).where((e) => e['passed'] == true).length;
    return share(lessons: lessons.isEmpty ? 0 : done / lessons.length, questions: total == 0 ? 0 : asked / min(total, 300), exams: passed / 5);
  }

  static double share({required double lessons, required double questions, required double exams}) => min(1, lessons) * .5 + min(1, questions) * .3 + min(1, exams) * .2;
}
