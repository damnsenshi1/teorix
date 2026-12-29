import 'dart:math';

import 'package:flutter/painting.dart';

import 'car3d.dart';
import 'scene3d.dart';

/// Gece yolu: gökyüzü, tepeler, asfalt, şeritler, yol kenarı dikmeleri.
class Road {
  Road(this.scene);
  final Scene scene;
  static const skyTop = Color(0xFF05080F), skyLow = Color(0xFF2B0E18), land = Color(0xFF070C15), asphalt = Color(0xFF151A23), half = 4.4;

  static Paint _p(Color c) => Paint()..color = c;
  static final _land = _p(land), _asphalt = _p(asphalt), _shoulder = _p(const Color(0xFF0E131C)), _line = _p(const Color(0xFFC9CFDA)), _edge = _p(const Color(0xFF8D95A3));
  static final _hill = [_p(const Color(0xFF120D18)), _p(const Color(0xFF0B0D16))];

  /// [from] kameraya en yakın, [to] en uzak z.
  void draw({required double from, required double to, double centerDash = 0}) {
    final s = scene, w = s.size.width, h = s.size.height;
    // Ufuk: kamera yönünde çok uzak bir yer noktası.
    final far = s.project(V3(s.camera.pos.x, 0, s.camera.pos.z - 4000));
    final y = (far?.dy ?? h * .4).clamp(0.0, h);
    s.fade(Rect.fromLTRB(0, 0, w, y * .55), skyTop, const Color(0xFF0B0F1B));
    s.fade(Rect.fromLTRB(0, y * .55, w, y + 1), const Color(0xFF0B0F1B), skyLow);
    final cx = far?.dx ?? w / 2;
    for (var i = 0; i < 34; i++) {
      final a = (i * 73 % 97) / 97, b = (i * 41 % 89) / 89, r = .5 + (i % 3) * .35;
      s.canvas.drawRect(Rect.fromLTWH(a * w, b * y * .7, r, r), _p(Color.fromRGBO(255, 255, 255, .18 + (i % 4) * .12)));
    }
    s.glow(Offset(cx, y), w * .85, const Color(0x55FF3131));
    for (var k = 0; k < 2; k++) {
      final path = Path()..moveTo(-20, y + 1);
      for (var i = 0; i <= 14; i++) {
        final u = i / 14, q = (sin(i * 1.7 + k * 2.1) * .5 + sin(i * .63 + k) * .5) * .5 + .5;
        path.lineTo((u * 1.3 - .15) * w + (cx - w / 2) * (.25 + k * .2), y - h * (.055 - k * .022) * (.35 + q));
      }
      s.canvas.drawPath(path
        ..lineTo(w + 20, y + 1)
        ..close(), _hill[k]);
    }
    s.canvas.drawRect(Rect.fromLTRB(0, y, w, h), _land);
    s.ground(-half - 1.1, to, half + 1.1, from, _shoulder);
    s.ground(-half, to, half, from, _asphalt);
    for (final x in [-half + .22, half - .22]) {
      s.stripe(V3(x, 0, from), V3(x, 0, to), .13, _edge);
    }
    const step = 9.0;
    for (var z = (from / step).ceil() * step + centerDash % step; z > to; z -= step) {
      s.stripe(V3(0, 0, min(from, z)), V3(0, 0, z - 4), .15, _line);
    }
  }

  /// Yol kenarındaki kırmızı reflektörlü dikmeler.
  void posts({required double from, required double to}) {
    const step = 9.0;
    for (var z = (from / step).floor() * step; z > to; z -= step) {
      for (final x in [-half - .8, half + .8]) {
        final at = V3(x, 0, z), px = scene.scaleAt(V3(x, .5, z));
        if (scene.depth(at) < .6 || px < 3) continue;
        scene.limb(at, V3(x, .85, z), .055, .05, 0xFFC5CCD8, seg: 5);
        scene.card(V3(x, .72, z + .07), .1, .13, 0xFFFF3B30);
      }
    }
  }

  /// Arabanın farlarının yola düşen ışığı.
  void beams(V3 car, double heading, {double power = 1, double reach = 17}) {
    final t = Turn.about(V3.up, heading);
    for (final s in [-1.0, 1.0]) {
      final a = Car.lamp(car, heading, s).withY(.015);
      final n = a + t(const V3(0, 0, -.4)), f = a + t(V3(s * .4, 0, -reach)), side = t(const V3(1, 0, 0));
      final near = Color.fromRGBO(255, 241, 208, .30 * power), none = const Color(0x00FFF1D0);
      // Ortası parlak, iki kenarı sönük iki dilim.
      for (final e in [-1.0, 1.0]) {
        scene.tint([n, n + side * (e * .5), f + side * (e * 3.2), f], [near, none, none, none]);
      }
    }
  }

  static final _shade = _p(const Color(0xFF07090D));

  /// Arabanın altındaki gölge.
  void carShadow(V3 car, double heading) {
    final t = Turn.about(V3.up, heading);
    scene.face([for (final (x, z) in [(-.95, -1.9), (-.7, -2.2), (.7, -2.2), (.95, -1.9), (.95, 1.95), (.7, 2.2), (-.7, 2.2), (-.95, 1.95)]) car.withY(.01) + t(V3(x, 0, z))], _shade);
  }

  /// Arka stop lambalarının yola vuran kızıllığı.
  void tailGlow(V3 car, double heading, {double power = 1}) {
    for (final s in [-1.0, 1.0]) {
      final o = scene.project(Car.tail(car, heading, s));
      if (o != null) scene.glow(o, scene.scaleAt(car) * .75, Color.fromRGBO(255, 40, 30, .30 * power));
    }
  }
}
