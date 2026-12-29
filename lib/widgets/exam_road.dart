import 'dart:math';

import 'package:flutter/material.dart';

import '../core/app_localizations.dart';
import '../core/theme.dart';
import '../scene/car3d.dart';
import '../scene/props.dart';
import '../scene/road.dart';
import '../scene/scene3d.dart';

/// Ana ekrandaki sınav yolu. Çalıştıkça bitiş kapısı yaklaşır. Sahne yalnız
/// ilerleme değişince kısa süre oynar, sonra durur; pil yemez.
class ExamRoad extends StatefulWidget {
  const ExamRoad({super.key, required this.progress, required this.days, required this.onTap, this.height = 236});

  /// 0-1.
  final double progress;
  final int? days;
  final VoidCallback onTap;
  final double height;

  @override
  State<ExamRoad> createState() => _ExamRoadState();
}

class _ExamRoadState extends State<ExamRoad> with SingleTickerProviderStateMixin {
  /// Son gösterilen yer; ekran yeniden kurulunca araba baştan yola çıkmaz.
  static double? _shown;
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));
  final _scene = Scene();
  double _from = 0;

  @override
  void initState() {
    super.initState();
    _from = _shown ?? max(0, widget.progress - .18);
    _drive();
  }

  @override
  void didUpdateWidget(ExamRoad old) {
    super.didUpdateWidget(old);
    if (old.progress != widget.progress) {
      _from = _now;
      _drive();
    }
  }

  double get _now => _from + (widget.progress - _from) * Curves.easeInOutCubic.transform(_c.value);

  void _drive() {
    _shown = widget.progress;
    (_from - widget.progress).abs() < .0005 ? _c.value = 1 : _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = (widget.progress * 100).floor(), d = widget.days;
    if (MediaQuery.disableAnimationsOf(context)) _c.value = 1;
    final big = d == null || d < 0
        ? TxText.pick('Tarih seç', 'Kies een datum', 'Datum wählen', 'Set a date')
        : d == 0
            ? TxText.pick('Bugün', 'Vandaag', 'Heute', 'Today')
            : TxText.pick('$d gün', d == 1 ? '1 dag' : '$d dagen', d == 1 ? '1 Tag' : '$d Tage', d == 1 ? '1 day' : '$d days');
    final small = d == null || d < 0 ? TxText.pick('Planın sınavına göre kurulsun', 'Dan past je plan bij je examen', 'Dann passt dein Plan zur Prüfung', 'So your plan fits your test') : d == 0 ? TxText.pick('Sınav günün, başarılar', 'Je examendag, succes', 'Dein Prüfungstag, viel Erfolg', 'Your test day, good luck') : TxText.pick('sınava kaldı', 'tot je examen', 'bis zur Prüfung', 'until your test');
    return Semantics(
      button: true,
      label: '$big $small. ${TxText.pick('Yolun yüzde $p kadarı tamam', '$p procent van de weg klaar', '$p Prozent des Weges geschafft', '$p percent of the road done')}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: widget.onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: SizedBox(
            height: widget.height,
            child: Stack(fit: StackFit.expand, children: [
              RepaintBoundary(child: CustomPaint(painter: _RoadPainter(_scene, () => _now, _c))),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(big, style: const TextStyle(fontSize: 34, height: 1, fontWeight: FontWeight.w900, letterSpacing: -.5)),
                  const SizedBox(height: 3),
                  Text(small, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: Color(0xFFD5DCE8))),
                  const Spacer(),
                  Text(TxText.pick('Yolun %$p’${_suffix(p)} tamam', '$p% van de weg klaar', '$p % des Weges geschafft', '$p% of the road done'), style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 7),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: AnimatedBuilder(animation: _c, builder: (_, __) => LinearProgressIndicator(value: _now, minHeight: 7, backgroundColor: const Color(0x55FFFFFF), color: TxColors.red)),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// Türkçede sayıya gelen ek: %46'sı, %40'ı, %100'ü.
  static String _suffix(int n) {
    const ones = ['ı', 'i', 'si', 'ü', 'ü', 'i', 'sı', 'si', 'i', 'u'], tens = ['', 'u', 'si', 'u', 'ı', 'si', 'ı', 'i', 'i', 'ı'];
    if (n == 0) return 'ı';
    if (n == 100) return 'ü';
    return n % 10 != 0 ? ones[n % 10] : tens[n ~/ 10];
  }
}

class _RoadPainter extends CustomPainter {
  _RoadPainter(this.s, this.now, Listenable tick) : super(repaint: tick);
  final Scene s;
  final double Function() now;

  @override
  void paint(Canvas canvas, Size size) {
    final p = now(), z = -p * 120, finish = -120.0 - 9;
    s.begin(canvas, size, Camera(V3(-.2, 2.7, z + 8.4), V3(.35, 1.1, z - 7), zoom: 1.12, middle: .50));
    final road = Road(s)..draw(from: z + 7.8, to: z - 240);
    final car = V3(1.95, 0, z);
    road.beams(car, 0, power: .9);
    road.posts(from: z + 3, to: z - 110);
    final props = Props(s)..gantry(finish, TxText.pick('SINAV', 'EXAMEN', 'PRÜFUNG', 'TEST'), board: 0xFFC01510, checks: true);
    s.flush();
    props.labels();
    road.carShadow(car, 0);
    Car.draw(s, car, spin: -z / Car.wheelRadius);
    road.tailGlow(car, 0);
  }

  @override
  bool shouldRepaint(_RoadPainter old) => old.now() != now();
}
