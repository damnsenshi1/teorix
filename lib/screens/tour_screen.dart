import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../core/app_localizations.dart';
import '../core/theme.dart';
import '../scene/car3d.dart';
import '../scene/props.dart';
import '../scene/road.dart';
import '../scene/scene3d.dart';
import '../services/app_settings_service.dart';
import '../services/fx.dart';

/// Turun sahnesi. Duraklar yol boyunca [gap] metre arayla dizilir; araba
/// her adımda bir sonrakine sürer.
class TourWorld {
  static const gap = 44.0, stops = 6;
  final scene = Scene();

  /// Arabanın kaçıncı durakta olduğu (ara değerler yolda demektir).
  double at = 0;
  double time = 0;

  /// Işık durağında doğru cevap verildi.
  bool green = false;
  double greenAt = 0, finishedAt = -1;
  bool braking = false;

  double stopZ(int i) => -i * gap;

  void paint(Canvas canvas, Size size) {
    final s = scene, carZ = -at * gap, moving = (at - at.roundToDouble()).abs() > .002;
    final sway = sin(time * .55) * .35;
    // Hareket ederken kamera alçalıp yaklaşır, durunca durağı gösterir.
    final between = sin(pi * (at - at.floorToDouble())), view = 1 - between * .35;
    final cam = Camera(V3(2.1 * view + sway * .5, 2.5 + .5 * view, carZ + 8.0 - between * 1.2), V3(-.15 + sway * .1, 1.55 + .2 * view, carZ - 9), zoom: 1.5, middle: (.37 - (2.12 - size.height / size.width) * .38).clamp(.24, .40));
    s.begin(canvas, size, cam);
    final road = Road(s)..draw(from: carZ + 7.6, to: carZ - 200);
    final car = V3(1.9, moving ? sin(time * 38) * .006 : sin(time * 21) * .002, carZ);
    road.beams(car, 0, power: .9);
    road.posts(from: carZ + 4, to: carZ - 90);
    // Işığın önündeki dur çizgisi.
    if ((at - 2).abs() < 1.6) s.ground(.2, stopZ(2) - 7.4, 4.1, stopZ(2) - 7.9, Paint()..color = const Color(0xFFC9CFDA));
    final props = Props(s);
    for (var i = 0; i < stops; i++) {
      final z = stopZ(i) - 11, ahead = carZ - z;
      if (ahead < -2 || ahead > 75) continue;
      final grow = Curves.easeOutBack.transform(((40 - ahead) / 16).clamp(0.0, 1.0));
      _stop(props, i, z, grow);
    }
    s.flush();
    props.labels();
    road.carShadow(car, 0);
    Car.draw(s, car, spin: carZ / -Car.wheelRadius, braking: braking);
    road.tailGlow(car, 0, power: braking ? 1.4 : .8);
    if (finishedAt >= 0) {
      props.confetti(V3(0, 1.2, carZ - 7), time - finishedAt);
      s.flush();
    }
  }

  void _stop(Props p, int i, double z, double grow) {
    switch (i) {
      case 0:
        p.gantry(z - 4, TxText.pick('HOŞ GELDİN', 'WELKOM', 'WILLKOMMEN', 'WELCOME'), board: 0xFFC01510, grow: grow, checks: true);
      case 1:
        p.sign(V3(-3.2, 0, z), sides: 3, face: Props.white, rim: Props.red, r: .95, height: 2.5, grow: grow, text: '!', turn: sin(time) * .12);
        p.sign(V3(-1.0, 0, z - 3), sides: 20, face: Props.white, rim: Props.red, r: .8, height: 3.3, grow: grow, text: '50', turn: sin(time + 1) * .12);
        p.sign(V3(5.3, 0, z - 2), sides: 8, face: 0xFFD41813, rim: Props.white, r: .85, height: 2.8, grow: grow, text: 'STOP', textColor: Colors.white, turn: sin(time + 2) * .1);
      case 2:
        p.light(V3(4.75, 0, z - .6), green ? (time - greenAt < .5 ? 1 : 2) : 0, grow: grow);
      case 3:
        for (var k = 0; k < 3; k++) {
          // Kart bir süre çarpıda bekler, döner, tikte bekler.
          final u = ((time * .28 + k * .22) % 1.0), a = u < .35 ? 0.0 : u < .5 ? (u - .35) / .15 : u < .85 ? 1.0 : 1 - (u - .85) / .15;
          p.flipCard(V3(-3.9 + k * 2.35, 2.45 + (k == 1 ? .5 : 0), z + (k == 1 ? -1.5 : 0)), Curves.easeInOut.transform(a) * pi, grow: grow);
        }
      case 4:
        final left = 45 - (time * 1.5).floor() % 45;
        p.gantry(z - 3, TxText.pick('DENEME SINAVI', 'PROEFEXAMEN', 'PRÜFUNGSTEST', 'MOCK TEST'), grow: grow, small: '$left:00');
      case 5:
        p.gantry(z - 2, TxText.pick('EHLİYET', 'RIJBEWIJS', 'FÜHRERSCHEIN', 'LICENCE'), board: 0xFF0E8A50, grow: grow, checks: true);
    }
  }
}

class _TourPainter extends CustomPainter {
  _TourPainter(this.world, Listenable tick) : super(repaint: tick);
  final TourWorld world;
  @override
  void paint(Canvas canvas, Size size) => world.paint(canvas, size);
  @override
  bool shouldRepaint(_TourPainter old) => false;
}

/// İlk açılışta uygulamayı durak durak anlatan 3D sürüş.
/// Profil > "Nasıl çalışır?" ile her zaman yeniden izlenir.
class TourScreen extends StatefulWidget {
  const TourScreen({super.key, this.onboarding = false});
  final bool onboarding;

  @override
  State<TourScreen> createState() => _TourScreenState();
}

class _TourScreenState extends State<TourScreen> with SingleTickerProviderStateMixin {
  final world = TourWorld(), _frame = ValueNotifier(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  int step = 0;
  double _from = 0, _driveAt = -1;
  String? _hint;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
  }

  void _tick(Duration now) {
    final dt = min(.05, (now - _last).inMicroseconds / 1e6);
    _last = now;
    world.time += dt;
    if (_driveAt >= 0) {
      final k = ((world.time - _driveAt) / 1.7).clamp(0.0, 1.0);
      world.at = _from + (step - _from) * Curves.easeInOutCubic.transform(k);
      world.braking = k > .62 && step > _from;
      if (k >= 1) {
        _driveAt = -1;
        world.at = step.toDouble();
        if (step == TourWorld.stops - 1 && world.finishedAt < 0) {
          world.finishedAt = world.time;
          Fx.win();
        }
      }
    }
    _frame.value++;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _go(int to) {
    if (to < 0 || to >= TourWorld.stops) return;
    Fx.tap();
    setState(() {
      _from = world.at;
      step = to;
      _hint = null;
      world.finishedAt = -1;
      _driveAt = world.time;
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      world.at = to.toDouble();
      _driveAt = -1;
    }
  }

  void _answer(bool stop) {
    if (world.green) return;
    if (!stop) {
      Fx.wrong();
      return setState(() => _hint = TxText.pick('Kırmızıda geçilmez. Bir daha dene.', 'Bij rood rijd je niet door. Probeer het nog eens.', 'Bei Rot wird nicht gefahren. Versuch es noch einmal.', 'You never drive through red. Try again.'));
    }
    Fx.correct();
    setState(() {
      world
        ..green = true
        ..greenAt = world.time;
      _hint = TxText.pick('Doğru! Yeşil yandı. Uygulamada da böyle: cevabın doğruysa yeşil, yanlışsa kırmızı yanar ve nedeni yazar.', 'Goed! Het licht is groen. Zo werkt de app ook: groen is goed, rood is fout, met uitleg erbij.', 'Richtig! Die Ampel ist grün. So funktioniert auch die App: Grün heißt richtig, Rot falsch, mit Erklärung.', 'Correct! The light is green. The app works the same way: green is right, red is wrong, with the reason explained.');
    });
  }

  Future<void> _finish() async {
    final settings = AppSettingsService.instance;
    await settings.dismissTourCard();
    await settings.completeTour();
    if (!widget.onboarding && mounted) Navigator.pop(context);
  }

  (String, String) _text() {
    final t = TxText.pick;
    return switch (step) {
      0 => (
          t('Sınav yoluna hoş geldin', 'Welkom op weg naar je examen', 'Willkommen auf dem Weg zur Prüfung', 'Welcome to the road to your test'),
          t('Bir dakikada TeoriX’in nasıl çalıştığını göstereyim. Her durakta tek bir şey öğreneceksin.', 'In één minuut laat ik zien hoe TeoriX werkt. Bij elke stop leer je één ding.', 'In einer Minute zeige ich dir, wie TeoriX funktioniert. An jedem Halt lernst du eine Sache.', 'Let me show you how TeoriX works in one minute. You learn one thing at each stop.')
        ),
      1 => (
          t('Önce kısa bir ders oku', 'Lees eerst een korte les', 'Lies zuerst eine kurze Lektion', 'Read a short lesson first'),
          t('Dersler sekmesinde konular sırayla durur. Bir ders okuyup o konunun testini çözünce ders tamamlanır.', 'In het tabblad Lessen staan de onderwerpen op volgorde. Lees een les, maak de test van dat onderwerp en de les is klaar.', 'Im Tab Lektionen stehen die Themen in Reihenfolge. Lies eine Lektion, löse den Test dazu, dann ist sie abgeschlossen.', 'Topics are in order in the Lessons tab. Read a lesson, pass its short test, and the lesson is complete.')
        ),
      2 => (
          t('Sonra soru çöz', 'Maak daarna vragen', 'Löse dann Fragen', 'Then answer questions'),
          _hint ?? t('Hemen deneyelim: ışık kırmızı yanıyor. Ne yaparsın?', 'Even proberen: het licht staat op rood. Wat doe je?', 'Gleich ausprobieren: Die Ampel zeigt Rot. Was machst du?', 'Let’s try one: the light is red. What do you do?')
        ),
      3 => (
          t('Yanlışların geri gelir', 'Je fouten komen terug', 'Deine Fehler kommen wieder', 'Your mistakes come back'),
          t('Yanlış yaptığın soru deftere yazılır ve doğru yapana kadar “Bugün 5 dakika” içinde yeniden sorulur.', 'Een foute vraag komt in je foutenboek en keert terug in “Vandaag 5 minuten” tot je hem goed hebt.', 'Eine falsche Frage landet im Fehlerheft und kommt in „Heute 5 Minuten“ wieder, bis du sie richtig hast.', 'A question you miss goes into your mistake book and returns in “Today: 5 minutes” until you get it right.')
        ),
      4 => (
          t('Hazır olunca kendini sına', 'Test jezelf als je klaar bent', 'Teste dich, wenn du bereit bist', 'Test yourself when ready'),
          t('Sınav sekmesindeki deneme, ülkendeki sınavın soru sayısı, süresi ve geçme kuralıyla aynıdır.', 'Het proefexamen in het tabblad Examen gebruikt het aantal vragen, de tijd en de slaagnorm van jouw land.', 'Die Übungsprüfung im Tab Prüfung nutzt Fragenzahl, Zeit und Bestehensregel deines Landes.', 'The mock test in the Test tab uses your country’s number of questions, time limit and pass rule.')
        ),
      _ => (
          t('Yol belli, sıra planında', 'De route is klaar, nu je plan', 'Der Weg steht, jetzt dein Plan', 'The road is set, now your plan'),
          widget.onboarding
              ? t('Şimdi sınav tarihini ve günde kaç dakikan olduğunu sorup sana özel planı hazırlayacağım.', 'Ik vraag nu je examendatum en hoeveel minuten je per dag hebt en maak daarna jouw plan.', 'Jetzt frage ich nach Prüfungstermin und täglicher Zeit und erstelle deinen eigenen Plan.', 'Next I’ll ask for your test date and how many minutes you have a day, then build your own plan.')
              : t('Planını Profil bölümündeki Sınav Planım ekranından istediğin zaman değiştirebilirsin.', 'Je kunt je plan altijd aanpassen via Mijn examenplan in je profiel.', 'Deinen Plan kannst du jederzeit im Profil unter Mein Prüfungsplan ändern.', 'You can change your plan any time from My Test Plan in your profile.')
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final (title, body) = _text();
    final last = step == TourWorld.stops - 1, quiz = step == 2 && !world.green;
    return PopScope(
      canPop: !widget.onboarding && step == 0,
      onPopInvokedWithResult: (done, _) {
        if (done) return;
        if (step > 0) {
          _go(step - 1);
        }
      },
      child: Scaffold(
        body: Stack(fit: StackFit.expand, children: [
          RepaintBoundary(child: CustomPaint(painter: _TourPainter(world, _frame))),
          SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                child: Row(children: [
                  if (widget.onboarding) _language() else const SizedBox(height: 48),
                  const Spacer(),
                  TextButton(
                    onPressed: _finish,
                    style: TextButton.styleFrom(foregroundColor: Colors.white, minimumSize: const Size(64, 48)),
                    child: Text(TxText.pick('Turu geç', 'Overslaan', 'Überspringen', 'Skip tour')),
                  ),
                ]),
              ),
              const Spacer(),
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                constraints: const BoxConstraints(maxWidth: 560),
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                decoration: BoxDecoration(color: const Color(0xF20B1322), borderRadius: BorderRadius.circular(24), border: Border.all(color: Colors.white12)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Row(children: [
                    for (var i = 0; i < TourWorld.stops; i++)
                      Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          height: 5,
                          margin: EdgeInsets.only(right: i == TourWorld.stops - 1 ? 0 : 5),
                          decoration: BoxDecoration(color: i <= step ? TxColors.red : Colors.white12, borderRadius: BorderRadius.circular(3)),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 14),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOut,
                    alignment: Alignment.topLeft,
                    child: Column(key: ValueKey('$step$_hint'), crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: const TextStyle(fontSize: 22, height: 1.15, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 8),
                      Text(body, style: const TextStyle(fontSize: 15.5, height: 1.4, color: Color(0xFFCAD3E2))),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  if (quiz)
                    Row(children: [
                      Expanded(child: OutlinedButton(onPressed: () => _answer(false), child: Text(TxText.pick('Geçerim', 'Doorrijden', 'Weiterfahren', 'Drive on')))),
                      const SizedBox(width: 10),
                      Expanded(child: FilledButton(onPressed: () => _answer(true), child: Text(TxText.pick('Dururum', 'Stoppen', 'Anhalten', 'Stop')))),
                    ])
                  else
                    Row(children: [
                      if (step > 0) ...[
                        SizedBox(width: 56, height: 54, child: OutlinedButton(onPressed: () => _go(step - 1), style: OutlinedButton.styleFrom(padding: EdgeInsets.zero), child: Icon(Icons.arrow_back_rounded, semanticLabel: TxText.pick('Geri', 'Terug', 'Zurück', 'Back')))),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: FilledButton(
                          onPressed: last ? _finish : () => _go(step + 1),
                          child: Text(last
                              ? (widget.onboarding ? TxText.pick('Planımı kuralım', 'Maak mijn plan', 'Plan erstellen', 'Build my plan') : TxText.pick('Bitir', 'Klaar', 'Fertig', 'Done'))
                              : step == 0
                                  ? TxText.pick('Yola çık', 'Vertrekken', 'Losfahren', 'Set off')
                                  : TxText.pick('Devam et', 'Verder', 'Weiter', 'Continue')),
                        ),
                      ),
                    ]),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _language() => PopupMenuButton<String>(
        initialValue: AppSettingsService.instance.locale,
        onSelected: (v) async {
          await AppSettingsService.instance.setLocale(v);
          if (mounted) setState(() => _hint = null);
        },
        itemBuilder: (_) => [for (final l in const ['tr', 'nl', 'de', 'en']) PopupMenuItem(value: l, child: Text(TxText.languageName(l)))],
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(color: const Color(0xCC0B1322), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white24)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.language_rounded, size: 18),
            const SizedBox(width: 8),
            Text(TxText.languageName(AppSettingsService.instance.locale), style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
        ),
      );
}
