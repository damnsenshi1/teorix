import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_localizations.dart';
import '../core/theme.dart';
import '../models/country_profile.dart';
import '../services/app_settings_service.dart';
import '../services/content_translation_service.dart';
import '../services/fx.dart';
import '../services/local_progress_service.dart';
import '../services/study_plan_service.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/exam_road.dart';
import '../widgets/plan_view.dart';
import '../widgets/tx_widgets.dart';
import 'country_language_screen.dart';
import 'exam_plan_screen.dart';
import 'lesson_detail_screen.dart';
import 'notifications_screen.dart';
import 'plan_setup_screen.dart';
import 'question_search_screen.dart';
import 'question_session_screen.dart';
import 'tour_screen.dart';
import 'wrongs_screen.dart';

class HomeScreen extends StatefulWidget {
  final ValueChanged<int>? onTabRequested;
  const HomeScreen({super.key, this.onTabRequested});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final progress = LocalProgressService();
  final plans = StudyPlanService();
  CountryProfile get profile => AppSettingsService.instance.country;
  String _t(String tr, String nl, String de, String en) => TxText.pick(tr, nl, de, en);

  /// Sekme değişince ekran yeniden kurulur; son bilinen durum boşluk göstermesin diye tutulur.
  static _HomeState? _last;
  _HomeState? data = _last?.country == AppSettingsService.instance.countryId ? _last : null;
  bool starting = false, failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final today = await plans.today();
      var lesson = today.nextLesson?.title;
      final target = AppSettingsService.instance.contentLocale;
      if (lesson != null && target != profile.primaryLocale) {
        lesson = await ContentTranslationService.instance.translate(lesson, source: profile.primaryLocale, target: target).timeout(const Duration(seconds: 3), onTimeout: () => today.nextLesson!.title);
      }
      final stats = await progress.stats(), exam = await progress.examDate();
      final next = _HomeState(
        country: AppSettingsService.instance.countryId,
        today: today,
        lesson: lesson,
        road: await plans.roadProgress(),
        wrongs: (await progress.wrongIds()).length,
        streak: await progress.streak(),
        correct: stats['correct'] ?? 0,
        wrong: stats['wrong'] ?? 0,
        days: exam == null ? null : StudyPlanService.daysBetween(DateTime.now(), exam),
        planned: await plans.load() != null,
      );
      if (!mounted) return;
      setState(() {
        data = _last = next;
        failed = false;
      });
    } catch (e, s) {
      debugPrint('Ana ekran yüklenemedi: $e\n$s');
      if (mounted) setState(() => failed = data == null);
    }
  }

  Future<void> _open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) await _load();
  }

  Future<void> _daily() async {
    if (starting) return;
    Fx.tap();
    setState(() => starting = true);
    try {
      final set = await plans.dailySet();
      if (!mounted) return;
      setState(() => starting = false);
      await _open(QuestionSessionScreen(questionIds: set.ids, daily: true));
    } finally {
      if (mounted && starting) setState(() => starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
          children: [
            _top(),
            const SizedBox(height: 10),
            if (d == null)
              SizedBox(
                height: 420,
                child: failed
                    ? TxEmpty(icon: Icons.refresh_rounded, title: _t('Ana ekran açılamadı', 'Startscherm kon niet laden', 'Startseite konnte nicht laden', 'Home could not load'), action: _t('Tekrar dene', 'Opnieuw proberen', 'Erneut versuchen', 'Try again'), onAction: _load)
                    : const Center(child: CircularProgressIndicator()),
              )
            else ...[
              ExamRoad(progress: d.road, days: d.days, onTap: () => _open(d.planned || d.days != null ? const ExamPlanScreen() : const PlanSetupScreen())),
              const SizedBox(height: 14),
              _dailyButton(d),
              if (AppSettingsService.instance.offerTour) ...[const SizedBox(height: 14), _tourCard()],
              const SizedBox(height: 26),
              _plan(d),
              const SizedBox(height: 26),
              _numbers(d),
              const SizedBox(height: 26),
              _shortcuts(d),
              const SizedBox(height: 18),
              const Center(child: BannerAdSlot()),
            ],
          ],
        ),
      ),
    );
  }

  Widget _top() => Row(children: [
        const TxLogo(size: 28),
        const SizedBox(width: 6),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () async {
                await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const CountryLanguageScreen()));
                if (mounted) await _load();
              },
              style: TextButton.styleFrom(foregroundColor: const Color(0xFFD5DCE8), padding: const EdgeInsets.symmetric(horizontal: 8)),
              child: Text('${profile.flag} ${profile.localizedCountryName(AppSettingsService.instance.locale)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
            ),
          ),
        ),
        IconButton(tooltip: _t('Soru ara', 'Vragen zoeken', 'Fragen suchen', 'Search questions'), onPressed: () => _open(const QuestionSearchScreen()), icon: const Icon(Icons.search_rounded)),
        IconButton(tooltip: TxText.t('notifications'), onPressed: () => _open(const NotificationsScreen()), icon: const Icon(Icons.notifications_none_rounded)),
      ]);

  Widget _dailyButton(_HomeState d) {
    final w = d.wrongs.clamp(0, 3), done = d.today.dailyDone;
    final what = w == 0
        ? _t('8 soru, sana göre seçildi', '8 vragen, voor jou gekozen', '8 Fragen, für dich ausgewählt', '8 questions picked for you')
        : _t('$w yanlışın ve ${8 - w} yeni soru', '$w fout${w == 1 ? '' : 'en'} en ${8 - w} nieuwe vragen', '$w Fehler und ${8 - w} neue Fragen', '$w mistake${w == 1 ? '' : 's'} and ${8 - w} new questions');
    return Material(
      color: TxColors.red,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _daily,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(done ? _t('Bir 5 dakika daha', 'Nog 5 minuten', 'Noch 5 Minuten', 'Another 5 minutes') : _t('Bugün 5 dakika', 'Vandaag 5 minuten', 'Heute 5 Minuten', 'Today: 5 minutes'), style: const TextStyle(fontSize: 24, height: 1.1, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text(what, style: const TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w600)),
              ]),
            ),
            const SizedBox(width: 12),
            Container(
              width: 54,
              height: 54,
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              child: starting ? const Padding(padding: EdgeInsets.all(15), child: CircularProgressIndicator(strokeWidth: 3)) : const Icon(Icons.play_arrow_rounded, color: TxColors.red, size: 36),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _tourCard() => TxCard(
        padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
        child: Row(children: [
          const Icon(Icons.directions_car_filled_rounded, color: TxColors.red),
          const SizedBox(width: 12),
          Expanded(child: Text(_t('TeoriX yenilendi. 3D turda bir dakikada gör.', 'TeoriX is vernieuwd. Bekijk de 3D-tour van een minuut.', 'TeoriX ist neu. Sieh dir die 3D-Tour in einer Minute an.', 'TeoriX is new. See it in a one-minute 3D tour.'), style: const TextStyle(fontWeight: FontWeight.w700, height: 1.3))),
          TextButton(onPressed: () => _open(const TourScreen()), child: Text(_t('İzle', 'Bekijk', 'Ansehen', 'Watch'))),
          IconButton(tooltip: _t('Kapat', 'Sluiten', 'Schließen', 'Close'), onPressed: () async {
            await AppSettingsService.instance.dismissTourCard();
            if (mounted) setState(() {});
          }, icon: const Icon(Icons.close_rounded, size: 20)),
        ]),
      );

  Widget _title(String text, [Widget? trailing]) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [Expanded(child: Text(text, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900))), ?trailing]),
      );

  Widget _plan(_HomeState d) {
    final t = d.today;
    if (!d.planned) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title(_t('Çalışma planın yok', 'Je hebt nog geen plan', 'Du hast noch keinen Plan', 'You have no plan yet')),
        Text(_t('Sınav tarihini ve günde ayırabileceğin süreyi söyle, günlerini ben paylaştırayım.', 'Geef je examendatum en tijd per dag, dan verdeel ik je dagen.', 'Nenne Prüfungstermin und tägliche Zeit, ich teile deine Tage ein.', 'Tell me your test date and daily time, and I’ll lay out your days.'), style: const TextStyle(fontSize: 15, height: 1.4, color: TxColors.muted)),
        const SizedBox(height: 14),
        SizedBox(width: double.infinity, child: OutlinedButton(onPressed: () => _open(const PlanSetupScreen()), child: Text(_t('Planımı kur', 'Maak mijn plan', 'Plan erstellen', 'Build my plan')))),
      ]);
    }
    final lesson = t.nextLesson;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _title(
        t.complete ? _t('Bugünün planı bitti', 'Plan van vandaag klaar', 'Heutiger Plan geschafft', 'Today’s plan is done') : _t('Bugünün planı', 'Plan van vandaag', 'Heutiger Plan', 'Today’s plan'),
        Text(phaseName(t.day.phase), style: TextStyle(color: phaseColor(t.day.phase), fontWeight: FontWeight.w800, fontSize: 14.5)),
      ),
      if (t.day.lessons > 0)
        _task(
          done: t.lessonDone,
          title: t.lessonDone ? _t('Bugünkü ders tamam', 'Les van vandaag klaar', 'Heutige Lektion fertig', 'Today’s lesson is done') : _t('Dersi oku', 'Lees de les', 'Lektion lesen', 'Read the lesson') + (t.day.lessons > 1 ? ' (${t.lessonsDone}/${t.day.lessons})' : ''),
          detail: d.lesson ?? '',
          onTap: lesson == null ? null : () => _open(LessonDetailScreen(lesson: lesson)),
        ),
      _task(
        done: t.goalDone,
        title: _t('${t.goal} soru çöz', 'Maak ${t.goal} vragen', 'Löse ${t.goal} Fragen', 'Answer ${t.goal} questions'),
        detail: t.goalDone ? _t('${t.solved} soru çözdün', '${t.solved} vragen gemaakt', '${t.solved} Fragen gelöst', '${t.solved} answered') : _t('${t.solved} çözüldü, ${t.goal - t.solved} kaldı', '${t.solved} gemaakt, nog ${t.goal - t.solved}', '${t.solved} gelöst, noch ${t.goal - t.solved}', '${t.solved} answered, ${t.goal - t.solved} to go'),
        value: t.goal == 0 ? 1 : t.solved / t.goal,
        onTap: _daily,
      ),
      if (t.day.exam)
        _task(
          done: t.examDone,
          title: TxText.t('full_exam'),
          detail: _t('${profile.fullExamQuestions} soru, ${profile.examMinutes} dakika', '${profile.fullExamQuestions} vragen, ${profile.examMinutes} minuten', '${profile.fullExamQuestions} Fragen, ${profile.examMinutes} Minuten', '${profile.fullExamQuestions} questions, ${profile.examMinutes} minutes'),
          onTap: () => widget.onTabRequested?.call(2),
        ),
    ]);
  }

  Widget _task({required bool done, required String title, required String detail, double? value, VoidCallback? onTap}) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(children: [
            Icon(done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: done ? TxColors.green : const Color(0xFF55637A), size: 28),
            const SizedBox(width: 13),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: done ? TxColors.muted : Colors.white)),
                if (detail.isNotEmpty) Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, height: 1.3, color: TxColors.muted)),
                if (value != null && !done) Padding(padding: const EdgeInsets.only(top: 7), child: ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: value.clamp(0.0, 1.0), minHeight: 5, color: TxColors.green))),
              ]),
            ),
            if (!done) const Icon(Icons.chevron_right_rounded, color: TxColors.muted),
          ]),
        ),
      );

  Widget _numbers(_HomeState d) {
    final total = d.correct + d.wrong, rate = total == 0 ? 0 : (d.correct * 100 / total).round();
    Widget n(String value, String label, Color color) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: TextStyle(fontSize: 26, height: 1.1, fontWeight: FontWeight.w900, color: color)),
            Text(label, style: const TextStyle(fontSize: 13.5, height: 1.25, color: TxColors.muted)),
          ]),
        );
    return InkWell(
      onTap: () => widget.onTabRequested?.call(3),
      borderRadius: BorderRadius.circular(14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        n('${d.streak}', _t('günlük seri', d.streak == 1 ? 'dag op rij' : 'dagen op rij', d.streak == 1 ? 'Tag in Folge' : 'Tage in Folge', 'day streak'), TxColors.gold),
        n('$total', _t('çözülen soru', 'vragen gemaakt', 'Fragen gelöst', 'questions answered'), Colors.white),
        n(total == 0 ? '–' : _t('%$rate', '$rate%', '$rate %', '$rate%'), _t('doğru oranı', 'goed', 'richtig', 'correct'), TxColors.green),
      ]),
    );
  }

  Widget _shortcuts(_HomeState d) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title(_t('Kendin seç', 'Kies zelf', 'Selbst wählen', 'Choose yourself')),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: _short(Icons.assignment_rounded, TxText.t('full_exam'), () => widget.onTabRequested?.call(2))),
          const SizedBox(width: 10),
          Expanded(child: _short(Icons.replay_rounded, d.wrongs == 0 ? TxText.t('wrong_book') : '${TxText.t('wrong_book')} (${d.wrongs})', () => _open(const WrongsScreen()))),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _short(Icons.menu_book_rounded, TxText.t('lessons'), () => widget.onTabRequested?.call(1))),
          const SizedBox(width: 10),
          Expanded(child: _short(Icons.event_note_rounded, TxText.t('exam_plan'), () => _open(d.planned ? const ExamPlanScreen() : const PlanSetupScreen()))),
        ]),
      ]);

  Widget _short(IconData icon, String title, VoidCallback onTap) => Material(
        color: TxColors.surface,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 92,
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Icon(icon, color: const Color(0xFFFF6A63), size: 25),
              Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, height: 1.15, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      );
}

class _HomeState {
  const _HomeState({required this.country, required this.today, required this.lesson, required this.road, required this.wrongs, required this.streak, required this.correct, required this.wrong, required this.days, required this.planned});
  final String country;
  final Today today;
  final String? lesson;
  final double road;
  final int wrongs, streak, correct, wrong;
  final int? days;
  final bool planned;
}
