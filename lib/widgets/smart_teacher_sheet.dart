import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../core/app_localizations.dart';
import '../models/lesson.dart';
import '../models/question.dart';
import '../services/app_settings_service.dart';
import '../services/content_translation_service.dart';
import 'tx_widgets.dart';

/// Smart Teacher: explains a question from its own content data, fully
/// on-device (no paid AI).
///
/// Free/Plus: the rule, why the correct answer is right, why the user's
/// chosen answer is wrong, the memory tip and a link to the lesson.
/// Pro: additionally why every other option is wrong, the official source and
/// a 5-question drill on the same lesson.
class SmartTeacherSheet extends StatefulWidget {
  final Question question;
  final int? selected;
  final bool pro;
  final Lesson? lesson;
  final VoidCallback? onOpenLesson;
  final VoidCallback? onPractice;
  final VoidCallback? onUpgrade;

  const SmartTeacherSheet({
    super.key,
    required this.question,
    required this.selected,
    required this.pro,
    this.lesson,
    this.onOpenLesson,
    this.onPractice,
    this.onUpgrade,
  });

  @override
  State<SmartTeacherSheet> createState() => _SmartTeacherSheetState();
}

class _SmartTeacherSheetState extends State<SmartTeacherSheet> {
  late Question q = widget.question;
  bool translating = false;

  String _t(String tr, String nl, String de, String en) => switch (AppSettingsService.instance.locale) {
        'nl' => nl,
        'de' => de,
        'en' => en,
        _ => tr,
      };

  @override
  void initState() {
    super.initState();
    _translateIfNeeded();
  }

  Future<void> _translateIfNeeded() async {
    final source = AppSettingsService.instance.country.primaryLocale;
    final target = AppSettingsService.instance.contentLocale;
    final t = ContentTranslationService.instance;
    if (target == source || !t.supported || !q.hasTeacherData || q.tags.contains('kavsak')) return;
    setState(() => translating = true);
    try {
      final rule = q.rule.isEmpty ? '' : await t.translate(q.rule, source: source, target: target);
      final notes = q.optionNotes.isEmpty ? const <String>[] : await t.translateLines(q.optionNotes, source: source, target: target);
      final tip = q.tip.isEmpty ? '' : await t.translate(q.tip, source: source, target: target);
      if (!mounted) return;
      setState(() => q = q.copyWith(rule: rule, optionNotes: notes, tip: tip));
    } catch (_) {
      // Keep the original-language notes if on-device translation fails.
    } finally {
      if (mounted) setState(() => translating = false);
    }
  }

  String _letter(int i) => String.fromCharCode(65 + i);

  @override
  Widget build(BuildContext context) {
    final sel = widget.selected;
    final answeredWrong = sel != null && sel != q.correctIndex;
    final otherWrong = [
      for (var i = 0; i < q.options.length; i++)
        if (i != q.correctIndex && i != sel && q.noteFor(i).isNotEmpty) i,
    ];

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: .72,
        minChildSize: .4,
        maxChildSize: .95,
        builder: (context, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            Row(children: [
              const Icon(Icons.psychology_alt_rounded, color: TxColors.purple),
              const SizedBox(width: 9),
              Text(TxText.t('smart_teacher'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
              const Spacer(),
              if (translating) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              if (widget.pro) const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Text('PRO', style: TextStyle(color: TxColors.gold, fontSize: 12, fontWeight: FontWeight.w900)),
              ),
            ]),
            const SizedBox(height: 12),

            if (q.rule.isNotEmpty) _block(
              icon: Icons.gavel_rounded,
              color: TxColors.blue,
              title: _t('Kural', 'Regel', 'Regel', 'The rule'),
              body: q.rule,
            ),

            _block(
              icon: Icons.check_circle_rounded,
              color: TxColors.green,
              title: _t('Doğru cevap: ${_letter(q.correctIndex)}', 'Juist antwoord: ${_letter(q.correctIndex)}',
                  'Richtige Antwort: ${_letter(q.correctIndex)}', 'Correct answer: ${_letter(q.correctIndex)}'),
              quote: q.options[q.correctIndex],
              body: q.noteFor(q.correctIndex).isNotEmpty ? q.noteFor(q.correctIndex) : q.explanation,
            ),

            if (answeredWrong) _block(
              icon: Icons.cancel_rounded,
              color: TxColors.red,
              title: _t('Senin cevabın: ${_letter(sel)}', 'Jouw antwoord: ${_letter(sel)}',
                  'Deine Antwort: ${_letter(sel)}', 'Your answer: ${_letter(sel)}'),
              quote: q.options[sel],
              body: q.noteFor(sel).isNotEmpty
                  ? q.noteFor(sel)
                  : _t('Bu şık sorudaki kurala uymuyor. Kural ve doğru cevabın açıklamasını karşılaştır.',
                      'Deze optie past niet bij de regel. Vergelijk met de uitleg van het juiste antwoord.',
                      'Diese Option passt nicht zur Regel. Vergleiche mit der Erklärung der richtigen Antwort.',
                      'This option does not match the rule. Compare it with the explanation of the correct answer.'),
            ),

            if (otherWrong.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(_t('Diğer şıklar neden yanlış?', 'Waarom zijn de andere opties fout?', 'Warum sind die anderen Optionen falsch?', 'Why are the other options wrong?'),
                  style: const TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              if (widget.pro)
                ...otherWrong.map((i) => _block(
                      icon: Icons.remove_circle_outline_rounded,
                      color: TxColors.muted,
                      title: '${_letter(i)}) ${q.options[i]}',
                      body: q.noteFor(i),
                      compact: true,
                    ))
              else
                _locked(_t('Her şıkkın neden yanlış olduğunu Pro ile gör.', 'Zie met Pro waarom elke optie fout is.',
                    'Mit Pro siehst du, warum jede Option falsch ist.', 'See why every option is wrong with Pro.')),
            ],

            if (q.tip.isNotEmpty) _block(
              icon: Icons.lightbulb_rounded,
              color: TxColors.gold,
              title: _t('Hatırlama ipucu', 'Ezelsbruggetje', 'Merkhilfe', 'Memory tip'),
              body: q.tip,
            ),

            if (q.source.isNotEmpty)
              widget.pro
                  ? Padding(
                      padding: const EdgeInsets.only(top: 2, bottom: 10),
                      child: Text('${_t('Kaynak', 'Bron', 'Quelle', 'Source')}: ${q.source}',
                          style: const TextStyle(color: TxColors.muted, fontSize: 12.5, height: 1.35)),
                    )
                  : const SizedBox.shrink(),

            const SizedBox(height: 6),
            if (widget.lesson != null && widget.onOpenLesson != null)
              OutlinedButton.icon(
                onPressed: widget.onOpenLesson,
                icon: const Icon(Icons.menu_book_rounded),
                label: Text(_t('Dersi aç: ${widget.lesson!.title}', 'Les openen: ${widget.lesson!.title}',
                    'Lektion öffnen: ${widget.lesson!.title}', 'Open lesson: ${widget.lesson!.title}'),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            const SizedBox(height: 8),
            if (widget.pro && widget.onPractice != null)
              FilledButton.icon(
                onPressed: widget.onPractice,
                icon: const Icon(Icons.fitness_center_rounded),
                label: Text(_t('Bu konudan 5 soru çöz', '5 vragen over dit onderwerp', '5 Fragen zu diesem Thema', 'Practise 5 questions on this topic')),
              )
            else if (!widget.pro && widget.onUpgrade != null)
              TextButton(
                onPressed: widget.onUpgrade,
                child: Text(_t('Pro: tüm şıkların açıklaması, kaynak ve konu tekrarı',
                    'Pro: uitleg bij alle opties, bron en onderwerptraining',
                    'Pro: Erklärung aller Optionen, Quelle und Thementraining',
                    'Pro: every option explained, source and topic drill')),
              ),
          ],
        ),
      ),
    );
  }

  Widget _block({
    required IconData icon,
    required Color color,
    required String title,
    required String body,
    String? quote,
    bool compact = false,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TxCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, color: color, size: compact ? 16 : 18),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: TextStyle(fontWeight: FontWeight.w900, fontSize: compact ? 12.5 : 14))),
            ]),
            if (quote != null) ...[
              const SizedBox(height: 6),
              Text('“$quote”', style: const TextStyle(color: TxColors.muted, fontStyle: FontStyle.italic, height: 1.35)),
            ],
            if (body.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(body, style: TextStyle(height: 1.45, fontSize: compact ? 12.5 : 14)),
            ],
          ]),
        ),
      );

  Widget _locked(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TxCard(
          child: Row(children: [
            const Icon(Icons.lock_rounded, color: TxColors.gold, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(color: TxColors.muted, height: 1.35))),
          ]),
        ),
      );
}
