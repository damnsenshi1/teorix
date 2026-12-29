import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_localizations.dart';
import '../core/theme.dart';
import '../data/lesson_repository.dart';
import '../data/question_repository.dart';
import '../models/question.dart';
import '../services/app_settings_service.dart';
import '../services/fx.dart';
import '../services/local_progress_service.dart';
import '../services/notification_service.dart';
import '../services/reminder_planner.dart';
import '../services/study_plan_service.dart';
import '../widgets/plan_view.dart';
import '../widgets/tx_widgets.dart';

/// Kişisel plan: sınav tarihi, günlük süre, hatırlatma saati, beş soruluk seviye testi.
class PlanSetupScreen extends StatefulWidget {
  const PlanSetupScreen({super.key, this.onboarding = false});
  final bool onboarding;
  @override
  State<PlanSetupScreen> createState() => _PlanSetupScreenState();
}

enum _Step { date, minutes, reminder, level, result }

class _PlanSetupScreenState extends State<PlanSetupScreen> {
  final progress = LocalProgressService();
  final service = StudyPlanService();
  _Step step = _Step.date;
  DateTime? exam;
  int _preset = -1;
  int minutes = 15;
  bool remind = true;
  TimeOfDay time = const TimeOfDay(hour: 19, minute: 0);
  List<Question> questions = [];
  int asked = 0, correct = 0, answered = 0;
  int? chosen;
  bool busy = false;
  List<PlanDay> days = [];
  int lessonsLeft = 0;

  String _t(String tr, String nl, String de, String en) => TxText.pick(tr, nl, de, en);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final d = await progress.examDate(), old = await service.load();
    final hour = await progress.reminderHour(), minute = await progress.reminderMinute(), on = await progress.reminderEnabled();
    if (!mounted) return;
    setState(() {
      if (d != null && StudyPlanService.daysBetween(DateTime.now(), d) >= 0) {
        exam = d;
        _preset = -2;
      }
      if (old != null) minutes = old.minutes;
      time = TimeOfDay(hour: hour, minute: minute);
      if (!widget.onboarding) remind = on;
    });
    // Her konudan bir soru gelecek şekilde beş kolay ya da orta soru.
    final all = await QuestionRepository().loadSeedQuestions();
    final pool = all.where((q) => q.difficulty != 'hard' && q.text.length < 200).toList()..shuffle();
    final picked = <Question>[];
    for (final c in AppSettingsService.instance.country.categories) {
      final q = pool.where((q) => q.category == c.id).firstOrNull;
      if (q != null && picked.length < 5) picked.add(q);
    }
    picked.addAll(pool.where((q) => !picked.contains(q)).take(5 - picked.length));
    final local = await QuestionRepository().localizeQuestions(picked);
    if (mounted) setState(() => questions = local);
  }

  void _pickPreset(int i, int? days) {
    final n = DateTime.now();
    Fx.tap();
    setState(() {
      _preset = i;
      exam = days == null ? null : DateTime(n.year, n.month, n.day + days);
    });
  }

  Future<void> _calendar() async {
    final n = DateTime.now();
    final d = await showDatePicker(context: context, firstDate: DateTime(n.year, n.month, n.day), lastDate: DateTime(n.year + 2), initialDate: exam ?? DateTime(n.year, n.month, n.day + 14));
    if (d != null && mounted) {
      setState(() {
        exam = d;
        _preset = -2;
      });
    }
  }

  Future<void> _next() async {
    Fx.tap();
    switch (step) {
      case _Step.date:
        setState(() => step = _Step.minutes);
      case _Step.minutes:
        setState(() => step = _Step.reminder);
      case _Step.reminder:
        setState(() => step = _Step.level);
      case _Step.level:
        await _build();
      case _Step.result:
        await _finish();
    }
  }

  void _back() {
    if (step == _Step.date || step == _Step.result) return;
    setState(() => step = _Step.values[step.index - 1]);
  }

  Future<void> _answer(int i) async {
    if (chosen != null) return;
    final q = questions[asked], ok = i == q.correctIndex;
    setState(() => chosen = i);
    ok ? Fx.correct() : Fx.wrong();
    answered++;
    if (ok) correct++;
    await progress.markAnswer(q.id, ok, category: q.category, lessonId: q.lessonId, selectedIndex: i, correctIndex: q.correctIndex);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    if (asked == questions.length - 1) return _build();
    setState(() {
      asked++;
      chosen = null;
    });
  }

  Future<void> _build() async {
    if (busy) return;
    setState(() => busy = true);
    final plan = StudyPlan(minutes: minutes, level: answered == 0 ? -1 : correct, start: DateTime.now());
    await progress.setExamDate(exam);
    await service.save(plan);
    final lessons = await LessonRepository().loadLessons(localizePreviews: false), done = await progress.completedLessonIds();
    lessonsLeft = lessons.where((l) => !done.contains(l.id)).length;
    days = StudyPlanService.schedule(plan: plan, today: DateTime.now(), exam: exam, lessonsLeft: lessonsLeft);
    // İzin istenir; verilmezse hatırlatıcı açık görünmez.
    final on = remind && await NotificationService.instance.requestPermission();
    await progress.setReminder(enabled: on, hour: time.hour, minute: time.minute);
    try {
      await ReminderPlanner.refresh();
    } catch (e) {
      debugPrint('Hatırlatıcı kurulamadı: $e');
    }
    if (!mounted) return;
    setState(() {
      remind = on;
      busy = false;
      step = _Step.result;
    });
    Fx.win();
  }

  Future<void> _finish() async {
    await AppSettingsService.instance.completePlan();
    if (!widget.onboarding && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !widget.onboarding && (step == _Step.date || step == _Step.result),
        onPopInvokedWithResult: (done, _) {
          if (!done) _back();
        },
        child: Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            leading: step == _Step.result || (widget.onboarding && step == _Step.date) ? null : IconButton(onPressed: step == _Step.date ? () => Navigator.pop(context) : _back, icon: const Icon(Icons.arrow_back_rounded), tooltip: _t('Geri', 'Terug', 'Zurück', 'Back')),
            title: Row(children: [
              for (var i = 0; i < _Step.values.length; i++)
                Expanded(child: AnimatedContainer(duration: const Duration(milliseconds: 250), height: 5, margin: const EdgeInsets.only(right: 5), decoration: BoxDecoration(color: i <= step.index ? TxColors.red : Colors.white12, borderRadius: BorderRadius.circular(3)))),
            ]),
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(children: [
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 240),
                      child: ListView(key: ValueKey('$step$asked'), padding: const EdgeInsets.fromLTRB(20, 12, 20, 20), children: _body()),
                    ),
                  ),
                  if (step != _Step.level || busy || questions.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: busy || (step == _Step.date && _preset == -1) ? null : _next,
                          child: busy
                              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                              : Text(step == _Step.result ? _t('Planımı başlat', 'Start mijn plan', 'Plan starten', 'Start my plan') : TxText.t('continue')),
                        ),
                      ),
                    )
                  else
                    TextButton(onPressed: _build, child: Text(_t('Testi geç, planı hazırla', 'Test overslaan en plan maken', 'Test überspringen, Plan erstellen', 'Skip the check and build my plan'))),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _head(String title, String body) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 27, height: 1.15, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Text(body, style: const TextStyle(fontSize: 15.5, height: 1.4, color: TxColors.muted)),
        ]),
      );

  List<Widget> _body() {
    switch (step) {
      case _Step.date:
        return [
          _head(_t('Sınavın ne zaman?', 'Wanneer is je examen?', 'Wann ist deine Prüfung?', 'When is your test?'), _t('Dersleri ve soruları o güne göre paylaştıracağım.', 'Ik verdeel de lessen en vragen over de dagen tot dan.', 'Ich verteile Lektionen und Fragen bis zu diesem Tag.', 'I’ll spread the lessons and questions up to that day.')),
          for (final (i, d, label) in [
            (0, 7, _t('1 hafta içinde', 'Binnen 1 week', 'In 1 Woche', 'Within 1 week')),
            (1, 14, _t('2 hafta içinde', 'Binnen 2 weken', 'In 2 Wochen', 'Within 2 weeks')),
            (2, 30, _t('1 ay içinde', 'Binnen 1 maand', 'In 1 Monat', 'Within 1 month')),
          ])
            TxChoice(title: label, selected: _preset == i, onTap: () => _pickPreset(i, d)),
          TxChoice(title: _t('Tarihi biliyorum', 'Ik weet de datum', 'Ich kenne das Datum', 'I know the date'), subtitle: _preset == -2 && exam != null ? planDate(exam!) : _t('Takvimden seç', 'Kies in de kalender', 'Im Kalender wählen', 'Pick it on the calendar'), selected: _preset == -2, onTap: _calendar),
          TxChoice(title: _t('Henüz belli değil', 'Nog niet bekend', 'Steht noch nicht fest', 'Not set yet'), subtitle: _t('Dört haftalık bir planla başlarız.', 'We beginnen met een plan van vier weken.', 'Wir starten mit einem Vier-Wochen-Plan.', 'We’ll start with a four-week plan.'), selected: _preset == 3, onTap: () => _pickPreset(3, null)),
        ];
      case _Step.minutes:
        return [
          _head(_t('Günde ne kadar ayırabilirsin?', 'Hoeveel tijd heb je per dag?', 'Wie viel Zeit hast du am Tag?', 'How much time do you have a day?'), _t('Az ama her gün, çok ama arada birden iyidir.', 'Elke dag een beetje werkt beter dan af en toe veel.', 'Täglich ein wenig ist besser als selten viel.', 'A little every day beats a lot once in a while.')),
          for (final m in const [5, 15, 30])
            TxChoice(
              icon: m == 5 ? Icons.bolt_rounded : m == 15 ? Icons.schedule_rounded : Icons.local_fire_department_rounded,
              title: _t('$m dakika', '$m minuten', '$m Minuten', '$m minutes'),
              subtitle: () {
                final q = StudyPlan(minutes: m, level: -1, start: DateTime.now()).questions;
                return _t('Günde $q soru${m > 5 ? ' ve ders' : ''}', '$q vragen per dag${m > 5 ? ' plus les' : ''}', '$q Fragen am Tag${m > 5 ? ' und Lektion' : ''}', '$q questions a day${m > 5 ? ' plus a lesson' : ''}');
              }(),
              selected: minutes == m,
              onTap: () => setState(() => minutes = m),
            ),
        ];
      case _Step.reminder:
        return [
          _head(_t('Seni kaçta çağırayım?', 'Hoe laat zal ik je roepen?', 'Wann soll ich dich erinnern?', 'When should I remind you?'), _t('Çalıştığın gün bildirim gelmez. Sadece unuttuğunda haber veririm.', 'Op dagen dat je al geoefend hebt, krijg je geen melding.', 'An Tagen, an denen du gelernt hast, kommt keine Mitteilung.', 'You get no notification on days you already studied.')),
          for (final (h, label, icon) in [
            (8, _t('Sabah', 'Ochtend', 'Morgens', 'Morning'), Icons.wb_twilight_rounded),
            (13, _t('Öğlen', 'Middag', 'Mittags', 'Midday'), Icons.wb_sunny_rounded),
            (19, _t('Akşam', 'Avond', 'Abends', 'Evening'), Icons.nights_stay_rounded),
          ])
            TxChoice(icon: icon, title: label, subtitle: '${h.toString().padLeft(2, '0')}:00', selected: remind && time.hour == h && time.minute == 0, onTap: () => setState(() {
              remind = true;
              time = TimeOfDay(hour: h, minute: 0);
            })),
          TxChoice(
            icon: Icons.more_time_rounded,
            title: _t('Başka bir saat', 'Een andere tijd', 'Andere Uhrzeit', 'Another time'),
            subtitle: remind && !(time.minute == 0 && const [8, 13, 19].contains(time.hour)) ? '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}' : null,
            selected: remind && !(time.minute == 0 && const [8, 13, 19].contains(time.hour)),
            onTap: () async {
              final v = await showTimePicker(context: context, initialTime: time);
              if (v != null && mounted) {
                setState(() {
                  remind = true;
                  time = v;
                });
              }
            },
          ),
          TxChoice(icon: Icons.notifications_off_outlined, title: _t('Hatırlatma', 'Niet herinneren', 'Nicht erinnern', 'Don’t remind me'), selected: !remind, onTap: () => setState(() => remind = false)),
        ];
      case _Step.level:
        if (questions.isEmpty) return [const Padding(padding: EdgeInsets.only(top: 80), child: Center(child: CircularProgressIndicator()))];
        final q = questions[asked];
        return [
          _head(_t('Nereden başlıyorsun?', 'Waar begin je?', 'Wo stehst du?', 'Where do you start?'), _t('${questions.length} kısa soru. Bilmemen sorun değil, yanlışların plana eklenir. ${asked + 1} / ${questions.length}', '${questions.length} korte vragen. Fout is niet erg, je fouten komen in het plan. ${asked + 1} / ${questions.length}', '${questions.length} kurze Fragen. Fehler sind okay, sie kommen in den Plan. ${asked + 1} / ${questions.length}', '${questions.length} short questions. Mistakes are fine, they go into your plan. ${asked + 1} / ${questions.length}')),
          Text(q.text, style: const TextStyle(fontSize: 19, height: 1.35, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          for (var i = 0; i < q.options.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: chosen == null ? TxColors.surface : i == q.correctIndex ? const Color(0xFF0B2A22) : i == chosen ? const Color(0xFF2A1117) : TxColors.surface,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: chosen == null ? Colors.white12 : i == q.correctIndex ? TxColors.green : i == chosen ? TxColors.red : Colors.white12, width: 1.4)),
                clipBehavior: Clip.antiAlias,
                child: InkWell(onTap: chosen == null ? () => _answer(i) : null, child: Padding(padding: const EdgeInsets.all(16), child: Text(q.options[i], style: const TextStyle(fontSize: 16, height: 1.35)))),
              ),
            ),
        ];
      case _Step.result:
        final n = exam == null ? null : StudyPlanService.daysBetween(DateTime.now(), exam!), rush = StudyPlanService.catchUp(StudyPlan(minutes: minutes, level: -1, start: DateTime.now()), days, lessonsLeft);
        final level = answered == 0
            ? null
            : correct >= 4
                ? _t('Temelin sağlam: $correct / $answered doğru.', 'Sterke basis: $correct / $answered goed.', 'Gute Grundlage: $correct / $answered richtig.', 'Strong start: $correct / $answered correct.')
                : _t('$correct / $answered doğru. Yanlışların ilk gün yeniden gelecek.', '$correct / $answered goed. Je fouten komen op dag één terug.', '$correct / $answered richtig. Deine Fehler kommen gleich am ersten Tag wieder.', '$correct / $answered correct. Your mistakes return on day one.');
        return [
          _head(
            _t('Sana özel planın hazır', 'Jouw plan is klaar', 'Dein Plan ist fertig', 'Your plan is ready'),
            [
              n == null ? _t('Dört haftalık plan, günde $minutes dakika.', 'Plan van vier weken, $minutes minuten per dag.', 'Vier-Wochen-Plan, $minutes Minuten am Tag.', 'Four-week plan, $minutes minutes a day.') : _t('Sınava $n gün var, günde $minutes dakika.', 'Nog $n dagen, $minutes minuten per dag.', 'Noch $n Tage, $minutes Minuten am Tag.', '$n days left, $minutes minutes a day.'),
              ?level,
            ].join(' '),
          ),
          if (rush != null) PlanWarning(perDay: rush),
          PlanDays(days: days.take(7).toList()),
          if (days.length > 7) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_t('Sonraki günler çalıştıkça kendini günceller.', 'De volgende dagen passen zich aan terwijl je oefent.', 'Die nächsten Tage passen sich beim Lernen an.', 'Later days adjust as you study.'), style: const TextStyle(color: TxColors.muted, fontSize: 14))),
        ];
    }
  }
}
