import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../scene/car3d.dart';
import '../scene/road.dart';
import '../scene/scene3d.dart';
import '../services/fx.dart';

double _k(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);

/// Açılış: karanlık yolda iki far yaklaşır, araba yanımızdan geçer, ışığı
/// logoyu aydınlatır, en son X yanar. Dokununca geçilir.
class IntroPainter extends CustomPainter {
  IntroPainter(this.t, this.logo, {super.repaint});

  /// Saniye.
  final ValueGetter<double> t;
  final ui.Image? logo;
  static const length = 2.75, _pass = 1.25;
  static final _scene = Scene();

  @override
  void paint(Canvas canvas, Size size) {
    final now = t(), s = _scene;
    final shake = exp(-pow((now - _pass) / .13, 2)) * .035;
    s.begin(canvas, size, Camera(V3(1.0 + sin(now * 71) * shake, 1.15 + cos(now * 83) * shake, 9), const V3(.25, 1.35, 0), zoom: 1.5, middle: .56));
    final road = Road(s)..draw(from: 8.4, to: -190);
    // Araba sabit hızla gelir; geçiş anı sesle aynıdır.
    final z = 8 + (now - _pass) * 62, car = V3(-1.9, 0, z);
    if (z < 5.2) {
      final near = _k(z, -75, 4);
      road.beams(car, pi, power: .5 + near, reach: 20);
      road.posts(from: 7, to: -120);
      s.flush();
      if (z > -60) {
        road.carShadow(car, pi);
        s.dim = .30 + near * .5;
        Car.draw(s, car, heading: pi, spin: -now * 24);
        s.dim = 1;
      }
      for (final side in [-1.0, 1.0]) {
        final o = s.project(Car.lamp(car, pi, side));
        if (o == null) continue;
        final r = max(13.0, s.scaleAt(car) * (.55 + .5 * near));
        s.glow(o, r * 2.6, Color.fromRGBO(255, 236, 200, .30 + .25 * near));
        s.glow(o, r * .8, const Color(0xF0FFFDF4));
      }
    } else {
      road.posts(from: 7, to: -120);
      s.flush();
    }
    // Far tam yanımızdan geçerken ekranı bir an aydınlatır.
    final flash = exp(-pow((now - _pass + .03) / .10, 2));
    if (flash > .01) {
      s.glow(Offset(size.width * (.12 - .3 * _k(now, _pass - .1, _pass + .1)), size.height * .56), size.height * .9, Color.fromRGBO(255, 240, 212, .85 * flash));
    }
    _logo(canvas, size, now);
  }

  void _logo(Canvas canvas, Size size, double now) {
    final im = logo;
    if (im == null) return;
    final w = min(size.width * .84, 430.0), h = w * im.height / im.width;
    final box = Rect.fromLTWH((size.width - w) / 2, size.height * .30 - h / 2, w, h), src = Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble());
    void draw(double light, double from, double to) {
      if (light <= 0 || to <= from) return;
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(box.left + w * from, box.top, box.left + w * to, box.bottom));
      canvas.drawImageRect(
          im,
          src,
          box,
          Paint()
            ..filterQuality = FilterQuality.medium
            ..colorFilter = light >= .995 ? null : ColorFilter.matrix([light, 0, 0, 0, 0, 0, light, 0, 0, 0, 0, 0, light, 0, 0, 0, 0, 0, 1, 0]));
      canvas.restore();
    }

    // Yaklaşan ışıkta silueti belirir, geçişte harfler soldan sağa aydınlanır.
    final hint = .16 * _k(now, .45, 1.1), x = .69;
    final sweep = Curves.easeOut.transform(_k(now, _pass - .05, _pass + .42)) * x;
    draw(1, 0, sweep);
    draw(hint, sweep, x);
    // X, önce titreyerek sonra tam yanar.
    final on = now < 1.86 ? (now > 1.68 && now < 1.75 ? .75 : hint) : _k(now, 1.86, 1.95) * .84 + .16;
    if (on > .3) _scene.glow(Offset(box.left + w * .84, box.center.dy), w * .42 * on, Color.fromRGBO(255, 40, 40, .55 * on));
    draw(on, x, 1);
  }

  @override
  bool shouldRepaint(IntroPainter old) => old.logo != logo;
}

/// [ready] tamamlanana kadar kapanmaz: uygulama arkada hazırlanırken oynar.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, required this.ready, required this.onDone});
  final Future<void> ready;
  final VoidCallback onDone;

  static Future<ui.Image> loadLogo() async {
    final data = await rootBundle.load('assets/brand/logo.webp');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  }

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Duration(milliseconds: (IntroPainter.length * 1000).round()));
  ui.Image? _logo;
  bool _ready = false, _closing = false, _skipped = false;
  Timer? _slow;

  @override
  void initState() {
    super.initState();
    widget.ready.whenComplete(() {
      _ready = true;
      _maybeClose();
    });
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) _maybeClose();
    });
    // Hazırlık çok uzarsa kullanıcı ekranın donmadığını görsün.
    _slow = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() {});
    });
    IntroScreen.loadLogo().then((im) {
      if (!mounted) return im.dispose();
      setState(() => _logo = im);
      if (MediaQuery.maybeDisableAnimationsOf(context) == true) {
        _c.value = 1;
        _maybeClose();
      } else {
        unawaited(Fx.play(Sfx.pass, volume: .5));
        _c.forward();
      }
    }, onError: (Object _) {
      _c.value = 1;
      _maybeClose();
    });
  }

  @override
  void dispose() {
    _slow?.cancel();
    _c.dispose();
    _logo?.dispose();
    super.dispose();
  }

  void _maybeClose() {
    if (_closing || !_ready || !(_c.isCompleted || _skipped) || !mounted) return;
    setState(() => _closing = true);
  }

  void _skip() {
    _skipped = true;
    Fx.stop(Sfx.pass);
    if (!_ready) _c.value = 1;
    _maybeClose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.ltr,
        child: AnimatedOpacity(
          opacity: _closing ? 0 : 1,
          duration: const Duration(milliseconds: 260),
          onEnd: widget.onDone,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _skip,
            child: ColoredBox(
              color: const Color(0xFF07101F),
              child: Stack(fit: StackFit.expand, children: [
                RepaintBoundary(child: CustomPaint(painter: IntroPainter(() => _c.value * IntroPainter.length, _logo, repaint: _c))),
                if (_slow?.isActive == false && !_closing)
                  const Align(alignment: Alignment(0, .8), child: SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFFFF3131)))),
              ]),
            ),
          ),
        ),
      );
}
