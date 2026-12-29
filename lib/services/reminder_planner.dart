import '../models/lesson.dart';
import 'app_settings_service.dart';
import 'local_progress_service.dart';
import 'notification_service.dart';
import 'study_plan_service.dart';

class Reminder {
  const Reminder(this.at, this.title, this.body);
  final DateTime at;
  final String title, body;
}

/// Akıllı hatırlatıcı: önümüzdeki iki haftanın bildirimlerini kullanıcının
/// durumuna göre hazırlar. Uygulama her açıldığında ve her çalışmadan sonra
/// yenilenir; bugün çalışan kişiye bugün bildirim gitmez.
class ReminderPlanner {
  ReminderPlanner._();
  static const length = 14;

  static String _t(String l, String tr, String nl, String de, String en) => switch (l) { 'tr' => tr, 'nl' => nl, 'de' => de, _ => en };

  static List<Reminder> build({
    required DateTime now,
    required int hour,
    required int minute,
    required String locale,
    required int solvedToday,
    required int streak,
    required int wrongs,
    DateTime? exam,
    String? lesson,
  }) {
    final out = <Reminder>[], l = locale;
    for (var i = 0; i < length; i++) {
      final at = DateTime(now.year, now.month, now.day + i, hour, minute);
      if (!at.isAfter(now) || (i == 0 && solvedToday > 0)) continue;
      final left = exam == null ? null : StudyPlanService.daysBetween(at, exam);
      if (left != null && left < 0) break;
      // Bugün çalışılmadıysa seri yarına kadar sürmez.
      final alive = streak > 0 && (i == 0 || (i == 1 && solvedToday > 0));
      final (title, body) = left == 0
          ? (_t(l, 'Bugün sınav günün', 'Vandaag is je examen', 'Heute ist deine Prüfung', 'Today is your test day'), _t(l, 'Hazırlığını yaptın. Kimliğini unutma, başarılar!', 'Je bent voorbereid. Vergeet je identiteitsbewijs niet. Succes!', 'Du bist vorbereitet. Denk an deinen Ausweis. Viel Erfolg!', 'You prepared for this. Don’t forget your ID. Good luck!'))
          : left == 1
              ? (_t(l, 'Sınav yarın', 'Morgen is je examen', 'Morgen ist deine Prüfung', 'Your test is tomorrow'), _t(l, 'Yeni konuya başlama. Yanlışlarına bir kez daha bakıp erken yat.', 'Begin niet aan iets nieuws. Bekijk je fouten nog één keer en ga op tijd naar bed.', 'Fang nichts Neues an. Geh deine Fehler noch einmal durch und schlaf früh.', 'Don’t start anything new. Go over your mistakes once more and sleep early.'))
              : alive
                  ? (_t(l, '$streak günlük serin bugün bitmesin', 'Houd je reeks van $streak dagen vast', 'Halte deine Serie von $streak Tagen', 'Keep your $streak-day streak alive'), _t(l, '5 dakikalık çalışma yeter.', '5 minuten oefenen is genoeg.', '5 Minuten reichen.', 'Five minutes is enough.'))
                  : i >= 4 && i % 3 == 1
                      ? (_t(l, 'Yolun seni bekliyor', 'Je route wacht op je', 'Dein Weg wartet auf dich', 'Your road is waiting'), _t(l, 'Birkaç gündür ara verdin. Bugün 5 dakikayla kaldığın yerden devam et.', 'Je had een paar dagen pauze. Ga vandaag 5 minuten verder waar je was.', 'Du hattest ein paar Tage Pause. Mach heute 5 Minuten weiter.', 'You took a few days off. Pick up where you left off with five minutes today.'))
                      : wrongs > 0 && i.isEven
                          ? (_t(l, '$wrongs yanlışın tekrar bekliyor', wrongs == 1 ? '1 fout wacht op herhaling' : '$wrongs fouten wachten op herhaling', wrongs == 1 ? '1 Fehler wartet auf Wiederholung' : '$wrongs Fehler warten auf Wiederholung', wrongs == 1 ? '1 mistake is waiting for review' : '$wrongs mistakes are waiting for review'), _t(l, 'Bugünkü 5 dakikanın içine koydum.', 'Ze zitten in je 5 minuten van vandaag.', 'Sie stecken in deinen heutigen 5 Minuten.', 'They are part of today’s five minutes.'))
                          : lesson != null
                              ? (_t(l, 'Sıradaki ders hazır', 'Je volgende les staat klaar', 'Deine nächste Lektion ist bereit', 'Your next lesson is ready'), lesson)
                              : (_t(l, 'Bugün 5 dakika', 'Vandaag 5 minuten', 'Heute 5 Minuten', 'Today: 5 minutes'), _t(l, 'Kısa bir çalışma seni sınava yaklaştırır.', 'Een korte sessie brengt je dichter bij je examen.', 'Eine kurze Einheit bringt dich der Prüfung näher.', 'A short session takes you closer to your test.'));
      final days = left != null && left > 1 ? _t(l, 'Sınava $left gün var. ', 'Nog $left dagen tot je examen. ', 'Noch $left Tage bis zur Prüfung. ', '$left days until your test. ') : '';
      out.add(Reminder(at, title, '$days$body'));
    }
    return out;
  }

  static Future<void>? _running;

  /// Zamanlanmış bildirimleri baştan kurar. Kapalıysa hepsini siler.
  static Future<int> refresh() async {
    await _running;
    final job = _refresh();
    _running = job.then((_) {}, onError: (_) {});
    return job;
  }

  static Future<int> _refresh() async {
    final p = LocalProgressService(), n = NotificationService.instance;
    if (!await p.reminderEnabled()) {
      await n.cancelReminders();
      return 0;
    }
    Lesson? next;
    try {
      next = (await StudyPlanService(progress: p).today()).nextLesson;
    } catch (_) {
      // Ders bulunamazsa genel metin kullanılır.
    }
    final list = build(
      now: DateTime.now(),
      hour: await p.reminderHour(),
      minute: await p.reminderMinute(),
      locale: AppSettingsService.instance.locale,
      solvedToday: await p.todaySolved(),
      streak: await p.streak(),
      wrongs: (await p.wrongIds()).length,
      exam: await p.examDate(),
      lesson: next?.title,
    );
    return n.scheduleReminders(list);
  }
}
