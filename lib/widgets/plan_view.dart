import 'package:flutter/material.dart';

import '../core/app_localizations.dart';
import '../core/theme.dart';
import '../services/study_plan_service.dart';

String planDate(DateTime d) => '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

String weekday(DateTime d) => TxText.pick(
      const ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'][d.weekday - 1],
      const ['ma', 'di', 'wo', 'do', 'vr', 'za', 'zo'][d.weekday - 1],
      const ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'][d.weekday - 1],
      const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.weekday - 1],
    );

String phaseName(PlanPhase p) => switch (p) {
      PlanPhase.learn => TxText.pick('Öğren', 'Leren', 'Lernen', 'Learn'),
      PlanPhase.practice => TxText.pick('Pekiştir', 'Oefenen', 'Üben', 'Practise'),
      PlanPhase.exam => TxText.pick('Sınava hazırlan', 'Examentraining', 'Prüfungstraining', 'Test training'),
      PlanPhase.review => TxText.pick('Son tekrar', 'Laatste herhaling', 'Letzte Wiederholung', 'Final review'),
    };

Color phaseColor(PlanPhase p) => switch (p) {
      PlanPhase.learn => const Color(0xFF6E9BFF),
      PlanPhase.practice => TxColors.gold,
      PlanPhase.exam => const Color(0xFFFF6A63),
      PlanPhase.review => TxColors.green,
    };

/// Günlerin listesi: gün, evre ve o gün yapılacaklar.
class PlanDays extends StatelessWidget {
  const PlanDays({super.key, required this.days});
  final List<PlanDay> days;

  static String work(PlanDay d) {
    if (d.isExamDay) return TxText.pick('Sınav günü. Kısa bir tekrar yeter.', 'Examendag. Een korte herhaling is genoeg.', 'Prüfungstag. Eine kurze Wiederholung reicht.', 'Test day. A short review is enough.');
    final n = d.lessons, q = d.questions;
    return [
      if (n > 0) TxText.pick('$n ders', n == 1 ? '1 les' : '$n lessen', n == 1 ? '1 Lektion' : '$n Lektionen', n == 1 ? '1 lesson' : '$n lessons'),
      TxText.pick('$q soru', '$q vragen', '$q Fragen', '$q questions'),
      if (d.exam) TxText.pick('1 deneme', '1 proefexamen', '1 Prüfungstest', '1 mock test'),
    ].join(', ');
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        for (final (i, d) in days.indexed)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: i == days.length - 1 ? Colors.transparent : Colors.white10))),
            child: Row(children: [
              SizedBox(
                width: 52,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(weekday(d.date), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  Text('${d.date.day}.${d.date.month}', style: const TextStyle(color: TxColors.muted, fontSize: 13)),
                ]),
              ),
              Container(width: 5, height: 38, decoration: BoxDecoration(color: phaseColor(d.phase), borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 13),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(phaseName(d.phase), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                  const SizedBox(height: 2),
                  Text(work(d), style: const TextStyle(color: Color(0xFFB9C4D6), fontSize: 14, height: 1.3)),
                ]),
              ),
            ]),
          ),
      ]);
}

/// Dersler tarihe yetişmiyorsa açıkça söylenir.
class PlanWarning extends StatelessWidget {
  const PlanWarning({super.key, required this.perDay});
  final int perDay;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xFF2B230F), borderRadius: BorderRadius.circular(14)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.info_outline_rounded, color: TxColors.gold, size: 21),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              TxText.pick(
                'Bu sürede bütün dersler bitmez. Hepsini istiyorsan günde $perDay ders oku; planda önce sıradaki ve zayıf konular var.',
                'In deze tijd lukken niet alle lessen. Wil je alles doen, lees dan $perDay lessen per dag. Het plan begint met de volgende en zwakke onderwerpen.',
                'In dieser Zeit sind nicht alle Lektionen zu schaffen. Für alle brauchst du $perDay Lektionen am Tag. Der Plan beginnt mit den nächsten und schwachen Themen.',
                'Not every lesson fits in this time. To finish them all, read $perDay lessons a day. The plan starts with the next and weakest topics.',
              ),
              style: const TextStyle(fontSize: 14, height: 1.4),
            ),
          ),
        ]),
      );
}
